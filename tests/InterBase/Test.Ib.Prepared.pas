{*
 * Test.Ib.Prepared
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TIbPreparedTests — TSql.Param and TSqlFireDAC.Prepare against InterBase: the same rows as Apply writes.
 *}

unit Test.Ib.Prepared;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql, TypedSql.Expressions, Test.Ib.Statements;

type
  [TestFixture]
  TIbPreparedTests = class
  private
    FConnection: TFDConnection;
    FQuery: TFDQuery;
    C: TIbCustomer;
    function Scalar(const ASql: string): string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure BulkInsertEqualsApply;
    [Test] procedure DecimalsEqualApply;
    [Test] procedure UpdateByKeyAndLookup;
    [Test] procedure NullHandling;
    [Test] procedure LongTextAndUnicode;
  end;

implementation

uses
  System.Variants, Data.DB, TypedSql.FireDAC, Test.Ib.Support;

function Moment: TDateTime;
begin
  Result := EncodeDate(2026, 1, 15) + EncodeTime(8, 30, 15, 127);
end;

procedure TIbPreparedTests.Setup;
begin
  RecreateSchema;
  FConnection := OpenFireDAC;
  FQuery := TFDQuery.Create(nil);
  FQuery.Connection := FConnection;
  C := TSqlTables.Get<TIbCustomer>('C');
end;

procedure TIbPreparedTests.TearDown;
begin
  FQuery.Free;
  FConnection.Free;
end;

function TIbPreparedTests.Scalar(const ASql: string): string;
begin
  Result := VarToStrDef(FConnection.ExecSQLScalar(ASql), '<null>');
end;

procedure TIbPreparedTests.BulkInsertEqualsApply;
begin
  var Name := TSql.Param<string>;
  var Stamp := TSql.Param<TDateTime>;
  var Born := TSql.Param<TDate>;
  var Alarm := TSql.Param<TTime>;
  var Active := TSql.Param<Boolean>;
  var Big := TSql.Param<Int64>;
  var Weight := TSql.Param<Double>;
  var Stmt := TSqlFireDAC.Prepare(FQuery, TSql.InsertInto(C.Table).Value(C.CompanyName, Name).Value(C.Stamp, Stamp)
    .Value(C.Born, Born).Value(C.Alarm, Alarm).Value(C.Active, Active).Value(C.Big, Big).Value(C.Weight, Weight)
    .Value(C.Code, 'P'));
  for var I := 1 to 100 do
  begin
    Stmt.SetValue(Name, 'Name ' + IntToStr(I));
    Stmt.SetValue(Stamp, Moment + I);
    Stmt.SetValue(Born, EncodeDate(1990, 1, 1) + I);
    Stmt.SetValue(Alarm, EncodeTime(I mod 24, I mod 60, 7, 0));
    Stmt.SetValue(Active, Odd(I));
    Stmt.SetValue(Big, Int64(5000000000) + I);
    Stmt.SetValue(Weight, I / 8);
    FQuery.ExecSQL;
  end;
  for var I := 1 to 100 do
  begin
    var Weight8: Double := I / 8;
    TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.CompanyName, 'Name ' + IntToStr(I))
      .Value(C.Stamp, Moment + I).Value(C.Born, EncodeDate(1990, 1, 1) + I)
      .Value(C.Alarm, EncodeTime(I mod 24, I mod 60, 7, 0)).Value(C.Active, Odd(I))
      .Value(C.Big, Int64(5000000000) + I).Value(C.Weight, Weight8).Value(C.Code, 'A'));
  end;
  Assert.AreEqual('100', Scalar('SELECT COUNT(*) FROM CUSTOMERS WHERE CODE = ''P'''));
  Assert.AreEqual('100', Scalar('SELECT COUNT(*) FROM CUSTOMERS P JOIN CUSTOMERS A ON A.COMPANYNAME = P.COMPANYNAME AND ' +
    'A.STAMP = P.STAMP AND A.BORN = P.BORN AND A.ALARM = P.ALARM AND A."ACTIVE" = P."ACTIVE" AND ' +
    'A.BIG = P.BIG AND A.WEIGHT = P.WEIGHT WHERE P.CODE = ''P'' AND A.CODE = ''A'''));
end;

procedure TIbPreparedTests.DecimalsEqualApply;
begin
  var Amount := TSql.Param<Currency>;
  var Name := TSql.Param<string>;
  var Stmt := TSqlFireDAC.Prepare(FQuery, TSql.InsertInto(C.Table).Value(C.CompanyName, Name).Value(C.Cash, Amount));
  var Values: TArray<Currency> := [12.3456, 0.0001, 99999999.9999, -5.5, 3];
  for var I := 0 to High(Values) do
  begin
    Stmt.SetValue(Name, 'p' + IntToStr(I));
    Stmt.SetValue(Amount, Values[I]);
    FQuery.ExecSQL;
    TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.CompanyName, 'a' + IntToStr(I)).Value(C.Cash, Values[I]));
  end;
  // each row inserted through the prepared statement is followed by the same one through Apply
  Assert.AreEqual('5', Scalar('SELECT COUNT(*) FROM CUSTOMERS P JOIN CUSTOMERS A ON A.BALANCE = P.BALANCE AND ' +
    'A.CUSTOMERID = P.CUSTOMERID + 1 WHERE P.COMPANYNAME LIKE ''p%'' AND A.COMPANYNAME LIKE ''a%'''));
end;

procedure TIbPreparedTests.UpdateByKeyAndLookup;
begin
  for var I := 1 to 3 do
    TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.CompanyName, 'N' + IntToStr(I)).Value(C.City, 'Old'));
  var City := TSql.Param<string>;
  var Key := TSql.Param<Integer>;
  var Update := TSqlFireDAC.Prepare(FQuery, TSql.Update(C.Table).SetValue(C.City, City).Where(C.CustomerID = Key));
  for var I := 1 to 2 do
  begin
    Update.SetValue(City, 'New ' + IntToStr(I));
    Update.SetValue(Key, I);
    FQuery.ExecSQL;
  end;
  Assert.AreEqual('2', Scalar('SELECT COUNT(*) FROM CUSTOMERS WHERE CITY LIKE ''New %'''));
  var Lookup := TSqlFireDAC.Prepare(FQuery, TSql.SelectFrom(C.Table).Where(C.CustomerID = Key));
  for var I := 1 to 3 do
  begin
    Lookup.SetValue(Key, I);
    FQuery.Close;
    FQuery.Open;
    Assert.AreEqual('N' + IntToStr(I), FQuery.FieldByName('COMPANYNAME').AsString);
  end;
  var Delete := TSqlFireDAC.Prepare(FQuery, TSql.DeleteFrom(C.Table).Where(C.CustomerID = Key));
  Delete.SetValue(Key, 1);
  FQuery.ExecSQL;
  Assert.AreEqual('2', Scalar('SELECT COUNT(*) FROM CUSTOMERS'));
end;

procedure TIbPreparedTests.NullHandling;
begin
  var Name := TSql.Param<string>;
  var City := TSql.Param<string>;
  var Born := TSql.Param<TDate>;
  var Stmt := TSqlFireDAC.Prepare(FQuery, TSql.InsertInto(C.Table).Value(C.CompanyName, Name).Value(C.City, City).Value(C.Born, Born));
  Stmt.SetValue(Name, 'a');
  Stmt.SetValue(City, 'x');
  Stmt.SetValue(Born, EncodeDate(2000, 1, 1));
  FQuery.ExecSQL;
  Stmt.SetValue(Name, 'b');
  Stmt.SetNull(City);
  Stmt.SetNull(Born);
  FQuery.ExecSQL;
  Assert.AreEqual('1', Scalar('SELECT COUNT(*) FROM CUSTOMERS WHERE COMPANYNAME = ''b'' AND CITY IS NULL AND BORN IS NULL'));
  Assert.AreEqual('1', Scalar('SELECT COUNT(*) FROM CUSTOMERS WHERE COMPANYNAME = ''a'' AND CITY = ''x'' AND BORN IS NOT NULL'));
end;

procedure TIbPreparedTests.LongTextAndUnicode;
begin
  var Notes := TSql.Param<string>;
  var Name := TSql.Param<string>;
  var Stmt := TSqlFireDAC.Prepare(FQuery, TSql.InsertInto(C.Table).Value(C.CompanyName, Name).Value(C.Notes, Notes));
  Stmt.SetValue(Name, 'Ærø ☺');
  Stmt.SetValue(Notes, StringOfChar('x', 20000) + 'Æbler');
  FQuery.ExecSQL;
  Stmt.SetValue(Name, 'short');
  Stmt.SetValue(Notes, 'y');
  FQuery.ExecSQL;
  Assert.AreEqual(20005, Length(Scalar('SELECT NOTES FROM CUSTOMERS WHERE COMPANYNAME = ''Ærø ☺''')));
  Assert.AreEqual('y', Scalar('SELECT NOTES FROM CUSTOMERS WHERE COMPANYNAME = ''short'''));
end;

initialization
  TDUnitX.RegisterTestFixture(TIbPreparedTests);

end.
