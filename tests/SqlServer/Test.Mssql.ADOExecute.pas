{*
 * Test.Mssql.ADOExecute
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TMssqlADOExecuteTests — Open, Execute and InsertReturningKey through ADO against SQL Server.
 *}

unit Test.Mssql.ADOExecute;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, Data.Win.ADODB, DUnitX.TestFramework, TypedSql,
  Test.Mssql.Support;

type
  [TestFixture]
  TMssqlADOExecuteTests = class
  private
    FConnection: TADOConnection;
    FCheck: TFDConnection;
    C: TCustomer;
    procedure Sql(const AText: string);
    function Value(const AText: string): string;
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
  System.Variants, Test.Support, TypedSql.ADO;

procedure TMssqlADOExecuteTests.Setup;
begin
  RecreateSchema;
  FConnection := OpenADO;
  FCheck := OpenFireDAC;
  C := TSqlTables.Get<TCustomer>;
end;

procedure TMssqlADOExecuteTests.TearDown;
begin
  FCheck.Free;
  FConnection.Free;
end;

procedure TMssqlADOExecuteTests.Sql(const AText: string);
begin
  FConnection.Execute(AText);
end;

/// one value, read on the ADO connection itself so that session settings are its own
function TMssqlADOExecuteTests.Value(const AText: string): string;
begin
  var Query := TADOQuery.Create(nil);
  try
    Query.Connection := FConnection;
    Query.SQL.Text := AText;
    Query.Open;
    Result := Query.Fields[0].AsString;
  finally
    Query.Free;
  end;
end;

function TMssqlADOExecuteTests.Add(const AName: string): Int64;
begin
  Result := TSqlADO.InsertReturningKey(FConnection, TSql.InsertInto(C.Table).Value(C.Name, AName));
end;

function TMssqlADOExecuteTests.Count: Integer;
begin
  Result := StrToInt(Value('SELECT COUNT(*) FROM Customer'));
end;

procedure TMssqlADOExecuteTests.ReturnsTheNewKey;
begin
  Assert.AreEqual(Int64(1), Add('a'));
  Assert.AreEqual(Int64(2), Add('b'));
  var Query := TSqlADO.Open(FConnection, TSql.SelectFrom(C.Table).Where(C.Id = 2));
  try
    Assert.AreEqual('b', Query.FieldByName(C.Name.AsName).AsString);
  finally
    Query.Free;
  end;
end;

procedure TMssqlADOExecuteTests.NoIdentityRaises;
begin
  Sql('CREATE TABLE Plain (Code nvarchar(10))');
  var T := TSqlTable.Create('Plain');
  var Insert := TSql.InsertInto(T).Value(T.Column('Code'), 'x');
  var Connection := FConnection;
  CheckRaises(procedure begin TSqlADO.InsertReturningKey(Connection, Insert); end, 'identity');
end;

procedure TMssqlADOExecuteTests.AfterTriggerDoesNotChangeTheKey;
begin
  Sql('CREATE TABLE Log (Id int IDENTITY(1000,1), Customer int)');
  Sql('CREATE TRIGGER Logged ON Customer AFTER INSERT AS ' +
    'INSERT INTO Log (Customer) SELECT Id FROM inserted');
  Assert.AreEqual(Int64(1), Add('a'));
  Assert.AreEqual(Int64(2), Add('b'));
  Assert.AreEqual('2', Value('SELECT COUNT(*) FROM Log'));
end;

procedure TMssqlADOExecuteTests.InsteadOfTriggerRaises;
begin
  Add('first');
  Sql('CREATE TRIGGER Swallow ON Customer INSTEAD OF INSERT AS SET NOCOUNT ON');
  var Insert := TSql.InsertInto(C.Table).Value(C.Name, 'lost');
  var Connection := FConnection;
  CheckRaises(procedure begin TSqlADO.InsertReturningKey(Connection, Insert); end, 'No new key');
  Assert.AreEqual(1, Count);
end;

procedure TMssqlADOExecuteTests.RowsAffectedIgnoresTriggers;
begin
  Add('a');
  Add('b');
  Sql('CREATE TABLE Log (X int)');
  // deliberately without SET NOCOUNT ON, so that the trigger reports counts of its own
  Sql('CREATE TRIGGER Noisy ON Customer AFTER UPDATE, DELETE AS ' +
    'INSERT INTO Log (X) VALUES (1), (2), (3)');
  Assert.AreEqual(1, TSqlADO.Execute(FConnection,
    TSql.Update(C.Table).SetValue(C.City, 'x').Where(C.Id = 1)), 'update one');
  Assert.AreEqual(0, TSqlADO.Execute(FConnection,
    TSql.Update(C.Table).SetValue(C.City, 'x').Where(C.Id = 99)), 'update none');
  Assert.AreEqual(2, TSqlADO.Execute(FConnection, TSql.DeleteFrom(C.Table).AllRows), 'delete');
end;

procedure TMssqlADOExecuteTests.UsesTheCallersTransaction;
begin
  FConnection.BeginTrans;
  Add('a');
  TSqlADO.Execute(FConnection, TSql.InsertInto(C.Table).Value(C.Name, 'b'));
  FConnection.RollbackTrans;
  Assert.AreEqual(0, Count);
end;

procedure TMssqlADOExecuteTests.ApplyInATransactionWithAnOpenDataset;
begin
  for var I := 1 to 200 do
    Add('n' + IntToStr(I));
  FConnection.BeginTrans;
  try
    var Open := TSqlADO.Open(FConnection, TSql.SelectFrom(C.Table));
    try
      // metadata of a table not seen before is read while the first dataset is open
      TSqlMetadataCache.Clear;
      var O := TSqlTables.Get<TOrders>;
      TSqlADO.Execute(FConnection, TSql.InsertInto(O.Table).Value(O.CustomerId, 1));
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
    FConnection.CommitTrans;
  except
    FConnection.RollbackTrans;
    raise;
  end;
end;

procedure TMssqlADOExecuteTests.SessionSettingIsUnchanged;
begin
  Add('a');
  Assert.AreEqual('0', Value('SELECT @@OPTIONS & 512'));
  Assert.AreEqual(1, TSqlADO.Execute(FConnection, TSql.Update(C.Table).SetValue(C.City, 'y').AllRows));
end;

procedure TMssqlADOExecuteTests.FailingStatementRaisesAndKeepsTheSetting;
begin
  Add('a');
  Sql('ALTER TABLE Customer ADD CONSTRAINT NoX CHECK (City <> ''x'')');
  var Connection := FConnection;
  var Bad: ISqlStatement := TSql.Update(C.Table).SetValue(C.City, 'x').AllRows;
  Assert.WillRaiseAny(
    procedure
    begin
      TSqlADO.Execute(Connection, Bad);
    end);
  Assert.AreEqual('0', Value('SELECT @@OPTIONS & 512'));
  // a connection that had it on keeps it on
  Sql('SET NOCOUNT ON');
  Assert.AreEqual(1, TSqlADO.Execute(FConnection, TSql.Update(C.Table).SetValue(C.City, 'y').AllRows));
  Assert.AreEqual('512', Value('SELECT @@OPTIONS & 512'));
  // without any parameter the batch is sent differently
  Assert.AreEqual(1, TSqlADO.Execute(FConnection, TSql.DeleteFrom(C.Table).AllRows));
end;

initialization
  TDUnitX.RegisterTestFixture(TMssqlADOExecuteTests);

end.
