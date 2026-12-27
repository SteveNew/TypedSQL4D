{*
 * Test.Select
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TSelectTests — FROM, joins, WHERE, result names and statement limits.
 *}

unit Test.Select;

interface

uses
  System.SysUtils, DUnitX.TestFramework, TypedSql.Expressions;

type
  [TestFixture]
  TSelectTests = class
  private
    C, O: TSqlTable;
    procedure Check(const ABuilder: ISqlStatement; const ASql: string; const AValues: string = '');
    procedure Rejects(const ABuilder: ISqlStatement; const AFragment: string);
  public
    [Setup] procedure Setup;
    [Test] procedure AllColumnsOfFromTable;
    [Test] procedure DesignExample;
    [Test] procedure LeftJoinAndRepeatedWhere;
    [Test] procedure SelfJoinWithNamedColumn;
    [Test] procedure DuplicateResultNamesRaise;
    [Test] procedure TableMistakesRaise;
    [Test] procedure ParameterLimit;
    [Test] procedure BuildingTwiceGivesTheSameResult;
  end;

implementation

uses
  System.Variants, TypedSql.Statement, TypedSql.Dialects, TypedSql, Test.Support;

procedure TSelectTests.Setup;
begin
  C := TSqlTable.Create('Customer', 'c');
  O := TSqlTable.Create('Orders', 'o');
end;

procedure TSelectTests.Check(const ABuilder: ISqlStatement; const ASql, AValues: string);
begin
  var Dialects: TArray<ISqlDialect> := [SqlServerDialect, SQLiteDialect];
  for var Dialect in Dialects do
  begin
    var Statement := ABuilder.Build(Dialect);
    Assert.AreEqual(ASql, Statement.Text, False);
    Assert.AreEqual(AValues, Values(Statement), False);
  end;
end;

procedure TSelectTests.Rejects(const ABuilder: ISqlStatement; const AFragment: string);
begin
  var Builder := ABuilder;
  CheckRaises(
    procedure
    begin
      Builder.Build(SqlServerDialect);
    end, AFragment);
end;

procedure TSelectTests.AllColumnsOfFromTable;
begin
  Check(TSql.SelectFrom(C), 'SELECT c.* FROM Customer c');
  Check(TSql.SelectFrom(TSqlTable.Create('Customer')), 'SELECT Customer.* FROM Customer');
  Check(TSql.SelectFrom(C).Join(O).On(O.Column('CustomerId') = C.Column('Id')),
    'SELECT c.* FROM Customer c INNER JOIN Orders o ON o.CustomerId = c.Id');
end;

procedure TSelectTests.DesignExample;
begin
  Check(TSql.Select([C.Column('Name'), C.Column('City'), O.Column('Total')]).From(C)
    .Join(O).On(O.Column('CustomerId') = C.Column('Id'))
    .Where((C.Column('Country') = 'DK') and (O.Column('Total') > 1000))
    .WhereIf(True, C.Column('City') = 'x'),
    'SELECT c.Name, c.City, o.Total FROM Customer c INNER JOIN Orders o ON o.CustomerId = c.Id ' +
    'WHERE c.Country = :p1 AND o.Total > :p2 AND c.City = :p3', '''DK''|1000|''x''');
end;

procedure TSelectTests.LeftJoinAndRepeatedWhere;
begin
  var Empty: TSqlCondition;
  Check(TSql.SelectFrom(C)
    .LeftJoin(O).On((O.Column('CustomerId') = C.Column('Id')) and (O.Column('Total') > 1))
    .Where(C.Column('Id') = 2).Where((C.Column('City') = 'a') or (C.Column('City') = 'b'))
    .Where(Empty).WhereIf(False, C.Column('Id') = 99),
    'SELECT c.* FROM Customer c LEFT JOIN Orders o ON o.CustomerId = c.Id AND o.Total > :p1 ' +
    'WHERE c.Id = :p2 AND (c.City = :p3 OR c.City = :p4)', '1|2|''a''|''b''');
end;

procedure TSelectTests.SelfJoinWithNamedColumn;
begin
  var E := TSqlTable.Create('Customer', 'e');
  var M := TSqlTable.Create('Customer', 'm');
  Check(TSql.Select([E.Column('Name'), M.Column('Name').Named('ManagerName')]).From(E)
    .LeftJoin(M).On(E.Column('ManagerId') = M.Column('Id')),
    'SELECT e.Name, m.Name AS ManagerName FROM Customer e LEFT JOIN Customer m ON e.ManagerId = m.Id');
end;

procedure TSelectTests.DuplicateResultNamesRaise;
begin
  var Join := O.Column('CustomerId') = C.Column('Id');
  Rejects(TSql.Select([C.Column('Id'), O.Column('Id')]).From(C).Join(O).On(Join), '"Id"');
  Rejects(TSql.Select([C.Column('Name'), C.Column('NAME')]).From(C), 'Named');
  Rejects(TSql.Select([C.Column('Name'), C.Column('City').Named('name')]).From(C), 'Named');
end;

procedure TSelectTests.TableMistakesRaise;
begin
  var Clash := TSqlTable.Create('Orders', 'C');
  Rejects(TSql.SelectFrom(C).Join(Clash).On(Clash.Column('Id') = 1), 'alias');
  var Plain := TSqlTable.Create('Customer');
  Rejects(TSql.SelectFrom(Plain).Join(Plain).On(Plain.Column('Id') = 1), 'pass a different alias');
  Rejects(TSql.SelectFrom(C).Where(O.Column('Id') = 1), 'Orders');
  Rejects(TSql.Select([O.Column('Id')]).From(C), 'Orders');
  var Empty: TSqlCondition;
  Rejects(TSql.SelectFrom(C).Join(O).On(Empty), 'condition');
end;

procedure TSelectTests.ParameterLimit;

  function Many(ACount: Integer): ISqlSelect;
  begin
    var List: TArray<Variant>;
    SetLength(List, ACount);
    for var I := 0 to ACount - 1 do
      List[I] := I;
    Result := TSql.SelectFrom(C).Where(C.Column('Id').IsIn(List));
  end;

  // lists too short to be sent as JSON still count together
  function Several(ALists, ALength: Integer): ISqlSelect;
  begin
    var List: TArray<Variant>;
    SetLength(List, ALength);
    for var I := 0 to ALength - 1 do
      List[I] := I;
    var Filter: TSqlCondition;
    for var I := 1 to ALists do
      Filter := Filter and C.Column('Id').IsIn(List);
    Result := TSql.SelectFrom(C).Where(Filter);
  end;

begin
  Assert.AreEqual(1, Integer(Length(Many(1000).Build(SqlServerDialect).Params)));
  Assert.AreEqual(1, Integer(Length(Many(1000).Build(SQLiteDialect).Params)));
  var TooManyForSQLite := Several(3, 400);
  CheckRaises(procedure begin TooManyForSQLite.Build(SQLiteDialect); end, '999');
  Rejects(Several(5, 500), '2098');
end;

procedure TSelectTests.BuildingTwiceGivesTheSameResult;
begin
  var Query := TSql.SelectFrom(C).Where(C.Column('Id') = 1);
  var First := Query.Build(SqlServerDialect).DebugText;
  Assert.AreEqual(First, Query.Build(SqlServerDialect).DebugText);
  Assert.AreEqual(First, Query.DebugText(SqlServerDialect));
end;

initialization
  TDUnitX.RegisterTestFixture(TSelectTests);

end.
