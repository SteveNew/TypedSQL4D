{*
 * Test.Mssql.FireDACExecute
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TMssqlFireDACExecuteTests — Open, Execute and InsertReturningKey through FireDAC against SQL Server.
 *}

unit Test.Mssql.FireDACExecute;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql, Test.Mssql.Support;

type
  [TestFixture]
  TMssqlFireDACExecuteTests = class
  private
    FConnection: TFDConnection;
    C: TCustomer;
    function Add(const AName: string): Int64;
    function Count: Integer;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure ReturnsTheNewKey;
    [Test] procedure NoIdentityRaises;
    [Test] procedure AfterTriggerDoesNotChangeTheKey;
    [Test] procedure InsteadOfTriggerRaises;
    [Test] procedure RowsAffectedIgnoresTriggers;
    [Test] procedure UsesTheCallersTransaction;
    [Test] procedure ApplyInATransactionWithAnOpenDataset;
    [Test] procedure SessionSettingIsUnchanged;
    [Test] procedure FailingStatementRaisesAndKeepsTheSetting;
  end;

implementation

uses
  System.Variants, Test.Support, TypedSql.FireDAC;

procedure TMssqlFireDACExecuteTests.Setup;
begin
  RecreateSchema;
  FConnection := OpenFireDAC;
  C := TSqlTables.Get<TCustomer>;
end;

procedure TMssqlFireDACExecuteTests.TearDown;
begin
  FConnection.Free;
end;

function TMssqlFireDACExecuteTests.Add(const AName: string): Int64;
begin
  Result := TSqlFireDAC.InsertReturningKey(FConnection, TSql.InsertInto(C.Table).Value(C.Name, AName));
end;

function TMssqlFireDACExecuteTests.Count: Integer;
begin
  Result := FConnection.ExecSQLScalar('SELECT COUNT(*) FROM Customer');
end;

procedure TMssqlFireDACExecuteTests.ReturnsTheNewKey;
begin
  Assert.AreEqual(Int64(1), Add('a'));
  Assert.AreEqual(Int64(2), Add('b'));
  var Query := TSqlFireDAC.Open(FConnection, TSql.SelectFrom(C.Table).Where(C.Id = 2));
  try
    Assert.AreEqual('b', Query.FieldByName(C.Name.AsName).AsString);
  finally
    Query.Free;
  end;
end;

procedure TMssqlFireDACExecuteTests.NoIdentityRaises;
begin
  FConnection.ExecSQL('CREATE TABLE Plain (Code nvarchar(10))');
  var T := TSqlTable.Create('Plain');
  var Insert := TSql.InsertInto(T).Value(T.Column('Code'), 'x');
  var Connection := FConnection;
  CheckRaises(procedure begin TSqlFireDAC.InsertReturningKey(Connection, Insert); end, 'identity');
end;

procedure TMssqlFireDACExecuteTests.AfterTriggerDoesNotChangeTheKey;
begin
  FConnection.ExecSQL('CREATE TABLE Log (Id int IDENTITY(1000,1), Customer int)');
  FConnection.ExecSQL('CREATE TRIGGER Logged ON Customer AFTER INSERT AS ' +
    'INSERT INTO Log (Customer) SELECT Id FROM inserted');
  Assert.AreEqual(Int64(1), Add('a'));
  Assert.AreEqual(Int64(2), Add('b'));
  Assert.AreEqual(2, Integer(FConnection.ExecSQLScalar('SELECT COUNT(*) FROM Log')));
end;

procedure TMssqlFireDACExecuteTests.InsteadOfTriggerRaises;
begin
  Add('first');
  FConnection.ExecSQL('CREATE TRIGGER Swallow ON Customer INSTEAD OF INSERT AS SET NOCOUNT ON');
  var Insert := TSql.InsertInto(C.Table).Value(C.Name, 'lost');
  var Connection := FConnection;
  CheckRaises(procedure begin TSqlFireDAC.InsertReturningKey(Connection, Insert); end, 'No new key');
  Assert.AreEqual(1, Count);
end;

procedure TMssqlFireDACExecuteTests.RowsAffectedIgnoresTriggers;
begin
  Add('a');
  Add('b');
  FConnection.ExecSQL('CREATE TABLE Log (X int)');
  // deliberately without SET NOCOUNT ON, so that the trigger reports counts of its own
  FConnection.ExecSQL('CREATE TRIGGER Noisy ON Customer AFTER UPDATE, DELETE AS ' +
    'INSERT INTO Log (X) VALUES (1), (2), (3)');
  Assert.AreEqual(1, TSqlFireDAC.Execute(FConnection,
    TSql.Update(C.Table).SetValue(C.City, 'x').Where(C.Id = 1)), 'update one');
  Assert.AreEqual(0, TSqlFireDAC.Execute(FConnection,
    TSql.Update(C.Table).SetValue(C.City, 'x').Where(C.Id = 99)), 'update none');
  Assert.AreEqual(2, TSqlFireDAC.Execute(FConnection, TSql.DeleteFrom(C.Table).AllRows), 'delete');
end;

procedure TMssqlFireDACExecuteTests.UsesTheCallersTransaction;
begin
  FConnection.StartTransaction;
  Add('a');
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.Name, 'b'));
  FConnection.Rollback;
  Assert.AreEqual(0, Count);
end;

procedure TMssqlFireDACExecuteTests.ApplyInATransactionWithAnOpenDataset;
begin
  for var I := 1 to 200 do
    Add('n' + IntToStr(I));
  FConnection.StartTransaction;
  try
    var Open := TSqlFireDAC.Open(FConnection, TSql.SelectFrom(C.Table));
    try
      // metadata of a table not seen before is read while the first dataset is open
      TSqlMetadataCache.Clear;
      var O := TSqlTables.Get<TOrders>;
      TSqlFireDAC.Execute(FConnection, TSql.InsertInto(O.Table).Value(O.CustomerId, 1));
      var Seen := 0;
      while not Open.Eof do
      begin
        Inc(Seen);
        Open.Next;
      end;
      Assert.AreEqual(200, Seen);
    finally
      Open.Free;
    end;
    FConnection.Commit;
  except
    FConnection.Rollback;
    raise;
  end;
end;

procedure TMssqlFireDACExecuteTests.SessionSettingIsUnchanged;
begin
  Add('a');
  Assert.AreEqual('0', VarToStr(FConnection.ExecSQLScalar('SELECT @@OPTIONS & 512')));
  Assert.AreEqual(1, TSqlFireDAC.Execute(FConnection, TSql.Update(C.Table).SetValue(C.City, 'y').AllRows));
end;

procedure TMssqlFireDACExecuteTests.FailingStatementRaisesAndKeepsTheSetting;
begin
  Add('a');
  FConnection.ExecSQL('ALTER TABLE Customer ADD CONSTRAINT NoX CHECK (City <> ''x'')');
  var Connection := FConnection;
  var Bad: ISqlStatement := TSql.Update(C.Table).SetValue(C.City, 'x').AllRows;
  Assert.WillRaiseAny(
    procedure
    begin
      TSqlFireDAC.Execute(Connection, Bad);
    end);
  Assert.AreEqual('0', VarToStr(FConnection.ExecSQLScalar('SELECT @@OPTIONS & 512')));
  // a connection that had it on keeps it on
  FConnection.ExecSQL('SET NOCOUNT ON');
  Assert.AreEqual(1, TSqlFireDAC.Execute(FConnection, TSql.Update(C.Table).SetValue(C.City, 'y').AllRows));
  Assert.AreEqual('512', VarToStr(FConnection.ExecSQLScalar('SELECT @@OPTIONS & 512')));
  // without any parameter the batch is sent differently
  Assert.AreEqual(1, TSqlFireDAC.Execute(FConnection, TSql.DeleteFrom(C.Table).AllRows));
end;

initialization
  TDUnitX.RegisterTestFixture(TMssqlFireDACExecuteTests);

end.
