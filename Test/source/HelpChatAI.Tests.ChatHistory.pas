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
unit HelpChatAI.Tests.ChatHistory;

{ The chat history: a folder next to the conversation file, one file per chat
  named after its title, and index.json. The engine keeps the open chat
  there, a new chat leaves the one before in the history, the oldest are
  pruned beyond MaxStoredChats unless pinned, /rename renames the file, and
  the conversation file of before becomes the first chat. }

interface

uses
  DUnitX.TestFramework,
  HelpChatAI.Types,
  HelpChatAI.Messages,
  HelpChatAI.Settings,
  HelpChatAI.Engine;

type
  [TestFixture]
  TChatHistoryTests = class
  strict private
    FFolder: string;
    FSettings: THelpChatSettings;
    FEngine: THelpChatEngine;
    procedure Ask(const AEngine: THelpChatEngine; const AText: string);
    function ChatFolder: string;
    function ChatFile(const AId: string): string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;

    [Test] procedure TitleOf_CutsAtAWord;
    [Test] procedure FileNameOf_IsAValidFileName;
    [Test] procedure Settings_RoundTrip;
    [Test] procedure Engine_FirstQuestion_NamesTheChat;
    [Test] procedure Engine_NewChat_KeepsTheOneBefore;
    [Test] procedure Engine_OpenChat_BringsItBack;
    [Test] procedure Engine_Restart_ReopensTheOpenChat;
    [Test] procedure Engine_SameTitle_GetsAnotherFile;
    [Test] procedure Engine_Prune_SparesThePinned;
    [Test] procedure Engine_Delete_TheOpenChat_EmptiesTheConversation;
    [Test] procedure Engine_Rename_RenamesTheFile;
    [Test] procedure Engine_Rename_OnlyTheCase;
    [Test] procedure Engine_TheConversationOfBefore_IsTheFirstChat;
    [Test] procedure Engine_NoHistory_WhenZero;
    [Test] procedure Command_Rename;
  end;

implementation

uses
  System.SysUtils,
  System.IOUtils,
  System.Classes,
  HelpChatAI.Store,
  HelpChatAI.Commands,
  HelpChatAI.ChatHistory,
  HelpChatAI.Tests.Helpers;

{ TChatHistoryTests }

procedure TChatHistoryTests.Setup;
begin
  FFolder := TPath.Combine(TPath.GetTempPath, 'helpchat-chats-' +
    TGUID.NewGuid.ToString.Trim(['{', '}']));
  TDirectory.CreateDirectory(FFolder);
  FSettings := THelpChatSettings.Create;
  FSettings.Language := hclEnglish;
  FSettings.PersistConversation := True;
  FSettings.ConversationFile := TPath.Combine(FFolder, 'helpchatai-conversation.json');
  FSettings.DocIndexFile := 'Z:\no\index.json';
  FSettings.Provider := TEST_PROVIDER_ECHO;
  FEngine := THelpChatEngine.Create(FSettings);
end;

procedure TChatHistoryTests.TearDown;
begin
  FreeAndNil(FEngine);
  FreeAndNil(FSettings);
  if TDirectory.Exists(FFolder) then
    TDirectory.Delete(FFolder, True);
end;

procedure TChatHistoryTests.Ask(const AEngine: THelpChatEngine; const AText: string);
var
  LResult: THelpChatSendResult;
  LId: string;
begin
  LResult := AEngine.Send(AText);
  Assert.IsTrue(LResult.Sent, 'sent: ' + AText);
  LId := LResult.AssistantMessage.Id;
  Assert.IsTrue(WaitFor(
    function: Boolean
    var
      LMessage: THelpChatMessage;
    begin
      Result := AEngine.TryGetMessage(LId, LMessage) and not LMessage.Pending;
    end), 'answered: ' + AText);
  // Different times of change, so that the order of the history is sure.
  Sleep(20);
end;

function TChatHistoryTests.ChatFolder: string;
begin
  Result := FSettings.ResolveChatFolder;
end;

function TChatHistoryTests.ChatFile(const AId: string): string;
begin
  Result := TPath.Combine(ChatFolder, AId + '.json');
end;

procedure TChatHistoryTests.TitleOf_CutsAtAWord;
var
  LTitle: string;
begin
  Assert.AreEqual('How do I create a lead?', THelpChatChatHistory.TitleOf(
    '  How do I create'#13#10'a lead?  '));
  LTitle := THelpChatChatHistory.TitleOf(
    'How do I create a new lead for a company that is not yet in the list of accounts?');
  Assert.IsTrue(Length(LTitle) <= HELPCHAT_CHAT_TITLE_MAX + 1, LTitle);
  Assert.IsTrue(LTitle.EndsWith('…'), LTitle);
  Assert.IsTrue(LTitle.StartsWith('How do I create a new lead for a company that'), LTitle);
  Assert.IsFalse(LTitle.Contains('accoun'), 'cut at a word: ' + LTitle);
end;

procedure TChatHistoryTests.FileNameOf_IsAValidFileName;
var
  LName: string;
  C: Char;
begin
  LName := THelpChatChatHistory.FileNameOf('Where is "it"? <a/b:c|d*e>\f…');
  for C in TPath.GetInvalidFileNameChars do
    Assert.IsFalse(LName.Contains(C), 'invalid character in ' + LName);
  Assert.IsFalse(LName.Contains('…'));
  Assert.AreEqual('Chat', THelpChatChatHistory.FileNameOf('  ...  '));
  Assert.AreEqual('_CON', THelpChatChatHistory.FileNameOf('CON'));
  Assert.AreEqual('Orders', THelpChatChatHistory.FileNameOf('Orders. '));
end;

procedure TChatHistoryTests.Settings_RoundTrip;
var
  LCopy: THelpChatSettings;
begin
  FSettings.MaxStoredChats := -1;
  FSettings.ShowChatTitle := cpShowBottom;
  LCopy := THelpChatSettings.Create;
  try
    LCopy.LoadFromJSON(FSettings.SaveToJSON);
    Assert.AreEqual(-1, LCopy.MaxStoredChats);
    Assert.AreEqual(Ord(cpShowBottom), Ord(LCopy.ShowChatTitle));
  finally
    LCopy.Free;
  end;
  Assert.AreEqual(TPath.Combine(FFolder, HELPCHAT_DEF_CHATS_FOLDER), ChatFolder);
  FSettings.Profile := 'Sales';
  Assert.AreEqual(TPath.Combine(FFolder, HELPCHAT_DEF_CHATS_FOLDER + '-Sales'), ChatFolder);
end;

procedure TChatHistoryTests.Engine_FirstQuestion_NamesTheChat;
var
  LChats: TArray<THelpChatChatInfo>;
begin
  FEngine.Start;
  Assert.IsTrue(FEngine.ChatsAvailable);
  Assert.AreEqual(0, Integer(Length(FEngine.ChatList)), 'nothing before the first question');
  Assert.AreEqual('', FEngine.ChatTitle);
  Ask(FEngine, 'How do I create a lead?');
  LChats := FEngine.ChatList;
  Assert.AreEqual(1, Integer(Length(LChats)));
  Assert.AreEqual('How do I create a lead?', LChats[0].Title);
  Assert.IsTrue(LChats[0].Current);
  Assert.AreEqual('How do I create a lead?', FEngine.ChatTitle);
  Assert.IsTrue(TFile.Exists(ChatFile(LChats[0].Id)), 'the file of the chat');
  Assert.IsTrue(TFile.Exists(TPath.Combine(ChatFolder, 'index.json')), 'the index');
  Assert.IsFalse(TFile.Exists(FSettings.ConversationFile), 'no conversation file any more');
end;

procedure TChatHistoryTests.Engine_NewChat_KeepsTheOneBefore;
var
  LChats: TArray<THelpChatChatInfo>;
begin
  FEngine.Start;
  Ask(FEngine, 'first chat');
  Ask(FEngine, 'still the first');
  FEngine.NewChat;
  Assert.AreEqual(0, Integer(Length(FEngine.Messages)), 'an empty conversation');
  Assert.AreEqual('', FEngine.ChatTitle);
  LChats := FEngine.ChatList;
  Assert.AreEqual(1, Integer(Length(LChats)), 'the chat before stays');
  Assert.IsFalse(LChats[0].Current);
  Ask(FEngine, 'second chat');
  LChats := FEngine.ChatList;
  Assert.AreEqual(2, Integer(Length(LChats)));
  Assert.AreEqual('second chat', LChats[0].Title, 'the most recent first');
  Assert.IsTrue(LChats[0].Current);
  Assert.AreEqual('first chat', LChats[1].Title);
  Assert.AreEqual(4, LChats[1].Messages, 'two questions and their answers');
end;

procedure TChatHistoryTests.Engine_OpenChat_BringsItBack;
var
  LMessages: TArray<THelpChatMessage>;
begin
  FEngine.Start;
  Ask(FEngine, 'first chat');
  FEngine.NewChat;
  Ask(FEngine, 'second chat');
  Assert.IsFalse(FEngine.OpenChat('nobody'), 'a chat that is not there');
  Assert.IsTrue(FEngine.OpenChat('first chat'));
  LMessages := FEngine.Messages;
  Assert.AreEqual(2, Integer(Length(LMessages)));
  Assert.AreEqual('first chat', LMessages[0].Content);
  Assert.AreEqual('first chat', FEngine.ChatTitle);
  // The other one was kept, whole.
  Assert.IsTrue(FEngine.OpenChat('second chat'));
  Assert.AreEqual('second chat', FEngine.Messages[0].Content);
  Assert.AreEqual(2, Integer(Length(FEngine.ChatList)));
end;

procedure TChatHistoryTests.Engine_Restart_ReopensTheOpenChat;
var
  LEngine: THelpChatEngine;
begin
  FEngine.Start;
  Ask(FEngine, 'first chat');
  FEngine.NewChat;
  Ask(FEngine, 'second chat');
  FEngine.OpenChat('first chat');
  Ask(FEngine, 'back to the first');
  FEngine.Stop;
  LEngine := THelpChatEngine.Create(FSettings);
  try
    LEngine.Start;
    Assert.AreEqual(4, Integer(Length(LEngine.Messages)), 'the chat that was open');
    Assert.AreEqual('first chat', LEngine.Messages[0].Content);
    Assert.AreEqual('back to the first', LEngine.Messages[2].Content);
    Assert.AreEqual(2, Integer(Length(LEngine.ChatList)));
    Assert.AreEqual('first chat', LEngine.ChatList[0].Title, 'changed last');
  finally
    LEngine.Free;
  end;
end;

procedure TChatHistoryTests.Engine_SameTitle_GetsAnotherFile;
var
  LChats: TArray<THelpChatChatInfo>;
begin
  FEngine.Start;
  Ask(FEngine, 'Same question');
  FEngine.NewChat;
  Ask(FEngine, 'same QUESTION');
  LChats := FEngine.ChatList;
  Assert.AreEqual(2, Integer(Length(LChats)));
  Assert.AreEqual('same QUESTION (2)', LChats[0].Id);
  Assert.IsTrue(TFile.Exists(ChatFile('Same question')));
  Assert.IsTrue(TFile.Exists(ChatFile('same QUESTION (2)')));
end;

procedure TChatHistoryTests.Engine_Prune_SparesThePinned;
var
  LChats: TArray<THelpChatChatInfo>;
  LInfo: THelpChatChatInfo;
  LTitles: string;
begin
  FSettings.MaxStoredChats := 2;
  FEngine.Start;
  Ask(FEngine, 'chat one');
  Assert.IsTrue(FEngine.PinChat('chat one', True));
  FEngine.NewChat;
  Ask(FEngine, 'chat two');
  FEngine.NewChat;
  Ask(FEngine, 'chat three');
  FEngine.NewChat;
  Ask(FEngine, 'chat four');
  LChats := FEngine.ChatList;
  LTitles := '';
  for LInfo in LChats do
    LTitles := LTitles + LInfo.Title + ';';
  // Two that are not pinned, the pinned one not counted.
  Assert.AreEqual(3, Integer(Length(LChats)), LTitles);
  Assert.IsTrue(LTitles.Contains('chat one;'), 'pinned: ' + LTitles);
  Assert.IsFalse(LTitles.Contains('chat two;'), 'the oldest: ' + LTitles);
  Assert.IsFalse(TFile.Exists(ChatFile('chat two')), 'and its file');
  Assert.IsTrue(LTitles.Contains('chat three;') and LTitles.Contains('chat four;'), LTitles);
  // Unpinned, it counts again: the oldest goes at the next new chat.
  Assert.IsTrue(FEngine.PinChat('chat one', False));
  FEngine.NewChat;
  Ask(FEngine, 'chat five');
  LTitles := '';
  for LInfo in FEngine.ChatList do
    LTitles := LTitles + LInfo.Title + ';';
  Assert.AreEqual('chat five;chat four;', LTitles);
end;

procedure TChatHistoryTests.Engine_Delete_TheOpenChat_EmptiesTheConversation;
begin
  FEngine.Start;
  Ask(FEngine, 'first chat');
  FEngine.NewChat;
  Ask(FEngine, 'second chat');
  Assert.IsTrue(FEngine.DeleteChat('first chat'));
  Assert.IsFalse(TFile.Exists(ChatFile('first chat')));
  Assert.AreEqual(2, Integer(Length(FEngine.Messages)), 'another chat: the open one stays');
  Assert.IsTrue(FEngine.DeleteChat('second chat'));
  Assert.AreEqual(0, Integer(Length(FEngine.Messages)), 'the open one: empty');
  Assert.AreEqual(0, Integer(Length(FEngine.ChatList)));
  Assert.IsFalse(FEngine.DeleteChat('second chat'), 'gone');
  // The next question is a new chat, not the deleted one written again.
  Ask(FEngine, 'third chat');
  Assert.AreEqual(1, Integer(Length(FEngine.ChatList)));
  Assert.AreEqual('third chat', FEngine.ChatList[0].Title);
end;

procedure TChatHistoryTests.Engine_Rename_RenamesTheFile;
var
  LChats: TArray<THelpChatChatInfo>;
begin
  FEngine.Start;
  // A new chat named before its first question: kept now, under that name.
  Assert.IsTrue(FEngine.RenameChat('Named first'));
  Assert.AreEqual('Named first', FEngine.ChatTitle);
  Ask(FEngine, 'first chat');
  Assert.AreEqual('Named first', FEngine.ChatTitle, 'the question does not rename it');
  Assert.AreEqual(2, FEngine.ChatList[0].Messages);
  Assert.IsTrue(FEngine.DeleteChat('Named first'));
  Ask(FEngine, 'first chat');
  FEngine.NewChat;
  Ask(FEngine, 'second chat');
  Assert.IsTrue(FEngine.RenameChat('Leads: how to'));
  Assert.AreEqual('Leads: how to', FEngine.ChatTitle);
  LChats := FEngine.ChatList;
  Assert.AreEqual('Leads: how to', LChats[0].Title);
  Assert.IsTrue(LChats[0].Current);
  Assert.IsFalse(TFile.Exists(ChatFile('second chat')), 'the old file is gone');
  Assert.IsTrue(TFile.Exists(ChatFile(LChats[0].Id)), 'the new one: ' + LChats[0].Id);
  Assert.IsFalse(LChats[0].Id.Contains(':'));
  // The name of another chat: the file gets a number, the title stays.
  Assert.IsTrue(FEngine.RenameChat('first chat'));
  Assert.AreEqual('first chat', FEngine.ChatTitle);
  Assert.AreEqual('first chat (2)', FEngine.ChatList[0].Id);
  // And the conversation goes on in the renamed chat.
  Ask(FEngine, 'more');
  Assert.AreEqual(2, Integer(Length(FEngine.ChatList)));
  Assert.AreEqual(4, FEngine.ChatList[0].Messages);
end;

procedure TChatHistoryTests.Engine_Rename_OnlyTheCase;
var
  LFiles: TArray<string>;
begin
  FEngine.Start;
  Ask(FEngine, 'orders');
  Assert.IsTrue(FEngine.RenameChat('ORDERS'));
  Assert.AreEqual('ORDERS', FEngine.ChatList[0].Id);
  LFiles := TDirectory.GetFiles(ChatFolder, 'orders.json');
  Assert.AreEqual(1, Integer(Length(LFiles)), 'the file is still there');
  Assert.AreEqual('ORDERS.json', TPath.GetFileName(LFiles[0]));
end;

procedure TChatHistoryTests.Engine_TheConversationOfBefore_IsTheFirstChat;
var
  LEngine: THelpChatEngine;
begin
  // The conversation file a version without history wrote.
  FSettings.MaxStoredChats := 0;
  FEngine.Start;
  Ask(FEngine, 'from before');
  FEngine.Stop;
  Assert.IsTrue(TFile.Exists(FSettings.ConversationFile));
  FSettings.MaxStoredChats := HELPCHAT_DEF_MAX_STORED_CHATS;
  LEngine := THelpChatEngine.Create(FSettings);
  try
    LEngine.Start;
    Assert.AreEqual(2, Integer(Length(LEngine.Messages)), 'the same conversation');
    Assert.AreEqual(1, Integer(Length(LEngine.ChatList)));
    Assert.AreEqual('from before', LEngine.ChatTitle);
    Assert.IsFalse(TFile.Exists(FSettings.ConversationFile), 'read once');
    Assert.IsTrue(TFile.Exists(ChatFile('from before')));
  finally
    LEngine.Free;
  end;
end;

procedure TChatHistoryTests.Engine_NoHistory_WhenZero;
begin
  FSettings.MaxStoredChats := 0;
  FEngine.Start;
  Assert.IsFalse(FEngine.ChatsAvailable);
  Ask(FEngine, 'no history');
  FEngine.NewChat;
  Assert.AreEqual(0, Integer(Length(FEngine.Messages)), 'clears, as before');
  Assert.AreEqual(0, Integer(Length(FEngine.ChatList)));
  Assert.IsFalse(TDirectory.Exists(ChatFolder));
  Assert.IsFalse(FEngine.RenameChat('x'));
end;

procedure TChatHistoryTests.Command_Rename;
var
  LRequest: THelpChatCommandRequest;
  LAnswer: string;
begin
  FEngine.Start;
  Ask(FEngine, 'first question');
  LRequest := Default(THelpChatCommandRequest);
  LRequest.Command := hccRename;
  LRequest.ConversationKey := HELPCHAT_DEFAULT_CONVERSATION;
  LRequest.Language := hclEnglish;
  LRequest.Enabled := HELPCHAT_DEF_COMMANDS;
  LAnswer := HelpChatRunCommand(FEngine, LRequest);
  Assert.Contains(LAnswer, 'first question', 'without a name: the title');
  Assert.Contains(LAnswer, '/rename', 'and how to use it');
  LRequest.Args := 'My chat';
  LAnswer := HelpChatRunCommand(FEngine, LRequest);
  Assert.Contains(LAnswer, 'My chat');
  Assert.AreEqual('My chat', FEngine.ChatTitle);
  Assert.IsTrue(TFile.Exists(ChatFile('My chat')));
  Assert.IsTrue(hccRename in HELPCHAT_DEF_COMMANDS, 'enabled by default');
end;

initialization
  TDUnitX.RegisterTestFixture(TChatHistoryTests);

end.
