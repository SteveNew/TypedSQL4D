{*
 * Test.SelectSteps
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TSelectStepTests — SELECT written in SQL clause order through the step interfaces.
 *}

unit Test.SelectSteps;

interface

uses
  System.SysUtils, DUnitX.TestFramework, TypedSql;

type
  [TestFixture]
  TSelectStepTests = class
  private
    C, O: TSqlTable;
    procedure Check(const AStatement: ISqlStatement; const ASqlServer, ASQLite: string);
  public
    [Setup] procedure Setup;
    [Test] procedure SelectFromAllColumns;
    [Test] procedure SelectColumnsAndDistinct;
    [Test] procedure SelectDistinctFromKeepsOneRowPerSourceRow;
    [Test] procedure JoinsReadLikeSql;
    [Test] procedure EveryClauseTogether;
    [Test] procedure PagingForms;
    [Test] procedure WhereRepeatsAndWhereIf;
    [Test] procedure ABaseStatementCanGrowInSteps;
    [Test] procedure EmptySelectListRaises;
    [Test] procedure JoinLeftWithoutOnRaises;
    [Test] procedure SkipWithoutOrderByStillRaises;
  end;

implementation

uses
  TypedSql.Statement, TypedSql.Dialects, Test.Support;

procedure TSelectStepTests.Setup;
begin
  C := TSqlTable.Create('Customer', 'c');
  O := TSqlTable.Create('Orders', 'o');
end;

procedure TSelectStepTests.Check(const AStatement: ISqlStatement; const ASqlServer, ASQLite: string);
begin
  Assert.AreEqual(ASqlServer, AStatement.Build(SqlServerDialect).Text, False);
  Assert.AreEqual(ASQLite, AStatement.Build(SQLiteDialect).Text, False);
end;

procedure TSelectStepTests.SelectFromAllColumns;
const
  Sql = 'SELECT c.* FROM Customer c';
begin
  Check(TSql.SelectFrom(C), Sql, Sql);
  Check(TSql.SelectFrom(TSqlTable.Create('Customer')), 'SELECT Customer.* FROM Customer',
    'SELECT Customer.* FROM Customer');
end;

procedure TSelectStepTests.SelectColumnsAndDistinct;
begin
  var Columns := 'c.Name, c.City FROM Customer c';
  Check(TSql.Select([C.Column('Name'), C.Column('City')]).From(C), 'SELECT ' + Columns, 'SELECT ' + Columns);
  Check(TSql.SelectDistinct([C.Column('City')]).From(C), 'SELECT DISTINCT c.City FROM Customer c',
    'SELECT DISTINCT c.City FROM Customer c');
end;

procedure TSelectStepTests.SelectDistinctFromKeepsOneRowPerSourceRow;
const
  Body = 'c.* FROM Customer c INNER JOIN Orders o ON o.CustomerId = c.Id';
begin
  Check(TSql.SelectDistinctFrom(C).Join(O).On(O.Column('CustomerId') = C.Column('Id')),
    'SELECT DISTINCT ' + Body, 'SELECT DISTINCT ' + Body);
  Check(TSql.SelectDistinctFrom(C).Take(5), 'SELECT DISTINCT TOP (5) c.* FROM Customer c',
    'SELECT DISTINCT c.* FROM Customer c LIMIT 5');
end;

procedure TSelectStepTests.JoinsReadLikeSql;
const
  Sql = 'SELECT c.* FROM Customer c INNER JOIN Orders o ON o.CustomerId = c.Id ' +
    'LEFT JOIN Orders x ON x.Id = o.Id';
begin
  var X := TSqlTable.Create('Orders', 'x');
  // with joins, SelectFrom still returns the From table's columns only
  Check(TSql.SelectFrom(C).Join(O).On(O.Column('CustomerId') = C.Column('Id'))
    .LeftJoin(X).On(X.Column('Id') = O.Column('Id')), Sql, Sql);
end;

procedure TSelectStepTests.EveryClauseTogether;
const
  Base = 'SELECT c.Name, SUM(o.Total) AS Revenue FROM Customer c ' +
    'INNER JOIN Orders o ON o.CustomerId = c.Id WHERE c.City = :p1 AND o.Total > :p2 ' +
    'GROUP BY c.Name HAVING SUM(o.Total) > :p3 ORDER BY Revenue DESC, c.Name';
begin
  var Name := C.Column('Name');
  var City := C.Column('City');
  var Total := O.Column('Total');
  var Revenue := Total.Sum.Named('Revenue');
  Check(TSql.Select([Name, Revenue]).From(C).Join(O).On(O.Column('CustomerId') = C.Column('Id'))
      .Where((City = 'Aarhus') and (Total > 10)).GroupBy([Name]).Having(Total.Sum > 100)
      .OrderByDesc(Revenue).OrderBy(Name).Skip(20).Take(10),
    Base + ' OFFSET 20 ROWS FETCH NEXT 10 ROWS ONLY', Base + ' LIMIT 10 OFFSET 20');
end;

procedure TSelectStepTests.PagingForms;
const
  Base = 'SELECT c.* FROM Customer c ORDER BY c.Id';
begin
  Check(TSql.SelectFrom(C).Take(5), 'SELECT TOP (5) c.* FROM Customer c', 'SELECT c.* FROM Customer c LIMIT 5');
  Check(TSql.SelectFrom(C).OrderBy(C.Column('Id')).Skip(10),
    Base + ' OFFSET 10 ROWS', Base + ' LIMIT -1 OFFSET 10');
  Check(TSql.SelectFrom(C).OrderBy(C.Column('Id')).Skip(10).Take(5),
    Base + ' OFFSET 10 ROWS FETCH NEXT 5 ROWS ONLY', Base + ' LIMIT 5 OFFSET 10');
end;

procedure TSelectStepTests.WhereRepeatsAndWhereIf;
const
  Sql = 'SELECT c.* FROM Customer c WHERE c.Id > :p1 AND c.City = :p2';
begin
  var Statement: ISqlStatement := TSql.SelectFrom(C).WhereIf(False, C.Column('Name') = 'no')
    .Where(C.Column('Id') > 1).WhereIf(True, C.Column('City') = 'x');
  Check(Statement, Sql, Sql);
end;

procedure TSelectStepTests.ABaseStatementCanGrowInSteps;
const
  Sql = 'SELECT c.* FROM Customer c WHERE c.Id > :p1 AND c.City = :p2 ORDER BY c.Name';
begin
  var Query: ISelectWhereStep := TSql.SelectFrom(C);
  Query := Query.Where(C.Column('Id') > 1);
  Query := Query.Where(C.Column('City') = 'x');
  Check(Query.OrderBy(C.Column('Name')), Sql, Sql);
end;

procedure TSelectStepTests.EmptySelectListRaises;
begin
  CheckRaises(procedure begin TSql.Select([]); end, 'SelectFrom');
  CheckRaises(procedure begin TSql.SelectDistinct([]); end, 'SelectFrom');
end;

procedure TSelectStepTests.JoinLeftWithoutOnRaises;
begin
  // only possible by keeping the earlier step in a variable and dropping what Join returned
  var Query := TSql.SelectFrom(C);
  Query.Join(O);
  var Statement: ISqlStatement := Query;
  CheckRaises(procedure begin Statement.Build(SqlServerDialect); end, '.On');
  CheckRaises(procedure begin Query.Join(O); end, '.On');
end;

procedure TSelectStepTests.SkipWithoutOrderByStillRaises;
begin
  var Statement: ISqlStatement := TSql.SelectFrom(C).Skip(5);
  CheckRaises(procedure begin Statement.Build(SqlServerDialect); end, 'OrderBy');
end;

initialization
  TDUnitX.RegisterTestFixture(TSelectStepTests);

end.
