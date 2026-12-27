{*
 * Survey.Report
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TScan, ScanFolders, RunSurvey — surveying folders and writing the shareable and private reports.
 *}

unit Survey.Report;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.Generics.Collections, System.Generics.Defaults,
  Survey.Source, Survey.Collect, Survey.Sql, Survey.Trace;

type
  /// <summary>Everything found in the scanned folders.</summary>
  TScan = record
    /// <summary>How many Pascal files were read.</summary>
    Files: Integer;
    /// <summary>How many forms were read.</summary>
    Forms: Integer;
    /// <summary>The files that were not read, each as "reason: file name".</summary>
    Skipped: TArray<string>;
    /// <summary>The files that were read only up to an unterminated string or comment.</summary>
    Partly: TArray<string>;
    /// <summary>How the code reads the fields of results, summed over the Pascal files.</summary>
    Reads: TReadCounts;
    /// <summary>The SQL found.</summary>
    Statements: TArray<TFound>;
    /// <summary>What was found out about each of Statements.</summary>
    Findings: TArray<TFinding>;
  end;

/// <summary>Reads every Pascal file and text form below the folders. Nothing in them is changed.</summary>
function ScanFolders(const AFolders: TArray<string>): TScan;
/// <summary>The report that can be shared: counts only, in words that are fixed in this tool.</summary>
function SummaryText(const AScan: TScan): string;
/// <summary>The private report: file, line, SQL and findings.</summary>
function DetailText(const AScan: TScan): string;
/// <summary>The command line: folders to scan and -out for the reports. Returns 0 when done,
/// 1 for wrong arguments and 2 when it failed.</summary>
function RunSurvey(const AArguments: TArray<string>; const AOut: TProc<string>): Integer;

implementation

const
  SkippedNotAnalysed = 'could not be analysed';

  KindNames: array[TSqlKind] of string = ('Not recognised', 'SELECT', 'INSERT', 'UPDATE', 'DELETE',
    'Other statements', 'Fragments (single clauses)');
  DetailKinds: array[TSqlKind] of string = ('text', 'SELECT', 'INSERT', 'UPDATE', 'DELETE', 'other statement',
    'fragment');
  ReachNames: array[TReach] of string = ('Assigned directly', 'Added line by line', 'In a form', 'Through a constant',
    'Through a variable', 'Returned by a function', 'Not traced');
  VerdictNames: array[TVerdict] of string = ('Expressible today', 'Needs something missing', 'Cannot tell');

  DefaultOut = 'sql-survey-report';
  Usage = 'Usage: SqlSurvey <folder> [<folder> ...] [-out <report folder>]' + sLineBreak +
    'Reads the Delphi sources and text forms below the folders and writes summary.md (counts only)' + sLineBreak +
    'and details.md (private) to the report folder, by default ' + DefaultOut + ' in the current folder.';

type
  TKindCounts = array[TSqlKind] of Integer;
  TReachCounts = array[TReach] of Integer;
  TVerdictCounts = array[TVerdict] of Integer;

function WithDelimiter(const AFolder: string): string;
begin
  Result := IncludeTrailingPathDelimiter(TPath.GetFullPath(AFolder));
end;

procedure Find(const AFolder: string; AFiles: TStringList);
begin
  for var Name in TDirectory.GetFiles(AFolder) do
  begin
    var Extension := TPath.GetExtension(Name).ToLower;
    if (Extension = '.pas') or (Extension = '.dpr') or (Extension = '.inc') or (Extension = '.dfm') then
      AFiles.Add(Name);
  end;
  for var Name in TDirectory.GetDirectories(AFolder) do
  begin
    // the editor's old copies would count the same SQL again
    var Last := TPath.GetFileName(Name).ToLower;
    if (Last <> '__history') and (Last <> '__recovery') then
      Find(Name, AFiles);
  end;
end;

function ScanFolders(const AFolders: TArray<string>): TScan;
begin
  Result := Default(TScan);
  var Files := TStringList.Create;
  var Pieces := TList<TPiece>.Create;
  var Uses_ := TList<TUse>.Create;
  try
    // sorted and without duplicates, also when the folders overlap
    Files.CaseSensitive := False;
    Files.Sorted := True;
    Files.Duplicates := dupIgnore;
    for var Folder in AFolders do
      Find(ExcludeTrailingPathDelimiter(TPath.GetFullPath(Folder)), Files);
    for var Name in Files do
    begin
      var Text, Why: string;
      if not TryReadSource(Name, Text, Why) then
      begin
        Result.Skipped := Result.Skipped + [Why + ': ' + Name];
        Continue;
      end;
      try
        var Complete: Boolean;
        var Tokens := Tokenize(Text, Complete);
        Collect(Name, Tokens, Pieces, Uses_);
        if not SameText(TPath.GetExtension(Name), '.dfm') then
        begin
          var Reads := CountReads(Tokens);
          Inc(Result.Reads.FieldByName, Reads.FieldByName);
          Inc(Result.Reads.FieldsIndexed, Reads.FieldsIndexed);
          Inc(Result.Reads.Accessors, Reads.Accessors);
        end;
        if not Complete then
          Result.Partly := Result.Partly + [Name];
      except
        on Exception do
        begin
          Result.Skipped := Result.Skipped + [SkippedNotAnalysed + ': ' + Name];
          Continue;
        end;
      end;
      if SameText(TPath.GetExtension(Name), '.dfm') then
        Inc(Result.Forms)
      else
        Inc(Result.Files);
    end;
    Result.Statements := Trace(Pieces, Uses_);
    SetLength(Result.Findings, Length(Result.Statements));
    for var I := 0 to High(Result.Statements) do
      Result.Findings[I] := Judge(Result.Statements[I].Piece.Text, Result.Statements[I].Piece.Conditional);
  finally
    Uses_.Free;
    Pieces.Free;
    Files.Free;
  end;
end;

procedure Table(AText: TStringBuilder; const ATitle, AWhat, ACount: string);
begin
  AText.AppendLine.AppendLine('## ' + ATitle).AppendLine;
  AText.AppendLine('| ' + AWhat + ' | ' + ACount + ' |').AppendLine('|---|---:|');
end;

procedure Row(AText: TStringBuilder; const AName: string; ACount: Integer);
begin
  AText.AppendLine('| ' + AName + ' | ' + ACount.ToString + ' |');
end;

/// The names with the most statements first.
procedure CountTable(AText: TStringBuilder; const ATitle, AWhat: string; ACounts: TDictionary<string, Integer>);
begin
  Table(AText, ATitle, AWhat, 'Statements');
  var Pairs := ACounts.ToArray;
  TArray.Sort<TPair<string, Integer>>(Pairs, TComparer<TPair<string, Integer>>.Construct(
    function(const ALeft, ARight: TPair<string, Integer>): Integer
    begin
      Result := ARight.Value - ALeft.Value;
      if Result = 0 then
        Result := CompareStr(ALeft.Key, ARight.Key);
    end));
  for var Pair in Pairs do
    Row(AText, Pair.Key, Pair.Value);
end;

procedure Tally(ACounts: TDictionary<string, Integer>; const ANames: TArray<string>);
begin
  for var Name in ANames do
  begin
    var Count := 0;
    ACounts.TryGetValue(Name, Count);
    ACounts.AddOrSetValue(Name, Count + 1);
  end;
end;

function SummaryText(const AScan: TScan): string;
begin
  var Kinds := Default(TKindCounts);
  var Reaches := Default(TReachCounts);
  var Verdicts := Default(TVerdictCounts);
  var GluedStatements := 0;
  var Glued := 0;
  var WithParameters := 0;
  var Looped := 0;
  var LoopedGlued := 0;
  var Skips := TDictionary<string, Integer>.Create;
  var Unknown := TDictionary<string, Integer>.Create;
  var Others := TDictionary<string, Integer>.Create;
  var Missing := TDictionary<string, Integer>.Create;
  var Server := TDictionary<string, Integer>.Create;
  var Text := TStringBuilder.Create;
  try
    for var Item in AScan.Skipped do
      Tally(Skips, [Copy(Item, 1, Pos(': ', Item) - 1)]);
    for var I := 0 to High(AScan.Statements) do
    begin
      var Found := AScan.Statements[I];
      var Finding := AScan.Findings[I];
      Inc(Kinds[Found.Kind]);
      Inc(Reaches[Found.Reach]);
      // a single clause is only part of a statement
      if Found.Kind <> skFragment then
      begin
        Inc(Verdicts[Finding.Verdict]);
        Tally(Unknown, Finding.Reasons);
      end;
      if Finding.OtherKind <> '' then
        Tally(Others, [Finding.OtherKind]);
      Tally(Missing, Finding.Missing);
      Tally(Server, Finding.ServerSpecific);
      if Finding.GluedValues > 0 then
        Inc(GluedStatements);
      Inc(Glued, Finding.GluedValues);
      if Finding.Parameters > 0 then
        Inc(WithParameters);
      if (Found.Kind <> skFragment) and Found.Piece.Repeated then
      begin
        Inc(Looped);
        if Finding.GluedValues > 0 then
          Inc(LoopedGlued);
      end;
    end;

    Text.AppendLine('# SQL survey: summary').AppendLine;
    Text.AppendLine('Counts only: no file names, SQL or names from the scanned code.');
    Text.AppendLine('An estimate from reading the text; nothing was compiled or run against a database.');
    Table(Text, 'Files', 'What', 'Count');
    Row(Text, 'Pascal files read', AScan.Files);
    Row(Text, 'Forms read', AScan.Forms);
    Row(Text, 'Partly read', Length(AScan.Partly));
    for var Pair in Skips do
      Row(Text, 'Skipped: ' + Pair.Key, Pair.Value);
    Table(Text, 'SQL found', 'Kind', 'Count');
    for var Kind := skSelect to High(TSqlKind) do
      Row(Text, KindNames[Kind], Kinds[Kind]);
    Table(Text, 'How it reaches a query', 'Way', 'Count');
    for var Reach := Low(TReach) to High(TReach) do
      Row(Text, ReachNames[Reach], Reaches[Reach]);
    Table(Text, 'Could TypedSQL4D express it? (statements, without fragments)', 'Verdict', 'Count');
    for var Verdict := Low(TVerdict) to High(TVerdict) do
      Row(Text, VerdictNames[Verdict], Verdicts[Verdict]);
    CountTable(Text, 'Why it cannot tell (statements, without fragments; one can have several reasons)', 'Reason',
      Unknown);
    CountTable(Text, 'Missing in TypedSQL4D (statements and fragments using it)', 'Feature', Missing);
    CountTable(Text, 'Other statements by kind', 'Kind', Others);
    CountTable(Text, 'Specific to SQL Server (statements and fragments using it)', 'Feature', Server);
    Table(Text, 'Values and parameters', 'What', 'Count');
    Row(Text, 'Statements with values glued into the text', GluedStatements);
    Row(Text, 'Values glued into the text', Glued);
    Row(Text, 'Statements with parameters', WithParameters);
    Row(Text, 'Statements written or run in a loop (candidates for Prepare)', Looped);
    Row(Text, 'Of these, with values glued into the text', LoopedGlued);
    Table(Text, 'How results are read in code', 'What', 'Count');
    Row(Text, 'FieldByName calls', AScan.Reads.FieldByName);
    Row(Text, 'Fields[...] uses', AScan.Reads.FieldsIndexed);
    Row(Text, 'Typed accessors (AsString, AsInteger, AsFloat ... not on parameters)', AScan.Reads.Accessors);
    Result := Text.ToString;
  finally
    Text.Free;
    Server.Free;
    Missing.Free;
    Others.Free;
    Unknown.Free;
    Skips.Free;
  end;
end;

function DetailText(const AScan: TScan): string;
begin
  var Text := TStringBuilder.Create;
  try
    Text.AppendLine('PRIVATE - do not share: file names and SQL from the scanned code.').AppendLine;
    Text.AppendLine('# SQL survey: details');
    var FileName := '';
    for var I := 0 to High(AScan.Statements) do
    begin
      var Found := AScan.Statements[I];
      var Finding := AScan.Findings[I];
      if not SameText(Found.Piece.FileName, FileName) then
      begin
        FileName := Found.Piece.FileName;
        Text.AppendLine.AppendLine('## ' + FileName);
      end;
      Text.AppendLine.AppendLine('### line ' + Found.Piece.Line.ToString + ': ' + DetailKinds[Found.Kind] + ', ' +
        ReachNames[Found.Reach].ToLower + ', ' + VerdictNames[Finding.Verdict].ToLower).AppendLine;
      var Where := 'Name: ' + Found.Piece.Name;
      if Found.Piece.Routine <> '' then
        Where := Where + ' (in ' + Found.Piece.Routine + ')';
      Text.AppendLine('- ' + Where);
      if Found.Piece.Conditional then
        Text.AppendLine('- Parts are added only in some cases');
      if Found.Piece.Repeated then
        Text.AppendLine('- Written or run in a loop: a candidate for Prepare');
      if Finding.Reasons <> nil then
        Text.AppendLine('- Cannot tell: ' + string.Join(', ', Finding.Reasons));
      if Finding.OtherKind <> '' then
        Text.AppendLine('- Kind: ' + Finding.OtherKind);
      if Finding.Missing <> nil then
        Text.AppendLine('- Missing: ' + string.Join(', ', Finding.Missing));
      if Finding.ServerSpecific <> nil then
        Text.AppendLine('- SQL Server: ' + string.Join(', ', Finding.ServerSpecific));
      if Finding.GluedValues > 0 then
        Text.AppendLine('- Values glued into the text: ' + Finding.GluedValues.ToString);
      Text.AppendLine.AppendLine('~~~~sql');
      Text.AppendLine(Found.Piece.Text.Replace(Hole, '{?}'));
      Text.AppendLine('~~~~');
    end;
    if AScan.Partly <> nil then
    begin
      Text.AppendLine.AppendLine('## Partly read files').AppendLine;
      Text.AppendLine('Read up to an unterminated string or comment; SQL after that is missing.').AppendLine;
      for var Item in AScan.Partly do
        Text.AppendLine('- ' + Item);
    end;
    if AScan.Skipped <> nil then
    begin
      Text.AppendLine.AppendLine('## Skipped files').AppendLine;
      for var Item in AScan.Skipped do
        Text.AppendLine('- ' + Item);
    end;
    Result := Text.ToString;
  finally
    Text.Free;
  end;
end;

function RunSurvey(const AArguments: TArray<string>; const AOut: TProc<string>): Integer;
begin
  try
    var Folders: TArray<string> := nil;
    var Target := '';
    var Wrong := '';
    var I := 0;
    while I <= High(AArguments) do
    begin
      if SameText(AArguments[I], '-out') then
      begin
        if I = High(AArguments) then
          Wrong := '-out needs a folder.'
        else
          Target := AArguments[I + 1];
        Inc(I);
      end
      else if AArguments[I].StartsWith('-') then
        Wrong := 'Unknown option ' + AArguments[I] + '.'
      else if not TDirectory.Exists(AArguments[I]) then
        Wrong := 'Folder not found: ' + AArguments[I]
      else
        Folders := Folders + [AArguments[I]];
      Inc(I);
    end;
    if (Wrong = '') and (Folders = nil) then
      Wrong := 'Name at least one folder to scan.';
    if Wrong <> '' then
    begin
      AOut(Wrong);
      AOut(Usage);
      Exit(1);
    end;
    if Target = '' then
      Target := DefaultOut;
    for var Folder in Folders do
      if WithDelimiter(Target).ToUpper.StartsWith(WithDelimiter(Folder).ToUpper) then
      begin
        AOut('The report folder may not be inside a scanned folder: choose another one with -out.');
        Exit(1);
      end;

    var Scan := ScanFolders(Folders);
    var Full := TPath.GetFullPath(Target);
    TDirectory.CreateDirectory(Full);
    var Summary := TPath.Combine(Full, 'summary.md');
    var Details := TPath.Combine(Full, 'details.md');
    TFile.WriteAllText(Summary, SummaryText(Scan), TEncoding.UTF8);
    TFile.WriteAllText(Details, DetailText(Scan), TEncoding.UTF8);
    AOut(Format('Read %d Pascal files and %d forms (%d only partly), skipped %d, found %d pieces of SQL.',
      [Scan.Files, Scan.Forms, Length(Scan.Partly), Length(Scan.Skipped), Length(Scan.Statements)]));
    AOut('Counts, safe to share:  ' + Summary);
    AOut('Private, do not share:  ' + Details);
    Result := 0;
  except
    on E: Exception do
    begin
      AOut('The survey failed: ' + E.ClassName + ': ' + E.Message);
      Result := 2;
    end;
  end;
end;

end.
