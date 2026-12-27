{*
 * Test.Cache
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TCacheTests — the shared metadata cache and its keys, without a database.
 *}

unit Test.Cache;

interface

uses
  System.SysUtils, DUnitX.TestFramework, TypedSql, TypedSql.Metadata;

type
  [TestFixture]
  TCacheTests = class
  private
    FCalls: Integer;
    FFound, FCacheable: Boolean;
    function Source(const AKey: string): ISqlMetadataSource;
    function Ask(const ASource: ISqlMetadataSource; const ATable: string): Boolean;
  public
    [Setup] procedure Setup;
    [Test] procedure SecondLookupUsesTheCache;
    [Test] procedure KeysSeparateDatabases;
    [Test] procedure EmptyKeyNeverCaches;
    [Test] procedure SomeResultsAreNotStored;
    [Test] procedure ClearReloads;
    [Test] procedure ParallelLookups;
    [Test] procedure SQLiteKeys;
    [Test] procedure ExplicitKeysDependOnTheDialect;
  end;

implementation

uses
  System.Threading, System.SyncObjs, Test.Support;

procedure TCacheTests.Setup;
begin
  TSqlMetadataCache.Clear;
  FCalls := 0;
  FFound := True;
  FCacheable := True;
end;

function TCacheTests.Source(const AKey: string): ISqlMetadataSource;
begin
  Result := TSqlCachedMetadata.Create(AKey,
    function(const ATableName: string; out AInfo: TSqlTableInfo; out ACacheable: Boolean): Boolean
    begin
      AtomicIncrement(FCalls);
      AInfo := Default(TSqlTableInfo);
      AInfo.Name := ATableName;
      ACacheable := FCacheable;
      Result := FFound;
    end);
end;

function TCacheTests.Ask(const ASource: ISqlMetadataSource; const ATable: string): Boolean;
begin
  var Info: TSqlTableInfo;
  Result := ASource.TryGetTable(ATable, Info);
  if Result then
    Assert.IsTrue(SameText(ATable, Info.Name));
end;

procedure TCacheTests.SecondLookupUsesTheCache;
begin
  var First := Source('db');
  Assert.IsTrue(Ask(First, 'Customer'));
  Assert.IsTrue(Ask(First, 'CUSTOMER'));
  Assert.IsTrue(Ask(Source('db'), 'customer'));
  Assert.AreEqual(1, FCalls);
end;

procedure TCacheTests.KeysSeparateDatabases;
begin
  Ask(Source('one'), 'Customer');
  Ask(Source('two'), 'Customer');
  Assert.AreEqual(2, FCalls);
end;

procedure TCacheTests.EmptyKeyNeverCaches;
begin
  var Memory := Source('');
  Ask(Memory, 'Customer');
  Ask(Memory, 'Customer');
  Assert.AreEqual(2, FCalls);
end;

procedure TCacheTests.SomeResultsAreNotStored;
begin
  var Database := Source('db');
  FCacheable := False;
  Ask(Database, 'Temp');
  Ask(Database, 'Temp');
  Assert.AreEqual(2, FCalls);
  FCacheable := True;
  FFound := False;
  Assert.IsFalse(Ask(Database, 'Missing'));
  FFound := True;
  Assert.IsTrue(Ask(Database, 'Missing'));
end;

procedure TCacheTests.ClearReloads;
begin
  var Database := Source('db');
  Ask(Database, 'Customer');
  TSqlMetadataCache.Clear;
  Ask(Database, 'Customer');
  Assert.AreEqual(2, FCalls);
end;

procedure TCacheTests.ParallelLookups;
begin
  var Database := Source('db');
  var Failures := 0;
  TParallel.&For(1, 200,
    procedure(I: Integer)
    begin
      var Info: TSqlTableInfo;
      if not Database.TryGetTable('T' + IntToStr(I mod 5), Info) or
        (Info.Name <> 'T' + IntToStr(I mod 5)) then
        AtomicIncrement(Failures);
    end);
  Assert.AreEqual(0, Failures);
end;

procedure TCacheTests.SQLiteKeys;
begin
  var Relative := SqlMetadataKey('SQLite', '', 'shop.db', '');
  Assert.AreNotEqual('', Relative);
  Assert.AreEqual(Relative, SqlMetadataKey('SQLite', '', ExpandFileName('SHOP.DB'), ''));
  Assert.AreNotEqual(Relative, SqlMetadataKey('SQLite', '', 'shop.db', 'other'));
  Assert.AreNotEqual(Relative, SqlMetadataKey('SQLite', '', 'other.db', ''));
  Assert.AreEqual('', SqlMetadataKey('SQLite', '', '', ''));
  Assert.AreEqual('', SqlMetadataKey('SQLite', '', ':memory:', ''));
  Assert.AreEqual('', SqlMetadataKey('SQLite', '', 'file::memory:?cache=shared', ''));
  Assert.AreEqual('', SqlMetadataKey('SQLite', '', 'file:x?mode=memory', ''));
end;

procedure TCacheTests.ExplicitKeysDependOnTheDialect;
begin
  Assert.IsTrue(SQLiteDialect.AllowsExplicitKeys);
  Assert.IsFalse(SqlServerDialect.AllowsExplicitKeys);
end;

initialization
  TDUnitX.RegisterTestFixture(TCacheTests);

end.
