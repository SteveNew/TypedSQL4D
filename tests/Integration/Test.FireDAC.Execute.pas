{*
 * Test.FireDAC.Execute
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TExecuteTests — Open, Execute and InsertReturningKey against SQLite.
 *}

unit Test.FireDAC.Execute;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql, Test.FireDAC.Support;

type
  [TestFixture]
  TExecuteTests = class
  private
    FConnection: TFDConnection;
    C: TCustomer;
    function Count: Integer;
    procedure RejectsKey(const ATable, AFragment: string);
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure OpenReturnsAnOpenQuery;
    [Test] procedure OpenFailureRaises;
    [Test] procedure ExecuteReturnsRowsAffected;
    [Test] procedure InsertReturnsTheNewKey;
    [Test] procedure NoKeyWithoutIntegerPrimaryKey;
    [Test] procedure NoKeyWhenNothingWasInserted;
    [Test] procedure UsesTheCallersTransaction;
  end;

implementation

uses
  System.Variants, TypedSql.FireDAC, Test.Support;

procedure TExecuteTests.Setup;
begin
  FConnection := MemoryDatabase;
  C := TSqlTables.Get<TCustomer>('c');
end;

procedure TExecuteTests.TearDown;
begin
  FConnection.Free;
end;

function TExecuteTests.Count: Integer;
begin
  Result := FConnection.ExecSQLScalar('SELECT COUNT(*) FROM Customer');
end;

procedure TExecuteTests.OpenReturnsAnOpenQuery;
begin
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.Name, 'Acme'));
  var Query := TSqlFireDAC.Open(FConnection, TSql.SelectFrom(C.Table));
  try
    Assert.IsTrue(Query.Active);
    Assert.AreEqual('Acme', Query.FieldByName(C.Name.AsName).AsString);
  finally
    Query.Free;
  end;
end;

procedure TExecuteTests.OpenFailureRaises;
begin
  var Missing := TSqlTable.Create('Nope');
  Assert.WillRaiseAny(
    procedure
    begin
      TSqlFireDAC.Open(FConnection, TSql.SelectFrom(Missing)).Free;
    end);
  // the connection is still usable
  Assert.AreEqual(0, Count);
end;

procedure TExecuteTests.ExecuteReturnsRowsAffected;
begin
  Assert.AreEqual(1, TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.Name, 'a')));
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.Name, 'b'));
  Assert.AreEqual(0, TSqlFireDAC.Execute(FConnection,
    TSql.Update(C.Table).SetValue(C.City, 'x').Where(C.Id = 99)));
  Assert.AreEqual(2, TSqlFireDAC.Execute(FConnection,
    TSql.Update(C.Table).SetValue(C.City, 'x').AllRows));
  Assert.AreEqual(1, TSqlFireDAC.Execute(FConnection, TSql.DeleteFrom(C.Table).Where(C.Name = 'a')));
end;

procedure TExecuteTests.InsertReturnsTheNewKey;
begin
  var First: Int64 := TSqlFireDAC.InsertReturningKey(FConnection,
    TSql.InsertInto(C.Table).Value(C.Name, 'a'));
  var Second: Int64 := TSqlFireDAC.InsertReturningKey(FConnection,
    TSql.InsertInto(C.Table).Value(C.Name, 'b'));
  var Chosen: Int64 := TSqlFireDAC.InsertReturningKey(FConnection,
    TSql.InsertInto(C.Table).Value(C.Id.Field, 5000000000).Value(C.Name, 'c'));
  Assert.AreEqual(Int64(1), First);
  Assert.AreEqual(Int64(2), Second);
  Assert.AreEqual(Int64(5000000000), Chosen);
end;

procedure TExecuteTests.RejectsKey(const ATable, AFragment: string);
begin
  var T := TSqlTable.Create(ATable);
  var Insert := TSql.InsertInto(T).Value(T.Column('Code'), 'x');
  var Connection := FConnection;
  CheckRaises(procedure begin TSqlFireDAC.InsertReturningKey(Connection, Insert); end, AFragment);
  Assert.AreEqual(0, Integer(FConnection.ExecSQLScalar('SELECT COUNT(*) FROM ' + ATable)), ATable);
end;

procedure TExecuteTests.NoKeyWithoutIntegerPrimaryKey;
begin
  FConnection.ExecSQL('CREATE TABLE TextKey (Code TEXT PRIMARY KEY)');
  FConnection.ExecSQL('CREATE TABLE Bare (Id INTEGER PRIMARY KEY, Code TEXT) WITHOUT ROWID');
  RejectsKey('TextKey', 'identity');
  var Bare := TSqlTable.Create('Bare');
  var Insert := TSql.InsertInto(Bare).Value(Bare.Column('Id'), 1);
  var Connection := FConnection;
  CheckRaises(procedure begin TSqlFireDAC.InsertReturningKey(Connection, Insert); end, 'identity');
end;

procedure TExecuteTests.NoKeyWhenNothingWasInserted;
begin
  TSqlFireDAC.InsertReturningKey(FConnection, TSql.InsertInto(C.Table).Value(C.Name, 'ok'));
  FConnection.ExecSQL('CREATE TRIGGER Skip BEFORE INSERT ON Customer WHEN NEW.Name = ''skip'' ' +
    'BEGIN SELECT RAISE(IGNORE); END');
  var Insert := TSql.InsertInto(C.Table).Value(C.Name, 'skip');
  var Connection := FConnection;
  CheckRaises(procedure begin TSqlFireDAC.InsertReturningKey(Connection, Insert); end, 'No row');
  Assert.AreEqual(1, Count);
end;

procedure TExecuteTests.UsesTheCallersTransaction;
begin
  FConnection.StartTransaction;
  TSqlFireDAC.InsertReturningKey(FConnection, TSql.InsertInto(C.Table).Value(C.Name, 'a'));
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.Name, 'b'));
  FConnection.Rollback;
  Assert.AreEqual(0, Count);
end;

initialization
  TDUnitX.RegisterTestFixture(TExecuteTests);

end.
