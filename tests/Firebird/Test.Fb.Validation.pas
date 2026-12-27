{*
 * Test.Fb.Validation
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TFbValidationTests — records declared for Firebird checked against the schema with TSqlValidation.
 *}

unit Test.Fb.Validation;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql, TypedSql.Expressions;

type
  [Table('Cities')]
  TFbCitiesView = record
    Table: TSqlTable;
    CustomerID, City: TSqlField;
  end;

  [Table('Order Details')]
  TFbMixedCase = record
    Table: TSqlTable;
    OrderID: TSqlField;
    [Column('Unit Price')]
    UnitPrice: TSqlField;
  end;

  [Table('NotThere')]
  TFbInvisible = record
    Table: TSqlTable;
    Id: TSqlField;
  end;

  [Table('Customers')]
  TFbMissingColumn = record
    Table: TSqlTable;
    CustomerID, Nonexistent: TSqlField;
  end;

  [Table('Customers')]
  TFbTypedCustomer = record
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
  TFbWrongCustomer = record
    Table: TSqlTable;
    Big: TSqlColumn<Integer>;
    CompanyName: TSqlColumn<Integer>;
    Active: TSqlColumn<string>;
  end;

  [Table('Customers')]
  TFbMoreWrong = record
    Table: TSqlTable;
    Alarm: TSqlColumn<TDate>;
    Born: TSqlColumn<TTime>;
    Balance: TSqlColumn<Integer>;
    Small: TSqlColumn<Int64>;
    Payload: TSqlColumn<string>;
  end;

  [TestFixture]
  TFbValidationTests = class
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
  TypedSql.Metadata, TypedSql.FireDAC, Test.Fb.Support, Test.Fb.Statements;

procedure TFbValidationTests.Setup;
begin
  RecreateSchema;
  FConnection := OpenFireDAC;
end;

procedure TFbValidationTests.TearDown;
begin
  FConnection.Free;
end;

procedure TFbValidationTests.DeclaredRecordsMatchTheSchema;
begin
  TSqlValidation.Check(TSqlFireDAC.Metadata(FConnection), [TypeInfo(TFbTypedCustomer)]);
end;

procedure TFbValidationTests.ViewsAndMixedCaseNames;
begin
  var Found := TSqlValidation.Problems(TSqlFireDAC.Metadata(FConnection),
    [TypeInfo(TFbCitiesView), TypeInfo(TFbMixedCase)]);
  Assert.AreEqual('', string.Join('|', Found));
end;

procedure TFbValidationTests.MissingTablesAndColumnsAreReported;
begin
  var Found := string.Join('|', TSqlValidation.Problems(TSqlFireDAC.Metadata(FConnection),
    [TypeInfo(TFbInvisible), TypeInfo(TFbMissingColumn)]));
  Assert.IsTrue(Pos('Record TFbInvisible: table NotThere does not exist', Found) > 0, Found);
  Assert.IsTrue(Pos('Nonexistent', Found) > 0, Found);
end;

procedure TFbValidationTests.DeclaredTypesAreChecked;
begin
  var Found := string.Join('|', TSqlValidation.Problems(TSqlFireDAC.Metadata(FConnection),
    [TypeInfo(TFbWrongCustomer)]));
  Assert.IsTrue(Pos('Big is a 64-bit integer, not TSqlColumn<Integer>', Found) > 0, Found);
  Assert.IsTrue(Pos('CompanyName', Found) > 0, Found);
  Assert.IsTrue(Pos('Active', Found) > 0, Found);
end;

procedure TFbValidationTests.TheStatementTestRecordsMatchToo;
begin
  // the records the statement tests use are declared against this very schema
  TSqlValidation.Check(TSqlFireDAC.Metadata(FConnection), [TypeInfo(TFbCustomer), TypeInfo(TFbDetail)]);
end;

procedure TFbValidationTests.MoreTypeMismatches;
begin
  var Found := string.Join('|', TSqlValidation.Problems(TSqlFireDAC.Metadata(FConnection), [TypeInfo(TFbMoreWrong)]));
  Assert.IsTrue(Pos('Alarm is a time, not TSqlColumn<TDate>', Found) > 0, Found);
  Assert.IsTrue(Pos('Born is a date, not TSqlColumn<TTime>', Found) > 0, Found);
  Assert.IsTrue(Pos('Balance is decimal(18,4), not TSqlColumn<Integer>', Found) > 0, Found);
  Assert.IsTrue(Pos('Payload is of a type that has no typed column', Found) > 0, Found);
  // a wider integer holds every smallint
  Assert.IsFalse(Pos('Small', Found) > 0, Found);
end;

initialization
  TDUnitX.RegisterTestFixture(TFbValidationTests);

end.
