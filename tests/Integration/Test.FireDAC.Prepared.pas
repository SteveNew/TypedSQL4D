{*
 * Test.FireDAC.Prepared
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TFireDACPreparedTests — TSqlFireDAC.Prepare and TSqlPrepared against SQLite: bulk inserts, updates and lookups by key.
 *}

unit Test.FireDAC.Prepared;

interface

uses
  // a query unit: no TypedSql.Expressions
  System.SysUtils, System.Variants, FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql, Test.FireDAC.Support;

type
  [TestFixture]
  TFireDACPreparedTests = class
  private
    FConnection: TFDConnection;
    FQuery: TFDQuery;
    C: TCustomer;
    procedure CheckStatementRaises(const AProc: TProc; const AFragment: string);
    function Count(const AWhere: string): Integer;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure BulkInsertEqualsApply;
    [Test] procedure UpdateAndDeleteByKey;
    [Test] procedure ReusedLookup;
    [Test] procedure OneParamTwice;
    [Test] procedure NullInInsertAndUpdate;
    [Test] procedure NullInAComparisonRaises;
    [Test] procedure UnknownParamRaises;
    [Test] procedure TooLongTextRaises;
    [Test] procedure StaleHandleRaises;
    [Test] procedure UnsetPlaceholderRepeatsTheLastValueOrIsNull;
    [Test] procedure PreparedQueryStaysPrepared;
    [Test] procedure ExecSQLOfTheHandleRefusesAForgottenPlaceholder;
    [Test] procedure OpenOfTheHandleRunsAgainWithNewValues;
  end;

implementation

uses
  TypedSql.FireDAC;

procedure TFireDACPreparedTests.Setup;
begin
  FConnection := MemoryDatabase;
  FQuery := TFDQuery.Create(nil);
  FQuery.Connection := FConnection;
  C := TSqlTables.Get<TCustomer>('c');
end;

procedure TFireDACPreparedTests.TearDown;
begin
  FQuery.Free;
  FConnection.Free;
end;

procedure TFireDACPreparedTests.CheckStatementRaises(const AProc: TProc; const AFragment: string);
begin
  var Raised := False;
  try
    AProc();
  except
    on E: ETypedSqlError do
    begin
      Raised := True;
      Assert.IsTrue(E.Message.Contains(AFragment), 'message "' + E.Message + '" should contain "' + AFragment + '"');
    end;
  end;
  Assert.IsTrue(Raised, 'ETypedSqlError containing "' + AFragment + '" expected');
end;

function TFireDACPreparedTests.Count(const AWhere: string): Integer;
begin
  Result := FConnection.ExecSQLScalar('SELECT COUNT(*) FROM Customer WHERE ' + AWhere);
end;

procedure TFireDACPreparedTests.BulkInsertEqualsApply;
begin
  var Moment := EncodeDate(2026, 1, 15) + EncodeTime(8, 30, 15, 127);
  var Name := TSql.Param<string>;
  var City := TSql.Param<string>;
  var Created := TSql.Param<TDateTime>;
  var Born := TSql.Param<TDate>;
  var Active := TSql.Param<Boolean>;
  var Total := TSql.Param<Double>;
  var Stmt := TSqlFireDAC.Prepare(FQuery, TSql.InsertInto(C.Table).Value(C.Name, Name).Value(C.City, City)
    .Value(C.Created, Created).Value(C.Born, Born).Value(C.Active, Active).Value(C.Total, Total).Value(C.Code, 'P'));
  for var I := 1 to 200 do
  begin
    Stmt.SetValue(Name, 'Name ' + IntToStr(I));
    Stmt.SetValue(City, 'City ' + IntToStr(I mod 7));
    Stmt.SetValue(Created, Moment + I);
    Stmt.SetValue(Born, EncodeDate(1990, 1, 1) + I);
    Stmt.SetValue(Active, Odd(I));
    Stmt.SetValue(Total, I / 4);
    FQuery.ExecSQL;
  end;
  for var I := 1 to 200 do
  begin
    TSqlFireDAC.Apply(FQuery, TSql.InsertInto(C.Table).Value(C.Name, 'Name ' + IntToStr(I))
      .Value(C.City, 'City ' + IntToStr(I mod 7)).Value(C.Created, Moment + I)
      .Value(C.Born, EncodeDate(1990, 1, 1) + I).Value(C.Active, Odd(I)).Value(C.Total, I / 4).Value(C.Code, 'A'));
    FQuery.ExecSQL;
  end;
  Assert.AreEqual(200, Count('Code = ''P'''));
  Assert.AreEqual(200, Count('Code = ''A'''));
  // every row of one kind has its twin of the other
  Assert.AreEqual(200, Integer(FConnection.ExecSQLScalar(
    'SELECT COUNT(*) FROM Customer p JOIN Customer a ON a.Name = p.Name AND a.City = p.City AND ' +
    'a.created_at = p.created_at AND a.Born = p.Born AND a.Active = p.Active AND a.Total = p.Total ' +
    'WHERE p.Code = ''P'' AND a.Code = ''A''')));
end;

procedure TFireDACPreparedTests.UpdateAndDeleteByKey;
begin
  for var I := 1 to 5 do
    FConnection.ExecSQL('INSERT INTO Customer (Id, Name, City) VALUES (' + IntToStr(I) + ', ''N' + IntToStr(I) + ''', ''Old'')');
  var City := TSql.Param<string>;
  var Key := TSql.Param<Integer>;
  var Update := TSqlFireDAC.Prepare(FQuery, TSql.Update(C.Table).SetValue(C.City, City).Where(C.Id = Key));
  for var I := 1 to 3 do
  begin
    Update.SetValue(City, 'New ' + IntToStr(I));
    Update.SetValue(Key, I);
    FQuery.ExecSQL;
    Assert.AreEqual(1, Integer(FQuery.RowsAffected));
  end;
  Assert.AreEqual(3, Count('City LIKE ''New %'''));
  Assert.AreEqual(2, Count('City = ''Old'''));
  var Delete := TSqlFireDAC.Prepare(FQuery, TSql.DeleteFrom(C.Table).Where(C.Id = Key));
  Delete.SetValue(Key, 2);
  FQuery.ExecSQL;
  Delete.SetValue(Key, 4);
  FQuery.ExecSQL;
  Assert.AreEqual(3, Count('1 = 1'));
  Assert.AreEqual(0, Count('Id IN (2, 4)'));
end;

procedure TFireDACPreparedTests.ReusedLookup;
begin
  for var I := 1 to 4 do
    FConnection.ExecSQL('INSERT INTO Customer (Id, Name) VALUES (' + IntToStr(I) + ', ''N' + IntToStr(I) + ''')');
  var Key := TSql.Param<Integer>;
  var Stmt := TSqlFireDAC.Prepare(FQuery, TSql.SelectFrom(C.Table).Where(C.Id = Key));
  for var I in [3, 1, 4] do
  begin
    Stmt.SetValue(Key, I);
    FQuery.Open;
    Assert.AreEqual(1, FQuery.RecordCount);
    Assert.AreEqual('N' + IntToStr(I), FQuery.FieldByName('Name').AsString);
    FQuery.Close;
  end;
end;

procedure TFireDACPreparedTests.OneParamTwice;
begin
  for var I := 1 to 6 do
    FConnection.ExecSQL('INSERT INTO Customer (Id, Name) VALUES (' + IntToStr(I) + ', ''N'')');
  var Key := TSql.Param<Integer>;
  var Stmt := TSqlFireDAC.Prepare(FQuery, TSql.SelectFrom(C.Table).Where((C.Id = Key) or (C.Id > Key)));
  Stmt.SetValue(Key, 4);
  FQuery.Open;
  Assert.AreEqual(3, FQuery.RecordCount);   // 4, 5, 6
end;

procedure TFireDACPreparedTests.NullInInsertAndUpdate;
begin
  var City := TSql.Param<string>;
  var Key := TSql.Param<Integer>;
  var Insert := TSqlFireDAC.Prepare(FQuery, TSql.InsertInto(C.Table).Value(C.Id, Key).Value(C.Name, 'x').Value(C.City, City));
  Insert.SetValue(Key, 1);
  Insert.SetValue(City, 'Oslo');
  FQuery.ExecSQL;
  Insert.SetValue(Key, 2);
  Insert.SetNull(City);
  FQuery.ExecSQL;
  Assert.AreEqual(1, Count('Id = 2 AND City IS NULL'));
  var Update := TSqlFireDAC.Prepare(FQuery, TSql.Update(C.Table).SetValue(C.City, City).Where(C.Id = Key));
  Update.SetNull(City);
  Update.SetValue(Key, 1);
  FQuery.ExecSQL;
  Assert.AreEqual(2, Count('City IS NULL'));
end;

procedure TFireDACPreparedTests.NullInAComparisonRaises;
begin
  var Key := TSql.Param<Integer>;
  var Stmt := TSqlFireDAC.Prepare(FQuery, TSql.SelectFrom(C.Table).Where(C.Id = Key));
  CheckStatementRaises(procedure begin Stmt.SetNull(Key); end, 'IsNull');
end;

procedure TFireDACPreparedTests.UnknownParamRaises;
begin
  var Key := TSql.Param<Integer>;
  var Other := TSql.Param<Integer>;
  var Stmt := TSqlFireDAC.Prepare(FQuery, TSql.SelectFrom(C.Table).Where(C.Id = Key));
  CheckStatementRaises(procedure begin Stmt.SetValue(Other, 1); end, 'not part of the prepared statement');
  CheckStatementRaises(procedure begin Stmt.SetValue(C.Id, 1); end, 'not a TSql.Param');
  var Empty: TSqlPrepared;
  CheckStatementRaises(procedure begin Empty.SetValue(Key, 1); end, 'no prepared statement');
end;

procedure TFireDACPreparedTests.TooLongTextRaises;
begin
  var Name := TSql.Param<string>;
  var Stmt := TSqlFireDAC.Prepare(FQuery, TSql.InsertInto(C.Table).Value(C.Name, Name));
  CheckStatementRaises(procedure begin Stmt.SetValue(Name, StringOfChar('x', 60)); end, 'does not fit');
  Stmt.SetValue(Name, StringOfChar('x', 50));
  FQuery.ExecSQL;
  Assert.AreEqual(1, Count('1 = 1'));
end;

procedure TFireDACPreparedTests.StaleHandleRaises;
begin
  var Key := TSql.Param<Integer>;
  var First := TSqlFireDAC.Prepare(FQuery, TSql.SelectFrom(C.Table).Where(C.Id = Key));
  First.SetValue(Key, 1);
  var Other := TSql.Param<Integer>;
  var Second := TSqlFireDAC.Prepare(FQuery, TSql.DeleteFrom(C.Table).Where(C.Id = Other));
  CheckStatementRaises(procedure begin First.SetValue(Key, 2); end, 'no longer valid');
  Second.SetValue(Other, 1);
  TSqlFireDAC.Apply(FQuery, TSql.SelectFrom(C.Table).Where(C.Id = 1));
  CheckStatementRaises(procedure begin Second.SetValue(Other, 2); end, 'no longer valid');
end;

procedure TFireDACPreparedTests.UnsetPlaceholderRepeatsTheLastValueOrIsNull;
begin
  var City := TSql.Param<string>;
  var Key := TSql.Param<Integer>;
  var Stmt := TSqlFireDAC.Prepare(FQuery, TSql.InsertInto(C.Table).Value(C.Id, Key).Value(C.Name, 'x').Value(C.City, City));
  // none of the drivers can tell that a value is missing: it is the previous one, or NULL at first
  Stmt.SetValue(Key, 1);
  FQuery.ExecSQL;
  Stmt.SetValue(Key, 2);
  Stmt.SetValue(City, 'Oslo');
  FQuery.ExecSQL;
  Stmt.SetValue(Key, 3);
  FQuery.ExecSQL;
  Assert.AreEqual(1, Count('Id = 1 AND City IS NULL'));
  Assert.AreEqual(1, Count('Id = 3 AND City = ''Oslo'''));
end;

procedure TFireDACPreparedTests.PreparedQueryStaysPrepared;
begin
  var Name := TSql.Param<string>;
  var Stmt := TSqlFireDAC.Prepare(FQuery, TSql.InsertInto(C.Table).Value(C.Name, Name));
  for var I := 1 to 100 do
  begin
    Stmt.SetValue(Name, 'N' + IntToStr(I));
    FQuery.ExecSQL;
  end;
  Assert.IsTrue(FQuery.Prepared);
  Assert.AreEqual(100, Count('1 = 1'));
end;

procedure TFireDACPreparedTests.ExecSQLOfTheHandleRefusesAForgottenPlaceholder;
begin
  var Name := TSql.Param<string>;
  var City := TSql.Param<string>;
  var Insert := TSqlFireDAC.Prepare(FQuery, TSql.InsertInto(C.Table).Value(C.Name, Name).Value(C.City, City));
  Insert.SetValue(Name, 'Ann');
  Insert.SetValue(City, 'Aarhus');
  Insert.ExecSQL;
  // the second row forgets its city: it would be stored with Aarhus
  Insert.SetValue(Name, 'Bo');
  CheckStatementRaises(procedure begin Insert.ExecSQL; end, 'not set: p2');
  Assert.AreEqual(1, Count('1 = 1'), 'the row must not be stored');
  Insert.SetValue(City, 'Odense');
  Insert.ExecSQL;
  Assert.AreEqual(1, Count('Name = ''Bo'' AND City = ''Odense'''));
end;

procedure TFireDACPreparedTests.OpenOfTheHandleRunsAgainWithNewValues;
begin
  FConnection.ExecSQL('INSERT INTO Customer (Name, City) VALUES (''Ann'', ''Aarhus'')');
  FConnection.ExecSQL('INSERT INTO Customer (Name, City) VALUES (''Bo'', ''Odense'')');
  var Where := TSql.Param<string>;
  var Lookup := TSqlFireDAC.Prepare(FQuery, TSql.SelectFrom(C.Table).Where(C.City = Where));
  CheckStatementRaises(procedure begin Lookup.Open; end, 'not set: p1');
  Lookup.SetValue(Where, 'Aarhus');
  Lookup.Open;
  Assert.AreEqual('Ann', FQuery.FieldByName('Name').AsString);
  // no Close in between: Open of the handle closes the query so that the new value is used
  Lookup.SetValue(Where, 'Odense');
  Lookup.Open;
  Assert.AreEqual('Bo', FQuery.FieldByName('Name').AsString);
end;

initialization
  TDUnitX.RegisterTestFixture(TFireDACPreparedTests);

end.
