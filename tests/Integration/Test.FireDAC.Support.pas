{*
 * Test.FireDAC.Support
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TCustomer, TOrders, MemoryDatabase — the SQLite schema the integration tests run against.
 *}

unit Test.FireDAC.Support;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, TypedSql, TypedSql.Expressions;

type
  [Table('Customer')]
  TCustomer = record
    Table: TSqlTable;
    Id: TSqlColumn<Integer>;
    Name, City, Code: TSqlColumn<string>;
    [Column('created_at')] Created: TSqlColumn<TDateTime>;
    Born: TSqlColumn<TDate>;
    Active: TSqlColumn<Boolean>;
    Uid: TSqlColumn<TGUID>;
    Total: TSqlColumn<Double>;
  end;

  [Table('Orders')]
  TOrders = record
    Table: TSqlTable;
    Id, CustomerId: TSqlColumn<Integer>;
    Total: TSqlColumn<Double>;
    OrderDate: TSqlColumn<TDate>;
  end;

const
  SchemaSql: array[0..1] of string = (
    'CREATE TABLE Customer (Id INTEGER PRIMARY KEY, Name NVARCHAR(50) NOT NULL, City VARCHAR(30), ' +
    'Code CHAR(10), created_at DATETIME, Born DATE, Active BOOLEAN, Uid GUID, Total DECIMAL(10,6))',
    'CREATE TABLE Orders (Id INTEGER PRIMARY KEY, CustomerId INTEGER, Total DECIMAL(10,2), OrderDate DATE)');

/// <summary>A connection to the given SQLite database; the caller frees it.</summary>
function OpenSQLite(const ADatabase: string; const AExtra: string = ''): TFDConnection;
/// <summary>A private in-memory database with the test schema; the caller frees it.</summary>
function MemoryDatabase: TFDConnection;

implementation

function OpenSQLite(const ADatabase, AExtra: string): TFDConnection;
begin
  Result := TFDConnection.Create(nil);
  try
    Result.Params.Add('DriverID=SQLite');
    Result.Params.Add('Database=' + ADatabase);
    if AExtra <> '' then
      Result.Params.Add(AExtra);
    Result.Connected := True;
  except
    Result.Free;
    raise;
  end;
end;

function MemoryDatabase: TFDConnection;
begin
  Result := OpenSQLite(':memory:');
  for var Sql in SchemaSql do
    Result.ExecSQL(Sql);
end;

end.
