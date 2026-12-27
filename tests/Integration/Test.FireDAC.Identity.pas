{*
 * Test.FireDAC.Identity
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TSQLiteIdentityTests — which database and which temporary tables, asked without running queries.
 *}

unit Test.FireDAC.Identity;

interface

uses
  System.SysUtils, System.IOUtils, FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql,
  Test.FireDAC.Support, Test.FireDAC.Monitor;

type
  [TestFixture]
  TSQLiteIdentityTests = class
  private
    FFile: string;
    FConnection: TFDConnection;
    function Columns(const ATable: string): string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure ApplyRunsNoQueryOfItsOwn;
    [Test] procedure ShadowingTemporaryObjectsAreSeen;
    [Test] procedure AClosedConnectionStillAnswers;
  end;

implementation

uses
  TypedSql.FireDAC;

procedure TSQLiteIdentityTests.Setup;
begin
  TSqlMetadataCache.Clear;
  FFile := TPath.Combine(TPath.GetTempPath, 'typedsql-identity-' + TGUID.NewGuid.ToString + '.sqlite');
  FConnection := OpenSQLite(FFile);
end;

procedure TSQLiteIdentityTests.TearDown;
begin
  FConnection.Free;
  if TFile.Exists(FFile) then
    TFile.Delete(FFile);
end;

/// The column names the connection's metadata reports for the table.
function TSQLiteIdentityTests.Columns(const ATable: string): string;
begin
  var Info: TSqlTableInfo;
  Result := '';
  if TSqlFireDAC.Metadata(FConnection).TryGetTable(ATable, Info) then
    for var Column in Info.Columns do
      Result := Result + Column.Name + ';';
end;

procedure TSQLiteIdentityTests.ApplyRunsNoQueryOfItsOwn;
begin
  FConnection.ExecSQL('CREATE TABLE T (A TEXT)');
  var Recorder := TStatementRecorder.Create;
  var Query := TFDQuery.Create(nil);
  try
    Recorder.Watch(FConnection);
    FConnection.ExecSQLScalar('SELECT 12345');
    // the trace also shows what runs on the native handle, so look for FireDAC's own commands
    Assert.IsTrue(Recorder.Saw('Command="SELECT 12345'), 'the monitor records commands');
    Query.Connection := FConnection;
    var T := TSqlTable.Create('T');
    var Statement: ISqlStatement := TSql.SelectFrom(T).Where(T.Column('A') = 'x');
    TSqlFireDAC.Apply(Query, Statement);       // reads the table once
    Recorder.Clear;
    TSqlFireDAC.Apply(Query, Statement);
    Assert.IsFalse(Recorder.Saw('Command="SELECT 1 FROM sqlite_temp_master'), 'temporary table check');
    Assert.IsFalse(Recorder.Saw('Command="SELECT file FROM pragma_database_list'), 'database file');
  finally
    Query.Free;
    Recorder.Free;
  end;
end;

procedure TSQLiteIdentityTests.ShadowingTemporaryObjectsAreSeen;
const
  Name = 'Prøve''s';
begin
  FConnection.ExecSQL('CREATE TABLE [Prøve''s] (A TEXT)');
  Assert.AreEqual('A;', Columns(Name));
  FConnection.ExecSQL('CREATE TEMP TABLE [Prøve''s] (Z INTEGER)');
  Assert.AreEqual('Z;', Columns(Name), 'temporary table');
  Assert.AreEqual('Z;', Columns(UpperCase(Name)), 'whatever the casing');
  FConnection.ExecSQL('DROP TABLE temp.[Prøve''s]');
  Assert.AreEqual('A;', Columns(Name), 'dropped');
  FConnection.ExecSQL('CREATE TEMP VIEW [Prøve''s] AS SELECT 1 AS V');
  Assert.AreEqual('V;', Columns(Name), 'temporary view');
end;

procedure TSQLiteIdentityTests.AClosedConnectionStillAnswers;
begin
  FConnection.ExecSQL('CREATE TABLE T (A TEXT)');
  FConnection.Connected := False;
  Assert.AreEqual('A;', Columns('T'));
end;

initialization
  TDUnitX.RegisterTestFixture(TSQLiteIdentityTests);

end.
