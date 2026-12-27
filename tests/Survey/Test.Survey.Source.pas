{*
 * Test.Survey.Source
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TSourceTests — reading Delphi sources and splitting them into tokens.
 *}

unit Test.Survey.Source;

interface

uses
  System.SysUtils, System.IOUtils, DUnitX.TestFramework, Survey.Source;

type
  [TestFixture]
  TSourceTests = class
  private
    FFile: string;
    function Strings(const ASource: string): string;
    function Read(const ABytes: TBytes): string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure StringsAndCharCodes;
    [Test] procedure CommentsAreSkipped;
    [Test] procedure BracesInStringsAreText;
    [Test] procedure MultiLineStrings;
    [Test] procedure SymbolsAndNames;
    [Test] procedure LinesAreCounted;
    [Test] procedure UnterminatedStringStops;
    [Test] procedure SaysWhetherAllWasRead;
    [Test] procedure AssemblerQuotesAndHighCharCodes;
    [Test] procedure ReadsEncodings;
    [Test] procedure BinaryFormIsSkipped;
    [Test] procedure FieldReadsAreCounted;
    [Test] procedure ParametersAreNotFieldReads;
  end;

implementation

procedure TSourceTests.Setup;
begin
  FFile := TPath.Combine(TPath.GetTempPath, 'survey-' + TGUID.NewGuid.ToString + '.pas');
end;

procedure TSourceTests.TearDown;
begin
  if TFile.Exists(FFile) then
    TFile.Delete(FFile);
end;

/// The string tokens, separated by |.
function TSourceTests.Strings(const ASource: string): string;
begin
  var Found: TArray<string> := nil;
  for var Token in Tokenize(ASource) do
    if Token.Kind = tkString then
      Found := Found + [Token.Text];
  Result := string.Join('|', Found);
end;

function TSourceTests.Read(const ABytes: TBytes): string;
begin
  TFile.WriteAllBytes(FFile, ABytes);
  var Why: string;
  Assert.IsTrue(TryReadSource(FFile, Result, Why), Why);
end;

procedure TSourceTests.StringsAndCharCodes;
begin
  Assert.AreEqual('a''b'#13#10'c', Strings('S := ''a''''b''#13#10''c'';'), False);
  Assert.AreEqual(#9'x|''', Strings('F(#$9''x'', '''''''');'), False);
end;

procedure TSourceTests.CommentsAreSkipped;
begin
  Assert.AreEqual('both|read', Strings('{ ''x'' } (* ''y'' *) // ''z'''#13#10 +
    '{$IFDEF A}''both''{$ELSE}''read''{$ENDIF}'), False);
end;

procedure TSourceTests.BracesInStringsAreText;
begin
  Assert.AreEqual('{not} // a comment|(* nor this', Strings('A(''{not} // a comment'', ''(* nor this'');'), False);
end;

procedure TSourceTests.MultiLineStrings;
begin
  var Source := 'S := '''''''#13#10'    SELECT a'#13#10'      FROM t'#13#10'    '''''';'#13#10'T := ''x'';';
  Assert.AreEqual('SELECT a'#13#10'  FROM t|x', Strings(Source), False);
end;

procedure TSourceTests.SymbolsAndNames;
begin
  var Found: TArray<string> := nil;
  for var Token in Tokenize('Q.&Type := A <> $1F; x_2 >= 3.5') do
    Found := Found + [Token.Text];
  Assert.AreEqual('Q . Type := A <> $1F ; x_2 >= 3.5', string.Join(' ', Found), False);
end;

procedure TSourceTests.LinesAreCounted;
begin
  var Tokens := Tokenize('a'#13#10'{ two'#13#10'lines }'#13#10'b'#10'''c''');
  Assert.AreEqual(1, Tokens[0].Line);
  Assert.AreEqual(4, Tokens[1].Line);
  Assert.AreEqual(5, Tokens[2].Line);
end;

procedure TSourceTests.UnterminatedStringStops;
begin
  var Tokens := Tokenize('a := ''never closed'#13#10'b');
  Assert.AreEqual(2, Integer(Length(Tokens)));
  Assert.AreEqual(1, Integer(Length(Tokenize('a { never closed'))));
end;

procedure TSourceTests.SaysWhetherAllWasRead;
begin
  var Complete: Boolean;
  for var Source in ['a := ''x'';', '', '// a comment at the end', '{ closed }'] do
  begin
    Tokenize(Source, Complete);
    Assert.IsTrue(Complete, Source);
  end;
  for var Source in ['a := ''never closed', 'a { never closed', '(* never closed', 'S := '''''''#13#10'no end', 'a := #;'] do
  begin
    Tokenize(Source, Complete);
    Assert.IsFalse(Complete, Source);
  end;
end;

procedure TSourceTests.AssemblerQuotesAndHighCharCodes;
begin
  var Complete: Boolean;
  // double quotes occur in assembler blocks, and character codes reach beyond the first plane
  for var Source in ['asm CMP AL,"''"' + #13#10 + ' CMP AL,''"'' end; S := ''after'';',
    'if C >= #$10000 then S := ''after'';', 'x := " alone' + #13#10 + 'S := ''after'';'] do
  begin
    var Tokens := Tokenize(Source, Complete);
    Assert.IsTrue(Complete, Source);
    Assert.AreEqual('after', Tokens[High(Tokens) - Ord(Tokens[High(Tokens)].Text = ';')].Text, Source);
  end;
end;

procedure TSourceTests.ReadsEncodings;
begin
  var Text := 'S := ''' + #$E6#$F8#$E5 + ''';';
  Assert.AreEqual(Text, Read(TEncoding.UTF8.GetPreamble + TEncoding.UTF8.GetBytes(Text)), False);
  Assert.AreEqual(Text, Read(TEncoding.UTF8.GetBytes(Text)), False);
  Assert.AreEqual(Text, Read(TEncoding.Unicode.GetPreamble + TEncoding.Unicode.GetBytes(Text)), False);
  var Ansi := TEncoding.ANSI.GetBytes(Text);
  Assert.AreEqual(TEncoding.ANSI.GetString(Ansi), Read(Ansi), False);
  Assert.AreEqual('', Read(nil));
end;

/// FieldByName calls, Fields[] uses and accessors found in the source, as "a/b/c".
function ReadsIn(const ASource: string): string;
begin
  var Counts := CountReads(Tokenize(ASource));
  Result := Format('%d/%d/%d', [Counts.FieldByName, Counts.FieldsIndexed, Counts.Accessors]);
end;

procedure TSourceTests.FieldReadsAreCounted;
begin
  Assert.AreEqual('1/0/1', ReadsIn('S := Q.FieldByName(C.Name.AsName).AsString;'));
  Assert.AreEqual('0/1/1', ReadsIn('N := Q.Fields[0].AsInteger;'));
  // a field held in a variable, any spelling of the case
  Assert.AreEqual('0/0/2', ReadsIn('X := Total.asfloat + Price.ASCURRENCY;'));
  Assert.AreEqual('2/0/2', ReadsIn('A := Q.FieldByName(''a'').AsString; B := Q.FieldByName(''b'').AsDateTime;'));
  // not a call, not in text, not in a comment
  Assert.AreEqual('0/0/0', ReadsIn('FieldByName := 1; S := ''Q.FieldByName(x).AsString''; // Q.Fields[0].AsInteger'));
  Assert.AreEqual('0/0/0', ReadsIn('X := Q.Fields.Count; Y := AsString;'));
end;

procedure TSourceTests.ParametersAreNotFieldReads;
begin
  // ParamByName(...).AsX and Params[...].AsX set a parameter
  Assert.AreEqual('0/0/0', ReadsIn('Q.ParamByName(''a'').AsInteger := 5; Q.Params[1].AsFloat := 2.5;'));
  Assert.AreEqual('0/0/0', ReadsIn('Q.ParamByName(Format(''p%d'', [I])).AsString := X;'));
  Assert.AreEqual('1/0/1', ReadsIn('Q.ParamByName(''a'').Value := 1; S := Q.FieldByName(''b'').AsString;'));
end;

procedure TSourceTests.BinaryFormIsSkipped;
begin
  TFile.WriteAllBytes(FFile, TEncoding.ANSI.GetBytes('TPF0') + TBytes.Create(5, 0, 1));
  var Text, Why: string;
  Assert.IsFalse(TryReadSource(FFile, Text, Why));
  Assert.AreEqual(SkippedBinaryForm, Why);
  Assert.IsFalse(TryReadSource(FFile + '.missing', Text, Why));
  Assert.AreEqual(SkippedUnreadable, Why);
end;

end.
