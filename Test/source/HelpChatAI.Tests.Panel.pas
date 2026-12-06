unit HelpChatAI.Tests.Panel;

interface

uses
  DUnitX.TestFramework,
  HelpChatAI.Panel;

type
  [TestFixture]
  TPanelTests = class
  public
    [Test] procedure Resources_AreLinked;
    [Test] procedure Labels_AreLocalized;
    [Test] procedure Config_HasTokenAndLabels;
    [Test] procedure Page_IsComplete_NoPlaceholdersLeft;
    [Test] procedure Page_EscapesLabels;
    [Test] procedure ContextLine_TopOrBottom_AndSettingsInJson;
    [Test] procedure ChatTitleLine_TopFirst_BottomLast;
    [Test] procedure HeaderButtons_ShownByAScriptInTheBody;
    [Test] procedure Page_ThemeIsInjectedAfterTheStylesheet;
    [Test] procedure Assistant_EmptyNameFollowsTheLanguage;
    [Test] procedure Page_CarriesTheAssistantNameAndIcon;
    [Test] procedure Page_TakesOnlyADataImageIcon;
    [Test] procedure Template_Default_IsTheBuiltInLayout;
    [Test] procedure Template_ReplacesTheBody_NotThePage;
    [Test] procedure Template_GetsOnlyItsPlaceholders;
    [Test] procedure Template_Error_RequiredIdsAndWholePage;
    [Test] procedure Template_Issues_VersionAndMissingElements;
    [Test] procedure Template_File_MissingOrRefused_Raises;
    [Test] procedure Template_Preview_FillsAnyElement;
  end;

implementation

uses
  System.SysUtils,
  System.JSON,
  System.IOUtils,
  HelpChatAI.Types,
  HelpChatAI.Settings,
  HelpChatAI.Messages,
  HelpChatAI.Theme;

procedure TPanelTests.Resources_AreLinked;
begin
  Assert.IsTrue(THelpChatPanel.HasResources, 'HelpChatAI.Panel.res must be linked (run Tools\BuildResources.cmd)');
  Assert.Contains(THelpChatPanel.LoadResourceText(HELPCHAT_RES_HTML), '<!DOCTYPE html>');
  Assert.Contains(THelpChatPanel.LoadResourceText(HELPCHAT_RES_CSS), '.hc-chat-bubble');
  Assert.Contains(THelpChatPanel.LoadResourceText(HELPCHAT_RES_JS), 'window.hcAsk');
  Assert.Contains(THelpChatPanel.LoadResourceText(HELPCHAT_RES_HTMX), 'htmx');
end;

procedure TPanelTests.Labels_AreLocalized;
var
  LJson: TJSONObject;
begin
  LJson := TJSONObject.ParseJSONValue(THelpChatPanel.LabelsJson(hclItalian)) as TJSONObject;
  try
    Assert.AreEqual('Assistente', LJson.GetValue<string>('title'));
    Assert.AreEqual('Invia', LJson.GetValue<string>('send'));
    Assert.AreEqual(HelpChatMsg(hcmUiSendError, hclItalian), LJson.GetValue<string>('sendError'));
    // The copy button is the page alone: no engine, no host, so the labels
    // are the only thing it needs from this side.
    Assert.AreEqual('Copia la conversazione', LJson.GetValue<string>('copyConversation'));
    Assert.AreEqual(HelpChatMsg(hcmUiCopied, hclItalian), LJson.GetValue<string>('copied'));
    Assert.AreEqual(HelpChatMsg(hcmPdfUser, hclItalian), LJson.GetValue<string>('roleUser'),
      'the copied conversation names the two sides as the document does');
  finally
    LJson.Free;
  end;
  LJson := TJSONObject.ParseJSONValue(THelpChatPanel.LabelsJson(hclEnglish)) as TJSONObject;
  try
    Assert.AreEqual('Assistant', LJson.GetValue<string>('title'));
  finally
    LJson.Free;
  end;
end;

procedure TPanelTests.Config_HasTokenAndLabels;
var
  LOptions: THelpChatPanelOptions;
  LJson: TJSONObject;
begin
  LOptions := THelpChatPanelOptions.Default;
  LOptions.Token := 'abc123';
  LOptions.Language := hclEnglish;
  LOptions.PollIntervalMs := 500;
  LOptions.MaxPolls := 42;
  LJson := TJSONObject.ParseJSONValue(THelpChatPanel.ConfigJson(LOptions)) as TJSONObject;
  try
    Assert.AreEqual('abc123', LJson.GetValue<string>('token'));
    Assert.AreEqual('', LJson.GetValue<string>('apiBase'));
    Assert.AreEqual(500, LJson.GetValue<Integer>('pollMs'));
    Assert.AreEqual(42, LJson.GetValue<Integer>('maxPolls'));
    Assert.AreEqual('en', LJson.GetValue<string>('lang'));
    Assert.AreEqual('Send', (LJson.GetValue('labels') as TJSONObject).GetValue<string>('send'));
  finally
    LJson.Free;
  end;
end;

procedure TPanelTests.Page_IsComplete_NoPlaceholdersLeft;
var
  LOptions: THelpChatPanelOptions;
  LPage: string;
begin
  LOptions := THelpChatPanelOptions.Default;
  LOptions.Token := 'tok';
  LOptions.Language := hclItalian;
  LPage := THelpChatPanel.RenderPage(LOptions);
  Assert.DoesNotContain(LPage, '{{', 'every placeholder must be substituted');
  Assert.Contains(LPage, '<html lang="it">');
  Assert.Contains(LPage, '<title>Assistente</title>');
  Assert.Contains(LPage, '"token":"tok"');
  Assert.Contains(LPage, 'hx-get="/api/history"');
  Assert.Contains(LPage, 'hx-post="/api/send"');
  Assert.Contains(LPage, 'X-HelpChat-Token', 'the script sends the token header');
  Assert.Contains(LPage, 'var htmx=function()', 'htmx inlined');
  Assert.Contains(LPage, '.hc-chat-bubble', 'css inlined');
end;

procedure TPanelTests.Page_EscapesLabels;
var
  LOptions: THelpChatPanelOptions;
  LPage: string;
begin
  LOptions := THelpChatPanelOptions.Default;
  LOptions.Token := 'tok';
  LOptions.Language := hclEnglish;
  LOptions.ApiBase := 'https://help.example.com/chat';
  LPage := THelpChatPanel.RenderPage(LOptions);
  Assert.Contains(LPage, 'hx-post="https://help.example.com/chat/api/send"');
  Assert.Contains(LPage, '"apiBase":"https://help.example.com/chat"');
  Assert.Contains(LPage, 'placeholder="Ask a question about the application..."');
end;

procedure TPanelTests.HeaderButtons_ShownByAScriptInTheBody;
var
  LPage, LResult, LScript: string;
begin
  LPage := THelpChatPanel.RenderPage(THelpChatPanelOptions.Default);
  LResult := THelpChatPanel.WithHeaderButtons(LPage, '<svg id="flag"></svg>', 'Italiano',
    '<svg id="claude"></svg>', 'Claude', True);
  LScript := LResult.Substring(LResult.LastIndexOf('<script>'));
  Assert.Contains(LResult, '})();</script></body>', 'the script closes the body');
  Assert.Contains(LScript, '"hc-lang","<svg id=\"flag\"><\/svg>","Italiano"',
    'the SVG travels as a string, "</" escaped');
  Assert.Contains(LScript, '"hc-agent","<svg id=\"claude\"><\/svg>","Claude"');
  Assert.Contains(LScript, 'hc-chats-btn');
  Assert.AreEqual(1, Length(LScript.Split(['</script>'])) - 1, 'one script element');
  LScript := THelpChatPanel.WithHeaderButtons(LPage, '', '', '', '', False);
  LScript := LScript.Substring(LScript.LastIndexOf('<script>'));
  Assert.DoesNotContain(LScript, 'hc-chats-btn', 'no history, no button');
end;

procedure TPanelTests.ChatTitleLine_TopFirst_BottomLast;
var
  LPage, LContextPage, LTop, LBottom: string;
  LContext: THelpChatContext;
begin
  LPage := THelpChatPanel.RenderPage(THelpChatPanelOptions.Default);
  Assert.AreEqual(LPage, THelpChatPanel.WithChatTitleLine(LPage, cpHide, 'Orders <2>'));
  Assert.AreEqual(LPage, THelpChatPanel.WithChatTitleLine(LPage, cpShowTop, ''),
    'a new chat has no title to show');
  LContext := Default(THelpChatContext);
  LContext.ScreenLabel := 'Leads';
  // On top: in the upper band, before the context line.
  LContextPage := THelpChatPanel.WithContextLine(LPage, cpShowTop, LContext);
  LTop := THelpChatPanel.WithChatTitleLine(LContextPage, cpShowTop, 'Orders <2>');
  Assert.Contains(LTop, '>Orders &lt;2&gt;</div>', 'escaped');
  Assert.IsTrue(LTop.IndexOf('id="hc-chat-name"') < LTop.IndexOf('id="hc-context"'));
  Assert.IsTrue(LTop.IndexOf('id="hc-chat-name"') < LTop.IndexOf('<main id="hc-body"'));
  Assert.AreEqual(LTop.IndexOf('id="hc-chat-name"'), LTop.LastIndexOf('id="hc-chat-name"'),
    'moved, not copied');
  // At the bottom: after the context line, right above the question box.
  LContextPage := THelpChatPanel.WithContextLine(LPage, cpShowBottom, LContext);
  LBottom := THelpChatPanel.WithChatTitleLine(LContextPage, cpShowBottom, 'Orders <2>');
  Assert.IsTrue(LBottom.IndexOf('>Orders &lt;2&gt;</div>') > LBottom.IndexOf('id="hc-context"'));
  Assert.IsTrue(LBottom.IndexOf('>Orders &lt;2&gt;</div>') < LBottom.IndexOf('<form id="hc-form"'));
end;

procedure TPanelTests.ContextLine_TopOrBottom_AndSettingsInJson;
var
  LPage, LTop, LBottom: string;
  LContext: THelpChatContext;
  LSettings: THelpChatSettings;
begin
  LPage := THelpChatPanel.RenderPage(THelpChatPanelOptions.Default);
  Assert.Contains(LPage, '<div id="hc-context" class="hc-chat-context" hidden></div>',
    'the page carries the line, hidden');
  LContext := Default(THelpChatContext);
  LContext.ScreenLabel := 'Leads <1>';
  LContext.ScreenType := 'TMainForm';
  Assert.AreEqual(LPage, THelpChatPanel.WithContextLine(LPage, cpHide, LContext));
  // Above the question box: in the footer, before the form.
  LBottom := THelpChatPanel.WithContextLine(LPage, cpShowBottom, LContext);
  Assert.Contains(LBottom, '>Leads &lt;1&gt; · TMainForm</div>', 'escaped');
  Assert.IsTrue(LBottom.IndexOf('Leads &lt;1&gt;') > LBottom.IndexOf('hc-chat-footer'));
  // Under the header: before the conversation, and gone from the footer.
  LTop := THelpChatPanel.WithContextLine(LPage, cpShowTop, LContext);
  Assert.Contains(LTop, 'hc-chat-context hc-chat-context-top');
  Assert.IsTrue(LTop.IndexOf('Leads &lt;1&gt;') < LTop.IndexOf('<main id="hc-body"'));
  Assert.IsFalse(LTop.Contains('<div id="hc-context" class="hc-chat-context" hidden></div>'),
    'moved, not copied');
  Assert.AreEqual(LTop.IndexOf('id="hc-context"'), LTop.LastIndexOf('id="hc-context"'),
    'one line only');
  // The setting, as a configuration file writes it.
  LSettings := THelpChatSettings.Create;
  try
    Assert.AreEqual(Ord(cpHide), Ord(LSettings.ShowContext));
    LSettings.LoadFromJSON('{"ShowContext": "top"}');
    Assert.AreEqual(Ord(cpShowTop), Ord(LSettings.ShowContext));
    LSettings.LoadFromJSON('{"ShowContext": "cpShowBottom"}');
    Assert.AreEqual(Ord(cpShowBottom), Ord(LSettings.ShowContext), 'the identifier too');
    Assert.Contains(LSettings.SaveToJSON, '"ShowContext": "bottom"');
  finally
    LSettings.Free;
  end;
end;

procedure TPanelTests.Assistant_EmptyNameFollowsTheLanguage;
begin
  Assert.AreEqual('Assistant', THelpChatPanel.AssistantNameOf('', hclEnglish));
  Assert.AreEqual('Assistente', THelpChatPanel.AssistantNameOf('', hclItalian));
  Assert.AreEqual('Assistente', THelpChatPanel.AssistantNameOf('   ', hclItalian),
    'blanks are not a name');
  Assert.AreEqual('Aida', THelpChatPanel.AssistantNameOf('  Aida  ', hclItalian),
    'what the application chose wins, trimmed');
end;

procedure TPanelTests.Page_CarriesTheAssistantNameAndIcon;
const
  // A one pixel PNG is enough: what matters is that it reaches the src.
  ICON = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUg==';
var
  LOptions: THelpChatPanelOptions;
  LPage: string;
  LJson: TJSONObject;
begin
  LOptions := THelpChatPanelOptions.Default;
  LOptions.Token := 'tok';
  LOptions.Language := hclItalian;
  LOptions.AssistantName := 'Aida';
  LOptions.AssistantIcon := ICON;
  LPage := THelpChatPanel.RenderPage(LOptions);
  Assert.DoesNotContain(LPage, '{{');
  Assert.Contains(LPage, '<title>Aida</title>');
  Assert.Contains(LPage, '<span class="hc-chat-title">Aida</span>');
  Assert.Contains(LPage, '<img class="hc-chat-icon" src="' + ICON + '"');
  Assert.IsTrue(LPage.IndexOf('hc-chat-icon') < LPage.IndexOf('hc-chat-title'),
    'the icon is drawn left of the name');

  LJson := TJSONObject.ParseJSONValue(
    THelpChatPanel.LabelsJson(hclItalian, 'Aida')) as TJSONObject;
  try
    Assert.AreEqual('Aida', LJson.GetValue<string>('title'),
      'the labels of the page carry the same name');
  finally
    LJson.Free;
  end;

  // Nothing set: the localized default, and no icon at all.
  LOptions.AssistantName := '';
  LOptions.AssistantIcon := '';
  LPage := THelpChatPanel.RenderPage(LOptions);
  Assert.Contains(LPage, '<title>Assistente</title>');
  Assert.DoesNotContain(LPage, '<img class="hc-chat-icon"',
    'no icon: no img at all - the class itself stays in the stylesheet');
end;

procedure TPanelTests.Page_TakesOnlyADataImageIcon;
var
  LOptions: THelpChatPanelOptions;
begin
  LOptions := THelpChatPanelOptions.Default;
  // The CSP of the page allows 'self' and data: for an image, so anything else
  // would be a broken icon at best; and a value that is not a URI at all must
  // never become markup.
  Assert.AreEqual('', THelpChatPanel.AssistantIconTag(''));
  Assert.AreEqual('', THelpChatPanel.AssistantIconTag('https://example.com/a.png'));
  Assert.AreEqual('', THelpChatPanel.AssistantIconTag('javascript:alert(1)'));
  Assert.AreEqual('', THelpChatPanel.AssistantIconTag('"><script>alert(1)</script>'));
  Assert.Contains(THelpChatPanel.AssistantIconTag('data:image/png;base64,AAA'),
    'src="data:image/png;base64,AAA"');

  LOptions.AssistantName := '<b>x</b>';
  Assert.Contains(THelpChatPanel.RenderPage(LOptions), '&lt;b&gt;x&lt;/b&gt;',
    'the name is text, not markup');
end;

procedure TPanelTests.Page_ThemeIsInjectedAfterTheStylesheet;
var
  LOptions: THelpChatPanelOptions;
  LPage: string;
begin
  LOptions := THelpChatPanelOptions.Default;
  LOptions.Token := 'tok';
  LPage := THelpChatPanel.RenderPage(LOptions);
  Assert.Contains(LPage, '<style id="hc-theme"></style>', 'no theme: empty rule, page defaults apply');

  LOptions.Theme := THelpChatTheme.Dark;
  LPage := THelpChatPanel.RenderPage(LOptions);
  Assert.Contains(LPage, '<style id="hc-theme">:root{--hc-bg:#17191d;');
  Assert.IsTrue(LPage.IndexOf('id="hc-theme"') > LPage.IndexOf('.hc-chat-bubble'), 'the theme rule comes after the stylesheet so it wins');
  Assert.Contains(LPage, 'window.hcApplyTheme', 'runtime re-theming entry point');
end;

const
  /// <summary>The least a layout may be: the four elements it cannot do without.</summary>
  MINIMAL_TEMPLATE =
    '<!-- hc-template 1 -->' +
    '<div class="my-logo">ACME {{TITLE}}</div>' +
    '<div id="hc-body" hx-get="{{API_BASE}}/api/history" hx-trigger="load"></div>' +
    '<form id="hc-form"><textarea id="hc-input" name="message"></textarea>' +
    '<button id="hc-send" title="{{L_SEND}}">Go</button></form>';

procedure TPanelTests.Template_Default_IsTheBuiltInLayout;
var
  LDefault: string;
begin
  LDefault := THelpChatPanel.DefaultTemplate;
  Assert.StartsWith('<!-- hc-template ' + IntToStr(HELPCHAT_PANEL_TEMPLATE_VERSION) + ' -->', LDefault,
    'the exported file says which version of the layout it follows');
  Assert.AreEqual('', THelpChatPanel.TemplateError(LDefault),
    'the comment explaining the layout mentions <body> and must not refuse it');
  Assert.AreEqual(0, Length(THelpChatPanel.TemplateIssues(LDefault)),
    'the built-in layout has every element of its version');
  Assert.AreEqual(0, Length(THelpChatPanel.TemplateIssues('')));
  Assert.Contains(THelpChatPanel.LoadResourceText(HELPCHAT_RES_HTML), '{{BODY}}');
end;

procedure TPanelTests.Template_ReplacesTheBody_NotThePage;
var
  LOptions: THelpChatPanelOptions;
  LPage: string;
begin
  LOptions := THelpChatPanelOptions.Default;
  LOptions.Token := 'tok';
  LOptions.Language := hclEnglish;
  LOptions.AssistantName := 'Aida';
  LOptions.ApiBase := 'http://127.0.0.1:1234';
  LOptions.BodyTemplate := MINIMAL_TEMPLATE;
  LPage := THelpChatPanel.RenderPage(LOptions);
  Assert.DoesNotContain(LPage, '{{');
  Assert.Contains(LPage, '<div class="my-logo">ACME Aida</div>');
  Assert.Contains(LPage, 'hx-get="http://127.0.0.1:1234/api/history"');
  Assert.Contains(LPage, 'title="Send"');
  Assert.DoesNotContain(LPage, 'id="hc-chats-btn"', 'what the template leaves out is not there');
  // The page around it is the library's: policy, stylesheet, script.
  Assert.Contains(LPage, 'Content-Security-Policy');
  Assert.Contains(LPage, 'connect-src ''self'' http://127.0.0.1:1234');
  Assert.Contains(LPage, '.hc-chat-bubble');
  Assert.Contains(LPage, 'window.hcAsk');
  Assert.IsTrue(LPage.IndexOf('my-logo') > LPage.IndexOf('<body>'), 'inside the body');
  Assert.IsTrue(LPage.IndexOf('my-logo') < LPage.IndexOf('window.hcAsk'),
    'before the script, which finds its elements when it runs');
end;

procedure TPanelTests.Template_GetsOnlyItsPlaceholders;
var
  LOptions: THelpChatPanelOptions;
  LPage: string;
begin
  LOptions := THelpChatPanelOptions.Default;
  LOptions.Token := 'secret-token';
  LOptions.Language := hclEnglish;
  LOptions.BodyTemplate := MINIMAL_TEMPLATE + '<p>{{CONFIG}}{{JS}}{{CSS}}</p>';
  LPage := THelpChatPanel.RenderPage(LOptions);
  // A layout cannot pull the configuration (with its token), the script or
  // the stylesheet into itself: those placeholders stay what they are.
  Assert.Contains(LPage, '<p>{{CONFIG}}{{JS}}{{CSS}}</p>');
  Assert.AreEqual(-1, LPage.IndexOf(#0), 'no marker left behind');
  // And a value of the page cannot reach the layout's placeholders.
  LOptions.AssistantName := '{{L_SEND}}';
  LOptions.BodyTemplate := MINIMAL_TEMPLATE;
  LPage := THelpChatPanel.RenderPage(LOptions);
  Assert.Contains(LPage, 'ACME {{L_SEND}}</div>', 'the name is written as it is');
end;

procedure TPanelTests.Template_Error_RequiredIdsAndWholePage;
var
  LId: string;
begin
  Assert.AreEqual('', THelpChatPanel.TemplateError(MINIMAL_TEMPLATE));
  for LId in HELPCHAT_PANEL_REQUIRED_IDS do
    Assert.Contains(THelpChatPanel.TemplateError(
      MINIMAL_TEMPLATE.Replace('id="' + LId + '"', 'id="x-' + LId + '"')), '"' + LId + '"');
  Assert.Contains(THelpChatPanel.TemplateError(
    MINIMAL_TEMPLATE.Replace('id="hc-send"', 'data-x="1"') + '<!-- <b id="hc-send"></b> -->'),
    'hc-send', 'an element commented out is not there');
  Assert.Contains(THelpChatPanel.TemplateError('<html><body>' + MINIMAL_TEMPLATE + '</body></html>'),
    'whole page');
  Assert.Contains(THelpChatPanel.TemplateError('<!DOCTYPE html>' + MINIMAL_TEMPLATE), 'whole page');
  Assert.AreEqual('', THelpChatPanel.TemplateError(MINIMAL_TEMPLATE.Replace('id="hc-body"',
    'ID = ''hc-body''')), 'any quote, any case, spaces around the sign');
end;

procedure TPanelTests.Template_Issues_VersionAndMissingElements;
var
  LIssues: TArray<string>;
  LText: string;
begin
  // Version 1, the four elements: nothing to say (the others are its choice).
  Assert.AreEqual(0, Length(THelpChatPanel.TemplateIssues(MINIMAL_TEMPLATE)));
  // No version line: it may be older, so what it lacks is listed.
  LIssues := THelpChatPanel.TemplateIssues(MINIMAL_TEMPLATE.Replace('<!-- hc-template 1 -->', ''));
  LText := string.Join(sLineBreak, LIssues);
  Assert.Contains(LText, 'no version line');
  Assert.Contains(LText, 'hc-chats-btn');
  Assert.Contains(LText, 'hc-doc-pdf');
  Assert.DoesNotContain(LText, 'hc-body', 'a required element is never in the list');
  // Newer than the library.
  LText := string.Join(sLineBreak, THelpChatPanel.TemplateIssues(
    MINIMAL_TEMPLATE.Replace('hc-template 1', 'hc-template 99')));
  Assert.Contains(LText, 'newer');
  Assert.DoesNotContain(LText, 'hc-chats-btn');
end;

procedure TPanelTests.Template_File_MissingOrRefused_Raises;
var
  LFolder, LFile: string;
begin
  Assert.AreEqual('', THelpChatPanel.PanelTemplate(''));
  LFolder := TPath.Combine(TPath.GetTempPath, 'hc-template-' + IntToStr(Random(MaxInt)));
  TDirectory.CreateDirectory(LFolder);
  try
    LFile := TPath.Combine(LFolder, 'layout.html');
    Assert.WillRaise(procedure begin THelpChatPanel.PanelTemplate(LFile); end, EHelpChatConfigError);
    TFile.WriteAllText(LFile, MINIMAL_TEMPLATE.Replace('id="hc-input"', ''), TEncoding.UTF8);
    Assert.WillRaise(procedure begin THelpChatPanel.PanelTemplate(LFile); end, EHelpChatConfigError);
    // With a BOM, as an editor may save it: read as the layout, not as text
    // starting with a stray character.
    TFile.WriteAllText(LFile, MINIMAL_TEMPLATE + '<p>è</p>', TEncoding.UTF8);
    Assert.AreEqual(MINIMAL_TEMPLATE + '<p>è</p>', THelpChatPanel.PanelTemplate(LFile));
  finally
    TDirectory.Delete(LFolder, True);
  end;
end;

procedure TPanelTests.Template_Preview_FillsAnyElement;
var
  LOptions: THelpChatPanelOptions;
  LPage: string;
begin
  LOptions := THelpChatPanelOptions.Default;
  LOptions.Language := hclEnglish;
  LOptions.BodyTemplate := MINIMAL_TEMPLATE;
  LPage := THelpChatPanel.PreviewPage(LOptions, '<p class="sample">Hello</p>');
  Assert.Contains(LPage, '<div id="hc-body"><p class="sample">Hello</p></div>',
    'the conversation goes into the element, whatever it is, without its request');
  // The built-in layout still works the same way.
  LOptions.BodyTemplate := '';
  LPage := THelpChatPanel.PreviewPage(LOptions, '<p class="sample">Hello</p>');
  Assert.Contains(LPage, '<p class="sample">Hello</p></main>');
  Assert.DoesNotContain(LPage, 'hx-trigger="load"');
end;

end.
