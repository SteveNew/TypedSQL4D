{*
 * Test.FireDAC.Subqueries
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * CheckSubqueries — one scenario for IsIn / NotIn / Exists / NotExists in SELECT, UPDATE and DELETE, run
 * by every integration suite against its own database.
 *}

unit Test.FireDAC.Subqueries;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, TypedSql;

type
  /// <summary>What the scenario needs of an adapter, so that FireDAC and ADO run the same checks.</summary>
  TSubqueryAdapter = record
    /// <summary>Runs an insert and returns the key it created.</summary>
    InsertReturningKey: TFunc<ISqlInsert, Int64>;
    /// <summary>Runs an insert, update or delete and returns the rows it changed.</summary>
    Execute: TFunc<ISqlStatement, Integer>;
    /// <summary>Runs a select whose first field is an integer and returns that value of the first row.</summary>
    ScalarInteger: TFunc<ISqlStatement, Integer>;
  end;

/// <summary>Adds three customers (A with two orders, B with one, C with none) to empty tables and runs the
/// subquery forms against them, asserting the rows each returns. AOrderCustomer and AOrderTotal are columns
/// of AOrders; ACustomerKey and ACustomerName are columns of ACustomers. Leaves the customer table
/// changed: call it on a freshly created schema.</summary>
procedure CheckSubqueries(const AConnection: TFDConnection; const ACustomers: TSqlTable;
  const ACustomerKey, ACustomerName: string; const AOrders: TSqlTable; const AOrderCustomer, AOrderTotal: string);
/// <summary>The same scenario through any adapter.</summary>
procedure CheckSubqueriesWith(const AAdapter: TSubqueryAdapter; const ACustomers: TSqlTable;
  const ACustomerKey, ACustomerName: string; const AOrders: TSqlTable; const AOrderCustomer, AOrderTotal: string);

implementation

uses
  DUnitX.TestFramework, TypedSql.Expressions, TypedSql.FireDAC;

procedure CheckSubqueries(const AConnection: TFDConnection; const ACustomers: TSqlTable;
  const ACustomerKey, ACustomerName: string; const AOrders: TSqlTable; const AOrderCustomer, AOrderTotal: string);
begin
  var Adapter: TSubqueryAdapter;
  Adapter.InsertReturningKey := function(AInsert: ISqlInsert): Int64
    begin
      Result := TSqlFireDAC.InsertReturningKey(AConnection, AInsert);
    end;
  Adapter.Execute := function(AStatement: ISqlStatement): Integer
    begin
      Result := TSqlFireDAC.Execute(AConnection, AStatement);
    end;
  Adapter.ScalarInteger := function(AStatement: ISqlStatement): Integer
    begin
      var Query := TSqlFireDAC.Open(AConnection, AStatement);
      try
        Result := Query.Fields[0].AsInteger;
      finally
        Query.Free;
      end;
    end;
  CheckSubqueriesWith(Adapter, ACustomers, ACustomerKey, ACustomerName, AOrders, AOrderCustomer, AOrderTotal);
end;

procedure CheckSubqueriesWith(const AAdapter: TSubqueryAdapter; const ACustomers: TSqlTable;
  const ACustomerKey, ACustomerName: string; const AOrders: TSqlTable; const AOrderCustomer, AOrderTotal: string);

  function CountRows(const ATable: TSqlTable; const AFilter: TSqlCondition): Integer;
  begin
    Result := AAdapter.ScalarInteger(TSql.Select([TSql.CountAll.Named('Total')]).From(ATable).Where(AFilter));
  end;

begin
  var Cust := ACustomers;
  var Ord := TSqlTable.Create(AOrders.Name, 'o');
  var Ord2 := TSqlTable.Create(AOrders.Name, 'o2');
  var Ids: TArray<Int64>;
  SetLength(Ids, 3);
  var Names: TArray<string> := ['A', 'B', 'C'];
  for var I := 0 to 2 do
    Ids[I] := AAdapter.InsertReturningKey(
      TSql.InsertInto(Cust).Value(Cust.Column(ACustomerName), Names[I]));
  var Totals: TArray<Integer> := [100, 300, 50];
  var Owners: TArray<Integer> := [0, 0, 1];
  for var I := 0 to 2 do
    AAdapter.Execute(TSql.InsertInto(AOrders)
      .Value(AOrders.Column(AOrderCustomer), Integer(Ids[Owners[I]])).Value(AOrders.Column(AOrderTotal), Totals[I]));

  var Empty: TSqlCondition;
  var Key := Cust.Column(ACustomerKey);
  var Big := TSql.SelectFrom(Ord).Where((Ord.Column(AOrderCustomer) = Key) and (Ord.Column(AOrderTotal) > 200));

  Assert.AreEqual(1, CountRows(Cust, TSql.Exists(Big)), 'Exists, correlated, a value inside');
  Assert.AreEqual(2, CountRows(Cust, TSql.NotExists(Big)), 'NotExists, correlated');
  Assert.AreEqual(1, CountRows(Cust, TSql.Exists(
    TSql.SelectFrom(Ord).Where((Ord.Column(AOrderCustomer) = Key) and (Ord.Column(AOrderTotal) < 60)))),
    'Exists, a second row of orders');
  Assert.AreEqual(2, CountRows(Cust, Key.IsIn(
    TSql.Select([Ord.Column(AOrderCustomer)]).From(Ord))), 'IsIn, uncorrelated');
  Assert.AreEqual(1, CountRows(Cust, Key.NotIn(
    TSql.Select([Ord.Column(AOrderCustomer)]).From(Ord))), 'NotIn, uncorrelated');
  Assert.AreEqual(1, CountRows(Cust, Key.IsIn(
    TSql.Select([Ord.Column(AOrderCustomer)]).From(Ord).Where(Ord.Column(AOrderTotal) > 200))), 'IsIn with a value');
  // values on both sides, numbered in text order
  Assert.AreEqual(2, CountRows(Cust, (Cust.Column(ACustomerName) = 'C') or TSql.Exists(
    TSql.SelectFrom(Ord).Where((Ord.Column(AOrderCustomer) = Key) and (Ord.Column(AOrderTotal) > 200)))),
    'a value before and inside');
  // two levels, and the same table inside again with its own alias
  Assert.AreEqual(1, CountRows(Cust, TSql.Exists(
    TSql.SelectFrom(Ord).Where((Ord.Column(AOrderCustomer) = Key) and TSql.Exists(
      TSql.SelectFrom(Ord2).Where((Ord2.Column(AOrderCustomer) = Ord.Column(AOrderCustomer)) and
        (Ord2.Column(AOrderTotal) > 200)))))), 'nested');
  // two subqueries that use the same alias one after the other
  Assert.AreEqual(2, CountRows(Cust, TSql.Exists(Big) or TSql.Exists(
    TSql.SelectFrom(Ord).Where((Ord.Column(AOrderCustomer) = Key) and (Ord.Column(AOrderTotal) < 60)))),
    'sibling subqueries with the same alias');

  // UPDATE and DELETE name their target without an alias: the subquery refers to it by its table name
  Assert.AreEqual(1, AAdapter.Execute(TSql.Update(Cust)
    .SetValue(Cust.Column(ACustomerName), 'A big spender').Where(TSql.Exists(Big))), 'update');
  Assert.AreEqual(1, CountRows(Cust, Cust.Column(ACustomerName) = 'A big spender'), 'updated row');
  Assert.AreEqual(1, AAdapter.Execute(TSql.DeleteFrom(Cust).Where(TSql.NotExists(
    TSql.SelectFrom(Ord).Where(Ord.Column(AOrderCustomer) = Key)))), 'delete');
  Assert.AreEqual(2, CountRows(Cust, Empty), 'rows left');
end;

end.
