{*
 * Test.Decimals
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TDecimalTests — high-precision decimals given as FMTBcd values.
 *}

unit Test.Decimals;

interface

uses
  System.SysUtils, Data.FmtBcd, DUnitX.TestFramework, TypedSql;

type
  [TestFixture]
  TDecimalTests = class
  private
    function Source: ISqlMetadataSource;
    function Bound(const AColumn, AValue: string; const ADialect: ISqlDialect;
      AWithMetadata: Boolean = True): string;
    procedure Rejects(const AColumn, AValue: string; const ADialect: ISqlDialect;
      AWithMetadata: Boolean = True);
  public
    [Test] procedure TextRounding;
    [Test] procedure DecimalColumn;
    [Test] procedure MoneyColumn;
    [Test] procedure IntegerColumn;
    [Test] procedure FloatingColumns;
    [Test] procedure WithoutMetadata;
    [Test] procedure OtherColumnsRaise;
    [Test] procedure ValueTextIsInvariant;
    [Test] procedure OverloadsAndArithmetic;
  end;

implementation

uses
  System.Variants, Data.DB, TypedSql.Statement, TypedSql.Dialects, Test.Support;

const
  Long = '1234567890123456789012345678.0123456789';

function Dec_(const AText: string): Variant;
begin
  Result := VarFMTBcdCreate(StrToBcd(AText, TFormatSettings.Invariant));
end;

function TDecimalTests.Source: ISqlMetadataSource;
begin
  var Info := Default(TSqlTableInfo);
  Info.Name := 'T';
  Info.Columns := [Col('Wide', ftFMTBcd, 0, 38, 10), Col('Short', ftFMTBcd, 0, 6, 2),
    Col('Price', ftBCD, 0, 19, 4), Col('Count', ftInteger), Col('Ratio', ftFloat), Col('Name', ftWideString, 20)];
  var Memory := TSqlMemoryMetadata.Create;
  Memory.Add(Info);
  Result := Memory;
end;

function TDecimalTests.Bound(const AColumn, AValue: string; const ADialect: ISqlDialect;
  AWithMetadata: Boolean): string;
begin
  var Metadata: ISqlMetadataSource := nil;
  if AWithMetadata then
    Metadata := Source;
  var T := TSqlTable.Create('T');
  Result := TSql.SelectFrom(T).Where(T.Column(AColumn) = Dec_(AValue)).Build(ADialect, Metadata).Params[0].Describe;
end;

procedure TDecimalTests.Rejects(const AColumn, AValue: string; const ADialect: ISqlDialect;
  AWithMetadata: Boolean);
begin
  var Column := AColumn;
  var Value := AValue;
  var Dialect := ADialect;
  var WithMetadata := AWithMetadata;
  CheckRaises(
    procedure
    begin
      Bound(Column, Value, Dialect, WithMetadata);
    end);
end;

procedure TDecimalTests.TextRounding;
begin
  Assert.AreEqual('1.000001', SqlRoundDecimalText('1.0000005', 6));
  Assert.AreEqual('-1', SqlRoundDecimalText('-0.5', 0));
  Assert.AreEqual('10', SqlRoundDecimalText('9.9995', 3));
  Assert.AreEqual('0', SqlRoundDecimalText('-0.0001', 2));
  Assert.AreEqual('12.5', SqlRoundDecimalText('0012.5000', 6));
  Assert.AreEqual('0.05', SqlRoundDecimalText('.05', 4));
  Assert.AreEqual(Long, SqlRoundDecimalText(Long, 10));
end;

procedure TDecimalTests.DecimalColumn;
begin
  Assert.AreEqual(':p1 ftFMTBcd precision=38 scale=10 value=' + Long, Bound('Wide', Long, SqlServerDialect));
  Assert.AreEqual(':p1 ftFMTBcd precision=6 scale=2 value=1234.57', Bound('Short', '1234.5678', SqlServerDialect));
  Rejects('Short', '12345.6', SqlServerDialect);
  Rejects('Short', '9999.999', SqlServerDialect);   // rounds up beyond the column
end;

procedure TDecimalTests.MoneyColumn;
begin
  Assert.AreEqual(':p1 ftBCD precision=19 scale=4 value=922337203685477.5807',
    Bound('Price', '922337203685477.5807', SqlServerDialect));
  Assert.AreEqual(':p1 ftBCD precision=19 scale=4 value=1.2346', Bound('Price', '1.23456', SqlServerDialect));
  Rejects('Price', '922337203685478', SqlServerDialect);
end;

procedure TDecimalTests.IntegerColumn;
begin
  Assert.AreEqual(':p1 ftInteger value=42', Bound('Count', '42.000', SqlServerDialect));
  Rejects('Count', '42.5', SqlServerDialect);
  Rejects('Count', '3000000000', SqlServerDialect);
end;

procedure TDecimalTests.FloatingColumns;
begin
  Assert.AreEqual(':p1 ftFloat value=1.25', Bound('Ratio', '1.25', SqlServerDialect));
  Assert.AreEqual(':p1 ftFloat value=0.1', Bound('Ratio', '0.1', SQLiteDialect));
  Rejects('Ratio', '0.1234567890123456789', SqlServerDialect);
  Rejects('Ratio', Long, SQLiteDialect);
end;

procedure TDecimalTests.WithoutMetadata;
begin
  Assert.AreEqual(':p1 ftFMTBcd precision=38 scale=10 value=' + Long, Bound('X', Long, SqlServerDialect, False));
  Assert.AreEqual(':p1 ftFMTBcd precision=3 scale=3 value=0.125', Bound('X', '0.125', SqlServerDialect, False));
  Assert.AreEqual(':p1 ftFloat value=0.125', Bound('X', '0.125', SQLiteDialect, False));
  Rejects('X', Long, SQLiteDialect, False);
end;

procedure TDecimalTests.OtherColumnsRaise;
begin
  Rejects('Name', '1', SqlServerDialect);
end;

procedure TDecimalTests.ValueTextIsInvariant;
begin
  var Before := FormatSettings.DecimalSeparator;
  FormatSettings.DecimalSeparator := ',';
  try
    Assert.AreEqual(':p1 ftFMTBcd precision=6 scale=2 value=1.5', Bound('Short', '1.50', SqlServerDialect));
  finally
    FormatSettings.DecimalSeparator := Before;
  end;
end;

procedure TDecimalTests.OverloadsAndArithmetic;
begin
  var T := TSqlTable.Create('T');
  var Wide := T.Column('Wide');
  var Value := StrToBcd(Long, TFormatSettings.Invariant);
  var Filters: TArray<TSqlCondition> := [Wide = Value, Wide <> Value, Wide < Value, Wide <= Value,
    Wide > Value, Wide >= Value];
  for var Filter in Filters do
    Assert.AreEqual(1, Integer(Length(TSql.SelectFrom(T).Where(Filter).Build(SqlServerDialect, Source).Params)));
  Assert.AreEqual(1, Integer(Length(TSql.InsertInto(T).Value(Wide, Value).Build(SqlServerDialect, Source).Params)));
  Assert.AreEqual('UPDATE T SET Wide = :p1', TSql.Update(T).SetValue(Wide, Value).AllRows.AsSql(SqlServerDialect, Source));
  Assert.AreEqual('UPDATE T SET Wide = Wide + :p1',
    TSql.Update(T).SetValue(Wide, Wide + Dec_('1.5')).AllRows.AsSql(SqlServerDialect, Source));
end;

initialization
  TDUnitX.RegisterTestFixture(TDecimalTests);

end.
