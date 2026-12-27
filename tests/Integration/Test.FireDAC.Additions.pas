{*
 * Test.FireDAC.Additions
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TSQLiteAdditionTests — ValueNull, SetNull, AnyOf and COUNT(DISTINCT) against SQLite.
 *}

unit Test.FireDAC.Additions;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, DUnitX.TestFramework, TypedSql, Test.FireDAC.Support;

type
  [TestFixture]
  TSQLiteAdditionTests = class
  public
    [Test] procedure NullsAndDistinctCountsRoundTrip;
    [Test] procedure CurrencyWithoutAColumnComparesAsANumber;
    [Test] procedure SubqueriesInSelectUpdateAndDelete;
  end;

implementation

uses
  TypedSql.FireDAC, Test.FireDAC.Subqueries;

procedure TSQLiteAdditionTests.SubqueriesInSelectUpdateAndDelete;
begin
  var Connection := MemoryDatabase;
  try
    CheckSubqueries(Connection, TSqlTables.Get<TCustomer>.Table, 'Id', 'Name', TSqlTables.Get<TOrders>.Table,
      'CustomerId', 'Total');
  finally
    Connection.Free;
  end;
end;

procedure TSQLiteAdditionTests.NullsAndDistinctCountsRoundTrip;
begin
  var Connection := MemoryDatabase;
  try
    var C := TSqlTables.Get<TCustomer>;
    for var City in ['Aarhus', 'Aarhus', 'Odense'] do
      TSqlFireDAC.Execute(Connection, TSql.InsertInto(C.Table).Value(C.Name, City + '1').Value(C.City, City));
    TSqlFireDAC.Execute(Connection, TSql.InsertInto(C.Table).Value(C.Name, 'none').ValueNull(C.City));
    Assert.AreEqual(1, TSqlFireDAC.Execute(Connection,
      TSql.Update(C.Table).SetNull(C.City).Where(C.City = 'Odense')));
    var Counts := TSqlFireDAC.Open(Connection, TSql.Select([TSql.CountAll.Named('Total'),
        C.City.Count.Named('WithCity'), C.City.CountDistinct.Named('Cities')])
      .From(C.Table).Where(TSql.AnyOf([C.City.IsNull, C.City = 'Aarhus'])));
    try
      Assert.AreEqual(4, Counts.FieldByName('Total').AsInteger);
      Assert.AreEqual(2, Counts.FieldByName('WithCity').AsInteger);
      Assert.AreEqual(1, Counts.FieldByName('Cities').AsInteger);
    finally
      Counts.Free;
    end;
  finally
    Connection.Free;
  end;
end;

procedure TSQLiteAdditionTests.CurrencyWithoutAColumnComparesAsANumber;
begin
  var Connection := MemoryDatabase;
  try
    var O := TSqlTables.Get<TOrders>;
    for var Total in [200, 1500] do
      TSqlFireDAC.Execute(Connection, TSql.InsertInto(O.Table).Value(O.CustomerId, 1).Value(O.Total, Total));
    // none of these values has a column to take its type from; Delphi makes the first a Currency
    var Money: Currency := 1000.5;
    var Filters: TArray<TSqlCondition> := [O.Total.Field.Sum > 1000.5, O.Total.Field.Sum > Variant(Money),
      TSql.Raw('SUM(Total) > ?', [Money])];
    for var I := 0 to High(Filters) do
    begin
      var Q := TSqlFireDAC.Open(Connection,
        TSql.Select([O.CustomerId]).From(O.Table).GroupBy([O.CustomerId]).Having(Filters[I]));
      try
        Assert.AreEqual(1, Q.RecordCount, 'filter ' + I.ToString);
      finally
        Q.Free;
      end;
    end;
  finally
    Connection.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TSQLiteAdditionTests);

end.
