unit HelpChatAI.Tests.GroundingOnDemand;

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  IdContext,
  IdCustomHTTPServer,
  IdHTTPServer,
  HelpChatAI.Types,
  HelpChatAI.Messages,
  HelpChatAI.Settings,
  HelpChatAI.Actions,
  HelpChatAI.Provider;

type
  /// <summary>The manual read on demand (<c>GroundingMode</c> onDemand): the
  /// question carries the titles of the pages found, and the model reads
  /// their text with the tool <c>search_manual</c>.</summary>
  [TestFixture]
  TGroundingOnDemandTests = class
  strict private
    FServer: TIdHTTPServer;
    FLock: TCriticalSection;
    FRequests: TList<string>;
    FRounds: TArray<string>;
    procedure ServeRound(AContext: TIdContext; ARequestInfo: TIdHTTPRequestInfo;
      AResponseInfo: TIdHTTPResponseInfo);
    function Request(const AIndex: Integer): string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure Always_IsTheDefault_OnDemandTravelsInJson;
    [Test] procedure OnDemand_TheToolIsOffered_OnlyWhereItCanBeRead;
    [Test] procedure OnDemand_TheQuestionCarriesTheTitles_NotTheText;
    [Test] procedure SearchManual_ReturnsTheExcerpts_AndIsNoAction;
    [Test] procedure SearchManual_GoesAfterTheActions_WithItsRule;
    [Test] procedure Always_DeclaresNoTool;
    [Test] procedure Claude_ReadsTheManual_ThenAnswers;
  end;

implementation

uses
  System.JSON,
  HelpChatAI.DocIndex,
  HelpChatAI.Provider.Claude,
  HelpChatAI.Tests.Helpers;

type
  /// <summary>A provider that declares tools, to call what the base class
  /// does for every provider.</summary>
  TManualProvider = class(THelpChatProviderBase)
  public
    function GetName: string; override;
    function SupportsActions: Boolean; override;
    function Generate(const AHistory: TArray<THelpChatMessage>;
      const AContext: THelpChatContext; const AOnToken: THelpChatTokenProc;
      const ACancel: IHelpChatCancelToken): string; override;
    function Tools(const AContext: THelpChatContext; const AMaxRounds: Integer): string;
    function Rule: string;
    function Call(const AName, AArgsJson: string; out AResult: string): THelpChatActionOutcome;
  end;

function TManualProvider.GetName: string;
begin
  Result := 'manual-test';
end;

function TManualProvider.SupportsActions: Boolean;
begin
  Result := True;
end;

function TManualProvider.Generate(const AHistory: TArray<THelpChatMessage>;
  const AContext: THelpChatContext; const AOnToken: THelpChatTokenProc;
  const ACancel: IHelpChatCancelToken): string;
begin
  Result := '';
end;

function TManualProvider.Tools(const AContext: THelpChatContext;
  const AMaxRounds: Integer): string;
begin
  Result := PrepareTools(AContext, AMaxRounds);
end;

function TManualProvider.Rule: string;
begin
  Result := ToolsRule;
end;

function TManualProvider.Call(const AName, AArgsJson: string;
  out AResult: string): THelpChatActionOutcome;
begin
  Result := InvokeAction(AName, AArgsJson, nil, AResult);
end;

function NewRetriever: IHelpChatRetriever;
var
  LIndex: THelpChatDocIndex;
begin
  LIndex := THelpChatDocIndex.Create;
  Result := LIndex;
  Assert.IsTrue(LIndex.LoadFromFile(TestDataFile('help-index.json')), LIndex.LastError);
end;

function Question(const AText: string): TArray<THelpChatMessage>;
begin
  SetLength(Result, 1);
  Result[0] := Default(THelpChatMessage);
  Result[0].Role := hcrUser;
  Result[0].Content := AText;
end;

/// <summary>A round of the Messages API that asks for search_manual.</summary>
function ToolRound(const AQuery: string): string;
begin
  Result :=
    'event: message_start'#10 +
    'data: {"type":"message_start","message":{"model":"claude-haiku-5-5","id":"m1",' +
      '"type":"message","role":"assistant","content":[],"usage":{"input_tokens":10,"output_tokens":1}}}'#10#10 +
    'event: content_block_start'#10 +
    'data: {"type":"content_block_start","index":0,"content_block":{"type":"tool_use",' +
      '"id":"toolu_1","name":"search_manual","input":{}}}'#10#10 +
    'event: content_block_delta'#10 +
    'data: {"type":"content_block_delta","index":0,"delta":{"type":"input_json_delta",' +
      '"partial_json":"{\"query\": \"' + AQuery + '\"}"}}'#10#10 +
    'event: content_block_stop'#10 +
    'data: {"type":"content_block_stop","index":0}'#10#10 +
    'event: message_delta'#10 +
    'data: {"type":"message_delta","delta":{"stop_reason":"tool_use"},"usage":{"output_tokens":5}}'#10#10 +
    'event: message_stop'#10 +
    'data: {"type":"message_stop"}'#10#10;
end;

/// <summary>A round of the Messages API that answers with AText.</summary>
function TextRound(const AText: string): string;
begin
  Result :=
    'event: message_start'#10 +
    'data: {"type":"message_start","message":{"model":"claude-haiku-5-5","id":"m2",' +
      '"type":"message","role":"assistant","content":[],"usage":{"input_tokens":10,"output_tokens":1}}}'#10#10 +
    'event: content_block_start'#10 +
    'data: {"type":"content_block_start","index":0,"content_block":{"type":"text","text":""}}'#10#10 +
    'event: content_block_delta'#10 +
    'data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"' +
      AText + '"}}'#10#10 +
    'event: content_block_stop'#10 +
    'data: {"type":"content_block_stop","index":0}'#10#10 +
    'event: message_delta'#10 +
    'data: {"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":5}}'#10#10 +
    'event: message_stop'#10 +
    'data: {"type":"message_stop"}'#10#10;
end;

{ TGroundingOnDemandTests }

procedure TGroundingOnDemandTests.Setup;
begin
  FLock := TCriticalSection.Create;
  FRequests := TList<string>.Create;
  FRounds := nil;
  FServer := TIdHTTPServer.Create(nil);
  FServer.Bindings.Add.SetBinding('127.0.0.1', 0); // any free port
  FServer.OnCommandGet := ServeRound;
  FServer.Active := True;
end;

procedure TGroundingOnDemandTests.TearDown;
begin
  FServer.Active := False;
  FServer.Free;
  FRequests.Free;
  FLock.Free;
end;

procedure TGroundingOnDemandTests.ServeRound(AContext: TIdContext;
  ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo);
var
  LBody: TBytes;
  LRound: Integer;
begin
  LBody := nil;
  if Assigned(ARequestInfo.PostStream) then
  begin
    ARequestInfo.PostStream.Position := 0;
    SetLength(LBody, ARequestInfo.PostStream.Size);
    if Length(LBody) > 0 then
      ARequestInfo.PostStream.ReadBuffer(LBody[0], Length(LBody));
  end;
  FLock.Enter;
  try
    FRequests.Add(TEncoding.UTF8.GetString(LBody));
    LRound := FRequests.Count - 1;
  finally
    FLock.Leave;
  end;
  if (ARequestInfo.Document <> '/v1/messages') or (LRound > High(FRounds)) then
  begin
    AResponseInfo.ResponseNo := 400;
    AResponseInfo.ContentType := 'application/json';
    AResponseInfo.ContentText := '{"type":"error","error":{"message":"unexpected request"}}';
    Exit;
  end;
  AResponseInfo.ResponseNo := 200;
  AResponseInfo.ContentType := 'text/event-stream';
  AResponseInfo.ContentStream := TBytesStream.Create(TEncoding.UTF8.GetBytes(FRounds[LRound]));
end;

function TGroundingOnDemandTests.Request(const AIndex: Integer): string;
begin
  FLock.Enter;
  try
    Result := FRequests[AIndex];
  finally
    FLock.Leave;
  end;
end;

procedure TGroundingOnDemandTests.Always_IsTheDefault_OnDemandTravelsInJson;
var
  LSettings, LCopy: THelpChatSettings;
  LJson: string;
begin
  LSettings := THelpChatSettings.Create;
  LCopy := THelpChatSettings.Create;
  try
    Assert.AreEqual(Ord(hgmAlways), Ord(LSettings.GroundingMode));
    Assert.AreEqual(HELPCHAT_MODEL_DEF_MANUAL_TOOL_RULE, LSettings.ManualToolRule);
    LJson := LSettings.SaveToJSON;
    Assert.Contains(LJson, '"GroundingMode": "always"');
    Assert.DoesNotContain(LJson, 'ManualToolRule', 'the rule of the library is not frozen');
    LSettings.GroundingMode := hgmOnDemand;
    LSettings.ManualToolRule := 'Read the manual first.';
    LCopy.LoadFromJSON(LSettings.SaveToJSON);
    Assert.AreEqual(Ord(hgmOnDemand), Ord(LCopy.GroundingMode));
    Assert.AreEqual('Read the manual first.', LCopy.ManualToolRule);
    // The identifier is read too, and anything else keeps what was there.
    LCopy.LoadFromJSON('{"GroundingMode": "hgmAlways"}');
    Assert.AreEqual(Ord(hgmAlways), Ord(LCopy.GroundingMode));
    LCopy.LoadFromJSON('{"GroundingMode": "sometimes"}');
    Assert.AreEqual(Ord(hgmAlways), Ord(LCopy.GroundingMode));
    LCopy.ManualToolRule := ' ';
    Assert.AreEqual(HELPCHAT_MODEL_DEF_MANUAL_TOOL_RULE,
      THelpChatProviderBase.ManualToolRuleOf(LCopy), 'an empty rule is the library''s');
  finally
    LCopy.Free;
    LSettings.Free;
  end;
end;

procedure TGroundingOnDemandTests.OnDemand_TheToolIsOffered_OnlyWhereItCanBeRead;
var
  LSettings: THelpChatSettings;
  LRetriever: IHelpChatRetriever;
  LBroker: THelpChatActionBroker;
  LInvoker: IHelpChatActionInvoker;
begin
  LSettings := THelpChatSettings.Create;
  try
    LSettings.GroundingMode := hgmOnDemand;
    LRetriever := NewRetriever;
    Assert.IsTrue(THelpChatProviderBase.OffersManualTool(LSettings, LRetriever, nil, 5));
    // A second request to read the result in.
    Assert.IsFalse(THelpChatProviderBase.OffersManualTool(LSettings, LRetriever, nil, 1));
    // An index to read.
    Assert.IsFalse(THelpChatProviderBase.OffersManualTool(LSettings, nil, nil, 5));
    // Pages to give.
    LSettings.Claude.GroundingMaxPages := 0;
    Assert.IsFalse(THelpChatProviderBase.OffersManualTool(LSettings, LRetriever, nil, 5));
    LSettings.Claude.GroundingMaxPages := 3;
    LSettings.GroundingMode := hgmAlways;
    Assert.IsFalse(THelpChatProviderBase.OffersManualTool(LSettings, LRetriever, nil, 5));
    LSettings.GroundingMode := hgmOnDemand;
    // An action of the application with the same name wins.
    LBroker := THelpChatActionBroker.Create;
    LInvoker := LBroker;
    LBroker.Add('open_screen', 'Opens a screen.',
      procedure(const AArgs: THelpChatActionArgs; var AResult: string) begin end, False);
    Assert.IsTrue(THelpChatProviderBase.OffersManualTool(LSettings, LRetriever, LInvoker, 5));
    LBroker.Add(HELPCHAT_MANUAL_TOOL_NAME, 'The search of the application.',
      procedure(const AArgs: THelpChatActionArgs; var AResult: string) begin end, False);
    Assert.IsFalse(THelpChatProviderBase.OffersManualTool(LSettings, LRetriever, LInvoker, 5));
  finally
    LSettings.Free;
  end;
end;

procedure TGroundingOnDemandTests.OnDemand_TheQuestionCarriesTheTitles_NotTheText;
var
  LSettings: THelpChatSettings;
  LRetriever: IHelpChatRetriever;
  LText: string;
begin
  LSettings := THelpChatSettings.Create;
  try
    LSettings.Language := hclEnglish;
    LRetriever := NewRetriever;
    LText := THelpChatProviderBase.BuildQuestionContext(Question('How do I export the grid?'),
      Default(THelpChatContext), LSettings, LRetriever, False, True);
    Assert.Contains(LText, HelpChatMsg(hcmManualPages, hclEnglish));
    Assert.Contains(LText, '- [Exporting the grid](grid/export.html)');
    Assert.DoesNotContain(LText, HelpChatMsg(hcmRelevantDocs, hclEnglish));
    Assert.DoesNotContain(LText, 'Source: [');
    // Without the tool, the excerpts as always.
    LText := THelpChatProviderBase.BuildQuestionContext(Question('How do I export the grid?'),
      Default(THelpChatContext), LSettings, LRetriever, False, False);
    Assert.Contains(LText, HelpChatMsg(hcmRelevantDocs, hclEnglish));
    Assert.Contains(LText, 'Source: [Exporting the grid](grid/export.html)');
  finally
    LSettings.Free;
  end;
end;

procedure TGroundingOnDemandTests.SearchManual_ReturnsTheExcerpts_AndIsNoAction;
var
  LSettings: THelpChatSettings;
  LProvider: TManualProvider;
  LKeep: IHelpChatProvider;
  LTools, LResult: string;
  I, J: Integer;
begin
  LSettings := THelpChatSettings.Create;
  try
    LSettings.GroundingMode := hgmOnDemand;
    LSettings.Language := hclEnglish;
    LProvider := TManualProvider.Create(LSettings, NewRetriever, nil);
    LKeep := LProvider;
    LTools := LProvider.Tools(Default(THelpChatContext), 5);
    Assert.IsTrue(LProvider.ManualTool);
    Assert.Contains(LTools, '"name":"search_manual"');
    Assert.Contains(LTools, '"required":["query"]');
    // No action of the application: its rule only, not the one of the actions.
    Assert.AreEqual(HELPCHAT_MODEL_DEF_MANUAL_TOOL_RULE, LProvider.Rule);
    Assert.AreEqual(Ord(aoDone), Ord(LProvider.Call('search_manual',
      '{"query": "export grid"}', LResult)));
    Assert.StartsWith(HelpChatMsg(hcmRelevantDocs, hclEnglish), LResult);
    Assert.Contains(LResult, 'Source: [Exporting the grid](grid/export.html)');
    // Not an action: the source line is still the engine's to add.
    Assert.AreEqual(0, LProvider.ActionsInvoked);
    Assert.AreEqual('grid/export.html', LProvider.ManualPages[0].Url);
    // The same page found again is not listed twice.
    LProvider.Call('search_manual', '{"query": "export the grid"}', LResult);
    for I := 0 to High(LProvider.ManualPages) do
      for J := I + 1 to High(LProvider.ManualPages) do
        Assert.AreNotEqual(LProvider.ManualPages[I].Url, LProvider.ManualPages[J].Url);
    // Nothing to search for, or nothing found.
    Assert.AreEqual(Ord(aoFailed), Ord(LProvider.Call('search_manual', '{}', LResult)));
    Assert.AreEqual(Ord(aoFailed), Ord(LProvider.Call('search_manual', '{"query": "exp', LResult)));
    Assert.AreEqual(Ord(aoDone), Ord(LProvider.Call('search_manual',
      '{"query": "zzqx"}', LResult)));
    Assert.Contains(LResult, 'The manual has no page about "zzqx".');
    Assert.AreEqual(0, LProvider.ActionsInvoked);
  finally
    LKeep := nil;
    LSettings.Free;
  end;
end;

procedure TGroundingOnDemandTests.SearchManual_GoesAfterTheActions_WithItsRule;
var
  LSettings: THelpChatSettings;
  LProvider: TManualProvider;
  LKeep: IHelpChatProvider;
  LBroker: THelpChatActionBroker;
  LInvoker: IHelpChatActionInvoker;
  LTools: string;
begin
  LSettings := THelpChatSettings.Create;
  try
    LSettings.GroundingMode := hgmOnDemand;
    LBroker := THelpChatActionBroker.Create;
    LInvoker := LBroker;
    LBroker.Add('open_screen', 'Opens a screen.',
      procedure(const AArgs: THelpChatActionArgs; var AResult: string) begin end, False);
    LProvider := TManualProvider.Create(LSettings, NewRetriever, LInvoker);
    LKeep := LProvider;
    LTools := LProvider.Tools(Default(THelpChatContext), 5);
    Assert.IsTrue(Pos('"name":"open_screen"', LTools) < Pos('"name":"search_manual"', LTools));
    Assert.IsTrue(Pos('"name":"open_screen"', LTools) > 0);
    // The rule of the actions, which nobody may change, then the one of the manual.
    Assert.AreEqual(HELPCHAT_MODEL_ACTIONS_RULE + sLineBreak + sLineBreak +
      HELPCHAT_MODEL_DEF_MANUAL_TOOL_RULE, LProvider.Rule);
  finally
    LKeep := nil;
    LSettings.Free;
  end;
end;

procedure TGroundingOnDemandTests.Always_DeclaresNoTool;
var
  LSettings: THelpChatSettings;
  LProvider: TManualProvider;
  LKeep: IHelpChatProvider;
  LResult: string;
begin
  LSettings := THelpChatSettings.Create;
  try
    LSettings.GroundingMode := hgmAlways;
    LProvider := TManualProvider.Create(LSettings, NewRetriever, nil);
    LKeep := LProvider;
    Assert.AreEqual('', LProvider.Tools(Default(THelpChatContext), 5));
    Assert.IsFalse(LProvider.ManualTool);
    Assert.AreEqual('', LProvider.Rule);
    // Asked anyway, it is nobody's action.
    Assert.AreEqual(Ord(aoUnknown), Ord(LProvider.Call('search_manual',
      '{"query": "export grid"}', LResult)));
  finally
    LKeep := nil;
    LSettings.Free;
  end;
end;

procedure TGroundingOnDemandTests.Claude_ReadsTheManual_ThenAnswers;
var
  LSettings: THelpChatSettings;
  LProvider: THelpChatClaudeProvider;
  LKeep: IHelpChatProvider;
  LReply, LFirst, LSecond, LContext: string;
  LJson: TJSONObject;
  LMessages: TJSONArray;
begin
  FRounds := [ToolRound('export grid'), TextRound('Use the Export button of the grid.')];
  LSettings := THelpChatSettings.Create;
  try
    LSettings.GroundingMode := hgmOnDemand;
    LSettings.Provider := 'claude';
    LSettings.Language := hclEnglish;
    LSettings.Claude.ApiKey := 'test-key';
    LSettings.Claude.BaseUrl := Format('http://127.0.0.1:%d', [FServer.Bindings[0].Port]);
    LProvider := THelpChatClaudeProvider.Create(LSettings, NewRetriever, nil);
    LKeep := LProvider;
    LReply := LProvider.Generate(Question('How do I export the grid?'),
      Default(THelpChatContext), nil, nil);
    Assert.AreEqual('Use the Export button of the grid.', LReply);
    Assert.AreEqual(2, FRequests.Count);
    LFirst := Request(0);
    LSecond := Request(1);
    LJson := TJSONObject.ParseJSONValue(LFirst) as TJSONObject;
    try
      Assert.Contains(LJson.GetValue('tools').ToJSON, '"name":"search_manual"');
      Assert.Contains(LJson.GetValue('system').ToJSON, 'The tool search_manual reads the manual');
      Assert.DoesNotContain(LJson.GetValue('system').ToJSON, 'You can also operate the application',
        'no action, no rule of the actions');
      // The question, then its context: the titles, not the text.
      LMessages := LJson.GetValue<TJSONArray>('messages');
      LContext := (LMessages.Items[1] as TJSONObject).GetValue<string>('content');
      Assert.Contains(LContext, '- [Exporting the grid](grid/export.html)');
      Assert.DoesNotContain(LContext, HelpChatMsg(hcmRelevantDocs, hclEnglish));
    finally
      LJson.Free;
    end;
    // The second request carries what the tool returned.
    Assert.Contains(LSecond, '"tool_use_id":"toolu_1"');
    Assert.Contains(LSecond, HelpChatMsg(hcmRelevantDocs, hclEnglish));
    Assert.Contains(LSecond, 'Source: [Exporting the grid](grid/export.html)');
    Assert.AreEqual(0, LProvider.ActionsInvoked);
    Assert.AreEqual('grid/export.html', LProvider.ManualPages[0].Url);
  finally
    LKeep := nil;
    LSettings.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TGroundingOnDemandTests);

end.
