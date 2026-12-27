# Getting started

[Getting started](getting-started.md) · [Queries](queries.md) · [Values and databases](values-and-databases.md)

## Read this first: parentheses

In Delphi, `and` and `or` bind tighter than comparisons. Put parentheses around each comparison:

```pascal
.Where((C.Country = 'DK') and (C.City <> 'Odense'))
```

Or let commas do the separating, which reads better beyond two short conditions:

```pascal
.Where(TSql.AllOf([C.Country = 'DK', O.Total > 1000]))             // AND
.Where(TSql.AnyOf([C.City = 'Aarhus', C.City = 'Odense']))         // OR
```

Chaining `.Where(...).Where(...)` also combines with AND.

## 1. Describe the tables you use

A table is a short record that you write yourself. Declare only the columns you use. Keep the records in their own schema units.

```pascal
unit Shop.Schema;

interface

uses TypedSql, TypedSql.Expressions;   // the second declares TSqlColumn<T>

type
  [Table('Customer')]
  TCustomer = record
    Table: TSqlTable;
    Id: TSqlColumn<Integer>;
    Name, City, Country: TSqlColumn<string>;
    [Column('created_at')] Created: TSqlColumn<TDateTime>;   // only when the names differ
  end;

  [Table('Orders')]
  TOrders = record
    Table: TSqlTable;
    Id, CustomerId: TSqlColumn<Integer>;
    Total: TSqlColumn<Currency>;
    OrderDate: TSqlColumn<TDate>;
  end;

implementation

end.
```

`[Table]` is required, and `[Column]` is needed only when the column name differs from the field name. A column named like a reserved word is written `&Type`. The column types are listed in [Values and databases](values-and-databases.md#column-types).

Units that write queries use `TypedSql`, an adapter and your schema unit. They do not need `TypedSql.Expressions`.

## 2. Write a query

```pascal
var C := TSqlTables.Get<TCustomer>('c');
var O := TSqlTables.Get<TOrders>('o');
```

The argument is the table's alias in the SQL. Without it the table name is used. Pass aliases to keep the SQL short, and always when a table appears twice.

Statements are written in SQL clause order, and code completion offers only what may come next.

### With ADO (SQL Server)

```pascal
uses TypedSql, TypedSql.ADO, Shop.Schema;

var Q := TSqlADO.Open(ADOConnection1,
  TSql.Select([C.Name, C.City, O.Total])
    .From(C.Table)
    .Join(O.Table).On(O.CustomerId = C.Id)
    .Where(TSql.AllOf([C.Country = 'DK', O.Total > 1000]))
    .WhereIf(edtCity.Text <> '', C.City = edtCity.Text)
    .OrderBy(C.Name));
try
  while not Q.Eof do
  begin
    Memo1.Lines.Add(Q.FieldByName(C.Name.AsName).AsString);
    Q.Next;
  end;
finally
  Q.Free;
end;
```

### With FireDAC (SQL Server, SQLite, PostgreSQL, Firebird or InterBase)

The query is the same; only the adapter differs:

```pascal
uses TypedSql, TypedSql.FireDAC, Shop.Schema;

var Q := TSqlFireDAC.Open(FDConnection1, TSql.SelectFrom(C.Table).Where(C.Id = CustomerId));
try
  ShowMessage(Q.FieldByName(C.Name.AsName).AsString);
finally
  Q.Free;
end;
```

`TSql.SelectFrom(C.Table)` is the short form for all columns of a table. `Open` creates the query; you free it. A console program also needs FireDAC's own units, see `samples\SQLiteDemo`.

## 3. Read the results

The result is an ordinary `TADOQuery` or `TFDQuery`, so grids, reports and existing code work as before. Name fields without strings:

```pascal
Q.FieldByName(C.Name.AsName).AsString
```

A column is not a value. `Edit1.Text := C.Name` and `Q.FieldByName(C.Name)` do not compile.

## 4. See the SQL

No database is needed:

```pascal
var Query := TSql.SelectFrom(C.Table).Where(C.City = 'Aarhus');

ShowMessage(Query.AsSql(SqlServerDialect));      // the SQL only
// SELECT c.* FROM Customer c WHERE c.City = :p1

ShowMessage(Query.DebugText(SqlServerDialect));  // the SQL and the parameters
// SELECT c.* FROM Customer c WHERE c.City = :p1
// :p1 ftWideString size=4000 value='Aarhus'
```

With a connection's metadata the parameters show the real column types:

```pascal
Query.DebugText(SQLiteDialect, TSqlFireDAC.Metadata(FDConnection1));
```

Next: [Queries](queries.md).
