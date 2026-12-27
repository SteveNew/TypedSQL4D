{*
 * Test.Survey.Collect
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TCollectTests, TSqlKindTests — finding SQL in code and forms, and telling it from other text.
 *}

unit Test.Survey.Collect;

interface

uses
  System.SysUtils, System.TypInfo, System.Generics.Collections, DUnitX.TestFramework,
  Survey.Source, Survey.Collect, Survey.Sql;

type
  [TestFixture]
  TCollectTests = class
  private
    FPieces: TList<TPiece>;
    FUses: TList<TUse>;
    procedure Run(const ALines: array of string; const AFileName: string = 'a.pas');
    function Found: string;
    function Used: string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure LoopsMarkTheStatementsTheyRun;
    [Test] procedure AssignedToAQuery;
    [Test] procedure AddedLineByLine;
    [Test] procedure InsideWith;
    [Test] procedure BuiltInAVariable;
    [Test] procedure AppendedInOneBranchOnly;
    [Test] procedure FunctionResults;
    [Test] procedure Constants;
    [Test] procedure ValuesLeaveHoles;
    [Test] procedure PassedToACall;
    [Test] procedure TextForms;
    [Test] procedure NamesGivenToAQuery;
    [Test] procedure CommentedSqlIsIgnored;
    [Test] procedure DirectivesLeavingAnEndTooMany;
    [Test] procedure DirectivesLeavingABeginTooMany;
    [Test] procedure AnonymousMethodsAreReadOnce;
  end;

  [TestFixture]
  TSqlKindTests = class
  public
    [Test] procedure Statements;
    [Test] procedure Fragments;
    [Test] procedure OrdinaryTextIsNotSql;
  end;

implementation

procedure TCollectTests.Setup;
begin
  FPieces := TList<TPiece>.Create;
  FUses := TList<TUse>.Create;
end;

procedure TCollectTests.TearDown;
begin
  FUses.Free;
  FPieces.Free;
end;

procedure TCollectTests.Run(const ALines: array of string; const AFileName: string);
begin
  FPieces.Clear;
  FUses.Clear;
  Collect(AFileName, Tokenize(string.Join(#13#10, ALines)), FPieces, FUses);
end;

/// target:name:text[?] for every piece, one per line; holes shown as ^, ? marks conditional.
function TCollectTests.Found: string;
begin
  var Lines: TArray<string> := nil;
  for var Piece in FPieces do
  begin
    var Line := Copy(GetEnumName(TypeInfo(TTarget), Ord(Piece.Target)), 3, MaxInt) + ':' + Piece.Name + ':' +
      Piece.Text.Replace(Hole, '^').Replace(sLineBreak, ' ');
    if Piece.Conditional then
      Line := Line + '?';
    Lines := Lines + [Line];
  end;
  Result := string.Join('|', Lines);
end;

function TCollectTests.Used: string;
begin
  var Names: TArray<string> := nil;
  for var Item in FUses do
    if Item.Into = '' then
      Names := Names + [Item.Name];
  Result := string.Join(',', Names);
end;

procedure TCollectTests.LoopsMarkTheStatementsTheyRun;
begin
  Run(['procedure P;', 'begin',
    '  Q.SQL.Text := ''INSERT INTO a VALUES (1)'';',
    '  Q.ExecSQL;',
    '  Q.SQL.Text := ''INSERT INTO b VALUES (2)'';',
    '  for I := 1 to 3 do', '    Q.ExecSQL;',
    '  for I := 1 to 3 do', '    Q.SQL.Text := ''INSERT INTO c VALUES (3)'';',
    '  while not Done do', '  begin', '    Q.Open(''SELECT d FROM e'');', '  end;',
    '  repeat', '    R.SQL.Add(''SELECT f FROM g'');', '    R.Open;', '  until Done;',
    '  R.SQL.Text := ''SELECT h FROM i'';', 'end;']);
  var Marks := '';
  for var Piece in FPieces do
    Marks := Marks + Piece.Text.Substring(0, 13) + '=' + BoolToStr(Piece.Repeated, True) + ';';
  Assert.AreEqual('INSERT INTO a=False;INSERT INTO b=True;INSERT INTO c=True;SELECT d FROM=True;SELECT f FROM=True;' +
    'SELECT h FROM=False;', Marks);
end;

procedure TCollectTests.AssignedToAQuery;
begin
  Run(['begin', '  Q.SQL.Text := ''SELECT a '' +', '    ''FROM t'';', '  ADOQuery1.CommandText := ''SELECT b FROM u'';',
    '  Command.CommandText := ''DELETE FROM v'';', 'end;']);
  Assert.AreEqual('QueryText:Q.SQL:SELECT a FROM t|QueryText:ADOQuery1.CommandText:SELECT b FROM u|' +
    'QueryText:Command.CommandText:DELETE FROM v', Found, False);
  Assert.AreEqual(2, FPieces[0].Line);
  Assert.AreEqual('a.pas', FPieces[0].FileName);
end;

procedure TCollectTests.AddedLineByLine;
begin
  Run(['begin', 'Q.SQL.Clear;', 'Q.SQL.Add(''SELECT a'');', 'Q.SQL.Add(''FROM t'');', 'Q.Open;',
    'Q.SQL.Add(''SELECT b FROM u'');', 'end;']);
  Assert.AreEqual('QueryAdd:Q.SQL:SELECT a FROM t|QueryAdd:Q.SQL:SELECT b FROM u', Found, False);
end;

procedure TCollectTests.InsideWith;
begin
  Run(['begin', 'with Q do', 'begin', '  SQL.Clear;', '  SQL.Add(''SELECT a'');', '  SQL.Add(''FROM t'');',
    '  Open;', 'end;', 'end;']);
  Assert.AreEqual('QueryAdd:SQL:SELECT a FROM t', Found, False);
end;

procedure TCollectTests.BuiltInAVariable;
begin
  Run(['procedure P;', 'begin', 'S := ''SELECT a FROM t'';', 'S := S + '' WHERE b = 1'';', 'end;']);
  Assert.AreEqual('Variable:S:SELECT a FROM t WHERE b = 1', Found, False);
  Assert.AreEqual('P', FPieces[0].Routine);
end;

procedure TCollectTests.AppendedInOneBranchOnly;
begin
  Run(['begin', 'S := ''SELECT a FROM t'';', 'if X then', '  S := S + '' WHERE b = 1'';', 'end;']);
  Assert.AreEqual('Variable:S:SELECT a FROM t WHERE b = 1?', Found, False);
  Run(['begin', 'Q.SQL.Add(''SELECT a FROM t'');', 'if X then begin', '  Q.SQL.Add(''WHERE b = 1'');', 'end;', 'end;']);
  Assert.AreEqual('QueryAdd:Q.SQL:SELECT a FROM t WHERE b = 1?', Found, False);
  // a whole statement built inside one branch is not conditional
  Run(['begin', 'if X then begin', '  S := ''SELECT a FROM t'';', '  S := S + '' WHERE b = 1'';', 'end', 'else',
    '  S := ''SELECT c FROM u'';', 'T := ''SELECT d'';', 'T := T + '' FROM v'';', 'end;']);
  Assert.AreEqual('Variable:S:SELECT a FROM t WHERE b = 1|Variable:S:SELECT c FROM u|Variable:T:SELECT d FROM v',
    Found, False);
end;

procedure TCollectTests.FunctionResults;
begin
  Run(['function TThing.Build(const A: Integer): string;', 'begin', '  Result := ''SELECT a FROM t'';', 'end;',
    'function Other: string;', 'begin', '  Exit(''SELECT b FROM u'');', 'end;',
    'function Named: string;', 'begin', '  Named := ''SELECT c FROM v'';', 'end;']);
  Assert.AreEqual('Result:Build:SELECT a FROM t|Result:Other:SELECT b FROM u|Result:Named:SELECT c FROM v', Found, False);
end;

procedure TCollectTests.Constants;
begin
  Run(['const', '  SqlAll = ''SELECT a FROM t'';', '  SqlTyped: string = ''SELECT b '' + ''FROM u'';', '  Limit = 5;',
    'resourcestring', '  SqlRes = ''SELECT c FROM v'';', 'begin', '  X := 1;', 'end.']);
  Assert.AreEqual('Constant:SqlAll:SELECT a FROM t|Constant:SqlTyped:SELECT b FROM u|Constant:SqlRes:SELECT c FROM v',
    Found, False);
end;

procedure TCollectTests.ValuesLeaveHoles;
begin
  Run(['begin', 'Q.SQL.Text := ''SELECT a FROM t WHERE b = '' + IntToStr(N) + '' AND c = '' + QuotedStr(S);', 'end;']);
  Assert.AreEqual('QueryText:Q.SQL:SELECT a FROM t WHERE b = ^ AND c = ^', Found, False);
  Run(['begin', 'Q.SQL.Text := Format(''SELECT a FROM %s WHERE b = %d AND c LIKE ''''x%%'''''', [T, N]);', 'end;']);
  Assert.AreEqual('QueryText:Q.SQL:SELECT a FROM ^ WHERE b = ^ AND c LIKE ''x%''', Found, False);
  Run(['begin', 'Q.SQL.Text := ''SELECT a'' + sLineBreak + (''FROM '' + Table);', 'end;']);
  Assert.AreEqual('QueryText:Q.SQL:SELECT a FROM ^', Found, False);
end;

procedure TCollectTests.PassedToACall;
begin
  Run(['begin', 'Connection.Execute(''DELETE FROM t'');', 'N := Fetch(Db, ''SELECT a FROM u'');', 'end;']);
  Assert.AreEqual('QueryText:Connection.Execute:DELETE FROM t|Other:Fetch:SELECT a FROM u', Found, False);
end;

procedure TCollectTests.TextForms;
begin
  Run(['object F: TForm', '  object Q: TADOQuery', '    SQL.Strings = (', '      ''SELECT a''', '      ''FROM '' +',
    '        ''t'')', '  end', '  object D: TADODataSet', '    CommandText = ''SELECT b '' +', '      ''FROM u''',
    '    Caption = ''SELECT not this FROM x''', '  end', 'end'], 'a.dfm');
  Assert.AreEqual('Form:SQL:SELECT a FROM t|Form:CommandText:SELECT b FROM u', Found, False);
end;

procedure TCollectTests.NamesGivenToAQuery;
begin
  Run(['begin', 'Q.SQL.Text := BuildList(1);', 'R.SQL.Text := SqlAll;', 'S.SQL.Assign(Lines);',
    'T.CommandText := Parts.Text;', 'U.SQL.Add(Unit1.SqlMore);', 'end;']);
  Assert.AreEqual('BuildList,SqlAll,Lines,Parts,SqlMore', Used, False);
  Assert.AreEqual('', Found);
end;

procedure TCollectTests.CommentedSqlIsIgnored;
begin
  Run(['begin', '// Q.SQL.Text := ''SELECT a FROM t'';', '{ Q.SQL.Add(''SELECT b FROM u''); }', 'end;']);
  Assert.AreEqual('', Found);
end;

procedure TCollectTests.DirectivesLeavingAnEndTooMany;
begin
  // both branches are read, so the end of try appears twice
  Run(['procedure P;', 'begin', '  try', '    A;', '  {$IFDEF DEBUG} except B; end; {$ELSE} finally C; end; {$ENDIF}',
    '  Q.SQL.Add(''SELECT a FROM t'');', 'end;', 'const SqlAfter = ''SELECT b FROM u'';']);
  Assert.AreEqual('QueryAdd:Q.SQL:SELECT a FROM t|Constant:SqlAfter:SELECT b FROM u', Found, False);
  Assert.AreEqual('P', FPieces[0].Routine);
  Assert.AreEqual('', FPieces[1].Routine);
end;

procedure TCollectTests.DirectivesLeavingABeginTooMany;
begin
  Run(['procedure First;', 'begin', '{$IFDEF NEW} if A then begin {$ELSE} if B then begin {$ENDIF}', '    X;', '  end;',
    'end;', 'function GetSql: string;', 'begin', '  Result := ''SELECT a FROM t'';', 'end;', 'procedure Second;', 'begin',
    '  Q.SQL.Add(''SELECT x'');', 'end;', 'procedure TThird.Third;', 'begin', '  Q.SQL.Add(''FROM u'');', 'end;']);
  Assert.AreEqual('Result:GetSql:SELECT a FROM t|QueryAdd:Q.SQL:SELECT x|QueryAdd:Q.SQL:FROM u', Found, False);
  Assert.AreEqual('GetSql', FPieces[0].Routine);
  Assert.AreEqual('Second', FPieces[1].Routine);
  Assert.AreEqual('Third', FPieces[2].Routine);
end;

procedure TCollectTests.AnonymousMethodsAreReadOnce;
begin
  Run(['begin', '  TThread.Synchronize(nil, procedure begin Q.SQL.Add(''SELECT a FROM t''); Q.Open;',
    '    C.Execute(''DELETE FROM t''); end);', '  Run(procedure begin S := ''SELECT b '' + ''FROM u''; end);',
    '  F := function: string begin Result := ''SELECT c '' + ''FROM v''; end;', 'end;']);
  Assert.AreEqual('QueryAdd:Q.SQL:SELECT a FROM t|QueryText:C.Execute:DELETE FROM t|Variable:S:SELECT b FROM u|' +
    'Variable:Result:SELECT c FROM v', Found, False);
end;

procedure TSqlKindTests.Statements;
begin
  Assert.IsTrue(SqlKind('SELECT a FROM t') = skSelect);
  Assert.IsTrue(SqlKind('select name from customer') = skSelect);
  Assert.IsTrue(SqlKind('Select c.Name From Customer c') = skSelect);
  Assert.IsTrue(SqlKind('-- list'#13#10'SELECT * FROM t') = skSelect);
  Assert.IsTrue(SqlKind('SELECT @@IDENTITY') = skSelect);
  Assert.IsTrue(SqlKind('WITH x AS (SELECT a FROM t) SELECT a FROM x') = skSelect);
  Assert.IsTrue(SqlKind('INSERT INTO t (a) VALUES (1)') = skInsert);
  Assert.IsTrue(SqlKind('Update t Set a = 1') = skUpdate);
  Assert.IsTrue(SqlKind('delete from t') = skDelete);
  Assert.IsTrue(SqlKind('EXEC dbo.DoIt :a') = skOtherStatement);
  Assert.IsTrue(SqlKind('CREATE TABLE t (a int)') = skOtherStatement);
  Assert.IsTrue(SqlKind('TRUNCATE TABLE t') = skOtherStatement);
  Assert.IsTrue(SqlKind('DECLARE @a int') = skOtherStatement);
  Assert.IsTrue(SqlKind('IF EXISTS (SELECT 1 FROM t) DELETE FROM t') = skOtherStatement);
end;

procedure TSqlKindTests.Fragments;
begin
  for var Text in ['WHERE a = 1', ' AND b = :b', 'ORDER BY a', 'group by a, b', 'LEFT JOIN u ON u.a = t.a',
    'FROM Customer c', 'OR a IS NULL'] do
    Assert.IsTrue(SqlKind(Text) = skFragment, Text);
end;

procedure TSqlKindTests.OrdinaryTextIsNotSql;
begin
  for var Text in ['Select a file from the list', 'Select a file', 'Delete the customer?', 'Delete from list?',
    'Update available', 'Insert disk', 'Where is it', 'Create a new order', 'Execute the report?', 'With best regards',
    'From here', 'And then some', 'Order', '', 'hello'] do
    Assert.IsTrue(SqlKind(Text) = skNone, Text);
end;

end.
