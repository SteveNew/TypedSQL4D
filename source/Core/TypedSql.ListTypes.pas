{*
 * TypedSql.ListTypes
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TrySqlServerListType, TrySqlPostgreSqlListType — the type a long IsIn list is read back as, per database.
 *}

unit TypedSql.ListTypes;

interface

uses
  Data.DB, TypedSql.Statement, TypedSql.Metadata;

/// <summary>The SQL Server type OPENJSON must read a list as: the column's, or without a column
/// (DataType ftUnknown) one that holds every value; False when there is no such type.</summary>
function TrySqlServerListType(const AParams: TArray<TSqlParam>; const AColumn: TSqlColumnInfo;
  out AType: string): Boolean;
/// <summary>The PostgreSQL type the values of a JSON list are cast to: the column's, or without a column
/// (DataType ftUnknown) one that holds every value; False when there is no such type.</summary>
function TrySqlPostgreSqlListType(const AParams: TArray<TSqlParam>; const AColumn: TSqlColumnInfo;
  out AType: string): Boolean;

implementation

uses
  System.SysUtils, System.Variants, System.Math;

const
  AnsiTexts = [ftString, ftFixedChar, ftMemo];
  WideTexts = [ftWideString, ftFixedWideChar, ftWideMemo];
  Integers = [ftSmallint, ftInteger, ftWord, ftShortint, ftByte, ftLargeint, ftAutoInc, ftLongWord];

/// One type for values that no column describes.
function TryCommonType(const AParams: TArray<TSqlParam>; out AColumn: TSqlColumnInfo): Boolean;
begin
  AColumn := Default(TSqlColumnInfo);
  if Length(AParams) = 0 then
    Exit(False);
  AColumn.DataType := AParams[0].DataType;
  var Whole := 0;
  var Scale := 0;
  for var Param in AParams do
  begin
    if (AColumn.DataType in Integers) and (Param.DataType in Integers) then
    begin
      if Param.DataType = ftLargeint then
        AColumn.DataType := ftLargeint;
    end
    else if Param.DataType <> AColumn.DataType then
      Exit(False);
    Whole := Max(Whole, Param.Precision - Param.Scale);
    Scale := Max(Scale, Param.Scale);
  end;
  if AColumn.DataType = ftFMTBcd then
  begin
    AColumn.Scale := Scale;
    AColumn.Precision := Max(Whole + Scale, 1);
    if AColumn.Precision > 38 then
      Exit(False);
  end;
  Result := True;
end;

/// The most bytes a text can take as varchar: with a UTF-8 or double-byte database collation a
/// character outside ASCII takes up to three.
function AnsiBytes(const AValue: Variant): Integer;
begin
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
    Exit(0);
  var Text := VarToStr(AValue);
  Result := Length(Text);
  for var Ch in Text do
    if Ord(Ch) > 127 then
      Exit(Result * 3);
end;

/// Wide enough for the column and for every value, so that no value is ever cut short: OPENJSON
/// truncates without saying so. A varchar is measured in bytes, an nvarchar in UTF-16 units.
function TextType(const AName: string; ALimit: Integer; const AParams: TArray<TSqlParam>;
  AColumnSize: Integer; AInBytes: Boolean): string;
begin
  var Width := AColumnSize;
  var Unbounded := False;
  for var Param in AParams do
  begin
    Unbounded := Unbounded or (Param.Size = 0);
    Width := Max(Width, Param.Size);
    if AInBytes then
      Width := Max(Width, AnsiBytes(Param.Value));
  end;
  if Unbounded or (Width = 0) or (Width > ALimit) then
    Result := AName + '(max)'
  else
    Result := Format('%s(%d)', [AName, Width]);
end;

function TrySqlServerListType(const AParams: TArray<TSqlParam>; const AColumn: TSqlColumnInfo;
  out AType: string): Boolean;
begin
  AType := '';
  var Column := AColumn;
  if (Column.DataType = ftUnknown) and not TryCommonType(AParams, Column) then
    Exit(False);
  if Column.CastType <> '' then
    AType := Column.CastType
  else if Column.DataType in AnsiTexts then
    AType := TextType('varchar', 8000, AParams, Column.Size, True)
  else if Column.DataType in WideTexts then
    AType := TextType('nvarchar', 4000, AParams, Column.Size, False)
  else
    case Column.DataType of
      ftByte:
        AType := 'tinyint';
      ftShortint, ftSmallint:
        AType := 'smallint';
      ftWord, ftInteger, ftAutoInc:
        AType := 'int';
      ftLongWord, ftLargeint:
        AType := 'bigint';
      ftBoolean:
        AType := 'bit';
      ftFloat:
        AType := 'float';
      ftSingle:
        AType := 'real';
      ftCurrency, ftBCD:
        AType := 'money';
      ftFMTBcd:
        AType := Format('decimal(%d,%d)', [Column.Precision, Column.Scale]);
      ftDate:
        AType := 'date';
      ftTime:
        AType := 'time';
      ftDateTime, ftTimeStamp:
        AType := 'datetime2(7)';
      ftGuid:
        AType := 'uniqueidentifier';
    end;
  Result := AType <> '';
end;

function TrySqlPostgreSqlListType(const AParams: TArray<TSqlParam>; const AColumn: TSqlColumnInfo;
  out AType: string): Boolean;
begin
  AType := '';
  var Column := AColumn;
  if (Column.DataType = ftUnknown) and not TryCommonType(AParams, Column) then
    Exit(False);
  if Column.CastType <> '' then
    AType := Column.CastType
  else if Column.DataType in (AnsiTexts + WideTexts) then
    AType := 'text'
  else
    case Column.DataType of
      ftByte, ftShortint, ftSmallint:
        AType := 'smallint';
      ftWord, ftInteger, ftAutoInc:
        AType := 'integer';
      ftLongWord, ftLargeint:
        AType := 'bigint';
      ftBoolean:
        AType := 'boolean';
      ftFloat:
        AType := 'double precision';
      ftSingle:
        AType := 'real';
      ftCurrency, ftBCD, ftFMTBcd:
        if Column.Precision > 0 then
          AType := Format('numeric(%d,%d)', [Column.Precision, Column.Scale])
        else
          AType := 'numeric(19,4)';
      ftDate:
        AType := 'date';
      ftTime:
        AType := 'time';
      ftDateTime, ftTimeStamp:
        AType := 'timestamp';
      ftGuid:
        AType := 'uuid';
    end;
  Result := AType <> '';
end;

end.
