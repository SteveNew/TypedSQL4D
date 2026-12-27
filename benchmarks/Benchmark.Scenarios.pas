{*
 * Benchmark.Scenarios
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * RunBenchmarks — the same work through the library and through handwritten parameterised queries.
 *}

unit Benchmark.Scenarios;

interface

/// <summary>Runs every scenario on every available database and returns a Markdown report.
/// SQL Server is measured when TYPEDSQL_TEST_SQLSERVER names a database ending in _Test.</summary>
function RunBenchmarks: string;

implementation

uses
  System.SysUtils, System.Variants, System.Diagnostics, System.IOUtils,
  System.Generics.Collections, Data.DB, Data.Win.ADODB, FireDAC.Comp.Client, FireDAC.Stan.Param,
  TypedSql, TypedSql.Expressions, TypedSql.ADO, TypedSql.FireDAC;

const
  Lookups = 2000;
  Inserts = 10000;
  Rows = 50000;
  Runs = 7;

type
  /// <summary>Timings of up to three sides of a comparison. A named type, because Delphi 11 rejects an array type in an inline var.</summary>
  TSideTimes = array[0..2] of TArray<Double>;

  [Table('Bench_Item')]
  TItem = record
    Table: TSqlTable;
    Id: TSqlColumn<Integer>;
    Name, City: TSqlColumn<string>;
    Total: TSqlColumn<Double>;
  end;

  /// One database through one driver, with both ways of doing each piece of work.
  TSubject = class abstract
  public
    function Title: string; virtual; abstract;
    procedure Execute(const ASql: string); virtual; abstract;
    procedure CreateTables; virtual; abstract;
    procedure Fill; virtual; abstract;
    procedure LookupNewQuery(ALibrary: Boolean); virtual; abstract;
    procedure LookupReused(ALibrary: Boolean); virtual; abstract;
    procedure Insert(ALibrary: Boolean); virtual; abstract;
    procedure LookupPrepared; virtual; abstract;
    procedure InsertPrepared; virtual; abstract;
    procedure ReadAll(ALibrary: Boolean); virtual; abstract;
    /// Ends a transaction left open by a failure: dropping the table inside it would be undone.
    procedure Abandon; virtual; abstract;
    procedure DropTables;
  end;

  TFireDACSubject = class(TSubject)
  private
    FConnection: TFDConnection;
    FSQLite: Boolean;
    FFile: string;
  public
    constructor CreateSQLite;
    constructor CreateServer(const AServer, ADatabase: string);
    destructor Destroy; override;
    function Title: string; override;
    procedure Execute(const ASql: string); override;
    procedure CreateTables; override;
    procedure Fill; override;
    procedure LookupNewQuery(ALibrary: Boolean); override;
    procedure LookupReused(ALibrary: Boolean); override;
    procedure Insert(ALibrary: Boolean); override;
    procedure LookupPrepared; override;
    procedure InsertPrepared; override;
    procedure ReadAll(ALibrary: Boolean); override;
    procedure Abandon; override;
  end;

  TADOSubject = class(TSubject)
  private
    FConnection: TADOConnection;
  public
    constructor Create(const AServer, ADatabase: string);
    destructor Destroy; override;
    function Title: string; override;
    procedure Execute(const ASql: string); override;
    procedure CreateTables; override;
    procedure Fill; override;
    procedure LookupNewQuery(ALibrary: Boolean); override;
    procedure LookupReused(ALibrary: Boolean); override;
    procedure Insert(ALibrary: Boolean); override;
    procedure LookupPrepared; override;
    procedure InsertPrepared; override;
    procedure ReadAll(ALibrary: Boolean); override;
    procedure Abandon; override;
  end;

const
  LookupSql = 'SELECT c.* FROM Bench_Item c WHERE c.Id = :p1';
  InsertSql = 'INSERT INTO Bench_Item (Name, City, Total) VALUES (:p1, :p2, :p3)';
  ReadSql = 'SELECT c.* FROM Bench_Item c ORDER BY c.Id';

function LookupQuery(AId: Integer): ISqlSelect;
begin
  var C := TSqlTables.Get<TItem>('c');
  Result := TSql.SelectFrom(C.Table).Where(C.Id = AId);
end;

function InsertStatement(AIndex: Integer): ISqlInsert;
begin
  var C := TSqlTables.Get<TItem>;
  var Total: Double := AIndex mod 1000 + 0.25;
  Result := TSql.InsertInto(C.Table).Value(C.Name, 'Name ' + IntToStr(AIndex))
    .Value(C.City, 'Aarhus').Value(C.Total, Total);
end;

function ReadQuery: ISqlSelect;
begin
  var C := TSqlTables.Get<TItem>('c');
  Result := TSql.SelectFrom(C.Table).OrderBy(C.Id);
end;

/// Reads two columns of every row, as application code would.
procedure Consume(const AData: TDataSet; AExpected: Integer);
begin
  var C := TSqlTables.Get<TItem>('c');
  var Name := AData.FieldByName(C.Name.AsName);
  var Total := AData.FieldByName(C.Total.AsName);
  var Count := 0;
  var Sum: Double := 0;
  while not AData.Eof do
  begin
    Inc(Count);
    if Name.AsString <> '' then
      Sum := Sum + Total.AsFloat;
    AData.Next;
  end;
  if Count <> AExpected then
    raise Exception.CreateFmt('Expected %d rows, read %d (sum %g).', [AExpected, Count, Sum]);
end;

procedure TSubject.DropTables;
begin
  Execute('DROP TABLE IF EXISTS Bench_Item');
end;

{ TFireDACSubject }

constructor TFireDACSubject.CreateSQLite;
begin
  inherited Create;
  FSQLite := True;
  FFile := TPath.Combine(TPath.GetTempPath, 'typedsql-bench-' + TGUID.NewGuid.ToString + '.sqlite');
  FConnection := TFDConnection.Create(nil);
  FConnection.Params.Add('DriverID=SQLite');
  FConnection.Params.Add('Database=' + FFile);
  FConnection.Connected := True;
end;

constructor TFireDACSubject.CreateServer(const AServer, ADatabase: string);
begin
  inherited Create;
  FConnection := TFDConnection.Create(nil);
  FConnection.Params.Add('DriverID=MSSQL');
  FConnection.Params.Add('Server=' + AServer);
  FConnection.Params.Add('Database=' + ADatabase);
  FConnection.Params.Add('OSAuthent=Yes');
  FConnection.Params.Add('ODBCDriver=ODBC Driver 18 for SQL Server');
  FConnection.Params.Add('ODBCAdvanced=TrustServerCertificate=yes');
  FConnection.Connected := True;
end;

destructor TFireDACSubject.Destroy;
begin
  FConnection.Free;
  if (FFile <> '') and TFile.Exists(FFile) then
    TFile.Delete(FFile);
  inherited;
end;

function TFireDACSubject.Title: string;
begin
  if FSQLite then
    Result := 'FireDAC / SQLite (file)'
  else
    Result := 'FireDAC / SQL Server';
end;

procedure TFireDACSubject.Execute(const ASql: string);
begin
  FConnection.ExecSQL(ASql);
end;

procedure TFireDACSubject.Abandon;
begin
  if FConnection.InTransaction then
    FConnection.Rollback;
end;

procedure TFireDACSubject.CreateTables;
begin
  if FSQLite then
    Execute('CREATE TABLE Bench_Item (Id INTEGER PRIMARY KEY, Name NVARCHAR(50), City VARCHAR(30), Total DECIMAL(10,2))')
  else
    Execute('CREATE TABLE Bench_Item (Id int IDENTITY PRIMARY KEY, Name nvarchar(50), City varchar(30), Total decimal(10,2))');
end;

procedure TFireDACSubject.Fill;
begin
  Execute('DELETE FROM Bench_Item');
  FConnection.StartTransaction;
  var Query := TFDQuery.Create(nil);
  try
    Query.Connection := FConnection;
    for var I := 1 to Rows do
    begin
      TSqlFireDAC.Apply(Query, InsertStatement(I));
      Query.ExecSQL;
    end;
    FConnection.Commit;
  finally
    Query.Free;
  end;
end;

procedure TFireDACSubject.LookupNewQuery(ALibrary: Boolean);
begin
  var C := TSqlTables.Get<TItem>('c');
  var First: Integer := FConnection.ExecSQLScalar('SELECT MIN(Id) FROM Bench_Item');
  for var I := 0 to Lookups - 1 do
  begin
    var Query: TFDQuery;
    if ALibrary then
      Query := TSqlFireDAC.Open(FConnection, LookupQuery(First + I))
    else
    begin
      Query := TFDQuery.Create(nil);
      Query.Connection := FConnection;
      Query.SQL.Text := LookupSql;
      Query.Params[0].DataType := ftInteger;
      Query.Params[0].AsInteger := First + I;
      Query.Open;
    end;
    try
      Query.FieldByName(C.Name.AsName).AsString;
    finally
      Query.Free;
    end;
  end;
end;

procedure TFireDACSubject.LookupReused(ALibrary: Boolean);
begin
  var C := TSqlTables.Get<TItem>('c');
  var First: Integer := FConnection.ExecSQLScalar('SELECT MIN(Id) FROM Bench_Item');
  var Query := TFDQuery.Create(nil);
  try
    Query.Connection := FConnection;
    if not ALibrary then
    begin
      Query.SQL.Text := LookupSql;
      Query.Params[0].DataType := ftInteger;
    end;
    for var I := 0 to Lookups - 1 do
    begin
      if ALibrary then
        TSqlFireDAC.Apply(Query, LookupQuery(First + I))
      else
      begin
        Query.Close;
        Query.Params[0].AsInteger := First + I;
      end;
      Query.Open;
      Query.FieldByName(C.Name.AsName).AsString;
    end;
  finally
    Query.Free;
  end;
end;

procedure TFireDACSubject.LookupPrepared;
begin
  var C := TSqlTables.Get<TItem>('c');
  var First: Integer := FConnection.ExecSQLScalar('SELECT MIN(Id) FROM Bench_Item');
  var Query := TFDQuery.Create(nil);
  try
    Query.Connection := FConnection;
    var Key := TSql.Param<Integer>;
    var Statement := TSqlFireDAC.Prepare(Query, TSql.SelectFrom(C.Table).Where(C.Id = Key));
    for var I := 0 to Lookups - 1 do
    begin
      Query.Close;
      Statement.SetValue(Key, First + I);
      Query.Open;
      Query.FieldByName(C.Name.AsName).AsString;
    end;
  finally
    Query.Free;
  end;
end;

procedure TFireDACSubject.InsertPrepared;
begin
  Execute('DELETE FROM Bench_Item');
  FConnection.StartTransaction;
  var Query := TFDQuery.Create(nil);
  try
    Query.Connection := FConnection;
    var C := TSqlTables.Get<TItem>;
    var Name := TSql.Param<string>;
    var City := TSql.Param<string>;
    var Total := TSql.Param<Double>;
    var Statement := TSqlFireDAC.Prepare(Query,
      TSql.InsertInto(C.Table).Value(C.Name, Name).Value(C.City, City).Value(C.Total, Total));
    for var I := 1 to Inserts do
    begin
      Statement.SetValue(Name, 'Name ' + IntToStr(I));
      Statement.SetValue(City, 'Aarhus');
      Statement.SetValue(Total, I mod 1000 + 0.25);
      Query.ExecSQL;
    end;
    FConnection.Commit;
  finally
    Query.Free;
  end;
end;

procedure TFireDACSubject.Insert(ALibrary: Boolean);
begin
  Execute('DELETE FROM Bench_Item');
  FConnection.StartTransaction;
  var Query := TFDQuery.Create(nil);
  try
    Query.Connection := FConnection;
    if not ALibrary then
    begin
      Query.SQL.Text := InsertSql;
      Query.Params[0].DataType := ftWideString;
      Query.Params[0].Size := 50;
      Query.Params[1].DataType := ftString;
      Query.Params[1].Size := 30;
      Query.Params[2].DataType := ftFloat;
    end;
    for var I := 1 to Inserts do
    begin
      if ALibrary then
        TSqlFireDAC.Apply(Query, InsertStatement(I))
      else
      begin
        Query.Params[0].AsWideString := 'Name ' + IntToStr(I);
        Query.Params[1].AsString := 'Aarhus';
        Query.Params[2].AsFloat := I mod 1000 + 0.25;
      end;
      Query.ExecSQL;
    end;
    FConnection.Commit;
  finally
    Query.Free;
  end;
end;

procedure TFireDACSubject.ReadAll(ALibrary: Boolean);
begin
  var Query: TFDQuery;
  if ALibrary then
    Query := TSqlFireDAC.Open(FConnection, ReadQuery)
  else
  begin
    Query := TFDQuery.Create(nil);
    Query.Connection := FConnection;
    Query.Open(ReadSql);
  end;
  try
    Consume(Query, Rows);
  finally
    Query.Free;
  end;
end;

{ TADOSubject }

constructor TADOSubject.Create(const AServer, ADatabase: string);
begin
  inherited Create;
  FConnection := TADOConnection.Create(nil);
  FConnection.LoginPrompt := False;
  FConnection.ConnectionString := Format('Provider=MSOLEDBSQL19;Data Source=%s;Initial Catalog=%s;' +
    'Integrated Security=SSPI;Use Encryption for Data=Mandatory;Trust Server Certificate=True',
    [AServer, ADatabase]);
  FConnection.Connected := True;
end;

destructor TADOSubject.Destroy;
begin
  FConnection.Free;
  inherited;
end;

function TADOSubject.Title: string;
begin
  Result := 'ADO / SQL Server';
end;

procedure TADOSubject.Execute(const ASql: string);
begin
  FConnection.Execute(ASql);
end;

procedure TADOSubject.Abandon;
begin
  if FConnection.InTransaction then
    FConnection.RollbackTrans;
end;

procedure TADOSubject.CreateTables;
begin
  Execute('CREATE TABLE Bench_Item (Id int IDENTITY PRIMARY KEY, Name nvarchar(50), City varchar(30), Total decimal(10,2))');
end;

procedure TADOSubject.Fill;
begin
  Execute('DELETE FROM Bench_Item');
  FConnection.BeginTrans;
  var Query := TADOQuery.Create(nil);
  try
    Query.Connection := FConnection;
    for var I := 1 to Rows do
    begin
      TSqlADO.Apply(Query, InsertStatement(I));
      Query.ExecSQL;
    end;
    FConnection.CommitTrans;
  finally
    Query.Free;
  end;
end;

function FirstId(const AConnection: TADOConnection): Integer;
begin
  var Query := TADOQuery.Create(nil);
  try
    Query.Connection := AConnection;
    Query.SQL.Text := 'SELECT MIN(Id) FROM Bench_Item';
    Query.Open;
    Result := Query.Fields[0].AsInteger;
  finally
    Query.Free;
  end;
end;

procedure PrepareLookup(const AQuery: TADOQuery);
begin
  AQuery.SQL.Text := LookupSql;
  AQuery.Parameters[0].DataType := ftInteger;
end;

procedure TADOSubject.LookupNewQuery(ALibrary: Boolean);
begin
  var C := TSqlTables.Get<TItem>('c');
  var First := FirstId(FConnection);
  for var I := 0 to Lookups - 1 do
  begin
    var Query: TADOQuery;
    if ALibrary then
      Query := TSqlADO.Open(FConnection, LookupQuery(First + I))
    else
    begin
      Query := TADOQuery.Create(nil);
      Query.Connection := FConnection;
      PrepareLookup(Query);
      Query.Parameters[0].Value := First + I;
      Query.Open;
    end;
    try
      Query.FieldByName(C.Name.AsName).AsString;
    finally
      Query.Free;
    end;
  end;
end;

procedure TADOSubject.LookupReused(ALibrary: Boolean);
begin
  var C := TSqlTables.Get<TItem>('c');
  var First := FirstId(FConnection);
  var Query := TADOQuery.Create(nil);
  try
    Query.Connection := FConnection;
    if not ALibrary then
    begin
      PrepareLookup(Query);
      Query.Prepared := True;
    end;
    for var I := 0 to Lookups - 1 do
    begin
      if ALibrary then
        TSqlADO.Apply(Query, LookupQuery(First + I))
      else
      begin
        Query.Close;
        Query.Parameters[0].Value := First + I;
      end;
      Query.Open;
      Query.FieldByName(C.Name.AsName).AsString;
    end;
  finally
    Query.Free;
  end;
end;

procedure TADOSubject.LookupPrepared;
begin
  var C := TSqlTables.Get<TItem>('c');
  var First := FirstId(FConnection);
  var Query := TADOQuery.Create(nil);
  try
    Query.Connection := FConnection;
    var Key := TSql.Param<Integer>;
    var Statement := TSqlADO.Prepare(Query, TSql.SelectFrom(C.Table).Where(C.Id = Key));
    for var I := 0 to Lookups - 1 do
    begin
      Query.Close;
      Statement.SetValue(Key, First + I);
      Query.Open;
      Query.FieldByName(C.Name.AsName).AsString;
    end;
  finally
    Query.Free;
  end;
end;

procedure TADOSubject.InsertPrepared;
begin
  Execute('DELETE FROM Bench_Item');
  FConnection.BeginTrans;
  var Query := TADOQuery.Create(nil);
  try
    Query.Connection := FConnection;
    var C := TSqlTables.Get<TItem>;
    var Name := TSql.Param<string>;
    var City := TSql.Param<string>;
    var Total := TSql.Param<Double>;
    var Statement := TSqlADO.Prepare(Query,
      TSql.InsertInto(C.Table).Value(C.Name, Name).Value(C.City, City).Value(C.Total, Total));
    for var I := 1 to Inserts do
    begin
      Statement.SetValue(Name, 'Name ' + IntToStr(I));
      Statement.SetValue(City, 'Aarhus');
      Statement.SetValue(Total, I mod 1000 + 0.25);
      Query.ExecSQL;
    end;
    FConnection.CommitTrans;
  finally
    Query.Free;
  end;
end;

procedure TADOSubject.Insert(ALibrary: Boolean);
begin
  Execute('DELETE FROM Bench_Item');
  FConnection.BeginTrans;
  var Query := TADOQuery.Create(nil);
  try
    Query.Connection := FConnection;
    if not ALibrary then
    begin
      Query.SQL.Text := InsertSql;
      Query.Parameters[0].DataType := ftWideString;
      Query.Parameters[0].Size := 50;
      Query.Parameters[1].DataType := ftString;
      Query.Parameters[1].Size := 30;
      Query.Parameters[2].DataType := ftFMTBcd;
      Query.Parameters[2].Precision := 10;
      Query.Parameters[2].NumericScale := 2;
      Query.Prepared := True;
    end;
    for var I := 1 to Inserts do
    begin
      if ALibrary then
        TSqlADO.Apply(Query, InsertStatement(I))
      else
      begin
        Query.Parameters[0].Value := 'Name ' + IntToStr(I);
        Query.Parameters[1].Value := 'Aarhus';
        Query.Parameters[2].Value := I mod 1000 + 0.25;
      end;
      Query.ExecSQL;
    end;
    FConnection.CommitTrans;
  finally
    Query.Free;
  end;
end;

procedure TADOSubject.ReadAll(ALibrary: Boolean);
begin
  var Query: TADOQuery;
  if ALibrary then
    Query := TSqlADO.Open(FConnection, ReadQuery)
  else
  begin
    Query := TADOQuery.Create(nil);
    Query.Connection := FConnection;
    Query.SQL.Text := ReadSql;
    Query.Open;
  end;
  try
    Consume(Query, Rows);
  finally
    Query.Free;
  end;
end;

{ measuring }

function Median(const AValues: TArray<Double>): Double;
begin
  var Sorted := Copy(AValues);
  TArray.Sort<Double>(Sorted);
  Result := Sorted[Length(Sorted) div 2];
end;

function Percent(AValue, AReference: Double): string;
begin
  Result := Format('%.1f %%', [(AValue / AReference - 1) * 100], TFormatSettings.Invariant);
  if AValue >= AReference then
    Result := '+' + Result;
end;

/// APrepared, when given, is a third side: the statement prepared once with TSql.Param.
function Measure(const ATitle: string; const AWork: TProc<Boolean>; const APrepared: TProc = nil): string;
begin
  var Sides := 2;
  if Assigned(APrepared) then
    Sides := 3;
  var Times: TSideTimes;
  var Work: TProc<Integer> :=
    procedure(ASide: Integer)
    begin
      if ASide = 2 then
        APrepared()
      else
        AWork(ASide = 1);
    end;
  for var Side := 0 to Sides - 1 do
    Work(Side);                        // warm-up
  for var Run := 1 to Runs do
  begin
    // rotate the order, so that no side always runs on the warmer cache
    for var Step := 0 to Sides - 1 do
    begin
      var Side := (Run + Step) mod Sides;
      var Watch := TStopwatch.StartNew;
      Work(Side);
      Times[Side] := Times[Side] + [Watch.Elapsed.TotalMilliseconds];
    end;
  end;
  var Hand := Median(Times[0]);
  var Lib := Median(Times[1]);
  Result := Format('| %s | %.1f | %.1f | %s |', [ATitle, Hand, Lib, Percent(Lib, Hand)], TFormatSettings.Invariant);
  if Sides = 3 then
  begin
    var Prepared := Median(Times[2]);
    Result := Result + Format(' %.1f | %s |', [Prepared, Percent(Prepared, Hand)], TFormatSettings.Invariant);
  end
  else
    Result := Result + ' | |';
  Writeln(Result);
end;

procedure RunSubject(const ASubject: TSubject; const AReport: TStringBuilder);
begin
  ASubject.DropTables;
  try
    ASubject.CreateTables;
    ASubject.Fill;
    AReport.AppendLine.AppendLine('### ' + ASubject.Title).AppendLine;
    AReport.AppendLine('| Scenario | Handwritten ms | Library ms | Difference | Prepared ms | Difference |')
      .AppendLine('|---|---|---|---|---|---|');
    AReport.AppendLine(Measure(Format('%d lookups, new query each', [Lookups]),
      procedure(ALibrary: Boolean) begin ASubject.LookupNewQuery(ALibrary); end));
    AReport.AppendLine(Measure(Format('%d lookups, one reused query', [Lookups]),
      procedure(ALibrary: Boolean) begin ASubject.LookupReused(ALibrary); end,
      procedure begin ASubject.LookupPrepared; end));
    AReport.AppendLine(Measure(Format('read %d rows', [Rows]),
      procedure(ALibrary: Boolean) begin ASubject.ReadAll(ALibrary); end));
    // last, because it empties the table
    AReport.AppendLine(Measure(Format('%d inserts, one reused query', [Inserts]),
      procedure(ALibrary: Boolean) begin ASubject.Insert(ALibrary); end,
      procedure begin ASubject.InsertPrepared; end));
  finally
    ASubject.Abandon;
    ASubject.DropTables;
  end;
end;

function ServerSettings(out AServer, ADatabase: string): Boolean;
begin
  AServer := '';
  ADatabase := '';
  for var Part in GetEnvironmentVariable('TYPEDSQL_TEST_SQLSERVER').Split([';']) do
  begin
    var Pair := Part.Split(['=']);
    if Length(Pair) <> 2 then
      Continue;
    if SameText(Trim(Pair[0]), 'server') then
      AServer := Trim(Pair[1])
    else if SameText(Trim(Pair[0]), 'database') then
      ADatabase := Trim(Pair[1]);
  end;
  Result := (AServer <> '') and (ADatabase <> '');
  if Result and not ADatabase.EndsWith('_Test', True) then
    raise Exception.CreateFmt('Refusing to run against "%s": the database name must end in _Test.', [ADatabase]);
end;

function RunBenchmarks: string;
begin
  var Server, Database: string;
  // checked first: a wrong setting must stop the run before anything is touched
  var UseServer := ServerSettings(Server, Database);
  var Report := TStringBuilder.Create;
  try
    Report.AppendLine(Format('Median of %d runs per side, %d-bit.', [Runs, SizeOf(Pointer) * 8]));
    var Subject: TSubject := TFireDACSubject.CreateSQLite;
    try
      RunSubject(Subject, Report);
    finally
      Subject.Free;
    end;
    if UseServer then
    begin
      Subject := TFireDACSubject.CreateServer(Server, Database);
      try
        RunSubject(Subject, Report);
      finally
        Subject.Free;
      end;
      Subject := TADOSubject.Create(Server, Database);
      try
        RunSubject(Subject, Report);
      finally
        Subject.Free;
      end;
    end
    else
      Report.AppendLine.AppendLine('SQL Server not measured: TYPEDSQL_TEST_SQLSERVER is not set.');
    Result := Report.ToString;
  finally
    Report.Free;
  end;
end;

end.
