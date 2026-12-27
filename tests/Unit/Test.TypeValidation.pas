{*
 * Test.TypeValidation
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TTypeValidationTests — declared column types against the types of the database columns.
 *}

unit Test.TypeValidation;

interface

uses
  System.SysUtils, Data.DB, Data.FmtBcd, DUnitX.TestFramework, TypedSql, TypedSql.Expressions,
  TypedSql.Metadata;

type
  [Table('Types')]
  TFittingTypes = record
    Table: TSqlTable;
    Tiny, Small, Normal, Key9: TSqlColumn<Integer>;
    Narrow, Large, Key18: TSqlColumn<Int64>;
    Text, Memo: TSqlColumn<string>;
    Flag: TSqlColumn<Boolean>;
    Ratio, Single_: TSqlColumn<Double>;
    Money, Decimal2, Decimal4: TSqlColumn<Currency>;
    Wide, Money_: TSqlColumn<TSqlDecimal>;
    Day: TSqlColumn<TDate>;
    Clock: TSqlColumn<TTime>;
    Stamp: TSqlColumn<TDateTime>;
    Uid: TSqlColumn<TGUID>;
    Unknown: TSqlColumn<string>;
    Blob: TSqlField;
  end;

  [Table('Types')]
  TWrongTypes = record
    Table: TSqlTable;
    Normal: TSqlColumn<string>;
    Large: TSqlColumn<Integer>;
    Text: TSqlColumn<Integer>;
    Decimal6: TSqlColumn<Currency>;
    Wide: TSqlColumn<Currency>;
    Ratio: TSqlColumn<Currency>;
    Day: TSqlColumn<TDateTime>;
    Stamp: TSqlColumn<TDate>;
    Flag: TSqlColumn<Integer>;
    Blob: TSqlColumn<string>;
  end;

  [Table('Dynamic')]
  TDynamicTypes = record
    Table: TSqlTable;
    Id: TSqlColumn<Integer>;
    Big: TSqlColumn<Int64>;
    Price: TSqlColumn<Currency>;
    Exact: TSqlColumn<TSqlDecimal>;
  end;

  [TestFixture]
  TTypeValidationTests = class
  private
    function Source: ISqlMetadataSource;
  public
    [Test] procedure FittingTypesHaveNoProblems;
    [Test] procedure EveryWrongTypeIsListedWithTheRightOne;
    [Test] procedure FlexibleStorageAcceptsWhatItCanHold;
    [Test] procedure RecordsAreFoundByUnitName;
    [Test] procedure RecordsAreFoundByFilter;
    [Test] procedure CheckAllChecksWhatItFinds;
    [Test] procedure FindingNothingIsAnError;
  end;

implementation

uses
  System.TypInfo, System.Rtti, Test.Support;

/// The names of the found records, without the T, separated by commas.
function Names(const AFound: TArray<PTypeInfo>): string;
begin
  var Parts: TArray<string> := nil;
  for var Info in AFound do
    Parts := Parts + [string(Info.Name)];
  Result := string.Join(',', Parts);
end;

function TTypeValidationTests.Source: ISqlMetadataSource;
begin
  var Info := Default(TSqlTableInfo);
  Info.Name := 'Types';
  Info.Columns := [Col('Tiny', ftByte), Col('Small', ftSmallint), Col('Normal', ftInteger),
    Col('Key9', ftFMTBcd, 0, 9, 0), Col('Narrow', ftInteger), Col('Large', ftLargeint),
    Col('Key18', ftFMTBcd, 0, 18, 0), Col('Text', ftString, 10), Col('Memo', ftWideMemo),
    Col('Flag', ftBoolean), Col('Ratio', ftFloat), Col('Single_', TFieldType.ftSingle),
    Col('Money', ftBCD, 0, 19, 4), Col('Decimal2', ftFMTBcd, 0, 18, 2), Col('Decimal4', ftFMTBcd, 0, 19, 4),
    Col('Decimal6', ftFMTBcd, 0, 18, 6), Col('Wide', ftFMTBcd, 0, 38, 2), Col('Money_', ftBCD, 0, 19, 4),
    Col('Day', ftDate), Col('Clock', ftTime), Col('Stamp', ftDateTime), Col('Uid', ftGuid),
    Col('Unknown', ftUnknown), Col('Blob', ftBlob)];
  var Memory := TSqlMemoryMetadata.Create;
  Memory.Add(Info);
  Info.Name := 'Dynamic';
  Info.Columns := [Col('Id', ftLargeint), Col('Big', ftLargeint), Col('Price', ftFloat), Col('Exact', ftFloat)];
  for var I := 0 to High(Info.Columns) do
    Info.Columns[I].FlexibleStorage := True;
  Memory.Add(Info);
  Result := Memory;
end;

procedure TTypeValidationTests.FittingTypesHaveNoProblems;
begin
  var Problems := TSqlValidation.Problems(Source, [TypeInfo(TFittingTypes)]);
  Assert.AreEqual('', string.Join('|', Problems));
end;

procedure TTypeValidationTests.EveryWrongTypeIsListedWithTheRightOne;
const
  Start = 'Record TWrongTypes: column Types.';
begin
  var Problems := TSqlValidation.Problems(Source, [TypeInfo(TWrongTypes)]);
  Assert.AreEqual(
    Start + 'Normal is a 32-bit integer, not TSqlColumn<string>: declare TSqlColumn<Integer>.|' +
    Start + 'Large is a 64-bit integer, not TSqlColumn<Integer>: declare TSqlColumn<Int64>.|' +
    Start + 'Text is text, not TSqlColumn<Integer>: declare TSqlColumn<string>.|' +
    Start + 'Decimal6 is decimal(18,6), not TSqlColumn<Currency>: declare TSqlColumn<TSqlDecimal>.|' +
    Start + 'Wide is decimal(38,2), not TSqlColumn<Currency>: declare TSqlColumn<TSqlDecimal>.|' +
    Start + 'Ratio is floating point, not TSqlColumn<Currency>: declare TSqlColumn<Double>.|' +
    Start + 'Day is a date, not TSqlColumn<TDateTime>: declare TSqlColumn<TDate>.|' +
    Start + 'Stamp is a date and time, not TSqlColumn<TDate>: declare TSqlColumn<TDateTime>.|' +
    Start + 'Flag is a Boolean, not TSqlColumn<Integer>: declare TSqlColumn<Boolean>.|' +
    Start + 'Blob is of a type that has no typed column, not TSqlColumn<string>: declare TSqlField.',
    string.Join('|', Problems), False);
end;

procedure TTypeValidationTests.FlexibleStorageAcceptsWhatItCanHold;
begin
  Assert.AreEqual('', string.Join('|', TSqlValidation.Problems(Source, [TypeInfo(TDynamicTypes)])));
end;

procedure TTypeValidationTests.RecordsAreFoundByUnitName;
begin
  Assert.AreEqual('TDynamicTypes,TFittingTypes,TWrongTypes', Names(TSqlValidation.FindTables(['test.typevalidation'])));
  // a prefix with .* covers every unit below it; other names do not match
  Assert.IsTrue(Names(TSqlValidation.FindTables(['Test.*'])).Contains('TFittingTypes'));
  Assert.AreEqual('', Names(TSqlValidation.FindTables(['Test.Type*'])));
  Assert.AreEqual('', Names(TSqlValidation.FindTables(['Other.*', 'Test'])));
  // with no filter, everything the program contains
  Assert.IsTrue(Names(TSqlValidation.FindTables).Contains('TWrongTypes'));
end;

procedure TTypeValidationTests.RecordsAreFoundByFilter;
begin
  Assert.AreEqual('TDynamicTypes', Names(TSqlValidation.FindTables(
    function(AType: TRttiType): Boolean
    begin
      Result := AType.Name = 'TDynamicTypes';
    end)));
end;

procedure TTypeValidationTests.CheckAllChecksWhatItFinds;
begin
  var Fitting: TFunc<TRttiType, Boolean> :=
    function(AType: TRttiType): Boolean
    begin
      Result := (AType.Name = 'TFittingTypes') or (AType.Name = 'TDynamicTypes');
    end;
  TSqlValidation.CheckAll(Source, Fitting);
  var Wrong: TFunc<TRttiType, Boolean> :=
    function(AType: TRttiType): Boolean
    begin
      Result := AType.Name = 'TWrongTypes';
    end;
  Assert.AreEqual(string.Join('|', TSqlValidation.Problems(Source, [TypeInfo(TWrongTypes)])),
    string.Join('|', TSqlValidation.ProblemsAll(Source, Wrong)));
  Assert.WillRaise(procedure begin TSqlValidation.CheckAll(Source, Wrong); end, ETypedSqlError);
end;

procedure TTypeValidationTests.FindingNothingIsAnError;
begin
  Assert.WillRaiseWithMessageRegex(procedure begin TSqlValidation.CheckAll(Source, ['No.Such.Unit']); end,
    ETypedSqlError, 'nothing was checked');
end;

initialization
  TDUnitX.RegisterTestFixture(TTypeValidationTests);

end.
