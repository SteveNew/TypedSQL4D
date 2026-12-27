{*
 * Test.Facade
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TFacadeTests — what user code can do with only the TypedSql unit.
 *}

unit Test.Facade;

interface

uses
  // deliberately no other TypedSql units: these two are what a unit with typed records adds
  System.SysUtils, Data.DB, DUnitX.TestFramework, TypedSql, TypedSql.Expressions;

type
  [Table('Customer')]
  TFacadeCustomer = record
    Table: TSqlTable;
    Id: TSqlColumn<Integer>;
    Name: TSqlColumn<string>;
  end;

  [TestFixture]
  TFacadeTests = class
  public
    [Test] procedure ShowsSqlForBothDialects;
    [Test] procedure SuppliesMetadata;
    [Test] procedure AsSqlGivesTheTextOnly;
  end;

implementation

procedure TFacadeTests.ShowsSqlForBothDialects;
begin
  var C := TSqlTables.Get<TFacadeCustomer>('c');
  var Query := TSql.SelectFrom(C.Table).Where(C.Id = 1);
  var Dialects: TArray<ISqlDialect> := [SqlServerDialect, SQLiteDialect];
  for var Dialect in Dialects do
  begin
    var Statement: TSqlStatement := Query.Build(Dialect);
    var Param: TSqlParam := Statement.Params[0];
    Assert.AreEqual('SELECT c.* FROM Customer c WHERE c.Id = :p1' + sLineBreak + Param.Describe,
      Query.DebugText(Dialect), False);
  end;
end;

procedure TFacadeTests.SuppliesMetadata;
begin
  var Column := Default(TSqlColumnInfo);
  Column.Name := 'Name';
  Column.DataType := ftString;
  Column.Size := 20;
  var Info := Default(TSqlTableInfo);
  Info.Name := 'Customer';
  Info.Columns := [Column];
  var Memory := TSqlMemoryMetadata.Create;
  Memory.Add(Info);
  var Source: ISqlMetadataSource := Memory;
  var C := TSqlTables.Get<TFacadeCustomer>('c');
  var Statement := TSql.SelectFrom(C.Table).Where(C.Name = 'x').Build(SqlServerDialect, Source);
  Assert.AreEqual(':p1 ftString size=20 value=''x''', Statement.Params[0].Describe, False);
end;

procedure TFacadeTests.AsSqlGivesTheTextOnly;
begin
  var C := TSqlTables.Get<TFacadeCustomer>('c');
  var Query := TSql.SelectFrom(C.Table).Where(C.Name = 'Aarhus').Take(5);
  // values stay parameters; the text differs per dialect
  Assert.AreEqual('SELECT TOP (5) c.* FROM Customer c WHERE c.Name = :p1',
    Query.AsSql(SqlServerDialect), False);
  Assert.AreEqual('SELECT c.* FROM Customer c WHERE c.Name = :p1 LIMIT 5',
    Query.AsSql(SQLiteDialect), False);
  var Insert := TSql.InsertInto(C.Table).Value(C.Name, 'x');
  Assert.AreEqual('INSERT INTO Customer (Name) VALUES (:p1)', Insert.AsSql(SQLiteDialect), False);
end;

initialization
  TDUnitX.RegisterTestFixture(TFacadeTests);

end.
