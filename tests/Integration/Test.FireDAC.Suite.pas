{*
 * Test.FireDAC.Suite
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TSuiteTests — every basic construct accepted by SQLite, and its results.
 *}

unit Test.FireDAC.Suite;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql, Test.FireDAC.Support;

type
  [TestFixture]
  TSuiteTests = class
  private
    FConnection: TFDConnection;
    C: TCustomer;
    O: TOrders;
    function Rows(const ABuilder: ISqlStatement): string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure EveryStatementPrepares;
    [Test] procedure JoinAndFilter;
    [Test] procedure Paging;
    [Test] procedure Grouping;
    [Test] procedure DatesAndDateTimes;
    [Test] procedure BooleansGuidsAndDecimals;
    [Test] procedure ListsAndNulls;
    [Test] procedure UpdatesFromTheCurrentValue;
  end;

implementation

uses
  System.Variants, Data.DB, TypedSql.FireDAC;

const
  AnneGuid = '{11111111-2222-3333-4444-555555555555}';

function Day(AYear, AMonth, ADay: Word): TDateTime;
begin
  Result := EncodeDate(AYear, AMonth, ADay);
end;

procedure TSuiteTests.Setup;
begin
  TSqlMetadataCache.Clear;
  FConnection := MemoryDatabase;
  C := TSqlTables.Get<TCustomer>('c');
  O := TSqlTables.Get<TOrders>('o');
  var Customers := TSqlTables.Get<TCustomer>;
  var Orders := TSqlTables.Get<TOrders>;
  var Born: TDate := Day(1980, 5, 17);
  var Morning: TDateTime := Day(2026, 1, 10) + EncodeTime(8, 30, 0, 0);
  var Midnight: TDateTime := Day(2026, 2, 1);
  var Precise: Double := 1.234567;
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(Customers.Table)
    .Value(Customers.Name, 'Anne').Value(Customers.City, 'Aarhus').Value(Customers.Born, Born)
    .Value(Customers.Created, Morning).Value(Customers.Active, True)
    .Value(Customers.Uid, TGUID.Create(AnneGuid)).Value(Customers.Total, Precise));
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(Customers.Table)
    .Value(Customers.Name, 'Bo').Value(Customers.City, 'Odense').Value(Customers.Created, Midnight)
    .Value(Customers.Active, False));
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(Customers.Table)
    .Value(Customers.Name, 'Carl').ValueNull(Customers.City));

  var Order: TArray<TArray<Variant>> := [[1, 100.5, Day(2026, 1, 10)], [1, 200, Day(2026, 2, 10)],
    [2, 50, Day(2026, 3, 1)]];
  for var Item in Order do
    TSqlFireDAC.Execute(FConnection, TSql.InsertInto(Orders.Table)
      .Value(Orders.CustomerId, Item[0]).Value(Orders.Total, Item[1]).Value(Orders.OrderDate, Item[2]));
end;

procedure TSuiteTests.TearDown;
begin
  FConnection.Free;
end;

/// Rows as value,value; with culture-independent numbers.
function TSuiteTests.Rows(const ABuilder: ISqlStatement): string;
begin
  var Query := TSqlFireDAC.Open(FConnection, ABuilder);
  try
    Result := '';
    while not Query.Eof do
    begin
      for var I := 0 to Query.FieldCount - 1 do
      begin
        if I > 0 then
          Result := Result + ',';
        var Field := Query.Fields[I];
        if Field.IsNull then
          Result := Result + 'null'
        else if Field.DataType in [ftFloat, ftBCD, ftFMTBcd, ftCurrency] then
          Result := Result + FloatToStr(Field.AsFloat, TFormatSettings.Invariant)
        else
          Result := Result + Field.AsString;
      end;
      Result := Result + ';';
      Query.Next;
    end;
  finally
    Query.Free;
  end;
end;

procedure TSuiteTests.EveryStatementPrepares;
begin
  var Join := O.CustomerId = C.Id;
  var Today: TDateTime := Day(2026, 12, 3);
  var G := TGUID.Create(AnneGuid);
  var Empty: TSqlCondition;
  var Customers := TSqlTables.Get<TCustomer>;
  var Orders := TSqlTables.Get<TOrders>;
  var Statements: TArray<ISqlStatement> := [
    TSql.SelectFrom(C.Table),
    TSql.SelectFrom(C.Table).Join(O.Table).On(Join).LeftJoin(TSqlTables.Get<TOrders>('p').Table).On(C.Id = 1),
    TSql.SelectFrom(C.Table).Where((C.Id <> 1) and (C.Id < 2) and (C.Id <= 3) and (C.Id > 4) and (C.Id >= 5)),
    TSql.SelectFrom(C.Table).Where(not ((C.City.Field = Null) or (C.City.Field <> Null) or C.City.IsNull or C.City.IsNotNull)),
    TSql.SelectFrom(C.Table).Where(C.Id.IsIn([1, 2]) and C.Id.NotIn([3]) and C.Id.IsIn([]) and C.Id.NotIn([])),
    TSql.SelectFrom(C.Table).Where(C.Uid.IsIn([G]) or C.Uid.NotIn([G]) or (C.Uid = G)),
    TSql.SelectFrom(C.Table).Where(C.Created.Between(Today, Today) and C.Name.Like('a%')),
    TSql.SelectFrom(C.Table).Where(C.Name.StartsWith('a') and C.Name.EndsWith('b') and C.Name.Contains('c')),
    TSql.SelectFrom(C.Table).Join(O.Table).On(Join).Where(Empty).WhereIf(True, C.Id = O.CustomerId),
    TSql.SelectDistinct([C.City]).From(C.Table).OrderBy(C.City).Take(2),
    TSql.SelectFrom(C.Table).OrderBy(C.Name).OrderByDesc(C.Id).Skip(1).Take(2),
    TSql.SelectFrom(C.Table).OrderBy(C.Name).Skip(1),
    TSql.Select([O.CustomerId, TSql.CountAll.Named('N'), O.Id.Count.Named('K'), O.Total.Sum.Named('S'),
        O.OrderDate.Min.Named('A'), O.OrderDate.Max.Named('B'), O.Total.Avg.Named('M')])
      .From(O.Table).GroupBy([O.CustomerId]).Having(TSql.CountAll > 0)
      .OrderByDesc(TSql.CountAll.Named('N')),
    TSql.Select([C.Name, TSql.Raw('LENGTH(c.Name) + ?', [1]).Named('L')]).From(C.Table).Where(TSql.Raw('1 = ?', [1])),
    TSql.InsertInto(Customers.Table).Value(Customers.Name, 'x'),
    TSql.Update(Orders.Table).SetValue(Orders.Total, Orders.Total + 1)
      .SetValue(Orders.CustomerId, Orders.Id - Orders.CustomerId).Where(Orders.Id = 1),
    TSql.Update(Customers.Table).SetValue(Customers.City, Customers.Name).AllRows,
    TSql.DeleteFrom(Customers.Table).Where(Customers.Id = 1),
    TSql.DeleteFrom(Customers.Table).AllRows];

  var Query := TFDQuery.Create(nil);
  try
    Query.Connection := FConnection;
    for var Statement in Statements do
    begin
      TSqlFireDAC.Apply(Query, Statement);
      try
        Query.Prepare;
      except
        on E: Exception do
          Assert.Fail(E.Message + ' in ' + Query.SQL.Text);
      end;
    end;
  finally
    Query.Free;
  end;
  // preparing changed nothing
  Assert.AreEqual('3;', Rows(TSql.Select([TSql.CountAll.Named('N')]).From(C.Table)));
end;

procedure TSuiteTests.JoinAndFilter;
begin
  Assert.AreEqual('Anne,200;', Rows(TSql.Select([C.Name, O.Total]).From(C.Table)
    .Join(O.Table).On(O.CustomerId = C.Id).Where((C.City = 'Aarhus') and (O.Total > 150))));
  Assert.AreEqual('Anne,100.5;Anne,200;Bo,50;Carl,null;', Rows(TSql.Select([C.Name, O.Total])
    .From(C.Table).LeftJoin(O.Table).On(O.CustomerId = C.Id).OrderBy(C.Name).OrderBy(O.Total)));
end;

procedure TSuiteTests.Paging;
begin
  Assert.AreEqual('Bo;Carl;', Rows(TSql.Select([C.Name]).From(C.Table).OrderBy(C.Name).Skip(1).Take(5)));
  Assert.AreEqual('Carl;', Rows(TSql.Select([C.Name]).From(C.Table).OrderBy(C.Name).Skip(2)));
  Assert.AreEqual('Anne;', Rows(TSql.Select([C.Name]).From(C.Table).OrderBy(C.Name).Take(1)));
end;

procedure TSuiteTests.Grouping;
begin
  Assert.AreEqual('1,2,300.5;', Rows(TSql.Select([O.CustomerId, TSql.CountAll.Named('N'), O.Total.Sum.Named('S')])
    .From(O.Table).GroupBy([O.CustomerId]).Having(O.Total.Sum > 60)));
end;

procedure TSuiteTests.DatesAndDateTimes;
begin
  var Born: TDate := Day(1980, 5, 17);
  Assert.AreEqual('Anne;', Rows(TSql.Select([C.Name]).From(C.Table).Where(C.Born = Born)));
  var From: TDate := Day(2026, 2, 1);
  var Until_: TDate := Day(2026, 2, 28);
  Assert.AreEqual('200;', Rows(TSql.Select([O.Total]).From(O.Table).Where(O.OrderDate.Between(From, Until_))));
  var Morning: TDateTime := Day(2026, 1, 10) + EncodeTime(8, 30, 0, 0);
  Assert.AreEqual('Anne;', Rows(TSql.Select([C.Name]).From(C.Table).Where(C.Created = Morning)));
  var Midnight: TDateTime := Day(2026, 2, 1);
  Assert.AreEqual('Bo;', Rows(TSql.Select([C.Name]).From(C.Table).Where(C.Created = Midnight)));
  Assert.AreEqual('Bo;', Rows(TSql.Select([C.Name]).From(C.Table).Where(C.Created >= Midnight)));
  Assert.AreEqual('Anne;', Rows(TSql.Select([C.Name]).From(C.Table).Where(C.Created < Midnight)));
end;

procedure TSuiteTests.BooleansGuidsAndDecimals;
begin
  Assert.AreEqual('Anne;', Rows(TSql.Select([C.Name]).From(C.Table).Where(C.Active = True)));
  Assert.AreEqual('Bo;', Rows(TSql.Select([C.Name]).From(C.Table).Where(C.Active = False)));
  Assert.AreEqual('Anne;', Rows(TSql.Select([C.Name]).From(C.Table).Where(C.Uid = TGUID.Create(AnneGuid))));
  var Precise: Double := 1.234567;
  Assert.AreEqual('1.234567;', Rows(TSql.Select([C.Total]).From(C.Table).Where(C.Total = Precise)));
end;

procedure TSuiteTests.ListsAndNulls;
begin
  Assert.AreEqual('Anne;Bo;', Rows(TSql.Select([C.Name]).From(C.Table)
    .Where(C.City.IsIn(['Aarhus', 'Odense'])).OrderBy(C.Name)));
  Assert.AreEqual('Carl;', Rows(TSql.Select([C.Name]).From(C.Table).Where(C.City.Field = Null)));
  Assert.AreEqual('', Rows(TSql.SelectFrom(C.Table).Where(C.Id.IsIn([]))));
  Assert.AreEqual('3;', Rows(TSql.Select([TSql.CountAll.Named('N')]).From(C.Table).Where(C.Id.NotIn([]))));
end;

procedure TSuiteTests.UpdatesFromTheCurrentValue;
begin
  var Orders := TSqlTables.Get<TOrders>;
  Assert.AreEqual(1, TSqlFireDAC.Execute(FConnection,
    TSql.Update(Orders.Table).SetValue(Orders.Total, Orders.Total - 25).Where(Orders.Id = 3)));
  Assert.AreEqual('25;', Rows(TSql.Select([O.Total]).From(O.Table).Where(O.Id = 3)));
end;

initialization
  TDUnitX.RegisterTestFixture(TSuiteTests);

end.
