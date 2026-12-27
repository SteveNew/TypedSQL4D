{*
 * Test.Statement
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TStatementTests — rendered statements and their debug text.
 *}

unit Test.Statement;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TStatementTests = class
  public
    [Test] procedure DescribeParam;
    [Test] procedure ValueTextIsInvariant;
    [Test] procedure DebugTextListsParams;
  end;

implementation

uses
  System.SysUtils, System.Variants, Data.DB, TypedSql.Statement;

procedure TStatementTests.DescribeParam;
begin
  var P: TSqlParam := Default(TSqlParam);
  P.Name := 'p1';
  P.Value := 'O''Brien';
  P.DataType := ftWideString;
  P.Size := 50;
  Assert.AreEqual(':p1 ftWideString size=50 value=''O''''Brien''', P.Describe);
end;

procedure TStatementTests.ValueTextIsInvariant;
begin
  var P: TSqlParam := Default(TSqlParam);
  P.Value := Null;
  Assert.AreEqual('NULL', P.ValueText);
  var D: Double := 1.5;
  P.Value := D;
  Assert.AreEqual('1.5', P.ValueText);
  P.Value := VarFromDateTime(EncodeDate(2026, 12, 3));
  Assert.AreEqual('2026-12-03 00:00:00.000', P.ValueText);
  P.Value := True;
  Assert.AreEqual('True', P.ValueText);
end;

procedure TStatementTests.DebugTextListsParams;
begin
  var S: TSqlStatement := Default(TSqlStatement);
  S.Text := 'SELECT 1';
  Assert.AreEqual('SELECT 1', S.DebugText);
  SetLength(S.Params, 1);
  S.Params[0].Name := 'p1';
  S.Params[0].Value := 7;
  S.Params[0].DataType := ftInteger;
  Assert.AreEqual('SELECT 1' + sLineBreak + S.Params[0].Describe, S.DebugText);
end;

initialization
  TDUnitX.RegisterTestFixture(TStatementTests);

end.
