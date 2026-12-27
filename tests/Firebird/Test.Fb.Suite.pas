{*
 * Test.Fb.Suite
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TFbSuiteTests — every statement validated by the Firebird server without running it, and expected rows.
 *}

unit Test.Fb.Suite;

interface

uses
  System.SysUtils, Data.DB, FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql, Test.Fb.Statements;

type
  [TestFixture]
  TFbSuiteTests = class
  private
    FConnection: TFDConnection;
    C: TFbCustomer;
    O: TFbOrder;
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
  System.Variants, TypedSql.Expressions, TypedSql.Dialects, TypedSql.FireDAC, Test.Fb.Support;

procedure TFbSuiteTests.Setup;
begin
  RecreateSchema;
  FConnection := OpenFireDAC;
  C := TSqlTables.Get<TFbCustomer>('C');
  O := TSqlTables.Get<TFbOrder>('O');
end;

procedure TFbSuiteTests.TearDown;
begin
  FConnection.Free;
end;

procedure TFbSuiteTests.Seed;
begin
  var Customers := TSqlTables.Get<TFbCustomer>;
  var Orders := TSqlTables.Get<TFbOrder>;
  var Born: TDate := EncodeDate(1980, 5, 17);
  var Stamp: TDateTime := EncodeDate(2026, 1, 10) + EncodeTime(8, 30, 15, 127);
  var Precise: Double := 1.2345;
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(Customers.Table)
    .Value(Customers.CompanyName, 'Anne').Value(Customers.City, 'Odense').Value(Customers.Code, 'ab')
    .Value(Customers.Born, Born).Value(Customers.Stamp, Stamp)
    .Value(Customers.Active, True)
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

function TFbSuiteTests.Rows(const AData: TDataSet): string;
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
        else
          Result := Result + Field.AsString;
        end;
      Result := Result + '|';
    end;
    Result := Result + ';';
    AData.Next;
  end;
end;

procedure TFbSuiteTests.Expect(const AQuery: ISqlStatement; const AExpected: string);
begin
  var Query := TSqlFireDAC.Open(FConnection, AQuery);
  try
    Assert.AreEqual(AExpected, Rows(Query), AQuery.AsSql(TSqlFireDAC.Dialect(FConnection)));
  finally
    Query.Free;
  end;
end;

/// Lets the server check names and types without running the statement.
procedure TFbSuiteTests.Describe(const AStatement: TSqlStatement);
begin
  var Query := TFDQuery.Create(nil);
  try
    Query.Connection := FConnection;
    Query.SQL.Text := AStatement.Text;
    for var Param in AStatement.Params do
    begin
      var Target := Query.ParamByName(Param.Name);
      Target.DataType := Param.DataType;
      if Param.DataType = ftWideString then
        Target.Size := 255;
    end;
    try
      Query.Prepare;
    except
      on E: Exception do
        Assert.Fail(E.Message + ' in ' + Query.SQL.Text);
    end;
  finally
    Query.Free;
  end;
end;

procedure TFbSuiteTests.ServerAcceptsEveryStatement;
begin
  var Join := O.CustomerID = C.CustomerID;
  var Today: TDateTime := Date;
  var Empty: TSqlCondition;
  var Customers := TSqlTables.Get<TFbCustomer>;
  var Orders := TSqlTables.Get<TFbOrder>;
  var Long: TArray<Integer>;
  SetLength(Long, 4001);
  var LongText: TArray<string>;
  SetLength(LongText, 501);
  var LongTimes: TArray<TDateTime>;
  SetLength(LongTimes, 501);
  var LongAmounts: TArray<TSqlDecimal>;
  SetLength(LongAmounts, 501);
  for var I := 0 to High(Long) do
    Long[I] := I;
  for var I := 0 to 500 do
  begin
    LongText[I] := 'text' + IntToStr(I);
    LongTimes[I] := Today + I;
    LongAmounts[I] := I + 0.5;
  end;
  var Statements: TArray<ISqlStatement> := [
    TSql.SelectFrom(C.Table),
    TSql.SelectFrom(C.Table).Where(C.CustomerID.IsIn(Long) and C.CustomerID.NotIn(Long)),
    TSql.SelectFrom(C.Table).Where(C.CompanyName.IsIn(LongText) or C.Stamp.IsIn(LongTimes) or
      C.Balance.IsIn(LongAmounts)),
    TSql.SelectFrom(C.Table).Join(O.Table).On(Join).LeftJoin(TSqlTables.Get<TFbOrder>('P').Table).On(C.CustomerID = 1),
    TSql.SelectFrom(C.Table).Where((C.CustomerID <> 1) and (C.CustomerID < 2) and (C.CustomerID <= 3) and
      (C.CustomerID > 4) and (C.CustomerID >= 5)),
    TSql.SelectFrom(C.Table).Where(not ((C.City.Field = Null) or (C.City.Field <> Null))),
    TSql.SelectFrom(C.Table).Where(C.CustomerID.IsIn([1, 2]) and C.CustomerID.NotIn([3]) and C.CustomerID.IsIn([]) and
      C.CustomerID.NotIn([])),
    TSql.SelectFrom(C.Table).Where(C.Stamp.Between(Today, Today) and C.CompanyName.Like('a%')),
    TSql.SelectFrom(C.Table).Where(C.CompanyName.StartsWith('a') and C.Notes.EndsWith('b') and C.City.Contains('c')),
    TSql.SelectFrom(C.Table).Join(O.Table).On(Join).Where(Empty).WhereIf(True, C.CustomerID = O.CustomerID),
    TSql.SelectDistinct([C.City]).From(C.Table).OrderBy(C.City).Take(2),
    TSql.SelectFrom(C.Table).OrderBy(C.CompanyName).OrderByDesc(C.CustomerID).Skip(1).Take(2),
    TSql.SelectFrom(C.Table).OrderBy(C.CompanyName).Skip(1),
    TSql.Select([O.CustomerID, TSql.CountAll.Named('N'), O.OrderID.Count.Named('K'), O.Total.Sum.Named('S'),
        O.OrderDate.Min.Named('A'), O.OrderDate.Max.Named('B'), O.Total.Avg.Named('M')])
      .From(O.Table).GroupBy([O.CustomerID]).Having(TSql.CountAll > 0)
      .OrderByDesc(TSql.CountAll.Named('N')),
    TSql.Select([C.CompanyName, TSql.Raw('CHAR_LENGTH(C.COMPANYNAME) + CAST(? AS INTEGER)', [1]).Named('L')]).From(C.Table)
      .Where(TSql.Raw('1 = CAST(? AS INTEGER)', [1])),
    TSql.InsertInto(Customers.Table).Value(Customers.CompanyName, 'x').Value(Customers.Stamp, Today),
    TSql.Update(Orders.Table).SetValue(Orders.Total, Orders.Total + 1)
      .SetValue(Orders.CustomerID, Orders.OrderID - Orders.CustomerID).Where(Orders.OrderID = 1),
    TSql.Update(Customers.Table).SetValue(Customers.City, Customers.CompanyName).AllRows,
    TSql.DeleteFrom(Customers.Table).Where(Customers.CustomerID = 1),
    TSql.DeleteFrom(Customers.Table).AllRows];
  if ServerMajor >= 4 then
    Statements := Statements + [
      TSql.InsertInto(Customers.Table).Value(Customers.CompanyName, 'u').Value(Customers.Stamp, TSql.UtcNow),
      TSql.Update(Customers.Table).SetValue(Customers.Stamp, TSql.UtcNow).AllRows,
      TSql.SelectFrom(C.Table).Where(C.Stamp <= TSql.UtcNow),
      TSql.Select([TSql.UtcNow.Named('ServerTime')]).From(C.Table)];
  var Dialect := TSqlFireDAC.Dialect(FConnection);
  var Metadata := TSqlFireDAC.Metadata(FConnection);
  for var Statement in Statements do
    Describe(Statement.Build(Dialect, Metadata));
  Describe(TSql.InsertInto(Customers.Table).Value(Customers.CompanyName, 'k')
    .BuildReturningKey(Dialect, Metadata));
  Assert.AreEqual(0, Integer(FConnection.ExecSQLScalar('SELECT COUNT(*) FROM CUSTOMERS')));
end;

procedure TFbSuiteTests.ReturnsTheExpectedRows;
begin
  Seed;
  var Born: TDate := EncodeDate(1980, 5, 17);
  var Stamp: TDateTime := EncodeDate(2026, 1, 10) + EncodeTime(8, 30, 15, 127);
  var Precise: Double := 1.2345;
  Expect(TSql.Select([C.CustomerID, C.CompanyName, C.City, C.Born, C.Stamp, C.Active, C.Balance,
      C.Big]).From(C.Table).Where(C.CustomerID = 1),
    '1|Anne|Odense|1980-05-17 00:00:00.000|2026-01-10 08:30:15.127|True|1.2345|9000000000|;');
  Expect(TSql.Select([C.CompanyName]).From(C.Table)
    .Where((C.Born = Born) and (C.Stamp = Stamp) and (C.Balance = Precise) and (C.Active = True)), 'Anne|;');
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
  TDUnitX.RegisterTestFixture(TFbSuiteTests);

end.
