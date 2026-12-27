{*
 * Test.InterBase
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TInterBaseDialectTests — the InterBase dialect for 2020 and 15: quoting, paging, time, limits.
 *}

unit Test.InterBase;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TInterBaseDialectTests = class
  public
    [Test] procedure NamesAreQuotedOnlyWhenNeeded;
    [Test] procedure ReservedWordsAreQuoted;
    [Test] procedure PagingUsesRows;
    [Test] procedure KindAndLimitsPerVersion;
    [Test] procedure OnlyOldVersionsAreRefused;
    [Test] procedure UtcNowRaises;
    [Test] procedure DeclaredNamesFindTheDatabasesCasing;
    [Test] procedure ExactMixedCaseNamesAreQuoted;
    [Test] procedure LowerCaseAliasesAreQuotedConsistently;
    [Test] procedure PagingInAStatement;
    [Test] procedure ListsAreNeverSentAsJson;
    [Test] procedure ListsPastTheLimitAreRefused;
    [Test] procedure ParameterLimitIsChecked;
    [Test] procedure NameLengthIsCheckedPerVersion;
    [Test] procedure KeyIsFetchedFromTheTriggersGenerator;
    [Test] procedure KeyWithoutTheNullGuardIsRefused;
    [Test] procedure KeyWithoutATriggerIsRefused;
    [Test] procedure SuppliedKeyIsKeptWhenTheTriggerIsGuarded;
    [Test] procedure SuppliedKeyIsRefusedWhenTheTriggerOverwrites;
    [Test] procedure KeyCannotBeBothSuppliedAndReturned;
    [Test] procedure OtherDialectsFetchNoKey;
    [Test] procedure ColumnTypesAreMapped;
    [Test] procedure GuardedTriggerGivesTheGenerator;
    [Test] procedure UnguardedTriggerIsOverwriting;
    [Test] procedure TriggerWithoutTheColumnIsNoKey;
    [Test] procedure QuotedNamesInTheTriggerAreRead;
    [Test] procedure OtherAssignmentsAreNoKey;
  end;

implementation

uses
  System.SysUtils, Data.DB, TypedSql, TypedSql.Statement, TypedSql.Expressions, TypedSql.Metadata, TypedSql.Dialects,
  Test.Support;

type
  [Table('Customers')]
  TIbCustomer = record
    Table: TSqlTable;
    CustomerID: TSqlColumn<Integer>;
    CompanyName, City: TSqlColumn<string>;
    Created: TSqlColumn<TDateTime>;
  end;

  [Table('Customers')]
  TIbExactCustomer = record
    Table: TSqlTable;
    CompanyName: TSqlColumn<string>;
  end;

/// Metadata of a database whose names were created unquoted, so that InterBase folded them to upper case.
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

procedure TInterBaseDialectTests.NamesAreQuotedOnlyWhenNeeded;
begin
  var D := InterBaseDialect(15);
  // unquoted, InterBase folds a name to upper case: upper case is the plain form
  Assert.AreEqual('CUSTOMERS', D.QuoteName('CUSTOMERS'));
  Assert.AreEqual('CUSTOMER_ID2', D.QuoteName('CUSTOMER_ID2'));
  Assert.AreEqual('"_X"', D.QuoteName('_X'));
  Assert.AreEqual('"Customers"', D.QuoteName('Customers'));
  Assert.AreEqual('"customers"', D.QuoteName('customers'));
  Assert.AreEqual('"UNIT PRICE"', D.QuoteName('UNIT PRICE'));
  Assert.AreEqual('"1ST"', D.QuoteName('1ST'));
  Assert.AreEqual('"A""B"', D.QuoteName('A"B'));
end;

procedure TInterBaseDialectTests.ReservedWordsAreQuoted;
const
  Words: array[0..11] of string = ('USER', 'ORDER', 'TABLE', 'SELECT', 'VALUE', 'KEY', 'POSITION', 'YEAR',
    'TIME', 'ROWS', 'BOOLEAN', 'DECRYPT');
begin
  for var Word in Words do
    Assert.AreEqual('"' + Word + '"', InterBaseDialect(15).QuoteName(Word), Word);
  Assert.AreEqual('NAME', InterBaseDialect(15).QuoteName('NAME'));
  Assert.AreEqual('CITY', InterBaseDialect(14).QuoteName('CITY'));
end;

procedure TInterBaseDialectTests.PagingUsesRows;
begin
  for var Major := 14 to 15 do
  begin
    var D := InterBaseDialect(Major);
    Assert.AreEqual(' ROWS 10', D.PagingClause(-1, 10));
    Assert.AreEqual(' ROWS 10', D.PagingClause(0, 10));
    // ROWS counts from 1: skipping 5 rows starts at row 6
    Assert.AreEqual(' ROWS 6 TO 15', D.PagingClause(5, 10));
    Assert.AreEqual(' ROWS 6 TO 2147483647', D.PagingClause(5, -1));
    Assert.AreEqual(' ROWS 0', D.PagingClause(-1, 0));
    Assert.AreEqual(' ROWS 0', D.PagingClause(5, 0));
    Assert.AreEqual('', D.PagingClause(-1, -1));
    Assert.AreEqual('', D.PagingClause(0, -1));
    Assert.AreEqual('', D.TopClause(-1, 10), 'there is no TOP');
  end;
end;

procedure TInterBaseDialectTests.KindAndLimitsPerVersion;
begin
  for var Major := 14 to 15 do
  begin
    Assert.AreEqual(sdInterBase, InterBaseDialect(Major).Kind);
    Assert.IsTrue(InterBaseDialect(Major).NamesAreCaseSensitive);
    Assert.IsFalse(InterBaseDialect(Major).JsonListsExist);
    Assert.AreEqual(0, InterBaseDialect(Major).MaxInListItems, 'the statement limit is the one that counts');
    Assert.AreEqual(1000, InterBaseDialect(Major).MaxParams);
    Assert.AreEqual('50!%!_x!!', InterBaseDialect(Major).EscapeLike('50%_x!'));
  end;
  Assert.AreEqual(68, InterBaseDialect(14).MaxNameLength);
  Assert.AreEqual(67, InterBaseDialect(15).MaxNameLength);
end;

procedure TInterBaseDialectTests.OnlyOldVersionsAreRefused;
begin
  CheckRaises(procedure begin InterBaseDialect(13); end, 'InterBase 2020 or later');
  // a version newer than those tested behaves as the newest known
  Assert.AreEqual(67, InterBaseDialect(16).MaxNameLength);
end;

procedure TInterBaseDialectTests.UtcNowRaises;
begin
  CheckRaises(procedure begin InterBaseDialect(15).UtcNow; end, 'pass the time as a parameter');
  var C := TSqlTables.Get<TIbCustomer>('C');
  CheckRaises(procedure
    begin
      TSql.Update(C.Table).SetValue(C.Created, TSql.UtcNow).Where(C.CustomerID = 1).Build(InterBaseDialect(14));
    end, 'InterBase cannot tell its client the time in UTC');
end;

procedure TInterBaseDialectTests.DeclaredNamesFindTheDatabasesCasing;
begin
  var C := TSqlTables.Get<TIbCustomer>('C');
  Assert.AreEqual('SELECT C.CUSTOMERID, C.COMPANYNAME FROM CUSTOMERS C WHERE C.CITY = :p1',
    TSql.Select([C.CustomerID, C.CompanyName]).From(C.Table).Where(C.City = 'Odense')
      .Build(InterBaseDialect(15), FoldedDatabase).Text, False);
end;

procedure TInterBaseDialectTests.ExactMixedCaseNamesAreQuoted;
begin
  var C := TSqlTables.Get<TIbExactCustomer>('C');
  Assert.AreEqual('SELECT C.* FROM "Customers" C WHERE C."CompanyName" = :p1',
    TSql.SelectFrom(C.Table).Where(C.CompanyName = 'x').Build(InterBaseDialect(14), MixedCaseDatabase).Text, False);
  // without metadata the name is rendered as declared: this is what a preview shows
  Assert.AreEqual('SELECT C.* FROM "Customers" C', TSql.SelectFrom(C.Table).AsSql(InterBaseDialect(15)), False);
end;

procedure TInterBaseDialectTests.LowerCaseAliasesAreQuotedConsistently;
begin
  // an unquoted c would mean C: a lower case alias is an exact name, so it is quoted wherever it appears
  var C := TSqlTables.Get<TIbCustomer>('c');
  Assert.AreEqual('SELECT "c".COMPANYNAME FROM CUSTOMERS "c" WHERE "c".CITY = :p1',
    TSql.Select([C.CompanyName]).From(C.Table).Where(C.City = 'x').Build(InterBaseDialect(15), FoldedDatabase).Text, False);
end;

procedure TInterBaseDialectTests.PagingInAStatement;
begin
  var C := TSqlTables.Get<TIbCustomer>('C');
  Assert.AreEqual('SELECT C.* FROM CUSTOMERS C ORDER BY C.COMPANYNAME ROWS 21 TO 30',
    TSql.SelectFrom(C.Table).OrderBy(C.CompanyName).Skip(20).Take(10)
      .Build(InterBaseDialect(15), FoldedDatabase).Text, False);
end;

procedure TInterBaseDialectTests.ListsAreNeverSentAsJson;
begin
  var C := TSqlTables.Get<TIbCustomer>('C');
  var Statement := TSql.SelectFrom(C.Table).Where(C.CustomerID.IsIn(Numbers(600))).Build(InterBaseDialect(15), FoldedDatabase);
  Assert.AreEqual(600, Integer(Length(Statement.Params)));
  Assert.IsTrue(Statement.Text.StartsWith('SELECT C.* FROM CUSTOMERS C WHERE C.CUSTOMERID IN (:p1, :p2'), Statement.Text);
  Assert.IsTrue(Pos('JSON', UpperCase(Statement.Text)) = 0);
end;

procedure TInterBaseDialectTests.ListsPastTheLimitAreRefused;
begin
  var C := TSqlTables.Get<TIbCustomer>('C');
  // one list, or several: the statement's parameters are counted, and a longer statement is answered wrongly
  CheckRaises(procedure
    begin
      TSql.SelectFrom(C.Table).Where(C.CustomerID.IsIn(Numbers(3200))).Build(InterBaseDialect(15), FoldedDatabase);
    end, 'allows 1000');
  CheckRaises(procedure
    begin
      TSql.SelectFrom(C.Table).Where(C.CustomerID.NotIn(Numbers(600)) and C.CustomerID.IsIn(Numbers(600)))
        .Build(InterBaseDialect(14), FoldedDatabase);
    end, 'allows 1000');
end;

procedure TInterBaseDialectTests.ParameterLimitIsChecked;
begin
  var C := TSqlTables.Get<TIbCustomer>('C');
  Assert.AreEqual(1000, Integer(Length(TSql.SelectFrom(C.Table).Where(C.CustomerID.IsIn(Numbers(1000)))
    .Build(InterBaseDialect(15), FoldedDatabase).Params)));
  // more would be answered wrongly by the server, without an error
  CheckRaises(procedure
    begin
      TSql.SelectFrom(C.Table).Where(C.CustomerID.IsIn(Numbers(1001))).Build(InterBaseDialect(15), FoldedDatabase);
    end, '1000');
end;

procedure TInterBaseDialectTests.NameLengthIsCheckedPerVersion;
begin
  var Name67 := StringOfChar('A', 67);
  var Name68 := StringOfChar('A', 68);
  var Name69 := StringOfChar('A', 69);
  Assert.AreEqual(Name67, InterBaseDialect(15).QuoteName(Name67));
  CheckRaises(procedure begin InterBaseDialect(15).QuoteName(Name68); end, '67');
  Assert.AreEqual(Name68, InterBaseDialect(14).QuoteName(Name68));
  CheckRaises(procedure begin InterBaseDialect(14).QuoteName(Name69); end, '68');
  // the limit is counted in bytes of the UTF-8 form: 34 letters of two bytes each are 68
  Assert.AreEqual('"' + StringOfChar(Char(#$00C6), 34) + '"', InterBaseDialect(14).QuoteName(StringOfChar(Char(#$00C6), 34)));
  CheckRaises(procedure begin InterBaseDialect(15).QuoteName(StringOfChar(Char(#$00C6), 34)); end, '67');
end;

/// Metadata of Customers whose key is filled by a trigger from the generator GEN_CUSTOMERS.
function TriggerKeyDatabase(AOverwritten: Boolean; AHasTrigger: Boolean = True): ISqlMetadataSource;
begin
  var Source := TSqlMemoryMetadata.Create;
  var Info := Default(TSqlTableInfo);
  Info.Name := 'CUSTOMERS';
  var Key := Col('CUSTOMERID', ftInteger, 0, 0, 0, AHasTrigger);
  if AHasTrigger then
  begin
    Key.KeyGenerator := 'GEN_CUSTOMERS';
    Key.KeyOverwritten := AOverwritten;
  end;
  Info.Columns := [Key, Col('COMPANYNAME', ftWideString, 40), Col('CITY', ftWideString, 15)];
  Source.Add(Info);
  Result := Source;
end;

procedure TInterBaseDialectTests.KeyIsFetchedFromTheTriggersGenerator;
begin
  var C := TSqlTables.Get<TIbCustomer>;
  var Statement := TSql.InsertInto(C.Table).Value(C.CompanyName, 'x')
    .BuildReturningKey(InterBaseDialect(15), TriggerKeyDatabase(False));
  // the key is read from the generator first and inserted with the row: the one number is ours alone
  Assert.AreEqual('INSERT INTO CUSTOMERS (COMPANYNAME, CUSTOMERID) VALUES (:p1, :p2)', Statement.Text, False);
  Assert.AreEqual('SELECT GEN_ID(GEN_CUSTOMERS, 1) FROM RDB$DATABASE', Statement.KeyQuery, False);
  Assert.AreEqual('p2', Statement.KeyParam);
  Assert.AreEqual(2, Integer(Length(Statement.Params)));
  Assert.AreEqual('p2', Statement.Params[1].Name);
  Assert.AreEqual(Ord(ftLargeint), Ord(Statement.Params[1].DataType));
end;

procedure TInterBaseDialectTests.KeyWithoutTheNullGuardIsRefused;
begin
  var C := TSqlTables.Get<TIbCustomer>;
  CheckRaises(procedure
    begin
      TSql.InsertInto(C.Table).Value(C.CompanyName, 'x').BuildReturningKey(InterBaseDialect(15), TriggerKeyDatabase(True));
    end, 'IF (NEW.CUSTOMERID IS NULL)');
end;

procedure TInterBaseDialectTests.KeyWithoutATriggerIsRefused;
begin
  var C := TSqlTables.Get<TIbCustomer>;
  CheckRaises(procedure
    begin
      TSql.InsertInto(C.Table).Value(C.CompanyName, 'x')
        .BuildReturningKey(InterBaseDialect(15), TriggerKeyDatabase(False, False));
    end, 'no identity column');
end;

procedure TInterBaseDialectTests.SuppliedKeyIsKeptWhenTheTriggerIsGuarded;
begin
  var C := TSqlTables.Get<TIbCustomer>;
  Assert.AreEqual('INSERT INTO CUSTOMERS (CUSTOMERID, COMPANYNAME) VALUES (:p1, :p2)',
    TSql.InsertInto(C.Table).Value(C.CustomerID, 7).Value(C.CompanyName, 'x')
      .Build(InterBaseDialect(15), TriggerKeyDatabase(False)).Text, False);
end;

procedure TInterBaseDialectTests.SuppliedKeyIsRefusedWhenTheTriggerOverwrites;
begin
  var C := TSqlTables.Get<TIbCustomer>;
  // the trigger would replace the number: it would be lost without a word
  CheckRaises(procedure
    begin
      TSql.InsertInto(C.Table).Value(C.CustomerID, 7).Value(C.CompanyName, 'x')
        .Build(InterBaseDialect(15), TriggerKeyDatabase(True));
    end, 'assigned by the database');
end;

procedure TInterBaseDialectTests.KeyCannotBeBothSuppliedAndReturned;
begin
  var C := TSqlTables.Get<TIbCustomer>;
  CheckRaises(procedure
    begin
      TSql.InsertInto(C.Table).Value(C.CustomerID, 7).Value(C.CompanyName, 'x')
        .BuildReturningKey(InterBaseDialect(15), TriggerKeyDatabase(False));
    end, 'you supply the key yourself');
end;

procedure TInterBaseDialectTests.OtherDialectsFetchNoKey;
begin
  Assert.AreEqual('', FirebirdDialect(4).KeyGeneratorQuery('G'));
  Assert.AreEqual('', SqlServerDialect.KeyGeneratorQuery('G'));
  Assert.AreEqual('SELECT GEN_ID("gen_x", 1) FROM RDB$DATABASE', InterBaseDialect(14).KeyGeneratorQuery('gen_x'), False);
  var Statement := Default(TSqlStatement);
  Assert.AreEqual('', Statement.KeyQuery);
end;

/// The column metadata InterBase's catalog gives for a type, sub-type, scale, length and precision.
function IbColumn(AType, ASubType, AScale, ALength, APrecision: Integer; ACharLength: Integer = 0): TSqlColumnInfo;
begin
  Result := InterBaseColumnInfo('c', AType, ASubType, AScale, ALength, APrecision, ACharLength);
end;

procedure TInterBaseDialectTests.ColumnTypesAreMapped;
begin
  // the codes of RDB$FIELDS.RDB$FIELD_TYPE, as read from an InterBase 15 database
  Assert.AreEqual(Ord(ftSmallint), Ord(IbColumn(7, 0, 0, 2, 0).DataType));
  Assert.AreEqual(Ord(ftInteger), Ord(IbColumn(8, 0, 0, 4, 0).DataType));
  Assert.AreEqual(Ord(ftBoolean), Ord(IbColumn(17, 0, 0, 2, 0).DataType), 'BOOLEAN is 17 here, 23 in Firebird');
  Assert.AreEqual(Ord(ftSingle), Ord(IbColumn(10, 0, 0, 4, 0).DataType));
  Assert.AreEqual(Ord(ftFloat), Ord(IbColumn(27, 0, 0, 8, 0).DataType));
  Assert.AreEqual(Ord(ftDate), Ord(IbColumn(12, 0, 0, 4, 0).DataType));
  Assert.AreEqual(Ord(ftTime), Ord(IbColumn(13, 0, 0, 4, 0).DataType));
  Assert.AreEqual(Ord(ftDateTime), Ord(IbColumn(35, 0, 0, 8, 0).DataType));
  // there is no BIGINT: a 64-bit integer is NUMERIC(18,0), which is read as a large integer
  Assert.AreEqual(Ord(ftLargeint), Ord(IbColumn(16, 1, 0, 8, 18).DataType));
  Assert.AreEqual(Ord(ftFMTBcd), Ord(IbColumn(16, 1, -4, 8, 18).DataType));
  Assert.AreEqual(4, IbColumn(16, 1, -4, 8, 18).Scale);
  Assert.AreEqual(Ord(ftFMTBcd), Ord(IbColumn(8, 2, -2, 4, 9).DataType));
  Assert.AreEqual(Ord(ftWideString), Ord(IbColumn(37, 0, 0, 160, 0, 40).DataType));
  Assert.AreEqual(40, IbColumn(37, 0, 0, 160, 0, 40).Size);
  Assert.AreEqual(Ord(ftFixedWideChar), Ord(IbColumn(14, 0, 0, 12, 0, 3).DataType));
  Assert.AreEqual(Ord(ftWideMemo), Ord(IbColumn(261, 1, 0, 8, 0).DataType));
  Assert.AreEqual(Ord(ftBlob), Ord(IbColumn(261, 0, 0, 8, 0).DataType));
end;

const
  GuardedTrigger = 'AS' + sLineBreak + 'BEGIN' + sLineBreak + '  if (new.id is null) then' + sLineBreak +
    '    new.id = gen_id(gen_pr5, 1);' + sLineBreak + 'END';

procedure TInterBaseDialectTests.GuardedTriggerGivesTheGenerator;
begin
  var Generator: string;
  var Guarded: Boolean;
  Assert.IsTrue(InterBaseTriggerKey(GuardedTrigger, 'ID', Generator, Guarded));
  Assert.AreEqual('GEN_PR5', Generator, 'an unquoted name is the upper case one');
  Assert.IsTrue(Guarded);
  Assert.IsTrue(InterBaseTriggerKey('AS BEGIN IF (NEW.ID IS NULL OR NEW.ID = 0) THEN NEW.ID=GEN_ID(G1,1); END', 'ID',
    Generator, Guarded));
  Assert.AreEqual('G1', Generator);
  Assert.IsTrue(Guarded);
end;

procedure TInterBaseDialectTests.UnguardedTriggerIsOverwriting;
begin
  var Generator: string;
  var Guarded: Boolean;
  Assert.IsTrue(InterBaseTriggerKey('AS BEGIN NEW.ID = GEN_ID(GEN_X, 1); END', 'ID', Generator, Guarded));
  Assert.AreEqual('GEN_X', Generator);
  Assert.IsFalse(Guarded);
end;

procedure TInterBaseDialectTests.TriggerWithoutTheColumnIsNoKey;
begin
  var Generator: string;
  var Guarded: Boolean;
  Assert.IsFalse(InterBaseTriggerKey(GuardedTrigger, 'IDX', Generator, Guarded), 'IDX is not ID');
  Assert.IsFalse(InterBaseTriggerKey(GuardedTrigger, 'CODE', Generator, Guarded));
  Assert.IsFalse(InterBaseTriggerKey('', 'ID', Generator, Guarded));
end;

procedure TInterBaseDialectTests.QuotedNamesInTheTriggerAreRead;
begin
  var Generator: string;
  var Guarded: Boolean;
  Assert.IsTrue(InterBaseTriggerKey('AS BEGIN IF (NEW."CustomerID" IS NULL) THEN NEW."CustomerID" = GEN_ID("GenCust", 1); END',
    'CustomerID', Generator, Guarded));
  Assert.AreEqual('GenCust', Generator, 'a quoted name keeps its case');
  Assert.IsTrue(Guarded);
  // a column written in lower case in an unquoted trigger is the upper case column
  Assert.IsFalse(InterBaseTriggerKey('AS BEGIN NEW.customerid = GEN_ID(G, 1); END', 'CustomerID', Generator, Guarded));
end;

procedure TInterBaseDialectTests.OtherAssignmentsAreNoKey;
begin
  var Generator: string;
  var Guarded: Boolean;
  // the column is set, but not from a generator
  Assert.IsFalse(InterBaseTriggerKey('AS BEGIN NEW.ID = NEW.ID + 1; END', 'ID', Generator, Guarded));
  Assert.IsFalse(InterBaseTriggerKey('AS BEGIN NEW.CREATED = CURRENT_TIMESTAMP; END', 'CREATED', Generator, Guarded));
end;

initialization
  TDUnitX.RegisterTestFixture(TInterBaseDialectTests);

end.
