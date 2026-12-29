{*
 * TypedSql4D.PostgreSqlTests
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * DUnitX console runner — tests against the PostgreSQL test database named in TYPEDSQL_TEST_POSTGRES.
 *}

program TypedSql4D.PostgreSqlTests;

{$APPTYPE CONSOLE}
{$STRONGLINKTYPES ON}

uses
  System.SysUtils,
  Winapi.ActiveX,
  FireDAC.Stan.Def,
  FireDAC.Stan.Async,
  FireDAC.DApt,
  FireDAC.Phys.PG,
  FireDAC.ConsoleUI.Wait,
  DUnitX.TestFramework,
  DUnitX.Loggers.Console,
  Test.Support in '..\Unit\Test.Support.pas',
  Test.FireDAC.Monitor in '..\Integration\Test.FireDAC.Monitor.pas',
  Test.FireDAC.Subqueries in '..\Integration\Test.FireDAC.Subqueries.pas',
  Test.Pg.Support in 'Test.Pg.Support.pas',
  Test.Pg.Metadata in 'Test.Pg.Metadata.pas',
  Test.Pg.Statements in 'Test.Pg.Statements.pas',
  Test.Pg.Prepared in 'Test.Pg.Prepared.pas',
  Test.Pg.Validation in 'Test.Pg.Validation.pas',
  Test.Pg.Suite in 'Test.Pg.Suite.pas';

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
      // leave the database empty
      if GetEnvironmentVariable('TYPEDSQL_TEST_POSTGRES') <> '' then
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
