{*
 * Test.Pg.Prepared
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TPgPreparedTests — prepared statements (TSqlFireDAC.Prepare) against PostgreSQL.
 *}

unit Test.Pg.Prepared;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql, TypedSql.Expressions, Test.Pg.Statements;

type
  [TestFixture]
  TPgPreparedTests = class
  private
    FConnection: TFDConnection;
    FQuery: TFDQuery;
    C: TPgCustomer;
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
  System.Variants, Data.DB, TypedSql.FireDAC, Test.Pg.Support;

function Stamp: TDateTime;
begin
  Result := EncodeDate(2026, 1, 15) + EncodeTime(8, 30, 15, 127);
end;

function RowGuid(I: Integer): TGUID;
begin
  Result := StringToGUID(Format('{00000000-0000-0000-0000-%.12d}', [I]));
end;

procedure TPgPreparedTests.Setup;
begin
  RecreateSchema;
  FConnection := OpenFireDAC;
  FQuery := TFDQuery.Create(nil);
  FQuery.Connection := FConnection;
  C := TSqlTables.Get<TPgCustomer>('c');
end;

procedure TPgPreparedTests.TearDown;
begin
  FQuery.Free;
  FConnection.Free;
end;

function TPgPreparedTests.Scalar(const ASql: string): string;
begin
  Result := VarToStrDef(FConnection.ExecSQLScalar(ASql), '<null>');
end;

procedure TPgPreparedTests.BulkInsertEqualsApply;
begin
  var Name := TSql.Param<string>;
  var Created := TSql.Param<TDateTime>;
  var Stamp3 := TSql.Param<TDateTime>;
  var Born := TSql.Param<TDate>;
  var Alarm := TSql.Param<TTime>;
  var Active := TSql.Param<Boolean>;
  var Uid := TSql.Param<TGUID>;
  var Big := TSql.Param<Int64>;
  var Weight := TSql.Param<Double>;
  var Stmt := TSqlFireDAC.Prepare(FQuery, TSql.InsertInto(C.Table).Value(C.CompanyName, Name).Value(C.Created, Created)
    .Value(C.Stamp, Stamp3).Value(C.Born, Born).Value(C.Alarm, Alarm).Value(C.Active, Active).Value(C.Uid, Uid)
    .Value(C.Big, Big).Value(C.Weight, Weight).Value(C.Code, 'P'));
  for var I := 1 to 100 do
  begin
    Stmt.SetValue(Name, 'Name ' + IntToStr(I));
    Stmt.SetValue(Created, Stamp + I);
    Stmt.SetValue(Stamp3, Stamp + I);
    Stmt.SetValue(Born, EncodeDate(1990, 1, 1) + I);
    Stmt.SetValue(Alarm, EncodeTime(I mod 24, I mod 60, 7, 0));
    Stmt.SetValue(Active, Odd(I));
    Stmt.SetValue(Uid, RowGuid(I));
    Stmt.SetValue(Big, Int64(5000000000) + I);
    Stmt.SetValue(Weight, I / 8);
    FQuery.ExecSQL;
  end;
  for var I := 1 to 100 do
  begin
    var Weight8: Double := I / 8;
    TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.CompanyName, 'Name ' + IntToStr(I))
      .Value(C.Created, Stamp + I).Value(C.Stamp, Stamp + I).Value(C.Born, EncodeDate(1990, 1, 1) + I)
      .Value(C.Alarm, EncodeTime(I mod 24, I mod 60, 7, 0)).Value(C.Active, Odd(I)).Value(C.Uid, RowGuid(I))
      .Value(C.Big, Int64(5000000000) + I).Value(C.Weight, Weight8).Value(C.Code, 'A'));
  end;
  Assert.AreEqual('100', Scalar('SELECT COUNT(*) FROM customers WHERE code = ''P'''));
  Assert.AreEqual('100', Scalar('SELECT COUNT(*) FROM customers p JOIN customers a ON a.companyname = p.companyname AND ' +
    'a.created = p.created AND a.stamp = p.stamp AND a.born = p.born AND a.alarm = p.alarm AND a.active = p.active AND ' +
    'a.uid = p.uid AND a.big = p.big AND a.weight = p.weight WHERE p.code = ''P'' AND a.code = ''A'''));
end;

procedure TPgPreparedTests.DecimalsEqualApply;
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
  Assert.AreEqual('5', Scalar('SELECT COUNT(*) FROM customers p JOIN customers a ON a.balance = p.balance AND ' +
    'a.companyname = ''a'' || substr(p.companyname, 2) WHERE p.companyname LIKE ''p%'''));
end;

procedure TPgPreparedTests.UpdateByKeyAndLookup;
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
  Assert.AreEqual('2', Scalar('SELECT COUNT(*) FROM customers WHERE city LIKE ''New %'''));
  var Lookup := TSqlFireDAC.Prepare(FQuery, TSql.SelectFrom(C.Table).Where(C.CustomerID = Key));
  for var I := 1 to 3 do
  begin
    Lookup.SetValue(Key, I);
    FQuery.Close;
    FQuery.Open;
    Assert.AreEqual('N' + IntToStr(I), FQuery.FieldByName('companyname').AsString);
  end;
  var Delete := TSqlFireDAC.Prepare(FQuery, TSql.DeleteFrom(C.Table).Where(C.CustomerID = Key));
  Delete.SetValue(Key, 1);
  FQuery.ExecSQL;
  Assert.AreEqual('2', Scalar('SELECT COUNT(*) FROM customers'));
end;

procedure TPgPreparedTests.NullHandling;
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
  Assert.AreEqual('1', Scalar('SELECT COUNT(*) FROM customers WHERE companyname = ''b'' AND city IS NULL AND born IS NULL'));
  Assert.AreEqual('1', Scalar('SELECT COUNT(*) FROM customers WHERE companyname = ''a'' AND city = ''x'' AND born IS NOT NULL'));
end;

procedure TPgPreparedTests.LongTextAndUnicode;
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
  Assert.AreEqual('20005', Scalar('SELECT length(notes) FROM customers WHERE companyname = ''Ærø ☺'''));
  Assert.AreEqual('1', Scalar('SELECT length(notes) FROM customers WHERE companyname = ''short'''));
end;

initialization
  TDUnitX.RegisterTestFixture(TPgPreparedTests);

end.
