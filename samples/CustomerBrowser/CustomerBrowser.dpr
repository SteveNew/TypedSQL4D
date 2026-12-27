{*
 * CustomerBrowser
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * VCL sample — a customer grid with search filters and paging, switchable between ADO and FireDAC.
 *}

program CustomerBrowser;

uses
  System.SysUtils,
  Winapi.ActiveX,
  Vcl.Forms,
  Shop.Schema in '..\Shared\Shop.Schema.pas',
  CustomerBrowser.Data in 'CustomerBrowser.Data.pas',
  CustomerBrowser.Main in 'CustomerBrowser.Main.pas';

begin
  // "/smoke" connects, prepares the tables and reads a page with both drivers, without a window
  if FindCmdLineSwitch('smoke') then
  begin
    CoInitialize(nil);
    try
      try
        SmokeTest;
      except
        on E: Exception do
        begin
          ExitCode := 1;
          if IsConsole then
            Writeln(E.Message);
        end;
      end;
    finally
      CoUninitialize;
    end;
    Exit;
  end;
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  var Form := TBrowserForm.CreateNew(Application);
  try
    Form.Build;
    Form.ShowModal;
  finally
    Form.Free;
  end;
end.
