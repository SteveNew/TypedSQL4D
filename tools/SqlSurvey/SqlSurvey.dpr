{*
 * SqlSurvey
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * Console program — surveys the SQL in a Delphi code base without compiling it.
 *}

program SqlSurvey;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Survey.Source in 'Survey.Source.pas',
  Survey.Sql in 'Survey.Sql.pas',
  Survey.Collect in 'Survey.Collect.pas',
  Survey.Trace in 'Survey.Trace.pas',
  Survey.Report in 'Survey.Report.pas';

begin
  var Arguments: TArray<string>;
  SetLength(Arguments, ParamCount);
  for var I := 1 to ParamCount do
    Arguments[I - 1] := ParamStr(I);
  ExitCode := RunSurvey(Arguments,
    procedure(ALine: string)
    begin
      Writeln(ALine);
    end);
end.
