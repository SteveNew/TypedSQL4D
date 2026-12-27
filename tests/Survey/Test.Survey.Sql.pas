{*
 * Test.Survey.Sql
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TJudgeTests — judging SQL against what TypedSQL4D can express and what ties it to SQL Server.
 *}

unit Test.Survey.Sql;

interface

uses
  System.SysUtils, DUnitX.TestFramework, Survey.Sql;

type
  [TestFixture]
  TJudgeTests = class
  private
    /// verdict: missing; ^ in AText stands for a part that is not literal
    function Judged(const AText: string; AConditional: Boolean = False): string;
    function Server(const AText: string): string;
    procedure Expressible(const ATexts: array of string);
    procedure CannotTell(const ATexts: array of string);
  public
    [Test] procedure PlainStatementsAreExpressible;
    [Test] procedure MissingQueryFeatures;
    [Test] procedure MissingChangeFeatures;
    [Test] procedure OtherStatements;
    [Test] procedure SqlServerSpecifics;
    [Test] procedure UtcTimeIsExpressible;
    [Test] procedure Parameters;
    [Test] procedure ValuesGluedIntoTheText;
    [Test] procedure ShapeDecidedAtRunTime;
    [Test] procedure Fragments;
    [Test] procedure StringsCommentsAndQuotedNamesAreNotKeywords;
    [Test] procedure EachFeatureIsNamedOnce;
    [Test] procedure TableHintsAreMissing;
    [Test] procedure SearchingInsideTextIsExpressible;
    [Test] procedure WhyItCannotTell;
    [Test] procedure KindsOfOtherStatements;
  end;

implementation

function Text(const AText: string): string;
begin
  Result := AText.Replace('^', Hole);
end;

function TJudgeTests.Judged(const AText: string; AConditional: Boolean): string;
const
  Names: array[TVerdict] of string = ('ok', 'missing', 'cannot tell');
begin
  var Finding := Judge(Text(AText), AConditional);
  Result := Names[Finding.Verdict];
  if Finding.Missing <> nil then
    Result := Result + ': ' + string.Join(', ', Finding.Missing);
end;

function TJudgeTests.Server(const AText: string): string;
begin
  Result := string.Join(', ', Judge(Text(AText), False).ServerSpecific);
end;

procedure TJudgeTests.Expressible(const ATexts: array of string);
begin
  for var Item in ATexts do
    Assert.AreEqual('ok', Judged(Item), Item);
end;

procedure TJudgeTests.CannotTell(const ATexts: array of string);
begin
  for var Item in ATexts do
    Assert.AreEqual('cannot tell', Judged(Item), Item);
end;

procedure TJudgeTests.PlainStatementsAreExpressible;
begin
  Expressible([
    'SELECT * FROM t',
    'SELECT DISTINCT c.a, c.b AS x, o.* FROM t AS c INNER JOIN u o ON o.id = c.id LEFT OUTER JOIN v ON v.a = c.a',
    'SELECT COUNT(*), SUM(a), MIN(a), MAX(a), AVG(a), COUNT(DISTINCT b) FROM t',
    'SELECT a FROM t WHERE (b = 1 OR NOT c <> :c) AND d IN (1, 2, 3) AND e BETWEEN -1 AND 5',
    'SELECT a FROM t WHERE b NOT LIKE ''x%'' AND c IS NOT NULL AND d NOT IN (:d)',
    'SELECT b, COUNT(*) FROM t GROUP BY b HAVING COUNT(*) > 1 ORDER BY b DESC, 2',
    'SELECT TOP 10 * FROM t ORDER BY a',
    'SELECT TOP (:n) a FROM t',
    'SELECT a FROM t ORDER BY a OFFSET 10 ROWS FETCH NEXT 5 ROWS ONLY',
    'INSERT INTO t (a, b) VALUES (:a, ''x'');',
    'UPDATE t SET a = :a, b = NULL, c = c + 1, d = d - :d WHERE e = 1',
    'DELETE FROM t WHERE a = 1',
    'DELETE t WHERE a = 1']);
end;

procedure TJudgeTests.MissingQueryFeatures;
begin
  Assert.AreEqual('missing: sub-select', Judged('SELECT a FROM t WHERE b IN (SELECT b FROM u)'));
  Assert.AreEqual('missing: sub-select', Judged('SELECT a FROM (SELECT a FROM u) x'));
  Assert.AreEqual('missing: EXISTS', Judged('SELECT a FROM t WHERE EXISTS (SELECT 1 FROM u)'));
  Assert.AreEqual('missing: UNION', Judged('SELECT a FROM t UNION ALL SELECT a FROM u'));
  Assert.AreEqual('missing: EXCEPT/INTERSECT', Judged('SELECT a FROM t EXCEPT SELECT a FROM u'));
  Assert.AreEqual('missing: common table expression', Judged('WITH x AS (SELECT a FROM t) SELECT a FROM x'));
  Assert.AreEqual('missing: CASE', Judged('SELECT CASE WHEN a = 1 THEN 2 ELSE 3 END FROM t'));
  Assert.AreEqual('missing: window function', Judged('SELECT COUNT(*) OVER (PARTITION BY a) FROM t'));
  Assert.AreEqual('missing: other join', Judged('SELECT a FROM t RIGHT OUTER JOIN u ON u.a = t.a'));
  Assert.AreEqual('missing: other join', Judged('SELECT a FROM t CROSS JOIN u'));
  Assert.AreEqual('missing: other join', Judged('SELECT a FROM t FULL JOIN u ON u.a = t.a'));
  Assert.AreEqual('missing: APPLY', Judged('SELECT a FROM t CROSS APPLY dbo.f x'));
  Assert.AreEqual('missing: comma join', Judged('SELECT a FROM t, u WHERE t.a = u.a'));
  Assert.AreEqual('missing: arithmetic', Judged('SELECT a * b FROM t'));
  Assert.AreEqual('missing: arithmetic', Judged('SELECT a FROM t WHERE b = c + 1'));
  Assert.AreEqual('missing: function', Judged('SELECT UPPER(a) FROM t'));
  Assert.AreEqual('missing: function', Judged('SELECT a FROM t WHERE b < CURRENT_TIMESTAMP'));
  Assert.AreEqual('missing: function', Judged('SELECT RIGHT(a, 2) FROM t'));
  Assert.AreEqual('missing: SELECT without FROM', Judged('SELECT 1'));
  Assert.AreEqual('missing: SELECT INTO', Judged('SELECT a INTO u FROM t'));
  Assert.AreEqual('missing: PIVOT', Judged('SELECT a FROM t PIVOT (SUM(b) FOR c IN ([x])) p'));
  Assert.AreEqual('missing: TOP PERCENT or WITH TIES', Judged('SELECT TOP 5 PERCENT a FROM t'));
end;

procedure TJudgeTests.MissingChangeFeatures;
begin
  Assert.AreEqual('missing: INSERT from SELECT', Judged('INSERT INTO t (a) SELECT a FROM u'));
  Assert.AreEqual('missing: multi-row INSERT', Judged('INSERT INTO t (a) VALUES (1), (2)'));
  Assert.AreEqual('missing: UPDATE or DELETE with FROM', Judged('UPDATE t SET a = u.a FROM t INNER JOIN u ON u.b = t.b'));
  Assert.AreEqual('missing: UPDATE or DELETE with FROM', Judged('DELETE t FROM t INNER JOIN u ON u.b = t.b'));
  Assert.AreEqual('missing: arithmetic', Judged('UPDATE t SET a = a * 2'));
  Assert.AreEqual('missing: arithmetic', Judged('UPDATE t SET a = b + c'));
  Assert.AreEqual('missing: OUTPUT', Judged('INSERT INTO t (a) OUTPUT INSERTED.id VALUES (1)'));
  Assert.AreEqual('missing: several statements', Judged('DELETE FROM t; DELETE FROM u'));
  Assert.AreEqual('missing: several statements', Judged('UPDATE t SET a = 1 UPDATE u SET a = 2'));
end;

procedure TJudgeTests.OtherStatements;
begin
  Assert.AreEqual('missing: stored procedure call', Judged('EXEC dbo.DoIt :a'));
  Assert.AreEqual('missing: stored procedure call', Judged('sp_DoIt'));
  Assert.AreEqual('missing: stored procedure call', Judged('{CALL DoIt(?)}'));
  Assert.AreEqual('missing: schema change', Judged('CREATE TABLE t (a int)'));
  Assert.AreEqual('missing: schema change', Judged('TRUNCATE TABLE t'));
  Assert.AreEqual('missing: MERGE', Judged('MERGE INTO t USING u ON u.a = t.a WHEN MATCHED THEN DELETE;'));
  Assert.AreEqual('missing: variables', Judged('DECLARE @a int'));
  Assert.AreEqual('missing: variables', Judged('SELECT a FROM t WHERE b = @b'));
  Assert.AreEqual('missing: temporary table', Judged('SELECT a FROM #work'));
  Assert.AreEqual('missing: other statement', Judged('SET NOCOUNT ON'));
end;

procedure TJudgeTests.UtcTimeIsExpressible;
begin
  // TSql.UtcNow stands for the server's UTC time
  Expressible(['SELECT a FROM t WHERE b < GETUTCDATE()', 'INSERT INTO t (a) VALUES (SYSUTCDATETIME())',
    'UPDATE t SET a = GETUTCDATE() WHERE b = 1']);
  // but not in a calculation
  Assert.AreEqual('missing: function', Judged('SELECT a FROM t WHERE b < DATEADD(day, 1, GETUTCDATE())'));
  Assert.AreEqual('GETUTCDATE', Server('SELECT GETUTCDATE()'));
  Assert.AreEqual('SYSUTCDATETIME', Server('SELECT SYSUTCDATETIME()'));
end;

procedure TJudgeTests.SqlServerSpecifics;
begin
  Assert.AreEqual('TOP', Server('SELECT TOP 1 a FROM t'));
  Assert.AreEqual('ISNULL, GETDATE', Server('SELECT ISNULL(a, 0) FROM t WHERE b < GETDATE()'));
  for var Name in ['GETUTCDATE', 'DATEADD', 'DATEDIFF', 'DATEPART', 'CONVERT', 'LEN', 'CHARINDEX', 'PATINDEX', 'STUFF',
    'NEWID', 'SCOPE_IDENTITY', 'IIF', 'FORMAT', 'EOMONTH'] do
    Assert.AreEqual(Name, Server('SELECT ' + Name.ToLower + '(a) FROM t'), Name);
  Assert.AreEqual('@@ variable', Server('SELECT @@IDENTITY'));
  Assert.AreEqual('table hint', Server('SELECT a FROM t WITH (NOLOCK)'));
  Assert.AreEqual('table hint', Server('SELECT a FROM t (nolock)'));
  Assert.AreEqual('APPLY', Server('SELECT a FROM t OUTER APPLY f x'));
  Assert.AreEqual('PIVOT', Server('SELECT a FROM t UNPIVOT (b FOR c IN (x)) p'));
  Assert.AreEqual('MERGE', Server('MERGE INTO t USING u ON u.a = t.a WHEN MATCHED THEN DELETE;'));
  Assert.AreEqual('stored procedure call', Server('EXEC DoIt'));
  Assert.AreEqual('temporary table', Server('DELETE FROM [#work]'));
  Assert.AreEqual('variables', Server('SELECT a FROM t WHERE b = @b'));
  Assert.AreEqual('N''...'' literal', Server('SELECT a FROM t WHERE b = N''x'''));
  Assert.AreEqual('dbo prefix', Server('SELECT a FROM [dbo].t'));
  Assert.AreEqual('', Server('SELECT a, len FROM t WHERE b = ''GETDATE()'''));
end;

procedure TJudgeTests.Parameters;
begin
  Assert.AreEqual(3, Judge('SELECT a FROM t WHERE b = :b AND c IN (:c1, ?)', False).Parameters);
end;

procedure TJudgeTests.ValuesGluedIntoTheText;

  procedure Glued(ACount: Integer; const AText: string);
  begin
    Assert.AreEqual('ok', Judged(AText), AText);
    Assert.AreEqual(ACount, Judge(Text(AText), False).GluedValues, AText);
  end;

begin
  Glued(1, 'SELECT a FROM t WHERE b = ^');
  Glued(1, 'SELECT a FROM t WHERE b = ''^''');
  Glued(1, 'SELECT a FROM t WHERE b LIKE ''%^%''');
  Glued(2, 'SELECT a FROM t WHERE b BETWEEN ^ AND ^');
  Glued(3, 'SELECT a FROM t WHERE b IN (^, ^) AND c > ^');
  Glued(2, 'INSERT INTO t (a, b) VALUES (^, ''^'')');
  Glued(2, 'UPDATE t SET a = ^ WHERE b = ^');
  Glued(1, 'SELECT TOP ^ a FROM t');
  Glued(0, 'SELECT a FROM t WHERE b = :b');
end;

procedure TJudgeTests.ShapeDecidedAtRunTime;
begin
  CannotTell(['SELECT a FROM ^', 'SELECT ^ FROM t', 'SELECT a, ^ FROM t', 'SELECT a FROM t ORDER BY ^',
    'SELECT a FROM t WHERE ^', 'SELECT a FROM t WHERE b = 1 AND ^', 'SELECT a FROM t ^', 'SELECT a FROM t WHERE ^ = 1',
    'SELECT a FROM t WHERE b = 1 ^', 'INSERT INTO t (^) VALUES (1)', 'UPDATE t SET ^ = 1', 'SELECT a FROM t WHERE b IN ^',
    'SELECT a FROM t_^ WHERE b = 1']);
  Assert.AreEqual('cannot tell', Judged('SELECT a FROM t', True));
  // a quoted name made at run time is as unknown as a bare one
  CannotTell(['SELECT a FROM [^]', 'UPDATE [t_^] SET a = 1', 'SELECT "^" FROM t']);
  // the text stops in the middle, so the rest comes from somewhere else
  CannotTell(['SELECT a FROM ', 'SELECT a FROM t WHERE', 'SELECT a FROM t WHERE b =', 'SELECT a FROM t ORDER BY',
    'SELECT a FROM t WHERE b = 1 AND', 'SELECT a, b, FROM t WHERE c IN (', 'UPDATE t SET a = 1,']);
  // something missing is certain, whatever else is added
  Assert.AreEqual('missing: UNION', Judged('SELECT a FROM ^ UNION SELECT a FROM u', True));
end;

procedure TJudgeTests.Fragments;
begin
  CannotTell(['WHERE a = 1', 'ORDER BY a', 'AND b = :b', 'FROM t']);
  Assert.AreEqual('missing: sub-select', Judged('AND a IN (SELECT a FROM u)'));
end;

procedure TJudgeTests.StringsCommentsAndQuotedNamesAreNotKeywords;
begin
  Expressible(['SELECT a FROM t WHERE b = ''union select case''', 'SELECT a FROM t -- CASE'#13#10'WHERE b = 1',
    'SELECT /* EXISTS ( */ a FROM t', 'SELECT [Case], "Union" FROM [Order] WHERE [a+b] = 1']);
end;

procedure TJudgeTests.TableHintsAreMissing;
begin
  Assert.AreEqual('missing: table hint', Judged('SELECT a FROM t WITH (NOLOCK) WHERE b = 1'));
  Assert.AreEqual('missing: table hint', Judged('SELECT a FROM t (nolock) INNER JOIN u (nolock) ON u.a = t.a'));
  Assert.AreEqual('missing: table hint', Judged('UPDATE t WITH (ROWLOCK) SET a = 1'));
end;

procedure TJudgeTests.SearchingInsideTextIsExpressible;
begin
  // Contains, StartsWith and EndsWith
  Expressible(['SELECT a FROM t WHERE b LIKE ''%'' + :p + ''%''', 'SELECT a FROM t WHERE b LIKE :p + ''%''',
    'SELECT a FROM t WHERE b NOT LIKE N''%'' + :p', 'DELETE FROM t WHERE b LIKE ''%'' + ^ + ''%''']);
  Assert.AreEqual(1, Judge(Text('SELECT a FROM t WHERE b LIKE ''%'' + ^ + ''%'''), False).GluedValues);
  CannotTell(['AND b LIKE ''%'' + :p + ''%''']);
  for var Item in ['SELECT a FROM t WHERE b LIKE ''x'' + :p', 'SELECT a FROM t WHERE b LIKE ''%'' + c',
    'SELECT a FROM t WHERE b LIKE :p + :q', 'SELECT a FROM t WHERE b = ''%'' + :p'] do
    Assert.AreEqual('missing: arithmetic', Judged(Item), Item);
end;

procedure TJudgeTests.WhyItCannotTell;

  procedure Why(const AReasons, AText: string; AConditional: Boolean = False);
  begin
    Assert.AreEqual(AReasons, string.Join(', ', Judge(Text(AText), AConditional).Reasons), AText);
  end;

begin
  for var Item in ['SELECT a FROM ^', 'SELECT a FROM dbo.^ WHERE b = 1', 'SELECT a FROM [^]', 'SELECT a FROM t_^ WHERE b = 1',
    'SELECT a FROM t INNER JOIN ^ ON u.a = t.a', 'INSERT INTO ^ (a) VALUES (1)', 'UPDATE ^ SET a = 1', 'DELETE FROM ^'] do
    Why('table name built at run time', Item);
  for var Item in ['SELECT ^ FROM t', 'SELECT a, ^ FROM t', 'SELECT "^" FROM t', 'INSERT INTO t (^) VALUES (1)',
    'INSERT INTO t (a, ^) VALUES (1, 2)', 'UPDATE t SET ^ = 1', 'UPDATE t SET a = 1, ^ = 2'] do
    Why('column names built at run time', Item);
  for var Item in ['SELECT a FROM t WHERE ^', 'SELECT a FROM t WHERE b = 1 AND ^', 'SELECT a FROM t WHERE (^)',
    'SELECT a FROM t WHERE ^ = 1', 'SELECT a FROM t INNER JOIN u ON ^'] do
    Why('condition built at run time', Item);
  Why('sort order or grouping built at run time', 'SELECT a FROM t ORDER BY ^');
  Why('sort order or grouping built at run time', 'SELECT a, b FROM t ORDER BY a, ^');
  Why('IN list built at run time', 'SELECT a FROM t WHERE b IN ^');
  Why('text added after a name or clause at run time', 'SELECT a FROM t ^');
  Why('text added after a name or clause at run time', 'SELECT a FROM t WHERE b = 1 ^');
  Why('the text stops in the middle', 'SELECT a FROM t WHERE b =');
  Why('lines added only in some cases', 'SELECT a FROM t', True);
  Why('table name built at run time, condition built at run time, lines added only in some cases',
    'SELECT a FROM ^ WHERE ^', True);
  // only for those it cannot tell about
  Why('', 'SELECT a FROM t WHERE b = ^');
  Why('', 'SELECT a FROM ^ UNION SELECT a FROM u', True);
end;

procedure TJudgeTests.KindsOfOtherStatements;

  procedure Kind(const AKind, AText: string);
  begin
    Assert.AreEqual(AKind, Judge(Text(AText), False).OtherKind, AText);
  end;

begin
  Kind('EXEC', 'EXEC dbo.DoIt :a');
  Kind('EXEC', 'execute dbo.DoIt');
  Kind('CREATE TABLE', 'create table Secret (a int)');
  Kind('CREATE INDEX', 'CREATE UNIQUE CLUSTERED INDEX ix ON t (a)');
  Kind('CREATE PROCEDURE', 'CREATE OR ALTER PROC p AS SELECT 1');
  Kind('ALTER TABLE', 'ALTER TABLE t ADD b int');
  Kind('DROP VIEW', 'DROP VIEW v');
  Kind('TRUNCATE TABLE', 'TRUNCATE TABLE t');
  Kind('MERGE', 'MERGE INTO t USING u ON u.a = t.a WHEN MATCHED THEN DELETE;');
  Kind('DECLARE', 'DECLARE @a int');
  Kind('SET variable', 'SET @a = 1');
  Kind('SET NOCOUNT', 'set nocount on');
  Kind('SET IDENTITY_INSERT', 'SET IDENTITY_INSERT t ON');
  Kind('SET DATEFORMAT', 'SET DATEFORMAT ymd');
  Kind('SET TRANSACTION ISOLATION LEVEL', 'SET TRANSACTION ISOLATION LEVEL SNAPSHOT');
  Kind('IF', 'IF EXISTS (SELECT 1 FROM t) DROP TABLE t');
  Kind('BEGIN TRANSACTION', 'BEGIN TRAN');
  // a query's whole text that is not recognised as SQL is counted too
  Kind('procedure by name', 'sp_QuxDoIt');
  Kind('procedure by name', 'dbo.QuxDoIt');
  Kind('procedure by name', '{CALL QuxDoIt(?)}');
  Kind('EXEC', 'execute quxdoit');
  Kind('USE', 'use QuxDatabase');
  Kind('BACKUP', 'backup database q to disk = ''x''');
  Kind('PRAGMA', 'pragma foreign_keys = on');
  Kind('COMMIT or ROLLBACK', 'commit');
  Kind('other or not recognised', 'qux frobnicate zzyzx');
  Kind('other or not recognised', '^');
  Kind('', 'SELECT a FROM t');
  Kind('', 'WHERE a = 1');
end;

procedure TJudgeTests.EachFeatureIsNamedOnce;
begin
  Assert.AreEqual('missing: CASE, function',
    Judged('SELECT CASE a WHEN 1 THEN LOWER(b) END, CASE c WHEN 1 THEN LOWER(d) END FROM t'));
end;

end.
