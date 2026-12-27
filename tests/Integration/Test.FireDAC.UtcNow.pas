{*
 * Test.FireDAC.UtcNow
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TFireDACUtcNowTests — TSql.UtcNow against SQLite: the value, its stored form and reuse of a query.
 *}

unit Test.FireDAC.UtcNow;

interface

uses
  // a query unit: no TypedSql.Expressions
  System.SysUtils, System.DateUtils, FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql, Shop.Schema;

type
  [TestFixture]
  TFireDACUtcNowTests = class
  private
    FConnection: TFDConnection;
    C: TCustomer;
    function Insert(const AName: string): ISqlInsert;
    function Stamp(const AName: string): TDateTime;
    procedure CheckClose(AStamp: TDateTime);
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure StampsAreCloseToUtcAndCompareWithServerTime;
    [Test] procedure StampsAreStoredAsTheLibraryStoresDates;
    [Test] procedure AReusedQueryStampsEveryTime;
    [Test] procedure InsertReturningKeyWorks;
  end;

implementation

uses
  TypedSql.FireDAC;

function UtcClock: TDateTime;
begin
  Result := TTimeZone.Local.ToUniversalTime(Now);
end;

procedure TFireDACUtcNowTests.Setup;
begin
  FConnection := TFDConnection.Create(nil);
  FConnection.Params.Add('DriverID=SQLite');
  FConnection.Params.Add('Database=:memory:');
  FConnection.Connected := True;
  FConnection.ExecSQL('CREATE TABLE Customer (Id INTEGER PRIMARY KEY, Name NVARCHAR(50) NOT NULL, ' +
    'City VARCHAR(30), Country CHAR(2), created_at DATETIME)');
  C := TSqlTables.Get<TCustomer>('c');
end;

procedure TFireDACUtcNowTests.TearDown;
begin
  FConnection.Free;
end;

function TFireDACUtcNowTests.Insert(const AName: string): ISqlInsert;
begin
  var Customers := TSqlTables.Get<TCustomer>;
  Result := TSql.InsertInto(Customers.Table).Value(Customers.Name, AName).Value(Customers.Created, TSql.UtcNow);
end;

function TFireDACUtcNowTests.Stamp(const AName: string): TDateTime;
begin
  var Query := TSqlFireDAC.Open(FConnection, TSql.SelectFrom(C.Table).Where(C.Name = AName));
  try
    Assert.AreEqual(1, Integer(Query.RecordCount));
    Result := Query.FieldByName('created_at').AsDateTime;
  finally
    Query.Free;
  end;
end;

procedure TFireDACUtcNowTests.CheckClose(AStamp: TDateTime);
begin
  Assert.IsTrue(Abs(AStamp - UtcClock) < 60 / SecsPerDay,
    'not close to UTC now: ' + FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', AStamp));
end;

procedure TFireDACUtcNowTests.StampsAreCloseToUtcAndCompareWithServerTime;
begin
  TSqlFireDAC.Execute(FConnection, Insert('a'));
  CheckClose(Stamp('a'));
  var Past := TSqlFireDAC.Open(FConnection, TSql.SelectFrom(C.Table).Where(C.Created <= TSql.UtcNow));
  try
    Assert.AreEqual(1, Integer(Past.RecordCount), 'against the server time');
  finally
    Past.Free;
  end;
  var Earlier: TDateTime := UtcClock - 60 / SecsPerDay;
  var Recent := TSqlFireDAC.Open(FConnection, TSql.SelectFrom(C.Table).Where(C.Created >= Earlier));
  try
    Assert.AreEqual(1, Integer(Recent.RecordCount), 'against a parameter');
  finally
    Recent.Free;
  end;
end;

procedure TFireDACUtcNowTests.StampsAreStoredAsTheLibraryStoresDates;
begin
  TSqlFireDAC.Execute(FConnection, Insert('a'));
  var Text: string := FConnection.ExecSQLScalar('SELECT CAST(created_at AS TEXT) FROM Customer');
  Assert.AreEqual(23, Integer(Length(Text)), Text);
  Assert.AreEqual('-', string(Text[5]), Text);
  Assert.AreEqual(' ', string(Text[11]), Text);
  Assert.AreEqual('.', string(Text[20]), Text);
end;

procedure TFireDACUtcNowTests.AReusedQueryStampsEveryTime;
begin
  var Query := TFDQuery.Create(nil);
  try
    Query.Connection := FConnection;
    TSqlFireDAC.Apply(Query, Insert('a'));
    Query.ExecSQL;
    TSqlFireDAC.Apply(Query, Insert('b'));
    Query.ExecSQL;
  finally
    Query.Free;
  end;
  Assert.AreEqual('a,b', string(FConnection.ExecSQLScalar('SELECT GROUP_CONCAT(Name) FROM Customer')));
  var First := Stamp('a');
  var Second := Stamp('b');
  CheckClose(First);
  CheckClose(Second);
  Assert.IsTrue(Second >= First, 'the second insert is not earlier');
end;

procedure TFireDACUtcNowTests.InsertReturningKeyWorks;
begin
  Assert.AreEqual(1, Integer(TSqlFireDAC.InsertReturningKey(FConnection, Insert('a'))));
  CheckClose(Stamp('a'));
end;

initialization
  TDUnitX.RegisterTestFixture(TFireDACUtcNowTests);

end.
