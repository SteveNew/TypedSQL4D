{*
 * Test.Pg.Statements
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TPgStatementTests — Open, Execute and InsertReturningKey through FireDAC against PostgreSQL.
 *}

unit Test.Pg.Statements;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql, TypedSql.Expressions;

type
  [Table('Customers')]
  TPgCustomer = record
    Table: TSqlTable;
    CustomerID: TSqlColumn<Integer>;
    CompanyName, City, Code, Notes, Nick: TSqlColumn<string>;
    Balance, Ratio: TSqlColumn<TSqlDecimal>;
    [Column('Balance')]
    Cash: TSqlColumn<Currency>;
    Active: TSqlColumn<Boolean>;
    Born: TSqlColumn<TDate>;
    Alarm: TSqlColumn<TTime>;
    Created, Stamp: TSqlColumn<TDateTime>;
    [Column('Zone')]
    Zoned: TSqlColumn<TDateTime>;
    Uid: TSqlColumn<TGUID>;
    Big: TSqlColumn<Int64>;
    Small: TSqlColumn<Integer>;
    Price, Weight: TSqlColumn<Double>;
  end;

  [Table('Orders')]
  TPgOrder = record
    Table: TSqlTable;
    OrderID, CustomerID: TSqlColumn<Integer>;
    Total: TSqlColumn<Currency>;
    OrderDate: TSqlColumn<TDate>;
  end;

  [Table('Order Details')]
  TPgDetail = record
    Table: TSqlTable;
    OrderID: TSqlColumn<Integer>;
    [Column('Unit Price')]
    UnitPrice: TSqlColumn<TSqlDecimal>;
  end;

  [TestFixture]
  TPgStatementTests = class
  private
    FConnection: TFDConnection;
    C: TPgCustomer;
    function Add(const AName: string): Int64;
    function Count(const ACondition: TSqlCondition): Integer;
    function Scalar(const ASql: string): string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure ReturnsTheNewKey;
    [Test] procedure ReturnsTheKeyOfAnIdentityColumn;
    [Test] procedure NoKeyColumnRaises;
    [Test] procedure CancelledInsertRaises;
    [Test] procedure AfterTriggerDoesNotChangeTheKey;
    [Test] procedure RowsAffected;
    [Test] procedure ValuesOfEveryTypeArrive;
    [Test] procedure NullsArrive;
    [Test] procedure DecimalsKeepEveryDigit;
    [Test] procedure DateTimesWithMilliseconds;
    [Test] procedure TimestampWithZoneIsUtc;
    [Test] procedure UnicodeAndLongText;
    [Test] procedure PagingAndOrder;
    [Test] procedure SubqueriesInSelectUpdateAndDelete;
    [Test] procedure LongListsOfIntegers;
    [Test] procedure LongListsOfTextAndDecimals;
    [Test] procedure LongListsOfTimesAndGuids;
    [Test] procedure LongListsOfFloatingPoint;
    [Test] procedure UsesTheCallersTransaction;
    [Test] procedure ANewStatementShapeAsksNothingOfItsOwn;
  end;

implementation

uses
  System.Variants, Data.DB, TypedSql.Dialects, TypedSql.FireDAC, Test.FireDAC.Subqueries, Test.Pg.Support, Test.Support, Test.FireDAC.Monitor;

procedure TPgStatementTests.Setup;
begin
  RecreateSchema;
  FConnection := OpenFireDAC;
  C := TSqlTables.Get<TPgCustomer>;
end;

procedure TPgStatementTests.TearDown;
begin
  FConnection.Free;
end;

function TPgStatementTests.Add(const AName: string): Int64;
begin
  Result := TSqlFireDAC.InsertReturningKey(FConnection, TSql.InsertInto(C.Table).Value(C.CompanyName, AName));
end;

function TPgStatementTests.Count(const ACondition: TSqlCondition): Integer;
begin
  var Query := TSqlFireDAC.Open(FConnection, TSql.Select([TSql.CountAll.Named('Total')]).From(C.Table).Where(ACondition));
  try
    Result := Query.Fields[0].AsInteger;
  finally
    Query.Free;
  end;
end;

function TPgStatementTests.Scalar(const ASql: string): string;
begin
  Result := VarToStrDef(FConnection.ExecSQLScalar(ASql), '<null>');
end;

procedure TPgStatementTests.ReturnsTheNewKey;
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

procedure TPgStatementTests.ReturnsTheKeyOfAnIdentityColumn;
begin
  var D := TSqlTables.Get<TPgDetail>;
  var Key := TSqlFireDAC.InsertReturningKey(FConnection, TSql.InsertInto(D.Table).Value(D.UnitPrice, 9.5));
  Assert.AreEqual(Int64(1), Int64(Key));
  Assert.AreEqual('2', VarToStr(TSqlFireDAC.InsertReturningKey(FConnection, TSql.InsertInto(D.Table).Value(D.UnitPrice, 1))));
end;

procedure TPgStatementTests.NoKeyColumnRaises;
begin
  var T := TSqlTable.Create('plain');
  var Insert := TSql.InsertInto(T).Value(T.Column('value'), 1);
  var Connection := FConnection;
  CheckRaises(procedure begin TSqlFireDAC.InsertReturningKey(Connection, Insert); end, 'identity');
end;

procedure TPgStatementTests.CancelledInsertRaises;
begin
  Add('first');
  FConnection.ExecSQL('CREATE FUNCTION swallow() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RETURN NULL; END $$');
  FConnection.ExecSQL('CREATE TRIGGER swallowed BEFORE INSERT ON customers FOR EACH ROW EXECUTE FUNCTION swallow()');
  var Insert := TSql.InsertInto(C.Table).Value(C.CompanyName, 'lost');
  var Connection := FConnection;
  // PostgreSQL's wording must not talk about SQL Server's INSTEAD OF triggers
  var Message := '';
  try
    TSqlFireDAC.InsertReturningKey(Connection, Insert);
  except
    on E: ETypedSqlError do
      Message := E.Message;
  end;
  Assert.IsTrue(Message.StartsWith('No new key'), Message);
  Assert.IsFalse(Message.Contains('INSTEAD OF'), Message);
  Assert.AreEqual(1, Count(C.CustomerID > 0));
end;

procedure TPgStatementTests.AfterTriggerDoesNotChangeTheKey;
begin
  FConnection.ExecSQL('CREATE TABLE log (id integer GENERATED ALWAYS AS IDENTITY (START WITH 1000), customer integer)');
  FConnection.ExecSQL('CREATE FUNCTION logged() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN ' +
    'INSERT INTO log (customer) VALUES (NEW.customerid); RETURN NEW; END $$');
  FConnection.ExecSQL('CREATE TRIGGER logs AFTER INSERT ON customers FOR EACH ROW EXECUTE FUNCTION logged()');
  Assert.AreEqual(Int64(1), Add('a'));
  Assert.AreEqual(Int64(2), Add('b'));
  Assert.AreEqual('2', Scalar('SELECT COUNT(*) FROM log'));
end;

procedure TPgStatementTests.RowsAffected;
begin
  Add('a');
  Add('b');
  Assert.AreEqual(1, TSqlFireDAC.Execute(FConnection, TSql.Update(C.Table).SetValue(C.City, 'x').Where(C.CustomerID = 1)));
  Assert.AreEqual(0, TSqlFireDAC.Execute(FConnection, TSql.Update(C.Table).SetValue(C.City, 'x').Where(C.CustomerID = 99)));
  Assert.AreEqual(2, TSqlFireDAC.Execute(FConnection, TSql.DeleteFrom(C.Table).AllRows));
end;

procedure TPgStatementTests.ValuesOfEveryTypeArrive;
begin
  var Born: TDate := EncodeDate(1980, 5, 17);
  var Alarm: TTime := EncodeTime(14, 30, 15, 0);
  var Guid := TGUID.Create('{11111111-2222-3333-4444-555555555555}');
  var Price: Double := 1.5;
  var Small := 123;
  var Weight: Double := 0.1;
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table)
    .Value(C.CompanyName, 'Ærø ☺').Value(C.City, 'Aarhus  ').Value(C.Code, 'ab')
    .Value(C.Born, Born).Value(C.Alarm, Alarm).Value(C.Active, True).Value(C.Uid, Guid)
    .Value(C.Big, 9000000000).Value(C.Small, Small).Value(C.Price, Price).Value(C.Weight, Weight));
  Assert.AreEqual(1, Count((C.CompanyName = 'Ærø ☺') and (C.City = 'Aarhus  ') and (C.Code = 'ab') and
    (C.Born = Born) and (C.Alarm = Alarm) and (C.Active = True) and (C.Uid = Guid) and
    (C.Big = 9000000000) and (C.Small = Small) and (C.Price = Price) and (C.Weight = Weight)));
  Assert.AreEqual('1', Scalar('SELECT COUNT(*) FROM customers WHERE born = ''1980-05-17'' AND alarm = ''14:30:15'' ' +
    'AND uid = ''11111111-2222-3333-4444-555555555555'' AND big = 9000000000'));
  // char(10) is blank-padded by the database
  Assert.AreEqual(1, Count(C.Code = 'ab'));
end;

procedure TPgStatementTests.NullsArrive;
begin
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.CompanyName, 'n').ValueNull(C.City)
    .ValueNull(C.Notes).ValueNull(C.Created).ValueNull(C.Born).ValueNull(C.Uid).ValueNull(C.Balance)
    .ValueNull(C.Active).ValueNull(C.Big));
  Assert.AreEqual(1, Count((C.CompanyName = 'n') and C.City.IsNull and C.Notes.IsNull and C.Created.IsNull and
    C.Uid.IsNull and C.Balance.IsNull and C.Active.IsNull));
end;

procedure TPgStatementTests.DecimalsKeepEveryDigit;
begin
  var Small: Double := 1.2345;
  var Whole: Int64 := 9007199254740993;
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.CompanyName, 'a').Value(C.Balance, Small)
    .Value(C.Ratio, Whole));
  Assert.AreEqual('1.2345', Scalar('SELECT balance::text FROM customers'));
  Assert.AreEqual('9007199254740993', Scalar('SELECT ratio::text FROM customers'));
  Assert.AreEqual(1, Count((C.Balance = Small) and (C.Ratio = Whole)));
end;

procedure TPgStatementTests.DateTimesWithMilliseconds;
begin
  var Moment: TDateTime := EncodeDate(2026, 12, 3) + EncodeTime(14, 30, 15, 127);
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.CompanyName, 'a').Value(C.Created, Moment)
    .Value(C.Stamp, Moment));
  Assert.AreEqual('2026-12-03 14:30:15.127', Scalar('SELECT created::text FROM customers'));
  Assert.AreEqual('2026-12-03 14:30:15.127', Scalar('SELECT stamp::text FROM customers'));
  Assert.AreEqual(1, Count(C.Created = Moment), 'timestamp(3)');
  Assert.AreEqual(1, Count(C.Stamp = Moment), 'timestamp');
  Assert.AreEqual(1, Count(C.Created.IsIn([Moment])), 'IsIn');
  Assert.AreEqual(1, Count(C.Created.Between(Moment, Moment)), 'Between');
end;

procedure TPgStatementTests.TimestampWithZoneIsUtc;
begin
  var Moment: TDateTime := EncodeDate(2026, 7, 3) + EncodeTime(14, 30, 15, 127);
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.CompanyName, 'a').Value(C.Zoned, Moment));
  // stored as the UTC moment that was given, whatever the server's own zone
  Assert.AreEqual('2026-07-03 14:30:15.127', Scalar('SELECT to_char(zone AT TIME ZONE ''UTC'', ' +
    '''YYYY-MM-DD HH24:MI:SS.MS'') FROM customers'));
  Assert.AreEqual(1, Count(C.Zoned = Moment), 'equality');
  Assert.AreEqual(1, Count(C.Zoned.IsIn([Moment])), 'IsIn');
  Assert.AreEqual(1, Count(C.Zoned.Between(Moment - 1, Moment + 1)), 'Between');
  var Moments: TArray<TDateTime>;
  SetLength(Moments, 700);
  for var I := 0 to High(Moments) do
    Moments[I] := EncodeDate(2000, 1, 1) + I;
  Moments[9] := Moment;
  Assert.AreEqual(1, Count(C.Zoned.IsIn(Moments)), 'long list');
  var Query := TSqlFireDAC.Open(FConnection, TSql.SelectFrom(C.Table).Where(C.CompanyName = 'a'));
  try
    // read back as the same UTC moment
    Assert.AreEqual(Double(Moment), Double(Query.FieldByName('zone').AsDateTime), 0.5 / MSecsPerDay);
  finally
    Query.Free;
  end;
end;

procedure TPgStatementTests.UnicodeAndLongText;
begin
  var Notes := StringOfChar('x', 20000) + 'Æbler' + #$D83D#$DE00;
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.CompanyName, 'a').Value(C.Notes, Notes));
  Assert.AreEqual(1, Count(C.Notes = Notes));
  var Query := TSqlFireDAC.Open(FConnection, TSql.SelectFrom(C.Table).Where(C.CompanyName = 'a'));
  try
    Assert.AreEqual(Notes, Query.FieldByName('notes').AsString);
  finally
    Query.Free;
  end;
  Assert.AreEqual(1, Count(C.Notes.Contains('Æbler')));
end;

procedure TPgStatementTests.SubqueriesInSelectUpdateAndDelete;
begin
  CheckSubqueries(FConnection, TSqlTables.Get<TPgCustomer>.Table, 'CustomerID', 'CompanyName',
    TSqlTables.Get<TPgOrder>.Table, 'CustomerID', 'Total');
end;

procedure TPgStatementTests.PagingAndOrder;
begin
  for var I := 1 to 10 do
    Add(Format('n%.2d', [I]));
  var Query := TSqlFireDAC.Open(FConnection, TSql.SelectFrom(C.Table).OrderBy(C.CompanyName).Skip(3).Take(2));
  try
    Assert.AreEqual('n04', Query.FieldByName('companyname').AsString);
    Query.Next;
    Assert.AreEqual('n05', Query.FieldByName('companyname').AsString);
    Query.Next;
    Assert.IsTrue(Query.Eof);
  finally
    Query.Free;
  end;
end;

procedure TPgStatementTests.LongListsOfIntegers;
begin
  for var I := 1 to 20 do
    Add('c' + IntToStr(I));
  var Wanted: TArray<Integer>;
  SetLength(Wanted, 1500);
  for var I := 0 to High(Wanted) do
    Wanted[I] := 10 + I;
  var Statement: ISqlStatement := TSql.Select([TSql.CountAll.Named('Total')]).From(C.Table).Where(C.CustomerID.IsIn(Wanted));
  Assert.IsTrue(Pos('jsonb_array_elements_text', Statement.Build(PostgreSQLDialect, TSqlFireDAC.Metadata(FConnection)).Text) > 0,
    'one parameter, not 1500');
  Assert.AreEqual(11, Count(C.CustomerID.IsIn(Wanted)));
  Assert.AreEqual(9, Count(not C.CustomerID.IsIn(Wanted)));
end;

procedure TPgStatementTests.LongListsOfTextAndDecimals;
begin
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.CompanyName, 'Æbler "x" \y').Value(C.Balance, 12.5));
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.CompanyName, 'b').Value(C.Balance, 3));
  var Names: TArray<string>;
  SetLength(Names, 700);
  for var I := 0 to High(Names) do
    Names[I] := 'none' + IntToStr(I);
  Names[699] := 'Æbler "x" \y';
  Assert.AreEqual(1, Count(C.CompanyName.IsIn(Names)));
  var Amounts: TArray<TSqlDecimal>;
  SetLength(Amounts, 700);
  for var I := 0 to High(Amounts) do
    Amounts[I] := 1000 + I;
  Amounts[0] := 12.5;
  Assert.AreEqual(1, Count(C.Balance.IsIn(Amounts)));
end;

procedure TPgStatementTests.LongListsOfTimesAndGuids;
begin
  var Moment: TDateTime := EncodeDate(2026, 12, 3) + EncodeTime(14, 30, 15, 127);
  var Guid := TGUID.Create('{11111111-2222-3333-4444-555555555555}');
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.CompanyName, 'a').Value(C.Stamp, Moment)
    .Value(C.Uid, Guid).Value(C.Born, EncodeDate(2026, 12, 3)));
  var Moments: TArray<TDateTime>;
  var Guids: TArray<TGUID>;
  SetLength(Moments, 700);
  SetLength(Guids, 700);
  for var I := 0 to High(Moments) do
  begin
    Moments[I] := EncodeDate(2000, 1, 1) + I;
    Guids[I] := TGUID.NewGuid;
  end;
  Moments[5] := Moment;
  Guids[5] := Guid;
  Assert.AreEqual(1, Count(C.Stamp.IsIn(Moments)), 'timestamps');
  Assert.AreEqual(1, Count(C.Uid.IsIn(Guids)), 'uuids');
end;

procedure TPgStatementTests.LongListsOfFloatingPoint;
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
  var Statement: ISqlStatement := TSql.Select([TSql.CountAll.Named('Total')]).From(C.Table).Where(C.Weight.IsIn(Wanted));
  // fractions are not sent as JSON, which would not keep every digit: one parameter per value
  Assert.AreEqual(0, Pos('jsonb_array_elements_text', Statement.Build(PostgreSQLDialect, TSqlFireDAC.Metadata(FConnection)).Text),
    'one parameter per value');
  Assert.AreEqual(2, Count(C.Weight.IsIn(Wanted)), 'every digit of a double survives the list');
end;

procedure TPgStatementTests.UsesTheCallersTransaction;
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

procedure TPgStatementTests.ANewStatementShapeAsksNothingOfItsOwn;
begin
  var Recorder := TStatementRecorder.Create;
  var Query := TFDQuery.Create(nil);
  try
    Recorder.Watch(FConnection);
    FConnection.ExecSQLScalar('SELECT 12345');
    Assert.IsTrue(Recorder.Saw('SELECT 12345'), 'the monitor records commands');
    Query.Connection := FConnection;
    TSqlFireDAC.Apply(Query, TSql.SelectFrom(C.Table).Where(C.CustomerID = 1));   // reads the table once
    Recorder.Clear;
    // another shape of statement, which has to be rendered again
    TSqlFireDAC.Apply(Query, TSql.SelectFrom(C.Table).Where(C.CompanyName = 'x').OrderBy(C.City));
    Assert.IsFalse(Recorder.Saw('search_path'), 'search path');
    Assert.IsFalse(Recorder.Saw('current_database'), 'database name');
    Assert.IsFalse(Recorder.Saw('pg_class'), 'catalog');
  finally
    Query.Free;
    Recorder.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TPgStatementTests);

end.
