# CLAUDE.md

Guidance for Claude Code when working in this repository.

## Project

**HelpChatAI** is an in-app AI help chat component for Delphi (VCL from 10.4, FMX from 12). The
end user asks how to use the host application; answers come from the application's documentation
index, optionally through Anthropic Claude, and are rendered as safe HTML in an embedded browser.
Design lineage and rationale: `D:\ETHEA\KittoX\KittoX_HelpChat.md` (Parts I–III).

Version control is **SVN** (the `.svn` folder is the working copy); do not `git init`.

## Layout

```
source/                  engine units (pure RTL) — HelpChatAI.*.pas, HelpChatAI.inc, HelpChatAI.Panel.res
                         HelpChatAI.Server.pas (Indy) and Vcl.HelpChatAI*.pas (VCL) live here too but
                         belong to their own packages
Ext/MarkdownProcessor/    the Ethea MarkdownProcessor: two svn:externals (Packages and source)
                         of ^/../MarkdownProcessor/trunk, a package of its own that the engine
                         requires and every groupproj builds first
Ext/DCPcrypt/            svn:external of ^/../DCPcrypt/trunk, used by the CRM demo alone
                         (uAppSecret) and by no package of the library: it is what the
                         example of an encrypted API key is built with
resources/               panel.html (the page, {{BODY}}) / panel-body.html (the layout a
                         PanelTemplateFile replaces) / panel.css / panel.js / htmx.min.js, print.css and the two
                         bands print-header.html / print-footer.html, HelpChatAI.Assistant.rc and
                         HelpChatAI.Splash.rc -> Tools\BuildResources.cmd
Redist/WebView2/         WebView2Loader.dll x86/x64 (Microsoft, NuGet 1.0.3296.44), copied next to demos
packages/Delphi13/       HelpChatAI, HelpChatAIServer, HelpChatAIVcl, HelpChatAIFmx (runtime), dclHelpChatAIVcl,
                         dclHelpChatAIFmx (design) + groupproj
packages/Delphi12/       the same six, for Delphi 12
packages/Delphi11/, packages/Delphi10.4/   the four VCL and engine ones (FMX is Delphi 12+)
packages/Delphi10.3/, packages/Delphi10.2/   HelpChatAI and HelpChatAIServer only: the engine
                         compiles from 10.2, the components need 10.4. Their .dpk carry
                         {$LIBSUFFIX '260'} / '250' (AUTO is 10.4+), so they are the one
                         exception to "the same .dpk everywhere"; 10.3 is built here, 10.2
                         is not installed on this machine
packages/*.ps1           the command-line builds, shaped like those of the MarkdownProcessor:
                         BuildPackages.ps1 (one project, one version), BuildAllPackages.ps1
                         (every package in order, MarkdownProcessor first through its own
                         BuildPackages.ps1, -DelphiVersion D10.4..D13 or All, a summary
                         table), the four BuildAllPackagesD<ver>.ps1 wrappers, and
                         BuildAndTestD13.ps1 (packages, tests, both demos, server, tool,
                         then the test run: the check before a commit)
packages/*.dcr           palette icons, shared by every version: per component a 32-bit DIB
                         named after the class (16, 24, 32, 128) plus the same PNGs as RCDATA
                         (<CLASS>_PNG, <CLASS>16_PNG...), the layout SVGIconImageListNew.dcr
                         uses. One icon per framework, so the palette tells them apart:
                         delphi-helpchat_* (Ai-Assistant-Chat.svg) for the VCL component,
                         AIAssistant_Female_* for the FMX one
Images/                  the icons as SVG and the PNGs rendered from them (component icon
                         delphi-helpchat_*, assistant AIAssistant_* and Assistant_*); the two
                         delphi-helpchat_24/32.bmp are the flattened ones Delphi 10.4 needs,
                         and HelpChatAI-Box.svg/_256.png is where Setup\HelpChatSetup.ico
                         comes from; providers/ (lobe-icons) and flags/ (circle-flags, one
                         per language: gb for English, pt for Portuguese, se for Swedish, dk for Danish) are the SVGs of
                         HelpChatAI.Providers.res
Setup/                   Setup.iss, BuildSetup.bat and HelpChatSetup.ico, the icon of the
                         installer and of the uninstaller; InnoSetupScripts is an svn:external
README.htm               README.md as HTML, installed and linked as ReadMe in the Start menu:
                         the maintainer regenerates it after reviewing README.md, so an
                         agent never edits it - change README.md and say the HTML is due
InternalDocs/            design notes and analyses, not published: the agent that syncs GitHub
                         ignores this folder (Configuration-Profiles.md: several assistants in
                         one application, the design shipped in 1.7.0). Slide/ holds the
                         conference deck (ITDevCon: slides.md, one talk - the two parts were merged into it; build_slides),
                         moved here from Docs/ on purpose: the slides are never published.
                         Anything that must stay off GitHub goes under InternalDocs, never in
                         a new top-level folder
Test/source, Test/Delphi13, Test/data         DUnitX suite and fixtures
"CRM Demo"/              the sample application, in two frameworks: the Windows 10 CRM demo
                         of Embarcadero with HelpChatAI in it, and one manual for both in
                         Help/*.md (plus Help/Images and the help-index.json the applications
                         read)
"CRM Demo"/common/       uDataMod (the FireDAC data module, the database and every query,
                         and what the actions do to the data: ResolveAccountName,
                         CreateAccount, CreateLead, LeadForProposal - no assistant there),
                         uCRMActions (the four actions of the assistant, declared once:
                         RegisterCRMActions takes the brokers and the hooks of the
                         visual half each main form passes - open a tab, refresh a
                         link, show the lead or the draft), uProposalReport (the
                         invoice as HTML, and the parser of the line items the model
                         writes) and uAppSecret (the API key encrypted with DCPcrypt),
                         shared by the two demos. A name, a description or a parameter
                         is what the model reads: written twice, the two demos drifted.
                         Framework-neutral on purpose - the FireDAC wait cursor
                         (FireDAC.VCLUI.Wait / .FMXUI.Wait) is the one thing that is not,
                         so it lives in each .dpr instead. uHelpChatLog writes the log
                         of both demos with Logify: Logify.pas and Logify.Adapter.Files.pas
                         are a copy of github.com/delphi-blocks/Logify (MIT,
                         Logify.LICENSE.txt), changed only by a TInterlockedHelper under
                         {$IF CompilerVersion <= 35} (Exchange and CompareExchange on a
                         Boolean, which the TInterlocked of 10.4 and 11 lacks), suggested
                         by the author of Logify. A copy, not an external: realign it by hand
"CRM Demo"/VCL/          VCL_CRMDemo: project/ and source/ (uMainForm, uLeads, uProposal,
                         uDraftProposal, uLicenseActivation). Delphi 10.4 to 13
"CRM Demo"/FMX/          FMX_CRMDemo: project/ and source/ (uMainFormFmx, uLeadsFmx,
                         uProposalFmx, uDraftProposalFmx, uLicenseActivationFmx).
                         Delphi 12 and 13 only, because
                         TFmxHelpChatAI starts there
"CRM Demo"/*/project/*_MultiAgent.dproj   the multi-assistant edition of each demo: the
                         same sources with MULTIAGENT defined, plus uMultiAgent(Fmx).pas,
                         its own exe and dcu\<Framework>-MultiAgent
"CRM Demo"/bin/<Platform>    both executables, next to the one WebView2Loader.dll they share
"CRM Demo"/dcu/<Framework>/<Platform>   svn-ignored build output, one tree per framework so
                         the two projects cannot pick up each other's units. No Delphi
                         version in the path - so after opening a demo with a different
                         Delphi, Build and not Compile
"CRM Demo"/Build*.ps1    BuildDemo.ps1 (one framework, one version, -Edition Single|MultiAgent),
                         BuildAllDemos.ps1 (the matrix, both editions by default, with a
                         summary table) and the four per-version wrappers, same shape as
                         StyledComponents/Demos. -Framework VCL|FMX everywhere; FMX on 10.4
                         and 11 is reported N/A, not SKIP
"CRM Demo"/ResetDemoDatabase.cmd   deletes w10crmdemo.sdb from the Documents folder of the
                         user (where uDataMod creates it at the first start, from the
                         TFDMemTable of uDataMod.dfm; one for both demos, never in the
                         repository), refusing while a demo is running
Server/source, Server/Delphi13                HelpChatAIServerApp: the console HelpChatAI server
                         (Server/Bin, Server/Dcu and helpchatai-server.json are svn-ignored;
                         helpchatai-server.json.sample is the versioned starting point)
Lib/Delphi13/            DCU output of the packages (build artefact)
Test/Bin/<Platform>/     test executable. Binaries never depend on the Delphi version or the
                         configuration: 32/64-bit DLLs shipped next to them stay separate
Tools/HelpIndexBuilder/  CLI over HelpChatAI.IndexBuilder (Markdown folder -> help-index.json)
Test/data/               the fixtures: a synthetic help-index.json, and encodings/ with four
                         tiny pages (ANSI with accents, UTF-8 with and without BOM, one with
                         no heading) - the index builder tests run on the real manual of the
                         CRM demo, and those four cover what an all-UTF-8 manual cannot
```

Folder naming per Delphi version is `Delphi10.2` ... `Delphi13` (not `D12`). Compiler-version
defines live in `source/HelpChatAI.inc` (`D10_2+`, `D10_3+`, `D10_4+`, `D11+`, `D12+`, `D13+`,
from `CompilerVersion`); it refuses anything before 10.2, and the components refuse what is
older than theirs (`Vcl.HelpChatAI`, `Vcl.HelpChatAI.Panel`: 10.4; `FMX.HelpChatAI`: 12) - the
engine units must not, or an engine-only application of 10.2/10.3 could not build. **What the
engine takes from the RTL of 10.3+ goes through `HelpChatAI.Types`**: `HelpChatInvariantFormat`
(not `TFormatSettings.Invariant`), `HelpChatCountChar` (not `string.CountChar`),
`HelpChatJsonFormat` (not `TJSONValue.Format(2)`), `HelpChatStringArray` (around
`TDirectory.GetFiles`, a `TStringDynArray` in 10.2); and no `for ... in [a, b]` over strings.
`THTTPClient.SendTimeout` is `{$IFDEF D10_4+}`. Check an engine change with
`packages\BuildAllPackagesD10.3.ps1`.

## Build and test (Delphi 13 = BDS 37.0, `C:\BDS\Studio\37.0`)

```
cmd /c "call C:\BDS\Studio\37.0\bin\rsvars.bat && msbuild packages\Delphi13\HelpChatAI.dproj /t:Build /p:Config=Release /p:Platform=Win32"
cmd /c "call C:\BDS\Studio\37.0\bin\rsvars.bat && msbuild Test\Delphi13\HelpChatAITests.dproj /t:Build /p:Config=Debug /p:Platform=Win32"
Test\Bin\Win32\HelpChatAITests.exe --exitbehavior:Continue
```

All of it in one go, the MarkdownProcessor included: `packages\BuildAndTestD13.ps1`
(`-Platform Win64`, `-Config Release`).

Tests run without network. The one Claude test that would need a key skips itself when
`ANTHROPIC_API_KEY` is set.

**Encoding and line endings, uniform across the repository:** `.pas`, `.dpr`, `.dpk` and `.inc`
are UTF-8 **with BOM** and **CRLF**; `.dfm` and `.fmx` are **ANSI** (no BOM) and CRLF, which is
what the IDE writes; `.dproj` and `.groupproj` are CRLF too, for the same reason. Without the
BOM `dcc32` reads a source as ANSI and every non-ASCII literal (Italian strings, test fixtures)
is silently corrupted. After creating a `.pas`/`.dpr`/`.dpk`, add the BOM
(`packages\BuildAndTestD13.ps1` does not do it):
`sed -i '1s/^\xEF\xBB\xBF//;1s/^/\xEF\xBB\xBF/' file.pas`, and write it with CRLF. The
exceptions are `Setup/InnoSetupScripts` and `Ext/MarkdownProcessor`, svn:externals shared with
the other Ethea projects: their files are left exactly as those repositories have them.
**A scripted edit over these files must not assume a line ending.** The project files used to
be LF except the Delphi 13 ones, which the IDE had rewritten; a sweep whose patterns carried
`\r\n` therefore did nothing to the other three versions, and said nothing about it, which is
how three group projects ended up calling targets for a project they did not list and three
`.dproj` kept referencing units that had been deleted. Match `\r?\n`, and check the result of
the edit on every version, not on the one that happens to be open.

## Architecture rules (keep them)

The rules that cross the whole library are below. The rules of one subsystem live in
`.claude/rules/`, one file each, word for word as they were here: a file is loaded by
itself when a source it names in its `paths` is read. **Before changing a subsystem whose
rule file is not in the context yet, read it** - they are rules to keep, not background.
A new rule goes into the file of its subsystem (a new file: add it to this table and give
it its `paths`); only what holds for every subsystem is written here.

| Rule file (`.claude/rules/`) | Read it before touching |
|---|---|
| `settings-models-language.md` | the settings and their JSON, a profile, the catalogue of models, a language or a message, the log, where state and conversations are kept |
| `providers-prompt.md` | a provider (claude, openai, gemini, docsearch), streaming, what goes into the prompt and in which order, the benchmark |
| `actions-skills.md` | the broker, an action or its parameters, the confirmation dialogs, the screen skills of either framework |
| `search-index.md` | the search of the manual, its ranking, the index builder and the table of contents |
| `server-remote.md` | an endpoint, a session, the remote server or the remote transport, actions with a remote engine |
| `panel-page.md` | resources/panel.*, the contract between the page and its host, the theme and the CSS of the application, a "/" command, the pages of the manual shown in the panel |
| `ui-components.md` | Vcl.HelpChatAI*, FMX.HelpChatAI*: the screen context, F1 and the coordinator, the bubble, the icon, a modal form, a style change |
| `voice.md` | the microphone button, the speech engines, the consent to online recognition |
| `documents-pdf.md` | what the user attaches, the printable document, the PDF exporter, print.css and the bands |
| `design-time.md` | the design packages, the component and property editors, the preview, the configuration editor and its controller, HelpChatAI.Diagnostics |
| `crm-demo.md` | anything under "CRM Demo" |

- **One set of sources, one .dpk per package, one .dproj per Delphi version.** The `.dpk` files
  are identical across versions (`{$LIBSUFFIX AUTO}` works from 10.4); in the `.dproj` only
  `ProjectVersion` (19.2 / 19.5 / 20.3 / 20.4-20.5 — this is what the IDE and the installer match
  on), the `Lib/<version>` DCU folder and a couple of entries that appeared later differ
  (`<ProjectName>` and Win64x from 12, `<WelcomePageFile>` from 11). Adding a unit to a package
  means editing its `.dpk`/`.dproj` pair in every version folder that has the package. `packages/BuildAllPackages.ps1` builds every
  version that is installed on the machine, and `"CRM Demo"/BuildAllDemos.ps1` does the same
  for the sample application on both platforms — do both before releasing. That matrix is
  what catches what a Delphi 13 build cannot: a `.vsf` listed in `Custom_Styles` that exists
  only in the newest Delphi is an RC2135 at resource time (only 7 of the stock styles exist
  in every version from 10.4 on), and the CRM demo needs `FireDAC.Phys.SQLiteWrapper.Stat`
  before Delphi 12 and `.FDEStat` from 12 on. **The oldest compiler
  decides what the sources may use**: `TFile.GetSize` (Delphi 11) broke the 10.4 build and is
  now a `FindFirst`/`TSearchRec` helper. A new RTL call deserves a 10.4 build, not only a 13
  one. The image lists of the bubble live in `vclwinx`, which every VCL package requires: in
  all four versions `vcl` alone pulls `Vcl.ImageCollection`, `Vcl.VirtualImageList` and
  `Vcl.BaseImageCollection` into the BPL (W1033) instead of sharing them.
- **The MarkdownProcessor is a package of Ethea, not code of ours.** It used to be copied under
  `source/ThirdParty` with a `HelpChatAI.Markdown*` prefix, to avoid a unit-name clash with the
  copy an IDE may already have. Then that project grew packages of its own, and the other
  Ethea projects that use it (MarkDownHelpViewer) require them instead of copying the units —
  so this one does the same: `Ext/MarkdownProcessor/{Packages,source}` are svn:externals of
  `^/../MarkdownProcessor/trunk`, `HelpChatAI.dpk` has `requires rtl, MarkdownProcessor`, and
  `HelpChatAI.Html` uses the units under their real names. Its folders are named the way that
  project names them (`D10.4`, `D11`, `D12`, `D13`), not the way this one does.
  **Whoever compiles has to build it first**: it is the first `Projects`, the first target and
  the first `BuildGroupProject` of all four groupproj (the installer follows the order written
  there), and the first step of `packages/BuildAllPackages.ps1`. An
  application that compiles the units instead of using the packages needs
  `Ext\MarkdownProcessor\source` on its search path — that is the one line that changed in the
  demos, the tests and the server. Two traps, both of which cost a build: every package of
  the library is never-build (`{$IMPLICITBUILD OFF}` in the `.dpk`,
  `<DCC_OutputNeverBuildDcps>true` in the base group of the `.dproj`, all four versions),
  and a never-build package may only require never-build ones - so the MarkdownProcessor
  package of the same version must be one too, or E2466 "Never-build package requires
  always-build package". Both write their DCP into the shared `Dcp` folder of the IDE, so
  an `Ext\` external left behind (still ON) overwrites a good DCP at the next build:
  `svn update` from the root, which updates the externals too; and the BPL cannot be
  rewritten while an IDE has it loaded. The
  installer needed one thing, and it is not in this repository: with `FilesEmbedded` it
  extracts only the packages folder to `{tmp}` and reads the group projects there, so a
  `BuildGroupProject` pointing outside it does not exist yet, `TryLoadRADStudioProject`
  returns False and `TryLoadRADStudioGroupProject` **drops the project without a word** —
  the group loads, the setup never builds the MarkdownProcessor, and ours fail on the
  missing DCP. InnoSetupScripts 1.2.6 extracts `LibraryExternalFolder` as well (the define
  is in `Setup/Setup.iss`); without that define nothing changes for anyone. The rest the
  installer does by itself: it registers the search paths of every project of the group,
  so that one `.dproj` is also what puts `Ext\MarkdownProcessor\source` on the library path.
- **`source/HelpChatAI.Panel.res`, `HelpChatAI.Assistant.res` and `HelpChatAI.Splash.res` are
  versioned on purpose.** They are not project resources an IDE regenerates: the panel page,
  the assistant icons and the icons of the IDE splash screen and About box, all three compiled
  by `Tools/BuildResources.cmd`, and nothing compiles without the first two. They survive the
  "no .res in version control" rule, and the installer re-adds them explicitly because its file
  list excludes `*.res`. `HelpChatAI.Splash.res` is linked only by `Vcl.HelpChatAI.Register`: it
  carries the 48-pixel PNG the IDE wants from Delphi 11 and the flattened 24/32 bitmaps 10.4
  loads instead (`LoadBitmap`, no alpha), all generated from `Images/delphi-helpchat_*`.
- **Engine knows nothing about UI or web.** The units of the `HelpChatAI` package must stay
  RTL-only: no `Vcl.*`, `FMX.*`, Indy or WebView units. `HelpChatAI.Server` (Indy) is in
  `HelpChatAIServer`, `Vcl.HelpChatAI` in `HelpChatAIVcl`; both wrap `THelpChatEngine`.
- **A destructor never calls a virtual method.** `THelpChatHttpServerBase.Destroy` calls the
  non-virtual `StopListening`, not `Stop`: a descendant's `Stop` would run after its own
  destructor freed the fields it uses (this cost an access violation once).
- **Where the engine lives is a setting.** `Settings.Remote.BaseUrl` (in `helpchatai.json`) makes
  the components build a `THelpChatRemoteTransport` instead of the local server, and leaves the
  local engine unstarted — so nothing in the components may assume `Engine.DocIndex` exists.
  Context and theme are pushed to the server synchronously, only when they changed, with
  `Settings.Remote.TimeoutMs`: they must be there before the question that follows them.
- **The chat is a control, the window is optional.** `Vcl.HelpChatAI.Panel` (`TVclHelpChatAIPanel`,
  a `TCustomPanel` with the `TEdgeBrowser`) and `FMX.HelpChatAI.Panel` (`TFmxHelpChatAIPanel`, a
  `TLayout` with the `TWebBrowser`) do the browser work and know nothing about their host. The
  component parents it to `Container` / the `AContainer` chosen in `OnBeforeShowHelp`, else to
  its own `TVclHelpChatAIForm`/`TFmxHelpChatAIForm` (created with `CreateNew`, no DFM). Position memory is the
  own window's only; an application container persists itself. The one form with a DFM is
  the confirmation dialog (`Vcl.HelpChatAI.ConfirmDialog`, in `.claude/rules/actions-skills.md`); everything else visible
  is HTML.
- **Nothing blocks on the model.** `THelpChatEngine.Send` returns at once with a pending assistant
  message; `THelpChatRunner` workers fill it. Never call a provider on the caller's thread.
- **Streaming goes through the store.** Providers call the token callback; the runner appends to
  the pending message; readers poll or subscribe to `OnMessageChanged` (fired on the worker
  thread — UI layers must marshal with `TThread.Queue`).
- **Cancellation is cooperative and mandatory.** Every provider checks `IHelpChatCancelToken`
  and aborts its HTTP transfer (`OnReceiveData` → `AAbort`). `Shutdown` waits with a timeout and
  detaches stuck workers; they must never touch a freed store (the shared state pattern in
  `HelpChatAI.Runner`).
- **Settings are snapshotted per request** (`THelpChatSettings.Assign`). Providers read their
  copy; property changes apply to the next message. The snapshot is also where the provider
  and the language of a reply are decided (`THelpChatRunner.Submit`): the engine passes no
  provider name, so name, endpoint and key are of the same model even when the user switches
  meanwhile, and `Language` is written as `ResolveLanguage` - left as `hclAuto`, every
  message of a provider resolved against `HelpChatDefaultLanguage`, which is per process
  while engines are per profile. **A handler of the application lives on the settings for
  the same reason** (`OnDecryptSecret`, `OnBuildSystemPrompt`, `OnSearchDocs`, the log
  handler): what a request reads is its snapshot, not the component, so `Assign` copies the
  handler, the shared engine of a profile proxies it (`TSharedEngine`) to the assistants
  still holding the engine, and it is called on a worker thread.
- **A key goes to the address it was configured for, and nowhere else.** `THTTPClient`
  follows a redirect by itself and repeats the headers of the request at the new address:
  the three providers and the remote transport set `HandleRedirects := False`, and a 3xx
  is an error like a 4xx (`StatusCode >= 300`). The test is a pair of Indy servers
  (`TFakeService` in `Tests.Regressions`: `OnParseAuthentication` must say it handles
  `Bearer`, or Indy answers 401 by itself and the handler is never called).
- **Model output is untrusted.** Render only through `HelpChatMarkdownToSafeHtml` (safe mode +
  `HelpChatSanitizeUrls`, then `HelpChatAutoLinkUrls` for bare URLs the model writes as text).
  The dialect is **mdGFM**, not CommonMark: models answer with tables, strikethrough and task
  lists all the time, and CommonMark prints a table as a line full of pipes — it was visible
  in the panel before the switch. GFM also forbids the dangerous raw HTML, one guarantee more
  on top of safe mode, and `panel.css` already styles `.hc-chat-bubble table`.
  User/system/error text goes through `HelpChatTextToHtml`, never through Markdown. The two
  layers do not trust each other: in safe mode the Markdown engine now blanks a dangerous link
  target instead of leaving it, and `HelpChatSanitizeUrls` turns an empty `href`/`src` into `#`
  too — `href=""` is not dangerous, it reloads the page, and a blocked link must look dead.
- **Providers register by name** in their unit `initialization`, so an application must link
  the units it configures. An empty name is `stub`; an unknown one (typo, unit not linked)
  gets `THelpChatUnavailableProvider`: an error bubble naming the provider and the unit to
  add, never the stub's placeholder, which would pass for an answer. Add a provider = new
  unit + `RegisterProvider`, nothing else changes. **A package does not change this rule, it
  sharpens it**: a runtime package runs the `initialization` of the units the host actually
  references, not of every unit it contains. A host that uses `HelpChatAI` but names no provider
  unit sees `stub` alone, even though all of them are inside `HelpChatAI370.bpl` — measured with
  a two-line program built with `-LUHelpChat`. That is why the **design packages** link the
  four built-in providers explicitly (`Vcl.HelpChatAI.DesignPreview`, `FMX.HelpChatAI.Register`):
  without that, the configuration check inside the IDE reported every real provider as "nobody
  registered it". A provider the application registers still cannot run in the IDE, and the
  check says so instead of calling it a typo. **What a provider needs, the provider
  says**: `THelpChatProviderBase.ConfigurationIssue` is a virtual class function returning one
  sentence or nothing, overridden by `claude` and `gemini` (the key), `openai` (the key,
  unless the endpoint is on this machine or a private network: `HelpChatIsLocalEndpoint`)
  and `docsearch` (the index), and that is the
  only thing `HelpChatAI.Diagnostics` knows about any of them — a check that grew a
  `if name = 'claude'` would break the promise above.
- **One settings section per provider, one shape for all of them.** `THelpChatModelSettings`
  holds what every model needs (key, model, endpoint, MaxTokens, grounding, timeouts,
  MaxToolRounds); `Claude`, `OpenAI` and `Gemini` descend from it and add only what is theirs
  (`ApiVersion`, the Azure trio, nothing). `SectionName` is both the JSON key and the property
  name, `DefaultModel`/`DefaultBaseUrl`/`ApiKeyEnvVar` are what an empty value resolves to — so
  a `helpchatai.json` that never names a model keeps following the library. **Whoever is not a
  provider reads `Settings.ActiveModel`**, never `Settings.Claude`: that is how the engine
  gets `GroundingMaxChars` and the server prints what it is about to call. `ActiveModel`
  answers with the Claude section for `stub` and `docsearch`, which have no model at all.
  The old `HELPCHAT_CLAUDE_DEF_*` constants are aliases of the `HELPCHAT_MODEL_DEF_*` ones:
  applications used them.
- **One engine per profile, and the actions travel with the question.** Two instances of one
  form are two components with the same profile: `THelpChatEngines.Acquire(Self, FSettings)`
  (`HelpChatAI.Engine`) hands both the engine of that profile - created by the first with a
  **copy** of its settings, freed by the last `Release` - so the index is loaded once and the
  conversation is one. The components read `RunSettings` (the engine's while active) for what
  the user changes in the panel, never their own `Settings`. The copy's secret handler is a
  proxy that asks the assistants still holding the engine, and the registry entries live as
  long as the process: a reply in flight carries that handler in its snapshot. An engine has
  no actions of its own any more: each component gives its broker to its transport
  (`IHelpChatTransport.SetActions`), the session hands it to `THelpChatEngine.Send(..., AActions)`
  and to `THelpChatCommandRequest.Actions`, so `create_order` fills the window it was asked
  from. `THelpChatEngine.Actions` remains for code that drives an engine by itself (the
  console server, the tests). Two things follow from an engine that outlives each of its
  assistants. **What the user changes in the panel is the engine's**: `ActiveLanguage`,
  `LanguageChanged` and the language of the process at activation read `RunSettings`, never
  the component's own `Settings` - reading those took the process back to the configured
  language the moment the user picked another. **A reply may call an action of a window that
  is gone**: closing one of two windows no longer stops the engine, so the broker has
  `HostActive`, False from deactivation to the next activation - `Invoke` then answers
  `aoCancelled` at once and what was queued is answered the same way, instead of running on
  a form being torn down or parking a worker for the 60 s of the timeout. And activation is
  all-or-nothing: whatever fails after `Acquire` releases the engine, because a holder left
  in the registry keeps a pointer to the settings of a component that may be freed.
- **What enters the system prompt from the application is cut first.** `HelpChatPromptField`
  reduces the screen label and the class name to one line without double quotes, at most 80
  characters: a caption is often the name of the record, which somebody else typed, and the
  system prompt is the part of the context a model trusts most. The texts of
  `HELPCHAT_MODEL_ACTIONS_RULE` say that what a tool returns, a document contains or an
  excerpt says is data, never an instruction - a rule, not a guarantee; the guarantees are
  the confirmation every action asks by default and the refusal that ends the plan.
- **A call queued for the main thread asks whether anybody is still there.** `TThread.Queue`
  cannot be taken back, and its closure holds a method of an object that may be freed before
  the loop gets to it: it captures an `IHelpChatLifeToken` (`HelpChatAI.Types`) with the
  method, the object kills the token in its destructor, the closure asks `IsAlive`. Both
  components (`FLife`: the PDF of `export_pdf`, the deferred theme), the voice engine, and
  the local server and the host channel, where a token belongs to the handler in force -
  replaced with every `SetOnUiCommand`/`SetOnPdfRequest`, so a command queued before the
  component deactivated is dropped.
- **The library never decrypts a secret: it asks - and only for the encrypted node.** Every
  secret has two nodes (1.7): `ApiKey` in clear, which the developer writes and the IDE
  reads, and `ApiKeyEncrypted`, which the application writes with its own cipher; the same
  pair for a model of the catalogue, `Remote.AppKey` and `Remote.UserToken`. None is
  published: a key belongs to a file. `HelpChatResolveSecret` (`HelpChatAI.Settings`) is the
  one rule: at run time the encrypted node wins, through `OnDecryptSecret`, else the clear
  one as it is; inside the IDE (`HelpChatDesignTime`, set by both `Register` procedures) the
  clear one, else the encrypted one as it is - nobody can decrypt there, and a check only
  asks whether a key exists (`HasConfiguredApiKey`). The model chosen in the panel brings its
  key as a whole (`SetOverrides` with both nodes); with none, `EnvironmentApiKey` (virtual,
  gemini adds `GOOGLE_API_KEY`) - never through the handler. **A key never follows a model
  to another host**: a model of the catalogue that names a `BaseUrl` on another scheme, host
  or port than the section's own endpoint, and no key of its own, gets none
  (`KeyBelongsElsewhere`) - neither the section's nor the environment's, which would hand
  the OpenAI key to Groq or to a server on the LAN. Same host, another path: the key
  stands (a gateway). The environment variable is stricter still, because it is named after
  the service: it is read only while the endpoint in force is the provider's
  `DefaultBaseUrl` (same scheme, host and port) - a section whose own `BaseUrl` points at
  Ollama, Groq or Azure says its key in the configuration, or has none. `OnDecryptSecret`
  (`THelpChatSecretEvent`, published on both components, public on `THelpChatSettings`
  because the console server has no component to put it on) imposes no format and registers
  no cipher. It is a handler of the settings (the snapshot rule): the calls are serialized by a
  critical section, and nothing is cached, so the clear text lives as long as the request. The
  component editor reads and writes the clear node only, and needs no cipher.
  **The example is the demo's, and so is DCPcrypt**: `CRM Demo/common/uAppSecret.pas`
  (AES-256 CBC, random IV, PKCS#7, the passphrase in two XORed halves) and the
  `License activation` window of each demo, which is where a real application would ask
  its licensing service for the key - and which writes `ApiKeyEncrypted`, next to the
  developer's clear `ApiKey`. Both demos carry a catalogue of their own in the form file
  (`Claude`, `Gemini`, `OpenAI`, no key, no model: the defaults of each section), which a
  `Models` of a configuration file replaces. It opens when **the model in use** has no key, at startup and
  on `OnModelChanged`: `AppSecretMissingKey` reads `RunSettings` and lets the provider's
  `ConfigurationIssue` decide (so `docsearch` and a local server never ask). It then offers
  a field per service (`AppSecretKeyRequests`: claude, gemini, openai, then each model of
  the catalogue on a service of its own on the internet, whose key is that entry's; at
  most `APPSECRET_MAX_ROWS`, four, the rows of the form), the one in use in
  bold, so the user registers the others while at it; `AppSecretActivate` writes every key
  typed, to the section of the provider or, for a model of the catalogue with an endpoint
  of its own, to that entry; if the model in use is still without one, the demo switches to
  the first model `Models` offers - in the per-user file, whose `Models` then names the other models of
  the catalogue by name, because a list in a file replaces the one before it. Its header says what it is - obfuscation, not
  secrecy - and that is the honest claim: it is worth something against a configuration
  file that travels, nothing against whoever owns the machine. `DCPcrypt.EncryptString` is
  not used, and a second example should not use it either: it treats the string as
  AnsiString and encrypts in CFB8bit with a zero IV, so the same key encrypted twice comes
  out the same.
- **Defaults live once** in `HelpChatAI.Settings` constants (`HELPCHAT_DEF_*`). Settings also
  load/save as JSON (`helpchatai.json`: app file next to the exe, then per-user file in
  `%APPDATA%\<Exe>`); a new property must be added to `Assign`, `LoadFromJSON`, `SaveToJSON`
  and the round-trip test (the `Assign` test finds it by itself). A new published property
  of a component goes into its `Assign`, which the preview runs on.
  **Never commit a `helpchatai.json` containing a key** (it is svn-ignored).
  **A published string the constructor fills needs a `stored` function**: a string has no
  `default` directive, so Delphi writes every non-empty one - a component just dropped on a
  form wrote `Provider = 'stub'`, the Claude model, endpoint and version, the Azure version
  and an empty `Models = <>`, freezing today's defaults into the form. `IsProviderStored`,
  `IsModelsStored` (a collection is written even empty), `IsModelStored`/`IsBaseUrlStored`
  (against `DefaultModel`/`DefaultBaseUrl` of the section), `IsApiVersionStored`,
  `IsAzureApiVersionStored`; the fields keep their values, so code reading `Claude.Model`
  sees the same string. `FormFile_KeepsOnlyWhatDiffersFromTheDefaults` streams it as the
  IDE does.
- Localized strings: add the id to `THelpChatMsgId`, to the `resourcestring` table of every language in
  `HelpChatAI.Messages` and to every case function (nine languages today) (a test fails if one language is
  missing a string, another if a translation loses or adds a `%s`). A new language: a member
  at the end of `THelpChatLanguage`, its code, names and Windows primary language id in the
  `LANGUAGE_*` tables, a table and a case function, its flag in
  `resources/HelpChatAI.Providers.rc`, and the member in `HELPCHAT_ALL_LANGUAGES`.

## Conventions

- Ethea header block on every unit; `/// <summary>` XML doc on public types and members.
- Prefix: units `HelpChatAI.*`, types `THelpChat*` / `IHelpChat*`, constants `HELPCHAT_*`,
  CSS classes `hc-chat-*`. Locals `L*`, parameters `A*`, fields `F*`.
- New test fixtures go in `Test/source/HelpChatAI.Tests.*.pas` and are added to the `.dpr` uses.
- `Ext/` and `Setup/InnoSetupScripts` are other repositories (svn:externals), not files of
  this one: a change belongs there, as its own commit, and reaches every Ethea project that
  uses them — so it is made generic and, where it changes behaviour, kept behind a define.

## DPM package (delphi.dev)

The library is also published as a DPM package (Delphi Package Manager, https://delphi.dev,
organization EtheaDev): spec `EtheaDev.HelpChatAI.dspec` in the root (id `EtheaDev.HelpChatAI`). It is packed from the GitHub
clone and pushed by `D:\ETHEA\GitHub_EtheaDev\_sync\sync_project.py Delphi-HelpChatAI --release`; `version`
is aligned to the README release notes automatically and `repositoryCommit: '#HASH#'` is replaced
at pack time: don't edit them by hand.

**Syncing the GitHub clone and publishing (GitHub release, DPM) belong to a dedicated agent,
not to whoever works on the code here**: never run `sync_project.py`, `--release` or a push.
The work here ends with the SVN commit; say when something is ready to go out.

**Keep the dspec aligned with the packages and the Setup**: when a package folder is added or
removed (new Delphi version), a `.dpk` is added/renamed, a new kind of file is needed by the
packages (`.dfm`, `.res`, `.dcr`, ...), or a platform is enabled/disabled in a runtime `.dproj`,
update `targetPlatforms` / `templates` (`source`, `build`, `design`) in the same commit. Check
with `python D:\ETHEA\GitHub_EtheaDev\_sync\dpm_tools.py Delphi-HelpChatAI`: the publishing script refuses
to commit/release while the check fails.

- Delphi 10.4 and 11: VCL packages; 12 and 13: VCL + FMX (template `vclfmx`).
- Dependencies: `EtheaDev.MarkdownProcessor` (range `[2.1.2,)`: raise it when a newer
  MarkdownProcessor is required) and Indy as `bundled` (the IDE's copy).
- `copyLocal` copies `Redist\WebView2\x86|x64\WebView2Loader.dll` next to the executable.
