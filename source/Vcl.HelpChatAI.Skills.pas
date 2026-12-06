{******************************************************************************}
{                                                                              }
{       HelpChat: an in-app AI Help Chat component for Delphi (VCL and FMX)    }
{       The VCL screen of the skills: the form the user is on, its fields,     }
{       buttons, lists and pages, seen through the controls of the VCL.        }
{                                                                              }
{       Copyright (c) 2026 (Ethea S.r.l.)                                      }
{       Author: Carlo Barazzetta                                               }
{                                                                              }
{       https://github.com/EtheaDev/Delphi-HelpChatAI                          }
{                                                                              }
{       Licensed under the Apache License, Version 2.0                         }
{       you may not use this file except in compliance with the License.       }
{       You may obtain a copy of the License at                                }
{                                                                              }
{       http://www.apache.org/licenses/LICENSE-2.0                             }
{                                                                              }
{       Unless required by applicable law or agreed to in writing, software    }
{       distributed under the License is distributed on an "AS IS" BASIS,      }
{       WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.}
{       See the License for the specific language governing permissions and    }
{       limitations under the License.                                         }
{                                                                              }
{******************************************************************************}
/// <summary>
///  The four screen skills - <c>forms</c>, <c>commands</c>, <c>records</c>,
///  <c>pages</c> - are written once, in <c>HelpChatAI.Skills.Screen</c>; this
///  unit gives them the VCL screen (registered as a screen provider, and
///  linked by <c>Vcl.HelpChatAI</c>, so naming them in <c>Settings.Skills</c>
///  is enough).
///  The screen is the form the user is working on (<see cref="HelpChatVclWorkingForm" />:
///  the active one, else the one active last, never the window of the chat;
///  its active MDI child for an MDI form), and it holds what the user sees:
///  the controls that are visible and enabled, in tab order, outside the
///  chat. A field is a control bound to a field by LiveBindings
///  (<c>TLinkControlToField</c>: the value goes through the <c>TField</c> of
///  its <c>TBindSourceDB</c>; <c>TLinkFillControlToField</c> makes it a lookup),
///  or a control an adapter accepts (<see cref="THelpChatVclFieldAdapter" />):
///  any data-aware control (a published <c>DataSource</c> and
///  <c>DataField</c>: the value goes through the <c>TField</c>), edits,
///  memos, combo boxes, check boxes, radio groups and buttons, date pickers.
///  The bindings are read through RTTI, by the names of their classes, the
///  way FireMonkey reads them (<c>HelpChatScanBindings</c>): a grid or a list
///  a link fills with a data set is a list, a <c>TBindNavigator</c> is a
///  navigator.
///  Its id is the name of the control; its caption the label whose
///  <c>FocusControl</c> it is, else its own caption, the display label of its
///  field, the nearest label on its left or above it, its text hint; its
///  description the hint. An application teaches the skills a control of its
///  own with <see cref="RegisterHelpChatVclFieldAdapter" />, a button or a
///  navigator of its own with <see cref="RegisterHelpChatVclCommandAdapter" />,
///  and corrects what
///  they see with the events of <see cref="HelpChatVclSkills" />.
/// </summary>
unit Vcl.HelpChatAI.Skills;

interface

uses
  System.SysUtils, System.Classes, System.JSON, System.Generics.Collections,
  Vcl.Controls, Vcl.Forms, Data.DB,
  HelpChatAI.Actions, HelpChatAI.Skills, HelpChatAI.Skills.Screen;

type
  THelpChatVclField = class;
  THelpChatVclCommand = class;

  /// <summary>
  ///  What a kind of control is to the skills: whether it is a field, how it
  ///  is described, how its value is read and written. Class methods only;
  ///  the built-in ones cover the controls of the VCL, an application
  ///  registers one for a control of its own (a third-party edit, say) with
  ///  <see cref="RegisterHelpChatVclFieldAdapter" />. The adapters registered
  ///  last are asked first. A field whose adapter sets <c>Field</c> is read
  ///  and written through it, by the library.
  /// </summary>
  THelpChatVclFieldAdapter = class abstract
  public
    /// <summary>True when the control is a field of this kind.</summary>
    class function Accepts(const AControl: TControl): Boolean; virtual; abstract;
    /// <summary>Fills <c>Kind</c>, the choices, the flags, and
    /// <c>OwnCaption</c> when the control carries its caption (a check box).
    /// The caption, the hint and the value are found by the skills.</summary>
    class procedure Describe(const AField: THelpChatVclField); virtual; abstract;
    /// <summary>The value of a plain control as text (dates ISO, numbers with
    /// a point), empty when the field is.</summary>
    class function ReadValue(const AField: THelpChatVclField): string; virtual;
    /// <summary>Writes the value of a plain control; empty when done, else
    /// why not, in one sentence for the model. <c>AShown</c> is what was
    /// written. An empty text clears the field.</summary>
    class function WriteValue(const AField: THelpChatVclField; const AText: string;
      out AShown: string): string; virtual;
  end;

  THelpChatVclFieldAdapterClass = class of THelpChatVclFieldAdapter;

  /// <summary>One field of the form, with the control behind it.</summary>
  THelpChatVclField = class(THelpChatDataField)
  public
    /// <summary>The control of the field.</summary>
    Control: TControl;
    /// <summary>The radio buttons of a group, which are one field.</summary>
    Controls: TArray<TControl>;
    /// <summary>The adapter that accepted the control: what reads and writes
    /// it.</summary>
    Adapter: THelpChatVclFieldAdapterClass;
    /// <summary>The caption the control carries itself.</summary>
    OwnCaption: string;
    /// <summary>The text hint of an edit: the last resort of a caption.</summary>
    Placeholder: string;
    /// <summary>Data-aware: the source of the control.</summary>
    DataSource: TDataSource;
    /// <summary>The LiveBindings link that binds the control, if any: the
    /// field is then read and written through its <c>TField</c>, and
    /// <c>Adapter</c> is nil.</summary>
    Link: TComponent;
    function ReadValue: string; override;
    function WriteValue(const AText: string; out AShown: string): string; override;
    procedure Focus; override;
  end;

  /// <summary>
  ///  The adapter of every control with a published <c>DataSource</c> and
  ///  <c>DataField</c>. An adapter for a third-party data-aware control
  ///  descends from it, narrows <c>Accepts</c> to its class, calls
  ///  <c>inherited Describe</c> and then adds what its control knows (a
  ///  lookup, the choices). Registered last, an adapter is asked first: one
  ///  that does not narrow <c>Accepts</c> takes every data-aware control.
  /// </summary>
  THelpChatVclDataAwareAdapter = class(THelpChatVclFieldAdapter)
  public
    /// <summary>True when the control has a published DataSource whose data
    /// set holds the field named by its DataField.</summary>
    class function Accepts(const AControl: TControl): Boolean; override;
    /// <summary>Describes the field behind the control: its data set field,
    /// lookup, choices and read-only flag.</summary>
    class procedure Describe(const AField: THelpChatVclField); override;
  end;

  /// <summary>What a button of a navigator does to its record: what the
  /// skills need to know to keep it from posting. <c>hnkMove</c> goes to
  /// another record (first, prior, next, last); <c>hnkOther</c> is none of
  /// the others.</summary>
  THelpChatNavigateKind = (hnkOther, hnkMove, hnkInsert, hnkEdit, hnkDelete,
    hnkPost, hnkCancel, hnkRefresh, hnkApplyUpdates, hnkCancelUpdates);

  /// <summary>
  ///  One button of a navigator, as its adapter describes it
  ///  (<see cref="THelpChatVclCommandAdapter.NavigatorButtons" />). The skills
  ///  leave out the ones that are hidden or disabled, the ones that move,
  ///  insert or reload while the record is being edited, and offer a post or
  ///  an apply only when <c>OnCommand</c> accepts it. Fill it with
  ///  <see cref="Create" />, which sets the defaults.
  /// </summary>
  THelpChatNavigatorButton = record
    /// <summary>The button: what is shown, enabled, and clicked.</summary>
    Control: TControl;
    /// <summary>"first", "post"...: the id of the command is
    /// <c>&lt;navigator&gt;.&lt;name&gt;</c>.</summary>
    Name: string;
    /// <summary>What the button does to the record.</summary>
    Kind: THelpChatNavigateKind;
    /// <summary>What the user reads when the button has no hint (the short
    /// hint wins); empty = the name.</summary>
    Caption: string;
    /// <summary>The <c>TNavigateBtn</c> of a button of a <c>TDBNavigator</c>,
    /// which <c>THelpChatVclCommand.NavigatorButton</c> receives: the command
    /// then names the navigator as its <c>Control</c>, as it always did. -1
    /// for any other navigator (the default).</summary>
    NavigatorButton: Integer;
    /// <summary>A button with no caption of its own and no
    /// <c>TNavigateBtn</c>.</summary>
    class function Create(const AControl: TControl; const AName: string;
      const AKind: THelpChatNavigateKind): THelpChatNavigatorButton; static;
  end;

  /// <summary>
  ///  What a kind of control is to the <c>commands</c> skill: a button the
  ///  assistant may press, a navigator whose buttons it may press, or nothing.
  ///  Class methods only; the built-in ones cover <c>TDBNavigator</c>, the
  ///  navigator of the LiveBindings and the buttons of the VCL
  ///  (<c>TCustomButton</c>, <c>TSpeedButton</c>, <c>TToolButton</c>), and an
  ///  application registers one for a control of its own (a third-party
  ///  button or navigator) with <see cref="RegisterHelpChatVclCommandAdapter" />.
  ///  The adapters registered last are asked first. What the skills decide
  ///  stays theirs whatever the adapter: visible and enabled, inside the chat
  ///  or not, the actions that move while editing, the saves, unique ids.
  /// </summary>
  THelpChatVclCommandAdapter = class abstract
  public
    /// <summary>True when the control is a button or a navigator of this
    /// kind.</summary>
    class function Accepts(const AControl: TControl): Boolean; virtual; abstract;
    /// <summary>A plain button: fills <c>Caption</c>, <c>Hint</c>,
    /// <c>ShortCut</c> and <c>IsSave</c> (<c>Id</c> arrives as the name of
    /// the control, or "button"). The default is what the skills do for a
    /// button of the VCL: its caption, else its hint, the caption of its
    /// action, its name; a save when its <c>ModalResult</c> (a published one
    /// too, read through RTTI) is OK, Yes, All or Yes to all, or its caption
    /// or name says save. The skills add the saves of its action.</summary>
    class procedure Describe(const ACommand: THelpChatVclCommand); virtual;
    /// <summary>True when the control is a navigator: its buttons are then
    /// the commands, and the controls inside it are not looked at. The
    /// default asks <see cref="NavigatorButtons" /> whether it returns
    /// any.</summary>
    class function IsNavigator(const AControl: TControl): Boolean; virtual;
    /// <summary>The buttons of a navigator, in the order they are shown, and
    /// whether its record is being edited. The default returns none: the
    /// control is a plain button.</summary>
    class function NavigatorButtons(const AControl: TControl;
      out AEditing: Boolean): TArray<THelpChatNavigatorButton>; virtual;
    /// <summary>Presses the command: by default a click on <c>Button</c>,
    /// else on <c>Control</c>.</summary>
    class procedure Press(const ACommand: THelpChatVclCommand); virtual;
  end;

  THelpChatVclCommandAdapterClass = class of THelpChatVclCommandAdapter;

  /// <summary>One button the skills may press.</summary>
  THelpChatVclCommand = class(THelpChatSkillCommand)
  public
    /// <summary>The control that is pressed: the button, or for a button of
    /// a <c>TDBNavigator</c> the navigator.</summary>
    Control: TControl;
    /// <summary>For a button of a <c>TDBNavigator</c>: its
    /// <c>TNavigateBtn</c>, else -1.</summary>
    NavigatorButton: Integer;
    /// <summary>The adapter that found it: what presses it.</summary>
    Adapter: THelpChatVclCommandAdapterClass;
    /// <summary>For a button of a navigator: the button (the
    /// <c>Control</c> of its <see cref="THelpChatNavigatorButton" />), else
    /// nil.</summary>
    Button: TControl;
    /// <summary>For a button of a navigator: what it does to the record;
    /// <c>hnkOther</c> for a plain button.</summary>
    NavigateKind: THelpChatNavigateKind;
    /// <summary>For a command of the skill <c>menus</c>: the component bound
    /// to the action - a <c>TMenuItem</c>, a control of any class (then
    /// <c>Control</c> too) - else nil.</summary>
    Component: TComponent;
    /// <summary>For a command of the skill <c>menus</c>: the action it runs,
    /// else nil.</summary>
    Action: TBasicAction;
  end;

  /// <summary>Which control the skills work on: <c>ATarget</c> arrives as
  /// the form the user is working on, and may be replaced (a frame, a panel,
  /// another form). Sender is the assistant.</summary>
  THelpChatVclTargetEvent = procedure(Sender: TObject; var ATarget: TWinControl) of object;
  /// <summary>Every field the skills found, before the model hears of it:
  /// correct what it says (a caption, Required, a description) or set
  /// <c>AAccept</c> False to hide it.</summary>
  THelpChatVclFieldEvent = procedure(Sender: TObject; const AField: THelpChatVclField;
    var AAccept: Boolean) of object;
  /// <summary>Every button the skills found: <c>AAccept</c> arrives False
  /// for one that looks like a save, True otherwise.</summary>
  THelpChatVclCommandEvent = procedure(Sender: TObject; const ACommand: THelpChatVclCommand;
    var AAccept: Boolean) of object;
  /// <summary>Every list of records the skills found, before the model hears
  /// of it: correct its Caption and SearchFields, or set <c>AAccept</c> False
  /// to hide it. <c>AControl</c> is the grid or the navigator; nil for the
  /// record of a form that shows fields of a data set and no list of it.
  /// What comes back is checked: a nil <c>DataSet</c> drops the list, a
  /// search field of another data set is ignored, an empty Id or Caption
  /// goes back to what it was.</summary>
  THelpChatVclListEvent = procedure(Sender: TObject; const AControl: TControl;
    var AList: THelpChatDataList; var AAccept: Boolean) of object;

  /// <summary>What an application may change about the VCL skills, for the
  /// whole process (<see cref="HelpChatVclSkills" />).</summary>
  THelpChatVclSkillOptions = class
  strict private
    FOnGetTarget: THelpChatVclTargetEvent;
    FOnDescribeField: THelpChatVclFieldEvent;
    FOnCommand: THelpChatVclCommandEvent;
    FOnDescribeList: THelpChatVclListEvent;
    function GetHideFieldValues: Boolean;
    procedure SetHideFieldValues(const Value: Boolean);
  public
    /// <summary>The model is told whether a field is filled, never its
    /// value (<c>HelpChatSkillsHideFieldValues</c>, the same for every
    /// framework). A password is never read anyway.</summary>
    property HideFieldValues: Boolean read GetHideFieldValues write SetHideFieldValues;
    /// <summary>Which control the skills work on, when it is not the form
    /// the user is on.</summary>
    property OnGetTarget: THelpChatVclTargetEvent read FOnGetTarget write FOnGetTarget;
    /// <summary>Corrects or hides a field before the model hears of it.</summary>
    property OnDescribeField: THelpChatVclFieldEvent read FOnDescribeField write FOnDescribeField;
    /// <summary>Decides which buttons the assistant may press.</summary>
    property OnCommand: THelpChatVclCommandEvent read FOnCommand write FOnCommand;
    /// <summary>Corrects or hides a list of records (a grid, a navigator, the
    /// record of a form) before the model hears of it: the way to teach the
    /// skills the columns of a grid of a third party.</summary>
    property OnDescribeList: THelpChatVclListEvent read FOnDescribeList write FOnDescribeList;
  end;

/// <summary>The options of the VCL skills.</summary>
function HelpChatVclSkills: THelpChatVclSkillOptions;

/// <summary>Teaches the skills a kind of control. Asked before the ones
/// registered earlier and the built-in ones.</summary>
procedure RegisterHelpChatVclFieldAdapter(const AAdapter: THelpChatVclFieldAdapterClass);
/// <summary>Takes an adapter of the application away again.</summary>
procedure UnregisterHelpChatVclFieldAdapter(const AAdapter: THelpChatVclFieldAdapterClass);
/// <summary>Teaches the <c>commands</c> skill a button or a navigator.
/// Asked before the ones registered earlier and the built-in ones.</summary>
procedure RegisterHelpChatVclCommandAdapter(const AAdapter: THelpChatVclCommandAdapterClass);
/// <summary>Takes a command adapter of the application away again.</summary>
procedure UnregisterHelpChatVclCommandAdapter(const AAdapter: THelpChatVclCommandAdapterClass);

/// <summary>The form the user is working on: the active form, unless it is
/// the window of the chat or a dialog of the library, else the visible form
/// that was active last; the active child of an MDI form. nil when none.</summary>
function HelpChatVclWorkingForm: TCustomForm;
/// <summary>Whether a form is one the user may be working on: visible, and
/// neither the window of a chat nor a dialog of the library.</summary>
function HelpChatVclIsWorkingForm(const AForm: TCustomForm): Boolean;
/// <summary>What the skills of that assistant work on:
/// <see cref="HelpChatVclWorkingForm" />, as <c>OnGetTarget</c> may change it.</summary>
function HelpChatVclTarget(const AHost: TComponent): TWinControl;

{ What the actions do, on any control: the skills do the same through the
  screen, and so may an application that writes actions of its own or a
  test. ASender is what the events receive as Sender. }

/// <summary>The fields of a control, in tab order. The caller frees the list.</summary>
function HelpChatVclCollectFields(const ARoot: TWinControl;
  const ASender: TObject = nil): TObjectList<THelpChatVclField>;
/// <summary><c>describe_form</c>: the fields with their kind, state and -
/// unless <c>AHideValues</c> - value, and the state of their data sets.</summary>
function HelpChatVclDescribeForm(const ARoot: TWinControl; const AHideValues: Boolean;
  const ASender: TObject = nil): string;
/// <summary><c>fill_form</c>: writes the values of a JSON object into the
/// fields it names, putting the data set in edit or insert as <c>AMode</c>
/// says. Never posts. <c>ASnapshot</c> receives what the fields held before,
/// for <c>cancel_edit</c>. Raises when nothing can be written.</summary>
function HelpChatVclFillForm(const ARoot: TWinControl; const AValues: TJSONObject;
  const AMode: THelpChatFillMode; const AHideValues: Boolean;
  const ASnapshot: TDictionary<string, string> = nil; const ASender: TObject = nil): string;
/// <summary><c>cancel_edit</c>: cancels the data sets being edited and puts
/// back what <c>ASnapshot</c> remembers of the plain controls.</summary>
function HelpChatVclCancelEdit(const ARoot: TWinControl;
  const ASnapshot: TDictionary<string, string> = nil; const ASender: TObject = nil): string;
/// <summary><c>find_choice</c>: the values of a choice or lookup field that
/// match <c>AText</c>, for a list too long to be described whole.</summary>
function HelpChatVclFindChoice(const ARoot: TWinControl; const AFieldId, AText: string;
  const ASender: TObject = nil): string;
/// <summary><c>list_commands</c>: the buttons the assistant may press,
/// the saves left out.</summary>
function HelpChatVclListCommands(const ARoot: TWinControl; const ASender: TObject = nil): string;
/// <summary><c>press_command</c>: clicks the button of that id or caption;
/// with <c>AQueued</c> after the action answered, so that a modal window it
/// opens does not keep the model waiting.</summary>
function HelpChatVclPressCommand(const ARoot: TWinControl; const ACommand: string;
  const AQueued: Boolean; const ASender: TObject = nil): string;
/// <summary><c>list_menu_commands</c>: one entry per action bound - through
/// a published <c>Action</c> property, whatever the class - to a component
/// the user can reach now: an item of the main menu of the form (visible and
/// enabled up to the bar, shown with its path), a windowed control that
/// <c>CanFocus</c>, a graphic one shown and enabled. The action enabled and
/// visible after its <c>Update</c>; the saves and what moves a record being
/// edited left out, as for the buttons; <c>OnCommand</c> decides last.</summary>
function HelpChatVclListActionCommands(const ARoot: TWinControl;
  const ASender: TObject = nil): string;
/// <summary><c>run_menu_command</c>: clicks the menu item or the control of
/// that id or caption, as the user would; with <c>AQueued</c> after the
/// action answered.</summary>
function HelpChatVclRunActionCommand(const ARoot: TWinControl; const ACommand: string;
  const AQueued: Boolean; const ASender: TObject = nil): string;
/// <summary><c>count_records</c>: how many records a list holds, and its
/// filter; every list when <c>AList</c> is empty.</summary>
function HelpChatVclCountRecords(const ARoot: TWinControl; const AList: string): string;
/// <summary><c>find_record</c>: moves a list to the first record matching
/// <c>AText</c> and answers with it. Refused while the list, or a detail of
/// it, is being edited: moving would save.</summary>
function HelpChatVclFindRecord(const ARoot: TWinControl; const AText, AField, AList: string;
  const AHideValues: Boolean): string;
/// <summary><c>list_pages</c>: the pages of the form and which is shown.</summary>
function HelpChatVclPagesText(const ARoot: TWinControl): string;
/// <summary><c>show_page</c>: shows the page of that name or caption, as a
/// click on its tab would.</summary>
function HelpChatVclShowPage(const ARoot: TWinControl; const APage: string): string;

implementation

uses
  System.StrUtils, System.Math, System.TypInfo, System.Rtti, System.UITypes,
  Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.ComCtrls, Vcl.Buttons, Vcl.ActnList, Vcl.Menus,
  Vcl.DBCtrls, Vcl.DBGrids,
  Vcl.HelpChatAI, Vcl.HelpChatAI.Panel, Vcl.HelpChatAI.Bubble, Vcl.HelpChatAI.ConfirmDialog;

type
  // Protected members the skills need (the usual class cracker).
  TControlAccess = class(TControl);
  TCustomLabelAccess = class(TCustomLabel);
  TCustomEditAccess = class(TCustomEdit);
  TCustomComboBoxAccess = class(TCustomComboBox);
  TCustomCheckBoxAccess = class(TCustomCheckBox);
  TCustomRadioGroupAccess = class(TCustomRadioGroup);
  TDateTimePickerAccess = class(TDateTimePicker);
  TCustomButtonAccess = class(TCustomButton);
  TPageControlAccess = class(TPageControl);
  TCustomDBGridAccess = class(TCustomDBGrid);

  TVclScreen = class(THelpChatScreen)
  strict private
    FRoot: TWinControl;
  public
    constructor Create(const ARoot: TWinControl; const ASender: TObject);
    function Title: string; override;
    function TypeName: string; override;
    function Identity: string; override;
    function Fields: THelpChatDataFieldList; override;
    function Lists: TArray<THelpChatDataList>; override;
    function Pages: TArray<THelpChatSkillPage>; override;
    function ActivatePage(const APage: THelpChatSkillPage): string; override;
    function Commands: THelpChatSkillCommandList; override;
    procedure Press(const ACommandId: string; const AQueued: Boolean); override;
    function ActionCommands: THelpChatSkillCommandList; override;
    procedure RunActionCommand(const ACommandId: string; const AQueued: Boolean); override;
  end;

  TVclScreenProvider = class(THelpChatScreenProvider)
  public
    class function Supports(const AHost: TComponent): Boolean; override;
    class function CreateScreen(const AHost: TComponent): THelpChatScreen; override;
    class function SupportsActionCommands: Boolean; override;
  end;

const
  MSG_NO_FORM = 'No form is active: the user is not working on any screen of the application.';

var
  GOptions: THelpChatVclSkillOptions;
  GAdapters: TList<THelpChatVclFieldAdapterClass>;
  GCommandAdapters: TList<THelpChatVclCommandAdapterClass>;

{ helpers }

function HelpChatVclSkills: THelpChatVclSkillOptions;
begin
  Result := GOptions;
end;

function THelpChatVclSkillOptions.GetHideFieldValues: Boolean;
begin
  Result := HelpChatSkillsHideFieldValues;
end;

procedure THelpChatVclSkillOptions.SetHideFieldValues(const Value: Boolean);
begin
  HelpChatSkillsHideFieldValues := Value;
end;

procedure RegisterHelpChatVclFieldAdapter(const AAdapter: THelpChatVclFieldAdapterClass);
begin
  if Assigned(AAdapter) and not GAdapters.Contains(AAdapter) then
    GAdapters.Add(AAdapter);
end;

procedure UnregisterHelpChatVclFieldAdapter(const AAdapter: THelpChatVclFieldAdapterClass);
begin
  if Assigned(GAdapters) then
    GAdapters.Remove(AAdapter);
end;

function FindAdapter(const AControl: TControl): THelpChatVclFieldAdapterClass;
var
  I: Integer;
begin
  for I := GAdapters.Count - 1 downto 0 do
    if GAdapters[I].Accepts(AControl) then
      Exit(GAdapters[I]);
  Result := nil;
end;

procedure RegisterHelpChatVclCommandAdapter(const AAdapter: THelpChatVclCommandAdapterClass);
begin
  if Assigned(AAdapter) and not GCommandAdapters.Contains(AAdapter) then
    GCommandAdapters.Add(AAdapter);
end;

procedure UnregisterHelpChatVclCommandAdapter(const AAdapter: THelpChatVclCommandAdapterClass);
begin
  if Assigned(GCommandAdapters) then
    GCommandAdapters.Remove(AAdapter);
end;

function FindCommandAdapter(const AControl: TControl): THelpChatVclCommandAdapterClass;
var
  I: Integer;
begin
  for I := GCommandAdapters.Count - 1 downto 0 do
    if GCommandAdapters[I].Accepts(AControl) then
      Exit(GCommandAdapters[I]);
  Result := nil;
end;

function ControlCaption(const AControl: TControl): string;
begin
  Result := TControlAccess(AControl).Caption;
end;

function RootCaption(const ARoot: TWinControl): string;
begin
  Result := HelpChatCleanCaption(ControlCaption(ARoot));
  if Result = '' then
    Result := ARoot.Name;
end;

function IsInsideChat(const AControl: TControl): Boolean;
var
  LControl: TControl;
begin
  LControl := AControl;
  while Assigned(LControl) do
  begin
    if (LControl is TVclHelpChatAIPanel) or (LControl is TVclHelpChatAIBubble) then
      Exit(True);
    LControl := LControl.Parent;
  end;
  Result := False;
end;

// The control and every parent up to the root are enabled: a disabled panel
// disables what it holds without saying so.
function IsEnabledChain(const AControl: TControl; const ARoot: TWinControl): Boolean;
var
  LControl: TControl;
begin
  LControl := AControl;
  while Assigned(LControl) and (LControl <> ARoot) do
  begin
    if not LControl.Enabled then
      Exit(False);
    LControl := LControl.Parent;
  end;
  Result := True;
end;

// Shown on the screen: the control and every parent are visible. Not
// Showing, which the VCL does not take back from the children of a parent
// that is hidden - the controls of a tab that is no longer the active one
// stay Showing.
function IsShown(const AControl: TControl): Boolean;
var
  LControl: TControl;
begin
  LControl := AControl;
  while Assigned(LControl) do
  begin
    if not LControl.Visible then
      Exit(False);
    if LControl.Parent = nil then
      Exit((LControl is TWinControl) and TWinControl(LControl).Showing);
    LControl := LControl.Parent;
  end;
  Result := False;
end;

function HasProp(const AObject: TObject; const AName: string; const AKinds: TTypeKinds): Boolean;
begin
  Result := HelpChatHasProp(AObject, AName, AKinds);
end;

function PropBool(const AObject: TObject; const AName: string): Boolean;
begin
  Result := HasProp(AObject, AName, [tkEnumeration]) and (GetOrdProp(AObject, AName) <> 0);
end;

function PropStr(const AObject: TObject; const AName: string): string;
begin
  Result := HelpChatPropString(AObject, AName);
end;

function InheritsFromName(const AObject: TObject; const AClassName: string): Boolean;
var
  LClass: TClass;
begin
  Result := False;
  if AObject = nil then
    Exit;
  LClass := AObject.ClassType;
  while Assigned(LClass) do
  begin
    if SameText(LClass.ClassName, AClassName) then
      Exit(True);
    LClass := LClass.ClassParent;
  end;
end;

// The form (or the frame) that owns the controls under ARoot, and so the
// links that bind them.
function BindingsOwner(const ARoot: TWinControl): TComponent;
begin
  Result := ARoot;
  if not (ARoot is TCustomForm) and Assigned(ARoot.Owner) then
    Result := ARoot.Owner;
end;

function PropObj(const AObject: TObject; const AName: string): TObject;
begin
  Result := HelpChatPropObject(AObject, AName);
end;

function CleanItems(const AItems: TStrings): TArray<string>;
var
  I: Integer;
begin
  SetLength(Result, AItems.Count);
  for I := 0 to AItems.Count - 1 do
    Result[I] := HelpChatCleanCaption(AItems[I]);
end;

function RawItems(const AItems: TStrings): TArray<string>;
var
  I: Integer;
begin
  SetLength(Result, AItems.Count);
  for I := 0 to AItems.Count - 1 do
    Result[I] := AItems[I];
end;

// The items of a list with MapList (InfoPower): each is "shown<TAB>stored".
// The shown part is the choice, the stored part its value; an item with no
// tab is both, as in the lists without MapList.
procedure MappedItems(const AItems: TStrings; out AChoices, AValues: TArray<string>);
var
  I, LTab: Integer;
  LItem: string;
begin
  SetLength(AChoices, AItems.Count);
  SetLength(AValues, AItems.Count);
  for I := 0 to AItems.Count - 1 do
  begin
    LItem := AItems[I];
    LTab := Pos(#9, LItem);
    if LTab > 0 then
    begin
      AChoices[I] := HelpChatCleanCaption(Copy(LItem, 1, LTab - 1));
      AValues[I] := Copy(LItem, LTab + 1, MaxInt);
    end
    else
    begin
      AChoices[I] := HelpChatCleanCaption(LItem);
      AValues[I] := LItem;
    end;
  end;
end;

function FirstToken(const AValue: string): string;
var
  LPos: Integer;
begin
  LPos := Pos(';', AValue);
  if LPos > 0 then
    Result := Copy(AValue, 1, LPos - 1)
  else
    Result := AValue;
end;

function ChoiceIndex(const AChoices: TArray<string>; const AText: string): Integer;
var
  LIndex: Integer;
begin
  Result := HelpChatMatchChoice(AChoices, AText);
  if (Result < 0) and TryStrToInt(Trim(AText), LIndex) and (LIndex >= 0) and
    (LIndex <= High(AChoices)) then
    Result := LIndex;
end;

function NotAllowed(const AField: THelpChatVclField; const AText: string): string;
begin
  Result := Format('"%s" is not allowed: %s', [AText, AField.TypeText]);
end;

{ THelpChatVclFieldAdapter }

class function THelpChatVclFieldAdapter.ReadValue(const AField: THelpChatVclField): string;
begin
  Result := AField.ReadDataValue;
end;

class function THelpChatVclFieldAdapter.WriteValue(const AField: THelpChatVclField;
  const AText: string; out AShown: string): string;
begin
  Result := AField.WriteDataValue(AText, AShown);
end;

{ THelpChatVclField }

function THelpChatVclField.ReadValue: string;
begin
  if Assigned(Field) then
    Result := ReadDataValue
  else
    Result := Adapter.ReadValue(Self);
end;

function THelpChatVclField.WriteValue(const AText: string; out AShown: string): string;
begin
  if Assigned(Field) then
    Result := WriteDataValue(AText, AShown)
  else
    Result := Adapter.WriteValue(Self, AText, AShown);
end;

procedure THelpChatVclField.Focus;
var
  LForm: TCustomForm;
begin
  // The active control of the form, which it gets back when the user
  // returns to it: the chat in its own window keeps the focus. A chat that
  // is a control of this same form does lose it.
  if (Control is TWinControl) and TWinControl(Control).CanFocus then
  begin
    LForm := GetParentForm(Control);
    if Assigned(LForm) then
      LForm.ActiveControl := TWinControl(Control);
  end;
end;

type
  TEditAdapter = class(THelpChatVclFieldAdapter)
  public
    class function Accepts(const AControl: TControl): Boolean; override;
    class procedure Describe(const AField: THelpChatVclField); override;
    class function ReadValue(const AField: THelpChatVclField): string; override;
    class function WriteValue(const AField: THelpChatVclField; const AText: string;
      out AShown: string): string; override;
  end;

  TComboAdapter = class(THelpChatVclFieldAdapter)
  public
    class function Accepts(const AControl: TControl): Boolean; override;
    class procedure Describe(const AField: THelpChatVclField); override;
    class function ReadValue(const AField: THelpChatVclField): string; override;
    class function WriteValue(const AField: THelpChatVclField; const AText: string;
      out AShown: string): string; override;
  end;

  TCheckAdapter = class(THelpChatVclFieldAdapter)
  public
    class function Accepts(const AControl: TControl): Boolean; override;
    class procedure Describe(const AField: THelpChatVclField); override;
    class function ReadValue(const AField: THelpChatVclField): string; override;
    class function WriteValue(const AField: THelpChatVclField; const AText: string;
      out AShown: string): string; override;
  end;

  TRadioGroupAdapter = class(THelpChatVclFieldAdapter)
  public
    class function Accepts(const AControl: TControl): Boolean; override;
    class procedure Describe(const AField: THelpChatVclField); override;
    class function ReadValue(const AField: THelpChatVclField): string; override;
    class function WriteValue(const AField: THelpChatVclField; const AText: string;
      out AShown: string): string; override;
  end;

  TRadioButtonAdapter = class(THelpChatVclFieldAdapter)
  public
    class function Accepts(const AControl: TControl): Boolean; override;
    class procedure Describe(const AField: THelpChatVclField); override;
    class function ReadValue(const AField: THelpChatVclField): string; override;
    class function WriteValue(const AField: THelpChatVclField; const AText: string;
      out AShown: string): string; override;
  end;

  TDatePickerAdapter = class(THelpChatVclFieldAdapter)
  public
    class function Accepts(const AControl: TControl): Boolean; override;
    class procedure Describe(const AField: THelpChatVclField); override;
    class function ReadValue(const AField: THelpChatVclField): string; override;
    class function WriteValue(const AField: THelpChatVclField; const AText: string;
      out AShown: string): string; override;
  end;

{ THelpChatVclDataAwareAdapter }

class function THelpChatVclDataAwareAdapter.Accepts(const AControl: TControl): Boolean;
var
  LSource: TObject;
  LDataField: string;
begin
  LSource := PropObj(AControl, 'DataSource');
  LDataField := PropStr(AControl, 'DataField');
  Result := (LSource is TDataSource) and (LDataField <> '') and
    Assigned(TDataSource(LSource).DataSet) and
    Assigned(TDataSource(LSource).DataSet.FindField(LDataField));
end;

class procedure THelpChatVclDataAwareAdapter.Describe(const AField: THelpChatVclField);
var
  LControl: TControl;
  LListSource, LItems: TObject;
  LListField: string;
  LCheck: TDBCheckBox;
  LChoices, LValues: TArray<string>;
begin
  LControl := AField.Control;
  // A TDBEdit that hides what is typed: this adapter is asked before the
  // plain edit one, which is where a password was recognised - so a
  // data-aware one was read to the model in clear.
  if LControl is TCustomEdit then
    AField.Secret := TCustomEditAccess(LControl).PasswordChar <> #0;
  AField.DataSource := TDataSource(PropObj(LControl, 'DataSource'));
  AField.AutoEdit := AField.DataSource.AutoEdit;
  HelpChatDescribeDataField(AField,
    AField.DataSource.DataSet.FindField(PropStr(LControl, 'DataField')));
  if AField.Field.FieldKind <> fkLookup then
  begin
    // A lookup control on a plain field (TDBLookupComboBox, and the many
    // third-party ones with the same properties).
    LListSource := PropObj(LControl, 'ListSource');
    LListField := FirstToken(PropStr(LControl, 'ListField'));
    if (LListSource is TDataSource) and Assigned(TDataSource(LListSource).DataSet) and
      (PropStr(LControl, 'KeyField') <> '') and (LListField <> '') then
    begin
      AField.Kind := hfkLookup;
      AField.LookupDataSet := TDataSource(LListSource).DataSet;
      AField.LookupKeyField := PropStr(LControl, 'KeyField');
      AField.LookupListField := LListField;
    end;
  end;
  if AField.Kind = hfkLookup then
  begin
    AField.LookupOf := AField.LookupDataSet.Name;
    HelpChatFillLookupChoices(AField);
  end
  else if LControl is TDBCheckBox then
  begin
    LCheck := TDBCheckBox(LControl);
    AField.Kind := hfkBoolean;
    AField.OwnCaption := ControlCaption(LControl);
    if not (AField.Field is TBooleanField) then
    begin
      AField.CheckedValue := LCheck.ValueChecked;
      AField.UncheckedValue := LCheck.ValueUnchecked;
    end;
  end
  else if LControl is TDBRadioGroup then
  begin
    AField.Kind := hfkChoice;
    AField.Choices := CleanItems(TDBRadioGroup(LControl).Items);
    if TDBRadioGroup(LControl).Values.Count > 0 then
      AField.ChoiceValues := RawItems(TDBRadioGroup(LControl).Values)
    else
      AField.ChoiceValues := RawItems(TDBRadioGroup(LControl).Items);
    AField.ChoicesOnly := True;
    AField.OwnCaption := ControlCaption(LControl);
  end
  else
  begin
    LItems := PropObj(LControl, 'Items');
    if (LItems is TStrings) and (TStrings(LItems).Count > 0) and
      (AField.Kind in [hfkText, hfkInteger, hfkNumber]) then
    begin
      AField.Kind := hfkChoice;
      // Only a control with MapList (a third-party one) keeps "shown<TAB>
      // stored" in its items; a TDBComboBox with a tab in an item stores it all.
      if PropBool(LControl, 'MapList') then
      begin
        MappedItems(TStrings(LItems), LChoices, LValues);
        AField.Choices := LChoices;
        AField.ChoiceValues := LValues;
      end
      else
      begin
        AField.Choices := CleanItems(TStrings(LItems));
        AField.ChoiceValues := RawItems(TStrings(LItems));
      end;
      AField.ChoicesOnly := (LControl is TDBComboBox) and
        (TDBComboBox(LControl).Style in [csDropDownList, csOwnerDrawFixed, csOwnerDrawVariable]);
    end;
  end;
  AField.ReadOnly := AField.ReadOnly or PropBool(LControl, 'ReadOnly');
end;

{ TEditAdapter }

class function TEditAdapter.Accepts(const AControl: TControl): Boolean;
begin
  Result := AControl is TCustomEdit;
end;

class procedure TEditAdapter.Describe(const AField: THelpChatVclField);
var
  LEdit: TCustomEditAccess;
begin
  LEdit := TCustomEditAccess(AField.Control);
  // TSpinEdit, TNumberBox and their kind: a published Value says the number.
  if HasProp(LEdit, 'Value', [tkInteger, tkInt64]) then
    AField.Kind := hfkInteger
  else if HasProp(LEdit, 'Value', [tkFloat]) then
    AField.Kind := hfkNumber
  else if AField.Control is TCustomMemo then
    AField.Kind := hfkMemo
  else
    AField.Kind := hfkText;
  AField.MaxLength := LEdit.MaxLength;
  AField.ReadOnly := LEdit.ReadOnly;
  AField.Secret := LEdit.PasswordChar <> #0;
  AField.Placeholder := LEdit.TextHint;
end;

class function TEditAdapter.ReadValue(const AField: THelpChatVclField): string;
var
  LEdit: TCustomEditAccess;
begin
  LEdit := TCustomEditAccess(AField.Control);
  if Trim(LEdit.Text) = '' then
    Exit('');
  case AField.Kind of
    hfkInteger:
      if HasProp(LEdit, 'Value', [tkInt64]) then
        Result := IntToStr(GetInt64Prop(LEdit, 'Value'))
      else
        Result := IntToStr(GetOrdProp(LEdit, 'Value'));
    hfkNumber:
      Result := HelpChatFormatNumber(GetFloatProp(LEdit, 'Value'));
  else
    Result := LEdit.Text;
  end;
end;

class function TEditAdapter.WriteValue(const AField: THelpChatVclField; const AText: string;
  out AShown: string): string;
var
  LEdit: TCustomEditAccess;
  LText: string;
  LInteger: Int64;
  LNumber: Double;
begin
  Result := '';
  LEdit := TCustomEditAccess(AField.Control);
  LText := Trim(AText);
  AShown := LText;
  if LText = '' then
  begin
    LEdit.Text := '';
    AShown := '(empty)';
    Exit;
  end;
  case AField.Kind of
    hfkInteger:
      begin
        if not TryStrToInt64(LText, LInteger) then
          Exit(Format('"%s" is not an integer number', [LText]));
        if HasProp(LEdit, 'Value', [tkInt64]) then
          SetInt64Prop(LEdit, 'Value', LInteger)
        else
          SetOrdProp(LEdit, 'Value', LInteger);
      end;
    hfkNumber:
      begin
        if not HelpChatParseNumber(LText, LNumber) then
          Exit(Format('"%s" is not a number', [LText]));
        SetFloatProp(LEdit, 'Value', LNumber);
      end;
    hfkMemo:
      begin
        // The model separates the lines with \n (JSON); a VCL memo breaks
        // a line only at CR LF.
        LEdit.Text := AdjustLineBreaks(AText);
        AShown := AText;
      end;
  else
    if (AField.MaxLength > 0) and (LText.Length > AField.MaxLength) then
      Exit(Format('too long: %d characters, the maximum is %d', [LText.Length, AField.MaxLength]));
    LEdit.Text := LText;
  end;
end;

{ TComboAdapter }

class function TComboAdapter.Accepts(const AControl: TControl): Boolean;
begin
  Result := AControl is TCustomComboBox;
end;

class procedure TComboAdapter.Describe(const AField: THelpChatVclField);
var
  LCombo: TCustomComboBoxAccess;
begin
  LCombo := TCustomComboBoxAccess(AField.Control);
  AField.Choices := CleanItems(LCombo.Items);
  AField.ChoicesOnly := not (LCombo.Style in [csDropDown, csSimple]);
  if (Length(AField.Choices) = 0) and not AField.ChoicesOnly then
    AField.Kind := hfkText
  else
    AField.Kind := hfkChoice;
end;

class function TComboAdapter.ReadValue(const AField: THelpChatVclField): string;
var
  LCombo: TCustomComboBoxAccess;
begin
  LCombo := TCustomComboBoxAccess(AField.Control);
  if AField.ChoicesOnly then
  begin
    if (LCombo.ItemIndex >= 0) and (LCombo.ItemIndex <= High(AField.Choices)) then
      Result := AField.Choices[LCombo.ItemIndex]
    else
      Result := '';
  end
  else
    Result := LCombo.Text;
end;

class function TComboAdapter.WriteValue(const AField: THelpChatVclField; const AText: string;
  out AShown: string): string;
var
  LCombo: TCustomComboBoxAccess;
  LIndex: Integer;
begin
  Result := '';
  LCombo := TCustomComboBoxAccess(AField.Control);
  AShown := Trim(AText);
  if AShown = '' then
  begin
    LCombo.ItemIndex := -1;
    if not AField.ChoicesOnly then
      LCombo.Text := '';
    AShown := '(empty)';
  end
  else
  begin
    LIndex := HelpChatMatchChoice(AField.Choices, AText);
    if LIndex >= 0 then
    begin
      LCombo.ItemIndex := LIndex;
      AShown := AField.Choices[LIndex];
    end
    else if AField.ChoicesOnly then
      Exit(NotAllowed(AField, AText))
    else
      LCombo.Text := AShown;
  end;
  // Setting the index from code fires nothing: the form must hear of it as
  // it does when the user picks an item.
  LCombo.Select;
end;

{ TCheckAdapter }

class function TCheckAdapter.Accepts(const AControl: TControl): Boolean;
begin
  Result := AControl is TCustomCheckBox;
end;

class procedure TCheckAdapter.Describe(const AField: THelpChatVclField);
begin
  AField.Kind := hfkBoolean;
  AField.OwnCaption := ControlCaption(AField.Control);
end;

class function TCheckAdapter.ReadValue(const AField: THelpChatVclField): string;
begin
  Result := IfThen(TCustomCheckBoxAccess(AField.Control).Checked, 'true', 'false');
end;

class function TCheckAdapter.WriteValue(const AField: THelpChatVclField; const AText: string;
  out AShown: string): string;
var
  LValue: Boolean;
begin
  Result := '';
  if Trim(AText) = '' then
    LValue := False
  else if not HelpChatParseBoolean(AText, LValue) then
    Exit(Format('"%s" is not yes/no', [AText]));
  TCustomCheckBoxAccess(AField.Control).Checked := LValue; // fires OnClick
  AShown := IfThen(LValue, 'true', 'false');
end;

{ TRadioGroupAdapter }

class function TRadioGroupAdapter.Accepts(const AControl: TControl): Boolean;
begin
  Result := AControl is TCustomRadioGroup;
end;

class procedure TRadioGroupAdapter.Describe(const AField: THelpChatVclField);
begin
  AField.Kind := hfkChoice;
  AField.ChoicesOnly := True;
  AField.Choices := CleanItems(TCustomRadioGroupAccess(AField.Control).Items);
  AField.OwnCaption := ControlCaption(AField.Control);
end;

class function TRadioGroupAdapter.ReadValue(const AField: THelpChatVclField): string;
var
  LIndex: Integer;
begin
  LIndex := TCustomRadioGroupAccess(AField.Control).ItemIndex;
  if (LIndex >= 0) and (LIndex <= High(AField.Choices)) then
    Result := AField.Choices[LIndex]
  else
    Result := '';
end;

class function TRadioGroupAdapter.WriteValue(const AField: THelpChatVclField;
  const AText: string; out AShown: string): string;
var
  LIndex: Integer;
begin
  Result := '';
  if Trim(AText) = '' then
  begin
    TCustomRadioGroupAccess(AField.Control).ItemIndex := -1;
    AShown := '(empty)';
    Exit;
  end;
  LIndex := ChoiceIndex(AField.Choices, AText);
  if LIndex < 0 then
    Exit(NotAllowed(AField, AText));
  TCustomRadioGroupAccess(AField.Control).ItemIndex := LIndex; // fires OnClick
  AShown := AField.Choices[LIndex];
end;

{ TRadioButtonAdapter: the radio buttons of one parent are one field }

class function TRadioButtonAdapter.Accepts(const AControl: TControl): Boolean;
begin
  // Not the buttons a TRadioGroup creates for its items: the group is the field.
  Result := (AControl is TRadioButton) and not (AControl.Parent is TCustomRadioGroup);
end;

class procedure TRadioButtonAdapter.Describe(const AField: THelpChatVclField);
var
  LParent: TWinControl;
  I: Integer;
begin
  LParent := AField.Control.Parent;
  AField.Kind := hfkChoice;
  AField.ChoicesOnly := True;
  AField.Controls := nil;
  AField.Choices := nil;
  for I := 0 to LParent.ControlCount - 1 do
    if (LParent.Controls[I] is TRadioButton) and LParent.Controls[I].Visible and
      LParent.Controls[I].Enabled then
    begin
      AField.Controls := AField.Controls + [LParent.Controls[I]];
      AField.Choices := AField.Choices + [HelpChatCleanCaption(ControlCaption(LParent.Controls[I]))];
    end;
  // A group box names the group, and gives it its id.
  if LParent is TCustomGroupBox then
  begin
    AField.OwnCaption := ControlCaption(LParent);
    if LParent.Name <> '' then
      AField.Id := LParent.Name;
  end;
end;

class function TRadioButtonAdapter.ReadValue(const AField: THelpChatVclField): string;
var
  I: Integer;
begin
  for I := 0 to High(AField.Controls) do
    if TRadioButton(AField.Controls[I]).Checked then
      Exit(AField.Choices[I]);
  Result := '';
end;

class function TRadioButtonAdapter.WriteValue(const AField: THelpChatVclField;
  const AText: string; out AShown: string): string;
var
  LIndex, I: Integer;
begin
  Result := '';
  if Trim(AText) = '' then
  begin
    for I := 0 to High(AField.Controls) do
      TRadioButton(AField.Controls[I]).Checked := False;
    AShown := '(empty)';
    Exit;
  end;
  LIndex := ChoiceIndex(AField.Choices, AText);
  if LIndex < 0 then
    Exit(NotAllowed(AField, AText));
  TRadioButton(AField.Controls[LIndex]).Checked := True;
  AShown := AField.Choices[LIndex];
end;

{ TDatePickerAdapter }

class function TDatePickerAdapter.Accepts(const AControl: TControl): Boolean;
begin
  Result := AControl is TDateTimePicker;
end;

class procedure TDatePickerAdapter.Describe(const AField: THelpChatVclField);
begin
  if TDateTimePicker(AField.Control).Kind = dtkTime then
    AField.Kind := hfkTime
  else
    AField.Kind := hfkDate;
end;

class function TDatePickerAdapter.ReadValue(const AField: THelpChatVclField): string;
var
  LPicker: TDateTimePicker;
begin
  LPicker := TDateTimePicker(AField.Control);
  if LPicker.ShowCheckbox and not LPicker.Checked then
    Result := ''
  else
    Result := HelpChatFormatDateTime(LPicker.DateTime, AField.Kind);
end;

class function TDatePickerAdapter.WriteValue(const AField: THelpChatVclField;
  const AText: string; out AShown: string): string;
var
  LPicker: TDateTimePicker;
  LValue: TDateTime;
begin
  Result := '';
  LPicker := TDateTimePicker(AField.Control);
  if Trim(AText) = '' then
  begin
    if not LPicker.ShowCheckbox then
      Exit('this date cannot be left empty');
    LPicker.Checked := False;
    AShown := '(empty)';
  end
  else
  begin
    if not HelpChatParseDateTime(AText, AField.Kind, LValue) then
      Exit(Format('"%s" is not a valid date/time (use YYYY-MM-DD, HH:MM)', [AText]));
    if LPicker.ShowCheckbox then
      LPicker.Checked := True;
    if AField.Kind = hfkTime then
      LPicker.Time := LValue
    else
      LPicker.Date := LValue;
    AShown := HelpChatFormatDateTime(LValue, AField.Kind);
  end;
  TDateTimePickerAccess(LPicker).Change; // as when the user picks a date
end;

{ the target }

function IsEligibleForm(const AForm: TCustomForm): Boolean;
begin
  Result := Assigned(AForm) and AForm.Visible and not (AForm is TVclHelpChatAIForm) and
    not (AForm is TVclHelpChatConfirmDialog);
end;

function HelpChatVclIsWorkingForm(const AForm: TCustomForm): Boolean;
begin
  Result := IsEligibleForm(AForm);
end;

function HelpChatVclWorkingForm: TCustomForm;
var
  I: Integer;
begin
  Result := Screen.ActiveCustomForm;
  if not IsEligibleForm(Result) then
  begin
    // The chat has the focus: the form the user was on is the one focused
    // last, and the VCL keeps that one first.
    Result := nil;
    for I := 0 to Screen.CustomFormCount - 1 do
      if IsEligibleForm(Screen.CustomForms[I]) then
        Exit(Screen.CustomForms[I]);
  end;
  if (Result is TForm) and (TForm(Result).FormStyle = fsMDIForm) and
    Assigned(TForm(Result).ActiveMDIChild) then
    Result := TForm(Result).ActiveMDIChild;
end;

function HelpChatVclTarget(const AHost: TComponent): TWinControl;
begin
  Result := HelpChatVclWorkingForm;
  if Assigned(GOptions.OnGetTarget) then
    GOptions.OnGetTarget(AHost, Result);
end;

{ fields }

procedure CollectLabels(const AParent: TWinControl; const AFocus: TDictionary<TWinControl, string>;
  const AFree: TList<TCustomLabel>);
var
  I: Integer;
  LControl: TControl;
  LFocus: TWinControl;
begin
  for I := 0 to AParent.ControlCount - 1 do
  begin
    LControl := AParent.Controls[I];
    if LControl is TCustomLabel then
    begin
      if not LControl.Visible then
        Continue;
      LFocus := TCustomLabelAccess(LControl).FocusControl;
      if Assigned(LFocus) then
      begin
        if not AFocus.ContainsKey(LFocus) then
          AFocus.Add(LFocus, ControlCaption(LControl));
      end
      else
        AFree.Add(TCustomLabel(LControl));
    end
    else if LControl is TWinControl then
      CollectLabels(TWinControl(LControl), AFocus, AFree);
  end;
end;

// The label without a FocusControl nearest to the control: on its left on
// the same row, else just above it.
function NearestLabel(const AControl: TControl; const AFree: TList<TCustomLabel>): string;
var
  LLabel, LLeft, LAbove: TCustomLabel;
  LDistance, LLeftDistance, LAboveDistance: Integer;
begin
  LLeft := nil;
  LAbove := nil;
  LLeftDistance := MaxInt;
  LAboveDistance := MaxInt;
  for LLabel in AFree do
  begin
    if LLabel.Parent <> AControl.Parent then
      Continue;
    if (LLabel.Left + LLabel.Width <= AControl.Left + 4) and
      (LLabel.Top < AControl.Top + AControl.Height) and
      (LLabel.Top + LLabel.Height > AControl.Top) then
    begin
      LDistance := AControl.Left - (LLabel.Left + LLabel.Width);
      if LDistance < LLeftDistance then
      begin
        LLeftDistance := LDistance;
        LLeft := LLabel;
      end;
    end
    else if (LLabel.Top + LLabel.Height <= AControl.Top + 2) and
      (LLabel.Left < AControl.Left + AControl.Width) and
      (LLabel.Left + LLabel.Width > AControl.Left) then
    begin
      LDistance := AControl.Top - (LLabel.Top + LLabel.Height);
      if (LDistance <= AControl.Height * 2 + 8) and (LDistance < LAboveDistance) then
      begin
        LAboveDistance := LDistance;
        LAbove := LLabel;
      end;
    end;
  end;
  if Assigned(LLeft) and (LLeftDistance < 240) then
    Result := ControlCaption(LLeft)
  else if Assigned(LAbove) then
    Result := ControlCaption(LAbove)
  else
    Result := '';
end;

// A control bound to a field by a link: the field, its source, its lookup
// (the same as FireMonkey), and what the control adds.
function DescribeBound(const AField: THelpChatVclField; const ALink: TComponent): Boolean;
var
  LControl: TControl;
  LItems: TObject;
begin
  Result := HelpChatDescribeBoundField(AField, ALink);
  if not Result then
    Exit;
  AField.Link := ALink;
  LControl := AField.Control;
  if LControl is TCustomEdit then
  begin
    AField.Secret := TCustomEditAccess(LControl).PasswordChar <> #0;
    AField.Placeholder := TCustomEditAccess(LControl).TextHint;
  end;
  if AField.Kind = hfkLookup then
    // described by the link
  else if LControl is TCustomCheckBox then
  begin
    AField.Kind := hfkBoolean;
    AField.OwnCaption := ControlCaption(LControl);
  end
  else
  begin
    LItems := PropObj(LControl, 'Items');
    if (LItems is TStrings) and (TStrings(LItems).Count > 0) and
      (AField.Kind in [hfkText, hfkInteger, hfkNumber]) then
    begin
      AField.Kind := hfkChoice;
      AField.Choices := CleanItems(TStrings(LItems));
      AField.ChoiceValues := RawItems(TStrings(LItems));
      AField.ChoicesOnly := (LControl is TCustomComboBox) and
        (TCustomComboBoxAccess(LControl).Style in [csDropDownList, csOwnerDrawFixed, csOwnerDrawVariable]);
    end;
  end;
  AField.ReadOnly := AField.ReadOnly or PropBool(LControl, 'ReadOnly');
end;

function HelpChatVclCollectFields(const ARoot: TWinControl;
  const ASender: TObject): TObjectList<THelpChatVclField>;
var
  LLinks: TDictionary<TComponent, TComponent>;
  LLink: TComponent;
  LBound: Boolean;
  LFocus: TDictionary<TWinControl, string>;
  LFree: TList<TCustomLabel>;
  LOrder: TList;
  LGroups: TList<TWinControl>;
  LIds: TStringList;
  LControl: TWinControl;
  LAdapter: THelpChatVclFieldAdapterClass;
  LField: THelpChatVclField;
  LCaption: string;
  LAccept: Boolean;
  I: Integer;
begin
  Result := TObjectList<THelpChatVclField>.Create(True);
  if ARoot = nil then
    Exit;
  LFocus := TDictionary<TWinControl, string>.Create;
  LFree := TList<TCustomLabel>.Create;
  LOrder := TList.Create;
  LGroups := TList<TWinControl>.Create;
  LIds := TStringList.Create;
  LLinks := TDictionary<TComponent, TComponent>.Create;
  try
    LIds.CaseSensitive := False;
    HelpChatScanBindings(BindingsOwner(ARoot), LLinks, nil);
    CollectLabels(ARoot, LFocus, LFree);
    // The tab order is the order of the form, the one the user fills it in.
    ARoot.GetTabOrderList(LOrder);
    for I := 0 to LOrder.Count - 1 do
    begin
      LControl := TWinControl(LOrder[I]);
      if not IsShown(LControl) or not IsEnabledChain(LControl, ARoot) or IsInsideChat(LControl) then
        Continue;
      // A control a link binds is read through its field, before any
      // adapter, as in FireMonkey.
      LBound := LLinks.TryGetValue(LControl, LLink);
      LAdapter := nil;
      if not LBound then
      begin
        LAdapter := FindAdapter(LControl);
        if LAdapter = nil then
          Continue;
        if LAdapter = TRadioButtonAdapter then
        begin
          if LGroups.Contains(LControl.Parent) then
            Continue;
          LGroups.Add(LControl.Parent);
        end;
      end;
      LField := THelpChatVclField.Create;
      try
        LField.Control := LControl;
        LField.Adapter := LAdapter;
        LField.Id := LControl.Name;
        LField.Hint := Trim(GetLongHint(LControl.Hint));
        if LBound then
        begin
          if not DescribeBound(LField, LLink) then
            Continue; // a link to nothing: nothing to fill
        end
        else
          LAdapter.Describe(LField);
        if LField.Id = '' then
          LField.Id := Format('field%d', [Result.Count + 1]);
        if LIds.IndexOf(LField.Id) >= 0 then
          LField.Id := Format('%s_%d', [LField.Id, Result.Count + 1]);
        // The words of the screen first: the label that points to the control.
        if not LFocus.TryGetValue(LControl, LCaption) then
          LCaption := LField.OwnCaption;
        if (HelpChatCleanCaption(LCaption) = '') and Assigned(LField.Field) then
          LCaption := LField.Field.DisplayLabel;
        if HelpChatCleanCaption(LCaption) = '' then
          LCaption := NearestLabel(LControl, LFree);
        if HelpChatCleanCaption(LCaption) = '' then
          LCaption := LField.Placeholder;
        if HelpChatCaptionMarksRequired(LCaption) then
          LField.Required := True;
        LField.Caption := HelpChatCleanCaption(LCaption);
        if LField.Caption = '' then
          LField.Caption := LField.Id;
        if SameText(LField.Hint, LField.Caption) then
          LField.Hint := '';
        LField.Value := LField.ReadValue;
        LAccept := True;
        if Assigned(GOptions.OnDescribeField) then
          GOptions.OnDescribeField(ASender, LField, LAccept);
        if LAccept then
        begin
          LIds.Add(LField.Id);
          Result.Add(LField);
          LField := nil;
        end;
      finally
        LField.Free;
      end;
    end;
  finally
    LLinks.Free;
    LIds.Free;
    LGroups.Free;
    LOrder.Free;
    LFree.Free;
    LFocus.Free;
  end;
end;

{ lists }

// Offers a list to OnDescribeList and checks what comes back. False: the list
// is not to be added; the data set it showed is remembered in ARefused, so
// that it does not come back as the record of the form.
function AcceptList(const ASender: TObject; const AControl: TControl;
  var AItem: THelpChatDataList; const ARefused: TList<TDataSet>): Boolean;
var
  LOriginal: THelpChatDataList;
  LAccept: Boolean;
  LFields: TArray<TField>;
  I: Integer;
begin
  if not Assigned(GOptions.OnDescribeList) then
    Exit(True);
  LOriginal := AItem;
  LAccept := True;
  GOptions.OnDescribeList(ASender, AControl, AItem, LAccept);
  if not LAccept or (AItem.DataSet = nil) then
  begin
    if Assigned(ARefused) and Assigned(LOriginal.DataSet) and
      (ARefused.IndexOf(LOriginal.DataSet) < 0) then
      ARefused.Add(LOriginal.DataSet);
    Exit(False);
  end;
  if AItem.Id = '' then
    AItem.Id := LOriginal.Id;
  if AItem.Caption = '' then
    AItem.Caption := LOriginal.Caption;
  LFields := nil;
  for I := 0 to High(AItem.SearchFields) do
    if Assigned(AItem.SearchFields[I]) and (AItem.SearchFields[I].DataSet = AItem.DataSet) then
      LFields := LFields + [AItem.SearchFields[I]];
  AItem.SearchFields := LFields;
  Result := True;
end;

procedure CollectListControls(const AParent: TWinControl; var AList: TArray<THelpChatDataList>;
  const ASender: TObject; const ARefused: TList<TDataSet>);
var
  I, J: Integer;
  LControl: TControl;
  LSource: TObject;
  LItem: THelpChatDataList;
  LKnown: Boolean;
  LGrid: TCustomDBGridAccess;
begin
  for I := 0 to AParent.ControlCount - 1 do
  begin
    LControl := AParent.Controls[I];
    if not IsShown(LControl) or IsInsideChat(LControl) then
      Continue;
    // A source without a field: a grid, a navigator, a control grid - a
    // TDataSource, or a bind source (a TBindNavigator).
    LSource := PropObj(LControl, 'DataSource');
    if Assigned(HelpChatSourceDataSet(LSource)) and
      not HasProp(LControl, 'DataField', [tkString, tkLString, tkWString, tkUString]) then
    begin
      LItem := Default(THelpChatDataList);
      LItem.DataSet := HelpChatSourceDataSet(LSource);
      LItem.Id := LControl.Name;
      if LItem.Id = '' then
        LItem.Id := HelpChatDataSetName(LItem.DataSet);
      LItem.Caption := HelpChatDataSetName(LItem.DataSet);
      // A grid is searched by its visible columns.
      if LControl is TCustomDBGrid then
      begin
        LGrid := TCustomDBGridAccess(LControl);
        for J := 0 to LGrid.Columns.Count - 1 do
          if LGrid.Columns[J].Visible and Assigned(LGrid.Columns[J].Field) then
            LItem.SearchFields := LItem.SearchFields + [LGrid.Columns[J].Field];
      end;
      if AcceptList(ASender, LControl, LItem, ARefused) then
      begin
        LKnown := False;
        for J := 0 to High(AList) do
          if AList[J].DataSet = LItem.DataSet then
          begin
            // A grid says more than a navigator: it has the columns.
            if (Length(AList[J].SearchFields) = 0) and (Length(LItem.SearchFields) > 0) then
              AList[J] := LItem;
            LKnown := True;
          end;
        if not LKnown then
          AList := AList + [LItem];
      end;
    end;
    if LControl is TWinControl then
      CollectListControls(TWinControl(LControl), AList, ASender, ARefused);
  end;
end;

// The grids and the lists a LiveBindings link fills with a data set, shown
// and outside the chat: a TStringGrid has no DataSource to tell it.
procedure CollectBoundLists(const ARoot: TWinControl; var AList: TArray<THelpChatDataList>;
  const ASender: TObject; const ARefused: TList<TDataSet>);
var
  LLinks: TList<TComponent>;
  LLink: TComponent;
  LControl: TObject;
  LItem: THelpChatDataList;
  LKnown: Boolean;
  J: Integer;
begin
  LLinks := TList<TComponent>.Create;
  try
    HelpChatScanBindings(BindingsOwner(ARoot), nil, LLinks);
    for LLink in LLinks do
    begin
      LControl := HelpChatBindingListControl(LLink);
      if not (LControl is TControl) or not IsShown(TControl(LControl)) or
        IsInsideChat(TControl(LControl)) or
        not ((LControl = ARoot) or ARoot.ContainsControl(TControl(LControl))) then
        Continue;
      LItem := Default(THelpChatDataList);
      LItem.DataSet := HelpChatBindingListDataSet(LLink);
      if LItem.DataSet = nil then
        Continue;
      LItem.Id := TControl(LControl).Name;
      if LItem.Id = '' then
        LItem.Id := HelpChatDataSetName(LItem.DataSet);
      LItem.Caption := HelpChatDataSetName(LItem.DataSet);
      if not AcceptList(ASender, TControl(LControl), LItem, ARefused) then
        Continue;
      LKnown := False;
      for J := 0 to High(AList) do
        if AList[J].DataSet = LItem.DataSet then
        begin
          // A grid with columns says more than a navigator without.
          if (Length(AList[J].SearchFields) = 0) and (Length(LItem.SearchFields) > 0) then
            AList[J] := LItem
          // A grid says more than a navigator: it is what the user reads.
          else if InheritsFromName(TControl(LControl), 'TCustomGrid') then
            AList[J].Id := LItem.Id;
          LKnown := True;
        end;
      if not LKnown then
        AList := AList + [LItem];
    end;
  finally
    LLinks.Free;
  end;
end;

{ pages }

// Reachable: the tab is visible and so is everything above it - except that
// an outer page may be another tab, which show_page selects first.
function PageReachable(const ASheet: TTabSheet; const ARoot: TWinControl): Boolean;
var
  LControl: TControl;
begin
  if not ASheet.TabVisible or not ASheet.Enabled then
    Exit(False);
  LControl := ASheet.PageControl;
  while Assigned(LControl) and (LControl <> ARoot) do
  begin
    if LControl is TTabSheet then
    begin
      if not TTabSheet(LControl).TabVisible then
        Exit(False);
    end
    else if not LControl.Visible then
      Exit(False);
    LControl := LControl.Parent;
  end;
  Result := Assigned(LControl) and not IsInsideChat(ASheet);
end;

function PagePath(const ASheet: TTabSheet; const ARoot: TWinControl): string;
var
  LControl: TControl;
begin
  Result := HelpChatCleanCaption(ASheet.Caption);
  LControl := ASheet.PageControl.Parent;
  while Assigned(LControl) and (LControl <> ARoot) do
  begin
    if LControl is TTabSheet then
      Result := HelpChatCleanCaption(TTabSheet(LControl).Caption) + ' > ' + Result;
    LControl := LControl.Parent;
  end;
end;

procedure CollectSheets(const AParent: TWinControl; const ARoot: TWinControl;
  var APages: TArray<THelpChatSkillPage>);
var
  I: Integer;
  LPage: THelpChatSkillPage;
  LSheet: TTabSheet;
begin
  for I := 0 to AParent.ControlCount - 1 do
    if AParent.Controls[I] is TWinControl then
    begin
      if (AParent.Controls[I] is TTabSheet) and
        Assigned(TTabSheet(AParent.Controls[I]).PageControl) and
        PageReachable(TTabSheet(AParent.Controls[I]), ARoot) then
      begin
        LSheet := TTabSheet(AParent.Controls[I]);
        LPage := Default(THelpChatSkillPage);
        LPage.Control := LSheet;
        LPage.Name := LSheet.Name;
        LPage.Caption := HelpChatCleanCaption(LSheet.Caption);
        LPage.Path := PagePath(LSheet, ARoot);
        LPage.Shown := IsShown(LSheet);
        APages := APages + [LPage];
      end;
      CollectSheets(TWinControl(AParent.Controls[I]), ARoot, APages);
    end;
end;

{ commands }

function IsPostAction(const AAction: TBasicAction): Boolean;
var
  LClass: TClass;
begin
  LClass := nil;
  if Assigned(AAction) then
    LClass := AAction.ClassType;
  while Assigned(LClass) do
  begin
    if SameText(LClass.ClassName, 'TDataSetPost') then
      Exit(True);
    LClass := LClass.ClassParent;
  end;
  Result := False;
end;

procedure AddCommand(const AList: THelpChatSkillCommandList; const ACommand: THelpChatVclCommand;
  const ASender: TObject);
var
  LAccept: Boolean;
  LCommand: THelpChatSkillCommand;
  LBase: string;
  LCount: Integer;
begin
  LAccept := not ACommand.IsSave;
  if Assigned(GOptions.OnCommand) then
    GOptions.OnCommand(ASender, ACommand, LAccept);
  if not LAccept then
  begin
    ACommand.Free;
    Exit;
  end;
  // Unique ids: two buttons may have no name, or the same caption.
  LBase := ACommand.Id;
  LCount := 1;
  for LCommand in AList do
    if SameText(LCommand.Id, ACommand.Id) then
    begin
      Inc(LCount);
      ACommand.Id := Format('%s_%d', [LBase, LCount]);
    end;
  AList.Add(ACommand);
end;

// The TNavigateBtn of a button of a navigator. Its class moved from
// Vcl.DBCtrls to Vcl.Buttons, and its Index changed type, between the
// versions the library supports: the public property is read through RTTI,
// and the position among the buttons (created in the order of the
// enumeration) is the fallback.
function NavButtonIndex(const AButton: TControl; const APosition: Integer): Integer;
var
  LContext: TRttiContext;
  LProperty: TRttiProperty;
begin
  Result := APosition;
  LProperty := LContext.GetType(AButton.ClassType).GetProperty('Index');
  if Assigned(LProperty) and LProperty.IsReadable then
    try
      Result := LProperty.GetValue(AButton).AsOrdinal;
    except
      Result := APosition;
    end;
end;

// True when some data-aware control under ARoot shows a data set that is
// being edited - a TDataSource or a bind source of its own.
function AnyDataSetEditing(const ARoot: TWinControl): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to ARoot.ControlCount - 1 do
  begin
    if HelpChatBindSourceEditing(PropObj(ARoot.Controls[I], 'DataSource')) then
      Exit(True);
    if (ARoot.Controls[I] is TWinControl) and AnyDataSetEditing(TWinControl(ARoot.Controls[I])) then
      Exit(True);
  end;
end;

// True when a source some link of the form binds a control to is being
// edited: the controls of LiveBindings have no DataSource of their own.
function AnyBindingEditing(const ARoot: TWinControl): Boolean;
var
  LLinks: TDictionary<TComponent, TComponent>;
  LLists: TList<TComponent>;
  LLink: TComponent;
begin
  Result := False;
  LLinks := TDictionary<TComponent, TComponent>.Create;
  LLists := TList<TComponent>.Create;
  try
    HelpChatScanBindings(BindingsOwner(ARoot), LLinks, LLists);
    for LLink in LLinks.Values do
      if HelpChatBindSourceEditing(PropObj(LLink, 'DataSource')) then
        Exit(True);
    for LLink in LLists do
      if HelpChatBindSourceEditing(PropObj(LLink, 'DataSource')) then
        Exit(True);
  finally
    LLists.Free;
    LLinks.Free;
  end;
end;

// A standard data set action that moves to another record, inserts one or
// reloads (TDataSetFirst, Prior, Next, Last, Insert, Refresh) while the data
// set it works on is being edited: pressing it posts the record, which is
// saving. The navigator buttons are left out for the same reason. An action
// with no DataSource of its own works on the data set of the focused
// control, which nobody can know now: any data set of the screen being
// edited is enough to leave it out.
function ActionMovesWhileEditing(const AAction: TBasicAction; const ARoot: TWinControl): Boolean;
const
  MOVING: array[0..5] of string = ('TDataSetFirst', 'TDataSetPrior', 'TDataSetNext',
    'TDataSetLast', 'TDataSetInsert', 'TDataSetRefresh');
var
  LClass: TClass;
  LName: string;
  LMoves: Boolean;
  LSource: TObject;
begin
  Result := False;
  if AAction = nil then
    Exit;
  LMoves := False;
  LClass := AAction.ClassType;
  while Assigned(LClass) and not LMoves do
  begin
    for LName in MOVING do
      if SameText(LClass.ClassName, LName) then
        LMoves := True;
    LClass := LClass.ClassParent;
  end;
  if not LMoves then
    Exit;
  LSource := PropObj(AAction, 'DataSource');
  if LSource is TDataSource then
    Result := HelpChatIsEditing(TDataSource(LSource).DataSet)
  else
    Result := AnyDataSetEditing(ARoot) or AnyBindingEditing(ARoot);
end;

{ THelpChatNavigatorButton }

class function THelpChatNavigatorButton.Create(const AControl: TControl; const AName: string;
  const AKind: THelpChatNavigateKind): THelpChatNavigatorButton;
begin
  Result := Default(THelpChatNavigatorButton);
  Result.Control := AControl;
  Result.Name := AName;
  Result.Kind := AKind;
  Result.NavigatorButton := -1;
end;

{ THelpChatVclCommandAdapter }

class procedure THelpChatVclCommandAdapter.Describe(const ACommand: THelpChatVclCommand);
const
  SAVE_RESULTS = [mrOk, mrYes, mrAll, mrYesToAll];
var
  LControl: TControl;
  LAction: TBasicAction;
  LInfo: PPropInfo;
  LIsSave: Boolean;
begin
  LControl := ACommand.Control;
  LAction := TControlAccess(LControl).Action;
  ACommand.Caption := HelpChatCleanCaption(ControlCaption(LControl));
  if (ACommand.Caption = '') and (LControl.Hint <> '') then
    ACommand.Caption := HelpChatCleanCaption(GetShortHint(LControl.Hint));
  if (ACommand.Caption = '') and (LAction is TCustomAction) then
    ACommand.Caption := HelpChatCleanCaption(TCustomAction(LAction).Caption);
  if ACommand.Caption = '' then
    ACommand.Caption := LControl.Name;
  ACommand.Hint := Trim(GetLongHint(LControl.Hint));
  if SameText(ACommand.Hint, ACommand.Caption) then
    ACommand.Hint := '';
  if (LAction is TCustomAction) and (TCustomAction(LAction).ShortCut <> 0) then
    ACommand.ShortCut := ShortCutToText(TCustomAction(LAction).ShortCut);
  // The modal result of a button of the VCL, or a published one of a
  // button of somebody else's that is not a TCustomButton.
  if LControl is TCustomButton then
    LIsSave := TCustomButtonAccess(LControl).ModalResult in SAVE_RESULTS
  else
  begin
    LInfo := GetPropInfo(LControl, 'ModalResult');
    LIsSave := Assigned(LInfo) and (LInfo^.PropType^^.Kind = tkInteger) and
      (Integer(GetOrdProp(LControl, LInfo)) in SAVE_RESULTS);
  end;
  ACommand.IsSave := LIsSave or HelpChatLooksLikeSave(ACommand.Caption, LControl.Name);
end;

class function THelpChatVclCommandAdapter.IsNavigator(const AControl: TControl): Boolean;
var
  LEditing: Boolean;
begin
  Result := Length(NavigatorButtons(AControl, LEditing)) > 0;
end;

class function THelpChatVclCommandAdapter.NavigatorButtons(const AControl: TControl;
  out AEditing: Boolean): TArray<THelpChatNavigatorButton>;
begin
  AEditing := False;
  Result := nil;
end;

class procedure THelpChatVclCommandAdapter.Press(const ACommand: THelpChatVclCommand);
begin
  if Assigned(ACommand.Button) then
    TControlAccess(ACommand.Button).Click
  else
    TControlAccess(ACommand.Control).Click;
end;

type
  // The buttons of the VCL: TCustomButton, TSpeedButton, TToolButton but its
  // separators. The default Describe and Press are theirs.
  TButtonCommandAdapter = class(THelpChatVclCommandAdapter)
  public
    class function Accepts(const AControl: TControl): Boolean; override;
  end;

  // TDBNavigator: its buttons are told by their TNavigateBtn, and pressed
  // through BtnClick, as a click on them would do.
  TDBNavigatorCommandAdapter = class(THelpChatVclCommandAdapter)
  public
    class function Accepts(const AControl: TControl): Boolean; override;
    class function IsNavigator(const AControl: TControl): Boolean; override;
    class function NavigatorButtons(const AControl: TControl;
      out AEditing: Boolean): TArray<THelpChatNavigatorButton>; override;
    class procedure Press(const ACommand: THelpChatVclCommand); override;
  end;

  // The navigator of the LiveBindings: its buttons are told by their index,
  // never by their hint, a localized text of the RTL. Pressed as a click.
  TBindNavigatorCommandAdapter = class(THelpChatVclCommandAdapter)
  public
    class function Accepts(const AControl: TControl): Boolean; override;
    class function IsNavigator(const AControl: TControl): Boolean; override;
    class function NavigatorButtons(const AControl: TControl;
      out AEditing: Boolean): TArray<THelpChatNavigatorButton>; override;
  end;

// What a button of TNavigateBtn - or of TNavigateButton, which has its order
// and its names - does to the record.
function NavigateKindOf(const AIndex: Integer): THelpChatNavigateKind;
begin
  case AIndex of
    Ord(nbFirst), Ord(nbPrior), Ord(nbNext), Ord(nbLast): Result := hnkMove;
    Ord(nbInsert): Result := hnkInsert;
    Ord(nbDelete): Result := hnkDelete;
    Ord(nbEdit): Result := hnkEdit;
    Ord(nbPost): Result := hnkPost;
    Ord(nbCancel): Result := hnkCancel;
    Ord(nbRefresh): Result := hnkRefresh;
    Ord(nbApplyUpdates): Result := hnkApplyUpdates;
    Ord(nbCancelUpdates): Result := hnkCancelUpdates;
  else
    Result := hnkOther;
  end;
end;

// The button of a navigator whose index is of TNavigateBtn: named and
// captioned after the enumeration ("first", "First").
function NavigateBtnButton(const AButton: TControl; const AIndex: Integer): THelpChatNavigatorButton;
var
  LEnumName: string;
begin
  LEnumName := GetEnumName(TypeInfo(TNavigateBtn), AIndex);
  Result := THelpChatNavigatorButton.Create(AButton, LowerCase(Copy(LEnumName, 3, MaxInt)),
    NavigateKindOf(AIndex));
  Result.Caption := Copy(LEnumName, 3, MaxInt);
end;

class function TButtonCommandAdapter.Accepts(const AControl: TControl): Boolean;
begin
  Result := (AControl is TCustomButton) or (AControl is TSpeedButton) or
    ((AControl is TToolButton) and not (TToolButton(AControl).Style in [tbsSeparator, tbsDivider]));
end;

class function TDBNavigatorCommandAdapter.Accepts(const AControl: TControl): Boolean;
begin
  Result := AControl is TDBNavigator;
end;

class function TDBNavigatorCommandAdapter.IsNavigator(const AControl: TControl): Boolean;
begin
  Result := True;
end;

class function TDBNavigatorCommandAdapter.NavigatorButtons(const AControl: TControl;
  out AEditing: Boolean): TArray<THelpChatNavigatorButton>;
var
  LNavigator: TDBNavigator;
  LButton: TControl;
  LIndex, J: Integer;
begin
  Result := nil;
  LNavigator := TDBNavigator(AControl);
  AEditing := Assigned(LNavigator.DataSource) and HelpChatIsEditing(LNavigator.DataSource.DataSet);
  for J := 0 to LNavigator.ControlCount - 1 do
    if LNavigator.Controls[J] is TSpeedButton then
    begin
      LButton := LNavigator.Controls[J];
      LIndex := NavButtonIndex(LButton, J);
      if (LIndex < Ord(Low(TNavigateBtn))) or (LIndex > Ord(High(TNavigateBtn))) then
        Continue;
      Result := Result + [NavigateBtnButton(LButton, LIndex)];
      Result[High(Result)].NavigatorButton := LIndex;
    end;
end;

class procedure TDBNavigatorCommandAdapter.Press(const ACommand: THelpChatVclCommand);
begin
  if (ACommand.Control is TDBNavigator) and (ACommand.NavigatorButton >= 0) then
    TDBNavigator(ACommand.Control).BtnClick(TNavigateBtn(ACommand.NavigatorButton))
  else
    inherited;
end;

class function TBindNavigatorCommandAdapter.Accepts(const AControl: TControl): Boolean;
begin
  Result := (AControl is TWinControl) and InheritsFromName(AControl, 'TCustomBindNavigator');
end;

class function TBindNavigatorCommandAdapter.IsNavigator(const AControl: TControl): Boolean;
begin
  Result := True;
end;

class function TBindNavigatorCommandAdapter.NavigatorButtons(const AControl: TControl;
  out AEditing: Boolean): TArray<THelpChatNavigatorButton>;
var
  LButton: TControl;
  LIndex, J: Integer;
  LIsPost, LMoves: Boolean;
begin
  Result := nil;
  AEditing := HelpChatBindSourceEditing(PropObj(AControl, 'DataSource'));
  for J := 0 to TWinControl(AControl).ControlCount - 1 do
  begin
    LButton := TWinControl(AControl).Controls[J];
    if (LButton is TSpeedButton) and HelpChatBindNavigateButton(LButton, LIndex, LIsPost, LMoves) then
      Result := Result + [NavigateBtnButton(LButton, LIndex)];
  end;
end;

procedure CollectCommandControls(const AParent: TWinControl; const ARoot: TWinControl;
  const AList: THelpChatSkillCommandList; const ASender: TObject);
var
  I: Integer;
  LControl: TControl;
  LAdapter: THelpChatVclCommandAdapterClass;
  LCommand: THelpChatVclCommand;
  LButtons: TArray<THelpChatNavigatorButton>;
  LButton: THelpChatNavigatorButton;
  LEditing: Boolean;
  LAction: TBasicAction;
  LIsPost, LMoves: Boolean;
  LBindSource: TObject;
begin
  for I := 0 to AParent.ControlCount - 1 do
  begin
    LControl := AParent.Controls[I];
    if not IsShown(LControl) or not IsEnabledChain(LControl, ARoot) or IsInsideChat(LControl) then
      Continue;
    LAdapter := FindCommandAdapter(LControl);
    if Assigned(LAdapter) and LAdapter.IsNavigator(LControl) then
    begin
      LButtons := LAdapter.NavigatorButtons(LControl, LEditing);
      for LButton in LButtons do
      begin
        if not Assigned(LButton.Control) or not LButton.Control.Visible or
          not LButton.Control.Enabled then
          Continue;
        // Moving or inserting while a record is edited posts it.
        if LEditing and (LButton.Kind in [hnkMove, hnkInsert, hnkRefresh]) then
          Continue;
        LCommand := THelpChatVclCommand.Create;
        LCommand.Adapter := LAdapter;
        LCommand.Button := LButton.Control;
        LCommand.NavigateKind := LButton.Kind;
        LCommand.NavigatorButton := LButton.NavigatorButton;
        // A button of a TDBNavigator is pressed through its navigator.
        if LButton.NavigatorButton >= 0 then
          LCommand.Control := LControl
        else
          LCommand.Control := LButton.Control;
        LCommand.Id := IfThen(LControl.Name <> '', LControl.Name, 'navigator') + '.' + LButton.Name;
        LCommand.Caption := HelpChatCleanCaption(GetShortHint(LButton.Control.Hint));
        if LCommand.Caption = '' then
          LCommand.Caption := LButton.Caption;
        if LCommand.Caption = '' then
          LCommand.Caption := LButton.Name;
        LCommand.IsSave := LButton.Kind in [hnkPost, hnkApplyUpdates];
        AddCommand(AList, LCommand, ASender);
      end;
      // Its buttons are the ones above: never again as loose buttons.
      Continue;
    end;
    if Assigned(LAdapter) then
    begin
      LAction := TControlAccess(LControl).Action;
      // Moving or inserting while a record is edited posts it: not offered,
      // like the buttons of a navigator - the data set actions and the
      // bind navigator ones alike.
      if ActionMovesWhileEditing(LAction, ARoot) then
        Continue;
      LIsPost := False;
      if HelpChatBindNavigateAction(LAction, LIsPost, LMoves, LBindSource) and LMoves and
        HelpChatBindSourceEditing(LBindSource) then
        Continue;
      LCommand := THelpChatVclCommand.Create;
      LCommand.Control := LControl;
      LCommand.NavigatorButton := -1;
      LCommand.Adapter := LAdapter;
      LCommand.Id := LControl.Name;
      if LCommand.Id = '' then
        LCommand.Id := 'button';
      LAdapter.Describe(LCommand);
      LCommand.IsSave := LCommand.IsSave or IsPostAction(LAction) or LIsPost;
      AddCommand(AList, LCommand, ASender);
    end;
    if LControl is TWinControl then
      CollectCommandControls(TWinControl(LControl), ARoot, AList, ASender);
  end;
end;

procedure ClickCommand(const ACommand: THelpChatVclCommand);
begin
  if Assigned(ACommand.Adapter) then
    ACommand.Adapter.Press(ACommand)
  else
    TControlAccess(ACommand.Control).Click;
end;

{ the skill "menus": whatever is bound to an action }

// The action a component is bound to: a published property named Action, of
// any class, holding a TBasicAction - a TMenuItem, a TToolButton, a control
// of a third party alike.
function BoundAction(const AComponent: TComponent): TBasicAction;
var
  LObject: TObject;
begin
  LObject := HelpChatPropObject(AComponent, 'Action');
  if LObject is TBasicAction then
    Result := TBasicAction(LObject)
  else
    Result := nil;
end;

// The menu bar the items of a form are reached from: its own, and for an MDI
// child the one of the main form too, where its items are merged.
function MenuItemOfForm(const AItem: TMenuItem; const AForm: TCustomForm): Boolean;
var
  LRoot: TMenuItem;
begin
  LRoot := AItem;
  while Assigned(LRoot.Parent) do
    LRoot := LRoot.Parent;
  Result := (Assigned(AForm.Menu) and (LRoot = AForm.Menu.Items)) or
    ((AForm is TForm) and (TForm(AForm).FormStyle = fsMDIChild) and
     Assigned(Application.MainForm) and Assigned(Application.MainForm.Menu) and
     (LRoot = Application.MainForm.Menu.Items));
end;

// An item the user can choose now: visible and enabled up to the bar, no
// line, no item that only opens a submenu.
function MenuItemReachable(const AItem: TMenuItem; const AForm: TCustomForm): Boolean;
var
  LItem: TMenuItem;
begin
  Result := False;
  if not Assigned(AForm) or AItem.IsLine or (AItem.Count > 0) or not MenuItemOfForm(AItem, AForm) then
    Exit;
  LItem := AItem;
  while Assigned(LItem.Parent) do
  begin
    if not LItem.Visible or not LItem.Enabled then
      Exit;
    LItem := LItem.Parent;
  end;
  Result := True;
end;

// "File > Export": the captions from the bar down.
function MenuItemPath(const AItem: TMenuItem): string;
var
  LItem: TMenuItem;
begin
  Result := '';
  LItem := AItem;
  while Assigned(LItem) and Assigned(LItem.Parent) do
  begin
    if Result = '' then
      Result := HelpChatCleanCaption(LItem.Caption)
    else
      Result := HelpChatCleanCaption(LItem.Caption) + ' > ' + Result;
    LItem := LItem.Parent;
  end;
end;

// A control the user can reach now, inside the root and not of the chat: a
// windowed one that can take the focus - which a control on a tab that is
// not in front cannot -, a graphic one shown and enabled up to the root.
function ActionControlReachable(const AControl: TControl; const ARoot: TWinControl): Boolean;
begin
  if (AControl = ARoot) or not ARoot.ContainsControl(AControl) or IsInsideChat(AControl) then
    Exit(False);
  if AControl is TWinControl then
    Result := TWinControl(AControl).CanFocus
  else
    Result := IsShown(AControl) and IsEnabledChain(AControl, ARoot);
end;

// The action may run now: its OnUpdate asked first, as the VCL does before a
// menu drops down.
function ActionAvailable(const AAction: TBasicAction): Boolean;
begin
  AAction.Update;
  Result := not (AAction is TCustomAction) or
    (TCustomAction(AAction).Enabled and TCustomAction(AAction).Visible);
end;

procedure CollectActionCommands(const ARoot: TWinControl; const AList: THelpChatSkillCommandList;
  const ASender: TObject);
var
  LForm: TCustomForm;
  LSeen: TList<TBasicAction>;

  procedure Consider(const AComponent: TComponent);
  var
    LAction: TBasicAction;
    LCommand: THelpChatVclCommand;
    LIsPost, LMoves: Boolean;
    LBindSource: TObject;
    LName: string;
  begin
    LAction := BoundAction(AComponent);
    if (LAction = nil) or LSeen.Contains(LAction) then
      Exit;
    if AComponent is TMenuItem then
    begin
      if (ARoot <> LForm) or not MenuItemReachable(TMenuItem(AComponent), LForm) then
        Exit;
    end
    else if not (AComponent is TControl) or
      not ActionControlReachable(TControl(AComponent), ARoot) then
      Exit;
    // One entry per action, whatever is bound to it: asked once.
    LSeen.Add(LAction);
    if not ActionAvailable(LAction) then
      Exit;
    // What the buttons may not do, the menus may not either.
    if ActionMovesWhileEditing(LAction, ARoot) then
      Exit;
    LIsPost := False;
    if HelpChatBindNavigateAction(LAction, LIsPost, LMoves, LBindSource) and LMoves and
      HelpChatBindSourceEditing(LBindSource) then
      Exit;
    LCommand := THelpChatVclCommand.Create;
    LCommand.Component := AComponent;
    LCommand.Action := LAction;
    LCommand.NavigatorButton := -1;
    if AComponent is TControl then
      LCommand.Control := TControl(AComponent);
    LCommand.Id := LAction.Name;
    if LCommand.Id = '' then
      LCommand.Id := AComponent.Name;
    if LCommand.Id = '' then
      LCommand.Id := 'command';
    if AComponent is TMenuItem then
      LCommand.Caption := MenuItemPath(TMenuItem(AComponent))
    else if AComponent is TControl then
      LCommand.Caption := HelpChatCleanCaption(ControlCaption(TControl(AComponent)));
    if (LCommand.Caption = '') and (LAction is TCustomAction) then
      LCommand.Caption := HelpChatCleanCaption(TCustomAction(LAction).Caption);
    if (LCommand.Caption = '') and (AComponent is TControl) and (TControl(AComponent).Hint <> '') then
      LCommand.Caption := HelpChatCleanCaption(GetShortHint(TControl(AComponent).Hint));
    if LCommand.Caption = '' then
      LCommand.Caption := LCommand.Id;
    if LAction is TCustomAction then
    begin
      LCommand.Hint := Trim(GetLongHint(TCustomAction(LAction).Hint));
      if TCustomAction(LAction).ShortCut <> 0 then
        LCommand.ShortCut := ShortCutToText(TCustomAction(LAction).ShortCut);
    end;
    if SameText(LCommand.Hint, LCommand.Caption) then
      LCommand.Hint := '';
    LName := LAction.Name;
    LCommand.IsSave := HelpChatLooksLikeSave(LCommand.Caption, LName) or IsPostAction(LAction) or
      LIsPost;
    AddCommand(AList, LCommand, ASender);
  end;

  procedure VisitOwned(const AOwner: TComponent);
  var
    I: Integer;
  begin
    for I := 0 to AOwner.ComponentCount - 1 do
    begin
      Consider(AOwner.Components[I]);
      // A frame owns its own components.
      if AOwner.Components[I].ComponentCount > 0 then
        VisitOwned(AOwner.Components[I]);
    end;
  end;

  // The controls nobody owns, created in code with a parent only.
  procedure VisitControls(const AParent: TWinControl);
  var
    I: Integer;
  begin
    for I := 0 to AParent.ControlCount - 1 do
    begin
      Consider(AParent.Controls[I]);
      if AParent.Controls[I] is TWinControl then
        VisitControls(TWinControl(AParent.Controls[I]));
    end;
  end;

begin
  LForm := GetParentForm(ARoot);
  LSeen := TList<TBasicAction>.Create;
  try
    if Assigned(LForm) then
      VisitOwned(LForm);
    VisitControls(ARoot);
  finally
    LSeen.Free;
  end;
end;

procedure RunActionCommandOf(const ACommand: THelpChatVclCommand);
begin
  // As the user would: the click of the item or of the control runs its
  // action through its action link, with the component as ActionComponent.
  if ACommand.Component is TMenuItem then
    TMenuItem(ACommand.Component).Click
  else if Assigned(ACommand.Control) then
    TControlAccess(ACommand.Control).Click
  else
    ACommand.Action.Execute;
end;

{ TVclScreen }

constructor TVclScreen.Create(const ARoot: TWinControl; const ASender: TObject);
begin
  inherited Create(ASender);
  FRoot := ARoot;
end;

function TVclScreen.Title: string;
begin
  Result := RootCaption(FRoot);
end;

function TVclScreen.TypeName: string;
begin
  Result := FRoot.ClassName;
end;

function TVclScreen.Identity: string;
begin
  Result := Format('%s:%s:%p', [FRoot.ClassName, FRoot.Name, Pointer(FRoot)]);
end;

function TVclScreen.Fields: THelpChatDataFieldList;
var
  LFields: TObjectList<THelpChatVclField>;
  LField: THelpChatVclField;
begin
  Result := THelpChatDataFieldList.Create(True);
  LFields := HelpChatVclCollectFields(FRoot, Sender);
  try
    LFields.OwnsObjects := False;
    for LField in LFields do
      Result.Add(LField);
  finally
    LFields.Free;
  end;
end;

function TVclScreen.Lists: TArray<THelpChatDataList>;
var
  LFields: THelpChatDataFieldList;
  LField: THelpChatDataField;
  LItem: THelpChatDataList;
  LKnown: Boolean;
  LRefused: TList<TDataSet>;
  I, J: Integer;
begin
  Result := nil;
  // The data sets the application refused: refusing the navigator is not
  // refusing the grid, so at the end only those no accepted list shows count.
  LRefused := TList<TDataSet>.Create;
  try
    CollectListControls(FRoot, Result, Sender, LRefused);
    // The grids and the lists a LiveBindings link fills with a data set.
    CollectBoundLists(FRoot, Result, Sender, LRefused);
    for I := LRefused.Count - 1 downto 0 do
      for J := 0 to High(Result) do
        if Result[J].DataSet = LRefused[I] then
        begin
          LRefused.Delete(I);
          Break;
        end;
    // The record of a form with no grid is a list of one too, to count and move.
    LFields := Fields;
    try
      for LField in LFields do
        if (LField.DataSet <> nil) and (LRefused.IndexOf(LField.DataSet) < 0) then
        begin
          LKnown := False;
          for I := 0 to High(Result) do
            LKnown := LKnown or (Result[I].DataSet = LField.DataSet);
          if not LKnown then
          begin
            LItem := Default(THelpChatDataList);
            LItem.DataSet := LField.DataSet;
            LItem.Id := HelpChatDataSetName(LField.DataSet);
            LItem.Caption := LItem.Id;
            if AcceptList(Sender, nil, LItem, LRefused) then
              Result := Result + [LItem];
          end;
        end;
    finally
      LFields.Free;
    end;
  finally
    LRefused.Free;
  end;
end;

function TVclScreen.Pages: TArray<THelpChatSkillPage>;
begin
  Result := nil;
  CollectSheets(FRoot, FRoot, Result);
end;

function TVclScreen.ActivatePage(const APage: THelpChatSkillPage): string;
var
  LChain: TList<TTabSheet>;
  LControl: TControl;
  LSheet: TTabSheet;
  LPageControl: TPageControlAccess;
  LForm: TCustomForm;
begin
  Result := '';
  // From the outermost page in: an inner tab shows only when its page does.
  LChain := TList<TTabSheet>.Create;
  try
    LControl := TTabSheet(APage.Control);
    while Assigned(LControl) and (LControl <> FRoot) do
    begin
      if LControl is TTabSheet then
        LChain.Insert(0, TTabSheet(LControl));
      LControl := LControl.Parent;
    end;
    for LSheet in LChain do
    begin
      LPageControl := TPageControlAccess(LSheet.PageControl);
      if LPageControl.ActivePage = LSheet then
        Continue;
      // As a click on the tab: OnChanging may refuse, OnChange follows. Not
      // through Change, which takes the page back from the tab index of the
      // control - the one of before.
      if not LPageControl.CanChange then
        Exit(Format('The screen refused to leave the page "%s".',
          [HelpChatCleanCaption(LPageControl.ActivePage.Caption)]));
      // The VCL keeps the page when the focus is inside it and cannot be
      // moved to the sheet (a form that is not active): it is the user's
      // caret, so it goes to the page shown, as a click would take it.
      LForm := GetParentForm(LPageControl);
      if Assigned(LForm) and Assigned(LPageControl.ActivePage) and
        LPageControl.ActivePage.ContainsControl(LForm.ActiveControl) then
        LForm.ActiveControl := nil;
      LPageControl.ActivePage := LSheet;
      if LPageControl.ActivePage <> LSheet then
        Exit(Format('The screen did not show the page "%s".', [HelpChatCleanCaption(LSheet.Caption)]));
      if Assigned(LPageControl.OnChange) then
        LPageControl.OnChange(LPageControl);
    end;
  finally
    LChain.Free;
  end;
end;

function TVclScreen.Commands: THelpChatSkillCommandList;
begin
  Result := THelpChatSkillCommandList.Create(True);
  CollectCommandControls(FRoot, FRoot, Result, Sender);
end;

procedure TVclScreen.Press(const ACommandId: string; const AQueued: Boolean);
var
  LRoot: TWinControl;
  LSender: TObject;
  LClick: TThreadProcedure;
begin
  LRoot := FRoot;
  LSender := Sender;
  // Looked up again when it is clicked: with AQueued the screen may have
  // changed meanwhile, and a button that vanished is not pressed.
  LClick :=
    procedure
    var
      LCommands: THelpChatSkillCommandList;
      LCommand: THelpChatSkillCommand;
      I: Integer;
      LAlive: Boolean;
    begin
      LAlive := False;
      for I := 0 to Screen.CustomFormCount - 1 do
        LAlive := LAlive or (Screen.CustomForms[I] = LRoot) or
          (Screen.CustomForms[I] = GetParentForm(LRoot));
      if not LAlive then
        Exit;
      LCommands := THelpChatSkillCommandList.Create(True);
      try
        CollectCommandControls(LRoot, LRoot, LCommands, LSender);
        for LCommand in LCommands do
          if SameText(LCommand.Id, ACommandId) then
          begin
            ClickCommand(THelpChatVclCommand(LCommand));
            Break;
          end;
      finally
        LCommands.Free;
      end;
    end;
  // After the answer: a button that opens a modal window would otherwise
  // keep the model waiting until the user closes it.
  if AQueued then
    TThread.ForceQueue(nil, LClick)
  else
    LClick;
end;

function TVclScreen.ActionCommands: THelpChatSkillCommandList;
begin
  Result := THelpChatSkillCommandList.Create(True);
  CollectActionCommands(FRoot, Result, Sender);
end;

procedure TVclScreen.RunActionCommand(const ACommandId: string; const AQueued: Boolean);
var
  LRoot: TWinControl;
  LSender: TObject;
  LRun: TThreadProcedure;
begin
  LRoot := FRoot;
  LSender := Sender;
  // Looked up again when it runs: with AQueued the screen may have changed
  // meanwhile, and a command that is no longer offered is not run.
  LRun :=
    procedure
    var
      LCommands: THelpChatSkillCommandList;
      LCommand: THelpChatSkillCommand;
      I: Integer;
      LAlive: Boolean;
    begin
      LAlive := False;
      for I := 0 to Screen.CustomFormCount - 1 do
        LAlive := LAlive or (Screen.CustomForms[I] = LRoot) or
          (Screen.CustomForms[I] = GetParentForm(LRoot));
      if not LAlive then
        Exit;
      LCommands := THelpChatSkillCommandList.Create(True);
      try
        CollectActionCommands(LRoot, LCommands, LSender);
        for LCommand in LCommands do
          if SameText(LCommand.Id, ACommandId) then
          begin
            RunActionCommandOf(THelpChatVclCommand(LCommand));
            Break;
          end;
      finally
        LCommands.Free;
      end;
    end;
  // After the answer: an action that opens a modal window would otherwise
  // keep the model waiting until the user closes it.
  if AQueued then
    TThread.ForceQueue(nil, LRun)
  else
    LRun;
end;

{ TVclScreenProvider }

class function TVclScreenProvider.SupportsActionCommands: Boolean;
begin
  Result := True;
end;

class function TVclScreenProvider.Supports(const AHost: TComponent): Boolean;
begin
  // Any host but a FireMonkey one, whose screen these controls are not.
  Result := not Assigned(AHost) or not AHost.QualifiedClassName.StartsWith('FMX.', True);
end;

class function TVclScreenProvider.CreateScreen(const AHost: TComponent): THelpChatScreen;
var
  LTarget: TWinControl;
begin
  LTarget := HelpChatVclTarget(AHost);
  if Assigned(LTarget) then
    Result := TVclScreen.Create(LTarget, AHost)
  else
    Result := nil;
end;

{ the public functions }

function NewScreen(const ARoot: TWinControl; const ASender: TObject): TVclScreen;
begin
  if ARoot = nil then
    raise Exception.Create(MSG_NO_FORM);
  Result := TVclScreen.Create(ARoot, ASender);
end;

function HelpChatVclDescribeForm(const ARoot: TWinControl; const AHideValues: Boolean;
  const ASender: TObject): string;
var
  LScreen: TVclScreen;
begin
  LScreen := NewScreen(ARoot, ASender);
  try
    Result := HelpChatScreenDescribe(LScreen, AHideValues);
  finally
    LScreen.Free;
  end;
end;

function HelpChatVclFillForm(const ARoot: TWinControl; const AValues: TJSONObject;
  const AMode: THelpChatFillMode; const AHideValues: Boolean;
  const ASnapshot: TDictionary<string, string>; const ASender: TObject): string;
var
  LScreen: TVclScreen;
begin
  LScreen := NewScreen(ARoot, ASender);
  try
    Result := HelpChatScreenFill(LScreen, AValues, AMode, AHideValues, ASnapshot);
  finally
    LScreen.Free;
  end;
end;

function HelpChatVclCancelEdit(const ARoot: TWinControl;
  const ASnapshot: TDictionary<string, string>; const ASender: TObject): string;
var
  LScreen: TVclScreen;
begin
  LScreen := NewScreen(ARoot, ASender);
  try
    Result := HelpChatScreenCancel(LScreen, ASnapshot);
  finally
    LScreen.Free;
  end;
end;

function HelpChatVclFindChoice(const ARoot: TWinControl; const AFieldId, AText: string;
  const ASender: TObject): string;
var
  LScreen: TVclScreen;
begin
  LScreen := NewScreen(ARoot, ASender);
  try
    Result := HelpChatScreenFindChoice(LScreen, AFieldId, AText);
  finally
    LScreen.Free;
  end;
end;

function HelpChatVclListCommands(const ARoot: TWinControl; const ASender: TObject): string;
var
  LScreen: TVclScreen;
begin
  LScreen := NewScreen(ARoot, ASender);
  try
    Result := HelpChatScreenListCommands(LScreen);
  finally
    LScreen.Free;
  end;
end;

function HelpChatVclPressCommand(const ARoot: TWinControl; const ACommand: string;
  const AQueued: Boolean; const ASender: TObject): string;
var
  LScreen: TVclScreen;
begin
  LScreen := NewScreen(ARoot, ASender);
  try
    Result := HelpChatScreenPress(LScreen, ACommand, AQueued);
  finally
    LScreen.Free;
  end;
end;

function HelpChatVclListActionCommands(const ARoot: TWinControl; const ASender: TObject): string;
var
  LScreen: TVclScreen;
begin
  LScreen := NewScreen(ARoot, ASender);
  try
    Result := HelpChatScreenListActionCommands(LScreen);
  finally
    LScreen.Free;
  end;
end;

function HelpChatVclRunActionCommand(const ARoot: TWinControl; const ACommand: string;
  const AQueued: Boolean; const ASender: TObject): string;
var
  LScreen: TVclScreen;
begin
  LScreen := NewScreen(ARoot, ASender);
  try
    Result := HelpChatScreenRunActionCommand(LScreen, ACommand, AQueued);
  finally
    LScreen.Free;
  end;
end;

function HelpChatVclCountRecords(const ARoot: TWinControl; const AList: string): string;
var
  LScreen: TVclScreen;
begin
  LScreen := NewScreen(ARoot, nil);
  try
    Result := HelpChatScreenCount(LScreen, AList);
  finally
    LScreen.Free;
  end;
end;

function HelpChatVclFindRecord(const ARoot: TWinControl; const AText, AField, AList: string;
  const AHideValues: Boolean): string;
var
  LScreen: TVclScreen;
begin
  LScreen := NewScreen(ARoot, nil);
  try
    Result := HelpChatScreenFindRecord(LScreen, AText, AField, AList, AHideValues);
  finally
    LScreen.Free;
  end;
end;

function HelpChatVclPagesText(const ARoot: TWinControl): string;
var
  LScreen: TVclScreen;
begin
  LScreen := NewScreen(ARoot, nil);
  try
    Result := HelpChatScreenPagesText(LScreen);
  finally
    LScreen.Free;
  end;
end;

function HelpChatVclShowPage(const ARoot: TWinControl; const APage: string): string;
var
  LScreen: TVclScreen;
begin
  LScreen := NewScreen(ARoot, nil);
  try
    Result := HelpChatScreenShowPage(LScreen, APage);
  finally
    LScreen.Free;
  end;
end;

initialization
  GOptions := THelpChatVclSkillOptions.Create;
  GAdapters := TList<THelpChatVclFieldAdapterClass>.Create;
  // Asked from the last: the data-aware one before the plain edit it may be.
  RegisterHelpChatVclFieldAdapter(TEditAdapter);
  RegisterHelpChatVclFieldAdapter(TComboAdapter);
  RegisterHelpChatVclFieldAdapter(TCheckAdapter);
  RegisterHelpChatVclFieldAdapter(TRadioGroupAdapter);
  RegisterHelpChatVclFieldAdapter(TRadioButtonAdapter);
  RegisterHelpChatVclFieldAdapter(TDatePickerAdapter);
  RegisterHelpChatVclFieldAdapter(THelpChatVclDataAwareAdapter);
  GCommandAdapters := TList<THelpChatVclCommandAdapterClass>.Create;
  // Before any of the application, which are then asked first.
  RegisterHelpChatVclCommandAdapter(TButtonCommandAdapter);
  RegisterHelpChatVclCommandAdapter(TBindNavigatorCommandAdapter);
  RegisterHelpChatVclCommandAdapter(TDBNavigatorCommandAdapter);
  HelpChatRegisterScreenProvider(TVclScreenProvider);

finalization
  HelpChatUnregisterScreenProvider(TVclScreenProvider);
  FreeAndNil(GCommandAdapters);
  FreeAndNil(GAdapters);
  FreeAndNil(GOptions);

end.
