{******************************************************************************}
{                                                                              }
{       HelpChat: an in-app AI Help Chat component for Delphi (VCL and FMX)    }
{                                                                              }
{       Copyright (c) 2026 (Ethea S.r.l.)                                      }
{       Author: Carlo Barazzetta                                               }
{       Contributors:                                                          }
{                                                                              }
{       https://github.com/EtheaDev/Delphi-HelpChatAI                          }
{                                                                              }
{******************************************************************************}
{                                                                              }
{  Licensed under the Apache License, Version 2.0 (the "License");             }
{  you may not use this file except in compliance with the License.            }
{  You may obtain a copy of the License at                                     }
{                                                                              }
{      http://www.apache.org/licenses/LICENSE-2.0                              }
{                                                                              }
{  Unless required by applicable law or agreed to in writing, software         }
{  distributed under the License is distributed on an "AS IS" BASIS,           }
{  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.    }
{  See the License for the specific language governing permissions and         }
{  limitations under the License.                                              }
{                                                                              }
{******************************************************************************}

/// <summary>
///  The HelpChat server: the same engine, the same page and the same endpoints
///  as the desktop case, serving many clients instead of one process. What it
///  adds to <see cref="THelpChatHttpServerBase" /> is sessions — a client opens
///  one with <c>POST /session</c> presenting the key of its application, and
///  gets back the secret every later call carries.
///
///  Why it exists: on a desktop the model's API key sits on the user's machine
///  and the documentation index ships with the application. Point the clients
///  here instead and the key never leaves the server, the index is updated in
///  one place, quotas and logs are per user, and a mobile application needs no
///  local server at all.
///
///  One engine per profile, as in an application: the engine given to the
///  constructor is the default assistant's, and the client of a component
///  with a <c>Profile</c> names it when it opens its session. The first
///  session of a profile creates the engine of that profile, with the
///  settings <c>OnProfileSettings</c> gives it (the root of the configuration
///  and its <c>Profiles.&lt;name&gt;</c> section, typically) - instructions,
///  areas of the manual, models, allowed actions of that expert - and every
///  later session of the same profile shares it: its store, its worker pool,
///  its index. A profile the handler does not accept, or any profile when
///  there is no handler, is answered by the default engine, the way a
///  component falls back on the root of a configuration that has no section
///  for its profile; a client cannot make the server create engines by
///  naming profiles.
///
///  Within an engine a session is a conversation key — <c>u:&lt;user&gt;</c>
///  when the client says who is asking (so the same person continues where
///  they left off, from any device), <c>s:&lt;session&gt;</c> when it does
///  not. The same user talking to two assistants has two conversations, one
///  per engine, kept in two files. With disk storage the conversation
///  outlives the session and the server restart.
///
///  Threads: every route runs on a connection thread of Indy, the expiry on
///  the sweeper's; <c>OnAuthenticate</c> and <c>OnLog</c> are called from both,
///  never from the main thread. The properties are meant to be set before
///  <c>Start</c>.
/// </summary>
unit HelpChatAI.Server.Remote;

{$I HelpChatAI.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  IdCustomHTTPServer,
  HelpChatAI.Types,
  HelpChatAI.Settings,
  HelpChatAI.Storage,
  HelpChatAI.ChatHistory,
  HelpChatAI.Engine,
  HelpChatAI.Panel,
  HelpChatAI.Server;

const
  /// <summary>Port a remote server listens on unless told otherwise: fixed,
  /// unlike the local server, because clients have to be configured with
  /// it.</summary>
  HELPCHAT_REMOTE_DEF_PORT = 8080;
  /// <summary>Default of <c>IdleMinutes</c>: a session nobody called for two
  /// hours is ended.</summary>
  HELPCHAT_REMOTE_DEF_IDLE_MINUTES = 120;
  /// <summary>Default of <c>MaxSessions</c>: beyond it <c>POST /session</c>
  /// answers 503 until a session ends or expires.</summary>
  HELPCHAT_REMOTE_DEF_MAX_SESSIONS = 500;
  /// <summary>The connections the listener serves at once
  /// (<c>MaxConnections</c>); beyond it a new one is closed.</summary>
  HELPCHAT_REMOTE_DEF_MAX_CONNECTIONS = 256;
  /// <summary>How often the sweeper looks for idle sessions: an expiry is
  /// late by at most this much.</summary>
  HELPCHAT_REMOTE_SWEEP_SECONDS = 30;
  /// <summary>How long a session that ended is kept before it is freed: a
  /// request that found it a moment earlier may still be using it (a
  /// <c>/run</c> waits for its host up to a minute).</summary>
  HELPCHAT_REMOTE_RETIRE_SECONDS = 300;
  /// <summary>Prefix of the conversation key of a known user
  /// (<c>u:&lt;user&gt;</c>): the same person finds the same conversation from
  /// any session.</summary>
  HELPCHAT_KEY_USER_PREFIX = 'u:';
  /// <summary>Prefix of the conversation key of an anonymous session
  /// (<c>s:&lt;session id&gt;</c>): the conversation is that session's alone
  /// and cannot be found again once it ended.</summary>
  HELPCHAT_KEY_SESSION_PREFIX = 's:';
  /// <summary>The longest profile name a client may send: a longer one is
  /// not a profile of anybody's configuration, and is answered by the
  /// default engine.</summary>
  HELPCHAT_REMOTE_MAX_PROFILE_LENGTH = 64;

type
  /// <summary>Where the conversations live between one session and the next.</summary>
  THelpChatSessionStorage = (
    /// <summary>In memory only, for as long as the session lives: when the last
    /// session on a conversation ends or expires, that conversation is gone.</summary>
    hssMemory,
    /// <summary>One JSON file per conversation, written when the session ends
    /// or expires and read back when the same user returns.</summary>
    hssDisk);

  /// <summary>
  ///  Lets the application decide who may open a session and on which
  ///  conversation. Without a handler the application key alone is checked.
  ///  <c>AConversationKey</c> arrives with the default and can be replaced (to
  ///  key conversations by tenant, say).
  ///
  ///  <c>AUserId</c> is what the client declared, trimmed, empty for an
  ///  anonymous session; <c>AUserToken</c> is the credential it sent with it,
  ///  which nothing in the library looks at. So without a handler a client
  ///  holding a valid application key gets the conversation of whichever user
  ///  it names: an application whose conversations are private must check the
  ///  token here. Setting <c>AAllowed</c> to False, or emptying the key,
  ///  answers 403. Called on a connection thread, possibly several at once,
  ///  outside the lock of the server: the handler must be thread-safe and
  ///  must not touch the UI.
  /// </summary>
  THelpChatAuthenticateEvent = procedure(Sender: TObject; const AAppKey, AUserId,
    AUserToken: string; var AAllowed: Boolean; var AConversationKey: string) of object;

  /// <summary>One line of the server's log (listening, session opened,
  /// refused, closed, expired, a conversation file that could not be read or
  /// written). Called on connection threads and on the sweeper's, and now and
  /// then with the lock of the sessions held: write the line and return, never
  /// call back into the server.</summary>
  THelpChatServerLogEvent = procedure(Sender: TObject; const AText: string) of object;

  /// <summary>
  ///  Gives the engine of a profile its settings, the first time a client
  ///  names that profile. <c>ASettings</c> arrive as a copy of the settings
  ///  of the default engine with <c>Profile</c> set: the handler applies the
  ///  section of the profile (loading the configuration again with
  ///  <c>Profile</c> set does it, root first) and sets <c>AAccepted</c>.
  ///  Left False - a profile the configuration does not define - the session
  ///  is answered by the default engine and <c>ASettings</c> are dropped. The
  ///  settings become the engine's (it owns them); conversations are never
  ///  persisted by the engine, the server does it. Called on a connection
  ///  thread, once per profile, under a lock of the server: the handler must
  ///  be thread-safe, must not touch the UI and must not call back into the
  ///  server.
  /// </summary>
  THelpChatProfileSettingsEvent = procedure(Sender: TObject; const AProfile: string;
    const ASettings: THelpChatSettings; var AAccepted: Boolean) of object;

  THelpChatRemoteServer = class;

  /// <summary>Expires idle sessions without the server having to be called:
  /// a thread that sleeps <c>HELPCHAT_REMOTE_SWEEP_SECONDS</c> at a time and
  /// calls <see cref="THelpChatRemoteServer.Sweep" />. Created by
  /// <c>Start</c> and freed by <c>Stop</c> of the server; not for other
  /// use.</summary>
  THelpChatSessionSweeper = class(TThread)
  strict private
    FServer: THelpChatRemoteServer;
    FWakeUp: TEvent;
  protected
    /// <summary>Sleeps on the event rather than with <c>Sleep</c>, so that
    /// <c>Stop</c> ends it at once. An exception of a sweep is swallowed: the
    /// next round tries again.</summary>
    procedure Execute; override;
  public
    /// <summary>Starts running at once. <c>AServer</c> is not owned and must
    /// outlive the thread.</summary>
    constructor Create(const AServer: THelpChatRemoteServer);
    destructor Destroy; override;
    /// <summary>Asks the thread to end and wakes it; does not wait. The
    /// caller then calls <c>WaitFor</c> and frees it.</summary>
    procedure Stop;
  end;

  /// <summary>
  ///  The multi-session server. A session is opened by <c>POST /session</c>
  ///  (application key in <c>X-HelpChat-Key</c> or in the form field
  ///  <c>appKey</c>; optional <c>user</c>, <c>userToken</c>, <c>profile</c>,
  ///  <c>uiBase</c>, <c>uiToken</c>, <c>themeCss</c>, <c>assistantName</c>,
  ///  <c>assistantIcon</c>), closed by <c>POST /session/end</c> with its token,
  ///  and expires by itself when idle. <c>GET /health</c> needs no key and
  ///  tells version, open sessions, provider, size of the index and the
  ///  profiles whose engine is running.
  ///
  ///  The sessions live in a dictionary keyed by their token and owned by it,
  ///  guarded by one lock. What the base class does with a session it found
  ///  happens outside that lock, so a session that ends is not freed at
  ///  once: it is retired, and freed <c>HELPCHAT_REMOTE_RETIRE_SECONDS</c>
  ///  later or when the listener has stopped.
  /// </summary>
  THelpChatRemoteServer = class(THelpChatHttpServerBase)
  strict private
    FSessions: TObjectDictionary<string, THelpChatServerSession>;
    // Sessions that ended, with the moment they did: no token finds them any
    // more, but a request already running may hold one.
    FRetired: TList<TPair<TDateTime, THelpChatServerSession>>;
    FLock: TCriticalSection;
    FAppKeys: TStringList;
    FStorage: THelpChatSessionStorage;
    FSessionFolder: string;
    FStorageProvider: IHelpChatStorage;
    FIdleSeconds: Integer;
    FMaxSessions: Integer;
    FClientActions: Boolean;
    FSweeper: THelpChatSessionSweeper;
    // The engines of the profiles, keyed by the profile in lower case and
    // owned (each owns its settings). Guarded by their own lock: creating
    // one loads an index, which must not hold up every other request.
    FProfileEngines: TObjectDictionary<string, THelpChatEngine>;
    FEnginesLock: TCriticalSection;
    FOnAuthenticate: THelpChatAuthenticateEvent;
    FOnLog: THelpChatServerLogEvent;
    FOnProfileSettings: THelpChatProfileSettingsEvent;
    // The chat history of the users, over ConversationStorage: created at
    // the first use, kept until the destructor.
    FChatHistory: THelpChatChatHistory;
    FChatStorage: IHelpChatStorage;
    FChatLock: TCriticalSection;
    function GetIdleMinutes: Integer;
    procedure SetIdleMinutes(const Value: Integer);
    /// <summary>Exact, case-sensitive match against <c>AppKeys</c>; an empty
    /// key never matches.</summary>
    function CheckAppKey(const AKey: string): Boolean;
    /// <summary>The file of a conversation: the key alone for the default
    /// assistant (the name it always had), the profile in front of it for
    /// the others - the same user has one conversation per profile.</summary>
    function ConversationFile(const AProfile, AConversationKey: string): string;
    /// <summary>The folder of the chat history of a conversation: its file
    /// name without the extension, next to it.</summary>
    function ChatFolder(const AProfile, AConversationKey: string): string;
    /// <summary>The chat history of a conversation of AEngine: none for an
    /// anonymous session (nobody can come back to it), without persistence,
    /// with <c>MaxStoredChats</c> 0 in the settings of that engine, or with a
    /// <c>StorageProvider</c> that takes conversations and not chats.</summary>
    function ChatsOfKey(const AEngine: THelpChatEngine; const AProfile,
      AConversationKey, ASessionId: string): THelpChatChats;
    /// <summary>True when a session other than <c>AExceptToken</c> works on
    /// that conversation of that engine. Called with the lock held.</summary>
    function KeyInUse(const AEngine: THelpChatEngine;
      const AConversationKey, AExceptToken: string): Boolean;
    /// <summary>Reads the conversation back from disk into the engine,
    /// unless it is already in memory. Never raises: a file that cannot be
    /// read is logged and the user starts from an empty conversation.</summary>
    procedure LoadConversation(const AEngine: THelpChatEngine;
      const AProfile, AConversationKey: string);
    /// <summary>Writes the conversation of a session to its file when
    /// storage is on disk. Never raises: a failure is logged.</summary>
    procedure SaveConversation(const ASession: THelpChatServerSession);
    /// <summary>What happens to a conversation when a session on it ends:
    /// saved (on disk) and removed from the memory of its engine, replies in
    /// flight cancelled - unless another session still uses it. Called with
    /// the lock held, after the session was retired (it is still
    /// alive).</summary>
    procedure ReleaseConversation(const ASession: THelpChatServerSession;
      const AExceptToken: string);
    /// <summary>The engine that answers a profile: the default one for an
    /// empty name, a name too long, or one <c>OnProfileSettings</c> does not
    /// accept (or with no handler); else the engine of that profile, created
    /// and started the first time. <c>AProfileUsed</c> is the profile of the
    /// engine returned, empty for the default one. Raises what creating or
    /// starting the engine raises.</summary>
    function EngineForProfile(const AProfile: string; out AProfileUsed: string): THelpChatEngine;
    /// <summary>The profiles whose engine is running, as they were first
    /// named.</summary>
    function RunningProfiles: TArray<string>;
    /// <summary>The whole of <c>POST /session</c>: False with a short English
    /// reason in <c>AError</c> ("unknown application key", "not authorized",
    /// "too many sessions"), True with the JSON the client reads (session id,
    /// token, polling parameters, language of the server).</summary>
    function OpenSession(ARequestInfo: TIdHTTPRequestInfo; out AJson: string;
      out AError: string): Boolean;
    /// <summary>Removes and retires the session of that token (it is freed
    /// later: a request may still be using it) and releases its
    /// conversation; an unknown token does nothing.</summary>
    procedure CloseSession(const AToken: string);
    /// <summary>Takes the session of that token out of the dictionary
    /// without freeing it and puts it among the retired ones. Called with
    /// the lock held.</summary>
    procedure Retire(const AToken: string);
    /// <summary>Frees the retired sessions older than
    /// <c>HELPCHAT_REMOTE_RETIRE_SECONDS</c>, or all of them. Called with
    /// the lock held.</summary>
    procedure PurgeRetired(const AAll: Boolean);
    /// <summary>What <c>Stop</c> does, not virtual: the destructor calls
    /// it.</summary>
    procedure Shutdown;
  strict protected
    /// <summary>Looks the token up in the dictionary, under the lock. The
    /// session returned is used outside it: one that ends meanwhile is
    /// retired, not freed, so the request that found it can finish.</summary>
    function SessionByToken(const AToken: string): THelpChatServerSession; override;
    /// <summary>The three routes of a server: <c>POST /session</c> (200 with
    /// the session, 403 refused, 503 full - the body is
    /// <c>{"error": reason}</c>), <c>POST /session/end</c> (always 200) and
    /// <c>GET /health</c>.</summary>
    function HandleRoute(const ADocument: string; ARequestInfo: TIdHTTPRequestInfo;
      AResponseInfo: TIdHTTPResponseInfo): Boolean; override;
    /// <summary>The host of the page is a client somewhere else: its own channel
    /// answers these, never the server.</summary>
    function HandleUiCommand(const ASession: THelpChatServerSession;
      const ACommand: string): Boolean; override;
    /// <summary>True: the engine is shared by the users of its profile, so
    /// a model or a language picked in a panel is the choice of that
    /// session - and of its user, remembered (<see cref="SessionChoiceChanged" />).</summary>
    function ChoosesPerSession: Boolean; override;
    /// <summary>Writes the model and the language a session picked for its
    /// user: next to the conversation file (<c>.state</c>) when the storage
    /// is on disk, through <c>StorageProvider</c> when it takes
    /// <c>hskState</c> (the key is the conversation key of the user).
    /// Nothing for an anonymous session, nor without persistence. Never
    /// raises: a failure is logged.</summary>
    procedure SessionChoiceChanged(const ASession: THelpChatServerSession); override;
    /// <summary>The storage of the choices of the users; nil when nothing
    /// is kept.</summary>
    function ChoiceStorage: IHelpChatStorage;
    /// <summary>Gives a new session the choice its user made last. Never
    /// raises.</summary>
    procedure LoadSessionChoice(const ASession: THelpChatServerSession);
    /// <summary>When the engine offers more than one model: the choice is
    /// the session's.</summary>
    function CanSelectModel(const AEngine: THelpChatEngine): Boolean; override;
    /// <summary>When the engine offers more than one language: the choice is
    /// the session's, and its page is rendered in it.</summary>
    function CanSelectLanguage(const AEngine: THelpChatEngine): Boolean; override;
    /// <summary><see cref="ClientActions" />.</summary>
    function AcceptsClientActions: Boolean; override;
    /// <summary>The client of the session prints, when it said so.</summary>
    function HasPdfHost(const ASession: THelpChatServerSession): Boolean; override;
    /// <summary>Builds the document and keeps it in the session: the page
    /// then tells the host channel, and the transport of the client takes it
    /// (<c>GET /api/pdf/pending</c>).</summary>
    function HandlePdfRequest(const ASession: THelpChatServerSession;
      const AKind, AId: string): Boolean; override;
    /// <summary>The chats the server keeps for the user of the session.</summary>
    function ChatsFor(const ASession: THelpChatServerSession): THelpChatChats; override;
    /// <summary>A sentence that says nothing about this machine: what an
    /// exception carries - a path, an address, the name of a file - goes to
    /// <c>OnLog</c>, not to whoever sent the request.</summary>
    function ErrorTextFor(const AError: Exception): string; override;
    /// <summary>Hands a line to <c>OnLog</c>, on the calling thread; nothing
    /// when no handler is set.</summary>
    procedure Log(const AText: string); overload;
    procedure Log(const AFormat: string; const AArgs: array of const); overload;
  public
    /// <summary>Port 8080 on every interface (<c>0.0.0.0</c>), memory storage,
    /// the session folder <c>sessions</c> next to the executable. The engine
    /// is the default assistant's, the one of every session whose client
    /// names no profile (or one the server does not accept); it is started
    /// by <c>Start</c>.</summary>
    constructor Create(const AEngine: THelpChatEngine; const AOwnsEngine: Boolean = False); override;
    /// <summary>Stops the server, saving the open conversations, before the
    /// sessions and the engines of the profiles are freed.</summary>
    destructor Destroy; override;

    /// <summary>Starts the engine, the listener and the sweeper. Raises
    /// <c>EHelpChatError</c> when no application key is configured - a server
    /// open to whoever finds it would spend the model budget of its owner -
    /// or when the port cannot be bound. Creates the session folder when
    /// storage is on disk.</summary>
    procedure Start; override;
    /// <summary>Stops the sweeper and the listener, then saves every open
    /// conversation (disk storage) and drops the sessions. The engines are
    /// left running, and the conversations stay in their stores. Safe to
    /// call twice.</summary>
    procedure Stop; override;
    /// <summary>Ends the sessions idle for longer than <c>IdleMinutes</c>,
    /// persisting their conversation first when storage is on disk. The
    /// sweeper calls it; it may be called from any thread.</summary>
    procedure Sweep;
    /// <summary>Sessions currently open.</summary>
    function SessionCount: Integer;
    /// <summary>Keys accepted from clients; empty = the server refuses to start.
    /// One key per application, not the model's API key. Compared exactly,
    /// case included. Fill it before <c>Start</c>: the list itself is not
    /// locked against a change made while requests are served.</summary>
    property AppKeys: TStringList read FAppKeys;
    /// <summary>Whether a conversation survives the last session on it: see
    /// <see cref="THelpChatSessionStorage" />. Only conversations keyed by
    /// user can be found again: an anonymous one - its key is its session,
    /// which nobody will present twice - is not written.</summary>
    property Storage: THelpChatSessionStorage read FStorage write FStorage default hssMemory;
    /// <summary>Folder of the conversation files when Storage is hssDisk.</summary>
    property SessionFolder: string read FSessionFolder write FSessionFolder;
    /// <summary>Where the conversations are kept when it takes them
    /// (<c>Handles(hskConversation)</c>): a database, a service - whatever
    /// the application implements. Assigned, it replaces <c>Storage</c> and
    /// <c>SessionFolder</c>; the same rules hold (only conversations keyed
    /// by user, written when the last session on them ends, read when the
    /// user returns), with the profile and the conversation key as the
    /// address. Called from HTTP threads and from the sweeper: it must be
    /// thread-safe. Set it before <c>Start</c>.</summary>
    property StorageProvider: IHelpChatStorage read FStorageProvider write FStorageProvider;
    /// <summary>True when the conversations survive their last session: a
    /// <c>StorageProvider</c> that takes them, or <c>Storage = hssDisk</c>.</summary>
    function Persists: Boolean;
    /// <summary>Where the conversations are kept: the provider, or the files
    /// of <c>SessionFolder</c>.</summary>
    function ConversationStorage: IHelpChatStorage;
    /// <summary>A session untouched for this long is ended (0 = never).</summary>
    property IdleMinutes: Integer read GetIdleMinutes write SetIdleMinutes default HELPCHAT_REMOTE_DEF_IDLE_MINUTES;
    /// <summary>The same limit in seconds, which is how it is kept.</summary>
    property IdleSeconds: Integer read FIdleSeconds write FIdleSeconds;
    /// <summary>Sessions open at once before <c>POST /session</c> answers
    /// 503; 0 = no limit. Counts sessions, not users: the same user on two
    /// devices is two.</summary>
    property MaxSessions: Integer read FMaxSessions write FMaxSessions default HELPCHAT_REMOTE_DEF_MAX_SESSIONS;
    /// <summary>Whether an application may declare its actions to its
    /// session, for the model to call them: the action runs in the
    /// application, on its own main thread and after its own confirmation,
    /// and only its outcome comes back. True by default. What the
    /// declaration costs the server is its text in every request of that
    /// session - written by a client that has an application key - and the
    /// <c>AllowedActions</c> of the configuration narrows what is offered,
    /// per profile. False answers 405 to <c>POST /api/actions</c>.</summary>
    property ClientActions: Boolean read FClientActions write FClientActions default True;
    /// <summary>Who may open a session, and on which conversation: see
    /// <see cref="THelpChatAuthenticateEvent" />. Without it the application
    /// key alone is checked and the user id is taken on trust.</summary>
    property OnAuthenticate: THelpChatAuthenticateEvent read FOnAuthenticate write FOnAuthenticate;
    /// <summary>Receives the log lines, on the thread that produced them: see
    /// <see cref="THelpChatServerLogEvent" />.</summary>
    property OnLog: THelpChatServerLogEvent read FOnLog write FOnLog;
    /// <summary>The settings of the engine of a profile: see
    /// <see cref="THelpChatProfileSettingsEvent" />. Without it every session
    /// is answered by the default engine, whatever profile its client
    /// names. Set it before <c>Start</c>.</summary>
    property OnProfileSettings: THelpChatProfileSettingsEvent read FOnProfileSettings
      write FOnProfileSettings;
  end;

/// <summary>A file name for an arbitrary conversation key: readable when it can
/// be, always unambiguous (a hash is appended when characters were replaced).
/// A key too long to be kept whole gets a second, longer hash (SHA-256): the
/// 32 bits of the first are few for ids a client may choose, and two of them
/// made to collide would share one conversation.</summary>
function HelpChatKeyToFileName(const AKey: string): string;

implementation

uses
  System.IOUtils,
  System.JSON,
  System.DateUtils,
  System.Hash,
  HelpChatAI.Html,
  HelpChatAI.Messages,
  HelpChatAI.Log,
  HelpChatAI.Store;

// The hash below wraps around on purpose: overflow checking off just here.
{$IFOPT Q+}{$DEFINE HC_QON}{$ENDIF}
{$Q-}
function HelpChatKeyToFileName(const AKey: string): string;
const
  CMaxLen = 60;
var
  LChar: Char;
  LHash: Cardinal;
  LClean: string;
  LChanged, LCut: Boolean;
begin
  LClean := '';
  LChanged := False;
  LHash := 2166136261; // FNV-1a over the original key
  for LChar in AKey do
  begin
    LHash := (LHash xor Cardinal(Ord(LChar))) * 16777619;
    // No dot survives either: '..' in a file name is never worth the argument.
    if CharInSet(LChar, ['a'..'z', 'A'..'Z', '0'..'9', '-', '_']) then
      LClean := LClean + LChar
    else
    begin
      LClean := LClean + '_';
      LChanged := True;
    end;
  end;
  LCut := LClean.Length > CMaxLen;
  if LCut then
  begin
    LClean := LClean.Substring(0, CMaxLen);
    LChanged := True;
  end;
  Result := LClean.ToLower;
  if LChanged then
    Result := Result + '-' + IntToHex(LHash, 8).ToLower;
  // What was cut off is in the name only through the hash: a longer one.
  if LCut then
    Result := Result + '-' + THashSHA2.GetHashString(AKey).Substring(0, 24).ToLower;
  Result := Result + '.json';
end;
{$IFDEF HC_QON}{$Q+}{$UNDEF HC_QON}{$ENDIF}

{ THelpChatSessionSweeper }

constructor THelpChatSessionSweeper.Create(const AServer: THelpChatRemoteServer);
begin
  FServer := AServer;
  FWakeUp := TEvent.Create(nil, True, False, '');
  inherited Create(False);
end;

destructor THelpChatSessionSweeper.Destroy;
begin
  FWakeUp.Free;
  inherited;
end;

procedure THelpChatSessionSweeper.Stop;
begin
  Terminate;
  FWakeUp.SetEvent;
end;

procedure THelpChatSessionSweeper.Execute;
begin
  NameThreadForDebugging('HelpChat sessions');
  while not Terminated do
  begin
    if FWakeUp.WaitFor(HELPCHAT_REMOTE_SWEEP_SECONDS * 1000) = wrSignaled then
      Break;
    if Terminated then
      Break;
    try
      FServer.Sweep;
    except
      // A sweep that fails must never take the server down.
    end;
  end;
end;

{ THelpChatRemoteServer }

constructor THelpChatRemoteServer.Create(const AEngine: THelpChatEngine; const AOwnsEngine: Boolean);
begin
  inherited Create(AEngine, AOwnsEngine);
  FLock := TCriticalSection.Create;
  // The sessions own their objects; the dictionary is keyed by their secret.
  FSessions := TObjectDictionary<string, THelpChatServerSession>.Create([doOwnsValues]);
  FRetired := TList<TPair<TDateTime, THelpChatServerSession>>.Create;
  FProfileEngines := TObjectDictionary<string, THelpChatEngine>.Create([doOwnsValues]);
  FEnginesLock := TCriticalSection.Create;
  FChatLock := TCriticalSection.Create;
  FAppKeys := TStringList.Create;
  FAppKeys.CaseSensitive := True;
  FStorage := hssMemory;
  FIdleSeconds := HELPCHAT_REMOTE_DEF_IDLE_MINUTES * 60;
  FMaxSessions := HELPCHAT_REMOTE_DEF_MAX_SESSIONS;
  FClientActions := True;
  MaxConnections := HELPCHAT_REMOTE_DEF_MAX_CONNECTIONS;
  Port := HELPCHAT_REMOTE_DEF_PORT;
  // A server is reached from outside; the local one stays on 127.0.0.1.
  BindIP := '0.0.0.0';
  FSessionFolder := TPath.Combine(TPath.GetDirectoryName(ParamStr(0)), 'sessions');
end;

destructor THelpChatRemoteServer.Destroy;
begin
  // Not Stop: it is virtual, and a descendant's would run after its own
  // destructor freed what it uses.
  Shutdown;
  FreeAndNil(FRetired);
  FreeAndNil(FSessions);
  // After the sessions: none of them points at an engine any more. An
  // engine waits for its workers when it is freed.
  FreeAndNil(FProfileEngines);
  FreeAndNil(FEnginesLock);
  FreeAndNil(FChatHistory);
  FreeAndNil(FChatLock);
  FreeAndNil(FAppKeys);
  FreeAndNil(FLock);
  inherited;
end;

function THelpChatRemoteServer.GetIdleMinutes: Integer;
begin
  Result := FIdleSeconds div 60;
end;

procedure THelpChatRemoteServer.SetIdleMinutes(const Value: Integer);
begin
  FIdleSeconds := Value * 60;
end;

function THelpChatRemoteServer.ErrorTextFor(const AError: Exception): string;
begin
  Log('Request failed: %s: %s', [AError.ClassName, AError.Message]);
  Result := 'The server could not answer this request.';
end;

procedure THelpChatRemoteServer.Log(const AText: string);
begin
  if Assigned(FOnLog) then
    FOnLog(Self, AText);
  // The same line in the log of the library, through the settings of the
  // default engine: its level and HelpChatOnLog.
  if Assigned(Engine) then
    Engine.Settings.Log(llInfo, lsInfo, lcTransport, AText);
end;

procedure THelpChatRemoteServer.Log(const AFormat: string; const AArgs: array of const);
begin
  Log(Format(AFormat, AArgs));
end;

procedure THelpChatRemoteServer.Start;
begin
  if IsActive then
    Exit;
  if FAppKeys.Count = 0 then
    raise EHelpChatError.Create('HelpChat server: no application key configured. ' +
      'Add at least one key ("Keys" in the configuration file): without it any ' +
      'client on the network could use your model budget.');
  if (FStorage = hssDisk) and not (Assigned(FStorageProvider) and
     FStorageProvider.Handles(hskConversation)) then
    TDirectory.CreateDirectory(FSessionFolder);
  inherited Start;
  FSweeper := THelpChatSessionSweeper.Create(Self);
  // Said once, where whoever runs the server reads it: without a handler a
  // client holding an application key gets the conversation of whichever
  // user it names.
  if not Assigned(FOnAuthenticate) then
    Log('no OnAuthenticate handler: the user a client declares is taken on trust');
  if Assigned(FStorageProvider) and FStorageProvider.Handles(hskConversation) then
    Log('listening on %s:%d (%d application key(s), conversations in the storage ' +
      'of the application)', [BindIP, BoundPort, FAppKeys.Count])
  else if FStorage = hssDisk then
    Log('listening on %s:%d (%d application key(s), conversations in %s)',
      [BindIP, BoundPort, FAppKeys.Count, FSessionFolder])
  else
    Log('listening on %s:%d (%d application key(s), conversations in memory)',
      [BindIP, BoundPort, FAppKeys.Count]);
end;

procedure THelpChatRemoteServer.Stop;
begin
  Shutdown;
end;

procedure THelpChatRemoteServer.Retire(const AToken: string);
var
  LPair: TPair<string, THelpChatServerSession>;
begin
  LPair := FSessions.ExtractPair(AToken);
  if Assigned(LPair.Value) then
    LPair.Value.MarkEnded;
  if Assigned(LPair.Value) then
    FRetired.Add(TPair<TDateTime, THelpChatServerSession>.Create(Now, LPair.Value));
end;

procedure THelpChatRemoteServer.PurgeRetired(const AAll: Boolean);
var
  I: Integer;
  LLimit: TDateTime;
begin
  LLimit := IncSecond(Now, -HELPCHAT_REMOTE_RETIRE_SECONDS);
  for I := FRetired.Count - 1 downto 0 do
    if AAll or (FRetired[I].Key < LLimit) then
    begin
      FRetired[I].Value.Free;
      FRetired.Delete(I);
    end;
end;

procedure THelpChatRemoteServer.Shutdown;
var
  LSession: THelpChatServerSession;
begin
  if not Assigned(FLock) then // already torn down
    Exit;
  // The sweeper first, and waited for: it must not expire a session while
  // the ones still open are being saved below.
  if Assigned(FSweeper) then
  begin
    FSweeper.Stop;
    FSweeper.WaitFor;
    FreeAndNil(FSweeper);
  end;
  StopListening;
  // Whatever is still open is persisted before the process goes away. The
  // listener has stopped, so no request holds a session any more.
  FLock.Enter;
  try
    if Persists then
      for LSession in FSessions.Values do
        SaveConversation(LSession);
    FSessions.Clear;
    PurgeRetired(True);
  finally
    FLock.Leave;
  end;
end;

function THelpChatRemoteServer.SessionCount: Integer;
begin
  FLock.Enter;
  try
    Result := FSessions.Count;
  finally
    FLock.Leave;
  end;
end;

function THelpChatRemoteServer.CheckAppKey(const AKey: string): Boolean;
var
  I: Integer;
begin
  if AKey = '' then
    Exit(False);
  FLock.Enter;
  try
    // Every key is compared, and each in constant time: this is the one
    // secret a stranger on the network can guess at.
    Result := False;
    for I := 0 to FAppKeys.Count - 1 do
      if HelpChatSameSecret(AKey, FAppKeys[I]) then
        Result := True;
  finally
    FLock.Leave;
  end;
end;

function THelpChatRemoteServer.ConversationFile(const AProfile, AConversationKey: string): string;
begin
  // The default assistant keeps the names of before the profiles; another
  // profile puts its name in front, so that the same user has one file per
  // assistant.
  if AProfile = '' then
    Result := TPath.Combine(FSessionFolder, HelpChatKeyToFileName(AConversationKey))
  else
    Result := TPath.Combine(FSessionFolder,
      HelpChatKeyToFileName(LowerCase(AProfile) + ':' + AConversationKey));
end;

function THelpChatRemoteServer.ChatFolder(const AProfile, AConversationKey: string): string;
begin
  Result := TPath.ChangeExtension(ConversationFile(AProfile, AConversationKey), '');
  Result := Result.TrimRight(['.']);
end;

function THelpChatRemoteServer.ChatsOfKey(const AEngine: THelpChatEngine; const AProfile,
  AConversationKey, ASessionId: string): THelpChatChats;
var
  LStorage: IHelpChatStorage;
begin
  Result := Default(THelpChatChats);
  Result.Profile := AProfile;
  Result.Key := AConversationKey;
  Result.MaxChats := AEngine.Settings.MaxStoredChats;
  if not Persists or (Result.MaxChats = 0) or
     (AConversationKey = HELPCHAT_KEY_SESSION_PREFIX + ASessionId) then
    Exit;
  FChatLock.Enter;
  try
    if not Assigned(FChatHistory) then
    begin
      LStorage := ConversationStorage;
      if not (LStorage.Handles(hskChatIndex) and LStorage.Handles(hskChat)) then
        Exit;
      FChatStorage := LStorage;
      FChatHistory := THelpChatChatHistory.Create(FChatStorage);
    end;
    Result.History := FChatHistory;
  finally
    FChatLock.Leave;
  end;
end;

function THelpChatRemoteServer.ChatsFor(const ASession: THelpChatServerSession): THelpChatChats;
begin
  Result := ChatsOfKey(EngineOf(ASession), ASession.Profile, ASession.ConversationKey,
    ASession.Id);
end;

function THelpChatRemoteServer.Persists: Boolean;
begin
  Result := (Assigned(FStorageProvider) and FStorageProvider.Handles(hskConversation)) or
    (FStorage = hssDisk);
end;

function THelpChatRemoteServer.ConversationStorage: IHelpChatStorage;
begin
  if Assigned(FStorageProvider) and FStorageProvider.Handles(hskConversation) then
    Exit(FStorageProvider);
  Result := THelpChatFileStorage.Create(
    function(const AKind: THelpChatStorageKind; const AProfile, AKey: string): string
    var
      LOwner, LId: string;
    begin
      case AKind of
        hskChatIndex: Result := TPath.Combine(ChatFolder(AProfile, AKey),
          HELPCHAT_CHATS_INDEX_NAME + '.json');
        hskChat:
          if HelpChatSplitChatKey(AKey, LOwner, LId) and (LId <> '') then
            Result := TPath.Combine(ChatFolder(AProfile, LOwner), LId + '.json')
          else
            Result := '';
      else
        Result := ConversationFile(AProfile, AKey);
      end;
    end, [hskConversation, hskChatIndex, hskChat]);
end;

procedure THelpChatRemoteServer.LoadConversation(const AEngine: THelpChatEngine;
  const AProfile, AConversationKey: string);
var
  LText: string;
  LChats: THelpChatChats;
begin
  // Only when nothing is in memory for that key: a second device of the same
  // user joins the live conversation instead of reloading an older copy.
  if not Persists or (AEngine.Store.Count(AConversationKey) > 0) then
    Exit;
  // With a chat history: the chat the user had open, or - the first time -
  // the conversation of before, which becomes the first chat. An anonymous
  // session never gets here with one (its key is new).
  LChats := ChatsOfKey(AEngine, AProfile, AConversationKey, '');
  if LChats.Available then
  begin
    AEngine.RestoreChat(LChats, ConversationStorage);
    Exit;
  end;
  try
    if ConversationStorage.Read(hskConversation, AProfile, AConversationKey, LText) and
       (LText <> '') then
      AEngine.Store.FromJSON(AConversationKey, LText, AEngine.Settings.ConversationMaxAgeDays);
  except
    on E: Exception do
      Log('cannot read the conversation %s: %s', [AConversationKey, E.Message]);
  end;
end;

procedure THelpChatRemoteServer.SaveConversation(const ASession: THelpChatServerSession);
var
  LChats: THelpChatChats;
begin
  if not Persists then
    Exit;
  // The conversation of an anonymous session is keyed by the session: no
  // later one can ask for it, and its file would stay in the folder for
  // ever. A key the application gave (OnAuthenticate) is not that one.
  if ASession.ConversationKey = HELPCHAT_KEY_SESSION_PREFIX + ASession.Id then
    Exit;
  LChats := ChatsFor(ASession);
  if LChats.Available then
  begin
    EngineOf(ASession).SaveChat(LChats);
    Exit;
  end;
  try
    ConversationStorage.Write(hskConversation, ASession.Profile, ASession.ConversationKey,
      EngineOf(ASession).Store.ToJSON(ASession.ConversationKey));
  except
    on E: Exception do
      Log('cannot write the conversation %s: %s', [ASession.ConversationKey, E.Message]);
  end;
end;

function THelpChatRemoteServer.KeyInUse(const AEngine: THelpChatEngine;
  const AConversationKey, AExceptToken: string): Boolean;
var
  LPair: TPair<string, THelpChatServerSession>;
begin
  // The same key on another engine is another conversation: the same user
  // talking to another assistant.
  for LPair in FSessions do
    if (LPair.Key <> AExceptToken) and (LPair.Value.ConversationKey = AConversationKey) and
       (EngineOf(LPair.Value) = AEngine) then
      Exit(True);
  Result := False;
end;

procedure THelpChatRemoteServer.ReleaseConversation(const ASession: THelpChatServerSession;
  const AExceptToken: string);
begin
  // Called with the lock held. Another live session on the same conversation
  // (the same user from a second device) keeps it in memory.
  if KeyInUse(EngineOf(ASession), ASession.ConversationKey, AExceptToken) then
    Exit;
  SaveConversation(ASession);
  EngineOf(ASession).Clear(ASession.ConversationKey);
end;

function THelpChatRemoteServer.EngineForProfile(const AProfile: string;
  out AProfileUsed: string): THelpChatEngine;
var
  LName: string;
  LSettings: THelpChatSettings;
  LAccepted: Boolean;
begin
  Result := Engine;
  AProfileUsed := '';
  LName := Trim(AProfile);
  if (LName = '') or (LName.Length > HELPCHAT_REMOTE_MAX_PROFILE_LENGTH) then
    Exit;
  FEnginesLock.Enter;
  try
    if FProfileEngines.TryGetValue(LowerCase(LName), Result) then
    begin
      AProfileUsed := Result.Settings.Profile;
      Exit;
    end;
    Result := Engine;
    if not Assigned(FOnProfileSettings) then
      Exit;
    // A copy of the default assistant's settings with the profile set: the
    // handler puts the section of the profile on top.
    LSettings := THelpChatSettings.Create;
    try
      LSettings.Assign(Engine.Settings);
      LSettings.Profile := LName;
      LAccepted := False;
      FOnProfileSettings(Self, LName, LSettings, LAccepted);
    except
      LSettings.Free;
      raise;
    end;
    if not LAccepted then
    begin
      LSettings.Free;
      Exit;
    end;
    LSettings.Profile := LName;
    // The conversations belong to the sessions: the server persists them.
    LSettings.PersistConversation := False;
    Result := THelpChatEngine.Create(LSettings, True);
    try
      Result.Start;
    except
      Result.Free;
      raise;
    end;
    FProfileEngines.Add(LowerCase(LName), Result);
    AProfileUsed := LName;
  finally
    FEnginesLock.Leave;
  end;
  Log('profile %s: engine started (provider %s, %d pages in the index)',
    [AProfileUsed, Result.Settings.Provider, Result.DocIndex.Count]);
end;

function THelpChatRemoteServer.RunningProfiles: TArray<string>;
var
  LEngine: THelpChatEngine;
begin
  Result := nil;
  FEnginesLock.Enter;
  try
    for LEngine in FProfileEngines.Values do
      Result := Result + [LEngine.Settings.Profile];
  finally
    FEnginesLock.Leave;
  end;
  TArray.Sort<string>(Result);
end;

function THelpChatRemoteServer.SessionByToken(const AToken: string): THelpChatServerSession;
begin
  Result := nil;
  if AToken = '' then
    Exit;
  FLock.Enter;
  try
    FSessions.TryGetValue(AToken, Result);
  finally
    FLock.Leave;
  end;
end;

function THelpChatRemoteServer.OpenSession(ARequestInfo: TIdHTTPRequestInfo;
  out AJson: string; out AError: string): Boolean;
var
  LBody, LAppKey, LUserId, LUserToken, LId, LToken, LKey: string;
  LProfile, LProfileUsed: string;
  LAllowed: Boolean;
  LSession: THelpChatServerSession;
  LEngine: THelpChatEngine;
  LRoot: TJSONObject;
begin
  AJson := '';
  AError := '';
  LBody := ARequestInfo.FormParams;
  LAppKey := ARequestInfo.RawHeaders.Values[HELPCHAT_KEY_HEADER];
  if LAppKey = '' then
    LAppKey := FormField(LBody, 'appKey');
  if not CheckAppKey(LAppKey) then
  begin
    AError := 'unknown application key';
    Exit(False);
  end;

  LUserId := Trim(FormField(LBody, 'user'));
  LUserToken := FormField(LBody, 'userToken');
  // Two secrets on purpose: the id is what the log and the conversation key
  // of an anonymous session show, the token is what opens the session and is
  // never written anywhere.
  LId := NewSecret;
  LToken := NewSecret;
  if LUserId <> '' then
    LKey := HELPCHAT_KEY_USER_PREFIX + LUserId
  else
    LKey := HELPCHAT_KEY_SESSION_PREFIX + LId;

  // The application decides who may speak and on which conversation.
  LAllowed := True;
  if Assigned(FOnAuthenticate) then
    FOnAuthenticate(Self, LAppKey, LUserId, LUserToken, LAllowed, LKey);
  if not LAllowed or (LKey = '') then
  begin
    AError := 'not authorized';
    Exit(False);
  end;

  // The assistant this client is: the engine of its profile, created the
  // first time. Outside the lock of the sessions - it may load an index.
  LProfile := Trim(FormField(LBody, 'profile'));
  try
    LEngine := EngineForProfile(LProfile, LProfileUsed);
  except
    on E: Exception do
    begin
      Log('profile %s cannot start: %s', [LProfile, E.Message]);
      AError := 'profile not available';
      Exit(False);
    end;
  end;

  FLock.Enter;
  try
    if (FMaxSessions > 0) and (FSessions.Count >= FMaxSessions) then
    begin
      AError := 'too many sessions';
      Exit(False);
    end;
    // Nobody else is in this conversation, so what is in memory for it was
    // left by a request that was still running when its last session ended:
    // the conversation is the one that was saved then, not that leftover -
    // which would keep the file from being read and then replace it.
    if (LEngine.Store.Count(LKey) > 0) and not KeyInUse(LEngine, LKey, '') then
      LEngine.Clear(LKey);
    LoadConversation(LEngine, LProfileUsed, LKey);
    // The default engine stays nil in the session: EngineOf finds it.
    if LProfileUsed <> '' then
      LSession := THelpChatServerSession.Create(LId, LToken, LUserId, LKey, LEngine,
        LProfileUsed)
    else
      LSession := THelpChatServerSession.Create(LId, LToken, LUserId, LKey);
    // Where this client listens for what its page asks of it.
    LSession.SetUiEndpoint(FormField(LBody, 'uiBase'), FormField(LBody, 'uiToken'));
    // A client that prints takes the document through its host channel: the
    // page is what tells it, so without one nobody would.
    LSession.SetClientPrints((FormField(LBody, HELPCHAT_SESSION_FIELD_PDF) = '1') and
      (FormField(LBody, 'uiBase') <> ''));
    LSession.SetThemeCss(FormField(LBody, 'themeCss'));
    LSession.SetAssistant(FormField(LBody, 'assistantName'),
      FormField(LBody, 'assistantIcon'));
    // A layout the panel could not work with is not taken: the client gets
    // the built-in one, as with POST /api/template.
    if THelpChatPanel.TemplateError(FormField(LBody, 'panelTemplate')) = '' then
      LSession.SetPanelTemplate(FormField(LBody, 'panelTemplate'));
    // The model and the language this user picked last time.
    LoadSessionChoice(LSession);
    FSessions.Add(LToken, LSession);
  finally
    FLock.Leave;
  end;

  LRoot := TJSONObject.Create;
  try
    LRoot.AddPair('session', LId);
    LRoot.AddPair('token', LToken);
    LRoot.AddPair('pollMs', TJSONNumber.Create(PollIntervalMs));
    LRoot.AddPair('maxPolls', TJSONNumber.Create(MaxPolls));
    // The language its page will be rendered in, whatever the client is
    // configured with: the one its user picked last, else the engine's.
    LRoot.AddPair('lang', HelpChatLanguageCode(SessionLanguage(LSession, LEngine)));
    // The profile the server answers with: empty when the one asked for is
    // not among its own, and the default assistant answers.
    LRoot.AddPair('profile', LProfileUsed);
    AJson := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
  // The host channel is worth logging: without it nothing the page asks of
  // its host arrives (Escape closes nothing), and that is the first thing
  // anyone will ask about.
  if LProfileUsed <> '' then
    LKey := LKey + ', profile ' + LProfileUsed
  else if LProfile <> '' then
    LKey := LKey + ', profile ' + LProfile + ' not configured: default';
  if LSession.UiBase <> '' then
    Log('session %s opened (user "%s", conversation %s, host channel %s)',
      [LId, LUserId, LKey, LSession.UiBase])
  else
    Log('session %s opened (user "%s", conversation %s, no host channel)',
      [LId, LUserId, LKey]);
  Result := True;
end;

procedure THelpChatRemoteServer.CloseSession(const AToken: string);
var
  LSession: THelpChatServerSession;
  LId: string;
begin
  FLock.Enter;
  try
    if not FSessions.TryGetValue(AToken, LSession) then
      Exit;
    LId := LSession.Id;
    Retire(AToken);                // a request may still be using it
    ReleaseConversation(LSession, AToken);
    PurgeRetired(False);
  finally
    FLock.Leave;
  end;
  Log('session %s closed', [LId]);
end;

procedure THelpChatRemoteServer.Sweep;
var
  LPair: TPair<string, THelpChatServerSession>;
  LDead: TArray<string>;
  LSessions: TArray<THelpChatServerSession>;
  LLimit: TDateTime;
  I: Integer;
begin
  FLock.Enter;
  try
    PurgeRetired(False);
  finally
    FLock.Leave;
  end;
  if FIdleSeconds <= 0 then
    Exit;
  LLimit := IncSecond(Now, -FIdleSeconds);
  FLock.Enter;
  try
    // Collected first and removed after: a dictionary cannot lose entries
    // while it is being enumerated. A retired session stays alive, so it can
    // still tell its conversation and its engine.
    SetLength(LDead, 0);
    SetLength(LSessions, 0);
    for LPair in FSessions do
      if LPair.Value.LastAccess < LLimit then
      begin
        LDead := LDead + [LPair.Key];
        LSessions := LSessions + [LPair.Value];
      end;
    for I := 0 to High(LDead) do
    begin
      Retire(LDead[I]);
      ReleaseConversation(LSessions[I], LDead[I]);
    end;
  finally
    FLock.Leave;
  end;
  if Length(LDead) > 0 then
    Log('%d idle session(s) expired', [Length(LDead)]);
end;

function THelpChatRemoteServer.AcceptsClientActions: Boolean;
begin
  Result := FClientActions;
end;

function THelpChatRemoteServer.HasPdfHost(const ASession: THelpChatServerSession): Boolean;
begin
  Result := ASession.ClientPrints;
end;

function THelpChatRemoteServer.HandlePdfRequest(const ASession: THelpChatServerSession;
  const AKind, AId: string): Boolean;
var
  LDoc: THelpChatPrintableDoc;
begin
  Result := BuildPdfDoc(ASession, AKind, AId, LDoc);
  if Result then
    ASession.SetPendingPdf(LDoc);
end;

function THelpChatRemoteServer.CanSelectModel(const AEngine: THelpChatEngine): Boolean;
begin
  Result := AEngine.CanSelectModel;
end;

function THelpChatRemoteServer.CanSelectLanguage(const AEngine: THelpChatEngine): Boolean;
begin
  Result := AEngine.CanSelectLanguage;
end;

function THelpChatRemoteServer.ChoosesPerSession: Boolean;
begin
  Result := True;
end;

function THelpChatRemoteServer.ChoiceStorage: IHelpChatStorage;
begin
  if Assigned(FStorageProvider) and FStorageProvider.Handles(hskState) then
    Exit(FStorageProvider);
  if FStorage <> hssDisk then
    Exit(nil);
  Result := THelpChatFileStorage.Create(
    function(const AKind: THelpChatStorageKind; const AProfile, AKey: string): string
    begin
      // Not .json: nothing that reads the conversations of the folder may
      // take it for one.
      Result := TPath.ChangeExtension(ConversationFile(AProfile, AKey), '.state');
    end, [hskState]);
end;

procedure THelpChatRemoteServer.SessionChoiceChanged(const ASession: THelpChatServerSession);
var
  LStorage: IHelpChatStorage;
  LRoot: TJSONObject;
  LLanguage: THelpChatLanguage;
begin
  // An anonymous conversation is nobody's to come back to.
  if ASession.ConversationKey = HELPCHAT_KEY_SESSION_PREFIX + ASession.Id then
    Exit;
  try
    LStorage := ChoiceStorage;
    if not Assigned(LStorage) then
      Exit;
    LRoot := TJSONObject.Create;
    try
      if ASession.GetModelName <> '' then
        LRoot.AddPair('Model', ASession.GetModelName);
      LLanguage := ASession.GetLanguage;
      if LLanguage <> hclAuto then
        LRoot.AddPair('Language', HelpChatLanguageCode(LLanguage));
      LStorage.Write(hskState, ASession.Profile, ASession.ConversationKey, LRoot.ToJSON);
    finally
      LRoot.Free;
    end;
  except
    on E: Exception do
      Log('The choice of session %s was not saved: %s: %s',
        [ASession.Id, E.ClassName, E.Message]);
  end;
end;

procedure THelpChatRemoteServer.LoadSessionChoice(const ASession: THelpChatServerSession);
var
  LStorage: IHelpChatStorage;
  LText: string;
  LValue: TJSONValue;
  LLanguage: THelpChatLanguage;
begin
  if ASession.ConversationKey = HELPCHAT_KEY_SESSION_PREFIX + ASession.Id then
    Exit;
  try
    LStorage := ChoiceStorage;
    if not Assigned(LStorage) or
       not LStorage.Read(hskState, ASession.Profile, ASession.ConversationKey, LText) then
      Exit;
    LValue := TJSONObject.ParseJSONValue(LText);
    try
      if not (LValue is TJSONObject) then
        Exit;
      // Checked when read: a model or a language the engine no longer offers
      // is the engine's again (SessionModel, SessionLanguage).
      ASession.SetModelName(TJSONObject(LValue).GetValue<string>('Model', ''));
      if HelpChatLanguageFromCode(TJSONObject(LValue).GetValue<string>('Language', ''),
           LLanguage) then
        ASession.SetLanguage(LLanguage);
    finally
      LValue.Free;
    end;
  except
    on E: Exception do
      Log('The choice of session %s was not read: %s: %s',
        [ASession.Id, E.ClassName, E.Message]);
  end;
end;

function THelpChatRemoteServer.HandleUiCommand(const ASession: THelpChatServerSession;
  const ACommand: string): Boolean;
begin
  // The window to close is on the client machine: its own host channel takes
  // these. Reaching the server means the client has no channel — nothing to do.
  Result := False;
end;

function THelpChatRemoteServer.HandleRoute(const ADocument: string;
  ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo): Boolean;
var
  LJson, LError, LProfile: string;
  LRoot: TJSONObject;
  LProfiles: TJSONArray;
  LErrorJson: TJSONString;
begin
  Result := True;
  if (ADocument = HELPCHAT_SESSION_PATH) and (ARequestInfo.CommandType = hcPOST) then
  begin
    if OpenSession(ARequestInfo, LJson, LError) then
      WriteJson(AResponseInfo, LJson)
    else
    begin
      Log('session refused: %s', [LError]);
      if LError = 'too many sessions' then
        AResponseInfo.ResponseNo := 503
      else
        AResponseInfo.ResponseNo := 403;
      LErrorJson := TJSONString.Create(LError);
      try
        WriteJson(AResponseInfo, Format('{"error":%s}', [LErrorJson.ToJSON]));
      finally
        LErrorJson.Free;
      end;
    end;
  end

  else if (ADocument = HELPCHAT_SESSION_END_PATH) and (ARequestInfo.CommandType = hcPOST) then
  begin
    CloseSession(ARequestInfo.RawHeaders.Values[HELPCHAT_TOKEN_HEADER]);
    WriteJson(AResponseInfo, '{}');
  end

  else if (ADocument = '/health') and (ARequestInfo.CommandType = hcGET) then
  begin
    LRoot := TJSONObject.Create;
    try
      LRoot.AddPair('status', 'ok');
      LRoot.AddPair('version', HELPCHAT_VERSION);
      LRoot.AddPair('sessions', TJSONNumber.Create(SessionCount));
      LRoot.AddPair('provider', Engine.Settings.Provider);
      LRoot.AddPair('index', TJSONNumber.Create(Engine.DocIndex.Count));
      LProfiles := TJSONArray.Create;
      LRoot.AddPair('profiles', LProfiles);
      for LProfile in RunningProfiles do
        LProfiles.Add(LProfile);
      WriteJson(AResponseInfo, LRoot.ToJSON);
    finally
      LRoot.Free;
    end;
  end

  else
    Result := False;
end;

end.
