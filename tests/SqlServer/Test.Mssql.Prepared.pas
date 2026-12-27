{*
 * Test.Mssql.Prepared
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TMssqlPreparedTests — TSqlFireDAC.Prepare and TSqlADO.Prepare against SQL Server: values arrive as Apply sends them.
 *}

unit Test.Mssql.Prepared;

interface

uses
  System.SysUtils, System.Variants, Data.DB, Data.Win.ADODB, FireDAC.Comp.Client, DUnitX.TestFramework,
  TypedSql, TypedSql.Expressions, Test.Mssql.Support;

type
  [TestFixture]
  TMssqlPreparedTests = class
  private
    FFireDAC: TFDConnection;
    FAdo: TADOConnection;
    FFdQuery: TFDQuery;
    FAdoQuery: TADOQuery;
    C: TCustomer;
    function Prepare(AAdo: Boolean; const AStatement: ISqlStatement): TSqlPrepared;
    procedure Run(AAdo: Boolean);
    function OpenPrepared(AAdo: Boolean): TDataSet;
    function OpenedSet(AAdo: Boolean): TDataSet;
    procedure Apply(AAdo: Boolean; const AStatement: ISqlStatement);
    function Scalar(const ASql: string): Integer;
    /// the columns in which the prepared row and the applied row of this driver differ
    function Differing(const AColumns: array of string; const ADriver: string): string;
    procedure CheckRaises(const AProc: TProc; const AFragment: string);
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure BulkInsertEqualsApply;
    [Test] procedure ValuesArriveAsApplySendsThem;
    [Test] procedure ADecimalColumnEqualsApply;
    [Test] procedure UpdateByKeyAndLookup;
    [Test] procedure ComparisonCastsWork;
    [Test] procedure OneParamTwice;
    [Test] procedure NullHandling;
    [Test] procedure TooLongTextRaises;
    [Test] procedure StaleHandleRaises;
    [Test] procedure UnsetPlaceholderRepeatsTheLastValueOrIsNull;
    [Test] procedure ExecSQLAndOpenOfTheHandleCheckAndRun;
  end;

implementation

uses
  TypedSql.FireDAC, TypedSql.ADO;

const
  Names: array[Boolean] of string = ('FireDAC', 'ADO');

function Stamp: TDateTime;
begin
  Result := EncodeDate(2026, 1, 15) + EncodeTime(8, 30, 15, 127);
end;

function RowGuid(I: Integer): TGUID;
begin
  Result := StringToGUID(Format('{00000000-0000-0000-0000-%.12d}', [I]));
end;

procedure TMssqlPreparedTests.Setup;
begin
  RecreateSchema;
  FFireDAC := OpenFireDAC;
  FAdo := OpenADO;
  FFdQuery := TFDQuery.Create(nil);
  FFdQuery.Connection := FFireDAC;
  FAdoQuery := TADOQuery.Create(nil);
  FAdoQuery.Connection := FAdo;
  C := TSqlTables.Get<TCustomer>('c');
end;

procedure TMssqlPreparedTests.TearDown;
begin
  FAdoQuery.Free;
  FFdQuery.Free;
  FAdo.Free;
  FFireDAC.Free;
end;

function TMssqlPreparedTests.Prepare(AAdo: Boolean; const AStatement: ISqlStatement): TSqlPrepared;
begin
  if AAdo then
    Result := TSqlADO.Prepare(FAdoQuery, AStatement)
  else
    Result := TSqlFireDAC.Prepare(FFdQuery, AStatement);
end;

procedure TMssqlPreparedTests.Run(AAdo: Boolean);
begin
  if AAdo then
    FAdoQuery.ExecSQL
  else
    FFdQuery.ExecSQL;
end;

function TMssqlPreparedTests.OpenedSet(AAdo: Boolean): TDataSet;
begin
  if AAdo then
    Result := FAdoQuery
  else
    Result := FFdQuery;
end;

function TMssqlPreparedTests.OpenPrepared(AAdo: Boolean): TDataSet;
begin
  if AAdo then
    Result := FAdoQuery
  else
    Result := FFdQuery;
  Result.Close;
  Result.Open;
end;

procedure TMssqlPreparedTests.Apply(AAdo: Boolean; const AStatement: ISqlStatement);
begin
  if AAdo then
  begin
    TSqlADO.Apply(FAdoQuery, AStatement);
    FAdoQuery.ExecSQL;
  end
  else
  begin
    TSqlFireDAC.Apply(FFdQuery, AStatement);
    FFdQuery.ExecSQL;
  end;
end;

function TMssqlPreparedTests.Scalar(const ASql: string): Integer;
begin
  Result := FFireDAC.ExecSQLScalar(ASql);
end;

function TMssqlPreparedTests.Differing(const AColumns: array of string; const ADriver: string): string;
begin
  Result := ADriver + ' differs in:';
  for var Column in AColumns do
    if Scalar('SELECT COUNT(*) FROM Customer p JOIN Customer a ON a.' + Column + ' = p.' + Column +
      ' WHERE p.Code = ''P' + ADriver + ''' AND a.Code = ''A' + ADriver + '''') = 0 then
      Result := Result + ' ' + Column;
end;

procedure TMssqlPreparedTests.CheckRaises(const AProc: TProc; const AFragment: string);
begin
  var Raised := False;
  try
    AProc();
  except
    on E: ETypedSqlError do
    begin
      Raised := True;
      Assert.IsTrue(E.Message.Contains(AFragment), 'message "' + E.Message + '" should contain "' + AFragment + '"');
    end;
  end;
  Assert.IsTrue(Raised, 'ETypedSqlError containing "' + AFragment + '" expected');
end;

procedure TMssqlPreparedTests.BulkInsertEqualsApply;
begin
  for var Ado := False to True do
  begin
    var Name := TSql.Param<string>;
    var Created := TSql.Param<TDateTime>;
    var Stamp3 := TSql.Param<TDateTime>;
    var Minute := TSql.Param<TDateTime>;
    var Born := TSql.Param<TDate>;
    var Active := TSql.Param<Boolean>;
    var Uid := TSql.Param<TGUID>;
    var Price := TSql.Param<Currency>;
    var Big := TSql.Param<Int64>;
    var Stmt := Prepare(Ado, TSql.InsertInto(C.Table).Value(C.Name, Name).Value(C.Created, Created)
      .Value(C.Stamp3, Stamp3).Value(C.Minute, Minute).Value(C.Born, Born).Value(C.Active, Active)
      .Value(C.Uid, Uid).Value(C.Price, Price).Value(C.Big, Big).Value(C.Code, 'P' + Names[Ado]));
    for var I := 1 to 100 do
    begin
      Stmt.SetValue(Name, 'Name ' + IntToStr(I));
      Stmt.SetValue(Created, Stamp + I);
      Stmt.SetValue(Stamp3, Stamp + I);
      Stmt.SetValue(Minute, Stamp + I);
      Stmt.SetValue(Born, EncodeDate(1990, 1, 1) + I);
      Stmt.SetValue(Active, Odd(I));
      Stmt.SetValue(Uid, RowGuid(I));
      Stmt.SetValue(Price, Currency(I) + 0.3456);
      Stmt.SetValue(Big, Int64(5000000000) + I);
      Run(Ado);
    end;
    for var I := 1 to 100 do
      Apply(Ado, TSql.InsertInto(C.Table).Value(C.Name, 'Name ' + IntToStr(I)).Value(C.Created, Stamp + I)
        .Value(C.Stamp3, Stamp + I).Value(C.Minute, Stamp + I).Value(C.Born, EncodeDate(1990, 1, 1) + I)
        .Value(C.Active, Odd(I)).Value(C.Uid, RowGuid(I)).Value(C.Price, Currency(I) + 0.3456)
        .Value(C.Big, Int64(5000000000) + I).Value(C.Code, 'A' + Names[Ado]));
    Assert.AreEqual(100, Scalar('SELECT COUNT(*) FROM Customer WHERE Code = ''P' + Names[Ado] + ''''), Names[Ado]);
    Assert.AreEqual(100, Scalar('SELECT COUNT(*) FROM Customer p JOIN Customer a ON a.Name = p.Name AND ' +
      'a.Created = p.Created AND a.Stamp3 = p.Stamp3 AND a.Minute = p.Minute AND a.Born = p.Born AND ' +
      'a.Active = p.Active AND a.Uid = p.Uid AND a.Price = p.Price AND a.Big = p.Big ' +
      'WHERE p.Code = ''P' + Names[Ado] + ''' AND a.Code = ''A' + Names[Ado] + ''''),
      Differing(['Name', 'Created', 'Stamp3', 'Minute', 'Born', 'Active', 'Uid', 'Price', 'Big'], Names[Ado]));
  end;
end;

procedure TMssqlPreparedTests.ValuesArriveAsApplySendsThem;
begin
  for var Ado := False to True do
  begin
    var Notes := TSql.Param<string>;
    var Plain := TSql.Param<string>;
    var Born := TSql.Param<TDate>;
    var Created := TSql.Param<TDateTime>;
    var Price := TSql.Param<Currency>;
    var Uid := TSql.Param<TGUID>;
    var Stmt := Prepare(Ado, TSql.InsertInto(C.Table).Value(C.Name, 'x').Value(C.Notes, Notes)
      .Value(C.Plain, Plain).Value(C.Born, Born).Value(C.Created, Created).Value(C.Price, Price).Value(C.Uid, Uid)
      .Value(C.Code, 'P' + Names[Ado]));
    Stmt.SetValue(Notes, StringOfChar('n', 5000));
    Stmt.SetValue(Plain, StringOfChar('p', 9000));
    Stmt.SetValue(Born, Stamp);   // with a time of day
    Stmt.SetValue(Created, Stamp);
    Stmt.SetValue(Price, 12.3456);
    Stmt.SetValue(Uid, RowGuid(7));
    Run(Ado);
    Apply(Ado, TSql.InsertInto(C.Table).Value(C.Name, 'x').Value(C.Notes, StringOfChar('n', 5000))
      .Value(C.Plain, StringOfChar('p', 9000)).Value(C.Born, Stamp).Value(C.Created, Stamp)
      .Value(C.Price, 12.3456).Value(C.Uid, RowGuid(7)).Value(C.Code, 'A' + Names[Ado]));
    Assert.AreEqual(1, Scalar('SELECT COUNT(*) FROM Customer p JOIN Customer a ON a.Notes = p.Notes AND ' +
      'a.Plain = p.Plain AND a.Born = p.Born AND a.Created = p.Created AND a.Price = p.Price AND a.Uid = p.Uid ' +
      'WHERE p.Code = ''P' + Names[Ado] + ''' AND a.Code = ''A' + Names[Ado] + ''''),
      Differing(['Notes', 'Plain', 'Born', 'Created', 'Price', 'Uid'], Names[Ado]));
    Assert.AreEqual(5000, Scalar('SELECT LEN(Notes) FROM Customer WHERE Code = ''P' + Names[Ado] + ''''), Names[Ado] + ' Notes');
    Assert.AreEqual(9000, Scalar('SELECT LEN(Plain) FROM Customer WHERE Code = ''P' + Names[Ado] + ''''), Names[Ado] + ' Plain');
    // the milliseconds arrive (a floating-point date-time may lose one)
    Assert.AreEqual(1, Scalar('SELECT COUNT(*) FROM Customer WHERE Code = ''P' + Names[Ado] +
      ''' AND DATEPART(millisecond, Created) BETWEEN 120 AND 130'), Names[Ado] + ' Created');
    Assert.AreEqual(1, Scalar('SELECT COUNT(*) FROM Customer WHERE Code = ''P' + Names[Ado] + ''' AND Born = ''2026-01-15'''), Names[Ado] + ' Born');
  end;
end;

procedure TMssqlPreparedTests.ADecimalColumnEqualsApply;
begin
  var O := TSqlTables.Get<TOrders>;
  for var Ado := False to True do
  begin
    var Amount := TSql.Param<Currency>;
    var Customer := TSql.Param<Integer>;
    var Stmt := Prepare(Ado, TSql.InsertInto(O.Table).Value(O.CustomerId, Customer).Value(O.Total, Amount));
    var Values: TArray<Currency> := [12.34, 0.01, 99999999.99, -5.5, 3];
    for var I := 0 to High(Values) do
    begin
      Stmt.SetValue(Customer, 1000 + Ord(Ado) * 100 + I);
      Stmt.SetValue(Amount, Values[I]);
      Run(Ado);
      Apply(Ado, TSql.InsertInto(O.Table).Value(O.CustomerId, 5000 + Ord(Ado) * 100 + I).Value(O.Total, Values[I]));
    end;
    Assert.AreEqual(5, Scalar('SELECT COUNT(*) FROM Orders p JOIN Orders a ON a.Total = p.Total AND ' +
      'a.CustomerId = p.CustomerId + 4000 WHERE p.CustomerId BETWEEN ' + IntToStr(1000 + Ord(Ado) * 100) +
      ' AND ' + IntToStr(1004 + Ord(Ado) * 100)), Names[Ado]);
  end;
end;

procedure TMssqlPreparedTests.ExecSQLAndOpenOfTheHandleCheckAndRun;
begin
  for var Ado := False to True do
  begin
    var Name := TSql.Param<string>;
    var City := TSql.Param<string>;
    var Insert := Prepare(Ado, TSql.InsertInto(C.Table).Value(C.Name, Name).Value(C.City, City));
    Insert.SetValue(Name, 'Ann ' + Names[Ado]);
    Insert.SetValue(City, 'Aarhus ' + Names[Ado]);
    Insert.ExecSQL;
    Insert.SetValue(Name, 'Bo ' + Names[Ado]);
    CheckRaises(procedure begin Insert.ExecSQL; end, 'not set: p2');
    Assert.AreEqual(1, Scalar('SELECT COUNT(*) FROM Customer WHERE Name LIKE ''%' + Names[Ado] + '''') ,
      Names[Ado] + ': the row with a forgotten city must not be stored');
    Insert.SetValue(City, 'Odense ' + Names[Ado]);
    Insert.ExecSQL;
    Assert.AreEqual(2, Scalar('SELECT COUNT(*) FROM Customer WHERE Name LIKE ''%' + Names[Ado] + ''''), Names[Ado]);

    var Where := TSql.Param<string>;
    var Lookup := Prepare(Ado, TSql.SelectFrom(C.Table).Where(C.City = Where));
    CheckRaises(procedure begin Lookup.Open; end, 'not set: p1');
    Lookup.SetValue(Where, 'Odense ' + Names[Ado]);
    Lookup.Open;
    var Rows := OpenedSet(Ado);
    Assert.AreEqual('Bo ' + Names[Ado], Rows.FieldByName('Name').AsString, Names[Ado]);
    // Open of the handle closes the open query first, so the next value is used
    Lookup.SetValue(Where, 'Aarhus ' + Names[Ado]);
    Lookup.Open;
    Assert.AreEqual('Ann ' + Names[Ado], Rows.FieldByName('Name').AsString, Names[Ado]);
  end;
end;

procedure TMssqlPreparedTests.UpdateByKeyAndLookup;
begin
  for var Ado := False to True do
  begin
    for var I := 1 to 3 do
      Apply(Ado, TSql.InsertInto(C.Table).Value(C.Name, 'N' + IntToStr(I)).Value(C.City, 'Old').Value(C.Code, Names[Ado]));
    var Ids := Scalar('SELECT MIN(Id) FROM Customer WHERE Code = ''' + Names[Ado] + '''');
    var City := TSql.Param<string>;
    var Key := TSql.Param<Integer>;
    var Update := Prepare(Ado, TSql.Update(C.Table).SetValue(C.City, City).Where(C.Id = Key));
    for var I := 0 to 1 do
    begin
      Update.SetValue(City, 'New ' + IntToStr(I));
      Update.SetValue(Key, Ids + I);
      Run(Ado);
    end;
    Assert.AreEqual(2, Scalar('SELECT COUNT(*) FROM Customer WHERE Code = ''' + Names[Ado] + ''' AND City LIKE ''New %'''), Names[Ado]);
    var Lookup := Prepare(Ado, TSql.SelectFrom(C.Table).Where(C.Id = Key));
    for var I := 0 to 2 do
    begin
      Lookup.SetValue(Key, Ids + I);
      var Data := OpenPrepared(Ado);
      Assert.AreEqual('N' + IntToStr(I + 1), Data.FieldByName('Name').AsString, Names[Ado]);
      Data.Close;
    end;
    var Delete := Prepare(Ado, TSql.DeleteFrom(C.Table).Where(C.Id = Key));
    Delete.SetValue(Key, Ids);
    Run(Ado);
    Assert.AreEqual(2, Scalar('SELECT COUNT(*) FROM Customer WHERE Code = ''' + Names[Ado] + ''''), Names[Ado]);
  end;
end;

procedure TMssqlPreparedTests.ComparisonCastsWork;
begin
  for var Ado := False to True do
  begin
    Apply(Ado, TSql.InsertInto(C.Table).Value(C.Name, 'x').Value(C.Created, Stamp).Value(C.Stamp3, Stamp)
      .Value(C.Minute, Stamp).Value(C.Code, Names[Ado]));
    var Moment := TSql.Param<TDateTime>;
    var Day := TSql.Param<TDate>;
    for var Which := 0 to 2 do
    begin
      var Column: TSqlColumn<TDateTime>;
      case Which of
        0: Column := C.Created;
        1: Column := C.Stamp3;
      else
        Column := C.Minute;
      end;
      // the stored stamp is rounded the way the column rounds; the placeholder is rounded as a value would be
      var Lookup := Prepare(Ado, TSql.Select([Column]).From(C.Table).Where((C.Code = Names[Ado]) and (Column = Moment)));
      // a smalldatetime holds whole minutes, and a value with seconds is not equal to it
      if Which = 2 then
        Lookup.SetValue(Moment, EncodeDate(2026, 1, 15) + EncodeTime(8, 30, 0, 0))
      else
        Lookup.SetValue(Moment, Stamp);
      var Data := OpenPrepared(Ado);
      Assert.IsFalse(Data.IsEmpty, Format('%s column %d', [Names[Ado], Which]));
      Data.Close;
    end;
    var ByDay := Prepare(Ado, TSql.Select([C.Id]).From(C.Table).Where((C.Code = Names[Ado]) and (C.Born = Day)));
    Apply(Ado, TSql.Update(C.Table).SetValue(C.Born, Stamp).Where(C.Code = Names[Ado]));
    ByDay := Prepare(Ado, TSql.Select([C.Id]).From(C.Table).Where((C.Code = Names[Ado]) and (C.Born = Day)));
    ByDay.SetValue(Day, Stamp);   // the time of day does not matter for a date
    var Data := OpenPrepared(Ado);
    Assert.IsFalse(Data.IsEmpty, Names[Ado]);
    Data.Close;
  end;
end;

procedure TMssqlPreparedTests.OneParamTwice;
begin
  for var Ado := False to True do
  begin
    for var I := 1 to 6 do
      Apply(Ado, TSql.InsertInto(C.Table).Value(C.Name, 'N').Value(C.Code, Names[Ado]));
    var Ids := Scalar('SELECT MIN(Id) FROM Customer WHERE Code = ''' + Names[Ado] + '''');
    var Key := TSql.Param<Integer>;
    var Stmt := Prepare(Ado, TSql.Select([C.Id]).From(C.Table).Where((C.Code = Names[Ado]) and ((C.Id = Key) or (C.Id > Key))));
    Stmt.SetValue(Key, Ids + 3);
    var Data := OpenPrepared(Ado);
    Assert.AreEqual(3, Data.RecordCount, Names[Ado]);
    Data.Close;
  end;
end;

procedure TMssqlPreparedTests.NullHandling;
begin
  for var Ado := False to True do
  begin
    var City := TSql.Param<string>;
    var Key := TSql.Param<Integer>;
    var Insert := Prepare(Ado, TSql.InsertInto(C.Table).Value(C.Name, 'x').Value(C.Code, Names[Ado]).Value(C.City, City));
    Insert.SetValue(City, 'Oslo');
    Run(Ado);
    Insert.SetNull(City);
    Run(Ado);
    Assert.AreEqual(1, Scalar('SELECT COUNT(*) FROM Customer WHERE Code = ''' + Names[Ado] + ''' AND City IS NULL'), Names[Ado]);
    var Update := Prepare(Ado, TSql.Update(C.Table).SetValue(C.City, City).Where(C.Id = Key));
    Update.SetNull(City);
    Update.SetValue(Key, Scalar('SELECT MIN(Id) FROM Customer WHERE Code = ''' + Names[Ado] + ''''));
    Run(Ado);
    Assert.AreEqual(2, Scalar('SELECT COUNT(*) FROM Customer WHERE Code = ''' + Names[Ado] + ''' AND City IS NULL'), Names[Ado]);
    CheckRaises(procedure begin Update.SetNull(Key); end, 'IsNull');
  end;
end;

procedure TMssqlPreparedTests.TooLongTextRaises;
begin
  for var Ado := False to True do
  begin
    var Name := TSql.Param<string>;
    var Stmt := Prepare(Ado, TSql.InsertInto(C.Table).Value(C.Name, Name).Value(C.Code, Names[Ado]));
    CheckRaises(procedure begin Stmt.SetValue(Name, StringOfChar('x', 60)); end, 'does not fit');
    Stmt.SetValue(Name, StringOfChar('x', 50));
    Run(Ado);
    Assert.AreEqual(1, Scalar('SELECT COUNT(*) FROM Customer WHERE Code = ''' + Names[Ado] + ''''), Names[Ado]);
  end;
end;

procedure TMssqlPreparedTests.StaleHandleRaises;
begin
  for var Ado := False to True do
  begin
    var Key := TSql.Param<Integer>;
    var First := Prepare(Ado, TSql.SelectFrom(C.Table).Where(C.Id = Key));
    First.SetValue(Key, 1);
    var Other := TSql.Param<Integer>;
    var Second := Prepare(Ado, TSql.DeleteFrom(C.Table).Where(C.Id = Other));
    CheckRaises(procedure begin First.SetValue(Key, 2); end, 'no longer valid');
    Second.SetValue(Other, 1);
    Apply(Ado, TSql.Update(C.Table).SetValue(C.City, 'x').Where(C.Id = 1));
    CheckRaises(procedure begin Second.SetValue(Other, 2); end, 'no longer valid');
  end;
end;

procedure TMssqlPreparedTests.UnsetPlaceholderRepeatsTheLastValueOrIsNull;
begin
  for var Ado := False to True do
  begin
    var City := TSql.Param<string>;
    var Name := TSql.Param<string>;
    var Stmt := Prepare(Ado, TSql.InsertInto(C.Table).Value(C.Name, Name).Value(C.Code, Names[Ado]).Value(C.City, City));
    // none of the drivers can tell that a value is missing: it is the previous one, or NULL at first
    Stmt.SetValue(Name, 'first');
    Run(Ado);
    Stmt.SetValue(Name, 'second');
    Stmt.SetValue(City, 'Oslo');
    Run(Ado);
    Stmt.SetValue(Name, 'third');
    Run(Ado);
    Assert.AreEqual(1, Scalar('SELECT COUNT(*) FROM Customer WHERE Name = ''first'' AND City IS NULL AND Code = ''' + Names[Ado] + ''''), Names[Ado]);
    Assert.AreEqual(1, Scalar('SELECT COUNT(*) FROM Customer WHERE Name = ''third'' AND City = ''Oslo'' AND Code = ''' + Names[Ado] + ''''), Names[Ado]);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TMssqlPreparedTests);

end.
