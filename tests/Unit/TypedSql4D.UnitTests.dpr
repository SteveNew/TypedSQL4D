{*
 * TypedSql4D.UnitTests
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * DUnitX console runner — runs the unit tests that need no database.
 *}

program TypedSql4D.UnitTests;

{$APPTYPE CONSOLE}
{$STRONGLINKTYPES ON}

uses
  System.SysUtils,
  DUnitX.TestFramework,
  DUnitX.Loggers.Console,
  Test.Dialects in 'Test.Dialects.pas',
  Test.Support in 'Test.Support.pas',
  Test.Statement in 'Test.Statement.pas',
  Test.Typing in 'Test.Typing.pas',
  Test.Cache in 'Test.Cache.pas',
  Test.MetadataLookups in 'Test.MetadataLookups.pas',
  Test.Validation in 'Test.Validation.pas',
  Test.ChangeSteps in 'Test.ChangeSteps.pas',
  Test.Decimals in 'Test.Decimals.pas',
  Test.Facade in 'Test.Facade.pas',
  Test.Select in 'Test.Select.pas',
  Test.SQLiteTypes in 'Test.SQLiteTypes.pas',
  Test.SqlServerTypes in 'Test.SqlServerTypes.pas',
  Test.Additions in 'Test.Additions.pas',
  Test.SelectAdvanced in 'Test.SelectAdvanced.pas',
  Test.SelectSteps in 'Test.SelectSteps.pas',
  Test.Schema in 'Test.Schema.pas',
  Test.Predicates in 'Test.Predicates.pas',
  Test.Expressions in 'Test.Expressions.pas',
  Test.Raw in 'Test.Raw.pas',
  Test.Changes in 'Test.Changes.pas',
  Test.TypedColumns in 'Test.TypedColumns.pas',
  Test.TypeValidation in 'Test.TypeValidation.pas',
  Test.JsonLists in 'Test.JsonLists.pas',
  Test.PostgreSql in 'Test.PostgreSql.pas',
  Test.Firebird in 'Test.Firebird.pas',
  Test.InterBase in 'Test.InterBase.pas',
  Test.LargeLists in 'Test.LargeLists.pas',
  Test.Params in 'Test.Params.pas',
  Test.PreparedCheck in 'Test.PreparedCheck.pas',
  Test.UtcNow in 'Test.UtcNow.pas',
  Test.Subqueries in 'Test.Subqueries.pas';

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
