{*
 * Shop.Schema
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TCustomer, TOrders — hand-written table records of the sample shop database, shared by the samples.
 *}

unit Shop.Schema;

interface

uses
  TypedSql, TypedSql.Expressions;

type
  [Table('Customer')]
  TCustomer = record
    Table: TSqlTable;
    Id: TSqlColumn<Integer>;
    Name, City, Country: TSqlColumn<string>;
    [Column('created_at')] Created: TSqlColumn<TDateTime>;   // only needed when the names differ
  end;

  [Table('Orders')]
  TOrders = record
    Table: TSqlTable;
    Id, CustomerId: TSqlColumn<Integer>;
    Total: TSqlColumn<Currency>;
    OrderDate: TSqlColumn<TDate>;
  end;

implementation

end.
