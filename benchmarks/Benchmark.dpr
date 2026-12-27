{*
 * Benchmark
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * Console program — measures the library against handwritten parameterised queries; run on demand.
 *}

program Benchmark;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  System.IOUtils,
  Winapi.ActiveX,
  FireDAC.Stan.Def,
  FireDAC.Stan.Async,
  FireDAC.DApt,
  FireDAC.Phys.SQLite,
  FireDAC.Phys.SQLiteWrapper.Stat,
  FireDAC.Phys.MSSQL,
  FireDAC.ConsoleUI.Wait,
  Benchmark.Scenarios in 'Benchmark.Scenarios.pas';

begin
  CoInitialize(nil);
  try
    try
      var Report := RunBenchmarks;
      Writeln(Report);
      if ParamStr(1) <> '' then
        TFile.WriteAllText(ParamStr(1), Report, TEncoding.UTF8);
    except
      on E: Exception do
      begin
        Writeln(E.ClassName, ': ', E.Message);
        ExitCode := 1;
      end;
    end;
  finally
    CoUninitialize;
  end;
end.
