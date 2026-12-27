{*
 * Test.Survey.Report
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TReportTests — a whole survey of a made-up project: both reports and the command line.
 *}

unit Test.Survey.Report;

interface

uses
  System.SysUtils, System.IOUtils, DUnitX.TestFramework, Survey.Report;

type
  [TestFixture]
  TReportTests = class
  private
    FRoot, FSource, FOut, FSaid: string;
    procedure Put(const AName: string; const ALines: array of string);
    function Survey(const AArguments: TArray<string>): Integer;
    function Snapshot: string;
    function Summary: string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure SummaryCounts;
    [Test] procedure SummaryHasNoNames;
    [Test] procedure SummaryBreaksDownCannotTellAndOtherStatements;
    [Test] procedure DetailsListThePlacesAndArePrivate;
    [Test] procedure ScannedFolderIsLeftAlone;
    [Test] procedure ReportFolderInsideSourceIsRefused;
    [Test] procedure WrongArgumentsShowUsage;
    [Test] procedure OverlappingFoldersAreCountedOnce;
    [Test] procedure EditorCopiesAreNotRead;
    [Test] procedure PartlyReadFilesAreReported;
    [Test] procedure LoopsAreCountedAndMarked;
    [Test] procedure FieldReadsAreCounted;
  end;

implementation

procedure TReportTests.Setup;
begin
  FRoot := TPath.Combine(TPath.GetTempPath, 'survey-' + TGUID.NewGuid.ToString);
  FSource := TPath.Combine(FRoot, 'QuxProject');
  FOut := TPath.Combine(FRoot, 'out');
  FSaid := '';
  TDirectory.CreateDirectory(FSource);
  Put('ZzyzxQueries.pas', ['unit ZzyzxQueries;', 'interface', 'function FrobnicateSql: string;', 'implementation',
    'function FrobnicateSql: string;', 'begin',
    '  Result := ''SELECT QuxColumn FROM Zzyzx_Table WHERE QuxColumn = :quxparam'';', 'end;', 'end.']);
  Put('ZzyzxForm.pas', ['unit ZzyzxForm;', 'interface', 'implementation',
    'const SqlQuxUnion = ''SELECT QuxColumn FROM Zzyzx_Table UNION SELECT QuxColumn FROM Zzyzx_Other'';',
    'procedure TQuxForm.LoadZzyzx;', 'begin', '  Query1.SQL.Text := FrobnicateSql;',
    '  Query2.SQL.Add(''SELECT dbo.fnSecretThing(QuxColumn), ISNULL(QuxColumn, 0) FROM Zzyzx_Table'');',
    '  Query3.SQL.Text := ''DELETE FROM Zzyzx_Table WHERE QuxColumn = '' + IntToStr(QuxId);',
    '  Query4.CommandText := SqlQuxUnion;', '  Query5.SQL.Text := ''SELECT * FROM '' + QuxTableName;',
    '  Query6.SQL.Add(''ORDER BY QuxColumn'');', 'end;', 'end.']);
  Put('ZzyzxForm.dfm', ['object QuxForm: TQuxForm', '  object Query7: TADOQuery', '    SQL.Strings = (',
    '      ''UPDATE Zzyzx_Table SET QuxColumn = 1'')', '  end', 'end']);
  Put('QuxBinary.dfm', ['TPF0']);
  Put('ZzyzxEmpty.pas', []);
end;

procedure TReportTests.TearDown;
begin
  TDirectory.Delete(FRoot, True);
end;

procedure TReportTests.Put(const AName: string; const ALines: array of string);
begin
  var Name := TPath.Combine(FSource, AName);
  TDirectory.CreateDirectory(TPath.GetDirectoryName(Name));
  TFile.WriteAllBytes(Name, TEncoding.UTF8.GetBytes(string.Join(#13#10, ALines)));
end;

function TReportTests.Survey(const AArguments: TArray<string>): Integer;
begin
  Result := RunSurvey(AArguments,
    procedure(ALine: string)
    begin
      FSaid := FSaid + ALine + sLineBreak;
    end);
end;

function TReportTests.Snapshot: string;
begin
  Result := '';
  for var Name in TDirectory.GetFiles(FSource, '*', TSearchOption.soAllDirectories) do
    Result := Result + Name + ' ' + DateTimeToStr(TFile.GetLastWriteTime(Name)) + sLineBreak;
end;

function TReportTests.Summary: string;
begin
  Assert.AreEqual(0, Survey([FSource, '-out', FOut]), FSaid);
  Result := TFile.ReadAllText(TPath.Combine(FOut, 'summary.md'));
end;

procedure TReportTests.SummaryCounts;
begin
  var Text := Summary;
  for var Row in ['| Pascal files read | 3 |', '| Forms read | 1 |', '| Skipped: binary form | 1 |',
    '| SELECT | 4 |', '| INSERT | 0 |', '| UPDATE | 1 |', '| DELETE | 1 |', '| Other statements | 0 |',
    '| Fragments (single clauses) | 1 |',
    '| Assigned directly | 2 |', '| Added line by line | 2 |', '| In a form | 1 |', '| Through a constant | 1 |',
    '| Through a variable | 0 |', '| Returned by a function | 1 |', '| Not traced | 0 |',
    '| Expressible today | 3 |', '| Needs something missing | 2 |', '| Cannot tell | 1 |',
    '| UNION | 1 |', '| function | 1 |', '| ISNULL | 1 |', '| dbo prefix | 1 |',
    '| Statements with values glued into the text | 1 |', '| Values glued into the text | 1 |',
    '| Statements with parameters | 1 |', '| Statements written or run in a loop (candidates for Prepare) | 0 |',
    '| Of these, with values glued into the text | 0 |', '| Partly read | 0 |'] do
    Assert.IsTrue(Text.Contains(Row), Row + sLineBreak + Text);
end;

procedure TReportTests.FieldReadsAreCounted;
begin
  Put('QuxReads.pas', ['unit QuxReads;', 'interface', 'implementation', 'procedure QuxRun;', 'begin',
    '  S := Query1.FieldByName(''Zzyzx'').AsString;', '  N := Query1.Fields[0].AsInteger;',
    '  Query1.ParamByName(''a'').AsInteger := 1;', 'end;', 'end.']);
  // a form has no code
  Put('QuxReadsForm.dfm', ['object Form1: TForm1', '  object Query1: TADOQuery', '  end', 'end']);
  var Text := Summary;
  for var Row in ['## How results are read in code', '| FieldByName calls | 1 |', '| Fields[...] uses | 1 |',
    '| Typed accessors (AsString, AsInteger, AsFloat ... not on parameters) | 2 |'] do
    Assert.IsTrue(Text.Contains(Row), Row + sLineBreak + Text);
  Assert.IsFalse(Text.ToLower.Contains('qux'), Text);
end;

procedure TReportTests.LoopsAreCountedAndMarked;
begin
  Put('QuxLoops.pas', ['unit QuxLoops;', 'interface', 'implementation', 'procedure QuxRun;', 'begin',
    '  Query1.SQL.Text := ''INSERT INTO QuxOne (a) VALUES (:a)'';',
    '  for I := 1 to 3 do', '  begin', '    Query1.ParamByName(''a'').AsInteger := I;', '    Query1.ExecSQL;', '  end;',
    '  for I := 1 to 3 do',
    '    Query2.SQL.Text := ''INSERT INTO QuxTwo (a) VALUES ('' + IntToStr(I) + '')'';',
    'end;', 'end.']);
  var Text := Summary;
  for var Row in ['| Statements written or run in a loop (candidates for Prepare) | 2 |',
    '| Of these, with values glued into the text | 1 |'] do
    Assert.IsTrue(Text.Contains(Row), Row + sLineBreak + Text);
  Assert.IsFalse(Text.ToLower.Contains('qux'), Text);
  var Details := TFile.ReadAllText(TPath.Combine(FOut, 'details.md'));
  Assert.IsTrue(Details.Contains('- Written or run in a loop: a candidate for Prepare'), Details);
end;

procedure TReportTests.SummaryBreaksDownCannotTellAndOtherStatements;
begin
  Put('QuxScripts.pas', ['unit QuxScripts;', 'interface', 'implementation', 'procedure QuxRun;', 'begin',
    '  Query1.SQL.Text := ''CREATE TABLE QuxSecret (a int)'';', '  Query2.SQL.Text := ''EXEC QuxProcedure'';',
    '  Query3.SQL.Text := ''SET NOCOUNT ON'';', '  Query4.SQL.Text := ''qux frobnicate zzyzx'';', 'end;', 'end.']);
  var Text := Summary;
  for var Part in ['## Why it cannot tell (statements, without fragments; one can have several reasons)',
    '| table name built at run time | 1 |', '## Other statements by kind', '| CREATE TABLE | 1 |', '| EXEC | 1 |',
    '| SET NOCOUNT | 1 |', '| other or not recognised | 1 |', '| Other statements | 4 |'] do
    Assert.IsTrue(Text.Contains(Part), Part + sLineBreak + Text);
  Assert.IsFalse(Text.ToLower.Contains('qux'), Text);
  var Details := TFile.ReadAllText(TPath.Combine(FOut, 'details.md'));
  Assert.IsTrue(Details.Contains('- Cannot tell: table name built at run time'), Details);
end;

procedure TReportTests.SummaryHasNoNames;
begin
  var Text := Summary.ToLower;
  for var Name in ['zzyzx', 'qux', 'frobnicate', 'fnsecretthing', 'query1', 'tadoquery', '.pas', '.dfm',
    TPath.GetFileName(FRoot).ToLower, 'select *', 'order by'] do
    Assert.IsFalse(Text.Contains(Name), Name);
end;

procedure TReportTests.DetailsListThePlacesAndArePrivate;
begin
  Summary;
  var Text := TFile.ReadAllText(TPath.Combine(FOut, 'details.md'));
  Assert.IsTrue(Text.Split([#10])[0].ToLower.Contains('do not share'), Text);
  for var Part in ['ZzyzxForm.pas', 'ZzyzxForm.dfm', 'QuxBinary.dfm', 'line 8', 'Query2.SQL',
    'dbo.fnSecretThing(QuxColumn)', 'UNION', 'FrobnicateSql', 'DELETE FROM Zzyzx_Table WHERE QuxColumn = {?}'] do
    Assert.IsTrue(Text.Contains(Part), Part + sLineBreak + Text);
end;

procedure TReportTests.ScannedFolderIsLeftAlone;
begin
  var Before := Snapshot;
  Summary;
  Assert.AreEqual(Before, Snapshot);
end;

procedure TReportTests.ReportFolderInsideSourceIsRefused;
begin
  var Before := Snapshot;
  Assert.AreEqual(1, Survey([FSource, '-out', TPath.Combine(FSource, 'report')]));
  Assert.AreEqual(1, Survey([FSource, '-out', FSource.ToUpper + '\']));
  Assert.AreEqual(1, Survey([FSource, '-out', FOut + '\..\QuxProject\x']));
  Assert.AreEqual(Before, Snapshot);
  Assert.IsTrue(FSaid.Contains('-out'), FSaid);
end;

procedure TReportTests.WrongArgumentsShowUsage;
begin
  for var Arguments in [TArray<string>(nil), TArray<string>.Create(FSource + '-missing', '-out', FOut),
    TArray<string>.Create(FSource, '-out'), TArray<string>.Create(FSource, '-what', '-out', FOut),
    TArray<string>.Create('-out', FOut)] do
  begin
    FSaid := '';
    Assert.AreEqual(1, Survey(Arguments));
    Assert.IsTrue(FSaid.Contains('Usage'), FSaid);
  end;
  Assert.IsFalse(TDirectory.Exists(FOut));
end;

procedure TReportTests.OverlappingFoldersAreCountedOnce;
begin
  Put('sub\QuxMore.pas', ['const SqlMore = ''SELECT a FROM t'';']);
  Assert.AreEqual(0, Survey([FSource, TPath.Combine(FSource, 'sub'), '-out', FOut]), FSaid);
  var Text := TFile.ReadAllText(TPath.Combine(FOut, 'summary.md'));
  Assert.IsTrue(Text.Contains('| Pascal files read | 4 |'), Text);
  Assert.IsTrue(Text.Contains('| SELECT | 5 |'), Text);
end;

procedure TReportTests.PartlyReadFilesAreReported;
begin
  Put('QuxBroken.pas', ['const SqlFirst = ''SELECT a FROM t'';', 'S := ''never closed', 'const SqlLost = ''SELECT b FROM u'';']);
  var Text := Summary;
  Assert.IsTrue(Text.Contains('| Pascal files read | 4 |'), Text);
  Assert.IsTrue(Text.Contains('| Partly read | 1 |'), Text);
  Assert.IsFalse(Text.Contains('QuxBroken'));
  var Details := TFile.ReadAllText(TPath.Combine(FOut, 'details.md'));
  Assert.IsTrue(Details.Contains('## Partly read files'), Details);
  Assert.IsTrue(Details.Contains('QuxBroken.pas'), Details);
end;

procedure TReportTests.EditorCopiesAreNotRead;
begin
  Put('__history\QuxOld.pas', ['const SqlOld = ''SELECT a FROM t'';']);
  Put('__recovery\QuxLost.pas', ['const SqlLost = ''SELECT a FROM t'';']);
  Assert.IsTrue(Summary.Contains('| Pascal files read | 3 |'), Summary);
end;

end.
