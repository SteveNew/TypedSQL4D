# Values and databases

[Getting started](getting-started.md) · [Queries](queries.md) · [Values and databases](values-and-databases.md)

Every value you pass becomes a parameter. Parameter types come from the column's metadata, read from the database on first use and cached.

## Column types

`TSqlColumn<T>` takes these types:

| `T` | For columns such as |
|---|---|
| `Integer` | `int`, `smallint`, `tinyint` |
| `Int64` | `bigint` |
| `string` | `varchar`, `nvarchar`, `char`, `text` |
| `Boolean` | `bit`, `BOOLEAN` |
| `Double` | `float`, `real` |
| `Currency` | `money`, `decimal` with at most 4 decimals and 19 digits |
| `TSqlDecimal` | larger or more precise `decimal` / `numeric` |
| `TDate`, `TTime` | `date`, `time` |
| `TDateTime` | `datetime`, `datetime2`, `smalldatetime` |
| `TGUID` | `uniqueidentifier`, `GUID` |

A value of another type does not compile: `C.Id = 'abc'` and `.Value(C.Name, 42)` are errors. `TSqlValidation` checks the declared types against the database. On SQLite, which does not enforce types, it accepts `Integer` for `INTEGER` columns and `Currency` or `TSqlDecimal` for decimal columns.

### What the compiler still lets through

Delphi converts some values before the library sees them:

| You write | What happens |
|---|---|
| An `Int64` for an `Integer` column | Only the low 32 bits are kept (a range error with range checking on). Declare large keys as `TSqlColumn<Int64>`; on SQLite too, where `INTEGER` holds 64 bits |
| A `Double` for a `Currency` column | Rounded to four decimals |
| A `Double` or a literal with decimals for a `TSqlDecimal` column | Only as precise as a `Double`. Give exact fractions with many digits as `TBcd`, e.g. from `StrToBcd` |
| A `Variant` | Converted at run time: unassigned becomes `0` or `''`, `Null` raises. A `TSqlDecimal` column takes it as floating point |
| `Column = Null` | Raises a conversion error at run time |

### Untyped columns

A column declared as `TSqlField` accepts any value, for column types the list above does not cover. So does `.Field` on a typed column. There `Field = Null` becomes `IS NULL`, `TGUID` lists use `IsInGuids` / `NotInGuids`, and an enum value is passed as its ordinal number, even one from an unrelated enum.

## Column on the left

`C.Id = 42` compiles; `42 = C.Id` does not. A column is never turned into text, so `'Mr ' + C.Name` does not compile either. Columns compare with columns: `O.CustomerId = C.Id`. Both must have the same type.

## NULL

```pascal
.Where(C.City.IsNull)                       // IsNotNull
TSql.Update(C.Table).SetNull(C.City).Where(C.Id = 1)
TSql.InsertInto(C.Table).Value(C.Name, 'Carl').ValueNull(C.City)
```

## Enums

Give an `Integer` column the ordinal:

```pascal
.Where(C.Id = Ord(Kind))
```

## Dates and times

A typed column sends its value as the column's own date or time type:

```pascal
var Day: TDate := EncodeDate(2026, 2, 1);
.Where(O.OrderDate = Day)
.Where(C.Created >= EncodeDate(2026, 1, 1))
```

Only where there is no column to take the type from (`TSql.Raw`, or an untyped column without metadata) must you pass `TDate` and `TTime` values as `TDateTime(MyDate)`; Delphi would otherwise hand the library a plain number.

### Server time

`TSql.UtcNow` is the database server's current date and time, in UTC. Use it to stamp rows, so that every client writes by the same clock:

```pascal
TSql.InsertInto(C.Table).Value(C.Name, 'Acme').Value(C.Created, TSql.UtcNow)
TSql.Update(C.Table).SetValue(C.Created, TSql.UtcNow).Where(C.Id = 1)
TSql.SelectFrom(C.Table).Where(C.Created <= TSql.UtcNow)
```

- On SQL Server, a `datetime`, `smalldatetime` or less precise `datetime2` column rounds what is stored. Server time compared with such a column is rounded the same way, so a row you just stamped is found at once. With `smalldatetime` that means to the minute.
- It goes with `TSqlColumn<TDateTime>` columns only. In an update, an untyped column takes `TSql.UtcNow.Field`.
- Keep UTC in a column you compare with it. Local times in that column are off by the difference to UTC.
- There is no date arithmetic. Compute a limit such as "a week ago" in Pascal and pass it as a value.

## Decimals

- `Currency` is exact and covers `money` and most business amounts.
- `TSqlColumn<TSqlDecimal>` takes integers, `Currency` and `TBcd` values without losing a digit. A value is rounded to the column's scale, and raises if its whole part does not fit.
- Read large values with `Q.FieldByName(...).AsBCD`. The two SQL Server drivers differ here, see [ADO or FireDAC?](#ado-or-firedac).
- SQLite stores decimals as floating point. A value it cannot keep exactly raises.

## Text search

Text search behaves as the database does. SQL Server follows the column's collation, usually ignoring case. SQLite ignores case for ASCII letters only, so `æ` and `Æ` differ.

### Danish: aa and å

With SQL Server's usual Danish collation, `Danish_Norwegian_CI_AS`, `aa` and `å` **sort** together but do **not match**: `Aarhus` is listed after `Zebra`, yet searching for names starting with `Å` does not find it, and neither does `A`.

| Search | `..._CI_AS` (accent-sensitive) | `..._CI_AI` (accent-insensitive) |
|---|---|---|
| `Aarhus` starts with `A` | No | No |
| `Aarhus` starts with `Aa` | Yes | Yes |
| `Aarhus` starts with `Å` | No | Yes |
| `Århus` starts with `Aa` | No | Yes |
| `Aarhus` equals `Århus` | No | Yes |

If `Å` should find `Aarhus`, give the searched columns an accent-insensitive collation, as the `CustomerBrowser` sample does:

```sql
ALTER TABLE Customer ALTER COLUMN City nvarchar(50) COLLATE Danish_Norwegian_CI_AI NULL;
```

State the column's real type and nullability, and drop and recreate any index on it. The collation affects every comparison on the column, including uniqueness, and ignores other accents too.

Without changing the database, search both spellings:

```pascal
Filter := C.City.StartsWith(Text) or
  C.City.StartsWith(StringReplace(Text, 'Å', 'Aa', [rfReplaceAll]));
```

SQLite has no Danish rules: it treats `aa` and `å` as unrelated.

## SQL Server

SQL Server 2016 or later. Your records and statements are the same with both drivers; only the adapter call differs.

- Column types are read from the server and cached per server, database and user. Call `TSqlMetadataCache.Clear` after schema changes while the program runs.
- `Execute` returns the rows changed by the statement itself, not by triggers.
- With an `INSTEAD OF INSERT` trigger, `InsertReturningKey` can raise although the trigger inserted the row.
- `LIKE` patterns are limited by SQL Server to 8000 bytes.

### ADO or FireDAC?

FireDAC is faster and reads `time` and large `decimal` values without trouble. ADO reads `money` exactly without extra settings, and is the natural choice for a program that already uses it.

| | FireDAC | ADO |
|---|---|---|
| Driver to install | ODBC Driver 18 for SQL Server | Microsoft OLE DB Driver 19 (`MSOLEDBSQL19`) |
| Delphi edition | The SQL Server driver needs Enterprise or higher, or the client/server add-on | No such requirement |
| SQLite | Yes, through the same adapter | No |
| Small statements | Faster | Slower, see below |
| Reading many rows | Fast | Fast **only with `DisableControls`** |
| `time` columns | Read as usual | Cannot be read without a connection setting |
| Large `decimal` values | Every digit is read | About 28 digits; the rest are dropped when reading |
| `money` | Read into a floating-point field unless a map rule is set | Read exactly |

### Speed

Handwritten parameterised queries against a local SQL Server 2022, Delphi 13, Win64, in milliseconds, with the same through TypedSQL4D with `Apply` in parentheses, and with a statement prepared once (`Prepare`, see [Many runs of one statement](queries.md#many-runs-of-one-statement)) after the slash. One machine, measured 2026-12-06; use it to compare, not to predict.

| Work | FireDAC | ADO |
|---|---|---|
| 2000 lookups by key, a new query each | 999 (1065) | 1647 (1950) |
| 2000 lookups by key, one reused query | 382 (466) / 384 | 783 (903) / 794 |
| 10,000 inserts, one reused query | 1033 (1482) / 1121 | 1403 (2139) / 1529 |

With SQLite (FireDAC, a file), 10,000 inserts take 32 ms handwritten, 488 ms with `Apply` and 37 ms prepared: the database does so little work there that every microsecond the library adds shows.

**Reading with ADO: call `DisableControls`.** A `TADOQuery` walked row by row is very slow otherwise, even with nothing connected to it. Reading 50,000 rows took about 8.5 seconds, and about 170 ms with `DisableControls` (FireDAC: about 90 ms either way). This applies to handwritten queries just as much:

```pascal
var Q := TSqlADO.Open(ADOConnection1, TSql.SelectFrom(C.Table).OrderBy(C.Id));
try
  Q.DisableControls;
  while not Q.Eof do
  begin
    Memo1.Lines.Add(Q.FieldByName(C.Name.AsName).AsString);
    Q.Next;
  end;
finally
  Q.Free;
end;
```

If a grid or other control shows the query, call `EnableControls` when the loop is done.

### ADO notes

- **`time` columns cannot be read** with `MSOLEDBSQL19`. Adding `DataTypeCompatibility=80` to the connection string makes them readable, but then `date`, `time` and `datetime2` come back as text. Writing and searching `time` values works.
- The old `SQLOLEDB` provider returns `date`, `time` and `datetime2` as text. Use `MSOLEDBSQL19`.
- Date-time values are sent as ISO text, because ADO would drop the milliseconds; a server trace shows string parameters.
- A server-side cursor left open inside a transaction makes metadata reading and `Execute` fail; the default client cursor works.

### FireDAC notes

- `money` values beyond about 15 digits are rounded when read, unless the connection has a map rule from `dtCurrency` to `dtBCD`:

```pascal
FDConnection1.FormatOptions.OwnMapRules := True;
var Rule := FDConnection1.FormatOptions.MapRules.Add;
Rule.SourceDataType := dtCurrency;
Rule.TargetDataType := dtBCD;
```

- The adapter asks the driver for the current database, so `USE` is followed. While a batch is left open with a `USE` behind a result set you have not yet read, it still names the old database.

## SQLite

SQLite 3.37 or later (the version built into Delphi 13 is fine), through FireDAC.

- The connection must use `DateTimeFormat=String`, which is FireDAC's default. Dates are stored and compared as text, so rows written in other forms (such as `CURRENT_TIMESTAMP`) may not compare equal. To stamp rows with the server's time in the stored form, use `TSql.UtcNow`.
- Column types are read from the declared types and cached per database file; in-memory databases and temporary tables are never cached. Call `TSqlMetadataCache.Clear` after changing the schema while the program runs.
- Queries applied by the library keep trailing blanks and read text as Unicode and integers as 64-bit, whatever map rules the connection has. `VARCHAR` / `CHAR` columns are read as Unicode.
- You may supply the value of an `INTEGER PRIMARY KEY` yourself.
- Text longer than a column's declared length is refused when you insert or update, because FireDAC could not read it back. Declare long text columns as `TEXT`.
