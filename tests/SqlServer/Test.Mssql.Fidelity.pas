{*
 * Test.Mssql.Fidelity
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TMssqlFidelityTests — triggers, session settings, rounding and name resolution, on both drivers.
 *}

unit Test.Mssql.Fidelity;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, Data.Win.ADODB, DUnitX.TestFramework, TypedSql,
  Test.Mssql.Support, Test.FireDAC.Monitor;

type
  [TestFixture]
  TMssqlFidelityTests = class
  private
    FFireDAC: TFDConnection;
    FAdo: TADOConnection;
    C: TCustomer;
    function Scalar(const ASql: string): string;
    function FireCount(const ABuilder: ISqlStatement): Integer;
    function AdoCount(const ABuilder: ISqlStatement): Integer;
    procedure BothFind(const AFilter: TSqlCondition; AExpected: Integer; const AWhat: string);
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure TriggerResultSetsAreSkipped;
    [Test] procedure FailedExecuteLeavesNoCountOff;
    [Test] procedure SmallDateTimeComparisonsAreExact;
    [Test] procedure ATimeOnADateValueIsIgnored;
    [Test] procedure DateTimeRangesKeepStoredValuesRoundTripping;
    [Test] procedure SynonymsAndThreePartNamesHaveMetadata;
    [Test] procedure DoublesRoundTheSameOnBothDrivers;
    [Test] procedure RealColumnsMatchWhatWasWritten;
    [Test] procedure MetadataFollowsTheCurrentDatabase;
    [Test] procedure CurrentDatabaseNeedsNoQuery;
  end;

implementation

uses
  System.Variants, Data.DB, TypedSql.Dialects, TypedSql.FireDAC, TypedSql.ADO;

procedure TMssqlFidelityTests.Setup;
begin
  RecreateSchema;
  FFireDAC := OpenFireDAC;
  FAdo := OpenADO;
  C := TSqlTables.Get<TCustomer>;
end;

procedure TMssqlFidelityTests.TearDown;
begin
  FAdo.Free;
  FFireDAC.Free;
end;

function TMssqlFidelityTests.Scalar(const ASql: string): string;
begin
  Result := VarToStrDef(FFireDAC.ExecSQLScalar(ASql), '<null>');
end;

function TMssqlFidelityTests.FireCount(const ABuilder: ISqlStatement): Integer;
begin
  var Query := TSqlFireDAC.Open(FFireDAC, ABuilder);
  try
    Result := Query.Fields[0].AsInteger;
  finally
    Query.Free;
  end;
end;

function TMssqlFidelityTests.AdoCount(const ABuilder: ISqlStatement): Integer;
begin
  var Query := TSqlADO.Open(FAdo, ABuilder);
  try
    Result := Query.Fields[0].AsInteger;
  finally
    Query.Free;
  end;
end;

procedure TMssqlFidelityTests.BothFind(const AFilter: TSqlCondition; AExpected: Integer; const AWhat: string);
begin
  var Query: ISqlStatement := TSql.Select([TSql.CountAll.Named('N')]).From(C.Table).Where(AFilter);
  Assert.AreEqual(AExpected, FireCount(Query), 'FireDAC ' + AWhat);
  Assert.AreEqual(AExpected, AdoCount(Query), 'ADO ' + AWhat);
end;

procedure TMssqlFidelityTests.TriggerResultSetsAreSkipped;
begin
  FFireDAC.ExecSQL('CREATE TRIGGER Chatty ON Customer AFTER INSERT, UPDATE AS ' +
    'BEGIN SELECT 4242 AS Audit; SELECT ''x'' AS Other; END');
  var First: Int64 := TSqlFireDAC.InsertReturningKey(FFireDAC, TSql.InsertInto(C.Table).Value(C.Name, 'a'));
  var Second: Int64 := TSqlADO.InsertReturningKey(FAdo, TSql.InsertInto(C.Table).Value(C.Name, 'b'));
  Assert.AreEqual(Int64(1), First);
  Assert.AreEqual(Int64(2), Second);
  var Change: ISqlStatement := TSql.Update(C.Table).SetValue(C.City, 'x').Where(C.Id = 1);
  Assert.AreEqual(1, TSqlFireDAC.Execute(FFireDAC, Change));
  Assert.AreEqual(1, TSqlADO.Execute(FAdo, Change));
end;

procedure TMssqlFidelityTests.FailedExecuteLeavesNoCountOff;
begin
  TSqlFireDAC.Execute(FFireDAC, TSql.InsertInto(C.Table).Value(C.Name, 'a'));
  FFireDAC.ExecSQL('CREATE TRIGGER Refuse ON Customer AFTER UPDATE, DELETE AS THROW 50000, ''no'', 1');
  FFireDAC.ExecSQL('SET XACT_ABORT ON');
  // no parameters, so the batch is sent as it is and a SET would stay on the session
  var Changes: TArray<ISqlStatement> := [TSql.Update(C.Table).SetValue(C.City, C.Name).AllRows,
    TSql.DeleteFrom(C.Table).AllRows];
  for var Change in Changes do
  begin
    var Failing: ISqlStatement := Change;
    var Connection := FFireDAC;
    Assert.WillRaiseAny(
      procedure
      begin
        TSqlFireDAC.Execute(Connection, Failing);
      end);
    Assert.AreEqual('0', Scalar('SELECT @@OPTIONS & 512'));
  end;
end;

procedure TMssqlFidelityTests.SmallDateTimeComparisonsAreExact;
begin
  var Ten: TDateTime := EncodeDate(2026, 12, 3) + EncodeTime(10, 0, 0, 0);
  var OnePast: TDateTime := EncodeDate(2026, 12, 3) + EncodeTime(10, 1, 0, 0);
  var Half: TDateTime := EncodeDate(2026, 12, 3) + EncodeTime(10, 0, 30, 0);
  var Later: TDateTime := EncodeDate(2026, 12, 3) + EncodeTime(10, 0, 45, 0);
  TSqlFireDAC.Execute(FFireDAC, TSql.InsertInto(C.Table).Value(C.Name, 'a').Value(C.Minute, Ten));
  TSqlADO.Execute(FAdo, TSql.InsertInto(C.Table).Value(C.Name, 'b').Value(C.Minute, OnePast));
  BothFind(C.Minute > Half, 1, '>');
  BothFind(C.Minute <= Later, 1, '<=');
  BothFind(C.Minute = Half, 0, '= between minutes');
  BothFind(C.Minute = OnePast, 1, '=');
  BothFind(C.Minute.Between(Half, OnePast), 1, 'Between');
end;

procedure TMssqlFidelityTests.DateTimeRangesKeepStoredValuesRoundTripping;
begin
  // datetime stores .127 as a value close to it; comparisons with the value read back must agree
  var Stamp: TDateTime := EncodeDate(2026, 12, 3) + EncodeTime(14, 30, 15, 127);
  TSqlFireDAC.Execute(FFireDAC, TSql.InsertInto(C.Table).Value(C.Name, 'a').Value(C.Created, Stamp));
  BothFind(C.Created <= Stamp, 1, '<=');
  BothFind(C.Created >= Stamp, 1, '>=');
  BothFind(C.Created > Stamp, 0, '>');
  BothFind(C.Created < Stamp, 0, '<');
end;

procedure TMssqlFidelityTests.ATimeOnADateValueIsIgnored;

  procedure Check(ADay: TDateTime; ATime: TDateTime);
  begin
    FFireDAC.ExecSQL('DELETE FROM Customer');
    // a TDate can carry a time of day; a date column has none
    var Value: TDate := ADay;
    if ADay < 0 then
      Value := ADay - ATime   // before 1899-12-30 the time counts downwards
    else
      Value := ADay + ATime;
    TSqlFireDAC.Execute(FFireDAC, TSql.InsertInto(C.Table).Value(C.Name, 'f').Value(C.Born, Value));
    TSqlADO.Execute(FAdo, TSql.InsertInto(C.Table).Value(C.Name, 'a').Value(C.Born, Value));
    var Stored := FormatDateTime('yyyy-mm-dd', ADay, TFormatSettings.Invariant);
    Assert.AreEqual('2', Scalar('SELECT COUNT(*) FROM Customer WHERE Born = ''' + Stored + ''''), 'stored ' + Stored);
    BothFind(C.Born = Value, 2, '=');
    BothFind(C.Born <= Value, 2, '<=');
    BothFind(C.Born >= Value, 2, '>=');
    BothFind(C.Born < Value, 0, '<');
    BothFind(C.Born > Value, 0, '>');
    BothFind(C.Born.IsIn([Value]), 2, 'IsIn');
    BothFind(C.Born.Between(Value, Value), 2, 'Between');
  end;

begin
  Check(EncodeDate(2024, 3, 7), EncodeTime(12, 0, 0, 0));
  Check(EncodeDate(2024, 3, 7), EncodeTime(23, 59, 59, 999));
  Check(EncodeDate(1850, 5, 17), EncodeTime(12, 0, 0, 0));
end;

procedure TMssqlFidelityTests.SynonymsAndThreePartNamesHaveMetadata;
begin
  FFireDAC.ExecSQL('CREATE SYNONYM Alias_ FOR dbo.Customer');
  var Born: TDate := EncodeDate(2024, 3, 7);
  TSqlFireDAC.Execute(FFireDAC, TSql.InsertInto(C.Table).Value(C.Name, 'a').Value(C.Born, Born));
  var Names: TArray<string> := ['Alias_', Scalar('SELECT DB_NAME()') + '.dbo.Customer'];
  for var Name in Names do
  begin
    var T := TSqlTable.Create(Name, 'x');
    // without metadata a TDate would arrive as a number, two days off
    var Query: ISqlStatement := TSql.Select([TSql.CountAll.Named('N')]).From(T).Where(T.Column('Born') = Born);
    Assert.AreEqual(1, FireCount(Query), 'FireDAC ' + Name);
    Assert.AreEqual(1, AdoCount(Query), 'ADO ' + Name);
  end;
end;

procedure TMssqlFidelityTests.DoublesRoundTheSameOnBothDrivers;

  procedure Check(AValue: Double; const AExpected: string; AWide: Boolean);
  begin
    var Column := C.Total;
    var ColumnName := 'Total';
    if AWide then
    begin
      Column := C.Wide;
      ColumnName := 'Wide';
    end;
    FFireDAC.ExecSQL('DELETE FROM Customer');
    TSqlFireDAC.Execute(FFireDAC, TSql.InsertInto(C.Table).Value(C.Name, 'f').Value(Column, AValue));
    TSqlADO.Execute(FAdo, TSql.InsertInto(C.Table).Value(C.Name, 'a').Value(Column, AValue));
    Assert.AreEqual(AExpected, Scalar('SELECT CAST(' + ColumnName + ' AS varchar(60)) FROM Customer WHERE Name = ''f'''), 'FireDAC');
    Assert.AreEqual(AExpected, Scalar('SELECT CAST(' + ColumnName + ' AS varchar(60)) FROM Customer WHERE Name = ''a'''), 'ADO');
    BothFind(Column = AValue, 2, 'search ' + AExpected);
  end;

begin
  Check(1.0000005, '1.000001', False);
  Check(0.0000015, '0.000002', False);
  Check(-0.0000015, '-0.000002', False);
  Check(12345678.12345678, '12345678.123457', False);
  Check(1234567.123456789, '1234567.1234567890', True);
end;

procedure TMssqlFidelityTests.RealColumnsMatchWhatWasWritten;
begin
  FFireDAC.ExecSQL('CREATE TABLE Reals (Rl real)');
  var T := TSqlTable.Create('Reals');
  var Tenth: Double := 0.1;
  TSqlFireDAC.Execute(FFireDAC, TSql.InsertInto(T).Value(T.Column('Rl'), Tenth));
  TSqlADO.Execute(FAdo, TSql.InsertInto(T).Value(T.Column('Rl'), Tenth));
  var Query: ISqlStatement := TSql.Select([TSql.CountAll.Named('N')]).From(T).Where(T.Column('Rl') = Tenth);
  Assert.AreEqual(2, FireCount(Query), 'FireDAC');
  Assert.AreEqual(2, AdoCount(Query), 'ADO');
end;

/// tempdb is only read here: it stands for "another database" and has no table named Customer.
procedure TMssqlFidelityTests.MetadataFollowsTheCurrentDatabase;

  function Known(const ASource: ISqlMetadataSource): Boolean;
  begin
    var Info: TSqlTableInfo;
    Result := ASource.TryGetTable('Customer', Info);
  end;

begin
  var Home := Scalar('SELECT DB_NAME()');
  TSqlMetadataCache.Clear;
  Assert.IsTrue(Known(TSqlFireDAC.Metadata(FFireDAC)), 'FireDAC at home');
  FFireDAC.ExecSQL('USE tempdb');
  try
    Assert.IsFalse(Known(TSqlFireDAC.Metadata(FFireDAC)), 'FireDAC must not reuse the entry of the other database');
  finally
    FFireDAC.ExecSQL('USE [' + Home + ']');
  end;
  Assert.IsTrue(Known(TSqlFireDAC.Metadata(FFireDAC)), 'FireDAC back home');
  FFireDAC.ExecSQL('SET NOCOUNT ON; USE tempdb; SELECT 1');
  try
    Assert.IsFalse(Known(TSqlFireDAC.Metadata(FFireDAC)), 'FireDAC after USE inside a batch');
  finally
    FFireDAC.ExecSQL('USE [' + Home + ']');
  end;

  Assert.IsTrue(Known(TSqlADO.Metadata(FAdo)), 'ADO at home');
  FAdo.Execute('USE tempdb');
  try
    Assert.IsFalse(Known(TSqlADO.Metadata(FAdo)), 'ADO elsewhere');
  finally
    FAdo.Execute('USE [' + Home + ']');
  end;
end;

procedure TMssqlFidelityTests.CurrentDatabaseNeedsNoQuery;
begin
  var Recorder := TStatementRecorder.Create;
  var Query := TFDQuery.Create(nil);
  try
    Recorder.Watch(FFireDAC);
    Query.Connection := FFireDAC;
    var Statement: ISqlStatement := TSql.SelectFrom(C.Table).Where(C.Id = 1);
    TSqlFireDAC.Apply(Query, Statement);
    Recorder.Clear;
    TSqlFireDAC.Apply(Query, Statement);
    Assert.IsFalse(Recorder.Saw('DB_NAME'), 'the driver knows the current database');

    // a MetaCurCatalog setting only repeats itself, so the server must be asked
    FFireDAC.Connected := False;
    FFireDAC.Params.Values['MetaCurCatalog'] := 'master';
    FFireDAC.Connected := True;
    TSqlFireDAC.Apply(Query, Statement);
    Recorder.Clear;
    TSqlFireDAC.Apply(Query, Statement);
    Assert.IsTrue(Recorder.Saw('DB_NAME'), 'asked when the setting overrides the driver');
  finally
    Query.Free;
    Recorder.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TMssqlFidelityTests);

end.
