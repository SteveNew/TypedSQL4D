{*
 * Test.FireDAC.LargeLists
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TFireDACLargeListTests — long IsIn lists return the same SQLite rows as one parameter per value.
 *}

unit Test.FireDAC.LargeLists;

interface

uses
  System.SysUtils, System.Variants, System.Diagnostics, Data.DB, FireDAC.Comp.Client, DUnitX.TestFramework,
  TypedSql, TypedSql.Expressions, Test.FireDAC.Support;

type
  TPadding = reference to function(AIndex: Integer): Variant;

  [TestFixture]
  TFireDACLargeListTests = class
  private
    FConnection: TFDConnection;
    C: TCustomer;
    function Padded(const AWanted: array of Variant; const APadding: TPadding): TArray<Variant>;
    function Ids(const ACondition: TSqlCondition): string;
    procedure Read(AQuery: TFDQuery; out AIds: string);
    function ParamCount(const ACondition: TSqlCondition): Integer;
    procedure SameRows(const AField: TSqlField; const AWanted: array of Variant; const APadding: TPadding;
      const AExpected: string; AAsJson: Boolean = True);
    function Numbers(const AWanted: array of Variant): TArray<Variant>;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure Integers;
    [Test] procedure Texts;
    [Test] procedure FixedText;
    [Test] procedure DatesAndDateTimes;
    [Test] procedure Booleans;
    [Test] procedure DecimalColumns;
    [Test] procedure GuidsStayParameters;
    [Test] procedure ExpressionsWithoutAColumn;
    [Test] procedure NotInReturnsTheOthers;
    [Test] procedure TwentyThousandValues;
    [Test] procedure ReusedQuery;
  end;

implementation

uses
  TypedSql.FireDAC;

const
  Smile = #$D83D#$DE00;
  AGuid = '{11111111-2222-3333-4444-555555555555}';

function Whole(AIndex: Integer): Variant;
begin
  Result := 1000000 + AIndex;
end;

function Word_(AIndex: Integer): Variant;
begin
  Result := 'zz' + IntToStr(AIndex);
end;

function Past(AIndex: Integer): Variant;
begin
  Result := VarFromDateTime(EncodeDate(1900, 1, 1) + AIndex);
end;

procedure TFireDACLargeListTests.Setup;
begin
  TSqlMetadataCache.Clear;
  FConnection := MemoryDatabase;
  C := TSqlTables.Get<TCustomer>('c');
  var T := TSqlTables.Get<TCustomer>;
  var Names: TArray<string> := ['Anne', 'Anne ', '', 'æøå', Smile, 'a"b\c', 'line' + #10 + 'break', 'O''Hara'];
  for var I := 0 to High(Names) do
    TSqlFireDAC.Execute(FConnection, TSql.InsertInto(T.Table).Value(T.Id, I + 1).Value(T.Name, Names[I]));
  var Midnight: TDateTime := EncodeDate(2026, 2, 1);
  var Exact: TDateTime := EncodeDate(2026, 1, 10) + EncodeTime(8, 30, 15, 7);
  var Born: TDate := EncodeDate(1980, 5, 17);
  TSqlFireDAC.Execute(FConnection, TSql.Update(T.Table).SetValue(T.Created, Midnight).SetValue(T.Born, Born)
    .SetValue(T.Active, True).SetValue(T.Code, 'AB').SetValue(T.Total, 5).SetValue(T.Uid, TGUID.Create(AGuid))
    .Where(T.Id = 1));
  TSqlFireDAC.Execute(FConnection, TSql.Update(T.Table).SetValue(T.Created, Exact).SetValue(T.Active, False)
    .SetValue(T.Total, 0.1).Where(T.Id = 2));
end;

procedure TFireDACLargeListTests.TearDown;
begin
  FConnection.Free;
end;

function TFireDACLargeListTests.Padded(const AWanted: array of Variant; const APadding: TPadding): TArray<Variant>;
begin
  SetLength(Result, Length(AWanted) + 501);
  for var I := 0 to High(AWanted) do
    Result[I] := AWanted[I];
  for var I := 0 to 500 do
    Result[Length(AWanted) + I] := APadding(I);
end;

function TFireDACLargeListTests.Numbers(const AWanted: array of Variant): TArray<Variant>;
begin
  Result := Padded(AWanted, Whole);
end;

procedure TFireDACLargeListTests.Read(AQuery: TFDQuery; out AIds: string);
begin
  AIds := '';
  AQuery.Open;
  while not AQuery.Eof do
  begin
    AIds := AIds + AQuery.FieldByName('Id').AsString + ';';
    AQuery.Next;
  end;
end;

function TFireDACLargeListTests.Ids(const ACondition: TSqlCondition): string;
begin
  var Query := TSqlFireDAC.Open(FConnection, TSql.Select([C.Id]).From(C.Table).Where(ACondition).OrderBy(C.Id));
  try
    Read(Query, Result);
  finally
    Query.Free;
  end;
end;

function TFireDACLargeListTests.ParamCount(const ACondition: TSqlCondition): Integer;
begin
  Result := Length(TSql.SelectFrom(C.Table).Where(ACondition)
    .Build(SQLiteDialect, TSqlFireDAC.Metadata(FConnection)).Params);
end;

procedure TFireDACLargeListTests.SameRows(const AField: TSqlField; const AWanted: array of Variant;
  const APadding: TPadding; const AExpected: string; AAsJson: Boolean);
begin
  var Each: TSqlCondition;
  for var Value in AWanted do
    Each := Each or (AField = Value);
  Assert.AreEqual(AExpected, Ids(Each), 'one parameter per value');
  var List := Padded(AWanted, APadding);
  Assert.AreEqual(AExpected, Ids(AField.IsIn(List)), 'long list');
  if AAsJson then
    Assert.AreEqual(1, ParamCount(AField.IsIn(List)), 'sent as JSON')
  else
    Assert.AreEqual(Integer(Length(List)), ParamCount(AField.IsIn(List)), 'sent as parameters');
end;

procedure TFireDACLargeListTests.Integers;
begin
  SameRows(C.Id.Field, [1, 3], Whole, '1;3;');
end;

procedure TFireDACLargeListTests.Texts;
begin
  SameRows(C.Name.Field, ['Anne '], Word_, '2;');
  SameRows(C.Name.Field, [''], Word_, '3;');
  SameRows(C.Name.Field, ['æøå', Smile], Word_, '4;5;');
  SameRows(C.Name.Field, ['a"b\c', 'line' + #10 + 'break', 'O''Hara'], Word_, '6;7;8;');
  SameRows(C.Name.Field, ['Anne'], Word_, '1;');
end;

procedure TFireDACLargeListTests.FixedText;
begin
  SameRows(C.Code.Field, ['AB'], Word_, '1;');
end;

procedure TFireDACLargeListTests.DatesAndDateTimes;
begin
  var Midnight: TDateTime := EncodeDate(2026, 2, 1);
  var Exact: TDateTime := EncodeDate(2026, 1, 10) + EncodeTime(8, 30, 15, 7);
  SameRows(C.Created.Field, [VarFromDateTime(Midnight)], Past, '1;');
  SameRows(C.Created.Field, [VarFromDateTime(Exact)], Past, '2;');
  SameRows(C.Born.Field, [VarFromDateTime(EncodeDate(1980, 5, 17))], Past, '1;');
end;

procedure TFireDACLargeListTests.Booleans;
begin
  SameRows(C.Active.Field, [True],
    function(AIndex: Integer): Variant
    begin
      Result := True;
    end, '1;');
end;

procedure TFireDACLargeListTests.DecimalColumns;
begin
  // whole numbers travel as JSON, fractions as binary parameters
  SameRows(C.Total.Field, [5], Whole, '1;');
  var Small: Double := 0.1;
  SameRows(C.Total.Field, [Small],
    function(AIndex: Integer): Variant
    begin
      var Value: Double := 1000.5 + AIndex;
      Result := Value;
    end, '2;', False);
end;

procedure TFireDACLargeListTests.GuidsStayParameters;
begin
  var Guids: TArray<TGUID>;
  SetLength(Guids, 502);
  Guids[0] := TGUID.Create(AGuid);
  for var I := 1 to High(Guids) do
    Guids[I] := TGUID.NewGuid;
  Assert.AreEqual('1;', Ids(C.Uid.IsIn(Guids)));
  Assert.AreEqual(502, ParamCount(C.Uid.IsIn(Guids)));
end;

procedure TFireDACLargeListTests.ExpressionsWithoutAColumn;
begin
  SameRows(TSql.Raw('length(c.Name)', []), [3, 5], Whole, '2;4;6;');
end;

procedure TFireDACLargeListTests.NotInReturnsTheOthers;
begin
  Assert.AreEqual('2;4;5;6;7;8;', Ids(C.Id.Field.NotIn(Numbers([1, 3]))));
end;

procedure TFireDACLargeListTests.TwentyThousandValues;
begin
  FConnection.ExecSQL('WITH RECURSIVE n(i) AS (SELECT 100 UNION ALL SELECT i + 1 FROM n WHERE i < 30099) ' +
    'INSERT INTO Customer (Id, Name) SELECT i, ''x'' FROM n');
  var List: TArray<Integer>;
  SetLength(List, 20000);
  for var I := 0 to High(List) do
    List[I] := 100 + I;
  var Watch := TStopwatch.StartNew;
  var Query := TSqlFireDAC.Open(FConnection,
    TSql.Select([TSql.CountAll.Named('Total')]).From(C.Table).Where(C.Id.IsIn(List)));
  try
    Assert.AreEqual(20000, Query.Fields[0].AsInteger);
  finally
    Query.Free;
  end;
  Assert.IsTrue(Watch.ElapsedMilliseconds < 5000, Format('took %d ms', [Watch.ElapsedMilliseconds]));
end;

procedure TFireDACLargeListTests.ReusedQuery;
begin
  var Query := TFDQuery.Create(nil);
  try
    Query.Connection := FConnection;
    var Lists: TArray<TArray<Variant>> := [Numbers([1, 3]), Numbers([2, 4]), [5], Numbers([1, 3])];
    var Expected: TArray<string> := ['1;3;', '2;4;', '5;', '1;3;'];
    for var I := 0 to High(Lists) do
    begin
      TSqlFireDAC.Apply(Query, TSql.Select([C.Id]).From(C.Table).Where(C.Id.Field.IsIn(Lists[I])).OrderBy(C.Id));
      var Found: string;
      Read(Query, Found);
      Assert.AreEqual(Expected[I], Found, Format('step %d', [I]));
    end;
  finally
    Query.Free;
  end;
end;

end.
