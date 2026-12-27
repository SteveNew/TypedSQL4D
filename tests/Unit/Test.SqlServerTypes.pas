{*
 * Test.SqlServerTypes
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TSqlServerTypeTests — SQL Server column types, legacy date-times and long strings, without a server.
 *}

unit Test.SqlServerTypes;

interface

uses
  System.SysUtils, DUnitX.TestFramework, TypedSql, TypedSql.Dialects;

type
  [TestFixture]
  TSqlServerTypeTests = class
  private
    procedure Check(const AType: string; ABytes, APrecision, AScale: Integer; const AExpected: string);
    function Source: ISqlMetadataSource;
  public
    [Test] procedure Strings;
    [Test] procedure Numbers;
    [Test] procedure DatesAndOthers;
    [Test] procedure LegacyDateTimesAreCast;
    [Test] procedure LongStringsAreUnbounded;
    [Test] procedure DecimalTextRoundsHalfAwayFromZero;
  end;

implementation

uses
  System.TypInfo, System.Variants, Data.DB, TypedSql.Statement, Test.Support;

procedure TSqlServerTypeTests.Check(const AType: string; ABytes, APrecision, AScale: Integer;
  const AExpected: string);
begin
  var Column := SqlServerColumnInfo('x', AType, ABytes, APrecision, AScale);
  Assert.AreEqual(AExpected, Format('%s %d %d/%d %s', [GetEnumName(TypeInfo(TFieldType), Ord(Column.DataType)),
    Column.Size, Column.Precision, Column.Scale, Column.CastType]).TrimRight, False, AType);
end;

procedure TSqlServerTypeTests.Strings;
begin
  Check('varchar', 30, 0, 0, 'ftString 30 0/0');
  Check('nvarchar', 100, 0, 0, 'ftWideString 50 0/0');
  Check('varchar', -1, 0, 0, 'ftString 0 0/0');
  Check('nvarchar', -1, 0, 0, 'ftWideString 0 0/0');
  Check('char', 10, 0, 0, 'ftFixedChar 10 0/0');
  Check('nchar', 20, 0, 0, 'ftFixedWideChar 10 0/0');
  Check('text', 16, 0, 0, 'ftMemo 0 0/0');
  Check('ntext', 16, 0, 0, 'ftWideMemo 0 0/0');
end;

procedure TSqlServerTypeTests.Numbers;
begin
  Check('tinyint', 1, 3, 0, 'ftByte 0 0/0');
  Check('smallint', 2, 5, 0, 'ftSmallint 0 0/0');
  Check('int', 4, 10, 0, 'ftInteger 0 0/0');
  Check('bigint', 8, 19, 0, 'ftLargeint 0 0/0');
  Check('bit', 1, 1, 0, 'ftBoolean 0 0/0');
  Check('decimal', 9, 18, 6, 'ftFMTBcd 0 18/6');
  Check('numeric', 17, 38, 10, 'ftFMTBcd 0 38/10');
  Check('money', 8, 19, 4, 'ftBCD 0 19/4');
  Check('smallmoney', 4, 10, 4, 'ftBCD 0 10/4');
  Check('float', 8, 53, 0, 'ftFloat 0 0/0');
  Check('real', 4, 24, 0, 'ftSingle 0 0/0');
end;

procedure TSqlServerTypeTests.DatesAndOthers;
begin
  Check('date', 3, 10, 0, 'ftDate 0 0/0');
  Check('time', 5, 16, 7, 'ftTime 0 0/0');
  Check('datetime2', 8, 27, 7, 'ftDateTime 0 0/0');
  Check('datetime', 8, 23, 3, 'ftDateTime 0 0/0 datetime');
  Check('smalldatetime', 4, 16, 0, 'ftDateTime 0 0/0 datetime2(7)');
  Check('uniqueidentifier', 16, 0, 0, 'ftGuid 0 0/0');
  Check('binary', 8, 0, 0, 'ftBlob 0 0/0');
  Check('varbinary', -1, 0, 0, 'ftBlob 0 0/0');
  Check('image', 16, 0, 0, 'ftBlob 0 0/0');
  Check('timestamp', 8, 0, 0, 'ftBlob 0 0/0');
  Assert.IsTrue(SqlServerColumnInfo('x', 'timestamp', 8, 0, 0).Computed);
  Check('datetimeoffset', 10, 34, 7, 'ftUnknown 0 0/0');
  Check('xml', -1, 0, 0, 'ftUnknown 0 0/0');
  Check('sql_variant', 8016, 0, 0, 'ftUnknown 0 0/0');
  Check('', 0, 0, 0, 'ftUnknown 0 0/0');
end;

function TSqlServerTypeTests.Source: ISqlMetadataSource;
begin
  var Info := Default(TSqlTableInfo);
  Info.Name := 'T';
  Info.Columns := [SqlServerColumnInfo('Stamp', 'datetime', 8, 23, 3),
    SqlServerColumnInfo('Name', 'nvarchar', 100, 0, 0), SqlServerColumnInfo('Code', 'varchar', 30, 0, 0)];
  var Memory := TSqlMemoryMetadata.Create;
  Memory.Add(Info);
  Result := Memory;
end;

procedure TSqlServerTypeTests.LegacyDateTimesAreCast;
begin
  var T := TSqlTable.Create('T');
  var Stamp := T.Column('Stamp');
  var Day: TDateTime := EncodeDate(2026, 12, 3);
  Assert.AreEqual('SELECT T.* FROM T WHERE T.Stamp = CAST(:p1 AS datetime) AND T.Stamp IN ' +
    '(CAST(:p2 AS datetime)) AND T.Stamp BETWEEN CAST(:p3 AS datetime) AND CAST(:p4 AS datetime)',
    TSql.SelectFrom(T).Where((Stamp = Day) and Stamp.IsIn([Day]) and Stamp.Between(Day, Day))
      .AsSql(SqlServerDialect, Source), False);
  Assert.AreEqual('UPDATE T SET Stamp = CAST(:p1 AS datetime)',
    TSql.Update(T).SetValue(Stamp, Day).AllRows.AsSql(SqlServerDialect, Source), False);
  Assert.AreEqual('SELECT T.* FROM T WHERE T.Stamp IS NULL',
    TSql.SelectFrom(T).Where(Stamp = Null).AsSql(SqlServerDialect, Source), False);
end;

procedure TSqlServerTypeTests.LongStringsAreUnbounded;
begin
  var T := TSqlTable.Create('T');
  var Long := TSql.SelectFrom(T).Where(T.Column('Name').Contains(StringOfChar('x', 3999)))
    .Build(SqlServerDialect, Source);
  Assert.AreEqual(0, Long.Params[0].Size);
  var Fits := TSql.SelectFrom(T).Where(T.Column('Name') = StringOfChar('x', 4000)).Build(SqlServerDialect, Source);
  Assert.AreEqual(4000, Fits.Params[0].Size);
  var Ansi := TSql.SelectFrom(T).Where(T.Column('Code') = StringOfChar('x', 8000)).Build(SqlServerDialect, Source);
  Assert.AreEqual(8000, Ansi.Params[0].Size);
  Ansi := TSql.SelectFrom(T).Where(T.Column('Code') = StringOfChar('x', 8001)).Build(SqlServerDialect, Source);
  Assert.AreEqual(0, Ansi.Params[0].Size);
end;

procedure TSqlServerTypeTests.DecimalTextRoundsHalfAwayFromZero;

  procedure Check_(AValue: Double; AScale: Integer; const AExpected: string);
  begin
    Assert.AreEqual(AExpected, SqlDecimalText(AValue, AScale));
  end;

begin
  Check_(1.0000005, 6, '1.000001');
  Check_(0.0000015, 6, '0.000002');
  Check_(-0.0000015, 6, '-0.000002');
  Check_(0.0000004, 6, '0');
  Check_(-0.0000004, 6, '0');
  Check_(12345678.12345678, 6, '12345678.123457');
  Check_(1234567.123456789, 10, '1234567.123456789');
  Check_(0.1, 10, '0.1');
  Check_(100, 2, '100');
  Check_(999.9995, 3, '1000');
  Check_(1E20, 0, '100000000000000000000');
  Check_(2.5, 0, '3');
  Check_(0, 4, '0');
end;

initialization
  TDUnitX.RegisterTestFixture(TSqlServerTypeTests);

end.
