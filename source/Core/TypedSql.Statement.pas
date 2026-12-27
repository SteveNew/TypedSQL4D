{*
 * TypedSql.Statement
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * ETypedSqlError, TSqlParam, TSqlStatement — the rendered result of a builder: SQL text and typed parameters.
 *}

unit TypedSql.Statement;

interface

uses
  System.SysUtils, System.Variants, Data.DB, Data.FmtBcd;

type
  /// <summary>Raised for every error detected by TypedSQL4D. The message says what to do.</summary>
  ETypedSqlError = class(Exception);

  /// <summary>One parameter of a rendered statement.</summary>
  TSqlParam = record
    /// <summary>Name without the leading colon, e.g. p1.</summary>
    Name: string;
    /// <summary>The value; Null for SQL NULL.</summary>
    Value: Variant;
    /// <summary>The parameter type to assign to the query.</summary>
    DataType: TFieldType;
    /// <summary>String length; 0 when not applicable or unbounded.</summary>
    Size: Integer;
    /// <summary>Decimal precision; 0 when not applicable.</summary>
    Precision: Integer;
    /// <summary>Decimal scale; 0 when not applicable.</summary>
    Scale: Integer;
    /// <summary>The value as culture-independent text, for debug output.</summary>
    function ValueText: string;
    /// <summary>Name, type, value and, where they apply, size, precision and scale on one line.</summary>
    function Describe: string;
  end;

  /// <summary>A parameter that stands for a value given later (TSql.Param) rather than now.</summary>
  TSqlPlaceholder = record
    /// <summary>Identifies the TSql.Param it came from; one placeholder used twice has two entries with the same Id.</summary>
    Id: Integer;
    /// <summary>Index in TSqlStatement.Params.</summary>
    ParamIndex: Integer;
    /// <summary>False where the placeholder is compared with a column: NULL would match nothing there.</summary>
    Nullable: Boolean;
    /// <summary>The longest text the target column can be read back with; 0 when not limited or unknown.</summary>
    MaxLength: Integer;
  end;

  /// <summary>SQL text and parameters, ready to be assigned to a query.</summary>
  TSqlStatement = record
    /// <summary>The SQL text with :name parameters.</summary>
    Text: string;
    /// <summary>The parameters in textual order.</summary>
    Params: TArray<TSqlParam>;
    /// <summary>The parameters that are placeholders, whose values are given after rendering.</summary>
    Placeholders: TArray<TSqlPlaceholder>;
    /// <summary>Not empty for an insert whose key is read before the insert (InterBase): the query that
    /// returns the next key. Its result is the value of the parameter KeyParam.</summary>
    KeyQuery: string;
    /// <summary>The name of the parameter that receives the key read by KeyQuery.</summary>
    KeyParam: string;
    /// <summary>The SQL text followed by one line per parameter.</summary>
    function DebugText: string;
  end;

/// <summary>A Double as decimal text rounded half away from zero at AScale, from the shortest
/// digits that identify the value; adapters use it so that all drivers send the same decimal.</summary>
function SqlDecimalText(const AValue: Double; AScale: Integer): string;
/// <summary>Decimal text with a point, rounded half away from zero at AScale, without needless zeros.</summary>
function SqlRoundDecimalText(const AText: string; AScale: Integer): string;
/// <summary>The exact text of an FMTBcd value.</summary>
function SqlBcdText(const AValue: Variant): string;

implementation

uses
  System.TypInfo;

function TSqlParam.ValueText: string;
begin
  var Invariant := TFormatSettings.Invariant;
  if VarIsNull(Value) or VarIsEmpty(Value) then
    Exit('NULL');
  if VarIsFMTBcd(Value) then
    Exit(SqlBcdText(Value));
  if VarIsStr(Value) then
    Exit(QuotedStr(VarToStr(Value)));
  case VarType(Value) of
    varDate:
      Result := FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', VarToDateTime(Value), Invariant);
    varBoolean:
      Result := BoolToStr(Boolean(Value), True);
    varSingle, varDouble:
      Result := FloatToStr(Double(Value), Invariant);
    varCurrency:
      Result := CurrToStr(Currency(Value), Invariant);
  else
    Result := VarToStr(Value);
  end;
end;

function TSqlParam.Describe: string;
begin
  Result := Format(':%s %s', [Name, GetEnumName(TypeInfo(TFieldType), Ord(DataType))]);
  if Size > 0 then
    Result := Result + Format(' size=%d', [Size]);
  if (Precision > 0) or (Scale > 0) then
    Result := Result + Format(' precision=%d scale=%d', [Precision, Scale]);
  Result := Result + ' value=' + ValueText;
end;

function TSqlStatement.DebugText: string;
begin
  Result := Text;
  for var I := 0 to High(Params) do
  begin
    var Line := Params[I].Describe;
    for var Placeholder in Placeholders do
      if Placeholder.ParamIndex = I then
        Line := Copy(Line, 1, Length(Line) - Length('NULL')) + '<not set>';
    Result := Result + sLineBreak + Line;
  end;
end;

function SqlRoundDecimalText(const AText: string; AScale: Integer): string;
begin
  var Text := Trim(AText);
  var Negative := Text.StartsWith('-');
  if Negative or Text.StartsWith('+') then
    Delete(Text, 1, 1);
  var Dot := Pos('.', Text);
  var Point := Length(Text);
  if Dot > 0 then
  begin
    Delete(Text, Dot, 1);
    Point := Dot - 1;
  end;
  var Digits := Text;

  // round half away from zero at the scale
  var Keep := Point + AScale;
  if Keep < 0 then
    Exit('0');
  if Keep < Length(Digits) then
  begin
    var Up := Digits[Keep + 1] >= '5';
    SetLength(Digits, Keep);
    if Up then
    begin
      var I := Keep;
      while (I > 0) and (Digits[I] = '9') do
      begin
        Digits[I] := '0';
        Dec(I);
      end;
      if I > 0 then
        Digits[I] := Succ(Digits[I])
      else
      begin
        Digits := '1' + Digits;
        Inc(Point);
      end;
    end;
  end;

  if Length(Digits) < Point then
    Digits := Digits + StringOfChar('0', Point - Length(Digits));
  var Whole := Copy(Digits, 1, Point);
  while (Whole <> '') and (Whole[1] = '0') do
    Delete(Whole, 1, 1);
  if Whole = '' then
    Whole := '0';
  var Fraction := Copy(Digits, Point + 1, MaxInt);
  while (Fraction <> '') and (Fraction[Length(Fraction)] = '0') do
    SetLength(Fraction, Length(Fraction) - 1);
  Result := Whole;
  if Fraction <> '' then
    Result := Result + '.' + Fraction;
  if Negative and (Result <> '0') then
    Result := '-' + Result;
end;

function SqlDecimalText(const AValue: Double; AScale: Integer): string;
begin
  var Invariant := TFormatSettings.Invariant;
  if AValue = 0 then
    Exit('0');
  // the shortest text that reads back as the same Double
  var Text := '';
  for var Precision := 15 to 17 do
  begin
    Text := FloatToStrF(Abs(AValue), ffExponent, Precision, 0, Invariant);
    var Back: Double := StrToFloat(Text, Invariant);
    if Back = Abs(AValue) then
      Break;
  end;
  // written out without an exponent
  var Split := Pos('E', Text);
  var Digits := StringReplace(Copy(Text, 1, Split - 1), '.', '', []);
  var Point := StrToInt(Copy(Text, Split + 1, MaxInt)) + 1;
  if Point <= 0 then
    Digits := '0.' + StringOfChar('0', -Point) + Digits
  else if Point >= Length(Digits) then
    Digits := Digits + StringOfChar('0', Point - Length(Digits))
  else
    Insert('.', Digits, Point + 1);
  if AValue < 0 then
    Digits := '-' + Digits;
  Result := SqlRoundDecimalText(Digits, AScale);
end;

function SqlBcdText(const AValue: Variant): string;
begin
  Result := SqlRoundDecimalText(BcdToStr(VarToBcd(AValue), TFormatSettings.Invariant), 100);
end;

end.
