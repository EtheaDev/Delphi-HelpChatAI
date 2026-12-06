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
///  Where the component keeps what it remembers: the conversation, the state
///  (the model and the language the user picked) and the UI state (the
///  bounds of the window, the place of the bubble).
///
///  <c>IHelpChatStorage</c> is the contract. It knows texts, not their
///  content: what is written is the JSON the component always wrote, so a
///  storage only decides <i>where</i> it goes. A storage may take some kinds
///  and leave the others (<c>Handles</c>): whatever it does not take goes to
///  the files, as before. <c>THelpChatFileStorage</c> is those files, and
///  what every engine, component and server uses when nobody assigned a
///  storage - the names come from a function the owner gives it, so that
///  every file stays where it was.
///
///  The chat history (2.6) adds two kinds: the index of the chats of a
///  conversation (<c>hskChatIndex</c>, keyed by the conversation key) and
///  each chat (<c>hskChat</c>, keyed by <see cref="HelpChatChatKey" />). A
///  storage that takes conversations and not these leaves the assistant
///  without a history - one conversation, as before - rather than splitting
///  it between the storage and the files.
///
///  A storage is called on worker threads (a reply saved when it completes)
///  and on HTTP threads (a question, a switch of model) as well as on the
///  main thread: an implementation must be thread-safe. It may raise: every
///  caller catches, logs and goes on - a conversation that cannot be saved
///  must never cost the reply.
/// </summary>
unit HelpChatAI.Storage;

{$I HelpChatAI.inc}

interface

uses
  System.SysUtils;

type
  /// <summary>What is kept. The text of each is the JSON the component writes:
  /// a conversation as <c>THelpChatStore.ToJSON</c>, the state as an object
  /// with <c>Model</c> and <c>Language</c>, the UI state as an object with
  /// <c>panel</c> and <c>bubbles</c>. The index of the chat history is an
  /// object with <c>current</c> and <c>chats</c>, a chat of the history the
  /// JSON of a conversation. New kinds go at the end.</summary>
  THelpChatStorageKind = (hskConversation, hskState, hskUi, hskChatIndex, hskChat);
  THelpChatStorageKinds = set of THelpChatStorageKind;

  /// <summary>Where a component keeps its state and its UI state: the files of
  /// the application data folder, or the registry of the user (Windows only,
  /// under <c>RegistryKey</c>). The conversation always goes to its file, or
  /// to a storage the application assigns in code.</summary>
  THelpChatStateStorage = (hstFile, hstRegistry);

  /// <summary>Where the component keeps what it remembers. Every method is
  /// called from several threads, and may raise: the callers catch.</summary>
  IHelpChatStorage = interface
    ['{0B2C7E4A-5A39-4D0F-9B57-3E6C1E8F4A21}']
    /// <summary>Whether this storage keeps AKind. One that does not is never
    /// asked about it: the files keep it instead.</summary>
    function Handles(const AKind: THelpChatStorageKind): Boolean;
    /// <summary>The text kept for AKind of AProfile ('' = the default
    /// assistant) under AKey (the conversation key for a conversation, ''
    /// for the state and the UI state). False when nothing is kept.</summary>
    function Read(const AKind: THelpChatStorageKind; const AProfile, AKey: string;
      out AText: string): Boolean;
    /// <summary>Keeps AText, replacing what was there.</summary>
    procedure Write(const AKind: THelpChatStorageKind; const AProfile, AKey, AText: string);
    /// <summary>Forgets what is kept; nothing kept is not an error.</summary>
    procedure Delete(const AKind: THelpChatStorageKind; const AProfile, AKey: string);
  end;

  /// <summary>The file a kind of a profile and a key is written to; empty =
  /// not kept at all.</summary>
  THelpChatStorageFileFunc = reference to function(const AKind: THelpChatStorageKind;
    const AProfile, AKey: string): string;

  /// <summary>One UTF-8 JSON file per text, named by the function given to the
  /// constructor: the storage of the component before there was any other,
  /// byte for byte - the engine names the conversation and the state files
  /// as <c>Settings</c> resolves them, the components their UI state file,
  /// the remote server one file per conversation in its folder.</summary>
  THelpChatFileStorage = class(TInterfacedObject, IHelpChatStorage)
  private
    FFileOf: THelpChatStorageFileFunc;
    FKinds: THelpChatStorageKinds;
  public
    /// <summary>AFileOf names the files; AKinds are the kinds it takes.</summary>
    constructor Create(const AFileOf: THelpChatStorageFileFunc;
      const AKinds: THelpChatStorageKinds = [hskConversation, hskState, hskUi]);
    /// <summary>The file of AKind, AProfile and AKey; empty when not kept.</summary>
    function FileOf(const AKind: THelpChatStorageKind; const AProfile, AKey: string): string;
    function Handles(const AKind: THelpChatStorageKind): Boolean;
    function Read(const AKind: THelpChatStorageKind; const AProfile, AKey: string;
      out AText: string): Boolean;
    /// <summary>Writes the file, creating its folder.</summary>
    procedure Write(const AKind: THelpChatStorageKind; const AProfile, AKey, AText: string);
    procedure Delete(const AKind: THelpChatStorageKind; const AProfile, AKey: string);
  end;

const
  /// <summary>Between the conversation key and the id of a chat in the key
  /// of a <c>hskChat</c>: the id of a chat never holds it, so the key splits
  /// at the last one.</summary>
  HELPCHAT_CHAT_KEY_SEPARATOR = '|';

/// <summary>The key a chat of the history is kept under: the conversation
/// key, the separator, the id of the chat (its file name without the
/// extension).</summary>
function HelpChatChatKey(const AConversationKey, AChatId: string): string;

/// <summary>The way back from <see cref="HelpChatChatKey" />: False for a
/// key without the separator.</summary>
function HelpChatSplitChatKey(const AKey: string; out AConversationKey, AChatId: string): Boolean;

/// <summary>The storage that keeps AKind: APreferred when it is assigned and
/// takes that kind, else AFallback.</summary>
function HelpChatStorageFor(const APreferred, AFallback: IHelpChatStorage;
  const AKind: THelpChatStorageKind): IHelpChatStorage;

/// <summary>The text AStorage keeps, or '' when it keeps nothing or cannot
/// be read: a damaged or unreachable store is a fresh start, never an error
/// at start.</summary>
function HelpChatStorageReadText(const AStorage: IHelpChatStorage;
  const AKind: THelpChatStorageKind; const AProfile, AKey: string): string;

implementation

uses
  System.IOUtils;

function HelpChatChatKey(const AConversationKey, AChatId: string): string;
begin
  Result := AConversationKey + HELPCHAT_CHAT_KEY_SEPARATOR + AChatId;
end;

function HelpChatSplitChatKey(const AKey: string; out AConversationKey, AChatId: string): Boolean;
var
  LAt: Integer;
begin
  LAt := AKey.LastIndexOf(HELPCHAT_CHAT_KEY_SEPARATOR);
  Result := LAt >= 0;
  if Result then
  begin
    AConversationKey := AKey.Substring(0, LAt);
    AChatId := AKey.Substring(LAt + 1);
  end
  else
  begin
    AConversationKey := AKey;
    AChatId := '';
  end;
end;

function HelpChatStorageFor(const APreferred, AFallback: IHelpChatStorage;
  const AKind: THelpChatStorageKind): IHelpChatStorage;
begin
  if Assigned(APreferred) and APreferred.Handles(AKind) then
    Result := APreferred
  else
    Result := AFallback;
end;

function HelpChatStorageReadText(const AStorage: IHelpChatStorage;
  const AKind: THelpChatStorageKind; const AProfile, AKey: string): string;
begin
  Result := '';
  if not Assigned(AStorage) then
    Exit;
  try
    if not AStorage.Read(AKind, AProfile, AKey, Result) then
      Result := '';
  except
    Result := '';
  end;
end;

{ THelpChatFileStorage }

constructor THelpChatFileStorage.Create(const AFileOf: THelpChatStorageFileFunc;
  const AKinds: THelpChatStorageKinds);
begin
  inherited Create;
  FFileOf := AFileOf;
  FKinds := AKinds;
end;

function THelpChatFileStorage.FileOf(const AKind: THelpChatStorageKind;
  const AProfile, AKey: string): string;
begin
  if Assigned(FFileOf) then
    Result := FFileOf(AKind, AProfile, AKey)
  else
    Result := '';
end;

function THelpChatFileStorage.Handles(const AKind: THelpChatStorageKind): Boolean;
begin
  Result := AKind in FKinds;
end;

function THelpChatFileStorage.Read(const AKind: THelpChatStorageKind;
  const AProfile, AKey: string; out AText: string): Boolean;
var
  LFile: string;
begin
  AText := '';
  LFile := FileOf(AKind, AProfile, AKey);
  Result := (LFile <> '') and TFile.Exists(LFile);
  if Result then
    AText := TFile.ReadAllText(LFile, TEncoding.UTF8);
end;

procedure THelpChatFileStorage.Write(const AKind: THelpChatStorageKind;
  const AProfile, AKey, AText: string);
var
  LFile, LDir: string;
begin
  LFile := FileOf(AKind, AProfile, AKey);
  if LFile = '' then
    Exit;
  LDir := TPath.GetDirectoryName(LFile);
  if (LDir <> '') and not TDirectory.Exists(LDir) then
    TDirectory.CreateDirectory(LDir);
  TFile.WriteAllText(LFile, AText, TEncoding.UTF8);
end;

procedure THelpChatFileStorage.Delete(const AKind: THelpChatStorageKind;
  const AProfile, AKey: string);
var
  LFile: string;
begin
  LFile := FileOf(AKind, AProfile, AKey);
  if (LFile <> '') and TFile.Exists(LFile) then
    TFile.Delete(LFile);
end;

end.
