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
///  The transport of a client whose engine lives on a HelpChat server: no
///  engine, no documentation index and no model key in this process, only the
///  panel pointed at the server. The component above it does not change — same
///  interface, same page, same screen context.
///
///  What it does: opens a session with the application key (and the user, when
///  the application knows who is asking), hands the screen context and the
///  colours to that session, and gives the panel the URL to load. Because the
///  page now lives on another origin it cannot reach its host any more, so the
///  transport also opens a <see cref="THelpChatHostChannel" /> on 127.0.0.1 and
///  tells the server where it is: that is how Escape in the page still closes
///  the window, and how page and application will exchange files.
///
///  Context, theme and assistant name are pushed synchronously, with the short
///  timeout of <c>Settings.Remote.TimeoutMs</c>: they must be on the server
///  before the question the user is about to ask, and a slow server must not
///  freeze the application. A push that fails is silent — the chat works, it
///  just does not know which screen the user is on. Opening the session is
///  not: a server that cannot be reached or refuses raises
///  <c>EHelpChatError</c>, at the moment the user asks for help.
///
///  The <c>Profile</c> of the component travels with the session: the server
///  answers with the engine of that profile, when its configuration defines
///  it, else with its default one. What stays on the client and does not
///  travel: the actions, the enabled commands and the PDF handler.
///
///  Every method is meant for the main thread, where the component calls it;
///  the HTTP calls block it for at most the timeout. The lock only guards the
///  values the getters hand out.
/// </summary>
unit HelpChatAI.Transport.Remote;

{$I HelpChatAI.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  HelpChatAI.Types,
  HelpChatAI.Messages,
  HelpChatAI.Theme,
  HelpChatAI.Settings,
  HelpChatAI.Log,
  HelpChatAI.Engine,
  HelpChatAI.Commands,
  HelpChatAI.Actions,
  HelpChatAI.ChatHistory,
  HelpChatAI.Transport,
  HelpChatAI.Server.HostChannel;

const
  /// <summary>A session the server was not called on for this long is
  /// checked (one short call) before the panel is shown again: the server
  /// may have expired it meanwhile.</summary>
  HELPCHAT_REMOTE_CHECK_SECONDS = 60;

type
  /// <summary>
  ///  <see cref="IHelpChatTransport" /> over a HelpChat server. Reference
  ///  counted: the component holds the interface, and releasing it ends the
  ///  session and closes the host channel. One transport is one session on
  ///  the server, so two assistants of one application are two sessions - on
  ///  one conversation when the application declares a user
  ///  (<c>u:&lt;user&gt;</c>), on two unrelated ones when it does not.
  /// </summary>
  THelpChatRemoteTransport = class(TInterfacedObject, IHelpChatTransport)
  strict private
    FBaseUrl: string;
    FAppKey: string;
    FUserId: string;
    FUserToken: string;
    FProfile: string;
    FServerProfile: string;
    FLanguage: THelpChatLanguage;
    FTimeoutMs: Integer;
    FUseHostChannel: Boolean;
    FLock: TCriticalSection;
    FChannel: THelpChatHostChannel;
    FStarted: Boolean;
    FSessionId: string;
    FToken: string;
    FPollIntervalMs: Integer;
    FMaxPolls: Integer;
    FContext: THelpChatContext;
    FContextSent: Boolean;
    FTheme: THelpChatTheme;
    FThemeCssSent: string;
    FAssistantName: string;
    FAssistantIcon: string;
    FEnabledCommands: THelpChatCommands;
    FActions: IHelpChatActionInvoker;
    // The declaration the server of this session has, and whether it was
    // told at all.
    FActionsSent: string;
    FActionsPushed: Boolean;
    // What takes the calls of the model from the server and runs them:
    // created with the first call, on a thread of its own.
    FPump: IInterface;
    FPumpObj: TObject;
    FAssistantSent: Boolean;
    FPanelTemplate: string;
    FTemplateSent: Boolean;
    // When the server last answered a call of this session: older than
    // HELPCHAT_REMOTE_CHECK_SECONDS and the session is checked before the
    // panel is shown again.
    FLastContact: TDateTime;
    FLogSettings: THelpChatSettings;
    FOnUiCommand: THelpChatUiCommandEvent;
    FOnPdfRequest: THelpChatPdfRequestEvent;
    /// <summary>What the host channel delivers, on the main thread. A
    /// <c>reload</c> is the page saying its session is refused: the next
    /// <c>GetPanelUrl</c> must check the session however recently the server
    /// answered. Then the command goes to the component.</summary>
    procedure ChannelCommand(const ACommand: string);
    /// <summary>One form-encoded POST to the server, with the application key
    /// and, once there is one, the session token. Returns the HTTP status and
    /// the body; raises what the HTTP client raises when the server cannot be
    /// reached or does not answer within <c>TimeoutMs</c>. A client per call:
    /// these are a handful of requests in the life of a panel.</summary>
    function Post(const APath, ABody: string; out AResponse: string): Integer;
    /// <summary>A call of the open session. A 403 means the server no longer
    /// knows the token (it expired the session, or was restarted): a new
    /// session is opened and the call made once more, so the transport never
    /// keeps a dead token. True when the server took the call; raises what
    /// <c>Post</c> and <c>OpenSession</c> raise.</summary>
    function SessionCall(const APath, ABody: string): Boolean;
    /// <summary>The same, with the status and the body of the answer: a GET
    /// when AGet. The session is opened first when there is none. With
    /// <c>ARaw</c> the bytes are the body instead of the form.</summary>
    function SessionRequest(const AGet: Boolean; const APath, ABody: string;
      out AResponse: string; const ARaw: TBytes = nil): Integer;
    /// <summary>The answer of one of the endpoints of the chats, read:
    /// True for a 200, with the title of the open chat when the answer is
    /// the list.</summary>
    function ChatCall(const APath, ABody: string; out ATitle: string): Boolean;
    /// <summary>Starts the transport and opens the session when there is
    /// none. Raises <c>EHelpChatError</c> like <c>OpenSession</c>.</summary>
    procedure EnsureSession;
    /// <summary><c>POST /session</c>: user, profile, theme, assistant name and
    /// icon and the address of the host channel go with it, so the first page
    /// is already complete. Raises <c>EHelpChatError</c> naming the server when
    /// it is unreachable, refuses (the reason it gave, or the status) or
    /// answers something else. The context is not in the body: it is marked
    /// as not sent, for the next <c>SetContext</c>.</summary>
    procedure OpenSession;
    /// <summary><c>POST /session/end</c>, best effort, then forgets the
    /// token whatever the server said.</summary>
    procedure EndSession;
    /// <summary>The three pushes: nothing without a session, and a failure
    /// of the call is swallowed. They go through <c>SessionCall</c>, so a
    /// session the server lost is opened again on the way.</summary>
    procedure PushContext;
    procedure PushTheme;
    procedure PushAssistant;
    procedure PushTemplate;
    /// <summary>The actions to declare: the <c>ToolsJson</c> of the broker,
    /// empty when it offers none - or when the host channel is not
    /// listening, since the page could not say that a call is
    /// waiting.</summary>
    function CurrentTools: string;
    /// <summary>Declares them to the session when they differ from what it
    /// has: called wherever the context is, since an application may
    /// register an action at any time. A server that does not take them
    /// (an older one, or <c>ClientActions</c> off) is not asked again until
    /// they change.</summary>
    procedure PushActions;
    /// <summary>The page says a call of the model is waiting on the
    /// server: a thread takes it, runs it on the broker - which queues it
    /// for the main thread and asks the user, as with a local engine - and
    /// posts how it went.</summary>
    procedure WakeActions;
    procedure StopActions;
    /// <summary>The page says the server keeps a document it asked to save
    /// as PDF: taken (<c>GET /api/pdf/pending</c>) and handed to the
    /// handler of <c>SetOnPdfRequest</c>, on the main thread. Never
    /// raises.</summary>
    procedure TakePdf;
    procedure Log(const ALevel: THelpChatLogLevel; const ASeverity: THelpChatLogSeverity;
      const AText: string);
  public
    /// <summary>The settings whose log this transport writes to (the
    /// component's); nil = no log. Not owned.</summary>
    property LogSettings: THelpChatSettings read FLogSettings write FLogSettings;
    /// <summary>For code that has no settings object: the root URL of the
    /// server (trailing slashes dropped) and the application key, in clear.
    /// No user, the default timeout, host channel on. Touches no
    /// network.</summary>
    constructor Create(const ABaseUrl, AAppKey: string); overload;
    /// <summary>The usual way: everything comes from <c>Settings.Remote</c>, so
    /// an installed application moves to a server by editing helpchatai.json.
    /// The two secrets are resolved here, once, through
    /// <c>OnDecryptSecret</c> of the settings <c>ARemote</c> belongs to; the
    /// settings are not kept. <c>AProfile</c> is the <c>Profile</c> of the
    /// component, the assistant the server is asked to be.</summary>
    constructor Create(const ARemote: THelpChatRemoteSettings;
      const AProfile: string = ''); overload;
    /// <summary>Ends the session (one short call to the server, best effort)
    /// and closes the host channel.</summary>
    destructor Destroy; override;

    // IHelpChatTransport
    /// <summary>Opens the host channel and nothing else: no session, no
    /// network. An application whose help server is down still starts.
    /// Raises <c>EHelpChatError</c> only when there is no server URL; a
    /// channel that cannot listen is given up without a word.</summary>
    procedure Start;
    /// <summary>Ends the session and closes the host channel. What was set
    /// (context, theme, assistant) is kept for a later <c>Start</c>.</summary>
    procedure Stop;
    /// <summary>True once started - "ready", not "connected": see
    /// <see cref="HasSession" />.</summary>
    function IsActive: Boolean;
    /// <summary>Opens the session when there is none, so unlike the local
    /// transport it may block for the timeout and raises
    /// <c>EHelpChatError</c> when the server cannot be reached or refuses.
    /// The URL carries the session token, so it changes when the session had
    /// to be opened again (the server expired it): a host that shows the
    /// panel compares it with the URL its page was loaded from.</summary>
    function GetPanelUrl: string;
    /// <summary>The origin of the server, known without any call: the host
    /// channel allows this origin alone.</summary>
    function GetPanelOrigin: string;
    /// <summary>Posts the context to the session when it differs from the
    /// one sent last - one round trip per screen, not per opening. On a
    /// started transport this opens the session if needed, and so may raise
    /// like <see cref="GetPanelUrl" />.</summary>
    procedure SetContext(const AContext: THelpChatContext);
    function GetContext: THelpChatContext;
    /// <summary>Kept, and posted as CSS when a session is open and the CSS
    /// differs from what the server has. Without a session it travels with
    /// the request that opens one.</summary>
    procedure SetTheme(const ATheme: THelpChatTheme);
    function GetTheme: THelpChatTheme;
    /// <summary>Kept, and posted when a session is open and something
    /// changed; otherwise it travels with the request that opens one. The
    /// name goes unresolved: the server renders an empty one in the language
    /// of its page.</summary>
    procedure SetAssistant(const AName, AIconDataUri: string);
    /// <summary>Remembered and never sent: a session of the server accepts
    /// the commands the server gives every session.</summary>
    procedure SetEnabledCommands(const ACommands: THelpChatCommands);
    function GetEnabledCommands: THelpChatCommands;
    /// <summary>The broker of the assistant. Its actions are declared to
    /// the session (<c>POST /api/actions</c>) when the panel is shown and
    /// whenever the context is set, if they changed; the model on the server
    /// is offered them, and a call comes back here: the page says so through
    /// the host channel, the transport takes the call
    /// (<c>GET /api/actions/pending</c>), runs it on this broker and posts
    /// the outcome (<c>POST /api/actions/result</c>). Nothing is declared
    /// without the host channel.</summary>
    procedure SetActions(const AActions: IHelpChatActionInvoker);
    function GetActions: IHelpChatActionInvoker;
    function GetAssistantName: string;
    function GetAssistantIcon: string;
    /// <summary>Kept, and posted when a session is open and it changed;
    /// otherwise it travels with the request that opens one.</summary>
    procedure SetPanelTemplate(const AHtml: string);
    function GetPanelTemplate: string;
    /// <summary>Always nil: the engine is on the server.</summary>
    function GetEngine: THelpChatEngine;
    /// <summary>The handler the host channel delivers to, on the main
    /// thread. With no channel (disabled, or the port could not be bound) it
    /// is kept and never called.</summary>
    procedure SetOnUiCommand(const AHandler: THelpChatUiCommandEvent);
    /// <summary>Called with the documents the page asks to save as PDF: the
    /// server builds one and keeps it, the page tells the host channel, and
    /// the transport takes it from the server. With no host channel the
    /// session does not say it prints, and the server answers 501.</summary>
    procedure SetOnPdfRequest(const AHandler: THelpChatPdfRequestEvent);
    procedure SetContextSource(const ASource: THelpChatContextSource);

    /// <summary>The models the session may switch between, as the server
    /// offers them (<c>GET /api/assistants</c>), the one in use for this
    /// session with <c>Active</c>; nothing when the server cannot be asked.
    /// Opens the session when there is none, and never raises.</summary>
    function Models: TArray<THelpChatModelInfo>;
    /// <summary>Switches the model of this session
    /// (<c>POST /api/assistant/select</c>): the server remembers it for the
    /// user. False when the server refuses (a name it does not offer) or
    /// cannot be asked; never raises.</summary>
    function SelectModel(const AName: string): Boolean;
    /// <summary>Switches the language of this session
    /// (<c>POST /api/language/select</c>); False when the server does not
    /// offer it or cannot be asked. Never raises. The page has to be loaded
    /// again to show it.</summary>
    function SelectLanguage(const ALanguage: THelpChatLanguage): Boolean;
    /// <summary>The chats the server keeps for the user of this session
    /// (<c>GET /api/chats</c>), the most recent first, and the title of the
    /// open one in <c>ATitle</c>. False when the server keeps none (405: an
    /// anonymous session, no persistence) or cannot be asked; never
    /// raises.</summary>
    function Chats(out AItems: TArray<THelpChatChatInfo>; out ATitle: string): Boolean;
    /// <summary>Brings back a chat (<c>POST /api/chats/open</c>); deletes one
    /// (<c>/api/chats/delete</c>); pins or unpins one (<c>/api/chats/pin</c>);
    /// renames the open one (<c>/api/chats/rename</c>). <c>ATitle</c> is the
    /// title of the open chat afterwards. False when the server refuses or
    /// cannot be asked; never raise.</summary>
    function OpenChat(const AId: string; out ATitle: string): Boolean;
    function DeleteChat(const AId: string; out ATitle: string): Boolean;
    function PinChat(const AId: string; const APinned: Boolean; out ATitle: string): Boolean;
    function RenameChat(const AName: string; out ATitle: string): Boolean;
    /// <summary>Attaches a file to the conversation of the session
    /// (<c>POST /api/attach</c>, the bytes as the body). False with the
    /// sentence of the server in <c>AError</c> when it refuses it (attachments
    /// off there, a type no model reads, too large), with the file name when
    /// the file is not there, with the error of the call when the server
    /// cannot be asked; never raises.</summary>
    function AttachFile(const AFileName: string; out AError: string): Boolean;
    /// <summary>The answer of a command of the engine as the session runs it
    /// (<c>POST /api/command</c>), as plain text; empty when the session does
    /// not enable it, the server cannot be asked, or the command is one the
    /// page answers by itself. Never raises.</summary>
    function ExplainCommand(const ACommand: THelpChatCommand; const AArgs: string): string;
    /// <summary>The language of the session as the server renders its page:
    /// what <c>POST /session</c> answered (the one the user picked last, else
    /// the server's), then every switch - from code or from the page, which
    /// tells the host channel. <c>hclAuto</c> before the first
    /// session.</summary>
    property Language: THelpChatLanguage read FLanguage;
    /// <summary>True once a conversation is open on the server. It says what
    /// this side believes: a session the server expired or lost in a restart
    /// counts here until the next call finds out - <c>GetPanelUrl</c> checks
    /// one that was quiet for <c>HELPCHAT_REMOTE_CHECK_SECONDS</c>.</summary>
    function HasSession: Boolean;
    /// <summary>Id of the session on the server (diagnostics).</summary>
    property SessionId: string read FSessionId;
    /// <summary>The loopback channel of the page, nil when disabled or unavailable.</summary>
    property HostChannel: THelpChatHostChannel read FChannel;
    /// <summary>Who is asking; empty = anonymous. Read when the session is
    /// opened: a change afterwards applies to the next session.</summary>
    property UserId: string read FUserId write FUserId;
    /// <summary>The credential sent with <c>UserId</c>, for the
    /// <c>OnAuthenticate</c> of the server; in clear, already resolved.</summary>
    property UserToken: string read FUserToken write FUserToken;
    /// <summary>The profile asked of the server; empty = the default
    /// assistant. Read when the session is opened.</summary>
    property Profile: string read FProfile write FProfile;
    /// <summary>The profile the server answered the session with: the one
    /// asked for when its configuration defines it, empty when its default
    /// assistant answers instead (diagnostics).</summary>
    property ServerProfile: string read FServerProfile;
    /// <summary>Connection, send and response timeout of every call to the
    /// server, each: the main thread waits that long at worst.</summary>
    property TimeoutMs: Integer read FTimeoutMs write FTimeoutMs;
    /// <summary>False = no loopback listener: the page is served but nothing
    /// it asks of its host arrives. Read by <c>Start</c>.</summary>
    property UseHostChannel: Boolean read FUseHostChannel write FUseHostChannel;
  end;

/// <summary>Percent-encodes a value for an application/x-www-form-urlencoded
/// body, the way the HelpChat servers decode it (a space is %20, never '+').</summary>
function HelpChatFormEncode(const AValue: string): string;
/// <summary>scheme://host:port of a URL (what a browser calls its origin).</summary>
function HelpChatUrlOrigin(const AUrl: string): string;

implementation

uses
  System.JSON,
  System.DateUtils,
  System.NetConsts,
  System.Net.HttpClient,
  System.Net.URLClient,
  System.IOUtils,
  System.NetEncoding,
  HelpChatAI.Html,
  HelpChatAI.Panel;

function HelpChatFormEncode(const AValue: string): string;
var
  LBytes: TBytes;
  I: Integer;
  LBuilder: TStringBuilder;
begin
  LBytes := TEncoding.UTF8.GetBytes(AValue);
  LBuilder := TStringBuilder.Create(Length(LBytes) * 2);
  try
    for I := 0 to High(LBytes) do
      // Unreserved characters of RFC 3986; everything else, space included,
      // travels as %XX so the decoder never has to guess.
      case LBytes[I] of
        Ord('A')..Ord('Z'), Ord('a')..Ord('z'), Ord('0')..Ord('9'),
        Ord('-'), Ord('_'), Ord('.'), Ord('~'):
          LBuilder.Append(Char(LBytes[I]));
      else
        LBuilder.Append('%').Append(IntToHex(LBytes[I], 2));
      end;
    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;

function HelpChatUrlOrigin(const AUrl: string): string;
var
  P: Integer;
begin
  Result := AUrl.Trim;
  while Result.EndsWith('/') do
    Result := Result.Substring(0, Result.Length - 1);
  P := Result.IndexOf('//');
  if P < 0 then
    Exit;
  P := Result.IndexOf('/', P + 2);
  if P > 0 then
    Result := Result.Substring(0, P);
end;

/// <summary>One call to the server: a form-encoded POST, or a GET, with the
/// application key and the token of the session. No redirect is followed:
/// the two secrets would go to whatever address the answer names. Raises
/// what the HTTP client raises.</summary>
function RemoteCall(const AGet: Boolean; const AUrl, AAppKey, AToken, ABody: string;
  const ATimeoutMs: Integer; out AResponse: string; const ARaw: TBytes = nil): Integer;
var
  LClient: THTTPClient;
  LBody: TStream;
  LResponse: IHTTPResponse;
begin
  AResponse := '';
  LClient := THTTPClient.Create;
  try
    LClient.ConnectionTimeout := ATimeoutMs;
    LClient.ResponseTimeout := ATimeoutMs;
    {$IFDEF D10_4+}   // THTTPClient.SendTimeout arrived in 10.4
    LClient.SendTimeout := ATimeoutMs;
    {$ENDIF}
    LClient.HandleRedirects := False;
    LClient.CustomHeaders[HELPCHAT_KEY_HEADER] := AAppKey;
    if AToken <> '' then
      LClient.CustomHeaders[HELPCHAT_TOKEN_HEADER] := AToken;
    if AGet then
      LResponse := LClient.Get(AUrl)
    else
    begin
      // The bytes of a file go as the whole body, as the page sends them.
      if Assigned(ARaw) then
      begin
        LClient.ContentType := 'application/octet-stream';
        LBody := TBytesStream.Create(ARaw);
      end
      else
      begin
        LClient.ContentType := 'application/x-www-form-urlencoded';
        LBody := TStringStream.Create(ABody, TEncoding.UTF8);
      end;
      try
        LResponse := LClient.Post(AUrl, LBody);
      finally
        LBody.Free;
      end;
    end;
    Result := LResponse.StatusCode;
    AResponse := LResponse.ContentAsString(TEncoding.UTF8);
  finally
    LClient.Free;
  end;
end;

type
  TRemoteActionCall = record
    Id: string;
    Name: string;
    Args: string;
  end;

  /// <summary>Takes the calls of the model from the server and runs them on
  /// the broker of the assistant, one thread at a time. Reference counted,
  /// and held by its thread while it runs: the transport may be freed
  /// meanwhile, so nothing of the transport is used here.</summary>
  TRemoteActionPump = class(TInterfacedObject)
  strict private
    FLock: TCriticalSection;
    FBaseUrl: string;
    FAppKey: string;
    FToken: string;
    FTimeoutMs: Integer;
    FActions: IHelpChatActionInvoker;
    FCancel: IHelpChatCancelToken;
    FRunning: Boolean;
    FAgain: Boolean;
    FStopped: Boolean;
    function ParseCalls(const AJson: string): TArray<TRemoteActionCall>;
    procedure Run;
  public
    constructor Create(const ABaseUrl, AAppKey: string; const ATimeoutMs: Integer);
    destructor Destroy; override;
    /// <summary>There is something to take: starts the thread, or tells the
    /// running one to look once more.</summary>
    procedure Wake(const AToken: string; const AActions: IHelpChatActionInvoker);
    /// <summary>The transport stops: a call being run is cancelled, and
    /// nothing more is taken.</summary>
    procedure Stop;
  end;

constructor TRemoteActionPump.Create(const ABaseUrl, AAppKey: string; const ATimeoutMs: Integer);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FBaseUrl := ABaseUrl;
  FAppKey := AAppKey;
  FTimeoutMs := ATimeoutMs;
  FCancel := THelpChatCancelToken.Create;
end;

destructor TRemoteActionPump.Destroy;
begin
  FLock.Free;
  inherited;
end;

procedure TRemoteActionPump.Stop;
begin
  FLock.Enter;
  try
    FStopped := True;
  finally
    FLock.Leave;
  end;
  FCancel.Cancel;
end;

procedure TRemoteActionPump.Wake(const AToken: string; const AActions: IHelpChatActionInvoker);
var
  LSelf: IInterface;
begin
  if (AToken = '') or not Assigned(AActions) then
    Exit;
  FLock.Enter;
  try
    if FStopped then
      Exit;
    FToken := AToken;
    FActions := AActions;
    if FRunning then
    begin
      FAgain := True;
      Exit;
    end;
    FRunning := True;
  finally
    FLock.Leave;
  end;
  LSelf := Self;
  TThread.CreateAnonymousThread(
    procedure
    begin
      try
        Run;
      finally
        LSelf := nil;
      end;
    end).Start;
end;

function TRemoteActionPump.ParseCalls(const AJson: string): TArray<TRemoteActionCall>;
var
  LValue, LCalls, LItem: TJSONValue;
  LCall: TRemoteActionCall;
begin
  Result := nil;
  LValue := TJSONObject.ParseJSONValue(AJson);
  try
    if not (LValue is TJSONObject) then
      Exit;
    LCalls := TJSONObject(LValue).GetValue('calls');
    if not (LCalls is TJSONArray) then
      Exit;
    for LItem in TJSONArray(LCalls) do
      if LItem is TJSONObject then
      begin
        LCall.Id := TJSONObject(LItem).GetValue<string>('id', '');
        LCall.Name := TJSONObject(LItem).GetValue<string>('name', '');
        LCall.Args := TJSONObject(LItem).GetValue<string>('args', '');
        if LCall.Id <> '' then
          Result := Result + [LCall];
      end;
  finally
    LValue.Free;
  end;
end;

procedure TRemoteActionPump.Run;
var
  LToken, LResponse, LResult: string;
  LActions: IHelpChatActionInvoker;
  LCalls: TArray<TRemoteActionCall>;
  LCall: TRemoteActionCall;
  LOutcome: THelpChatActionOutcome;
  LStopped: Boolean;
begin
  try
    while True do
    begin
      FLock.Enter;
      try
        LToken := FToken;
        LActions := FActions;
        LStopped := FStopped;
        FAgain := False;
      finally
        FLock.Leave;
      end;
      LCalls := nil;
      if not LStopped then
        try
          if RemoteCall(True, FBaseUrl + HELPCHAT_API_ACTIONS_PENDING, FAppKey, LToken, '',
               FTimeoutMs, LResponse) = 200 then
            LCalls := ParseCalls(LResponse);
        except
          // The server will give the call up by itself.
        end;
      for LCall in LCalls do
      begin
        LResult := '';
        // Invoke never raises; with the token cancelled, or the host gone,
        // it answers at once.
        LOutcome := LActions.Invoke(LCall.Name, LCall.Args, FCancel, LResult);
        try
          RemoteCall(False, FBaseUrl + HELPCHAT_API_ACTIONS_RESULT, FAppKey, LToken,
            'id=' + HelpChatFormEncode(LCall.Id) +
            '&outcome=' + HelpChatActionOutcomeName(LOutcome) +
            '&result=' + HelpChatFormEncode(LResult), FTimeoutMs, LResponse);
        except
          // Not delivered: the model is told the action timed out.
        end;
      end;
      // Looked again after a batch: the model may have asked for the next
      // action while this one ran.
      FLock.Enter;
      try
        if FStopped or ((Length(LCalls) = 0) and not FAgain) then
        begin
          FRunning := False;
          Exit;
        end;
      finally
        FLock.Leave;
      end;
    end;
  except
    FLock.Enter;
    try
      FRunning := False;
    finally
      FLock.Leave;
    end;
  end;
end;

// Field by field, and only the fields that are posted: a record with strings
// cannot be compared as memory.
function SameContext(const A, B: THelpChatContext): Boolean;
begin
  Result := (A.ScreenName = B.ScreenName) and (A.ScreenLabel = B.ScreenLabel) and
    (A.ScreenType = B.ScreenType) and (A.HelpKeyword = B.HelpKeyword) and
    (A.HelpContext = B.HelpContext) and (A.FocusedControl = B.FocusedControl);
end;

{ THelpChatRemoteTransport }

constructor THelpChatRemoteTransport.Create(const ABaseUrl, AAppKey: string);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FBaseUrl := ABaseUrl.Trim;
  while FBaseUrl.EndsWith('/') do
    FBaseUrl := FBaseUrl.Substring(0, FBaseUrl.Length - 1);
  FAppKey := AAppKey;
  FTimeoutMs := HELPCHAT_REMOTE_DEF_TIMEOUTMS;
  FUseHostChannel := True;
  FPollIntervalMs := HELPCHAT_DEF_POLL_MS;
  FMaxPolls := HELPCHAT_DEF_MAX_POLLS;
end;

constructor THelpChatRemoteTransport.Create(const ARemote: THelpChatRemoteSettings;
  const AProfile: string);
begin
  Create(ARemote.NormalizedBaseUrl, ARemote.ResolveAppKey);
  FProfile := Trim(AProfile);
  FUserId := ARemote.ResolveUserId;
  FUserToken := ARemote.ResolveUserToken;
  FUseHostChannel := ARemote.UseHostChannel;
  if ARemote.TimeoutMs > 0 then
    FTimeoutMs := ARemote.TimeoutMs;
end;

destructor THelpChatRemoteTransport.Destroy;
begin
  Stop;
  FLock.Free;
  inherited;
end;

procedure THelpChatRemoteTransport.Log(const ALevel: THelpChatLogLevel;
  const ASeverity: THelpChatLogSeverity; const AText: string);
begin
  if Assigned(FLogSettings) then
    FLogSettings.Log(ALevel, ASeverity, lcTransport, AText);
end;

function THelpChatRemoteTransport.Post(const APath, ABody: string; out AResponse: string): Integer;
var
  LStart: Cardinal;
begin
  LStart := TThread.GetTickCount;
  Result := RemoteCall(False, FBaseUrl + APath, FAppKey, FToken, ABody, FTimeoutMs, AResponse);
  Log(llDebug, lsInfo, Format('POST %s: %d in %d ms', [APath, Result,
    TThread.GetTickCount - LStart]));
end;

procedure THelpChatRemoteTransport.OpenSession;
var
  LBody, LResponse, LError: string;
  LStatus: Integer;
  LValue: TJSONValue;
  LRoot: TJSONObject;
begin
  LBody := 'user=' + HelpChatFormEncode(FUserId) +
    '&userToken=' + HelpChatFormEncode(FUserToken) +
    '&profile=' + HelpChatFormEncode(FProfile) +
    '&themeCss=' + HelpChatFormEncode(FTheme.ToCss) +
    '&assistantName=' + HelpChatFormEncode(FAssistantName) +
    '&assistantIcon=' + HelpChatFormEncode(FAssistantIcon) +
    '&panelTemplate=' + HelpChatFormEncode(FPanelTemplate);
  // With a channel the page can tell this transport that a document is
  // waiting on the server: the client prints it (TakePdf).
  if Assigned(FChannel) and FChannel.IsActive then
    LBody := LBody + '&uiBase=' + HelpChatFormEncode(FChannel.GetOrigin) +
      '&uiToken=' + HelpChatFormEncode(FChannel.Token) +
      '&' + HELPCHAT_SESSION_FIELD_PDF + '=1';

  try
    LStatus := Post(HELPCHAT_SESSION_PATH, LBody, LResponse);
  except
    on E: Exception do
    begin
      Log(llInfo, lsError, Format('Server %s unreachable: %s', [FBaseUrl, E.Message]));
      raise EHelpChatError.CreateFmt('HelpChat server %s unreachable: %s', [FBaseUrl, E.Message]);
    end;
  end;

  if LStatus <> 200 then
  begin
    // A refusal carries its reason as JSON; anything else (a proxy, another
    // server on that port) is reported by its status code.
    LError := '';
    LValue := TJSONObject.ParseJSONValue(LResponse);
    try
      if LValue is TJSONObject then
        LError := TJSONObject(LValue).GetValue<string>('error', '');
    finally
      LValue.Free;
    end;
    if LError = '' then
      LError := IntToStr(LStatus);
    Log(llInfo, lsError, Format('Server %s refused the session: %s', [FBaseUrl, LError]));
    raise EHelpChatError.CreateFmt('HelpChat server %s refused the session: %s', [FBaseUrl, LError]);
  end;

  LValue := TJSONObject.ParseJSONValue(LResponse);
  try
    if not (LValue is TJSONObject) then
      raise EHelpChatError.CreateFmt('HelpChat server %s: unexpected answer', [FBaseUrl]);
    LRoot := TJSONObject(LValue);
    FSessionId := LRoot.GetValue<string>('session', '');
    FToken := LRoot.GetValue<string>('token', '');
    FPollIntervalMs := LRoot.GetValue<Integer>('pollMs', HELPCHAT_DEF_POLL_MS);
    FMaxPolls := LRoot.GetValue<Integer>('maxPolls', HELPCHAT_DEF_MAX_POLLS);
    FServerProfile := LRoot.GetValue<string>('profile', '');
    if not HelpChatLanguageFromCode(LRoot.GetValue<string>('lang', ''), FLanguage) then
      FLanguage := hclAuto;
  finally
    LValue.Free;
  end;
  if FToken = '' then
    raise EHelpChatError.CreateFmt('HelpChat server %s: no session token', [FBaseUrl]);
  FLastContact := Now;
  FThemeCssSent := FTheme.ToCss;
  FAssistantSent := True;   // the session body carried them
  FTemplateSent := True;
  // A new session knows no screen: whatever was sent to the previous one has
  // to go again.
  FContextSent := False;
  // ...and no action.
  FActionsPushed := False;
  FActionsSent := '';
  Log(llInfo, lsInfo, Format('Session opened on %s (profile "%s")', [FBaseUrl, FServerProfile]));
end;

function THelpChatRemoteTransport.SessionCall(const APath, ABody: string): Boolean;
var
  LResponse: string;
  LStatus: Integer;
begin
  LStatus := Post(APath, ABody, LResponse);
  if (LStatus = 403) and (FToken <> '') then
  begin
    // The token is unknown there: expired, or the server was restarted.
    Log(llInfo, lsWarning, 'The server no longer knows the session (403): opening a new one');
    FToken := '';
    FSessionId := '';
    OpenSession;
    LStatus := Post(APath, ABody, LResponse);
  end;
  Result := (LStatus >= 200) and (LStatus < 300);
  if Result then
    FLastContact := Now;
end;

function THelpChatRemoteTransport.SessionRequest(const AGet: Boolean;
  const APath, ABody: string; out AResponse: string; const ARaw: TBytes): Integer;
begin
  EnsureSession;
  Result := RemoteCall(AGet, FBaseUrl + APath, FAppKey, FToken, ABody, FTimeoutMs, AResponse,
    ARaw);
  if (Result = 403) and (FToken <> '') then
  begin
    Log(llInfo, lsWarning, 'The server no longer knows the session (403): opening a new one');
    FToken := '';
    FSessionId := '';
    OpenSession;
    Result := RemoteCall(AGet, FBaseUrl + APath, FAppKey, FToken, ABody, FTimeoutMs, AResponse,
      ARaw);
  end;
  if (Result >= 200) and (Result < 300) then
    FLastContact := Now;
end;

function THelpChatRemoteTransport.Models: TArray<THelpChatModelInfo>;
var
  LResponse: string;
  LValue, LItem: TJSONValue;
  LItems: TJSONArray;
  LInfo: THelpChatModelInfo;
begin
  Result := nil;
  try
    if SessionRequest(True, HELPCHAT_API_ASSISTANTS, '', LResponse) <> 200 then
      Exit;
    LValue := TJSONObject.ParseJSONValue(LResponse);
    try
      if not (LValue is TJSONObject) or
         not (TJSONObject(LValue).GetValue('items') is TJSONArray) then
        Exit;
      LItems := TJSONArray(TJSONObject(LValue).GetValue('items'));
      for LItem in LItems do
        if LItem is TJSONObject then
        begin
          LInfo := Default(THelpChatModelInfo);
          LInfo.Name := LItem.GetValue<string>('name', '');
          LInfo.Provider := LItem.GetValue<string>('provider', '');
          LInfo.Model := LItem.GetValue<string>('model', '');
          LInfo.Icon := LItem.GetValue<string>('icon', '');
          LInfo.Active := LItem.GetValue<Boolean>('active', False);
          Result := Result + [LInfo];
        end;
    finally
      LValue.Free;
    end;
  except
    on E: Exception do
      Log(llInfo, lsWarning, 'The models of the server were not read: ' + E.Message);
  end;
end;

function THelpChatRemoteTransport.SelectModel(const AName: string): Boolean;
var
  LResponse: string;
begin
  try
    Result := SessionRequest(False, HELPCHAT_API_ASSISTANT_SELECT,
      'name=' + HelpChatFormEncode(AName), LResponse) = 200;
  except
    on E: Exception do
    begin
      Log(llInfo, lsWarning, 'The model was not switched: ' + E.Message);
      Result := False;
    end;
  end;
end;

function THelpChatRemoteTransport.SelectLanguage(const ALanguage: THelpChatLanguage): Boolean;
var
  LResponse: string;
begin
  try
    Result := SessionRequest(False, HELPCHAT_API_LANGUAGE_SELECT,
      'code=' + HelpChatFormEncode(HelpChatLanguageCode(ALanguage)), LResponse) = 200;
    if Result then
      FLanguage := ALanguage;
  except
    on E: Exception do
    begin
      Log(llInfo, lsWarning, 'The language was not switched: ' + E.Message);
      Result := False;
    end;
  end;
end;

function THelpChatRemoteTransport.Chats(out AItems: TArray<THelpChatChatInfo>;
  out ATitle: string): Boolean;
var
  LResponse: string;
  LValue, LItem: TJSONValue;
  LInfo: THelpChatChatInfo;
  LDate: TDateTime;
begin
  AItems := nil;
  ATitle := '';
  Result := False;
  try
    if SessionRequest(True, HELPCHAT_API_CHATS, '', LResponse) <> 200 then
      Exit;
    LValue := TJSONObject.ParseJSONValue(LResponse);
    try
      if not (LValue is TJSONObject) then
        Exit;
      ATitle := TJSONObject(LValue).GetValue<string>('title', '');
      if TJSONObject(LValue).GetValue('items') is TJSONArray then
        for LItem in TJSONArray(TJSONObject(LValue).GetValue('items')) do
          if LItem is TJSONObject then
          begin
            LInfo := Default(THelpChatChatInfo);
            LInfo.Id := LItem.GetValue<string>('id', '');
            LInfo.Title := LItem.GetValue<string>('title', '');
            if TryISO8601ToDate(LItem.GetValue<string>('updated', ''), LDate, False) then
              LInfo.Updated := LDate;
            LInfo.Pinned := LItem.GetValue<Boolean>('pinned', False);
            LInfo.Current := LItem.GetValue<Boolean>('current', False);
            AItems := AItems + [LInfo];
          end;
      Result := True;
    finally
      LValue.Free;
    end;
  except
    on E: Exception do
      Log(llInfo, lsWarning, 'The chats of the server were not read: ' + E.Message);
  end;
end;

function THelpChatRemoteTransport.ChatCall(const APath, ABody: string;
  out ATitle: string): Boolean;
var
  LResponse: string;
  LValue: TJSONValue;
  LItems: TArray<THelpChatChatInfo>;
begin
  ATitle := '';
  try
    Result := SessionRequest(False, APath, ABody, LResponse) = 200;
  except
    on E: Exception do
    begin
      Log(llInfo, lsWarning, 'The chats of the server were not changed: ' + E.Message);
      Exit(False);
    end;
  end;
  if not Result then
    Exit;
  // The list comes back with every call but the opening, which answers the
  // conversation: then the title is asked.
  LValue := TJSONObject.ParseJSONValue(LResponse);
  try
    if LValue is TJSONObject then
    begin
      ATitle := TJSONObject(LValue).GetValue<string>('title', '');
      Exit;
    end;
  finally
    LValue.Free;
  end;
  Chats(LItems, ATitle);
end;

function THelpChatRemoteTransport.OpenChat(const AId: string; out ATitle: string): Boolean;
begin
  Result := ChatCall(HELPCHAT_API_CHATS_OPEN, 'id=' + HelpChatFormEncode(AId), ATitle);
end;

function THelpChatRemoteTransport.DeleteChat(const AId: string; out ATitle: string): Boolean;
begin
  Result := ChatCall(HELPCHAT_API_CHATS_DELETE, 'id=' + HelpChatFormEncode(AId), ATitle);
end;

function THelpChatRemoteTransport.PinChat(const AId: string; const APinned: Boolean;
  out ATitle: string): Boolean;
const
  PINNED: array[Boolean] of string = ('0', '1');
begin
  Result := ChatCall(HELPCHAT_API_CHATS_PIN, 'id=' + HelpChatFormEncode(AId) +
    '&pinned=' + PINNED[APinned], ATitle);
end;

function THelpChatRemoteTransport.RenameChat(const AName: string; out ATitle: string): Boolean;
begin
  Result := ChatCall(HELPCHAT_API_CHATS_RENAME, 'name=' + HelpChatFormEncode(AName), ATitle);
end;

function THelpChatRemoteTransport.AttachFile(const AFileName: string;
  out AError: string): Boolean;
var
  LResponse: string;
  LValue: TJSONValue;
  LStatus: Integer;
begin
  Result := False;
  AError := '';
  if not TFile.Exists(AFileName) then
  begin
    AError := AFileName;
    Exit;
  end;
  try
    // The name in the query string, percent-encoded, as the page sends it.
    LStatus := SessionRequest(False, HELPCHAT_API_ATTACH + '?' + HELPCHAT_ATTACH_NAME_QUERY +
      '=' + TNetEncoding.URL.Encode(TPath.GetFileName(AFileName)), '', LResponse,
      TFile.ReadAllBytes(AFileName));
  except
    on E: Exception do
    begin
      AError := E.Message;
      Log(llInfo, lsWarning, 'The file was not attached: ' + E.Message);
      Exit;
    end;
  end;
  LValue := TJSONObject.ParseJSONValue(LResponse);
  try
    if (LStatus = 200) and (LValue is TJSONObject) then
    begin
      AError := TJSONObject(LValue).GetValue<string>('error', '');
      Result := AError = '';
    end
    else
      AError := Format('HTTP %d', [LStatus]);
  finally
    LValue.Free;
  end;
end;

function THelpChatRemoteTransport.ExplainCommand(const ACommand: THelpChatCommand;
  const AArgs: string): string;
var
  LResponse: string;
  LValue: TJSONValue;
begin
  Result := '';
  try
    if SessionRequest(False, HELPCHAT_API_COMMAND, 'name=' +
         HelpChatFormEncode(HelpChatCommandName(ACommand)) + '&args=' +
         HelpChatFormEncode(AArgs), LResponse) <> 200 then
      Exit;
  except
    on E: Exception do
    begin
      Log(llInfo, lsWarning, 'The command was not run on the server: ' + E.Message);
      Exit;
    end;
  end;
  LValue := TJSONObject.ParseJSONValue(LResponse);
  try
    if LValue is TJSONObject then
      Result := HelpChatCommandHtmlToText(TJSONObject(LValue).GetValue<string>('html', ''));
  finally
    LValue.Free;
  end;
end;

procedure THelpChatRemoteTransport.EndSession;
var
  LResponse: string;
begin
  if FToken = '' then
    Exit;
  try
    Post(HELPCHAT_SESSION_END_PATH, '', LResponse);
  except
    // Closing is best effort: the session expires on its own anyway.
  end;
  FToken := '';
  FSessionId := '';
end;

procedure THelpChatRemoteTransport.Start;
begin
  if FStarted then
    Exit;
  if FBaseUrl = '' then
    raise EHelpChatError.Create('HelpChat remote transport: no server URL');

  if FUseHostChannel and not Assigned(FChannel) then
  begin
    FChannel := THelpChatHostChannel.Create;
    FChannel.AllowedOrigin := GetPanelOrigin;
    FChannel.OnCommand := ChannelCommand;
    // Not being able to listen is not fatal: the page simply has nobody to
    // send its host commands to (Escape closes nothing).
    if not FChannel.Start then
      FreeAndNil(FChannel);
  end;
  FStarted := True;
  // No session yet, and no network touched: an application whose help server is
  // down, or that starts on a train, still starts. The conversation opens the
  // first time the user asks for help, which is also when a failure is worth
  // showing to them.
end;

procedure THelpChatRemoteTransport.EnsureSession;
begin
  if not FStarted then
    Start;
  if FToken = '' then
    OpenSession;
end;

procedure THelpChatRemoteTransport.Stop;
begin
  StopActions;
  EndSession;
  FStarted := False;
  if Assigned(FChannel) then
  begin
    FChannel.OnCommand := nil;
    FreeAndNil(FChannel);
  end;
end;

function THelpChatRemoteTransport.IsActive: Boolean;
begin
  // Ready to be used; the conversation itself opens on first use.
  Result := FStarted;
end;

function THelpChatRemoteTransport.HasSession: Boolean;
begin
  Result := FToken <> '';
end;

function THelpChatRemoteTransport.GetPanelUrl: string;
begin
  // A session that was quiet for a while may be gone on the server: one
  // call tells, and opens a new one. Without it the page kept a token that
  // every request was answered 403 for, until the application restarted.
  if (FToken <> '') and (SecondsBetween(Now, FLastContact) >= HELPCHAT_REMOTE_CHECK_SECONDS) then
    PushContext;
  // The panel is about to be shown: the session must exist here, and an
  // unreachable server has to be reported instead of loading nothing.
  EnsureSession;
  PushActions;
  Result := Format('%s/?%s=%s', [FBaseUrl, HELPCHAT_TOKEN_QUERY, FToken]);
end;

function THelpChatRemoteTransport.GetPanelOrigin: string;
begin
  Result := HelpChatUrlOrigin(FBaseUrl);
end;

procedure THelpChatRemoteTransport.PushContext;
var
  LContext: THelpChatContext;
begin
  if not HasSession then
    Exit;
  LContext := GetContext;
  Log(llDetail, lsInfo, 'Screen context sent to the server');
  try
    SessionCall(HELPCHAT_API_CONTEXT,
      'screenName=' + HelpChatFormEncode(LContext.ScreenName) +
      '&screenLabel=' + HelpChatFormEncode(LContext.ScreenLabel) +
      '&screenType=' + HelpChatFormEncode(LContext.ScreenType) +
      '&helpKeyword=' + HelpChatFormEncode(LContext.HelpKeyword) +
      '&helpContext=' + IntToStr(LContext.HelpContext) +
      '&focusedControl=' + HelpChatFormEncode(LContext.FocusedControl));
  except
    // The chat still works; it just does not know the screen.
  end;
end;

procedure THelpChatRemoteTransport.PushTheme;
var
  LCss: string;
begin
  if not HasSession then
    Exit;
  FLock.Enter;
  try
    LCss := FTheme.ToCss;
  finally
    FLock.Leave;
  end;
  Log(llDetail, lsInfo, 'Theme sent to the server');
  try
    if SessionCall(HELPCHAT_API_THEME, 'themeCss=' + HelpChatFormEncode(LCss)) then
      FThemeCssSent := LCss;
  except
    // Cosmetic: a page loaded before the colours arrive still uses its defaults.
  end;
end;

procedure THelpChatRemoteTransport.PushAssistant;
var
  LName, LIcon: string;
begin
  if not HasSession then
    Exit;
  FLock.Enter;
  try
    LName := FAssistantName;
    LIcon := FAssistantIcon;
  finally
    FLock.Leave;
  end;
  try
    if SessionCall(HELPCHAT_API_ASSISTANT, 'name=' + HelpChatFormEncode(LName) +
      '&icon=' + HelpChatFormEncode(LIcon)) then
      FAssistantSent := True;
  except
    // Cosmetic, like the theme: the header keeps the name it was loaded with.
  end;
end;

procedure THelpChatRemoteTransport.PushTemplate;
var
  LTemplate: string;
begin
  if not HasSession then
    Exit;
  FLock.Enter;
  try
    LTemplate := FPanelTemplate;
  finally
    FLock.Leave;
  end;
  try
    if SessionCall(HELPCHAT_API_TEMPLATE, 'template=' + HelpChatFormEncode(LTemplate)) then
      FTemplateSent := True;
  except
    // The page keeps the layout it was loaded with.
  end;
end;

procedure THelpChatRemoteTransport.SetPanelTemplate(const AHtml: string);
var
  LChanged: Boolean;
begin
  FLock.Enter;
  try
    LChanged := not FTemplateSent or (AHtml <> FPanelTemplate);
    FPanelTemplate := AHtml;
    if LChanged then
      FTemplateSent := False;
  finally
    FLock.Leave;
  end;
  if LChanged and HasSession then
    PushTemplate;
end;

function THelpChatRemoteTransport.GetPanelTemplate: string;
begin
  FLock.Enter;
  try
    Result := FPanelTemplate;
  finally
    FLock.Leave;
  end;
end;

procedure THelpChatRemoteTransport.SetContext(const AContext: THelpChatContext);
var
  LChanged: Boolean;
begin
  FLock.Enter;
  try
    LChanged := not FContextSent or not SameContext(FContext, AContext);
    FContext := AContext;
    // Marked before the call, not after it succeeded: a push that fails is
    // not tried again until the screen changes.
    if LChanged then
      FContextSent := True;
  finally
    FLock.Leave;
  end;
  // Only when it actually changed: one round trip per screen, not per open.
  if LChanged and FStarted then
  begin
    EnsureSession;
    PushContext;
  end;
  // The actions are looked at whenever the screen is: an application
  // registers them when it likes, and nothing tells the transport.
  if FStarted then
    PushActions;
end;

function THelpChatRemoteTransport.GetContext: THelpChatContext;
begin
  FLock.Enter;
  try
    Result := FContext;
  finally
    FLock.Leave;
  end;
end;

procedure THelpChatRemoteTransport.SetTheme(const ATheme: THelpChatTheme);
var
  LChanged: Boolean;
begin
  FLock.Enter;
  try
    FTheme := ATheme;
    LChanged := FTheme.ToCss <> FThemeCssSent;
  finally
    FLock.Leave;
  end;
  if LChanged and HasSession then
    PushTheme;
end;

function THelpChatRemoteTransport.GetTheme: THelpChatTheme;
begin
  FLock.Enter;
  try
    Result := FTheme;
  finally
    FLock.Leave;
  end;
end;

procedure THelpChatRemoteTransport.SetAssistant(const AName, AIconDataUri: string);
var
  LChanged: Boolean;
begin
  FLock.Enter;
  try
    LChanged := not FAssistantSent or (AName <> FAssistantName) or
      (AIconDataUri <> FAssistantIcon);
    FAssistantName := AName;
    FAssistantIcon := AIconDataUri;
    if LChanged then
      FAssistantSent := False;
  finally
    FLock.Leave;
  end;
  if LChanged and HasSession then
    PushAssistant;
end;

procedure THelpChatRemoteTransport.SetActions(const AActions: IHelpChatActionInvoker);
begin
  FLock.Enter;
  try
    FActions := AActions;
  finally
    FLock.Leave;
  end;
  // Taking them away is the component deactivating: the session ends with it.
  if Assigned(AActions) then
    PushActions;
end;

function THelpChatRemoteTransport.CurrentTools: string;
var
  LActions: IHelpChatActionInvoker;
begin
  Result := '';
  LActions := GetActions;
  if Assigned(LActions) and Assigned(FChannel) and FChannel.IsActive and LActions.HasActions then
    Result := LActions.ToolsJson;
end;

procedure THelpChatRemoteTransport.PushActions;
var
  LTools: string;
begin
  if not HasSession then
    Exit;
  LTools := CurrentTools;
  if FActionsPushed and (LTools = FActionsSent) then
    Exit;
  // A session that was never told of an action needs no empty declaration.
  if FActionsPushed or (LTools <> '') then
    try
      if SessionCall(HELPCHAT_API_ACTIONS,
           HELPCHAT_FIELD_ACTIONS_TOOLS + '=' + HelpChatFormEncode(LTools)) then
        Log(llDetail, lsInfo, 'Actions declared to the server')
      else
        Log(llInfo, lsWarning, 'The server did not take the actions of this assistant: ' +
          'the model is not offered them');
    except
      // The chat still works; it just cannot act.
    end;
  // After the call, which may have opened a new session: and whatever it
  // answered, so that a server that refuses is not asked at every screen.
  FActionsPushed := True;
  FActionsSent := LTools;
end;

procedure THelpChatRemoteTransport.WakeActions;
begin
  if not HasSession then
    Exit;
  if not Assigned(FPumpObj) then
  begin
    FPumpObj := TRemoteActionPump.Create(FBaseUrl, FAppKey, FTimeoutMs);
    FPump := TRemoteActionPump(FPumpObj);
  end;
  TRemoteActionPump(FPumpObj).Wake(FToken, GetActions);
end;

procedure THelpChatRemoteTransport.StopActions;
begin
  if Assigned(FPumpObj) then
    TRemoteActionPump(FPumpObj).Stop;
  FPumpObj := nil;
  FPump := nil;
end;

function THelpChatRemoteTransport.GetActions: IHelpChatActionInvoker;
begin
  FLock.Enter;
  try
    Result := FActions;
  finally
    FLock.Leave;
  end;
end;

procedure THelpChatRemoteTransport.SetEnabledCommands(const ACommands: THelpChatCommands);
begin
  // The server decides what its sessions accept: this is only remembered.
  FLock.Enter;
  try
    FEnabledCommands := ACommands;
  finally
    FLock.Leave;
  end;
end;

function THelpChatRemoteTransport.GetEnabledCommands: THelpChatCommands;
begin
  FLock.Enter;
  try
    Result := FEnabledCommands;
  finally
    FLock.Leave;
  end;
end;

function THelpChatRemoteTransport.GetAssistantName: string;
begin
  FLock.Enter;
  try
    Result := FAssistantName;
  finally
    FLock.Leave;
  end;
end;

function THelpChatRemoteTransport.GetAssistantIcon: string;
begin
  FLock.Enter;
  try
    Result := FAssistantIcon;
  finally
    FLock.Leave;
  end;
end;

function THelpChatRemoteTransport.GetEngine: THelpChatEngine;
begin
  Result := nil;
end;

procedure THelpChatRemoteTransport.SetContextSource(const ASource: THelpChatContextSource);
begin
  // Ignored: the page posts the question to the server, which never asks
  // the application. The context reaches it through SetContext only.
end;

procedure THelpChatRemoteTransport.SetOnPdfRequest(const AHandler: THelpChatPdfRequestEvent);
begin
  FOnPdfRequest := AHandler;
end;

procedure THelpChatRemoteTransport.TakePdf;
var
  LHandler: THelpChatPdfRequestEvent;
  LResponse: string;
  LDoc: THelpChatPrintableDoc;
begin
  LHandler := FOnPdfRequest;
  if not Assigned(LHandler) or not HasSession then
    Exit;
  try
    if (SessionRequest(True, HELPCHAT_API_PDF_PENDING, '', LResponse) <> 200) or
       not THelpChatPrintableDoc.FromJson(LResponse, LDoc) then
    begin
      Log(llInfo, lsWarning, 'The server had no document to print');
      Exit;
    end;
  except
    on E: Exception do
    begin
      Log(llInfo, lsWarning, 'The document to print was not read: ' + E.Message);
      Exit;
    end;
  end;
  // On the main thread, where the channel delivers: the WebView2 that writes
  // the PDF belongs to it.
  LHandler(LDoc);
end;

procedure THelpChatRemoteTransport.SetOnUiCommand(const AHandler: THelpChatUiCommandEvent);
begin
  FOnUiCommand := AHandler;
  // Set again, so that the channel changes the token its queued calls ask:
  // a command queued for the handler that left is dropped.
  if Assigned(FChannel) then
    if Assigned(AHandler) then
      FChannel.OnCommand := ChannelCommand
    else
      FChannel.OnCommand := nil;
end;

procedure THelpChatRemoteTransport.ChannelCommand(const ACommand: string);
var
  LHandler: THelpChatUiCommandEvent;
begin
  // Not a command for the component: the page relays what the server said.
  if ACommand = HELPCHAT_UI_ACTIONS then
  begin
    WakeActions;
    Exit;
  end;
  if ACommand = HELPCHAT_UI_PDF then
  begin
    TakePdf;
    Exit;
  end;
  if ACommand = HELPCHAT_UI_RELOAD then
    FLastContact := 0;
  // The page switched the language of the session.
  if ACommand.StartsWith(HELPCHAT_UI_LANGUAGE + HELPCHAT_UI_ARG_SEPARATOR) and
     not HelpChatLanguageFromCode(ACommand.Substring(Length(HELPCHAT_UI_LANGUAGE) + 1),
       FLanguage) then
    FLanguage := hclAuto;
  LHandler := FOnUiCommand;
  if Assigned(LHandler) then
    LHandler(ACommand);
end;

end.
