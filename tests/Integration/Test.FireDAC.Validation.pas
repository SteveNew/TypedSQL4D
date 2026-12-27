{*
 * Test.FireDAC.Validation
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TSQLiteValidationTests — the declared records against an SQLite database.
 *}

unit Test.FireDAC.Validation;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql, TypedSql.Expressions, Test.FireDAC.Support;

type
  [Table('Names')]
  TNamesView = record
    Table: TSqlTable;
    Id, Name: TSqlField;
  end;

  [Table('main.Order')]
  TReservedName = record
    Table: TSqlTable;
    &Key: TSqlField;
  end;

  /// Declared types that fit the SQLite schema, and some that do not.
  [Table('Customer')]
  TTypedSqliteCustomer = record
    Table: TSqlTable;
    Id: TSqlColumn<Integer>;
    Name, City, Code: TSqlColumn<string>;
    [Column('created_at')] Created: TSqlColumn<TDateTime>;
    Born: TSqlColumn<TDate>;
    Active: TSqlColumn<Boolean>;
    Uid: TSqlColumn<TGUID>;
    Total: TSqlColumn<Currency>;
  end;

  [Table('Customer')]
  TWrongSqliteCustomer = record
    Table: TSqlTable;
    Id: TSqlColumn<string>;
    Born: TSqlColumn<TDateTime>;
  end;

  [TestFixture]
  TSQLiteValidationTests = class
  public
    [Test] procedure DeclaredRecordsMatchTheSchema;
    [Test] procedure ViewsAndReservedNames;
    [Test] procedure ReportsExactlyTheMissingColumn;
    [Test] procedure DeclaredTypesAreChecked;
  end;

implementation

uses
  System.TypInfo, TypedSql.FireDAC;

procedure TSQLiteValidationTests.DeclaredTypesAreChecked;
begin
  var Connection := MemoryDatabase;
  try
    var Metadata := TSqlFireDAC.Metadata(Connection);
    TSqlValidation.Check(Metadata, [TypeInfo(TTypedSqliteCustomer)]);
    var Problems := TSqlValidation.Problems(Metadata, [TypeInfo(TWrongSqliteCustomer)]);
    Assert.AreEqual(2, Integer(Length(Problems)), string.Join('|', Problems));
    Assert.IsTrue(Pos('declare TSqlColumn<Int64>', Problems[0]) > 0, Problems[0]);
    Assert.IsTrue(Pos('declare TSqlColumn<TDate>', Problems[1]) > 0, Problems[1]);
  finally
    Connection.Free;
  end;
end;

procedure TSQLiteValidationTests.DeclaredRecordsMatchTheSchema;
begin
  var Connection := MemoryDatabase;
  try
    TSqlValidation.Check(TSqlFireDAC.Metadata(Connection), [TypeInfo(TCustomer), TypeInfo(TOrders)]);
  finally
    Connection.Free;
  end;
end;

procedure TSQLiteValidationTests.ViewsAndReservedNames;
begin
  var Connection := MemoryDatabase;
  try
    Connection.ExecSQL('CREATE VIEW Names AS SELECT Id, Name FROM Customer');
    Connection.ExecSQL('CREATE TABLE [Order] ([Key] INTEGER)');
    TSqlValidation.Check(TSqlFireDAC.Metadata(Connection), [TypeInfo(TNamesView), TypeInfo(TReservedName)]);
  finally
    Connection.Free;
  end;
end;

procedure TSQLiteValidationTests.ReportsExactlyTheMissingColumn;
begin
  var Connection := OpenSQLite(':memory:');
  try
    Connection.ExecSQL('CREATE TABLE Orders (Id INTEGER PRIMARY KEY, CustomerId INTEGER, Total REAL)');
    var Problems := TSqlValidation.Problems(TSqlFireDAC.Metadata(Connection), [TypeInfo(TOrders)]);
    Assert.AreEqual('Record TOrders: column Orders.OrderDate does not exist.', string.Join('|', Problems));
  finally
    Connection.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TSQLiteValidationTests);

end.
