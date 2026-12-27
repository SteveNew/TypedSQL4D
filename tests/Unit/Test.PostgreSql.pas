{*
 * Test.PostgreSql
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TPostgreSqlDialectTests — the PostgreSQL dialect: quoting, paging, name casing resolved through metadata.
 *}

unit Test.PostgreSql;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TPostgreSqlDialectTests = class
  public
    [Test] procedure NamesAreQuotedOnlyWhenNeeded;
    [Test] procedure TableNamesAreQuotedPerPart;
    [Test] procedure PagingUsesLimitAndOffset;
    [Test] procedure LimitsAndTime;
    [Test] procedure OnlyPostgreSqlFoldsNames;
    [Test] procedure ReservedWordsAreQuoted;
    [Test] procedure DeclaredNamesFindTheDatabasesCasing;
    [Test] procedure ExactMixedCaseNamesAreQuoted;
    [Test] procedure OtherDialectsKeepTheDeclaredTableName;
    [Test] procedure ChangesUseTheResolvedTableName;
    [Test] procedure PagingInAStatement;
    [Test] procedure InsertReturnsTheKeyWithReturning;
    [Test] procedure ReturnedKeyUsesTheExactColumnName;
    [Test] procedure KeyNeedsAnIdentityColumn;
    [Test] procedure KeyColumnCannotBeSupplied;
    [Test] procedure KeyReturningInsertPerDialect;
    [Test] procedure ListTypesFollowTheColumn;
    [Test] procedure ListTypesWithoutAColumnFollowTheValues;
    [Test] procedure ColumnTypesAreMapped;
    [Test] procedure TypeModifiersGiveSizeAndScale;
    [Test] procedure TimestampWithZoneIsADateTime;
    [Test] procedure UnsupportedTypesAreUnknown;
  end;

implementation

uses
  System.SysUtils, Data.DB, TypedSql, TypedSql.Expressions, TypedSql.Metadata, TypedSql.Dialects, Test.Support;

type
  [Table('Customers')]
  TPgCustomer = record
    Table: TSqlTable;
    CustomerID: TSqlColumn<Integer>;
    CompanyName, City: TSqlColumn<string>;
  end;

  [Table('customers')]
  TPgLowerCustomer = record
    Table: TSqlTable;
    CompanyName: TSqlColumn<string>;
  end;

  [Table('Order Details')]
  TPgLine = record
    Table: TSqlTable;
    OrderID: TSqlColumn<Integer>;
  end;

/// Metadata of a database whose names were created unquoted, so that PostgreSQL folded them to lower case.
function FoldedDatabase: ISqlMetadataSource;
begin
  var Source := TSqlMemoryMetadata.Create;
  var Info := Default(TSqlTableInfo);
  Info.Name := 'customers';
  Info.Columns := [Col('customerid', ftInteger, 0, 0, 0, True), Col('companyname', ftWideString, 40),
    Col('city', ftWideString, 15)];
  Source.Add(Info);
  Result := Source;
end;

/// Metadata of a database whose names were created quoted, in mixed case.
function MixedCaseDatabase: ISqlMetadataSource;
begin
  var Source := TSqlMemoryMetadata.Create;
  var Info := Default(TSqlTableInfo);
  Info.Name := 'Customers';
  Info.Columns := [Col('CustomerID', ftInteger, 0, 0, 0, True), Col('CompanyName', ftWideString, 40),
    Col('City', ftWideString, 15)];
  Source.Add(Info);
  Result := Source;
end;

/// The column metadata PostgreSQL's catalog gives for a type name and modifier.
function PgColumn(const ATypeName: string; ATypeMod: Integer = -1): TSqlColumnInfo;
begin
  Result := PostgreSqlColumnInfo('c', ATypeName, ATypeMod);
end;

procedure TPostgreSqlDialectTests.ColumnTypesAreMapped;
begin
  Assert.AreEqual(Ord(ftSmallint), Ord(PgColumn('int2').DataType));
  Assert.AreEqual(Ord(ftInteger), Ord(PgColumn('int4').DataType));
  Assert.AreEqual(Ord(ftLargeint), Ord(PgColumn('int8').DataType));
  Assert.AreEqual(Ord(ftBoolean), Ord(PgColumn('bool').DataType));
  Assert.AreEqual(Ord(ftSingle), Ord(PgColumn('float4').DataType));
  Assert.AreEqual(Ord(ftFloat), Ord(PgColumn('float8').DataType));
  Assert.AreEqual(Ord(ftDate), Ord(PgColumn('date').DataType));
  Assert.AreEqual(Ord(ftTime), Ord(PgColumn('time').DataType));
  Assert.AreEqual(Ord(ftDateTime), Ord(PgColumn('timestamp').DataType));
  Assert.AreEqual(Ord(ftGuid), Ord(PgColumn('uuid').DataType));
  Assert.AreEqual(Ord(ftBlob), Ord(PgColumn('bytea').DataType));
  // text is always Unicode in PostgreSQL, and text has no length
  Assert.AreEqual(Ord(ftWideString), Ord(PgColumn('text').DataType));
  Assert.AreEqual(0, PgColumn('text').Size);
  Assert.AreEqual(Ord(ftWideString), Ord(PgColumn('varchar').DataType));
  Assert.AreEqual(Ord(ftFixedWideChar), Ord(PgColumn('bpchar').DataType));
  Assert.AreEqual('c', PgColumn('int4').Name);
end;

procedure TPostgreSqlDialectTests.TypeModifiersGiveSizeAndScale;
begin
  // varchar(40) and char(3): the modifier is the length plus a header of 4
  Assert.AreEqual(40, PgColumn('varchar', 44).Size);
  Assert.AreEqual(3, PgColumn('bpchar', 7).Size);
  Assert.AreEqual(0, PgColumn('varchar', -1).Size);
  // numeric(19,4): precision in the high half, scale in the low half, plus the header
  var Money := PgColumn('numeric', ((19 shl 16) or 4) + 4);
  Assert.AreEqual(Ord(ftFMTBcd), Ord(Money.DataType));
  Assert.AreEqual(19, Money.Precision);
  Assert.AreEqual(4, Money.Scale);
  // numeric without a modifier holds any number
  Assert.AreEqual(0, PgColumn('numeric', -1).Precision);
  // a timestamp that keeps fewer than six decimals rounds what is stored, so a clock is cast to match
  Assert.AreEqual('timestamp(3)', PgColumn('timestamp', 3).ClockCastType);
  Assert.AreEqual('', PgColumn('timestamp', -1).ClockCastType);
  Assert.AreEqual('', PgColumn('timestamp', 6).ClockCastType);
end;

procedure TPostgreSqlDialectTests.TimestampWithZoneIsADateTime;
begin
  // the value is a UTC moment, because the session is held to UTC (see TryReadTable)
  Assert.AreEqual(Ord(ftDateTime), Ord(PgColumn('timestamptz').DataType));
  Assert.AreEqual('timestamptz(3)', PgColumn('timestamptz', 3).ClockCastType);
  Assert.AreEqual('', PgColumn('timestamptz', -1).ClockCastType);
end;

procedure TPostgreSqlDialectTests.UnsupportedTypesAreUnknown;
begin
  Assert.AreEqual(Ord(ftUnknown), Ord(PgColumn('jsonb').DataType));
  Assert.AreEqual(Ord(ftUnknown), Ord(PgColumn('interval').DataType));
end;

procedure TPostgreSqlDialectTests.NamesAreQuotedOnlyWhenNeeded;
begin
  Assert.AreEqual('customers', PostgreSQLDialect.QuoteName('customers'));
  Assert.AreEqual('customer_id2', PostgreSQLDialect.QuoteName('customer_id2'));
  Assert.AreEqual('_x', PostgreSQLDialect.QuoteName('_x'));
  // upper case would be folded away unquoted, so a name that has it is an exact name
  Assert.AreEqual('"Customers"', PostgreSQLDialect.QuoteName('Customers'));
  Assert.AreEqual('"Unit Price"', PostgreSQLDialect.QuoteName('Unit Price'));
  Assert.AreEqual('"1st"', PostgreSQLDialect.QuoteName('1st'));
  Assert.AreEqual('"Ærø"', PostgreSQLDialect.QuoteName('Ærø'));
  Assert.AreEqual('"a""b"', PostgreSQLDialect.QuoteName('a"b'));
  Assert.AreEqual('"[x]"', PostgreSQLDialect.QuoteName('[x]'));
end;

procedure TPostgreSqlDialectTests.ReservedWordsAreQuoted;
const
  // words PostgreSQL itself refuses as a column name, and words the other dialects already quote
  Words: array[0..11] of string = ('user', 'order', 'table', 'select', 'true', 'false', 'only', 'limit',
    'symmetric', 'variadic', 'ilike', 'current_catalog');
begin
  for var Word in Words do
    Assert.AreEqual('"' + Word + '"', PostgreSQLDialect.QuoteName(Word), Word);
  // an ordinary name is left alone, whatever its length
  Assert.AreEqual('name', PostgreSQLDialect.QuoteName('name'));
  Assert.AreEqual('city', PostgreSQLDialect.QuoteName('city'));
end;

procedure TPostgreSqlDialectTests.TableNamesAreQuotedPerPart;
begin
  Assert.AreEqual('public.customers', PostgreSQLDialect.QuoteTableName('public.customers'), False);
  Assert.AreEqual('shop."Order Details"', PostgreSQLDialect.QuoteTableName('shop.Order Details'));
end;

procedure TPostgreSqlDialectTests.PagingUsesLimitAndOffset;
begin
  Assert.AreEqual(' LIMIT 10', PostgreSQLDialect.PagingClause(-1, 10));
  Assert.AreEqual(' LIMIT 10 OFFSET 5', PostgreSQLDialect.PagingClause(5, 10));
  Assert.AreEqual(' OFFSET 5', PostgreSQLDialect.PagingClause(5, -1));
  Assert.AreEqual('', PostgreSQLDialect.PagingClause(-1, -1));
  // there is no TOP
  Assert.AreEqual('', PostgreSQLDialect.TopClause(-1, 10));
end;

procedure TPostgreSqlDialectTests.LimitsAndTime;
begin
  Assert.AreEqual(sdPostgreSQL, PostgreSQLDialect.Kind);
  Assert.AreEqual(65535, PostgreSQLDialect.MaxParams);
  Assert.AreEqual('(NOW() AT TIME ZONE ''UTC'')', PostgreSQLDialect.UtcNow);
  Assert.AreEqual('50!%!_x!!', PostgreSQLDialect.EscapeLike('50%_x!'));
end;

procedure TPostgreSqlDialectTests.OnlyPostgreSqlFoldsNames;
begin
  Assert.IsTrue(PostgreSQLDialect.NamesAreCaseSensitive);
  Assert.IsFalse(SqlServerDialect.NamesAreCaseSensitive);
  Assert.IsFalse(SQLiteDialect.NamesAreCaseSensitive);
end;

procedure TPostgreSqlDialectTests.DeclaredNamesFindTheDatabasesCasing;
begin
  // the record says Customers and CustomerID; the database, created unquoted, says customers and customerid
  var C := TSqlTables.Get<TPgCustomer>('c');
  Assert.AreEqual('SELECT c.customerid, c.companyname FROM customers c WHERE c.city = :p1',
    TSql.Select([C.CustomerID, C.CompanyName]).From(C.Table).Where(C.City = 'Odense')
      .Build(PostgreSQLDialect, FoldedDatabase).Text, False);
  Assert.AreEqual('SELECT c.* FROM customers c', TSql.SelectFrom(C.Table).Build(PostgreSQLDialect,
    FoldedDatabase).Text, False);
  Assert.AreEqual('SELECT c.* FROM customers c WHERE c.customerid = :p1 AND c.city = :p2',
    TSql.SelectFrom(C.Table).Where(C.CustomerID = 5).Where(C.City = 'x')
      .Build(PostgreSQLDialect, FoldedDatabase).Text, False);
end;

procedure TPostgreSqlDialectTests.ExactMixedCaseNamesAreQuoted;
begin
  // a database created with quoted mixed-case names: the exact names must be quoted
  var C := TSqlTables.Get<TPgLowerCustomer>('c');
  Assert.AreEqual('SELECT c.* FROM "Customers" c WHERE c."CompanyName" = :p1',
    TSql.SelectFrom(C.Table).Where(C.CompanyName = 'x').Build(PostgreSQLDialect, MixedCaseDatabase).Text, False);
  // without metadata the name is rendered as declared: this is what a preview shows
  var P := TSqlTables.Get<TPgCustomer>('c');
  Assert.AreEqual('SELECT c.* FROM "Customers" c', TSql.SelectFrom(P.Table).AsSql(PostgreSQLDialect), False);
  var Line := TSqlTables.Get<TPgLine>('d');
  Assert.AreEqual('SELECT d.* FROM "Order Details" d', TSql.SelectFrom(Line.Table).AsSql(PostgreSQLDialect), False);
end;

procedure TPostgreSqlDialectTests.OtherDialectsKeepTheDeclaredTableName;
begin
  // only a database that folds names is asked for the real casing: nothing changes for the others
  var C := TSqlTables.Get<TPgCustomer>('c');
  var Source := FoldedDatabase;
  Assert.AreEqual('SELECT c.* FROM Customers c', TSql.SelectFrom(C.Table).Build(SqlServerDialect, Source).Text, False);
  Assert.AreEqual('SELECT c.* FROM Customers c', TSql.SelectFrom(C.Table).Build(SQLiteDialect, Source).Text, False);
end;

procedure TPostgreSqlDialectTests.ChangesUseTheResolvedTableName;
begin
  var C := TSqlTables.Get<TPgCustomer>;
  Assert.AreEqual('INSERT INTO customers (companyname) VALUES (:p1)',
    TSql.InsertInto(C.Table).Value(C.CompanyName, 'x').Build(PostgreSQLDialect, FoldedDatabase).Text, False);
  Assert.AreEqual('UPDATE customers SET city = :p1 WHERE customerid = :p2',
    TSql.Update(C.Table).SetValue(C.City, 'x').Where(C.CustomerID = 1).Build(PostgreSQLDialect, FoldedDatabase).Text,
    False);
  Assert.AreEqual('DELETE FROM customers WHERE customerid = :p1',
    TSql.DeleteFrom(C.Table).Where(C.CustomerID = 1).Build(PostgreSQLDialect, FoldedDatabase).Text, False);
end;

procedure TPostgreSqlDialectTests.PagingInAStatement;
begin
  var C := TSqlTables.Get<TPgCustomer>('c');
  Assert.AreEqual('SELECT c.* FROM customers c ORDER BY c.companyname LIMIT 10 OFFSET 20',
    TSql.SelectFrom(C.Table).OrderBy(C.CompanyName).Skip(20).Take(10)
      .Build(PostgreSQLDialect, FoldedDatabase).Text, False);
  Assert.AreEqual('SELECT c.* FROM customers c LIMIT 3', TSql.SelectFrom(C.Table).Take(3)
    .Build(PostgreSQLDialect, FoldedDatabase).Text, False);
end;

procedure TPostgreSqlDialectTests.InsertReturnsTheKeyWithReturning;
begin
  var C := TSqlTables.Get<TPgCustomer>;
  var Insert := TSql.InsertInto(C.Table).Value(C.CompanyName, 'x');
  var Statement := Insert.BuildReturningKey(PostgreSQLDialect, FoldedDatabase);
  // one statement, one result set, named so that the adapter finds it as it does on SQL Server
  Assert.AreEqual('INSERT INTO customers (companyname) VALUES (:p1) RETURNING customerid AS "TypedSqlKey"',
    Statement.Text, False);
  Assert.AreEqual(1, Integer(Length(Statement.Params)));
  // the same statement without key return is unchanged
  Assert.AreEqual('INSERT INTO customers (companyname) VALUES (:p1)', Insert.Build(PostgreSQLDialect, FoldedDatabase).Text,
    False);
end;

procedure TPostgreSqlDialectTests.ReturnedKeyUsesTheExactColumnName;
begin
  var C := TSqlTables.Get<TPgLowerCustomer>;
  var Statement := TSql.InsertInto(C.Table).Value(C.CompanyName, 'x')
    .BuildReturningKey(PostgreSQLDialect, MixedCaseDatabase);
  Assert.AreEqual('INSERT INTO "Customers" ("CompanyName") VALUES (:p1) RETURNING "CustomerID" AS "TypedSqlKey"',
    Statement.Text, False);
end;

procedure TPostgreSqlDialectTests.KeyNeedsAnIdentityColumn;
begin
  var Source := TSqlMemoryMetadata.Create;
  var Info := Default(TSqlTableInfo);
  Info.Name := 'customers';
  Info.Columns := [Col('customerid', ftInteger), Col('companyname', ftWideString, 40)];
  Source.Add(Info);
  var C := TSqlTables.Get<TPgCustomer>;
  var Metadata: ISqlMetadataSource := Source;
  CheckRaises(procedure
    begin
      TSql.InsertInto(C.Table).Value(C.CompanyName, 'x').BuildReturningKey(PostgreSQLDialect, Metadata);
    end, 'no identity column');
  // and metadata is needed to know which column is the key
  CheckRaises(procedure
    begin
      TSql.InsertInto(C.Table).Value(C.CompanyName, 'x').BuildReturningKey(PostgreSQLDialect);
    end, 'needs metadata');
end;

procedure TPostgreSqlDialectTests.KeyColumnCannotBeSupplied;
begin
  var C := TSqlTables.Get<TPgCustomer>;
  CheckRaises(procedure
    begin
      TSql.InsertInto(C.Table).Value(C.CustomerID, 5).Value(C.CompanyName, 'x').Build(PostgreSQLDialect, FoldedDatabase);
    end, 'assigned by the database');
end;

procedure TPostgreSqlDialectTests.KeyReturningInsertPerDialect;
begin
  Assert.AreEqual('SET NOCOUNT ON; DECLARE @k TABLE (KeyValue int); INSERT INTO t (a) OUTPUT INSERTED.id INTO @k ' +
    'VALUES (:p1); SELECT KeyValue AS TypedSqlKey FROM @k',
    SqlServerDialect.KeyReturningInsert('INSERT INTO t (a)', ' VALUES (:p1)', 'id', 'int'), False);
  Assert.AreEqual('INSERT INTO t (a) VALUES (:p1) RETURNING id AS "TypedSqlKey"',
    PostgreSQLDialect.KeyReturningInsert('INSERT INTO t (a)', ' VALUES (:p1)', 'id', ''), False);
  // SQLite asks for the key in a separate query
  Assert.AreEqual('INSERT INTO t (a) VALUES (:p1)',
    SQLiteDialect.KeyReturningInsert('INSERT INTO t (a)', ' VALUES (:p1)', 'id', ''), False);
end;

/// The type a long list is read back as, for a column of this type.
function ListTypeOf(AType: TFieldType; APrecision: Integer = 0; AScale: Integer = 0): string;
begin
  var Column := Col('c', AType, 0, APrecision, AScale);
  Assert.IsTrue(PostgreSQLDialect.TryJsonListType([], Column, Result), 'no type for ' + IntToStr(Ord(AType)));
end;

procedure TPostgreSqlDialectTests.ListTypesFollowTheColumn;
begin
  Assert.AreEqual('smallint', ListTypeOf(ftSmallint));
  Assert.AreEqual('integer', ListTypeOf(ftInteger));
  Assert.AreEqual('bigint', ListTypeOf(ftLargeint));
  Assert.AreEqual('text', ListTypeOf(ftWideString));
  Assert.AreEqual('text', ListTypeOf(ftString));
  Assert.AreEqual('text', ListTypeOf(ftMemo));
  Assert.AreEqual('boolean', ListTypeOf(ftBoolean));
  Assert.AreEqual('double precision', ListTypeOf(ftFloat));
  Assert.AreEqual('real', ListTypeOf(ftSingle));
  Assert.AreEqual('numeric(12,3)', ListTypeOf(ftFMTBcd, 12, 3));
  Assert.AreEqual('numeric(19,4)', ListTypeOf(ftBCD, 19, 4));
  Assert.AreEqual('date', ListTypeOf(ftDate));
  Assert.AreEqual('time', ListTypeOf(ftTime));
  Assert.AreEqual('timestamp', ListTypeOf(ftDateTime));
  Assert.AreEqual('uuid', ListTypeOf(ftGuid));
  // a type with no text form in JSON is not carried
  var Kind: string;
  Assert.IsFalse(PostgreSQLDialect.TryJsonListType([], Col('b', ftBlob), Kind));
end;

procedure TPostgreSqlDialectTests.ListTypesWithoutAColumnFollowTheValues;
begin
  var One := Default(TSqlParam);
  One.DataType := ftInteger;
  var Big := One;
  Big.DataType := ftLargeint;
  var Text := One;
  Text.DataType := ftWideString;
  var Kind: string;
  Assert.IsTrue(PostgreSQLDialect.TryJsonListType([One, One], Default(TSqlColumnInfo), Kind));
  Assert.AreEqual('integer', Kind);
  Assert.IsTrue(PostgreSQLDialect.TryJsonListType([One, Big], Default(TSqlColumnInfo), Kind));
  Assert.AreEqual('bigint', Kind);
  // values of different kinds have no common type
  Assert.IsFalse(PostgreSQLDialect.TryJsonListType([One, Text], Default(TSqlColumnInfo), Kind));
end;

initialization
  TDUnitX.RegisterTestFixture(TPostgreSqlDialectTests);

end.
