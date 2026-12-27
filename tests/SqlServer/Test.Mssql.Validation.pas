{*
 * Test.Mssql.Validation
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TMssqlValidationTests — the declared records against SQL Server, through both drivers.
 *}

unit Test.Mssql.Validation;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, Data.Win.ADODB, DUnitX.TestFramework, TypedSql,
  Test.Mssql.Support, TypedSql.Expressions, Data.FmtBcd;

type
  [Table('Names')]
  TNamesView = record
    Table: TSqlTable;
    Id, Name: TSqlField;
  end;

  [Table('Clients')]
  TSynonym = record
    Table: TSqlTable;
    Id, Name, City: TSqlField;
  end;

  [Table('dbo.Customer')]
  TQualified = record
    Table: TSqlTable;
    Id: TSqlField;
  end;

  [Table('Order')]
  TReservedName = record
    Table: TSqlTable;
    &Key: TSqlField;
  end;

  [Table('NotThere')]
  TInvisible = record
    Table: TSqlTable;
    Id: TSqlField;
  end;

  [Table('Customer')]
  TTypedCustomer = record
    Table: TSqlTable;
    Id: TSqlColumn<Integer>;
    Name, City, Code, Notes, Plain: TSqlColumn<string>;
    Created: TSqlColumn<TDateTime>;
    Stamp3, Stamp7, Minute: TSqlColumn<TDateTime>;
    Born: TSqlColumn<TDate>;
    Alarm: TSqlColumn<TTime>;
    Active: TSqlColumn<Boolean>;
    Uid: TSqlColumn<TGUID>;
    Total: TSqlColumn<TSqlDecimal>;
    Wide: TSqlColumn<TSqlDecimal>;
    Price: TSqlColumn<Currency>;
    Big: TSqlColumn<Int64>;
    Twice: TSqlColumn<Integer>;
  end;

  [Table('Customer')]
  TWrongCustomer = record
    Table: TSqlTable;
    Big: TSqlColumn<Integer>;
    Total: TSqlColumn<Currency>;
  end;

  [TestFixture]
  TMssqlValidationTests = class
  private
    FFireDAC: TFDConnection;
    FAdo: TADOConnection;
    function Problems(AUseAdo: Boolean): string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] [TestCase('ADO', 'True')] [TestCase('FireDAC', 'False')]
    procedure DeclaredRecordsMatchTheSchema(AUseAdo: Boolean);
    [Test] [TestCase('ADO', 'True')] [TestCase('FireDAC', 'False')]
    procedure ViewsSynonymsAndNames(AUseAdo: Boolean);
    [Test] [TestCase('ADO', 'True')] [TestCase('FireDAC', 'False')]
    procedure DeclaredTypesAreChecked(AUseAdo: Boolean);
  end;

implementation

uses
  System.TypInfo, TypedSql.FireDAC, TypedSql.ADO;

procedure TMssqlValidationTests.Setup;
begin
  RecreateSchema;
  FFireDAC := OpenFireDAC;
  FAdo := OpenADO;
  FFireDAC.ExecSQL('CREATE VIEW Names AS SELECT Id, Name FROM Customer');
  FFireDAC.ExecSQL('CREATE SYNONYM Clients FOR dbo.Customer');
  FFireDAC.ExecSQL('CREATE TABLE [Order] ([Key] int)');
end;

procedure TMssqlValidationTests.TearDown;
begin
  FAdo.Free;
  FFireDAC.Free;
end;

function TMssqlValidationTests.Problems(AUseAdo: Boolean): string;
begin
  var Source: ISqlMetadataSource;
  if AUseAdo then
    Source := TSqlADO.Metadata(FAdo)
  else
    Source := TSqlFireDAC.Metadata(FFireDAC);
  Result := string.Join('|', TSqlValidation.Problems(Source, [TypeInfo(TNamesView), TypeInfo(TSynonym),
    TypeInfo(TQualified), TypeInfo(TReservedName), TypeInfo(TInvisible)]));
end;

procedure TMssqlValidationTests.DeclaredRecordsMatchTheSchema(AUseAdo: Boolean);
begin
  var Source: ISqlMetadataSource;
  if AUseAdo then
    Source := TSqlADO.Metadata(FAdo)
  else
    Source := TSqlFireDAC.Metadata(FFireDAC);
  TSqlValidation.Check(Source, [TypeInfo(TCustomer), TypeInfo(TOrders)]);
end;

procedure TMssqlValidationTests.ViewsSynonymsAndNames(AUseAdo: Boolean);
begin
  Assert.AreEqual('Record TInvisible: table NotThere does not exist (or is not visible to this user).',
    Problems(AUseAdo));
end;

procedure TMssqlValidationTests.DeclaredTypesAreChecked(AUseAdo: Boolean);
begin
  var Metadata: ISqlMetadataSource;
  if AUseAdo then
    Metadata := TSqlADO.Metadata(FAdo)
  else
    Metadata := TSqlFireDAC.Metadata(FFireDAC);
  TSqlValidation.Check(Metadata, [TypeInfo(TTypedCustomer)]);
  var Found := string.Join('|', TSqlValidation.Problems(Metadata, [TypeInfo(TWrongCustomer)]));
  Assert.IsTrue(Pos('Big is a 64-bit integer, not TSqlColumn<Integer>', Found) > 0, Found);
  Assert.IsTrue(Pos('Total is decimal(18,6), not TSqlColumn<Currency>', Found) > 0, Found);
end;

initialization
  TDUnitX.RegisterTestFixture(TMssqlValidationTests);

end.
