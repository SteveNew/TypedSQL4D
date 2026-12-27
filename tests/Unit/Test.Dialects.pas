{*
 * Test.Dialects
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TDialectTests, TMetadataTests — dialect differences and the in-memory metadata source.
 *}

unit Test.Dialects;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TDialectTests = class
  public
    [Test] procedure PlainNamesStayUnquoted;
    [Test] procedure ReservedAndOddNamesAreBracketed;
    [Test] procedure ClosingBracketDependsOnDialect;
    [Test] procedure DottedTableNamesAreQuotedPerPart;
    [Test] procedure Paging;
    [Test] procedure LikeEscaping;
    [Test] procedure LimitsAndKeyQuery;
    [Test] procedure KeyTypeNames;
    [Test] procedure DecimalAndListRules;
    [Test] procedure JsonValueRules;
  end;

  [TestFixture]
  TMetadataTests = class
  public
    [Test] procedure LookupIgnoresCase;
    [Test] procedure FindsIdentityColumn;
  end;

implementation

uses
  System.SysUtils, Data.DB, TypedSql.Statement, TypedSql.Metadata, TypedSql.Dialects;

function Column(const AName: string; AType: TFieldType; APrecision: Integer = 0;
  AIdentity: Boolean = False): TSqlColumnInfo;
begin
  Result := Default(TSqlColumnInfo);
  Result.Name := AName;
  Result.DataType := AType;
  Result.Precision := APrecision;
  Result.Identity := AIdentity;
end;

procedure TDialectTests.DecimalAndListRules;
begin
  // what the rendering code asks of a dialect instead of asking which database it is
  Assert.IsFalse(SqlServerDialect.StoresDecimalsAsFloat);
  Assert.IsTrue(SQLiteDialect.StoresDecimalsAsFloat);
  Assert.IsTrue(SqlServerDialect.JsonListsNeedProbe);
  Assert.IsFalse(SQLiteDialect.JsonListsNeedProbe);
  Assert.AreEqual(0, SqlServerDialect.JsonListBlock);
  Assert.AreEqual(1000, SQLiteDialect.JsonListBlock);
  Assert.AreEqual('SELECT v FROM OPENJSON(:p3) WITH (v int ''$'')', SqlServerDialect.JsonListSource('p3', 'int'));
  Assert.AreEqual('SELECT value FROM json_each(:p3)', SQLiteDialect.JsonListSource('p3', 'int'));
end;

procedure TDialectTests.JsonValueRules;
begin
  var Moment := EncodeDate(2026, 12, 20) + EncodeTime(13, 5, 7, 9);
  var Midnight := EncodeDate(2026, 12, 20);
  Assert.IsTrue(SqlServerDialect.JsonCarriesTime);
  Assert.IsTrue(SqlServerDialect.JsonCarriesGuid);
  Assert.IsFalse(SQLiteDialect.JsonCarriesTime);
  Assert.IsFalse(SQLiteDialect.JsonCarriesGuid);
  Assert.AreEqual('2026-12-20T13:05:07.009', SqlServerDialect.JsonDateTime(Moment));
  Assert.AreEqual('2026-12-20T00:00:00.000', SqlServerDialect.JsonDateTime(Midnight));
  Assert.AreEqual('2026-12-20 13:05:07.009', SQLiteDialect.JsonDateTime(Moment));
  // SQLite compares text, so midnight is the date alone, as FireDAC writes it
  Assert.AreEqual('2026-12-20', SQLiteDialect.JsonDateTime(Midnight));
end;

procedure TDialectTests.PlainNamesStayUnquoted;
begin
  Assert.AreEqual('Name', SqlServerDialect.QuoteName('Name'));
  Assert.AreEqual('created_at', SQLiteDialect.QuoteName('created_at'));
end;

procedure TDialectTests.ReservedAndOddNamesAreBracketed;
const
  Names: array[0..8] of string = ('Order', 'User', 'Date', 'Key', 'Table', 'select', 'Unit Price', '1st', 'Ærø');
begin
  for var Name in Names do
  begin
    Assert.AreEqual('[' + Name + ']', SqlServerDialect.QuoteName(Name));
    Assert.AreEqual('[' + Name + ']', SQLiteDialect.QuoteName(Name));
  end;
end;

procedure TDialectTests.ClosingBracketDependsOnDialect;
begin
  Assert.AreEqual('[a]]b]', SqlServerDialect.QuoteName('a]b'));
  Assert.WillRaise(
    procedure
    begin
      SQLiteDialect.QuoteName('a]b');
    end, ETypedSqlError);
end;

procedure TDialectTests.DottedTableNamesAreQuotedPerPart;
begin
  Assert.AreEqual('dbo.[Order]', SqlServerDialect.QuoteTableName('dbo.Order'));
  Assert.AreEqual('dbo.[Order]', SQLiteDialect.QuoteTableName('dbo.Order'));
end;

procedure TDialectTests.Paging;
begin
  var S := SqlServerDialect;
  var L := SQLiteDialect;
  Assert.AreEqual('TOP (5) ', S.TopClause(-1, 5));
  Assert.AreEqual('', L.TopClause(-1, 5));
  Assert.AreEqual('', S.TopClause(10, 5));
  Assert.AreEqual('', S.PagingClause(-1, 5));
  Assert.AreEqual(' LIMIT 5', L.PagingClause(-1, 5));
  Assert.AreEqual(' OFFSET 10 ROWS FETCH NEXT 5 ROWS ONLY', S.PagingClause(10, 5));
  Assert.AreEqual(' LIMIT 5 OFFSET 10', L.PagingClause(10, 5));
  Assert.AreEqual(' OFFSET 10 ROWS', S.PagingClause(10, -1));
  Assert.AreEqual(' LIMIT -1 OFFSET 10', L.PagingClause(10, -1));
  Assert.AreEqual(' OFFSET 0 ROWS', S.PagingClause(0, -1));
  Assert.AreEqual(' LIMIT -1 OFFSET 0', L.PagingClause(0, -1));
  Assert.AreEqual('', S.PagingClause(-1, -1));
  Assert.AreEqual('', L.PagingClause(-1, -1));
end;

procedure TDialectTests.LikeEscaping;
begin
  Assert.AreEqual('50!%!_![!!', SqlServerDialect.EscapeLike('50%_[!'));
  Assert.AreEqual('50!%!_[!!', SQLiteDialect.EscapeLike('50%_[!'));
end;

procedure TDialectTests.LimitsAndKeyQuery;
begin
  Assert.AreEqual(2098, SqlServerDialect.MaxParams);
  Assert.AreEqual(999, SQLiteDialect.MaxParams);
  Assert.AreEqual('', SqlServerDialect.LastKeyQuery);
  Assert.AreEqual('SELECT last_insert_rowid()', SQLiteDialect.LastKeyQuery);
  Assert.IsTrue(SqlServerDialect.Kind = sdSqlServer);
  Assert.IsTrue(SQLiteDialect.Kind = sdSQLite);
end;

procedure TDialectTests.KeyTypeNames;
begin
  var S := SqlServerDialect;
  Assert.AreEqual('tinyint', S.KeyTypeName(Column('Id', ftByte)));
  Assert.AreEqual('smallint', S.KeyTypeName(Column('Id', ftSmallint)));
  Assert.AreEqual('int', S.KeyTypeName(Column('Id', ftInteger)));
  Assert.AreEqual('int', S.KeyTypeName(Column('Id', ftAutoInc)));
  Assert.AreEqual('bigint', S.KeyTypeName(Column('Id', ftLargeint)));
  Assert.AreEqual('decimal(18,0)', S.KeyTypeName(Column('Id', ftBCD, 18)));
  Assert.AreEqual('', SQLiteDialect.KeyTypeName(Column('Id', ftGuid)));
  Assert.WillRaise(
    procedure
    begin
      SqlServerDialect.KeyTypeName(Column('Id', ftGuid));
    end, ETypedSqlError);
end;

function SampleSource: ISqlMetadataSource;
begin
  var Source := TSqlMemoryMetadata.Create;
  var Info := Default(TSqlTableInfo);
  Info.Name := 'Customer';
  Info.Columns := [Column('Name', ftWideString), Column('Id', ftInteger, 0, True)];
  Source.Add(Info);
  Result := Source;
end;

procedure TMetadataTests.LookupIgnoresCase;
begin
  var Info: TSqlTableInfo;
  var Found: TSqlColumnInfo;
  Assert.IsTrue(SampleSource.TryGetTable('CUSTOMER', Info));
  Assert.IsTrue(Info.TryGetColumn('NAME', Found));
  Assert.AreEqual('Name', Found.Name);
  Assert.IsFalse(Info.TryGetColumn('Nope', Found));
  Assert.IsFalse(SampleSource.TryGetTable('Nope', Info));
end;

procedure TMetadataTests.FindsIdentityColumn;
begin
  var Info: TSqlTableInfo;
  var Found: TSqlColumnInfo;
  Assert.IsTrue(SampleSource.TryGetTable('Customer', Info));
  Assert.IsTrue(Info.TryGetIdentity(Found));
  Assert.AreEqual('Id', Found.Name);
end;

initialization
  TDUnitX.RegisterTestFixture(TDialectTests);
  TDUnitX.RegisterTestFixture(TMetadataTests);

end.
