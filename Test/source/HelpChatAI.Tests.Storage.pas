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
unit HelpChatAI.Tests.Storage;

{ Where HelpChat keeps what it remembers (IHelpChatStorage): the engine
  writes the kinds a storage takes there and the others to the files of
  before; the registry keeps the state and the UI state, and holds the
  configuration as a tree, the machine winning over every file. The registry
  tests work under HKCU\Software\Ethea\HelpChatAITests and remove what they
  write; HKLM is played by a key of the user (HelpChatRegistryMachineRoot). }

interface

uses
  DUnitX.TestFramework,
  HelpChatAI.Types,
  HelpChatAI.Settings,
  HelpChatAI.Storage;

type
  [TestFixture]
  TStorageTests = class
  private
    FKey: string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure FileStorage_WritesTheFileItsFunctionNames;
    [Test] procedure Engine_KeepsWhatTheStorageTakes_There;
    [Test] procedure Engine_KindsTheStorageLeaves_GoToTheFiles;
    [Test] procedure UiState_OnAStorage_KeepsProfilesApart;
    [Test] procedure CreateStateStorage_FileIsNil_RegistryNeedsAKey;
    [Test] procedure Registry_Storage_RoundTrip;
    [Test] procedure Registry_Configuration_IsATree;
    [Test] procedure Registry_Models_KeepTheBareNames;
    [Test] procedure Registry_Machine_WinsOverTheNamedFile;
    [Test] procedure ConfigSources_TheOrderOfTheDefaults;
    [Test] procedure ConfigEditor_ListsTheRegistry_InTheOrderItIsRead;
    [Test] procedure ConfigEditor_SavesToTheRegistry_OnlyWhatChanged;
  end;

implementation

uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.JSON,
  System.SyncObjs,
  System.Generics.Collections,
  HelpChatAI.Messages,
  HelpChatAI.Store,
  HelpChatAI.Engine,
  HelpChatAI.Storage.Registry,
  HelpChatAI.UiState,
  HelpChatAI.ConfigController,
  HelpChatAI.Tests.Helpers;

type
  /// <summary>A storage in memory, for the kinds it is given.</summary>
  TMemoryStorage = class(TInterfacedObject, IHelpChatStorage)
  private
    FKinds: THelpChatStorageKinds;
    FItems: TDictionary<string, string>;
    FLock: TCriticalSection;
    function Address(const AKind: THelpChatStorageKind; const AProfile, AKey: string): string;
  public
    constructor Create(const AKinds: THelpChatStorageKinds);
    destructor Destroy; override;
    function Handles(const AKind: THelpChatStorageKind): Boolean;
    function Read(const AKind: THelpChatStorageKind; const AProfile, AKey: string;
      out AText: string): Boolean;
    procedure Write(const AKind: THelpChatStorageKind; const AProfile, AKey, AText: string);
    procedure Delete(const AKind: THelpChatStorageKind; const AProfile, AKey: string);
    function Text(const AKind: THelpChatStorageKind; const AProfile, AKey: string): string;
  end;

{ TMemoryStorage }

constructor TMemoryStorage.Create(const AKinds: THelpChatStorageKinds);
begin
  inherited Create;
  FKinds := AKinds;
  FItems := TDictionary<string, string>.Create;
  FLock := TCriticalSection.Create;
end;

destructor TMemoryStorage.Destroy;
begin
  FLock.Free;
  FItems.Free;
  inherited;
end;

function TMemoryStorage.Address(const AKind: THelpChatStorageKind;
  const AProfile, AKey: string): string;
begin
  Result := Format('%d|%s|%s', [Ord(AKind), AProfile, AKey]);
end;

function TMemoryStorage.Handles(const AKind: THelpChatStorageKind): Boolean;
begin
  Result := AKind in FKinds;
end;

function TMemoryStorage.Read(const AKind: THelpChatStorageKind;
  const AProfile, AKey: string; out AText: string): Boolean;
begin
  FLock.Enter;
  try
    Result := FItems.TryGetValue(Address(AKind, AProfile, AKey), AText);
  finally
    FLock.Leave;
  end;
end;

procedure TMemoryStorage.Write(const AKind: THelpChatStorageKind;
  const AProfile, AKey, AText: string);
begin
  FLock.Enter;
  try
    FItems.AddOrSetValue(Address(AKind, AProfile, AKey), AText);
  finally
    FLock.Leave;
  end;
end;

procedure TMemoryStorage.Delete(const AKind: THelpChatStorageKind;
  const AProfile, AKey: string);
begin
  FLock.Enter;
  try
    FItems.Remove(Address(AKind, AProfile, AKey));
  finally
    FLock.Leave;
  end;
end;

function TMemoryStorage.Text(const AKind: THelpChatStorageKind;
  const AProfile, AKey: string): string;
begin
  if not Read(AKind, AProfile, AKey, Result) then
    Result := '';
end;

{ helpers }

const
  TESTS_KEY = 'Software\Ethea\HelpChatAITests';

function ParseObject(const AJson: string): TJSONObject;
begin
  Result := TJSONObject.ParseJSONValue(AJson) as TJSONObject;
end;

procedure WriteTree(const ARoot: HKEY; const AKey, AJson: string);
var
  LObject: TJSONObject;
begin
  LObject := ParseObject(AJson);
  try
    HelpChatRegistryWriteJSON(ARoot, AKey, LObject);
  finally
    LObject.Free;
  end;
end;

{ TStorageTests }

procedure TStorageTests.Setup;
var
  LGuid: TGUID;
begin
  CreateGUID(LGuid);
  FKey := TESTS_KEY + '\' + GUIDToString(LGuid);
end;

procedure TStorageTests.TearDown;
begin
  HelpChatRegistryDeleteKey(HKEY_CURRENT_USER, FKey);
end;

procedure TStorageTests.FileStorage_WritesTheFileItsFunctionNames;
var
  LFolder: string;
  LStorage: IHelpChatStorage;
  LText: string;
begin
  LFolder := TPath.Combine(TPath.GetTempPath, 'HelpChatStorage-' + IntToStr(GetTickCount));
  LStorage := THelpChatFileStorage.Create(
    function(const AKind: THelpChatStorageKind; const AProfile, AKey: string): string
    begin
      Result := TPath.Combine(LFolder, AProfile + '-' + AKey + '.json');
    end, [hskConversation]);
  try
    Assert.IsTrue(LStorage.Handles(hskConversation));
    Assert.IsFalse(LStorage.Handles(hskState), 'only the kinds it was given');
    Assert.IsFalse(LStorage.Read(hskConversation, 'Sales', 'anna', LText), 'nothing yet');
    LStorage.Write(hskConversation, 'Sales', 'anna', '{"a":1}');
    Assert.IsTrue(TFile.Exists(TPath.Combine(LFolder, 'Sales-anna.json')),
      'the file the function names, its folder created');
    Assert.IsTrue(LStorage.Read(hskConversation, 'Sales', 'anna', LText));
    Assert.AreEqual('{"a":1}', LText);
    LStorage.Delete(hskConversation, 'Sales', 'anna');
    Assert.IsFalse(LStorage.Read(hskConversation, 'Sales', 'anna', LText), 'deleted');
  finally
    if TDirectory.Exists(LFolder) then
      TDirectory.Delete(LFolder, True);
  end;
end;

procedure TStorageTests.Engine_KeepsWhatTheStorageTakes_There;
var
  LSettings: THelpChatSettings;
  LStorage: TMemoryStorage;
  LStorageRef: IHelpChatStorage;
  LEngine: THelpChatEngine;
  LResult: THelpChatSendResult;
  LFile: string;
  LSaved: THelpChatLanguage;
begin
  LSaved := HelpChatDefaultLanguage;
  LFile := TempFileName;
  LStorage := TMemoryStorage.Create([hskConversation, hskState]);
  LStorageRef := LStorage;
  LSettings := THelpChatSettings.Create;
  try
    LSettings.Language := hclEnglish;
    LSettings.Languages := [hclEnglish, hclSpanish];
    LSettings.PersistConversation := True;
    LSettings.ConversationFile := LFile;
    LSettings.DocIndexFile := 'Z:\no\index.json';
    LSettings.Storage := LStorageRef;
    LEngine := THelpChatEngine.Create(LSettings);
    try
      LResult := LEngine.Send('remember me');
      Assert.IsTrue(WaitFor(
        function: Boolean
        var
          LMessage: THelpChatMessage;
        begin
          Result := LEngine.TryGetMessage(LResult.AssistantMessage.Id, LMessage) and
            not LMessage.Pending;
        end));
      Assert.IsTrue(LEngine.SelectLanguage(hclSpanish));
      LEngine.Stop;
    finally
      LEngine.Free;
    end;
    Assert.Contains(LStorage.Text(hskConversation, '', HELPCHAT_DEFAULT_CONVERSATION),
      'remember me', 'the conversation is in the storage');
    Assert.Contains(LStorage.Text(hskState, '', ''), '"es"', 'and the language picked');
    Assert.IsFalse(TFile.Exists(LFile), 'not in the file');
    Assert.IsFalse(TFile.Exists(LSettings.ResolveStateFile), 'nor in the state file');

    // Read back from there at the next start.
    LSettings.Language := hclEnglish;
    LEngine := THelpChatEngine.Create(LSettings);
    try
      LEngine.Start;
      Assert.AreEqual(2, Integer(Length(LEngine.Messages)));
      Assert.AreEqual('remember me', LEngine.Messages[0].Content);
      Assert.AreEqual(Ord(hclSpanish), Ord(LEngine.ActiveLanguage));
      LEngine.Stop;
    finally
      LEngine.Free;
    end;
  finally
    LSettings.Free;
    HelpChatDefaultLanguage := LSaved;
    if TFile.Exists(LFile) then
      TFile.Delete(LFile);
  end;
end;

procedure TStorageTests.Engine_KindsTheStorageLeaves_GoToTheFiles;
var
  LSettings: THelpChatSettings;
  LStorage: TMemoryStorage;
  LStorageRef: IHelpChatStorage;
  LEngine: THelpChatEngine;
  LResult: THelpChatSendResult;
  LFile: string;
begin
  LFile := TempFileName;
  LStorage := TMemoryStorage.Create([hskState]);
  LStorageRef := LStorage;
  LSettings := THelpChatSettings.Create;
  try
    LSettings.Language := hclEnglish;
    LSettings.MaxStoredChats := 0;  // the conversation file, not a chat history
    LSettings.PersistConversation := True;
    LSettings.ConversationFile := LFile;
    LSettings.DocIndexFile := 'Z:\no\index.json';
    LSettings.Storage := LStorageRef;
    LEngine := THelpChatEngine.Create(LSettings);
    try
      LResult := LEngine.Send('to the file');
      Assert.IsTrue(WaitFor(
        function: Boolean
        var
          LMessage: THelpChatMessage;
        begin
          Result := LEngine.TryGetMessage(LResult.AssistantMessage.Id, LMessage) and
            not LMessage.Pending;
        end));
      LEngine.Stop;
    finally
      LEngine.Free;
    end;
    Assert.IsTrue(TFile.Exists(LFile), 'a storage that does not take it leaves it to the file');
    Assert.AreEqual('', LStorage.Text(hskConversation, '', HELPCHAT_DEFAULT_CONVERSATION));
  finally
    LSettings.Free;
    if TFile.Exists(LFile) then
      TFile.Delete(LFile);
  end;
end;

procedure TStorageTests.UiState_OnAStorage_KeepsProfilesApart;
var
  LStorage: IHelpChatStorage;
  LPlace: THelpChatBubblePlace;
  LPanel: TJSONObject;
  LRoot: TJSONObject;
begin
  LStorage := TMemoryStorage.Create([hskUi]);
  Assert.IsTrue(HelpChatSaveBubblePlace(LStorage, 'A', 'TMainForm',
    THelpChatBubblePlace.Create(hbcTopLeft, 1, 2)));
  Assert.IsTrue(HelpChatSaveBubblePlace(LStorage, 'B', 'TMainForm',
    THelpChatBubblePlace.Create(hbcBottomLeft, 3, 4)));
  LPanel := TJSONObject.Create;
  LPanel.AddPair('width', TJSONNumber.Create(640));
  Assert.IsTrue(HelpChatUiStateWrite(LStorage, 'A', HELPCHAT_UI_STATE_PANEL, LPanel));

  Assert.IsTrue(HelpChatLoadBubblePlace(LStorage, 'A', 'TMainForm', LPlace));
  Assert.AreEqual(Ord(hbcTopLeft), Ord(LPlace.Corner));
  Assert.AreEqual(1, LPlace.OffsetX, 'the window kept the bubble');
  Assert.IsTrue(HelpChatLoadBubblePlace(LStorage, 'B', 'TMainForm', LPlace));
  Assert.AreEqual(Ord(hbcBottomLeft), Ord(LPlace.Corner));
  LRoot := HelpChatUiStateLoad(LStorage, 'B');
  try
    Assert.IsNull(LRoot.GetValue(HELPCHAT_UI_STATE_PANEL), 'the window of A is not B''s');
  finally
    LRoot.Free;
  end;
  Assert.IsTrue(HelpChatForgetBubblePlace(LStorage, 'A', 'TMainForm'));
  Assert.IsFalse(HelpChatLoadBubblePlace(LStorage, 'A', 'TMainForm', LPlace));
end;

procedure TStorageTests.CreateStateStorage_FileIsNil_RegistryNeedsAKey;
var
  LStorage: IHelpChatStorage;
begin
  Assert.IsNull(HelpChatCreateStateStorage(hstFile, FKey), 'the files, as before');
  Assert.WillRaise(
    procedure
    begin
      HelpChatCreateStateStorage(hstRegistry, '  ');
    end, EHelpChatConfigError);
  LStorage := HelpChatCreateStateStorage(hstRegistry, FKey);
  Assert.IsNotNull(LStorage);
  Assert.IsTrue(LStorage.Handles(hskState));
  Assert.IsTrue(LStorage.Handles(hskUi));
  Assert.IsFalse(LStorage.Handles(hskConversation), 'the conversation stays in its file');
end;

procedure TStorageTests.Registry_Storage_RoundTrip;
var
  LStorage: IHelpChatStorage;
  LText: string;
begin
  LStorage := THelpChatRegistryStorage.Create(HKEY_CURRENT_USER, FKey);
  Assert.IsFalse(LStorage.Read(hskState, '', '', LText), 'nothing yet');
  LStorage.Write(hskState, '', '', '{"Language":"it"}');
  LStorage.Write(hskState, 'Sales', '', '{"Language":"de"}');
  LStorage.Write(hskUi, 'Sales', '', '{"panel":{}}');
  Assert.IsTrue(LStorage.Read(hskState, '', '', LText));
  Assert.AreEqual('{"Language":"it"}', LText, 'the default assistant');
  Assert.IsTrue(LStorage.Read(hskState, 'Sales', '', LText));
  Assert.AreEqual('{"Language":"de"}', LText, 'a profile, apart');
  Assert.IsTrue(LStorage.Read(hskUi, 'Sales', '', LText));
  Assert.AreEqual('{"panel":{}}', LText);
  // Not asked to: the conversation is not written.
  LStorage.Write(hskConversation, '', 'default', 'x');
  Assert.IsFalse(LStorage.Read(hskConversation, '', 'default', LText));
  LStorage.Delete(hskState, 'Sales', '');
  Assert.IsFalse(LStorage.Read(hskState, 'Sales', '', LText), 'deleted');
  Assert.IsTrue(LStorage.Read(hskState, '', '', LText), 'the other one stays');
end;

procedure TStorageTests.Registry_Configuration_IsATree;
var
  LSettings: THelpChatSettings;
  LRead: TJSONObject;
  LModels: TJSONArray;
begin
  WriteTree(HKEY_CURRENT_USER, FKey + '\Configuration',
    '{"AssistantName": "Giulio", "PersistConversation": false, "MaxStoredMessages": 7,' +
    ' "Languages": ["it", "en"], "Claude": {"Model": "claude-x"},' +
    ' "Models": [{"Name": "Zeta", "Provider": "claude"}, {"Name": "Alpha", "Provider": "gemini"}],' +
    ' "Profiles": {"Sales": {"AssistantName": "Sara"}}}');

  LRead := HelpChatRegistryReadJSON(HKEY_CURRENT_USER, FKey + '\Configuration');
  try
    Assert.IsNotNull(LRead);
    Assert.IsTrue(LRead.GetValue('Languages') is TJSONArray, 'REG_MULTI_SZ is an array');
    Assert.IsTrue(LRead.GetValue('MaxStoredMessages') is TJSONNumber, 'REG_DWORD is a number');
    Assert.IsTrue(LRead.GetValue('Claude') is TJSONObject, 'a sub-key is a section');
    LModels := LRead.GetValue('Models') as TJSONArray;
    Assert.AreEqual(2, LModels.Count);
    Assert.AreEqual('Zeta', (LModels.Items[0] as TJSONObject).GetValue<string>('Name'),
      'the models in the order of their keys, not of their names');
  finally
    LRead.Free;
  end;

  LSettings := THelpChatSettings.Create;
  try
    LSettings.Profile := 'Sales';
    Assert.IsTrue(LSettings.LoadFromSource('HKCU\' + FKey + '\Configuration'));
    Assert.AreEqual('Sara', LSettings.AssistantName, 'the profile on top of the root');
    Assert.IsFalse(LSettings.PersistConversation, 'a REG_DWORD 0 is False');
    Assert.AreEqual(7, LSettings.MaxStoredMessages);
    Assert.IsTrue(LSettings.Languages = [hclItalian, hclEnglish]);
    Assert.AreEqual('claude-x', LSettings.Claude.Model);
    Assert.AreEqual(2, LSettings.Models.Count);
    Assert.AreEqual('Zeta', LSettings.Models[0].Name);
    Assert.IsFalse(LSettings.LoadFromSource('HKCU\' + FKey + '\Nothing'), 'no key, nothing read');
  finally
    LSettings.Free;
  end;
end;

procedure TStorageTests.Registry_Models_KeepTheBareNames;
var
  LRead: TJSONObject;
  LModels: TJSONArray;
begin
  // What the demo writes when it stores the key of one model of the
  // catalogue: that one as an object, the others by name.
  WriteTree(HKEY_CURRENT_USER, FKey + '\Configuration',
    '{"Models": ["Claude", {"Name": "Groq", "ApiKeyEncrypted": "x"}, "OpenAI"]}');
  LRead := HelpChatRegistryReadJSON(HKEY_CURRENT_USER, FKey + '\Configuration');
  try
    LModels := LRead.GetValue('Models') as TJSONArray;
    Assert.AreEqual(3, LModels.Count);
    Assert.IsTrue(LModels.Items[0] is TJSONString, 'a name stays a name');
    Assert.AreEqual('Claude', LModels.Items[0].Value);
    Assert.IsTrue(LModels.Items[1] is TJSONObject, 'a model stays a model');
    Assert.AreEqual('x', (LModels.Items[1] as TJSONObject).GetValue<string>('ApiKeyEncrypted'));
    Assert.AreEqual('OpenAI', LModels.Items[2].Value, 'in their order');
  finally
    LRead.Free;
  end;
end;

procedure TStorageTests.Registry_Machine_WinsOverTheNamedFile;
var
  LMachine: HKEY;
  LDisposition: DWORD;
  LSaved: HKEY;
  LFile: string;
  LSettings: THelpChatSettings;
  LSources: TArray<string>;
begin
  LFile := TempFileName;
  TFile.WriteAllText(LFile, '{"AssistantName": "File", "Instructions": "from the file"}',
    TEncoding.UTF8);
  WriteTree(HKEY_CURRENT_USER, FKey + '\Configuration', '{"AssistantName": "User"}');
  Assert.AreEqual(ERROR_SUCCESS, Integer(RegCreateKeyEx(HKEY_CURRENT_USER,
    PChar(FKey + '\Machine'), 0, nil, 0, KEY_ALL_ACCESS, nil, LMachine, @LDisposition)));
  LSaved := HelpChatRegistryMachineRoot;
  LSettings := THelpChatSettings.Create;
  try
    WriteTree(LMachine, FKey + '\Configuration', '{"AssistantName": "Machine"}');
    HelpChatRegistryMachineRoot := LMachine;
    LSources := LSettings.LoadConfiguration(LFile, FKey);
    Assert.AreEqual('Machine', LSettings.AssistantName, 'the machine wins over the file');
    Assert.AreEqual('from the file', LSettings.Instructions, 'and leaves the rest to it');
    Assert.AreEqual(2, Integer(Length(LSources)), 'the user''s registry is not read with a named file');
    Assert.AreEqual(LFile, LSources[0]);
    Assert.AreEqual('HKLM\' + FKey + '\Configuration', LSources[1]);
  finally
    HelpChatRegistryMachineRoot := LSaved;
    LSettings.Free;
    RegCloseKey(LMachine);
    if TFile.Exists(LFile) then
      TFile.Delete(LFile);
  end;
end;

procedure TStorageTests.ConfigSources_TheOrderOfTheDefaults;
var
  LSources: TArray<string>;
begin
  LSources := THelpChatSettings.ConfigSources('', 'Software\X\', 'C:\App\Crm.exe', 'C:\App');
  Assert.AreEqual(5, Integer(Length(LSources)));
  Assert.AreEqual(THelpChatSettings.SharedUserConfigFile, LSources[0]);
  Assert.AreEqual('C:\App\helpchatai.json', LSources[1]);
  Assert.AreEqual('HKCU\Software\X\Configuration', LSources[2], 'the user''s registry...');
  Assert.AreEqual(TPath.Combine(TPath.Combine(TPath.GetHomePath, 'Crm'), 'helpchatai.json'),
    LSources[3], '...before the per-user file');
  Assert.AreEqual('HKLM\Software\X\Configuration', LSources[4], 'the machine last');

  LSources := THelpChatSettings.ConfigSources('my.json', 'Software\X', 'C:\App\Crm.exe', 'C:\App');
  Assert.AreEqual(2, Integer(Length(LSources)));
  Assert.AreEqual('C:\App\my.json', LSources[0]);
  Assert.AreEqual('HKLM\Software\X\Configuration', LSources[1]);

  LSources := THelpChatSettings.ConfigSources('', '', 'C:\App\Crm.exe', 'C:\App');
  Assert.AreEqual(3, Integer(Length(LSources)), 'no key: the three files of before');
end;

procedure TStorageTests.ConfigEditor_ListsTheRegistry_InTheOrderItIsRead;
var
  LFiles: TArray<THelpChatConfigFile>;
begin
  LFiles := THelpChatConfigController.FilesFor('C:\App\Crm.exe', '', 'Software\X');
  Assert.AreEqual(5, Integer(Length(LFiles)));
  Assert.AreEqual(Ord(cfkShared), Ord(LFiles[0].Kind));
  Assert.AreEqual(Ord(cfkApplication), Ord(LFiles[1].Kind));
  Assert.AreEqual(Ord(cfkUserRegistry), Ord(LFiles[2].Kind));
  Assert.AreEqual('HKCU\Software\X\Configuration', LFiles[2].FileName);
  Assert.AreEqual(Ord(cfkUser), Ord(LFiles[3].Kind));
  Assert.AreEqual(Ord(cfkMachineRegistry), Ord(LFiles[4].Kind));
  Assert.AreEqual('HKLM\Software\X\Configuration', LFiles[4].DisplayName,
    'an error names the whole key');

  LFiles := THelpChatConfigController.FilesFor('C:\App\Crm.exe', 'my.json', 'Software\X');
  Assert.AreEqual(2, Integer(Length(LFiles)), 'a named file, then the machine');
  Assert.AreEqual(Ord(cfkNamed), Ord(LFiles[0].Kind));
  Assert.AreEqual(Ord(cfkMachineRegistry), Ord(LFiles[1].Kind));

  Assert.AreEqual(3, Integer(Length(THelpChatConfigController.FilesFor('C:\App\Crm.exe', '', ''))),
    'no key: the three files of before');
end;

procedure TStorageTests.ConfigEditor_SavesToTheRegistry_OnlyWhatChanged;
var
  LComponent: THelpChatSettings;
  LController: THelpChatConfigController;
  LKey: HKEY;
  LType, LSize: DWORD;
  LExpand, LText: string;
  LBlob: Byte;
  LRead: TJSONObject;
  I: Integer;
begin
  WriteTree(HKEY_CURRENT_USER, FKey + '\Configuration',
    '{"AssistantName": "Giulio", "Instructions": "be brief", "Claude": {"Model": "m1"}}');
  // What the editor does not show and must not rewrite: a variable in a
  // REG_EXPAND_SZ, a value of another type.
  Assert.AreEqual(ERROR_SUCCESS, Integer(RegOpenKeyEx(HKEY_CURRENT_USER,
    PChar(FKey + '\Configuration'), 0, KEY_ALL_ACCESS, LKey)));
  try
    LExpand := '%TEMP%\Help';
    RegSetValueEx(LKey, 'DocFolder', 0, REG_EXPAND_SZ, PChar(LExpand),
      (Length(LExpand) + 1) * SizeOf(Char));
    LBlob := 7;
    RegSetValueEx(LKey, 'Blob', 0, REG_BINARY, @LBlob, 1);
  finally
    RegCloseKey(LKey);
  end;

  LComponent := THelpChatSettings.Create;
  try
    LController := THelpChatConfigController.Create(LComponent, '', 'C:\App\Crm.exe', '', FKey);
    try
      for I := 0 to High(LController.Files) do
        if LController.Files[I].Kind = cfkUserRegistry then
          LController.TargetIndex := I;
      Assert.AreEqual(Ord(cfkUserRegistry), Ord(LController.Files[LController.TargetIndex].Kind));
      Assert.IsTrue(LController.GetValue('AssistantName', ccsRoot, LText));
      Assert.AreEqual('Giulio', LText, 'read from the registry');
      LController.SetValue('AssistantName', ccsRoot, 'Sara');
      LController.RemoveValue('Instructions', ccsRoot);
      Assert.IsTrue(LController.Save, LController.LastError);
    finally
      LController.Free;
    end;
  finally
    LComponent.Free;
  end;

  LRead := HelpChatRegistryReadJSON(HKEY_CURRENT_USER, FKey + '\Configuration');
  try
    Assert.AreEqual('Sara', LRead.GetValue<string>('AssistantName'), 'the change is written');
    Assert.IsNull(LRead.GetValue('Instructions'), 'what was taken away is removed');
    Assert.AreEqual('m1', (LRead.GetValue('Claude') as TJSONObject).GetValue<string>('Model'),
      'the rest stays');
  finally
    LRead.Free;
  end;
  Assert.AreEqual(ERROR_SUCCESS, Integer(RegOpenKeyEx(HKEY_CURRENT_USER,
    PChar(FKey + '\Configuration'), 0, KEY_READ, LKey)));
  try
    LSize := 0;
    Assert.AreEqual(ERROR_SUCCESS, Integer(RegQueryValueEx(LKey, 'DocFolder', nil, @LType, nil, @LSize)));
    Assert.AreEqual(Integer(REG_EXPAND_SZ), Integer(LType), 'a value nobody changed keeps its type');
    Assert.AreEqual(ERROR_SUCCESS, Integer(RegQueryValueEx(LKey, 'Blob', nil, @LType, nil, @LSize)),
      'a value the editor cannot read stays');
  finally
    RegCloseKey(LKey);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TStorageTests);

end.
