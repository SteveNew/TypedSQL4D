{*
 * TypedSql4D.SurveyTests
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * DUnitX console runner — runs the tests of the SQL survey tool.
 *}

program TypedSql4D.SurveyTests;

{$APPTYPE CONSOLE}
{$STRONGLINKTYPES ON}

uses
  System.SysUtils,
  DUnitX.TestFramework,
  DUnitX.Loggers.Console,
  Test.Survey.Source in 'Test.Survey.Source.pas',
  Test.Survey.Collect in 'Test.Survey.Collect.pas',
  Test.Survey.Trace in 'Test.Survey.Trace.pas',
  Test.Survey.Sql in 'Test.Survey.Sql.pas',
  Test.Survey.Report in 'Test.Survey.Report.pas';

begin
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
