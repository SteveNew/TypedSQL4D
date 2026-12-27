{*
 * TypedSql.JsonLists
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TrySqlJsonArray — writing the typed values of a long IsIn list as JSON.
 *}

unit TypedSql.JsonLists;

interface

uses
  System.SysUtils, System.Variants, System.Math, Data.DB, Data.FmtBcd,
  TypedSql.Statement, TypedSql.Metadata, TypedSql.Dialects;

const
  /// <summary>A list with more values than this is sent as JSON.</summary>
  SqlListThreshold = 500;

/// <summary>Writes ACount parameter values, from AFirst on, as a JSON array that the database
/// reads back as the same values; False when one of them cannot be carried that way.</summary>
function TrySqlJsonArray(const AParams: TArray<TSqlParam>; AFirst, ACount: Integer;
  const ADialect: ISqlDialect; out AJson: string): Boolean;

implementation

const
  // a little inside the range of Currency; larger doubles are left to the driver to refuse
  LargestMoney = 9.2E14;

function TryQuoted(const AText: string; ABuilder: TStringBuilder): Boolean;
begin
  ABuilder.Append('"');
  for var Ch in AText do
    case Ch of
      // the databases' JSON readers end a text at the first #0
      #0:
        Exit(False);
      #1..#31:
        ABuilder.Append('\u').Append(IntToHex(Ord(Ch), 4));
      '"', '\':
        ABuilder.Append('\').Append(Ch);
    else
      ABuilder.Append(Ch);
    end;
  ABuilder.Append('"');
  Result := True;
end;

/// The exact digits of a number held in a decimal or money parameter; a Double is rounded at
/// AScale, as the drivers do with it.
function DecimalText(const AValue: Variant; AScale: Integer): string;
begin
  if VarIsFMTBcd(AValue) then
    Result := SqlBcdText(AValue)
  else if VarType(AValue) = varCurrency then
    Result := CurrToStr(AValue, TFormatSettings.Invariant)
  else if VarType(AValue) in [varSingle, varDouble] then
    Result := SqlDecimalText(AValue, AScale)
  else
    Result := VarToStr(AValue);
end;

function TryValue(const AParam: TSqlParam; const ADialect: ISqlDialect; ABuilder: TStringBuilder): Boolean;
begin
  var Value := AParam.Value;
  if VarIsNull(Value) or VarIsEmpty(Value) then
    Exit(False);
  var Invariant := TFormatSettings.Invariant;
  Result := True;
  case AParam.DataType of
    ftString, ftFixedChar, ftMemo, ftWideString, ftFixedWideChar, ftWideMemo:
      Result := TryQuoted(VarToStr(Value), ABuilder);
    ftSmallint, ftInteger, ftWord, ftShortint, ftByte, ftLargeint, ftAutoInc, ftLongWord:
      ABuilder.Append(VarToStr(Value));
    ftBoolean:
      ABuilder.Append(Ord(Boolean(Value)));
    ftBCD, ftCurrency:
      if VarType(Value) in [varSingle, varDouble] then
      begin
        // as the drivers make money of a Double: from its binary value, not its decimal text
        var Number: Double := Value;
        if not (Abs(Number) <= LargestMoney) then
          Exit(False);
        var Money: Currency := Number;
        ABuilder.Append(CurrToStr(Money, Invariant));
      end
      else
        ABuilder.Append(DecimalText(Value, 4));
    ftFMTBcd:
      // as text: a JSON reader might take a long number through floating point
      Result := TryQuoted(DecimalText(Value, AParam.Scale), ABuilder);
    ftDate:
      Result := TryQuoted(FormatDateTime('yyyy-mm-dd', VarToDateTime(Value), Invariant), ABuilder);
    ftDateTime, ftTimeStamp:
      begin
        // the form is the database's own: what it reads back as the same value
        Result := TryQuoted(ADialect.JsonDateTime(VarToDateTime(Value)), ABuilder);
      end;
    ftTime:
      Result := ADialect.JsonCarriesTime and
        TryQuoted(FormatDateTime('hh:nn:ss.zzz', VarToDateTime(Value), Invariant), ABuilder);
    ftGuid:
      // some databases hold a GUID in a form that text cannot reproduce
      Result := ADialect.JsonCarriesGuid and
        TryQuoted(VarToStr(Value).Trim(['{', '}']), ABuilder);
  else
    // floating point among them: Delphi's Win64 formatting does not give back the same Double for
    // every value, so those stay binary parameters
    Result := False;
  end;
end;

function TrySqlJsonArray(const AParams: TArray<TSqlParam>; AFirst, ACount: Integer;
  const ADialect: ISqlDialect; out AJson: string): Boolean;
begin
  AJson := '';
  var Builder := TStringBuilder.Create;
  try
    Builder.Append('[');
    for var I := AFirst to AFirst + ACount - 1 do
    begin
      if I > AFirst then
        Builder.Append(',');
      if not TryValue(AParams[I], ADialect, Builder) then
        Exit(False);
    end;
    Builder.Append(']');
    AJson := Builder.ToString;
    Result := True;
  finally
    Builder.Free;
  end;
end;

end.
