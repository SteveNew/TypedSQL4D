{*
 * Test.Mssql.Suite
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TMssqlSuiteTests — every basic construct validated by the server, and identical results through
 * ADO and FireDAC, also at compatibility level 130.
 *}

unit Test.Mssql.Suite;

interface

uses
  System.SysUtils, Data.DB, FireDAC.Comp.Client, Data.Win.ADODB, DUnitX.TestFramework, TypedSql,
  Test.Mssql.Support;

type
  [TestFixture]
  TMssqlSuiteTests = class
  private
    FFireDAC: TFDConnection;
    FAdo: TADOConnection;
    C: TCustomer;
    O: TOrders;
    FLevel: Integer;
    procedure UseLevel(ALevel: Integer);
    procedure Seed;
    function Rows(const AData: TDataSet): string;
    procedure Same(const AQuery: ISqlStatement; const AExpected: string);
    procedure Describe(const AStatement: TSqlStatement);
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] [TestCase('current', '0')] [TestCase('level 130', '130')]
    procedure ServerAcceptsEveryStatement(ALevel: Integer);
    [Test] [TestCase('current', '0')] [TestCase('level 130', '130')]
    procedure BothDriversReturnTheSameRows(ALevel: Integer);
  end;

implementation

uses
  System.Variants, TypedSql.Dialects, TypedSql.FireDAC, TypedSql.ADO;

const
  AnneGuid = '{11111111-2222-3333-4444-555555555555}';

procedure TMssqlSuiteTests.Setup;
begin
  RecreateSchema;
  FFireDAC := OpenFireDAC;
  FAdo := OpenADO;
  C := TSqlTables.Get<TCustomer>('c');
  O := TSqlTables.Get<TOrders>('o');
  FLevel := 0;
end;

procedure TMssqlSuiteTests.TearDown;
begin
  if FLevel <> 0 then
    FFireDAC.ExecSQL('ALTER DATABASE CURRENT SET COMPATIBILITY_LEVEL = ' + IntToStr(FLevel));
  FAdo.Free;
  FFireDAC.Free;
end;

/// Changes the compatibility level; TearDown puts the previous one back.
procedure TMssqlSuiteTests.UseLevel(ALevel: Integer);
begin
  if ALevel = 0 then
    Exit;
  FLevel := FFireDAC.ExecSQLScalar('SELECT compatibility_level FROM sys.databases WHERE name = DB_NAME()');
  FFireDAC.ExecSQL('ALTER DATABASE CURRENT SET COMPATIBILITY_LEVEL = ' + IntToStr(ALevel));
end;

procedure TMssqlSuiteTests.Seed;
begin
  var Customers := TSqlTables.Get<TCustomer>;
  var Orders := TSqlTables.Get<TOrders>;
  var Born: TDate := EncodeDate(1980, 5, 17);
  var Stamp: TDateTime := EncodeDate(2026, 1, 10) + EncodeTime(8, 30, 15, 127);
  var Precise: Double := 1.234567;
  var Price: Currency := 99.95;
  TSqlFireDAC.Execute(FFireDAC, TSql.InsertInto(Customers.Table)
    .Value(Customers.Name, 'Anne').Value(Customers.City, 'Odense').Value(Customers.Code, 'ab')
    .Value(Customers.Born, Born).Value(Customers.Created, Stamp).Value(Customers.Stamp7, Stamp)
    .Value(Customers.Active, True).Value(Customers.Uid, TGUID.Create(AnneGuid))
    .Value(Customers.Total, Precise).Value(Customers.Price, Price).Value(Customers.Big, 9000000000)
    .Value(Customers.Notes, StringOfChar('n', 60)));
  TSqlADO.Execute(FAdo, TSql.InsertInto(Customers.Table)
    .Value(Customers.Name, 'Bo').Value(Customers.City, 'Vejle').Value(Customers.Active, False));
  TSqlADO.Execute(FAdo, TSql.InsertInto(Customers.Table)
    .Value(Customers.Name, 'Carl').ValueNull(Customers.City));
  var Items: TArray<TArray<Variant>> := [[1, 100.5, 10], [1, 200, 40], [2, 50, 70]];
  for var Item in Items do
  begin
    var Day: TDate := EncodeDate(2026, 1, 1) + Integer(Item[2]);
    TSqlADO.Execute(FAdo, TSql.InsertInto(Orders.Table)
      .Value(Orders.CustomerId, Item[0]).Value(Orders.Total, Item[1]).Value(Orders.OrderDate, Day));
  end;
end;

function TMssqlSuiteTests.Rows(const AData: TDataSet): string;
begin
  Result := '';
  while not AData.Eof do
  begin
    for var I := 0 to AData.FieldCount - 1 do
    begin
      var Field := AData.Fields[I];
      if Field.IsNull then
        Result := Result + 'null'
      else
        case Field.DataType of
          ftFloat, ftBCD, ftFMTBcd, ftCurrency:
            Result := Result + FloatToStr(Field.AsFloat, TFormatSettings.Invariant);
          ftDate, ftDateTime, ftTimeStamp:
            Result := Result + FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Field.AsDateTime, TFormatSettings.Invariant);
          ftGuid:
            Result := Result + UpperCase(Field.AsString);
        else
          Result := Result + Field.AsString;
        end;
      Result := Result + '|';
    end;
    Result := Result + ';';
    AData.Next;
  end;
end;

procedure TMssqlSuiteTests.Same(const AQuery: ISqlStatement; const AExpected: string);
begin
  var Fire := TSqlFireDAC.Open(FFireDAC, AQuery);
  var Ado: TADOQuery := nil;
  try
    Ado := TSqlADO.Open(FAdo, AQuery);
    var FromFire := Rows(Fire);
    var FromAdo := Rows(Ado);
    Assert.AreEqual(FromFire, FromAdo, AQuery.AsSql(SqlServerDialect));
    if AExpected <> '*' then
      Assert.AreEqual(AExpected, FromFire, AQuery.AsSql(SqlServerDialect));
  finally
    Ado.Free;
    Fire.Free;
  end;
end;

/// Lets the server check names and types without running the statement.
procedure TMssqlSuiteTests.Describe(const AStatement: TSqlStatement);
const
  Types: array[0..14] of record Field: TFieldType; Sql: string end = (
    (Field: ftWideString; Sql: 'nvarchar(4000)'), (Field: ftString; Sql: 'varchar(8000)'),
    (Field: ftFixedChar; Sql: 'char(10)'), (Field: ftInteger; Sql: 'int'),
    (Field: ftLargeint; Sql: 'bigint'), (Field: ftBoolean; Sql: 'bit'),
    (Field: ftFMTBcd; Sql: 'decimal(38,10)'), (Field: ftBCD; Sql: 'money'),
    (Field: ftFloat; Sql: 'float'), (Field: ftDate; Sql: 'date'),
    (Field: ftDateTime; Sql: 'datetime2'), (Field: ftTime; Sql: 'time'),
    (Field: ftGuid; Sql: 'uniqueidentifier'), (Field: ftByte; Sql: 'tinyint'),
    (Field: ftWideMemo; Sql: 'nvarchar(max)'));
begin
  var Text := AStatement.Text;
  var Declarations := '';
  // from the highest number down, so that :p1 does not match inside :p10
  for var I := High(AStatement.Params) downto 0 do
  begin
    var Param := AStatement.Params[I];
    var TypeName := '';
    for var Known in Types do
      if Known.Field = Param.DataType then
        TypeName := Known.Sql;
    Assert.AreNotEqual('', TypeName, Param.Describe);
    if (Param.Size = 0) and (Param.DataType in [ftWideString, ftString]) then
      TypeName := Copy(TypeName, 1, Pos('(', TypeName)) + 'max)';
    Text := StringReplace(Text, ':' + Param.Name, '@' + Param.Name, [rfReplaceAll]);
    if Declarations <> '' then
      Declarations := ', ' + Declarations;
    Declarations := '@' + Param.Name + ' ' + TypeName + Declarations;
  end;
  var Query := TFDQuery.Create(nil);
  try
    Query.Connection := FFireDAC;
    Query.SQL.Text := 'EXEC sys.sp_describe_first_result_set @tsql = :t, @params = :d';
    Query.Params[0].AsWideMemo := Text;
    Query.Params[1].DataType := ftWideMemo;
    if Declarations <> '' then
      Query.Params[1].AsWideMemo := Declarations;
    try
      Query.Open;
    except
      on E: Exception do
        // a statement without a result set is still compiled; only real errors matter
        if Pos('did not return', E.Message) = 0 then
          Assert.Fail(E.Message + ' in ' + Text);
    end;
  finally
    Query.Free;
  end;
end;

procedure TMssqlSuiteTests.ServerAcceptsEveryStatement(ALevel: Integer);
begin
  UseLevel(ALevel);
  var Join := O.CustomerId = C.Id;
  var Today: TDateTime := Date;
  var G := TGUID.Create(AnneGuid);
  var Empty: TSqlCondition;
  var Customers := TSqlTables.Get<TCustomer>;
  var Orders := TSqlTables.Get<TOrders>;
  var Long: TArray<Integer>;
  SetLength(Long, 501);
  var Statements: TArray<ISqlStatement> := [
    TSql.SelectFrom(C.Table),
    TSql.SelectFrom(C.Table).Where(C.Id.IsIn(Long) and C.Id.NotIn(Long)),
    TSql.SelectFrom(C.Table).Join(O.Table).On(Join).LeftJoin(TSqlTables.Get<TOrders>('p').Table).On(C.Id = 1),
    TSql.SelectFrom(C.Table).Where((C.Id <> 1) and (C.Id < 2) and (C.Id <= 3) and (C.Id > 4) and (C.Id >= 5)),
    TSql.SelectFrom(C.Table).Where(not ((C.City.Field = Null) or (C.City.Field <> Null))),
    TSql.SelectFrom(C.Table).Where(C.Id.IsIn([1, 2]) and C.Id.NotIn([3]) and C.Id.IsIn([]) and C.Id.NotIn([])),
    TSql.SelectFrom(C.Table).Where(C.Uid.IsIn([G]) or C.Uid.NotIn([G]) or (C.Uid = G)),
    TSql.SelectFrom(C.Table).Where(C.Created.Between(Today, Today) and C.Name.Like('a%')),
    TSql.SelectFrom(C.Table).Where(C.Name.StartsWith('a') and C.Notes.EndsWith('b') and C.Plain.Contains('c')),
    TSql.SelectFrom(C.Table).Join(O.Table).On(Join).Where(Empty).WhereIf(True, C.Id = O.CustomerId),
    TSql.SelectDistinct([C.City]).From(C.Table).OrderBy(C.City).Take(2),
    TSql.SelectFrom(C.Table).OrderBy(C.Name).OrderByDesc(C.Id).Skip(1).Take(2),
    TSql.SelectFrom(C.Table).OrderBy(C.Name).Skip(1),
    TSql.Select([O.CustomerId, TSql.CountAll.Named('N'), O.Id.Count.Named('K'), O.Total.Sum.Named('S'),
        O.OrderDate.Min.Named('A'), O.OrderDate.Max.Named('B'), O.Total.Avg.Named('M')])
      .From(O.Table).GroupBy([O.CustomerId]).Having(TSql.CountAll > 0)
      .OrderByDesc(TSql.CountAll.Named('N')),
    TSql.Select([C.Name, TSql.Raw('LEN(c.Name) + ?', [1]).Named('L')]).From(C.Table).Where(TSql.Raw('1 = ?', [1])),
    TSql.InsertInto(Customers.Table).Value(Customers.Name, 'x').Value(Customers.Created, Today),
    TSql.Update(Orders.Table).SetValue(Orders.Total, Orders.Total + 1)
      .SetValue(Orders.CustomerId, Orders.Id - Orders.CustomerId).Where(Orders.Id = 1),
    TSql.Update(Customers.Table).SetValue(Customers.City, Customers.Name).AllRows,
    TSql.DeleteFrom(Customers.Table).Where(Customers.Id = 1),
    TSql.DeleteFrom(Customers.Table).AllRows,
    TSql.InsertInto(Customers.Table).Value(Customers.Name, 'u').Value(Customers.Created, TSql.UtcNow),
    TSql.Update(Customers.Table).SetValue(Customers.Stamp7, TSql.UtcNow).AllRows,
    TSql.SelectFrom(C.Table).Where(C.Created <= TSql.UtcNow),
    TSql.Select([TSql.UtcNow.Named('ServerTime')]).From(C.Table)];
  var Metadata := TSqlFireDAC.Metadata(FFireDAC);
  for var Statement in Statements do
    Describe(Statement.Build(SqlServerDialect, Metadata));
  Describe(TSql.InsertInto(Customers.Table).Value(Customers.Name, 'k')
    .BuildReturningKey(SqlServerDialect, Metadata));
  Assert.AreEqual(0, Integer(FFireDAC.ExecSQLScalar('SELECT COUNT(*) FROM Customer')));
end;

procedure TMssqlSuiteTests.BothDriversReturnTheSameRows(ALevel: Integer);
begin
  UseLevel(ALevel);
  Seed;
  var Born: TDate := EncodeDate(1980, 5, 17);
  var Stamp: TDateTime := EncodeDate(2026, 1, 10) + EncodeTime(8, 30, 15, 127);
  var Precise: Double := 1.234567;
  Same(TSql.Select([C.Id, C.Name, C.City, C.Code, C.Born, C.Created, C.Stamp7,
      C.Active, C.Uid, C.Total, C.Price, C.Big, C.Twice, C.Notes])
    .From(C.Table).OrderBy(C.Id), '*');
  Same(TSql.Select([C.Name]).From(C.Table)
    .Where((C.Born = Born) and (C.Created = Stamp) and (C.Total = Precise) and (C.Active = True)
      and (C.Uid = TGUID.Create(AnneGuid))), 'Anne|;');
  Same(TSql.Select([C.Name, O.Total]).From(C.Table).Join(O.Table).On(O.CustomerId = C.Id)
    .Where(O.Total > 60).OrderBy(O.Total), 'Anne|100.5|;Anne|200|;');
  Same(TSql.Select([C.Name, O.OrderDate]).From(C.Table).LeftJoin(O.Table).On(O.CustomerId = C.Id)
    .OrderBy(C.Name).OrderBy(O.OrderDate), '*');
  Same(TSql.Select([C.Name]).From(C.Table).OrderBy(C.Name).Skip(1).Take(1), 'Bo|;');
  Same(TSql.Select([C.Name]).From(C.Table).OrderBy(C.Name).Take(2), 'Anne|;Bo|;');
  Same(TSql.Select([O.CustomerId, TSql.CountAll.Named('N'), O.Total.Sum.Named('S')]).From(O.Table)
    .GroupBy([O.CustomerId]).Having(O.Total.Sum > 60), '1|2|300.5|;');
  Same(TSql.Select([C.Name]).From(C.Table).Where(C.City.IsIn(['Odense', 'Vejle'])).OrderBy(C.Name),
    'Anne|;Bo|;');
  Same(TSql.Select([C.Name]).From(C.Table).Where(C.City.Field = Null), 'Carl|;');
  var From: TDate := EncodeDate(2026, 2, 1);
  var Until_: TDate := EncodeDate(2026, 2, 28);
  Same(TSql.Select([O.Total]).From(O.Table).Where(O.OrderDate.Between(From, Until_)), '200|;');
  Same(TSql.Select([C.Name]).From(C.Table).Where(C.Notes.Contains('nnn')), 'Anne|;');
end;

initialization
  TDUnitX.RegisterTestFixture(TMssqlSuiteTests);

end.
