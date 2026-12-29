{*
 * TypedSql4D.InterBaseTests
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * DUnitX console runner — tests against the InterBase test database named in TYPEDSQL_TEST_INTERBASE.
 *}

program TypedSql4D.InterBaseTests;

{$APPTYPE CONSOLE}
{$STRONGLINKTYPES ON}

uses
  System.SysUtils,
  Winapi.ActiveX,
  FireDAC.Stan.Def,
  FireDAC.Stan.Async,
  FireDAC.DApt,
  FireDAC.Phys.IB,
  FireDAC.ConsoleUI.Wait,
  DUnitX.TestFramework,
  DUnitX.Loggers.Console,
  Test.Support in '..\Unit\Test.Support.pas',
  Test.FireDAC.Monitor in '..\Integration\Test.FireDAC.Monitor.pas',
  Test.FireDAC.Subqueries in '..\Integration\Test.FireDAC.Subqueries.pas',
  Test.Ib.Support in 'Test.Ib.Support.pas',
  Test.Ib.Metadata in 'Test.Ib.Metadata.pas',
  Test.Ib.Statements in 'Test.Ib.Statements.pas',
  Test.Ib.Prepared in 'Test.Ib.Prepared.pas',
  Test.Ib.Validation in 'Test.Ib.Validation.pas',
  Test.Ib.Suite in 'Test.Ib.Suite.pas';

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
      if GetEnvironmentVariable('TYPEDSQL_TEST_INTERBASE') <> '' then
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
