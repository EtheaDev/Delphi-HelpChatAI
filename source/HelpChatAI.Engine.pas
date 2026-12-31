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
///  The engine: the one object a transport or a component talks to. It owns
///  the store, the documentation index and the runner, wires them together
///  from the settings and exposes the whole conversation API: send a message
///  (returns at once with the user bubble and the pending assistant bubble),
///  read messages, cancel, clear, render HTML fragments, persist to disk.
///  Pure RTL: the VCL and FMX components are thin wrappers around it, and so is
///  the local HTTP server.
///
///  <c>OnMessageChanged</c> fires on the thread that performed the change: a
///  runner worker for assistant tokens and completions. A UI layer marshals it
///  with <c>TThread.Queue</c>; a polling transport may ignore it altogether.
///
///  Since 1.7 a component does not create its engine: it asks
///  <see cref="THelpChatEngines" /> for the engine of its profile, which the
///  assistants of that profile share. Three consequences shape this unit:
///  the engine owns a <i>copy</i> of the settings (what the user changes in
///  the panel - model, language - is written on that copy, not on the
///  component's); the actions are not the engine's but travel with each
///  question (<c>Send</c> with <c>AActions</c>); and the files it writes -
///  conversation, state - carry the profile in their name. Code that drives
///  an engine by itself (the console server, a test) still creates one with
///  <c>THelpChatEngine.Create</c> and may set <c>Actions</c> once.
///
///  Threads: <c>Start</c>, <c>Stop</c> and the registry are called on the
///  main thread; <c>Send</c>, the readers, <c>SelectModel</c> and
///  <c>SelectLanguage</c> also on the HTTP threads of the panel; the workers
///  only ever reach the store, through the runner.
/// </summary>
unit HelpChatAI.Engine;

{$I HelpChatAI.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  HelpChatAI.Types,
  HelpChatAI.Messages,
  HelpChatAI.Settings,
  HelpChatAI.Store,
  HelpChatAI.DocIndex,
  HelpChatAI.DocPages,
  HelpChatAI.Actions,
  HelpChatAI.Attachments,
  HelpChatAI.Storage,
  HelpChatAI.ChatHistory,
  HelpChatAI.Runner;

type
  /// <summary>Fired after a message was added or changed (<c>AMessageId</c>
  /// empty after a clear or a load). See the unit summary for the thread.</summary>
  THelpChatMessageEvent = procedure(Sender: TObject; const AMessageId: string) of object;

  /// <summary>What <c>Send</c> returns: the recorded user message and the pending
  /// assistant message whose id the caller polls or watches.</summary>
  THelpChatSendResult = record
    UserMessage: THelpChatMessage;
    AssistantMessage: THelpChatMessage;
    /// <summary>False when the text was empty and nothing was sent.</summary>
    Sent: Boolean;
  end;

  /// <summary>The retriever an engine hands to the runner and the
  /// providers: the index, and after it the <c>OnSearchDocs</c> of the
  /// settings, so that every search of the engine passes through the
  /// application (issue #10). The handler is the one in force at
  /// <c>Start</c>; <c>Detach</c> (at <c>Stop</c>) lets go of it, and a
  /// search still running then gets the pages of the index alone. The index
  /// is kept alive as long as the retriever is.</summary>
  THelpChatSearchRetriever = class(TInterfacedObject, IHelpChatRetriever,
    IHelpChatVocabulary)
  strict private
    FIndex: THelpChatDocIndex;
    FKeep: IHelpChatRetriever;
    FLock: TCriticalSection;
    FCallLock: TCriticalSection;
    FHandler: THelpChatSearchDocsEvent;
    FSender: TObject;
  public
    constructor Create(const AIndex: THelpChatDocIndex;
      const AHandler: THelpChatSearchDocsEvent; const ASender: TObject);
    destructor Destroy; override;
    /// <summary>No handler from now on.</summary>
    procedure Detach;
    function IsAvailable: Boolean;
    function GetBaseUrl: string;
    /// <summary>The pages of the index, as the handler leaves them. Calls of
    /// the handler are serialized; one that raises fails the search.</summary>
    function Search(const AQuery, AHint: string; const AMaxPages: Integer): TArray<THelpChatDocPage>;
    /// <summary>The index's: what the handler does to a search does not
    /// change what the manual contains.</summary>
    function UnknownShare(const AText: string): Double;
    property Index: THelpChatDocIndex read FIndex;
  end;

  /// <summary>The conversation engine of one assistant - or of the assistants
  /// of one profile, when it comes from <see cref="THelpChatEngines" />. It
  /// owns the store (the conversations, by key), the documentation index, the
  /// pages shown in the panel, the attachments and the worker pool, all
  /// created by <c>Start</c> from the settings and released by <c>Stop</c>.
  /// Every method that takes <c>AKey</c> works on that conversation; the ones
  /// without it work on <c>ConversationKey</c>, the single conversation of a
  /// desktop application.</summary>
  THelpChatEngine = class
  strict private
    FSettings: THelpChatSettings;
    FOwnsSettings: Boolean;
    FStore: THelpChatStore;
    FDocIndex: THelpChatDocIndex;
    FSearchRetriever: THelpChatSearchRetriever;
    FRetriever: IHelpChatRetriever;
    FDocPages: THelpChatDocPages;
    FDocPageFilter: THelpChatDocPageFilter;
    FRunner: THelpChatRunner;
    FAttachments: THelpChatAttachmentSet;
    FConversationKey: string;
    FActions: IHelpChatActionInvoker;
    FActive: Boolean;
    /// <summary>The code of the language the user chose (now or at a past
    /// start); empty while the configuration decides, so that a state file
    /// never freezes a language nobody picked.</summary>
    FChosenLanguage: string;
    /// <summary>The model the user chose (now or at a past start); empty
    /// while the configuration decides. Without it the state file froze the
    /// model in use the first time the user picked a language: a model the
    /// start fell back to, or the one the configuration named that day.</summary>
    FChosenModel: string;
    /// <summary>The files of before, for what <c>Settings.Storage</c> does
    /// not take.</summary>
    FFileStorage: IHelpChatStorage;
    /// <summary>The chat history of this engine's conversations, created by
    /// <c>Start</c> when there is one (<c>ChatStorage</c>) and kept until the
    /// destructor: an HTTP thread may be using it while the engine stops.</summary>
    FChatHistory: THelpChatChatHistory;
    FChatsOn: Boolean;
    FOnMessageChanged: THelpChatMessageEvent;
    /// <summary>The store changed (on the thread that changed it): persists
    /// the conversation once a message is complete - not at every streamed
    /// token - and fires <c>OnMessageChanged</c>.</summary>
    procedure StoreChanged(const AKey, AMessageId: string);
    procedure EnsureActive;
    /// <summary>Where AKind is kept: <c>Settings.Storage</c> when it takes
    /// that kind, else the files of before (<c>ResolveConversationFile</c>,
    /// <c>ResolveStateFile</c>).</summary>
    function StorageFor(const AKind: THelpChatStorageKind): IHelpChatStorage;
    /// <summary>Writes the conversation AKey where it is kept. May raise.</summary>
    procedure WriteConversation(const AKey: string);
    /// <summary>Where the chat history is kept: nil when there is none - no
    /// persistence, <c>MaxStoredChats</c> 0, or a <c>Settings.Storage</c>
    /// that takes the conversation and not the chats.</summary>
    function ChatStorage: IHelpChatStorage;
    /// <summary>Logs a chat operation that failed; never raises.</summary>
    procedure ChatFailed(const AWhat: string; const AError: Exception; const AKey: string);
    /// <summary>One value of the state file ("Model", "Language"); empty
    /// when the file is missing or damaged.</summary>
    function LoadState(const AName: string): string;
    /// <summary>Writes both choices of the user, always together, when the
    /// conversation is persisted; a failure to write is not an error.</summary>
    procedure SaveState;
    /// <summary>The model remembered in the state file if it is still in the
    /// list, else the one the configuration names.</summary>
    procedure ApplyModelState;
    /// <summary>The language remembered in the state file, if it is still
    /// offered.</summary>
    procedure ApplyLanguageState;
    /// <summary>The entries of a start: what is in use, what is missing,
    /// and at llDebug the settings in force with every secret masked.</summary>
    procedure LogStart(const AIndexFile: string);
  public
    /// <summary>With <c>ASettings = nil</c> the engine creates and owns its own
    /// settings; otherwise it uses the given instance (owned when AOwnsSettings).</summary>
    constructor Create(const ASettings: THelpChatSettings = nil;
      const AOwnsSettings: Boolean = False);
    destructor Destroy; override;

    /// <summary>Applies the language and the model the user picked last time
    /// (the state file of the profile), loads the documentation index narrowed
    /// to <c>Settings.DocAreas</c> and the persisted conversation, starts the
    /// worker pool. Idempotent; called implicitly by the first <c>Send</c>.</summary>
    procedure Start;
    /// <summary>Cancels running requests, waits for the workers up to
    /// <c>ATimeoutMs</c>, persists the conversation, releases everything.</summary>
    procedure Stop(const ATimeoutMs: Integer = HELPCHAT_DEF_SHUTDOWN_TIMEOUT_MS);

    /// <summary>Records the user message (trimmed and capped to
    /// <c>Settings.MessageMaxLength</c>), creates the pending assistant message,
    /// hands the provider call to the runner and returns immediately.</summary>
    function Send(const AText: string; const AContext: THelpChatContext): THelpChatSendResult; overload;
    /// <summary>The same, with no screen context: a question asked from
    /// code.</summary>
    function Send(const AText: string): THelpChatSendResult; overload;
    /// <summary>Same, on an explicit conversation: what a multi-user server
    /// uses, one key per session, sharing store, index and worker pool.</summary>
    function Send(const AKey, AText: string; const AContext: THelpChatContext): THelpChatSendResult; overload;
    /// <summary>Same, with the actions of the assistant that asks: an engine
    /// shared by the assistants of one profile runs, for each question, the
    /// actions of the panel it came from. nil = <c>Actions</c>.</summary>
    /// <c>AAssistantName</c> is the name the panel that asked shows (the
    /// server passes the one of its session): the model is told it is its
    /// name. Empty = <c>Settings.AssistantName</c>, else the localized default.
    /// <c>AModelName</c> and <c>ALanguage</c> are the choice of a session of
    /// a remote server (empty, <c>hclAuto</c> = the engine's): applied to the
    /// snapshot of this reply alone.
    function Send(const AKey, AText: string; const AContext: THelpChatContext;
      const AActions: IHelpChatActionInvoker;
      const AAssistantName: string = ''; const AModelName: string = '';
      const ALanguage: THelpChatLanguage = hclAuto): THelpChatSendResult; overload;
    /// <summary>Copy of the message AId, if it exists in this conversation.</summary>
    function TryGetMessage(const AId: string; out AMessage: THelpChatMessage): Boolean; overload;
    /// <summary>The same, in the conversation AKey (a server with many).</summary>
    function TryGetMessage(const AKey, AId: string;
      out AMessage: THelpChatMessage): Boolean; overload;
    /// <summary>The whole conversation, in order.</summary>
    function Messages: TArray<THelpChatMessage>; overload;
    /// <summary>The whole conversation AKey, in order.</summary>
    function Messages(const AKey: string): TArray<THelpChatMessage>; overload;
    /// <summary>True while at least one assistant reply is being produced.</summary>
    function IsBusy: Boolean;
    /// <summary>Cancels the reply AId; True if it was running or queued.</summary>
    function Cancel(const AId: string): Boolean;
    /// <summary>Cancels every reply being produced or queued, in every
    /// conversation. The replies keep what had arrived, or say they were
    /// cancelled.</summary>
    procedure CancelAll;
    /// <summary>Cancels everything and empties the conversation.</summary>
    procedure Clear; overload;
    /// <summary>Cancels the pending replies of AKey and empties that conversation.</summary>
    procedure Clear(const AKey: string); overload;

    /// <summary>Takes a file the user attached to the conversation AKey.
    /// False with a localized sentence in AError when the type is not one a
    /// model reads, or a limit of <c>Settings.Attachments</c> is reached.
    /// Every attachment is sent again with every question until the
    /// conversation is cleared - which is what makes a second question about
    /// the same document work, and what the size limits are there for.</summary>
    function AddAttachment(const AKey, AFileName: string; const AData: TBytes;
      out AAttachment: THelpChatAttachment; out AError: string): Boolean;
    /// <summary>Drops one attachment of the conversation.</summary>
    function RemoveAttachment(const AKey, AId: string): Boolean;

    /// <summary>The models the panel may switch between, with the icon each
    /// one shows: the configured list, or the one implicit model of
    /// <c>Settings.Provider</c>. See <c>THelpChatSettings.ResolveModels</c>.
    /// Of the list, only the ones that could answer
    /// (<c>HelpChatModelIsConfigured</c>), plus the one in use whatever it
    /// lacks.</summary>
    function Models: TArray<THelpChatModelInfo>;
    /// <summary>The one in use.</summary>
    function ActiveModelInfo: THelpChatModelInfo;
    /// <summary>Makes AName the model in use for the questions that follow
    /// (a reply being produced keeps the settings it started with), and
    /// remembers the choice for the next start when the conversation is
    /// persisted. False when no model has that name. On a shared engine the
    /// switch is for every assistant of the profile: it is one expert, and
    /// the user changed what it answers with.</summary>
    function SelectModel(const AName: string): Boolean;
    /// <summary>True when there is more than one model to choose from.</summary>
    function CanSelectModel: Boolean;

    /// <summary>The languages the panel offers (<c>Settings.Languages</c>),
    /// in the order of the enumeration.</summary>
    function Languages: TArray<THelpChatLanguage>;
    /// <summary>The language the chat speaks now, never <c>hclAuto</c>.</summary>
    function ActiveLanguage: THelpChatLanguage;
    /// <summary>Makes ALanguage the language of the chat: the strings of the
    /// panel (on its next load) and of the engine, and the language the
    /// model replies in from the next question on. Remembered for the next
    /// start when the conversation is persisted, like the model. False
    /// when the language is not one of <c>Settings.Languages</c>. It also
    /// becomes <c>HelpChatDefaultLanguage</c>, which is one for the whole
    /// process: with several assistants the last choice made in any panel is
    /// what every <c>hclAuto</c> resolves to.</summary>
    function SelectLanguage(const ALanguage: THelpChatLanguage): Boolean;
    /// <summary>True when there is more than one language to choose from.</summary>
    function CanSelectLanguage: Boolean;

    /// <summary>The greeting bubble text (settings or localized default).</summary>
    function Greeting: string;
    /// <summary>The localized question the contextual help (F1) pre-fills for a screen.</summary>
    function ContextQuestion(const AContext: THelpChatContext): string;
    /// <summary>HTML fragment of the whole conversation (greeting when empty).</summary>
    function RenderHistoryHtml: string; overload;
    /// <summary>The same for the conversation AKey.</summary>
    function RenderHistoryHtml(const AKey: string): string; overload;
    /// <summary>HTML fragment of one bubble, or empty when AId is unknown.</summary>
    function RenderMessageHtml(const AId: string): string; overload;
    /// <summary>The same in the conversation AKey: what a poll of the panel
    /// returns, with <c>data-pending</c> on the bubble while the reply is
    /// being written.</summary>
    function RenderMessageHtml(const AKey, AId: string): string; overload;
    /// <summary>Renders a page of <c>Settings.DocFolder</c> (a link as written in
    /// a reply or in another page). False when there is no folder or the link
    /// is not one of its pages. Thread-safe: the HTTP server calls it.</summary>
    function RenderDocPage(const APage: string; out ADoc: THelpChatRenderedDoc): Boolean;

    /// <summary>The chat history of the conversation AKey of this engine:
    /// <c>History</c> nil when there is none (see <c>MaxStoredChats</c>).</summary>
    function ChatsOf(const AKey: string): THelpChatChats;
    /// <summary>True when the conversations of this engine have a chat history.</summary>
    function ChatsAvailable: Boolean;
    /// <summary>The chats of AChats, the most recent first, after keeping the
    /// open one as it is now.</summary>
    function ChatList(const AChats: THelpChatChats): TArray<THelpChatChatInfo>; overload;
    /// <summary>The chats of <c>ConversationKey</c>.</summary>
    function ChatList: TArray<THelpChatChatInfo>; overload;
    /// <summary>Keeps the conversation of AChats as its open chat (a new chat
    /// from its first question on). Never raises.</summary>
    procedure SaveChat(const AChats: THelpChatChats);
    /// <summary>Leaves the open chat in the history and starts an empty one,
    /// pending replies cancelled and attachments dropped; without a history
    /// it is <c>Clear</c>.</summary>
    procedure NewChat(const AChats: THelpChatChats); overload;
    /// <summary>A new chat on <c>ConversationKey</c>.</summary>
    procedure NewChat; overload;
    /// <summary>Brings the chat AId back into the conversation of AChats, the
    /// open one kept first. False when the history has no such chat.</summary>
    function OpenChat(const AChats: THelpChatChats; const AId: string): Boolean; overload;
    function OpenChat(const AId: string): Boolean; overload;
    /// <summary>Deletes the chat AId and its file; when it is the open one the
    /// conversation starts again empty.</summary>
    function DeleteChat(const AChats: THelpChatChats; const AId: string): Boolean; overload;
    function DeleteChat(const AId: string): Boolean; overload;
    /// <summary>Pins the chat AId (kept whatever <c>MaxStoredChats</c> says,
    /// and not counted) or unpins it.</summary>
    function PinChat(const AChats: THelpChatChats; const AId: string;
      const APinned: Boolean): Boolean; overload;
    function PinChat(const AId: string; const APinned: Boolean): Boolean; overload;
    /// <summary>Gives the chat AId ('' = the open one) the title AName, which
    /// is also the name of its file. The open chat may be named before its
    /// first question.</summary>
    function RenameChat(const AChats: THelpChatChats; const AId, AName: string): Boolean; overload;
    function RenameChat(const AName: string): Boolean; overload;
    /// <summary>The title of the open chat: its name in the history, else its
    /// first question cut to a title, else '' (a new, empty chat).</summary>
    function ChatTitle(const AChats: THelpChatChats): string; overload;
    function ChatTitle: string; overload;
    /// <summary>Puts the open chat of AChats into the store: the one the index
    /// says is open, or - the first time, when the history is empty - the
    /// conversation of before kept in AFormer, which then becomes the first
    /// chat and is deleted there. A chat older than
    /// <c>ConversationMaxAgeDays</c> stays in the history and a new one
    /// starts. Never raises.</summary>
    procedure RestoreChat(const AChats: THelpChatChats; const AFormer: IHelpChatStorage);

    /// <summary>Writes the conversation to <c>Settings.ResolveConversationFile</c>
    /// when persistence is enabled - with a chat history, to its chat.</summary>
    procedure SaveConversation;
    /// <summary>Reloads the conversation from disk (discarding an expired one).</summary>
    function LoadConversation: Boolean;

    /// <summary>The settings this engine runs with. For an engine of <see
    /// cref="THelpChatEngines" /> they are a copy of the settings of the first
    /// assistant that acquired it, and the place where the model and the
    /// language the user picks are written: a component reads these, not its
    /// own, for anything that changes at run time. Every request works on a
    /// snapshot of them taken by <c>Send</c>.</summary>
    property Settings: THelpChatSettings read FSettings;
    /// <summary>The conversations; nil until <c>Start</c> and after
    /// <c>Stop</c>.</summary>
    property Store: THelpChatStore read FStore;
    /// <summary>The documentation index, already narrowed to
    /// <c>Settings.DocAreas</c>; nil until <c>Start</c> and after <c>Stop</c>
    /// - and never created at all in an application whose engine is remote, so
    /// a caller must check.</summary>
    property DocIndex: THelpChatDocIndex read FDocIndex;
    /// <summary>The documentation pages shown in the panel; nil when
    /// <c>Settings.DocFolder</c> is empty (created by Start).</summary>
    property DocPages: THelpChatDocPages read FDocPages;
    /// <summary>Adjusts the Markdown of a page before it is rendered (set it
    /// before the panel opens; called on HTTP threads).</summary>
    property DocPageFilter: THelpChatDocPageFilter read FDocPageFilter write FDocPageFilter;
    /// <summary>The index as the providers see it - the index, then
    /// <c>Settings.OnSearchDocs</c> (<see cref="THelpChatSearchRetriever" />):
    /// the contract a different retriever (an embedding search, say) would
    /// implement. nil when the engine is not started.</summary>
    property Retriever: IHelpChatRetriever read FRetriever;
    /// <summary>What the user attached, per conversation. Lives here and not
    /// in the store because the bytes of a PDF have no business in the JSON
    /// the conversation is persisted to: attachments last as long as the
    /// conversation is open.</summary>
    property Attachments: THelpChatAttachmentSet read FAttachments;
    /// <summary>The worker pool; nil until <c>Start</c> and after
    /// <c>Stop</c>.</summary>
    property Runner: THelpChatRunner read FRunner;
    /// <summary>What the assistant may do when the question names no actions
    /// of its own (<c>Send</c> with <c>AActions</c>). The components pass
    /// theirs with every question instead, through the transport: the engine
    /// of a profile is shared. nil = it can only answer.</summary>
    property Actions: IHelpChatActionInvoker read FActions write FActions;
    /// <summary>True between <c>Start</c> and <c>Stop</c>. An engine acquired
    /// for an assistant whose engine is remote is never started: it only
    /// carries the settings.</summary>
    property Active: Boolean read FActive;
    /// <summary>Key of the conversation this engine works on (default: the single
    /// desktop conversation). A multi-user server uses one engine per user or
    /// changes the key per request.</summary>
    property ConversationKey: string read FConversationKey write FConversationKey;
    /// <summary>Fired after a message of <c>ConversationKey</c> was added or
    /// changed (see the unit summary for the thread). One handler: an engine
    /// shared by several assistants is not the place to hang a per-window
    /// event - the panels poll.</summary>
    property OnMessageChanged: THelpChatMessageEvent read FOnMessageChanged write FOnMessageChanged;
  end;

  /// <summary>
  ///  One engine per profile, shared by every assistant that names it. Two
  ///  instances of the same form - two orders open at once - are two
  ///  components with the same profile: one engine means the index is loaded
  ///  once, the worker pool is one, and the user talks to "the order expert"
  ///  in one conversation whichever window asks. The empty profile, the
  ///  default assistant, is a profile like the others.
  ///
  ///  The engine owns a copy of the settings of the first assistant that
  ///  acquired it: the components keep theirs, and read the engine's for what
  ///  the user changes at run time (model, language). The secret handler of
  ///  that copy asks the assistants still holding the engine, so that none of
  ///  them leaves a handler of a freed component behind. What each assistant
  ///  may do travels with its questions (<c>THelpChatEngine.Send</c> with
  ///  <c>AActions</c>), never with the engine.
  /// </summary>
  THelpChatEngines = class
  public
    /// <summary>The engine of the profile of ASettings (the name, case
    /// apart; the empty one included), created on first use with a copy of
    /// ASettings - so the settings of the first assistant of a profile are
    /// the ones the engine runs with, and those of the assistants that join
    /// later are only asked for their secret handler. AHolder is who will
    /// release it, and ASettings must stay alive until it does. Not started:
    /// the holder calls <c>Start</c>, unless its engine is remote. Main
    /// thread.</summary>
    class function Acquire(const AHolder: TObject;
      const ASettings: THelpChatSettings): THelpChatEngine; static;
    /// <summary>AHolder no longer uses AEngine: the last one to release it
    /// frees it (which stops its workers, with a bounded wait, and saves the
    /// conversation); the next <c>Acquire</c> of that profile creates a new
    /// one, with the settings of whoever asks. An engine this registry does
    /// not know is simply freed. AEngine is set to nil.</summary>
    class procedure Release(const AHolder: TObject; var AEngine: THelpChatEngine); static;
    /// <summary>How many assistants hold AEngine; 0 for one this registry
    /// does not know.</summary>
    class function HolderCount(const AEngine: THelpChatEngine): Integer; static;
  end;

implementation

uses
  System.IOUtils,
  System.JSON,
  System.Generics.Collections,
  HelpChatAI.Html,
  HelpChatAI.Icons,
  HelpChatAI.Log,
  HelpChatAI.Provider;

/// <summary>The settings as JSON for an llDebug entry, every secret masked.</summary>
function MaskedSettingsJson(const ASettings: THelpChatSettings): string;

  procedure Mask(const AValue: TJSONValue);
  var
    LPair: TJSONPair;
    LItem: TJSONValue;
    LName: string;
  begin
    if AValue is TJSONObject then
      for LPair in TJSONObject(AValue) do
      begin
        LName := LowerCase(LPair.JsonString.Value);
        if (LName.Contains('apikey') or LName.Contains('appkey') or
            LName.Contains('token') or LName.Contains('secret')) and
           (LPair.JsonValue is TJSONString) and (LPair.JsonValue.Value <> '') then
          LPair.JsonValue := TJSONString.Create('***')
        else
          Mask(LPair.JsonValue);
      end
    else if AValue is TJSONArray then
      for LItem in TJSONArray(AValue) do
        Mask(LItem);
  end;

var
  LRoot: TJSONValue;
begin
  LRoot := TJSONObject.ParseJSONValue(ASettings.SaveToJSON);
  try
    Mask(LRoot);
    if Assigned(LRoot) then
      Result := LRoot.ToJSON
    else
      Result := '';
  finally
    LRoot.Free;
  end;
end;

{ THelpChatSearchRetriever }

constructor THelpChatSearchRetriever.Create(const AIndex: THelpChatDocIndex;
  const AHandler: THelpChatSearchDocsEvent; const ASender: TObject);
begin
  inherited Create;
  FIndex := AIndex;
  FKeep := AIndex;
  FHandler := AHandler;
  FSender := ASender;
  FLock := TCriticalSection.Create;
  FCallLock := TCriticalSection.Create;
end;

destructor THelpChatSearchRetriever.Destroy;
begin
  FCallLock.Free;
  FLock.Free;
  inherited;
end;

procedure THelpChatSearchRetriever.Detach;
begin
  FLock.Enter;
  try
    FHandler := nil;
    FSender := nil;
  finally
    FLock.Leave;
  end;
end;

function THelpChatSearchRetriever.IsAvailable: Boolean;
begin
  Result := FIndex.IsAvailable;
end;

function THelpChatSearchRetriever.GetBaseUrl: string;
begin
  Result := FIndex.GetBaseUrl;
end;

function THelpChatSearchRetriever.UnknownShare(const AText: string): Double;
begin
  Result := FIndex.UnknownShare(AText);
end;

function THelpChatSearchRetriever.Search(const AQuery, AHint: string;
  const AMaxPages: Integer): TArray<THelpChatDocPage>;
var
  LHandler: THelpChatSearchDocsEvent;
  LSender: TObject;
begin
  Result := FIndex.Search(AQuery, AHint, AMaxPages);
  // Copied under the lock, called outside it: Detach must never wait for a
  // handler that may be waiting for the main thread.
  FLock.Enter;
  try
    LHandler := FHandler;
    LSender := FSender;
  finally
    FLock.Leave;
  end;
  // Inside the IDE the handler is code of the application, which does not
  // run there.
  if not Assigned(LHandler) or HelpChatDesignTime then
    Exit;
  if LSender = nil then
    LSender := Self;
  FCallLock.Enter;
  try
    LHandler(LSender, FIndex, AQuery, AHint, AMaxPages, Result);
  finally
    FCallLock.Leave;
  end;
end;

/// <summary>The files of an engine: one conversation file whatever its key,
/// the state file, and the folder of the chat history (its index and one
/// file per chat, named after it), as the settings resolve them at each
/// call.</summary>
function CreateFileStorage(const ASettings: THelpChatSettings): IHelpChatStorage;
begin
  Result := THelpChatFileStorage.Create(
    function(const AKind: THelpChatStorageKind; const AProfile, AKey: string): string
    var
      LOwner, LId: string;
    begin
      case AKind of
        hskConversation: Result := ASettings.ResolveConversationFile;
        hskState: Result := ASettings.ResolveStateFile;
        hskChatIndex: Result := TPath.Combine(ASettings.ResolveChatFolder,
          HELPCHAT_CHATS_INDEX_NAME + '.json');
        hskChat:
          if HelpChatSplitChatKey(AKey, LOwner, LId) and (LId <> '') then
            Result := TPath.Combine(ASettings.ResolveChatFolder, LId + '.json')
          else
            Result := '';
      else
        Result := '';
      end;
    end, [hskConversation, hskState, hskChatIndex, hskChat]);
end;

{ THelpChatEngine }

constructor THelpChatEngine.Create(const ASettings: THelpChatSettings;
  const AOwnsSettings: Boolean);
begin
  inherited Create;
  if Assigned(ASettings) then
  begin
    FSettings := ASettings;
    FOwnsSettings := AOwnsSettings;
  end
  else
  begin
    FSettings := THelpChatSettings.Create;
    FOwnsSettings := True;
  end;
  FConversationKey := HELPCHAT_DEFAULT_CONVERSATION;
  // Created with the engine and not by Start: the panel may offer the paper
  // clip before the first question has started anything.
  FAttachments := THelpChatAttachmentSet.Create;
  // Here and not when first used: a worker and an HTTP thread may both be
  // the first.
  FFileStorage := CreateFileStorage(FSettings);
end;

destructor THelpChatEngine.Destroy;
begin
  Stop;
  FreeAndNil(FDocPages);
  FreeAndNil(FChatHistory);
  FreeAndNil(FAttachments);
  if FOwnsSettings then
    FSettings.Free;
  inherited;
end;

procedure THelpChatEngine.Start;
var
  LIndexFile: string;
  LChatStorage: IHelpChatStorage;
begin
  if FActive then
    Exit;
  // The language the user picked last time, if it is still offered; then
  // the one every hclAuto of this process resolves to.
  ApplyLanguageState;
  HelpChatDefaultLanguage := FSettings.ResolveLanguage;
  // The model in use decides the provider and the section before anything
  // below reads them (the excerpt size of the index comes from the section).
  ApplyModelState;

  FDocIndex := THelpChatDocIndex.Create;
  FDocIndex.Ranking := FSettings.SearchRanking;
  // Every search of the engine goes through the handler of the application;
  // the retriever keeps the index alive.
  FSearchRetriever := THelpChatSearchRetriever.Create(FDocIndex, FSettings.OnSearchDocs,
    FSettings.SearchSender);
  FRetriever := FSearchRetriever;
  FDocIndex.BaseUrl := FSettings.DocBaseUrl;
  FDocIndex.ExcerptMaxChars := FSettings.ActiveModel.GroundingMaxChars;
  FDocIndex.ExcerptWindow := FSettings.ActiveModel.GroundingExcerptWindow;
  // The part of the manual this assistant is the expert of.
  FDocIndex.Areas := FSettings.ResolveDocAreas;
  LIndexFile := FSettings.ResolveDocIndexFile;
  if TFile.Exists(LIndexFile) then
    FDocIndex.LoadFromFile(LIndexFile);
  // Kept until the destructor: a page request may still be running on an
  // HTTP thread while the engine stops.
  if not Assigned(FDocPages) and (FSettings.ResolveDocFolder <> '') then
    FDocPages := THelpChatDocPages.Create(FSettings.ResolveDocFolder);

  FStore := THelpChatStore.Create;
  FStore.MaxMessages := FSettings.MaxStoredMessages;
  // With a chat history the conversation is its open chat; without, the one
  // conversation file of before.
  FreeAndNil(FChatHistory);
  LChatStorage := ChatStorage;
  FChatsOn := LChatStorage <> nil;
  if FChatsOn then
  begin
    FChatHistory := THelpChatChatHistory.Create(LChatStorage);
    RestoreChat(ChatsOf(FConversationKey), StorageFor(hskConversation));
  end
  else if FSettings.PersistConversation then
    LoadConversation;
  FStore.OnChange := StoreChanged;

  FRunner := THelpChatRunner.Create(FStore, FRetriever, FSettings.PoolSize);
  FActive := True;
  LogStart(LIndexFile);
end;

procedure THelpChatEngine.LogStart(const AIndexFile: string);
var
  LModel: THelpChatModelSettings;
  LText, LLeft: string;
  LInfo: THelpChatModelInfo;
begin
  if not FSettings.Logs(llInfo) then
    Exit;
  LText := 'Engine started: provider ' + FSettings.Provider;
  LModel := FSettings.ModelFor(FSettings.Provider);
  if Assigned(LModel) then
    LText := LText + ', model ' + LModel.ResolveModel;
  if FSettings.Models.Count > 0 then
    LText := LText + ' (' + FSettings.ActiveModelName + ')';
  LText := LText + Format(', language %s, %d pages in the index',
    [HelpChatLanguageCode(FSettings.ResolveLanguage), FDocIndex.Count]);
  FSettings.Log(llInfo, lsInfo, lcEngine, LText);
  if (AIndexFile <> '') and not TFile.Exists(AIndexFile) then
    FSettings.Log(llInfo, lsWarning, lcConfig, 'Documentation index not found: ' + AIndexFile)
  else if AIndexFile = '' then
    FSettings.Log(llInfo, lsWarning, lcConfig, 'No documentation index: the answers ' +
      'have no manual to rely on');
  FSettings.Log(llDetail, lsInfo, lcEngine, Format('Index %s, pages folder %s, ' +
    'conversation %s', [AIndexFile, FSettings.ResolveDocFolder,
     FSettings.ResolveConversationFile]));
  if FSettings.Models.Count > 0 then
  begin
    LLeft := '';
    for LInfo in FSettings.ResolveModels do
      if not LInfo.Active and not HelpChatModelIsConfigured(FSettings, LInfo.Name) then
      begin
        if LLeft <> '' then
          LLeft := LLeft + ', ';
        LLeft := LLeft + LInfo.Name;
      end;
    if LLeft <> '' then
      FSettings.Log(llDetail, lsInfo, lcConfig, 'Models not offered in the panel, ' +
        'not configured (no key): ' + LLeft);
  end;
  if FSettings.Logs(llDebug) then
    FSettings.Log(llDebug, lsInfo, lcConfig, 'Settings in force (secrets masked)', '', '',
      MaskedSettingsJson(FSettings));
end;

procedure THelpChatEngine.Stop(const ATimeoutMs: Integer);
begin
  if not FActive then
    Exit;
  FActive := False;
  // Order matters: workers first (they write to the store), then the store.
  if Assigned(FRunner) then
  begin
    FRunner.Shutdown(ATimeoutMs);
    FreeAndNil(FRunner);
  end;
  if Assigned(FStore) then
  begin
    FStore.OnChange := nil;
    SaveConversation;
    FreeAndNil(FStore);
  end;
  // A search still running (a worker left behind) keeps the index, without
  // the handler.
  if Assigned(FSearchRetriever) then
    FSearchRetriever.Detach;
  FSearchRetriever := nil;
  FDocIndex := nil;
  FRetriever := nil;
  FSettings.Log(llInfo, lsInfo, lcEngine, 'Engine stopped');
end;

procedure THelpChatEngine.EnsureActive;
begin
  if not FActive then
    Start;
end;

procedure THelpChatEngine.StoreChanged(const AKey, AMessageId: string);
var
  LMessage: THelpChatMessage;
begin
  if AKey <> FConversationKey then
    Exit;
  // Persist on every completed change, not on every streamed token.
  // Neither a file that cannot be written nor a handler that raises may
  // leave this method: it runs on the worker that is answering, inside the
  // call that completes or fails the reply, and an exception there ended
  // the worker thread - after PoolSize of them every question stayed pending.
  try
    if FSettings.PersistConversation and Assigned(FStore) then
      if (AMessageId = '') or (FStore.TryGetMessage(AKey, AMessageId, LMessage) and not LMessage.Pending) then
      begin
        if FChatsOn then
          SaveChat(ChatsOf(AKey))
        else
          WriteConversation(AKey);
      end;
  except
    on E: Exception do
      FSettings.Log(llInfo, lsWarning, lcConversation, 'Conversation not saved: ' + E.Message);
  end;
  if Assigned(FOnMessageChanged) then
    try
      FOnMessageChanged(Self, AMessageId);
    except
      on E: Exception do
        FSettings.Log(llInfo, lsError, lcEngine, 'OnMessageChanged raised: ' + E.Message);
    end;
end;

function THelpChatEngine.Send(const AText: string): THelpChatSendResult;
begin
  Result := Send(AText, Default(THelpChatContext));
end;

function THelpChatEngine.Send(const AText: string; const AContext: THelpChatContext): THelpChatSendResult;
begin
  Result := Send(FConversationKey, AText, AContext);
end;

function THelpChatEngine.Send(const AKey, AText: string;
  const AContext: THelpChatContext): THelpChatSendResult;
begin
  Result := Send(AKey, AText, AContext, nil);
end;

function THelpChatEngine.Send(const AKey, AText: string; const AContext: THelpChatContext;
  const AActions: IHelpChatActionInvoker; const AAssistantName, AModelName: string;
  const ALanguage: THelpChatLanguage): THelpChatSendResult;
var
  LActions: IHelpChatActionInvoker;
  LText, LAssistantId: string;
begin
  Result := Default(THelpChatSendResult);
  LText := Trim(AText);
  if LText = '' then
    Exit;
  EnsureActive;
  if (FSettings.MessageMaxLength > 0) and (LText.Length > FSettings.MessageMaxLength) then
    LText := LText.Substring(0, FSettings.MessageMaxLength);

  Result.UserMessage := FStore.AddUserMessage(AKey, LText);
  LAssistantId := FStore.AddPendingAssistant(AKey);
  FStore.TryGetMessage(AKey, LAssistantId, Result.AssistantMessage);
  Result.Sent := True;
  FSettings.Log(llInfo, lsInfo, lcRequest, Format('Question sent: %d characters, ' +
    '%d attachments', [LText.Length, FAttachments.Count(AKey)]), AKey, LAssistantId);
  FSettings.Log(llDetail, lsInfo, lcRequest, 'Question: ' + LText, AKey, LAssistantId);

  LActions := AActions;
  if LActions = nil then
    LActions := FActions;
  // No provider name: the runner takes it from the snapshot of the settings
  // it makes, so name, endpoint and key are always of the same model.
  try
    FRunner.Submit(AKey, LAssistantId, '', AContext,
      FSettings.HistoryMaxMessages, FSettings, LActions,
      FAttachments.ItemsOf(AKey), AAssistantName, AModelName, ALanguage);
  except
    on E: Exception do
    begin
      // The bubble is already there: left pending, the panel would poll it
      // for as long as it allows. It says why instead.
      FStore.FailAssistant(AKey, LAssistantId, E.Message);
      FStore.TryGetMessage(AKey, LAssistantId, Result.AssistantMessage);
    end;
  end;
end;

function THelpChatEngine.TryGetMessage(const AId: string; out AMessage: THelpChatMessage): Boolean;
begin
  Result := Assigned(FStore) and FStore.TryGetMessage(FConversationKey, AId, AMessage);
end;

function THelpChatEngine.TryGetMessage(const AKey, AId: string;
  out AMessage: THelpChatMessage): Boolean;
begin
  Result := Assigned(FStore) and FStore.TryGetMessage(AKey, AId, AMessage);
end;

function THelpChatEngine.Messages: TArray<THelpChatMessage>;
begin
  Result := Messages(FConversationKey);
end;

function THelpChatEngine.Messages(const AKey: string): TArray<THelpChatMessage>;
begin
  if Assigned(FStore) then
    Result := FStore.GetMessages(AKey)
  else
    Result := nil;
end;

function THelpChatEngine.IsBusy: Boolean;
begin
  Result := Assigned(FStore) and (Length(FStore.PendingIds(FConversationKey)) > 0);
end;

function THelpChatEngine.Cancel(const AId: string): Boolean;
begin
  Result := Assigned(FRunner) and FRunner.Cancel(AId);
end;

procedure THelpChatEngine.CancelAll;
begin
  if Assigned(FRunner) then
    FRunner.CancelAll;
end;

procedure THelpChatEngine.Clear;
begin
  Clear(FConversationKey);
end;

procedure THelpChatEngine.Clear(const AKey: string);
var
  LId: string;
begin
  if not FActive then
    Exit;
  // Only this conversation: on a server the other sessions keep working.
  for LId in FStore.PendingIds(AKey) do
    FRunner.Cancel(LId);
  FStore.Clear(AKey);
  FRunner.ForgetSearchTerms(AKey);
  // The attachments went with the conversation that is gone: keeping them
  // would send documents nobody can see any more with the next question.
  FAttachments.ClearKey(AKey);
  FSettings.Log(llInfo, lsInfo, lcConversation, 'Conversation cleared', AKey);
end;

function THelpChatEngine.AddAttachment(const AKey, AFileName: string;
  const AData: TBytes; out AAttachment: THelpChatAttachment;
  out AError: string): Boolean;
begin
  AAttachment := Default(THelpChatAttachment);
  AError := '';
  if not FSettings.Attachments.Enabled then
    Exit(False);
  Result := FAttachments.TryAdd(AKey, AFileName, AData,
    FSettings.Attachments.Limits, ActiveLanguage, AAttachment, AError);
  if Result then
    FSettings.Log(llInfo, lsInfo, lcAttachment, Format('Attachment added: %s, %s, %d bytes',
      [AAttachment.FileName, AAttachment.MediaType, Length(AData)]), AKey)
  else
    FSettings.Log(llInfo, lsWarning, lcAttachment, Format('Attachment refused: %s (%s)',
      [ExtractFileName(AFileName), AError]), AKey);
end;

function THelpChatEngine.RemoveAttachment(const AKey, AId: string): Boolean;
var
  LAttachment: THelpChatAttachment;
  LName: string;
begin
  LName := AId;
  if FAttachments.TryGet(AKey, AId, LAttachment) then
    LName := LAttachment.FileName;
  Result := FAttachments.Remove(AKey, AId);
  if Result then
    FSettings.Log(llInfo, lsInfo, lcAttachment, 'Attachment removed: ' + LName, AKey);
end;

function THelpChatEngine.StorageFor(const AKind: THelpChatStorageKind): IHelpChatStorage;
begin
  Result := HelpChatStorageFor(FSettings.Storage, FFileStorage, AKind);
end;

procedure THelpChatEngine.WriteConversation(const AKey: string);
begin
  StorageFor(hskConversation).Write(hskConversation, FSettings.Profile, AKey,
    FStore.ToJSON(AKey));
end;

function THelpChatEngine.ChatStorage: IHelpChatStorage;
var
  LStorage: IHelpChatStorage;
begin
  Result := nil;
  if not FSettings.PersistConversation or (FSettings.MaxStoredChats = 0) then
    Exit;
  LStorage := FSettings.Storage;
  if Assigned(LStorage) and LStorage.Handles(hskChatIndex) and LStorage.Handles(hskChat) then
    Result := LStorage
  // A storage that keeps the conversation and not the chats: one
  // conversation, as before, rather than half of it in the files.
  else if not (Assigned(LStorage) and LStorage.Handles(hskConversation)) then
    Result := FFileStorage;
end;

procedure THelpChatEngine.ChatFailed(const AWhat: string; const AError: Exception;
  const AKey: string);
begin
  try
    FSettings.Log(llInfo, lsWarning, lcConversation, AWhat + ': ' + AError.Message, AKey);
  except
    // The log of a failure must not fail in its turn.
  end;
end;

function THelpChatEngine.ChatsOf(const AKey: string): THelpChatChats;
begin
  Result := Default(THelpChatChats);
  Result.Profile := FSettings.Profile;
  Result.Key := AKey;
  Result.MaxChats := FSettings.MaxStoredChats;
  if FChatsOn then
    Result.History := FChatHistory;
end;

function THelpChatEngine.ChatsAvailable: Boolean;
begin
  Result := FChatsOn and Assigned(FChatHistory);
end;

procedure THelpChatEngine.SaveChat(const AChats: THelpChatChats);
begin
  if not AChats.Available or not Assigned(FStore) then
    Exit;
  try
    AChats.History.Save(AChats.Profile, AChats.Key, FStore.ToJSON(AChats.Key), AChats.MaxChats);
  except
    on E: Exception do
      ChatFailed('Chat not saved', E, AChats.Key);
  end;
end;

function THelpChatEngine.ChatList(const AChats: THelpChatChats): TArray<THelpChatChatInfo>;
begin
  Result := nil;
  if not AChats.Available then
    Exit;
  SaveChat(AChats);
  try
    Result := AChats.History.List(AChats.Profile, AChats.Key);
  except
    on E: Exception do
      ChatFailed('Chat history not read', E, AChats.Key);
  end;
end;

function THelpChatEngine.ChatList: TArray<THelpChatChatInfo>;
begin
  Result := ChatList(ChatsOf(FConversationKey));
end;

procedure THelpChatEngine.NewChat(const AChats: THelpChatChats);
begin
  if AChats.Available then
  begin
    SaveChat(AChats);
    try
      AChats.History.StartNew(AChats.Profile, AChats.Key);
    except
      on E: Exception do
        ChatFailed('New chat not recorded', E, AChats.Key);
    end;
  end;
  // After the index says that no chat is open: emptying the store saves
  // nothing over the chat that was.
  Clear(AChats.Key);
  if AChats.Available then
    FSettings.Log(llInfo, lsInfo, lcConversation, 'New chat', AChats.Key);
end;

procedure THelpChatEngine.NewChat;
begin
  NewChat(ChatsOf(FConversationKey));
end;

function THelpChatEngine.OpenChat(const AChats: THelpChatChats; const AId: string): Boolean;
var
  LInfo: THelpChatChatInfo;
  LJson: string;
begin
  Result := False;
  if not AChats.Available or not FActive then
    Exit;
  try
    if not AChats.History.Find(AChats.Profile, AChats.Key, AId, LInfo) then
      Exit;
    // The open chat is kept as it is, and left: emptying the store then
    // saves nothing over it, and reading the other chat back writes nothing.
    SaveChat(AChats);
    AChats.History.StartNew(AChats.Profile, AChats.Key);
    Clear(AChats.Key);
    if not AChats.History.Open(AChats.Profile, AChats.Key, LInfo.Id, LJson) then
      Exit;
    Result := FStore.FromJSON(AChats.Key, LJson);
    if Result then
      FSettings.Log(llInfo, lsInfo, lcConversation, Format('Chat opened: %d messages',
        [FStore.Count(AChats.Key)]), AChats.Key);
  except
    on E: Exception do
      ChatFailed('Chat not opened', E, AChats.Key);
  end;
end;

function THelpChatEngine.OpenChat(const AId: string): Boolean;
begin
  Result := OpenChat(ChatsOf(FConversationKey), AId);
end;

function THelpChatEngine.DeleteChat(const AChats: THelpChatChats; const AId: string): Boolean;
var
  LCurrent: Boolean;
begin
  Result := False;
  if not AChats.Available then
    Exit;
  try
    Result := AChats.History.Delete(AChats.Profile, AChats.Key, AId, LCurrent);
    if Result and LCurrent then
      Clear(AChats.Key);
    if Result then
      FSettings.Log(llInfo, lsInfo, lcConversation, 'Chat deleted', AChats.Key);
  except
    on E: Exception do
      ChatFailed('Chat not deleted', E, AChats.Key);
  end;
end;

function THelpChatEngine.DeleteChat(const AId: string): Boolean;
begin
  Result := DeleteChat(ChatsOf(FConversationKey), AId);
end;

function THelpChatEngine.PinChat(const AChats: THelpChatChats; const AId: string;
  const APinned: Boolean): Boolean;
begin
  Result := False;
  if not AChats.Available then
    Exit;
  try
    Result := AChats.History.Pin(AChats.Profile, AChats.Key, AId, APinned);
  except
    on E: Exception do
      ChatFailed('Chat not pinned', E, AChats.Key);
  end;
end;

function THelpChatEngine.PinChat(const AId: string; const APinned: Boolean): Boolean;
begin
  Result := PinChat(ChatsOf(FConversationKey), AId, APinned);
end;

function THelpChatEngine.RenameChat(const AChats: THelpChatChats; const AId,
  AName: string): Boolean;
var
  LJson, LNewId: string;
begin
  Result := False;
  if not AChats.Available or (Trim(AName) = '') then
    Exit;
  SaveChat(AChats);
  try
    if Assigned(FStore) then
      LJson := FStore.ToJSON(AChats.Key)
    else
      LJson := '';
    Result := AChats.History.Rename(AChats.Profile, AChats.Key, AId, AName, LJson, LNewId);
    if Result then
      FSettings.Log(llInfo, lsInfo, lcConversation, 'Chat renamed: ' + LNewId, AChats.Key);
  except
    on E: Exception do
      ChatFailed('Chat not renamed', E, AChats.Key);
  end;
end;

function THelpChatEngine.RenameChat(const AName: string): Boolean;
begin
  Result := RenameChat(ChatsOf(FConversationKey), '', AName);
end;

function THelpChatEngine.ChatTitle(const AChats: THelpChatChats): string;
var
  LInfo: THelpChatChatInfo;
  LMessage: THelpChatMessage;
begin
  Result := '';
  if not AChats.Available then
    Exit;
  try
    if AChats.History.Find(AChats.Profile, AChats.Key,
       AChats.History.CurrentId(AChats.Profile, AChats.Key), LInfo) then
      Exit(LInfo.Title);
  except
    on E: Exception do
      ChatFailed('Chat history not read', E, AChats.Key);
  end;
  // Not kept yet: the title it will get.
  for LMessage in Messages(AChats.Key) do
    if LMessage.Role = hcrUser then
      Exit(THelpChatChatHistory.TitleOf(LMessage.Content));
end;

function THelpChatEngine.ChatTitle: string;
begin
  Result := ChatTitle(ChatsOf(FConversationKey));
end;

procedure THelpChatEngine.RestoreChat(const AChats: THelpChatChats;
  const AFormer: IHelpChatStorage);
var
  LId, LText: string;
begin
  if not AChats.Available or not Assigned(FStore) then
    Exit;
  try
    LId := AChats.History.CurrentId(AChats.Profile, AChats.Key);
    if LId <> '' then
    begin
      LText := AChats.History.ReadChat(AChats.Profile, AChats.Key, LId);
      // Too old, or gone: it stays in the history, and a new chat starts.
      if (LText = '') or not FStore.FromJSON(AChats.Key, LText,
         FSettings.ConversationMaxAgeDays) then
        AChats.History.StartNew(AChats.Profile, AChats.Key)
      else
        FSettings.Log(llDetail, lsInfo, lcConversation, Format('Chat restored: ' +
          '%d messages', [FStore.Count(AChats.Key)]), AChats.Key);
    end
    else if Assigned(AFormer) and not AChats.History.HasChats(AChats.Profile, AChats.Key) then
    begin
      // The first start with a history: the conversation of before becomes
      // its first chat, and is not read again from where it was.
      LText := HelpChatStorageReadText(AFormer, hskConversation, AChats.Profile, AChats.Key);
      if (LText <> '') and FStore.FromJSON(AChats.Key, LText, FSettings.ConversationMaxAgeDays) and
         AChats.History.Save(AChats.Profile, AChats.Key, FStore.ToJSON(AChats.Key),
           AChats.MaxChats) then
      begin
        AFormer.Delete(hskConversation, AChats.Profile, AChats.Key);
        FSettings.Log(llInfo, lsInfo, lcConversation,
          'The conversation of before is now the first chat of the history', AChats.Key);
      end;
    end;
  except
    on E: Exception do
      ChatFailed('Chat not restored', E, AChats.Key);
  end;
end;

function THelpChatEngine.LoadState(const AName: string): string;
var
  LValue: TJSONValue;
  LText: string;
begin
  Result := '';
  LText := HelpChatStorageReadText(StorageFor(hskState), hskState, FSettings.Profile, '');
  if LText = '' then
    Exit;
  try
    LValue := TJSONObject.ParseJSONValue(LText);
    try
      if LValue is TJSONObject then
        Result := TJSONObject(LValue).GetValue<string>(AName, '');
    finally
      LValue.Free;
    end;
  except
    // A damaged state file is not worth an error at start: the configuration decides.
    Result := '';
  end;
end;

procedure THelpChatEngine.SaveState;
var
  LRoot: TJSONObject;
begin
  if not FSettings.PersistConversation then
    Exit;
  LRoot := TJSONObject.Create;
  try
    // Both choices of the user, always together: writing one must not lose
    // the other - and only what the user chose, never what happens to be in use.
    if FChosenModel <> '' then
      LRoot.AddPair('Model', FChosenModel);
    if FChosenLanguage <> '' then
      LRoot.AddPair('Language', FChosenLanguage);
    try
      StorageFor(hskState).Write(hskState, FSettings.Profile, '', HelpChatJsonFormat(LRoot));
    except
      // A read-only profile must not break the switch: it is just not remembered.
    end;
  finally
    LRoot.Free;
  end;
end;

procedure THelpChatEngine.ApplyModelState;
var
  LName: string;
  I: Integer;
begin
  if FSettings.Models.Count = 0 then
    Exit;
  LName := '';
  if FSettings.PersistConversation then
    LName := LoadState('Model');
  // The remembered one, if it is still in the list; else what the configuration names.
  if (LName <> '') and FSettings.ApplyModel(LName) then
  begin
    FChosenModel := FSettings.ActiveModelName;
    FSettings.Log(llDetail, lsInfo, lcEngine, 'Model at start: ' + LName +
      ', the one the user picked last time');
  end
  else
  begin
    FSettings.ApplyModel(FSettings.ActiveModelName);
    FSettings.Log(llDetail, lsInfo, lcEngine, 'Model at start: ' +
      FSettings.ActiveModelName + ', the one of the configuration');
  end;
  // Never start on a model that cannot answer when one of the list can: the
  // first that is configured takes its place, and nothing is remembered -
  // once its key is there, the one named comes back at the next start. With
  // none configured, the one named stays, and its first answer says what is
  // missing.
  if HelpChatModelIsConfigured(FSettings, FSettings.ActiveModelName) then
    Exit;
  LName := FSettings.ActiveModelName;
  for I := 0 to FSettings.Models.Count - 1 do
    if HelpChatModelIsConfigured(FSettings, FSettings.Models[I].Name) then
    begin
      FSettings.ApplyModel(FSettings.Models[I].Name);
      FSettings.Log(llInfo, lsWarning, lcConfig, Format('Model %s cannot answer ' +
        '(not configured): %s is used instead', [LName, FSettings.Models[I].Name]));
      Exit;
    end;
  FSettings.Log(llInfo, lsWarning, lcConfig, Format('Model %s cannot answer ' +
    '(not configured), and no other model of the list can', [LName]));
end;

function THelpChatEngine.Models: TArray<THelpChatModelInfo>;
var
  LAll: TArray<THelpChatModelInfo>;
  LInfo: THelpChatModelInfo;
  LCount: Integer;
begin
  LAll := FSettings.ResolveModels;
  SetLength(Result, Length(LAll));
  LCount := 0;
  for LInfo in LAll do
  begin
    // Offered only when it could answer: a model of the catalogue whose
    // service has no key (for openai, no key unless the endpoint is on this
    // machine or a private network) is not a choice, it is an error waiting for the first
    // question. The one in use stays, whatever it lacks: the panel must
    // show what is answering. The configuration check lists them all.
    if (FSettings.Models.Count > 0) and not LInfo.Active and
       not HelpChatModelIsConfigured(FSettings, LInfo.Name) then
      Continue;
    Result[LCount] := LInfo;
    // An icon named in the configuration must exist; otherwise the model,
    // the endpoint and the provider say which one it is.
    if not HelpChatProviderIconExists(Result[LCount].Icon) then
      Result[LCount].Icon := HelpChatProviderIconFor(Result[LCount].Model,
        Result[LCount].BaseUrl, Result[LCount].Provider);
    Inc(LCount);
  end;
  SetLength(Result, LCount);
end;

function THelpChatEngine.ActiveModelInfo: THelpChatModelInfo;
var
  LList: TArray<THelpChatModelInfo>;
  I: Integer;
begin
  LList := Models;
  for I := 0 to High(LList) do
    if LList[I].Active then
      Exit(LList[I]);
  if Length(LList) > 0 then
    Result := LList[0]
  else
    Result := Default(THelpChatModelInfo);
end;

function THelpChatEngine.SelectModel(const AName: string): Boolean;
var
  LPrevious: string;
begin
  LPrevious := FSettings.ActiveModelName;
  Result := FSettings.ApplyModel(AName);
  if not Result then
  begin
    FSettings.Log(llDetail, lsWarning, lcEngine, 'Model not switched: no model named ' + AName);
    Exit;
  end;
  FSettings.Log(llInfo, lsInfo, lcEngine, Format('Model switched from %s to %s',
    [LPrevious, FSettings.ActiveModelName]));
  if Assigned(FDocIndex) then
  begin
    FDocIndex.ExcerptMaxChars := FSettings.ActiveModel.GroundingMaxChars;
    FDocIndex.ExcerptWindow := FSettings.ActiveModel.GroundingExcerptWindow;
  end;
  FChosenModel := FSettings.ActiveModelName;
  SaveState;
end;

function THelpChatEngine.CanSelectModel: Boolean;
begin
  Result := FSettings.Models.Count > 1;
end;

procedure THelpChatEngine.ApplyLanguageState;
var
  LLanguage: THelpChatLanguage;
begin
  if not FSettings.PersistConversation then
    Exit;
  // The remembered one, if it is still offered; else what the configuration says.
  if HelpChatLanguageFromCode(LoadState('Language'), LLanguage) and
     (LLanguage in FSettings.Languages * HELPCHAT_ALL_LANGUAGES) then
  begin
    FSettings.Language := LLanguage;
    FChosenLanguage := HelpChatLanguageCode(LLanguage);
  end;
end;

function THelpChatEngine.Languages: TArray<THelpChatLanguage>;
begin
  Result := HelpChatLanguageList(FSettings.Languages);
end;

function THelpChatEngine.ActiveLanguage: THelpChatLanguage;
begin
  // What every text this engine writes outside a reply is in (the page, a
  // command, the title of a PDF, the reason an attachment was refused):
  // never Settings.Language as it is, which may be hclAuto and would then
  // resolve to the default of the process - the language of whichever
  // engine started last, with several assistants.
  Result := FSettings.ResolveLanguage;
end;

function THelpChatEngine.SelectLanguage(const ALanguage: THelpChatLanguage): Boolean;
var
  LPrevious: THelpChatLanguage;
begin
  Result := ALanguage in FSettings.Languages * HELPCHAT_ALL_LANGUAGES;
  if not Result then
  begin
    FSettings.Log(llDetail, lsWarning, lcEngine, 'Language not switched: ' +
      HelpChatLanguageCode(ALanguage) + ' is not offered');
    Exit;
  end;
  LPrevious := FSettings.ResolveLanguage;
  FSettings.Log(llInfo, lsInfo, lcEngine, Format('Language switched from %s to %s',
    [HelpChatLanguageCode(LPrevious), HelpChatLanguageCode(ALanguage)]));
  // Written on the settings, not kept aside: every reader of the language
  // (the snapshot of a request, the strings of a dialog, the page) reads it
  // there. A reply being produced keeps the snapshot it started with.
  FSettings.Language := ALanguage;
  HelpChatDefaultLanguage := ALanguage;
  FChosenLanguage := HelpChatLanguageCode(ALanguage);
  SaveState;
end;

function THelpChatEngine.CanSelectLanguage: Boolean;
begin
  Result := Length(Languages) > 1;
end;

function THelpChatEngine.Greeting: string;
begin
  Result := FSettings.ResolveGreeting;
end;

function THelpChatEngine.ContextQuestion(const AContext: THelpChatContext): string;
begin
  Result := HelpChatMsgFmt(hcmContextQuestion, [AContext.DisplayName], ActiveLanguage);
end;

function THelpChatEngine.RenderHistoryHtml: string;
begin
  Result := RenderHistoryHtml(FConversationKey);
end;

function THelpChatEngine.RenderDocPage(const APage: string; out ADoc: THelpChatRenderedDoc): Boolean;
begin
  ADoc := Default(THelpChatRenderedDoc);
  Result := Assigned(FDocPages) and FDocPages.Render(APage, FDocPageFilter, ADoc);
end;

function THelpChatEngine.RenderHistoryHtml(const AKey: string): string;
var
  LMessages: TArray<THelpChatMessage>;
begin
  if Assigned(FStore) then
    LMessages := FStore.GetMessages(AKey)
  else
    LMessages := nil;
  Result := HelpChatRenderHistory(LMessages, Greeting);
end;

function THelpChatEngine.RenderMessageHtml(const AId: string): string;
begin
  Result := RenderMessageHtml(FConversationKey, AId);
end;

function THelpChatEngine.RenderMessageHtml(const AKey, AId: string): string;
var
  LMessage: THelpChatMessage;
begin
  if Assigned(FStore) and FStore.TryGetMessage(AKey, AId, LMessage) then
    Result := HelpChatRenderBubble(LMessage)
  else
    Result := '';
end;

procedure THelpChatEngine.SaveConversation;
begin
  if FChatsOn and Assigned(FStore) then
  begin
    SaveChat(ChatsOf(FConversationKey));
    Exit;
  end;
  if FSettings.PersistConversation and Assigned(FStore) then
    try
      WriteConversation(FConversationKey);
    except
      // Persistence is best-effort: a read-only folder must not break the chat.
      on E: Exception do
        FSettings.Log(llInfo, lsWarning, lcConversation, 'Conversation not saved: ' +
          E.Message, FConversationKey);
    end;
end;

function THelpChatEngine.LoadConversation: Boolean;
var
  LText: string;
begin
  Result := False;
  if not Assigned(FStore) then
    Exit;
  LText := HelpChatStorageReadText(StorageFor(hskConversation), hskConversation,
    FSettings.Profile, FConversationKey);
  try
    Result := (LText <> '') and FStore.FromJSON(FConversationKey, LText,
      FSettings.ConversationMaxAgeDays);
  except
    Result := False;
  end;
  if Result then
    FSettings.Log(llDetail, lsInfo, lcConversation, Format('Conversation loaded: ' +
      '%d messages', [FStore.Count(FConversationKey)]), FConversationKey);
end;

{ THelpChatEngines }

type
  /// <summary>The engine of one profile, and who holds it. An entry outlives
  /// its engine: the settings of a reply in flight carry its Decrypt as their
  /// secret handler, and a worker may still be running when the last
  /// assistant goes, so the entries live as long as the process.</summary>
  TSharedEngine = class
  strict private
    FHolders: TList<TObject>;
    FHolderSettings: TList<THelpChatSettings>;
  public
    Key: string;
    Engine: THelpChatEngine;
    constructor Create(const AKey: string);
    destructor Destroy; override;
    procedure AddHolder(const AHolder: TObject; const ASettings: THelpChatSettings);
    /// <summary>Returns how many holders are left.</summary>
    function RemoveHolder(const AHolder: TObject): Integer;
    function HolderCount: Integer;
    procedure Decrypt(Sender: TObject; const AName, AValue: string;
      var AResult: string; var AHandled: Boolean);
    procedure BuildPrompt(Sender: TObject; const AContext: THelpChatContext;
      const ALanguage: THelpChatLanguage; var APrompt: string);
    procedure SearchDocs(Sender: TObject; const AIndex: THelpChatDocIndex;
      const AQuery, AHint: string; const AMaxPages: Integer;
      var APages: TArray<THelpChatDocPage>);
    procedure Log(Sender: TObject; const AEntry: THelpChatLogEntry);
  end;

var
  GSharedLock: TCriticalSection;
  GShared: TObjectList<TSharedEngine>;

constructor TSharedEngine.Create(const AKey: string);
begin
  inherited Create;
  Key := AKey;
  FHolders := TList<TObject>.Create;
  FHolderSettings := TList<THelpChatSettings>.Create;
end;

destructor TSharedEngine.Destroy;
begin
  FHolderSettings.Free;
  FHolders.Free;
  inherited;
end;

procedure TSharedEngine.AddHolder(const AHolder: TObject; const ASettings: THelpChatSettings);
begin
  if FHolders.IndexOf(AHolder) >= 0 then
    Exit;
  FHolders.Add(AHolder);
  FHolderSettings.Add(ASettings);
end;

function TSharedEngine.RemoveHolder(const AHolder: TObject): Integer;
var
  LIndex: Integer;
begin
  LIndex := FHolders.IndexOf(AHolder);
  if LIndex >= 0 then
  begin
    FHolders.Delete(LIndex);
    FHolderSettings.Delete(LIndex);
  end;
  Result := FHolders.Count;
end;

function TSharedEngine.HolderCount: Integer;
begin
  Result := FHolders.Count;
end;

procedure TSharedEngine.Decrypt(Sender: TObject; const AName, AValue: string;
  var AResult: string; var AHandled: Boolean);
var
  LSettings: THelpChatSettings;
  LSender: TObject;
begin
  // The handler of an assistant still holding the engine, asked as if the
  // secret were its own; none left, the value stays as it is.
  GSharedLock.Enter;
  try
    for LSettings in FHolderSettings do
      if Assigned(LSettings.OnDecryptSecret) then
      begin
        LSender := LSettings.SecretSender;
        if LSender = nil then
          LSender := LSettings;
        LSettings.OnDecryptSecret(LSender, AName, AValue, AResult, AHandled);
        Exit;
      end;
  finally
    GSharedLock.Leave;
  end;
end;

function FindShared(const AKey: string): TSharedEngine;
var
  LEntry: TSharedEngine;
begin
  for LEntry in GShared do
    if LEntry.Key = AKey then
      Exit(LEntry);
  Result := nil;
end;

function FindSharedOf(const AEngine: THelpChatEngine): TSharedEngine;
var
  LEntry: TSharedEngine;
begin
  for LEntry in GShared do
    if Assigned(AEngine) and (LEntry.Engine = AEngine) then
      Exit(LEntry);
  Result := nil;
end;

procedure TSharedEngine.BuildPrompt(Sender: TObject; const AContext: THelpChatContext;
  const ALanguage: THelpChatLanguage; var APrompt: string);
var
  LSettings: THelpChatSettings;
  LSender: TObject;
begin
  // As for the secrets: the handler of an assistant still holding the engine.
  GSharedLock.Enter;
  try
    for LSettings in FHolderSettings do
      if Assigned(LSettings.OnBuildSystemPrompt) then
      begin
        LSender := LSettings.PromptSender;
        if LSender = nil then
          LSender := LSettings;
        LSettings.OnBuildSystemPrompt(LSender, AContext, ALanguage, APrompt);
        Exit;
      end;
  finally
    GSharedLock.Leave;
  end;
end;

procedure TSharedEngine.SearchDocs(Sender: TObject; const AIndex: THelpChatDocIndex;
  const AQuery, AHint: string; const AMaxPages: Integer;
  var APages: TArray<THelpChatDocPage>);
var
  LSettings: THelpChatSettings;
  LSender: TObject;
begin
  // As for the prompt: the handler of an assistant still holding the engine.
  GSharedLock.Enter;
  try
    for LSettings in FHolderSettings do
      if Assigned(LSettings.OnSearchDocs) then
      begin
        LSender := LSettings.SearchSender;
        if LSender = nil then
          LSender := LSettings;
        LSettings.OnSearchDocs(LSender, AIndex, AQuery, AHint, AMaxPages, APages);
        Exit;
      end;
  finally
    GSharedLock.Leave;
  end;
end;

procedure TSharedEngine.Log(Sender: TObject; const AEntry: THelpChatLogEntry);
var
  LSettings: THelpChatSettings;
  LHandler: THelpChatLogEvent;
  LSender: TObject;
begin
  // The handler of the first assistant still holding the engine: one
  // conversation per profile, so every entry reaches the application once,
  // whichever window asked. Called outside the lock: a handler may take its
  // time, and nothing logs while holding it.
  LHandler := nil;
  LSender := nil;
  GSharedLock.Enter;
  try
    for LSettings in FHolderSettings do
      if Assigned(LSettings.OnLog) then
      begin
        LHandler := LSettings.OnLog;
        LSender := LSettings.LogSender;
        if LSender = nil then
          LSender := LSettings;
        Break;
      end;
  finally
    GSharedLock.Leave;
  end;
  if Assigned(LHandler) then
    LHandler(LSender, AEntry);
end;

class function THelpChatEngines.Acquire(const AHolder: TObject;
  const ASettings: THelpChatSettings): THelpChatEngine;
var
  LKey: string;
  LEntry: TSharedEngine;
  LSettings: THelpChatSettings;
begin
  LKey := LowerCase(Trim(ASettings.Profile));
  GSharedLock.Enter;
  try
    LEntry := FindShared(LKey);
    if LEntry = nil then
    begin
      LEntry := TSharedEngine.Create(LKey);
      GShared.Add(LEntry);
    end;
    if LEntry.Engine = nil then
    begin
      LSettings := THelpChatSettings.Create;
      LSettings.Assign(ASettings);
      LSettings.SetSecretHandler(LEntry.Decrypt, nil);
      LSettings.SetPromptHandler(LEntry.BuildPrompt, nil);
      LSettings.SetSearchHandler(LEntry.SearchDocs, nil);
      LSettings.SetLogHandler(LEntry.Log, nil);
      LEntry.Engine := THelpChatEngine.Create(LSettings, True);
    end;
    LEntry.AddHolder(AHolder, ASettings);
    Result := LEntry.Engine;
  finally
    GSharedLock.Leave;
  end;
end;

class procedure THelpChatEngines.Release(const AHolder: TObject; var AEngine: THelpChatEngine);
var
  LEntry: TSharedEngine;
  LFree: THelpChatEngine;
begin
  if AEngine = nil then
    Exit;
  LFree := nil;
  GSharedLock.Enter;
  try
    LEntry := FindSharedOf(AEngine);
    if LEntry = nil then
      // Not one of ours: whoever created it frees it.
      LFree := AEngine
    else if LEntry.RemoveHolder(AHolder) = 0 then
    begin
      LFree := LEntry.Engine;
      LEntry.Engine := nil;
    end;
  finally
    GSharedLock.Leave;
  end;
  AEngine := nil;
  // Outside the lock: stopping waits for the workers, and a worker may be
  // asking the secret handler, which takes the lock.
  LFree.Free;
end;

class function THelpChatEngines.HolderCount(const AEngine: THelpChatEngine): Integer;
var
  LEntry: TSharedEngine;
begin
  GSharedLock.Enter;
  try
    LEntry := FindSharedOf(AEngine);
    if Assigned(LEntry) then
      Result := LEntry.HolderCount
    else
      Result := 0;
  finally
    GSharedLock.Leave;
  end;
end;

initialization
  GSharedLock := TCriticalSection.Create;
  GShared := TObjectList<TSharedEngine>.Create(True);

finalization
  FreeAndNil(GShared);
  FreeAndNil(GSharedLock);

end.
