{******************************************************************************}
{                                                                              }
{       HelpChat: an in-app AI Help Chat component for Delphi (VCL and FMX)    }
{       Tests of the remote setup: the multi-session server, the host channel   }
{       of the client and the transport that ties them together, all over      }
{       real HTTP on 127.0.0.1.                                                }
{                                                                              }
{       Copyright (c) 2026 (Ethea S.r.l.)                                      }
{       Licensed under the Apache License, Version 2.0                         }
{                                                                              }
{******************************************************************************}
unit HelpChatAI.Tests.Remote;

interface

uses
  DUnitX.TestFramework,
  System.Net.HttpClient,
  System.Net.URLClient,
  HelpChatAI.Types,
  HelpChatAI.Settings,
  HelpChatAI.Provider,
  HelpChatAI.Engine,
  HelpChatAI.Transport,
  HelpChatAI.Server,
  HelpChatAI.Server.Remote;

const
  /// <summary>Replies with the screen context it was given: proves the context
  /// posted by a remote client reaches the provider.</summary>
  TEST_PROVIDER_CONTEXT = 'test-context';
  TEST_APP_KEY = 'test-app-key';

type
  TContextProvider = class(THelpChatProviderBase)
  public
    function GetName: string; override;
    function Generate(const AHistory: TArray<THelpChatMessage>;
      const AContext: THelpChatContext; const AOnToken: THelpChatTokenProc;
      const ACancel: IHelpChatCancelToken): string; override;
  end;

  [TestFixture]
  TRemoteTests = class
  strict private
    FSettings: THelpChatSettings;
    FEngine: THelpChatEngine;
    FServer: THelpChatRemoteServer;
    FClient: THTTPClient;
    FFolder: string;
    // How many engines of a profile OnProfileSettings was asked for.
    FProfileCalls: Integer;
    /// <summary>The OnProfileSettings of the tests: "Orders" is a profile of
    /// the configuration and answers with the context provider, every other
    /// name is not.</summary>
    procedure ProfileSettings(Sender: TObject; const AProfile: string;
      const ASettings: THelpChatSettings; var AAccepted: Boolean);
    function HealthProfiles: TArray<string>;
    procedure StartServer(const AStorage: THelpChatSessionStorage = hssMemory;
      const AProfiles: Boolean = False);
    procedure StopServer;
    function Url(const APath: string): string;
    function OpenSession(const AUser: string; const AAppKey: string = TEST_APP_KEY;
      const AExtra: string = ''): string;
    function Get(const APath, AToken: string): IHTTPResponse;
    function Post(const APath, ABody, AToken: string): IHTTPResponse;
    function Ask(const AToken, AText: string): string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure Start_WithoutAppKey_Raises;
    [Test] procedure Session_RequiresKnownAppKey;
    [Test] procedure ABodyTooLarge_IsRefusedBeforeTheKeyIsAsked;
    [Test] procedure Check_IsNotACommandOfARemoteSession;
    [Test] procedure SameSecret_ComparesWholeStrings;
    [Test] procedure Page_RequiresSessionToken;
    [Test] procedure Sessions_AreIsolated;
    [Test] procedure InMemory_TheConversationEndsWithTheSession;
    [Test] procedure Context_ReachesTheProvider;
    [Test] procedure Theme_TravelsAsCss;
    [Test] procedure Template_TravelsWithTheSession;
    [Test] procedure UiCommand_IsNotTheServersBusiness;
    [Test] procedure Health_ReportsTheServer;
    [Test] procedure Sweep_EndsIdleSessions;
    [Test] procedure Disk_KeepsTheConversation;
    [Test] procedure Disk_WhatARequestLeftAfterTheSessionEnded_DoesNotReplaceTheConversation;
    [Test] procedure KeyToFileName_IsSafeAndStable;
    [Test] procedure KeyToFileName_OfALongKey_HasALongHash;
    [Test] procedure Disk_AnAnonymousConversation_IsNotWritten;
    [Test] procedure HostChannel_DeliversCommands_WithCorsAndToken;
    [Test] procedure Transport_EndToEnd;
    [Test] procedure Transport_UnreachableServer_Raises;
    [Test] procedure Transport_SessionTheServerExpired_IsOpenedAgain;
    [Test] procedure Session_EndedWhileARequestHoldsIt_IsNotFreedAtOnce;
    [Test] procedure Profiles_EachHasItsEngine_UnknownOnesGetTheDefault;
    [Test] procedure Profiles_WithoutAHandler_TheDefaultAnswersAll;
    [Test] procedure Profiles_TheSameUser_HasOneConversationPerProfile;
    [Test] procedure Disk_Chats_ArePerUser;
    [Test] procedure Disk_ModelAndLanguage_ArePerUserAndRemembered;
    [Test] procedure Transport_ModelAndLanguage_FromCode;
    [Test] procedure Transport_SendsTheProfile;
    [Test] procedure Relay_KeepsOfADeclarationOnlyWhatAnActionIs;
    [Test] procedure Relay_ACallWaitsForTheClient;
    [Test] procedure ClientActions_TheEndpointsOfAServer;
    [Test] procedure ClientActions_AModelOnTheServer_RunsAnActionOfTheClient;
    [Test] procedure Pdf_TheServerKeepsTheDocument_ForAClientThatPrints;
    [Test] procedure Transport_PrintsTheDocumentThePageAskedFor;
    [Test] procedure Transport_ChatsAttachmentsAndCommands_FromCode;
  end;

implementation

uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.JSON,
  System.RegularExpressions,
  HelpChatAI.Messages,
  HelpChatAI.Html,
  HelpChatAI.ChatHistory,
  HelpChatAI.Commands,
  HelpChatAI.Panel,
  HelpChatAI.Theme,
  HelpChatAI.Server.HostChannel,
  HelpChatAI.Transport.Remote,
  HelpChatAI.Actions,
  HelpChatAI.Tests.Actions,
  HelpChatAI.Tests.Helpers;

{ TContextProvider }

function TContextProvider.GetName: string;
begin
  Result := TEST_PROVIDER_CONTEXT;
end;

function TContextProvider.Generate(const AHistory: TArray<THelpChatMessage>;
  const AContext: THelpChatContext; const AOnToken: THelpChatTokenProc;
  const ACancel: IHelpChatCancelToken): string;
begin
  Result := Format('ctx:%s|%s|%s', [AContext.ScreenLabel, AContext.HelpKeyword,
    LastUserMessage(AHistory)]);
end;

{ TRemoteTests }

procedure TRemoteTests.Setup;
begin
  FProfileCalls := 0; // the fixture is one object for every test
  FSettings := THelpChatSettings.Create;
  FSettings.Language := hclEnglish;
  FSettings.PersistConversation := False; // the server persists, not the engine
  FSettings.DocIndexFile := 'Z:\no\index.json';
  FSettings.Provider := TEST_PROVIDER_ECHO;
  FEngine := THelpChatEngine.Create(FSettings);
  FClient := THTTPClient.Create;
  FClient.ConnectionTimeout := 5000;
  FClient.ResponseTimeout := 5000;
  FFolder := TPath.Combine(TPath.GetTempPath, 'helpchat-remote-' + TGUID.NewGuid.ToString.Trim(['{', '}']));
end;

procedure TRemoteTests.TearDown;
begin
  StopServer;
  FClient.Free;
  FEngine.Free;
  FSettings.Free;
  if TDirectory.Exists(FFolder) then
    TDirectory.Delete(FFolder, True);
end;

procedure TRemoteTests.ProfileSettings(Sender: TObject; const AProfile: string;
  const ASettings: THelpChatSettings; var AAccepted: Boolean);
begin
  Inc(FProfileCalls);
  AAccepted := SameText(AProfile, 'Orders');
  if AAccepted then
    // What a section of the configuration would say: another expert, here
    // told apart by the provider that answers.
    ASettings.Provider := TEST_PROVIDER_CONTEXT;
end;

function TRemoteTests.HealthProfiles: TArray<string>;
var
  LValue: TJSONValue;
  LItem: TJSONValue;
begin
  Result := nil;
  LValue := TJSONObject.ParseJSONValue(FClient.Get(Url('/health')).ContentAsString(TEncoding.UTF8));
  try
    for LItem in TJSONObject(LValue).GetValue<TJSONArray>('profiles') do
      Result := Result + [LItem.Value];
  finally
    LValue.Free;
  end;
end;

procedure TRemoteTests.StartServer(const AStorage: THelpChatSessionStorage;
  const AProfiles: Boolean);
begin
  FServer := THelpChatRemoteServer.Create(FEngine, False);
  if AProfiles then
    FServer.OnProfileSettings := ProfileSettings;
  FServer.BindIP := HELPCHAT_SERVER_HOST; // tests never open a port to the network
  FServer.Port := 0;                      // a free one
  FServer.AppKeys.Add(TEST_APP_KEY);
  FServer.Storage := AStorage;
  FServer.SessionFolder := FFolder;
  FServer.Start;
end;

procedure TRemoteTests.StopServer;
begin
  if Assigned(FServer) then
  begin
    FServer.Stop;
    FreeAndNil(FServer);
  end;
end;

function TRemoteTests.Url(const APath: string): string;
begin
  Result := Format('http://%s:%d%s', [HELPCHAT_SERVER_HOST, FServer.BoundPort, APath]);
end;

function TRemoteTests.Get(const APath, AToken: string): IHTTPResponse;
var
  LHeaders: TNetHeaders;
begin
  LHeaders := [TNetHeader.Create(HELPCHAT_TOKEN_HEADER, AToken)];
  Result := FClient.Get(Url(APath), nil, LHeaders);
end;

function TRemoteTests.Post(const APath, ABody, AToken: string): IHTTPResponse;
var
  LHeaders: TNetHeaders;
  LBody: TStringStream;
begin
  LHeaders := [TNetHeader.Create(HELPCHAT_TOKEN_HEADER, AToken),
    TNetHeader.Create('Content-Type', 'application/x-www-form-urlencoded')];
  LBody := TStringStream.Create(ABody, TEncoding.UTF8);
  try
    Result := FClient.Post(Url(APath), LBody, nil, LHeaders);
  finally
    LBody.Free;
  end;
end;

function TRemoteTests.OpenSession(const AUser, AAppKey, AExtra: string): string;
var
  LHeaders: TNetHeaders;
  LBody: TStringStream;
  LResponse: IHTTPResponse;
  LValue: TJSONValue;
begin
  Result := '';
  LHeaders := [TNetHeader.Create(HELPCHAT_KEY_HEADER, AAppKey),
    TNetHeader.Create('Content-Type', 'application/x-www-form-urlencoded')];
  LBody := TStringStream.Create('user=' + AUser + AExtra, TEncoding.UTF8);
  try
    LResponse := FClient.Post(Url(HELPCHAT_SESSION_PATH), LBody, nil, LHeaders);
  finally
    LBody.Free;
  end;
  if LResponse.StatusCode <> 200 then
    Exit;
  LValue := TJSONObject.ParseJSONValue(LResponse.ContentAsString(TEncoding.UTF8));
  try
    if LValue is TJSONObject then
      Result := TJSONObject(LValue).GetValue<string>('token', '');
  finally
    LValue.Free;
  end;
end;

function TRemoteTests.Ask(const AToken, AText: string): string;
var
  LHtml, LId: string;
  LMatch: TMatch;
begin
  // Send and wait for the reply of that conversation to be complete.
  LHtml := Post(HELPCHAT_API_SEND, 'message=' + AText, AToken).ContentAsString(TEncoding.UTF8);
  LMatch := TRegEx.Match(LHtml, 'data-msgid="([^"]+)"[^>]*data-pending');
  Assert.IsTrue(LMatch.Success, 'the send returns a pending assistant bubble: ' + LHtml);
  LId := LMatch.Groups[1].Value;
  Assert.IsTrue(WaitFor(
    function: Boolean
    begin
      LHtml := Get(HELPCHAT_API_POLL + LId, AToken).ContentAsString(TEncoding.UTF8);
      Result := (LHtml <> '') and not LHtml.Contains('data-pending');
    end), 'the reply completes');
  Result := LHtml;
end;

procedure TRemoteTests.Start_WithoutAppKey_Raises;
begin
  FServer := THelpChatRemoteServer.Create(FEngine, False);
  FServer.BindIP := HELPCHAT_SERVER_HOST;
  FServer.Port := 0;
  // An open server would spend the model budget of whoever finds it.
  Assert.WillRaise(
    procedure
    begin
      FServer.Start;
    end, EHelpChatError);
  Assert.IsFalse(FServer.IsActive);
end;

procedure TRemoteTests.Session_RequiresKnownAppKey;
begin
  StartServer;
  Assert.AreEqual('', OpenSession('', 'not-a-key'), 'unknown application key');
  Assert.AreEqual(0, FServer.SessionCount);
  Assert.IsTrue(OpenSession('') <> '', 'the configured key opens a session');
  Assert.AreEqual(1, FServer.SessionCount);
end;

procedure TRemoteTests.ABodyTooLarge_IsRefusedBeforeTheKeyIsAsked;
var
  LHeaders: TNetHeaders;
  LBody: TStringStream;
  LStatus: Integer;
begin
  // Indy reads the whole body before the request reaches the server, so a
  // stranger with no key could make it hold whatever they sent: the length
  // is looked at first, and the answer is 413, not the 403 of a wrong key.
  StartServer;
  LHeaders := [TNetHeader.Create(HELPCHAT_KEY_HEADER, 'not-the-key'),
    TNetHeader.Create('Content-Type', 'application/x-www-form-urlencoded')];
  LBody := TStringStream.Create('user=' + StringOfChar('x', HELPCHAT_SERVER_MAX_BODY_BYTES + 1024),
    TEncoding.UTF8);
  try
    try
      LStatus := FClient.Post(Url(HELPCHAT_SESSION_PATH), LBody, nil, LHeaders).StatusCode;
    except
      // The server may close the connection while the client is still
      // sending: refused all the same.
      LStatus := 413;
    end;
  finally
    LBody.Free;
  end;
  Assert.AreEqual(413, LStatus);
  // And the server is still there for a request of a normal size.
  Assert.AreNotEqual('', OpenSession('mario', TEST_APP_KEY, ''));
end;

procedure TRemoteTests.Check_IsNotACommandOfARemoteSession;
var
  LToken: string;
begin
  // /check prints the folders, the files and the missing keys of the machine
  // the engine runs on - here, the server.
  StartServer;
  LToken := OpenSession('mario', TEST_APP_KEY, '');
  Assert.AreEqual(403, Post(HELPCHAT_API_COMMAND, 'name=check', LToken).StatusCode);
  Assert.AreEqual(200, Post(HELPCHAT_API_COMMAND, 'name=pages', LToken).StatusCode);
end;

procedure TRemoteTests.SameSecret_ComparesWholeStrings;
begin
  Assert.IsTrue(HelpChatSameSecret('abc123', 'abc123'));
  Assert.IsFalse(HelpChatSameSecret('abc124', 'abc123'));
  Assert.IsFalse(HelpChatSameSecret('abc12', 'abc123'), 'a prefix is not the secret');
  Assert.IsFalse(HelpChatSameSecret('abc1234', 'abc123'));
  Assert.IsFalse(HelpChatSameSecret('', 'abc123'));
  Assert.IsFalse(HelpChatSameSecret('', ''), 'an empty secret never matches');
end;

procedure TRemoteTests.Page_RequiresSessionToken;
var
  LToken, LPage: string;
begin
  StartServer;
  LToken := OpenSession('');
  Assert.AreEqual(404, Integer(FClient.Get(Url('/?' + HELPCHAT_TOKEN_QUERY + '=wrong')).StatusCode));
  LPage := FClient.Get(Url('/?' + HELPCHAT_TOKEN_QUERY + '=' + LToken)).ContentAsString(TEncoding.UTF8);
  Assert.Contains(LPage, 'id="hc-body"', 'the panel page');
  Assert.Contains(LPage, LToken, 'the page carries its own secret');
end;

procedure TRemoteTests.Sessions_AreIsolated;
var
  LFirst, LSecond: string;
begin
  StartServer;
  LFirst := OpenSession('');
  LSecond := OpenSession('');
  Assert.AreNotEqual(LFirst, LSecond);

  Assert.Contains(Ask(LFirst, 'one'), 'echo:one|n=1');
  // The second client sees its own conversation, not the first one's.
  Assert.DoesNotContain(Get(HELPCHAT_API_HISTORY, LSecond).ContentAsString(TEncoding.UTF8), 'echo:one');
  Assert.Contains(Ask(LSecond, 'two'), 'echo:two|n=1', 'its history starts empty too');
end;

procedure TRemoteTests.InMemory_TheConversationEndsWithTheSession;
var
  LFirst, LSecond, LOther: string;
begin
  StartServer; // memory storage
  LFirst := OpenSession('bob');
  Assert.Contains(Ask(LFirst, 'hello'), 'echo:hello|n=1');

  // A second device of the same user joins the conversation that is live.
  LOther := OpenSession('bob');
  Assert.Contains(Get(HELPCHAT_API_HISTORY, LOther).ContentAsString(TEncoding.UTF8), 'hello');
  Post(HELPCHAT_SESSION_END_PATH, '', LOther);
  Assert.Contains(Get(HELPCHAT_API_HISTORY, LFirst).ContentAsString(TEncoding.UTF8), 'hello',
    'one device leaving does not wipe what the other is reading');

  // When the last one leaves, memory storage keeps nothing: only disk does.
  Post(HELPCHAT_SESSION_END_PATH, '', LFirst);
  Assert.AreEqual(0, FServer.SessionCount);
  LSecond := OpenSession('bob');
  Assert.DoesNotContain(Get(HELPCHAT_API_HISTORY, LSecond).ContentAsString(TEncoding.UTF8), 'hello');
end;

procedure TRemoteTests.Context_ReachesTheProvider;
var
  LToken: string;
begin
  FSettings.Provider := TEST_PROVIDER_CONTEXT;
  StartServer;
  LToken := OpenSession('');
  // What the native client posts before asking: the screen the user is on.
  Assert.AreEqual(200, Integer(Post(HELPCHAT_API_CONTEXT,
    'screenName=TMailForm&screenLabel=Server+di+posta&helpKeyword=Configurazione+e-mail',
    LToken).StatusCode));
  Assert.Contains(Ask(LToken, 'come+faccio'), 'ctx:Server di posta|Configurazione e-mail|come faccio');
end;

procedure TRemoteTests.Theme_TravelsAsCss;
var
  LToken, LPage, LCss: string;
begin
  StartServer;
  LToken := OpenSession('');
  LPage := FClient.Get(Url('/?' + HELPCHAT_TOKEN_QUERY + '=' + LToken)).ContentAsString(TEncoding.UTF8);
  Assert.Contains(LPage, '<style id="hc-theme"></style>', 'no colours yet: page defaults');

  // The colours are produced by the framework on the client and arrive as CSS.
  LCss := THelpChatTheme.Dark.ToCss;
  Assert.AreEqual(200, Integer(Post(HELPCHAT_API_THEME,
    'themeCss=' + HelpChatFormEncode(LCss), LToken).StatusCode));
  LPage := FClient.Get(Url('/?' + HELPCHAT_TOKEN_QUERY + '=' + LToken)).ContentAsString(TEncoding.UTF8);
  Assert.Contains(LPage, 'color-scheme:dark;');
end;

procedure TRemoteTests.Template_TravelsWithTheSession;
const
  LAYOUT = '<!-- hc-template 1 --><div class="acme">ACME</div>' +
    '<div id="hc-body"></div><form id="hc-form"><textarea id="hc-input" name="message">' +
    '</textarea><button id="hc-send">Go</button></form>';
var
  LToken, LPage: string;
begin
  StartServer;
  // The file is on the client: the layout comes with the session it opens.
  LToken := OpenSession('', TEST_APP_KEY, '&panelTemplate=' + HelpChatFormEncode(LAYOUT));
  LPage := FClient.Get(Url('/?' + HELPCHAT_TOKEN_QUERY + '=' + LToken)).ContentAsString(TEncoding.UTF8);
  Assert.Contains(LPage, '<div class="acme">ACME</div>');
  Assert.Contains(LPage, 'Content-Security-Policy', 'the page around it is the server''s');

  // One the panel could not work with: refused, with the session and alone.
  Assert.AreEqual(400, Integer(Post(HELPCHAT_API_TEMPLATE,
    'template=' + HelpChatFormEncode('<html><body>' + LAYOUT + '</body></html>'), LToken).StatusCode));
  LToken := OpenSession('', TEST_APP_KEY, '&panelTemplate=' + HelpChatFormEncode('<p>nothing</p>'));
  LPage := FClient.Get(Url('/?' + HELPCHAT_TOKEN_QUERY + '=' + LToken)).ContentAsString(TEncoding.UTF8);
  Assert.DoesNotContain(LPage, 'nothing</p>');
  Assert.Contains(LPage, 'id="hc-chats-btn"', 'the built-in layout instead');

  // Changed later, as the transport posts it when the file changes.
  Assert.AreEqual(200, Integer(Post(HELPCHAT_API_TEMPLATE,
    'template=' + HelpChatFormEncode(LAYOUT), LToken).StatusCode));
  LPage := FClient.Get(Url('/?' + HELPCHAT_TOKEN_QUERY + '=' + LToken)).ContentAsString(TEncoding.UTF8);
  Assert.Contains(LPage, 'ACME');
end;

procedure TRemoteTests.UiCommand_IsNotTheServersBusiness;
var
  LToken: string;
begin
  StartServer;
  LToken := OpenSession('');
  // The window to close is on the client: its own channel answers, not this.
  Assert.AreEqual(404, Integer(Post(HELPCHAT_API_UI + 'close', '', LToken).StatusCode));
end;

procedure TRemoteTests.Health_ReportsTheServer;
var
  LValue: TJSONValue;
begin
  StartServer;
  OpenSession('');
  LValue := TJSONObject.ParseJSONValue(FClient.Get(Url('/health')).ContentAsString(TEncoding.UTF8));
  try
    Assert.IsTrue(LValue is TJSONObject);
    Assert.AreEqual('ok', TJSONObject(LValue).GetValue<string>('status'));
    Assert.AreEqual(1, TJSONObject(LValue).GetValue<Integer>('sessions'));
    Assert.AreEqual(TEST_PROVIDER_ECHO, TJSONObject(LValue).GetValue<string>('provider'));
  finally
    LValue.Free;
  end;
end;

procedure TRemoteTests.Sweep_EndsIdleSessions;
var
  LToken: string;
begin
  StartServer;
  LToken := OpenSession('');
  FServer.IdleSeconds := 3600;
  FServer.Sweep;
  Assert.AreEqual(1, FServer.SessionCount, 'still fresh');

  FServer.IdleSeconds := 0;
  FServer.Sweep;
  Assert.AreEqual(1, FServer.SessionCount, '0 disables the expiry');

  FServer.IdleSeconds := 1;
  Sleep(1200);
  FServer.Sweep;
  Assert.AreEqual(0, FServer.SessionCount, 'idle for longer than the limit');
  Assert.AreEqual(403, Integer(Get(HELPCHAT_API_HISTORY, LToken).StatusCode), 'its secret is worthless now');
end;

procedure TRemoteTests.Disk_KeepsTheConversation;
var
  LToken: string;
  LFiles: TArray<string>;
begin
  // The one conversation file of before: the history is tested apart.
  FSettings.MaxStoredChats := 0;
  StartServer(hssDisk);
  LToken := OpenSession('ann');
  Assert.Contains(Ask(LToken, 'remember'), 'echo:remember');
  StopServer;                       // saves what is open, like a shutdown
  LFiles := TDirectory.GetFiles(FFolder, '*.json');
  Assert.AreEqual(1, Integer(Length(LFiles)), 'one file for the conversation of ann');

  // A new server on the same folder, with an engine that knows nothing.
  FEngine.Free;
  FEngine := THelpChatEngine.Create(FSettings);
  StartServer(hssDisk);
  LToken := OpenSession('ann');
  Assert.Contains(Get(HELPCHAT_API_HISTORY, LToken).ContentAsString(TEncoding.UTF8), 'remember',
    'the conversation outlives the server');

  // An unknown user starts from the greeting.
  LToken := OpenSession('zoe');
  Assert.DoesNotContain(Get(HELPCHAT_API_HISTORY, LToken).ContentAsString(TEncoding.UTF8), 'remember');
end;

procedure TRemoteTests.Disk_WhatARequestLeftAfterTheSessionEnded_DoesNotReplaceTheConversation;
var
  LToken, LHistory: string;
  LResult: THelpChatSendResult;
  LMessage: THelpChatMessage;
  I: Integer;
begin
  StartServer(hssDisk);
  LToken := OpenSession('ann');
  Assert.Contains(Ask(LToken, 'remember'), 'echo:remember');
  Post(HELPCHAT_SESSION_END_PATH, '', LToken);    // saved, and out of memory
  Assert.AreEqual(0, FEngine.Store.Count('u:ann'));
  // What a request that was past the token check did a moment later: a
  // question in a conversation nobody holds any more.
  LResult := FEngine.Send('u:ann', 'late', Default(THelpChatContext));
  Assert.IsTrue(LResult.Sent);
  for I := 1 to 200 do
  begin
    if FEngine.TryGetMessage(LResult.AssistantMessage.Id, LMessage) and not LMessage.Pending then
      Break;
    Sleep(10);
  end;
  Assert.IsTrue(FEngine.Store.Count('u:ann') > 0, 'the leftover is in memory');
  // It used to be taken for the conversation: the file was not read, and
  // the next save replaced it.
  LToken := OpenSession('ann');
  LHistory := Get(HELPCHAT_API_HISTORY, LToken).ContentAsString(TEncoding.UTF8);
  Assert.Contains(LHistory, 'remember', 'the conversation that was saved');
  Assert.DoesNotContain(LHistory, 'late');
end;

procedure TRemoteTests.KeyToFileName_OfALongKey_HasALongHash;
var
  LLong, LName, LShort: string;
begin
  // 60 characters of the key are kept: past that two ids differ only by the
  // hash, and 32 bits can be made to collide by whoever chooses the ids.
  LLong := 'u:' + StringOfChar('a', 80);
  LName := HelpChatKeyToFileName(LLong + '1');
  Assert.AreNotEqual(LName, HelpChatKeyToFileName(LLong + '2'));
  Assert.AreEqual(LName, HelpChatKeyToFileName(LLong + '1'), 'stable');
  Assert.IsTrue(LName.Length >= 60 + 1 + 8 + 1 + 24 + 5, 'both hashes are in the name: ' + LName);
  // A key that fits keeps the name it always had.
  LShort := HelpChatKeyToFileName('u:bob');
  Assert.AreEqual(Length('u_bob-') + 8 + Length('.json'), Length(LShort), LShort);
end;

procedure TRemoteTests.Disk_AnAnonymousConversation_IsNotWritten;
var
  LToken: string;
begin
  // Its key is its session: nobody can ask for it again, and the folder
  // only grew.
  FSettings.MaxStoredChats := 0;
  StartServer(hssDisk);
  LToken := OpenSession('');
  Assert.Contains(Ask(LToken, 'nobody'), 'echo:nobody');
  Post(HELPCHAT_SESSION_END_PATH, '', LToken);
  LToken := OpenSession('ann');
  Assert.Contains(Ask(LToken, 'somebody'), 'echo:somebody');
  StopServer;
  Assert.AreEqual(1, Integer(Length(TDirectory.GetFiles(FFolder, '*.json'))),
    'the file of ann, and no other');
end;

procedure TRemoteTests.Disk_Chats_ArePerUser;

  function Chats(const AToken: string): TJSONObject;
  var
    LResponse: IHTTPResponse;
  begin
    LResponse := Get(HELPCHAT_API_CHATS, AToken);
    Assert.AreEqual(200, LResponse.StatusCode);
    Result := TJSONObject.ParseJSONValue(LResponse.ContentAsString(TEncoding.UTF8)) as TJSONObject;
  end;

  function ItemCount(const AJson: TJSONObject): Integer;
  begin
    try
      Result := (AJson.GetValue('items') as TJSONArray).Count;
    finally
      AJson.Free;
    end;
  end;

var
  LAnn, LAnonymous: string;
  LJson: TJSONObject;
  LResponse: IHTTPResponse;
  LText: string;
begin
  StartServer(hssDisk);
  LAnonymous := OpenSession('');
  // Nobody can come back to an anonymous conversation: no history, and 405,
  // never 403 - which the page reads as a session that is gone.
  Assert.AreEqual(405, Get(HELPCHAT_API_CHATS, LAnonymous).StatusCode);
  Assert.DoesNotContain(Get('/', LAnonymous).ContentAsString(TEncoding.UTF8), '"chats":true');

  LAnn := OpenSession('ann');
  Assert.AreEqual(0, ItemCount(Chats(LAnn)));
  Assert.Contains(Ask(LAnn, 'first'), 'echo:first');
  LJson := Chats(LAnn);
  try
    Assert.AreEqual('first', LJson.GetValue<string>('title'));
    Assert.AreEqual('first', LJson.GetValue<string>('current'));
  finally
    LJson.Free;
  end;
  // The button of the panel: a new chat, the first one kept.
  Assert.AreEqual(200, Post(HELPCHAT_API_CLEAR, '', LAnn).StatusCode);
  Assert.Contains(Ask(LAnn, 'second'), 'echo:second');
  Assert.AreEqual(2, ItemCount(Chats(LAnn)));

  LResponse := Post(HELPCHAT_API_CHATS_OPEN, 'id=first', LAnn);
  Assert.AreEqual(200, LResponse.StatusCode);
  Assert.Contains(LResponse.ContentAsString(TEncoding.UTF8), 'echo:first');
  LText := Get(HELPCHAT_API_HISTORY, LAnn).ContentAsString(TEncoding.UTF8);
  Assert.Contains(LText, 'echo:first');
  Assert.DoesNotContain(LText, 'echo:second');
  Assert.AreEqual(404, Post(HELPCHAT_API_CHATS_OPEN, 'id=nobody', LAnn).StatusCode);
  // The click on the title line: the open chat, and its file, renamed.
  LText := Post(HELPCHAT_API_CHATS_RENAME, 'name=Renamed', LAnn).ContentAsString(TEncoding.UTF8);
  Assert.Contains(LText, '"title":"Renamed"');
  Assert.AreEqual(404, Post(HELPCHAT_API_CHATS_RENAME, 'name=', LAnn).StatusCode);

  LText := Post(HELPCHAT_API_CHATS_PIN, 'id=second&pinned=1', LAnn).ContentAsString(TEncoding.UTF8);
  Assert.Contains(LText, '"pinned":true');
  // The open chat, deleted: the conversation is empty.
  LText := Post(HELPCHAT_API_CHATS_DELETE, 'id=Renamed', LAnn).ContentAsString(TEncoding.UTF8);
  Assert.Contains(LText, '"cleared":true');
  Assert.AreEqual(0, FEngine.Store.Count('u:ann'));

  // Another server on the same folder: the history of ann is there, and
  // nobody else sees it.
  StopServer;
  FEngine.Free;
  FEngine := THelpChatEngine.Create(FSettings);
  StartServer(hssDisk);
  LAnn := OpenSession('ann');
  LJson := Chats(LAnn);
  try
    Assert.AreEqual(1, (LJson.GetValue('items') as TJSONArray).Count);
    Assert.AreEqual('second', (LJson.GetValue('items') as TJSONArray).Items[0].GetValue<string>('id'));
  finally
    LJson.Free;
  end;
  Assert.AreEqual(0, ItemCount(Chats(OpenSession('zoe'))));
end;

procedure TRemoteTests.Disk_ModelAndLanguage_ArePerUserAndRemembered;

  function Active(const APath, AToken: string): string;
  var
    LValue: TJSONValue;
  begin
    LValue := TJSONObject.ParseJSONValue(Get(APath, AToken).ContentAsString(TEncoding.UTF8));
    try
      Assert.IsTrue(TJSONObject(LValue).GetValue<Boolean>('canSelect'), APath + ' may be switched');
      Result := TJSONObject(LValue).GetValue<string>('active');
    finally
      LValue.Free;
    end;
  end;

var
  LAnn, LBob, LAnonymous: string;
begin
  with FSettings.Models.Add do
  begin
    Name := 'Echo';
    Provider := TEST_PROVIDER_ECHO;
  end;
  with FSettings.Models.Add do
  begin
    Name := 'Context';
    Provider := TEST_PROVIDER_CONTEXT;
  end;
  FSettings.Languages := [hclEnglish, hclItalian];
  StartServer(hssDisk);
  LAnn := OpenSession('ann');
  LBob := OpenSession('bob');
  Assert.AreEqual('Echo', Active(HELPCHAT_API_ASSISTANTS, LAnn));

  // Ann switches: her session does, the engine and Bob do not.
  Assert.AreEqual(200, Post(HELPCHAT_API_ASSISTANT_SELECT, 'name=Context', LAnn).StatusCode);
  Assert.AreEqual('Context', Active(HELPCHAT_API_ASSISTANTS, LAnn));
  Assert.AreEqual('Echo', Active(HELPCHAT_API_ASSISTANTS, LBob));
  Assert.AreEqual(TEST_PROVIDER_ECHO, FSettings.Provider, 'the engine is everybody''s');
  Assert.Contains(Ask(LAnn, 'hello'), 'ctx:');
  Assert.Contains(Ask(LBob, 'hello'), 'echo:hello');
  Assert.AreEqual(404, Post(HELPCHAT_API_ASSISTANT_SELECT, 'name=Nobody', LAnn).StatusCode);
  Assert.AreEqual('Context', Active(HELPCHAT_API_ASSISTANTS, LAnn), 'an unknown name changes nothing');

  Assert.AreEqual(200, Post(HELPCHAT_API_LANGUAGE_SELECT, 'code=it', LAnn).StatusCode);
  Assert.AreEqual('it', Active(HELPCHAT_API_LANGUAGES, LAnn));
  Assert.AreEqual('en', Active(HELPCHAT_API_LANGUAGES, LBob));
  Assert.Contains(FClient.Get(Url('/?' + HELPCHAT_TOKEN_QUERY + '=' + LAnn)).ContentAsString(
    TEncoding.UTF8), '"lang":"it"', 'her page is Italian');
  Assert.Contains(FClient.Get(Url('/?' + HELPCHAT_TOKEN_QUERY + '=' + LBob)).ContentAsString(
    TEncoding.UTF8), '"lang":"en"');
  Assert.AreEqual(Ord(hclEnglish), Ord(FSettings.Language));
  Assert.AreEqual(404, Post(HELPCHAT_API_LANGUAGE_SELECT, 'code=fr', LAnn).StatusCode, 'not offered');
  Assert.AreEqual('it', Active(HELPCHAT_API_LANGUAGES, LAnn));

  // An anonymous session may choose too, for as long as it lasts.
  LAnonymous := OpenSession('');
  Assert.AreEqual(200, Post(HELPCHAT_API_LANGUAGE_SELECT, 'code=it', LAnonymous).StatusCode);
  Assert.AreEqual('en', Active(HELPCHAT_API_LANGUAGES, OpenSession('')), 'nobody to remember it for');

  // Another server on the same folder: Ann finds her choice, Bob the defaults.
  StopServer;
  FEngine.Free;
  FEngine := THelpChatEngine.Create(FSettings);
  StartServer(hssDisk);
  LAnn := OpenSession('ann');
  Assert.AreEqual('Context', Active(HELPCHAT_API_ASSISTANTS, LAnn));
  Assert.AreEqual('it', Active(HELPCHAT_API_LANGUAGES, LAnn));
  Assert.AreEqual('Echo', Active(HELPCHAT_API_ASSISTANTS, OpenSession('bob')));
end;

procedure TRemoteTests.KeyToFileName_IsSafeAndStable;
var
  LName: string;
begin
  LName := HelpChatKeyToFileName('u:bob');
  Assert.IsTrue(LName.StartsWith('u_bob-'), 'readable when it can be: ' + LName);
  Assert.AreEqual(LName, HelpChatKeyToFileName('u:bob'), 'stable for the same key');
  LName := HelpChatKeyToFileName('u:../../etc/passwd');
  Assert.IsFalse(LName.Contains('/'), 'no path separator survives: ' + LName);
  Assert.IsFalse(LName.Contains('\'), 'no path separator survives: ' + LName);
  Assert.IsFalse(LName.Contains('..'), 'no traversal survives: ' + LName);
  Assert.AreNotEqual(HelpChatKeyToFileName('u:a b'), HelpChatKeyToFileName('u:a-b'),
    'different keys, different files');
  Assert.IsTrue(HelpChatKeyToFileName('u:bob').EndsWith('.json'));
end;

procedure TRemoteTests.HostChannel_DeliversCommands_WithCorsAndToken;
var
  LChannel: THelpChatHostChannel;
  LGot: string;
  LOnMainThread: Boolean;
  LHeaders: TNetHeaders;
  LResponse: IHTTPResponse;
  LBody: TStringStream;
  I: Integer;
begin
  LGot := '';
  LOnMainThread := False;
  LChannel := THelpChatHostChannel.Create;
  try
    LChannel.AllowedOrigin := 'https://help.example.com';
    LChannel.OnCommand :=
      procedure(const ACommand: string)
      begin
        LGot := ACommand;
        LOnMainThread := TThread.CurrentThread.ThreadID = MainThreadID;
      end;
    Assert.IsTrue(LChannel.Start, 'a loopback port is available');
    Assert.IsTrue(LChannel.GetOrigin.StartsWith('http://127.0.0.1:'));

    // The preflight the browser sends before a cross-origin call to 127.0.0.1.
    LResponse := FClient.Options(LChannel.GetOrigin + HELPCHAT_API_UI + 'close');
    Assert.AreEqual(204, Integer(LResponse.StatusCode));
    Assert.AreEqual('https://help.example.com',
      LResponse.HeaderValue['Access-Control-Allow-Origin'], 'the panel origin, never *');
    Assert.AreEqual('true', LResponse.HeaderValue['Access-Control-Allow-Private-Network']);

    LBody := TStringStream.Create('', TEncoding.UTF8);
    try
      LHeaders := [TNetHeader.Create(HELPCHAT_TOKEN_HEADER, 'wrong')];
      Assert.AreEqual(403, Integer(FClient.Post(LChannel.GetOrigin + HELPCHAT_API_UI + 'close',
        LBody, nil, LHeaders).StatusCode), 'the channel has its own secret');

      LBody.Position := 0;
      LHeaders := [TNetHeader.Create(HELPCHAT_TOKEN_HEADER, LChannel.Token)];
      Assert.AreEqual(204, Integer(FClient.Post(LChannel.GetOrigin + HELPCHAT_API_UI + 'Close',
        LBody, nil, LHeaders).StatusCode));
    finally
      LBody.Free;
    end;

    // Delivered with TThread.Queue: a console has to pump it.
    for I := 1 to 200 do
    begin
      CheckSynchronize(10);
      if LGot <> '' then
        Break;
    end;
    Assert.AreEqual('close', LGot, 'lower-cased command');
    Assert.IsTrue(LOnMainThread, 'delivered on the main thread');
  finally
    LChannel.Free;
  end;
end;

procedure TRemoteTests.Transport_EndToEnd;
var
  LTransport: IHelpChatTransport;
  LRemote: THelpChatRemoteTransport;
  LContext: THelpChatContext;
  LToken, LPage: string;
begin
  FSettings.Provider := TEST_PROVIDER_CONTEXT;
  StartServer;
  LRemote := THelpChatRemoteTransport.Create(Url(''), TEST_APP_KEY);
  LTransport := LRemote; // reference counted from here
  LRemote.UserId := 'carl';
  LTransport.Start;
  try
    Assert.IsTrue(LTransport.IsActive, 'ready to be used');
    Assert.IsTrue(LTransport.GetEngine = nil, 'no engine on this side');
    Assert.IsFalse(LRemote.HasSession, 'starting touches no network');
    Assert.AreEqual(0, FServer.SessionCount, 'the conversation opens on first use');
    Assert.AreEqual(Format('http://%s:%d', [HELPCHAT_SERVER_HOST, FServer.BoundPort]),
      LTransport.GetPanelOrigin);

    // The page loads from the server, with the secret of this session, which
    // is opened right here.
    LPage := FClient.Get(LTransport.GetPanelUrl).ContentAsString(TEncoding.UTF8);
    Assert.IsTrue(LRemote.HasSession);
    Assert.AreEqual(1, FServer.SessionCount);
    Assert.Contains(LPage, 'id="hc-body"');
    // ...and it knows where to reach its host: the loopback channel.
    Assert.IsTrue(Assigned(LRemote.HostChannel), 'the host channel is open');
    Assert.Contains(LPage, '"uiBase":"' + LRemote.HostChannel.GetOrigin + '"',
      'the page is told where its host listens');
    // ...and the page policy lets it call exactly that, or the browser would
    // drop the call before it reaches the network.
    Assert.Contains(LPage, 'connect-src ''self''  ' + LRemote.HostChannel.GetOrigin + ';',
      'the content security policy names the host channel');

    // The screen context travels to the session, natively, before any question.
    LContext := Default(THelpChatContext);
    LContext.ScreenLabel := 'Scheduler';
    LContext.HelpKeyword := 'Scheduler dei Report';
    LTransport.SetContext(LContext);
    Assert.AreEqual('Scheduler', LTransport.GetContext.ScreenLabel);

    LToken := LTransport.GetPanelUrl.Substring(LTransport.GetPanelUrl.IndexOf('=') + 1);
    Assert.Contains(Ask(LToken, 'ciao'), 'ctx:Scheduler|Scheduler dei Report|ciao');

    // The colours of the client reach the page it will load next.
    LTransport.SetTheme(THelpChatTheme.Dark);
    LPage := FClient.Get(LTransport.GetPanelUrl).ContentAsString(TEncoding.UTF8);
    Assert.Contains(LPage, 'color-scheme:dark;');
  finally
    LTransport.Stop;
  end;
  Assert.IsFalse(LTransport.IsActive);
  Assert.AreEqual(0, FServer.SessionCount, 'the session is closed, not left to expire');
end;

procedure TRemoteTests.Pdf_TheServerKeepsTheDocument_ForAClientThatPrints;
const
  CONVERSATION = HELPCHAT_FIELD_PDF_KIND + '=' + HELPCHAT_PDF_KIND_CONVERSATION;
var
  LToken: string;
  LResponse: IHTTPResponse;
  LDoc: THelpChatPrintableDoc;
begin
  StartServer;
  // A client of before 2.7 says nothing: nobody can print, as it always was.
  LToken := OpenSession('');
  Ask(LToken, 'hello');
  Assert.AreEqual(501, Integer(Post(HELPCHAT_API_PDF, CONVERSATION, LToken).StatusCode));
  // Saying it prints is not enough without a host channel: the page would
  // have nobody to tell.
  LToken := OpenSession('', TEST_APP_KEY, '&' + HELPCHAT_SESSION_FIELD_PDF + '=1');
  Ask(LToken, 'hello');
  Assert.AreEqual(501, Integer(Post(HELPCHAT_API_PDF, CONVERSATION, LToken).StatusCode));

  LToken := OpenSession('', TEST_APP_KEY, '&uiBase=http://127.0.0.1:1&uiToken=t&' +
    HELPCHAT_SESSION_FIELD_PDF + '=1');
  Assert.AreEqual(404, Integer(Post(HELPCHAT_API_PDF, CONVERSATION, LToken).StatusCode),
    'nothing said yet: nothing to print');
  Assert.AreEqual(404, Integer(Get(HELPCHAT_API_PDF_PENDING, LToken).StatusCode),
    'and nothing kept');
  Ask(LToken, 'hello');
  Assert.AreEqual(200, Integer(Post(HELPCHAT_API_PDF, CONVERSATION, LToken).StatusCode));
  LResponse := Get(HELPCHAT_API_PDF_PENDING, LToken);
  Assert.AreEqual(200, Integer(LResponse.StatusCode));
  Assert.IsTrue(THelpChatPrintableDoc.FromJson(LResponse.ContentAsString(TEncoding.UTF8), LDoc));
  Assert.Contains(LDoc.BodyHtml, 'hc-doc-turn-user', 'the question');
  Assert.Contains(LDoc.BodyHtml, 'hc-doc-turn-assistant', 'the reply');
  Assert.IsTrue(LDoc.ShowTitle, 'a conversation gets a title block');
  Assert.AreEqual('en', LDoc.LangCode);
  Assert.AreEqual('', LDoc.Css, 'the stylesheet is the client''s');
  Assert.AreEqual(404, Integer(Get(HELPCHAT_API_PDF_PENDING, LToken).StatusCode),
    'handed out once');
end;

procedure TRemoteTests.Transport_PrintsTheDocumentThePageAskedFor;
var
  LTransport: IHelpChatTransport;
  LRemote: THelpChatRemoteTransport;
  LToken: string;
  LGot: THelpChatPrintableDoc;
  LOnMainThread: Boolean;
  LHeaders: TNetHeaders;
  LBody: TStringStream;
  I: Integer;
begin
  LGot := Default(THelpChatPrintableDoc);
  LOnMainThread := False;
  StartServer;
  LRemote := THelpChatRemoteTransport.Create(Url(''), TEST_APP_KEY);
  LTransport := LRemote;
  LTransport.SetOnUiCommand(
    procedure(const ACommand: string)
    begin
      Assert.Fail('the document is the transport''s, not a command: ' + ACommand);
    end);
  LTransport.SetOnPdfRequest(
    procedure(const ADoc: THelpChatPrintableDoc)
    begin
      LGot := ADoc;
      LOnMainThread := TThread.CurrentThread.ThreadID = MainThreadID;
    end);
  LTransport.Start;
  try
    LToken := LTransport.GetPanelUrl.Substring(LTransport.GetPanelUrl.IndexOf('=') + 1);
    Ask(LToken, 'what is **this**');
    // What the page does: asks the server, then tells its host.
    Assert.AreEqual(200, Integer(Post(HELPCHAT_API_PDF, HELPCHAT_FIELD_PDF_KIND + '=' +
      HELPCHAT_PDF_KIND_CONVERSATION, LToken).StatusCode), 'the client said it prints');
    LBody := TStringStream.Create('', TEncoding.UTF8);
    try
      LHeaders := [TNetHeader.Create(HELPCHAT_TOKEN_HEADER, LRemote.HostChannel.Token)];
      Assert.AreEqual(204, Integer(FClient.Post(LRemote.HostChannel.GetOrigin +
        HELPCHAT_API_UI + HELPCHAT_UI_PDF, LBody, nil, LHeaders).StatusCode));
    finally
      LBody.Free;
    end;
    for I := 1 to 300 do
    begin
      CheckSynchronize(10);
      if LGot.BodyHtml <> '' then
        Break;
    end;
    Assert.Contains(LGot.BodyHtml, 'hc-doc-turn-user', 'the conversation of the session');
    Assert.IsTrue(LOnMainThread, 'handed over on the main thread');
  finally
    LTransport.Stop;
  end;
end;

procedure TRemoteTests.Transport_ChatsAttachmentsAndCommands_FromCode;
var
  LTransport: IHelpChatTransport;
  LRemote: THelpChatRemoteTransport;
  LToken, LTitle, LError, LFile, LFirst: string;
  LItems: TArray<THelpChatChatInfo>;
  LInfo: THelpChatChatInfo;
begin
  StartServer(hssDisk);
  LRemote := THelpChatRemoteTransport.Create(Url(''), TEST_APP_KEY);
  LTransport := LRemote;
  LTransport.Start;
  try
    // Anonymous: nobody can come back to the chats, and there are none.
    Assert.IsFalse(LRemote.Chats(LItems, LTitle), 'an anonymous session keeps no history');
    LTransport.Stop;
    LRemote.UserId := 'carl';
    LTransport.Start;

    LToken := LTransport.GetPanelUrl.Substring(LTransport.GetPanelUrl.IndexOf('=') + 1);
    Ask(LToken, 'first');
    Post(HELPCHAT_API_CLEAR, '', LToken);
    Ask(LToken, 'second');
    Assert.IsTrue(LRemote.Chats(LItems, LTitle));
    Assert.AreEqual(2, Length(LItems));
    Assert.AreEqual('second', LTitle, 'the open chat');
    LFirst := '';
    for LInfo in LItems do
      if LInfo.Title = 'first' then
        LFirst := LInfo.Id;
    Assert.AreNotEqual('', LFirst);

    Assert.IsTrue(LRemote.OpenChat(LFirst, LTitle));
    Assert.AreEqual('first', LTitle, 'the title of the chat brought back');
    Assert.IsFalse(LRemote.OpenChat('nothing', LTitle), 'a chat that is not kept');
    Assert.IsTrue(LRemote.RenameChat('Renamed', LTitle));
    Assert.AreEqual('Renamed', LTitle);
    Assert.IsTrue(LRemote.PinChat('Renamed', True, LTitle));
    Assert.IsTrue(LRemote.Chats(LItems, LTitle));
    for LInfo in LItems do
      if LInfo.Id = 'Renamed' then
        Assert.IsTrue(LInfo.Pinned, 'pinned');
    Assert.IsTrue(LRemote.DeleteChat('second', LTitle));
    Assert.IsTrue(LRemote.Chats(LItems, LTitle));
    Assert.AreEqual(1, Length(LItems));

    // The command runs where the engine is, as plain text.
    Assert.AreNotEqual('', LRemote.ExplainCommand(hccPages, ''));
    Assert.AreEqual('', LRemote.ExplainCommand(hccCheck, ''),
      'a command the session does not enable answers nothing');

    // Attachments are the server's: off there, refused with its sentence.
    LFile := TPath.Combine(FFolder, 'contract.txt');
    TDirectory.CreateDirectory(FFolder);
    TFile.WriteAllText(LFile, 'Customer code ZX-4471', TEncoding.UTF8);
    Assert.IsFalse(LRemote.AttachFile(LFile, LError));
    Assert.AreNotEqual('', LError, 'the server says why');
    FSettings.Attachments.Enabled := True;
    Assert.IsTrue(LRemote.AttachFile(LFile, LError), LError);
    Assert.Contains(Get(HELPCHAT_API_ATTACHMENTS, LToken).ContentAsString(TEncoding.UTF8),
      'contract.txt');
    Assert.IsFalse(LRemote.AttachFile(TPath.Combine(FFolder, 'missing.txt'), LError));
    Assert.Contains(LError, 'missing.txt', 'a file that is not there is named');
  finally
    LTransport.Stop;
  end;
end;

procedure TRemoteTests.Transport_ModelAndLanguage_FromCode;
var
  LTransport: IHelpChatTransport;
  LRemote: THelpChatRemoteTransport;
  LModels: TArray<THelpChatModelInfo>;
  LHeaders: TNetHeaders;
  LBody: TStringStream;
  I: Integer;

  function ActiveModel: string;
  var
    LInfo: THelpChatModelInfo;
  begin
    Result := '';
    for LInfo in LRemote.Models do
      if LInfo.Active then
        Result := LInfo.Name;
  end;

begin
  with FSettings.Models.Add do
  begin
    Name := 'Echo';
    Provider := TEST_PROVIDER_ECHO;
  end;
  with FSettings.Models.Add do
  begin
    Name := 'Context';
    Provider := TEST_PROVIDER_CONTEXT;
  end;
  FSettings.Languages := [hclEnglish, hclItalian];
  StartServer(hssDisk);
  LRemote := THelpChatRemoteTransport.Create(Url(''), TEST_APP_KEY);
  LTransport := LRemote;
  LRemote.UserId := 'carl';
  LTransport.Start;
  try
    Assert.AreEqual(Ord(hclAuto), Ord(LRemote.Language), 'no session yet');
    // Asking opens the session: the models of the server, not of the client.
    LModels := LRemote.Models;
    Assert.AreEqual(2, Length(LModels));
    Assert.AreEqual(Ord(hclEnglish), Ord(LRemote.Language), 'POST /session says it');
    Assert.AreEqual('Echo', ActiveModel);
    Assert.IsTrue(LRemote.SelectModel('Context'));
    Assert.AreEqual('Context', ActiveModel);
    Assert.IsFalse(LRemote.SelectModel('Nobody'));
    Assert.IsTrue(LRemote.SelectLanguage(hclItalian));
    Assert.AreEqual(Ord(hclItalian), Ord(LRemote.Language));
    Assert.IsFalse(LRemote.SelectLanguage(hclFrench), 'not offered');
    Assert.AreEqual(Ord(hclItalian), Ord(LRemote.Language));

    // The page switched the language: it tells the host channel, which
    // carries the code to the transport.
    LHeaders := [TNetHeader.Create(HELPCHAT_TOKEN_HEADER, LRemote.HostChannel.Token)];
    LBody := TStringStream.Create('');
    try
      Assert.AreEqual(204, Integer(FClient.Post(LRemote.HostChannel.GetOrigin + HELPCHAT_API_UI +
        'language?code=en', LBody, nil, LHeaders).StatusCode));
    finally
      LBody.Free;
    end;
    for I := 1 to 200 do
    begin
      CheckSynchronize(10);
      if LRemote.Language = hclEnglish then
        Break;
    end;
    Assert.AreEqual(Ord(hclEnglish), Ord(LRemote.Language));
  finally
    LTransport.Stop;
  end;

  // The next session of carl starts with what he picked.
  LRemote := THelpChatRemoteTransport.Create(Url(''), TEST_APP_KEY);
  LTransport := LRemote;
  LRemote.UserId := 'carl';
  LTransport.Start;
  try
    Assert.AreEqual('Context', ActiveModel);
    Assert.AreEqual(Ord(hclItalian), Ord(LRemote.Language),
      'the page told the channel, not the server: the server still has Italian');
  finally
    LTransport.Stop;
  end;
end;

procedure TRemoteTests.Transport_SessionTheServerExpired_IsOpenedAgain;
var
  LTransport: IHelpChatTransport;
  LRemote: THelpChatRemoteTransport;
  LContext: THelpChatContext;
  LFirstUrl: string;
begin
  StartServer;
  LRemote := THelpChatRemoteTransport.Create(Url(''), TEST_APP_KEY);
  LTransport := LRemote;
  LRemote.UseHostChannel := False;
  LTransport.Start;
  try
    LFirstUrl := LTransport.GetPanelUrl;
    Assert.AreEqual(1, FServer.SessionCount);
    // The server ends the session behind the back of the client.
    FServer.IdleSeconds := 1;
    Sleep(1500);
    FServer.Sweep;
    Assert.AreEqual(0, FServer.SessionCount);
    FServer.IdleSeconds := 3600;
    // The next call of the session is answered 403: the transport opens a
    // new one instead of keeping a token nobody knows.
    LContext := Default(THelpChatContext);
    LContext.ScreenLabel := 'Orders';
    LTransport.SetContext(LContext);
    Assert.AreEqual(1, FServer.SessionCount, 'a new session');
    Assert.AreNotEqual(LFirstUrl, LTransport.GetPanelUrl, 'with a new token, so the page is reloaded');
    Assert.AreEqual(200, FClient.Get(LTransport.GetPanelUrl).StatusCode);
  finally
    LTransport.Stop;
  end;
end;

procedure TRemoteTests.Session_EndedWhileARequestHoldsIt_IsNotFreedAtOnce;
var
  LToken: string;
  LResponse: IHTTPResponse;
begin
  // Ending a session retires it: the object stays until no request can be
  // using it. From outside that is one thing only - the server keeps
  // answering, and the token is refused from then on.
  StartServer;
  LToken := OpenSession('anna');
  FClient.CustomHeaders[HELPCHAT_TOKEN_HEADER] := LToken;
  LResponse := FClient.Post(Url(HELPCHAT_SESSION_END_PATH), TStringStream.Create('', TEncoding.UTF8, True));
  Assert.AreEqual(200, LResponse.StatusCode);
  Assert.AreEqual(0, FServer.SessionCount);
  LResponse := FClient.Get(Url(HELPCHAT_API_PREFIX + '/history'));
  Assert.AreEqual(403, LResponse.StatusCode, 'the token is no longer a session');
  FServer.Sweep; // the retired session is younger than the grace: still there, no harm
  FServer.Stop;  // and freed here
end;

procedure TRemoteTests.Transport_UnreachableServer_Raises;
var
  LTransport: IHelpChatTransport;
begin
  LTransport := THelpChatRemoteTransport.Create('http://127.0.0.1:1', TEST_APP_KEY);
  // Nothing is listening there, but an application must still start: the
  // failure belongs to the moment the user asks for help, not to the splash
  // screen.
  LTransport.Start;
  Assert.IsTrue(LTransport.IsActive);
  Assert.WillRaise(
    procedure
    begin
      LTransport.GetPanelUrl;
    end, EHelpChatError, 'opening the panel says the server is unreachable');
end;

procedure TRemoteTests.Profiles_EachHasItsEngine_UnknownOnesGetTheDefault;
var
  LOrders, LAgain, LUnknown, LNone: string;
begin
  StartServer(hssMemory, True);
  LOrders := OpenSession('', TEST_APP_KEY, '&profile=Orders');
  Assert.Contains(Ask(LOrders, 'hi'), 'ctx:', 'the engine of the profile answers');
  // The same profile, written another way: the same engine, not a second one.
  LAgain := OpenSession('', TEST_APP_KEY, '&profile=orders');
  Assert.Contains(Ask(LAgain, 'hi'), 'ctx:');
  Assert.AreEqual(1, FProfileCalls, 'the handler is asked once per profile');
  Assert.AreEqual(1, Integer(Length(HealthProfiles)), 'one engine of a profile is running');
  Assert.AreEqual('Orders', HealthProfiles[0]);
  // A profile the configuration does not define, and no profile at all: the
  // default assistant, and no engine is created for the unknown name.
  LUnknown := OpenSession('', TEST_APP_KEY, '&profile=Nobody');
  Assert.Contains(Ask(LUnknown, 'hi'), 'echo:hi', 'an unknown profile gets the default engine');
  LNone := OpenSession('');
  Assert.Contains(Ask(LNone, 'hi'), 'echo:hi');
  Assert.AreEqual(1, Integer(Length(HealthProfiles)), 'no engine for a name nobody defined');
end;

procedure TRemoteTests.Profiles_WithoutAHandler_TheDefaultAnswersAll;
var
  LToken: string;
begin
  StartServer; // no OnProfileSettings
  LToken := OpenSession('', TEST_APP_KEY, '&profile=Orders');
  Assert.Contains(Ask(LToken, 'hi'), 'echo:hi', 'the default engine answers every profile');
  Assert.AreEqual(0, FProfileCalls);
  Assert.AreEqual(0, Integer(Length(HealthProfiles)));
end;

procedure TRemoteTests.Profiles_TheSameUser_HasOneConversationPerProfile;
var
  LDefault, LOrders: string;
  LFiles: TArray<string>;
begin
  // The one conversation file of before: the history is tested apart.
  FSettings.MaxStoredChats := 0;
  StartServer(hssDisk, True);
  LDefault := OpenSession('bob');
  LOrders := OpenSession('bob', TEST_APP_KEY, '&profile=Orders');
  Assert.Contains(Ask(LDefault, 'one'), 'echo:one|n=1');
  Assert.Contains(Ask(LOrders, 'two'), 'ctx:', 'the expert of the profile');
  // Same user, two assistants: two conversations, neither sees the other.
  Assert.DoesNotContain(Get(HELPCHAT_API_HISTORY, LOrders).ContentAsString(TEncoding.UTF8),
    'echo:one');
  Assert.DoesNotContain(Get(HELPCHAT_API_HISTORY, LDefault).ContentAsString(TEncoding.UTF8),
    'ctx:');
  // Ending the session of one profile leaves the other conversation alone.
  Post(HELPCHAT_SESSION_END_PATH, '', LOrders);
  Assert.Contains(Get(HELPCHAT_API_HISTORY, LDefault).ContentAsString(TEncoding.UTF8),
    'echo:one', 'the conversation of the default assistant is still there');
  StopServer;
  LFiles := TDirectory.GetFiles(FFolder, '*.json');
  Assert.AreEqual(2, Integer(Length(LFiles)), 'one file per assistant of bob');
end;

procedure TRemoteTests.Transport_SendsTheProfile;
var
  LTransport: THelpChatRemoteTransport;
  LIntf: IHelpChatTransport;
begin
  StartServer(hssMemory, True);
  LTransport := THelpChatRemoteTransport.Create(Url(''), TEST_APP_KEY);
  LIntf := LTransport;
  LTransport.UseHostChannel := False;
  LTransport.Profile := 'Orders';
  LIntf.Start;
  LIntf.GetPanelUrl; // opens the session
  Assert.AreEqual('Orders', LTransport.ServerProfile, 'the server answers as that profile');
  Assert.AreEqual(1, Integer(Length(HealthProfiles)));
  LIntf.Stop;
  // A profile the server does not have: the session opens anyway, on the
  // default assistant, and the transport can tell.
  LTransport.Profile := 'Nobody';
  LIntf.Start;
  LIntf.GetPanelUrl;
  Assert.AreEqual('', LTransport.ServerProfile, 'the default assistant answered');
  LIntf.Stop;
end;

const
  TOOL_OPEN = '{"name":"open_screen","description":"Opens a screen",' +
    '"input_schema":{"type":"object","properties":{"name":{"type":"string"}}}}';

procedure TRemoteTests.Relay_KeepsOfADeclarationOnlyWhatAnActionIs;
var
  LRelay: THelpChatActionRelay;
  LRef: IHelpChatActionInvoker;
  LError, LMany: string;
  I: Integer;
begin
  LRelay := THelpChatActionRelay.Create;
  LRef := LRelay;
  Assert.IsFalse(LRef.HasActions);
  Assert.AreEqual('[]', LRef.ToolsJson);

  // What a client adds to an action stays with the client, and a name
  // declared twice is one action.
  Assert.IsTrue(LRelay.SetTools('[{"name":"open_screen","description":"Opens a screen",' +
    '"cache_control":{"type":"ephemeral"},"input_schema":{"type":"object","properties":{}}},' +
    '{"name":"OPEN_SCREEN","description":"again","input_schema":{}},' +
    '{"name":"save","input_schema":{"type":"object"}}]', LError), LError);
  Assert.IsTrue(LRef.HasActions);
  Assert.AreEqual('[{"name":"open_screen","description":"Opens a screen",' +
    '"input_schema":{"type":"object","properties":{}}},' +
    '{"name":"save","description":"","input_schema":{"type":"object"}}]', LRef.ToolsJson);

  // The configuration of the server narrows, case apart.
  LRelay.Allowed := ['Save', 'nobody_declared_this'];
  Assert.AreEqual('[{"name":"save","description":"","input_schema":{"type":"object"}}]',
    LRef.ToolsJson);
  LRelay.Allowed := ['something_else'];
  Assert.IsFalse(LRef.HasActions);
  LRelay.Allowed := nil;

  // A text that is not a declaration changes nothing.
  Assert.IsFalse(LRelay.SetTools('{"name":"x"}', LError));
  Assert.AreEqual('the actions are not a JSON array', LError);
  Assert.IsFalse(LRelay.SetTools('[{"name":"has space","input_schema":{}}]', LError));
  Assert.IsFalse(LRelay.SetTools('[{"name":"x"}]', LError));
  Assert.AreEqual('the action "x" has no input_schema', LError);
  Assert.IsFalse(LRelay.SetTools('[{"name":"' + StringOfChar('a', 65) + '","input_schema":{}}]', LError));
  Assert.IsFalse(LRelay.SetTools('not json at all', LError));
  LMany := '';
  for I := 0 to HELPCHAT_RELAY_MAX_ACTIONS do
    LMany := LMany + Format(',{"name":"a%d","input_schema":{}}', [I]);
  Assert.IsFalse(LRelay.SetTools('[' + LMany.Substring(1) + ']', LError));
  Assert.AreEqual('too many actions', LError);
  Assert.Contains(LRef.ToolsJson, '"open_screen"', 'the declaration of before is still there');

  // An empty one takes everything away.
  Assert.IsTrue(LRelay.SetTools('', LError));
  Assert.IsFalse(LRef.HasActions);
end;

procedure TRemoteTests.Relay_ACallWaitsForTheClient;
var
  LRelay: THelpChatActionRelay;
  LRef: IHelpChatActionInvoker;
  LError, LResult, LCalls, LId: string;
  LOutcome: THelpChatActionOutcome;
  LCancel: IHelpChatCancelToken;
  LThread: TThread;
  LValue: TJSONValue;

  procedure StartCall(const AName: string);
  begin
    LOutcome := aoFailed;
    LResult := '';
    LThread := TThread.CreateAnonymousThread(
      procedure
      begin
        LOutcome := LRef.Invoke(AName, '{"name":"Orders"}', LCancel, LResult);
      end);
    LThread.FreeOnTerminate := False;
    LThread.Start;
  end;

  procedure EndCall;
  begin
    LThread.WaitFor;
    FreeAndNil(LThread);
  end;

  function TakeOne: string;
  begin
    Assert.IsTrue(WaitFor(
      function: Boolean
      begin
        Result := LRelay.HasUndelivered;
      end), 'the call is waiting');
    LCalls := LRelay.TakeCallsJson;
    LValue := TJSONObject.ParseJSONValue(LCalls);
    try
      Result := TJSONObject(LValue).GetValue<string>('calls[0].id');
      Assert.AreEqual('open_screen', TJSONObject(LValue).GetValue<string>('calls[0].name'));
      Assert.AreEqual('{"name":"Orders"}', TJSONObject(LValue).GetValue<string>('calls[0].args'));
    finally
      LValue.Free;
    end;
    Assert.IsFalse(LRelay.HasUndelivered, 'a call is handed out once');
    Assert.AreEqual('{"calls":[]}', LRelay.TakeCallsJson);
  end;

begin
  LRelay := THelpChatActionRelay.Create;
  LRef := LRelay;
  Assert.IsTrue(LRelay.SetTools('[' + TOOL_OPEN + ']', LError), LError);
  LCancel := THelpChatCancelToken.Create;

  // The client takes the call, runs it and answers.
  StartCall('open_screen');
  LId := TakeOne;
  Assert.IsTrue(LRelay.Complete(LId, aoDone, 'opened ' + StringOfChar('x', 5000)));
  Assert.IsFalse(LRelay.Complete(LId, aoDone, 'twice'), 'answered once');
  EndCall;
  Assert.AreEqual(aoDone, LOutcome);
  Assert.AreEqual(HELPCHAT_DEF_ACTION_RESULT_MAXCHARS, Length(LResult),
    'the result of a client is cut here too');

  // What was not declared never reaches the client.
  Assert.AreEqual(aoUnknown, LRef.Invoke('delete_everything', '{}', nil, LResult));
  Assert.IsFalse(LRelay.HasUndelivered);

  // A client that does not answer: the model is told, and an answer that
  // comes afterwards is refused.
  LRelay.TimeoutMs := 300;
  StartCall('open_screen');
  LId := TakeOne;
  EndCall;
  Assert.AreEqual(aoTimeout, LOutcome);
  Assert.IsFalse(LRelay.Complete(LId, aoDone, 'late'));
  LRelay.TimeoutMs := HELPCHAT_RELAY_DEF_TIMEOUT_MS;

  // The reply is cancelled while the client has the call.
  StartCall('open_screen');
  LId := TakeOne;
  LCancel.Cancel;
  EndCall;
  Assert.AreEqual(aoCancelled, LOutcome);
  LCancel := nil;

  // The session ends: whoever waits is answered, and nothing is queued any more.
  StartCall('open_screen');
  LId := TakeOne;
  LRelay.Close;
  EndCall;
  Assert.AreEqual(aoCancelled, LOutcome);
  Assert.AreEqual(aoCancelled, LRef.Invoke('open_screen', '{}', nil, LResult));
  Assert.IsFalse(LRef.HasActions);
end;

procedure TRemoteTests.ClientActions_TheEndpointsOfAServer;
var
  LToken: string;
  LOutcome: THelpChatActionOutcome;
begin
  StartServer;
  LToken := OpenSession('carl');

  Assert.AreEqual('{"calls":[]}', Get(HELPCHAT_API_ACTIONS_PENDING, LToken).ContentAsString(TEncoding.UTF8),
    'nothing declared, nothing waiting');
  Assert.AreEqual(200, Integer(Post(HELPCHAT_API_ACTIONS,
    'tools=' + HelpChatFormEncode('[' + TOOL_OPEN + ']'), LToken).StatusCode));
  Assert.AreEqual(400, Integer(Post(HELPCHAT_API_ACTIONS, 'tools=nonsense', LToken).StatusCode));
  Assert.Contains(Post(HELPCHAT_API_ACTIONS, 'tools=nonsense', LToken).ContentAsString(TEncoding.UTF8),
    'not a JSON array');
  Assert.AreEqual(410, Integer(Post(HELPCHAT_API_ACTIONS_RESULT,
    'id=nobody&outcome=done&result=x', LToken).StatusCode), 'nobody waits for that call');
  Assert.AreEqual(400, Integer(Post(HELPCHAT_API_ACTIONS_RESULT,
    'id=nobody&outcome=perhaps', LToken).StatusCode));
  Assert.AreEqual(403, Integer(Post(HELPCHAT_API_ACTIONS, 'tools=', 'not-a-token').StatusCode));

  // A server that takes no actions from its clients: not a 403, which a
  // client reads as a session that is gone.
  FServer.ClientActions := False;
  Assert.AreEqual(405, Integer(Post(HELPCHAT_API_ACTIONS,
    'tools=' + HelpChatFormEncode('[' + TOOL_OPEN + ']'), LToken).StatusCode));

  // The names travel as they are written.
  Assert.IsTrue(HelpChatActionOutcomeFromName(' Denied ', LOutcome));
  Assert.AreEqual(aoDenied, LOutcome);
  for LOutcome := Low(THelpChatActionOutcome) to High(THelpChatActionOutcome) do
    Assert.AreNotEqual('', HelpChatActionOutcomeName(LOutcome));
end;

procedure TRemoteTests.ClientActions_AModelOnTheServer_RunsAnActionOfTheClient;
var
  LTransport: IHelpChatTransport;
  LRemote: THelpChatRemoteTransport;
  LBroker: THelpChatActionBroker;
  LBrokerRef: IHelpChatActionInvoker;
  LToken, LOpened: string;
  LOnMainThread: Boolean;
  LSignals: Integer;

  // What the page does: it sends the question, polls the reply and, when
  // the server says a call is waiting, tells its host through the channel.
  // The loop also plays the application, running what its broker queued.
  function AskAsThePage(const AText: string): string;
  var
    LHtml, LId: string;
    LMatch: TMatch;
    LResponse: IHTTPResponse;
    LBody: TStringStream;
    LHeaders: TNetHeaders;
    I: Integer;
  begin
    LHtml := Post(HELPCHAT_API_SEND, 'message=' + HelpChatFormEncode(AText), LToken).ContentAsString(TEncoding.UTF8);
    LMatch := TRegEx.Match(LHtml, 'data-msgid="([^"]+)"[^>]*data-pending');
    Assert.IsTrue(LMatch.Success, 'the send returns a pending assistant bubble: ' + LHtml);
    LId := LMatch.Groups[1].Value;
    for I := 1 to 500 do
    begin
      LResponse := Get(HELPCHAT_API_POLL + LId, LToken);
      LHtml := LResponse.ContentAsString(TEncoding.UTF8);
      if (LHtml <> '') and not LHtml.Contains('data-pending') then
        Break;
      if LResponse.HeaderValue[HELPCHAT_ACTIONS_HEADER] <> '' then
      begin
        Inc(LSignals);
        LHeaders := [TNetHeader.Create(HELPCHAT_TOKEN_HEADER, LRemote.HostChannel.Token)];
        LBody := TStringStream.Create('', TEncoding.UTF8);
        try
          Assert.AreEqual(204, Integer(FClient.Post(LRemote.HostChannel.GetOrigin +
            HELPCHAT_API_UI + HELPCHAT_UI_ACTIONS, LBody, nil, LHeaders).StatusCode));
        finally
          LBody.Free;
        end;
      end;
      CheckSynchronize(10);
      LBroker.ExecutePending;
    end;
    Result := LHtml;
  end;

begin
  FSettings.Provider := TEST_PROVIDER_ACTOR;
  StartServer;
  LBroker := THelpChatActionBroker.Create;
  LBrokerRef := LBroker;
  LBroker.Add('open_screen', 'Opens a screen of the application',
    [THelpChatActionParam.Create('name', 'Name of the screen')],
    procedure(const AArgs: THelpChatActionArgs; var AResult: string)
    begin
      LOpened := AArgs.AsString('name');
      LOnMainThread := TThread.CurrentThread.ThreadID = MainThreadID;
      AResult := 'opened ' + LOpened;
    end, False);
  LRemote := THelpChatRemoteTransport.Create(Url(''), TEST_APP_KEY);
  LTransport := LRemote;
  LTransport.SetActions(LBrokerRef);
  LTransport.Start;
  try
    LSignals := 0;
    LToken := LTransport.GetPanelUrl.Substring(LTransport.GetPanelUrl.IndexOf('=') + 1);
    // Declared with the session: the model on the server calls it, the
    // handler runs here, on the main thread, and the model reads its answer.
    Assert.Contains(AskAsThePage('do:open_screen:{"name":"Orders"}'), 'opened Orders');
    Assert.AreEqual('Orders', LOpened);
    Assert.IsTrue(LOnMainThread, 'the handler ran on the main thread of the client');
    Assert.IsTrue(LSignals >= 1, 'the poll said a call was waiting');

    // Two actions in one reply: the second is taken after the first.
    LOpened := '';
    Assert.Contains(AskAsThePage('do:open_screen:{"name":"Leads"}|do:open_screen:{"name":"Accounts"}'),
      'opened Accounts');

    // An action the application registers later is declared with the next
    // context; one the server does not allow is never offered.
    LBroker.Add('close_screen', 'Closes the screen',
      procedure(const AArgs: THelpChatActionArgs; var AResult: string)
      begin
        AResult := 'closed';
      end, False);
    LTransport.SetContext(Default(THelpChatContext));
    Assert.Contains(AskAsThePage('do:close_screen'), 'closed');
    FEngine.Settings.AllowedActions := 'close_screen';
    LBroker.Remove('close_screen');
    LTransport.SetContext(Default(THelpChatContext));
    LOpened := '';
    Assert.DoesNotContain(AskAsThePage('do:open_screen:{"name":"Orders"}'), 'opened');
    Assert.AreEqual('', LOpened, 'what the configuration of the server forbids never runs');
  finally
    LTransport.Stop;
  end;
end;

initialization
  THelpChatProviderRegistry.RegisterProvider(TEST_PROVIDER_CONTEXT, TContextProvider);

finalization
  THelpChatProviderRegistry.UnregisterProvider(TEST_PROVIDER_CONTEXT);

end.
