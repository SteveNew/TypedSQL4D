{*
 * Test.Ib.Statements
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TIbStatementTests — Open, Execute and InsertReturningKey through FireDAC against InterBase 3.0, 4.0 and 5.0.
 *}

unit Test.Ib.Statements;

interface

uses
  System.SysUtils, System.Classes, System.TimeSpan, FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql, TypedSql.Expressions;

type
  [Table('Customers')]
  TIbCustomer = record
    Table: TSqlTable;
    CustomerID: TSqlColumn<Integer>;
    CompanyName, City, Code, Notes, Nick: TSqlColumn<string>;
    Balance, Ratio: TSqlColumn<TSqlDecimal>;
    [Column('Balance')]
    Cash: TSqlColumn<Currency>;
    Active: TSqlColumn<Boolean>;
    Born: TSqlColumn<TDate>;
    Alarm: TSqlColumn<TTime>;
    Stamp: TSqlColumn<TDateTime>;
    Big: TSqlColumn<Int64>;
    Small: TSqlColumn<Integer>;
    Price, Weight: TSqlColumn<Double>;
  end;

  [Table('Orders')]
  TIbOrder = record
    Table: TSqlTable;
    OrderID, CustomerID: TSqlColumn<Integer>;
    Total: TSqlColumn<Currency>;
    OrderDate: TSqlColumn<TDate>;
  end;

  [Table('Order Details')]
  TIbDetail = record
    Table: TSqlTable;
    OrderID: TSqlColumn<Integer>;
    [Column('Unit Price')]
    UnitPrice: TSqlColumn<TSqlDecimal>;
  end;

  [TestFixture]
  TIbStatementTests = class
  private
    FConnection: TFDConnection;
    C: TIbCustomer;
    function Add(const AName: string): Int64;
    function Count(const ACondition: TSqlCondition): Integer;
    function Scalar(const ASql: string): string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure ReturnsTheNewKey;
    [Test] procedure ReturnsTheKeyOfAnIdentityColumn;
    [Test] procedure NoKeyColumnRaises;
    [Test] procedure AfterTriggerDoesNotChangeTheKey;
    [Test] procedure ASuppliedKeyIsKept;
    [Test] procedure ATriggerThatOverwritesRefusesTheKey;
    [Test] procedure ATableWithoutATriggerRefusesTheKey;
    [Test] procedure ParallelInsertsGetDistinctKeys;
    [Test] procedure RowsAffected;
    [Test] procedure ValuesOfEveryTypeArrive;
    [Test] procedure NullsArrive;
    [Test] procedure DecimalsKeepEveryDigit;
    [Test] procedure DateTimesWithMilliseconds;
    [Test] procedure UnicodeAndLongText;
    [Test] procedure PagingAndOrder;
    [Test] procedure SubqueriesInSelectUpdateAndDelete;
    [Test] procedure LongListsOfIntegers;
    [Test] procedure ListsPastTheServersLimit;
    [Test] procedure LongListsOfTextAndDecimals;
    [Test] procedure LongListsOfFloatingPoint;
    [Test] procedure UtcNowIsRefused;
    [Test] procedure UsesTheCallersTransaction;
    [Test] procedure ANewStatementShapeAsksNothingOfItsOwn;
  end;

implementation

uses
  System.Variants, System.DateUtils, Data.DB, TypedSql.Dialects, TypedSql.FireDAC, Test.FireDAC.Subqueries, Test.Ib.Support, Test.Support, Test.FireDAC.Monitor;

procedure TIbStatementTests.Setup;
begin
  RecreateSchema;
  FConnection := OpenFireDAC;
  C := TSqlTables.Get<TIbCustomer>;
end;

procedure TIbStatementTests.TearDown;
begin
  FConnection.Free;
end;

function TIbStatementTests.Add(const AName: string): Int64;
begin
  Result := TSqlFireDAC.InsertReturningKey(FConnection, TSql.InsertInto(C.Table).Value(C.CompanyName, AName));
end;

function TIbStatementTests.Count(const ACondition: TSqlCondition): Integer;
begin
  var Query := TSqlFireDAC.Open(FConnection, TSql.Select([TSql.CountAll.Named('Total')]).From(C.Table).Where(ACondition));
  try
    Result := Query.Fields[0].AsInteger;
  finally
    Query.Free;
  end;
end;

function TIbStatementTests.Scalar(const ASql: string): string;
begin
  Result := VarToStrDef(FConnection.ExecSQLScalar(ASql), '<null>');
end;

procedure TIbStatementTests.ReturnsTheNewKey;
begin
  Assert.AreEqual(Int64(1), Add('a'));
  Assert.AreEqual(Int64(2), Add('b'));
  var Query := TSqlFireDAC.Open(FConnection, TSql.SelectFrom(C.Table).Where(C.CustomerID = 2));
  try
    Assert.AreEqual('b', Query.FieldByName('companyname').AsString);
  finally
    Query.Free;
  end;
end;

procedure TIbStatementTests.ReturnsTheKeyOfAnIdentityColumn;
begin
  var D := TSqlTables.Get<TIbDetail>;
  var Key := TSqlFireDAC.InsertReturningKey(FConnection, TSql.InsertInto(D.Table).Value(D.UnitPrice, 9.5));
  Assert.AreEqual(Int64(1), Int64(Key));
  Assert.AreEqual('2', VarToStr(TSqlFireDAC.InsertReturningKey(FConnection, TSql.InsertInto(D.Table).Value(D.UnitPrice, 1))));
end;

procedure TIbStatementTests.NoKeyColumnRaises;
begin
  var T := TSqlTable.Create('plain');
  var Insert := TSql.InsertInto(T).Value(T.Column('value'), 1);
  var Connection := FConnection;
  CheckRaises(procedure begin TSqlFireDAC.InsertReturningKey(Connection, Insert); end, 'identity');
end;

procedure TIbStatementTests.AfterTriggerDoesNotChangeTheKey;
begin
  FConnection.ExecSQL('CREATE TABLE LOG (ID INTEGER, CUSTOMER INTEGER)');
  FConnection.ExecSQL('CREATE TRIGGER LOGS FOR CUSTOMERS ACTIVE AFTER INSERT POSITION 0 AS BEGIN ' +
    'INSERT INTO LOG (CUSTOMER) VALUES (NEW.CUSTOMERID); END');
  Assert.AreEqual(Int64(1), Add('a'));
  Assert.AreEqual(Int64(2), Add('b'));
  Assert.AreEqual('2', Scalar('SELECT COUNT(*) FROM LOG'));
end;

procedure TIbStatementTests.ASuppliedKeyIsKept;
begin
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.CustomerID, 500).Value(C.CompanyName, 'given'));
  Assert.AreEqual(1, Count(C.CustomerID = 500), 'the trigger leaves a key that is given');
  // the generator was not used: the next key is the first
  Assert.AreEqual(Int64(1), Add('next'));
end;

procedure TIbStatementTests.ATriggerThatOverwritesRefusesTheKey;
begin
  FConnection.ExecSQL('CREATE TABLE UNGUARDED (ID INTEGER NOT NULL PRIMARY KEY, NAME VARCHAR(10))');
  FConnection.ExecSQL('CREATE GENERATOR GEN_UNGUARDED');
  FConnection.ExecSQL('CREATE TRIGGER TRG_UNGUARDED FOR UNGUARDED ACTIVE BEFORE INSERT POSITION 0 AS BEGIN ' +
    'NEW.ID = GEN_ID(GEN_UNGUARDED, 1); END');
  var T := TSqlTable.Create('unguarded');
  var Connection := FConnection;
  var Insert := TSql.InsertInto(T).Value(T.Column('name'), 'x');
  CheckRaises(procedure begin TSqlFireDAC.InsertReturningKey(Connection, Insert); end, 'IS NULL');
  // a key the trigger would replace is refused too, instead of being lost
  var Given := TSql.InsertInto(T).Value(T.Column('id'), 7).Value(T.Column('name'), 'x');
  CheckRaises(procedure begin TSqlFireDAC.Execute(Connection, Given); end, 'assigned by the database');
  // leaving the key out is fine
  Assert.AreEqual(1, TSqlFireDAC.Execute(FConnection, TSql.InsertInto(T).Value(T.Column('name'), 'y')));
  Assert.AreEqual('1', Scalar('SELECT ID FROM UNGUARDED'));
end;

procedure TIbStatementTests.ATableWithoutATriggerRefusesTheKey;
begin
  FConnection.ExecSQL('CREATE TABLE BARE (ID INTEGER NOT NULL PRIMARY KEY, NAME VARCHAR(10))');
  var T := TSqlTable.Create('bare');
  var Connection := FConnection;
  var Insert := TSql.InsertInto(T).Value(T.Column('name'), 'x');
  CheckRaises(procedure begin TSqlFireDAC.InsertReturningKey(Connection, Insert); end, 'identity');
end;

procedure TIbStatementTests.ParallelInsertsGetDistinctKeys;
begin
  // a second connection draws from the same generator: no key is handed out twice
  var Other := OpenFireDAC;
  try
    var Keys := TStringList.Create;
    try
      Keys.Sorted := True;
      Keys.Duplicates := dupError;
      for var I := 1 to 20 do
      begin
        Keys.Add(IntToStr(Add('a' + IntToStr(I))));
        Keys.Add(IntToStr(TSqlFireDAC.InsertReturningKey(Other,
          TSql.InsertInto(C.Table).Value(C.CompanyName, 'b' + IntToStr(I)))));
      end;
      Assert.AreEqual(40, Keys.Count);
    finally
      Keys.Free;
    end;
  finally
    Other.Free;
  end;
end;

procedure TIbStatementTests.RowsAffected;
begin
  Add('a');
  Add('b');
  Assert.AreEqual(1, TSqlFireDAC.Execute(FConnection, TSql.Update(C.Table).SetValue(C.City, 'x').Where(C.CustomerID = 1)));
  Assert.AreEqual(0, TSqlFireDAC.Execute(FConnection, TSql.Update(C.Table).SetValue(C.City, 'x').Where(C.CustomerID = 99)));
  Assert.AreEqual(2, TSqlFireDAC.Execute(FConnection, TSql.DeleteFrom(C.Table).AllRows));
end;

procedure TIbStatementTests.ValuesOfEveryTypeArrive;
begin
  var Born: TDate := EncodeDate(1980, 5, 17);
  var Alarm: TTime := EncodeTime(14, 30, 15, 0);
  var Price: Double := 1.5;
  var Small := 123;
  var Weight: Double := 0.1;
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table)
    .Value(C.CompanyName, 'Ærø ☺').Value(C.City, 'Aarhus  ').Value(C.Code, 'ab')
    .Value(C.Born, Born).Value(C.Alarm, Alarm).Value(C.Active, True)
    .Value(C.Big, 9000000000).Value(C.Small, Small).Value(C.Price, Price).Value(C.Weight, Weight));
  Assert.AreEqual(1, Count((C.CompanyName = 'Ærø ☺') and (C.City = 'Aarhus  ') and (C.Code = 'ab') and
    (C.Born = Born) and (C.Alarm = Alarm) and (C.Active = True) and
    (C.Big = 9000000000) and (C.Small = Small) and (C.Price = Price) and (C.Weight = Weight)));
  Assert.AreEqual('1', Scalar('SELECT COUNT(*) FROM CUSTOMERS WHERE BORN = ''1980-05-17'' AND ALARM = ''14:30:15'' ' +
    'AND BIG = 9000000000'));
  // char(10) is blank-padded by the database
  Assert.AreEqual(1, Count(C.Code = 'ab'));
end;

procedure TIbStatementTests.NullsArrive;
begin
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.CompanyName, 'n').ValueNull(C.City)
    .ValueNull(C.Notes).ValueNull(C.Stamp).ValueNull(C.Born).ValueNull(C.Balance)
    .ValueNull(C.Active).ValueNull(C.Big));
  Assert.AreEqual(1, Count((C.CompanyName = 'n') and C.City.IsNull and C.Notes.IsNull and C.Stamp.IsNull and
    C.Balance.IsNull and C.Active.IsNull));
end;

procedure TIbStatementTests.DecimalsKeepEveryDigit;
begin
  var Small: Double := 1.2345;
  var Whole: Int64 := 1234567;
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.CompanyName, 'a').Value(C.Balance, Small)
    .Value(C.Ratio, Whole));
  Assert.AreEqual('1.2345', Scalar('SELECT CAST(BALANCE AS VARCHAR(30)) FROM CUSTOMERS'));
  Assert.AreEqual('1234567.00', Scalar('SELECT CAST(RATIO AS VARCHAR(30)) FROM CUSTOMERS'));
  Assert.AreEqual(1, Count((C.Balance = Small) and (C.Ratio = Whole)));
end;

procedure TIbStatementTests.DateTimesWithMilliseconds;
begin
  var Moment: TDateTime := EncodeDate(2026, 12, 3) + EncodeTime(14, 30, 15, 127);
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.CompanyName, 'a').Value(C.Stamp, Moment));
  Assert.IsTrue(Scalar('SELECT CAST(STAMP AS VARCHAR(30)) FROM CUSTOMERS').StartsWith('2026-12-03 14:30:15.127'));
  Assert.AreEqual(1, Count(C.Stamp = Moment), 'equality');
  Assert.AreEqual(1, Count(C.Stamp.IsIn([Moment])), 'IsIn');
  Assert.AreEqual(1, Count(C.Stamp.Between(Moment, Moment)), 'Between');
end;

procedure TIbStatementTests.UnicodeAndLongText;
begin
  var Notes := StringOfChar('x', 20000) + 'Æbler' + #$D83D#$DE00;
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.CompanyName, 'a').Value(C.Notes, Notes));
  var Query := TSqlFireDAC.Open(FConnection, TSql.SelectFrom(C.Table).Where(C.CompanyName = 'a'));
  try
    Assert.AreEqual(Notes, Query.FieldByName('NOTES').AsString);
  finally
    Query.Free;
  end;
  Assert.AreEqual(1, Count(C.Notes.Contains('Æbler')));
end;

procedure TIbStatementTests.SubqueriesInSelectUpdateAndDelete;
begin
  CheckSubqueries(FConnection, TSqlTables.Get<TIbCustomer>.Table, 'CustomerID', 'CompanyName',
    TSqlTables.Get<TIbOrder>.Table, 'CustomerID', 'Total');
end;

procedure TIbStatementTests.PagingAndOrder;
begin
  for var I := 1 to 10 do
    Add(Format('n%.2d', [I]));
  var Query := TSqlFireDAC.Open(FConnection, TSql.SelectFrom(C.Table).OrderBy(C.CompanyName).Skip(3).Take(2));
  try
    Assert.AreEqual('n04', Query.FieldByName('COMPANYNAME').AsString);
    Query.Next;
    Assert.AreEqual('n05', Query.FieldByName('COMPANYNAME').AsString);
    Query.Next;
    Assert.IsTrue(Query.Eof);
  finally
    Query.Free;
  end;
end;

procedure TIbStatementTests.LongListsOfIntegers;
begin
  for var I := 1 to 20 do
    Add('c' + IntToStr(I));
  var Wanted: TArray<Integer>;
  SetLength(Wanted, 998);
  for var I := 0 to High(Wanted) do
    Wanted[I] := 10 + I;
  // as many as the dialect puts in one list
  Assert.AreEqual(11, Count(C.CustomerID.IsIn(Wanted)));
  Assert.AreEqual(9, Count(not C.CustomerID.IsIn(Wanted)));
end;

procedure TIbStatementTests.ListsPastTheServersLimit;
begin
  for var I := 1 to 20 do
    Add('c' + IntToStr(I));
  // InterBase 15 ignores most of the parameters of a statement that has more than about 1055 of them, and
  // says nothing: the library refuses more than 1000
  var Wanted: TArray<Integer>;
  SetLength(Wanted, 1001);
  for var I := 0 to High(Wanted) do
    Wanted[I] := 10 + I;
  var Connection := FConnection;
  var Columns := C;
  CheckRaises(procedure
    begin
      TSqlFireDAC.Open(Connection, TSql.SelectFrom(Columns.Table).Where(Columns.CustomerID.IsIn(Wanted))).Free;
    end, 'allows 1000');
  // and what is allowed is read in full: the values that match are in the middle of the list, where the
  // server would have ignored them in a longer one
  SetLength(Wanted, 998);
  for var I := 0 to High(Wanted) do
    Wanted[I] := 5000 + I;
  for var I := 0 to 10 do
    Wanted[500 + I] := 10 + I;
  Assert.AreEqual(11, Count(C.CustomerID.IsIn(Wanted)));
  Assert.AreEqual(9, Count(not C.CustomerID.IsIn(Wanted)));
  Assert.AreEqual(1, Count(C.CustomerID.IsIn(Wanted) and (C.CustomerID = 20)));
  Assert.AreEqual(12, Count(C.CustomerID.IsIn(Wanted) or (C.CustomerID = 1)));
end;

procedure TIbStatementTests.LongListsOfTextAndDecimals;
begin
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.CompanyName, 'Æbler "x" \y').Value(C.Balance, 12.5));
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.CompanyName, 'b').Value(C.Balance, 3));
  var Names: TArray<string>;
  SetLength(Names, 350);
  for var I := 0 to High(Names) do
    Names[I] := 'none' + IntToStr(I);
  Names[349] := 'Æbler "x" \y';
  Assert.AreEqual(1, Count(C.CompanyName.IsIn(Names)));
  var Amounts: TArray<TSqlDecimal>;
  SetLength(Amounts, 300);
  for var I := 0 to High(Amounts) do
    Amounts[I] := 1000 + I;
  Amounts[0] := 12.5;
  Assert.AreEqual(1, Count(C.Balance.IsIn(Amounts)));
end;

procedure TIbStatementTests.LongListsOfFloatingPoint;
begin
  var Tenth: Double := 0.1;
  var Third: Double := 1;
  Third := Third / 3;
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.CompanyName, 'a').Value(C.Weight, Tenth));
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.CompanyName, 'b').Value(C.Weight, Third));
  var Wanted: TArray<Double>;
  SetLength(Wanted, 700);
  for var I := 0 to High(Wanted) do
    Wanted[I] := 1000 + I;
  Wanted[3] := Tenth;
  Wanted[4] := Third;
  Assert.AreEqual(2, Count(C.Weight.IsIn(Wanted)), 'every digit of a double survives the list');
end;

procedure TIbStatementTests.UtcNowIsRefused;
begin
  var Connection := FConnection;
  var Columns := C;
  CheckRaises(procedure
    begin
      TSqlFireDAC.Execute(Connection, TSql.InsertInto(Columns.Table).Value(Columns.CompanyName, 'a')
        .Value(Columns.Stamp, TSql.UtcNow));
    end, 'pass the time as a parameter');
end;

procedure TIbStatementTests.UsesTheCallersTransaction;
begin
  FConnection.StartTransaction;
  Add('rolled back');
  FConnection.Rollback;
  Assert.AreEqual(0, Count(C.CompanyName = 'rolled back'));
  FConnection.StartTransaction;
  Add('kept');
  FConnection.Commit;
  Assert.AreEqual(1, Count(C.CompanyName = 'kept'));
end;

procedure TIbStatementTests.ANewStatementShapeAsksNothingOfItsOwn;
begin
  var Recorder := TStatementRecorder.Create;
  var Query := TFDQuery.Create(nil);
  try
    Recorder.Watch(FConnection);
    FConnection.ExecSQLScalar('SELECT 12345 FROM RDB$DATABASE');
    Assert.IsTrue(Recorder.Saw('SELECT 12345'), 'the monitor records commands');
    Query.Connection := FConnection;
    TSqlFireDAC.Apply(Query, TSql.SelectFrom(C.Table).Where(C.CustomerID = 1));   // reads the table once
    Recorder.Clear;
    // another shape of statement, which has to be rendered again
    TSqlFireDAC.Apply(Query, TSql.SelectFrom(C.Table).Where(C.CompanyName = 'x').OrderBy(C.City));
    Assert.IsFalse(Recorder.Saw('RDB$'), 'system tables');
  finally
    Query.Free;
    Recorder.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TIbStatementTests);

end.
