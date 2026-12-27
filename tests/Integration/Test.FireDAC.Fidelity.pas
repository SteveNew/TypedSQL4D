{*
 * Test.FireDAC.Fidelity
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TFidelityTests — values must arrive and come back unchanged whatever the connection settings.
 *}

unit Test.FireDAC.Fidelity;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql;

type
  [TestFixture]
  TFidelityTests = class
  private
    FConnection: TFDConnection;
    T: TSqlTable;
    procedure UseAnsiRuleOn(const AOptionsOwner: TObject);
    procedure CheckForeignRoundTrip(const AQuery: TFDQuery);
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure ConnectionWithItsOwnMapRules;
    [Test] procedure QueryWithItsOwnMapRules;
    [Test] procedure MemoTypesReadAsUnicode;
    [Test] procedure TrailingBlanksAreKept;
    [Test] procedure LargeIntegersReadBack;
    [Test] procedure RowLimitOnConnectionDoesNotCutMetadata;
    [Test] procedure RelativePathsAreKeyedByTheOpenedFile;
    [Test] procedure DescendingPrimaryKeyIsNotTheRowId;
    [Test] procedure LargeIntegerInDecimalColumnStaysExact;
    [Test] procedure OnlyReadableLengthsAreWritten;
  end;

implementation

uses
  System.IOUtils, System.Variants, Data.DB, FireDAC.Stan.Intf, FireDAC.Stan.Option, FireDAC.DatS,
  TypedSql.FireDAC, Test.Support, Test.FireDAC.Support;

const
  Foreign = #$00E6#$00F8#$00E5' '#$4E2D;

procedure TFidelityTests.Setup;
begin
  TSqlMetadataCache.Clear;
  FConnection := OpenSQLite(':memory:');
  FConnection.ExecSQL('CREATE TABLE T (Id INTEGER PRIMARY KEY, N NVARCHAR(50), V VARCHAR(50), ' +
    'C CLOB, M MEMO, L LONGTEXT, S SMALLINT, I INT, D DECIMAL(20,0), U)');
  T := TSqlTable.Create('T');
end;

procedure TFidelityTests.TearDown;
begin
  FConnection.Free;
end;

procedure TFidelityTests.UseAnsiRuleOn(const AOptionsOwner: TObject);
var
  Options: TFDFormatOptions;
begin
  if AOptionsOwner is TFDQuery then
    Options := TFDQuery(AOptionsOwner).FormatOptions
  else
    Options := TFDConnection(AOptionsOwner).FormatOptions;
  Options.OwnMapRules := True;
  var Rule := Options.MapRules.Add;
  Rule.SourceDataType := dtAnsiString;
  Rule.TargetDataType := dtWideString;
end;

procedure TFidelityTests.CheckForeignRoundTrip(const AQuery: TFDQuery);
begin
  TSqlFireDAC.Apply(AQuery, TSql.InsertInto(T).Value(T.Column('N'), Foreign).Value(T.Column('V'), Foreign));
  AQuery.ExecSQL;
  var Expected := '';
  for var B in TEncoding.UTF8.GetBytes(Foreign) do
    Expected := Expected + IntToHex(B, 2);
  Assert.AreEqual(Expected, VarToStr(FConnection.ExecSQLScalar('SELECT hex(N) FROM T')));
  Assert.AreEqual(Expected, VarToStr(FConnection.ExecSQLScalar('SELECT hex(V) FROM T')));
  TSqlFireDAC.Apply(AQuery, TSql.SelectFrom(T).Where(T.Column('V') = Foreign));
  AQuery.Open;
  Assert.AreEqual(Foreign, AQuery.FieldByName('V').AsString);
end;

procedure TFidelityTests.ConnectionWithItsOwnMapRules;
begin
  UseAnsiRuleOn(FConnection);
  var Query := TFDQuery.Create(nil);
  try
    Query.Connection := FConnection;
    CheckForeignRoundTrip(Query);
  finally
    Query.Free;
  end;
end;

procedure TFidelityTests.QueryWithItsOwnMapRules;
begin
  var Query := TFDQuery.Create(nil);
  try
    Query.Connection := FConnection;
    UseAnsiRuleOn(Query);
    CheckForeignRoundTrip(Query);
  finally
    Query.Free;
  end;
end;

procedure TFidelityTests.MemoTypesReadAsUnicode;
begin
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(T).Value(T.Column('C'), Foreign)
    .Value(T.Column('M'), Foreign).Value(T.Column('L'), Foreign));
  var Query := TSqlFireDAC.Open(FConnection, TSql.SelectFrom(T));
  try
    for var Name in ['C', 'M', 'L'] do
      Assert.AreEqual(Foreign, Query.FieldByName(Name).AsString, Name);
  finally
    Query.Free;
  end;
end;

procedure TFidelityTests.TrailingBlanksAreKept;
begin
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(T).Value(T.Column('N'), 'ab  ')
    .Value(T.Column('U'), 'tab'#9' '));
  Assert.AreEqual(4, Integer(FConnection.ExecSQLScalar('SELECT length(N) FROM T')));
  Assert.AreEqual(5, Integer(FConnection.ExecSQLScalar('SELECT length(U) FROM T')));
  var Query := TSqlFireDAC.Open(FConnection, TSql.SelectFrom(T).Where(T.Column('N') = 'ab  '));
  try
    Assert.AreEqual(1, Query.RecordCount);
    Assert.AreEqual('ab  ', Query.FieldByName('N').AsString);
  finally
    Query.Free;
  end;
  Query := TSqlFireDAC.Open(FConnection, TSql.SelectFrom(T).Where(T.Column('N') = 'ab   '));
  try
    Assert.AreEqual(0, Query.RecordCount);
  finally
    Query.Free;
  end;
end;

procedure TFidelityTests.LargeIntegersReadBack;
begin
  var Key: Int64 := TSqlFireDAC.InsertReturningKey(FConnection, TSql.InsertInto(T)
    .Value(T.Column('Id'), 5000000000).Value(T.Column('I'), High(Int64)).Value(T.Column('S'), 100000));
  var Query := TSqlFireDAC.Open(FConnection, TSql.SelectFrom(T).Where(T.Column('Id') = Key));
  try
    Assert.AreEqual(Int64(5000000000), Query.FieldByName('Id').AsLargeInt);
    Assert.AreEqual(High(Int64), Query.FieldByName('I').AsLargeInt);
    Assert.AreEqual(Int64(100000), Query.FieldByName('S').AsLargeInt);
  finally
    Query.Free;
  end;
end;

procedure TFidelityTests.RowLimitOnConnectionDoesNotCutMetadata;
begin
  FConnection.FetchOptions.RecsMax := 1;
  var Info: TSqlTableInfo;
  Assert.IsTrue(TSqlFireDAC.Metadata(FConnection).TryGetTable('T', Info));
  Assert.AreEqual(10, Integer(Length(Info.Columns)));
end;

procedure TFidelityTests.RelativePathsAreKeyedByTheOpenedFile;
begin
  var Root := TPath.Combine(TPath.GetTempPath, 'typedsql-' + TGUID.NewGuid.ToString);
  var Before := GetCurrentDir;
  var A: TFDConnection := nil;
  var B: TFDConnection := nil;
  try
    ForceDirectories(Root + '\one');
    ForceDirectories(Root + '\two');
    SetCurrentDir(Root + '\one');
    A := OpenSQLite('db.sqlite');
    A.ExecSQL('CREATE TABLE K (Id TEXT PRIMARY KEY)');
    SetCurrentDir(Root + '\two');
    B := OpenSQLite('db.sqlite');
    B.ExecSQL('CREATE TABLE K (Id INTEGER PRIMARY KEY)');
    var K := TSqlTable.Create('K');
    TSqlFireDAC.Execute(B, TSql.InsertInto(K).Value(K.Column('Id'), 1));
    // A still has the file in "one" open
    TSqlFireDAC.Execute(A, TSql.InsertInto(K).Value(K.Column('Id'), 'k1'));
  finally
    B.Free;
    A.Free;
    SetCurrentDir(Before);
    if TDirectory.Exists(Root) then
      TDirectory.Delete(Root, True);
  end;
end;

procedure TFidelityTests.DescendingPrimaryKeyIsNotTheRowId;
begin
  FConnection.ExecSQL('CREATE TABLE Down (Id INTEGER PRIMARY KEY DESC, N TEXT)');
  var Down := TSqlTable.Create('Down');
  var Insert := TSql.InsertInto(Down).Value(Down.Column('N'), 'x');
  var Connection := FConnection;
  CheckRaises(procedure begin TSqlFireDAC.InsertReturningKey(Connection, Insert); end, 'identity');
end;

procedure TFidelityTests.LargeIntegerInDecimalColumnStaysExact;
begin
  var Big: Int64 := 9007199254740993;
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(T).Value(T.Column('D'), Big));
  Assert.AreEqual('9007199254740993', VarToStr(FConnection.ExecSQLScalar('SELECT CAST(D AS TEXT) FROM T')));
end;

procedure TFidelityTests.OnlyReadableLengthsAreWritten;
begin
  // an emoji takes two UTF-16 units, which is how FireDAC counts
  var Emoji := #$D83D#$DE00;
  var Fits := StringOfChar('x', 48) + Emoji;
  var Long := StringOfChar('y', 40000);
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(T).Value(T.Column('N'), Fits)
    .Value(T.Column('V'), StringOfChar('v', 50)).Value(T.Column('C'), Long)
    .Value(T.Column('U'), StringOfChar('u', 32767)));
  var Query := TSqlFireDAC.Open(FConnection, TSql.SelectFrom(T));
  try
    Assert.AreEqual(Fits, Query.FieldByName('N').AsString);
    Assert.AreEqual(40000, Integer(Length(Query.FieldByName('C').AsString)));
    Assert.AreEqual(32767, Integer(Length(Query.FieldByName('U').AsString)));
  finally
    Query.Free;
  end;
  var Connection := FConnection;
  var TooLong: ISqlStatement := TSql.InsertInto(T).Value(T.Column('N'), StringOfChar('x', 49) + Emoji);
  CheckRaises(procedure begin TSqlFireDAC.Execute(Connection, TooLong); end, 'T.N');
  var Untyped: ISqlStatement := TSql.Update(T).SetValue(T.Column('U'), StringOfChar('u', 32768)).AllRows;
  CheckRaises(procedure begin TSqlFireDAC.Execute(Connection, Untyped); end, 'T.U');
  Assert.AreEqual(1, Integer(FConnection.ExecSQLScalar('SELECT COUNT(*) FROM T')));
end;

initialization
  TDUnitX.RegisterTestFixture(TFidelityTests);

end.
