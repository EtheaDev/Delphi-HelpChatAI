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
///  The registry of Windows as a place for what HelpChat remembers and for
///  its configuration.
///
///  <c>THelpChatRegistryStorage</c> keeps the state and the UI state of an
///  assistant under a key of the user (<c>HKCU\&lt;Key&gt;\State</c> and
///  <c>\Ui</c>, one value per profile, the JSON as it would be in the file).
///  The conversation is not its business by default: a conversation is tens
///  or hundreds of KB, and HKCU is a hive loaded whole at every logon and
///  copied with a roaming profile.
///
///  The configuration is read as a tree, so that an administrator can set
///  one value at a time (regedit, a .reg file, Group Policy Preferences):
///  under <c>&lt;Key&gt;\Configuration</c> a sub-key is a section
///  (<c>Claude</c>, <c>Profiles\Sales</c>), a <c>REG_SZ</c> a string
///  (<c>REG_EXPAND_SZ</c> with its variables expanded), a <c>REG_DWORD</c> or
///  <c>REG_QWORD</c> a number - and a boolean, 0 or not -, a
///  <c>REG_MULTI_SZ</c> an array of strings (<c>Languages</c>, <c>Skills</c>,
///  the names of <c>Models</c> in a profile). A sub-key named <c>Models</c> is
///  the catalogue: one sub-key per model, in the order of their names when
///  they are all numbers ("1", "2"...), alphabetical otherwise, the name of
///  the sub-key being the <c>Name</c> of a model that does not write one; a
///  sub-key that holds nothing but a name is a bare name, a model of the
///  catalogue already loaded (<c>"Models": ["Claude", {...}]</c>). The
///  JSON it makes is read by the same <c>LoadFromJSONObject</c> as a file.
///
///  The 64-bit view is read and written by 32-bit applications too
///  (<c>KEY_WOW64_64KEY</c>): what an administrator writes under
///  <c>HKLM\Software</c> with the regedit of the system is what both see.
///  Windows only: elsewhere the unit is empty.
/// </summary>
unit HelpChatAI.Storage.Registry;

{$I HelpChatAI.inc}

interface

{$IFDEF MSWINDOWS}
uses
  Winapi.Windows,
  System.SysUtils,
  System.JSON,
  HelpChatAI.Storage;

const
  /// <summary>The sub-key of <c>RegistryKey</c> the configuration is read
  /// from, in HKCU and in HKLM.</summary>
  HELPCHAT_REGISTRY_CONFIG_SUBKEY = 'Configuration';
  /// <summary>The sub-keys of <c>RegistryKey</c> the storage writes to.</summary>
  HELPCHAT_REGISTRY_STATE_SUBKEY = 'State';
  HELPCHAT_REGISTRY_UI_SUBKEY = 'Ui';
  HELPCHAT_REGISTRY_CONVERSATION_SUBKEY = 'Conversation';

var
  /// <summary>The root of the configuration of the machine:
  /// <c>HKEY_LOCAL_MACHINE</c>. A variable for the tests alone, which have
  /// no right to write there and point it at a key of the user; an
  /// application never changes it.</summary>
  HelpChatRegistryMachineRoot: HKEY = HKEY_LOCAL_MACHINE;

type
  /// <summary>Keeps texts in the registry, under AKey of ARoot: one value per
  /// profile in <c>State</c> and <c>Ui</c> (the default value of the key for
  /// the default assistant), and - only when asked for - one per
  /// conversation key in <c>Conversation\&lt;Profile&gt;</c>.</summary>
  THelpChatRegistryStorage = class(TInterfacedObject, IHelpChatStorage)
  private
    FRoot: HKEY;
    FKey: string;
    FKinds: THelpChatStorageKinds;
    function KeyOf(const AKind: THelpChatStorageKind; const AProfile: string): string;
    function ValueOf(const AKind: THelpChatStorageKind; const AProfile, AKey: string): string;
  public
    /// <summary>AKey is relative to ARoot (<c>Software\Ethea\CRM\HelpChatAI</c>);
    /// AKinds what it keeps, the state and the UI state by default.</summary>
    constructor Create(const ARoot: HKEY; const AKey: string;
      const AKinds: THelpChatStorageKinds = [hskState, hskUi]);
    function Handles(const AKind: THelpChatStorageKind): Boolean;
    function Read(const AKind: THelpChatStorageKind; const AProfile, AKey: string;
      out AText: string): Boolean;
    procedure Write(const AKind: THelpChatStorageKind; const AProfile, AKey, AText: string);
    procedure Delete(const AKind: THelpChatStorageKind; const AProfile, AKey: string);
    property Root: HKEY read FRoot;
    property Key: string read FKey;
  end;

/// <summary>The tree under AKey of ARoot as a JSON object (see the unit), or
/// nil when the key does not exist. The caller frees it.</summary>
function HelpChatRegistryReadJSON(const ARoot: HKEY; const AKey: string): TJSONObject;

/// <summary>Writes AObject as a tree under AKey of ARoot, the way
/// <see cref="HelpChatRegistryReadJSON" /> reads it: what turns a
/// helpchatai.json into the registry of a machine. The values already there
/// are kept unless AObject names them; an array of objects is written as
/// sub-keys "1", "2"... after the old ones are removed; a null is skipped.</summary>
procedure HelpChatRegistryWriteJSON(const ARoot: HKEY; const AKey: string;
  const AObject: TJSONObject);

/// <summary>Writes under AKey of ARoot what changed from AOld to ANew, both
/// as <see cref="HelpChatRegistryReadJSON" /> reads them: a value that
/// differs is written again, a value or a section that ANew no longer has is
/// removed, and nothing else is touched - so a value the reader skipped (a
/// <c>REG_BINARY</c>, the default value of a key) stays, and so does the type
/// of a <c>REG_EXPAND_SZ</c> nobody changed. Names are compared ignoring case,
/// as the registry does. What the configuration editor saves to the
/// registry; AOld nil writes ANew whole.</summary>
procedure HelpChatRegistryUpdateJSON(const ARoot: HKEY; const AKey: string;
  const AOld, ANew: TJSONObject);

/// <summary>Removes AKey of ARoot with everything under it; a key that does
/// not exist is not an error.</summary>
procedure HelpChatRegistryDeleteKey(const ARoot: HKEY; const AKey: string);

/// <summary>"HKCU" or "HKLM" (or the number of another root) and the key:
/// how a source of the configuration is named in a log or a check.</summary>
function HelpChatRegistryPath(const ARoot: HKEY; const AKey: string): string;
{$ENDIF}

implementation

{$IFDEF MSWINDOWS}
uses
  System.Classes,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Win.Registry;

const
  ACCESS_READ = KEY_READ or KEY_WOW64_64KEY;
  ACCESS_WRITE = KEY_READ or KEY_WRITE or KEY_WOW64_64KEY;
  MODELS_KEY = 'Models';

function HelpChatRegistryPath(const ARoot: HKEY; const AKey: string): string;
begin
  if ARoot = HKEY_CURRENT_USER then
    Result := 'HKCU'
  else if ARoot = HKEY_LOCAL_MACHINE then
    Result := 'HKLM'
  else
    Result := Format('HKEY(%x)', [NativeUInt(ARoot)]);
  Result := Result + '\' + AKey;
end;

function ExpandVariables(const AText: string): string;
var
  LSize: DWORD;
begin
  Result := AText;
  if Pos('%', AText) = 0 then
    Exit;
  LSize := ExpandEnvironmentStrings(PChar(AText), nil, 0);
  if LSize = 0 then
    Exit;
  SetLength(Result, LSize);
  LSize := ExpandEnvironmentStrings(PChar(AText), PChar(Result), LSize);
  if LSize = 0 then
    Exit(AText);
  SetLength(Result, LSize - 1);
end;

/// <summary>A value of AKey as JSON, or nil for a type that has none
/// (binary, unknown).</summary>
function ReadValue(const AKey: HKEY; const AName: string): TJSONValue;
var
  LType, LSize: DWORD;
  LBuffer: TBytes;
  LText: string;
  LItems: TArray<string>;
  LArray: TJSONArray;
  LItem: string;
  LDword: DWORD;
  LQword: UInt64;
begin
  Result := nil;
  LSize := 0;
  if RegQueryValueEx(AKey, PChar(AName), nil, @LType, nil, @LSize) <> ERROR_SUCCESS then
    Exit;
  SetLength(LBuffer, LSize + 2 * SizeOf(Char));
  FillChar(LBuffer[0], Length(LBuffer), 0);
  if RegQueryValueEx(AKey, PChar(AName), nil, @LType, @LBuffer[0], @LSize) <> ERROR_SUCCESS then
    Exit;
  case LType of
    REG_SZ, REG_EXPAND_SZ:
      begin
        LText := PChar(@LBuffer[0]);
        if LType = REG_EXPAND_SZ then
          LText := ExpandVariables(LText);
        Result := TJSONString.Create(LText);
      end;
    REG_DWORD:
      begin
        Move(LBuffer[0], LDword, SizeOf(LDword));
        Result := TJSONNumber.Create(Int64(LDword));
      end;
    REG_QWORD:
      begin
        Move(LBuffer[0], LQword, SizeOf(LQword));
        Result := TJSONNumber.Create(Int64(LQword));
      end;
    REG_MULTI_SZ:
      begin
        SetString(LText, PChar(@LBuffer[0]), LSize div SizeOf(Char));
        LItems := LText.Split([#0]);
        LArray := TJSONArray.Create;
        for LItem in LItems do
          if LItem <> '' then
            LArray.Add(LItem);
        Result := LArray;
      end;
  end;
end;

function IsAllNumbers(const ANames: TArray<string>): Boolean;
var
  LName: string;
  LNumber: Integer;
begin
  for LName in ANames do
    if not TryStrToInt(LName, LNumber) then
      Exit(False);
  Result := True;
end;

function ReadTree(const ARoot: HKEY; const AKey: string): TJSONObject; forward;

/// <summary>The catalogue of models: one object per sub-key.</summary>
function ReadModels(const ARoot: HKEY; const AKey: string): TJSONArray;
var
  LRegistry: TRegistry;
  LNames: TStringList;
  LOrdered: TArray<string>;
  LName: string;
  LModel: TJSONObject;
begin
  Result := TJSONArray.Create;
  LRegistry := TRegistry.Create(ACCESS_READ);
  LNames := TStringList.Create;
  try
    LRegistry.RootKey := ARoot;
    if not LRegistry.OpenKeyReadOnly(AKey) then
      Exit;
    LRegistry.GetKeyNames(LNames);
    LRegistry.CloseKey;
    LOrdered := LNames.ToStringArray;
    if IsAllNumbers(LOrdered) then
      TArray.Sort<string>(LOrdered, TComparer<string>.Construct(
        function(const A, B: string): Integer
        begin
          Result := StrToInt(A) - StrToInt(B);
        end))
    else
      TArray.Sort<string>(LOrdered, TStringComparer.Ordinal);
    for LName in LOrdered do
    begin
      LModel := ReadTree(ARoot, AKey + '\' + LName);
      if LModel = nil then
        Continue;
      if (LModel.GetValue('Name') = nil) and not IsAllNumbers([LName]) then
        LModel.AddPair('Name', LName);
      // A key that says nothing but a name is a bare name: a model of the
      // catalogue already loaded, as "Models": ["Claude"] in a file.
      if (LModel.Count = 1) and (LModel.Pairs[0].JsonString.Value = 'Name') then
      begin
        Result.Add(LModel.GetValue<string>('Name'));
        LModel.Free;
      end
      else
        Result.Add(LModel);
    end;
  finally
    LNames.Free;
    LRegistry.Free;
  end;
end;

function ReadTree(const ARoot: HKEY; const AKey: string): TJSONObject;
var
  LRegistry: TRegistry;
  LNames, LKeys: TStringList;
  LName: string;
  LValue: TJSONValue;
begin
  Result := nil;
  LRegistry := TRegistry.Create(ACCESS_READ);
  LNames := TStringList.Create;
  LKeys := TStringList.Create;
  try
    LRegistry.RootKey := ARoot;
    if not LRegistry.OpenKeyReadOnly(AKey) then
      Exit;
    Result := TJSONObject.Create;
    try
      LRegistry.GetValueNames(LNames);
      for LName in LNames do
      begin
        // The default value of a key has no name, and no setting either.
        if LName = '' then
          Continue;
        LValue := ReadValue(LRegistry.CurrentKey, LName);
        if Assigned(LValue) then
          Result.AddPair(LName, LValue);
      end;
      LRegistry.GetKeyNames(LKeys);
      LRegistry.CloseKey;
      for LName in LKeys do
        if SameText(LName, MODELS_KEY) then
          Result.AddPair(LName, ReadModels(ARoot, AKey + '\' + LName))
        else
        begin
          LValue := ReadTree(ARoot, AKey + '\' + LName);
          if Assigned(LValue) then
            Result.AddPair(LName, LValue);
        end;
    except
      FreeAndNil(Result);
      raise;
    end;
  finally
    LKeys.Free;
    LNames.Free;
    LRegistry.Free;
  end;
end;

function HelpChatRegistryReadJSON(const ARoot: HKEY; const AKey: string): TJSONObject;
begin
  Result := ReadTree(ARoot, AKey);
end;

procedure WriteMultiString(const AKey: HKEY; const AName: string; const AItems: TArray<string>);
var
  LText, LItem: string;
begin
  LText := '';
  for LItem in AItems do
    if LItem <> '' then
      LText := LText + LItem + #0;
  LText := LText + #0;
  if RegSetValueEx(AKey, PChar(AName), 0, REG_MULTI_SZ, PChar(LText),
    Length(LText) * SizeOf(Char)) <> ERROR_SUCCESS then
    raise ERegistryException.CreateFmt('Cannot write the value %s', [AName]);
end;

function IsStringArray(const AArray: TJSONArray): Boolean;
var
  LItem: TJSONValue;
begin
  for LItem in AArray do
    if not (LItem is TJSONString) then
      Exit(False);
  Result := True;
end;

procedure DeleteTree(const ARegistry: TRegistry; const AKey: string);
var
  LKeys: TStringList;
  LName: string;
begin
  LKeys := TStringList.Create;
  try
    if not ARegistry.OpenKey(AKey, False) then
      Exit;
    ARegistry.GetKeyNames(LKeys);
    ARegistry.CloseKey;
    for LName in LKeys do
      DeleteTree(ARegistry, AKey + '\' + LName);
    ARegistry.DeleteKey(AKey);
  finally
    LKeys.Free;
  end;
end;

procedure HelpChatRegistryWriteJSON(const ARoot: HKEY; const AKey: string;
  const AObject: TJSONObject);
var
  LRegistry: TRegistry;
  LPair: TJSONPair;
  LName: string;
  LValue: TJSONValue;
  LItems: TArray<string>;
  LItem: TJSONValue;
  LNumber: Int64;
  I: Integer;
begin
  if AObject = nil then
    Exit;
  LRegistry := TRegistry.Create(ACCESS_WRITE);
  try
    LRegistry.RootKey := ARoot;
    for LPair in AObject do
    begin
      LName := LPair.JsonString.Value;
      LValue := LPair.JsonValue;
      if LValue is TJSONObject then
        HelpChatRegistryWriteJSON(ARoot, AKey + '\' + LName, TJSONObject(LValue))
      else if (LValue is TJSONArray) and not IsStringArray(TJSONArray(LValue)) then
      begin
        // A list of objects (the catalogue of models): one sub-key per item,
        // a bare name being a key with nothing but its Name.
        DeleteTree(LRegistry, AKey + '\' + LName);
        I := 0;
        for LItem in TJSONArray(LValue) do
          if LItem is TJSONObject then
          begin
            Inc(I);
            HelpChatRegistryWriteJSON(ARoot, AKey + '\' + LName + '\' + IntToStr(I),
              TJSONObject(LItem));
          end
          else if (LItem is TJSONString) and (LItem.Value <> '') then
          begin
            Inc(I);
            if not LRegistry.OpenKey(AKey + '\' + LName + '\' + IntToStr(I), True) then
              raise ERegistryException.CreateFmt('Cannot open %s',
                [HelpChatRegistryPath(ARoot, AKey + '\' + LName + '\' + IntToStr(I))]);
            try
              LRegistry.WriteString('Name', LItem.Value);
            finally
              LRegistry.CloseKey;
            end;
          end;
      end
      else
      begin
        if not LRegistry.OpenKey(AKey, True) then
          raise ERegistryException.CreateFmt('Cannot open %s', [HelpChatRegistryPath(ARoot, AKey)]);
        try
          if LValue is TJSONArray then
          begin
            LItems := nil;
            for LItem in TJSONArray(LValue) do
              LItems := LItems + [LItem.Value];
            WriteMultiString(LRegistry.CurrentKey, LName, LItems);
          end
          else if LValue is TJSONBool then
            LRegistry.WriteInteger(LName, Ord(TJSONBool(LValue).AsBoolean))
          else if (LValue is TJSONNumber) and TryStrToInt64(LValue.Value, LNumber) and
             (LNumber >= 0) and (LNumber <= High(Integer)) then
            LRegistry.WriteInteger(LName, Integer(LNumber))
          else if not (LValue is TJSONNull) then
            LRegistry.WriteString(LName, LValue.Value);
        finally
          LRegistry.CloseKey;
        end;
      end;
    end;
  finally
    LRegistry.Free;
  end;
end;

function FindPair(const AObject: TJSONObject; const AName: string): TJSONPair;
var
  LPair: TJSONPair;
begin
  Result := nil;
  if AObject = nil then
    Exit;
  for LPair in AObject do
    if SameText(LPair.JsonString.Value, AName) then
      Exit(LPair);
end;

/// <summary>Removes what AOld, read under the name AName of AKey, was made of:
/// a sub-key (a section, the catalogue of models) or a value.</summary>
procedure RemoveEntry(const ARoot: HKEY; const AKey, AName: string; const AOld: TJSONValue);
var
  LRegistry: TRegistry;
begin
  LRegistry := TRegistry.Create(ACCESS_WRITE);
  try
    LRegistry.RootKey := ARoot;
    if (AOld is TJSONObject) or ((AOld is TJSONArray) and not IsStringArray(TJSONArray(AOld))) then
      DeleteTree(LRegistry, AKey + '\' + AName)
    else if LRegistry.OpenKey(AKey, False) then
      try
        if LRegistry.ValueExists(AName) then
          LRegistry.DeleteValue(AName);
      finally
        LRegistry.CloseKey;
      end;
  finally
    LRegistry.Free;
  end;
end;

procedure HelpChatRegistryUpdateJSON(const ARoot: HKEY; const AKey: string;
  const AOld, ANew: TJSONObject);
var
  LPair, LOld: TJSONPair;
  LOne: TJSONObject;
begin
  if ANew = nil then
    Exit;
  for LPair in ANew do
  begin
    LOld := FindPair(AOld, LPair.JsonString.Value);
    if Assigned(LOld) and (LOld.JsonValue is TJSONObject) and (LPair.JsonValue is TJSONObject) then
      HelpChatRegistryUpdateJSON(ARoot, AKey + '\' + LOld.JsonString.Value,
        TJSONObject(LOld.JsonValue), TJSONObject(LPair.JsonValue))
    else if (LOld = nil) or (LOld.JsonValue.ToJSON <> LPair.JsonValue.ToJSON) then
    begin
      // Removed first: a value may have become a section, a list of names
      // a catalogue of models, or the other way round.
      if Assigned(LOld) then
        RemoveEntry(ARoot, AKey, LOld.JsonString.Value, LOld.JsonValue);
      LOne := TJSONObject.Create;
      try
        LOne.AddPair(LPair.JsonString.Value, TJSONValue(LPair.JsonValue.Clone));
        HelpChatRegistryWriteJSON(ARoot, AKey, LOne);
      finally
        LOne.Free;
      end;
    end;
  end;
  if Assigned(AOld) then
    for LOld in AOld do
      if FindPair(ANew, LOld.JsonString.Value) = nil then
        RemoveEntry(ARoot, AKey, LOld.JsonString.Value, LOld.JsonValue);
end;

procedure HelpChatRegistryDeleteKey(const ARoot: HKEY; const AKey: string);
var
  LRegistry: TRegistry;
begin
  LRegistry := TRegistry.Create(ACCESS_WRITE);
  try
    LRegistry.RootKey := ARoot;
    DeleteTree(LRegistry, AKey);
  finally
    LRegistry.Free;
  end;
end;

{ THelpChatRegistryStorage }

constructor THelpChatRegistryStorage.Create(const ARoot: HKEY; const AKey: string;
  const AKinds: THelpChatStorageKinds);
begin
  inherited Create;
  FRoot := ARoot;
  FKey := ExcludeTrailingPathDelimiter(Trim(AKey));
  FKinds := AKinds;
end;

function THelpChatRegistryStorage.Handles(const AKind: THelpChatStorageKind): Boolean;
begin
  Result := (FKey <> '') and (AKind in FKinds);
end;

function THelpChatRegistryStorage.KeyOf(const AKind: THelpChatStorageKind;
  const AProfile: string): string;
begin
  case AKind of
    hskState: Result := FKey + '\' + HELPCHAT_REGISTRY_STATE_SUBKEY;
    hskUi: Result := FKey + '\' + HELPCHAT_REGISTRY_UI_SUBKEY;
  else
    begin
      Result := FKey + '\' + HELPCHAT_REGISTRY_CONVERSATION_SUBKEY;
      if AProfile <> '' then
        Result := Result + '\' + AProfile;
    end;
  end;
end;

function THelpChatRegistryStorage.ValueOf(const AKind: THelpChatStorageKind;
  const AProfile, AKey: string): string;
begin
  // The default assistant is the default value of its key.
  if AKind = hskConversation then
    Result := AKey
  else
    Result := AProfile;
end;

function THelpChatRegistryStorage.Read(const AKind: THelpChatStorageKind;
  const AProfile, AKey: string; out AText: string): Boolean;
var
  LRegistry: TRegistry;
  LName: string;
begin
  AText := '';
  Result := False;
  if not Handles(AKind) then
    Exit;
  LName := ValueOf(AKind, AProfile, AKey);
  LRegistry := TRegistry.Create(ACCESS_READ);
  try
    LRegistry.RootKey := FRoot;
    if not LRegistry.OpenKeyReadOnly(KeyOf(AKind, AProfile)) then
      Exit;
    Result := LRegistry.ValueExists(LName) and
      (LRegistry.GetDataType(LName) in [rdString, rdExpandString]);
    if Result then
      AText := LRegistry.ReadString(LName);
  finally
    LRegistry.Free;
  end;
end;

procedure THelpChatRegistryStorage.Write(const AKind: THelpChatStorageKind;
  const AProfile, AKey, AText: string);
var
  LRegistry: TRegistry;
begin
  if not Handles(AKind) then
    Exit;
  LRegistry := TRegistry.Create(ACCESS_WRITE);
  try
    LRegistry.RootKey := FRoot;
    if not LRegistry.OpenKey(KeyOf(AKind, AProfile), True) then
      raise ERegistryException.CreateFmt('Cannot open %s',
        [HelpChatRegistryPath(FRoot, KeyOf(AKind, AProfile))]);
    LRegistry.WriteString(ValueOf(AKind, AProfile, AKey), AText);
  finally
    LRegistry.Free;
  end;
end;

procedure THelpChatRegistryStorage.Delete(const AKind: THelpChatStorageKind;
  const AProfile, AKey: string);
var
  LRegistry: TRegistry;
begin
  if not Handles(AKind) then
    Exit;
  LRegistry := TRegistry.Create(ACCESS_WRITE);
  try
    LRegistry.RootKey := FRoot;
    if LRegistry.OpenKey(KeyOf(AKind, AProfile), False) then
      LRegistry.DeleteValue(ValueOf(AKind, AProfile, AKey));
  finally
    LRegistry.Free;
  end;
end;
{$ENDIF}

end.
