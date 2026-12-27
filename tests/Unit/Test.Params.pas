{*
 * Test.Params
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TParamTests — TSql.Param<T>, the typed placeholders of prepared statements, in inserts, updates and conditions.
 *}

unit Test.Params;

interface

uses
  System.SysUtils, System.Variants, Data.DB, DUnitX.TestFramework, TypedSql, TypedSql.Expressions, TypedSql.Dialects,
  TypedSql.Metadata, TypedSql.Statement, Test.Support;

type
  [Table('Customer')]
  TParamCustomer = record
    Table: TSqlTable;
    Id: TSqlColumn<Integer>;
    Name: TSqlColumn<string>;
    City: TSqlColumn<string>;
    [Column('created_at')] Created: TSqlColumn<TDateTime>;
  end;

  [Table('Everything')]
  TParamEverything = record
    Table: TSqlTable;
    AnInteger: TSqlColumn<Integer>;
    AnInt64: TSqlColumn<Int64>;
    AString: TSqlColumn<string>;
    ABoolean: TSqlColumn<Boolean>;
    ADouble: TSqlColumn<Double>;
    ACurrency: TSqlColumn<Currency>;
    ADateTime: TSqlColumn<TDateTime>;
    ADate: TSqlColumn<TDate>;
    ATime: TSqlColumn<TTime>;
    AGuid: TSqlColumn<TGUID>;
  end;

  [Table('Stamps')]
  TParamStamps = record
    Table: TSqlTable;
    A: TSqlColumn<TDateTime>;
    B: TSqlColumn<TDateTime>;
    C: TSqlColumn<TDateTime>;
  end;

  [TestFixture]
  TParamTests = class
  private
    T: TParamCustomer;
    /// The same statement written with values and with placeholders must type its parameters alike.
    procedure SameKind(const AWithValues, AWithParams: ISqlStatement; const ADialect: ISqlDialect;
      const AMetadata: ISqlMetadataSource = nil);
  public
    [Setup] procedure Setup;
    [Test] procedure InsertWithParams;
    [Test] procedure UpdateWithParams;
    [Test] procedure SelectAndDeleteWithParams;
    [Test] procedure OneParamUsedTwice;
    [Test] procedure EveryTypeIsTypedLikeAValue;
    [Test] procedure DateTimeColumnsGetTheirCastAndNoClockRounding;
    [Test] procedure WithoutMetadataTypeComesFromT;
    [Test] procedure OnlyParamsAreAllowedAsAnExpressionInAnInsert;
    [Test] procedure UnsupportedTypeRaises;
    [Test] procedure DebugTextShowsNotSet;
  end;

implementation

procedure TParamTests.Setup;
begin
  T := TSqlTables.Get<TParamCustomer>('c');
end;

procedure TParamTests.SameKind(const AWithValues, AWithParams: ISqlStatement; const ADialect: ISqlDialect;
  const AMetadata: ISqlMetadataSource);
begin
  var Values := AWithValues.Build(ADialect, AMetadata);
  var Params := AWithParams.Build(ADialect, AMetadata);
  Assert.AreEqual(Values.Text, Params.Text, False);
  Assert.AreEqual(Integer(Length(Values.Params)), Integer(Length(Params.Params)));
  for var I := 0 to High(Values.Params) do
  begin
    Assert.AreEqual(Ord(Values.Params[I].DataType), Ord(Params.Params[I].DataType), 'type of ' + Values.Params[I].Name);
    Assert.AreEqual(Values.Params[I].Size, Params.Params[I].Size, 'size of ' + Values.Params[I].Name);
    Assert.AreEqual(Values.Params[I].Precision, Params.Params[I].Precision, 'precision of ' + Values.Params[I].Name);
    Assert.AreEqual(Values.Params[I].Scale, Params.Params[I].Scale, 'scale of ' + Values.Params[I].Name);
    Assert.IsTrue(VarIsNull(Params.Params[I].Value), 'a placeholder starts without a value');
  end;
end;

procedure TParamTests.InsertWithParams;
begin
  var Name := TSql.Param<string>;
  var City := TSql.Param<string>;
  for var Dialect in [SqlServerDialect, SQLiteDialect] do
  begin
    var Statement := TSql.InsertInto(T.Table).Value(T.Name, Name).Value(T.City, City).Build(Dialect, SampleMetadata);
    Assert.AreEqual('INSERT INTO Customer (Name, City) VALUES (:p1, :p2)', Statement.Text, False);
    Assert.AreEqual(':p1 ftWideString size=50 value=NULL|:p2 ftString size=30 value=NULL', Params(Statement), False);
    Assert.AreEqual(2, Integer(Length(Statement.Placeholders)));
    var NameId, CityId: Integer;
    Assert.IsTrue(SqlPlaceholderId(Name.Field, NameId));
    Assert.IsTrue(SqlPlaceholderId(City.Field, CityId));
    Assert.AreNotEqual(NameId, CityId);
    Assert.AreEqual(NameId, Statement.Placeholders[0].Id);
    Assert.AreEqual(0, Statement.Placeholders[0].ParamIndex);
    Assert.IsTrue(Statement.Placeholders[0].Nullable);
    Assert.AreEqual(CityId, Statement.Placeholders[1].Id);
    Assert.AreEqual(1, Statement.Placeholders[1].ParamIndex);
  end;
end;

procedure TParamTests.UpdateWithParams;
begin
  var City := TSql.Param<string>;
  var Key := TSql.Param<Integer>;
  var Statement := TSql.Update(T.Table).SetValue(T.City, City).Where(T.Id = Key).Build(SqlServerDialect);
  Assert.AreEqual('UPDATE Customer SET City = :p1 WHERE Id = :p2', Statement.Text, False);
  Assert.AreEqual(2, Integer(Length(Statement.Placeholders)));
  Assert.IsTrue(Statement.Placeholders[0].Nullable, 'an assignment may store NULL');
  Assert.IsFalse(Statement.Placeholders[1].Nullable, 'a comparison with NULL matches nothing');
end;

procedure TParamTests.SelectAndDeleteWithParams;
begin
  var Key := TSql.Param<Integer>;
  var Name := TSql.Param<string>;
  var Select := TSql.SelectFrom(T.Table).Where((T.Id = Key) and (Name <> T.Name)).Build(SqlServerDialect);
  Assert.AreEqual('SELECT c.* FROM Customer c WHERE c.Id = :p1 AND :p2 <> c.Name', Select.Text, False);
  Assert.AreEqual(2, Integer(Length(Select.Placeholders)));
  var Delete := TSql.DeleteFrom(T.Table).Where(T.Id = Key).Build(SQLiteDialect);
  Assert.AreEqual('DELETE FROM Customer WHERE Id = :p1', Delete.Text, False);
  Assert.AreEqual(1, Integer(Length(Delete.Placeholders)));
end;

procedure TParamTests.OneParamUsedTwice;
begin
  var Key := TSql.Param<Integer>;
  var Statement := TSql.SelectFrom(T.Table).Where((T.Id = Key) or (T.Id > Key)).Build(SqlServerDialect);
  Assert.AreEqual('SELECT c.* FROM Customer c WHERE (c.Id = :p1 OR c.Id > :p2)', Statement.Text, False);
  Assert.AreEqual(2, Integer(Length(Statement.Params)));
  Assert.AreEqual(2, Integer(Length(Statement.Placeholders)));
  Assert.AreEqual(Statement.Placeholders[0].Id, Statement.Placeholders[1].Id);
  Assert.AreEqual(0, Statement.Placeholders[0].ParamIndex);
  Assert.AreEqual(1, Statement.Placeholders[1].ParamIndex);
end;

procedure TParamTests.EveryTypeIsTypedLikeAValue;
begin
  var E := TSqlTables.Get<TParamEverything>('e');
  var Moment := EncodeDate(2026, 1, 15) + EncodeTime(8, 30, 15, 127);
  var Guid := StringToGUID('{6F9619FF-8B86-D011-B42D-00C04FC964FF}');
  for var Dialect in [SqlServerDialect, SQLiteDialect] do
    SameKind(
      TSql.InsertInto(E.Table).Value(E.AnInteger, 1).Value(E.AnInt64, Int64(5000000000)).Value(E.AString, 'x')
        .Value(E.ABoolean, True).Value(E.ADouble, 1.5).Value(E.ACurrency, Currency(1.5)).Value(E.ADateTime, Moment)
        .Value(E.ADate, Trunc(Moment)).Value(E.ATime, Frac(Moment)).Value(E.AGuid, Guid),
      TSql.InsertInto(E.Table).Value(E.AnInteger, TSql.Param<Integer>).Value(E.AnInt64, TSql.Param<Int64>)
        .Value(E.AString, TSql.Param<string>).Value(E.ABoolean, TSql.Param<Boolean>)
        .Value(E.ADouble, TSql.Param<Double>).Value(E.ACurrency, TSql.Param<Currency>)
        .Value(E.ADateTime, TSql.Param<TDateTime>).Value(E.ADate, TSql.Param<TDate>)
        .Value(E.ATime, TSql.Param<TTime>).Value(E.AGuid, TSql.Param<TGUID>),
      Dialect);
end;

procedure TParamTests.DateTimeColumnsGetTheirCastAndNoClockRounding;
begin
  var Info := Default(TSqlTableInfo);
  Info.Name := 'Stamps';
  Info.Columns := [SqlServerColumnInfo('A', 'datetime', 8, 23, 3), SqlServerColumnInfo('B', 'smalldatetime', 4, 16, 0),
    SqlServerColumnInfo('C', 'datetime2', 7, 23, 3)];
  var Source := TSqlMemoryMetadata.Create;
  var Metadata: ISqlMetadataSource := Source;
  Source.Add(Info);
  var S := TSqlTables.Get<TParamStamps>('s');
  var Moment := EncodeDate(2026, 1, 15) + EncodeTime(8, 30, 15, 127);
  var P := TSql.Param<TDateTime>;
  SameKind(
    TSql.SelectFrom(S.Table).Where((S.A = Moment) and (S.B = Moment) and (S.C = Moment)),
    TSql.SelectFrom(S.Table).Where((S.A = P) and (S.B = P) and (S.C = P)),
    SqlServerDialect, Metadata);
  Assert.IsFalse(TSql.SelectFrom(S.Table).Where(S.A = P).AsSql(SqlServerDialect, Metadata).Contains('SYSUTCDATETIME'),
    'a placeholder is a parameter, not the server clock');
  // the server clock itself still rounds
  Assert.IsTrue(TSql.SelectFrom(S.Table).Where(S.A <= TSql.UtcNow).AsSql(SqlServerDialect, Metadata)
    .Contains('CAST(SYSUTCDATETIME() AS datetime)'));
  // an assignment from a placeholder
  SameKind(TSql.Update(S.Table).SetValue(S.B, Moment).AllRows, TSql.Update(S.Table).SetValue(S.B, P).AllRows,
    SqlServerDialect, Metadata);
end;

procedure TParamTests.WithoutMetadataTypeComesFromT;
begin
  var Key := TSql.Param<Integer>;
  var Statement := TSql.SelectFrom(T.Table).Where(T.Id = Key).Build(SQLiteDialect);
  Assert.AreEqual(Ord(ftInteger), Ord(Statement.Params[0].DataType));
  Assert.IsTrue(VarIsNull(Statement.Params[0].Value));
  var Text := TSql.SelectFrom(T.Table).Where(T.Name = TSql.Param<string>).Build(SQLiteDialect);
  Assert.AreEqual(Ord(ftWideString), Ord(Text.Params[0].DataType));
end;

procedure TParamTests.OnlyParamsAreAllowedAsAnExpressionInAnInsert;
begin
  CheckRaises(procedure begin TSql.InsertInto(T.Table).Value(T.Name, T.City); end, 'no row');
  var Statement := TSql.InsertInto(T.Table).Value(T.Name, TSql.Param<string>).Build(SQLiteDialect);
  Assert.AreEqual('INSERT INTO Customer (Name) VALUES (:p1)', Statement.Text, False);
end;

procedure TParamTests.UnsupportedTypeRaises;
begin
  CheckRaises(procedure begin TSql.Param<TSqlDecimal>; end, 'Integer');
  CheckRaises(procedure begin TSql.Param<Single>; end, 'Integer');
end;

procedure TParamTests.DebugTextShowsNotSet;
begin
  var Statement := TSql.InsertInto(T.Table).Value(T.Name, TSql.Param<string>).Value(T.Id, 7).Build(SQLiteDialect);
  Assert.IsTrue(Statement.DebugText.Contains(' value=<not set>'));
  Assert.AreEqual(1, Integer(Length(Statement.DebugText.Split([' value=<not set>'])) - 1));
end;

initialization
  TDUnitX.RegisterTestFixture(TParamTests);

end.
