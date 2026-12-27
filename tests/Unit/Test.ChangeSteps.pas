{*
 * Test.ChangeSteps
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TChangeStepTests — INSERT, UPDATE and DELETE written through the step interfaces.
 *}

unit Test.ChangeSteps;

interface

uses
  System.SysUtils, DUnitX.TestFramework, TypedSql;

type
  [TestFixture]
  TChangeStepTests = class
  private
    C: TSqlTable;
    procedure Check(const AStatement: ISqlStatement; const ASql: string);
  public
    [Setup] procedure Setup;
    [Test] procedure InsertIsCompleteAfterAValue;
    [Test] procedure UpdateFiltersAddUp;
    [Test] procedure DeleteFiltersAddUp;
    [Test] procedure AllRowsIsExplicit;
    [Test] procedure AssignmentsCanBeAddedInALoop;
    [Test] procedure FiltersCanBeAddedInALoop;
    [Test] procedure EmptyFiltersStillRaise;
  end;

implementation

uses
  TypedSql.Statement, TypedSql.Dialects, Test.Support;

procedure TChangeStepTests.Setup;
begin
  C := TSqlTable.Create('Customer', 'c');
end;

procedure TChangeStepTests.Check(const AStatement: ISqlStatement; const ASql: string);
begin
  Assert.AreEqual(ASql, AStatement.Build(SqlServerDialect).Text, False);
  Assert.AreEqual(ASql, AStatement.Build(SQLiteDialect).Text, False);
end;

procedure TChangeStepTests.InsertIsCompleteAfterAValue;
begin
  var Insert: ISqlInsert := TSql.InsertInto(C).Value(C.Column('Name'), 'a').ValueNull(C.Column('City'));
  Check(Insert, 'INSERT INTO Customer (Name, City) VALUES (:p1, :p2)');
  Assert.IsTrue(Pos('OUTPUT INSERTED.Id', Insert.BuildReturningKey(SqlServerDialect, SampleMetadata).Text) > 0);
end;

procedure TChangeStepTests.UpdateFiltersAddUp;
begin
  Check(TSql.Update(C).SetValue(C.Column('Name'), 'a').SetNull(C.Column('City'))
      .Where(C.Column('Id') = 1).WhereIf(False, C.Column('Active') = True).WhereIf(True, C.Column('Id') = 2)
      .Where(C.Column('Id') = 3),
    'UPDATE Customer SET Name = :p1, City = :p2 WHERE Id = :p3 AND Id = :p4 AND Id = :p5');
end;

procedure TChangeStepTests.DeleteFiltersAddUp;
begin
  Check(TSql.DeleteFrom(C).Where(C.Column('Id') = 1).WhereIf(False, C.Column('Active') = True)
      .WhereIf(True, C.Column('Id') = 2).Where(C.Column('Id') = 3),
    'DELETE FROM Customer WHERE Id = :p1 AND Id = :p2 AND Id = :p3');
end;

procedure TChangeStepTests.AllRowsIsExplicit;
begin
  Check(TSql.DeleteFrom(C).AllRows, 'DELETE FROM Customer');
  Check(TSql.Update(C).SetNull(C.Column('City')).AllRows, 'UPDATE Customer SET City = :p1');
end;

procedure TChangeStepTests.AssignmentsCanBeAddedInALoop;
begin
  var Insert: IInsertValueMoreStep := TSql.InsertInto(C).Value(C.Column('Name'), 'a');
  var Update: IUpdateSetMoreStep := TSql.Update(C).SetValue(C.Column('Name'), 'a');
  for var Column in ['City', 'Notes'] do
  begin
    Insert := Insert.Value(C.Column(Column), 'x');
    Update := Update.SetValue(C.Column(Column), 'x');
  end;
  Check(Insert, 'INSERT INTO Customer (Name, City, Notes) VALUES (:p1, :p2, :p3)');
  Check(Update.AllRows, 'UPDATE Customer SET Name = :p1, City = :p2, Notes = :p3');
end;

procedure TChangeStepTests.FiltersCanBeAddedInALoop;
begin
  var Delete: IDeleteWhereMoreStep := TSql.DeleteFrom(C).Where(C.Column('Id') > 0);
  for var Id := 1 to 2 do
    Delete := Delete.Where(C.Column('Id') <> Id);
  Check(Delete, 'DELETE FROM Customer WHERE Id > :p1 AND Id <> :p2 AND Id <> :p3');
end;

procedure TChangeStepTests.EmptyFiltersStillRaise;
begin
  var Empty: TSqlCondition;
  var Delete: ISqlStatement := TSql.DeleteFrom(C).Where(Empty);
  var Update: ISqlStatement := TSql.Update(C).SetNull(C.Column('City')).Where(Empty);
  CheckRaises(procedure begin Delete.Build(SqlServerDialect); end, 'Delete without Where');
  CheckRaises(procedure begin Update.Build(SqlServerDialect); end, 'Update without Where');
end;

initialization
  TDUnitX.RegisterTestFixture(TChangeStepTests);

end.
