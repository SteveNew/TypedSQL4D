{*
 * Test.Mssql.FireDACApply
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TMssqlFireDACApplyTests — metadata, types and values through FireDAC against SQL Server.
 *}

unit Test.Mssql.FireDACApply;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql, Test.Mssql.Support;

type
  [TestFixture]
  TMssqlFireDACApplyTests = class
  private
    FConnection: TFDConnection;
    FQuery: TFDQuery;
    C: TCustomer;
    procedure Run(const ABuilder: ISqlStatement);
    function Count(const AFilter: TSqlCondition): Integer;
    function Scalar(const ASql: string): string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure ReadsMetadata;
    [Test] procedure SchemaReservedAndTemporaryNames;
    [Test] procedure ValuesOfEveryTypeArrive;
    [Test] procedure DateTimesWithMilliseconds;
    [Test] procedure DecimalsKeepEveryDigit;
    [Test] procedure LongText;
    [Test] procedure ReusedQueryStaysPrepared;
    [Test] procedure DanishCollationIsPassedThrough;
  end;

implementation

uses
  System.Variants, System.TypInfo, Data.DB, TypedSql.FireDAC;

const
  Foreign = #$00E6#$00F8#$00E5' '#$4E2D;

procedure TMssqlFireDACApplyTests.Setup;
begin
  RecreateSchema;
  FConnection := OpenFireDAC;
  FQuery := TFDQuery.Create(nil);
  FQuery.Connection := FConnection;
  C := TSqlTables.Get<TCustomer>('c');
end;

procedure TMssqlFireDACApplyTests.TearDown;
begin
  FQuery.Free;
  FConnection.Free;
end;

procedure TMssqlFireDACApplyTests.Run(const ABuilder: ISqlStatement);
begin
  TSqlFireDAC.Apply(FQuery, ABuilder);
  FQuery.ExecSQL;
end;

function TMssqlFireDACApplyTests.Count(const AFilter: TSqlCondition): Integer;
begin
  TSqlFireDAC.Apply(FQuery, TSql.Select([TSql.CountAll.Named('N')]).From(C.Table).Where(AFilter));
  FQuery.Open;
  Result := FQuery.Fields[0].AsInteger;
end;

function TMssqlFireDACApplyTests.Scalar(const ASql: string): string;
begin
  Result := VarToStrDef(FConnection.ExecSQLScalar(ASql), '<null>');
end;

procedure TMssqlFireDACApplyTests.ReadsMetadata;
begin
  var Info: TSqlTableInfo;
  Assert.IsTrue(TSqlFireDAC.Metadata(FConnection).TryGetTable('customer', Info));
  var Text := Info.Name + '|';
  for var Column in Info.Columns do
  begin
    Text := Text + Column.Name + ':' + GetEnumName(TypeInfo(TFieldType), Ord(Column.DataType)).Substring(2) +
      ':' + IntToStr(Column.Size);
    if Column.Identity then
      Text := Text + 'I';
    if Column.Computed then
      Text := Text + 'C';
    if Column.CastType <> '' then
      Text := Text + 'T';
    Text := Text + ' ';
  end;
  Assert.AreEqual('Customer|Id:Integer:0I Name:WideString:50 City:String:30 Code:FixedChar:10 ' +
    'Notes:WideString:0 Plain:String:0 Created:DateTime:0T Stamp3:DateTime:0 Stamp7:DateTime:0 ' +
    'Born:Date:0 Alarm:Time:0 Active:Boolean:0 Uid:Guid:0 Total:FMTBcd:0 Wide:FMTBcd:0 Price:BCD:0 ' +
    'Big:Largeint:0 Twice:Integer:0C Minute:DateTime:0T', Text.TrimRight, False);
  Assert.IsFalse(TSqlFireDAC.Metadata(FConnection).TryGetTable('Nope', Info));
end;

procedure TMssqlFireDACApplyTests.SchemaReservedAndTemporaryNames;
begin
  FConnection.ExecSQL('CREATE TABLE [Order] ([Key] int, [User] nvarchar(10))');
  FConnection.ExecSQL('CREATE TABLE #Scratch (Z bigint)');
  var Source := TSqlFireDAC.Metadata(FConnection);
  var Info: TSqlTableInfo;
  Assert.IsTrue(Source.TryGetTable('dbo.Customer', Info));
  Assert.IsTrue(Source.TryGetTable('Order', Info));
  Assert.AreEqual('Key', Info.Columns[0].Name);
  Assert.IsTrue(Source.TryGetTable('#Scratch', Info));
  Assert.AreEqual('Z', Info.Columns[0].Name);
  var T := TSqlTable.Create('Order');
  Run(TSql.InsertInto(T).Value(T.Column('Key'), 1).Value(T.Column('User'), 'x'));
  var Temp := TSqlTable.Create('#Scratch');
  Run(TSql.InsertInto(Temp).Value(Temp.Column('Z'), 9000000000));
  Assert.AreEqual('9000000000', Scalar('SELECT Z FROM #Scratch'));
end;

procedure TMssqlFireDACApplyTests.ValuesOfEveryTypeArrive;
begin
  var Customers := TSqlTables.Get<TCustomer>;
  var Born: TDate := EncodeDate(1980, 5, 17);
  var Alarm: TTime := EncodeTime(14, 30, 15, 0);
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
    'Alarm = ''14:30:15'' AND Price = 12.3456 AND DATALENGTH(City) = 8'));
  TSqlFireDAC.Apply(FQuery, TSql.SelectFrom(C.Table).Where(C.Name.StartsWith(Copy(Foreign, 1, 2))));
  FQuery.Open;
  Assert.AreEqual(Foreign, FQuery.FieldByName(C.Name.AsName).AsString);
  Assert.AreEqual('Aarhus  ', FQuery.FieldByName(C.City.AsName).AsString);
  // Null in every nullable column
  Run(TSql.InsertInto(Customers.Table).Value(Customers.Name, 'n').ValueNull(Customers.City)
    .ValueNull(Customers.Notes).ValueNull(Customers.Created).ValueNull(Customers.Born)
    .ValueNull(Customers.Alarm).ValueNull(Customers.Uid).ValueNull(Customers.Total)
    .ValueNull(Customers.Price).ValueNull(Customers.Active));
  Assert.AreEqual(1, Count((C.Name = 'n') and C.City.IsNull and C.Notes.IsNull and C.Created.IsNull));
end;

procedure TMssqlFireDACApplyTests.DateTimesWithMilliseconds;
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

procedure TMssqlFireDACApplyTests.DecimalsKeepEveryDigit;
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

procedure TMssqlFireDACApplyTests.LongText;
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
  // SQL Server itself limits LIKE patterns to 8000 bytes
  Assert.WillRaiseAny(
    procedure
    begin
      Count(C.City.Contains(StringOfChar('z', 9000)));
    end);
  TSqlFireDAC.Apply(FQuery, TSql.SelectFrom(C.Table));
  FQuery.Open;
  Assert.AreEqual(Notes, FQuery.FieldByName(C.Notes.AsName).AsString);
end;

procedure TMssqlFireDACApplyTests.ReusedQueryStaysPrepared;
begin
  var Customers := TSqlTables.Get<TCustomer>;
  Run(TSql.InsertInto(Customers.Table).Value(Customers.Name, 'a').Value(Customers.City, 'x'));
  TSqlFireDAC.Apply(FQuery, TSql.InsertInto(Customers.Table).Value(Customers.Name, StringOfChar('y', 50))
    .ValueNull(Customers.City));
  Assert.IsTrue(FQuery.Prepared);
  FQuery.ExecSQL;
  Assert.AreEqual('50', Scalar('SELECT LEN(Name) FROM Customer WHERE Id = 2'));
  Assert.AreEqual('<null>', Scalar('SELECT City FROM Customer WHERE Id = 2'));
end;

procedure TMssqlFireDACApplyTests.DanishCollationIsPassedThrough;
begin
  if not Scalar('SELECT CAST(DATABASEPROPERTYEX(DB_NAME(), ''Collation'') AS nvarchar(60))')
    .StartsWith('Danish') then
    Exit;
  var Customers := TSqlTables.Get<TCustomer>;
  for var Name in ['Aarhus', 'Abe'] do
    Run(TSql.InsertInto(Customers.Table).Value(Customers.Name, Name));
  // Danish treats "aa" as a letter of its own, so it does not start with "A"
  Assert.AreEqual(1, Count(C.Name.StartsWith('A')));
  Assert.AreEqual(1, Count(C.Name.StartsWith('aa')));
end;

initialization
  TDUnitX.RegisterTestFixture(TMssqlFireDACApplyTests);

end.
