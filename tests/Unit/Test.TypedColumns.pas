{*
 * Test.TypedColumns
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TTypedColumnTests — TSqlColumn<T> in records, conditions, lists, aggregates and changes.
 *}

unit Test.TypedColumns;

interface

uses
  System.SysUtils, Data.FmtBcd, DUnitX.TestFramework, TypedSql, TypedSql.Expressions;

type
  [Table('Customer')]
  TTypedCustomer = record
    Table: TSqlTable;
    Id: TSqlColumn<Integer>;
    Name, City: TSqlColumn<string>;
    [Column('created_at')] Created: TSqlColumn<TDateTime>;
    Born: TSqlColumn<TDate>;
    Alarm: TSqlColumn<TTime>;
    Active: TSqlColumn<Boolean>;
    Uid: TSqlColumn<TGUID>;
    Big: TSqlColumn<Int64>;
    Ratio: TSqlColumn<Double>;
    Wide: TSqlColumn<TSqlDecimal>;
    Notes: TSqlField;
  end;

  [Table('Orders')]
  TTypedOrders = record
    Table: TSqlTable;
    Id, CustomerId, Stock: TSqlColumn<Integer>;
    Total: TSqlColumn<Currency>;
    OrderDate: TSqlColumn<TDate>;
  end;

  [Table('Bad')]
  TUnsupportedColumn = record
    Table: TSqlTable;
    Price: TSqlColumn<Single>;
  end;

  [TestFixture]
  TTypedColumnTests = class
  private
    C: TTypedCustomer;
    O: TTypedOrders;
    procedure Check(const AStatement: ISqlStatement; const ASql: string);
    procedure Typed(const ACondition: TSqlCondition; const ASql, AType: string);
  public
    [Setup] procedure Setup;
    [Test] procedure RecordsAreFilled;
    [Test] procedure UnsupportedColumnTypeRaises;
    [Test] procedure ValuesGetTheColumnsType;
    [Test] procedure EveryComparison;
    [Test] procedure ColumnsCompareWithColumns;
    [Test] procedure ListsAndRanges;
    [Test] procedure TextMethodsNeedAStringColumn;
    [Test] procedure ListsMixTypedUntypedAndRaw;
    [Test] procedure Aggregates;
    [Test] procedure Inserts;
    [Test] procedure Updates;
    [Test] procedure DecimalColumnsKeepEveryDigit;
  end;

implementation

uses
  TypedSql.Statement, TypedSql.Dialects, Test.Support;

const
  SampleGuid = '{11111111-2222-3333-4444-555555555555}';

procedure TTypedColumnTests.Setup;
begin
  C := TSqlTables.Get<TTypedCustomer>('c');
  O := TSqlTables.Get<TTypedOrders>('o');
end;

procedure TTypedColumnTests.Check(const AStatement: ISqlStatement; const ASql: string);
begin
  Assert.AreEqual(ASql, AStatement.Build(SqlServerDialect).Text, False);
  Assert.AreEqual(ASql, AStatement.Build(SQLiteDialect).Text, False);
end;

procedure TTypedColumnTests.Typed(const ACondition: TSqlCondition; const ASql, AType: string);
begin
  var Statement := Render(ACondition, SqlServerDialect, nil, [C.Table, O.Table]);
  Assert.AreEqual(ASql, Statement.Text, False);
  Assert.IsTrue(Pos(':p1 ' + AType + ' ', Params(Statement) + ' ') = 1, Params(Statement));
end;

procedure TTypedColumnTests.RecordsAreFilled;
begin
  Check(TSql.Select([C.Name, C.Created, C.Notes]).From(C.Table),
    'SELECT c.Name, c.created_at, c.Notes FROM Customer c');
  Assert.AreEqual('created_at', C.Created.AsName);
  Assert.AreEqual('Town', C.City.Named('Town').AsName);
  Assert.AreEqual('City', C.City.Field.AsName);
end;

procedure TTypedColumnTests.UnsupportedColumnTypeRaises;
begin
  CheckRaises(procedure begin TSqlTables.Get<TUnsupportedColumn>; end, 'Single');
end;

procedure TTypedColumnTests.ValuesGetTheColumnsType;
begin
  Typed(C.Id = 42, 'c.Id = :p1', 'ftInteger');
  Typed(C.Big = 42, 'c.Big = :p1', 'ftLargeint');
  Typed(C.Name = 'a', 'c.Name = :p1', 'ftWideString');
  Typed(C.Active = True, 'c.Active = :p1', 'ftBoolean');
  Typed(C.Ratio = 5, 'c.Ratio = :p1', 'ftFloat');
  Typed(O.Total = 5, 'o.Total = :p1', 'ftBCD');
  Typed(C.Wide = StrToBcd('1'), 'c.Wide = :p1', 'ftFMTBcd');
  var Day: TDate := EncodeDate(2026, 12, 5);
  Typed(C.Born = Day, 'c.Born = :p1', 'ftDateTime');
  Typed(C.Created = Now, 'c.created_at = :p1', 'ftDateTime');
  var Time_: TTime := EncodeTime(8, 30, 0, 0);
  Typed(C.Alarm = Time_, 'c.Alarm = :p1', 'ftDateTime');
  Typed(C.Uid = TGUID.Create(SampleGuid), 'c.Uid = :p1', 'ftGuid');
end;

procedure TTypedColumnTests.EveryComparison;
begin
  CheckCondition(TSql.AllOf([C.Id = 1, C.Id <> 2, C.Id < 3, C.Id <= 4, C.Id > 5, C.Id >= 6]), [C.Table],
    'c.Id = :p1 AND c.Id <> :p2 AND c.Id < :p3 AND c.Id <= :p4 AND c.Id > :p5 AND c.Id >= :p6',
    '1|2|3|4|5|6');
end;

procedure TTypedColumnTests.ColumnsCompareWithColumns;
begin
  var Tables: TArray<TSqlTable> := [C.Table, O.Table];
  CheckCondition(TSql.AllOf([O.CustomerId = C.Id, O.Id <> C.Id, O.Id < C.Id, O.Id <= C.Id, O.Id > C.Id,
      O.Id >= C.Id]), Tables,
    'o.CustomerId = c.Id AND o.Id <> c.Id AND o.Id < c.Id AND o.Id <= c.Id AND o.Id > c.Id AND o.Id >= c.Id', '');
  // an untyped column or expression on either side is still a column comparison
  CheckCondition(TSql.AllOf([C.Name = C.Notes, C.Notes <> C.Name, C.Id < TSql.CountAll,
      TSql.CountAll >= C.Id]), Tables,
    'c.Name = c.Notes AND c.Notes <> c.Name AND c.Id < COUNT(*) AND COUNT(*) >= c.Id', '');
end;

procedure TTypedColumnTests.ListsAndRanges;
begin
  CheckCondition(C.Id.IsIn([1, 2]), [C.Table], 'c.Id IN (:p1, :p2)', '1|2');
  CheckCondition(C.City.NotIn(['a']), [C.Table], 'c.City NOT IN (:p1)', '''a''');
  CheckCondition(C.Id.IsIn([]), [C.Table], '1 = 0', '');
  CheckCondition(C.Id.NotIn([]), [C.Table], '1 = 1', '');
  CheckCondition(C.Id.Between(1, 9), [C.Table], 'c.Id BETWEEN :p1 AND :p2', '1|9');
  CheckCondition(C.Uid.IsIn([TGUID.Create(SampleGuid)]), [C.Table], 'c.Uid IN (:p1)',
    '''' + SampleGuid + '''');
  CheckCondition(C.City.IsNull or C.City.IsNotNull, [C.Table], '(c.City IS NULL OR c.City IS NOT NULL)', '');
end;

procedure TTypedColumnTests.TextMethodsNeedAStringColumn;
begin
  CheckCondition(C.Name.StartsWith('a'), [C.Table], 'c.Name LIKE :p1 ESCAPE ''!''', '''a%''');
  CheckCondition(C.Name.Contains('a') and C.Name.EndsWith('b') and C.Name.Like('c%'), [C.Table],
    'c.Name LIKE :p1 ESCAPE ''!'' AND c.Name LIKE :p2 ESCAPE ''!'' AND c.Name LIKE :p3', '''%a%''|''%b''|''c%''');
  var Customer := C;
  CheckRaises(procedure begin Customer.Id.StartsWith('1'); end, 'text columns');
  CheckRaises(procedure begin Customer.Created.Contains('1'); end, 'text columns');
  CheckRaises(procedure begin Customer.Uid.Like('1'); end, 'text columns');
end;

procedure TTypedColumnTests.ListsMixTypedUntypedAndRaw;
begin
  Check(TSql.Select([C.Id, C.Notes, TSql.Raw('1', []).Named('One')]).From(C.Table)
      .GroupBy([C.Id, C.Notes]).OrderBy(C.Id).OrderByDesc(C.Notes).OrderBy(TSql.Raw('2', [])),
    'SELECT c.Id, c.Notes, 1 AS One FROM Customer c GROUP BY c.Id, c.Notes ORDER BY c.Id, c.Notes DESC, 2');
end;

procedure TTypedColumnTests.Aggregates;
begin
  var Revenue := O.Total.Sum.Named('Revenue');
  Check(TSql.Select([O.CustomerId, Revenue, O.Id.Count.Named('N'), O.Id.CountDistinct.Named('D'),
        O.Total.Min.Named('Low'), O.Total.Max.Named('High'), O.Stock.Avg.Named('Mean')])
      .From(O.Table).GroupBy([O.CustomerId]).Having(O.Total.Sum > 100).OrderByDesc(Revenue),
    'SELECT o.CustomerId, SUM(o.Total) AS Revenue, COUNT(o.Id) AS N, COUNT(DISTINCT o.Id) AS D, ' +
    'MIN(o.Total) AS Low, MAX(o.Total) AS High, AVG(o.Stock) AS Mean FROM Orders o ' +
    'GROUP BY o.CustomerId HAVING SUM(o.Total) > :p1 ORDER BY Revenue DESC');
  Assert.AreEqual('Revenue', Revenue.AsName);
end;

procedure TTypedColumnTests.Inserts;
begin
  var Day: TDate := EncodeDate(2026, 12, 5);
  var Time_: TTime := EncodeTime(8, 30, 0, 0);
  var Insert: ISqlStatement := TSql.InsertInto(C.Table).Value(C.Id, 1).Value(C.Big, 2).Value(C.Name, 'a')
    .Value(C.Active, True).Value(C.Ratio, 0.5).Value(C.Created, Now).Value(C.Born, Day)
    .Value(C.Alarm, Time_).Value(C.Uid, TGUID.Create(SampleGuid)).Value(C.Wide, StrToBcd('2'))
    .ValueNull(C.City).Value(C.Notes, 'n');
  var Statement := Insert.Build(SqlServerDialect);
  Assert.AreEqual('INSERT INTO Customer (Id, Big, Name, Active, Ratio, created_at, Born, Alarm, Uid, Wide, ' +
    'City, Notes) VALUES (:p1, :p2, :p3, :p4, :p5, :p6, :p7, :p8, :p9, :p10, :p11, :p12)', Statement.Text, False);
  Assert.AreEqual(Integer(12), Integer(Length(Statement.Params)));
  Assert.IsTrue(Pos('ftGuid', Statement.Params[8].Describe) > 0, Statement.DebugText);
  Check(TSql.InsertInto(O.Table).Value(O.Total, 12.5), 'INSERT INTO Orders (Total) VALUES (:p1)');
end;

procedure TTypedColumnTests.Updates;
begin
  Check(TSql.Update(O.Table).SetValue(O.Total, O.Total + 25).SetValue(O.Stock, O.Stock - O.Id)
      .SetValue(O.CustomerId, 3).SetNull(O.OrderDate).Where(O.Id = 7),
    'UPDATE Orders SET Total = Total + :p1, Stock = Stock - Id, CustomerId = :p2, OrderDate = :p3 ' +
    'WHERE Id = :p4');
  Check(TSql.Update(C.Table).SetValue(C.Name, C.City).SetValue(C.City, C.Notes).SetValue(C.Notes, 'x')
      .SetValue(C.Uid, TGUID.Create(SampleGuid)).SetValue(C.Wide, StrToBcd('3')).AllRows,
    'UPDATE Customer SET Name = City, City = Notes, Notes = :p1, Uid = :p2, Wide = :p3');
end;

procedure TTypedColumnTests.DecimalColumnsKeepEveryDigit;
begin
  var Whole: Int64 := 9007199254740993;
  var Unsigned: UInt64 := 9007199254740995;
  var Money: Currency := 922337203685477.5807;
  var Exact := StrToBcd('12345678901234567890.5', TFormatSettings.Invariant);
  var Small: Byte := 3;
  var Short: SmallInt := -4;
  var Plain: Integer := 5;
  var Natural: Cardinal := 4000000000;
  var Mixed := Render(C.Wide.IsIn([Small, Short, Plain, Natural]) and (C.Wide = Small) and (C.Wide < Short) and
    (C.Wide > Plain) and (C.Wide <> Natural) and (C.Wide >= -1), SqlServerDialect, nil, [C.Table]);
  Assert.IsTrue(Pos('ftFloat', Params(Mixed)) = 0, Params(Mixed));
  var Statement := Render(C.Wide.IsIn([Whole, Money, Exact, 1.5, 7, Unsigned]) and
    C.Wide.Between(Whole, Exact), SqlServerDialect, nil, [C.Table]);
  var Sent := Params(Statement);
  for var Digits in ['9007199254740993', '922337203685477.5807', '12345678901234567890.5', 'ftFloat', '9007199254740995'] do
    Assert.IsTrue(Pos(Digits, Sent) > 0, Digits + ' in ' + Sent);
  Typed(C.Wide = Whole, 'c.Wide = :p1', 'ftFMTBcd');
  Typed(C.Wide > 1000.5, 'c.Wide > :p1', 'ftFloat');
  Check(TSql.Update(C.Table).SetValue(C.Wide, C.Wide + 1).SetValue(C.Big, 1).AllRows,
    'UPDATE Customer SET Wide = Wide + :p1, Big = :p2');
end;

initialization
  TDUnitX.RegisterTestFixture(TTypedColumnTests);

end.
