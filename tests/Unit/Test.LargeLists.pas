{*
 * Test.LargeLists
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TLargeListTests — IsIn and NotIn with more than 500 values, as SQL text and parameters.
 *}

unit Test.LargeLists;

interface

uses
  System.SysUtils, System.Variants, Data.DB, DUnitX.TestFramework,
  TypedSql, TypedSql.Statement, TypedSql.Metadata, TypedSql.Dialects, TypedSql.Expressions, Test.Support;

type
  /// Sample metadata of a database that says whether it can unpack lists, and counts the questions.
  TListSupportMetadata = class(TInterfacedObject, ISqlMetadataSource, ISqlListSupport)
  private
    FInner: ISqlMetadataSource;
    FSupported: Boolean;
  public
    Asked: Integer;
    constructor Create(ASupported: Boolean);
    function TryGetTable(const ATableName: string; out AInfo: TSqlTableInfo): Boolean;
    function SupportsJsonLists: Boolean;
  end;

  /// Answers the compatibility level question without a database.
  TLevelRunner = class(TInterfacedObject, ISqlQueryRunner, ISqlDirectQueryRunner)
  private
    FLevel: string;
  public
    Asked: Integer;
    constructor Create(const ALevel: string);
    function OpenQuery(const ASql: string; const AParams: array of Variant): TDataSet;
    function TryFirstValue(const ASql: string; const AParams: array of Variant; out AHasRow: Boolean;
      out AValue: string): Boolean;
  end;

  [TestFixture]
  TLargeListTests = class
  private
    C: TSqlTable;
    function Numbers(ACount: Integer): TArray<Variant>;
    function Ids(ACount: Integer): TSqlCondition;
    function Sql(const ACondition: TSqlCondition; const ADialect: ISqlDialect;
      const AMetadata: ISqlMetadataSource): TSqlStatement;
    function Supported(const ARunner: ISqlQueryRunner; const ADialect: ISqlDialect; const AKey: string): Boolean;
  public
    [Setup] procedure Setup;
    [Test] procedure ThresholdIsMoreThan500;
    [Test] procedure SqlServerUsesOpenJson;
    [Test] procedure PostgreSqlUsesJsonbElements;
    [Test] procedure SQLiteUsesJsonEach;
    [Test] procedure SQLiteSplitsIntoBlocks;
    [Test] procedure NotInJoinsBlocksWithAnd;
    [Test] procedure TextTypeNeverTruncates;
    [Test] procedure CastTypeIsUsed;
    [Test] procedure WithoutMetadataTheValuesDecide;
    [Test] procedure PlainWhenJsonCannotCarryIt;
    [Test] procedure RefusalsStay;
    [Test] procedure OtherParametersKeepTheirOrder;
    [Test] procedure OldLevelKeepsPlainParameters;
    [Test] procedure ShortListsDoNotAsk;
    [Test] procedure BuildersAskTheirMetadata;
    [Test] procedure PastTheLimitNamesTheLevel;
    [Test] procedure ConnectionReadsTheLevel;
    [Test] procedure LevelIsAskedOncePerDatabase;
    [Test] procedure SQLiteNeedsNoQuestion;
  end;

implementation

constructor TListSupportMetadata.Create(ASupported: Boolean);
begin
  inherited Create;
  FInner := SampleMetadata;
  FSupported := ASupported;
end;

function TListSupportMetadata.TryGetTable(const ATableName: string; out AInfo: TSqlTableInfo): Boolean;
begin
  Result := FInner.TryGetTable(ATableName, AInfo);
end;

function TListSupportMetadata.SupportsJsonLists: Boolean;
begin
  Inc(Asked);
  Result := FSupported;
end;

constructor TLevelRunner.Create(const ALevel: string);
begin
  inherited Create;
  FLevel := ALevel;
end;

function TLevelRunner.OpenQuery(const ASql: string; const AParams: array of Variant): TDataSet;
begin
  raise ETypedSqlError.Create('Not expected: ' + ASql);
end;

function TLevelRunner.TryFirstValue(const ASql: string; const AParams: array of Variant;
  out AHasRow: Boolean; out AValue: string): Boolean;
begin
  Assert.IsTrue(Pos('compatibility_level', ASql) > 0, ASql);
  Inc(Asked);
  AHasRow := FLevel <> '';
  AValue := FLevel;
  Result := True;
end;

function TLargeListTests.Supported(const ARunner: ISqlQueryRunner; const ADialect: ISqlDialect;
  const AKey: string): Boolean;
begin
  var Key := AKey;
  var Source: ISqlMetadataSource := TSqlConnectionMetadata.Create(ADialect, ARunner,
    function: string
    begin
      Result := Key;
    end);
  Result := (Source as ISqlListSupport).SupportsJsonLists;
end;

procedure TLargeListTests.OldLevelKeepsPlainParameters;
begin
  var Old: ISqlMetadataSource := TListSupportMetadata.Create(False);
  Assert.AreEqual(501, Integer(Length(Sql(Ids(501), SqlServerDialect, Old).Params)));
  var Current: ISqlMetadataSource := TListSupportMetadata.Create(True);
  Assert.AreEqual(1, Integer(Length(Sql(Ids(501), SqlServerDialect, Current).Params)));
end;

procedure TLargeListTests.ShortListsDoNotAsk;
begin
  var Counting := TListSupportMetadata.Create(True);
  var Source: ISqlMetadataSource := Counting;
  Sql(Ids(500), SqlServerDialect, Source);
  Assert.AreEqual(0, Counting.Asked);
end;

procedure TLargeListTests.BuildersAskTheirMetadata;
begin
  var Old: ISqlMetadataSource := TListSupportMetadata.Create(False);
  var Statement := TSql.SelectFrom(C).Where(Ids(501)).Build(SqlServerDialect, Old);
  Assert.AreEqual(501, Integer(Length(Statement.Params)));
end;

procedure TLargeListTests.PastTheLimitNamesTheLevel;
begin
  var Old: ISqlMetadataSource := TListSupportMetadata.Create(False);
  // the condition is made inside: Delphi 11's compiler fails on a managed record captured by a closure
  CheckRaises(procedure begin Sql(Ids(2099), SqlServerDialect, Old); end, '2098');
  CheckRaises(procedure begin Sql(Ids(2099), SqlServerDialect, Old); end, 'compatibility level is below 130');
end;

procedure TLargeListTests.ConnectionReadsTheLevel;
begin
  Assert.IsFalse(Supported(TLevelRunner.Create('120'), SqlServerDialect, ''));
  Assert.IsTrue(Supported(TLevelRunner.Create('130'), SqlServerDialect, ''));
  Assert.IsTrue(Supported(TLevelRunner.Create('160'), SqlServerDialect, ''));
  Assert.IsFalse(Supported(TLevelRunner.Create(''), SqlServerDialect, ''));
end;

procedure TLargeListTests.LevelIsAskedOncePerDatabase;
begin
  TSqlMetadataCache.Clear;
  var Counting := TLevelRunner.Create('160');
  var Runner: ISqlQueryRunner := Counting;
  Supported(Runner, SqlServerDialect, 'levels|one');
  Supported(Runner, SqlServerDialect, 'levels|one');
  Assert.AreEqual(1, Counting.Asked);
  Supported(Runner, SqlServerDialect, 'levels|two');
  Assert.AreEqual(2, Counting.Asked);
  TSqlMetadataCache.Clear;
  Supported(Runner, SqlServerDialect, 'levels|one');
  Assert.AreEqual(3, Counting.Asked);
  Supported(Runner, SqlServerDialect, '');
  Supported(Runner, SqlServerDialect, '');
  Assert.AreEqual(5, Counting.Asked);
end;

procedure TLargeListTests.SQLiteNeedsNoQuestion;
begin
  var Counting := TLevelRunner.Create('');
  var Runner: ISqlQueryRunner := Counting;
  Assert.IsTrue(Supported(Runner, SQLiteDialect, ''));
  Assert.AreEqual(0, Counting.Asked);
end;

procedure TLargeListTests.Setup;
begin
  C := TSqlTable.Create('Customer', 'c');
end;

function TLargeListTests.Numbers(ACount: Integer): TArray<Variant>;
begin
  SetLength(Result, ACount);
  for var I := 0 to ACount - 1 do
    Result[I] := I + 1;
end;

function TLargeListTests.Ids(ACount: Integer): TSqlCondition;
begin
  Result := C.Column('Id').IsIn(Numbers(ACount));
end;

function TLargeListTests.Sql(const ACondition: TSqlCondition; const ADialect: ISqlDialect;
  const AMetadata: ISqlMetadataSource): TSqlStatement;
begin
  Result := Render(ACondition, ADialect, AMetadata, [C]);
end;

procedure TLargeListTests.ThresholdIsMoreThan500;
begin
  var Dialects: TArray<ISqlDialect> := [SqlServerDialect, SQLiteDialect, PostgreSQLDialect];
  for var Dialect in Dialects do
  begin
    var Short := Sql(Ids(500), Dialect, SampleMetadata);
    Assert.AreEqual(500, Integer(Length(Short.Params)));
    Assert.IsTrue(Short.Text.StartsWith('c.Id IN (:p1, :p2, :p3') or Short.Text.StartsWith('c."Id" IN (:p1, :p2, :p3'),
      Short.Text);
    Assert.AreEqual(1, Integer(Length(Sql(Ids(501), Dialect, SampleMetadata).Params)));
  end;
end;

procedure TLargeListTests.SqlServerUsesOpenJson;
begin
  var S := Sql(Ids(501), SqlServerDialect, SampleMetadata);
  Assert.AreEqual('c.Id IN (SELECT v FROM OPENJSON(:p1) WITH (v int ''$''))', S.Text, False);
  Assert.AreEqual('p1', S.Params[0].Name);
  Assert.IsTrue(S.Params[0].DataType = ftWideMemo);
  Assert.AreEqual(0, S.Params[0].Size);
  Assert.IsTrue(VarToStr(S.Params[0].Value).StartsWith('[1,2,3,'));
  Assert.IsTrue(VarToStr(S.Params[0].Value).EndsWith(',501]'));
end;

procedure TLargeListTests.PostgreSqlUsesJsonbElements;
begin
  var S := Sql(Ids(501), PostgreSQLDialect, SampleMetadata);
  // the column keeps the exact name the metadata gives, which PostgreSQL needs quoted
  Assert.AreEqual('c."Id" IN (SELECT v::integer FROM jsonb_array_elements_text(CAST(:p1 AS jsonb)) AS j(v))',
    S.Text, False);
  Assert.IsTrue(S.Params[0].DataType = ftWideMemo);
  Assert.IsTrue(VarToStr(S.Params[0].Value).StartsWith('[1,2,3,'));
  // no block splitting: one array holds the whole list
  Assert.AreEqual(1, Integer(Length(Sql(Ids(2500), PostgreSQLDialect, SampleMetadata).Params)));
end;

procedure TLargeListTests.SQLiteUsesJsonEach;
begin
  var S := Sql(Ids(501), SQLiteDialect, SampleMetadata);
  Assert.AreEqual('c.Id IN (SELECT value FROM json_each(:p1))', S.Text, False);
  Assert.IsTrue(S.Params[0].DataType = ftWideMemo);
end;

procedure TLargeListTests.SQLiteSplitsIntoBlocks;
begin
  var S := Sql(Ids(2001), SQLiteDialect, SampleMetadata);
  Assert.AreEqual('(c.Id IN (SELECT value FROM json_each(:p1)) OR c.Id IN (SELECT value FROM json_each(:p2)) ' +
    'OR c.Id IN (SELECT value FROM json_each(:p3)))', S.Text, False);
  Assert.IsTrue(VarToStr(S.Params[1].Value).StartsWith('[1001,'));
  Assert.AreEqual('[2001]', VarToStr(S.Params[2].Value));
end;

procedure TLargeListTests.NotInJoinsBlocksWithAnd;
begin
  var S := Sql(C.Column('Id').NotIn(Numbers(1001)), SQLiteDialect, SampleMetadata);
  Assert.AreEqual('(c.Id NOT IN (SELECT value FROM json_each(:p1)) AND ' +
    'c.Id NOT IN (SELECT value FROM json_each(:p2)))', S.Text, False);
  var Server := Sql(C.Column('Id').NotIn(Numbers(1001)), SqlServerDialect, SampleMetadata);
  Assert.AreEqual('c.Id NOT IN (SELECT v FROM OPENJSON(:p1) WITH (v int ''$''))', Server.Text, False);
end;

procedure TLargeListTests.TextTypeNeverTruncates;
begin
  var List: TArray<Variant>;
  SetLength(List, 501);
  for var I := 0 to 500 do
    List[I] := 'x';
  List[7] := StringOfChar('y', 45);
  var S := Sql(C.Column('City').IsIn(List), SqlServerDialect, SampleMetadata);
  Assert.AreEqual('c.City IN (SELECT v FROM OPENJSON(:p1) WITH (v varchar(45) ''$''))', S.Text, False);
end;

procedure TLargeListTests.CastTypeIsUsed;
begin
  var Source := TSqlMemoryMetadata.Create;
  var Metadata: ISqlMetadataSource := Source;
  var Info := Default(TSqlTableInfo);
  Info.Name := 'Customer';
  var Column := Col('Changed', ftDateTime);
  Column.CastType := 'datetime';
  Info.Columns := [Column];
  Source.Add(Info);
  var List: TArray<Variant>;
  SetLength(List, 501);
  for var I := 0 to 500 do
    List[I] := VarFromDateTime(46000 + I);
  var S := Sql(C.Column('Changed').IsIn(List), SqlServerDialect, Metadata);
  Assert.AreEqual('c.Changed IN (SELECT v FROM OPENJSON(:p1) WITH (v datetime ''$''))', S.Text, False);
end;

procedure TLargeListTests.WithoutMetadataTheValuesDecide;
begin
  var S := Sql(Ids(501), SqlServerDialect, nil);
  Assert.AreEqual('c.Id IN (SELECT v FROM OPENJSON(:p1) WITH (v int ''$''))', S.Text, False);
  var Mixed := Numbers(501);
  Mixed[3] := 'three';
  Assert.AreEqual(501, Integer(Length(Sql(C.Column('Id').IsIn(Mixed), SqlServerDialect, nil).Params)));
end;

procedure TLargeListTests.PlainWhenJsonCannotCarryIt;
begin
  var Guids: TArray<TGUID>;
  SetLength(Guids, 501);
  for var I := 0 to 500 do
    Guids[I] := TGUID.NewGuid;
  var Lite := Sql(C.Column('Uid').IsInGuids(Guids), SQLiteDialect, SampleMetadata);
  Assert.AreEqual(501, Integer(Length(Lite.Params)));
  Assert.IsTrue(Lite.Text.StartsWith('c.Uid IN (:p1, :p2'), Lite.Text);
  var Server := Sql(C.Column('Uid').IsInGuids(Guids), SqlServerDialect, SampleMetadata);
  Assert.AreEqual('c.Uid IN (SELECT v FROM OPENJSON(:p1) WITH (v uniqueidentifier ''$''))', Server.Text, False);
end;

procedure TLargeListTests.RefusalsStay;
begin
  var WithNull := Numbers(501);
  WithNull[400] := Null;
  CheckRaises(procedure begin C.Column('Id').IsIn(WithNull); end, 'contains Null');
  var TooLarge := Numbers(501);
  TooLarge[400] := Int64(5000000000);
  var Metadata := SampleMetadata;
  CheckRaises(procedure begin Sql(C.Column('Id').IsIn(TooLarge), SqlServerDialect, Metadata); end, 'cannot be used for column');
end;

procedure TLargeListTests.OtherParametersKeepTheirOrder;
begin
  var S := Sql((C.Column('City') = 'a') and Ids(501) and (C.Column('Name') = 'b'), SqlServerDialect,
    SampleMetadata);
  Assert.AreEqual('c.City = :p1 AND c.Id IN (SELECT v FROM OPENJSON(:p2) WITH (v int ''$'')) ' +
    'AND c.Name = :p3', S.Text, False);
  Assert.AreEqual('''b''', S.Params[2].ValueText, False);
end;

end.
