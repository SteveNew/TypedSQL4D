{*
 * Test.Subqueries
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TSubqueryTests — IsIn / NotIn with a subquery and TSql.Exists / NotExists: exact text,
 * parameter order across both statements, scope and alias rules, and refusals.
 *}

unit Test.Subqueries;

interface

uses
  System.SysUtils, DUnitX.TestFramework, TypedSql, TypedSql.Expressions, TypedSql.Statement, TypedSql.Dialects;

type
  [Table('Customer')]
  TSubCustomer = record
    Table: TSqlTable;
    Id: TSqlColumn<Integer>;
  end;

  [Table('Orders')]
  TSubOrders = record
    Table: TSqlTable;
    CustomerId: TSqlColumn<Integer>;
    Stock: TSqlColumn<Integer>;
  end;

  [TestFixture]
  TSubqueryTests = class
  private
    C, O, O2: TSqlTable;
    procedure Check(const AQuery: ISqlStatement; const ASql, AValues: string;
      const ADialect: ISqlDialect = nil);
  public
    [Setup] procedure Setup;
    [Test] procedure ExistsCorrelated;
    [Test] procedure NotExistsCorrelated;
    [Test] procedure IsInUncorrelated;
    [Test] procedure NotInUncorrelated;
    [Test] procedure ParametersAreNumberedInTextOrder;
    [Test] procedure CombinesWithAndOrNot;
    [Test] procedure NestedTwoDeep;
    [Test] procedure InHavingOfAnOuterSelect;
    [Test] procedure InDeleteReferencesTheTargetByName;
    [Test] procedure InUpdateReferencesTheTargetByName;
    [Test] procedure SameOnEveryDialect;
    [Test] procedure PlaceholderOfTheInnerStatementIsRecorded;
    [Test] procedure ParameterLimitCountsBothStatements;
    [Test] procedure SubqueryOnSameTableNeedsItsOwnAlias;
    [Test] procedure SubqueryWithTwoColumnsRaises;
    [Test] procedure SubqueryWithOrderByRaises;
    [Test] procedure SubqueryWithTakeRaises;
    [Test] procedure UnknownOuterTableRaises;
    [Test] procedure ForeignSelectRaises;
    [Test] procedure EmptyFilterAroundSubqueryStaysEmpty;
  end;

implementation

uses
  System.Variants, TypedSql.Metadata, Test.Support;

type
  /// <summary>An ISqlSelect that did not come from TSql.Select: a subquery must refuse it.</summary>
  TForeignSelect = class(TInterfacedObject, ISqlStatement, ISqlSelect)
  public
    function Build(const ADialect: ISqlDialect; const AMetadata: ISqlMetadataSource = nil): TSqlStatement;
    function AsSql(const ADialect: ISqlDialect; const AMetadata: ISqlMetadataSource = nil): string;
    function DebugText(const ADialect: ISqlDialect; const AMetadata: ISqlMetadataSource = nil): string;
  end;

function TForeignSelect.Build(const ADialect: ISqlDialect; const AMetadata: ISqlMetadataSource): TSqlStatement;
begin
  Result := Default(TSqlStatement);
end;

function TForeignSelect.AsSql(const ADialect: ISqlDialect; const AMetadata: ISqlMetadataSource): string;
begin
  Result := '';
end;

function TForeignSelect.DebugText(const ADialect: ISqlDialect; const AMetadata: ISqlMetadataSource): string;
begin
  Result := '';
end;

procedure TSubqueryTests.Setup;
begin
  C := TSqlTable.Create('Customer', 'c');
  O := TSqlTable.Create('Orders', 'o');
  O2 := TSqlTable.Create('Orders', 'o2');
end;

procedure TSubqueryTests.Check(const AQuery: ISqlStatement; const ASql, AValues: string;
  const ADialect: ISqlDialect);
begin
  var Dialect := ADialect;
  if Dialect = nil then
    Dialect := SqlServerDialect;
  var Statement := AQuery.Build(Dialect);
  Assert.AreEqual(ASql, Statement.Text, False);
  Assert.AreEqual(AValues, Values(Statement), False);
end;

procedure TSubqueryTests.ExistsCorrelated;
begin
  Check(TSql.SelectFrom(C).Where(TSql.Exists(
      TSql.SelectFrom(O).Where((O.Column('CustomerId') = C.Column('Id')) and (O.Column('Total') > 100)))),
    'SELECT c.* FROM Customer c WHERE EXISTS (SELECT o.* FROM Orders o WHERE o.CustomerId = c.Id AND o.Total > :p1)',
    '100');
end;

procedure TSubqueryTests.NotExistsCorrelated;
begin
  Check(TSql.SelectFrom(C).Where(TSql.NotExists(
      TSql.SelectFrom(O).Where(O.Column('CustomerId') = C.Column('Id')))),
    'SELECT c.* FROM Customer c WHERE NOT EXISTS (SELECT o.* FROM Orders o WHERE o.CustomerId = c.Id)', '');
end;

procedure TSubqueryTests.IsInUncorrelated;
begin
  Check(TSql.SelectFrom(C).Where(C.Column('Id').IsIn(
      TSql.Select([O.Column('CustomerId')]).From(O).Where(O.Column('Total') > 100))),
    'SELECT c.* FROM Customer c WHERE c.Id IN (SELECT o.CustomerId FROM Orders o WHERE o.Total > :p1)', '100');
end;

procedure TSubqueryTests.NotInUncorrelated;
begin
  Check(TSql.SelectFrom(C).Where(C.Column('Id').NotIn(
      TSql.Select([O.Column('CustomerId')]).From(O))),
    'SELECT c.* FROM Customer c WHERE c.Id NOT IN (SELECT o.CustomerId FROM Orders o)', '');
end;

procedure TSubqueryTests.ParametersAreNumberedInTextOrder;
begin
  Check(TSql.SelectFrom(C).Where((C.Column('City') = 'Odense') and TSql.Exists(
      TSql.SelectFrom(O).Where((O.Column('CustomerId') = C.Column('Id')) and (O.Column('Total') > 100))) and
      (C.Column('Country') = 'DK')),
    'SELECT c.* FROM Customer c WHERE c.City = :p1 AND EXISTS (SELECT o.* FROM Orders o ' +
    'WHERE o.CustomerId = c.Id AND o.Total > :p2) AND c.Country = :p3', '''Odense''|100|''DK''');
end;

procedure TSubqueryTests.CombinesWithAndOrNot;
begin
  Check(TSql.SelectFrom(C).Where(
      not TSql.Exists(TSql.SelectFrom(O).Where(O.Column('CustomerId') = C.Column('Id'))) or
      (C.Column('Id') = 1)),
    'SELECT c.* FROM Customer c WHERE (NOT (EXISTS (SELECT o.* FROM Orders o WHERE o.CustomerId = c.Id)) OR c.Id = :p1)',
    '1');
end;

procedure TSubqueryTests.NestedTwoDeep;
begin
  Check(TSql.SelectFrom(C).Where(TSql.Exists(
      TSql.SelectFrom(O).Where((O.Column('CustomerId') = C.Column('Id')) and TSql.Exists(
        TSql.SelectFrom(O2).Where((O2.Column('CustomerId') = O.Column('CustomerId')) and
          (O2.Column('Total') > 500)))))),
    'SELECT c.* FROM Customer c WHERE EXISTS (SELECT o.* FROM Orders o WHERE o.CustomerId = c.Id AND ' +
    'EXISTS (SELECT o2.* FROM Orders o2 WHERE o2.CustomerId = o.CustomerId AND o2.Total > :p1))', '500');
end;

procedure TSubqueryTests.InHavingOfAnOuterSelect;
begin
  Check(TSql.Select([C.Column('City')]).From(C).GroupBy([C.Column('City')]).Having(
      TSql.Exists(TSql.SelectFrom(O).Where(O.Column('CustomerId') = C.Column('Id')))),
    'SELECT c.City FROM Customer c GROUP BY c.City HAVING EXISTS (SELECT o.* FROM Orders o ' +
    'WHERE o.CustomerId = c.Id)', '');
end;

procedure TSubqueryTests.InDeleteReferencesTheTargetByName;
begin
  Check(TSql.DeleteFrom(C).Where(TSql.NotExists(
      TSql.SelectFrom(O).Where(O.Column('CustomerId') = C.Column('Id')))),
    'DELETE FROM Customer WHERE NOT EXISTS (SELECT o.* FROM Orders o WHERE o.CustomerId = Customer.Id)', '');
end;

procedure TSubqueryTests.InUpdateReferencesTheTargetByName;
begin
  Check(TSql.Update(C).SetValue(C.Column('City'), 'Aarhus').Where(TSql.Exists(
      TSql.SelectFrom(O).Where((O.Column('CustomerId') = C.Column('Id')) and (O.Column('Total') > 100)))),
    'UPDATE Customer SET City = :p1 WHERE EXISTS (SELECT o.* FROM Orders o WHERE ' +
    'o.CustomerId = Customer.Id AND o.Total > :p2)', '''Aarhus''|100');
end;

procedure TSubqueryTests.SameOnEveryDialect;
const
  Sql = 'SELECT c.* FROM Customer c WHERE EXISTS (SELECT o.* FROM Orders o WHERE o.CustomerId = c.Id)';
begin
  var Query := TSql.SelectFrom(C).Where(TSql.Exists(
    TSql.SelectFrom(O).Where(O.Column('CustomerId') = C.Column('Id'))));
  Check(Query, Sql, '', SQLiteDialect);
  // names that are not upper case are quoted where the database folds unquoted names to upper case
  const Quoted = 'SELECT "c".* FROM "Customer" "c" WHERE EXISTS (SELECT "o".* FROM "Orders" "o" ' +
    'WHERE "o"."CustomerId" = "c"."Id")';
  Check(Query, Quoted, '', FirebirdDialect(5));
  Check(Query, Quoted, '', InterBaseDialect(15));
end;

procedure TSubqueryTests.PlaceholderOfTheInnerStatementIsRecorded;
begin
  var Cust := TSqlTables.Get<TSubCustomer>('c');
  var Ord := TSqlTables.Get<TSubOrders>('o');
  var Limit := TSql.Param<Integer>;
  var Statement := TSql.SelectFrom(Cust.Table).Where(TSql.Exists(
    TSql.SelectFrom(Ord.Table).Where((Ord.CustomerId = Cust.Id) and (Ord.Stock > Limit)))).
    Build(SqlServerDialect, SampleMetadata);
  Assert.AreEqual('SELECT c.* FROM Customer c WHERE EXISTS (SELECT o.* FROM Orders o ' +
    'WHERE o.CustomerId = c.Id AND o.Stock > :p1)', Statement.Text, False);
  Assert.AreEqual(1, Integer(Length(Statement.Placeholders)));
  Assert.AreEqual(0, Statement.Placeholders[0].ParamIndex);
end;

procedure TSubqueryTests.ParameterLimitCountsBothStatements;
begin
  var Dialect := InterBaseDialect(15);
  var Inner := TSql.SelectFrom(O).Where((O.Column('CustomerId') = C.Column('Id')) and
    O.Column('Stock').IsIn([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]));
  var Ids: TArray<Variant>;
  SetLength(Ids, Dialect.MaxParams - 5);
  for var I := 0 to High(Ids) do
    Ids[I] := I;
  var Query := TSql.SelectFrom(C).Where(C.Column('Id').IsIn(Ids) and TSql.Exists(Inner));
  CheckRaises(procedure begin Query.Build(Dialect); end, 'parameters');
end;

procedure TSubqueryTests.SubqueryOnSameTableNeedsItsOwnAlias;
begin
  var Other := TSqlTable.Create('Orders', 'o');
  var Query := TSql.SelectFrom(O).Where(TSql.Exists(
    TSql.SelectFrom(Other).Where(Other.Column('CustomerId') = O.Column('CustomerId'))));
  CheckRaises(procedure begin Query.Build(SqlServerDialect); end, 'alias');
end;

procedure TSubqueryTests.SubqueryWithTwoColumnsRaises;
begin
  var Query := TSql.SelectFrom(C).Where(C.Column('Id').IsIn(
    TSql.Select([O.Column('CustomerId'), O.Column('Total')]).From(O)));
  CheckRaises(procedure begin Query.Build(SqlServerDialect); end, 'selects one column');
end;

procedure TSubqueryTests.SubqueryWithOrderByRaises;
begin
  var Query := TSql.SelectFrom(C).Where(TSql.Exists(
    TSql.SelectFrom(O).Where(O.Column('CustomerId') = C.Column('Id')).OrderBy(O.Column('Id'))));
  CheckRaises(procedure begin Query.Build(SqlServerDialect); end, 'OrderBy');
end;

procedure TSubqueryTests.SubqueryWithTakeRaises;
begin
  var Query := TSql.SelectFrom(C).Where(TSql.Exists(
    TSql.SelectFrom(O).Where(O.Column('CustomerId') = C.Column('Id')).Take(1)));
  CheckRaises(procedure begin Query.Build(SqlServerDialect); end, 'Take');
end;

procedure TSubqueryTests.UnknownOuterTableRaises;
begin
  var Query := TSql.SelectFrom(C).Where(TSql.Exists(
    TSql.SelectFrom(O).Where(O.Column('CustomerId') = O2.Column('Id'))));
  CheckRaises(procedure begin Query.Build(SqlServerDialect); end, 'o2');
end;

procedure TSubqueryTests.ForeignSelectRaises;
begin
  var Query := TSql.SelectFrom(C).Where(TSql.Exists(TForeignSelect.Create as ISqlSelect));
  CheckRaises(procedure begin Query.Build(SqlServerDialect); end, 'TSql.Select');
end;

procedure TSubqueryTests.EmptyFilterAroundSubqueryStaysEmpty;
begin
  var Empty: TSqlCondition;
  Check(TSql.SelectFrom(C).Where(Empty and TSql.Exists(
      TSql.SelectFrom(O).Where(O.Column('CustomerId') = C.Column('Id')))),
    'SELECT c.* FROM Customer c WHERE EXISTS (SELECT o.* FROM Orders o WHERE o.CustomerId = c.Id)', '');
end;

end.
