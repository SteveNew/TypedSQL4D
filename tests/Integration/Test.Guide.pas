{*
 * Test.Guide
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TGuideTests — the examples in guide\, run against SQLite so that they cannot fall out of date.
 *}

unit Test.Guide;

interface

uses
  // query units need only TypedSql: TypedSql.Expressions is for declaring records, as below
  System.SysUtils, FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql, TypedSql.Expressions,
  Shop.Schema;

type
  TCustomerKind = (ckPrivate, ckCompany);

  [Table('OrdersArchive')]
  TOrdersArchive = record
    Table: TSqlTable;
    Id, CustomerId: TSqlColumn<Integer>;
    Total: TSqlColumn<Currency>;
    OrderDate: TSqlColumn<TDate>;
  end;

  // what Orders and OrdersArchive have in common
  TOrderColumns = record
    Table: TSqlTable;
    Id, CustomerId: TSqlColumn<Integer>;
    Total: TSqlColumn<Currency>;
    OrderDate: TSqlColumn<TDate>;
  end;

  [TestFixture]
  TGuideTests = class
  private
    FConnection: TFDConnection;
    C: TCustomer;
    O: TOrders;
    function Rows(const AStatement: ISqlStatement): string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure RecordsMatchTheSchema;
    [Test] procedure FirstQuery;
    [Test] procedure LookupByKey;
    [Test] procedure Conditions;
    [Test] procedure OptionalFilters;
    [Test] procedure LongLists;
    [Test] procedure ResultNames;
    [Test] procedure Subqueries;
    [Test] procedure Grouping;
    [Test] procedure PagingAndDistinct;
    [Test] procedure Changes;
    [Test] procedure SafetyRails;
    [Test] procedure OneQueryManyTimes;
    [Test] procedure PreparedStatement;
    [Test] procedure TablesWithTheSameColumns;
    [Test] procedure RawSql;
    [Test] procedure SeeingTheSql;
    [Test] procedure NullsEnumsAndDates;
    [Test] procedure ServerTime;
    [Test] procedure DanishSpellings;
  end;

implementation

uses
  System.TypInfo, TypedSql.FireDAC, Test.Support;

function OrderColumns(AArchived: Boolean): TOrderColumns;
begin
  if AArchived then
  begin
    var A := TSqlTables.Get<TOrdersArchive>('o');
    Result.Table := A.Table;
    Result.Id := A.Id;
    Result.CustomerId := A.CustomerId;
    Result.Total := A.Total;
    Result.OrderDate := A.OrderDate;
  end
  else
  begin
    var Current := TSqlTables.Get<TOrders>('o');
    Result.Table := Current.Table;
    Result.Id := Current.Id;
    Result.CustomerId := Current.CustomerId;
    Result.Total := Current.Total;
    Result.OrderDate := Current.OrderDate;
  end;
end;

procedure TGuideTests.Setup;
begin
  FConnection := TFDConnection.Create(nil);
  FConnection.Params.Add('DriverID=SQLite');
  FConnection.Params.Add('Database=:memory:');
  FConnection.Connected := True;
  FConnection.ExecSQL('CREATE TABLE Customer (Id INTEGER PRIMARY KEY, Name NVARCHAR(50) NOT NULL, ' +
    'City VARCHAR(30), Country CHAR(2), created_at DATETIME)');
  FConnection.ExecSQL('CREATE TABLE Orders (Id INTEGER PRIMARY KEY, CustomerId INTEGER NOT NULL, ' +
    'Total DECIMAL(10,2), OrderDate DATE)');
  C := TSqlTables.Get<TCustomer>('c');
  O := TSqlTables.Get<TOrders>('o');
  var Customers := TSqlTables.Get<TCustomer>;
  var Orders := TSqlTables.Get<TOrders>;
  var Created: TDateTime := EncodeDate(2026, 1, 15);
  var Day: TDate := EncodeDate(2026, 2, 1);
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(Customers.Table).Value(Customers.Name, 'Anne')
    .Value(Customers.City, 'Aarhus').Value(Customers.Country, 'DK').Value(Customers.Created, Created));
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(Customers.Table).Value(Customers.Name, 'Bo')
    .Value(Customers.City, 'Odense').Value(Customers.Country, 'DK').Value(Customers.Created, Created));
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(Customers.Table).Value(Customers.Name, 'Carl')
    .ValueNull(Customers.City).Value(Customers.Country, 'SE').Value(Customers.Created, Created));
  for var Pair in ['1:1500', '1:200', '2:3000'] do
    TSqlFireDAC.Execute(FConnection, TSql.InsertInto(Orders.Table)
      .Value(Orders.CustomerId, StrToInt(Pair.Split([':'])[0]))
      .Value(Orders.Total, StrToInt(Pair.Split([':'])[1])).Value(Orders.OrderDate, Day));
end;

procedure TGuideTests.TearDown;
begin
  FConnection.Free;
end;

/// The first column of every row, comma separated.
function TGuideTests.Rows(const AStatement: ISqlStatement): string;
begin
  var Found: TArray<string> := nil;
  var Query := TSqlFireDAC.Open(FConnection, AStatement);
  try
    while not Query.Eof do
    begin
      Found := Found + [Query.Fields[0].AsString];
      Query.Next;
    end;
  finally
    Query.Free;
  end;
  Result := string.Join(',', Found);
end;

procedure TGuideTests.RecordsMatchTheSchema;
begin
  TSqlValidation.Check(TSqlFireDAC.Metadata(FConnection), [TypeInfo(TCustomer), TypeInfo(TOrders)]);
  // the same without the list: every table record of the unit
  TSqlValidation.CheckAll(TSqlFireDAC.Metadata(FConnection), ['Shop.Schema']);
end;

procedure TGuideTests.FirstQuery;
begin
  var CityFilter := '';
  var Names: TArray<string> := nil;
  var Q := TSqlFireDAC.Open(FConnection,
    TSql.Select([C.Name, C.City, O.Total])
      .From(C.Table)
      .Join(O.Table).On(O.CustomerId = C.Id)
      .Where(TSql.AllOf([C.Country = 'DK', O.Total > 1000]))
      .WhereIf(CityFilter <> '', C.City = CityFilter)
      .OrderBy(C.Name));
  try
    while not Q.Eof do
    begin
      Names := Names + [Q.FieldByName(C.Name.AsName).AsString];
      Q.Next;
    end;
  finally
    Q.Free;
  end;
  Assert.AreEqual('Anne,Bo', string.Join(',', Names));
end;

procedure TGuideTests.LongLists;
begin
  var Ids: TArray<Integer>;
  SetLength(Ids, 5000);
  for var I := 0 to High(Ids) do
    Ids[I] := I + 1;
  Assert.AreEqual('Anne,Bo,Carl', Rows(TSql.Select([C.Name]).From(C.Table).Where(C.Id.IsIn(Ids)).OrderBy(C.Id)));
end;

procedure TGuideTests.LookupByKey;
begin
  var CustomerId := 2;
  var Q := TSqlFireDAC.Open(FConnection, TSql.SelectFrom(C.Table).Where(C.Id = CustomerId));
  try
    Assert.AreEqual('Bo', Q.FieldByName(C.Name.AsName).AsString);
  finally
    Q.Free;
  end;
end;

procedure TGuideTests.Conditions;
begin
  Assert.AreEqual('Anne', Rows(TSql.Select([C.Name]).From(C.Table)
    .Where((C.Country = 'DK') and (C.City <> 'Odense'))));
  Assert.AreEqual('Anne,Bo', Rows(TSql.Select([C.Name]).From(C.Table)
    .Where(TSql.AnyOf([C.City = 'Aarhus', C.City = 'Odense'])).OrderBy(C.Name)));
  Assert.AreEqual('Anne,Carl', Rows(TSql.Select([C.Name]).From(C.Table)
    .Where(C.Id.IsIn([1, 3])).OrderBy(C.Name)));
  Assert.AreEqual('1500', Rows(TSql.Select([O.Total]).From(O.Table).Where(O.Total.Between(1000, 2000))));
  Assert.AreEqual('Anne', Rows(TSql.Select([C.Name]).From(C.Table).Where(C.Name.StartsWith('An'))));
  Assert.AreEqual('Carl', Rows(TSql.Select([C.Name]).From(C.Table).Where(not C.Name.Like('%n%') and
    not C.Name.Contains('o'))));
  Assert.AreEqual('', Rows(TSql.Select([C.Name]).From(C.Table).Where(C.Id.IsIn([]))));
  Assert.AreEqual('Anne', Rows(TSql.Select([C.Name]).From(C.Table).Where(C.City = 'Aarhus')
    .Where(C.Country = 'DK')));
end;

procedure TGuideTests.OptionalFilters;
begin
  var NameText := 'B';
  var DanishOnly := True;
  var Filter: TSqlCondition;                  // starts empty
  if NameText <> '' then
    Filter := Filter and C.Name.StartsWith(NameText);
  if DanishOnly then
    Filter := Filter and (C.Country = 'DK');
  Assert.AreEqual('Bo', Rows(TSql.Select([C.Name]).From(C.Table).Where(Filter)));
  var Empty: TSqlCondition;
  Assert.AreEqual('SELECT c.* FROM Customer c', TSql.SelectFrom(C.Table).Where(Empty).AsSql(SQLiteDialect));
end;

procedure TGuideTests.ResultNames;
begin
  var OrderId := O.Id.Named('OrderId');
  var Q := TSqlFireDAC.Open(FConnection,
    TSql.Select([C.Id, OrderId])
      .From(C.Table)
      .Join(O.Table).On(O.CustomerId = C.Id)
      .OrderBy(O.Id));
  try
    Assert.AreEqual(1, Q.FieldByName(OrderId.AsName).AsInteger);
  finally
    Q.Free;
  end;
  var Twice := TSql.Select([C.Id, O.Id]).From(C.Table).Join(O.Table).On(O.CustomerId = C.Id);
  CheckRaises(procedure begin Twice.Build(SQLiteDialect); end, 'Named');
  // a left join keeps customers without orders
  Assert.AreEqual('Carl', Rows(TSql.Select([C.Name]).From(C.Table)
    .LeftJoin(O.Table).On(O.CustomerId = C.Id).Where(O.Id.IsNull)));
end;

procedure TGuideTests.Subqueries;
begin
  // customers that have an order over 2000: the subquery refers to the outer customer
  Assert.AreEqual('Bo', Rows(TSql.Select([C.Name]).From(C.Table).Where(TSql.Exists(
    TSql.SelectFrom(O.Table).Where((O.CustomerId = C.Id) and (O.Total > 2000))))));
  // customers without orders
  Assert.AreEqual('Carl', Rows(TSql.Select([C.Name]).From(C.Table).Where(TSql.NotExists(
    TSql.SelectFrom(O.Table).Where(O.CustomerId = C.Id)))));
  // the ids a subquery selects
  Assert.AreEqual('Anne,Bo', Rows(TSql.Select([C.Name]).From(C.Table).Where(C.Id.IsIn(
    TSql.Select([O.CustomerId]).From(O.Table).Where(O.Total > 1000))).OrderBy(C.Name)));
  Assert.AreEqual('Carl', Rows(TSql.Select([C.Name]).From(C.Table).Where(C.Id.NotIn(
    TSql.Select([O.CustomerId]).From(O.Table)))));
  // the same table inside the subquery needs its own alias
  var Other := TSqlTables.Get<TOrders>('o2');
  Assert.AreEqual('Anne', Rows(TSql.Select([C.Name]).From(C.Table).Where(TSql.Exists(
    TSql.SelectFrom(O.Table).Where((O.CustomerId = C.Id) and (O.Total > 1000) and TSql.Exists(
      TSql.SelectFrom(Other.Table).Where((Other.CustomerId = O.CustomerId) and (Other.Total < 300))))))));
  // in UPDATE and DELETE the subquery refers to the table being changed
  var Plain := TSqlTables.Get<TCustomer>;
  Assert.AreEqual(1, TSqlFireDAC.Execute(FConnection, TSql.Update(Plain.Table).SetValue(Plain.City, 'Odense')
    .Where(TSql.Exists(TSql.SelectFrom(O.Table).Where((O.CustomerId = Plain.Id) and (O.Total > 2000))))));
  Assert.AreEqual(1, TSqlFireDAC.Execute(FConnection, TSql.DeleteFrom(Plain.Table).Where(TSql.NotExists(
    TSql.SelectFrom(O.Table).Where(O.CustomerId = Plain.Id)))));
  // a subquery has no OrderBy, Skip or Take, and IsIn needs exactly one column
  var Sorted := TSql.SelectFrom(C.Table).Where(TSql.Exists(
    TSql.SelectFrom(O.Table).Where(O.CustomerId = C.Id).OrderBy(O.Id)));
  CheckRaises(procedure begin Sorted.Build(SQLiteDialect); end, 'OrderBy');
end;

procedure TGuideTests.Grouping;
begin
  var Orders := O.Id.Count.Named('Orders');
  var Revenue := O.Total.Sum.Named('Revenue');
  var Q := TSqlFireDAC.Open(FConnection,
    TSql.Select([C.Name, Orders, Revenue])
      .From(C.Table)
      .Join(O.Table).On(O.CustomerId = C.Id)
      .GroupBy([C.Name])
      .Having(O.Total.Sum > 1000)
      .OrderByDesc(Revenue));
  try
    Assert.AreEqual('Bo', Q.FieldByName(C.Name.AsName).AsString);
    Assert.AreEqual(1, Q.FieldByName(Orders.AsName).AsInteger);
    Assert.AreEqual(3000, Q.FieldByName(Revenue.AsName).AsInteger);
    Assert.AreEqual(2, Q.RecordCount);
  finally
    Q.Free;
  end;
  Assert.AreEqual('3', Rows(TSql.Select([TSql.CountAll.Named('N')]).From(C.Table)));
  Assert.AreEqual('2', Rows(TSql.Select([O.CustomerId.CountDistinct.Named('N')]).From(O.Table)));
end;

procedure TGuideTests.PagingAndDistinct;
begin
  Assert.AreEqual('Bo,Carl', Rows(TSql.Select([C.Name]).From(C.Table)
    .OrderBy(C.Name).OrderBy(C.Id).Skip(1).Take(2)));
  var Unordered: ISqlStatement := TSql.SelectFrom(C.Table).Skip(1);
  CheckRaises(procedure begin Unordered.Build(SQLiteDialect); end, 'OrderBy');
  Assert.AreEqual('DK,SE', Rows(TSql.SelectDistinct([C.Country]).From(C.Table).OrderBy(C.Country)));
  Assert.AreEqual('1,2', Rows(TSql.SelectDistinctFrom(C.Table)
    .Join(O.Table).On(O.CustomerId = C.Id).OrderBy(C.Id)));
end;

procedure TGuideTests.Changes;
begin
  var NewId: Integer := TSqlFireDAC.InsertReturningKey(FConnection,
    TSql.InsertInto(C.Table).Value(C.Name, 'Acme').Value(C.City, 'Aarhus'));
  Assert.AreEqual(4, NewId);
  Assert.AreEqual(1, TSqlFireDAC.Execute(FConnection,
    TSql.Update(O.Table).SetValue(O.Total, O.Total + 25).Where(O.Id = 1)));
  Assert.AreEqual('1525', Rows(TSql.Select([O.Total]).From(O.Table).Where(O.Id = 1)));
  Assert.AreEqual(1, TSqlFireDAC.Execute(FConnection,
    TSql.Update(C.Table).SetNull(C.City).Where(C.Id = NewId)));
  var CutOffDate: TDate := EncodeDate(2026, 3, 1);
  Assert.AreEqual(3, TSqlFireDAC.Execute(FConnection,
    TSql.DeleteFrom(O.Table).Where(O.OrderDate < CutOffDate)));
  Assert.AreEqual(4, TSqlFireDAC.Execute(FConnection, TSql.DeleteFrom(C.Table).AllRows));
end;

procedure TGuideTests.ServerTime;
begin
  Assert.AreEqual(1, TSqlFireDAC.Execute(FConnection,
    TSql.InsertInto(C.Table).Value(C.Name, 'Acme').Value(C.Created, TSql.UtcNow)));
  Assert.AreEqual(1, TSqlFireDAC.Execute(FConnection,
    TSql.Update(C.Table).SetValue(C.Created, TSql.UtcNow).Where(C.Id = 1)));
  var Query := TSqlFireDAC.Open(FConnection, TSql.SelectFrom(C.Table).Where(C.Created <= TSql.UtcNow));
  try
    Assert.AreEqual(4, Integer(Query.RecordCount));
  finally
    Query.Free;
  end;
end;

procedure TGuideTests.SafetyRails;
begin
  var Filter: TSqlCondition;                  // nothing was added to it
  var Delete: ISqlStatement := TSql.DeleteFrom(C.Table).Where(Filter);
  var Connection := FConnection;
  CheckRaises(procedure begin TSqlFireDAC.Execute(Connection, Delete); end, 'AllRows');
  Assert.AreEqual('3', Rows(TSql.Select([TSql.CountAll.Named('N')]).From(C.Table)));
end;

procedure TGuideTests.OneQueryManyTimes;
begin
  var Query := TFDQuery.Create(nil);
  try
    Query.Connection := FConnection;
    for var CustomerName in ['Dan', 'Eve'] do
    begin
      TSqlFireDAC.Apply(Query, TSql.InsertInto(C.Table).Value(C.Name, CustomerName));
      Query.ExecSQL;
    end;
  finally
    Query.Free;
  end;
  Assert.AreEqual('5', Rows(TSql.Select([TSql.CountAll.Named('N')]).From(C.Table)));
end;

procedure TGuideTests.PreparedStatement;
begin
  var Query := TFDQuery.Create(nil);
  try
    Query.Connection := FConnection;
    // one INSERT, rendered once, run for every row
    var Name := TSql.Param<string>;
    var City := TSql.Param<string>;
    var Insert := TSqlFireDAC.Prepare(Query,
      TSql.InsertInto(C.Table).Value(C.Name, Name).Value(C.City, City));
    for var Row in ['Dan:Viborg', 'Eve:Skagen'] do
    begin
      Insert.SetValue(Name, Row.Split([':'])[0]);
      Insert.SetValue(City, Row.Split([':'])[1]);
      Insert.ExecSQL;
    end;
    Assert.AreEqual('5', Rows(TSql.Select([TSql.CountAll.Named('N')]).From(C.Table)));

    // an UPDATE by key, and a lookup by key, in the same way
    var Id := TSql.Param<Integer>;
    var Update := TSqlFireDAC.Prepare(Query, TSql.Update(C.Table).SetValue(C.City, City).Where(C.Id = Id));
    for var Key in [1, 2] do
    begin
      Update.SetValue(City, 'Roskilde');
      Update.SetValue(Id, Key);
      Update.ExecSQL;
    end;
    Assert.AreEqual('2', Rows(TSql.Select([TSql.CountAll.Named('N')]).From(C.Table).Where(C.City = 'Roskilde')));

    var Lookup := TSqlFireDAC.Prepare(Query, TSql.SelectFrom(C.Table).Where(C.Id = Id));
    Lookup.SetValue(Id, 4);
    Lookup.Open;
    Assert.AreEqual('Dan', Query.FieldByName(C.Name.AsName).AsString);

    // NULL is set with SetNull
    var Clear := TSqlFireDAC.Prepare(Query, TSql.Update(C.Table).SetValue(C.City, City).Where(C.Id = Id));
    Clear.SetNull(City);
    Clear.SetValue(Id, 4);
    Clear.ExecSQL;
    Assert.AreEqual('1', Rows(TSql.Select([TSql.CountAll.Named('N')]).From(C.Table).Where(C.City.IsNull and (C.Id = 4))));
  finally
    Query.Free;
  end;
end;

procedure TGuideTests.TablesWithTheSameColumns;
begin
  FConnection.ExecSQL('CREATE TABLE OrdersArchive (Id INTEGER PRIMARY KEY, CustomerId INTEGER NOT NULL, ' +
    'Total DECIMAL(10,2), OrderDate DATE)');
  TSqlValidation.Check(TSqlFireDAC.Metadata(FConnection), [TypeInfo(TOrders), TypeInfo(TOrdersArchive)]);
  var Archive := OrderColumns(True);
  var Day: TDate := EncodeDate(2025, 2, 1);
  TSqlFireDAC.Execute(FConnection, TSql.InsertInto(Archive.Table).Value(Archive.CustomerId, 2)
    .Value(Archive.Total, 4000).Value(Archive.OrderDate, Day));

  var Limit: Currency := 1000;
  for var Archived in [False, True] do
  begin
    var Columns := OrderColumns(Archived);
    var Large := TSql.Select([Columns.Total]).From(Columns.Table).Where(Columns.Total > Limit).OrderBy(Columns.Total);
    if Archived then
      Assert.AreEqual('4000', Rows(Large))
    else
      Assert.AreEqual('1500,3000', Rows(Large));
  end;
  Assert.AreEqual('SELECT o.* FROM OrdersArchive o', TSql.SelectFrom(Archive.Table).AsSql(SQLiteDialect), False);
  // a column that the function forgets is noticed when a query uses it
  var Forgotten: TOrderColumns := Default(TOrderColumns);
  Forgotten.Table := Archive.Table;
  var Query: ISqlStatement := TSql.Select([Forgotten.Total]).From(Forgotten.Table);
  CheckRaises(procedure begin Query.Build(SQLiteDialect); end, '');
end;

procedure TGuideTests.RawSql;
begin
  Assert.AreEqual('Anne,Carl', Rows(TSql.Select([C.Name]).From(C.Table)
    .Where(TSql.Raw('length(c.Name) > ?', [2])).OrderBy(C.Name)));
  Assert.AreEqual('ANNE', Rows(TSql.Select([TSql.Raw('upper(c.Name)', []).Named('Shout')])
    .From(C.Table).Where(C.Id = 1)));
end;

procedure TGuideTests.SeeingTheSql;
begin
  var Customers := TSqlTables.Get<TCustomer>('c');
  var Query := TSql.SelectFrom(Customers.Table).Where(Customers.City = 'Aarhus');
  Assert.AreEqual('SELECT c.* FROM Customer c WHERE c.City = :p1', Query.AsSql(SqlServerDialect), False);
  Assert.AreEqual('SELECT c.* FROM Customer c WHERE c.City = :p1' + sLineBreak +
    ':p1 ftWideString size=4000 value=''Aarhus''', Query.DebugText(SqlServerDialect), False);
  Assert.IsTrue(Pos('size=30', Query.DebugText(SQLiteDialect, TSqlFireDAC.Metadata(FConnection))) > 0,
    Query.DebugText(SQLiteDialect, TSqlFireDAC.Metadata(FConnection)));
end;

procedure TGuideTests.NullsEnumsAndDates;
begin
  Assert.AreEqual('Carl', Rows(TSql.Select([C.Name]).From(C.Table).Where(C.City.IsNull)));
  var Kind := ckCompany;
  Assert.AreEqual('Anne', Rows(TSql.Select([C.Name]).From(C.Table).Where(C.Id = Ord(Kind))));
  var Day: TDate := EncodeDate(2026, 2, 1);
  Assert.AreEqual('3', Rows(TSql.Select([TSql.CountAll.Named('N')]).From(O.Table).Where(O.OrderDate = Day)));
  var Since: TDateTime := EncodeDate(2026, 1, 1);
  Assert.AreEqual('3', Rows(TSql.Select([TSql.CountAll.Named('N')]).From(C.Table).Where(C.Created >= Since)));
end;

procedure TGuideTests.DanishSpellings;
begin
  var Text := 'Århus';
  var Filter: TSqlCondition := C.City.StartsWith(Text) or
    C.City.StartsWith(StringReplace(Text, 'Å', 'Aa', [rfReplaceAll]));
  Assert.AreEqual('Anne', Rows(TSql.Select([C.Name]).From(C.Table).Where(Filter)));
end;

initialization
  TDUnitX.RegisterTestFixture(TGuideTests);

end.
