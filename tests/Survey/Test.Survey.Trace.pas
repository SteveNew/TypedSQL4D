{*
 * Test.Survey.Trace
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TTraceTests — how SQL found in one place reaches a query, also across units.
 *}

unit Test.Survey.Trace;

interface

uses
  System.SysUtils, System.Classes, System.TypInfo, System.Diagnostics, System.Generics.Collections, DUnitX.TestFramework,
  Survey.Source, Survey.Collect, Survey.Sql, Survey.Trace;

type
  [TestFixture]
  TTraceTests = class
  private
    FPieces: TList<TPiece>;
    FUses: TList<TUse>;
    procedure Add(const AFileName: string; const ALines: array of string);
    function Traced: string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure GivenToAQuery;
    [Test] procedure ANameInCommandTextIsAStatement;
    [Test] procedure ConstantFromAnotherUnit;
    [Test] procedure FunctionFromAnotherUnit;
    [Test] procedure LocalVariable;
    [Test] procedure VariableOfAnotherMethodIsUnknown;
    [Test] procedure ThroughAVariableAndAnotherFunction;
    [Test] procedure AmbiguousNamesAreUnknown;
    [Test] procedure TheOwnUnitWins;
    [Test] procedure UnusedSqlIsUnknown;
    [Test] procedure TextsRunOneByOneFromAList;
    [Test] procedure AConstantUsedAsAFormatString;
    [Test] procedure ManyRoutinesSharingANameStayQuick;
    [Test] procedure OtherTextIsLeftOut;
    [Test] procedure ValuesPutIntoSqlAreNotStatements;
  end;

implementation

procedure TTraceTests.Setup;
begin
  FPieces := TList<TPiece>.Create;
  FUses := TList<TUse>.Create;
end;

procedure TTraceTests.TearDown;
begin
  FUses.Free;
  FPieces.Free;
end;

procedure TTraceTests.Add(const AFileName: string; const ALines: array of string);
begin
  Collect(AFileName, Tokenize(string.Join(#13#10, ALines)), FPieces, FUses);
end;

/// reach:kind:name for everything reported.
function TTraceTests.Traced: string;
begin
  var Lines: TArray<string> := nil;
  for var Found in Trace(FPieces, FUses) do
    Lines := Lines + [Copy(GetEnumName(TypeInfo(TReach), Ord(Found.Reach)), 3, MaxInt) + ':' +
      Copy(GetEnumName(TypeInfo(TSqlKind), Ord(Found.Kind)), 3, MaxInt) + ':' + Found.Piece.Name];
  Result := string.Join('|', Lines);
end;

procedure TTraceTests.GivenToAQuery;
begin
  Add('a.pas', ['begin', 'Q.SQL.Text := ''SELECT a FROM t'';', 'R.SQL.Add(''DELETE FROM t'');',
    'C.Execute(''UPDATE t SET a = 1'');', 'end;']);
  Add('a.dfm', ['object Q: TADOQuery', '  SQL.Strings = (', '    ''SELECT a FROM t'')', 'end']);
  Assert.AreEqual('Direct:Select:Q.SQL|Added:Delete:R.SQL|Direct:Update:C.Execute|Form:Select:SQL', Traced, False);
end;

procedure TTraceTests.ANameInCommandTextIsAStatement;
begin
  Add('a.pas', ['begin', 'P.CommandText := ''sp_DoIt'';', 'end;']);
  Assert.AreEqual('Direct:OtherStatement:P.CommandText', Traced, False);
end;

procedure TTraceTests.ConstantFromAnotherUnit;
begin
  Add('sql.pas', ['unit Sql;', 'interface', 'const', '  SqlAll = ''SELECT a FROM t'';', 'implementation', 'end.']);
  Add('use.pas', ['unit Use;', 'interface', 'implementation', 'procedure P;', 'begin', '  Q.SQL.Text := SqlAll;',
    'end;', 'end.']);
  Assert.AreEqual('Constant:Select:SqlAll', Traced, False);
end;

procedure TTraceTests.FunctionFromAnotherUnit;
begin
  Add('sql.pas', ['unit Sql;', 'interface', 'function ListSql: string;', 'implementation',
    'function ListSql: string;', 'begin', '  Result := ''SELECT a FROM t'';', 'end;', 'end.']);
  Add('use.pas', ['unit Use;', 'interface', 'implementation', 'procedure TForm.Load;', 'begin',
    '  Q.SQL.Text := ListSql;', 'end;', 'end.']);
  Assert.AreEqual('Function:Select:ListSql', Traced, False);
end;

procedure TTraceTests.LocalVariable;
begin
  Add('a.pas', ['procedure P;', 'begin', '  S := ''SELECT a FROM t'';', '  Q.SQL.Text := S;', 'end;',
    'procedure R;', 'const SqlLocal = ''DELETE FROM t'';', 'begin', '  Q.SQL.Add(SqlLocal);', 'end;']);
  Assert.AreEqual('Variable:Select:S|Constant:Delete:SqlLocal', Traced, False);
end;

procedure TTraceTests.VariableOfAnotherMethodIsUnknown;
begin
  Add('a.pas', ['procedure P;', 'begin', '  S := ''SELECT a FROM t'';', 'end;', 'procedure R;', 'begin',
    '  Q.SQL.Text := S;', 'end;']);
  Assert.AreEqual('Unknown:Select:S', Traced, False);
end;

procedure TTraceTests.ThroughAVariableAndAnotherFunction;
begin
  Add('sql.pas', ['const', '  SqlBase = ''SELECT a FROM t'';', 'function Filtered: string;', 'begin',
    '  Result := SqlBase + '' WHERE b = 1'';', 'end;', 'function Wrapped: string;', 'begin', '  Exit(Filtered);',
    'end;']);
  Add('use.pas', ['procedure P;', 'var S: string;', 'begin', '  S := Wrapped;', '  Q.SQL.Text := S;', 'end;']);
  Assert.AreEqual('Constant:Select:SqlBase|Function:Fragment:Filtered', Traced, False);
end;

procedure TTraceTests.AmbiguousNamesAreUnknown;
begin
  Add('one.pas', ['function ListSql: string;', 'begin', '  Result := ''SELECT a FROM t'';', 'end;']);
  Add('two.pas', ['function ListSql: string;', 'begin', '  Result := ''SELECT b FROM u'';', 'end;']);
  Add('use.pas', ['procedure P;', 'begin', '  Q.SQL.Text := ListSql;', 'end;']);
  Assert.AreEqual('Unknown:Select:ListSql|Unknown:Select:ListSql', Traced, False);
end;

procedure TTraceTests.TheOwnUnitWins;
begin
  Add('one.pas', ['const SqlAll = ''SELECT a FROM t'';', 'procedure P;', 'begin', '  Q.SQL.Text := SqlAll;', 'end;']);
  Add('two.pas', ['const SqlAll = ''SELECT b FROM u'';']);
  Assert.AreEqual('Constant:Select:SqlAll|Unknown:Select:SqlAll', Traced, False);
end;

procedure TTraceTests.UnusedSqlIsUnknown;
begin
  Add('a.pas', ['const SqlOld = ''SELECT a FROM t'';', 'begin', 'Log(''DELETE FROM t'');', 'end.']);
  Assert.AreEqual('Unknown:Select:SqlOld|Unknown:Delete:Log', Traced, False);
end;

procedure TTraceTests.TextsRunOneByOneFromAList;
begin
  Add('a.pas', ['const Scripts: array[0..1] of string = (''CREATE TABLE t (a int)'', ''DELETE FROM t'');',
    'procedure P;', 'begin', '  for var Sql in Scripts do', '    Db.ExecSQL(Sql);', 'end;']);
  Assert.AreEqual('Constant:OtherStatement:Scripts|Constant:Delete:Scripts', Traced, False);
end;

procedure TTraceTests.AConstantUsedAsAFormatString;
begin
  Add('a.pas', ['const', '  SqlByTable = ''SELECT a FROM %s WHERE id = %d'';', '  SqlLike = ''SELECT a FROM t WHERE b LIKE ''''%d%'''''';',
    'procedure P;', 'var S: string;', 'begin', '  S := Format(SqlByTable, [T, Id]);', '  Q.SQL.Text := S;',
    '  R.SQL.Text := SqlLike;', 'end;']);
  var Found := Trace(FPieces, FUses);
  Assert.AreEqual(2, Integer(Length(Found)));
  Assert.AreEqual('SELECT a FROM ^ WHERE id = ^', Found[0].Piece.Text.Replace(Hole, '^'), False);
  // not formatted, so the percent signs are part of the text
  Assert.AreEqual('SELECT a FROM t WHERE b LIKE ''%d%''', Found[1].Piece.Text, False);
end;

procedure TTraceTests.ManyRoutinesSharingANameStayQuick;
const
  Routines = 15000;
begin
  var Lines := TStringList.Create;
  try
    for var I := 1 to Routines do
    begin
      Lines.Add(Format('procedure P%d;', [I]));
      Lines.Add('var S, W: string;');
      Lines.Add('begin');
      Lines.Add(Format('  W := ''SELECT a FROM t%d'';', [I]));
      Lines.Add('  S := W;');
      Lines.Add('  Q.SQL.Text := S + Common;');
      Lines.Add('end;');
    end;
    Collect('many.pas', Tokenize(Lines.Text), FPieces, FUses);
    // a function name that many files declare is looked up from many places
    for var I := 1 to 2000 do
      Collect(Format('u%d.pas', [I]), Tokenize('function Common: string; begin Result := Other; end;'), FPieces, FUses);
  finally
    Lines.Free;
  end;
  var Watch := TStopwatch.StartNew;
  var Found := Trace(FPieces, FUses);
  Assert.IsTrue(Watch.ElapsedMilliseconds < 5000, Watch.ElapsedMilliseconds.ToString + ' ms');
  Assert.AreEqual(Routines, Integer(Length(Found)));
  Assert.IsTrue(Found[Routines - 1].Reach = rcVariable);
end;

procedure TTraceTests.OtherTextIsLeftOut;
begin
  Add('a.pas', ['const Title = ''Customers'';', 'begin', 'S := ''Select a file from the list'';',
    'ShowMessage(''Saved'');', 'end.']);
  Assert.AreEqual('', Traced);
end;

procedure TTraceTests.ValuesPutIntoSqlAreNotStatements;
begin
  Add('a.pas', ['procedure P;', 'begin', '  City := ''Aarhus'';',
    '  Q.SQL.Text := ''SELECT a FROM t WHERE city = '' + City;', '  Name := ''sp_DoIt'';', '  R.CommandText := Name;',
    'end;']);
  Assert.AreEqual('Direct:Select:Q.SQL|Variable:OtherStatement:Name', Traced, False);
end;

end.
