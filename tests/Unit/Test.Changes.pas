{*
 * Test.Changes
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TChangeTests — INSERT, UPDATE, DELETE, current-value updates, safety rails and key return.
 *}

unit Test.Changes;

interface

uses
  System.SysUtils, DUnitX.TestFramework, TypedSql;

type
  [TestFixture]
  TChangeTests = class
  private
    C, O: TSqlTable;
    procedure Check(const ABuilder: ISqlStatement; const ASql, AValues: string);
    procedure Rejects(const ABuilder: ISqlStatement; const AFragment: string; AWithMetadata: Boolean = False);
  public
    [Setup] procedure Setup;
    [Test] procedure Insert;
    [Test] procedure UpdateAndDelete;
    [Test] procedure UpdateFromCurrentValue;
    [Test] procedure ArithmeticOutsideSetValueRaises;
    [Test] procedure ArithmeticNeedsNumbers;
    [Test] procedure InvalidAssignmentsRaise;
    [Test] procedure WhereIsRequired;
    [Test] procedure AlwaysTrueFiltersDoNotCount;
    [Test] procedure AllRows;
    [Test] procedure ReturningKeyOnSqlServer;
    [Test] procedure ReturningKeyOnSQLite;
  end;

implementation

uses
  System.Variants, Data.DB, TypedSql.Statement, TypedSql.Dialects, TypedSql.Metadata, TypedSql.Expressions,
  Test.Support;

procedure TChangeTests.Setup;
begin
  C := TSqlTable.Create('Customer', 'c');
  O := TSqlTable.Create('Orders', 'o');
end;

procedure TChangeTests.Check(const ABuilder: ISqlStatement; const ASql, AValues: string);
begin
  var Dialects: TArray<ISqlDialect> := [SqlServerDialect, SQLiteDialect];
  for var Dialect in Dialects do
  begin
    var Statement := ABuilder.Build(Dialect);
    Assert.AreEqual(ASql, Statement.Text, False);
    Assert.AreEqual(AValues, Values(Statement), False);
  end;
end;

procedure TChangeTests.Rejects(const ABuilder: ISqlStatement; const AFragment: string; AWithMetadata: Boolean);
begin
  var Builder := ABuilder;
  var Source: ISqlMetadataSource := nil;
  if AWithMetadata then
    Source := SampleMetadata;
  CheckRaises(
    procedure
    begin
      Builder.Build(SqlServerDialect, Source);
    end, AFragment);
end;

procedure TChangeTests.Insert;
begin
  Check(TSql.InsertInto(C).Value(C.Column('Name'), 'Acme').Value(C.Column('City'), Null),
    'INSERT INTO Customer (Name, City) VALUES (:p1, :p2)', '''Acme''|NULL');
  var G := TGUID.Create('{11111111-2222-3333-4444-555555555555}');
  Check(TSql.InsertInto(C).Value(C.Column('Uid'), G),
    'INSERT INTO Customer (Uid) VALUES (:p1)', '''{11111111-2222-3333-4444-555555555555}''');
end;

procedure TChangeTests.UpdateAndDelete;
begin
  Check(TSql.Update(C).SetValue(C.Column('City'), 'Odense').Where(C.Column('Id') = 42),
    'UPDATE Customer SET City = :p1 WHERE Id = :p2', '''Odense''|42');
  var CutOff: TDateTime := EncodeDate(2026, 1, 1);
  Check(TSql.DeleteFrom(C).Where(C.Column('created_at') < CutOff),
    'DELETE FROM Customer WHERE created_at < :p1', '2026-01-01 00:00:00.000');
  Check(TSql.Update(C).SetValue(C.Column('City'), C.Column('Name')).Where(C.Column('Id') = 1),
    'UPDATE Customer SET City = Name WHERE Id = :p1', '1');
end;

procedure TChangeTests.UpdateFromCurrentValue;
begin
  var Stock := O.Column('Stock');
  Check(TSql.Update(O).SetValue(Stock, Stock - 1).Where(O.Column('Id') = 7),
    'UPDATE Orders SET Stock = Stock - :p1 WHERE Id = :p2', '1|7');
  var A := O.Column('A');
  var B := O.Column('B');
  var D := O.Column('D');
  Check(TSql.Update(O).SetValue(A, A + B).AllRows, 'UPDATE Orders SET A = A + B', '');
  Check(TSql.Update(O).SetValue(A, A - (B - D)).AllRows, 'UPDATE Orders SET A = A - (B - D)', '');
  Check(TSql.Update(O).SetValue(A, (A - B) + 2).AllRows, 'UPDATE Orders SET A = A - B + :p1', '2');
  var Statement := TSql.Update(O).SetValue(O.Column('Total'), O.Column('Total') + 25).AllRows
    .Build(SqlServerDialect, SampleMetadata);
  Assert.IsTrue(Pos('ftBCD', Statement.Params[0].Describe) > 0, Statement.DebugText);
end;

procedure TChangeTests.ArithmeticOutsideSetValueRaises;
begin
  var Stock := O.Column('Stock');
  Rejects(TSql.SelectFrom(O).Where(Stock - 1 > 0), 'SetValue only');
  Rejects(TSql.Select([(Stock - 1).Named('Left')]).From(O), 'SetValue only');
  Rejects(TSql.SelectFrom(O).OrderBy(Stock + 1), 'SetValue only');
end;

procedure TChangeTests.ArithmeticNeedsNumbers;
begin
  var Name := C.Column('Name');
  Rejects(TSql.Update(C).SetValue(Name, Name + 'x').AllRows, 'numbers');
  Rejects(TSql.Update(C).SetValue(Name, Name + 1).AllRows, 'Customer.Name', True);
  var Created := C.Column('created_at');
  Rejects(TSql.Update(C).SetValue(Created, Created + 1).AllRows, 'Customer.created_at', True);
  var Stock := O.Column('Stock');
  Rejects(TSql.Update(O).SetValue(Stock, Stock + O.Column('OrderDate')).AllRows, 'Orders.OrderDate', True);
  Rejects(TSql.Update(O).SetValue(Stock, Stock + Null).AllRows, 'numbers');
  var Stamp: TDateTime := 1;
  Rejects(TSql.Update(O).SetValue(Stock, Stock + Stamp).AllRows, 'numbers');
end;

procedure TChangeTests.InvalidAssignmentsRaise;
begin
  Rejects(TSql.InsertInto(C).Value(C.Column('Name'), 'a').Value(C.Column('NAME'), 'b'), 'twice');
  Rejects(TSql.InsertInto(C).Value(O.Column('Id'), 1), 'Orders');
  Rejects(TSql.Update(C).SetValue(C.Column('Name'), O.Column('Id')).AllRows, 'Orders');
  Rejects(TSql.InsertInto(C).Value(C.Column('Id'), 1), 'assigned by the database', True);
  Rejects(TSql.Update(C).SetValue(C.Column('Id'), 1).AllRows, 'assigned by the database', True);
  Rejects(TSql.InsertInto(C).Value(TSql.CountAll, 1), 'column');

  var Info := Default(TSqlTableInfo);
  Info.Name := 'Customer';
  SetLength(Info.Columns, 1);
  Info.Columns[0].Name := 'Total';
  Info.Columns[0].DataType := ftInteger;
  Info.Columns[0].Computed := True;
  var Source := TSqlMemoryMetadata.Create;
  Source.Add(Info);
  var Held: ISqlMetadataSource := Source;
  var Insert: ISqlStatement := TSql.InsertInto(C).Value(C.Column('Total'), 1);
  CheckRaises(procedure begin Insert.Build(SqlServerDialect, Held); end, 'assigned by the database');
end;

procedure TChangeTests.WhereIsRequired;
const
  UpdateMessage = 'Update without Where: call .AllRows if you really mean every row';
  DeleteMessage = 'Delete without Where: call .AllRows if you really mean every row';
begin
  var Empty: TSqlCondition;
  var City := C.Column('City');
  Rejects(TSql.Update(C).SetValue(City, 'a').Where(Empty), UpdateMessage);
  Rejects(TSql.DeleteFrom(C).Where(Empty).WhereIf(False, C.Column('Id') = 1), DeleteMessage);
end;

procedure TChangeTests.AlwaysTrueFiltersDoNotCount;
begin
  var Id := C.Column('Id');
  Rejects(TSql.DeleteFrom(C).Where(Id.NotIn([])), 'Delete without Where');
  Rejects(TSql.DeleteFrom(C).Where(not Id.IsIn([])), 'Delete without Where');
  Rejects(TSql.DeleteFrom(C).Where(Id.NotIn([]) or (Id = 1)), 'Delete without Where');
  Rejects(TSql.DeleteFrom(C).Where(not (Id.IsIn([]) and (Id = 1))), 'Delete without Where');
  Check(TSql.DeleteFrom(C).Where(Id.NotIn([])).Where(Id = 1), 'DELETE FROM Customer WHERE 1 = 1 AND Id = :p1', '1');
  Check(TSql.DeleteFrom(C).Where(Id.IsIn([])), 'DELETE FROM Customer WHERE 1 = 0', '');
end;

procedure TChangeTests.AllRows;
begin
  Check(TSql.DeleteFrom(C).AllRows, 'DELETE FROM Customer', '');
  Check(TSql.Update(C).SetValue(C.Column('City'), 'a').AllRows, 'UPDATE Customer SET City = :p1', '''a''');
end;

procedure TChangeTests.ReturningKeyOnSqlServer;
begin
  var Insert := TSql.InsertInto(C).Value(C.Column('Name'), 'Acme');
  Assert.AreEqual('SET NOCOUNT ON; DECLARE @k TABLE (KeyValue int); INSERT INTO Customer (Name) ' +
    'OUTPUT INSERTED.Id INTO @k VALUES (:p1); SELECT KeyValue AS TypedSqlKey FROM @k',
    Insert.BuildReturningKey(SqlServerDialect, SampleMetadata).Text, False);
  CheckRaises(procedure begin Insert.BuildReturningKey(SqlServerDialect); end, 'metadata');

  var Info := Default(TSqlTableInfo);
  Info.Name := 'Customer';
  var Source := TSqlMemoryMetadata.Create;
  Source.Add(Info);
  var Held: ISqlMetadataSource := Source;
  CheckRaises(procedure begin Insert.BuildReturningKey(SqlServerDialect, Held); end, 'identity');
  // SQLite would report an unrelated rowid for such a table
  CheckRaises(procedure begin Insert.BuildReturningKey(SQLiteDialect, Held); end, 'identity');
end;

procedure TChangeTests.ReturningKeyOnSQLite;
begin
  var Insert := TSql.InsertInto(C).Value(C.Column('Name'), 'Acme');
  Assert.AreEqual('INSERT INTO Customer (Name) VALUES (:p1)',
    Insert.BuildReturningKey(SQLiteDialect).Text, False);
end;

initialization
  TDUnitX.RegisterTestFixture(TChangeTests);

end.
