{*
 * Test.Expressions
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TComparisonTests, TInferenceTests — comparisons, NULL, and/or/not and parameter inference.
 *}

unit Test.Expressions;

interface

uses
  DUnitX.TestFramework, TypedSql.Expressions;

type
  [TestFixture]
  TComparisonTests = class
  private
    C: TSqlTable;
    function F(const AName: string): TSqlField;
  public
    [Setup] procedure Setup;
    [Test] procedure FieldAgainstValue;
    [Test] procedure FieldAgainstField;
    [Test] procedure NullBecomesIsNull;
    [Test] procedure UnassignedIsNotNull;
    [Test] procedure OrderedComparisonWithNullRaises;
    [Test] procedure AndOrNotKeepPascalGrouping;
    [Test] procedure EmptyConditions;
    [Test] procedure ReservedNamesAreQuoted;
    [Test] procedure UnknownTableRaises;
    [Test] procedure ResultNameFollowsTheAlias;
  end;

  [TestFixture]
  TInferenceTests = class
  private
    procedure Check(const ACondition: TSqlCondition; const AExpected: string);
  public
    [Test] procedure Integers;
    [Test] procedure LargeIntegers;
    [Test] procedure Floats;
    [Test] procedure CurrencyHasFixedPrecision;
    [Test] procedure BooleanAndDate;
    [Test] procedure Strings;
    [Test] procedure Guid;
    [Test] procedure UnsupportedTypeRaises;
  end;

implementation

uses
  System.SysUtils, System.Variants, TypedSql.Statement, TypedSql.Dialects, Test.Support;

procedure TComparisonTests.Setup;
begin
  C := TSqlTable.Create('Customer', 'c');
end;

function TComparisonTests.F(const AName: string): TSqlField;
begin
  Result := C.Column(AName);
end;

procedure TComparisonTests.FieldAgainstValue;
begin
  CheckCondition(F('Id') = 42, [C], 'c.Id = :p1', '42');
  CheckCondition(F('Id') <> 42, [C], 'c.Id <> :p1', '42');
  CheckCondition(F('Id') < 42, [C], 'c.Id < :p1', '42');
  CheckCondition(F('Id') <= 42, [C], 'c.Id <= :p1', '42');
  CheckCondition(F('Id') > 42, [C], 'c.Id > :p1', '42');
  CheckCondition(F('Id') >= 42, [C], 'c.Id >= :p1', '42');
end;

procedure TComparisonTests.FieldAgainstField;
begin
  CheckCondition(F('Id') = F('ParentId'), [C], 'c.Id = c.ParentId', '');
  CheckCondition(F('Id') <> F('ParentId'), [C], 'c.Id <> c.ParentId', '');
  CheckCondition(F('Id') < F('ParentId'), [C], 'c.Id < c.ParentId', '');
  CheckCondition(F('Id') <= F('ParentId'), [C], 'c.Id <= c.ParentId', '');
  CheckCondition(F('Id') > F('ParentId'), [C], 'c.Id > c.ParentId', '');
  CheckCondition(F('Id') >= F('ParentId'), [C], 'c.Id >= c.ParentId', '');
end;

procedure TComparisonTests.NullBecomesIsNull;
begin
  CheckCondition(F('City') = Null, [C], 'c.City IS NULL', '');
  CheckCondition(F('City') <> Null, [C], 'c.City IS NOT NULL', '');
end;

procedure TComparisonTests.UnassignedIsNotNull;
begin
  var City := F('City');
  var Never: Variant;
  // <> Unassigned would otherwise mean IS NOT NULL: every row of a mandatory column
  CheckRaises(procedure begin var X := City <> Never; end, 'Unassigned');
  CheckRaises(procedure begin var X := City = Never; end, 'Unassigned');
  CheckRaises(procedure begin City.IsIn([Unassigned]); end, 'Unassigned');
end;

procedure TComparisonTests.OrderedComparisonWithNullRaises;
begin
  var City := F('City');
  CheckRaises(
    procedure
    begin
      var X := City > Null;
    end, 'IsNull');
end;

procedure TComparisonTests.AndOrNotKeepPascalGrouping;
begin
  CheckCondition((F('A') = 1) and (F('B') = 2) and (F('D') = 3), [C],
    'c.A = :p1 AND c.B = :p2 AND c.D = :p3', '1|2|3');
  CheckCondition(((F('A') = 1) or (F('B') = 2)) and (F('D') = 3), [C],
    '(c.A = :p1 OR c.B = :p2) AND c.D = :p3', '1|2|3');
  CheckCondition(not (F('A') = 1), [C], 'NOT (c.A = :p1)', '1');
end;

procedure TComparisonTests.EmptyConditions;
begin
  var Empty: TSqlCondition;
  Assert.IsTrue(Empty.IsEmpty);
  var Negated := not Empty;
  Assert.IsTrue(Negated.IsEmpty);
  CheckCondition(Empty and (F('A') = 1), [C], 'c.A = :p1', '1');
  CheckCondition((F('A') = 1) and Empty, [C], 'c.A = :p1', '1');
  CheckCondition(Empty or (F('A') = 1), [C], 'c.A = :p1', '1');
  CheckCondition((F('A') = 1) or Empty, [C], 'c.A = :p1', '1');
end;

procedure TComparisonTests.ReservedNamesAreQuoted;
begin
  var T := TSqlTable.Create('Order');
  CheckCondition(T.Column('Key') = 1, [T], '[Order].[Key] = :p1', '1');
end;

procedure TComparisonTests.UnknownTableRaises;
begin
  var Other := TSqlTable.Create('Orders', 'o');
  var Table := C;
  // the condition is made inside: Delphi 11's compiler fails on a managed record captured by a closure
  CheckRaises(
    procedure
    begin
      Render(Other.Column('Id') = 1, SqlServerDialect, nil, [Table]);
    end, 'Orders');
end;

procedure TComparisonTests.ResultNameFollowsTheAlias;
begin
  Assert.AreEqual('City', F('City').AsName);
  Assert.AreEqual('Town', F('City').Named('Town').AsName);
end;

procedure TInferenceTests.Check(const ACondition: TSqlCondition; const AExpected: string);
begin
  var Table := TSqlTable.Create('T', 't');
  Assert.AreEqual(':p1 ' + AExpected, Params(Render(ACondition, SqlServerDialect, nil, [Table])), False);
end;

function V: TSqlField;
begin
  Result := TSqlTable.Create('T', 't').Column('V');
end;

procedure TInferenceTests.Integers;
begin
  var Small: Byte := 7;
  var Normal: Integer := -7;
  var Word16: Word := 7;
  Check(V = Small, 'ftInteger value=7');
  Check(V = Normal, 'ftInteger value=-7');
  Check(V = Word16, 'ftInteger value=7');
  Check(V = 42, 'ftInteger value=42');
end;

procedure TInferenceTests.LargeIntegers;
begin
  var Large: Int64 := 9000000000;
  var Cardinal32: Cardinal := 7;
  Check(V = Large, 'ftLargeint value=9000000000');
  Check(V = Cardinal32, 'ftLargeint value=7');
end;

procedure TInferenceTests.Floats;
begin
  var Wide: Double := 1.25;
  var Narrow: Single := 1.5;
  Check(V = Wide, 'ftFloat value=1.25');
  Check(V = Narrow, 'ftFloat value=1.5');
end;

procedure TInferenceTests.CurrencyHasFixedPrecision;
begin
  var Money: Currency := 12.34;
  Check(V = Money, 'ftBCD precision=19 scale=4 value=12.34');
  Check(V = 1.5, 'ftBCD precision=19 scale=4 value=1.5');
  // SQLite stores decimals as floating point and does not compare a BCD parameter as a number
  var Table := TSqlTable.Create('T', 't');
  Assert.AreEqual(':p1 ftFloat value=12.34', Params(Render(V = Money, SQLiteDialect, nil, [Table])), False);
end;

procedure TInferenceTests.BooleanAndDate;
begin
  var Stamp: TDateTime := EncodeDate(2026, 12, 3);
  Check(V = True, 'ftBoolean value=True');
  Check(V = Stamp, 'ftDateTime value=2026-12-03 00:00:00.000');
end;

procedure TInferenceTests.Strings;
begin
  var Ansi: AnsiString := 'a';
  Check(V = 'abc', 'ftWideString size=4000 value=''abc''');
  Check(V = Ansi, 'ftString size=4000 value=''a''');
  var Long := StringOfChar('x', 4001);
  Check(V = Long, 'ftWideString value=''' + Long + '''');
end;

procedure TInferenceTests.Guid;
begin
  var G := TGUID.Create('{11111111-2222-3333-4444-555555555555}');
  Check(V = G, 'ftGuid value=''{11111111-2222-3333-4444-555555555555}''');
  Check(V <> G, 'ftGuid value=''{11111111-2222-3333-4444-555555555555}''');
end;

procedure TInferenceTests.UnsupportedTypeRaises;
begin
  CheckRaises(
    procedure
    begin
      var Table := TSqlTable.Create('T', 't');
      Render(V = VarArrayOf([1, 2]), SqlServerDialect, nil, [Table]);
    end);
end;

initialization
  TDUnitX.RegisterTestFixture(TComparisonTests);
  TDUnitX.RegisterTestFixture(TInferenceTests);

end.
