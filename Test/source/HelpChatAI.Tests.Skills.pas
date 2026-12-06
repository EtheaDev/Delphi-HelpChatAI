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
///  The skills: the registry and the set an assistant attaches (RTL), the
///  confirmation an action may describe itself, and the VCL skills on real
///  forms built here - plain controls, data-aware ones over a
///  <c>TFDMemTable</c>, buttons, pages.
/// </summary>
unit HelpChatAI.Tests.Skills;

interface

uses
  System.Classes,
  Vcl.Forms, Vcl.Controls, Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.ComCtrls,
  Vcl.DBCtrls, Vcl.DBGrids, Vcl.ActnList, Vcl.DBActns, Data.DB,
  FireDAC.Comp.Client,
  DUnitX.TestFramework;

type
  [TestFixture]
  TSkillRegistryTests = class
  public
    [Test] procedure TheVclSkills_AreRegistered;
    [Test] procedure SkillSet_AddsTheActions_AndTakesThemAway;
    [Test] procedure SkillSet_TheApplicationsActionWins;
    [Test] procedure SkillSet_AnActionAddedLater_SurvivesDetach;
    [Test] procedure SkillSet_NamingASkill_AllowsItsActions;
    [Test] procedure SkillSet_UnknownName_IsSkipped;
    [Test] procedure Settings_Skills_StringOrArray_RoundTrip;
    [Test] procedure Diagnostics_UnknownSkill_IsAWarning;
    [Test] procedure Action_OnDisplay_ReplacesSummaryAndValues;
    [Test] procedure Helpers_ParseWhatTheModelWrites;
    [Test] procedure SkillActionNames_AreFoundByName;
    [Test] procedure Menus_IsRegistered_AndAddsItsTwoActions;
  end;

  [TestFixture]
  TVclSkillTests = class
  strict private
    FForm: TForm;
    FCalcClicked: Integer;
    FPages: TPageControl;
    FTabGeneral, FTabNotes, FTabPrivate: TTabSheet;
    FFirst, FPassword: TEdit;
    FCity: TComboBox;
    FNews: TCheckBox;
    FSize: TRadioGroup;
    FColour: TGroupBox;
    FRed, FBlue: TRadioButton;
    FBirth: TDateTimePicker;
    FPrivate: TMemo;
    // data-aware
    FTable, FRegions: TFDMemTable;
    FSource, FRegionSource: TDataSource;
    procedure CalcClick(Sender: TObject);
    procedure BuildPlainForm;
    procedure BuildDataForm;
  public
    [TearDown] procedure TearDown;
    [Test] procedure Fields_CaptionsTypesAndOrder;
    [Test] procedure Fields_DisabledAndHidden_AreLeftOut;
    [Test] procedure Describe_SaysTypesFlagsValuesAndPages;
    [Test] procedure Fill_PlainControls_AndCancelPutsThemBack;
    [Test] procedure Fill_ReportsWhatItCouldNotDo;
    [Test] procedure Fill_Memo_KeepsTheLines;
    [Test] procedure DataAware_FillMemo_KeepsTheLines;
    [Test] procedure DataAware_Describe_ReadsTheField;
    [Test] procedure DataAware_APasswordEdit_IsNeverRead;
    [Test] procedure Lookup_BeingEdited_IsNeitherPostedNorCancelled;
    [Test] procedure DataAware_FillInsert_NeverPosts_AndCancelDropsIt;
    [Test] procedure DataAware_Lookup_ByDescription_WritesTheCode;
    [Test] procedure DataAware_NoAutoEdit_CurrentModeRefuses;
    [Test] procedure Records_CountAndFind_RefusingWhileEditing;
    [Test] procedure Records_FindRecord_NeitherSearchesNorReportsAPassword;
    [Test] procedure Commands_LeaveOutTheSaves_AndPress;
    [Test] procedure Commands_WhileEditing_LeaveOutWhatMovesTheRecord;
    [Test] procedure Commands_TheDBNavigator_IsPressedThroughItsNavigateBtn;
    [Test] procedure CommandAdapter_ThirdPartyButtons_ListedAndPressedOnlyOnceRegistered;
    [Test] procedure CommandAdapter_APublishedModalResultOK_IsASave;
    [Test] procedure CommandAdapter_ThirdPartyNavigator_KeepsTheRulesOfANavigator;
    [Test] procedure CommandAdapter_TheOneRegisteredLast_IsAskedFirst;
    [Test] procedure ListEvent_ThirdPartyGrid_CaptionAndSearchFieldsAreCorrected;
    [Test] procedure ListEvent_TheGridsSearchFieldsBeatTheNavigator_InEitherOrder;
    [Test] procedure ListEvent_ARefusedDataSet_IsNotReAddedAsTheRecordOfTheForm;
    [Test] procedure ListEvent_RefusingTheNavigator_IsNotRefusingTheGrid;
    [Test] procedure ListEvent_TheRecordOfAForm_IsOfferedWithNoControl;
    [Test] procedure ListEvent_WhatComesBack_IsChecked;
    [Test] procedure Pages_ShowANestedPage;
    [Test] procedure DataAware_MapList_SplitsTextAndValue;
    [Test] procedure DataAware_Adapter_CanBeInherited;
    [Test] procedure PropHelpers_ReadPublishedProperties;
    [Test] procedure Menus_ListWhatIsBoundToAnAction_AndCanBeReached;
    [Test] procedure Menus_RunTheItem_AsTheUserWould;
  end;

implementation

uses
  System.SysUtils, System.JSON, System.Generics.Collections, System.DateUtils,
  System.TypInfo, FireDAC.Comp.DataSet, FireDAC.Stan.Intf,
  HelpChatAI.Actions, HelpChatAI.Skills, HelpChatAI.Skills.Screen, HelpChatAI.Settings, HelpChatAI.Diagnostics,
  HelpChatAI.Messages,
  Vcl.Buttons, Vcl.Menus,
  Vcl.HelpChatAI.Skills;

{ TSkillRegistryTests }

procedure TSkillRegistryTests.TheVclSkills_AreRegistered;
begin
  Assert.IsTrue(HelpChatIsSkillRegistered('forms'));
  Assert.IsTrue(HelpChatIsSkillRegistered('Commands'), 'case apart');
  Assert.IsTrue(HelpChatIsSkillRegistered('records'));
  Assert.IsTrue(HelpChatIsSkillRegistered('pages'));
  Assert.IsFalse(HelpChatIsSkillRegistered('telepathy'));
  Assert.AreNotEqual('', HelpChatSkillDescription('forms'));
end;

procedure TSkillRegistryTests.Menus_IsRegistered_AndAddsItsTwoActions;
var
  LBroker: THelpChatActionBroker;
  LRef: IHelpChatActionInvoker;
  LSet: THelpChatSkillSet;
begin
  Assert.IsTrue(HelpChatIsSkillRegistered(HELPCHAT_SKILL_MENUS));
  Assert.AreNotEqual('', HelpChatSkillDescription(HELPCHAT_SKILL_MENUS));
  LBroker := THelpChatActionBroker.Create;
  LRef := LBroker;
  LSet := THelpChatSkillSet.Create;
  try
    LSet.Attach(nil, LBroker, ['commands']);
    Assert.IsNull(LBroker.Find('list_menu_commands'), 'not named: an application sees what it saw');
    LSet.Attach(nil, LBroker, ['commands', 'menus']);
    Assert.IsNotNull(LBroker.Find('list_menu_commands'));
    Assert.IsNotNull(LBroker.Find('run_menu_command'));
    Assert.IsFalse(LBroker.Find('list_menu_commands').Confirm, 'listing changes nothing');
    Assert.IsTrue(LBroker.Find('run_menu_command').Confirm, 'running asks');
  finally
    LSet.Free;
  end;
end;

procedure TSkillRegistryTests.SkillSet_AddsTheActions_AndTakesThemAway;
var
  LBroker: THelpChatActionBroker;
  LRef: IHelpChatActionInvoker;
  LSet: THelpChatSkillSet;
begin
  LBroker := THelpChatActionBroker.Create;
  LRef := LBroker;
  LSet := THelpChatSkillSet.Create;
  try
    LBroker.Add('open_screen', 'Opens a screen.',
      procedure(const AArgs: THelpChatActionArgs; var AResult: string) begin end, False);
    LSet.Attach(nil, LBroker, ['forms', 'pages']);
    Assert.AreEqual(2, Length(LSet.Names));
    Assert.IsNotNull(LBroker.Find('describe_form'));
    Assert.IsNotNull(LBroker.Find('fill_form'));
    Assert.IsNotNull(LBroker.Find('cancel_edit'));
    Assert.IsNotNull(LBroker.Find('show_page'));
    Assert.IsNull(LBroker.Find('press_command'), 'commands was not named');
    Assert.IsTrue(LBroker.Find('fill_form').Confirm, 'filling asks');
    Assert.IsFalse(LBroker.Find('describe_form').Confirm, 'describing changes nothing');
    LSet.Detach;
    Assert.IsNull(LBroker.Find('describe_form'));
    Assert.IsNotNull(LBroker.Find('open_screen'), 'what the application registered stays');
  finally
    LSet.Free;
  end;
end;

procedure TSkillRegistryTests.SkillSet_TheApplicationsActionWins;
var
  LBroker: THelpChatActionBroker;
  LRef: IHelpChatActionInvoker;
  LSet: THelpChatSkillSet;
begin
  LBroker := THelpChatActionBroker.Create;
  LRef := LBroker;
  LSet := THelpChatSkillSet.Create;
  try
    LBroker.Add('describe_form', 'Mine.',
      procedure(const AArgs: THelpChatActionArgs; var AResult: string) begin end, False);
    LSet.Attach(nil, LBroker, ['forms']);
    Assert.AreEqual('Mine.', LBroker.Find('describe_form').Description);
    LSet.Detach;
    Assert.IsNotNull(LBroker.Find('describe_form'), 'the skill never takes away what it did not add');
  finally
    LSet.Free;
  end;
end;

procedure TSkillRegistryTests.SkillSet_AnActionAddedLater_SurvivesDetach;
var
  LBroker: THelpChatActionBroker;
  LRef: IHelpChatActionInvoker;
  LSet: THelpChatSkillSet;
begin
  // A component active from the form file attaches its skills in Loaded,
  // before FormCreate registers the actions of the application: one of them
  // under the name of a skill's replaces it, and must not go with the skill.
  LBroker := THelpChatActionBroker.Create;
  LRef := LBroker;
  LSet := THelpChatSkillSet.Create;
  try
    LSet.Attach(nil, LBroker, ['pages']);
    Assert.IsNotNull(LBroker.Find('show_page'));
    LBroker.Add('show_page', 'Mine.',
      procedure(const AArgs: THelpChatActionArgs; var AResult: string) begin end, False);
    LSet.Detach;
    Assert.IsNotNull(LBroker.Find('show_page'), 'the action of the application stays');
    Assert.AreEqual('Mine.', LBroker.Find('show_page').Description);
    Assert.IsNull(LBroker.Find('list_pages'), 'what the skill added goes');
  finally
    LSet.Free;
  end;
end;

procedure TSkillRegistryTests.SkillSet_NamingASkill_AllowsItsActions;
var
  LBroker: THelpChatActionBroker;
  LRef: IHelpChatActionInvoker;
  LSet: THelpChatSkillSet;
begin
  LBroker := THelpChatActionBroker.Create;
  LRef := LBroker;
  LSet := THelpChatSkillSet.Create;
  try
    LBroker.Add('open_screen', 'Opens a screen.',
      procedure(const AArgs: THelpChatActionArgs; var AResult: string) begin end, False);
    LBroker.Allowed := ['open_screen'];
    LSet.Attach(nil, LBroker, ['pages']);
    Assert.IsNotNull(LBroker.Resolve('show_page'));
    Assert.IsNotNull(LBroker.Resolve('open_screen'));
  finally
    LSet.Free;
  end;
end;

procedure TSkillRegistryTests.SkillSet_UnknownName_IsSkipped;
var
  LBroker: THelpChatActionBroker;
  LRef: IHelpChatActionInvoker;
  LSet: THelpChatSkillSet;
begin
  LBroker := THelpChatActionBroker.Create;
  LRef := LBroker;
  LSet := THelpChatSkillSet.Create;
  try
    LSet.Attach(nil, LBroker, ['telepathy', 'records']);
    Assert.AreEqual(1, Length(LSet.Names));
    Assert.AreEqual(1, Length(LSet.Unknown));
    Assert.AreEqual('telepathy', LSet.Unknown[0]);
    Assert.IsNotNull(LBroker.Find('count_records'));
  finally
    LSet.Free;
  end;
end;

procedure TSkillRegistryTests.Settings_Skills_StringOrArray_RoundTrip;
var
  LSettings, LCopy: THelpChatSettings;
begin
  LSettings := THelpChatSettings.Create;
  LCopy := THelpChatSettings.Create;
  try
    LSettings.LoadFromJSON('{"Skills": "forms"}');
    Assert.AreEqual('forms', LSettings.Skills);
    LSettings.Profile := 'Sales';
    LSettings.LoadFromJSON('{"Skills": "forms", ' +
      '"Profiles": {"Sales": {"Skills": ["forms", "commands"]}}}');
    Assert.AreEqual('forms, commands', LSettings.Skills);
    Assert.AreEqual(2, Length(LSettings.ResolveSkills));
    LCopy.Assign(LSettings);
    Assert.AreEqual('forms, commands', LCopy.Skills);
    LCopy.Skills := '';
    LCopy.LoadFromJSON(LSettings.SaveToJSON);
    Assert.AreEqual('forms, commands', LCopy.Skills);
  finally
    LCopy.Free;
    LSettings.Free;
  end;
end;

procedure TSkillRegistryTests.Diagnostics_UnknownSkill_IsAWarning;
var
  LSettings: THelpChatSettings;
  LIssue: THelpChatIssue;
  LFound: Boolean;
begin
  LSettings := THelpChatSettings.Create;
  try
    LSettings.Skills := 'forms, telepathy';
    LFound := False;
    for LIssue in HelpChatCheckSettings(LSettings) do
      if LIssue.Topic = 'Skills' then
      begin
        Assert.AreEqual(hikWarning, LIssue.Kind);
        Assert.Contains(LIssue.Text, '"telepathy"');
        Assert.DoesNotContain(LIssue.Text, '"forms"');
        LFound := True;
      end;
    Assert.IsTrue(LFound);
  finally
    LSettings.Free;
  end;
end;

procedure TSkillRegistryTests.Action_OnDisplay_ReplacesSummaryAndValues;
var
  LBroker: THelpChatActionBroker;
  LRef: IHelpChatActionInvoker;
  LAction: THelpChatAction;
  LArgs: THelpChatActionArgs;
  LPairs: TArray<TPair<string, string>>;
begin
  LBroker := THelpChatActionBroker.Create;
  LRef := LBroker;
  LAction := LBroker.Add('fill', 'Fills a form, said to the model at length.',
    [THelpChatActionParam.Create('values', 'JSON object')],
    procedure(const AArgs: THelpChatActionArgs; var AResult: string) begin end);
  LArgs := THelpChatActionArgs.Create('{"values": {"edName": "Mario"}}');
  try
    Assert.AreEqual('Fills a form, said to the model at length.', LAction.DisplaySummary(LArgs));
    LAction.OnDisplay :=
      procedure(const AArgs: THelpChatActionArgs; var ASummary: string;
        var AValues: TArray<TPair<string, string>>)
      begin
        ASummary := 'Fill the customer?';
        AValues := [TPair<string, string>.Create('Name', 'Mario'#13#10'Rossi')];
      end;
    Assert.AreEqual('Fill the customer?', LAction.DisplaySummary(LArgs));
    LPairs := LArgs.ToDisplayPairs(LAction);
    Assert.AreEqual(1, Length(LPairs));
    Assert.AreEqual('Name', LPairs[0].Key);
    Assert.AreEqual(0, Pos(#13, LPairs[0].Value), 'made safe like any value');
  finally
    LArgs.Free;
  end;
end;

procedure TSkillRegistryTests.Helpers_ParseWhatTheModelWrites;
var
  LBool: Boolean;
  LNumber: Double;
  LDate: TDateTime;
  LValues: TJSONObject;
begin
  Assert.IsTrue(HelpChatParseBoolean('Sì', LBool) and LBool);
  Assert.IsTrue(HelpChatParseBoolean('nein', LBool) and not LBool);
  Assert.IsFalse(HelpChatParseBoolean('maybe', LBool));
  Assert.IsTrue(HelpChatParseNumber('12.5', LNumber));
  Assert.AreEqual(12.5, LNumber, 0.0001);
  Assert.IsTrue(HelpChatParseDateTime('2026-10-19', hfkDate, LDate));
  Assert.AreEqual('2026-10-19', HelpChatFormatDateTime(LDate, hfkDate));
  Assert.IsTrue(HelpChatParseDateTime('2026-10-19 14:30', hfkDateTime, LDate));
  Assert.AreEqual('2026-10-19 14:30', HelpChatFormatDateTime(LDate, hfkDateTime));
  Assert.AreEqual(1, HelpChatMatchChoice(['Milano', 'Roma', 'Monza'], 'roma'));
  Assert.AreEqual(2, HelpChatMatchChoice(['Milano', 'Roma', 'Monza'], 'Mon'));
  Assert.AreEqual(-1, HelpChatMatchChoice(['Milano', 'Roma', 'Monza'], 'M'), 'two of them');
  Assert.AreEqual('Name', HelpChatCleanCaption('&Name *:'));
  Assert.AreEqual('Tom & Jerry', HelpChatCleanCaption('Tom && Jerry'));
  Assert.IsTrue(HelpChatCaptionMarksRequired('Code *:'));
  Assert.IsFalse(HelpChatCaptionMarksRequired('Code:'));
  Assert.AreEqual(hfmInsert, HelpChatParseFillMode('new'));
  Assert.AreEqual(hfmCurrent, HelpChatParseFillMode(''));
  // Models send the object, or a string holding it.
  LValues := HelpChatSkillValues('{"values": {"a": 1}}');
  try
    Assert.AreEqual('1', HelpChatJsonValueText(LValues.GetValue('a')));
  finally
    LValues.Free;
  end;
  LValues := HelpChatSkillValues('{"values": "{\"a\": true}"}');
  try
    Assert.AreEqual('true', HelpChatJsonValueText(LValues.GetValue('a')));
  finally
    LValues.Free;
  end;
  Assert.IsNull(HelpChatSkillValues('{"values": 3}'));
end;

procedure TSkillRegistryTests.SkillActionNames_AreFoundByName;
var
  LNames: TArray<string>;
begin
  LNames := HelpChatSkillActionNames('forms');
  Assert.AreEqual(4, Length(LNames));
  Assert.AreEqual('describe_form', LNames[0]);
  Assert.AreEqual('show_page', HelpChatSkillActionNames('pages')[0]);
  Assert.AreEqual(0, Length(HelpChatSkillActionNames('telepathy')));
  Assert.AreNotEqual(HelpChatSkillDescription('forms', hclEnglish),
    HelpChatSkillDescription('forms', hclItalian), 'it speaks the language of the chat');
end;

{ TVclSkillTests }

procedure TVclSkillTests.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FTable);
  FreeAndNil(FRegions);
  FreeAndNil(FSource);
  FreeAndNil(FRegionSource);
  HelpChatVclSkills.HideFieldValues := False;
  HelpChatVclSkills.OnDescribeList := nil;
end;

procedure TVclSkillTests.CalcClick(Sender: TObject);
begin
  Inc(FCalcClicked);
end;

function DumpFields(const AFields: TObjectList<THelpChatVclField>): string;
var
  LField: THelpChatVclField;
begin
  Result := '';
  for LField in AFields do
    Result := Result + Format('%s/%s/%s/%s; ', [LField.Id, LField.Caption,
      BoolToStr(LField.Required, True), BoolToStr(TWinControl(LField.Control).Showing, True)]);
end;

function NewLabel(const AParent: TWinControl; const ACaption: string; const ALeft, ATop: Integer;
  const AFocus: TWinControl = nil): TLabel;
begin
  Result := TLabel.Create(AParent.Owner);
  Result.Parent := AParent;
  Result.Caption := ACaption;
  Result.SetBounds(ALeft, ATop, 80, 15);
  Result.FocusControl := AFocus;
end;

procedure TVclSkillTests.BuildPlainForm;
var
  LButton: TButton;
  LDisabled, LHidden: TEdit;
  LInner: TPageControl;
  LPublic: TTabSheet;
begin
  FForm := TForm.CreateNew(nil);
  FForm.Caption := 'Customer';
  FForm.Position := poDesigned;
  FForm.SetBounds(-3000, 100, 700, 600);
  FPages := TPageControl.Create(FForm);
  FPages.Parent := FForm;
  FPages.SetBounds(0, 0, 680, 500);
  FTabGeneral := TTabSheet.Create(FForm);
  FTabGeneral.PageControl := FPages;
  FTabGeneral.Caption := '&General';
  FTabNotes := TTabSheet.Create(FForm);
  FTabNotes.PageControl := FPages;
  FTabNotes.Caption := 'Notes';

  FFirst := TEdit.Create(FForm);
  FFirst.Name := 'edFirst';
  FFirst.Parent := FTabGeneral;
  FFirst.SetBounds(100, 10, 150, 21);
  FFirst.MaxLength := 20;
  FFirst.Text := ''; // naming an edit gives it its name as text
  FFirst.Hint := 'The first name, as on the identity card';
  NewLabel(FTabGeneral, 'First &name *:', 10, 12, FFirst);

  FPassword := TEdit.Create(FForm);
  FPassword.Name := 'edPassword';
  FPassword.Parent := FTabGeneral;
  FPassword.SetBounds(100, 40, 150, 21);
  FPassword.PasswordChar := '*';
  FPassword.Text := 'secret';
  NewLabel(FTabGeneral, 'Password', 10, 42); // no FocusControl: the nearest on the left

  FCity := TComboBox.Create(FForm);
  FCity.Name := 'cbCity';
  FCity.Parent := FTabGeneral;
  FCity.SetBounds(100, 70, 150, 21);
  FCity.Style := csDropDownList;
  FCity.Items.Add('Milano');
  FCity.Items.Add('Roma');
  NewLabel(FTabGeneral, 'City', 10, 72, FCity);

  FNews := TCheckBox.Create(FForm);
  FNews.Name := 'chkNews';
  FNews.Parent := FTabGeneral;
  FNews.SetBounds(100, 100, 150, 17);
  FNews.Caption := '&Newsletter';

  FSize := TRadioGroup.Create(FForm);
  FSize.Name := 'rgSize';
  FSize.Parent := FTabGeneral;
  FSize.SetBounds(100, 125, 150, 60);
  FSize.Caption := 'Size';
  FSize.Items.Add('Small');
  FSize.Items.Add('Large');

  FColour := TGroupBox.Create(FForm);
  FColour.Name := 'gbColour';
  FColour.Parent := FTabGeneral;
  FColour.SetBounds(300, 125, 150, 70);
  FColour.Caption := 'Colour';
  FRed := TRadioButton.Create(FForm);
  FRed.Name := 'rbRed';
  FRed.Parent := FColour;
  FRed.SetBounds(10, 20, 100, 17);
  FRed.Caption := 'Red';
  FBlue := TRadioButton.Create(FForm);
  FBlue.Name := 'rbBlue';
  FBlue.Parent := FColour;
  FBlue.SetBounds(10, 40, 100, 17);
  FBlue.Caption := 'Blue';

  FBirth := TDateTimePicker.Create(FForm);
  FBirth.Name := 'dtBirth';
  FBirth.Parent := FTabGeneral;
  FBirth.SetBounds(100, 230, 150, 21);
  FBirth.ShowCheckbox := True;
  FBirth.Checked := False;
  NewLabel(FTabGeneral, 'Birth date', 100, 212); // above it

  LDisabled := TEdit.Create(FForm);
  LDisabled.Name := 'edDisabled';
  LDisabled.Parent := FTabGeneral;
  LDisabled.SetBounds(100, 260, 150, 21);
  LDisabled.Enabled := False;
  LDisabled.Text := '';
  LHidden := TEdit.Create(FForm);
  LHidden.Name := 'edHidden';
  LHidden.Parent := FTabGeneral;
  LHidden.SetBounds(100, 290, 150, 21);
  LHidden.Visible := False;

  LButton := TButton.Create(FForm);
  LButton.Name := 'btnCalc';
  LButton.Parent := FForm;
  LButton.SetBounds(10, 520, 80, 25);
  LButton.Caption := '&Calculate';
  LButton.Hint := 'Computes the discount';
  LButton.OnClick := CalcClick;
  LButton := TButton.Create(FForm);
  LButton.Name := 'btnStore';
  LButton.Parent := FForm;
  LButton.SetBounds(100, 520, 80, 25);
  LButton.Caption := '&Save';
  LButton := TButton.Create(FForm);
  LButton.Name := 'btnClose';
  LButton.Parent := FForm;
  LButton.SetBounds(190, 520, 80, 25);
  LButton.Caption := 'Close';
  LButton.ModalResult := mrOk;

  // Notes > Private: a page inside a page.
  LInner := TPageControl.Create(FForm);
  LInner.Parent := FTabNotes;
  LInner.SetBounds(0, 0, 600, 400);
  LPublic := TTabSheet.Create(FForm);
  LPublic.PageControl := LInner;
  LPublic.Caption := 'Public';
  FTabPrivate := TTabSheet.Create(FForm);
  FTabPrivate.PageControl := LInner;
  FTabPrivate.Caption := 'Private';
  FPrivate := TMemo.Create(FForm);
  FPrivate.Name := 'memPrivate';
  FPrivate.Parent := FTabPrivate;
  FPrivate.SetBounds(10, 10, 300, 100);
  LInner.ActivePage := LPublic;
  FPages.ActivePage := FTabGeneral;
  FForm.Show;
end;

procedure TVclSkillTests.BuildDataForm;
var
  LEdit: TDBEdit;
  LLookup: TDBLookupComboBox;
  LCheck: TDBCheckBox;
  LGrid: TDBGrid;
begin
  FRegions := TFDMemTable.Create(nil);
  FRegions.Name := 'Regions';
  FRegions.FieldDefs.Add('Id', ftInteger);
  FRegions.FieldDefs.Add('Description', ftString, 30);
  FRegions.CreateDataSet;
  FRegions.AppendRecord([1, 'Lombardia']);
  FRegions.AppendRecord([2, 'Piemonte']);
  FRegions.AppendRecord([3, 'Liguria']);
  FRegionSource := TDataSource.Create(nil);
  FRegionSource.DataSet := FRegions;

  FTable := TFDMemTable.Create(nil);
  FTable.Name := 'Customers';
  FTable.FieldDefs.Add('Code', ftString, 10);
  FTable.FieldDefs.Add('CompanyName', ftString, 40);
  FTable.FieldDefs.Add('Region', ftInteger);
  FTable.FieldDefs.Add('Active', ftBoolean);
  FTable.CreateDataSet;
  FTable.FieldByName('Code').Required := True;
  FTable.FieldByName('CompanyName').DisplayLabel := 'Company';
  FTable.AppendRecord(['C1', 'Acme', 1, True]);
  FTable.AppendRecord(['C2', 'Rossi Srl', 2, False]);
  FTable.First;
  FSource := TDataSource.Create(nil);
  FSource.DataSet := FTable;

  FForm := TForm.CreateNew(nil);
  FForm.Caption := 'Customers';
  FForm.Position := poDesigned;
  FForm.SetBounds(-3000, 100, 700, 600);
  LEdit := TDBEdit.Create(FForm);
  LEdit.Name := 'edCode';
  LEdit.Parent := FForm;
  LEdit.SetBounds(100, 10, 100, 21);
  LEdit.DataSource := FSource;
  LEdit.DataField := 'Code';
  NewLabel(FForm, 'Code', 10, 12, LEdit);
  LEdit := TDBEdit.Create(FForm);
  LEdit.Name := 'edCompany';
  LEdit.Parent := FForm;
  LEdit.SetBounds(100, 40, 200, 21);
  LEdit.DataSource := FSource;
  LEdit.DataField := 'CompanyName'; // no label at all: the display label
  LLookup := TDBLookupComboBox.Create(FForm);
  LLookup.Name := 'cbRegion';
  LLookup.Parent := FForm;
  LLookup.SetBounds(100, 70, 200, 21);
  LLookup.DataSource := FSource;
  LLookup.DataField := 'Region';
  LLookup.ListSource := FRegionSource;
  LLookup.KeyField := 'Id';
  LLookup.ListField := 'Description';
  NewLabel(FForm, 'Region', 10, 72, LLookup);
  LCheck := TDBCheckBox.Create(FForm);
  LCheck.Name := 'chkActive';
  LCheck.Parent := FForm;
  LCheck.SetBounds(100, 100, 100, 17);
  LCheck.Caption := 'Active';
  LCheck.DataSource := FSource;
  LCheck.DataField := 'Active';
  LGrid := TDBGrid.Create(FForm);
  LGrid.Name := 'grdCustomers';
  LGrid.Parent := FForm;
  LGrid.SetBounds(10, 150, 600, 200);
  LGrid.DataSource := FSource;
  FForm.Show;
end;

procedure TVclSkillTests.Fields_CaptionsTypesAndOrder;
var
  LFields: TObjectList<THelpChatVclField>;
begin
  BuildPlainForm;
  LFields := HelpChatVclCollectFields(FForm);
  try
    Assert.AreEqual(7, LFields.Count, DumpFields(LFields));
    Assert.AreEqual('edFirst', LFields[0].Id, 'tab order');
    Assert.AreEqual('First name', LFields[0].Caption, 'the label that points to it');
    Assert.IsTrue(LFields[0].Required, 'the asterisk');
    Assert.AreEqual(20, LFields[0].MaxLength);
    Assert.AreEqual('The first name, as on the identity card', LFields[0].Hint);
    Assert.AreEqual('Password', LFields[1].Caption, 'the nearest label');
    Assert.IsTrue(LFields[1].Secret);
    Assert.AreEqual('cbCity', LFields[2].Id);
    Assert.AreEqual(hfkChoice, LFields[2].Kind);
    Assert.IsTrue(LFields[2].ChoicesOnly);
    Assert.AreEqual('Newsletter', LFields[3].Caption, 'its own caption');
    Assert.AreEqual(hfkBoolean, LFields[3].Kind);
    Assert.AreEqual('Size', LFields[4].Caption);
    Assert.AreEqual('gbColour', LFields[5].Id, 'the radio buttons of a group box are one field');
    Assert.AreEqual('Colour', LFields[5].Caption);
    Assert.AreEqual(2, Length(LFields[5].Choices));
    Assert.AreEqual('Birth date', LFields[6].Caption, 'the label above');
    Assert.AreEqual(hfkDate, LFields[6].Kind);
    Assert.AreEqual('', LFields[6].Value, 'an unchecked date is empty');
  finally
    LFields.Free;
  end;
end;

procedure TVclSkillTests.Fields_DisabledAndHidden_AreLeftOut;
var
  LFields: TObjectList<THelpChatVclField>;
  LField: THelpChatVclField;
begin
  BuildPlainForm;
  LFields := HelpChatVclCollectFields(FForm);
  try
    for LField in LFields do
    begin
      Assert.AreNotEqual('edDisabled', LField.Id);
      Assert.AreNotEqual('edHidden', LField.Id);
      Assert.AreNotEqual('memPrivate', LField.Id, 'a page not shown');
    end;
  finally
    LFields.Free;
  end;
end;

procedure TVclSkillTests.Describe_SaysTypesFlagsValuesAndPages;
var
  LText: string;
begin
  BuildPlainForm;
  FFirst.Text := 'Mario';
  LText := HelpChatVclDescribeForm(FForm, False);
  Assert.Contains(LText, 'Form: Customer');
  Assert.Contains(LText, '- edFirst | First name | text, max 20 characters | required | "Mario"');
  Assert.Contains(LText, 'The first name, as on the identity card');
  Assert.Contains(LText, 'one of: "Milano", "Roma"');
  Assert.Contains(LText, 'edPassword | Password | text | optional, secret: its value is never shown | filled');
  Assert.DoesNotContain(LText, 'secret"', 'a password is never read');
  Assert.Contains(LText, '"General" (shown)');
  Assert.Contains(LText, '"Notes > Private"');
  LText := HelpChatVclDescribeForm(FForm, True);
  Assert.DoesNotContain(LText, '"Mario"', 'HideFieldValues');
end;

procedure TVclSkillTests.Fill_PlainControls_AndCancelPutsThemBack;
var
  LValues: TJSONObject;
  LSnapshot: TDictionary<string, string>;
  LResult: string;
begin
  BuildPlainForm;
  FFirst.Text := 'Old';
  LSnapshot := TDictionary<string, string>.Create;
  LValues := TJSONObject.ParseJSONValue('{"edFirst": "Mario", "City": "roma", ' +
    '"chkNews": true, "rgSize": "Large", "gbColour": "Blue", "dtBirth": "1990-05-17"}') as TJSONObject;
  try
    LResult := HelpChatVclFillForm(FForm, LValues, hfmCurrent, False, LSnapshot);
    Assert.Contains(LResult, '6 field(s) set, 0 not set');
    Assert.AreEqual('Mario', FFirst.Text);
    Assert.AreEqual(1, FCity.ItemIndex);
    Assert.IsTrue(FNews.Checked);
    Assert.AreEqual(1, FSize.ItemIndex);
    Assert.IsTrue(FBlue.Checked);
    Assert.IsTrue(FBirth.Checked);
    Assert.AreEqual(EncodeDate(1990, 5, 17), DateOf(FBirth.Date));
    LResult := HelpChatVclCancelEdit(FForm, LSnapshot);
    Assert.Contains(LResult, 'previous value back');
    Assert.AreEqual('Old', FFirst.Text);
    Assert.AreEqual(-1, FCity.ItemIndex);
    Assert.IsFalse(FNews.Checked);
    Assert.IsFalse(FBlue.Checked);
    Assert.IsFalse(FBirth.Checked);
  finally
    LValues.Free;
    LSnapshot.Free;
  end;
end;

procedure TVclSkillTests.Fill_ReportsWhatItCouldNotDo;
var
  LValues: TJSONObject;
  LResult: string;
begin
  BuildPlainForm;
  LValues := TJSONObject.ParseJSONValue('{"cbCity": "Napoli", "edNothing": "x", ' +
    '"edFirst": "A name much longer than twenty"}') as TJSONObject;
  try
    LResult := HelpChatVclFillForm(FForm, LValues, hfmCurrent, False);
    Assert.Contains(LResult, '0 field(s) set, 3 not set');
    Assert.Contains(LResult, '"Napoli" is not allowed');
    Assert.Contains(LResult, 'edNothing: unknown field');
    Assert.Contains(LResult, 'too long');
    Assert.Contains(LResult, 'Required fields still empty: First name (edFirst)');
  finally
    LValues.Free;
  end;
end;

procedure TVclSkillTests.Fill_Memo_KeepsTheLines;
var
  LValues: TJSONObject;
  LResult: string;
begin
  // A model sends the lines of a text separated by \n alone (JSON), and a
  // VCL memo breaks a line only at CR LF: they used to end up on one line.
  BuildPlainForm;
  FPrivate.WordWrap := False;
  HelpChatVclShowPage(FForm, 'Private');
  LValues := TJSONObject.ParseJSONValue(
    '{"memPrivate": "line 1\nline 2\nline 3"}') as TJSONObject;
  try
    LResult := HelpChatVclFillForm(FForm, LValues, hfmCurrent, False);
    Assert.Contains(LResult, '1 field(s) set, 0 not set');
    Assert.AreEqual(3, FPrivate.Lines.Count, FPrivate.Text);
    Assert.AreEqual('line 2', FPrivate.Lines[1]);
  finally
    LValues.Free;
  end;
end;

procedure TVclSkillTests.DataAware_FillMemo_KeepsTheLines;
var
  LMemo: TDBMemo;
  LValues: TJSONObject;
  LResult: string;
begin
  FTable := TFDMemTable.Create(nil);
  FTable.FieldDefs.Add('Notes', ftMemo);
  FTable.CreateDataSet;
  FTable.AppendRecord(['']);
  FSource := TDataSource.Create(nil);
  FSource.DataSet := FTable;
  FForm := TForm.CreateNew(nil);
  FForm.Position := poDesigned;
  FForm.SetBounds(-3000, 100, 400, 300);
  LMemo := TDBMemo.Create(FForm);
  LMemo.Name := 'memNotes';
  LMemo.Parent := FForm;
  LMemo.SetBounds(10, 10, 300, 100);
  LMemo.WordWrap := False;
  LMemo.DataSource := FSource;
  LMemo.DataField := 'Notes';
  FForm.Show;
  LValues := TJSONObject.ParseJSONValue(
    '{"memNotes": "line 1\nline 2\nline 3"}') as TJSONObject;
  try
    LResult := HelpChatVclFillForm(FForm, LValues, hfmEdit, False);
    Assert.Contains(LResult, '1 field(s) set, 0 not set');
    Assert.AreEqual('line 1' + sLineBreak + 'line 2' + sLineBreak + 'line 3',
      FTable.FieldByName('Notes').AsString, 'the line break of the platform');
    Assert.AreEqual(3, LMemo.Lines.Count, LMemo.Text);
    FTable.Cancel;
  finally
    LValues.Free;
  end;
end;

procedure TVclSkillTests.DataAware_APasswordEdit_IsNeverRead;
var
  LEdit: TDBEdit;
  LText: string;
begin
  // The data-aware adapter is asked before the plain edit one, which was
  // the only one to know a password when it saw one.
  BuildDataForm;
  LEdit := FForm.FindComponent('edCompany') as TDBEdit;
  LEdit.PasswordChar := '*';
  FTable.Edit;
  FTable.FieldByName('CompanyName').AsString := 'TopSecret42';
  try
    LText := HelpChatVclDescribeForm(FForm, False);
    Assert.DoesNotContain(LText, 'TopSecret42', 'the value never reaches the model');
  finally
    FTable.Cancel;
  end;
end;

procedure TVclSkillTests.Lookup_BeingEdited_IsNeitherPostedNorCancelled;
begin
  // Describing a form reads its lookup lists, and reading used to walk them
  // with First/Next - which posts the record somebody is editing there.
  BuildDataForm;
  FRegions.Locate('Id', 2, []);
  FRegions.Edit;
  FRegions.FieldByName('Description').AsString := 'Changed';
  HelpChatVclDescribeForm(FForm, False);
  Assert.AreEqual(Ord(dsEdit), Ord(FRegions.State), 'still being edited after describe_form');
  try
    HelpChatVclFindChoice(FForm, 'cbRegion', 'lig');
  except
    // It may refuse - what it must not do is save.
  end;
  Assert.AreEqual(Ord(dsEdit), Ord(FRegions.State), 'and after find_choice');
  FRegions.Cancel;
  Assert.AreEqual('Piemonte', FRegions.FieldByName('Description').AsString, 'nothing was saved');
end;

procedure TVclSkillTests.DataAware_Describe_ReadsTheField;
var
  LText: string;
begin
  BuildDataForm;
  LText := HelpChatVclDescribeForm(FForm, False);
  Assert.Contains(LText, 'State of Customers: browsing the record shown.');
  Assert.Contains(LText, '- edCode | Code | text, max 10 characters | required | "C1"');
  Assert.Contains(LText, '- edCompany | Company |', 'the display label');
  Assert.Contains(LText, 'reference to a record of "Regions"');
  Assert.Contains(LText, '"1 = Lombardia"');
  Assert.Contains(LText, '| "1 (Lombardia)"');
  Assert.Contains(LText, '- chkActive | Active | yes/no');
  Assert.Contains(LText, 'Lists: grdCustomers (Customers: 2 record(s))');
end;

procedure TVclSkillTests.DataAware_FillInsert_NeverPosts_AndCancelDropsIt;
var
  LValues: TJSONObject;
  LResult: string;
begin
  BuildDataForm;
  LValues := TJSONObject.ParseJSONValue('{"edCode": "C3", "Company": "Bianchi", ' +
    '"chkActive": "yes"}') as TJSONObject;
  try
    LResult := HelpChatVclFillForm(FForm, LValues, hfmInsert, False);
    Assert.Contains(LResult, '3 field(s) set, 0 not set');
    Assert.Contains(LResult, 'inserting a new record');
    Assert.AreEqual(dsInsert, FTable.State, 'never posted');
    Assert.AreEqual('C3', FTable.FieldByName('Code').AsString);
    Assert.IsTrue(FTable.FieldByName('Active').AsBoolean);
    // Inserting again while editing an existing record would post it: refused.
    FTable.Cancel;
    FTable.Edit;
    Assert.WillRaise(
      procedure
      begin
        HelpChatVclFillForm(FForm, LValues, hfmInsert, False);
      end, Exception);
    Assert.AreEqual(dsEdit, FTable.State);
    FTable.Cancel;
    HelpChatVclFillForm(FForm, LValues, hfmInsert, False);
    LResult := HelpChatVclCancelEdit(FForm);
    Assert.Contains(LResult, 'the new record of Customers');
    Assert.AreEqual(dsBrowse, FTable.State);
    Assert.AreEqual(2, FTable.RecordCount);
  finally
    LValues.Free;
  end;
end;

procedure TVclSkillTests.DataAware_Lookup_ByDescription_WritesTheCode;
var
  LValues: TJSONObject;
  LResult: string;
begin
  BuildDataForm;
  LValues := TJSONObject.ParseJSONValue('{"cbRegion": "liguria"}') as TJSONObject;
  try
    LResult := HelpChatVclFillForm(FForm, LValues, hfmEdit, False);
    Assert.Contains(LResult, 'set to 3 (Liguria)');
    Assert.AreEqual(3, FTable.FieldByName('Region').AsInteger);
    Assert.AreEqual(dsEdit, FTable.State);
    FTable.Cancel;
  finally
    LValues.Free;
  end;
  LValues := TJSONObject.ParseJSONValue('{"cbRegion": "Toscana"}') as TJSONObject;
  try
    LResult := HelpChatVclFillForm(FForm, LValues, hfmEdit, False);
    Assert.Contains(LResult, 'find_choice');
  finally
    LValues.Free;
    FTable.Cancel;
  end;
  LResult := HelpChatVclFindChoice(FForm, 'cbRegion', 'mont');
  Assert.Contains(LResult, '2 = Piemonte');
  Assert.DoesNotContain(LResult, 'Liguria');
end;

procedure TVclSkillTests.DataAware_NoAutoEdit_CurrentModeRefuses;
var
  LValues: TJSONObject;
begin
  BuildDataForm;
  FSource.AutoEdit := False;
  LValues := TJSONObject.ParseJSONValue('{"edCompany": "X"}') as TJSONObject;
  try
    Assert.WillRaise(
      procedure
      begin
        HelpChatVclFillForm(FForm, LValues, hfmCurrent, False);
      end, Exception);
    Assert.AreEqual(dsBrowse, FTable.State);
  finally
    LValues.Free;
  end;
end;

procedure TVclSkillTests.Records_FindRecord_NeitherSearchesNorReportsAPassword;
var
  LEdit: TDBEdit;
  LResult: string;
begin
  // describe_form said "filled" for a masked edit, and find_record then
  // reported the same field in clear with the record it found.
  BuildDataForm;
  LEdit := FForm.FindComponent('edCompany') as TDBEdit;
  LEdit.PasswordChar := '*';
  LResult := HelpChatVclFindRecord(FForm, 'C2', 'Code', '', False);
  Assert.Contains(LResult, 'on the record found');
  Assert.DoesNotContain(LResult, FTable.FieldByName('CompanyName').AsString, True);
  // Nor is it searched: a search that finds tells what the field holds.
  Assert.Contains(HelpChatVclFindRecord(FForm, 'rossi', '', '', False), 'was not found');
end;

procedure TVclSkillTests.Records_CountAndFind_RefusingWhileEditing;
var
  LResult: string;
begin
  BuildDataForm;
  Assert.Contains(HelpChatVclCountRecords(FForm, ''), '2 record(s)');
  LResult := HelpChatVclFindRecord(FForm, 'rossi', '', '', False);
  Assert.Contains(LResult, 'on the record found');
  Assert.AreEqual('C2', FTable.FieldByName('Code').AsString, 'starting with');
  HelpChatVclFindRecord(FForm, 'C1', 'Code', 'grdCustomers', False);
  Assert.AreEqual('C1', FTable.FieldByName('Code').AsString);
  Assert.Contains(HelpChatVclFindRecord(FForm, 'nobody', '', '', False), 'was not found');
  FTable.Edit;
  Assert.WillRaise(
    procedure
    begin
      HelpChatVclFindRecord(FForm, 'C2', '', '', False);
    end, Exception);
  Assert.AreEqual(dsEdit, FTable.State, 'moving would have posted');
  FTable.Cancel;
end;

procedure TVclSkillTests.Commands_WhileEditing_LeaveOutWhatMovesTheRecord;
var
  LActions: TActionList;
  LNext: TDataSetNext;
  LButton: TButton;
begin
  // A button with one of the standard data set actions: Next posts the
  // record being edited, which is saving - the one thing the skills never do.
  BuildDataForm;
  LActions := TActionList.Create(FForm);
  LNext := TDataSetNext.Create(FForm);
  LNext.ActionList := LActions;
  LNext.DataSource := FSource;
  LNext.Caption := 'Following record';
  LButton := TButton.Create(FForm);
  LButton.Name := 'btnFollowing';
  LButton.Parent := FForm;
  LButton.SetBounds(10, 400, 120, 25);
  LButton.Action := LNext;
  FTable.First;
  Assert.Contains(HelpChatVclListCommands(FForm), 'btnFollowing', 'offered while browsing');
  FTable.Edit;
  try
    Assert.DoesNotContain(HelpChatVclListCommands(FForm), 'btnFollowing',
      'not while a record is being edited');
  finally
    FTable.Cancel;
  end;
end;

procedure TVclSkillTests.Commands_LeaveOutTheSaves_AndPress;
var
  LText: string;
begin
  BuildPlainForm;
  LText := HelpChatVclListCommands(FForm);
  Assert.Contains(LText, '- btnCalc | Calculate | -');
  Assert.Contains(LText, 'Computes the discount');
  Assert.DoesNotContain(LText, 'btnStore', 'a caption that saves');
  Assert.DoesNotContain(LText, 'btnClose', 'ModalResult OK');
  HelpChatVclPressCommand(FForm, 'calculate', False);
  Assert.AreEqual(1, FCalcClicked);
  Assert.WillRaise(
    procedure
    begin
      HelpChatVclPressCommand(FForm, 'btnStore', False);
    end, Exception);
end;

{ third-party commands }

type
  // A button of somebody else's that is a TWinControl and no TCustomButton
  // (TfcShapeBtn), with a published ModalResult (TfcCustomBitBtn).
  TFakeShapeButton = class(TCustomControl)
  private
    FModalResult: TModalResult;
  published
    property Caption;
    property OnClick;
    property ModalResult: TModalResult read FModalResult write FModalResult default mrNone;
  end;

  // A graphic button that is no TSpeedButton (TwwNavButton).
  TFakeGraphicButton = class(TGraphicControl)
  public
    ButtonName: string;
    Kind: THelpChatNavigateKind;
  published
    property Caption;
    property OnClick;
  end;

  // A navigator that is no TDBNavigator (TwwDBNavigator): its buttons are
  // graphic children.
  TFakeNavigator = class(TCustomControl)
  public
    DataSource: TDataSource;
  end;

  TFakeButtonAdapter = class(THelpChatVclCommandAdapter)
  public
    class function Accepts(const AControl: TControl): Boolean; override;
  end;

  TFakeNavigatorAdapter = class(THelpChatVclCommandAdapter)
  public
    class function Accepts(const AControl: TControl): Boolean; override;
    class function NavigatorButtons(const AControl: TControl;
      out AEditing: Boolean): TArray<THelpChatNavigatorButton>; override;
  end;

  // Two adapters for the same control, each naming it its own way.
  TFakeCaptionAAdapter = class(THelpChatVclCommandAdapter)
  public
    class function Accepts(const AControl: TControl): Boolean; override;
    class procedure Describe(const ACommand: THelpChatVclCommand); override;
  end;

  TFakeCaptionBAdapter = class(THelpChatVclCommandAdapter)
  public
    class function Accepts(const AControl: TControl): Boolean; override;
    class procedure Describe(const ACommand: THelpChatVclCommand); override;
  end;

  // What the events of the test hear.
  TCommandProbe = class
  public
    Clicked: TObject;
    Clicks: Integer;
    PostButton: TControl;
    PostAdapter: THelpChatVclCommandAdapterClass;
    procedure Click(Sender: TObject);
    procedure AcceptAll(Sender: TObject; const ACommand: THelpChatVclCommand; var AAccept: Boolean);
  end;

class function TFakeButtonAdapter.Accepts(const AControl: TControl): Boolean;
begin
  Result := (AControl is TFakeShapeButton) or (AControl is TFakeGraphicButton);
end;

class function TFakeNavigatorAdapter.Accepts(const AControl: TControl): Boolean;
begin
  Result := AControl is TFakeNavigator;
end;

class function TFakeNavigatorAdapter.NavigatorButtons(const AControl: TControl;
  out AEditing: Boolean): TArray<THelpChatNavigatorButton>;
var
  LNavigator: TFakeNavigator;
  LButton: TFakeGraphicButton;
  I: Integer;
begin
  Result := nil;
  LNavigator := TFakeNavigator(AControl);
  AEditing := Assigned(LNavigator.DataSource) and Assigned(LNavigator.DataSource.DataSet) and
    (LNavigator.DataSource.DataSet.State in dsEditModes);
  for I := 0 to LNavigator.ControlCount - 1 do
    if LNavigator.Controls[I] is TFakeGraphicButton then
    begin
      LButton := TFakeGraphicButton(LNavigator.Controls[I]);
      Result := Result + [THelpChatNavigatorButton.Create(LButton, LButton.ButtonName, LButton.Kind)];
    end;
end;

class function TFakeCaptionAAdapter.Accepts(const AControl: TControl): Boolean;
begin
  Result := AControl is TFakeShapeButton;
end;

class procedure TFakeCaptionAAdapter.Describe(const ACommand: THelpChatVclCommand);
begin
  inherited;
  ACommand.Caption := 'Seen by A';
end;

class function TFakeCaptionBAdapter.Accepts(const AControl: TControl): Boolean;
begin
  Result := AControl is TFakeShapeButton;
end;

class procedure TFakeCaptionBAdapter.Describe(const ACommand: THelpChatVclCommand);
begin
  inherited;
  ACommand.Caption := 'Seen by B';
end;

procedure TCommandProbe.Click(Sender: TObject);
begin
  Clicked := Sender;
  Inc(Clicks);
end;

procedure TCommandProbe.AcceptAll(Sender: TObject; const ACommand: THelpChatVclCommand;
  var AAccept: Boolean);
begin
  if SameText(ACommand.Id, 'navFake.post') then
  begin
    PostButton := ACommand.Button;
    PostAdapter := ACommand.Adapter;
  end;
  AAccept := True;
end;

type
  // What a handler of OnCommand reads of the buttons of a TDBNavigator.
  TDBNavigatorProbe = class
  public
    NextButton: Integer;
    NextControl, NextPressed: TControl;
    procedure Watch(Sender: TObject; const ACommand: THelpChatVclCommand; var AAccept: Boolean);
  end;

procedure TDBNavigatorProbe.Watch(Sender: TObject; const ACommand: THelpChatVclCommand;
  var AAccept: Boolean);
begin
  if SameText(ACommand.Id, 'navCustomers.next') then
  begin
    NextButton := ACommand.NavigatorButton;
    NextControl := ACommand.Control;
    NextPressed := ACommand.Button;
  end;
end;

procedure TVclSkillTests.Commands_TheDBNavigator_IsPressedThroughItsNavigateBtn;
var
  LNavigator: TDBNavigator;
  LProbe: TDBNavigatorProbe;
  LText: string;
begin
  BuildDataForm;
  LNavigator := TDBNavigator.Create(FForm);
  LNavigator.Name := 'navCustomers';
  LNavigator.Parent := FForm;
  LNavigator.SetBounds(10, 400, 300, 25);
  LNavigator.DataSource := FSource;
  LProbe := TDBNavigatorProbe.Create;
  try
    FTable.First;
    HelpChatVclSkills.OnCommand := LProbe.Watch;
    LText := HelpChatVclListCommands(FForm);
    HelpChatVclSkills.OnCommand := nil;
    Assert.Contains(LText, '- navCustomers.next | ');
    Assert.DoesNotContain(LText, 'navCustomers.post', 'a save');
    Assert.AreEqual(Ord(nbNext), LProbe.NextButton, 'its TNavigateBtn');
    Assert.IsTrue(LProbe.NextControl = LNavigator, 'the navigator is the control, as it always was');
    Assert.IsTrue(LProbe.NextPressed is TSpeedButton, 'and the button is known too');
    HelpChatVclPressCommand(FForm, 'navCustomers.next', False);
    Assert.AreEqual(2, FTable.RecNo, 'BtnClick moved the record');
    FTable.Edit;
    try
      LText := HelpChatVclListCommands(FForm);
      Assert.DoesNotContain(LText, 'navCustomers.next', 'moving posts');
      Assert.Contains(LText, 'navCustomers.cancel');
    finally
      FTable.Cancel;
    end;
  finally
    HelpChatVclSkills.OnCommand := nil;
    LProbe.Free;
  end;
end;

procedure TVclSkillTests.CommandAdapter_ThirdPartyButtons_ListedAndPressedOnlyOnceRegistered;
var
  LProbe: TCommandProbe;
  LShape: TFakeShapeButton;
  LGraphic: TFakeGraphicButton;
  LText: string;
begin
  BuildPlainForm;
  LProbe := TCommandProbe.Create;
  try
    LShape := TFakeShapeButton.Create(FForm);
    LShape.Name := 'fcPrint';
    LShape.Parent := FForm;
    LShape.SetBounds(300, 520, 80, 25);
    LShape.Caption := '&Print';
    LShape.OnClick := LProbe.Click;
    LGraphic := TFakeGraphicButton.Create(FForm);
    LGraphic.Name := 'wwSearch';
    LGraphic.Parent := FForm;
    LGraphic.SetBounds(390, 520, 80, 25);
    LGraphic.Caption := 'Search';
    LGraphic.Hint := 'Search|Looks for a customer';
    LGraphic.OnClick := LProbe.Click;
    LText := HelpChatVclListCommands(FForm);
    Assert.DoesNotContain(LText, 'fcPrint', 'no adapter yet');
    Assert.DoesNotContain(LText, 'wwSearch', 'no adapter yet');
    RegisterHelpChatVclCommandAdapter(TFakeButtonAdapter);
    try
      LText := HelpChatVclListCommands(FForm);
      Assert.Contains(LText, '- btnCalc | Calculate | -', 'the buttons of the VCL are still there');
      Assert.Contains(LText, '- fcPrint | Print | -');
      Assert.Contains(LText, '- wwSearch | Search | -');
      Assert.Contains(LText, 'Looks for a customer', 'the long hint');
      HelpChatVclPressCommand(FForm, 'fcPrint', False);
      Assert.AreEqual(1, LProbe.Clicks);
      Assert.AreSame(LShape, LProbe.Clicked);
      HelpChatVclPressCommand(FForm, 'wwSearch', False);
      Assert.AreEqual(2, LProbe.Clicks);
      Assert.AreSame(LGraphic, LProbe.Clicked);
    finally
      UnregisterHelpChatVclCommandAdapter(TFakeButtonAdapter);
    end;
    LText := HelpChatVclListCommands(FForm);
    Assert.DoesNotContain(LText, 'fcPrint', 'unregistered');
    Assert.DoesNotContain(LText, 'wwSearch', 'unregistered');
    Assert.Contains(LText, 'btnCalc');
  finally
    LProbe.Free;
  end;
end;

procedure TVclSkillTests.CommandAdapter_APublishedModalResultOK_IsASave;
var
  LProbe: TCommandProbe;
  LShape: TFakeShapeButton;
begin
  BuildPlainForm;
  LProbe := TCommandProbe.Create;
  RegisterHelpChatVclCommandAdapter(TFakeButtonAdapter);
  try
    LShape := TFakeShapeButton.Create(FForm);
    LShape.Name := 'fcDone';
    LShape.Parent := FForm;
    LShape.SetBounds(300, 520, 80, 25);
    LShape.Caption := 'Done';
    LShape.ModalResult := mrOk;
    Assert.DoesNotContain(HelpChatVclListCommands(FForm), 'fcDone', 'ModalResult OK, read through RTTI');
    HelpChatVclSkills.OnCommand := LProbe.AcceptAll;
    Assert.Contains(HelpChatVclListCommands(FForm), '- fcDone | Done | -', 'the application accepts it');
    HelpChatVclSkills.OnCommand := nil;
    LShape.ModalResult := mrCancel;
    Assert.Contains(HelpChatVclListCommands(FForm), 'fcDone', 'Cancel saves nothing');
  finally
    HelpChatVclSkills.OnCommand := nil;
    UnregisterHelpChatVclCommandAdapter(TFakeButtonAdapter);
    LProbe.Free;
  end;
end;

procedure TVclSkillTests.CommandAdapter_ThirdPartyNavigator_KeepsTheRulesOfANavigator;
const
  NAMES: array[0..5] of string = ('first', 'insert', 'refresh', 'edit', 'post', 'cancel');
  KINDS: array[0..5] of THelpChatNavigateKind = (hnkMove, hnkInsert, hnkRefresh, hnkEdit,
    hnkPost, hnkCancel);
var
  LProbe: TCommandProbe;
  LNavigator: TFakeNavigator;
  LButtons: array[0..5] of TFakeGraphicButton;
  LText: string;
  I: Integer;
begin
  BuildDataForm;
  LProbe := TCommandProbe.Create;
  // The loose-button adapter accepts the buttons of the navigator too: they
  // must still be seen once, as buttons of the navigator.
  RegisterHelpChatVclCommandAdapter(TFakeButtonAdapter);
  RegisterHelpChatVclCommandAdapter(TFakeNavigatorAdapter);
  try
    LNavigator := TFakeNavigator.Create(FForm);
    LNavigator.Name := 'navFake';
    LNavigator.Parent := FForm;
    LNavigator.SetBounds(10, 400, 300, 25);
    LNavigator.DataSource := FSource;
    for I := 0 to High(LButtons) do
    begin
      LButtons[I] := TFakeGraphicButton.Create(FForm);
      LButtons[I].Name := 'wwNavBtn' + NAMES[I];
      LButtons[I].Parent := LNavigator;
      LButtons[I].SetBounds(I * 40, 0, 40, 25);
      LButtons[I].ButtonName := NAMES[I];
      LButtons[I].Kind := KINDS[I];
      LButtons[I].Hint := UpperCase(NAMES[I][1]) + Copy(NAMES[I], 2, MaxInt) + ' record';
      LButtons[I].OnClick := LProbe.Click;
    end;
    FTable.First;
    LText := HelpChatVclListCommands(FForm);
    Assert.Contains(LText, '- navFake.first | First record | -');
    Assert.Contains(LText, '- navFake.insert | Insert record | -');
    Assert.Contains(LText, '- navFake.refresh | Refresh record | -');
    Assert.Contains(LText, '- navFake.edit | Edit record | -');
    Assert.Contains(LText, '- navFake.cancel | Cancel record | -');
    Assert.DoesNotContain(LText, 'navFake.post', 'a post is a save');
    Assert.DoesNotContain(LText, 'wwNavBtn', 'the buttons of a navigator are not loose buttons');
    HelpChatVclPressCommand(FForm, 'navFake.edit', False);
    Assert.AreEqual(1, LProbe.Clicks);
    Assert.AreSame(LButtons[3], LProbe.Clicked, 'the child is clicked');

    FTable.Edit;
    try
      LText := HelpChatVclListCommands(FForm);
      Assert.DoesNotContain(LText, 'navFake.first', 'moving posts');
      Assert.DoesNotContain(LText, 'navFake.insert', 'inserting posts');
      Assert.DoesNotContain(LText, 'navFake.refresh', 'reloading posts');
      Assert.Contains(LText, 'navFake.cancel');
      HelpChatVclSkills.OnCommand := LProbe.AcceptAll;
      LText := HelpChatVclListCommands(FForm);
      Assert.Contains(LText, 'navFake.post', 'the application accepts the save');
      Assert.DoesNotContain(LText, 'navFake.first', 'what moves cannot be brought back');
      Assert.AreSame(LButtons[4], LProbe.PostButton);
      Assert.IsTrue(LProbe.PostAdapter = TFakeNavigatorAdapter, 'the adapter of the command');
    finally
      HelpChatVclSkills.OnCommand := nil;
      FTable.Cancel;
    end;

    LButtons[5].Enabled := False;
    LButtons[1].Visible := False;
    LText := HelpChatVclListCommands(FForm);
    Assert.DoesNotContain(LText, 'navFake.cancel', 'disabled');
    Assert.DoesNotContain(LText, 'navFake.insert', 'hidden');
    Assert.Contains(LText, 'navFake.first');
  finally
    HelpChatVclSkills.OnCommand := nil;
    UnregisterHelpChatVclCommandAdapter(TFakeNavigatorAdapter);
    UnregisterHelpChatVclCommandAdapter(TFakeButtonAdapter);
    LProbe.Free;
  end;
end;

procedure TVclSkillTests.CommandAdapter_TheOneRegisteredLast_IsAskedFirst;
var
  LShape: TFakeShapeButton;
begin
  BuildPlainForm;
  LShape := TFakeShapeButton.Create(FForm);
  LShape.Name := 'fcPrint';
  LShape.Parent := FForm;
  LShape.SetBounds(300, 520, 80, 25);
  LShape.Caption := 'Print';
  RegisterHelpChatVclCommandAdapter(TFakeCaptionAAdapter);
  RegisterHelpChatVclCommandAdapter(TFakeCaptionBAdapter);
  try
    Assert.Contains(HelpChatVclListCommands(FForm), '- fcPrint | Seen by B | -');
    UnregisterHelpChatVclCommandAdapter(TFakeCaptionAAdapter);
    RegisterHelpChatVclCommandAdapter(TFakeCaptionAAdapter);
    Assert.Contains(HelpChatVclListCommands(FForm), '- fcPrint | Seen by A | -');
  finally
    UnregisterHelpChatVclCommandAdapter(TFakeCaptionAAdapter);
    UnregisterHelpChatVclCommandAdapter(TFakeCaptionBAdapter);
  end;
end;

{ third-party lists }

type
  // A grid of somebody else's (TwwDBGrid): a TCustomControl with a DataSource
  // and no DataField, which is no TCustomDBGrid.
  TFakeListGrid = class(TCustomControl)
  private
    FDataSource: TDataSource;
  published
    property DataSource: TDataSource read FDataSource write FDataSource;
  end;

  // What OnDescribeList of the test does, to the control it is aimed at.
  TListProbe = class
  public
    Target: TClass;       // the controls it acts on (inherits from)
    TargetNil: Boolean;   // or the list with no control
    Refuse: Boolean;
    DropDataSet: Boolean;
    NewCaption: string;
    SetFields: Boolean;
    NewFields: TArray<TField>;
    Calls, NilCalls: Integer;
    procedure Describe(Sender: TObject; const AControl: TControl;
      var AList: THelpChatDataList; var AAccept: Boolean);
  end;

procedure TListProbe.Describe(Sender: TObject; const AControl: TControl;
  var AList: THelpChatDataList; var AAccept: Boolean);
var
  LApplies: Boolean;
begin
  Inc(Calls);
  if AControl = nil then
    Inc(NilCalls);
  if TargetNil then
    LApplies := AControl = nil
  else
    LApplies := Assigned(AControl) and Assigned(Target) and AControl.InheritsFrom(Target);
  if not LApplies then
    Exit;
  if Refuse then
    AAccept := False;
  if DropDataSet then
    AList.DataSet := nil;
  if NewCaption <> '' then
    AList.Caption := NewCaption;
  if SetFields then
    AList.SearchFields := NewFields;
end;

// count_records raises when the screen shows no list at all.
function ShowsNoList(const AForm: TForm): Boolean;
begin
  try
    HelpChatVclCountRecords(AForm, '');
    Result := False;
  except
    on E: Exception do
      Result := E.Message.Contains('shows no list of records');
  end;
end;

function NewFakeGrid(const AForm: TForm; const ASource: TDataSource): TFakeListGrid;
begin
  Result := TFakeListGrid.Create(AForm);
  Result.Parent := AForm;
  Result.SetBounds(10, 150, 600, 200);
  Result.DataSource := ASource;
end;

function NewNavigator(const AForm: TForm; const ASource: TDataSource): TDBNavigator;
begin
  Result := TDBNavigator.Create(AForm);
  Result.Parent := AForm;
  Result.SetBounds(10, 360, 240, 25);
  Result.DataSource := ASource;
end;

procedure TVclSkillTests.ListEvent_ThirdPartyGrid_CaptionAndSearchFieldsAreCorrected;
var
  LProbe: TListProbe;
begin
  BuildDataForm;
  FForm.FindComponent('grdCustomers').Free;
  NewFakeGrid(FForm, FSource);
  LProbe := TListProbe.Create;
  try
    // As it is: the name of the data set, and every visible field searched.
    Assert.Contains(HelpChatVclCountRecords(FForm, ''), 'Customers');
    Assert.Contains(HelpChatVclFindRecord(FForm, 'Rossi', '', '', False), 'on the record found');
    FTable.First;
    LProbe.Target := TFakeListGrid;
    LProbe.NewCaption := 'The customer list';
    LProbe.SetFields := True;
    LProbe.NewFields := [FTable.FieldByName('Code'), FTable.FieldByName('Region')];
    HelpChatVclSkills.OnDescribeList := LProbe.Describe;
    Assert.Contains(HelpChatVclCountRecords(FForm, ''), 'The customer list');
    Assert.Contains(HelpChatVclFindRecord(FForm, 'Rossi', '', '', False), 'was not found');
    Assert.Contains(HelpChatVclFindRecord(FForm, 'C2', '', '', False), 'on the record found');
    Assert.AreEqual('C2', FTable.FieldByName('Code').AsString);
  finally
    HelpChatVclSkills.OnDescribeList := nil;
    LProbe.Free;
  end;
end;

procedure TVclSkillTests.ListEvent_TheGridsSearchFieldsBeatTheNavigator_InEitherOrder;
var
  LProbe: TListProbe;
  LPass: Integer;
begin
  BuildDataForm;
  FForm.FindComponent('grdCustomers').Free;
  LProbe := TListProbe.Create;
  try
    LProbe.Target := TFakeListGrid;
    LProbe.SetFields := True;
    LProbe.NewFields := [FTable.FieldByName('Code')];
    HelpChatVclSkills.OnDescribeList := LProbe.Describe;
    for LPass := 1 to 2 do
    begin
      if LPass = 1 then
      begin
        NewNavigator(FForm, FSource);
        NewFakeGrid(FForm, FSource);
      end
      else
      begin
        FreeAndNil(FForm);
        FreeAndNil(FTable);
        FreeAndNil(FRegions);
        FreeAndNil(FSource);
        FreeAndNil(FRegionSource);
        BuildDataForm;
        FForm.FindComponent('grdCustomers').Free;
        LProbe.NewFields := [FTable.FieldByName('Code')];
        NewFakeGrid(FForm, FSource);
        NewNavigator(FForm, FSource);
      end;
      Assert.Contains(HelpChatVclFindRecord(FForm, 'Rossi', '', '', False),
        'was not found', 'pass ' + IntToStr(LPass));
      Assert.Contains(HelpChatVclFindRecord(FForm, 'C2', '', '', False),
        'on the record found', 'pass ' + IntToStr(LPass));
    end;
  finally
    HelpChatVclSkills.OnDescribeList := nil;
    LProbe.Free;
  end;
end;

procedure TVclSkillTests.ListEvent_ARefusedDataSet_IsNotReAddedAsTheRecordOfTheForm;
var
  LProbe: TListProbe;
begin
  // The form has field controls over the data set, and a grid.
  BuildDataForm;
  Assert.Contains(HelpChatVclCountRecords(FForm, ''), 'record(s)');
  LProbe := TListProbe.Create;
  try
    LProbe.Target := TDBGrid;
    LProbe.Refuse := True;
    HelpChatVclSkills.OnDescribeList := LProbe.Describe;
    Assert.IsTrue(ShowsNoList(FForm), 'the data set is not listed at all');
    Assert.AreEqual(0, LProbe.NilCalls, 'not offered again with no control');
  finally
    HelpChatVclSkills.OnDescribeList := nil;
    LProbe.Free;
  end;
end;

procedure TVclSkillTests.ListEvent_RefusingTheNavigator_IsNotRefusingTheGrid;
var
  LProbe: TListProbe;
begin
  BuildDataForm;
  NewNavigator(FForm, FSource);
  LProbe := TListProbe.Create;
  try
    // The navigator refused, the grid accepted: listed, once.
    LProbe.Target := TDBNavigator;
    LProbe.Refuse := True;
    HelpChatVclSkills.OnDescribeList := LProbe.Describe;
    Assert.Contains(HelpChatVclCountRecords(FForm, ''), 'Customers');
    Assert.AreEqual(0, LProbe.NilCalls);
    // Both refused: not listed, and not re-added from the fields.
    LProbe.Target := TControl;
    LProbe.NilCalls := 0;
    Assert.IsTrue(ShowsNoList(FForm), 'both refused: not listed');
    Assert.AreEqual(0, LProbe.NilCalls);
  finally
    HelpChatVclSkills.OnDescribeList := nil;
    LProbe.Free;
  end;
end;

procedure TVclSkillTests.ListEvent_TheRecordOfAForm_IsOfferedWithNoControl;
var
  LProbe: TListProbe;
begin
  BuildDataForm;
  FForm.FindComponent('grdCustomers').Free;
  LProbe := TListProbe.Create;
  try
    LProbe.TargetNil := True;
    LProbe.NewCaption := 'The customer';
    HelpChatVclSkills.OnDescribeList := LProbe.Describe;
    Assert.Contains(HelpChatVclCountRecords(FForm, ''), 'The customer');
    Assert.AreEqual(1, LProbe.NilCalls, 'once for the data set, not per field');
  finally
    HelpChatVclSkills.OnDescribeList := nil;
    LProbe.Free;
  end;
end;

procedure TVclSkillTests.ListEvent_WhatComesBack_IsChecked;
var
  LProbe: TListProbe;
begin
  BuildDataForm;
  FForm.FindComponent('grdCustomers').Free;
  NewFakeGrid(FForm, FSource);
  LProbe := TListProbe.Create;
  try
    // A list with no data set is dropped, and not put back from the fields.
    LProbe.Target := TFakeListGrid;
    LProbe.DropDataSet := True;
    HelpChatVclSkills.OnDescribeList := LProbe.Describe;
    Assert.IsTrue(ShowsNoList(FForm), 'dropped, and not put back from the fields');
    // A search field of another data set, and a nil one, are ignored.
    LProbe.DropDataSet := False;
    LProbe.SetFields := True;
    LProbe.NewFields := [FRegions.FieldByName('Description'), nil, FTable.FieldByName('Code')];
    Assert.Contains(HelpChatVclFindRecord(FForm, 'Lombardia', '', '', False), 'was not found');
    Assert.Contains(HelpChatVclFindRecord(FForm, 'C2', '', '', False), 'on the record found');
  finally
    HelpChatVclSkills.OnDescribeList := nil;
    LProbe.Free;
  end;
end;

procedure TVclSkillTests.Pages_ShowANestedPage;
var
  LResult: string;
  LFields: TObjectList<THelpChatVclField>;
begin
  BuildPlainForm;
  LResult := HelpChatVclShowPage(FForm, 'Private');
  Assert.Contains(LResult, '"Notes > Private" is shown');
  Assert.IsTrue(FTabPrivate.Showing);
  Assert.AreEqual(FTabNotes, FPages.ActivePage);
  Assert.IsFalse(FTabGeneral.Visible);
  LFields := HelpChatVclCollectFields(FForm);
  try
    Assert.AreEqual(1, LFields.Count, DumpFields(LFields));
    Assert.AreEqual('memPrivate', LFields[0].Id);
    Assert.AreEqual(hfkMemo, LFields[0].Kind);
  finally
    LFields.Free;
  end;
  Assert.Contains(HelpChatVclShowPage(FForm, 'Private'), 'already shown');
  Assert.WillRaise(
    procedure
    begin
      HelpChatVclShowPage(FForm, 'Accounting');
    end, Exception);
end;

{ the data-aware adapter a third party inherits, and the published properties }

const
  MAP_MARK = 'marked by the test adapter';

type
  // A combo box of somebody else's (InfoPower TwwDBComboBox): a control with a
  // DataSource, a DataField, Items and a MapList.
  TFakeMapCombo = class(TCustomControl)
  private
    FDataSource: TDataSource;
    FDataField: string;
    FItems: TStrings;
    FMapList: Boolean;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    property DataSource: TDataSource read FDataSource write FDataSource;
    property DataField: string read FDataField write FDataField;
    property Items: TStrings read FItems;
    property MapList: Boolean read FMapList write FMapList;
  end;

  // Descends from the built-in data-aware adapter and marks the field it
  // describes, the way an adapter of an application would add to it.
  TMarkingAdapter = class(THelpChatVclDataAwareAdapter)
  public
    class function Accepts(const AControl: TControl): Boolean; override;
    class procedure Describe(const AField: THelpChatVclField); override;
  end;

constructor TFakeMapCombo.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FItems := TStringList.Create;
end;

destructor TFakeMapCombo.Destroy;
begin
  FItems.Free;
  inherited Destroy;
end;

class function TMarkingAdapter.Accepts(const AControl: TControl): Boolean;
begin
  Result := (AControl is TFakeMapCombo) and inherited Accepts(AControl);
end;

class procedure TMarkingAdapter.Describe(const AField: THelpChatVclField);
begin
  inherited Describe(AField);
  AField.OwnCaption := MAP_MARK;
end;

// The field of the form that the control of that name became, nil when none.
function FindFieldById(const AFields: TObjectList<THelpChatVclField>; const AId: string): THelpChatVclField;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to AFields.Count - 1 do
    if AFields[I].Id = AId then
      Exit(AFields[I]);
end;

procedure TVclSkillTests.DataAware_MapList_SplitsTextAndValue;
var
  LCombo: TFakeMapCombo;
  LFields: TObjectList<THelpChatVclField>;
  LField: THelpChatVclField;
begin
  FTable := TFDMemTable.Create(nil);
  FTable.FieldDefs.Add('Status', ftString, 10);
  FTable.CreateDataSet;
  FTable.AppendRecord(['Open']);
  FSource := TDataSource.Create(nil);
  FSource.DataSet := FTable;
  FForm := TForm.CreateNew(nil);
  FForm.Position := poDesigned;
  FForm.SetBounds(-3000, 100, 400, 300);
  LCombo := TFakeMapCombo.Create(FForm);
  LCombo.Name := 'cbStatus';
  LCombo.Parent := FForm;
  LCombo.SetBounds(10, 10, 200, 25);
  LCombo.DataSource := FSource;
  LCombo.DataField := 'Status';
  LCombo.Items.Add('Open'#9'O');
  LCombo.Items.Add('Closed'#9'C');
  LCombo.MapList := True;
  FForm.Show;

  LFields := HelpChatVclCollectFields(FForm);
  try
    LField := FindFieldById(LFields, 'cbStatus');
    Assert.IsTrue(Assigned(LField), 'the combo is a field');
    Assert.AreEqual(2, Length(LField.Choices));
    Assert.AreEqual('Open', LField.Choices[0], 'the shown part is the choice');
    Assert.AreEqual('Closed', LField.Choices[1]);
    Assert.AreEqual('O', LField.ChoiceValues[0], 'the stored part is the value');
    Assert.AreEqual('C', LField.ChoiceValues[1]);
  finally
    LFields.Free;
  end;

  LCombo.MapList := False;
  LFields := HelpChatVclCollectFields(FForm);
  try
    LField := FindFieldById(LFields, 'cbStatus');
    Assert.IsTrue(Assigned(LField), 'the combo is still a field');
    Assert.AreEqual('Open'#9'O', LField.ChoiceValues[0], 'without MapList the whole item is the value');
    Assert.AreEqual('Closed'#9'C', LField.ChoiceValues[1]);
  finally
    LFields.Free;
  end;
end;

procedure TVclSkillTests.DataAware_Adapter_CanBeInherited;
var
  LCombo: TFakeMapCombo;
  LEdit: TDBEdit;
  LFields: TObjectList<THelpChatVclField>;
  LField: THelpChatVclField;
begin
  FTable := TFDMemTable.Create(nil);
  FTable.FieldDefs.Add('Status', ftString, 10);
  FTable.CreateDataSet;
  FTable.AppendRecord(['Open']);
  FSource := TDataSource.Create(nil);
  FSource.DataSet := FTable;
  FForm := TForm.CreateNew(nil);
  FForm.Position := poDesigned;
  FForm.SetBounds(-3000, 100, 400, 300);
  LCombo := TFakeMapCombo.Create(FForm);
  LCombo.Name := 'cbStatus';
  LCombo.Parent := FForm;
  LCombo.SetBounds(10, 10, 200, 25);
  LCombo.DataSource := FSource;
  LCombo.DataField := 'Status';
  LEdit := TDBEdit.Create(FForm);
  LEdit.Name := 'edStatus';
  LEdit.Parent := FForm;
  LEdit.SetBounds(10, 50, 200, 25);
  LEdit.DataSource := FSource;
  LEdit.DataField := 'Status';
  FForm.Show;

  RegisterHelpChatVclFieldAdapter(TMarkingAdapter);
  try
    LFields := HelpChatVclCollectFields(FForm);
    try
      LField := FindFieldById(LFields, 'cbStatus');
      Assert.IsTrue(Assigned(LField), 'the fake control is a field');
      Assert.IsTrue(Assigned(LField.Field), 'the data set field is found');
      Assert.AreEqual('Status', LField.Field.FieldName);
      Assert.AreEqual(MAP_MARK, LField.OwnCaption, 'the inherited adapter described it, then the marker');
      LField := FindFieldById(LFields, 'edStatus');
      Assert.IsTrue(Assigned(LField), 'the TDBEdit is a field');
      Assert.AreNotEqual(MAP_MARK, LField.OwnCaption, 'a TDBEdit is not the control of the test adapter');
    finally
      LFields.Free;
    end;
  finally
    UnregisterHelpChatVclFieldAdapter(TMarkingAdapter);
  end;
end;

procedure TVclSkillTests.PropHelpers_ReadPublishedProperties;
var
  LCombo: TFakeMapCombo;
  LSource: TDataSource;
begin
  LSource := TDataSource.Create(nil);
  LCombo := TFakeMapCombo.Create(nil);
  try
    LCombo.DataSource := LSource;
    LCombo.DataField := 'Status';
    LCombo.MapList := True;
    Assert.AreEqual('Status', HelpChatPropString(LCombo, 'DataField'));
    Assert.IsTrue(HelpChatPropObject(LCombo, 'DataSource') = LSource, 'the object of a class property');
    Assert.AreEqual(1, HelpChatPropOrdinal(LCombo, 'MapList', 7), 'a Boolean is 1');
    LCombo.MapList := False;
    Assert.AreEqual(0, HelpChatPropOrdinal(LCombo, 'MapList', 7), 'a Boolean is 0');
    Assert.AreEqual(7, HelpChatPropOrdinal(LCombo, 'NoSuchProp', 7), 'the default of a missing property');
    Assert.AreEqual('', HelpChatPropString(LCombo, 'NoSuchProp'));
    Assert.IsTrue(HelpChatPropObject(LCombo, 'NoSuchProp') = nil, 'no object for a missing property');
    Assert.IsTrue(HelpChatHasProp(LCombo, 'DataField', [tkString, tkLString, tkWString, tkUString]));
    Assert.IsFalse(HelpChatHasProp(LCombo, 'DataField', [tkClass]), 'a string is not a class');
    Assert.IsFalse(HelpChatHasProp(LCombo, 'NoSuchProp', [tkString]));
    Assert.AreEqual('', HelpChatPropString(nil, 'DataField'), 'a nil object');
    Assert.IsTrue(HelpChatPropObject(nil, 'DataSource') = nil, 'a nil object');
    Assert.AreEqual(5, HelpChatPropOrdinal(nil, 'MapList', 5), 'a nil object');
    Assert.IsFalse(HelpChatHasProp(nil, 'DataField', [tkString]), 'a nil object');
  finally
    LCombo.Free;
    LSource.Free;
  end;
end;

{ menus }

type
  // A control of a third party with an Action of its own (TwwButton,
  // TfcShapeBtn): no class the skills know, found through RTTI.
  TFakeActionControl = class(TCustomControl)
  published
    property Action;
    property Caption;
    property TabStop default True;
  end;

  TMenuProbe = class
  public
    Runs: TStringList;
    Senders: TList<TObject>;
    constructor Create;
    destructor Destroy; override;
    procedure Execute(Sender: TObject);
  end;

constructor TMenuProbe.Create;
begin
  inherited;
  Runs := TStringList.Create;
  Senders := TList<TObject>.Create;
end;

destructor TMenuProbe.Destroy;
begin
  Runs.Free;
  Senders.Free;
  inherited;
end;

procedure TMenuProbe.Execute(Sender: TObject);
begin
  Runs.Add(TComponent(Sender).Name);
  if Sender is TBasicAction then
    Senders.Add(TBasicAction(Sender).ActionComponent);
end;

function NewAction(const AList: TActionList; const AName, ACaption: string;
  const AProbe: TMenuProbe): TAction;
begin
  Result := TAction.Create(AList.Owner);
  Result.Name := AName;
  Result.Caption := ACaption;
  Result.ActionList := AList;
  Result.OnExecute := AProbe.Execute;
end;

function NewItem(const AParent: TMenuItem; const ACaption: string; const AAction: TBasicAction = nil): TMenuItem;
begin
  Result := TMenuItem.Create(AParent.Owner);
  if Assigned(AAction) then
    Result.Action := AAction
  else
    Result.Caption := ACaption;
  AParent.Add(Result);
end;

procedure BuildMenuForm(const AForm: TForm; const AProbe: TMenuProbe);
var
  LActions: TActionList;
  LMenu: TMainMenu;
  LPopup: TPopupMenu;
  LFile, LTools, LHiddenItem: TMenuItem;
  LPages: TPageControl;
  LFront, LBack: TTabSheet;
  LButton: TButton;
  LSpeed: TSpeedButton;
  LThird: TFakeActionControl;
  LDisabled: TAction;
begin
  AForm.Caption := 'Orders';
  AForm.Position := poDesigned;
  AForm.SetBounds(-3000, 100, 600, 400);
  LActions := TActionList.Create(AForm);
  NewAction(LActions, 'actExport', 'Export to Excel', AProbe).ShortCut := ShortCut(Ord('E'), [ssCtrl]);
  NewAction(LActions, 'actStore', 'Save', AProbe);
  NewAction(LActions, 'actHidden', 'Hidden item', AProbe);
  NewAction(LActions, 'actTool', 'Recalculate', AProbe);
  NewAction(LActions, 'actOnBackTab', 'On the back tab', AProbe);
  NewAction(LActions, 'actSpeed', 'Print', AProbe);
  NewAction(LActions, 'actThird', 'Send by mail', AProbe);
  NewAction(LActions, 'actPopup', 'From the popup', AProbe);
  NewAction(LActions, 'actOrphan', 'Bound to nothing', AProbe);
  LDisabled := NewAction(LActions, 'actDisabled', 'Disabled', AProbe);
  LDisabled.Enabled := False;
  LDisabled.DisableIfNoHandler := False;

  LMenu := TMainMenu.Create(AForm);
  AForm.Menu := LMenu;
  LFile := NewItem(LMenu.Items, 'File');
  NewItem(LFile, '', LActions.Actions[0]);              // File > Export to Excel
  NewItem(LFile, '-');
  NewItem(LFile, '', LActions.Actions[1]);              // Save: a save
  LHiddenItem := NewItem(LFile, '', LActions.Actions[2]);
  LHiddenItem.Visible := False;
  NewItem(LFile, '', LDisabled);
  LTools := NewItem(LMenu.Items, 'Tools');
  LTools.Enabled := False;                              // its items cannot be reached
  NewItem(LTools, '', LActions.Actions[3]);

  LPopup := TPopupMenu.Create(AForm);
  NewItem(LPopup.Items, '', LActions.Actions[7]);

  LPages := TPageControl.Create(AForm);
  LPages.Parent := AForm;
  LPages.SetBounds(0, 0, 300, 200);
  LFront := TTabSheet.Create(AForm);
  LFront.PageControl := LPages;
  LBack := TTabSheet.Create(AForm);
  LBack.PageControl := LPages;
  LPages.ActivePage := LFront;
  LButton := TButton.Create(AForm);
  LButton.Name := 'btnBack';
  LButton.Parent := LBack;
  LButton.Action := LActions.Actions[4];                // on a tab not in front
  LButton := TButton.Create(AForm);
  LButton.Name := 'btnExport';
  LButton.Parent := LFront;
  LButton.Action := LActions.Actions[0];                // the same action as the menu item
  LButton.PopupMenu := LPopup;

  LSpeed := TSpeedButton.Create(AForm);
  LSpeed.Name := 'spdPrint';
  LSpeed.Parent := AForm;
  LSpeed.SetBounds(320, 10, 60, 25);
  LSpeed.Action := LActions.Actions[5];

  // Owned by nobody, parented only: found by its parent.
  LThird := TFakeActionControl.Create(nil);
  LThird.Parent := AForm;
  LThird.SetBounds(320, 50, 80, 25);
  LThird.Action := LActions.Actions[6];
end;

procedure TVclSkillTests.Menus_ListWhatIsBoundToAnAction_AndCanBeReached;
var
  LProbe: TMenuProbe;
  LText: string;
begin
  LProbe := TMenuProbe.Create;
  try
    FForm := TForm.CreateNew(nil);
    BuildMenuForm(FForm, LProbe);
    FForm.Show;
    LText := HelpChatVclListActionCommands(FForm);
    Assert.Contains(LText, '- actExport | File > Export to Excel | Ctrl+E', 'a menu item, with its path');
    Assert.AreEqual(Length('- actExport |'),
      Length(LText) - Length(LText.Replace('- actExport |', '')),
      'one entry per action: the menu item and the button are one');
    Assert.Contains(LText, '- actSpeed | Print | -', 'a graphic control');
    Assert.Contains(LText, '- actThird | Send by mail | -', 'a control of any class, owned by nobody');
    Assert.DoesNotContain(LText, 'actStore', 'a save');
    Assert.DoesNotContain(LText, 'actHidden', 'a hidden item');
    Assert.DoesNotContain(LText, 'actDisabled', 'a disabled action');
    Assert.DoesNotContain(LText, 'actTool', 'under a disabled menu');
    Assert.DoesNotContain(LText, 'actOnBackTab', 'on a tab that is not in front: it cannot take the focus');
    Assert.DoesNotContain(LText, 'actPopup', 'a popup menu is not on the screen');
    Assert.DoesNotContain(LText, 'actOrphan', 'bound to nothing');
    // The commands skill is untouched: the speed button is a button of its own.
    Assert.DoesNotContain(HelpChatVclListCommands(FForm), 'Send by mail',
      'a control no adapter accepts stays out of list_commands');
  finally
    FreeAndNil(FForm);
    LProbe.Free;
  end;
end;

procedure TVclSkillTests.Menus_RunTheItem_AsTheUserWould;
var
  LProbe: TMenuProbe;
begin
  LProbe := TMenuProbe.Create;
  try
    FForm := TForm.CreateNew(nil);
    BuildMenuForm(FForm, LProbe);
    FForm.Show;
    HelpChatVclRunActionCommand(FForm, 'export to excel', False);
    Assert.AreEqual('actExport', LProbe.Runs.CommaText);
    Assert.IsTrue(LProbe.Senders[0] is TMenuItem, 'clicked as a menu item, not executed bare');
    HelpChatVclRunActionCommand(FForm, 'actThird', False);
    Assert.AreEqual('actExport,actThird', LProbe.Runs.CommaText);
    Assert.WillRaise(
      procedure
      begin
        HelpChatVclRunActionCommand(FForm, 'actStore', False);
      end, Exception, 'a save is not run');
    Assert.WillRaise(
      procedure
      begin
        HelpChatVclRunActionCommand(FForm, 'actOnBackTab', False);
      end, Exception, 'what the user cannot reach is not run');
  finally
    FreeAndNil(FForm);
    LProbe.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TSkillRegistryTests);
  TDUnitX.RegisterTestFixture(TVclSkillTests);

end.
