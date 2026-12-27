# TypedSQL4D

[![Delphi Supported Versions](https://img.shields.io/badge/Delphi-11%20|%2012%20|%2013-blue?logo=delphi)](https://www.embarcadero.com/products/delphi)
[![License](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
![Tests](docs/badges/tests-passed.svg)
![Version](https://img.shields.io/badge/version-0.9.0-orange)

A Delphi 11+ library for type-safe, fluent SQL. Write queries in Pascal, with code completion on clauses **and** on table and column names, and get ordinary `TADOQuery` / `TFDQuery` datasets back — no SQL strings in your code. It is **not an ORM**, so grids, reports and existing dataset code keep working.

> **Status: version 0.9.0 — working and tested; the API is not frozen yet.** Until 1.0 a minor version may still change the API, and the release notes say what moved. Types and functions whose documentation says *Internal* are public only because the units need them: they are not part of the API. Queries run against **SQL Server through FireDAC or ADO**, against **SQLite through FireDAC**, against **PostgreSQL through FireDAC**, against **Firebird through FireDAC** and against **InterBase through FireDAC**, with typed columns and schema validation. It handles long `IsIn` lists, subqueries, the server's UTC time (`TSql.UtcNow`) and prepared statements (`TSql.Param`, `Prepare`). A statement rendered by `Apply` still costs some tens of microseconds more than handwritten code; a prepared one comes close, see [Speed](guide/values-and-databases.md#speed). Tested with Delphi 13 (Studio 37.0), Delphi 12 (Studio 23.0) and Delphi 11 (Studio 22.0), Win32 and Win64, SQL Server 2022 (also at compatibility level 130) and, on Win64 only, PostgreSQL 18, Firebird 3.0.14, 4.0.7 and 5.0.4, and InterBase 2020 (14.5) and 15 Update 1 in the Developer edition (the 64-bit client libraries). One gap: Delphi 11 has SQLite 3.31 built in, and the library needs 3.37 or later, so SQLite on Delphi 11 needs a newer `sqlite3.dll` (see [SQLite](guide/values-and-databases.md#sqlite)); that combination was tested on Win64 only.

## Why type-safe SQL instead of an ORM?

TypedSQL4D is **not** an ORM. It keeps SQL as the model and makes writing it safe: tables and
columns are typed Pascal declarations, every value is a parameter, and the result is an ordinary
`TADOQuery` / `TFDQuery`. An ORM takes the opposite approach: objects are the model and SQL is
generated behind the scenes. Both are valid. This matrix shows where each one fits.

| Aspect | TypedSQL4D (type-safe SQL) | ORM |
|---|---|---|
| **Mental model** | The query you write is the SQL that runs. One builder call = one statement. | You work with objects; the framework decides which SQL to run and when. |
| **Query shape** | Any projection, join, aggregate, grouping or paging, across any tables, with `IN` and `EXISTS` subqueries. `UNION` and CTEs are not covered yet: put them in a view. | Centred on entities. Report-style queries, projections and aggregates are often awkward or need a raw-SQL escape. |
| **Performance predictability** | No lazy loading and no N+1 surprises: one builder call is one statement. The only extra queries are small metadata reads on your connection (the columns of a table on first use, cached; on SQLite also a temp-table check per `Apply`; PostgreSQL asks nothing more once a table is cached). | Lazy loading and relation traversal can trigger extra queries (N+1); change tracking adds overhead. |
| **Results** | Standard `TDataSet`: grids, data-aware controls, reports and existing reading code work unchanged. | Objects or lists of objects; datasets, grids and reports need a mapping or binding layer. |
| **Adoption** | Incremental: convert one query at a time. Old string-based code and new code live side by side. | Usually requires entity classes, a context/session and a different data-access architecture per module. |
| **Existing / legacy schemas** | Database-first. Works with any schema as it is, including composite keys, tables without keys and views. | Mapping friction with schemas not designed for it (keys, naming, inheritance, denormalised tables). |
| **Set-based changes** | `UPDATE ... WHERE` and `DELETE ... WHERE` in one statement, for any number of rows. | Often load → modify → save per entity; bulk operations need special APIs or raw SQL. |
| **Connections & transactions** | Your existing ADO / FireDAC connections and transactions. Nothing new to manage. | Managed by the framework's context/session. |
| **Drivers** | ADO (SQL Server) and FireDAC (SQL Server, SQLite, PostgreSQL, Firebird, InterBase). | Typically tied to one data-access layer. |
| **Debugging** | Generated SQL has the same shape as the Pascal code; SQL and parameters can be printed at any time. | Generated SQL can differ substantially from the code that triggered it. |
| **Skills** | SQL knowledge transfers both ways: developers learn SQL from the code and the debug output. | You learn the ORM's API and its query rules — and still need SQL when something is slow. |
| **Database-specific features** | Put complex SQL in a view, declare the view like a table, query it type-safely. | Usually requires raw SQL or framework extensions. |
| **Column names in code completion** | Yes — tables and columns are typed declarations, misspellings are compile errors. | Depends on the ORM; some filter APIs take column names as strings. |
| **Footprint** | A small library: no mapping configuration, no identity map, no change tracking. The only state is a shared metadata cache and the handles that `Prepare` returns. | Mapping metadata, identity map, caches and lifecycle rules to understand. |

### What you get compared to plain SQL strings

- **Compile-time checks** on clause order, parentheses, table and column names, and the value types of typed columns (see [Column types](guide/values-and-databases.md#column-types) for what Delphi's own conversions still let through).
- **Code completion** that guides you through a valid statement, one clause at a time.
- **Always parameterised** values: no quoting bugs, no date-format issues, no SQL injection.
- **Correct parameter types** from database metadata (e.g. `varchar` vs `nvarchar` on SQL Server,
  which matters for index use).
- **No SQL strings in your Pascal code** — the escape hatch `TSql.Raw` is explicit and searchable.
- **Safety rails**: an `UPDATE` or `DELETE` without `Where` does not compile unless you write `.AllRows`.


![TypedSQL4D](docs/badges/TypedSQL4D.webp)

### When an ORM is the better choice

Be honest about the trade-off. Prefer an ORM when:

- your application has a **rich domain model** with behaviour on the objects;
- most work is **CRUD on single entities** and their relations (load, edit, save a graph);
- you want **change tracking, optimistic concurrency, audit trails or soft delete** handled for you;
- you need to run the same code on **many different database vendors**.

### Using both

They are not mutually exclusive. A common split: an ORM for entity CRUD in new modules,
TypedSQL4D for lists, searches, reports, bulk changes and everything built on datasets.


## Overview

| Layer | Namespace | Purpose |
|---|---|---|
| Core | `TypedSql`, `TypedSql.*` | Schema records, expressions, query builders, SQL Server, SQLite, PostgreSQL, Firebird and InterBase dialects, metadata cache. No driver dependency |
| ADO | `TypedSql.ADO` | Adapter for ADO → SQL Server 2016+ |
| FireDAC | `TypedSql.FireDAC` | Adapter for FireDAC → SQL Server 2016+, SQLite, PostgreSQL, Firebird and InterBase |

An ADO-only application never needs to link FireDAC, and vice versa. Values are always passed as parameters, and the generated SQL stays visible through `AsSql` and `DebugText`.

## Installation

**Prerequisites:** Delphi 11 Alexandria or later, Windows. Checked with Delphi 11, 12 and 13 (Win32 and Win64). FireDAC's SQL Server and PostgreSQL drivers need Delphi Enterprise or higher (or the client/server add-on).

For SQL Server you also need **Microsoft ODBC Driver 18** (FireDAC) or the **Microsoft OLE DB Driver 19**, provider `MSOLEDBSQL19` (ADO). For PostgreSQL you need the client library `libpq.dll` that matches your program's bitness, which comes with the PostgreSQL download (the zip archive has it in `pgsql\bin`); see [PostgreSQL](guide/values-and-databases.md#postgresql) for the connection settings. For Firebird you need `fbclient.dll` of the same bitness as your program, from the Firebird download (the 64-bit zip has it); see [Firebird](guide/values-and-databases.md#firebird). For InterBase you need the `ibclient64.dll` (or `ibclient32.dll`) of the server you connect to, which comes with the InterBase installation, and a `TFDPhysIBDriverLink` that names it; see [InterBase](guide/values-and-databases.md#interbase).

Add `source\Core` and `source\ADO` or `source\FireDAC` to your project's library search path, or build the packages in `packages\`. The runtime packages:

| Package | Contents | Requires |
|---|---|---|
| `TypedSQL4D.Core` | Expressions, builders, schema, dialects, metadata | — |
| `TypedSQL4D.ADO` | ADO adapter (SQL Server) | Core |
| `TypedSQL4D.FireDAC` | FireDAC adapter (SQL Server, SQLite, PostgreSQL, Firebird, InterBase) | Core |

## Quick Start

Describe the tables you use with short hand-written records; there is no code generator:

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

Then write queries in SQL clause order, with code completion offering only what may come next:

```pascal
uses TypedSql, TypedSql.ADO, Shop.Schema;     // or TypedSql.FireDAC with TSqlFireDAC

var C := TSqlTables.Get<TCustomer>('c');
var O := TSqlTables.Get<TOrders>('o');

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

## Guide

| Page | Contents |
|---|---|
| [Getting started](guide/getting-started.md) | The parentheses rule, schema records, a first query with ADO and FireDAC, reading results, seeing the SQL |
| [Queries](guide/queries.md) | Conditions and optional filters, joins, subqueries, grouping, paging, changes and safety rails, reusing a query, `Raw` and views, schema validation |
| [Values and databases](guide/values-and-databases.md) | Column types and what the compiler lets through, NULL, dates, decimals, text search including Danish, ADO or FireDAC on SQL Server, SQLite notes, PostgreSQL notes |
## Examples

| Project | What it shows | Needs a database |
|---|---|---|
| `samples\SqlPreview\SqlPreview.dpr` | Console program that builds joins, optional filters, paging, grouping and changes, and prints the SQL and parameters for SQL Server and SQLite. Also shows column metadata, key return and the safety rails | No |
| `samples\SQLiteDemo\SQLiteDemo.dpr` | Console program doing a real round trip: key return, joins, optional filters, reusing one query, update and delete | In-memory SQLite, nothing to install |
| `samples\CustomerBrowser\CustomerBrowser.dpr` | VCL window with a customer grid, search filters and paging, switchable between ADO and FireDAC, showing the SQL it runs. Its `Name` and `City` columns are accent-insensitive, so `Å` finds `Aarhus` | SQL Server (it offers to create its two tables) |

The samples share the table records in `samples\Shared\Shop.Schema.pas`. Open a `.dpr` in the IDE and add `source\Core` (and `source\FireDAC` for the SQLite demo) to the search path, or run `.\build.ps1`, which compiles and runs them (executables land in `build\<version>-<platform>\samples`).

## Tools

[SqlSurvey](tools/SqlSurvey/README.md) reads a Delphi code base, without compiling it or connecting to a database, and reports the SQL in it: how much TypedSQL4D could express today, what is missing, what is specific to SQL Server and where values are glued into the text. It writes a summary with counts only, which can be shared, and a private detail file.

## Architecture

Dependencies point downwards only. Building a query creates a structure; SQL text, quoting and parameter types are produced when it is applied to a connection.

```
source\Core\
  TypedSql              Facade — the one unit users add: TSql and re-exported types
  TypedSql.Expressions  TSqlTable, TSqlField, TSqlColumn<T>, TSqlCondition records
  TypedSql.Builders     Select / Insert / Update / Delete builders
  TypedSql.Schema       [Table] / [Column] attributes, TSqlTables.Get<T> (RTTI)
  TypedSql.Statement    Rendered result: SQL text and typed parameters
  TypedSql.Dialects     SQL Server, SQLite, PostgreSQL, Firebird and InterBase
  TypedSql.Metadata     Column metadata model and cache
  TypedSql.Validation   Checks declared records against a database

source\ADO\
  TypedSql.ADO          TSqlADO — ADO adapter

source\FireDAC\
  TypedSql.FireDAC      TSqlFireDAC — FireDAC adapter
```

## What it covers

- **Queries:** `SELECT` (joins, filtering, ordering, paging, aggregates, grouping, `IN` and `EXISTS` subqueries, correlated or not), `INSERT` with key return, `UPDATE` and `DELETE`, typed columns, schema validation, through both adapters.
- **Reuse:** large `IsIn` lists, the server's UTC time (`TSql.UtcNow`), prepared statements (`TSql.Param`, `Prepare`), a cheaper `Apply` (what is left is two metadata queries per call, kept so that temp tables and the opened file are always seen; use `Prepare` where it matters) and a start-up check of every table record without a list (`TSqlValidation.CheckAll`).
- **PostgreSQL:** the dialect (quoting only where needed, `LIMIT`/`OFFSET`, key return with `RETURNING`, long `IsIn` lists as `jsonb`, `timestamptz` as UTC) and metadata from the catalog.
- **Firebird 3.0, 4.0 and 5.0:** the dialect (quoting only where needed, `OFFSET`/`FETCH`, key return with `RETURNING`, long `IsIn` lists split into several) and metadata from the `RDB$` tables. `TSql.UtcNow` needs 4.0 or later.
- **InterBase 2020 and 15:** the dialect (quoting only where needed, `ROWS m TO n`), a returned key read from the generator that a `BEFORE INSERT` trigger uses, and metadata from the `RDB$` tables. `TSql.UtcNow` is not available, and a statement may have at most 1000 parameters (see the guide).
- Every database runs the same suites: schema validation, prepare-only and expected rows.

## Build and Test

```
# Check source headers, build the packages, run the tests, the compile checks (statements that
# must not compile), the SqlSurvey tool with its tests, and the samples (Win32 and Win64).
# The SQL Server tests run only when a disposable database, whose name ends in _Test, is named:
#   $env:TYPEDSQL_TEST_SQLSERVER = 'server=localhost;database=TypedSql4D_Test'
# The Firebird tests run on Win64 once for every test database named, separated by |; each name ends in _test:
#   $env:TYPEDSQL_TEST_FIREBIRD = 'server=localhost;port=3050;database=C:\path\typedsql4d_test.fdb;user=SYSDBA;password=...;client=C:\path\{bits}\fbclient.dll'
# The InterBase tests run on Win64 against the server that is running (a Developer licence allows one at a time); the name ends in _test:
#   $env:TYPEDSQL_TEST_INTERBASE = 'server=localhost;port=3050;database=C:\path\typedsql4d_test.gdb;user=SYSDBA;password=...;client=C:\path\to\ibclient64.dll'
# The PostgreSQL tests run on Win64 when a disposable local database, whose name ends in _test, is named:
#   $env:TYPEDSQL_TEST_POSTGRES = 'server=localhost;port=5432;database=typedsql4d_test;user=postgres;libpq=C:\path\to\libpq.dll'
.\build.ps1

# The same for another installed Delphi version (22.0 = Delphi 11, 23.0 = Delphi 12, 37.0 = Delphi 13, the default)
.\build.ps1 -Delphi 22.0

# Build and run the tests and refresh the badge in docs\badges
.\scripts\Update-TestBadge.ps1

# Compare the library with handwritten queries (on demand)
.\benchmarks\run.ps1

# Check LICENSE and the licence headers in all Delphi source files
.\scripts\Check-License.ps1
```

## License

[MIT](LICENSE) © 2026 Steffen Nyeland/FixedByCode
