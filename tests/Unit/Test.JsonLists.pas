{*
 * Test.JsonLists
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TJsonListTests — the JSON text and the SQL Server type of a long IsIn list.
 *}

unit Test.JsonLists;

interface

uses
  System.SysUtils, System.Variants, System.Math, Data.DB, Data.FmtBcd, DUnitX.TestFramework,
  TypedSql.Statement, TypedSql.Metadata, TypedSql.Dialects, TypedSql.JsonLists, TypedSql.ListTypes, Test.Support;

type
  [TestFixture]
  TJsonListTests = class
  private
    function P(AType: TFieldType; const AValue: Variant; ASize: Integer = 0; APrecision: Integer = 0;
      AScale: Integer = 0): TSqlParam;
    procedure Json(const AParams: TArray<TSqlParam>; const AExpected: string; ADialect: ISqlDialect);
    procedure Both(const AParams: TArray<TSqlParam>; const AExpected: string);
    procedure Refused(const AParam: TSqlParam; ADialect: ISqlDialect);
    procedure Typed(const AColumn: TSqlColumnInfo; const AParams: TArray<TSqlParam>; const AExpected: string);
    procedure Untyped(const AColumn: TSqlColumnInfo; const AParams: TArray<TSqlParam>);
  public
    [Test] procedure NumbersAndBooleans;
    [Test] procedure Decimals;
    [Test] procedure TextIsEscaped;
    [Test] procedure DatesAndGuids;
    [Test] procedure WhatJsonCannotCarry;
    [Test] procedure OnlyTheAskedPartIsWritten;
    [Test] procedure TypeFromAColumn;
    [Test] procedure TextTypeFitsTheLongestValue;
    [Test] procedure AnsiTextTypeFitsTheBytes;
    [Test] procedure DoubleBecomesMoneyAsTheDriversDoIt;
    [Test] procedure TypeFromTheValues;
    [Test] procedure NoTypeForAMixture;
  end;

implementation

const
  NoColumn: TSqlColumnInfo = ();

function TJsonListTests.P(AType: TFieldType; const AValue: Variant; ASize, APrecision, AScale: Integer): TSqlParam;
begin
  Result := Default(TSqlParam);
  Result.DataType := AType;
  Result.Value := AValue;
  Result.Size := ASize;
  Result.Precision := APrecision;
  Result.Scale := AScale;
end;

procedure TJsonListTests.Json(const AParams: TArray<TSqlParam>; const AExpected: string; ADialect: ISqlDialect);
begin
  var Text: string;
  Assert.IsTrue(TrySqlJsonArray(AParams, 0, Length(AParams), ADialect, Text), 'not written: ' + AExpected);
  Assert.AreEqual(AExpected, Text, False);
end;

procedure TJsonListTests.Both(const AParams: TArray<TSqlParam>; const AExpected: string);
begin
  Json(AParams, AExpected, SqlServerDialect);
  Json(AParams, AExpected, SQLiteDialect);
end;

procedure TJsonListTests.Refused(const AParam: TSqlParam; ADialect: ISqlDialect);
begin
  var Text: string;
  Assert.IsFalse(TrySqlJsonArray([AParam], 0, 1, ADialect, Text), AParam.Describe);
end;

procedure TJsonListTests.Typed(const AColumn: TSqlColumnInfo; const AParams: TArray<TSqlParam>;
  const AExpected: string);
begin
  var Name: string;
  Assert.IsTrue(TrySqlServerListType(AParams, AColumn, Name), 'no type: ' + AExpected);
  Assert.AreEqual(AExpected, Name, False);
end;

procedure TJsonListTests.Untyped(const AColumn: TSqlColumnInfo; const AParams: TArray<TSqlParam>);
begin
  var Name: string;
  Assert.IsFalse(TrySqlServerListType(AParams, AColumn, Name), 'got ' + Name);
end;

procedure TJsonListTests.NumbersAndBooleans;
begin
  Both([P(ftInteger, 1), P(ftLargeint, Int64(9223372036854775807))], '[1,9223372036854775807]');
  Both([P(ftBoolean, True), P(ftBoolean, False)], '[1,0]');
end;

procedure TJsonListTests.Decimals;
begin
  var Money: Currency := 12.3456;
  Json([P(ftBCD, Money, 0, 19, 4)], '[12.3456]', SqlServerDialect);
  var Large := VarFMTBcdCreate(StrToBcd('12345678901234567890.12', TFormatSettings.Invariant));
  Json([P(ftFMTBcd, Large, 0, 38, 2)], '["12345678901234567890.12"]', SqlServerDialect);
  var Rounded: Double := 999.9995;
  Json([P(ftFMTBcd, Rounded, 0, 10, 3)], '["1000"]', SqlServerDialect);
end;

procedure TJsonListTests.TextIsEscaped;
begin
  Both([P(ftWideString, 'a"b\c' + #10 + 'æ')], '["a\"b\\c\u000Aæ"]');
end;

procedure TJsonListTests.DatesAndGuids;
begin
  var Day := EncodeDate(2026, 12, 5);
  var Afternoon := Day + EncodeTime(13, 0, 0, 0);
  var Exact := Day + EncodeTime(13, 14, 15, 16);
  Both([P(ftDate, VarFromDateTime(Afternoon))], '["2026-12-05"]');
  Json([P(ftDateTime, VarFromDateTime(Day))], '["2026-12-05T00:00:00.000"]', SqlServerDialect);
  Json([P(ftDateTime, VarFromDateTime(Day))], '["2026-12-05"]', SQLiteDialect);
  Json([P(ftDateTime, VarFromDateTime(Exact))], '["2026-12-05 13:14:15.016"]', SQLiteDialect);
  Json([P(ftTime, VarFromDateTime(Frac(Exact)))], '["13:14:15.016"]', SqlServerDialect);
  Json([P(ftGuid, '{11111111-2222-3333-4444-555555555555}')],
    '["11111111-2222-3333-4444-555555555555"]', SqlServerDialect);
end;

procedure TJsonListTests.WhatJsonCannotCarry;
begin
  Refused(P(ftBlob, 'x'), SqlServerDialect);
  Refused(P(ftBlob, 'x'), SQLiteDialect);
  Refused(P(ftGuid, '{11111111-2222-3333-4444-555555555555}'), SQLiteDialect);
  Refused(P(ftTime, VarFromDateTime(0.5)), SQLiteDialect);
  // a Double cannot be written exactly on every platform
  Refused(P(ftFloat, 1.5), SqlServerDialect);
  Refused(P(ftFloat, 1.5), SQLiteDialect);
  Refused(P(ftSingle, 1.5), SqlServerDialect);
  Refused(P(ftWideString, 'a' + #0 + 'b'), SqlServerDialect);
  Refused(P(ftWideString, 'a' + #0 + 'b'), SQLiteDialect);
end;

procedure TJsonListTests.OnlyTheAskedPartIsWritten;
begin
  var Text: string;
  Assert.IsTrue(TrySqlJsonArray([P(ftInteger, 1), P(ftInteger, 2), P(ftInteger, 3), P(ftInteger, 4)],
    1, 2, SQLiteDialect, Text));
  Assert.AreEqual('[2,3]', Text);
end;

procedure TJsonListTests.TypeFromAColumn;
begin
  var One: TArray<TSqlParam> := [P(ftInteger, 1)];
  Typed(Col('c', ftByte), One, 'tinyint');
  Typed(Col('c', ftSmallint), One, 'smallint');
  Typed(Col('c', ftInteger), One, 'int');
  Typed(Col('c', ftLargeint), One, 'bigint');
  Typed(Col('c', ftBoolean), One, 'bit');
  Typed(Col('c', ftFloat), [P(ftLargeint, 1)], 'float');
  Typed(Col('c', ftSingle), One, 'real');
  Typed(Col('c', ftBCD, 0, 19, 4), One, 'money');
  Typed(Col('c', ftFMTBcd, 0, 10, 2), One, 'decimal(10,2)');
  Typed(Col('c', ftDate), One, 'date');
  Typed(Col('c', ftTime), One, 'time');
  Typed(Col('c', ftDateTime), One, 'datetime2(7)');
  var Old := Col('c', ftDateTime);
  Old.CastType := 'datetime';
  Typed(Old, One, 'datetime');
  Typed(Col('c', ftGuid), One, 'uniqueidentifier');
  Untyped(Col('c', ftBlob), [P(ftBlob, 'x')]);
end;

procedure TJsonListTests.TextTypeFitsTheLongestValue;
begin
  Typed(Col('c', ftString, 30), [P(ftString, 'a', 30)], 'varchar(30)');
  Typed(Col('c', ftString, 30), [P(ftString, 'a', 30), P(ftString, 'b', 40)], 'varchar(40)');
  Typed(Col('c', ftWideString, 50), [P(ftWideString, 'a', 50)], 'nvarchar(50)');
  Typed(Col('c', ftWideString, 50), [P(ftWideString, 'a', 50), P(ftWideString, 'b', 0)], 'nvarchar(max)');
  Typed(Col('c', ftWideMemo), [P(ftWideMemo, 'a', 0)], 'nvarchar(max)');
end;

procedure TJsonListTests.AnsiTextTypeFitsTheBytes;
begin
  // with a UTF-8 or double-byte database collation one character takes up to three bytes, and
  // OPENJSON cuts a text that does not fit without saying so
  Typed(Col('c', ftString, 10), [P(ftString, StringOfChar('æ', 6), 10)], 'varchar(18)');
  Typed(Col('c', ftFixedChar, 10), [P(ftFixedChar, 'a' + StringOfChar('æ', 4), 10)], 'varchar(15)');
  Typed(Col('c', ftString, 30), [P(ftString, 'æ', 30)], 'varchar(30)');
  Typed(Col('c', ftString, 30), [P(ftString, StringOfChar('æ', 3000), 3000)], 'varchar(max)');
  Typed(Col('c', ftWideString, 10), [P(ftWideString, StringOfChar('æ', 6), 10)], 'nvarchar(10)');
end;

procedure TJsonListTests.DoubleBecomesMoneyAsTheDriversDoIt;
begin
  // the binary value rounded to four decimals, not its shortest decimal text
  var Half: Double := 0.03125;
  var Below: Double := 0.00015;
  Json([P(ftBCD, Half, 0, 19, 4), P(ftBCD, Below, 0, 19, 4)], '[0.0312,0.0001]', SqlServerDialect);
  var TooLarge: Double := 1E30;
  Refused(P(ftBCD, TooLarge, 0, 19, 4), SqlServerDialect);
end;

procedure TJsonListTests.TypeFromTheValues;
begin
  Typed(NoColumn, [P(ftInteger, 1)], 'int');
  Typed(NoColumn, [P(ftInteger, 1), P(ftLargeint, 2)], 'bigint');
  Typed(NoColumn, [P(ftWideString, 'a', 4000), P(ftWideString, 'b', 4000)], 'nvarchar(4000)');
  var Value := VarFMTBcdCreate(StrToBcd('1', TFormatSettings.Invariant));
  Typed(NoColumn, [P(ftFMTBcd, Value, 0, 5, 2), P(ftFMTBcd, Value, 0, 6, 0)], 'decimal(8,2)');
end;

procedure TJsonListTests.NoTypeForAMixture;
begin
  var Value := VarFMTBcdCreate(StrToBcd('1', TFormatSettings.Invariant));
  Untyped(NoColumn, [P(ftFMTBcd, Value, 0, 38, 20), P(ftFMTBcd, Value, 0, 38, 0)]);
  Untyped(NoColumn, [P(ftInteger, 1), P(ftWideString, 'a', 4000)]);
  Untyped(NoColumn, [P(ftString, 'a', 4000), P(ftWideString, 'b', 4000)]);
end;

end.
