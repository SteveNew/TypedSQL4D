{*
 * Test.FireDAC.Metadata
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TMetadataTests — column metadata read from SQLite, its use and its caching.
 *}

unit Test.FireDAC.Metadata;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql, Test.FireDAC.Support;

type
  [TestFixture]
  TSQLiteMetadataTests = class
  private
    FConnection: TFDConnection;
    FFile: string;
    function Describe(const AConnection: TFDConnection; const ATable: string): string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure ReadsColumnsWithDeclaredCasing;
    [Test] procedure GeneratedColumnsAndViews;
    [Test] procedure OnlyIntegerPrimaryKeyIsIdentity;
    [Test] procedure AppliedParametersUseColumnTypes;
    [Test] procedure ExplicitKeyIsAllowedGeneratedColumnIsNot;
    [Test] procedure FileDatabaseIsCachedUntilCleared;
    [Test] procedure TemporaryTablesDoNotLeak;
    [Test] procedure MemoryDatabaseIsNeverCached;
  end;

implementation

uses
  System.IOUtils, System.TypInfo, Data.DB, TypedSql.FireDAC, Test.Support;

procedure TSQLiteMetadataTests.Setup;
begin
  TSqlMetadataCache.Clear;
  FConnection := MemoryDatabase;
  FFile := TPath.Combine(TPath.GetTempPath, 'typedsql-' + TGUID.NewGuid.ToString + '.sqlite');
end;

procedure TSQLiteMetadataTests.TearDown;
begin
  FConnection.Free;
  if TFile.Exists(FFile) then
    TFile.Delete(FFile);
end;

/// name:type:size plus I (identity) and C (computed), one entry per column
function TSQLiteMetadataTests.Describe(const AConnection: TFDConnection; const ATable: string): string;
begin
  var Info: TSqlTableInfo;
  var Source := TSqlFireDAC.Metadata(AConnection);
  if not Source.TryGetTable(ATable, Info) then
    Exit('-');
  Result := Info.Name + '|';
  for var Column in Info.Columns do
  begin
    Result := Result + Column.Name + ':' +
      GetEnumName(TypeInfo(TFieldType), Ord(Column.DataType)).Substring(2) + ':' + IntToStr(Column.Size);
    if Column.Identity then
      Result := Result + 'I';
    if Column.Computed then
      Result := Result + 'C';
    Result := Result + ' ';
  end;
  Result := Result.TrimRight;
end;

procedure TSQLiteMetadataTests.ReadsColumnsWithDeclaredCasing;
begin
  Assert.AreEqual('Customer|Id:Largeint:0I Name:WideString:50 City:WideString:30 Code:WideString:10 ' +
    'created_at:DateTime:0 Born:Date:0 Active:Boolean:0 Uid:Guid:0 Total:Float:0',
    Describe(FConnection, 'CUSTOMER'), False);
  Assert.AreEqual('-', Describe(FConnection, 'Nope'));
end;

procedure TSQLiteMetadataTests.GeneratedColumnsAndViews;
begin
  FConnection.ExecSQL('CREATE TABLE G (Name TEXT, Big TEXT GENERATED ALWAYS AS (upper(Name)) VIRTUAL)');
  FConnection.ExecSQL('CREATE VIEW V AS SELECT Id, Id + 1 AS Next FROM Customer');
  Assert.AreEqual('G|Name:WideMemo:0 Big:WideMemo:0C', Describe(FConnection, 'G'), False);
  Assert.AreEqual('V|Id:Largeint:0 Next:Unknown:0', Describe(FConnection, 'V'), False);
end;

procedure TSQLiteMetadataTests.OnlyIntegerPrimaryKeyIsIdentity;
begin
  FConnection.ExecSQL('CREATE TABLE Pair (A INTEGER, B INTEGER, PRIMARY KEY (A, B))');
  FConnection.ExecSQL('CREATE TABLE Bare (Id INTEGER PRIMARY KEY) WITHOUT ROWID');
  FConnection.ExecSQL('CREATE TABLE Short (Id INT PRIMARY KEY)');
  Assert.AreEqual('Pair|A:Largeint:0 B:Largeint:0', Describe(FConnection, 'Pair'), False);
  Assert.AreEqual('Bare|Id:Largeint:0', Describe(FConnection, 'Bare'), False);
  Assert.AreEqual('Short|Id:Largeint:0', Describe(FConnection, 'Short'), False);
  Assert.AreEqual('Bare|Id:Largeint:0', Describe(FConnection, 'main.Bare'), False);
end;

procedure TSQLiteMetadataTests.AppliedParametersUseColumnTypes;
begin
  var C := TSqlTables.Get<TCustomer>('c');
  var Day: TDate := EncodeDate(1980, 5, 17);
  var Query := TFDQuery.Create(nil);
  try
    Query.Connection := FConnection;
    TSqlFireDAC.Apply(Query, TSql.InsertInto(C.Table).Value(C.Name, 'a').Value(C.Born, Day));
    Assert.IsTrue(Query.Params[0].DataType = ftWideString);
    Assert.AreEqual(50, Integer(Query.Params[0].Size));
    Assert.IsTrue(Query.Params[1].DataType = ftDate);
    Query.ExecSQL;
    TSqlFireDAC.Apply(Query, TSql.SelectFrom(C.Table).Where(C.Born = Day));
    Query.Open;
    Assert.AreEqual(1, Query.RecordCount);
    var Wrong: ISqlStatement := TSql.SelectFrom(C.Table).Where(C.Born.Field = 'yesterday');
    CheckRaises(procedure begin TSqlFireDAC.Apply(Query, Wrong); end, 'Customer.Born');
  finally
    Query.Free;
  end;
end;

procedure TSQLiteMetadataTests.ExplicitKeyIsAllowedGeneratedColumnIsNot;
begin
  FConnection.ExecSQL('CREATE TABLE G (Id INTEGER PRIMARY KEY, Name TEXT, Big TEXT GENERATED ALWAYS AS (upper(Name)))');
  var G := TSqlTable.Create('G');
  var Query := TFDQuery.Create(nil);
  try
    Query.Connection := FConnection;
    TSqlFireDAC.Apply(Query, TSql.InsertInto(G).Value(G.Column('Id'), 77).Value(G.Column('Name'), 'x'));
    Query.ExecSQL;
    Assert.AreEqual(77, Integer(FConnection.ExecSQLScalar('SELECT Id FROM G')));
    var Generated: ISqlStatement := TSql.InsertInto(G).Value(G.Column('Big'), 'x');
    CheckRaises(procedure begin TSqlFireDAC.Apply(Query, Generated); end, 'assigned by the database');
  finally
    Query.Free;
  end;
end;

procedure TSQLiteMetadataTests.FileDatabaseIsCachedUntilCleared;
begin
  var First := OpenSQLite(FFile);
  var Second: TFDConnection := nil;
  try
    First.ExecSQL('CREATE TABLE T (A TEXT)');
    Assert.AreEqual('T|A:WideMemo:0', Describe(First, 'T'), False);
    First.ExecSQL('ALTER TABLE T ADD B INTEGER');
    Second := OpenSQLite(FFile);
    Assert.AreEqual('T|A:WideMemo:0', Describe(Second, 'T'), False);
    TSqlMetadataCache.Clear;
    Assert.AreEqual('T|A:WideMemo:0 B:Largeint:0', Describe(Second, 'T'), False);
  finally
    Second.Free;
    First.Free;
  end;
end;

procedure TSQLiteMetadataTests.TemporaryTablesDoNotLeak;
begin
  var Plain := OpenSQLite(FFile);
  var Shadowing: TFDConnection := nil;
  try
    Plain.ExecSQL('CREATE TABLE T (A TEXT)');
    Shadowing := OpenSQLite(FFile);
    Shadowing.ExecSQL('CREATE TEMP TABLE T (Z INTEGER)');
    Assert.AreEqual('T|Z:Largeint:0', Describe(Shadowing, 'T'), False);
    Assert.AreEqual('T|A:WideMemo:0', Describe(Plain, 'T'), False);
    // also when the shared entry is already cached
    Assert.AreEqual('T|Z:Largeint:0', Describe(Shadowing, 't'), False);
  finally
    Shadowing.Free;
    Plain.Free;
  end;
end;

procedure TSQLiteMetadataTests.MemoryDatabaseIsNeverCached;
begin
  FConnection.ExecSQL('CREATE TABLE T (A TEXT)');
  Assert.AreEqual('T|A:WideMemo:0', Describe(FConnection, 'T'), False);
  FConnection.ExecSQL('ALTER TABLE T ADD B INTEGER');
  Assert.AreEqual('T|A:WideMemo:0 B:Largeint:0', Describe(FConnection, 'T'), False);
end;

initialization
  TDUnitX.RegisterTestFixture(TSQLiteMetadataTests);

end.
