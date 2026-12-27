{*
 * Test.SelectAdvanced
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TSelectAdvancedTests — ordering, paging, DISTINCT, aggregates and grouping.
 *}

unit Test.SelectAdvanced;

interface

uses
  System.SysUtils, DUnitX.TestFramework, TypedSql;

type
  [TestFixture]
  TSelectAdvancedTests = class
  private
    C, O: TSqlTable;
    procedure Check(const AQuery: ISqlSelect; const ASqlServer, ASQLite: string);
  public
    [Setup] procedure Setup;
    [Test] procedure Ordering;
    [Test] procedure TakeAndDistinct;
    [Test] procedure SkipAndTake;
    [Test] procedure SkipWithoutOrderByRaises;
    [Test] procedure InvalidCountsRaise;
    [Test] procedure Grouping;
    [Test] procedure Aggregates;
    [Test] procedure UnnamedAggregateRaises;
  end;

implementation

uses
  System.Variants, TypedSql.Statement, TypedSql.Dialects, Test.Support;

procedure TSelectAdvancedTests.Setup;
begin
  C := TSqlTable.Create('Customer', 'c');
  O := TSqlTable.Create('Orders', 'o');
end;

procedure TSelectAdvancedTests.Check(const AQuery: ISqlSelect; const ASqlServer, ASQLite: string);
begin
  Assert.AreEqual(ASqlServer, AQuery.Build(SqlServerDialect).Text, False);
  Assert.AreEqual(ASQLite, AQuery.Build(SQLiteDialect).Text, False);
end;

procedure TSelectAdvancedTests.Ordering;
const
  Sql = 'SELECT c.* FROM Customer c ORDER BY c.Name, c.City DESC';
begin
  Check(TSql.SelectFrom(C).OrderBy(C.Column('Name')).OrderByDesc(C.Column('City')), Sql, Sql);
end;

procedure TSelectAdvancedTests.TakeAndDistinct;
begin
  Check(TSql.SelectFrom(C).Take(5), 'SELECT TOP (5) c.* FROM Customer c', 'SELECT c.* FROM Customer c LIMIT 5');
  Check(TSql.SelectDistinct([C.Column('City')]).From(C).Take(5), 'SELECT DISTINCT TOP (5) c.City FROM Customer c',
    'SELECT DISTINCT c.City FROM Customer c LIMIT 5');
end;

procedure TSelectAdvancedTests.SkipAndTake;
const
  Base = 'SELECT c.* FROM Customer c ORDER BY c.Id';
begin
  Check(TSql.SelectFrom(C).OrderBy(C.Column('Id')).Skip(10).Take(5),
    Base + ' OFFSET 10 ROWS FETCH NEXT 5 ROWS ONLY', Base + ' LIMIT 5 OFFSET 10');
  Check(TSql.SelectFrom(C).OrderBy(C.Column('Id')).Skip(10),
    Base + ' OFFSET 10 ROWS', Base + ' LIMIT -1 OFFSET 10');
  Check(TSql.SelectFrom(C).OrderBy(C.Column('Id')).Skip(0),
    Base + ' OFFSET 0 ROWS', Base + ' LIMIT -1 OFFSET 0');
end;

procedure TSelectAdvancedTests.SkipWithoutOrderByRaises;
begin
  var Query := TSql.SelectFrom(C).Skip(0);
  var Dialects: TArray<ISqlDialect> := [SqlServerDialect, SQLiteDialect];
  for var Dialect in Dialects do
  try
    Query.Build(Dialect);
    Assert.Fail('Expected an error');
  except
    on E: ETypedSqlError do
      Assert.AreEqual('Skip without OrderBy: paging needs a stable order. Add .OrderBy(...), ' +
        'preferably ending in a unique column.', E.Message);
  end;
end;

procedure TSelectAdvancedTests.InvalidCountsRaise;
begin
  var Query := TSql.SelectFrom(C);
  CheckRaises(procedure begin Query.Take(0); end, 'Take');
  CheckRaises(procedure begin Query.Take(-1); end, 'Take');
  CheckRaises(procedure begin Query.Skip(-1); end, 'Skip');
end;

procedure TSelectAdvancedTests.Grouping;
const
  Sql = 'SELECT o.CustomerId, COUNT(*) AS N, SUM(o.Total) AS S FROM Orders o ' +
    'GROUP BY o.CustomerId HAVING COUNT(*) > :p1 ORDER BY N DESC';
begin
  Check(TSql.Select([O.Column('CustomerId'), TSql.CountAll.Named('N'), O.Column('Total').Sum.Named('S')])
    .From(O).GroupBy([O.Column('CustomerId')]).Having(TSql.CountAll > 5)
    .OrderByDesc(TSql.CountAll.Named('N')), Sql, Sql);
end;

procedure TSelectAdvancedTests.Aggregates;
const
  Sql = 'SELECT COUNT(o.Id) AS A, MIN(o.Total) AS B, MAX(o.Total) AS D, AVG(o.Total) AS E FROM Orders o';
begin
  Check(TSql.Select([O.Column('Id').Count.Named('A'), O.Column('Total').Min.Named('B'), O.Column('Total').Max.Named('D'),
      O.Column('Total').Avg.Named('E')])
    .From(O), Sql, Sql);
  var Day: TDate := EncodeDate(2026, 12, 3);
  var Statement := TSql.Select([O.Column('CustomerId')]).From(O).GroupBy([O.Column('CustomerId')])
    .Having(O.Column('OrderDate').Max > Day)
    .Build(SqlServerDialect, SampleMetadata);
  Assert.IsTrue(Pos('ftDate', Statement.Params[0].Describe) > 0, Statement.DebugText);
  // an average of an integer column may be compared with a fraction
  var Fraction: Double := 2.5;
  Statement := TSql.Select([TSql.CountAll.Named('N')]).From(O).GroupBy([O.Column('CustomerId')])
    .Having(O.Column('Stock').Avg > Fraction).Build(SqlServerDialect, SampleMetadata);
  Assert.IsTrue(Pos('ftFloat', Statement.Params[0].Describe) > 0, Statement.DebugText);
end;

procedure TSelectAdvancedTests.UnnamedAggregateRaises;
begin
  var Query := TSql.Select([TSql.CountAll]).From(O);
  CheckRaises(procedure begin Query.Build(SqlServerDialect); end, 'Named');
end;

initialization
  TDUnitX.RegisterTestFixture(TSelectAdvancedTests);

end.
