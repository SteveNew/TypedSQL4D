{*
 * TypedSql4D.FirebirdTests
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * DUnitX console runner — tests against the Firebird test database named in TYPEDSQL_TEST_FIREBIRD.
 *}

program TypedSql4D.FirebirdTests;

{$APPTYPE CONSOLE}
{$STRONGLINKTYPES ON}

uses
  System.SysUtils,
  Winapi.ActiveX,
  FireDAC.Stan.Def,
  FireDAC.Stan.Async,
  FireDAC.DApt,
  FireDAC.Phys.FB,
  FireDAC.ConsoleUI.Wait,
  DUnitX.TestFramework,
  DUnitX.Loggers.Console,
  Test.Support in '..\Unit\Test.Support.pas',
  Test.FireDAC.Monitor in '..\Integration\Test.FireDAC.Monitor.pas',
  Test.FireDAC.Subqueries in '..\Integration\Test.FireDAC.Subqueries.pas',
  Test.Fb.Support in 'Test.Fb.Support.pas',
  Test.Fb.Metadata in 'Test.Fb.Metadata.pas',
  Test.Fb.Statements in 'Test.Fb.Statements.pas',
  Test.Fb.Prepared in 'Test.Fb.Prepared.pas',
  Test.Fb.Validation in 'Test.Fb.Validation.pas',
  Test.Fb.Suite in 'Test.Fb.Suite.pas';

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
      if GetEnvironmentVariable('TYPEDSQL_TEST_FIREBIRD') <> '' then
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
