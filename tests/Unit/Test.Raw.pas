{*
 * Test.Raw
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TRawTests — the explicit escape hatch for SQL the builder cannot express.
 *}

unit Test.Raw;

interface

uses
  System.SysUtils, DUnitX.TestFramework, TypedSql, TypedSql.Expressions;

type
  [Table('Customer')]
  TRawCustomer = record
    Table: TSqlTable;
    Id: TSqlColumn<Integer>;
    Name: TSqlColumn<string>;
  end;

  [TestFixture]
  TRawTests = class
  public
    [Test] procedure AsCondition;
    [Test] procedure CombinedWithOtherConditions;
    [Test] procedure AsSelectedExpression;
    [Test] procedure QuotedQuestionMarksAreKept;
    [Test] procedure MistakesRaise;
  end;

implementation

uses
  System.Variants, TypedSql.Dialects, Test.Support;

procedure TRawTests.AsCondition;
begin
  var C := TSqlTables.Get<TRawCustomer>('c');
  var Statement := TSql.SelectFrom(C.Table).Where(TSql.Raw('LEN(c.Name) > ?', [3])).Build(SqlServerDialect);
  Assert.AreEqual('SELECT c.* FROM Customer c WHERE (LEN(c.Name) > :p1)', Statement.Text, False);
  Assert.AreEqual('3', Values(Statement));
end;

procedure TRawTests.CombinedWithOtherConditions;
begin
  var C := TSqlTables.Get<TRawCustomer>('c');
  Assert.AreEqual('SELECT c.* FROM Customer c WHERE c.Id = :p1 AND (1 = 1)',
    TSql.SelectFrom(C.Table).Where((C.Id = 1) and TSql.Raw('1 = 1', [])).Build(SqlServerDialect).Text, False);
  Assert.AreEqual('SELECT c.* FROM Customer c WHERE ((1 = 0) OR c.Id = :p1)',
    TSql.SelectFrom(C.Table).Where(TSql.Raw('1 = 0', []) or (C.Id = 1)).Build(SqlServerDialect).Text, False);
  Assert.AreEqual('SELECT c.* FROM Customer c WHERE NOT ((1 = 0))',
    TSql.SelectFrom(C.Table).Where(not TSqlCondition(TSql.Raw('1 = 0', []))).Build(SqlServerDialect).Text, False);
end;

procedure TRawTests.AsSelectedExpression;
begin
  var C := TSqlTables.Get<TRawCustomer>('c');
  var Statement := TSql.Select([C.Name, TSql.Raw('LEN(c.Name) + ?', [1]).Named('Len')]).From(C.Table).Where(C.Id = 2)
    .Build(SQLiteDialect);
  Assert.AreEqual('SELECT c.Name, LEN(c.Name) + :p1 AS Len FROM Customer c WHERE c.Id = :p2',
    Statement.Text, False);
  Assert.AreEqual('1|2', Values(Statement));
end;

procedure TRawTests.QuotedQuestionMarksAreKept;
begin
  var C := TSqlTables.Get<TRawCustomer>('c');
  Assert.AreEqual('SELECT c.* FROM Customer c WHERE (x = ''it''''s ?'' AND [a?] = "b?" AND y = :p1)',
    TSql.SelectFrom(C.Table).Where(TSql.Raw('x = ''it''''s ?'' AND [a?] = "b?" AND y = ?', [1]))
      .Build(SqlServerDialect).Text, False);
end;

procedure TRawTests.MistakesRaise;
begin
  var C := TSqlTables.Get<TRawCustomer>('c');
  CheckRaises(procedure begin TSql.Raw('a = ?', []); end, 'placeholder');
  CheckRaises(procedure begin TSql.Raw('a = 1', [1]); end, 'placeholder');
  var Unnamed := TSql.Select([TSql.Raw('1', [])]).From(C.Table);
  CheckRaises(procedure begin Unnamed.Build(SqlServerDialect); end, 'Named');
end;

initialization
  TDUnitX.RegisterTestFixture(TRawTests);

end.
