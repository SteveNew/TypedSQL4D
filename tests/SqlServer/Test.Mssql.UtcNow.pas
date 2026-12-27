{*
 * Test.Mssql.UtcNow
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TMssqlUtcNowTests — TSql.UtcNow against SQL Server through ADO and FireDAC.
 *}

unit Test.Mssql.UtcNow;

interface

uses
  System.SysUtils, System.DateUtils, Data.DB, Data.Win.ADODB, FireDAC.Comp.Client, DUnitX.TestFramework,
  TypedSql, TypedSql.Expressions, Test.Mssql.Support;

type
  [TestFixture]
  TMssqlUtcNowTests = class
  private
    FFireDAC: TFDConnection;
    FAdo: TADOConnection;
    C: TCustomer;
    procedure Execute(AAdo: Boolean; const AStatement: ISqlStatement);
    function Open(AAdo: Boolean; const AStatement: ISqlStatement): TDataSet;
    procedure CheckClose(AData: TDataSet; const AColumn: string);
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure StampsDateTimeAndDateTime2;
    [Test] procedure UpdatesAndFindsByServerTime;
    [Test] procedure InsertReturningKeyWorks;
  end;

implementation

uses
  TypedSql.FireDAC, TypedSql.ADO;

const
  Names: array[Boolean] of string = ('FireDAC', 'ADO');

procedure TMssqlUtcNowTests.Setup;
begin
  RecreateSchema;
  FFireDAC := OpenFireDAC;
  FAdo := OpenADO;
  C := TSqlTables.Get<TCustomer>;
end;

procedure TMssqlUtcNowTests.TearDown;
begin
  FAdo.Free;
  FFireDAC.Free;
end;

procedure TMssqlUtcNowTests.Execute(AAdo: Boolean; const AStatement: ISqlStatement);
begin
  if AAdo then
    TSqlADO.Execute(FAdo, AStatement)
  else
    TSqlFireDAC.Execute(FFireDAC, AStatement);
end;

function TMssqlUtcNowTests.Open(AAdo: Boolean; const AStatement: ISqlStatement): TDataSet;
begin
  if AAdo then
    Result := TSqlADO.Open(FAdo, AStatement)
  else
    Result := TSqlFireDAC.Open(FFireDAC, AStatement);
end;

procedure TMssqlUtcNowTests.CheckClose(AData: TDataSet; const AColumn: string);
begin
  var Stamp := AData.FieldByName(AColumn).AsDateTime;
  Assert.IsTrue(Abs(Stamp - TTimeZone.Local.ToUniversalTime(Now)) < 60 / SecsPerDay,
    AColumn + ' is not close to UTC now: ' + FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Stamp));
end;

procedure TMssqlUtcNowTests.StampsDateTimeAndDateTime2;
begin
  for var Ado := False to True do
  begin
    Execute(Ado, TSql.InsertInto(C.Table).Value(C.Name, Names[Ado]).Value(C.Created, TSql.UtcNow)
      .Value(C.Stamp7, TSql.UtcNow));
    var Data := Open(Ado, TSql.SelectFrom(C.Table).Where(C.Name = Names[Ado]));
    try
      CheckClose(Data, 'Created');
      CheckClose(Data, 'Stamp7');
    finally
      Data.Free;
    end;
  end;
end;

procedure TMssqlUtcNowTests.UpdatesAndFindsByServerTime;
const
  Columns: array[0..2] of string = ('Created', 'Stamp3', 'Minute');   // datetime, datetime2(3), smalldatetime
begin
  for var Ado := False to True do
  begin
    Execute(Ado, TSql.InsertInto(C.Table).Value(C.Name, Names[Ado]));
    var Stamps: TArray<TSqlColumn<TDateTime>> := [C.Created, C.Stamp3, C.Minute];
    for var I := 0 to High(Stamps) do
      // a stored stamp is rounded, often upwards; repeated so that this shows
      for var Round := 1 to 25 do
      begin
        Execute(Ado, TSql.Update(C.Table).SetValue(Stamps[I], TSql.UtcNow).Where(C.Name = Names[Ado]));
        var Data := Open(Ado, TSql.Select([Stamps[I]]).From(C.Table)
          .Where((C.Name = Names[Ado]) and (Stamps[I] <= TSql.UtcNow)));   // not *: ADO misreads a smalldatetime in it
        try
          Assert.IsFalse(Data.IsEmpty, Format('%s %s, round %d', [Names[Ado], Columns[I], Round]));
          CheckClose(Data, Columns[I]);
        finally
          Data.Free;
        end;
      end;
  end;
end;

procedure TMssqlUtcNowTests.InsertReturningKeyWorks;
begin
  for var Ado := False to True do
  begin
    var Insert: ISqlInsert := TSql.InsertInto(C.Table).Value(C.Name, Names[Ado]).Value(C.Created, TSql.UtcNow);
    var Key: Int64;
    if Ado then
      Key := TSqlADO.InsertReturningKey(FAdo, Insert)
    else
      Key := TSqlFireDAC.InsertReturningKey(FFireDAC, Insert);
    Assert.IsTrue(Key > 0, Names[Ado]);
    var Data := Open(Ado, TSql.SelectFrom(C.Table).Where(C.Id = Integer(Key)));
    try
      CheckClose(Data, 'Created');
    finally
      Data.Free;
    end;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TMssqlUtcNowTests);

end.
