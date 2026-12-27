{*
 * Test.Pg.Validation
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TPgValidationTests — TSqlValidation against the PostgreSQL test database.
 *}

unit Test.Pg.Validation;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql, TypedSql.Expressions;

type
  [Table('Cities')]
  TPgCitiesView = record
    Table: TSqlTable;
    CustomerID, City: TSqlField;
  end;

  [Table('other.things')]
  TPgQualified = record
    Table: TSqlTable;
    ThingID, Name: TSqlField;
  end;

  [Table('Order Details')]
  TPgMixedCase = record
    Table: TSqlTable;
    OrderID: TSqlField;
    [Column('Unit Price')]
    UnitPrice: TSqlField;
  end;

  [Table('NotThere')]
  TPgInvisible = record
    Table: TSqlTable;
    Id: TSqlField;
  end;

  [Table('Customers')]
  TPgMissingColumn = record
    Table: TSqlTable;
    CustomerID, Nonexistent: TSqlField;
  end;

  [Table('Customers')]
  TPgTypedCustomer = record
    Table: TSqlTable;
    CustomerID, Small: TSqlColumn<Integer>;
    CompanyName, City, Code, Notes, Nick: TSqlColumn<string>;
    Balance: TSqlColumn<TSqlDecimal>;
    Active: TSqlColumn<Boolean>;
    Born: TSqlColumn<TDate>;
    Alarm: TSqlColumn<TTime>;
    Created, Stamp, Zone: TSqlColumn<TDateTime>;
    Uid: TSqlColumn<TGUID>;
    Big: TSqlColumn<Int64>;
    Weight: TSqlColumn<Double>;
    Doubled: TSqlColumn<Integer>;
  end;

  [Table('Customers')]
  TPgWrongCustomer = record
    Table: TSqlTable;
    Big: TSqlColumn<Integer>;
    CompanyName: TSqlColumn<Integer>;
    Active: TSqlColumn<string>;
  end;

  [Table('Customers')]
  TPgMoreWrong = record
    Table: TSqlTable;
    Uid: TSqlColumn<string>;
    Alarm: TSqlColumn<TDate>;
    Born: TSqlColumn<TTime>;
    Balance: TSqlColumn<Integer>;
    Small: TSqlColumn<Int64>;
    Zone: TSqlColumn<string>;
    Payload: TSqlColumn<string>;
  end;

  [TestFixture]
  TPgValidationTests = class
  private
    FConnection: TFDConnection;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure DeclaredRecordsMatchTheSchema;
    [Test] procedure ViewsSchemasAndMixedCaseNames;
    [Test] procedure MissingTablesAndColumnsAreReported;
    [Test] procedure DeclaredTypesAreChecked;
    [Test] procedure TheStatementTestRecordsMatchToo;
    [Test] procedure MoreTypeMismatches;
  end;

implementation

uses
  TypedSql.Metadata, TypedSql.FireDAC, Test.Pg.Support, Test.Pg.Statements;

procedure TPgValidationTests.Setup;
begin
  RecreateSchema;
  FConnection := OpenFireDAC;
end;

procedure TPgValidationTests.TearDown;
begin
  FConnection.Free;
end;

procedure TPgValidationTests.DeclaredRecordsMatchTheSchema;
begin
  TSqlValidation.Check(TSqlFireDAC.Metadata(FConnection), [TypeInfo(TPgTypedCustomer)]);
end;

procedure TPgValidationTests.ViewsSchemasAndMixedCaseNames;
begin
  var Found := TSqlValidation.Problems(TSqlFireDAC.Metadata(FConnection),
    [TypeInfo(TPgCitiesView), TypeInfo(TPgQualified), TypeInfo(TPgMixedCase)]);
  Assert.AreEqual('', string.Join('|', Found));
end;

procedure TPgValidationTests.MissingTablesAndColumnsAreReported;
begin
  var Found := string.Join('|', TSqlValidation.Problems(TSqlFireDAC.Metadata(FConnection),
    [TypeInfo(TPgInvisible), TypeInfo(TPgMissingColumn)]));
  Assert.IsTrue(Pos('Record TPgInvisible: table NotThere does not exist', Found) > 0, Found);
  Assert.IsTrue(Pos('Nonexistent', Found) > 0, Found);
end;

procedure TPgValidationTests.DeclaredTypesAreChecked;
begin
  var Found := string.Join('|', TSqlValidation.Problems(TSqlFireDAC.Metadata(FConnection),
    [TypeInfo(TPgWrongCustomer)]));
  Assert.IsTrue(Pos('Big is a 64-bit integer, not TSqlColumn<Integer>', Found) > 0, Found);
  Assert.IsTrue(Pos('CompanyName', Found) > 0, Found);
  Assert.IsTrue(Pos('Active', Found) > 0, Found);
end;

procedure TPgValidationTests.TheStatementTestRecordsMatchToo;
begin
  // the records the statement tests use are declared against this very schema
  TSqlValidation.Check(TSqlFireDAC.Metadata(FConnection), [TypeInfo(TPgCustomer), TypeInfo(TPgDetail)]);
end;

procedure TPgValidationTests.MoreTypeMismatches;
begin
  var Found := string.Join('|', TSqlValidation.Problems(TSqlFireDAC.Metadata(FConnection), [TypeInfo(TPgMoreWrong)]));
  Assert.IsTrue(Pos('Uid is a GUID, not TSqlColumn<string>: declare TSqlColumn<TGUID>', Found) > 0, Found);
  Assert.IsTrue(Pos('Alarm is a time, not TSqlColumn<TDate>', Found) > 0, Found);
  Assert.IsTrue(Pos('Born is a date, not TSqlColumn<TTime>', Found) > 0, Found);
  Assert.IsTrue(Pos('Balance is decimal(19,4), not TSqlColumn<Integer>', Found) > 0, Found);
  Assert.IsTrue(Pos('Zone is a date and time, not TSqlColumn<string>', Found) > 0, Found);
  Assert.IsTrue(Pos('Payload is of a type that has no typed column', Found) > 0, Found);
  // a wider integer holds every smallint
  Assert.IsFalse(Pos('Small', Found) > 0, Found);
end;

initialization
  TDUnitX.RegisterTestFixture(TPgValidationTests);

end.
