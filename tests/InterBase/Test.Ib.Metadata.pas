{*
 * Test.Ib.Metadata
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TIbMetadataTests — the table metadata read from the InterBase system tables.
 *}

unit Test.Ib.Metadata;

interface

uses
  FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql.Metadata;

type
  [TestFixture]
  TIbMetadataTests = class
  private
    FConnection: TFDConnection;
    FSource: ISqlMetadataSource;
    function Column(const ATable, AColumn: string): TSqlColumnInfo;
  public
    [SetupFixture] procedure SetupFixture;
    [TearDownFixture] procedure TearDownFixture;
    [Test] procedure DialectMatchesTheServerVersion;
    [Test] procedure TableIsFoundWhateverTheCase;
    [Test] procedure ColumnTypesAreRead;
    [Test] procedure KeysFilledByATriggerAreFound;
    [Test] procedure ATriggerWithoutTheNullGuardIsFound;
    [Test] procedure TriggersThatAreInactiveOrAfterAreNoKey;
    [Test] procedure ComputedColumnsAreComputed;
    [Test] procedure MixedCaseNamesKeepTheirCase;
    [Test] procedure ViewsAreRead;
    [Test] procedure UnknownTablesAreNotFound;
    [Test] procedure DomainsReadAsTheirBaseType;
    [Test] procedure SystemTablesAreReadToo;
  end;

implementation

uses
  System.SysUtils, Data.DB, TypedSql, TypedSql.Dialects, TypedSql.FireDAC, Test.Ib.Support;

procedure TIbMetadataTests.SetupFixture;
begin
  RecreateSchema;
  FConnection := OpenFireDAC;
  FSource := TSqlFireDAC.Metadata(FConnection);
end;

procedure TIbMetadataTests.TearDownFixture;
begin
  FSource := nil;
  FConnection.Free;
end;

function TIbMetadataTests.Column(const ATable, AColumn: string): TSqlColumnInfo;
begin
  var Info: TSqlTableInfo;
  Assert.IsTrue(FSource.TryGetTable(ATable, Info), ATable + ' not found');
  Assert.IsTrue(Info.TryGetColumn(AColumn, Result), AColumn + ' not found');
end;

procedure TIbMetadataTests.DialectMatchesTheServerVersion;
begin
  var Dialect := TSqlFireDAC.Dialect(FConnection);
  Assert.AreEqual(sdInterBase, Dialect.Kind);
  // 2020 is version 14 and takes 68 bytes in a name, 15 takes 67
  if ServerMajor = 14 then
    Assert.AreEqual(68, Dialect.MaxNameLength)
  else
    Assert.AreEqual(67, Dialect.MaxNameLength);
  Assert.AreEqual(0, Dialect.MaxInListItems);
  Assert.AreEqual(1000, Dialect.MaxParams);
end;

procedure TIbMetadataTests.TableIsFoundWhateverTheCase;
begin
  var Info: TSqlTableInfo;
  Assert.IsTrue(FSource.TryGetTable('Customers', Info));
  Assert.AreEqual('CUSTOMERS', Info.Name);
  Assert.AreEqual(18, Integer(Length(Info.Columns)));
  Assert.AreEqual('CUSTOMERID', Info.Columns[0].Name);
end;

procedure TIbMetadataTests.ColumnTypesAreRead;
begin
  Assert.AreEqual(Ord(ftInteger), Ord(Column('customers', 'CustomerID').DataType));
  var Name := Column('customers', 'companyname');
  Assert.AreEqual(Ord(ftWideString), Ord(Name.DataType));
  Assert.AreEqual(40, Name.Size);
  Assert.IsFalse(Name.Nullable);
  Assert.IsTrue(Column('customers', 'city').Nullable);
  Assert.AreEqual(Ord(ftFixedWideChar), Ord(Column('customers', 'code').DataType));
  Assert.AreEqual(10, Column('customers', 'code').Size);
  Assert.AreEqual(Ord(ftWideMemo), Ord(Column('customers', 'notes').DataType));
  var Balance := Column('customers', 'balance');
  Assert.AreEqual(Ord(ftFMTBcd), Ord(Balance.DataType));
  Assert.AreEqual(18, Balance.Precision);
  Assert.AreEqual(4, Balance.Scale);
  var Ratio := Column('customers', 'ratio');
  Assert.AreEqual(9, Ratio.Precision);
  Assert.AreEqual(2, Ratio.Scale);
  Assert.AreEqual(Ord(ftBoolean), Ord(Column('customers', 'active').DataType));
  Assert.AreEqual(Ord(ftDate), Ord(Column('customers', 'born').DataType));
  Assert.AreEqual(Ord(ftTime), Ord(Column('customers', 'alarm').DataType));
  Assert.AreEqual(Ord(ftDateTime), Ord(Column('customers', 'stamp').DataType));
  Assert.AreEqual(Ord(ftLargeint), Ord(Column('customers', 'big').DataType));
  Assert.AreEqual(Ord(ftSmallint), Ord(Column('customers', 'small').DataType));
  Assert.AreEqual(Ord(ftSingle), Ord(Column('customers', 'price').DataType));
  Assert.AreEqual(Ord(ftFloat), Ord(Column('customers', 'weight').DataType));
  Assert.AreEqual(Ord(ftBlob), Ord(Column('customers', 'payload').DataType));
end;

procedure TIbMetadataTests.KeysFilledByATriggerAreFound;
begin
  var Key := Column('customers', 'customerid');
  Assert.IsTrue(Key.Identity);
  Assert.AreEqual('GEN_CUSTOMERS', Key.KeyGenerator);
  Assert.IsFalse(Key.KeyOverwritten);
  Assert.IsTrue(Column('Order Details', 'orderid').Identity);
  Assert.AreEqual('GEN_DETAILS', Column('Order Details', 'orderid').KeyGenerator);
  Assert.IsFalse(Column('customers', 'big').Identity);
  var Info: TSqlTableInfo;
  Assert.IsTrue(FSource.TryGetTable('customers', Info));
  Assert.IsTrue(Info.TryGetIdentity(Key));
  Assert.AreEqual('CUSTOMERID', Key.Name);
  Assert.IsTrue(FSource.TryGetTable('plain', Info));
  Assert.IsFalse(Info.TryGetIdentity(Key));
end;

procedure TIbMetadataTests.ATriggerWithoutTheNullGuardIsFound;
begin
  FConnection.ExecSQL('CREATE TABLE UNGUARDED (ID INTEGER NOT NULL PRIMARY KEY, NAME VARCHAR(10))');
  FConnection.ExecSQL('CREATE GENERATOR GEN_UNGUARDED');
  FConnection.ExecSQL('CREATE TRIGGER TRG_UNGUARDED FOR UNGUARDED ACTIVE BEFORE INSERT POSITION 0 AS BEGIN ' +
    'NEW.ID = GEN_ID(GEN_UNGUARDED, 1); END');
  TSqlMetadataCache.Clear;
  var Key := Column('unguarded', 'id');
  Assert.IsTrue(Key.Identity);
  Assert.AreEqual('GEN_UNGUARDED', Key.KeyGenerator);
  Assert.IsTrue(Key.KeyOverwritten, 'a given key would be replaced');
end;

procedure TIbMetadataTests.TriggersThatAreInactiveOrAfterAreNoKey;
begin
  FConnection.ExecSQL('CREATE TABLE LATE (ID INTEGER NOT NULL PRIMARY KEY, NAME VARCHAR(10))');
  FConnection.ExecSQL('CREATE GENERATOR GEN_LATE');
  FConnection.ExecSQL('CREATE TRIGGER TRG_LATE FOR LATE ACTIVE AFTER INSERT POSITION 0 AS BEGIN ' +
    'NEW.ID = GEN_ID(GEN_LATE, 1); END');
  FConnection.ExecSQL('CREATE TABLE SLEEPING (ID INTEGER NOT NULL PRIMARY KEY, NAME VARCHAR(10))');
  FConnection.ExecSQL('CREATE TRIGGER TRG_SLEEPING FOR SLEEPING INACTIVE BEFORE INSERT POSITION 0 AS BEGIN ' +
    'IF (NEW.ID IS NULL) THEN NEW.ID = GEN_ID(GEN_LATE, 1); END');
  TSqlMetadataCache.Clear;
  Assert.IsFalse(Column('late', 'id').Identity);
  Assert.IsFalse(Column('sleeping', 'id').Identity);
end;

procedure TIbMetadataTests.ComputedColumnsAreComputed;
begin
  Assert.IsTrue(Column('customers', 'doubled').Computed);
  Assert.IsFalse(Column('customers', 'big').Computed);
end;

procedure TIbMetadataTests.MixedCaseNamesKeepTheirCase;
begin
  var Info: TSqlTableInfo;
  Assert.IsTrue(FSource.TryGetTable('Order Details', Info));
  Assert.AreEqual('Order Details', Info.Name);
  Assert.AreEqual('Unit Price', Info.Columns[1].Name);
  Assert.IsTrue(FSource.TryGetTable('mixedcase', Info), 'found whatever the case');
  Assert.AreEqual('mixedCase', Info.Name);
  Assert.AreEqual('lowerColumn', Info.Columns[0].Name);
end;

procedure TIbMetadataTests.ViewsAreRead;
begin
  Assert.AreEqual(Ord(ftWideString), Ord(Column('cities', 'city').DataType));
  Assert.AreEqual(15, Column('cities', 'city').Size);
end;

procedure TIbMetadataTests.UnknownTablesAreNotFound;
begin
  var Info: TSqlTableInfo;
  Assert.IsFalse(FSource.TryGetTable('NoSuchTable', Info));
end;

procedure TIbMetadataTests.DomainsReadAsTheirBaseType;
begin
  var Nick := Column('customers', 'nick');
  Assert.AreEqual(Ord(ftWideString), Ord(Nick.DataType));
  Assert.AreEqual(20, Nick.Size);
end;

procedure TIbMetadataTests.SystemTablesAreReadToo;
begin
  var Info: TSqlTableInfo;
  Assert.IsTrue(FSource.TryGetTable('rdb$relations', Info));
  Assert.AreEqual('RDB$RELATIONS', Info.Name);
  Assert.AreEqual('RDB$RELATION_NAME', Column('rdb$relations', 'rdb$relation_name').Name);
end;

initialization
  TDUnitX.RegisterTestFixture(TIbMetadataTests);

end.
