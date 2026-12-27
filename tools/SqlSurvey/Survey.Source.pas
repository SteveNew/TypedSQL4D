{*
 * Survey.Source
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TToken, Tokenize, TryReadSource, CountReads — reading Delphi sources and text forms without compiling them, and
 * counting how they read the fields of a result.
 *}

unit Survey.Source;

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.Character, System.Generics.Collections;

type
  /// <summary>What a token is.</summary>
  TTokenKind = (tkIdentifier, tkString, tkNumber, tkSymbol);

  /// <summary>One token of a source file. A string token holds its value, not its source form.</summary>
  TToken = record
    /// <summary>What it is.</summary>
    Kind: TTokenKind;
    /// <summary>Its text, or a string's value.</summary>
    Text: string;
    /// <summary>The line it starts on, from 1.</summary>
    Line: Integer;
  end;

  /// <summary>How the code of a file reads the fields of a result.</summary>
  TReadCounts = record
    /// <summary>Calls of FieldByName.</summary>
    FieldByName: Integer;
    /// <summary>Uses of Fields[...].</summary>
    FieldsIndexed: Integer;
    /// <summary>Uses of AsString, AsInteger, AsFloat and the other typed accessors, except on parameters.</summary>
    Accessors: Integer;
  end;

const
  /// <summary>Why a file was skipped: it is a form saved in binary form.</summary>
  SkippedBinaryForm = 'binary form';
  /// <summary>Why a file was skipped: it could not be read.</summary>
  SkippedUnreadable = 'could not be read';

/// <summary>Splits Pascal or text form source into tokens, without comments and directives; all
/// branches of conditional code are kept. Stops at an unterminated string or comment.</summary>
function Tokenize(const ASource: string): TArray<TToken>; overload;
/// <summary>As above; AComplete is False when it stopped before the end.</summary>
function Tokenize(const ASource: string; out AComplete: Boolean): TArray<TToken>; overload;
/// <summary>Reads a file as UTF-8, UTF-16 or ANSI; False with the reason when it cannot be used.</summary>
function TryReadSource(const AFileName: string; out AText, AWhySkipped: string): Boolean;
/// <summary>Counts the field reads in the tokens of one source file: FieldByName, Fields[...] and the typed
/// accessors. An accessor right after ParamByName(...) or Params[...] is a parameter, not a field, and is not
/// counted. An estimate: a field is also written through these, and other names are not followed.</summary>
function CountReads(const ATokens: TArray<TToken>): TReadCounts;

implementation

type
  TScanner = class
  private
    FText: string;
    FPos, FLine: Integer;
    FTokens: TList<TToken>;
    function Peek(AOffset: Integer = 0): Char;
    procedure Advance(ACount: Integer = 1);
    procedure Add(AKind: TTokenKind; const AText: string; ALine: Integer);
    function SkipTo(const AEnd: string): Boolean;
    function AtMultiLine: Boolean;
    function ReadMultiLine(var AValue: string): Boolean;
    function ReadQuoted(var AValue: string): Boolean;
    function ReadCharCode(var AValue: string): Boolean;
    function ReadString: Boolean;
    procedure ReadDoubleQuoted;
    function ReadOne: Boolean;
  public
    function Run(const ASource: string; out AComplete: Boolean): TArray<TToken>;
  end;

function TScanner.Peek(AOffset: Integer): Char;
begin
  if FPos + AOffset <= Length(FText) then
    Result := FText[FPos + AOffset]
  else
    Result := #0;
end;

procedure TScanner.Advance(ACount: Integer);
begin
  for var I := 1 to ACount do
  begin
    if Peek = #10 then
      Inc(FLine);
    Inc(FPos);
  end;
end;

procedure TScanner.Add(AKind: TTokenKind; const AText: string; ALine: Integer);
begin
  var Token: TToken;
  Token.Kind := AKind;
  Token.Text := AText;
  Token.Line := ALine;
  FTokens.Add(Token);
end;

function TScanner.SkipTo(const AEnd: string): Boolean;
begin
  var Found := Pos(AEnd, FText, FPos);
  Result := Found > 0;
  if Result then
    Advance(Found + Length(AEnd) - FPos);
end;

/// Three quotes with nothing but blanks after them on the line.
function TScanner.AtMultiLine: Boolean;
begin
  if (Peek <> '''') or (Peek(1) <> '''') or (Peek(2) <> '''') then
    Exit(False);
  var Offset := 3;
  while CharInSet(Peek(Offset), [' ', #9]) do
    Inc(Offset);
  Result := CharInSet(Peek(Offset), [#13, #10]);
end;

function TScanner.ReadMultiLine(var AValue: string): Boolean;
begin
  if not SkipTo(#10) then
    Exit(False);
  var Lines: TArray<string> := nil;
  while FPos <= Length(FText) do
  begin
    var Stop := Pos(#10, FText, FPos);
    if Stop = 0 then
      Stop := Length(FText) + 1;
    var Line := Copy(FText, FPos, Stop - FPos).TrimRight([#13]);
    if Line.TrimLeft.StartsWith('''''''') then
    begin
      // the closing quotes' indentation is removed from every line
      var Indent := Length(Line) - Length(Line.TrimLeft);
      for var I := 0 to High(Lines) do
        Lines[I] := Copy(Lines[I], Indent + 1, MaxInt);
      AValue := AValue + string.Join(#13#10, Lines);
      Advance(Indent + 3);
      Exit(True);
    end;
    Lines := Lines + [Line];
    Advance(Stop - FPos + 1);
  end;
  Result := False;
end;

function TScanner.ReadQuoted(var AValue: string): Boolean;
begin
  Advance;
  while True do
  begin
    if CharInSet(Peek, [#0, #13, #10]) then
      Exit(False);
    if Peek = '''' then
    begin
      if Peek(1) <> '''' then
      begin
        Advance;
        Exit(True);
      end;
      Advance;
    end;
    AValue := AValue + Peek;
    Advance;
  end;
end;

function TScanner.ReadCharCode(var AValue: string): Boolean;
begin
  Advance;
  var Digits := '';
  if Peek = '$' then
  begin
    Digits := '$';
    Advance;
  end;
  while Peek.IsDigit or ((Digits <> '') and (Digits[1] = '$') and CharInSet(Peek, ['A'..'F', 'a'..'f'])) do
  begin
    Digits := Digits + Peek;
    Advance;
  end;
  var Code := StrToIntDef(Digits, -1);
  Result := (Code >= 0) and (Code <= $10FFFF);
  if not Result then
    Exit;
  if Code <= $FFFF then
    AValue := AValue + Char(Code)
  else
    AValue := AValue + Char.ConvertFromUtf32(Code);
end;

/// Quoted text and character codes written together are one value.
function TScanner.ReadString: Boolean;
begin
  var Line := FLine;
  var Value := '';
  while (Peek = '''') or (Peek = '#') do
  begin
    var Done: Boolean;
    if AtMultiLine then
      Done := ReadMultiLine(Value)
    else if Peek = '''' then
      Done := ReadQuoted(Value)
    else
      Done := ReadCharCode(Value);
    if not Done then
      Exit(False);
  end;
  Add(tkString, Value, Line);
  Result := True;
end;

/// Double quotes occur only in assembler, where they quote a character; a lone one is passed.
procedure TScanner.ReadDoubleQuoted;
begin
  var Offset := 1;
  while not CharInSet(Peek(Offset), ['"', #0, #13, #10]) do
    Inc(Offset);
  if Peek(Offset) = '"' then
    Advance(Offset + 1)
  else
    Advance;
end;

function TScanner.ReadOne: Boolean;
begin
  var Ch := Peek;
  var Line := FLine;
  if Ch <= ' ' then
    Advance
  else if (Ch = '/') and (Peek(1) = '/') then
  begin
    while not CharInSet(Peek, [#0, #10]) do
      Advance;
  end
  else if Ch = '{' then
    Exit(SkipTo('}'))
  else if (Ch = '(') and (Peek(1) = '*') then
  begin
    Advance(2);
    Exit(SkipTo('*)'));
  end
  else if (Ch = '''') or (Ch = '#') then
    Exit(ReadString)
  else if Ch = '"' then
    ReadDoubleQuoted
  else if Ch.IsLetter or (Ch = '_') or ((Ch = '&') and Peek(1).IsLetter) then
  begin
    // &Name is a reserved word used as a name
    if Ch = '&' then
      Advance;
    var Start := FPos;
    while Peek.IsLetterOrDigit or (Peek = '_') do
      Advance;
    Add(tkIdentifier, Copy(FText, Start, FPos - Start), Line);
  end
  else if Ch.IsDigit or (Ch = '$') then
  begin
    var Start := FPos;
    Advance;
    while Peek.IsLetterOrDigit or ((Peek = '.') and Peek(1).IsDigit) do
      Advance;
    Add(tkNumber, Copy(FText, Start, FPos - Start), Line);
  end
  else
  begin
    var Symbol: string := Ch;
    if ((Ch = ':') and (Peek(1) = '=')) or ((Ch = '<') and CharInSet(Peek(1), ['>', '='])) or
      ((Ch = '>') and (Peek(1) = '=')) then
      Symbol := Symbol + Peek(1);
    Advance(Length(Symbol));
    Add(tkSymbol, Symbol, Line);
  end;
  Result := True;
end;

function TScanner.Run(const ASource: string; out AComplete: Boolean): TArray<TToken>;
begin
  FText := ASource;
  FPos := 1;
  FLine := 1;
  FTokens := TList<TToken>.Create;
  try
    AComplete := True;
    while AComplete and (FPos <= Length(FText)) do
      AComplete := ReadOne;
    Result := FTokens.ToArray;
  finally
    FTokens.Free;
  end;
end;

function Tokenize(const ASource: string): TArray<TToken>;
begin
  var Complete: Boolean;
  Result := Tokenize(ASource, Complete);
end;

function Tokenize(const ASource: string; out AComplete: Boolean): TArray<TToken>;
begin
  var Scanner := TScanner.Create;
  try
    Result := Scanner.Run(ASource, AComplete);
  finally
    Scanner.Free;
  end;
end;

function IsUtf8(const ABytes: TBytes): Boolean;
begin
  var I := 0;
  while I < Length(ABytes) do
  begin
    var Lead := ABytes[I];
    var Extra := 0;
    if Lead < $80 then
      Extra := 0
    else if (Lead >= $C2) and (Lead <= $DF) then
      Extra := 1
    else if (Lead >= $E0) and (Lead <= $EF) then
      Extra := 2
    else if (Lead >= $F0) and (Lead <= $F4) then
      Extra := 3
    else
      Exit(False);
    if I + Extra >= Length(ABytes) then
      Exit(False);
    for var K := 1 to Extra do
      if ABytes[I + K] and $C0 <> $80 then
        Exit(False);
    Inc(I, Extra + 1);
  end;
  Result := True;
end;

function TryReadSource(const AFileName: string; out AText, AWhySkipped: string): Boolean;
begin
  AText := '';
  AWhySkipped := '';
  var Bytes: TBytes;
  try
    Bytes := TFile.ReadAllBytes(AFileName);
  except
    on Exception do
    begin
      AWhySkipped := SkippedUnreadable;
      Exit(False);
    end;
  end;
  var Size := Length(Bytes);
  if ((Size >= 4) and (Bytes[0] = Ord('T')) and (Bytes[1] = Ord('P')) and (Bytes[2] = Ord('F')) and
    (Bytes[3] = Ord('0'))) or ((Size >= 2) and (Bytes[0] = $FF) and (Bytes[1] = $0A)) then
  begin
    AWhySkipped := SkippedBinaryForm;
    Exit(False);
  end;
  try
    if (Size >= 3) and (Bytes[0] = $EF) and (Bytes[1] = $BB) and (Bytes[2] = $BF) then
      AText := TEncoding.UTF8.GetString(Bytes, 3, Size - 3)
    else if (Size >= 2) and (Bytes[0] = $FF) and (Bytes[1] = $FE) then
      AText := TEncoding.Unicode.GetString(Bytes, 2, Size - 2)
    else if (Size >= 2) and (Bytes[0] = $FE) and (Bytes[1] = $FF) then
      AText := TEncoding.BigEndianUnicode.GetString(Bytes, 2, Size - 2)
    else if IsUtf8(Bytes) then
      AText := TEncoding.UTF8.GetString(Bytes)
    else
      AText := TEncoding.ANSI.GetString(Bytes);
  except
    on Exception do
    begin
      AWhySkipped := SkippedUnreadable;
      Exit(False);
    end;
  end;
  Result := True;
end;

/// Whether the name is one of the typed accessors of a field or parameter.
function IsAccessor(const AName: string): Boolean;
const
  Names: array[0..16] of string = ('AsString', 'AsWideString', 'AsAnsiString', 'AsInteger', 'AsLargeInt',
    'AsSmallInt', 'AsLongWord', 'AsFloat', 'AsCurrency', 'AsBCD', 'AsDateTime', 'AsDate', 'AsTime', 'AsBoolean',
    'AsVariant', 'AsSQLTimeStamp', 'AsGuid');
begin
  for var Name in Names do
    if SameText(AName, Name) then
      Exit(True);
  Result := False;
end;

/// Whether the dot at ADot follows ParamByName(...) or Params[...], so that the accessor sets a parameter.
function OnParameter(const ATokens: TArray<TToken>; ADot: Integer): Boolean;
begin
  Result := False;
  if ADot < 1 then
    Exit;
  var Close := ATokens[ADot - 1];
  if Close.Kind <> tkSymbol then
    Exit;
  var Open := '';
  if Close.Text = ')' then
    Open := '('
  else if Close.Text = ']' then
    Open := '['
  else
    Exit;
  var Depth := 0;
  for var I := ADot - 1 downto 1 do
  begin
    if (ATokens[I].Kind <> tkSymbol) then
      Continue;
    if ATokens[I].Text = Close.Text then
      Inc(Depth)
    else if ATokens[I].Text = Open then
    begin
      Dec(Depth);
      if Depth = 0 then
      begin
        var Name := ATokens[I - 1];
        Exit((Name.Kind = tkIdentifier) and (SameText(Name.Text, 'ParamByName') or SameText(Name.Text, 'Params')));
      end;
    end;
  end;
end;

function CountReads(const ATokens: TArray<TToken>): TReadCounts;
begin
  Result := Default(TReadCounts);
  for var I := 1 to High(ATokens) do
  begin
    var Token := ATokens[I];
    if (Token.Kind <> tkIdentifier) or (ATokens[I - 1].Kind <> tkSymbol) or (ATokens[I - 1].Text <> '.') then
      Continue;
    var Next := '';
    if (I < High(ATokens)) and (ATokens[I + 1].Kind = tkSymbol) then
      Next := ATokens[I + 1].Text;
    if SameText(Token.Text, 'FieldByName') and (Next = '(') then
      Inc(Result.FieldByName)
    else if SameText(Token.Text, 'Fields') and (Next = '[') then
      Inc(Result.FieldsIndexed)
    else if IsAccessor(Token.Text) and not OnParameter(ATokens, I - 1) then
      Inc(Result.Accessors);
  end;
end;

end.
