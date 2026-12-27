{*
 * Test.Ib.Validation
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TIbValidationTests — records declared for InterBase checked against the schema with TSqlValidation.
 *}

unit Test.Ib.Validation;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql, TypedSql.Expressions;

type
  [Table('Cities')]
  TIbCitiesView = record
    Table: TSqlTable;
    CustomerID, City: TSqlField;
  end;

  [Table('Order Details')]
  TIbMixedCase = record
    Table: TSqlTable;
    OrderID: TSqlField;
    [Column('Unit Price')]
    UnitPrice: TSqlField;
  end;

  [Table('NotThere')]
  TIbInvisible = record
    Table: TSqlTable;
    Id: TSqlField;
  end;

  [Table('Customers')]
  TIbMissingColumn = record
    Table: TSqlTable;
    CustomerID, Nonexistent: TSqlField;
  end;

  [Table('Customers')]
  TIbTypedCustomer = record
    Table: TSqlTable;
    CustomerID, Small: TSqlColumn<Integer>;
    CompanyName, City, Code, Notes, Nick: TSqlColumn<string>;
    Balance: TSqlColumn<TSqlDecimal>;
    Active: TSqlColumn<Boolean>;
    Born: TSqlColumn<TDate>;
    Alarm: TSqlColumn<TTime>;
    Stamp: TSqlColumn<TDateTime>;
    Big: TSqlColumn<Int64>;
    Weight: TSqlColumn<Double>;
    Doubled: TSqlColumn<Int64>;
  end;

  [Table('Customers')]
  TIbWrongCustomer = record
    Table: TSqlTable;
    Big: TSqlColumn<Integer>;
    CompanyName: TSqlColumn<Integer>;
    Active: TSqlColumn<string>;
  end;

  [Table('Customers')]
  TIbMoreWrong = record
    Table: TSqlTable;
    Alarm: TSqlColumn<TDate>;
    Born: TSqlColumn<TTime>;
    Balance: TSqlColumn<Integer>;
    Small: TSqlColumn<Int64>;
    Payload: TSqlColumn<string>;
  end;

  [TestFixture]
  TIbValidationTests = class
  private
    FConnection: TFDConnection;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure DeclaredRecordsMatchTheSchema;
    [Test] procedure ViewsAndMixedCaseNames;
    [Test] procedure MissingTablesAndColumnsAreReported;
    [Test] procedure DeclaredTypesAreChecked;
    [Test] procedure TheStatementTestRecordsMatchToo;
    [Test] procedure MoreTypeMismatches;
  end;

implementation

uses
  TypedSql.Metadata, TypedSql.FireDAC, Test.Ib.Support, Test.Ib.Statements;

procedure TIbValidationTests.Setup;
begin
  RecreateSchema;
  FConnection := OpenFireDAC;
end;

procedure TIbValidationTests.TearDown;
begin
  FConnection.Free;
end;

procedure TIbValidationTests.DeclaredRecordsMatchTheSchema;
begin
  TSqlValidation.Check(TSqlFireDAC.Metadata(FConnection), [TypeInfo(TIbTypedCustomer)]);
end;

procedure TIbValidationTests.ViewsAndMixedCaseNames;
begin
  var Found := TSqlValidation.Problems(TSqlFireDAC.Metadata(FConnection),
    [TypeInfo(TIbCitiesView), TypeInfo(TIbMixedCase)]);
  Assert.AreEqual('', string.Join('|', Found));
end;

procedure TIbValidationTests.MissingTablesAndColumnsAreReported;
begin
  var Found := string.Join('|', TSqlValidation.Problems(TSqlFireDAC.Metadata(FConnection),
    [TypeInfo(TIbInvisible), TypeInfo(TIbMissingColumn)]));
  Assert.IsTrue(Pos('Record TIbInvisible: table NotThere does not exist', Found) > 0, Found);
  Assert.IsTrue(Pos('Nonexistent', Found) > 0, Found);
end;

procedure TIbValidationTests.DeclaredTypesAreChecked;
begin
  var Found := string.Join('|', TSqlValidation.Problems(TSqlFireDAC.Metadata(FConnection),
    [TypeInfo(TIbWrongCustomer)]));
  Assert.IsTrue(Pos('Big is a 64-bit integer, not TSqlColumn<Integer>', Found) > 0, Found);
  Assert.IsTrue(Pos('CompanyName', Found) > 0, Found);
  Assert.IsTrue(Pos('Active', Found) > 0, Found);
end;

procedure TIbValidationTests.TheStatementTestRecordsMatchToo;
begin
  // the records the statement tests use are declared against this very schema
  TSqlValidation.Check(TSqlFireDAC.Metadata(FConnection), [TypeInfo(TIbCustomer), TypeInfo(TIbDetail)]);
end;

procedure TIbValidationTests.MoreTypeMismatches;
begin
  var Found := string.Join('|', TSqlValidation.Problems(TSqlFireDAC.Metadata(FConnection), [TypeInfo(TIbMoreWrong)]));
  Assert.IsTrue(Pos('Alarm is a time, not TSqlColumn<TDate>', Found) > 0, Found);
  Assert.IsTrue(Pos('Born is a date, not TSqlColumn<TTime>', Found) > 0, Found);
  Assert.IsTrue(Pos('Balance is decimal(18,4), not TSqlColumn<Integer>', Found) > 0, Found);
  Assert.IsTrue(Pos('Payload is of a type that has no typed column', Found) > 0, Found);
  // a wider integer holds every smallint
  Assert.IsFalse(Pos('Small', Found) > 0, Found);
end;

initialization
  TDUnitX.RegisterTestFixture(TIbValidationTests);

end.
