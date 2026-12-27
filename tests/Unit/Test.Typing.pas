{*
 * Test.Typing
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TTypingTests — parameter types and conversions taken from column metadata.
 *}

unit Test.Typing;

interface

uses
  System.SysUtils, DUnitX.TestFramework, TypedSql.Expressions;

type
  [TestFixture]
  TTypingTests = class
  private
    C, O: TSqlTable;
    procedure Check(const ACondition: TSqlCondition; const AExpected: string);
    procedure Rejects(const ACondition: TSqlCondition; const AColumn: string);
  public
    [Setup] procedure Setup;
    [Test] procedure StringColumns;
    [Test] procedure DecimalColumns;
    [Test] procedure DateColumnsAcceptTDate;
    [Test] procedure LongValuesAreNeverTruncated;
    [Test] procedure PatternsAreAlwaysText;
    [Test] procedure PatternsOnFixedColumnsAreNotPadded;
    [Test] procedure OtherAcceptedConversions;
    [Test] procedure MismatchesRaise;
    [Test] procedure ColumnCasingComesFromMetadata;
  end;

implementation

uses
  System.Variants, Data.DB, TypedSql.Statement, TypedSql.Metadata, TypedSql.Dialects, Test.Support;

procedure TTypingTests.Setup;
begin
  C := TSqlTable.Create('Customer', 'c');
  O := TSqlTable.Create('Orders', 'o');
end;

procedure TTypingTests.Check(const ACondition: TSqlCondition; const AExpected: string);
begin
  Assert.AreEqual(':p1 ' + AExpected,
    Params(Render(ACondition, SqlServerDialect, SampleMetadata, [C, O])), False);
end;

procedure TTypingTests.Rejects(const ACondition: TSqlCondition; const AColumn: string);
begin
  var Condition := ACondition;
  var Customers := C;
  var Orders := O;
  CheckRaises(
    procedure
    begin
      Render(Condition, SqlServerDialect, SampleMetadata, [Customers, Orders]);
    end, AColumn);
end;

procedure TTypingTests.StringColumns;
begin
  Check(C.Column('City') = 'x', 'ftString size=30 value=''x''');
  Check(C.Column('Name') = 'x', 'ftWideString size=50 value=''x''');
  Check(C.Column('Notes') = 'x', 'ftWideMemo value=''x''');
end;

procedure TTypingTests.DecimalColumns;
begin
  var Wide: Double := 1.5;
  Check(O.Column('Total') > 5, 'ftBCD precision=10 scale=2 value=5');
  Check(O.Column('Total') > Wide, 'ftBCD precision=10 scale=2 value=1.5');
  Check(O.Column('Total') > 1.5, 'ftBCD precision=10 scale=2 value=1.5');
end;

procedure TTypingTests.DateColumnsAcceptTDate;
begin
  var Day: TDate := EncodeDate(2026, 12, 3);
  Check(O.Column('OrderDate') = Day, 'ftDate value=2026-12-03 00:00:00.000');
end;

procedure TTypingTests.LongValuesAreNeverTruncated;
begin
  var Fifty := StringOfChar('a', 50);
  var Sixty := StringOfChar('a', 60);
  Check(C.Column('Name').StartsWith(Fifty),
    'ftWideString size=51 value=''' + Fifty + '%''');
  Check(C.Column('Name') = Sixty, 'ftWideString size=60 value=''' + Sixty + '''');
  Check(C.Column('Name').Like('a'), 'ftWideString size=50 value=''a''');
end;

procedure TTypingTests.PatternsAreAlwaysText;
begin
  Check(O.Column('Id').Like('1%'), 'ftWideString size=4000 value=''1%''');
end;

procedure TTypingTests.PatternsOnFixedColumnsAreNotPadded;
begin
  var Info := Default(TSqlTableInfo);
  Info.Name := 'Customer';
  Info.Columns := [Col('Code', ftFixedChar, 10), Col('Wide', ftFixedWideChar, 10)];
  var Source := TSqlMemoryMetadata.Create;
  Source.Add(Info);
  var Held: ISqlMetadataSource := Source;
  // a fixed-length parameter would be padded with blanks and match nothing
  Assert.AreEqual(':p1 ftString size=10 value=''AB%''',
    Params(Render(C.Column('Code').StartsWith('AB'), SqlServerDialect, Held, [C])), False);
  Assert.AreEqual(':p1 ftWideString size=10 value=''AB%''',
    Params(Render(C.Column('Wide').Like('AB%'), SqlServerDialect, Held, [C])), False);
  Assert.AreEqual(':p1 ftFixedChar size=10 value=''AB''',
    Params(Render(C.Column('Code') = 'AB', SqlServerDialect, Held, [C])), False);
end;

procedure TTypingTests.OtherAcceptedConversions;
begin
  var Whole: Double := 3;
  var G := TGUID.Create('{11111111-2222-3333-4444-555555555555}');
  Check(C.Column('City') = 8000, 'ftString size=30 value=''8000''');
  Check(O.Column('Stock') = Whole, 'ftInteger value=3');
  Check(O.Column('Stock') = True, 'ftInteger value=1');
  Check(C.Column('Active') = 1, 'ftBoolean value=True');
  Check(C.Column('Uid') = G, 'ftGuid value=''{11111111-2222-3333-4444-555555555555}''');
  Check(C.Column('Uid') = '{11111111-2222-3333-4444-555555555555}',
    'ftGuid value=''{11111111-2222-3333-4444-555555555555}''');
  // two columns need no parameter
  Assert.AreEqual('', Params(Render(O.Column('CustomerId') = C.Column('Id'), SqlServerDialect,
    SampleMetadata, [C, O])));
end;

procedure TTypingTests.MismatchesRaise;
begin
  var Fraction: Double := 1.5;
  var TooBig: Int64 := 3000000000;
  Rejects(O.Column('Total') > 'abc', 'Orders.Total');
  Rejects(O.Column('Total') > True, 'Orders.Total');
  Rejects(O.Column('Stock') = Fraction, 'Orders.Stock');
  Rejects(O.Column('Stock') = TooBig, 'Orders.Stock');
  Rejects(O.Column('OrderDate') = 'today', 'Orders.OrderDate');
  Rejects(O.Column('OrderDate') = 5, 'Orders.OrderDate');
  Rejects(C.Column('Active') = 2, 'Customer.Active');
  Rejects(C.Column('Uid') = 'nonsense', 'Customer.Uid');
  Rejects(C.Column('City') = Fraction, 'Customer.City');
end;

procedure TTypingTests.ColumnCasingComesFromMetadata;
begin
  Assert.AreEqual('c.Name IS NULL',
    Render(C.Column('NAME').IsNull, SqlServerDialect, SampleMetadata, [C]).Text, False);
end;

initialization
  TDUnitX.RegisterTestFixture(TTypingTests);

end.
