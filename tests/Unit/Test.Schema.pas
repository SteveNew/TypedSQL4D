{*
 * Test.Schema
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TSchemaTests — records filled through RTTI, used only through the TypedSql facade.
 *}

unit Test.Schema;

interface

uses
  System.SysUtils, DUnitX.TestFramework, TypedSql, TypedSql.Expressions;

type
  [Table('Customer')]
  TCustomer = record
    Table: TSqlTable;
    Id: TSqlColumn<Integer>;
    Name, City, Country: TSqlColumn<string>;
    [Column('created_at')] Created: TSqlColumn<TDateTime>;
  end;

  [Table('Orders')]
  TOrders = record
    Table: TSqlTable;
    Id, CustomerId: TSqlColumn<Integer>;
    Total: TSqlColumn<Currency>;
    OrderDate: TSqlColumn<TDate>;
  end;

  [Table('Item')]
  TItem = record
    Table: TSqlTable;
    &Type: TSqlColumn<string>;
  end;

  TNoAttribute = record
    Table: TSqlTable;
  end;

  [Table('X')]
  TNoTableField = record
    Id: TSqlField;
  end;

  [Table('X')]
  TWrongField = record
    Table: TSqlTable;
    Count: Integer;
  end;

  [TestFixture]
  TSchemaTests = class
  public
    [Test] procedure FillsTableAndFields;
    [Test] procedure AliasIsOptional;
    [Test] procedure ReservedWordFields;
    [Test] procedure InstancesAreIndependent;
    [Test] procedure InvalidRecordsRaise;
    [Test] procedure DesignExamples;
    [Test] procedure ReadsResultsByField;
    [Test] procedure CanBeCalledFromSeveralThreads;
  end;

implementation

uses
  System.Variants, System.Classes, System.Threading, Data.DB, Datasnap.DBClient, MidasLib,
  TypedSql.Dialects, Test.Support;

procedure TSchemaTests.FillsTableAndFields;
begin
  var C := TSqlTables.Get<TCustomer>('c');
  Assert.AreEqual('Customer', C.Table.Name);
  Assert.AreEqual('c', C.Table.Alias);
  Assert.AreEqual('SELECT c.Id, c.Name, c.City, c.Country, c.created_at FROM Customer c',
    TSql.Select([C.Id, C.Name, C.City, C.Country, C.Created]).From(C.Table)
      .Build(SqlServerDialect).Text, False);
end;

procedure TSchemaTests.AliasIsOptional;
begin
  var C := TSqlTables.Get<TCustomer>;
  Assert.AreEqual('SELECT Customer.* FROM Customer WHERE Customer.Id = :p1',
    TSql.SelectFrom(C.Table).Where(C.Id = 1).Build(SQLiteDialect).Text, False);
end;

procedure TSchemaTests.ReservedWordFields;
begin
  var I := TSqlTables.Get<TItem>('i');
  Assert.AreEqual('Type', I.&Type.AsName);
end;

procedure TSchemaTests.InstancesAreIndependent;
begin
  var E := TSqlTables.Get<TCustomer>('e');
  var M := TSqlTables.Get<TCustomer>('m');
  Assert.AreEqual('e', E.Table.Alias);
  Assert.AreEqual('SELECT e.Name, m.Name AS Boss FROM Customer e INNER JOIN Customer m ON m.Id = e.Id',
    TSql.Select([E.Name, M.Name.Named('Boss')]).From(E.Table).Join(M.Table).On(M.Id = E.Id)
      .Build(SqlServerDialect).Text, False);
end;

procedure TSchemaTests.InvalidRecordsRaise;
begin
  CheckRaises(procedure begin TSqlTables.Get<TNoAttribute>; end, '[Table');
  CheckRaises(procedure begin TSqlTables.Get<TNoTableField>; end, 'TSqlTable');
  CheckRaises(procedure begin TSqlTables.Get<TWrongField>; end, 'Count');
end;

procedure TSchemaTests.DesignExamples;
begin
  var C := TSqlTables.Get<TCustomer>('c');
  var O := TSqlTables.Get<TOrders>('o');
  var CityText := 'Aarhus';
  Assert.AreEqual('SELECT c.Name, c.City, o.Total FROM Customer c INNER JOIN Orders o ON ' +
    'o.CustomerId = c.Id WHERE c.Country = :p1 AND o.Total > :p2 AND c.City = :p3 ORDER BY c.Name',
    TSql.Select([C.Name, C.City, O.Total]).From(C.Table).Join(O.Table).On(O.CustomerId = C.Id)
      .Where((C.Country = 'DK') and (O.Total > 1000)).WhereIf(CityText <> '', C.City = CityText)
      .OrderBy(C.Name)
      .Build(SqlServerDialect).Text, False);

  var Filter: TSqlCondition;
  Filter := Filter and C.Name.StartsWith('A');
  Filter := Filter and (C.Country = 'DK');
  Assert.AreEqual('SELECT c.* FROM Customer c WHERE c.Name LIKE :p1 ESCAPE ''!'' AND c.Country = :p2',
    TSql.SelectFrom(C.Table).Where(Filter).Build(SqlServerDialect).Text, False);

  Assert.AreEqual('UPDATE Orders SET Total = Total + :p1 WHERE Id = :p2',
    TSql.Update(O.Table).SetValue(O.Total, O.Total + 25).Where(O.Id = 7).Build(SQLiteDialect).Text, False);
  var CutOff: TDateTime := Date;
  Assert.AreEqual('DELETE FROM Customer WHERE created_at < :p1',
    TSql.DeleteFrom(C.Table).Where(C.Created < CutOff).Build(SqlServerDialect).Text, False);
  Assert.AreEqual('INSERT INTO Customer (Name, City) VALUES (:p1, :p2)',
    TSql.InsertInto(C.Table).Value(C.Name, 'Acme').Value(C.City, 'Aarhus').Build(SqlServerDialect).Text, False);
end;

procedure TSchemaTests.ReadsResultsByField;
begin
  var C := TSqlTables.Get<TCustomer>('c');
  var O := TSqlTables.Get<TOrders>('o');
  var Data := TClientDataSet.Create(nil);
  try
    Data.FieldDefs.Add('Name', ftWideString, 40);
    Data.FieldDefs.Add('created_at', ftDateTime);
    Data.FieldDefs.Add('OrderId', ftInteger);
    Data.CreateDataSet;
    Data.AppendRecord(['Acme', Date, 99]);
    Assert.AreEqual('Acme', Data.FieldByName(C.Name.AsName).AsString);
    Assert.AreEqual('created_at', Data.FieldByName(C.Created.AsName).FieldName);
    Assert.AreEqual(99, Data.FieldByName(O.Id.Named('OrderId').AsName).AsInteger);
  finally
    Data.Free;
  end;
end;

procedure TSchemaTests.CanBeCalledFromSeveralThreads;
begin
  var Failures := 0;
  TParallel.&For(1, 200,
    procedure(I: Integer)
    begin
      var C := TSqlTables.Get<TCustomer>('c' + IntToStr(I));
      if C.Table.Alias <> 'c' + IntToStr(I) then
        AtomicIncrement(Failures);
    end);
  Assert.AreEqual(0, Failures);
end;

initialization
  TDUnitX.RegisterTestFixture(TSchemaTests);

end.
