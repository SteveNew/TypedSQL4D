{*
 * TypedSql4D.IntegrationTests
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * DUnitX console runner — runs the tests against SQLite through FireDAC.
 *}

program TypedSql4D.IntegrationTests;

{$APPTYPE CONSOLE}
{$STRONGLINKTYPES ON}

uses
  System.SysUtils,
  FireDAC.Stan.Def,
  FireDAC.Stan.Async,
  FireDAC.DApt,
  FireDAC.Phys.SQLite,
  FireDAC.Phys.SQLiteWrapper.Stat,
  FireDAC.ConsoleUI.Wait,
  DUnitX.TestFramework,
  DUnitX.Loggers.Console,
  Test.Support in '..\Unit\Test.Support.pas',
  Test.FireDAC.Support in 'Test.FireDAC.Support.pas',
  Test.FireDAC.Apply in 'Test.FireDAC.Apply.pas',
  Test.FireDAC.Metadata in 'Test.FireDAC.Metadata.pas',
  Test.FireDAC.Execute in 'Test.FireDAC.Execute.pas',
  Test.FireDAC.Suite in 'Test.FireDAC.Suite.pas',
  Test.FireDAC.Fidelity in 'Test.FireDAC.Fidelity.pas',
  Test.FireDAC.Validation in 'Test.FireDAC.Validation.pas',
  Test.FireDAC.Additions in 'Test.FireDAC.Additions.pas',
  Test.FireDAC.Subqueries in 'Test.FireDAC.Subqueries.pas',
  Shop.Schema in '..\..\samples\Shared\Shop.Schema.pas',
  Test.Guide in 'Test.Guide.pas',
  Test.FireDAC.Monitor in 'Test.FireDAC.Monitor.pas',
  Test.FireDAC.Identity in 'Test.FireDAC.Identity.pas',
  Test.FireDAC.LargeLists in 'Test.FireDAC.LargeLists.pas',
  Test.FireDAC.Prepared in 'Test.FireDAC.Prepared.pas',
  Test.FireDAC.UtcNow in 'Test.FireDAC.UtcNow.pas';

begin
  Assert.IgnoreCaseDefault := False;
  try
    var Runner := TDUnitX.CreateRunner;
    Runner.UseRTTI := True;
    Runner.FailsOnNoAsserts := False;
    Runner.AddLogger(TDUnitXConsoleLogger.Create(True));
    var Results := Runner.Execute;
    if not Results.AllPassed then
      ExitCode := 1;
  except
    on E: Exception do
    begin
      Writeln(E.ClassName, ': ', E.Message);
      ExitCode := 2;
    end;
  end;
end.
