{*
 * Test.SQLiteTypes
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TSQLiteTypeTests — declared SQLite column types and columns of unknown type.
 *}

unit Test.SQLiteTypes;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TSQLiteTypeTests = class
  private
    procedure Check(const ADeclared, AExpected: string);
  public
    [Test] procedure Integers;
    [Test] procedure Text;
    [Test] procedure Numbers;
    [Test] procedure DatesAndOthers;
    [Test] procedure UnknownTypeUsesInference;
    [Test] procedure ReadableTextLengths;
    [Test] procedure TooLongAssignmentsRaise;
  end;

implementation

uses
  System.SysUtils, System.TypInfo, Data.DB, TypedSql, TypedSql.Dialects, Test.Support;

procedure TSQLiteTypeTests.Check(const ADeclared, AExpected: string);
begin
  var Column := SQLiteColumnInfo('x', ADeclared);
  Assert.AreEqual('x', Column.Name);
  Assert.AreEqual(AExpected, GetEnumName(TypeInfo(TFieldType), Ord(Column.DataType)) + ' ' +
    IntToStr(Column.Size), False, ADeclared);
end;

procedure TSQLiteTypeTests.Integers;
begin
  Check('INTEGER', 'ftLargeint 0');
  Check('int', 'ftLargeint 0');
  Check('BIGINT', 'ftLargeint 0');
  Check('TINYINT', 'ftLargeint 0');
end;

procedure TSQLiteTypeTests.Text;
begin
  Check('VARCHAR(30)', 'ftWideString 30');
  Check('nvarchar ( 50 )', 'ftWideString 50');
  Check('CHAR(10)', 'ftWideString 10');
  Check('NCHAR(2)', 'ftWideString 2');
  Check('VARCHAR', 'ftWideMemo 0');
  Check('TEXT', 'ftWideMemo 0');
  Check('CLOB', 'ftWideMemo 0');
  Check('NTEXT', 'ftWideMemo 0');
end;

procedure TSQLiteTypeTests.Numbers;
begin
  Check('REAL', 'ftFloat 0');
  Check('FLOAT', 'ftFloat 0');
  Check('DOUBLE PRECISION', 'ftFloat 0');
  Check('DECIMAL(10,6)', 'ftFloat 0');
  Check('NUMERIC', 'ftFloat 0');
  Check('MONEY', 'ftFloat 0');
end;

procedure TSQLiteTypeTests.DatesAndOthers;
begin
  Check('DATETIME', 'ftDateTime 0');
  Check('timestamp', 'ftDateTime 0');
  Check('DATE', 'ftDate 0');
  Check('TIME', 'ftTime 0');
  Check('BOOLEAN', 'ftBoolean 0');
  Check('BOOL', 'ftBoolean 0');
  Check('GUID', 'ftGuid 0');
  Check('UNIQUEIDENTIFIER', 'ftGuid 0');
  Check('BLOB', 'ftBlob 0');
  Check('', 'ftUnknown 0');
  Check('SOMETHING', 'ftUnknown 0');
end;

procedure TSQLiteTypeTests.UnknownTypeUsesInference;
begin
  var Info := Default(TSqlTableInfo);
  Info.Name := 'Customer';
  Info.Columns := [SQLiteColumnInfo('Xx', '')];
  var Memory := TSqlMemoryMetadata.Create;
  Memory.Add(Info);
  var Source: ISqlMetadataSource := Memory;
  var C := TSqlTable.Create('Customer', 'c');
  var Statement := TSql.SelectFrom(C).Where(C.Column('XX') = 5).Build(SQLiteDialect, Source);
  Assert.AreEqual('SELECT c.* FROM Customer c WHERE c.Xx = :p1', Statement.Text, False);
  Assert.AreEqual(':p1 ftInteger value=5', Params(Statement), False);
  var X := C.Column('X');
  var Plain := TSqlTable.Create('Customer');
  Assert.AreEqual('UPDATE Customer SET Xx = Xx + :p1',
    TSql.Update(Plain).SetValue(Plain.Column('Xx'), Plain.Column('Xx') + 1).AllRows
      .AsSql(SQLiteDialect, Source), False);
  Assert.AreEqual(':p1 ftWideString size=4000 value=''a%''',
    Params(TSql.SelectFrom(C).Where(C.Column('Xx').Like('a%')).Build(SQLiteDialect, Source)), False);
end;

procedure TSQLiteTypeTests.ReadableTextLengths;

  procedure Limit(const ADeclared: string; AExpected: Integer);
  begin
    Assert.AreEqual(AExpected, SQLiteColumnInfo('x', ADeclared).MaxLength, ADeclared);
  end;

begin
  // what FireDAC can read back, although SQLite stores any length
  Limit('NVARCHAR(50)', 50);
  Limit('CHAR(10)', 10);
  Limit('TEXT(20)', 20);
  Limit('VARCHAR', 32767);
  Limit('NVARCHAR', 32767);
  Limit('CHAR', 32767);
  Limit('NCHAR', 1);
  Limit('', 32767);
  Limit('STRING', 32767);
  Limit('TEXT', 0);
  Limit('CLOB', 0);
  Limit('NTEXT', 0);
  Limit('INTEGER', 0);
  Limit('BLOB', 0);
end;

procedure TSQLiteTypeTests.TooLongAssignmentsRaise;
begin
  var Info := Default(TSqlTableInfo);
  Info.Name := 'T';
  Info.Columns := [SQLiteColumnInfo('Short', 'NVARCHAR(3)'), SQLiteColumnInfo('Free', '')];
  var Memory := TSqlMemoryMetadata.Create;
  Memory.Add(Info);
  var Source: ISqlMetadataSource := Memory;
  var T := TSqlTable.Create('T');
  var Insert: ISqlStatement := TSql.InsertInto(T).Value(T.Column('Short'), 'abcd');
  CheckRaises(procedure begin Insert.Build(SQLiteDialect, Source); end, 'T.Short');
  var Update: ISqlStatement := TSql.Update(T).SetValue(T.Column('Short'), 'abcd').AllRows;
  CheckRaises(procedure begin Update.Build(SQLiteDialect, Source); end, 'at most 3');
  var Untyped: ISqlStatement := TSql.InsertInto(T).Value(T.Column('Free'), StringOfChar('x', 32768));
  CheckRaises(procedure begin Untyped.Build(SQLiteDialect, Source); end, 'T.Free');
  TSql.InsertInto(T).Value(T.Column('Short'), 'abc').Value(T.Column('Free'), 12345678).Build(SQLiteDialect, Source);
  // comparing stores nothing, so any length is fine
  TSql.SelectFrom(T).Where(T.Column('Short') = 'abcdefgh').Build(SQLiteDialect, Source);
end;

initialization
  TDUnitX.RegisterTestFixture(TSQLiteTypeTests);

end.
