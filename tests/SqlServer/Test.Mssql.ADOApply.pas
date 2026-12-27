{*
 * Test.Mssql.ADOApply
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TMssqlADOApplyTests — metadata, types and values through ADO against SQL Server.
 *}

unit Test.Mssql.ADOApply;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, Data.Win.ADODB, DUnitX.TestFramework, TypedSql,
  Test.Mssql.Support;

type
  [TestFixture]
  TMssqlADOApplyTests = class
  private
    FConnection: TADOConnection;
    FCheck: TFDConnection;
    FQuery: TADOQuery;
    C: TCustomer;
    procedure Run(const ABuilder: ISqlStatement);
    function Count(const AFilter: TSqlCondition): Integer;
    function Scalar(const ASql: string): string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure ReadsTheSameMetadataAsFireDAC;
    [Test] procedure SchemaReservedAndTemporaryNames;
    [Test] procedure ValuesOfEveryTypeArrive;
    [Test] procedure DateTimesWithMilliseconds;
    [Test] procedure SmallDateTime;
    [Test] procedure DecimalsKeepEveryDigit;
    [Test] procedure LongText;
    [Test] procedure ReusedQueryStaysPrepared;
    [Test] procedure ReuseKeepsTheParametersOfEveryType;
    [Test] procedure TimeColumnsNeedACompatibilitySetting;
    [Test] procedure RejectsUnusableQueries;
  end;

implementation

uses
  System.Variants, Data.DB, Test.Support, TypedSql.ADO, TypedSql.FireDAC;

const
  Foreign = #$00E6#$00F8#$00E5' '#$4E2D;

procedure TMssqlADOApplyTests.Setup;
begin
  RecreateSchema;
  FConnection := OpenADO;
  FCheck := OpenFireDAC;
  FQuery := TADOQuery.Create(nil);
  FQuery.Connection := FConnection;
  C := TSqlTables.Get<TCustomer>('c');
end;

procedure TMssqlADOApplyTests.TearDown;
begin
  FQuery.Free;
  FCheck.Free;
  FConnection.Free;
end;

procedure TMssqlADOApplyTests.Run(const ABuilder: ISqlStatement);
begin
  TSqlADO.Apply(FQuery, ABuilder);
  FQuery.ExecSQL;
end;

function TMssqlADOApplyTests.Count(const AFilter: TSqlCondition): Integer;
begin
  TSqlADO.Apply(FQuery, TSql.Select([TSql.CountAll.Named('N')]).From(C.Table).Where(AFilter));
  FQuery.Open;
  Result := FQuery.Fields[0].AsInteger;
end;

/// read back through the other driver, so that both ends are not wrong alike
function TMssqlADOApplyTests.Scalar(const ASql: string): string;
begin
  Result := VarToStrDef(FCheck.ExecSQLScalar(ASql), '<null>');
end;

procedure TMssqlADOApplyTests.ReadsTheSameMetadataAsFireDAC;
begin
  var Ado, Fire: TSqlTableInfo;
  TSqlMetadataCache.Clear;
  Assert.IsTrue(TSqlADO.Metadata(FConnection).TryGetTable('customer', Ado));
  TSqlMetadataCache.Clear;
  Assert.IsTrue(TSqlFireDAC.Metadata(FCheck).TryGetTable('customer', Fire));
  Assert.AreEqual(Fire.Name, Ado.Name);
  Assert.AreEqual(Integer(Length(Fire.Columns)), Integer(Length(Ado.Columns)));
  for var I := 0 to High(Ado.Columns) do
  begin
    var A := Ado.Columns[I];
    var F := Fire.Columns[I];
    Assert.IsTrue((A.Name = F.Name) and (A.DataType = F.DataType) and (A.Size = F.Size) and
      (A.Precision = F.Precision) and (A.Scale = F.Scale) and (A.Identity = F.Identity) and
      (A.Computed = F.Computed) and (A.Nullable = F.Nullable) and (A.CastType = F.CastType), A.Name);
  end;
end;

procedure TMssqlADOApplyTests.SchemaReservedAndTemporaryNames;
begin
  FConnection.Execute('CREATE TABLE [Order] ([Key] int, [User] nvarchar(10))');
  FConnection.Execute('CREATE TABLE #Scratch (Z bigint)');
  var Source := TSqlADO.Metadata(FConnection);
  var Info: TSqlTableInfo;
  Assert.IsTrue(Source.TryGetTable('dbo.Customer', Info));
  Assert.IsTrue(Source.TryGetTable('Order', Info));
  Assert.IsTrue(Source.TryGetTable('#Scratch', Info));
  var T := TSqlTable.Create('Order');
  Run(TSql.InsertInto(T).Value(T.Column('Key'), 1).Value(T.Column('User'), 'x'));
  Assert.AreEqual('x', Scalar('SELECT [User] FROM [Order]'));
  var Temp := TSqlTable.Create('#Scratch');
  Run(TSql.InsertInto(Temp).Value(Temp.Column('Z'), 9000000000));
  TSqlADO.Apply(FQuery, TSql.SelectFrom(Temp));
  FQuery.Open;
  Assert.AreEqual('9000000000', FQuery.Fields[0].AsString);
end;

procedure TMssqlADOApplyTests.ValuesOfEveryTypeArrive;
begin
  var Customers := TSqlTables.Get<TCustomer>;
  var Born: TDate := EncodeDate(1980, 5, 17);
  var Alarm: TTime := EncodeTime(14, 30, 15, 250);
  var Price: Currency := 12.3456;
  var Guid := TGUID.Create('{11111111-2222-3333-4444-555555555555}');
  Run(TSql.InsertInto(Customers.Table)
    .Value(Customers.Name, Foreign).Value(Customers.City, 'Aarhus  ').Value(Customers.Code, 'ab')
    .Value(Customers.Born, Born).Value(Customers.Alarm, Alarm).Value(Customers.Active, True)
    .Value(Customers.Uid, Guid).Value(Customers.Price, Price).Value(Customers.Big, 9000000000));
  Assert.AreEqual(1, Count((C.Name = Foreign) and (C.City = 'Aarhus') and (C.Code = 'ab') and
    (C.Born = Born) and (C.Alarm = Alarm) and (C.Active = True) and (C.Uid = Guid) and
    (C.Price = Price) and (C.Big = 9000000000)));
  Assert.AreEqual('1', Scalar('SELECT COUNT(*) FROM Customer WHERE Born = ''1980-05-17'' AND ' +
    'Alarm = ''14:30:15.25'' AND Price = 12.3456 AND DATALENGTH(City) = 8'));
  TSqlADO.Apply(FQuery, TSql.Select([C.Name, C.City]).From(C.Table).Where(C.Name.StartsWith(Copy(Foreign, 1, 2))));
  FQuery.Open;
  Assert.AreEqual(Foreign, FQuery.FieldByName(C.Name.AsName).AsString);
  Assert.AreEqual('Aarhus  ', FQuery.FieldByName(C.City.AsName).AsString);
  Run(TSql.InsertInto(Customers.Table).Value(Customers.Name, 'n').ValueNull(Customers.City)
    .ValueNull(Customers.Notes).ValueNull(Customers.Created).ValueNull(Customers.Born)
    .ValueNull(Customers.Alarm).ValueNull(Customers.Uid).ValueNull(Customers.Total)
    .ValueNull(Customers.Price).ValueNull(Customers.Active).ValueNull(Customers.Big));
  Assert.AreEqual(1, Count((C.Name = 'n') and C.City.IsNull and C.Notes.IsNull and C.Created.IsNull));
end;

procedure TMssqlADOApplyTests.DateTimesWithMilliseconds;
begin
  var Customers := TSqlTables.Get<TCustomer>;
  var Stamp: TDateTime := EncodeDate(2026, 12, 3) + EncodeTime(14, 30, 15, 127);
  Run(TSql.InsertInto(Customers.Table).Value(Customers.Name, 'a').Value(Customers.Created, Stamp)
    .Value(Customers.Stamp3, Stamp).Value(Customers.Stamp7, Stamp));
  Assert.AreEqual('2026-12-03 14:30:15.127', Scalar('SELECT CONVERT(varchar(30), Created, 121) FROM Customer'));
  Assert.AreEqual('2026-12-03 14:30:15.127', Scalar('SELECT CONVERT(varchar(30), Stamp3, 121) FROM Customer'));
  Assert.AreEqual('2026-12-03 14:30:15.1270000', Scalar('SELECT CONVERT(varchar(30), Stamp7, 121) FROM Customer'));
  Assert.AreEqual(1, Count(C.Created = Stamp), 'datetime');
  Assert.AreEqual(1, Count(C.Stamp3 = Stamp), 'datetime2(3)');
  Assert.AreEqual(1, Count(C.Stamp7 = Stamp), 'datetime2(7)');
  Assert.AreEqual(1, Count(C.Created.IsIn([Stamp])), 'IsIn');
  Assert.AreEqual(1, Count(C.Created.Between(Stamp, Stamp)), 'Between');
end;

procedure TMssqlADOApplyTests.SmallDateTime;
begin
  var Customers := TSqlTables.Get<TCustomer>;
  var Stamp: TDateTime := EncodeDate(2026, 12, 3) + EncodeTime(14, 30, 0, 0);
  Run(TSql.InsertInto(Customers.Table).Value(Customers.Name, 'a').Value(Customers.Minute, Stamp));
  Assert.AreEqual(1, Count(C.Minute = Stamp));
end;

procedure TMssqlADOApplyTests.DecimalsKeepEveryDigit;
begin
  var Customers := TSqlTables.Get<TCustomer>;
  var Small: Double := 1.234567;
  var Whole: Int64 := 9007199254740993;
  Run(TSql.InsertInto(Customers.Table).Value(Customers.Name, 'a').Value(Customers.Total, Small)
    .Value(Customers.Wide, Whole));
  Assert.AreEqual('1.234567', Scalar('SELECT CAST(Total AS varchar(40)) FROM Customer'));
  Assert.AreEqual('9007199254740993.0000000000', Scalar('SELECT CAST(Wide AS varchar(60)) FROM Customer'));
  Assert.AreEqual(1, Count((C.Total = Small) and (C.Wide = Whole)));
end;

procedure TMssqlADOApplyTests.LongText;
begin
  var Customers := TSqlTables.Get<TCustomer>;
  var Notes := StringOfChar('x', 9000) + Foreign;
  var Plain := StringOfChar('y', 20000);
  Run(TSql.InsertInto(Customers.Table).Value(Customers.Name, 'a').Value(Customers.Notes, Notes)
    .Value(Customers.Plain, Plain));
  Assert.AreEqual(IntToStr(Length(Notes)), Scalar('SELECT LEN(Notes) FROM Customer'));
  Assert.AreEqual('20000', Scalar('SELECT LEN(Plain) FROM Customer'));
  Assert.AreEqual(1, Count(C.Notes = Notes), 'nvarchar(max) =');
  Assert.AreEqual(1, Count(C.Plain = Plain), 'varchar(max) =');
  Assert.AreEqual(1, Count(C.Notes.Contains(Foreign)));
  Assert.AreEqual(0, Count(C.Name = StringOfChar('z', 5000)));
  Assert.AreEqual(0, Count(C.City = StringOfChar('z', 9000)));
  Assert.AreEqual(0, Count(C.Name = ''));
  TSqlADO.Apply(FQuery, TSql.Select([C.Notes]).From(C.Table));
  FQuery.Open;
  Assert.AreEqual(Notes, FQuery.FieldByName(C.Notes.AsName).AsString);
end;

procedure TMssqlADOApplyTests.ReusedQueryStaysPrepared;
begin
  var Customers := TSqlTables.Get<TCustomer>;
  Run(TSql.InsertInto(Customers.Table).Value(Customers.Name, 'a').Value(Customers.City, 'x'));
  TSqlADO.Apply(FQuery, TSql.InsertInto(Customers.Table).Value(Customers.Name, StringOfChar('y', 50))
    .ValueNull(Customers.City));
  Assert.IsTrue(FQuery.Prepared);
  FQuery.ExecSQL;
  Assert.AreEqual('50', Scalar('SELECT LEN(Name) FROM Customer WHERE Id = 2'));
  Assert.AreEqual('<null>', Scalar('SELECT City FROM Customer WHERE Id = 2'));
  Run(TSql.InsertInto(Customers.Table).Value(Customers.Name, 'b').Value(Customers.City, 'back'));
  Assert.AreEqual('back', Scalar('SELECT City FROM Customer WHERE Id = 3'));
  // another statement on the same query, which may still be open
  Assert.AreEqual(3, Count(C.Id > 0));
  Assert.AreEqual(1, Count((C.Id > 0) and (C.City = 'back')));
end;

procedure TMssqlADOApplyTests.TimeColumnsNeedACompatibilitySetting;
begin
  FCheck.ExecSQL('INSERT INTO Customer (Name, Alarm) VALUES (''a'', ''10:11:12'')');
  var Query: ISqlStatement := TSql.Select([C.Alarm]).From(C.Table);
  // a limitation of the provider, documented here so that a change in it is noticed
  Assert.WillRaiseAny(
    procedure
    begin
      TSqlADO.Apply(FQuery, Query);
      FQuery.Open;
      FQuery.Fields[0].AsString;
    end);
  var Compatible := OpenADO('DataTypeCompatibility=80');
  try
    var Text := TADOQuery.Create(nil);
    try
      Text.Connection := Compatible;
      TSqlADO.Apply(Text, Query);
      Text.Open;
      Assert.IsTrue(Text.Fields[0].AsString.StartsWith('10:11:12'));
    finally
      Text.Free;
    end;
  finally
    Compatible.Free;
  end;
end;

procedure TMssqlADOApplyTests.RejectsUnusableQueries;
begin
  var Builder: ISqlStatement := TSql.SelectFrom(C.Table);
  var Loose := TADOQuery.Create(nil);
  try
    CheckRaises(procedure begin TSqlADO.Apply(Loose, Builder); end, 'Connection');
  finally
    Loose.Free;
  end;
end;

/// A reset would build new parameter objects, so the same objects mean only values were assigned.
procedure TMssqlADOApplyTests.ReuseKeepsTheParametersOfEveryType;

  function Row(const AName: string): ISqlInsert;
  begin
    var Customers := TSqlTables.Get<TCustomer>;
    var Born: TDate := EncodeDate(1980, 5, 17);
    var Alarm: TTime := EncodeTime(14, 30, 15, 0);
    var Stamp: TDateTime := EncodeDate(2026, 12, 3) + Alarm;
    var Total: Double := 1.25;
    var Price: Currency := 12.5;
    Result := TSql.InsertInto(Customers.Table).Value(Customers.Name, AName).Value(Customers.City, 'c')
      .Value(Customers.Code, 'ab').Value(Customers.Notes, 'n').Value(Customers.Plain, 'p')
      .Value(Customers.Created, Stamp).Value(Customers.Stamp7, Stamp).Value(Customers.Born, Born)
      .Value(Customers.Alarm, Alarm).Value(Customers.Active, True)
      .Value(Customers.Uid, TGUID.Create('{11111111-2222-3333-4444-555555555555}'))
      .Value(Customers.Total, Total).Value(Customers.Wide, Total).Value(Customers.Price, Price)
      .Value(Customers.Big, 9000000000).Value(Customers.Minute, Stamp);
  end;

begin
  Run(Row('first'));
  var Before: TArray<TParameter>;
  for var I := 0 to FQuery.Parameters.Count - 1 do
    Before := Before + [FQuery.Parameters[I]];
  Run(Row('second'));
  for var I := 0 to FQuery.Parameters.Count - 1 do
    Assert.IsTrue(Before[I] = FQuery.Parameters[I], Format('parameter %d (%s) was rebuilt',
      [I + 1, FQuery.Parameters[I].Name]));
  Assert.AreEqual('2', Scalar('SELECT COUNT(*) FROM Customer WHERE Total = 1.25 AND Price = 12.5'));
end;

initialization
  TDUnitX.RegisterTestFixture(TMssqlADOApplyTests);

end.
