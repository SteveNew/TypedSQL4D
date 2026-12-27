{*
 * Test.Additions
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TAdditionTests — AllOf, AnyOf, SetNull, ValueNull and the aggregates as column methods.
 *}

unit Test.Additions;

interface

uses
  System.SysUtils, DUnitX.TestFramework, TypedSql;

type
  [TestFixture]
  TAdditionTests = class
  private
    C, O: TSqlTable;
    procedure Check(const ABuilder: ISqlStatement; const ASql: string);
    procedure CheckSame(const AExpected, AActual: ISqlStatement);
  public
    [Setup] procedure Setup;
    [Test] procedure AllOfNeedsNoParentheses;
    [Test] procedure AnyOfIsParenthesised;
    [Test] procedure EmptyElementsAreIgnored;
    [Test] procedure EmptyListsAddNothing;
    [Test] procedure SetNullIsSetValueNull;
    [Test] procedure ValueNullIsValueNull;
    [Test] procedure SetNullKeepsTheRules;
    [Test] procedure ColumnAggregates;
    [Test] procedure ColumnAggregatesTypeValuesFromTheColumn;
  end;

implementation

uses
  System.Variants, TypedSql.Statement, TypedSql.Dialects, Test.Support;

procedure TAdditionTests.Setup;
begin
  C := TSqlTable.Create('Customer', 'c');
  O := TSqlTable.Create('Orders', 'o');
end;

procedure TAdditionTests.Check(const ABuilder: ISqlStatement; const ASql: string);
begin
  Assert.AreEqual(ASql, ABuilder.Build(SqlServerDialect).Text, False);
  Assert.AreEqual(ASql, ABuilder.Build(SQLiteDialect).Text, False);
end;

procedure TAdditionTests.CheckSame(const AExpected, AActual: ISqlStatement);
begin
  var Expected := AExpected.Build(SqlServerDialect, SampleMetadata);
  var Actual := AActual.Build(SqlServerDialect, SampleMetadata);
  Assert.AreEqual(Expected.Text, Actual.Text, False);
  Assert.AreEqual(Params(Expected), Params(Actual), False);
end;

procedure TAdditionTests.AllOfNeedsNoParentheses;
begin
  CheckCondition(TSql.AllOf([C.Column('A') = 1, C.Column('B') = 2, C.Column('D') = 3]), [C],
    'c.A = :p1 AND c.B = :p2 AND c.D = :p3', '1|2|3');
end;

procedure TAdditionTests.AnyOfIsParenthesised;
begin
  CheckCondition(TSql.AllOf([TSql.AnyOf([C.Column('A') = 1, C.Column('A') = 2]), C.Column('B') = 3]), [C],
    '(c.A = :p1 OR c.A = :p2) AND c.B = :p3', '1|2|3');
end;

procedure TAdditionTests.EmptyElementsAreIgnored;
begin
  var Empty: TSqlCondition;
  CheckCondition(TSql.AllOf([Empty, C.Column('A') = 1, Empty]), [C], 'c.A = :p1', '1');
  CheckCondition(TSql.AnyOf([Empty, C.Column('A') = 1]), [C], 'c.A = :p1', '1');
end;

procedure TAdditionTests.EmptyListsAddNothing;
begin
  Assert.IsTrue(TSql.AllOf([]).IsEmpty);
  Assert.IsTrue(TSql.AnyOf([]).IsEmpty);
  // unlike IsIn([]), which matches nothing: an empty AnyOf must not pass as a filter
  var Delete: ISqlStatement := TSql.DeleteFrom(C).Where(TSql.AnyOf([]));
  CheckRaises(procedure begin Delete.Build(SqlServerDialect); end, 'without Where');
end;

procedure TAdditionTests.SetNullIsSetValueNull;
begin
  var Update: ISqlStatement := TSql.Update(C).SetNull(C.Column('City')).Where(C.Column('Id') = 1);
  Check(Update, 'UPDATE Customer SET City = :p1 WHERE Id = :p2');
  CheckSame(TSql.Update(C).SetValue(C.Column('City'), Null).Where(C.Column('Id') = 1), Update);
end;

procedure TAdditionTests.ValueNullIsValueNull;
begin
  var Insert: ISqlStatement := TSql.InsertInto(C).Value(C.Column('Name'), 'x').ValueNull(C.Column('City'));
  Check(Insert, 'INSERT INTO Customer (Name, City) VALUES (:p1, :p2)');
  CheckSame(TSql.InsertInto(C).Value(C.Column('Name'), 'x').Value(C.Column('City'), Null), Insert);
end;

procedure TAdditionTests.SetNullKeepsTheRules;
begin
  var Identity: ISqlStatement := TSql.Update(C).SetNull(C.Column('Id')).AllRows;
  CheckRaises(procedure begin Identity.Build(SqlServerDialect, SampleMetadata); end, 'assigned by the database');
  var Twice: ISqlStatement := TSql.InsertInto(C).ValueNull(C.Column('City')).ValueNull(C.Column('City'));
  CheckRaises(procedure begin Twice.Build(SqlServerDialect); end, 'assigned twice');
end;

procedure TAdditionTests.ColumnAggregates;
begin
  var Total := O.Column('Total');
  Check(TSql.Select([O.Column('Id').Count.Named('N'), O.Column('CustomerId').CountDistinct.Named('Buyers'),
      Total.Sum.Named('Revenue'), Total.Min.Named('Low'), Total.Max.Named('High'), Total.Avg.Named('Mean')])
    .From(O),
    'SELECT COUNT(o.Id) AS N, COUNT(DISTINCT o.CustomerId) AS Buyers, SUM(o.Total) AS Revenue, ' +
    'MIN(o.Total) AS Low, MAX(o.Total) AS High, AVG(o.Total) AS Mean FROM Orders o');
end;

procedure TAdditionTests.ColumnAggregatesTypeValuesFromTheColumn;
begin
  var Total := O.Column('Total');
  var Id := O.Column('Id');
  var Statement := TSql.Select([Id]).From(O).GroupBy([Id]).Having(TSql.AllOf([Total.Min > 5,
      Total.Max > 5, Total.Sum > 5, Total.Avg > 5, Total.Count > 5, Total.CountDistinct > 5]))
    .Build(SqlServerDialect, SampleMetadata);
  // Min and Max take the column's type, the others the value's
  for var I := 0 to 1 do
    Assert.IsTrue(Pos('ftBCD', Statement.Params[I].Describe) > 0, Statement.DebugText);
  for var I := 2 to 5 do
    Assert.IsTrue(Pos('ftInteger', Statement.Params[I].Describe) > 0, Statement.DebugText);
end;

initialization
  TDUnitX.RegisterTestFixture(TAdditionTests);

end.
