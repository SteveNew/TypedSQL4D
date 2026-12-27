{*
 * Test.Pg.Suite
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TPgSuiteTests — every kind of statement is accepted by PostgreSQL (prepare-only) and returns the expected rows.
 *}

unit Test.Pg.Suite;

interface

uses
  System.SysUtils, Data.DB, FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql, Test.Pg.Statements;

type
  [TestFixture]
  TPgSuiteTests = class
  private
    FConnection: TFDConnection;
    C: TPgCustomer;
    O: TPgOrder;
    procedure Seed;
    function Rows(const AData: TDataSet): string;
    procedure Expect(const AQuery: ISqlStatement; const AExpected: string);
    procedure Describe(const AStatement: TSqlStatement);
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure ServerAcceptsEveryStatement;
    [Test] procedure ReturnsTheExpectedRows;
  end;

implementation

uses
  System.Variants, TypedSql.Expressions, TypedSql.Dialects, TypedSql.FireDAC, Test.Pg.Support;

const
  AnneGuid = '{11111111-2222-3333-4444-555555555555}';

procedure TPgSuiteTests.Setup;
begin
  RecreateSchema;
  FConnection := OpenFireDAC;
  C := TSqlTables.Get<TPgCustomer>('c');
  O := TSqlTables.Get<TPgOrder>('o');
end;

procedure TPgSuiteTests.TearDown;
begin
  FConnection.Free;
end;

procedure TPgSuiteTests.Seed;
begin
  var Customers := TSqlTables.Get<TPgCustomer>;
  var Orders := TSqlTables.Get<TPgOrder>;
  var Born: TDate := EncodeDate(1980, 5, 17);
  var Stamp: TDateTime := EncodeDate(2026, 1, 10) + EncodeTime(8, 30, 15, 127);
  var Precise: Double := 1.2345;
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(Customers.Table)
    .Value(Customers.CompanyName, 'Anne').Value(Customers.City, 'Odense').Value(Customers.Code, 'ab')
    .Value(Customers.Born, Born).Value(Customers.Created, Stamp).Value(Customers.Stamp, Stamp)
    .Value(Customers.Active, True).Value(Customers.Uid, TGUID.Create(AnneGuid))
    .Value(Customers.Balance, Precise).Value(Customers.Big, 9000000000)
    .Value(Customers.Notes, StringOfChar('n', 60)));
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(Customers.Table)
    .Value(Customers.CompanyName, 'Bo').Value(Customers.City, 'Vejle').Value(Customers.Active, False));
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(Customers.Table)
    .Value(Customers.CompanyName, 'Carl').ValueNull(Customers.City));
  var Items: TArray<TArray<Variant>> := [[1, 100.5, 10], [1, 200, 40], [2, 50, 70]];
  for var Item in Items do
  begin
    var Day: TDate := EncodeDate(2026, 1, 1) + Integer(Item[2]);
    var Total: Currency := Item[1];
    TSqlFireDAC.Execute(FConnection, TSql.InsertInto(Orders.Table)
      .Value(Orders.CustomerID, Integer(Item[0])).Value(Orders.Total, Total).Value(Orders.OrderDate, Day));
  end;
end;

function TPgSuiteTests.Rows(const AData: TDataSet): string;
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

procedure TPgSuiteTests.Expect(const AQuery: ISqlStatement; const AExpected: string);
begin
  var Query := TSqlFireDAC.Open(FConnection, AQuery);
  try
    Assert.AreEqual(AExpected, Rows(Query), AQuery.AsSql(PostgreSQLDialect));
  finally
    Query.Free;
  end;
end;

/// Lets the server check names and types without running the statement.
procedure TPgSuiteTests.Describe(const AStatement: TSqlStatement);
const
  Types: array[0..13] of record Field: TFieldType; Sql: string end = (
    (Field: ftWideString; Sql: 'text'), (Field: ftString; Sql: 'text'), (Field: ftFixedChar; Sql: 'text'),
    (Field: ftWideMemo; Sql: 'text'), (Field: ftInteger; Sql: 'integer'), (Field: ftLargeint; Sql: 'bigint'),
    (Field: ftBoolean; Sql: 'boolean'), (Field: ftFMTBcd; Sql: 'numeric'), (Field: ftBCD; Sql: 'numeric'),
    (Field: ftFloat; Sql: 'double precision'), (Field: ftDate; Sql: 'date'), (Field: ftDateTime; Sql: 'timestamp'),
    (Field: ftTime; Sql: 'time'), (Field: ftGuid; Sql: 'uuid'));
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
    Text := StringReplace(Text, ':' + Param.Name, '$' + IntToStr(I + 1), [rfReplaceAll]);
    if Declarations <> '' then
      Declarations := ', ' + Declarations;
    Declarations := TypeName + Declarations;
  end;
  var Prepare := 'PREPARE typedsql_check';
  if Declarations <> '' then
    Prepare := Prepare + ' (' + Declarations + ')';
  var Query := TFDQuery.Create(nil);
  try
    Query.Connection := FConnection;
    // the text goes to the server as it is
    Query.ResourceOptions.ParamCreate := False;
    Query.ResourceOptions.MacroCreate := False;
    Query.ResourceOptions.MacroExpand := False;
    Query.ResourceOptions.EscapeExpand := False;
    Query.SQL.Text := Prepare + ' AS ' + Text;
    try
      Query.ExecSQL;
    except
      on E: Exception do
        Assert.Fail(E.Message + ' in ' + Query.SQL.Text);
    end;
    FConnection.ExecSQL('DEALLOCATE typedsql_check');
  finally
    Query.Free;
  end;
end;

procedure TPgSuiteTests.ServerAcceptsEveryStatement;
begin
  var Join := O.CustomerID = C.CustomerID;
  var Today: TDateTime := Date;
  var G := TGUID.Create(AnneGuid);
  var Empty: TSqlCondition;
  var Customers := TSqlTables.Get<TPgCustomer>;
  var Orders := TSqlTables.Get<TPgOrder>;
  var Long: TArray<Integer>;
  SetLength(Long, 501);
  var LongText: TArray<string>;
  SetLength(LongText, 501);
  var LongGuids: TArray<TGUID>;
  SetLength(LongGuids, 501);
  var LongTimes: TArray<TDateTime>;
  SetLength(LongTimes, 501);
  var LongAmounts: TArray<TSqlDecimal>;
  SetLength(LongAmounts, 501);
  for var I := 0 to 500 do
  begin
    Long[I] := I;
    LongText[I] := 'text' + IntToStr(I);
    LongGuids[I] := TGUID.NewGuid;
    LongTimes[I] := Today + I;
    LongAmounts[I] := I + 0.5;
  end;
  var Statements: TArray<ISqlStatement> := [
    TSql.SelectFrom(C.Table),
    TSql.SelectFrom(C.Table).Where(C.CustomerID.IsIn(Long) and C.CustomerID.NotIn(Long)),
    TSql.SelectFrom(C.Table).Where(C.CompanyName.IsIn(LongText) or C.Uid.IsIn(LongGuids) or C.Stamp.IsIn(LongTimes) or
      C.Balance.IsIn(LongAmounts)),
    TSql.SelectFrom(C.Table).Join(O.Table).On(Join).LeftJoin(TSqlTables.Get<TPgOrder>('p').Table).On(C.CustomerID = 1),
    TSql.SelectFrom(C.Table).Where((C.CustomerID <> 1) and (C.CustomerID < 2) and (C.CustomerID <= 3) and
      (C.CustomerID > 4) and (C.CustomerID >= 5)),
    TSql.SelectFrom(C.Table).Where(not ((C.City.Field = Null) or (C.City.Field <> Null))),
    TSql.SelectFrom(C.Table).Where(C.CustomerID.IsIn([1, 2]) and C.CustomerID.NotIn([3]) and C.CustomerID.IsIn([]) and
      C.CustomerID.NotIn([])),
    TSql.SelectFrom(C.Table).Where(C.Uid.IsIn([G]) or C.Uid.NotIn([G]) or (C.Uid = G)),
    TSql.SelectFrom(C.Table).Where(C.Created.Between(Today, Today) and C.CompanyName.Like('a%')),
    TSql.SelectFrom(C.Table).Where(C.CompanyName.StartsWith('a') and C.Notes.EndsWith('b') and C.City.Contains('c')),
    TSql.SelectFrom(C.Table).Join(O.Table).On(Join).Where(Empty).WhereIf(True, C.CustomerID = O.CustomerID),
    TSql.SelectDistinct([C.City]).From(C.Table).OrderBy(C.City).Take(2),
    TSql.SelectFrom(C.Table).OrderBy(C.CompanyName).OrderByDesc(C.CustomerID).Skip(1).Take(2),
    TSql.SelectFrom(C.Table).OrderBy(C.CompanyName).Skip(1),
    TSql.Select([O.CustomerID, TSql.CountAll.Named('N'), O.OrderID.Count.Named('K'), O.Total.Sum.Named('S'),
        O.OrderDate.Min.Named('A'), O.OrderDate.Max.Named('B'), O.Total.Avg.Named('M')])
      .From(O.Table).GroupBy([O.CustomerID]).Having(TSql.CountAll > 0)
      .OrderByDesc(TSql.CountAll.Named('N')),
    TSql.Select([C.CompanyName, TSql.Raw('length(c.companyname) + ?', [1]).Named('L')]).From(C.Table)
      .Where(TSql.Raw('1 = ?', [1])),
    TSql.InsertInto(Customers.Table).Value(Customers.CompanyName, 'x').Value(Customers.Created, Today),
    TSql.Update(Orders.Table).SetValue(Orders.Total, Orders.Total + 1)
      .SetValue(Orders.CustomerID, Orders.OrderID - Orders.CustomerID).Where(Orders.OrderID = 1),
    TSql.Update(Customers.Table).SetValue(Customers.City, Customers.CompanyName).AllRows,
    TSql.DeleteFrom(Customers.Table).Where(Customers.CustomerID = 1),
    TSql.DeleteFrom(Customers.Table).AllRows,
    TSql.InsertInto(Customers.Table).Value(Customers.CompanyName, 'u').Value(Customers.Created, TSql.UtcNow),
    TSql.Update(Customers.Table).SetValue(Customers.Stamp, TSql.UtcNow).AllRows,
    TSql.SelectFrom(C.Table).Where(C.Created <= TSql.UtcNow),
    TSql.Select([TSql.UtcNow.Named('ServerTime')]).From(C.Table)];
  var Metadata := TSqlFireDAC.Metadata(FConnection);
  for var Statement in Statements do
    Describe(Statement.Build(PostgreSQLDialect, Metadata));
  Describe(TSql.InsertInto(Customers.Table).Value(Customers.CompanyName, 'k')
    .BuildReturningKey(PostgreSQLDialect, Metadata));
  Assert.AreEqual(0, Integer(FConnection.ExecSQLScalar('SELECT COUNT(*) FROM customers')));
end;

procedure TPgSuiteTests.ReturnsTheExpectedRows;
begin
  Seed;
  var Born: TDate := EncodeDate(1980, 5, 17);
  var Stamp: TDateTime := EncodeDate(2026, 1, 10) + EncodeTime(8, 30, 15, 127);
  var Precise: Double := 1.2345;
  Expect(TSql.Select([C.CustomerID, C.CompanyName, C.City, C.Born, C.Created, C.Stamp, C.Active, C.Uid, C.Balance,
      C.Big]).From(C.Table).Where(C.CustomerID = 1),
    '1|Anne|Odense|1980-05-17 00:00:00.000|2026-01-10 08:30:15.127|2026-01-10 08:30:15.127|True|' +
    '11111111-2222-3333-4444-555555555555|1.2345|9000000000|;'.Replace('11111111', '{11111111').Replace('555555555555|', '555555555555}|'));
  Expect(TSql.Select([C.CompanyName]).From(C.Table)
    .Where((C.Born = Born) and (C.Created = Stamp) and (C.Balance = Precise) and (C.Active = True) and
      (C.Uid = TGUID.Create(AnneGuid))), 'Anne|;');
  Expect(TSql.Select([C.CompanyName, O.Total]).From(C.Table).Join(O.Table).On(O.CustomerID = C.CustomerID)
    .Where(O.Total > 60).OrderBy(O.Total), 'Anne|100.5|;Anne|200|;');
  Expect(TSql.Select([C.CompanyName, O.OrderDate]).From(C.Table).LeftJoin(O.Table).On(O.CustomerID = C.CustomerID)
    .OrderBy(C.CompanyName).OrderBy(O.OrderDate),
    'Anne|2026-01-11 00:00:00.000|;Anne|2026-02-10 00:00:00.000|;Bo|2026-03-12 00:00:00.000|;Carl|null|;');
  Expect(TSql.Select([C.CompanyName]).From(C.Table).OrderBy(C.CompanyName).Skip(1).Take(1), 'Bo|;');
  Expect(TSql.Select([C.CompanyName]).From(C.Table).OrderBy(C.CompanyName).Take(2), 'Anne|;Bo|;');
  Expect(TSql.Select([O.CustomerID, TSql.CountAll.Named('N'), O.Total.Sum.Named('S')]).From(O.Table)
    .GroupBy([O.CustomerID]).Having(O.Total.Sum > 60), '1|2|300.5|;');
  Expect(TSql.Select([C.CompanyName]).From(C.Table).Where(C.City.IsIn(['Odense', 'Vejle'])).OrderBy(C.CompanyName),
    'Anne|;Bo|;');
  Expect(TSql.Select([C.CompanyName]).From(C.Table).Where(C.City.Field = Null), 'Carl|;');
  var From: TDate := EncodeDate(2026, 2, 1);
  var Until_: TDate := EncodeDate(2026, 2, 28);
  Expect(TSql.Select([O.Total]).From(O.Table).Where(O.OrderDate.Between(From, Until_)), '200|;');
  Expect(TSql.Select([C.CompanyName]).From(C.Table).Where(C.Notes.Contains('nnn')), 'Anne|;');
  Expect(TSql.Select([C.CompanyName]).From(C.Table).Where(C.CompanyName.Like('%o')), 'Bo|;');
end;

initialization
  TDUnitX.RegisterTestFixture(TPgSuiteTests);

end.
