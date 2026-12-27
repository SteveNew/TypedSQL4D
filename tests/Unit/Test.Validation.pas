{*
 * Test.Validation
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TValidationTests — checking declared records against metadata.
 *}

unit Test.Validation;

interface

uses
  System.SysUtils, DUnitX.TestFramework, TypedSql, TypedSql.Expressions;

type
  [Table('Customer')]
  TValidCustomer = record
    Table: TSqlTable;
    Id: TSqlColumn<Integer>;
    Name: TSqlColumn<string>;
    [Column('created_at')] Created: TSqlColumn<TDateTime>;
  end;

  [Table('Customer')]
  TDriftedCustomer = record
    Table: TSqlTable;
    Id: TSqlColumn<Integer>;
    Fax, Pager: TSqlColumn<string>;
  end;

  [Table('Nowhere')]
  TMissingTable = record
    Table: TSqlTable;
    Id: TSqlColumn<Integer>;
  end;

  TUndeclared = record
    Table: TSqlTable;
  end;

  /// Raises for one table, as a server does for a database that does not exist.
  TFailingSource = class(TInterfacedObject, ISqlMetadataSource)
  public
    FInner: ISqlMetadataSource;
    function TryGetTable(const ATableName: string; out AInfo: TSqlTableInfo): Boolean;
  end;

  [TestFixture]
  TValidationTests = class
  private
    function Source: ISqlMetadataSource;
  public
    [Test] procedure MatchingRecordsHaveNoProblems;
    [Test] procedure MissingTable;
    [Test] procedure EveryMissingColumnIsListed;
    [Test] procedure InvalidRecordDoesNotStopTheOthers;
    [Test] procedure FailingLookupDoesNotStopTheOthers;
    [Test] procedure EmptyListRaises;
    [Test] procedure CheckRaisesWithEverything;
  end;

implementation

uses
  System.TypInfo, Data.DB, Test.Support;

function TFailingSource.TryGetTable(const ATableName: string; out AInfo: TSqlTableInfo): Boolean;
begin
  if SameText(ATableName, 'Nowhere') then
    raise Exception.Create('Invalid object name ''Other.sys.columns''.');
  Result := FInner.TryGetTable(ATableName, AInfo);
end;

procedure TValidationTests.FailingLookupDoesNotStopTheOthers;
begin
  var Failing := TFailingSource.Create;
  var Metadata: ISqlMetadataSource := Failing;
  Failing.FInner := Source;
  var Problems := TSqlValidation.Problems(Metadata, [TypeInfo(TMissingTable), TypeInfo(TDriftedCustomer)]);
  Assert.AreEqual(3, Integer(Length(Problems)), string.Join('|', Problems));
  Assert.AreEqual('Record TMissingTable: table Nowhere could not be read: Invalid object name ' +
    '''Other.sys.columns''.', Problems[0]);
  Assert.IsTrue(Pos('Customer.Fax', Problems[1]) > 0, Problems[1]);
end;

function TValidationTests.Source: ISqlMetadataSource;
begin
  var Info := Default(TSqlTableInfo);
  Info.Name := 'Customer';
  Info.Columns := [Col('ID', ftInteger), Col('name', ftWideString, 50), Col('CREATED_AT', ftDateTime)];
  var Memory := TSqlMemoryMetadata.Create;
  Memory.Add(Info);
  Result := Memory;
end;

procedure TValidationTests.MatchingRecordsHaveNoProblems;
begin
  Assert.AreEqual(0, Integer(Length(TSqlValidation.Problems(Source, [TypeInfo(TValidCustomer)]))));
  TSqlValidation.Check(Source, [TypeInfo(TValidCustomer)]);
end;

procedure TValidationTests.MissingTable;
begin
  var Problems := TSqlValidation.Problems(Source, [TypeInfo(TMissingTable)]);
  Assert.AreEqual(1, Integer(Length(Problems)));
  Assert.AreEqual('Record TMissingTable: table Nowhere does not exist (or is not visible to this user).', Problems[0]);
end;

procedure TValidationTests.EveryMissingColumnIsListed;
begin
  var Problems := TSqlValidation.Problems(Source, [TypeInfo(TDriftedCustomer)]);
  Assert.AreEqual('Record TDriftedCustomer: column Customer.Fax does not exist.' + '|' +
    'Record TDriftedCustomer: column Customer.Pager does not exist.', string.Join('|', Problems));
end;

procedure TValidationTests.InvalidRecordDoesNotStopTheOthers;
begin
  var Problems := TSqlValidation.Problems(Source, [TypeInfo(TUndeclared), TypeInfo(TMissingTable)]);
  Assert.AreEqual(2, Integer(Length(Problems)));
  Assert.IsTrue(Pos('TUndeclared', Problems[0]) > 0, Problems[0]);
  Assert.IsTrue(Pos('Nowhere', Problems[1]) > 0, Problems[1]);
end;

procedure TValidationTests.EmptyListRaises;
begin
  var Metadata := Source;
  CheckRaises(procedure begin TSqlValidation.Problems(Metadata, []); end, 'nothing was checked');
  CheckRaises(procedure begin TSqlValidation.Check(nil, [TypeInfo(TValidCustomer)]); end);
end;

procedure TValidationTests.CheckRaisesWithEverything;
begin
  var Metadata := Source;
  try
    TSqlValidation.Check(Metadata, [TypeInfo(TValidCustomer), TypeInfo(TDriftedCustomer), TypeInfo(TMissingTable)]);
    Assert.Fail('Expected an error');
  except
    on E: ETypedSqlError do
    begin
      Assert.IsTrue(Pos('Customer.Fax', E.Message) > 0, E.Message);
      Assert.IsTrue(Pos('Customer.Pager', E.Message) > 0, E.Message);
      Assert.IsTrue(Pos('Nowhere', E.Message) > 0, E.Message);
    end;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TValidationTests);

end.
