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
///  The HTTP side of HelpChat: an Indy server that serves the panel page and
///  the endpoints returning HTML fragments (never JSON): history, send, poll,
///  cancel, clear, plus context and theme from the native client and the host
///  commands of the page. Every API call carries a secret in
///  <c>X-HelpChat-Token</c> that identifies a <see cref="THelpChatServerSession" />,
///  and a session is one conversation of the engine.
///
///  <see cref="THelpChatLocalServer" /> is the desktop case: bound to 127.0.0.1
///  on a free port, one session for the whole process, and it is itself the
///  transport the component talks to. <see cref="HelpChatAI.Server.Remote" />
///  derives the multi-session server from the same base.
///
///  The request thread never waits on the model: <c>send</c> records the
///  question and returns the pending bubble, <c>poll</c> returns the growing
///  partial. The screen context comes from the native side, so it is never lost
///  the way it was in the original client-side design.
///
///  Since 1.7 an engine may be shared by the assistants of one profile, and
///  each of them has its own local server over it: its own port, its own
///  secret, its own session - and in that session what is of that panel
///  alone: the screen context, the colours, the name and the icon, the
///  enabled commands and the actions of its form, which the session hands to
///  the engine with every question and command. The sessions of one profile
///  share the conversation key, so two windows of one expert show the same
///  conversation; a page is told about a reply only while it polls for it,
///  so what was asked in one window appears in the other when its page next
///  loads the history. The model and the language are the engine's: changed
///  in one panel, they are changed for the profile.
///
///  The layer is written against <see cref="THelpChatEngine" /> and nothing
///  below it: it never sees a provider, the runner or the store. Every
///  endpoint is one call on the engine (or on <c>HelpChatAI.Commands</c>,
///  <c>HelpChatAI.Panel</c> for the page), which is the list of what a
///  different backend would have to answer to serve the same page.
/// </summary>
unit HelpChatAI.Server;

{$I HelpChatAI.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  IdHTTPServer,
  IdCustomHTTPServer,
  IdContext,
  IdHeaderList,
  HelpChatAI.Types,
  HelpChatAI.Messages,
  HelpChatAI.Theme,
  HelpChatAI.Engine,
  HelpChatAI.ChatHistory,
  HelpChatAI.Html,
  HelpChatAI.DocPages,
  HelpChatAI.Transport,
  HelpChatAI.Panel,
  HelpChatAI.Attachments,
  HelpChatAI.Commands,
  HelpChatAI.Actions,
  HelpChatAI.Provider;

const
  HELPCHAT_SERVER_HOST = '127.0.0.1';
  /// <summary>Ports tried, from a random start, when Port = 0.</summary>
  HELPCHAT_SERVER_PORT_MIN = 20000;
  HELPCHAT_SERVER_PORT_SPAN = 20000;
  HELPCHAT_SERVER_PORT_ATTEMPTS = 40;
  /// <summary>The largest body of a request that is not an attachment: a
  /// question, the context of a screen, a theme with the stylesheet of the
  /// application. A larger one is refused with 413 from its headers, before
  /// a byte of it is read - and before anybody is asked who they are.</summary>
  HELPCHAT_SERVER_MAX_BODY_BYTES = 1024 * 1024;
  /// <summary>How long a question waits for the main thread to build the
  /// context of this moment (<c>SetContextSource</c>): past it, the last
  /// context given is used. A main thread busy for longer is not a reason
  /// to hold the question.</summary>
  HELPCHAT_CONTEXT_WAIT_MS = 1500;
  /// <summary>What a request that carries an attachment may be larger than
  /// <c>Settings.Attachments.MaxSizeKB</c> by.</summary>
  HELPCHAT_SERVER_ATTACH_MARGIN_BYTES = 64 * 1024;
  /// <summary>The largest body of an attachment, in KB, when neither
  /// <c>MaxSizeKB</c> nor <c>MaxTotalKB</c> sets a limit: what a service
  /// takes in one request. A server always has one.</summary>
  HELPCHAT_SERVER_ATTACH_NOLIMIT_KB = 32 * 1024;

type
  /// <summary>
  ///  One conversation as the HTTP layer sees it: the secret its client sends,
  ///  the key of the conversation in the store, who owns it, the screen context
  ///  and the colours of that client. A desktop process has exactly one; a
  ///  server has one per connected client.
  /// </summary>
  THelpChatServerSession = class
  strict private
    FLock: TCriticalSection;
    FId: string;
    FToken: string;
    FUserId: string;
    FConversationKey: string;
    FUiBase: string;
    FUiToken: string;
    FContext: THelpChatContext;
    FThemeCss: string;
    FAssistantName: string;
    FAssistantIcon: string;
    FPanelTemplate: string;
    FEnabledCommands: THelpChatCommands;
    FActions: IHelpChatActionInvoker;
    FRelay: THelpChatActionRelay;
    FRelayRef: IHelpChatActionInvoker;
    FCreatedAt: TDateTime;
    FLastAccess: TDateTime;
    FEngine: THelpChatEngine;
    FProfile: string;
    FEnded: Boolean;
    FModelName: string;
    FLanguage: THelpChatLanguage;
    FClientPrints: Boolean;
    FPendingPdf: THelpChatPrintableDoc;
    FHasPendingPdf: Boolean;
    function GetLastAccess: TDateTime;
  public
    /// <summary>The session was closed or expired. It stays alive for the
    /// requests that found it a moment earlier, and those must not write
    /// into its conversation any more: it was saved and taken out of
    /// memory.</summary>
    procedure MarkEnded;
    /// <summary>True once <see cref="MarkEnded" /> was called.</summary>
    property Ended: Boolean read FEnded;
    /// <summary><c>AEngine</c> is the engine of the profile this session
    /// talks to, not owned; nil = the engine of the server. Both are fixed
    /// for the life of the session, so they need no lock.</summary>
    constructor Create(const AId, AToken, AUserId, AConversationKey: string;
      const AEngine: THelpChatEngine = nil; const AProfile: string = '');
    destructor Destroy; override;
    /// <summary>Marks the session as used now (idle expiry).</summary>
    procedure Touch;
    /// <summary>The screen the user of this panel is on: sent with every
    /// question until it changes. Thread-safe, like every setter and getter of
    /// the session - the component writes on the main thread, the requests
    /// read on theirs.</summary>
    procedure SetContext(const AContext: THelpChatContext);
    function GetContext: THelpChatContext;
    /// <summary>The colours of this client, as the CSS rule the page loads with.</summary>
    procedure SetThemeCss(const ACss: string);
    /// <summary>The CSS last given; empty = the page keeps its own
    /// colours.</summary>
    function GetThemeCss: string;
    /// <summary>What this client calls its assistant, and the icon it draws
    /// next to the name (a data: URI). Empty name = the localized default.</summary>
    procedure SetAssistant(const AName, AIcon: string);
    function GetAssistantName: string;
    function GetAssistantIcon: string;
    /// <summary>The layout of the panel of this client, what goes inside
    /// <c>&lt;body&gt;</c>; empty = the built-in one. The caller checks it
    /// (<c>THelpChatPanel.TemplateError</c>): the page is rendered with
    /// it as it is.</summary>
    procedure SetPanelTemplate(const AHtml: string);
    function GetPanelTemplate: string;
    /// <summary>The slash commands this session accepts: <c>/api/commands</c>
    /// lists them and <c>/api/command</c> answers 403 to the others. A new
    /// session has the defaults without <c>run</c>.</summary>
    procedure SetEnabledCommands(const ACommands: THelpChatCommands);
    function GetEnabledCommands: THelpChatCommands;
    /// <summary>The actions of the assistant this session is the panel of:
    /// they go with every question and command, so that an engine shared by
    /// several assistants runs the actions of the one that was asked. nil =
    /// those of the engine (<c>THelpChatEngine.Actions</c>: what a console
    /// server sets). A remote session gets the ones its client declared,
    /// <see cref="SetClientActions" />.</summary>
    procedure SetActions(const AActions: IHelpChatActionInvoker);
    function GetActions: IHelpChatActionInvoker;
    /// <summary>The actions a remote client declared for this session
    /// (<c>POST /api/actions</c>): they become the actions of the session,
    /// through a relay that sends each call back to the client, narrowed to
    /// <c>AAllowed</c> (empty = all). An empty declaration takes them away.
    /// False with the reason when the text cannot be read, or the session
    /// ended.</summary>
    function SetClientActions(const AToolsJson: string; const AAllowed: TArray<string>;
      out AError: string): Boolean;
    /// <summary>The relay of those actions; nil until a client declared
    /// some. It lives as long as the session.</summary>
    function ClientActions: THelpChatActionRelay;
    /// <summary>Where this client listens for the commands of its page, and with
    /// which secret; empty = the page talks to the server it came from.</summary>
    procedure SetUiEndpoint(const ABase, AToken: string);
    /// <summary>The client of this session prints the documents of its page
    /// itself: a remote client with a host channel says so when it opens the
    /// session, and <c>/api/pdf</c> then keeps the document here for it
    /// instead of answering 501.</summary>
    procedure SetClientPrints(const AValue: Boolean);
    function ClientPrints: Boolean;
    /// <summary>The document the page asked for, waiting for the client
    /// (<c>GET /api/pdf/pending</c>). One at a time: a newer request
    /// replaces it.</summary>
    procedure SetPendingPdf(const ADoc: THelpChatPrintableDoc);
    /// <summary>Hands it out once; False when there is none.</summary>
    function TakePendingPdf(out ADoc: THelpChatPrintableDoc): Boolean;
    /// <summary>The model this session picked, on a server where the choice
    /// is the session's (a remote one); empty = the engine's. Not checked
    /// here: whoever reads it asks the engine whether it still offers
    /// it.</summary>
    procedure SetModelName(const AName: string);
    function GetModelName: string;
    /// <summary>The language this session picked, likewise; <c>hclAuto</c> =
    /// the engine's.</summary>
    procedure SetLanguage(const ALanguage: THelpChatLanguage);
    function GetLanguage: THelpChatLanguage;
    /// <summary>Name of the session for a log: 'local' on the desktop, a
    /// generated one on a server.</summary>
    property Id: string read FId;
    /// <summary>The secret the page of this session sends with every call (and
    /// carries in its URL): whoever has it is this session.</summary>
    property Token: string read FToken;
    /// <summary>Who the conversation belongs to, when the client said so;
    /// empty on the desktop.</summary>
    property UserId: string read FUserId;
    /// <summary>The conversation of the engine this session reads and writes.
    /// The local sessions of the assistants that share an engine have the same
    /// key: one profile, one conversation.</summary>
    property ConversationKey: string read FConversationKey;
    /// <summary>Where the page posts its host commands when the host is not
    /// this server (the loopback channel of a remote client); empty =
    /// here.</summary>
    property UiBase: string read FUiBase;
    /// <summary>The secret of that channel.</summary>
    property UiToken: string read FUiToken;
    /// <summary>When the session was opened.</summary>
    property CreatedAt: TDateTime read FCreatedAt;
    /// <summary>When it was last used: what the idle expiry of a server looks
    /// at.</summary>
    property LastAccess: TDateTime read GetLastAccess;
    /// <summary>The engine that answers this session; nil = the server's
    /// own. A remote server has one engine per profile, and a session talks
    /// to the one of the profile its client named.</summary>
    property Engine: THelpChatEngine read FEngine;
    /// <summary>The profile of that engine, as the server knows it; empty =
    /// the default assistant.</summary>
    property Profile: string read FProfile;
  end;

  /// <summary>
  ///  The routing and the endpoints, shared by the local and the remote server.
  ///  A descendant only has to say how a token becomes a session.
  /// </summary>
  THelpChatHttpServerBase = class(TInterfacedObject)
  strict private
    FEngine: THelpChatEngine;
    FOwnsEngine: Boolean;
    FServer: TIdHTTPServer;
    FBindIP: string;
    FPort: Integer;
    FBoundPort: Integer;
    FPollIntervalMs: Integer;
    FMaxPolls: Integer;
    FMaxConnections: Integer;
    procedure HandleCommand(AContext: TIdContext; ARequestInfo: TIdHTTPRequestInfo;
      AResponseInfo: TIdHTTPResponseInfo);
    /// <summary>The headers of a request, before its body is read: a body
    /// longer than <c>MaxBodyBytes</c>, or one with no declared length, stops
    /// here.</summary>
    procedure HeadersAvailable(AContext: TIdContext; const AUri: string;
      AHeaders: TIdHeaderList; var VContinueProcessing: Boolean);
    /// <summary>What a request stopped by <c>HeadersAvailable</c> is
    /// answered: 413.</summary>
    procedure HeadersBlocked(AContext: TIdContext; AHeaders: TIdHeaderList;
      var VResponseNo: Integer; var VResponseText, VContentText: string);
    procedure HandleApi(const ADocument: string; const ASession: THelpChatServerSession;
      ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo);
    /// <summary>The entries of a command: name and outcome (llInfo), the
    /// arguments (llDetail), the answer (llDebug).</summary>
    procedure LogCommand(const AEngine: THelpChatEngine; const AKey, AName, AArgs,
      AOutcome: string; const AFromHost: Boolean; const AAnswer: string);
    /// <summary>Hands the engine the bytes of an upload and answers what the
    /// page needs to draw the chip - or the sentence that says why not.</summary>
    function AttachmentJson(const AEngine: THelpChatEngine; const AKey, AFileName: string;
      const AStream: TStream): string;
    /// <summary>The attachments of the conversation, as the page draws them.</summary>
    function AttachmentListJson(const AEngine: THelpChatEngine; const AKey: string): string;
  strict protected
    /// <summary>The engine that answers a session: its own (the engine of
    /// its profile, on a remote server), else the server's.</summary>
    function EngineOf(const ASession: THelpChatServerSession): THelpChatEngine;
    /// <summary>Closes the listener. Not virtual and idempotent: the destructor
    /// calls it, and a destructor must never dispatch to a descendant whose
    /// fields are already gone.</summary>
    procedure StopListening;
    /// <summary>Answers an HTML fragment, UTF-8, never cached. An empty one is
    /// a valid answer (an unknown poll id), which is why it is written as a
    /// stream.</summary>
    procedure WriteHtml(AResponseInfo: TIdHTTPResponseInfo; const AHtml: string);
    /// <summary>Answers JSON, UTF-8, never cached: the few endpoints the page
    /// reads as data (models, languages, commands, attachments).</summary>
    procedure WriteJson(AResponseInfo: TIdHTTPResponseInfo; const AJson: string);
    /// <summary>Answers a status with an empty body: 403 for a wrong secret or
    /// a thing this server does not allow, 404 for something that is not
    /// there, 501 for what only a host in the process can do.</summary>
    procedure WriteStatus(AResponseInfo: TIdHTTPResponseInfo; const ACode: Integer);
    /// <summary>The session a secret belongs to, or nil. Called for the page
    /// (secret in the query) and for every API call (secret in the header).</summary>
    function SessionByToken(const AToken: string): THelpChatServerSession; virtual; abstract;
    /// <summary>Configuration of the page served to a session.</summary>
    function PanelOptionsFor(const ASession: THelpChatServerSession): THelpChatPanelOptions; virtual;
    /// <summary>Routes of the descendant (session handling, health): True when
    /// the request was answered.</summary>
    function HandleRoute(const ADocument: string; ARequestInfo: TIdHTTPRequestInfo;
      AResponseInfo: TIdHTTPResponseInfo): Boolean; virtual;
    /// <summary>What the page asks of its host ('close'): True when delivered.
    /// Only a host that lives in this process can answer it.</summary>
    function HandleUiCommand(const ASession: THelpChatServerSession;
      const ACommand: string): Boolean; virtual;
    /// <summary>The document behind a /api/pdf request: one answer, the whole
    /// conversation or a page of the documentation folder. Without a
    /// stylesheet - the client puts its own on.</summary>
    function BuildPdfDoc(const ASession: THelpChatServerSession; const AKind, AId: string;
      out ADoc: THelpChatPrintableDoc): Boolean;
    /// <summary>Hands that document to whoever prints it: True when there is
    /// one to hand. The host in this process on a local server; on a remote
    /// one the session keeps it for its client.</summary>
    function HandlePdfRequest(const ASession: THelpChatServerSession;
      const AKind, AId: string): Boolean; virtual;
    /// <summary>True when somebody can print a document of ASession and ask
    /// the user where to put it: a host in this process, or the client of a
    /// remote session that said it prints.</summary>
    function HasPdfHost(const ASession: THelpChatServerSession): Boolean; virtual;
    /// <summary>Brings the context of ASession up to date just before a
    /// question is answered: nothing here, the host of a local server is
    /// asked (<c>SetContextSource</c>).</summary>
    procedure FreshenContext(const ASession: THelpChatServerSession); virtual;
    /// <summary>Whether a client may declare actions of its own to its
    /// session (<c>POST /api/actions</c>). False here: the host of a local
    /// server hands its broker over directly.</summary>
    function AcceptsClientActions: Boolean; virtual;
    /// <summary>The longest body the request for <c>AUri</c> may have:
    /// <c>HELPCHAT_SERVER_MAX_BODY_BYTES</c>, or the size of an attachment
    /// plus a margin for the endpoint that takes one.</summary>
    function MaxBodyBytes(const AUri: string): Int64; virtual;
    /// <summary>What a client is told when a request raised: the message of
    /// the exception here, where the client is the application itself. A
    /// server that answers strangers overrides it.</summary>
    function ErrorTextFor(const AError: Exception): string; virtual;
    /// <summary>Whether a client may switch the model in use: when the
    /// engine offers more than one, and the server is this user's own.</summary>
    function CanSelectModel(const AEngine: THelpChatEngine): Boolean; virtual;
    /// <summary>Whether a client may switch the language of the chat: when
    /// the engine offers more than one, and the server is this user's own.</summary>
    function CanSelectLanguage(const AEngine: THelpChatEngine): Boolean; virtual;
    /// <summary>Whether a command the session does not enable may still run
    /// when the page says the application asked for it (<c>host=1</c>): only
    /// a server inside the application's own process, whose page talks to
    /// nobody else.</summary>
    function HostMayRunAnyCommand: Boolean; virtual;
    /// <summary>The chat history of the conversation of ASession: the one of
    /// its engine here (the local server), the one the server keeps for its
    /// user on a remote server. <c>History</c> nil = none: the endpoints of
    /// the chats answer 405 and the page shows no button.</summary>
    function ChatsFor(const ASession: THelpChatServerSession): THelpChatChats; virtual;
    /// <summary>The chats as <see cref="HELPCHAT_API_CHATS" /> describes them.</summary>
    function ChatListJson(const AEngine: THelpChatEngine; const AChats: THelpChatChats;
      const ACleared: Boolean = False): string;
    /// <summary>The models of the engine, as the page builds its badge and its
    /// menu from them. The name of the method and of its endpoint
    /// (<c>/api/assistants</c>) are those of 1.6, kept because they are the
    /// contract with the page.</summary>
    function AssistantListJson(const AEngine: THelpChatEngine;
      const ASession: THelpChatServerSession): string;
    /// <summary>The list the page builds its flag and its menu from.</summary>
    function LanguageListJson(const AEngine: THelpChatEngine;
      const ASession: THelpChatServerSession): string;
    /// <summary>False here: a switch of model or language is the engine's,
    /// for every session of it, and the engine remembers it - a desktop has
    /// one user. True on a server whose sessions are of different users:
    /// the choice is then the session's, applied to the snapshot of each of
    /// its replies (<see cref="SessionModel" />,
    /// <see cref="SessionLanguage" />).</summary>
    function ChoosesPerSession: Boolean; virtual;
    /// <summary>A session changed its model or its language (only when
    /// <see cref="ChoosesPerSession" />): nothing here, a remote server
    /// remembers it for the user.</summary>
    procedure SessionChoiceChanged(const ASession: THelpChatServerSession); virtual;
    /// <summary>The model ASession picked, when the engine still offers it;
    /// empty = the engine's.</summary>
    function SessionModel(const ASession: THelpChatServerSession;
      const AEngine: THelpChatEngine): string;
    /// <summary>The language ASession is in: the one it picked, when the
    /// engine still offers it, else the engine's.</summary>
    function SessionLanguage(const ASession: THelpChatServerSession;
      const AEngine: THelpChatEngine): THelpChatLanguage;
    /// <summary>The Indy listener; nil while stopped.</summary>
    property Server: TIdHTTPServer read FServer;
    /// <summary>The connections served at once; 0 = no limit. Read at
    /// Start.</summary>
    property MaxConnections: Integer read FMaxConnections write FMaxConnections;
  public
    /// <summary>The engine is started on Start if needed; owned when AOwnsEngine.</summary>
    constructor Create(const AEngine: THelpChatEngine; const AOwnsEngine: Boolean = False); virtual;
    destructor Destroy; override;

    /// <summary>Starts the engine if needed and listens on
    /// <c>BindIP</c>:<c>Port</c> (a free port when 0). Raises
    /// <c>EHelpChatError</c> when nothing can be bound. Idempotent.</summary>
    procedure Start; virtual;
    /// <summary>Stops listening. The engine is left as it is: it may be
    /// shared, and it is not this server's to stop.</summary>
    procedure Stop; virtual;
    /// <summary>True while listening.</summary>
    function IsActive: Boolean;
    /// <summary>scheme://host:port the pages and the API live at.</summary>
    function GetPanelOrigin: string; virtual;

    /// <summary>Decodes an application/x-www-form-urlencoded body (UTF-8).</summary>
    class function FormField(const ABody, AName: string): string; static;
    /// <summary>A URL-safe random secret (a GUID without punctuation).</summary>
    class function NewSecret: string; static;

    /// <summary>The engine of the server: the one a session with no engine
    /// of its own is answered by (on a remote server, the default
    /// profile's).</summary>
    property Engine: THelpChatEngine read FEngine;
    /// <summary>Address to bind; 127.0.0.1 by default (a server opens it up).</summary>
    property BindIP: string read FBindIP write FBindIP;
    /// <summary>Port to listen on; 0 (default) picks a free one at Start.</summary>
    property Port: Integer read FPort write FPort;
    /// <summary>Port actually bound after Start.</summary>
    property BoundPort: Integer read FBoundPort;
    /// <summary>How often the page asks for a reply being written; written
    /// into the page when it is served.</summary>
    property PollIntervalMs: Integer read FPollIntervalMs write FPollIntervalMs;
    /// <summary>After how many polls the page gives up on a reply.</summary>
    property MaxPolls: Integer read FMaxPolls write FMaxPolls;
  end;

  /// <summary>
  ///  The desktop transport: the engine, the page and the API in the same
  ///  process, reachable only from 127.0.0.1 and only with the secret generated
  ///  at Start. One session, one conversation.
  /// </summary>
  THelpChatLocalServer = class(THelpChatHttpServerBase, IHelpChatTransport)
  strict private
    FSession: THelpChatServerSession;
    FLock: TCriticalSection;
    FTheme: THelpChatTheme;
    FContext: THelpChatContext;
    FAssistantName: string;
    FAssistantIcon: string;
    FPanelTemplate: string;
    FEnabledCommands: THelpChatCommands;
    FActions: IHelpChatActionInvoker;
    FOnUiCommand: THelpChatUiCommandEvent;
    FOnPdfRequest: THelpChatPdfRequestEvent;
    FContextSource: THelpChatContextSource;
    /// <summary>One per handler in force: a call queued for a handler that
    /// was replaced or taken away since - the component deactivated, or is
    /// gone - finds its token dead and does nothing.</summary>
    FUiLife, FPdfLife, FContextLife: IHelpChatLifeToken;
  strict protected
    function SessionByToken(const AToken: string): THelpChatServerSession; override;
    function HostMayRunAnyCommand: Boolean; override;
    function HandleUiCommand(const ASession: THelpChatServerSession;
      const ACommand: string): Boolean; override;
    function HandlePdfRequest(const ASession: THelpChatServerSession;
      const AKind, AId: string): Boolean; override;
    function HasPdfHost(const ASession: THelpChatServerSession): Boolean; override;
    procedure FreshenContext(const ASession: THelpChatServerSession); override;
  public
    constructor Create(const AEngine: THelpChatEngine; const AOwnsEngine: Boolean = False); override;
    destructor Destroy; override;

    // IHelpChatTransport: see the interface for the contract of each method.
    // Whatever is set before Start is kept here and given to the session
    // Start creates; afterwards it goes to the session as well.
    procedure Start; override;
    procedure Stop; override;
    function GetPanelUrl: string;
    procedure SetContext(const AContext: THelpChatContext);
    function GetContext: THelpChatContext;
    procedure SetTheme(const ATheme: THelpChatTheme);
    function GetTheme: THelpChatTheme;
    procedure SetAssistant(const AName, AIconDataUri: string);
    function GetAssistantName: string;
    function GetAssistantIcon: string;
    procedure SetPanelTemplate(const AHtml: string);
    function GetPanelTemplate: string;
    procedure SetEnabledCommands(const ACommands: THelpChatCommands);
    function GetEnabledCommands: THelpChatCommands;
    procedure SetActions(const AActions: IHelpChatActionInvoker);
    function GetActions: IHelpChatActionInvoker;
    function GetEngine: THelpChatEngine;
    procedure SetOnUiCommand(const AHandler: THelpChatUiCommandEvent);
    procedure SetOnPdfRequest(const AHandler: THelpChatPdfRequestEvent);
    procedure SetContextSource(const ASource: THelpChatContextSource);

    /// <summary>Secret required in the token header (generated at Start).</summary>
    function Token: string;
  end;

/// <summary>Binds AServer to AIP:APort, or scans a range from a random start
/// when APort is 0. Returns the bound port, 0 when nothing could be bound.</summary>
/// <summary>True when the two secrets are the same, in a time that does not
/// depend on where they first differ: what a server compares a key or a
/// token a client sent with. An empty one never matches.</summary>
function HelpChatSameSecret(const AGiven, AExpected: string): Boolean;

function HelpChatBindServer(const AServer: TIdHTTPServer; const AIP: string;
  const APort: Integer): Integer;

implementation

uses
  System.NetEncoding,
  System.StrUtils,
  System.JSON,
  System.DateUtils,
  HelpChatAI.Settings,
  HelpChatAI.Log,
  HelpChatAI.Icons,
  IdSocketHandle,
  IdGlobal;

function HelpChatSameSecret(const AGiven, AExpected: string): Boolean;
var
  I, LDiff: Integer;
begin
  if (AGiven = '') or (AExpected = '') then
    Exit(False);
  // Every character is looked at, whatever the first ones say: a comparison
  // that stops at the first difference tells, by how long it took, how much
  // of a guess was right.
  LDiff := Length(AGiven) xor Length(AExpected);
  for I := 1 to Length(AExpected) do
    if I <= Length(AGiven) then
      LDiff := LDiff or (Ord(AGiven[I]) xor Ord(AExpected[I]))
    else
      LDiff := LDiff or 1;
  Result := LDiff = 0;
end;

function HelpChatBindServer(const AServer: TIdHTTPServer; const AIP: string;
  const APort: Integer): Integer;

  function TryBind(const APortToTry: Integer): Boolean;
  var
    LBinding: TIdSocketHandle;
  begin
    AServer.Bindings.Clear;
    LBinding := AServer.Bindings.Add;
    LBinding.IP := AIP;
    LBinding.Port := APortToTry;
    try
      AServer.Active := True;
      Result := True;
    except
      AServer.Active := False;
      Result := False;
    end;
  end;

var
  I, LStart: Integer;
begin
  Result := 0;
  if APort > 0 then
  begin
    if TryBind(APort) then
      Result := AServer.Bindings[0].Port;
    Exit;
  end;
  Randomize;
  LStart := HELPCHAT_SERVER_PORT_MIN + Random(HELPCHAT_SERVER_PORT_SPAN);
  for I := 0 to HELPCHAT_SERVER_PORT_ATTEMPTS - 1 do
    if TryBind(LStart + I) then
      Exit(AServer.Bindings[0].Port);
end;

{ THelpChatServerSession }

constructor THelpChatServerSession.Create(const AId, AToken, AUserId, AConversationKey: string;
  const AEngine: THelpChatEngine; const AProfile: string);
begin
  // What a session of a remote server starts with (the local server gives
  // its one session the commands of the component): not run - a remote
  // client has no actions here - and not check, which prints the folders,
  // the files and the missing keys of the machine the server runs on to
  // whoever holds a session.
  FEnabledCommands := HELPCHAT_DEF_COMMANDS - [hccRun, hccCheck];
  inherited Create;
  FLock := TCriticalSection.Create;
  FId := AId;
  FToken := AToken;
  FUserId := AUserId;
  FConversationKey := AConversationKey;
  FEngine := AEngine;
  FProfile := AProfile;
  FCreatedAt := Now;
  FLastAccess := FCreatedAt;
  FLanguage := hclAuto;
end;

procedure THelpChatServerSession.SetModelName(const AName: string);
begin
  FLock.Enter;
  try
    FModelName := AName;
  finally
    FLock.Leave;
  end;
end;

function THelpChatServerSession.GetModelName: string;
begin
  FLock.Enter;
  try
    Result := FModelName;
  finally
    FLock.Leave;
  end;
end;

procedure THelpChatServerSession.SetLanguage(const ALanguage: THelpChatLanguage);
begin
  FLock.Enter;
  try
    FLanguage := ALanguage;
  finally
    FLock.Leave;
  end;
end;

function THelpChatServerSession.GetLanguage: THelpChatLanguage;
begin
  FLock.Enter;
  try
    Result := FLanguage;
  finally
    FLock.Leave;
  end;
end;

destructor THelpChatServerSession.Destroy;
begin
  FLock.Free;
  inherited;
end;

procedure THelpChatServerSession.MarkEnded;
var
  LRelay: THelpChatActionRelay;
begin
  FLock.Enter;
  try
    FEnded := True;
    LRelay := FRelay;
  finally
    FLock.Leave;
  end;
  // A reply still running must not wait for a client that left.
  if Assigned(LRelay) then
    LRelay.Close;
end;

function THelpChatServerSession.SetClientActions(const AToolsJson: string;
  const AAllowed: TArray<string>; out AError: string): Boolean;
var
  LRelay: THelpChatActionRelay;
  LRef: IHelpChatActionInvoker;
begin
  FLock.Enter;
  try
    if FEnded then
    begin
      AError := 'the session ended';
      Exit(False);
    end;
    if not Assigned(FRelay) then
    begin
      FRelay := THelpChatActionRelay.Create;
      FRelayRef := FRelay;
    end;
    LRelay := FRelay;
    LRef := FRelayRef;
  finally
    FLock.Leave;
  end;
  LRelay.Allowed := AAllowed;
  Result := LRelay.SetTools(AToolsJson, AError);
  if Result then
    if LRelay.HasActions then
      SetActions(LRef)
    else
      SetActions(nil);
end;

function THelpChatServerSession.ClientActions: THelpChatActionRelay;
begin
  FLock.Enter;
  try
    Result := FRelay;
  finally
    FLock.Leave;
  end;
end;

procedure THelpChatServerSession.Touch;
begin
  FLock.Enter;
  try
    FLastAccess := Now;
  finally
    FLock.Leave;
  end;
end;

function THelpChatServerSession.GetLastAccess: TDateTime;
begin
  FLock.Enter;
  try
    Result := FLastAccess;
  finally
    FLock.Leave;
  end;
end;

procedure THelpChatServerSession.SetContext(const AContext: THelpChatContext);
begin
  FLock.Enter;
  try
    FContext := AContext;
  finally
    FLock.Leave;
  end;
end;

function THelpChatServerSession.GetContext: THelpChatContext;
begin
  FLock.Enter;
  try
    Result := FContext;
  finally
    FLock.Leave;
  end;
end;

procedure THelpChatServerSession.SetThemeCss(const ACss: string);
begin
  FLock.Enter;
  try
    FThemeCss := ACss;
  finally
    FLock.Leave;
  end;
end;

function THelpChatServerSession.GetThemeCss: string;
begin
  FLock.Enter;
  try
    Result := FThemeCss;
  finally
    FLock.Leave;
  end;
end;

procedure THelpChatServerSession.SetAssistant(const AName, AIcon: string);
begin
  FLock.Enter;
  try
    FAssistantName := AName;
    FAssistantIcon := AIcon;
  finally
    FLock.Leave;
  end;
end;

function THelpChatServerSession.GetAssistantName: string;
begin
  FLock.Enter;
  try
    Result := FAssistantName;
  finally
    FLock.Leave;
  end;
end;

function THelpChatServerSession.GetAssistantIcon: string;
begin
  FLock.Enter;
  try
    Result := FAssistantIcon;
  finally
    FLock.Leave;
  end;
end;

procedure THelpChatServerSession.SetPanelTemplate(const AHtml: string);
begin
  FLock.Enter;
  try
    FPanelTemplate := AHtml;
  finally
    FLock.Leave;
  end;
end;

function THelpChatServerSession.GetPanelTemplate: string;
begin
  FLock.Enter;
  try
    Result := FPanelTemplate;
  finally
    FLock.Leave;
  end;
end;

procedure THelpChatServerSession.SetEnabledCommands(const ACommands: THelpChatCommands);
begin
  FLock.Enter;
  try
    FEnabledCommands := ACommands;
  finally
    FLock.Leave;
  end;
end;

function THelpChatServerSession.GetEnabledCommands: THelpChatCommands;
begin
  FLock.Enter;
  try
    Result := FEnabledCommands;
  finally
    FLock.Leave;
  end;
end;

procedure THelpChatServerSession.SetActions(const AActions: IHelpChatActionInvoker);
begin
  FLock.Enter;
  try
    FActions := AActions;
  finally
    FLock.Leave;
  end;
end;

function THelpChatServerSession.GetActions: IHelpChatActionInvoker;
begin
  FLock.Enter;
  try
    Result := FActions;
  finally
    FLock.Leave;
  end;
end;

procedure THelpChatServerSession.SetUiEndpoint(const ABase, AToken: string);
begin
  FLock.Enter;
  try
    FUiBase := ABase;
    FUiToken := AToken;
  finally
    FLock.Leave;
  end;
end;

procedure THelpChatServerSession.SetClientPrints(const AValue: Boolean);
begin
  FLock.Enter;
  try
    FClientPrints := AValue;
  finally
    FLock.Leave;
  end;
end;

function THelpChatServerSession.ClientPrints: Boolean;
begin
  FLock.Enter;
  try
    Result := FClientPrints;
  finally
    FLock.Leave;
  end;
end;

procedure THelpChatServerSession.SetPendingPdf(const ADoc: THelpChatPrintableDoc);
begin
  FLock.Enter;
  try
    FPendingPdf := ADoc;
    FHasPendingPdf := True;
  finally
    FLock.Leave;
  end;
end;

function THelpChatServerSession.TakePendingPdf(out ADoc: THelpChatPrintableDoc): Boolean;
begin
  FLock.Enter;
  try
    Result := FHasPendingPdf;
    ADoc := FPendingPdf;
    FPendingPdf := Default(THelpChatPrintableDoc);
    FHasPendingPdf := False;
  finally
    FLock.Leave;
  end;
end;

{ THelpChatHttpServerBase }

constructor THelpChatHttpServerBase.Create(const AEngine: THelpChatEngine;
  const AOwnsEngine: Boolean);
begin
  inherited Create;
  FEngine := AEngine;
  FOwnsEngine := AOwnsEngine;
  FBindIP := HELPCHAT_SERVER_HOST;
  FPollIntervalMs := HELPCHAT_DEF_POLL_MS;
  FMaxPolls := HELPCHAT_DEF_MAX_POLLS;
end;

destructor THelpChatHttpServerBase.Destroy;
begin
  StopListening;
  if FOwnsEngine then
    FEngine.Free;
  inherited;
end;

class function THelpChatHttpServerBase.NewSecret: string;
var
  LGuid: TGUID;
begin
  CreateGUID(LGuid);
  Result := GUIDToString(LGuid).Trim(['{', '}']).Replace('-', '').ToLower;
end;

procedure THelpChatHttpServerBase.Start;
begin
  if IsActive then
    Exit;
  if not Assigned(FEngine) then
    raise EHelpChatError.Create('HelpChat server: no engine');
  FEngine.Start;

  FServer := TIdHTTPServer.Create(nil);
  FServer.ServerSoftware := 'HelpChat/' + HELPCHAT_VERSION;
  FServer.KeepAlive := True;
  FServer.ParseParams := False; // the body is decoded by hand, UTF-8 safe
  FServer.OnCommandGet := HandleCommand;
  FServer.OnCommandOther := HandleCommand;
  FServer.OnHeadersAvailable := HeadersAvailable;
  FServer.OnHeadersBlocked := HeadersBlocked;
  if FMaxConnections > 0 then
    FServer.MaxConnections := FMaxConnections;

  FBoundPort := HelpChatBindServer(FServer, FBindIP, FPort);
  if FBoundPort = 0 then
  begin
    FreeAndNil(FServer);
    if FPort > 0 then
      raise EHelpChatError.CreateFmt('HelpChat server: cannot listen on %s:%d', [FBindIP, FPort]);
    raise EHelpChatError.Create('HelpChat server: no free port found');
  end;
end;

procedure THelpChatHttpServerBase.Stop;
begin
  StopListening;
end;

function THelpChatHttpServerBase.MaxBodyBytes(const AUri: string): Int64;
var
  LPath: string;
  P: Integer;
  LMaxKB: Int64;
begin
  LPath := AUri;
  P := LPath.IndexOf('?');
  if P >= 0 then
    LPath := LPath.Substring(0, P);
  if SameText(LPath, HELPCHAT_API_ATTACH) and Assigned(FEngine) then
  begin
    // MaxSizeKB 0 is "no limit" for the engine, not for a server: the body
    // may then be as large as a whole conversation, or as a request of a
    // service at most.
    LMaxKB := FEngine.Settings.Attachments.MaxSizeKB;
    if LMaxKB <= 0 then
      LMaxKB := FEngine.Settings.Attachments.MaxTotalKB;
    if LMaxKB <= 0 then
      LMaxKB := HELPCHAT_SERVER_ATTACH_NOLIMIT_KB;
    Result := LMaxKB * 1024 + HELPCHAT_SERVER_ATTACH_MARGIN_BYTES;
  end
  else
    Result := HELPCHAT_SERVER_MAX_BODY_BYTES;
end;

function THelpChatHttpServerBase.ErrorTextFor(const AError: Exception): string;
begin
  Result := AError.Message;
end;

procedure THelpChatHttpServerBase.HeadersAvailable(AContext: TIdContext; const AUri: string;
  AHeaders: TIdHeaderList; var VContinueProcessing: Boolean);
var
  LLength: Int64;
begin
  // Indy reads the whole body into memory before the request reaches
  // HandleCommand - before the key or the token is looked at. The length
  // the client declares is the only thing known here, so a body that
  // declares none (chunked) is refused too: the page and the transports of
  // the library always declare it.
  if AHeaders.Values['Transfer-Encoding'] <> '' then
  begin
    VContinueProcessing := False;
    Exit;
  end;
  LLength := StrToInt64Def(Trim(AHeaders.Values['Content-Length']), 0);
  if (LLength < 0) or (LLength > MaxBodyBytes(AUri)) then
    VContinueProcessing := False;
end;

procedure THelpChatHttpServerBase.HeadersBlocked(AContext: TIdContext; AHeaders: TIdHeaderList;
  var VResponseNo: Integer; var VResponseText, VContentText: string);
begin
  VResponseNo := 413;
  VResponseText := 'Payload Too Large';
  VContentText := '';
end;

procedure THelpChatHttpServerBase.StopListening;
begin
  if Assigned(FServer) then
  begin
    try
      FServer.Active := False;
    except
      // Closing must never fail loudly.
    end;
    FreeAndNil(FServer);
  end;
  FBoundPort := 0;
end;

function THelpChatHttpServerBase.IsActive: Boolean;
begin
  Result := Assigned(FServer) and FServer.Active;
end;

function THelpChatHttpServerBase.GetPanelOrigin: string;
begin
  if IsActive then
    Result := Format('http://%s:%d', [FBindIP, FBoundPort])
  else
    Result := '';
end;

class function THelpChatHttpServerBase.FormField(const ABody, AName: string): string;
var
  LPair: string;
  P: Integer;
begin
  Result := '';
  for LPair in ABody.Split(['&']) do
  begin
    P := LPair.IndexOf('=');
    if P < 0 then
      Continue;
    if SameText(TNetEncoding.URL.Decode(LPair.Substring(0, P)), AName) then
      // '+' is a space in form encoding; a literal plus arrives as %2B.
      Exit(TNetEncoding.URL.Decode(LPair.Substring(P + 1).Replace('+', ' ')));
  end;
end;

procedure THelpChatHttpServerBase.WriteHtml(AResponseInfo: TIdHTTPResponseInfo; const AHtml: string);
begin
  AResponseInfo.ContentType := 'text/html';
  AResponseInfo.CharSet := 'utf-8';
  AResponseInfo.CacheControl := 'no-store';
  // A stream, not ContentText: with an empty ContentText Indy writes a default
  // "200 OK" HTML body, while an empty reply is part of the contract (unknown
  // poll id, empty message).
  AResponseInfo.ContentStream := TStringStream.Create(AHtml, TEncoding.UTF8);
  AResponseInfo.FreeContentStream := True;
end;

procedure THelpChatHttpServerBase.WriteJson(AResponseInfo: TIdHTTPResponseInfo; const AJson: string);
begin
  AResponseInfo.ContentType := 'application/json';
  AResponseInfo.CharSet := 'utf-8';
  AResponseInfo.CacheControl := 'no-store';
  AResponseInfo.ContentStream := TStringStream.Create(AJson, TEncoding.UTF8);
  AResponseInfo.FreeContentStream := True;
end;

procedure THelpChatHttpServerBase.WriteStatus(AResponseInfo: TIdHTTPResponseInfo; const ACode: Integer);
begin
  AResponseInfo.ResponseNo := ACode;
  WriteHtml(AResponseInfo, '');
end;

/// <summary>One attachment as the page wants it. Owned by the caller.</summary>
function AttachmentObject(const AAttachment: THelpChatAttachment): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('id', AAttachment.Id);
  Result.AddPair('name', AAttachment.FileName);
  Result.AddPair('ext', AAttachment.Extension);
  Result.AddPair('size', TJSONNumber.Create(AAttachment.OriginalSize));
  Result.AddPair('sizeText', HelpChatFormatSize(AAttachment.OriginalSize));
end;

function THelpChatHttpServerBase.AttachmentListJson(const AEngine: THelpChatEngine;
  const AKey: string): string;
var
  LRoot: TJSONObject;
  LItems: TJSONArray;
  LAttachment: THelpChatAttachment;
begin
  LRoot := TJSONObject.Create;
  try
    LItems := TJSONArray.Create;
    LRoot.AddPair('items', LItems);
    for LAttachment in AEngine.Attachments.ItemsOf(AKey) do
      LItems.AddElement(AttachmentObject(LAttachment));
    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

function THelpChatHttpServerBase.AttachmentJson(const AEngine: THelpChatEngine;
  const AKey, AFileName: string; const AStream: TStream): string;
var
  LRoot: TJSONObject;
  LData: TBytes;
  LAttachment: THelpChatAttachment;
  LError: string;
begin
  LData := nil;
  if Assigned(AStream) and (AStream.Size > 0) then
  begin
    AStream.Position := 0;
    SetLength(LData, AStream.Size);
    AStream.ReadBuffer(LData[0], Length(LData));
  end;

  if AEngine.AddAttachment(AKey, AFileName, LData, LAttachment, LError) then
  begin
    LRoot := AttachmentObject(LAttachment);
    try
      Result := LRoot.ToJSON;
    finally
      LRoot.Free;
    end;
    Exit;
  end;

  LRoot := TJSONObject.Create;
  try
    if LError = '' then       // attachments are off: the page should not have asked
      LError := HelpChatMsg(hcmAttachFailed, AEngine.ActiveLanguage);
    LRoot.AddPair('error', LError);
    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

function THelpChatHttpServerBase.EngineOf(
  const ASession: THelpChatServerSession): THelpChatEngine;
begin
  Result := nil;
  if Assigned(ASession) then
    Result := ASession.Engine;
  if not Assigned(Result) then
    Result := FEngine;
end;

function THelpChatHttpServerBase.ChoosesPerSession: Boolean;
begin
  Result := False;
end;

procedure THelpChatHttpServerBase.SessionChoiceChanged(const ASession: THelpChatServerSession);
begin
  // Nothing to remember here.
end;

function THelpChatHttpServerBase.SessionModel(const ASession: THelpChatServerSession;
  const AEngine: THelpChatEngine): string;
var
  LName: string;
  LInfo: THelpChatModelInfo;
begin
  Result := '';
  if not ChoosesPerSession or not Assigned(ASession) or not Assigned(AEngine) then
    Exit;
  LName := ASession.GetModelName;
  if LName = '' then
    Exit;
  // A model the configuration dropped, or that lost its key, since the
  // user picked it: the engine's again.
  for LInfo in AEngine.Models do
    if SameText(LInfo.Name, LName) then
      Exit(LInfo.Name);
end;

function LanguageOffered(const AEngine: THelpChatEngine;
  const ALanguage: THelpChatLanguage): Boolean;
var
  L: THelpChatLanguage;
begin
  Result := False;
  for L in AEngine.Languages do
    if L = ALanguage then
      Exit(True);
end;

function THelpChatHttpServerBase.SessionLanguage(const ASession: THelpChatServerSession;
  const AEngine: THelpChatEngine): THelpChatLanguage;
var
  LPicked: THelpChatLanguage;
begin
  Result := AEngine.ActiveLanguage;
  if not ChoosesPerSession or not Assigned(ASession) then
    Exit;
  // A language the configuration no longer offers: the engine's again.
  LPicked := ASession.GetLanguage;
  if (LPicked <> hclAuto) and LanguageOffered(AEngine, LPicked) then
    Result := LPicked;
end;

function THelpChatHttpServerBase.PanelOptionsFor(
  const ASession: THelpChatServerSession): THelpChatPanelOptions;
var
  LEngine: THelpChatEngine;
begin
  LEngine := EngineOf(ASession);
  Result := THelpChatPanelOptions.Default;
  Result.Token := ASession.Token;
  Result.Language := SessionLanguage(ASession, LEngine);
  Result.PollIntervalMs := FPollIntervalMs;
  Result.MaxPolls := FMaxPolls;
  Result.ThemeCss := ASession.GetThemeCss;
  Result.UiBase := ASession.UiBase;
  Result.UiToken := ASession.UiToken;
  Result.HostCommands := True;
  Result.DocsAvailable := Assigned(LEngine.DocPages);
  Result.DocBaseUrl := LEngine.Settings.DocBaseUrl;
  Result.AssistantName := ASession.GetAssistantName;
  Result.AssistantIcon := ASession.GetAssistantIcon;
  Result.BodyTemplate := ASession.GetPanelTemplate;
  // The clip is offered only when both halves agree: the application allows
  // attachments and the provider of the model in use can actually read one.
  Result.AttachmentsEnabled := LEngine.Settings.Attachments.Enabled and
    THelpChatProviderRegistry.SupportsDocuments(LEngine.Settings.Provider);
  Result.AttachMaxKB := LEngine.Settings.Attachments.MaxSizeKB;
  Result.AttachAccept := HelpChatAcceptedExtensions;
  Result.PdfEnabled := LEngine.Settings.Pdf.Enabled;
  Result.ChatsAvailable := ChatsFor(ASession).Available;
  Result.ChatTitle := LEngine.Settings.ShowChatTitle;
end;

function THelpChatHttpServerBase.ChatsFor(
  const ASession: THelpChatServerSession): THelpChatChats;
begin
  Result := EngineOf(ASession).ChatsOf(ASession.ConversationKey);
end;

function THelpChatHttpServerBase.ChatListJson(const AEngine: THelpChatEngine;
  const AChats: THelpChatChats; const ACleared: Boolean): string;
var
  LRoot, LItem: TJSONObject;
  LItems: TJSONArray;
  LInfo: THelpChatChatInfo;
  LCurrent: string;
begin
  LRoot := TJSONObject.Create;
  try
    LItems := TJSONArray.Create;
    LCurrent := '';
    for LInfo in AEngine.ChatList(AChats) do
    begin
      LItem := TJSONObject.Create;
      LItem.AddPair('id', LInfo.Id);
      LItem.AddPair('title', LInfo.Title);
      LItem.AddPair('updated', DateToISO8601(LInfo.Updated, False));
      LItem.AddPair('pinned', TJSONBool.Create(LInfo.Pinned));
      LItem.AddPair('current', TJSONBool.Create(LInfo.Current));
      if LInfo.Current then
        LCurrent := LInfo.Id;
      LItems.Add(LItem);
    end;
    LRoot.AddPair('title', AEngine.ChatTitle(AChats));
    LRoot.AddPair('current', LCurrent);
    if ACleared then
      LRoot.AddPair('cleared', TJSONBool.Create(True));
    LRoot.AddPair('items', LItems);
    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

function THelpChatHttpServerBase.HandleRoute(const ADocument: string;
  ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo): Boolean;
begin
  Result := False;
end;

function THelpChatHttpServerBase.HandleUiCommand(const ASession: THelpChatServerSession;
  const ACommand: string): Boolean;
begin
  Result := False;
end;

procedure THelpChatHttpServerBase.HandleCommand(AContext: TIdContext;
  ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo);
var
  LDocument: string;
  LSession: THelpChatServerSession;
begin
  LDocument := ARequestInfo.Document;
  AResponseInfo.CustomHeaders.Values['X-Content-Type-Options'] := 'nosniff';
  try
    // Routes of the descendant first (session handling on a server).
    if HandleRoute(LDocument, ARequestInfo, AResponseInfo) then
      Exit;

    if (LDocument = '/') or (LDocument = '') then
    begin
      // The page itself: only with the secret in the URL (the WebView has it).
      // ParseParams is off, so the query string is decoded by hand.
      LSession := SessionByToken(FormField(ARequestInfo.QueryParams, HELPCHAT_TOKEN_QUERY));
      if LSession = nil then
      begin
        WriteStatus(AResponseInfo, 404);
        Exit;
      end;
      LSession.Touch;
      WriteHtml(AResponseInfo, THelpChatPanel.RenderPage(PanelOptionsFor(LSession)));
    end
    else if LDocument.StartsWith(HELPCHAT_API_PREFIX) then
    begin
      LSession := SessionByToken(ARequestInfo.RawHeaders.Values[HELPCHAT_TOKEN_HEADER]);
      if LSession = nil then
      begin
        WriteStatus(AResponseInfo, 403);
        Exit;
      end;
      LSession.Touch;
      HandleApi(LDocument, LSession, ARequestInfo, AResponseInfo);
    end
    else
      WriteStatus(AResponseInfo, 404);
  except
    on E: Exception do
    begin
      AResponseInfo.ResponseNo := 500;
      WriteHtml(AResponseInfo, HelpChatTextToHtml(ErrorTextFor(E)));
    end;
  end;
end;

function THelpChatHttpServerBase.BuildPdfDoc(const ASession: THelpChatServerSession;
  const AKind, AId: string; out ADoc: THelpChatPrintableDoc): Boolean;
var
  LEngine: THelpChatEngine;
  LKey: string;
  LLanguage: THelpChatLanguage;
  LMessage: THelpChatMessage;
  LPage: THelpChatRenderedDoc;
begin
  ADoc := Default(THelpChatPrintableDoc);
  LEngine := EngineOf(ASession);
  LKey := ASession.ConversationKey;
  // The language the user reads: the session's on a remote server.
  LLanguage := SessionLanguage(ASession, LEngine);
  ADoc.LangCode := HelpChatLanguageCode(LLanguage);
  if SameText(AKind, HELPCHAT_PDF_KIND_ANSWER) then
  begin
    if not LEngine.TryGetMessage(LKey, AId, LMessage) or not LMessage.IsCompleted or
       (LMessage.Content.Trim = '') then
      Exit(False);
    ADoc := HelpChatMarkdownDocument(HelpChatMsg(hcmPdfAnswerTitle, LLanguage),
      LMessage.Content, '');
  end
  else if SameText(AKind, HELPCHAT_PDF_KIND_CONVERSATION) then
  begin
    ADoc := HelpChatConversationDocument(
      HelpChatMsg(hcmPdfConversationTitle, LLanguage), LEngine.Messages(LKey), '',
      HelpChatMsg(hcmPdfUser, LLanguage), HelpChatMsg(hcmPdfAssistant, LLanguage));
    if ADoc.BodyHtml.Trim = '' then
      Exit(False);
  end
  else if SameText(AKind, HELPCHAT_PDF_KIND_PAGE) then
  begin
    if not LEngine.RenderDocPage(AId, LPage) then
      Exit(False);
    // Already HTML, and with its images inlined: a documentation page is
    // rendered the same way for the panel and for the sheet of paper.
    ADoc.Title := LPage.Title;
    ADoc.BodyHtml := LPage.Html;
    ADoc.ShowTitle := False;
  end
  else
    Exit(False);
  ADoc.LangCode := HelpChatLanguageCode(LLanguage);
  Result := True;
end;

function THelpChatHttpServerBase.HandlePdfRequest(
  const ASession: THelpChatServerSession; const AKind, AId: string): Boolean;
begin
  // No host in this process: nobody to print it and nowhere to put it.
  Result := False;
end;

function THelpChatHttpServerBase.HasPdfHost(const ASession: THelpChatServerSession): Boolean;
begin
  Result := False;
end;

procedure THelpChatHttpServerBase.FreshenContext(const ASession: THelpChatServerSession);
begin
  // Nobody to ask: a remote server keeps what its client posted.
end;

procedure THelpChatHttpServerBase.LogCommand(const AEngine: THelpChatEngine;
  const AKey, AName, AArgs, AOutcome: string; const AFromHost: Boolean;
  const AAnswer: string);
var
  LSettings: THelpChatSettings;
  LFrom: string;
begin
  if not Assigned(AEngine) then
    Exit;
  LSettings := AEngine.Settings;
  if AFromHost then
    LFrom := 'from code'
  else
    LFrom := 'from the panel';
  if AOutcome.StartsWith('refused') or AOutcome.StartsWith('unknown') then
    LSettings.Log(llInfo, lsWarning, lcCommand, Format('Command /%s (%s): %s',
      [AName, LFrom, AOutcome]), AKey)
  else
    LSettings.Log(llInfo, lsInfo, lcCommand, Format('Command /%s (%s): %s',
      [AName, LFrom, AOutcome]), AKey);
  if Trim(AArgs) <> '' then
    LSettings.Log(llDetail, lsInfo, lcCommand, Format('Command /%s arguments: %s',
      [AName, HelpChatLogQuote(AArgs)]), AKey);
  if AAnswer <> '' then
    LSettings.Log(llDebug, lsInfo, lcCommand, Format('Command /%s answered %d characters: %s',
      [AName, Length(AAnswer), HelpChatLogQuote(HelpChatCommandHtmlToText(AAnswer))]), AKey);
end;

procedure THelpChatHttpServerBase.HandleApi(const ADocument: string;
  const ASession: THelpChatServerSession; ARequestInfo: TIdHTTPRequestInfo;
  AResponseInfo: TIdHTTPResponseInfo);
var
  LBody, LId, LKey, LMessage, LValue, LAnswer, LPrevious: string;
  LContext: THelpChatContext;
  LResult: THelpChatSendResult;
  LDoc: THelpChatRenderedDoc;
  LPdfDoc: THelpChatPrintableDoc;
  LIsPost: Boolean;
  LCommand: THelpChatCommand;
  LCmdRequest: THelpChatCommandRequest;
  LLanguage: THelpChatLanguage;
  LJson: TJSONObject;
  LEngine: THelpChatEngine;
  LRelay: THelpChatActionRelay;
  LOutcome: THelpChatActionOutcome;
  LChats: THelpChatChats;
  LCleared: Boolean;
begin
  // The engine of this session: on a remote server, the one of its profile.
  LEngine := EngineOf(ASession);
  LIsPost := ARequestInfo.CommandType = hcPOST;
  if LIsPost then
    LBody := ARequestInfo.FormParams
  else
    LBody := '';
  LKey := ASession.ConversationKey;

  if (ADocument = HELPCHAT_API_HISTORY) and not LIsPost then
    WriteHtml(AResponseInfo, LEngine.RenderHistoryHtml(LKey))

  else if (ADocument = HELPCHAT_API_SEND) and LIsPost then
  begin
    // The session ended while this request was on its way: its conversation
    // was saved and released, and a question added now would stay in memory
    // with nobody to release it - and be taken for the conversation the next
    // time this user comes back.
    if ASession.Ended then
    begin
      WriteStatus(AResponseInfo, 403);
      Exit;
    end;
    LMessage := FormField(LBody, HELPCHAT_FIELD_MESSAGE);
    // The screen context is the native one, of this moment when the host can
    // say it; a client may still send its own fields, which win when present.
    FreshenContext(ASession);
    LContext := ASession.GetContext;
    LValue := FormField(LBody, 'screenName');
    if LValue <> '' then
      LContext.ScreenName := LValue;
    LValue := FormField(LBody, 'screenLabel');
    if LValue <> '' then
      LContext.ScreenLabel := LValue;
    LValue := FormField(LBody, 'screenType');
    if LValue <> '' then
      LContext.ScreenType := LValue;
    LValue := FormField(LBody, 'helpKeyword');
    if LValue <> '' then
      LContext.HelpKeyword := LValue;
    LResult := LEngine.Send(LKey, LMessage, LContext, ASession.GetActions,
      ASession.GetAssistantName, SessionModel(ASession, LEngine),
      SessionLanguage(ASession, LEngine));
    if LResult.Sent then
      WriteHtml(AResponseInfo, HelpChatRenderBubble(LResult.UserMessage) +
        HelpChatRenderBubble(LResult.AssistantMessage))
    else
      WriteHtml(AResponseInfo, '');
  end

  else if ADocument.StartsWith(HELPCHAT_API_POLL) and not LIsPost then
  begin
    LId := ADocument.Substring(HELPCHAT_API_POLL.Length);
    // The model called an action of this client: the page that polls is
    // told, and tells its host.
    LRelay := ASession.ClientActions;
    if Assigned(LRelay) and LRelay.HasUndelivered then
      AResponseInfo.CustomHeaders.Values[HELPCHAT_ACTIONS_HEADER] := '1';
    WriteHtml(AResponseInfo, LEngine.RenderMessageHtml(LKey, LId));
  end

  else if ADocument.StartsWith(HELPCHAT_API_CANCEL) and LIsPost then
  begin
    LId := ADocument.Substring(HELPCHAT_API_CANCEL.Length);
    // Only a reply of this conversation: a session cannot stop another's.
    if LEngine.RenderMessageHtml(LKey, LId) <> '' then
      LEngine.Cancel(LId);
    WriteHtml(AResponseInfo, LEngine.RenderMessageHtml(LKey, LId));
  end

  else if (ADocument = HELPCHAT_API_CLEAR) and LIsPost then
  begin
    // With a chat history the conversation is not lost: it stays a chat of
    // the history, and an empty one starts.
    LEngine.NewChat(ChatsFor(ASession));
    WriteHtml(AResponseInfo, HelpChatRenderGreeting(LEngine.Greeting));
  end

  else if ADocument.StartsWith(HELPCHAT_API_CHATS) then
  begin
    // Not 403 when there is no history: that is a session that is gone.
    LChats := ChatsFor(ASession);
    if not LChats.Available then
      WriteStatus(AResponseInfo, 405)
    else if (ADocument = HELPCHAT_API_CHATS) and not LIsPost then
      WriteJson(AResponseInfo, ChatListJson(LEngine, LChats))
    else if (ADocument = HELPCHAT_API_CHATS_OPEN) and LIsPost then
    begin
      if ASession.Ended then
        WriteStatus(AResponseInfo, 403)
      else if LEngine.OpenChat(LChats, FormField(LBody, 'id')) then
        WriteHtml(AResponseInfo, LEngine.RenderHistoryHtml(LKey))
      else
        WriteStatus(AResponseInfo, 404);
    end
    else if (ADocument = HELPCHAT_API_CHATS_DELETE) and LIsPost then
    begin
      // The open chat, deleted: the conversation is empty, and the page
      // shows the greeting.
      LCleared := SameText(LChats.History.CurrentId(LChats.Profile, LChats.Key),
        FormField(LBody, 'id'));
      if LEngine.DeleteChat(LChats, FormField(LBody, 'id')) then
        WriteJson(AResponseInfo, ChatListJson(LEngine, LChats, LCleared))
      else
        WriteStatus(AResponseInfo, 404);
    end
    else if (ADocument = HELPCHAT_API_CHATS_PIN) and LIsPost then
    begin
      if LEngine.PinChat(LChats, FormField(LBody, 'id'), FormField(LBody, 'pinned') = '1') then
        WriteJson(AResponseInfo, ChatListJson(LEngine, LChats))
      else
        WriteStatus(AResponseInfo, 404);
    end
    else if (ADocument = HELPCHAT_API_CHATS_RENAME) and LIsPost then
    begin
      if LEngine.RenameChat(LChats, '', FormField(LBody, 'name')) then
        WriteJson(AResponseInfo, ChatListJson(LEngine, LChats))
      else
        WriteStatus(AResponseInfo, 404);
    end
    else
      WriteStatus(AResponseInfo, 404);
  end

  else if (ADocument = HELPCHAT_API_DOC) and not LIsPost then
  begin
    // A page of the documentation folder, rendered like a reply (safe HTML).
    if LEngine.RenderDocPage(FormField(ARequestInfo.QueryParams, HELPCHAT_DOC_QUERY), LDoc) then
      WriteHtml(AResponseInfo, '<article class="' + HELPCHAT_CSS_PREFIX + '-doc-page"' +
        ' data-page="' + TNetEncoding.HTML.Encode(LDoc.Page) + '"' +
        ' data-title="' + TNetEncoding.HTML.Encode(LDoc.Title) + '">' + LDoc.Html + '</article>')
    else
      WriteStatus(AResponseInfo, 404);
  end

  else if (ADocument = HELPCHAT_API_CONTEXT) and LIsPost then
  begin
    // The native client tells the session which screen the user is on.
    LContext := Default(THelpChatContext);
    LContext.ScreenName := FormField(LBody, 'screenName');
    LContext.ScreenLabel := FormField(LBody, 'screenLabel');
    LContext.ScreenType := FormField(LBody, 'screenType');
    LContext.HelpKeyword := FormField(LBody, 'helpKeyword');
    LContext.HelpContext := StrToIntDef(FormField(LBody, 'helpContext'), 0);
    LContext.FocusedControl := FormField(LBody, 'focusedControl');
    ASession.SetContext(LContext);
    WriteHtml(AResponseInfo, '');
  end

  else if (ADocument = HELPCHAT_API_THEME) and LIsPost then
  begin
    // The colours are produced by the framework on the client (VCL styles, FMX
    // theme mode): they arrive already rendered as the CSS the page loads with.
    ASession.SetThemeCss(FormField(LBody, 'themeCss'));
    WriteHtml(AResponseInfo, '');
  end

  else if (ADocument = HELPCHAT_API_ASSISTANT) and LIsPost then
  begin
    // Same reasoning as the theme: the name of the assistant and its icon are
    // what the client decided, and the page is reloaded with them.
    ASession.SetAssistant(FormField(LBody, 'name'), FormField(LBody, 'icon'));
    WriteHtml(AResponseInfo, '');
  end

  else if (ADocument = HELPCHAT_API_TEMPLATE) and LIsPost then
  begin
    // The layout of the client: refused when the panel could not work with
    // it, as the component refuses it at activation. The page around it,
    // its policy first, stays the server's.
    LValue := FormField(LBody, 'template');
    if (LValue <> '') and (THelpChatPanel.TemplateError(LValue) <> '') then
      WriteStatus(AResponseInfo, 400)
    else
    begin
      ASession.SetPanelTemplate(LValue);
      WriteHtml(AResponseInfo, '');
    end;
  end

  else if (ADocument = HELPCHAT_API_COMMANDS) and not LIsPost then
    WriteJson(AResponseInfo, HelpChatCommandsToJson(ASession.GetEnabledCommands,
      SessionLanguage(ASession, LEngine)))

  else if (ADocument = HELPCHAT_API_COMMAND_LOG) and LIsPost then
  begin
    LogCommand(LEngine, LKey, FormField(LBody, 'name'), FormField(LBody, 'args'),
      FormField(LBody, 'outcome'), FormField(LBody, 'host') = '1', '');
    WriteStatus(AResponseInfo, 204);
  end

  else if (ADocument = HELPCHAT_API_COMMAND) and LIsPost then
  begin
    // Only what the session enables: the page does not even show the others.
    if not HelpChatCommandByName(FormField(LBody, 'name'), LCommand) or
       (not (LCommand in ASession.GetEnabledCommands) and
        not ((FormField(LBody, 'host') = '1') and HostMayRunAnyCommand)) then
    begin
      LogCommand(LEngine, LKey, FormField(LBody, 'name'), FormField(LBody, 'args'),
        'refused (403): not enabled', FormField(LBody, 'host') = '1', '');
      WriteStatus(AResponseInfo, 403);
    end
    else
    begin
      LCmdRequest := Default(THelpChatCommandRequest);
      LCmdRequest.Command := LCommand;
      LCmdRequest.Args := FormField(LBody, 'args');
      LCmdRequest.ConversationKey := LKey;
      LCmdRequest.Context := ASession.GetContext;
      LCmdRequest.Language := SessionLanguage(ASession, LEngine);
      LCmdRequest.ModelName := SessionModel(ASession, LEngine);
      LCmdRequest.Enabled := ASession.GetEnabledCommands;
      LCmdRequest.Actions := ASession.GetActions;
      LCmdRequest.Chats := ChatsFor(ASession);
      LCmdRequest.PanelTemplate := ASession.GetPanelTemplate;
      LJson := TJSONObject.Create;
      try
        LAnswer := HelpChatRunCommand(LEngine, LCmdRequest);
        LogCommand(LEngine, LKey, HelpChatCommandName(LCommand), LCmdRequest.Args,
          'done', FormField(LBody, 'host') = '1', LAnswer);
        LJson.AddPair('html', LAnswer);
        WriteJson(AResponseInfo, LJson.ToJSON);
      finally
        LJson.Free;
      end;
    end;
  end

  else if (ADocument = HELPCHAT_API_ASSISTANTS) and not LIsPost then
    WriteJson(AResponseInfo, AssistantListJson(LEngine, ASession))

  else if (ADocument = HELPCHAT_API_ASSISTANT_SELECT) and LIsPost then
  begin
    // The switch applies to the next question: a reply being produced keeps
    // the snapshot of the settings it started with.
    if not CanSelectModel(LEngine) then
      WriteStatus(AResponseInfo, 403)
    else if ChoosesPerSession then
    begin
      // The session's: the engine, and every other user of it, keep theirs.
      // Kept when the name is none of the models offered.
      LPrevious := ASession.GetModelName;
      LValue := FormField(LBody, 'name');
      ASession.SetModelName(LValue);
      if SessionModel(ASession, LEngine) = '' then
      begin
        ASession.SetModelName(LPrevious);
        WriteStatus(AResponseInfo, 404);
      end
      else
      begin
        LEngine.Settings.Log(llInfo, lsInfo, lcEngine, Format('Session %s switched to model %s',
          [ASession.Id, LValue]));
        SessionChoiceChanged(ASession);
        WriteJson(AResponseInfo, AssistantListJson(LEngine, ASession));
      end;
    end
    else if LEngine.SelectModel(FormField(LBody, 'name')) then
    begin
      // The host is told, as for the language: the model in use is
      // something it may act on (a key to ask for, a caption of its own).
      HandleUiCommand(ASession, HELPCHAT_UI_MODEL);
      WriteJson(AResponseInfo, AssistantListJson(LEngine, ASession));
    end
    else
      WriteStatus(AResponseInfo, 404);
  end

  else if (ADocument = HELPCHAT_API_LANGUAGES) and not LIsPost then
    WriteJson(AResponseInfo, LanguageListJson(LEngine, ASession))

  else if (ADocument = HELPCHAT_API_LANGUAGE_SELECT) and LIsPost then
  begin
    if not CanSelectLanguage(LEngine) then
      WriteStatus(AResponseInfo, 403)
    else if ChoosesPerSession then
    begin
      // Only a language the engine offers: anything else keeps the one in use.
      if not HelpChatLanguageFromCode(FormField(LBody, 'code'), LLanguage) or
         (LLanguage = hclAuto) or not LanguageOffered(LEngine, LLanguage) then
        WriteStatus(AResponseInfo, 404)
      else
      begin
        ASession.SetLanguage(LLanguage);
        LEngine.Settings.Log(llInfo, lsInfo, lcEngine, Format('Session %s switched to language %s',
          [ASession.Id, HelpChatLanguageCode(LLanguage)]));
        SessionChoiceChanged(ASession);
        WriteJson(AResponseInfo, LanguageListJson(LEngine, ASession));
      end;
    end
    else if HelpChatLanguageFromCode(FormField(LBody, 'code'), LLanguage) and
            LEngine.SelectLanguage(LLanguage) then
    begin
      // The host writes captions of its own (the window, the bubble): it is
      // told, the way the page tells it about a click, before the page reloads.
      HandleUiCommand(ASession, HELPCHAT_UI_LANGUAGE);
      WriteJson(AResponseInfo, LanguageListJson(LEngine, ASession));
    end
    else
      WriteStatus(AResponseInfo, 404);
  end

  else if (ADocument = HELPCHAT_API_ATTACH) and LIsPost then
  begin
    // The bytes are the whole body: a multipart form would have to be decoded
    // by hand here (Indy only parses the urlencoded kind), and the page sends
    // one file per call anyway. The name travels in the query string, where
    // it is already percent-encoded.
    WriteJson(AResponseInfo, AttachmentJson(LEngine, LKey,
      FormField(ARequestInfo.QueryParams, HELPCHAT_ATTACH_NAME_QUERY),
      ARequestInfo.PostStream));
  end

  else if (ADocument = HELPCHAT_API_ATTACHMENTS) and not LIsPost then
    WriteJson(AResponseInfo, AttachmentListJson(LEngine, LKey))

  else if (ADocument = HELPCHAT_API_ATTACH_REMOVE) and LIsPost then
  begin
    LEngine.RemoveAttachment(LKey, FormField(LBody, HELPCHAT_FIELD_ATTACH_ID));
    WriteHtml(AResponseInfo, '');
  end

  else if (ADocument = HELPCHAT_API_PDF) and LIsPost then
  begin
    if not LEngine.Settings.Pdf.Enabled then
      WriteStatus(AResponseInfo, 403)
    else if not HasPdfHost(ASession) then
      // Not "there is nothing to print" but "nobody here can print": the page
      // says so instead of looking broken.
      WriteStatus(AResponseInfo, 501)
    else if HandlePdfRequest(ASession, FormField(LBody, HELPCHAT_FIELD_PDF_KIND),
              FormField(LBody, HELPCHAT_FIELD_PDF_ID)) then
      WriteHtml(AResponseInfo, '')
    else
      WriteStatus(AResponseInfo, 404);
  end

  else if (ADocument = HELPCHAT_API_PDF_PENDING) and not LIsPost then
  begin
    // The client of a remote session takes what its page asked for.
    if ASession.TakePendingPdf(LPdfDoc) then
      WriteJson(AResponseInfo, LPdfDoc.ToJson)
    else
      WriteStatus(AResponseInfo, 404);
  end

  else if (ADocument = HELPCHAT_API_ACTIONS) and LIsPost then
  begin
    // Not 403: that is what a client reads as "the session is gone".
    if not AcceptsClientActions then
      WriteStatus(AResponseInfo, 405)
    else if ASession.SetClientActions(FormField(LBody, HELPCHAT_FIELD_ACTIONS_TOOLS),
              LEngine.Settings.ResolveAllowedActions, LValue) then
      WriteHtml(AResponseInfo, '')
    else
    begin
      LJson := TJSONObject.Create;
      try
        LJson.AddPair('error', LValue);
        AResponseInfo.ResponseNo := 400;
        WriteJson(AResponseInfo, LJson.ToJSON);
      finally
        LJson.Free;
      end;
    end;
  end

  else if (ADocument = HELPCHAT_API_ACTIONS_PENDING) and not LIsPost then
  begin
    LRelay := ASession.ClientActions;
    if Assigned(LRelay) then
      WriteJson(AResponseInfo, LRelay.TakeCallsJson)
    else
      WriteJson(AResponseInfo, '{"calls":[]}');
  end

  else if (ADocument = HELPCHAT_API_ACTIONS_RESULT) and LIsPost then
  begin
    LRelay := ASession.ClientActions;
    if not HelpChatActionOutcomeFromName(FormField(LBody, 'outcome'), LOutcome) then
      WriteStatus(AResponseInfo, 400)
    else if Assigned(LRelay) and LRelay.Complete(FormField(LBody, 'id'), LOutcome,
              FormField(LBody, 'result')) then
      WriteHtml(AResponseInfo, '')
    else
      // Nobody waits for it any more: it timed out or the reply was stopped.
      WriteStatus(AResponseInfo, 410);
  end

  else if ADocument.StartsWith(HELPCHAT_API_UI) and LIsPost then
  begin
    LId := ADocument.Substring(HELPCHAT_API_UI.Length).Trim(['/']).ToLower;
    // The one command with an argument: the title of the open chat.
    if LId = HELPCHAT_UI_CHAT then
      LId := LId + HELPCHAT_UI_ARG_SEPARATOR + FormField(ARequestInfo.QueryParams, 'title');
    if (LId = '') or not HandleUiCommand(ASession, LId) then
      WriteStatus(AResponseInfo, 404)
    else
      WriteHtml(AResponseInfo, '');
  end

  else
    WriteStatus(AResponseInfo, 404);
end;

function THelpChatHttpServerBase.AcceptsClientActions: Boolean;
begin
  Result := False;
end;

function THelpChatHttpServerBase.CanSelectModel(const AEngine: THelpChatEngine): Boolean;
begin
  Result := AEngine.CanSelectModel;
end;

function THelpChatHttpServerBase.CanSelectLanguage(const AEngine: THelpChatEngine): Boolean;
begin
  Result := AEngine.CanSelectLanguage;
end;

function THelpChatHttpServerBase.LanguageListJson(const AEngine: THelpChatEngine;
  const ASession: THelpChatServerSession): string;
var
  LRoot, LItem: TJSONObject;
  LItems: TJSONArray;
  LActive, L: THelpChatLanguage;
begin
  LActive := SessionLanguage(ASession, AEngine);
  LRoot := TJSONObject.Create;
  try
    LRoot.AddPair('canSelect', TJSONBool.Create(CanSelectLanguage(AEngine)));
    LRoot.AddPair('active', HelpChatLanguageCode(LActive));
    LItems := TJSONArray.Create;
    LRoot.AddPair('items', LItems);
    for L in AEngine.Languages do
    begin
      LItem := TJSONObject.Create;
      LItem.AddPair('code', HelpChatLanguageCode(L));
      LItem.AddPair('name', HelpChatLanguageNativeName(L));
      LItem.AddPair('english', HelpChatLanguageName(L));
      // Inline, like the icons of the assistants: no new source in the CSP.
      LItem.AddPair('svg', HelpChatFlagSvg(HelpChatLanguageCode(L)));
      LItem.AddPair('active', TJSONBool.Create(L = LActive));
      LItems.Add(LItem);
    end;
    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

function THelpChatHttpServerBase.HostMayRunAnyCommand: Boolean;
begin
  Result := False;
end;

function THelpChatHttpServerBase.AssistantListJson(const AEngine: THelpChatEngine;
  const ASession: THelpChatServerSession): string;
var
  LRoot, LItem: TJSONObject;
  LItems: TJSONArray;
  LInfo: THelpChatModelInfo;
  LPicked: string;
  LActive: Boolean;
begin
  LPicked := SessionModel(ASession, AEngine);
  LRoot := TJSONObject.Create;
  try
    LRoot.AddPair('canSelect', TJSONBool.Create(CanSelectModel(AEngine)));
    LItems := TJSONArray.Create;
    LRoot.AddPair('items', LItems);
    for LInfo in AEngine.Models do
    begin
      LItem := TJSONObject.Create;
      LItem.AddPair('name', LInfo.Name);
      LItem.AddPair('provider', LInfo.Provider);
      LItem.AddPair('model', LInfo.Model);
      LItem.AddPair('icon', LInfo.Icon);
      // The SVG itself: the page inlines it, so a monochrome icon follows
      // the colours of the theme, and the CSP needs no new source.
      LItem.AddPair('svg', HelpChatProviderIconSvg(LInfo.Icon));
      if LPicked <> '' then
        LActive := SameText(LInfo.Name, LPicked)
      else
        LActive := LInfo.Active;
      LItem.AddPair('active', TJSONBool.Create(LActive));
      if LActive then
        LRoot.AddPair('active', LInfo.Name);
      LItems.Add(LItem);
    end;
    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

{ THelpChatLocalServer }

constructor THelpChatLocalServer.Create(const AEngine: THelpChatEngine; const AOwnsEngine: Boolean);
begin
  FEnabledCommands := HELPCHAT_DEF_COMMANDS;
  inherited Create(AEngine, AOwnsEngine);
  FLock := TCriticalSection.Create;
end;

destructor THelpChatLocalServer.Destroy;
begin
  // Not Stop, which is virtual: see THelpChatHttpServerBase.Destroy.
  StopListening;
  // Whatever is still queued for the host stays in the queue of the main
  // thread after this server: it must find nobody.
  if Assigned(FUiLife) then
    FUiLife.Kill;
  if Assigned(FPdfLife) then
    FPdfLife.Kill;
  if Assigned(FContextLife) then
    FContextLife.Kill;
  FreeAndNil(FSession);
  FreeAndNil(FLock);
  inherited;
end;

procedure THelpChatLocalServer.Start;
begin
  if IsActive then
    Exit;
  inherited Start;
  // One session for the whole process, on the engine's own conversation.
  FreeAndNil(FSession);
  FSession := THelpChatServerSession.Create('local', NewSecret, '', Engine.ConversationKey);
  FSession.SetContext(GetContext);
  FSession.SetThemeCss(GetTheme.ToCss);
  FSession.SetAssistant(GetAssistantName, GetAssistantIcon);
  FSession.SetPanelTemplate(GetPanelTemplate);
  FSession.SetEnabledCommands(GetEnabledCommands);
  FSession.SetActions(GetActions);
  // The page talks to the host through this same server.
  FSession.SetUiEndpoint('', '');
  if Assigned(Engine) then
    Engine.Settings.Log(llInfo, lsInfo, lcTransport, 'Local server listening on ' +
      GetPanelOrigin);
end;

procedure THelpChatLocalServer.Stop;
begin
  inherited Stop;
end;

function THelpChatLocalServer.SessionByToken(const AToken: string): THelpChatServerSession;
begin
  if Assigned(FSession) and HelpChatSameSecret(AToken, FSession.Token) then
    Result := FSession
  else
    Result := nil;
end;

function THelpChatLocalServer.Token: string;
begin
  if Assigned(FSession) then
    Result := FSession.Token
  else
    Result := '';
end;

function THelpChatLocalServer.GetPanelUrl: string;
begin
  if IsActive then
    Result := Format('%s/?%s=%s', [GetPanelOrigin, HELPCHAT_TOKEN_QUERY, Token])
  else
    Result := '';
end;

procedure THelpChatLocalServer.SetContext(const AContext: THelpChatContext);
begin
  // Kept here too: the component may set it before Start created the session.
  FLock.Enter;
  try
    FContext := AContext;
  finally
    FLock.Leave;
  end;
  if Assigned(FSession) then
    FSession.SetContext(AContext);
end;

function THelpChatLocalServer.GetContext: THelpChatContext;
begin
  FLock.Enter;
  try
    Result := FContext;
  finally
    FLock.Leave;
  end;
end;

procedure THelpChatLocalServer.SetTheme(const ATheme: THelpChatTheme);
begin
  FLock.Enter;
  try
    FTheme := ATheme;
  finally
    FLock.Leave;
  end;
  if Assigned(FSession) then
    FSession.SetThemeCss(ATheme.ToCss);
end;

function THelpChatLocalServer.GetTheme: THelpChatTheme;
begin
  FLock.Enter;
  try
    Result := FTheme;
  finally
    FLock.Leave;
  end;
end;

procedure THelpChatLocalServer.SetAssistant(const AName, AIconDataUri: string);
begin
  // Kept here too: the component sets them before Start created the session.
  FLock.Enter;
  try
    FAssistantName := AName;
    FAssistantIcon := AIconDataUri;
  finally
    FLock.Leave;
  end;
  if Assigned(FSession) then
    FSession.SetAssistant(AName, AIconDataUri);
end;

procedure THelpChatLocalServer.SetPanelTemplate(const AHtml: string);
begin
  FLock.Enter;
  try
    FPanelTemplate := AHtml;
  finally
    FLock.Leave;
  end;
  if Assigned(FSession) then
    FSession.SetPanelTemplate(AHtml);
end;

function THelpChatLocalServer.GetPanelTemplate: string;
begin
  FLock.Enter;
  try
    Result := FPanelTemplate;
  finally
    FLock.Leave;
  end;
end;

procedure THelpChatLocalServer.SetEnabledCommands(const ACommands: THelpChatCommands);
begin
  FLock.Enter;
  try
    FEnabledCommands := ACommands;
  finally
    FLock.Leave;
  end;
  if Assigned(FSession) then
    FSession.SetEnabledCommands(ACommands);
end;

function THelpChatLocalServer.HostMayRunAnyCommand: Boolean;
begin
  // The page of this process: the application that owns it may ask for any
  // command, the way it may call any method of the component.
  Result := True;
end;

function THelpChatLocalServer.GetEnabledCommands: THelpChatCommands;
begin
  FLock.Enter;
  try
    Result := FEnabledCommands;
  finally
    FLock.Leave;
  end;
end;

procedure THelpChatLocalServer.SetActions(const AActions: IHelpChatActionInvoker);
begin
  FLock.Enter;
  try
    FActions := AActions;
  finally
    FLock.Leave;
  end;
  if Assigned(FSession) then
    FSession.SetActions(AActions);
end;

function THelpChatLocalServer.GetActions: IHelpChatActionInvoker;
begin
  FLock.Enter;
  try
    Result := FActions;
  finally
    FLock.Leave;
  end;
end;

function THelpChatLocalServer.GetAssistantName: string;
begin
  FLock.Enter;
  try
    Result := FAssistantName;
  finally
    FLock.Leave;
  end;
end;

function THelpChatLocalServer.GetAssistantIcon: string;
begin
  FLock.Enter;
  try
    Result := FAssistantIcon;
  finally
    FLock.Leave;
  end;
end;

function THelpChatLocalServer.GetEngine: THelpChatEngine;
begin
  Result := Engine;
end;

procedure THelpChatLocalServer.SetOnPdfRequest(const AHandler: THelpChatPdfRequestEvent);
begin
  FLock.Enter;
  try
    if Assigned(FPdfLife) then
      FPdfLife.Kill;
    FPdfLife := THelpChatLifeToken.Create;
    FOnPdfRequest := AHandler;
  finally
    FLock.Leave;
  end;
end;

procedure THelpChatLocalServer.SetOnUiCommand(const AHandler: THelpChatUiCommandEvent);
begin
  FLock.Enter;
  try
    if Assigned(FUiLife) then
      FUiLife.Kill;
    FUiLife := THelpChatLifeToken.Create;
    FOnUiCommand := AHandler;
  finally
    FLock.Leave;
  end;
end;

procedure THelpChatLocalServer.SetContextSource(const ASource: THelpChatContextSource);
begin
  FLock.Enter;
  try
    if Assigned(FContextLife) then
      FContextLife.Kill;
    FContextLife := THelpChatLifeToken.Create;
    FContextSource := ASource;
  finally
    FLock.Leave;
  end;
end;

type
  /// <summary>One request of the context to the main thread. Reference
  /// counted: the closure queued for the main thread holds it too, so a
  /// question that stopped waiting leaves it to whoever touches it last.</summary>
  IContextRequest = interface
    procedure Answer(const AContext: THelpChatContext);
    function Wait(const AMs: Cardinal; out AContext: THelpChatContext): Boolean;
  end;

  TContextRequest = class(TInterfacedObject, IContextRequest)
  strict private
    FEvent: TEvent;
    FContext: THelpChatContext;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Answer(const AContext: THelpChatContext);
    function Wait(const AMs: Cardinal; out AContext: THelpChatContext): Boolean;
  end;

constructor TContextRequest.Create;
begin
  inherited Create;
  FEvent := TEvent.Create(nil, True, False, '');
end;

destructor TContextRequest.Destroy;
begin
  FEvent.Free;
  inherited;
end;

procedure TContextRequest.Answer(const AContext: THelpChatContext);
begin
  FContext := AContext;
  FEvent.SetEvent;
end;

function TContextRequest.Wait(const AMs: Cardinal; out AContext: THelpChatContext): Boolean;
begin
  // The event orders the write of the context before this read.
  Result := FEvent.WaitFor(AMs) = wrSignaled;
  if Result then
    AContext := FContext;
end;

procedure THelpChatLocalServer.FreshenContext(const ASession: THelpChatServerSession);
var
  LSource: THelpChatContextSource;
  LLife: IHelpChatLifeToken;
  LRequest: IContextRequest;
  LContext: THelpChatContext;
begin
  FLock.Enter;
  try
    LSource := FContextSource;
    LLife := FContextLife;
  finally
    FLock.Leave;
  end;
  if not Assigned(LSource) then
    Exit;
  if TThread.CurrentThread.ThreadID = MainThreadID then
    LContext := LSource()
  else
  begin
    LRequest := TContextRequest.Create;
    TThread.Queue(nil,
      procedure
      begin
        if (LLife = nil) or LLife.IsAlive then
          LRequest.Answer(LSource());
      end);
    // Not answered in time: the main thread is busy (a modal loop that
    // dispatches nothing, a long handler). The question goes on with the
    // context the host gave last.
    if not LRequest.Wait(HELPCHAT_CONTEXT_WAIT_MS, LContext) then
      Exit;
  end;
  SetContext(LContext);
end;

function THelpChatLocalServer.HasPdfHost(const ASession: THelpChatServerSession): Boolean;
begin
  FLock.Enter;
  try
    Result := Assigned(FOnPdfRequest);
  finally
    FLock.Leave;
  end;
end;

function THelpChatLocalServer.HandlePdfRequest(
  const ASession: THelpChatServerSession; const AKind, AId: string): Boolean;
var
  LHandler: THelpChatPdfRequestEvent;
  LLife: IHelpChatLifeToken;
  LDoc: THelpChatPrintableDoc;
begin
  FLock.Enter;
  try
    LHandler := FOnPdfRequest;
    LLife := FPdfLife;
  finally
    FLock.Leave;
  end;
  Result := Assigned(LHandler) and
    BuildPdfDoc(ASession, AKind, AId, LDoc);
  if not Result then
    Exit;
  // The document is built here, on the HTTP thread, and printed there, on the
  // main one: the WebView2 that writes the PDF belongs to the UI thread.
  TThread.Queue(nil,
    procedure
    begin
      if (LLife = nil) or LLife.IsAlive then
        LHandler(LDoc);
    end);
end;

function THelpChatLocalServer.HandleUiCommand(const ASession: THelpChatServerSession;
  const ACommand: string): Boolean;
var
  LHandler: THelpChatUiCommandEvent;
  LLife: IHelpChatLifeToken;
begin
  // The host is in this process: the command is handed to the UI layer on the
  // main thread and the request returns at once.
  FLock.Enter;
  try
    LHandler := FOnUiCommand;
    LLife := FUiLife;
  finally
    FLock.Leave;
  end;
  Result := Assigned(LHandler);
  if Result then
    TThread.Queue(nil,
      procedure
      begin
        if (LLife = nil) or LLife.IsAlive then
          LHandler(ACommand);
      end);
end;

end.
