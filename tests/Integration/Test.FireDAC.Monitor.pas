{*
 * Test.FireDAC.Monitor
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TStatementRecorder — collects, thread-safely, what FireDAC sends on a monitored connection.
 *}

unit Test.FireDAC.Monitor;

interface

uses
  System.SysUtils, System.Classes, System.SyncObjs, System.Diagnostics, FireDAC.Comp.Client, FireDAC.Moni.Base, FireDAC.Moni.Custom;

type
  /// <summary>Records FireDAC's trace of one connection. FireDAC delivers the trace on a thread of its
  /// own, so the lines are guarded by a lock, and Saw waits until the delivery has gone quiet.</summary>
  TStatementRecorder = class
  private
    FLink: TFDMoniCustomClientLink;
    FLines: TStringList;
    FLock: TCriticalSection;
    FLastArrival: TStopwatch;
    procedure Output(ASender: TFDMoniClientLinkBase; const AClassName, AObjName, AMessage: string);
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>Reconnects the connection with tracing on.</summary>
    procedure Watch(const AConnection: TFDConnection);
    /// <summary>Forgets what was recorded.</summary>
    procedure Clear;
    /// <summary>True when any recorded line contains the text, ignoring case; waits first until no
    /// line has arrived for a short while, because the trace is delivered asynchronously.</summary>
    function Saw(const AText: string): Boolean;
  end;

implementation

constructor TStatementRecorder.Create;
begin
  inherited Create;
  FLines := TStringList.Create;
  FLock := TCriticalSection.Create;
  FLastArrival := TStopwatch.StartNew;
  FLink := TFDMoniCustomClientLink.Create(nil);
  FLink.OnOutput := Output;
  FLink.Tracing := True;
end;

destructor TStatementRecorder.Destroy;
begin
  FLink.Free;
  FLock.Free;
  FLines.Free;
  inherited;
end;

procedure TStatementRecorder.Output(ASender: TFDMoniClientLinkBase; const AClassName, AObjName,
  AMessage: string);
begin
  FLock.Enter;
  try
    FLines.Add(AMessage);
    FLastArrival := TStopwatch.StartNew;
  finally
    FLock.Leave;
  end;
end;

procedure TStatementRecorder.Watch(const AConnection: TFDConnection);
begin
  AConnection.Connected := False;
  AConnection.Params.Values['MonitorBy'] := 'Custom';
  AConnection.Connected := True;
  Clear;
end;

procedure TStatementRecorder.Clear;
begin
  FLock.Enter;
  try
    FLines.Clear;
  finally
    FLock.Leave;
  end;
end;

function TStatementRecorder.Saw(const AText: string): Boolean;
begin
  // the trace is delivered by another thread: give it a moment to catch up with what was just done
  var Waited := TStopwatch.StartNew;
  repeat
    FLock.Enter;
    var Quiet := FLastArrival.ElapsedMilliseconds >= 100;
    FLock.Leave;
    if Quiet then
      Break;
    Sleep(10);
  until Waited.ElapsedMilliseconds > 2000;
  FLock.Enter;
  try
    for var Line in FLines do
      if Pos(LowerCase(AText), LowerCase(Line)) > 0 then
        Exit(True);
    Result := False;
  finally
    FLock.Leave;
  end;
end;

end.
