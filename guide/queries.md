# Queries

[Getting started](getting-started.md) · [Queries](queries.md) · [Values and databases](values-and-databases.md)

The examples use the records from [Getting started](getting-started.md), with `C` and `O` obtained from `TSqlTables.Get`.

## Clause order

```text
[ ] optional    * may repeat    + at least once    | choose one    T a table, as C.Table

SELECT
  ( TSql.Select([..]).From(T)        | TSql.SelectDistinct([..]).From(T)
  | TSql.SelectFrom(T)               | TSql.SelectDistinctFrom(T) )

    [ ( .Join(T) | .LeftJoin(T) ) .On(condition) ]*
    [ .Where(condition) | .WhereIf(test, condition) ]*
    [ .GroupBy([..])  [ .Having(condition) ] ]
    [ .OrderBy(column) | .OrderByDesc(column) ]*
    [ .Skip(n) ]  [ .Take(n) ]

INSERT
  TSql.InsertInto(T)
    ( .Value(column, value) | .ValueNull(column) )+

UPDATE
  TSql.Update(T)
    ( .SetValue(column, value) | .SetNull(column) )+
    ( .AllRows
    | .Where(condition)  [ .Where(condition) | .WhereIf(test, condition) ]* )

DELETE
  TSql.DeleteFrom(T)
    ( .AllRows
    | .Where(condition)  [ .Where(condition) | .WhereIf(test, condition) ]* )
```

Another order does not compile. `Skip` also needs an `OrderBy`, which is checked when the statement is built.

## Conditions

```pascal
C.City = 'Aarhus'                    // =  <>  <  <=  >  >=
C.Id.IsIn([1, 3])                    // NotIn
O.Total.Between(1000, 2000)
C.Name.StartsWith('An')              // EndsWith, Contains
C.Name.Like('%n%')                   // your own pattern
C.City.IsNull                        // IsNotNull
not C.Name.Contains('o')
```

- `StartsWith`, `EndsWith` and `Contains` take the text literally; `Like` takes a pattern.
- `IsIn([])` matches nothing, `NotIn([])` everything.
- Lists can be long, see below.

### Long lists

```pascal
var Ids: TArray<Integer> := SelectedIds;     // thousands of them
TSql.SelectFrom(C.Table).Where(C.Id.IsIn(Ids))
```

A statement can hold only so many parameters: SQL Server 2098, SQLite 999, PostgreSQL 65535, Firebird 65535 (assumed: lists of 4000 were tested), InterBase 1000 (see [InterBase](values-and-databases.md#interbase)). A list of up to 500 values uses one per value. A longer list is sent as JSON in a single parameter (on SQLite one per 1,000 values) and unpacked by the database, so lists of tens of thousands of values work. You write nothing differently. Firebird has no such unpacking: there a list is sent one parameter per value, and one longer than the server's limit for a single `IN` (1500 on Firebird 3.0 and 4.0, 65535 on 5.0) is written as several, `x IN (...) OR x IN (...)`, and `NOT IN` as `AND`. InterBase has neither: a statement there may have at most 1000 parameters, so a longer list raises an error.

These lists are still sent as one parameter per value, so the limit applies to them:

- values with a floating-point type: fractions in `float` and `real` columns, and on SQLite `Currency` and fractions in `DECIMAL` columns. On SQL Server, `money` and `decimal` columns are not affected;
- binary values, and text containing a `#0` character;
- on SQLite, GUIDs and times (PostgreSQL sends both in a list; fractions in `real` and `double precision` columns are sent one per value);
- values of different kinds in a list that has no column to take the type from;
- every list on a SQL Server database with a compatibility level below 130.

Several lists of 500 values or fewer in one statement can together pass the limit. SQL Server cannot tell how many values a long list holds when it plans the query; if a statement with a very long list is unexpectedly slow, look there.

### Optional filters

For one or two optional parts, use `WhereIf`:

```pascal
TSql.SelectFrom(C.Table)
  .WhereIf(edtName.Text <> '', C.Name.StartsWith(edtName.Text))
  .WhereIf(chkDanish.Checked, C.Country = 'DK')
```

`WhereIf(False, X)` adds nothing, but Delphi still evaluates `X`.

To build a filter step by step, use a `TSqlCondition`. It starts empty, and an empty condition adds no `WHERE`:

```pascal
var Filter: TSqlCondition;                  // starts empty
if edtName.Text <> '' then
  Filter := Filter and C.Name.StartsWith(edtName.Text);
if chkDanish.Checked then
  Filter := Filter and (C.Country = 'DK');

TSql.SelectFrom(C.Table).Where(Filter)
```

Empty conditions are ignored by `and`, `or`, `AllOf` and `AnyOf`. Note that `AnyOf([])` adds no filter at all.

## Joins and result names

```pascal
var OrderId := O.Id.Named('OrderId');

var Q := TSqlFireDAC.Open(FDConnection1,
  TSql.Select([C.Id, OrderId])
    .From(C.Table)
    .Join(O.Table).On(O.CustomerId = C.Id)
    .OrderBy(O.Id));
...
Q.FieldByName(OrderId.AsName).AsInteger
```

- Two selected columns with the same name raise an error: give all but the first another name with `Named`.
- `LeftJoin` keeps rows without a match: `.LeftJoin(O.Table).On(O.CustomerId = C.Id).Where(O.Id.IsNull)` finds customers without orders.
- `SelectFrom` with joins returns the columns of the `From` table only.

## Subqueries

Four forms, all inside `Where` (or `Having`, or a join's `On`) and combined with `and`, `or` and `not` like any condition:

```pascal
// customers that have an order over 2000: the subquery refers to the outer customer
TSql.SelectFrom(C.Table).Where(TSql.Exists(
  TSql.SelectFrom(O.Table).Where((O.CustomerId = C.Id) and (O.Total > 2000))))

// customers without orders
TSql.SelectFrom(C.Table).Where(TSql.NotExists(
  TSql.SelectFrom(O.Table).Where(O.CustomerId = C.Id)))

// the ids a subquery selects
TSql.SelectFrom(C.Table).Where(C.Id.IsIn(
  TSql.Select([O.CustomerId]).From(O.Table).Where(O.Total > 1000)))
```

`NotIn(subquery)` is the negation of `IsIn`.

- A subquery is a complete `TSql.Select` or `TSql.SelectFrom`, written in clause order as usual. Values in it are parameters, numbered with the outer statement's.
- Give every table in the whole statement its own alias. A subquery on the same table as the outer one needs another alias: `TSqlTables.Get<TOrders>('o2')`. The subquery sees the outer tables, which is what makes `O.CustomerId = C.Id` work; the outer statement does not see the subquery's.
- `IsIn` and `NotIn` need a subquery that selects exactly one column. `Exists` takes any.
- No `OrderBy`, `Skip` or `Take` in a subquery: they mean nothing there, and the error says to remove them.
- In `Update` and `Delete` the subquery refers to the table being changed, which has no alias there; the library writes its name. `TSql.Update(C.Table).SetValue(C.City, 'Odense').Where(TSql.Exists(...))` works as written.
- **Prefer `NotExists` to `NotIn`.** If the subquery returns a NULL, `NotIn` matches no row at all, which is how SQL works everywhere. `NotExists` does not have that trap.
- On InterBase the subquery's parameters count towards the 1000 a statement may have.

## Aggregates and grouping

```pascal
var Orders := O.Id.Count.Named('Orders');
var Revenue := O.Total.Sum.Named('Revenue');

TSql.Select([C.Name, Orders, Revenue])
  .From(C.Table)
  .Join(O.Table).On(O.CustomerId = C.Id)
  .GroupBy([C.Name])
  .Having(O.Total.Sum > 1000)
  .OrderByDesc(Revenue)
```

Columns have `Count`, `CountDistinct`, `Sum`, `Min`, `Max` and `Avg`; `TSql.CountAll` is `COUNT(*)`. A selected aggregate needs a name from `Named`.

## Ordering, paging and distinct

```pascal
TSql.Select([C.Name]).From(C.Table).OrderBy(C.Name).OrderBy(C.Id).Skip(100).Take(50)
TSql.SelectDistinct([C.Country]).From(C.Table).OrderBy(C.Country)
TSql.SelectDistinctFrom(C.Table).Join(O.Table).On(O.CustomerId = C.Id)   // customers with orders, once each
```

`Skip` needs `OrderBy`, preferably ending in a unique column: otherwise rows have no guaranteed order and pages may overlap.

## Insert, update and delete

```pascal
var NewId: Integer := TSqlFireDAC.InsertReturningKey(FDConnection1,
  TSql.InsertInto(C.Table).Value(C.Name, 'Acme').Value(C.City, 'Aarhus'));

TSqlFireDAC.Execute(FDConnection1,
  TSql.Update(O.Table).SetValue(O.Total, O.Total + 25).Where(O.Id = 1));

TSqlFireDAC.Execute(FDConnection1,
  TSql.Update(C.Table).SetNull(C.City).Where(C.Id = NewId));

TSqlFireDAC.Execute(FDConnection1,
  TSql.DeleteFrom(O.Table).Where(O.OrderDate < CutOffDate));
```

- `Execute` returns the number of rows affected.
- `SetValue(O.Total, O.Total + 25)` changes a value from its current one in one statement. `+` and `-` work in `SetValue` only.
- `InsertReturningKey` needs an identity column (SQL Server), an `INTEGER PRIMARY KEY` (SQLite) a `serial` or identity column (PostgreSQL), an identity column (Firebird: a key filled by a generator and a trigger is not found), or, on InterBase, a key filled by a `BEFORE INSERT` trigger from a generator (see [InterBase](values-and-databases.md#interbase)).
- Computed columns, and identity columns on SQL Server, PostgreSQL and Firebird, cannot be written (on InterBase a key the trigger would replace cannot be written either).

## Safety rails

An `Update` or `DeleteFrom` that has neither `Where` nor `AllRows` cannot be passed to an adapter: it does not compile.

```pascal
TSql.DeleteFrom(C.Table).AllRows            // every row, said out loud
```

A `Where` that turns out to filter nothing raises an error at run time instead:

```pascal
var Filter: TSqlCondition;                  // nothing was added to it
TSqlFireDAC.Execute(FDConnection1, TSql.DeleteFrom(C.Table).Where(Filter));   // raises
```

## Many inserts or updates

`Execute` creates a new query every time. For many rows, reuse one query: while the SQL stays the same, `Apply` only assigns the values and the query stays prepared.

```pascal
var Query := TFDQuery.Create(nil);
try
  Query.Connection := FDConnection1;
  for var CustomerName in Names do
  begin
    TSqlFireDAC.Apply(Query, TSql.InsertInto(C.Table).Value(C.Name, CustomerName));
    Query.ExecSQL;
  end;
finally
  Query.Free;
end;
```

Transactions are your connection's own.

## Many runs of one statement

`Apply` still builds and renders the statement on every call. A loop that runs the same statement thousands of times can avoid that: write `TSql.Param<T>` where the value goes, `Prepare` the statement once, and set the values before each run. `Prepare` works like `Apply` on the query (`TSqlFireDAC.Prepare` and `TSqlADO.Prepare`) and returns a handle. Set the values on the handle and run it with the handle's `ExecSQL` or `Open`, which refuse to run when a placeholder was not set.

```pascal
var Name := TSql.Param<string>;
var City := TSql.Param<string>;
var Insert := TSqlFireDAC.Prepare(Query,
  TSql.InsertInto(C.Table).Value(C.Name, Name).Value(C.City, City));   // rendered once
for var Row in Rows do
begin
  Insert.SetValue(Name, Row.Name);
  Insert.SetValue(City, Row.City);
  Insert.ExecSQL;
end;
```

A placeholder has a type, so `SetValue(Name, 42)` and `TSql.Param<string>` as the value of an `Integer` column do not compile. It can be used as an insert value, in `SetValue` of an update, and on either side of `=`, `<>`, `<`, `<=`, `>` and `>=`, so updates, deletes and lookups by key work the same way:

```pascal
var Id := TSql.Param<Integer>;
var Update := TSqlFireDAC.Prepare(Query, TSql.Update(C.Table).SetValue(C.City, City).Where(C.Id = Id));
Update.SetValue(City, 'Roskilde');
Update.SetValue(Id, 1);
Update.ExecSQL;

var Lookup := TSqlFireDAC.Prepare(Query, TSql.SelectFrom(C.Table).Where(C.Id = Id));
Lookup.SetValue(Id, 4);
Lookup.Open;   // Query is now open on the row with Id 4
```

Things to know:

- **Set every placeholder before every run.** The drivers cannot tell that a value is missing: a placeholder that was never set sends NULL, and one that was set earlier sends the value of the previous run. `ExecSQL` and `Open` of the handle check this and raise an error that names the parameters that were not set (`p2`, ...), without running anything; the values that were set stay, so you only add the missing one. `SetNull` counts as set. If you run the query yourself (`Query.ExecSQL`), nothing is checked, and a loop that forgets a `SetValue` writes wrong rows without an error.
- **NULL** is set with `SetNull(City)`. A placeholder that is compared with a column (`C.Id = Id`) cannot be NULL, because `= NULL` never matches: write `IsNull` in the statement instead, and `SetNull` raises.
- A placeholder used twice in one statement is set once.
- `Open` of the handle closes the query first, so the new values are used. If you open the query yourself, close it before the next run: `Query.Close`, then `SetValue`, then `Open` again.
- Text is checked against the column: a string longer than the column raises an error instead of being cut or rejected by the server.
- The handle is valid until the query's SQL is changed, by `Apply` or another `Prepare` on the same query; after that `SetValue` raises.
- `IsIn` lists, `Between`, `Like`, `Take` and `Skip` take ordinary values, not placeholders, and so do decimal columns declared as `TSqlDecimal`.

## Tables with the same columns

A record describes one table, so `Orders` and an archive of old orders get a record each:

```pascal
[Table('OrdersArchive')]
TOrdersArchive = record
  Table: TSqlTable;
  Id, CustomerId: TSqlColumn<Integer>;
  Total: TSqlColumn<Currency>;
  OrderDate: TSqlColumn<TDate>;
end;
```

To write a query only once for both, declare a record with the columns they share and fill it from the right table. It needs no `[Table]` attribute:

```pascal
type
  TOrderColumns = record
    Table: TSqlTable;
    Id, CustomerId: TSqlColumn<Integer>;
    Total: TSqlColumn<Currency>;
    OrderDate: TSqlColumn<TDate>;
  end;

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
```

```pascal
var Orders := OrderColumns(chkArchive.Checked);

TSql.Select([Orders.Total]).From(Orders.Table).Where(Orders.Total > Limit).OrderBy(Orders.Total)
```

- The unit that declares these records uses `TypedSql.Expressions`.
- The compiler rejects a column of another type. A column that the function forgets to fill is only noticed when a query uses it.
- Check the table records against the database, here `TOrders` and `TOrdersArchive`, not the shared one.
- All tables must be known when you write the program. A table whose name is only known while it runs cannot be declared.

## Raw SQL, or a view

`TSql.Raw` is the escape hatch for a small expression the library cannot say. Each `?` is a parameter, and the SQL must use the table aliases of the statement:

```pascal
.Where(TSql.Raw('length(c.Name) > ?', [2]))

TSql.Select([TSql.Raw('upper(c.Name)', []).Named('Shout')]).From(C.Table)
```

For anything larger (CTEs, window functions, `UNION`, unusual joins), create a **view** in the database and declare it as a record like a table. The SQL then lives with the schema, and your code stays free of strings.

## Check the records against the database

The compiler cannot see the database. `TSqlValidation` can:

```pascal
TSqlValidation.Check(TSqlADO.Metadata(ADOConnection1), [TypeInfo(TCustomer), TypeInfo(TOrders)]);
```

It checks that every table and column exists and that the column types fit, and raises one error listing every problem; `TSqlValidation.Problems` returns them instead. List every record you declare, and run the check in a test or at start-up in debug builds. It clears the metadata cache first.

To avoid keeping the list, let the library find the records. Name the units that hold the tables of this database; `'Shop.*'` stands for every unit whose name starts with `Shop.`:

```pascal
TSqlValidation.CheckAll(TSqlADO.Metadata(ADOConnection1), ['Shop.Schema']);
```

`CheckAll` also takes a filter instead of unit names, `function(AType: TRttiType): Boolean`, and `ProblemsAll` returns the problems instead of raising. `TSqlValidation.FindTables` returns what would be checked. A few things to know:

- Pass the units or a filter when the program uses more than one database; without them every record is checked against this database, and the others are reported as missing.
- Records that the program uses are always found. A record that nothing refers to is found only when the project has `{$STRONGLINKTYPES ON}`, and a record declared in an implementation section is never found: list that one with `Check`.
- It is an error when no record is found, because then nothing was checked.

## The adapter methods

`TSqlADO` and `TSqlFireDAC` offer the same methods:

| Method | Description |
|---|---|
| `Apply(Query, Statement)` | Sets SQL and parameters on an existing query, closing it if open |
| `Open(Connection, Statement)` | Creates, applies and opens a query; the caller frees it |
| `Execute(Connection, Statement)` | Runs a statement and returns the rows affected |
| `InsertReturningKey(Connection, Insert)` | Inserts one row and returns the new key |
| `Metadata(Connection)` | Column metadata, for `DebugText` and `TSqlValidation` |

Errors detected by the library raise `ETypedSqlError`, with a message that says what to do.

Next: [Values and databases](values-and-databases.md).
