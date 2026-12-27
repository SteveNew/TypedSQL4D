{*
 * Test.FireDAC.Apply
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TApplyTests — moving SQL and parameters into a TFDQuery, against SQLite.
 *}

unit Test.FireDAC.Apply;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql, Test.FireDAC.Support;

type
  [TestFixture]
  TApplyTests = class
  private
    FConnection: TFDConnection;
    FQuery: TFDQuery;
    C: TCustomer;
    procedure Run(const ABuilder: ISqlStatement);
    function Names(const ABuilder: ISqlStatement): string;
    function Scalar(const ASql: string): string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure InsertAndSelect;
    [Test] procedure TextSearchIsLiteral;
    [Test] procedure UnicodeSurvivesInAllTextColumns;
    [Test] procedure ReusedQueryStaysPrepared;
    [Test] procedure ChangedStatementResetsTheQuery;
    [Test] procedure RejectsUnusableQueries;
  end;

implementation

uses
  System.Variants, Data.DB, TypedSql.FireDAC, Test.Support;

const
  // Danish letters and a CJK character, outside any single ANSI code page together
  Foreign = #$00E6#$00F8#$00E5' '#$00C6#$00D8#$00C5' '#$4E2D;

procedure TApplyTests.Setup;
begin
  FConnection := MemoryDatabase;
  FQuery := TFDQuery.Create(nil);
  FQuery.Connection := FConnection;
  C := TSqlTables.Get<TCustomer>('c');
end;

procedure TApplyTests.TearDown;
begin
  FQuery.Free;
  FConnection.Free;
end;

procedure TApplyTests.Run(const ABuilder: ISqlStatement);
begin
  TSqlFireDAC.Apply(FQuery, ABuilder);
  FQuery.ExecSQL;
end;

function TApplyTests.Names(const ABuilder: ISqlStatement): string;
begin
  TSqlFireDAC.Apply(FQuery, ABuilder);
  FQuery.Open;
  Result := '';
  while not FQuery.Eof do
  begin
    Result := Result + FQuery.FieldByName(C.Name.AsName).AsString + ';';
    FQuery.Next;
  end;
end;

function TApplyTests.Scalar(const ASql: string): string;
begin
  Result := VarToStrDef(FConnection.ExecSQLScalar(ASql), '<null>');
end;

procedure TApplyTests.InsertAndSelect;
begin
  Run(TSql.InsertInto(C.Table).Value(C.Name, 'Acme').Value(C.City, 'Aarhus'));
  Assert.AreEqual('Acme;', Names(TSql.SelectFrom(C.Table).Where(C.City = 'Aarhus')));
end;

procedure TApplyTests.TextSearchIsLiteral;
begin
  for var Name in ['a_b', 'axb', 'x!y', 'x%y'] do
    Run(TSql.InsertInto(C.Table).Value(C.Name, Name));
  Assert.AreEqual('a_b;', Names(TSql.SelectFrom(C.Table).Where(C.Name.StartsWith('a_'))));
  Assert.AreEqual('x!y;', Names(TSql.SelectFrom(C.Table).Where(C.Name.Contains('!'))));
  Assert.AreEqual('x%y;', Names(TSql.SelectFrom(C.Table).Where(C.Name.Contains('%'))));
  // SQL that FireDAC's preprocessor would rewrite is sent as it is
  Assert.AreEqual('', Names(TSql.SelectFrom(C.Table).Where(TSql.Raw('c.Name = ''{d} & !x''', []))));
end;

procedure TApplyTests.UnicodeSurvivesInAllTextColumns;
begin
  Run(TSql.InsertInto(C.Table).Value(C.Name, Foreign).Value(C.City, Foreign).Value(C.Code, Foreign));
  // the stored bytes, because a search matches even when both sides are damaged alike
  var Expected := '';
  for var B in TEncoding.UTF8.GetBytes(Foreign) do
    Expected := Expected + IntToHex(B, 2);
  for var Column in ['Name', 'City', 'Code'] do
    Assert.AreEqual(Expected, Scalar('SELECT hex(' + Column + ') FROM Customer'), Column);
  TSqlFireDAC.Apply(FQuery, TSql.SelectFrom(C.Table).Where(C.City = Foreign));
  FQuery.Open;
  Assert.AreEqual(1, FQuery.RecordCount);
  Assert.AreEqual(Foreign, FQuery.FieldByName(C.Name.AsName).AsString, 'Name ' + FQuery.FieldByName(C.Name.AsName).ClassName);
  Assert.AreEqual(Foreign, FQuery.FieldByName(C.City.AsName).AsString, 'City ' + FQuery.FieldByName(C.City.AsName).ClassName + ' own=' + BoolToStr(FQuery.FormatOptions.OwnMapRules, True) + ' rules=' + IntToStr(FQuery.FormatOptions.MapRules.Count));
  Assert.AreEqual(Foreign, FQuery.FieldByName(C.Code.AsName).AsString.TrimRight, 'Code ' + FQuery.FieldByName(C.Code.AsName).ClassName + ' len=' + IntToStr(Length(FQuery.FieldByName(C.Code.AsName).AsString)));
end;

procedure TApplyTests.ReusedQueryStaysPrepared;
begin
  Run(TSql.InsertInto(C.Table).Value(C.Name, 'a').Value(C.City, 'x'));
  Assert.IsTrue(FQuery.Prepared);
  var Long := StringOfChar('y', 49);   // within the column's size
  TSqlFireDAC.Apply(FQuery, TSql.InsertInto(C.Table).Value(C.Name, Long).Value(C.City, 'x'));
  Assert.IsTrue(FQuery.Prepared, 'same shape must keep the query prepared');
  FQuery.ExecSQL;
  Assert.AreEqual('49', Scalar('SELECT length(Name) FROM Customer WHERE Id = 2'));
  // a search value longer than the column is allowed: nothing is stored
  Assert.AreEqual('', Names(TSql.SelectFrom(C.Table).Where(C.Name = StringOfChar('z', 5000))));
  Run(TSql.InsertInto(C.Table).Value(C.Name, 'b').ValueNull(C.City));
  Assert.AreEqual('<null>', Scalar('SELECT City FROM Customer WHERE Id = 3'));
  Run(TSql.InsertInto(C.Table).Value(C.Name, 'c').Value(C.City, 'again'));
  Assert.AreEqual('again', Scalar('SELECT City FROM Customer WHERE Id = 4'));
end;

procedure TApplyTests.ChangedStatementResetsTheQuery;
begin
  Run(TSql.InsertInto(C.Table).Value(C.Name, 'a'));
  Assert.AreEqual('a;', Names(TSql.SelectFrom(C.Table)));
  // the query is still open here
  Assert.AreEqual('a;', Names(TSql.SelectFrom(C.Table).Where((C.Id = 1) and (C.Name = 'a'))));
  Assert.AreEqual(2, Integer(FQuery.Params.Count));
  // same text, other parameter type
  Assert.AreEqual('a;', Names(TSql.SelectFrom(C.Table).Where(TSql.Raw('c.Id = ?', [1]))));
  Assert.AreEqual('', Names(TSql.SelectFrom(C.Table).Where(TSql.Raw('c.Id = ?', ['x']))));
  Assert.IsTrue(FQuery.Params[0].DataType = ftWideString);
end;

procedure TApplyTests.RejectsUnusableQueries;
begin
  var Builder: ISqlStatement := TSql.SelectFrom(C.Table);
  var Loose := TFDQuery.Create(nil);
  try
    CheckRaises(procedure begin TSqlFireDAC.Apply(Loose, Builder); end, 'Connection');
    var Binary := OpenSQLite(':memory:', 'DateTimeFormat=Binary');
    try
      Loose.Connection := Binary;
      CheckRaises(procedure begin TSqlFireDAC.Apply(Loose, Builder); end, 'DateTimeFormat=String');
      Loose.Connection := nil;
    finally
      Binary.Free;
    end;
    var Server := TFDConnection.Create(nil);
    try
      Server.Params.Add('DriverID=MySQL');
      Loose.Connection := Server;
      CheckRaises(procedure begin TSqlFireDAC.Apply(Loose, Builder); end, 'not supported');
      Loose.Connection := nil;
    finally
      Server.Free;
    end;
  finally
    Loose.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TApplyTests);

end.
