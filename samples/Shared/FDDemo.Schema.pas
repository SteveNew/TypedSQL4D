{*
 * FDDemo.Schema
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TCustomers, TOrders, TOrderDetails, TProducts, TCategories, TEmployees, TShippers, TSuppliers — hand-written
 * table records of the FireDAC demo database fddemo.sdb that ships with Delphi (its Northwind-style tables).
 *}

unit FDDemo.Schema;

interface

uses
  TypedSql, TypedSql.Expressions;

type
  /// <summary>Table Customers. The key is a five-letter code such as ALFKI.</summary>
  [Table('Customers')]
  TCustomers = record
    Table: TSqlTable;
    CustomerID, CompanyName, ContactName, ContactTitle, Address, City, Region, PostalCode, Country, Phone,
      Fax: TSqlColumn<string>;
  end;

  /// <summary>Table Orders. The date columns hold dates, stored as text on SQLite.</summary>
  [Table('Orders')]
  TOrders = record
    Table: TSqlTable;
    OrderID, EmployeeID, ShipVia: TSqlColumn<Integer>;
    CustomerID, ShipName, ShipAddress, ShipCity, ShipRegion, ShipPostalCode, ShipCountry: TSqlColumn<string>;
    OrderDate, RequiredDate, ShippedDate: TSqlColumn<TDateTime>;
    Freight: TSqlColumn<Currency>;
  end;

  /// <summary>Table "Order Details", the lines of an order. The key is OrderID and ProductID together.</summary>
  [Table('Order Details')]
  TOrderDetails = record
    Table: TSqlTable;
    OrderID, ProductID, Quantity: TSqlColumn<Integer>;
    UnitPrice: TSqlColumn<Currency>;
    Discount: TSqlColumn<Double>;
  end;

  /// <summary>Table Products.</summary>
  [Table('Products')]
  TProducts = record
    Table: TSqlTable;
    ProductID, SupplierID, CategoryID, UnitsInStock, UnitsOnOrder, ReorderLevel: TSqlColumn<Integer>;
    ProductName, QuantityPerUnit: TSqlColumn<string>;
    UnitPrice: TSqlColumn<Currency>;
    Discontinued: TSqlColumn<Boolean>;
  end;

  /// <summary>Table Categories. The Picture column holds an image and is left out.</summary>
  [Table('Categories')]
  TCategories = record
    Table: TSqlTable;
    CategoryID: TSqlColumn<Integer>;
    CategoryName, Description: TSqlColumn<string>;
  end;

  /// <summary>Table Employees. The Photo column holds an image and is left out.</summary>
  [Table('Employees')]
  TEmployees = record
    Table: TSqlTable;
    EmployeeID, ReportsTo: TSqlColumn<Integer>;
    LastName, FirstName, Title, TitleOfCourtesy, Address, City, Region, PostalCode, Country, HomePhone,
      Extension, Notes, PhotoPath: TSqlColumn<string>;
    BirthDate, HireDate: TSqlColumn<TDateTime>;
  end;

  /// <summary>Table Shippers.</summary>
  [Table('Shippers')]
  TShippers = record
    Table: TSqlTable;
    ShipperID: TSqlColumn<Integer>;
    CompanyName, Phone: TSqlColumn<string>;
  end;

  /// <summary>Table Suppliers.</summary>
  [Table('Suppliers')]
  TSuppliers = record
    Table: TSqlTable;
    SupplierID: TSqlColumn<Integer>;
    CompanyName, ContactName, ContactTitle, Address, City, Region, PostalCode, Country, Phone, Fax,
      HomePage: TSqlColumn<string>;
  end;

implementation

end.
