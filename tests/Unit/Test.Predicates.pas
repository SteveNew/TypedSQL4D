{*
 * Test.Predicates
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TPredicateTests, TColumnGuardTests — IS NULL, IN, BETWEEN, LIKE and columns passed as values.
 *}

unit Test.Predicates;

interface

uses
  System.SysUtils, DUnitX.TestFramework, TypedSql.Expressions;

type
  [TestFixture]
  TPredicateTests = class
  private
    C: TSqlTable;
    function F(const AName: string): TSqlField;
  public
    [Setup] procedure Setup;
    [Test] procedure NullTests;
    [Test] procedure ValueLists;
    [Test] procedure EmptyLists;
    [Test] procedure GuidLists;
    [Test] procedure Between;
    [Test] procedure LikePassesThePattern;
    [Test] procedure TextSearchTreatsValueLiterally;
    [Test] procedure NullsAreRejected;
  end;

implementation

uses
  System.Variants, TypedSql.Statement, TypedSql.Dialects, Test.Support;

const
  SampleGuid = '{11111111-2222-3333-4444-555555555555}';

procedure TPredicateTests.Setup;
begin
  C := TSqlTable.Create('Customer', 'c');
end;

function TPredicateTests.F(const AName: string): TSqlField;
begin
  Result := C.Column(AName);
end;

procedure TPredicateTests.NullTests;
begin
  CheckCondition(F('Name').IsNull, [C], 'c.Name IS NULL', '');
  CheckCondition(F('Name').IsNotNull, [C], 'c.Name IS NOT NULL', '');
end;

procedure TPredicateTests.ValueLists;
begin
  CheckCondition(F('Id').IsIn([1, 2]), [C], 'c.Id IN (:p1, :p2)', '1|2');
  CheckCondition(F('Id').NotIn([1, 2]), [C], 'c.Id NOT IN (:p1, :p2)', '1|2');
end;

procedure TPredicateTests.EmptyLists;
begin
  var None := F('Id').IsIn([]);
  var All := F('Id').NotIn([]);
  CheckCondition(None, [C], '1 = 0', '');
  CheckCondition(All, [C], '1 = 1', '');
  Assert.IsFalse(None.IsAlwaysTrue);
  Assert.IsTrue(All.IsAlwaysTrue);
  var Both := All and F('Id').NotInGuids([]);
  Assert.IsTrue(Both.IsAlwaysTrue);
  var Either := All or (F('Id') = 1);
  Assert.IsTrue(Either.IsAlwaysTrue);
  var Mixed := All and (F('Id') = 1);
  Assert.IsFalse(Mixed.IsAlwaysTrue);
  var Empty: TSqlCondition;
  Assert.IsFalse(Empty.IsAlwaysTrue);
end;

procedure TPredicateTests.GuidLists;
begin
  var G := TGUID.Create(SampleGuid);
  CheckCondition(F('Id').IsInGuids([G]), [C], 'c.Id IN (:p1)', QuotedStr(SampleGuid));
  CheckCondition(F('Id').NotInGuids([G]), [C], 'c.Id NOT IN (:p1)', QuotedStr(SampleGuid));
  var Statement := Render(F('Id').IsInGuids([G]), SqlServerDialect, nil, [C]);
  Assert.IsTrue(Pos('ftGuid', Statement.Params[0].Describe) > 0);
end;

procedure TPredicateTests.Between;
begin
  CheckCondition(F('Id').Between(1, 5), [C], 'c.Id BETWEEN :p1 AND :p2', '1|5');
end;

procedure TPredicateTests.LikePassesThePattern;
begin
  CheckCondition(F('Name').Like('a%'), [C], 'c.Name LIKE :p1', '''a%''');
end;

procedure TPredicateTests.TextSearchTreatsValueLiterally;
const
  Sql = 'c.Name LIKE :p1 ESCAPE ''!''';
begin
  CheckCondition(F('Name').StartsWith('5%'), [C], Sql, '''5!%%''');
  CheckCondition(F('Name').EndsWith('x'), [C], Sql, '''%x''');
  CheckCondition(F('Name').Contains('x'), [C], Sql, '''%x%''');
  Assert.AreEqual('''%![%''', Values(Render(F('Name').Contains('['), SqlServerDialect, nil, [C])));
  Assert.AreEqual('''%[%''', Values(Render(F('Name').Contains('['), SQLiteDialect, nil, [C])));
end;

procedure TPredicateTests.NullsAreRejected;
begin
  var Id := F('Id');
  CheckRaises(procedure begin Id.IsIn([1, Null]); end, 'Id');
  CheckRaises(procedure begin Id.NotIn([Null]); end, 'Id');
  CheckRaises(procedure begin Id.Between(Null, 5); end, 'Id');
  CheckRaises(procedure begin Id.Between(1, Null); end, 'Id');
end;

initialization
  TDUnitX.RegisterTestFixture(TPredicateTests);

end.
