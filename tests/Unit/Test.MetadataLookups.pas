{*
 * Test.MetadataLookups
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TMetadataLookupTests — one statement asks for each of its tables once, however many columns.
 *}

unit Test.MetadataLookups;

interface

uses
  System.SysUtils, DUnitX.TestFramework, TypedSql, TypedSql.Expressions, Test.Support;

type
  /// Passes lookups on and writes down which tables were asked for.
  TRecordingMetadata = class(TInterfacedObject, ISqlMetadataSource)
  private
    FInner: ISqlMetadataSource;
  public
    Asked: string;
    constructor Create;
    function TryGetTable(const ATableName: string; out AInfo: TSqlTableInfo): Boolean;
  end;

  [TestFixture]
  TMetadataLookupTests = class
  private
    function Lookups(const AStatement: ISqlStatement; const ADialect: ISqlDialect): string;
  public
    [Test] procedure InsertAsksOnce;
    [Test] procedure JoinAsksOncePerTable;
    [Test] procedure UnknownTableIsAskedOnce;
    [Test] procedure ReturningAKeyAsksOnce;
    [Test] procedure EveryBuildAsksAgain;
  end;

implementation

type
  [Table('Customer')]
  TCustomer = record
    Table: TSqlTable;
    Id: TSqlColumn<Integer>;
    Name, City: TSqlColumn<string>;
  end;

  [Table('Orders')]
  TOrders = record
    Table: TSqlTable;
    Id, CustomerId: TSqlColumn<Integer>;
  end;

  [Table('Elsewhere')]
  TElsewhere = record
    Table: TSqlTable;
    Id, Other: TSqlColumn<Integer>;
  end;

constructor TRecordingMetadata.Create;
begin
  inherited Create;
  FInner := SampleMetadata;
end;

function TRecordingMetadata.TryGetTable(const ATableName: string; out AInfo: TSqlTableInfo): Boolean;
begin
  Asked := Asked + ATableName + ';';
  Result := FInner.TryGetTable(ATableName, AInfo);
end;

function TMetadataLookupTests.Lookups(const AStatement: ISqlStatement; const ADialect: ISqlDialect): string;
begin
  var Recording := TRecordingMetadata.Create;
  var Source: ISqlMetadataSource := Recording;
  AStatement.Build(ADialect, Source);
  Result := Recording.Asked;
end;

procedure TMetadataLookupTests.InsertAsksOnce;
begin
  var C := TSqlTables.Get<TCustomer>;
  var Insert := TSql.InsertInto(C.Table).Value(C.Name, 'a').Value(C.City, 'b');
  Assert.AreEqual('Customer;', Lookups(Insert, SQLiteDialect));
  Assert.AreEqual('Customer;', Lookups(Insert, SqlServerDialect));
end;

procedure TMetadataLookupTests.JoinAsksOncePerTable;
begin
  var C := TSqlTables.Get<TCustomer>('c');
  var O := TSqlTables.Get<TOrders>('o');
  Assert.AreEqual('Customer;Orders;', Lookups(TSql.Select([C.Name, O.Id]).From(C.Table)
    .Join(O.Table).On(O.CustomerId = C.Id).Where(C.City = 'x').OrderBy(C.Name), SQLiteDialect));
end;

procedure TMetadataLookupTests.UnknownTableIsAskedOnce;
begin
  var E := TSqlTables.Get<TElsewhere>;
  Assert.AreEqual('Elsewhere;', Lookups(TSql.SelectFrom(E.Table).Where(E.Id = 1).Where(E.Other = 2), SQLiteDialect));
end;

procedure TMetadataLookupTests.ReturningAKeyAsksOnce;
begin
  var C := TSqlTables.Get<TCustomer>;
  var Insert := TSql.InsertInto(C.Table).Value(C.Name, 'a');
  var Dialects: TArray<ISqlDialect> := [SQLiteDialect, SqlServerDialect];
  for var Dialect in Dialects do
  begin
    var Recording := TRecordingMetadata.Create;
    var Source: ISqlMetadataSource := Recording;
    Insert.BuildReturningKey(Dialect, Source);
    Assert.AreEqual('Customer;', Recording.Asked);
  end;
end;

procedure TMetadataLookupTests.EveryBuildAsksAgain;
begin
  // nothing is remembered between statements: a table may have changed
  var C := TSqlTables.Get<TCustomer>;
  var Query := TSql.SelectFrom(C.Table).Where(C.Id = 1);
  var Recording := TRecordingMetadata.Create;
  var Source: ISqlMetadataSource := Recording;
  Query.Build(SQLiteDialect, Source);
  Query.Build(SQLiteDialect, Source);
  Assert.AreEqual('Customer;Customer;', Recording.Asked);
end;

initialization
  TDUnitX.RegisterTestFixture(TMetadataLookupTests);

end.
