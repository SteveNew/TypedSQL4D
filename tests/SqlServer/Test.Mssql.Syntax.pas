{*
 * Test.Mssql.Syntax
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TMssqlSyntaxTests — statements in SQL clause order through both drivers against SQL Server.
 *}

unit Test.Mssql.Syntax;

interface

uses
  System.SysUtils, Data.DB, FireDAC.Comp.Client, Data.Win.ADODB, DUnitX.TestFramework, TypedSql,
  Test.Mssql.Support;

type
  [TestFixture]
  TMssqlSyntaxTests = class
  private
    FFireDAC: TFDConnection;
    FAdo: TADOConnection;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] [TestCase('ADO', 'True')] [TestCase('FireDAC', 'False')]
    procedure SelectInSqlOrder(AUseAdo: Boolean);
    [Test] procedure SubqueriesInSelectUpdateAndDelete;
    [Test] procedure SubqueriesThroughAdo;
    [Test] procedure BothAdaptersTellTheDialect;
    [Test] procedure BothAdaptersReturnTheKeyAsInt64;
  end;

implementation

uses
  System.Rtti, TypedSql.Dialects, TypedSql.FireDAC, TypedSql.ADO, Test.FireDAC.Subqueries;

procedure TMssqlSyntaxTests.SubqueriesInSelectUpdateAndDelete;
begin
  CheckSubqueries(FFireDAC, TSqlTables.Get<TCustomer>.Table, 'Id', 'Name', TSqlTables.Get<TOrders>.Table,
    'CustomerId', 'Total');
end;

procedure TMssqlSyntaxTests.BothAdaptersTellTheDialect;
begin
  Assert.IsTrue(TSqlFireDAC.Dialect(FFireDAC).Kind = sdSqlServer, 'FireDAC');
  Assert.IsTrue(TSqlADO.Dialect(FAdo).Kind = sdSqlServer, 'ADO');
end;

procedure TMssqlSyntaxTests.BothAdaptersReturnTheKeyAsInt64;
begin
  var Context := TRttiContext.Create;
  try
    Assert.AreEqual('Int64', Context.GetType(TSqlFireDAC).GetMethod('InsertReturningKey').ReturnType.Name, 'FireDAC');
    Assert.AreEqual('Int64', Context.GetType(TSqlADO).GetMethod('InsertReturningKey').ReturnType.Name, 'ADO');
  finally
    Context.Free;
  end;
end;

procedure TMssqlSyntaxTests.SubqueriesThroughAdo;
begin
  var Adapter: TSubqueryAdapter;
  Adapter.InsertReturningKey := function(AInsert: ISqlInsert): Int64
    begin
      Result := TSqlADO.InsertReturningKey(FAdo, AInsert);
    end;
  Adapter.Execute := function(AStatement: ISqlStatement): Integer
    begin
      Result := TSqlADO.Execute(FAdo, AStatement);
    end;
  Adapter.ScalarInteger := function(AStatement: ISqlStatement): Integer
    begin
      var Query := TSqlADO.Open(FAdo, AStatement);
      try
        Result := Query.Fields[0].AsInteger;
      finally
        Query.Free;
      end;
    end;
  CheckSubqueriesWith(Adapter, TSqlTables.Get<TCustomer>.Table, 'Id', 'Name', TSqlTables.Get<TOrders>.Table,
    'CustomerId', 'Total');
end;

procedure TMssqlSyntaxTests.Setup;
begin
  RecreateSchema;
  FFireDAC := OpenFireDAC;
  FAdo := OpenADO;
end;

procedure TMssqlSyntaxTests.TearDown;
begin
  FAdo.Free;
  FFireDAC.Free;
end;

procedure TMssqlSyntaxTests.SelectInSqlOrder(AUseAdo: Boolean);
begin
  var C := TSqlTables.Get<TCustomer>('c');
  var O := TSqlTables.Get<TOrders>('o');
  for var Name in ['Anne', 'Bo', 'Carl'] do
  begin
    var Id := TSqlFireDAC.InsertReturningKey(FFireDAC, TSql.InsertInto(C.Table).Value(C.Name, Name));
    TSqlFireDAC.Execute(FFireDAC, TSql.InsertInto(O.Table).Value(O.CustomerId, Id).Value(O.Total, 100));
  end;
  var Query: ISqlStatement := TSql.Select([C.Name, O.Total.Sum.Named('Revenue')])
    .From(C.Table)
    .Join(O.Table).On(O.CustomerId = C.Id)
    .Where(TSql.AnyOf([C.Name = 'Anne', C.Name = 'Carl']))
    .GroupBy([C.Name])
    .Having(O.Total.Sum > 1)
    .OrderBy(C.Name)
    .Skip(1).Take(5);
  var Data: TDataSet;
  if AUseAdo then
    Data := TSqlADO.Open(FAdo, Query)
  else
    Data := TSqlFireDAC.Open(FFireDAC, Query);
  try
    Assert.AreEqual(1, Data.RecordCount);
    Assert.AreEqual('Carl', Data.FieldByName(C.Name.AsName).AsString);
    Assert.AreEqual(100, Data.FieldByName('Revenue').AsInteger);
  finally
    Data.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TMssqlSyntaxTests);

end.
