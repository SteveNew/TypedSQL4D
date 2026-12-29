{*
 * TypedSql4D.SqlServerTests
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * DUnitX console runner — tests against the SQL Server test database named in TYPEDSQL_TEST_SQLSERVER.
 *}

program TypedSql4D.SqlServerTests;

{$APPTYPE CONSOLE}
{$STRONGLINKTYPES ON}

uses
  System.SysUtils,
  Winapi.ActiveX,
  FireDAC.Stan.Def,
  FireDAC.Stan.Async,
  FireDAC.DApt,
  FireDAC.Phys.MSSQL,
  FireDAC.ConsoleUI.Wait,
  DUnitX.TestFramework,
  DUnitX.Loggers.Console,
  Test.Support in '..\Unit\Test.Support.pas',
  Test.Mssql.Support in 'Test.Mssql.Support.pas',
  Test.Mssql.FireDACApply in 'Test.Mssql.FireDACApply.pas',
  Test.Mssql.FireDACExecute in 'Test.Mssql.FireDACExecute.pas',
  Test.Mssql.ADOApply in 'Test.Mssql.ADOApply.pas',
  Test.Mssql.ADOExecute in 'Test.Mssql.ADOExecute.pas',
  Test.Mssql.Suite in 'Test.Mssql.Suite.pas',
  Test.FireDAC.Monitor in '..\Integration\Test.FireDAC.Monitor.pas',
  Test.FireDAC.Subqueries in '..\Integration\Test.FireDAC.Subqueries.pas',
  Test.Mssql.Fidelity in 'Test.Mssql.Fidelity.pas',
  Test.Mssql.Decimals in 'Test.Mssql.Decimals.pas',
  Test.Mssql.Validation in 'Test.Mssql.Validation.pas',
  Test.Mssql.Syntax in 'Test.Mssql.Syntax.pas',
  Test.Mssql.LargeLists in 'Test.Mssql.LargeLists.pas',
  Test.Mssql.Prepared in 'Test.Mssql.Prepared.pas',
  Test.Mssql.UtcNow in 'Test.Mssql.UtcNow.pas';

begin
  CoInitialize(nil);
  Assert.IgnoreCaseDefault := False;
  try
    try
      var Runner := TDUnitX.CreateRunner;
      Runner.UseRTTI := True;
      Runner.FailsOnNoAsserts := False;
      Runner.AddLogger(TDUnitXConsoleLogger.Create(True));
      var Results := Runner.Execute;
      // leave the database empty: the sample's smoke test uses tables of the same names
      if GetEnvironmentVariable('TYPEDSQL_TEST_SQLSERVER') <> '' then
        DropEverything;
      if not Results.AllPassed then
        ExitCode := 1;
    except
      on E: Exception do
      begin
        Writeln(E.ClassName, ': ', E.Message);
        ExitCode := 2;
      end;
    end;
  finally
    CoUninitialize;
  end;
end.
