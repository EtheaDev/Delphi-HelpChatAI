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
///  The chat history: the conversations a user had with an assistant, each
///  kept apart under a title, and the index of them that the menu of the
///  panel is filled from.
///
///  A conversation key (the one conversation of a desktop application, a
///  user on a server) has one chat open at a time - the one in the store of
///  the engine - and any number of chats kept. The open one is saved here
///  as it changes; a new chat leaves it in the history, opening another
///  brings that one back into the store. The title is the first question,
///  cut to one short line, until <c>/rename</c> gives another; the id of a
///  chat is that title made into a file name, unique among the chats of its
///  key, so that a file storage names each file after its chat.
///
///  What is kept goes through an <c>IHelpChatStorage</c>: the index as
///  <c>hskChatIndex</c> under the conversation key, each chat as
///  <c>hskChat</c> under <see cref="HelpChatChatKey" />. The history knows
///  nothing about engines: it is given the JSON of a conversation and hands
///  it back. One object serves every profile and key of a storage, under
///  one lock - its methods are called from the main thread, HTTP threads and
///  the workers that complete a reply.
/// </summary>
unit HelpChatAI.ChatHistory;

{$I HelpChatAI.inc}

interface

uses
  System.SysUtils,
  System.SyncObjs,
  HelpChatAI.Storage;

const
  /// <summary>Format version written in the index of the chats.</summary>
  HELPCHAT_CHAT_INDEX_VERSION = 1;
  /// <summary>The longest title made from a question; a longer question is
  /// cut at a word and ends with an ellipsis.</summary>
  HELPCHAT_CHAT_TITLE_MAX = 60;
  /// <summary>The longest id (file name without extension) of a chat.</summary>
  HELPCHAT_CHAT_ID_MAX = 60;
  /// <summary>The name of the index among the files of the chats: no chat
  /// may take it as its id.</summary>
  HELPCHAT_CHATS_INDEX_NAME = 'index';
  /// <summary><c>MaxStoredChats</c> that keeps every chat.</summary>
  HELPCHAT_CHATS_ALL = -1;

type
  /// <summary>A chat of the history as the index describes it.</summary>
  THelpChatChatInfo = record
    /// <summary>Its name among the chats of its key: the title made into a
    /// file name, unique, without extension.</summary>
    Id: string;
    /// <summary>What the menu and the line of the title show.</summary>
    Title: string;
    Created: TDateTime;
    /// <summary>When a message was last added: the order of the menu.</summary>
    Updated: TDateTime;
    /// <summary>Kept whatever <c>MaxStoredChats</c> says, and not counted.</summary>
    Pinned: Boolean;
    /// <summary>The chat open in the panel.</summary>
    Current: Boolean;
    /// <summary>Messages it had when it was last saved.</summary>
    Messages: Integer;
    /// <summary>The id of its last message when it was last saved: with
    /// <c>Messages</c>, what tells whether it changed since.</summary>
    LastMessageId: string;
  end;

  THelpChatChatHistory = class;

  /// <summary>Where the chats of one conversation are kept: the history, and
  /// the profile and the key they are kept under. What an engine is given to
  /// work on the chats of a conversation - its own (<c>ChatsOf</c>), or those
  /// a remote server keeps for a user. <c>History</c> nil = no chat history
  /// for that conversation.</summary>
  THelpChatChats = record
    History: THelpChatChatHistory;
    Profile: string;
    Key: string;
    /// <summary><c>MaxStoredChats</c> of the engine: -1 = all.</summary>
    MaxChats: Integer;
    /// <summary>True when the conversation has a chat history.</summary>
    function Available: Boolean;
  end;

  /// <summary>The chats of the keys of one storage: see the unit.</summary>
  THelpChatChatHistory = class
  strict private
    type
      TIndex = record
        Current: string;
        Chats: TArray<THelpChatChatInfo>;
      end;
    var
      FStorage: IHelpChatStorage;
      FLock: TCriticalSection;
    function ReadIndex(const AProfile, AOwner: string): TIndex;
    procedure WriteIndex(const AProfile, AOwner: string; const AIndex: TIndex);
    function IndexOf(const AIndex: TIndex; const AId: string): Integer;
    /// <summary>AId when no other chat has it (case ignored, as a file system
    /// on Windows would), else "AId (2)", "(3)"...</summary>
    function UniqueId(const AIndex: TIndex; const AId, AExcept: string): string;
    /// <summary>Deletes the oldest chats that are neither pinned nor open
    /// while more than AMaxChats are left.</summary>
    procedure Prune(const AProfile, AOwner: string; var AIndex: TIndex; const AMaxChats: Integer);
    procedure DeleteEntry(var AIndex: TIndex; const APos: Integer);
    /// <summary>A new entry, open, titled ATitle, written with AJson.</summary>
    function AddChat(const AProfile, AOwner: string; var AIndex: TIndex;
      const ATitle, AJson: string; const AMessages: Integer; const ALastId: string): Integer;
  public
    /// <summary>AStorage keeps the index and the chats: it must take
    /// <c>hskChatIndex</c> and <c>hskChat</c>.</summary>
    constructor Create(const AStorage: IHelpChatStorage);
    destructor Destroy; override;

    /// <summary>The chats of AOwner, the most recently updated first, the
    /// open one marked.</summary>
    function List(const AProfile, AOwner: string): TArray<THelpChatChatInfo>;
    /// <summary>The id of the open chat; '' for a new one, not saved yet.</summary>
    function CurrentId(const AProfile, AOwner: string): string;
    /// <summary>The chat AId of AOwner, if the index has it.</summary>
    function Find(const AProfile, AOwner, AId: string; out AInfo: THelpChatChatInfo): Boolean;
    /// <summary>True when AOwner has at least one chat in the index.</summary>
    function HasChats(const AProfile, AOwner: string): Boolean;
    /// <summary>The JSON of the chat AId, '' when nothing is kept.</summary>
    function ReadChat(const AProfile, AOwner, AId: string): string;
    /// <summary>Keeps AJson, the conversation of AOwner as the store writes
    /// it, as the open chat. A new chat enters the index with its first
    /// question as title, and the oldest beyond AMaxChats go; a new chat
    /// without a question yet is not kept at all. Nothing is written when
    /// the chat has not changed since the last save. True when something
    /// was written.</summary>
    function Save(const AProfile, AOwner, AJson: string; const AMaxChats: Integer): Boolean;
    /// <summary>The next message starts a new chat; the open one stays in
    /// the history as it was last saved.</summary>
    procedure StartNew(const AProfile, AOwner: string);
    /// <summary>Makes AId the open chat and returns its JSON. False, and
    /// nothing changed, for a chat that is not kept.</summary>
    function Open(const AProfile, AOwner, AId: string; out AJson: string): Boolean;
    /// <summary>Forgets the chat AId and its file. ACurrent tells whether it
    /// was the open one: the next message then starts a new chat.</summary>
    function Delete(const AProfile, AOwner, AId: string; out ACurrent: Boolean): Boolean;
    /// <summary>Pins or unpins the chat AId.</summary>
    function Pin(const AProfile, AOwner, AId: string; const APinned: Boolean): Boolean;
    /// <summary>Gives the chat AId ('' = the open one) the title ATitle, and
    /// the id made from it: a file storage renames its file. The open chat
    /// not kept yet is kept now, with AJson, so a chat may be named before
    /// its first question. ANewId is the id it ends up with. False for an
    /// empty title or a chat that is not there.</summary>
    function Rename(const AProfile, AOwner, AId, ATitle, AJson: string;
      out ANewId: string): Boolean;

    /// <summary>The title a question gives a chat: its lines joined and its
    /// blanks collapsed, cut at a word to <c>HELPCHAT_CHAT_TITLE_MAX</c>.</summary>
    class function TitleOf(const AQuestion: string): string; static;
    /// <summary>ATitle as a file name without extension: what a file system
    /// refuses replaced by blanks, no dot or blank at the end, a device name
    /// of Windows (CON, NUL, COM1...) prefixed, never empty.</summary>
    class function FileNameOf(const ATitle: string): string; static;
    /// <summary>How many messages the conversation AJson has, the id of the
    /// last one and the first question. False when it is not a conversation.</summary>
    class function ConversationFacts(const AJson: string; out ACount: Integer;
      out ALastId, AFirstQuestion: string): Boolean; static;
  end;

implementation

uses
  System.JSON,
  System.DateUtils,
  System.Generics.Collections,
  System.Generics.Defaults;

const
  INVALID_FILE_CHARS = ['\', '/', ':', '*', '?', '"', '<', '>', '|'];
  DEVICE_NAMES: array[0..21] of string = ('CON', 'PRN', 'AUX', 'NUL',
    'COM1', 'COM2', 'COM3', 'COM4', 'COM5', 'COM6', 'COM7', 'COM8', 'COM9',
    'LPT1', 'LPT2', 'LPT3', 'LPT4', 'LPT5', 'LPT6', 'LPT7', 'LPT8', 'LPT9');

function CollapseBlanks(const AText: string): string;
var
  LChar: Char;
  LBlank: Boolean;
begin
  Result := '';
  LBlank := False;
  for LChar in AText do
    if (LChar = ' ') or (LChar = #9) or (LChar = #13) or (LChar = #10) or (LChar = #160) then
      LBlank := True
    else
    begin
      if LBlank and (Result <> '') then
        Result := Result + ' ';
      LBlank := False;
      Result := Result + LChar;
    end;
end;

function DateText(const ADate: TDateTime): string;
begin
  if ADate = 0 then
    Result := ''
  else
    Result := DateToISO8601(ADate, False);
end;

function TextDate(const AText: string): TDateTime;
begin
  if not TryISO8601ToDate(AText, Result, False) then
    Result := 0;
end;

{ THelpChatChats }

function THelpChatChats.Available: Boolean;
begin
  Result := Assigned(History);
end;

{ THelpChatChatHistory }

constructor THelpChatChatHistory.Create(const AStorage: IHelpChatStorage);
begin
  inherited Create;
  FStorage := AStorage;
  FLock := TCriticalSection.Create;
end;

destructor THelpChatChatHistory.Destroy;
begin
  FLock.Free;
  inherited;
end;

class function THelpChatChatHistory.TitleOf(const AQuestion: string): string;
var
  LCut: Integer;
begin
  // The lines of the question joined: a title is one line.
  Result := CollapseBlanks(AQuestion);
  if Result.Length <= HELPCHAT_CHAT_TITLE_MAX then
    Exit;
  // At the last blank that leaves at least half of it, else where it falls.
  LCut := Result.Substring(0, HELPCHAT_CHAT_TITLE_MAX).LastIndexOf(' ');
  if LCut < HELPCHAT_CHAT_TITLE_MAX div 2 then
    LCut := HELPCHAT_CHAT_TITLE_MAX;
  Result := TrimRight(Result.Substring(0, LCut)) + #$2026;
end;

class function THelpChatChatHistory.FileNameOf(const ATitle: string): string;
var
  LChar: Char;
  LName, LBase: string;
  LDevice: string;
  LDot: Integer;
begin
  LName := '';
  for LChar in ATitle do
    if (LChar < ' ') or CharInSet(LChar, INVALID_FILE_CHARS) or (LChar = #$2026) then
      LName := LName + ' '
    else
      LName := LName + LChar;
  LName := CollapseBlanks(LName);
  if LName.Length > HELPCHAT_CHAT_ID_MAX then
    LName := LName.Substring(0, HELPCHAT_CHAT_ID_MAX);
  // Windows drops a dot or a blank at the end of a name: two titles would
  // meet in one file.
  LName := LName.TrimRight([' ', '.']).TrimLeft([' ']);
  if LName = '' then
    LName := 'Chat';
  LBase := LName;
  LDot := LBase.IndexOf('.');
  if LDot >= 0 then
    LBase := LBase.Substring(0, LDot);
  for LDevice in DEVICE_NAMES do
    if SameText(LBase.Trim, LDevice) then
    begin
      LName := '_' + LName;
      Break;
    end;
  Result := LName;
end;

class function THelpChatChatHistory.ConversationFacts(const AJson: string;
  out ACount: Integer; out ALastId, AFirstQuestion: string): Boolean;
var
  LValue: TJSONValue;
  LMessages: TJSONArray;
  LItem: TJSONValue;
  LObject: TJSONObject;
begin
  ACount := 0;
  ALastId := '';
  AFirstQuestion := '';
  Result := False;
  if Trim(AJson) = '' then
    Exit;
  try
    LValue := TJSONObject.ParseJSONValue(AJson);
  except
    LValue := nil;
  end;
  try
    if not (LValue is TJSONObject) then
      Exit;
    if not (TJSONObject(LValue).GetValue('messages') is TJSONArray) then
      Exit;
    LMessages := TJSONArray(TJSONObject(LValue).GetValue('messages'));
    for LItem in LMessages do
    begin
      if not (LItem is TJSONObject) then
        Continue;
      LObject := TJSONObject(LItem);
      Inc(ACount);
      ALastId := LObject.GetValue<string>('id', '');
      if (AFirstQuestion = '') and SameText(LObject.GetValue<string>('role', ''), 'user') then
        AFirstQuestion := LObject.GetValue<string>('content', '');
    end;
    Result := True;
  finally
    LValue.Free;
  end;
end;

function THelpChatChatHistory.ReadIndex(const AProfile, AOwner: string): TIndex;
var
  LText: string;
  LValue: TJSONValue;
  LChats: TJSONArray;
  LItem: TJSONValue;
  LObject: TJSONObject;
  LInfo: THelpChatChatInfo;
begin
  Result := Default(TIndex);
  LText := HelpChatStorageReadText(FStorage, hskChatIndex, AProfile, AOwner);
  if LText = '' then
    Exit;
  try
    LValue := TJSONObject.ParseJSONValue(LText);
  except
    LValue := nil;
  end;
  try
    // A damaged index is an empty history, never an error: the files of the
    // chats are still there for whoever looks for them.
    if not (LValue is TJSONObject) then
      Exit;
    Result.Current := TJSONObject(LValue).GetValue<string>('current', '');
    if TJSONObject(LValue).GetValue('chats') is TJSONArray then
    begin
      LChats := TJSONArray(TJSONObject(LValue).GetValue('chats'));
      for LItem in LChats do
      begin
        if not (LItem is TJSONObject) then
          Continue;
        LObject := TJSONObject(LItem);
        LInfo := Default(THelpChatChatInfo);
        LInfo.Id := LObject.GetValue<string>('id', '');
        if LInfo.Id = '' then
          Continue;
        LInfo.Title := LObject.GetValue<string>('title', LInfo.Id);
        LInfo.Created := TextDate(LObject.GetValue<string>('created', ''));
        LInfo.Updated := TextDate(LObject.GetValue<string>('updated', ''));
        LInfo.Pinned := LObject.GetValue<Boolean>('pinned', False);
        LInfo.Messages := LObject.GetValue<Integer>('messages', 0);
        LInfo.LastMessageId := LObject.GetValue<string>('last', '');
        Result.Chats := Result.Chats + [LInfo];
      end;
    end;
    if (Result.Current <> '') and (IndexOf(Result, Result.Current) < 0) then
      Result.Current := '';
  finally
    LValue.Free;
  end;
end;

procedure THelpChatChatHistory.WriteIndex(const AProfile, AOwner: string; const AIndex: TIndex);
var
  LRoot, LObject: TJSONObject;
  LChats: TJSONArray;
  LInfo: THelpChatChatInfo;
begin
  LRoot := TJSONObject.Create;
  try
    LRoot.AddPair('version', TJSONNumber.Create(HELPCHAT_CHAT_INDEX_VERSION));
    LRoot.AddPair('current', AIndex.Current);
    LChats := TJSONArray.Create;
    LRoot.AddPair('chats', LChats);
    for LInfo in AIndex.Chats do
    begin
      LObject := TJSONObject.Create;
      LObject.AddPair('id', LInfo.Id);
      LObject.AddPair('title', LInfo.Title);
      LObject.AddPair('created', DateText(LInfo.Created));
      LObject.AddPair('updated', DateText(LInfo.Updated));
      if LInfo.Pinned then
        LObject.AddPair('pinned', TJSONBool.Create(True));
      LObject.AddPair('messages', TJSONNumber.Create(LInfo.Messages));
      LObject.AddPair('last', LInfo.LastMessageId);
      LChats.AddElement(LObject);
    end;
    FStorage.Write(hskChatIndex, AProfile, AOwner, LRoot.ToJSON);
  finally
    LRoot.Free;
  end;
end;

function THelpChatChatHistory.IndexOf(const AIndex: TIndex; const AId: string): Integer;
var
  I: Integer;
begin
  for I := 0 to High(AIndex.Chats) do
    if SameText(AIndex.Chats[I].Id, AId) then
      Exit(I);
  Result := -1;
end;

function THelpChatChatHistory.UniqueId(const AIndex: TIndex; const AId, AExcept: string): string;

  function Taken(const AName: string): Boolean;
  var
    LPos: Integer;
  begin
    if SameText(AName, HELPCHAT_CHATS_INDEX_NAME) then
      Exit(True);
    LPos := IndexOf(AIndex, AName);
    Result := (LPos >= 0) and not SameText(AIndex.Chats[LPos].Id, AExcept);
  end;

var
  N: Integer;
begin
  Result := AId;
  N := 1;
  while Taken(Result) do
  begin
    Inc(N);
    Result := Format('%s (%d)', [AId, N]);
  end;
end;

procedure THelpChatChatHistory.DeleteEntry(var AIndex: TIndex; const APos: Integer);
var
  I: Integer;
begin
  for I := APos to High(AIndex.Chats) - 1 do
    AIndex.Chats[I] := AIndex.Chats[I + 1];
  SetLength(AIndex.Chats, Length(AIndex.Chats) - 1);
end;

procedure THelpChatChatHistory.Prune(const AProfile, AOwner: string; var AIndex: TIndex;
  const AMaxChats: Integer);
var
  LCount, LOldest, I: Integer;
begin
  if AMaxChats < 0 then
    Exit;
  repeat
    LCount := 0;
    LOldest := -1;
    for I := 0 to High(AIndex.Chats) do
      if not AIndex.Chats[I].Pinned then
      begin
        Inc(LCount);
        if not SameText(AIndex.Chats[I].Id, AIndex.Current) and
           ((LOldest < 0) or (AIndex.Chats[I].Updated < AIndex.Chats[LOldest].Updated)) then
          LOldest := I;
      end;
    if (LCount <= AMaxChats) or (LOldest < 0) then
      Break;
    FStorage.Delete(hskChat, AProfile, HelpChatChatKey(AOwner, AIndex.Chats[LOldest].Id));
    DeleteEntry(AIndex, LOldest);
  until False;
end;

function THelpChatChatHistory.AddChat(const AProfile, AOwner: string; var AIndex: TIndex;
  const ATitle, AJson: string; const AMessages: Integer; const ALastId: string): Integer;
var
  LInfo: THelpChatChatInfo;
begin
  LInfo := Default(THelpChatChatInfo);
  LInfo.Title := ATitle;
  LInfo.Id := UniqueId(AIndex, FileNameOf(ATitle), '');
  LInfo.Created := Now;
  LInfo.Updated := LInfo.Created;
  LInfo.Messages := AMessages;
  LInfo.LastMessageId := ALastId;
  FStorage.Write(hskChat, AProfile, HelpChatChatKey(AOwner, LInfo.Id), AJson);
  AIndex.Chats := AIndex.Chats + [LInfo];
  AIndex.Current := LInfo.Id;
  Result := High(AIndex.Chats);
end;

function THelpChatChatHistory.List(const AProfile, AOwner: string): TArray<THelpChatChatInfo>;
var
  LIndex: TIndex;
  I: Integer;
begin
  FLock.Enter;
  try
    LIndex := ReadIndex(AProfile, AOwner);
  finally
    FLock.Leave;
  end;
  Result := LIndex.Chats;
  for I := 0 to High(Result) do
    Result[I].Current := SameText(Result[I].Id, LIndex.Current);
  TArray.Sort<THelpChatChatInfo>(Result, TComparer<THelpChatChatInfo>.Construct(
    function(const ALeft, ARight: THelpChatChatInfo): Integer
    begin
      if ALeft.Updated > ARight.Updated then
        Result := -1
      else if ALeft.Updated < ARight.Updated then
        Result := 1
      else
        Result := CompareText(ALeft.Title, ARight.Title);
    end));
end;

function THelpChatChatHistory.CurrentId(const AProfile, AOwner: string): string;
begin
  FLock.Enter;
  try
    Result := ReadIndex(AProfile, AOwner).Current;
  finally
    FLock.Leave;
  end;
end;

function THelpChatChatHistory.Find(const AProfile, AOwner, AId: string;
  out AInfo: THelpChatChatInfo): Boolean;
var
  LIndex: TIndex;
  LPos: Integer;
begin
  AInfo := Default(THelpChatChatInfo);
  FLock.Enter;
  try
    LIndex := ReadIndex(AProfile, AOwner);
  finally
    FLock.Leave;
  end;
  LPos := IndexOf(LIndex, AId);
  Result := LPos >= 0;
  if Result then
  begin
    AInfo := LIndex.Chats[LPos];
    AInfo.Current := SameText(AInfo.Id, LIndex.Current);
  end;
end;

function THelpChatChatHistory.HasChats(const AProfile, AOwner: string): Boolean;
begin
  FLock.Enter;
  try
    Result := Length(ReadIndex(AProfile, AOwner).Chats) > 0;
  finally
    FLock.Leave;
  end;
end;

function THelpChatChatHistory.ReadChat(const AProfile, AOwner, AId: string): string;
begin
  if AId = '' then
    Exit('');
  Result := HelpChatStorageReadText(FStorage, hskChat, AProfile, HelpChatChatKey(AOwner, AId));
end;

function THelpChatChatHistory.Save(const AProfile, AOwner, AJson: string;
  const AMaxChats: Integer): Boolean;
var
  LIndex: TIndex;
  LCount, LPos: Integer;
  LLastId, LQuestion: string;
begin
  Result := False;
  if not ConversationFacts(AJson, LCount, LLastId, LQuestion) then
    Exit;
  FLock.Enter;
  try
    LIndex := ReadIndex(AProfile, AOwner);
    LPos := IndexOf(LIndex, LIndex.Current);
    if LPos < 0 then
    begin
      // A new chat is kept from its first question, titled after it.
      if Trim(LQuestion) = '' then
        Exit;
      AddChat(AProfile, AOwner, LIndex, TitleOf(LQuestion), AJson, LCount, LLastId);
      Prune(AProfile, AOwner, LIndex, AMaxChats);
    end
    else
    begin
      if (LIndex.Chats[LPos].Messages = LCount) and
         (LIndex.Chats[LPos].LastMessageId = LLastId) then
        Exit; // the same conversation read back: nothing new to keep
      // An empty store never replaces a chat that had messages: the moment
      // between emptying the store and filling it with another chat.
      if (LCount = 0) and (LIndex.Chats[LPos].Messages > 0) then
        Exit;
      FStorage.Write(hskChat, AProfile, HelpChatChatKey(AOwner, LIndex.Chats[LPos].Id), AJson);
      LIndex.Chats[LPos].Messages := LCount;
      LIndex.Chats[LPos].LastMessageId := LLastId;
      LIndex.Chats[LPos].Updated := Now;
    end;
    WriteIndex(AProfile, AOwner, LIndex);
    Result := True;
  finally
    FLock.Leave;
  end;
end;

procedure THelpChatChatHistory.StartNew(const AProfile, AOwner: string);
var
  LIndex: TIndex;
begin
  FLock.Enter;
  try
    LIndex := ReadIndex(AProfile, AOwner);
    if LIndex.Current = '' then
      Exit;
    LIndex.Current := '';
    WriteIndex(AProfile, AOwner, LIndex);
  finally
    FLock.Leave;
  end;
end;

function THelpChatChatHistory.Open(const AProfile, AOwner, AId: string;
  out AJson: string): Boolean;
var
  LIndex: TIndex;
  LPos: Integer;
begin
  AJson := '';
  FLock.Enter;
  try
    LIndex := ReadIndex(AProfile, AOwner);
    LPos := IndexOf(LIndex, AId);
    if LPos < 0 then
      Exit(False);
    AJson := ReadChat(AProfile, AOwner, LIndex.Chats[LPos].Id);
    if AJson = '' then
      Exit(False);
    LIndex.Current := LIndex.Chats[LPos].Id;
    WriteIndex(AProfile, AOwner, LIndex);
    Result := True;
  finally
    FLock.Leave;
  end;
end;

function THelpChatChatHistory.Delete(const AProfile, AOwner, AId: string;
  out ACurrent: Boolean): Boolean;
var
  LIndex: TIndex;
  LPos: Integer;
begin
  ACurrent := False;
  FLock.Enter;
  try
    LIndex := ReadIndex(AProfile, AOwner);
    LPos := IndexOf(LIndex, AId);
    if LPos < 0 then
      Exit(False);
    ACurrent := SameText(LIndex.Chats[LPos].Id, LIndex.Current);
    FStorage.Delete(hskChat, AProfile, HelpChatChatKey(AOwner, LIndex.Chats[LPos].Id));
    DeleteEntry(LIndex, LPos);
    if ACurrent then
      LIndex.Current := '';
    WriteIndex(AProfile, AOwner, LIndex);
    Result := True;
  finally
    FLock.Leave;
  end;
end;

function THelpChatChatHistory.Pin(const AProfile, AOwner, AId: string;
  const APinned: Boolean): Boolean;
var
  LIndex: TIndex;
  LPos: Integer;
begin
  FLock.Enter;
  try
    LIndex := ReadIndex(AProfile, AOwner);
    LPos := IndexOf(LIndex, AId);
    if LPos < 0 then
      Exit(False);
    if LIndex.Chats[LPos].Pinned <> APinned then
    begin
      LIndex.Chats[LPos].Pinned := APinned;
      WriteIndex(AProfile, AOwner, LIndex);
    end;
    Result := True;
  finally
    FLock.Leave;
  end;
end;

function THelpChatChatHistory.Rename(const AProfile, AOwner, AId, ATitle, AJson: string;
  out ANewId: string): Boolean;
var
  LIndex: TIndex;
  LPos, LCount: Integer;
  LTitle, LOldId, LText, LLastId, LQuestion: string;
begin
  ANewId := '';
  LTitle := CollapseBlanks(ATitle);
  if LTitle = '' then
    Exit(False);
  FLock.Enter;
  try
    LIndex := ReadIndex(AProfile, AOwner);
    if AId = '' then
      LPos := IndexOf(LIndex, LIndex.Current)
    else
      LPos := IndexOf(LIndex, AId);
    if LPos < 0 then
    begin
      if AId <> '' then
        Exit(False);
      // The open chat, not kept yet: kept now, under the name it was given.
      if not ConversationFacts(AJson, LCount, LLastId, LQuestion) then
      begin
        LCount := 0;
        LLastId := '';
      end;
      LText := AJson;
      if LText = '' then
        LText := '{"version":1,"messages":[]}';
      LPos := AddChat(AProfile, AOwner, LIndex, LTitle, LText, LCount, LLastId);
      ANewId := LIndex.Chats[LPos].Id;
      WriteIndex(AProfile, AOwner, LIndex);
      Exit(True);
    end;
    LOldId := LIndex.Chats[LPos].Id;
    ANewId := UniqueId(LIndex, FileNameOf(LTitle), LOldId);
    if ANewId <> LOldId then
    begin
      LText := ReadChat(AProfile, AOwner, LOldId);
      if SameText(ANewId, LOldId) then
      begin
        // Only the case changes: on a file system that ignores it the two
        // names are one file, which a write followed by a delete would lose.
        FStorage.Delete(hskChat, AProfile, HelpChatChatKey(AOwner, LOldId));
        FStorage.Write(hskChat, AProfile, HelpChatChatKey(AOwner, ANewId), LText);
      end
      else
      begin
        // Written under the new name before the old one goes: a failure
        // leaves two copies, never none.
        FStorage.Write(hskChat, AProfile, HelpChatChatKey(AOwner, ANewId), LText);
        FStorage.Delete(hskChat, AProfile, HelpChatChatKey(AOwner, LOldId));
      end;
      if SameText(LIndex.Current, LOldId) then
        LIndex.Current := ANewId;
      LIndex.Chats[LPos].Id := ANewId;
    end;
    LIndex.Chats[LPos].Title := LTitle;
    WriteIndex(AProfile, AOwner, LIndex);
    Result := True;
  finally
    FLock.Leave;
  end;
end;

end.
