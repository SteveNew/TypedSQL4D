{*
 * Test.Mssql.LargeLists
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TMssqlLargeListTests — long IsIn lists return the same SQL Server rows as one parameter per value,
 * through FireDAC and ADO.
 *}

unit Test.Mssql.LargeLists;

interface

uses
  System.SysUtils, System.Variants, System.Classes, Data.DB, Data.FmtBcd, Data.Win.ADODB,
  FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql, TypedSql.Expressions, Test.Mssql.Support;

type
  [Table('Measure')]
  TMeasure = record
    Table: TSqlTable;
    Id: TSqlColumn<Integer>;
    Weight, Ratio: TSqlColumn<Double>;
    Mark: TSqlColumn<string>;
  end;

  TPadding = reference to function(AIndex: Integer): Variant;

  [TestFixture]
  TMssqlLargeListTests = class
  private
    FFireDAC: TFDConnection;
    FAdo: TADOConnection;
    C: TCustomer;
    M: TMeasure;
    FLevel: Integer;
    function Padded(const AWanted: array of Variant; const APadding: TPadding): TArray<Variant>;
    function Read(AData: TDataSet): string;
    function FireIds(const AQuery: ISqlStatement): string;
    function AdoIds(const AQuery: ISqlStatement): string;
    function ParamCount(const AQuery: ISqlStatement): Integer;
    procedure SameRows(const AField, AId: TSqlField; const ATable: TSqlTable; const AWanted: array of Variant;
      const APadding: TPadding; const AExpected: string; AAsJson: Boolean = True);
    procedure Customers(const AField: TSqlField; const AWanted: array of Variant; const APadding: TPadding;
      const AExpected: string; AAsJson: Boolean = True);
    procedure Measures(const AField: TSqlField; const AWanted: array of Variant; const APadding: TPadding;
      const AExpected: string; AAsJson: Boolean = True);
    function Range(AFirst, ACount: Integer): TArray<Integer>;
    procedure ManyRows;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure Integers;
    [Test] procedure UnicodeText;
    [Test] procedure AnsiText;
    [Test] procedure LongerTextNeverMatches;
    [Test] procedure ColumnWithItsOwnCollation;
    [Test] procedure DatesAndTimes;
    [Test] procedure BooleansAndGuids;
    [Test] procedure DecimalsAndMoney;
    [Test] procedure DoublesInAMoneyColumn;
    [Test] procedure FloatingPoint;
    [Test] procedure ExpressionsWithoutAColumn;
    [Test] procedure TwentyThousandValues;
    [Test] procedure UpdateAndDeleteReportRows;
    [Test] procedure ReusedQuery;
    [Test] procedure LevelQueryAnswers;
    [Test] procedure OldLevelUsesParameters;
  end;

implementation

uses
  TypedSql.Dialects, TypedSql.Metadata, TypedSql.FireDAC, TypedSql.ADO;

const
  Smile = #$D83D#$DE00;
  AGuid = '{11111111-2222-3333-4444-555555555555}';
  Wide = '1234567890123456789012345678.1234567891';

function Whole(AIndex: Integer): Variant;
begin
  Result := 1000000 + AIndex;
end;

function Word_(AIndex: Integer): Variant;
begin
  Result := 'zz' + IntToStr(AIndex);
end;

function Past(AIndex: Integer): Variant;
begin
  Result := VarFromDateTime(EncodeDate(1900, 1, 1) + AIndex);
end;

function Early(AIndex: Integer): Variant;
begin
  Result := VarFromDateTime((AIndex + 1) / SecsPerDay);
end;

function Fraction(AIndex: Integer): Variant;
begin
  var Value: Double := 1000.5 + AIndex;
  Result := Value;
end;

function Number(const AText: string): Variant;
begin
  Result := VarFMTBcdCreate(StrToBcd(AText, TFormatSettings.Invariant));
end;

procedure TMssqlLargeListTests.Setup;
begin
  RecreateSchema;
  FFireDAC := OpenFireDAC;
  FAdo := OpenADO;
  C := TSqlTables.Get<TCustomer>('c');
  M := TSqlTables.Get<TMeasure>('m');
  FLevel := 0;
  FFireDAC.ExecSQL('CREATE TABLE Measure (Id int PRIMARY KEY, Weight float, Ratio real, ' +
    'Mark varchar(10) COLLATE Latin1_General_CS_AS)');
  FFireDAC.ExecSQL('INSERT INTO Measure VALUES (1, 5, 5, ''abc''), (2, 0.1E0, 0.1E0, ''ABC''), ' +
    '(3, 1E0 / 3, 2, ''x''), (4, 1E300, 3, ''y'')');
  FFireDAC.ExecSQL('INSERT INTO Customer (Name, City, Code, Notes, Plain, Created, Stamp3, Stamp7, Minute, ' +
    'Born, Alarm, Active, Uid, Total, Wide, Price, Big) VALUES (N''Anne'', ''Århus'', ''AB'', ' +
    'REPLICATE(CAST(N''n'' AS nvarchar(max)), 5000), REPLICATE(CAST(''p'' AS varchar(max)), 9000), ' +
    '''2026-01-10T08:30:15.127'', ''2026-01-10T08:30:15.127'', ''2026-01-10T08:30:15.127'', ' +
    '''2026-01-10T08:30:00'', ''1980-05-17'', ''08:30:15'', 1, ''11111111-2222-3333-4444-555555555555'', ' +
    '1.234567, ' + Wide + ', 922337203685477.5807, 9223372036854775807)');
  FFireDAC.ExecSQL('INSERT INTO Customer (Name, City, Code, Active, Total, Big) VALUES (N''Æbler' + Smile +
    ''', ''æøå'', ''æ'', 0, 100, -9223372036854775808)');
  FFireDAC.ExecSQL('INSERT INTO Customer (Name, City, Code) VALUES (N''a"b\c'', ''' + StringOfChar('x', 30) +
    ''', ''ABCDEFGHIJ'')');
  FFireDAC.ExecSQL('INSERT INTO Customer (Name, City) VALUES (N'''', ''x?'')');
  TSqlMetadataCache.Clear;
end;

procedure TMssqlLargeListTests.TearDown;
begin
  if FLevel <> 0 then
    FFireDAC.ExecSQL('ALTER DATABASE CURRENT SET COMPATIBILITY_LEVEL = ' + IntToStr(FLevel));
  TSqlMetadataCache.Clear;
  FAdo.Free;
  FFireDAC.Free;
end;

function TMssqlLargeListTests.Padded(const AWanted: array of Variant; const APadding: TPadding): TArray<Variant>;
begin
  SetLength(Result, Length(AWanted) + 501);
  for var I := 0 to High(AWanted) do
    Result[I] := AWanted[I];
  for var I := 0 to 500 do
    Result[Length(AWanted) + I] := APadding(I);
end;

function TMssqlLargeListTests.Read(AData: TDataSet): string;
begin
  Result := '';
  while not AData.Eof do
  begin
    Result := Result + AData.Fields[0].AsString + ';';
    AData.Next;
  end;
end;

function TMssqlLargeListTests.FireIds(const AQuery: ISqlStatement): string;
begin
  var Query := TSqlFireDAC.Open(FFireDAC, AQuery);
  try
    Result := Read(Query);
  finally
    Query.Free;
  end;
end;

function TMssqlLargeListTests.AdoIds(const AQuery: ISqlStatement): string;
begin
  var Query := TSqlADO.Open(FAdo, AQuery);
  try
    Result := Read(Query);
  finally
    Query.Free;
  end;
end;

function TMssqlLargeListTests.ParamCount(const AQuery: ISqlStatement): Integer;
begin
  Result := Length(AQuery.Build(SqlServerDialect, TSqlFireDAC.Metadata(FFireDAC)).Params);
end;

procedure TMssqlLargeListTests.SameRows(const AField, AId: TSqlField; const ATable: TSqlTable;
  const AWanted: array of Variant; const APadding: TPadding; const AExpected: string; AAsJson: Boolean);
begin
  var Each: TSqlCondition;
  for var Value in AWanted do
    Each := Each or (AField = Value);
  var List := Padded(AWanted, APadding);
  var One := TSql.Select([AId]).From(ATable).Where(Each).OrderBy(AId);
  var Long := TSql.Select([AId]).From(ATable).Where(AField.IsIn(List)).OrderBy(AId);
  var Wanted := AExpected;
  if Wanted = '*' then
    Wanted := FireIds(One);
  Assert.AreEqual(Wanted, FireIds(One), 'FireDAC, one parameter per value');
  Assert.AreEqual(Wanted, FireIds(Long), 'FireDAC, long list');
  Assert.AreEqual(Wanted, AdoIds(One), 'ADO, one parameter per value');
  Assert.AreEqual(Wanted, AdoIds(Long), 'ADO, long list');
  if AAsJson then
    Assert.AreEqual(1, ParamCount(Long), 'sent as JSON')
  else
    Assert.AreEqual(Integer(Length(List)), ParamCount(Long), 'sent as parameters');
end;

procedure TMssqlLargeListTests.Customers(const AField: TSqlField; const AWanted: array of Variant;
  const APadding: TPadding; const AExpected: string; AAsJson: Boolean);
begin
  SameRows(AField, C.Id.Field, C.Table, AWanted, APadding, AExpected, AAsJson);
end;

procedure TMssqlLargeListTests.Measures(const AField: TSqlField; const AWanted: array of Variant;
  const APadding: TPadding; const AExpected: string; AAsJson: Boolean);
begin
  SameRows(AField, M.Id.Field, M.Table, AWanted, APadding, AExpected, AAsJson);
end;

procedure TMssqlLargeListTests.Integers;
begin
  Customers(C.Id.Field, [1, 3], Whole, '1;3;');
  Customers(C.Twice.Field, [4], Whole, '2;');
  Customers(C.Big.Field, [High(Int64), Low(Int64)], Whole, '1;2;');
end;

procedure TMssqlLargeListTests.UnicodeText;
begin
  Customers(C.Name.Field, ['Æbler' + Smile, 'a"b\c'], Word_, '2;3;');
  Customers(C.Name.Field, [''], Word_, '4;');
  // SQL Server ignores trailing blanks, either way
  Customers(C.Name.Field, ['Anne '], Word_, '1;');
  Customers(C.Notes.Field, [StringOfChar('n', 5000)], Word_, '1;');
end;

procedure TMssqlLargeListTests.AnsiText;
begin
  Customers(C.City.Field, ['æøå', 'Århus'], Word_, '1;2;');
  Customers(C.Code.Field, ['AB', 'æ'], Word_, '1;2;');
  Customers(C.Plain.Field, [StringOfChar('p', 9000)], Word_, '1;');
  // a letter the column cannot hold is treated the same way, whatever that is
  Customers(C.City.Field, ['x' + #$03A9], Word_, '*');
end;

procedure TMssqlLargeListTests.LongerTextNeverMatches;
begin
  Customers(C.City.Field, [StringOfChar('x', 30) + 'y'], Word_, '');
  Customers(C.Code.Field, ['ABCDEFGHIJK'], Word_, '');
  Customers(C.Name.Field, ['Anne' + StringOfChar(' ', 60) + 'x'], Word_, '');
end;

procedure TMssqlLargeListTests.ColumnWithItsOwnCollation;
begin
  Measures(M.Mark.Field, ['abc'], Word_, '1;');
end;

procedure TMssqlLargeListTests.DatesAndTimes;
begin
  var Stamp: TDateTime := EncodeDate(2026, 1, 10) + EncodeTime(8, 30, 15, 127);
  var Minute: TDateTime := EncodeDate(2026, 1, 10) + EncodeTime(8, 30, 0, 0);
  Customers(C.Created.Field, [VarFromDateTime(Stamp)], Past, '1;');
  Customers(C.Stamp3.Field, [VarFromDateTime(Stamp)], Past, '1;');
  Customers(C.Stamp7.Field, [VarFromDateTime(Stamp)], Past, '1;');
  Customers(C.Minute.Field, [VarFromDateTime(Minute)], Past, '1;');
  // a value between two minutes must not be rounded into a match
  Customers(C.Minute.Field, [VarFromDateTime(Minute + EncodeTime(0, 0, 10, 0))], Past, '');
  Customers(C.Born.Field, [VarFromDateTime(EncodeDate(1980, 5, 17))], Past, '1;');
  Customers(C.Alarm.Field, [VarFromDateTime(EncodeTime(8, 30, 15, 0))], Early, '1;');
end;

procedure TMssqlLargeListTests.BooleansAndGuids;
begin
  Customers(C.Active.Field, [True],
    function(AIndex: Integer): Variant
    begin
      Result := True;
    end, '1;');
  Customers(C.Uid.Field, [AGuid],
    function(AIndex: Integer): Variant
    begin
      Result := TGUID.NewGuid.ToString;
    end, '1;');
end;

procedure TMssqlLargeListTests.DecimalsAndMoney;
begin
  Customers(C.Total.Field, [Number('1.234567'), 100], Whole, '1;2;');
  var Rounded: Double := 1.2345671;
  Customers(C.Total.Field, [Rounded], Fraction, '1;');
  Customers(C.Wide.Field, [Number(Wide)], Whole, '1;');
  Customers(C.Wide.Field, [Number('1234567890123456789012345678.1234567892')], Whole, '');
  var Money: Currency := 922337203685477.5807;
  Customers(C.Price.Field, [Money], Whole, '1;');
end;

procedure TMssqlLargeListTests.DoublesInAMoneyColumn;
begin
  // ids 5 to 8, the neighbours of two doubles that sit between four-decimal values
  for var Price in ['0.0312', '0.0313', '0.0001', '0.0002'] do
    FFireDAC.ExecSQL('INSERT INTO Customer (Name, Price) VALUES (N''p'', ' + Price + ')');
  var Half: Double := 0.03125;
  var Below: Double := 0.00015;
  Customers(C.Price.Field, [Half], Fraction, '*');
  Customers(C.Price.Field, [Below], Fraction, '*');
end;

procedure TMssqlLargeListTests.FloatingPoint;
begin
  Measures(M.Weight.Field, [5], Whole, '1;');
  Measures(M.Ratio.Field, [5, 3], Whole, '1;4;');
  var Tenth: Double := 0.1;
  var Third: Double := 1;
  Third := Third / 3;
  var Huge: Double := 1E300;
  Measures(M.Weight.Field, [Tenth, Third, Huge], Fraction, '*', False);
end;

procedure TMssqlLargeListTests.ExpressionsWithoutAColumn;
begin
  Customers(TSql.Raw('len(c.Name)', []), [4, 5], Whole, '1;3;');
end;

function TMssqlLargeListTests.Range(AFirst, ACount: Integer): TArray<Integer>;
begin
  SetLength(Result, ACount);
  for var I := 0 to ACount - 1 do
    Result[I] := AFirst + I;
end;

procedure TMssqlLargeListTests.ManyRows;
begin
  FFireDAC.ExecSQL('INSERT INTO Measure (Id) SELECT TOP (25000) 100 + ROW_NUMBER() OVER (ORDER BY (SELECT 1)) ' +
    'FROM sys.all_columns a CROSS JOIN sys.all_columns b');
end;

procedure TMssqlLargeListTests.TwentyThousandValues;
begin
  ManyRows;
  var Query := TSql.Select([TSql.CountAll.Named('Total')]).From(M.Table).Where(M.Id.IsIn(Range(101, 20000)));
  Assert.AreEqual('20000;', FireIds(Query));
  Assert.AreEqual('20000;', AdoIds(Query));
end;

procedure TMssqlLargeListTests.UpdateAndDeleteReportRows;
begin
  ManyRows;
  var Update := TSql.Update(M.Table).SetValue(M.Weight, 1).Where(M.Id.IsIn(Range(101, 600)));
  var Delete := TSql.DeleteFrom(M.Table).Where(M.Id.NotIn(Range(101, 600)));
  FFireDAC.StartTransaction;
  try
    Assert.AreEqual(600, TSqlFireDAC.Execute(FFireDAC, Update));
    Assert.AreEqual(24404, TSqlFireDAC.Execute(FFireDAC, Delete));
  finally
    FFireDAC.Rollback;
  end;
  FAdo.BeginTrans;
  try
    Assert.AreEqual(600, TSqlADO.Execute(FAdo, Update));
    Assert.AreEqual(24404, TSqlADO.Execute(FAdo, Delete));
  finally
    FAdo.RollbackTrans;
  end;
end;

procedure TMssqlLargeListTests.ReusedQuery;
begin
  var Lists: TArray<TArray<Variant>> := [Padded([1, 3], Whole), Padded([2, 4], Whole), [1],
    Padded([1, 3], Whole)];
  var Expected: TArray<string> := ['1;3;', '2;4;', '1;', '1;3;'];
  var Fire := TFDQuery.Create(nil);
  var Ado := TADOQuery.Create(nil);
  try
    Fire.Connection := FFireDAC;
    Ado.Connection := FAdo;
    for var I := 0 to High(Lists) do
    begin
      var Query := TSql.Select([C.Id]).From(C.Table).Where(C.Id.Field.IsIn(Lists[I])).OrderBy(C.Id);
      TSqlFireDAC.Apply(Fire, Query);
      Fire.Open;
      Assert.AreEqual(Expected[I], Read(Fire), Format('FireDAC step %d', [I]));
      TSqlADO.Apply(Ado, Query);
      Ado.Open;
      Assert.AreEqual(Expected[I], Read(Ado), Format('ADO step %d', [I]));
    end;
  finally
    Ado.Free;
    Fire.Free;
  end;
end;

procedure TMssqlLargeListTests.LevelQueryAnswers;
begin
  Assert.IsTrue((TSqlFireDAC.Metadata(FFireDAC) as ISqlListSupport).SupportsJsonLists, 'FireDAC');
  TSqlMetadataCache.Clear;
  Assert.IsTrue((TSqlADO.Metadata(FAdo) as ISqlListSupport).SupportsJsonLists, 'ADO');
end;

procedure TMssqlLargeListTests.OldLevelUsesParameters;
begin
  FLevel := FFireDAC.ExecSQLScalar('SELECT compatibility_level FROM sys.databases WHERE name = DB_NAME()');
  FFireDAC.ExecSQL('ALTER DATABASE CURRENT SET COMPATIBILITY_LEVEL = 120');
  TSqlMetadataCache.Clear;
  Customers(C.Id.Field, [1, 3], Whole, '1;3;', False);
end;

end.
