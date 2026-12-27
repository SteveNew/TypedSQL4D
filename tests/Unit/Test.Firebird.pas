{*
 * Test.Firebird
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TFirebirdDialectTests — the Firebird dialect for 3.0, 4.0 and 5.0: quoting, paging, key return, time, limits.
 *}

unit Test.Firebird;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TFirebirdDialectTests = class
  public
    [Test] procedure NamesAreQuotedOnlyWhenNeeded;
    [Test] procedure ReservedWordsAreQuoted;
    [Test] procedure PagingUsesOffsetAndFetch;
    [Test] procedure KindAndLimitsPerVersion;
    [Test] procedure OnlyOldVersionsAreRefused;
    [Test] procedure UtcNowFromFourOn;
    [Test] procedure UtcNowRaisesOnThree;
    [Test] procedure NamesFoldToUpperCase;
    [Test] procedure DeclaredNamesFindTheDatabasesCasing;
    [Test] procedure ExactMixedCaseNamesAreQuoted;
    [Test] procedure LowerCaseAliasesAreQuotedConsistently;
    [Test] procedure PagingInAStatement;
    [Test] procedure InsertReturnsTheKeyWithReturning;
    [Test] procedure KeyNeedsAnIdentityColumn;
    [Test] procedure ListsAreNeverSentAsJson;
    [Test] procedure ListsPastTheLimitAreSplit;
    [Test] procedure NegatedListsPastTheLimitAreSplit;
    [Test] procedure FiveHoldsLongerLists;
    [Test] procedure NameLengthIsCheckedPerVersion;
    [Test] procedure ColumnTypesAreMapped;
  end;

implementation

uses
  System.SysUtils, Data.DB, TypedSql, TypedSql.Expressions, TypedSql.Metadata, TypedSql.Dialects, Test.Support;

type
  [Table('Customers')]
  TFbCustomer = record
    Table: TSqlTable;
    CustomerID: TSqlColumn<Integer>;
    CompanyName, City: TSqlColumn<string>;
    Created: TSqlColumn<TDateTime>;
  end;

  [Table('Customers')]
  TFbExactCustomer = record
    Table: TSqlTable;
    CompanyName: TSqlColumn<string>;
  end;

/// Metadata of a database whose names were created unquoted, so that Firebird folded them to upper case.
function FoldedDatabase: ISqlMetadataSource;
begin
  var Source := TSqlMemoryMetadata.Create;
  var Info := Default(TSqlTableInfo);
  Info.Name := 'CUSTOMERS';
  Info.Columns := [Col('CUSTOMERID', ftInteger, 0, 0, 0, True), Col('COMPANYNAME', ftWideString, 40),
    Col('CITY', ftWideString, 15)];
  Source.Add(Info);
  Result := Source;
end;

/// Metadata of a database whose names were created quoted, in mixed case.
function MixedCaseDatabase: ISqlMetadataSource;
begin
  var Source := TSqlMemoryMetadata.Create;
  var Info := Default(TSqlTableInfo);
  Info.Name := 'Customers';
  Info.Columns := [Col('CustomerID', ftInteger, 0, 0, 0, True), Col('CompanyName', ftWideString, 40)];
  Source.Add(Info);
  Result := Source;
end;

function Numbers(ACount: Integer): TArray<Integer>;
begin
  SetLength(Result, ACount);
  for var I := 0 to ACount - 1 do
    Result[I] := I + 1;
end;

procedure TFirebirdDialectTests.NamesAreQuotedOnlyWhenNeeded;
begin
  var D := FirebirdDialect(4);
  // unquoted, Firebird folds a name to upper case: upper case is the plain form
  Assert.AreEqual('CUSTOMERS', D.QuoteName('CUSTOMERS'));
  Assert.AreEqual('CUSTOMER_ID2', D.QuoteName('CUSTOMER_ID2'));
  Assert.AreEqual('"_X"', D.QuoteName('_X'), 'a name may not start with an underscore in Firebird');
  Assert.AreEqual('"Customers"', D.QuoteName('Customers'));
  Assert.AreEqual('"customers"', D.QuoteName('customers'));
  Assert.AreEqual('"UNIT PRICE"', D.QuoteName('UNIT PRICE'));
  Assert.AreEqual('"1ST"', D.QuoteName('1ST'));
  Assert.AreEqual('"ÆRØ"', D.QuoteName('ÆRØ'));
  Assert.AreEqual('"A""B"', D.QuoteName('A"B'));
end;

procedure TFirebirdDialectTests.ReservedWordsAreQuoted;
const
  Words: array[0..9] of string = ('USER', 'ORDER', 'TABLE', 'SELECT', 'VALUE', 'KEY', 'POSITION', 'FIRST',
    'OFFSET', 'ROWS');
begin
  for var Word in Words do
    Assert.AreEqual('"' + Word + '"', FirebirdDialect(5).QuoteName(Word), Word);
  Assert.AreEqual('NAME', FirebirdDialect(5).QuoteName('NAME'));
  Assert.AreEqual('CITY', FirebirdDialect(5).QuoteName('CITY'));
end;

procedure TFirebirdDialectTests.PagingUsesOffsetAndFetch;
begin
  for var Major := 3 to 5 do
  begin
    var D := FirebirdDialect(Major);
    Assert.AreEqual(' FETCH FIRST 10 ROWS ONLY', D.PagingClause(-1, 10));
    Assert.AreEqual(' OFFSET 5 ROWS FETCH FIRST 10 ROWS ONLY', D.PagingClause(5, 10));
    Assert.AreEqual(' OFFSET 5 ROWS', D.PagingClause(5, -1));
    Assert.AreEqual('', D.PagingClause(-1, -1));
    Assert.AreEqual('', D.TopClause(-1, 10), 'there is no TOP');
  end;
end;

procedure TFirebirdDialectTests.KindAndLimitsPerVersion;
begin
  for var Major := 3 to 5 do
  begin
    Assert.AreEqual(sdFirebird, FirebirdDialect(Major).Kind);
    Assert.AreEqual(65535, FirebirdDialect(Major).MaxParams);
    Assert.IsTrue(FirebirdDialect(Major).NamesAreCaseSensitive);
    Assert.AreEqual('50!%!_x!!', FirebirdDialect(Major).EscapeLike('50%_x!'));
  end;
  Assert.AreEqual(1500, FirebirdDialect(3).MaxInListItems);
  Assert.AreEqual(1500, FirebirdDialect(4).MaxInListItems);
  Assert.AreEqual(65535, FirebirdDialect(5).MaxInListItems);
  Assert.AreEqual(31, FirebirdDialect(3).MaxNameLength);
  Assert.AreEqual(63, FirebirdDialect(4).MaxNameLength);
  Assert.AreEqual(63, FirebirdDialect(5).MaxNameLength);
  // the other dialects have no such limits
  Assert.AreEqual(0, SqlServerDialect.MaxInListItems);
  Assert.AreEqual(0, SQLiteDialect.MaxNameLength);
end;

procedure TFirebirdDialectTests.OnlyOldVersionsAreRefused;
begin
  CheckRaises(procedure begin FirebirdDialect(2); end, 'Firebird 3.0 or later');
  // a version newer than those tested behaves as the newest known
  Assert.AreEqual(63, FirebirdDialect(6).MaxNameLength);
end;

procedure TFirebirdDialectTests.UtcNowFromFourOn;
begin
  // true UTC whatever zone the session is in: the zone's offset taken off the local time
  Assert.AreEqual('DATEADD(MINUTE, -(EXTRACT(TIMEZONE_HOUR FROM CURRENT_TIMESTAMP) * 60 + ' +
    'EXTRACT(TIMEZONE_MINUTE FROM CURRENT_TIMESTAMP)), LOCALTIMESTAMP)', FirebirdDialect(4).UtcNow, False);
  Assert.AreEqual(FirebirdDialect(4).UtcNow, FirebirdDialect(5).UtcNow, False);
end;

procedure TFirebirdDialectTests.UtcNowRaisesOnThree;
begin
  CheckRaises(procedure begin FirebirdDialect(3).UtcNow; end, 'Firebird 4.0 or later');
  var C := TSqlTables.Get<TFbCustomer>('C');
  CheckRaises(procedure
    begin
      TSql.Update(C.Table).SetValue(C.Created, TSql.UtcNow).Where(C.CustomerID = 1).Build(FirebirdDialect(3));
    end, 'pass the time as a parameter');
  // and the same statement is fine on 4.0
  var C4 := TSqlTables.Get<TFbCustomer>('C');
  Assert.IsTrue(Pos('DATEADD(MINUTE', TSql.Update(C4.Table).SetValue(C4.Created, TSql.UtcNow)
    .Where(C4.CustomerID = 1).Build(FirebirdDialect(4)).Text) > 0);
end;

procedure TFirebirdDialectTests.NamesFoldToUpperCase;
begin
  Assert.IsTrue(FirebirdDialect(3).NamesAreCaseSensitive);
  Assert.IsTrue(PostgreSQLDialect.NamesAreCaseSensitive);
end;

procedure TFirebirdDialectTests.DeclaredNamesFindTheDatabasesCasing;
begin
  // the record says Customers and CustomerID; the database, created unquoted, says CUSTOMERS and CUSTOMERID
  var C := TSqlTables.Get<TFbCustomer>('C');
  Assert.AreEqual('SELECT C.CUSTOMERID, C.COMPANYNAME FROM CUSTOMERS C WHERE C.CITY = :p1',
    TSql.Select([C.CustomerID, C.CompanyName]).From(C.Table).Where(C.City = 'Odense')
      .Build(FirebirdDialect(4), FoldedDatabase).Text, False);
  Assert.AreEqual('SELECT C.* FROM CUSTOMERS C', TSql.SelectFrom(C.Table).Build(FirebirdDialect(3),
    FoldedDatabase).Text, False);
end;

procedure TFirebirdDialectTests.ExactMixedCaseNamesAreQuoted;
begin
  var C := TSqlTables.Get<TFbExactCustomer>('C');
  Assert.AreEqual('SELECT C.* FROM "Customers" C WHERE C."CompanyName" = :p1',
    TSql.SelectFrom(C.Table).Where(C.CompanyName = 'x').Build(FirebirdDialect(5), MixedCaseDatabase).Text, False);
  // without metadata the name is rendered as declared: this is what a preview shows
  Assert.AreEqual('SELECT C.* FROM "Customers" C', TSql.SelectFrom(C.Table).AsSql(FirebirdDialect(5)), False);
end;

procedure TFirebirdDialectTests.LowerCaseAliasesAreQuotedConsistently;
begin
  // an unquoted c would mean C: a lower case alias is an exact name, so it is quoted wherever it appears
  var C := TSqlTables.Get<TFbCustomer>('c');
  Assert.AreEqual('SELECT "c".COMPANYNAME FROM CUSTOMERS "c" WHERE "c".CITY = :p1',
    TSql.Select([C.CompanyName]).From(C.Table).Where(C.City = 'x').Build(FirebirdDialect(4), FoldedDatabase).Text, False);
end;

procedure TFirebirdDialectTests.PagingInAStatement;
begin
  var C := TSqlTables.Get<TFbCustomer>('C');
  Assert.AreEqual('SELECT C.* FROM CUSTOMERS C ORDER BY C.COMPANYNAME OFFSET 20 ROWS FETCH FIRST 10 ROWS ONLY',
    TSql.SelectFrom(C.Table).OrderBy(C.CompanyName).Skip(20).Take(10)
      .Build(FirebirdDialect(3), FoldedDatabase).Text, False);
end;

procedure TFirebirdDialectTests.InsertReturnsTheKeyWithReturning;
begin
  var C := TSqlTables.Get<TFbCustomer>;
  var Insert := TSql.InsertInto(C.Table).Value(C.CompanyName, 'x');
  Assert.AreEqual('INSERT INTO CUSTOMERS (COMPANYNAME) VALUES (:p1) RETURNING CUSTOMERID AS "TypedSqlKey"',
    Insert.BuildReturningKey(FirebirdDialect(4), FoldedDatabase).Text, False);
  Assert.AreEqual('INSERT INTO t (a) VALUES (:p1) RETURNING id AS "TypedSqlKey"',
    FirebirdDialect(3).KeyReturningInsert('INSERT INTO t (a)', ' VALUES (:p1)', 'id', ''), False);
end;

procedure TFirebirdDialectTests.KeyNeedsAnIdentityColumn;
begin
  var C := TSqlTables.Get<TFbCustomer>;
  CheckRaises(procedure
    begin
      TSql.InsertInto(C.Table).Value(C.CustomerID, 5).Value(C.CompanyName, 'x').Build(FirebirdDialect(4), FoldedDatabase);
    end, 'assigned by the database');
end;

procedure TFirebirdDialectTests.ListsAreNeverSentAsJson;
begin
  var C := TSqlTables.Get<TFbCustomer>('C');
  var Statement := TSql.SelectFrom(C.Table).Where(C.CustomerID.IsIn(Numbers(600))).Build(FirebirdDialect(4), FoldedDatabase);
  Assert.AreEqual(600, Integer(Length(Statement.Params)));
  Assert.IsTrue(Statement.Text.StartsWith('SELECT C.* FROM CUSTOMERS C WHERE C.CUSTOMERID IN (:p1, :p2'), Statement.Text);
  Assert.IsTrue(Pos('JSON', UpperCase(Statement.Text)) = 0);
  Assert.IsFalse(FirebirdDialect(4).JsonListsExist);
  Assert.IsTrue(SqlServerDialect.JsonListsExist);
end;

procedure TFirebirdDialectTests.ListsPastTheLimitAreSplit;
begin
  var C := TSqlTables.Get<TFbCustomer>('C');
  for var Major := 3 to 4 do
  begin
    var Statement := TSql.SelectFrom(C.Table).Where(C.CustomerID.IsIn(Numbers(3200)))
      .Build(FirebirdDialect(Major), FoldedDatabase);
    Assert.AreEqual(3200, Integer(Length(Statement.Params)));
    // 1500 + 1500 + 200, joined by OR and put in parentheses so that the rest of the statement is unaffected
    Assert.IsTrue(Statement.Text.StartsWith('SELECT C.* FROM CUSTOMERS C WHERE (C.CUSTOMERID IN (:p1, :p2'), Statement.Text);
    Assert.IsTrue(Pos(', :p1500) OR C.CUSTOMERID IN (:p1501, ', Statement.Text) > 0, Statement.Text);
    Assert.IsTrue(Pos(', :p3000) OR C.CUSTOMERID IN (:p3001, ', Statement.Text) > 0, Statement.Text);
    Assert.IsTrue(Statement.Text.EndsWith(', :p3200))'), Statement.Text);
  end;
end;

procedure TFirebirdDialectTests.NegatedListsPastTheLimitAreSplit;
begin
  var C := TSqlTables.Get<TFbCustomer>('C');
  var Statement := TSql.SelectFrom(C.Table).Where(C.CustomerID.NotIn(Numbers(1501))).Build(FirebirdDialect(3), FoldedDatabase);
  // NOT IN over several lists is the AND of the lists
  Assert.IsTrue(Statement.Text.StartsWith('SELECT C.* FROM CUSTOMERS C WHERE (C.CUSTOMERID NOT IN (:p1, :p2'), Statement.Text);
  Assert.IsTrue(Pos(', :p1500) AND C.CUSTOMERID NOT IN (:p1501))', Statement.Text) > 0, Statement.Text);
end;

procedure TFirebirdDialectTests.FiveHoldsLongerLists;
begin
  var C := TSqlTables.Get<TFbCustomer>('C');
  var Statement := TSql.SelectFrom(C.Table).Where(C.CustomerID.IsIn(Numbers(3200))).Build(FirebirdDialect(5), FoldedDatabase);
  Assert.IsTrue(Statement.Text.StartsWith('SELECT C.* FROM CUSTOMERS C WHERE C.CUSTOMERID IN (:p1, :p2'), Statement.Text);
  Assert.AreEqual(0, Pos(' OR ', Statement.Text));
  // the statement's own limit still holds
  CheckRaises(procedure
    begin
      TSql.SelectFrom(C.Table).Where(C.CustomerID.IsIn(Numbers(65536))).Build(FirebirdDialect(5), FoldedDatabase);
    end, '65535');
end;

procedure TFirebirdDialectTests.NameLengthIsCheckedPerVersion;
begin
  var Name31 := StringOfChar('A', 31);
  var Name40 := StringOfChar('A', 40);
  var Name64 := StringOfChar('A', 64);
  Assert.AreEqual(Name31, FirebirdDialect(3).QuoteName(Name31));
  CheckRaises(procedure begin FirebirdDialect(3).QuoteName(Name40); end, '31');
  Assert.AreEqual(Name40, FirebirdDialect(4).QuoteName(Name40));
  CheckRaises(procedure begin FirebirdDialect(5).QuoteName(Name64); end, '63');
  // 3.0 counts bytes: sixteen letters of two bytes each are 32
  CheckRaises(procedure begin FirebirdDialect(3).QuoteName(StringOfChar(Char(#$00C6), 16)); end, '31');
  Assert.AreEqual('"' + StringOfChar(Char(#$00C6), 16) + '"', FirebirdDialect(4).QuoteName(StringOfChar(Char(#$00C6), 16)));
end;

/// The column metadata Firebird's catalog gives for a type, sub-type, scale, length and precision.
function FbColumn(AType, ASubType, AScale, ALength, APrecision: Integer; ACharLength: Integer = 0): TSqlColumnInfo;
begin
  Result := FirebirdColumnInfo('c', AType, ASubType, AScale, ALength, APrecision, ACharLength);
end;

procedure TFirebirdDialectTests.ColumnTypesAreMapped;
begin
  // the codes of RDB$FIELDS.RDB$FIELD_TYPE
  Assert.AreEqual(Ord(ftSmallint), Ord(FbColumn(7, 0, 0, 2, 0).DataType));
  Assert.AreEqual(Ord(ftInteger), Ord(FbColumn(8, 0, 0, 4, 0).DataType));
  Assert.AreEqual(Ord(ftLargeint), Ord(FbColumn(16, 0, 0, 8, 0).DataType));
  Assert.AreEqual(Ord(ftBoolean), Ord(FbColumn(23, 0, 0, 1, 0).DataType));
  Assert.AreEqual(Ord(ftSingle), Ord(FbColumn(10, 0, 0, 4, 0).DataType));
  Assert.AreEqual(Ord(ftFloat), Ord(FbColumn(27, 0, 0, 8, 0).DataType));
  Assert.AreEqual(Ord(ftDate), Ord(FbColumn(12, 0, 0, 4, 0).DataType));
  Assert.AreEqual(Ord(ftTime), Ord(FbColumn(13, 0, 0, 4, 0).DataType));
  Assert.AreEqual(Ord(ftDateTime), Ord(FbColumn(35, 0, 0, 8, 0).DataType));
  // text is Unicode: VARCHAR(40) is 14 and CHAR(3) is 14 with a character length
  Assert.AreEqual(Ord(ftWideString), Ord(FbColumn(37, 0, 0, 160, 0, 40).DataType));
  Assert.AreEqual(40, FbColumn(37, 0, 0, 160, 0, 40).Size);
  Assert.AreEqual(Ord(ftFixedWideChar), Ord(FbColumn(14, 0, 0, 12, 0, 3).DataType));
  Assert.AreEqual(3, FbColumn(14, 0, 0, 12, 0, 3).Size);
  // a text blob (sub-type 1) is a memo; any other blob is binary
  Assert.AreEqual(Ord(ftWideMemo), Ord(FbColumn(261, 1, 0, 8, 0).DataType));
  Assert.AreEqual(Ord(ftBlob), Ord(FbColumn(261, 0, 0, 8, 0).DataType));
  // NUMERIC(12,3) and DECIMAL(9,2) are stored in an integer with a negative scale
  var Money := FbColumn(8, 1, -2, 4, 9);
  Assert.AreEqual(Ord(ftFMTBcd), Ord(Money.DataType));
  Assert.AreEqual(9, Money.Precision);
  Assert.AreEqual(2, Money.Scale);
  var Wide := FbColumn(16, 2, -4, 8, 18);
  Assert.AreEqual(Ord(ftFMTBcd), Ord(Wide.DataType));
  Assert.AreEqual(18, Wide.Precision);
  Assert.AreEqual(4, Wide.Scale);
  // types with no typed column are left for TSqlField
  Assert.AreEqual(Ord(ftUnknown), Ord(FbColumn(24, 0, 0, 8, 34).DataType), 'DECFLOAT(16)');
  Assert.AreEqual(Ord(ftUnknown), Ord(FbColumn(26, 0, 0, 16, 38).DataType), 'INT128');
end;

initialization
  TDUnitX.RegisterTestFixture(TFirebirdDialectTests);

end.
