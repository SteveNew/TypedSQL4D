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
- Firebird 3.0 and InterBase cannot tell their client the time in UTC, so `TSql.UtcNow` raises there. Pass the time as a value instead: `.Value(C.Created, TimeStamp)` with a time you took in Pascal (`TTimeZone.Local.ToUniversalTime(Now)`), or a `TSql.Param<TDateTime>` in a prepared statement.

## Decimals

- `Currency` is exact and covers `money` and most business amounts.
- `TSqlColumn<TSqlDecimal>` takes integers, `Currency` and `TBcd` values without losing a digit. A value is rounded to the column's scale, and raises if its whole part does not fit.
- Read large values with `Q.FieldByName(...).AsBCD`. The two SQL Server drivers differ here, see [ADO or FireDAC?](#ado-or-firedac).
- SQLite stores decimals as floating point. A value it cannot keep exactly raises.
- PostgreSQL `numeric` is exact. A `numeric` column without precision and scale holds any number, and is read as a decimal without a fixed size.

## Text search

Text search behaves as the database does. SQL Server follows the column's collation, usually ignoring case. SQLite ignores case for ASCII letters only, so `æ` and `Æ` differ. PostgreSQL compares text case-sensitively, and so do `Like`, `StartsWith`, `EndsWith` and `Contains`; the library adds nothing for a case-insensitive search (use a `citext` column or a nondeterministic collation, and declare the column as usual).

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

## Names and case

The names in your records are matched against the names the database reports, ignoring case: `[Table('customers')]` finds `Customers`, and `[Column('customerid')]` finds `CustomerID`. How far "ignoring case" reaches differs:

- **Table names and aliases** ignore the case of every letter, accented ones included.
- **Column names** ignore the case of the letters A to Z only. A column whose name differs from the database's only in the case of a letter such as `æ`, `ö` or `é` is not found: write it as the database spells it. A column that is not found gets no type from the metadata, and the validation test reports it as missing.

Names in ordinary ASCII are not affected by this. The same rule applies on every database; what each database does with the case of a name it stores is described under its own heading below.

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
| SQLite and PostgreSQL | Yes, through the same adapter | No |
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

SQLite 3.37 or later, through FireDAC. The version built into Delphi 12 and 13 (3.42) is fine. Delphi 11 has 3.31 built in, which is too old: reading a table fails with "no such table: pragma_table_list". To use SQLite with Delphi 11, leave out `FireDAC.Phys.SQLiteWrapper.Stat` from your uses clause and put a `sqlite3.dll` of 3.37 or later, of your program's bitness, beside the executable.

- The connection must use `DateTimeFormat=String`, which is FireDAC's default. Dates are stored and compared as text, so rows written in other forms (such as `CURRENT_TIMESTAMP`) may not compare equal. To stamp rows with the server's time in the stored form, use `TSql.UtcNow`.
- Column types are read from the declared types and cached per database file; in-memory databases and temporary tables are never cached. Call `TSqlMetadataCache.Clear` after changing the schema while the program runs.
- Queries applied by the library keep trailing blanks and read text as Unicode and integers as 64-bit, whatever map rules the connection has. `VARCHAR` / `CHAR` columns are read as Unicode.
- You may supply the value of an `INTEGER PRIMARY KEY` yourself.
- Text longer than a column's declared length is refused when you insert or update, because FireDAC could not read it back. Declare long text columns as `TEXT`.

## Firebird

Tested with Firebird 3.0.14, 4.0.7 and 5.0.4, through FireDAC (`DriverID=FB`), on Win64 with the 64-bit `fbclient.dll` from the Firebird download; Win32 and other versions have not been tried. Your records and statements are the same as for the other databases.

- **Names.** Firebird folds an unquoted name to upper case, so `[Table('Customers')]` finds `CUSTOMERS` and `[Column('CustomerID')]` its column `CUSTOMERID`: the library reads the names the database really has and writes them, quoting only where it must (lower case, spaces, reserved words). A table alias you give in lower case is therefore quoted too; use upper case aliases for plain SQL. A name longer than the server allows (31 bytes on 3.0, 63 characters from 4.0) raises an error.
- **Version.** The dialect follows the server's version, which FireDAC knows from connecting. Firebird 2.5 is not supported.
- **Paging.** `Skip` and `Take` write `OFFSET n ROWS FETCH FIRST m ROWS ONLY`, with no `ORDER BY` needed.
- **Time in UTC.** `TSql.UtcNow` works on Firebird 4.0 and later. Firebird 3.0 has no way to tell its client the time in UTC, so there it raises an error: pass the time as a parameter.
- **Key return.** `InsertReturningKey` uses `RETURNING` and needs an identity column (`GENERATED BY DEFAULT AS IDENTITY`, from Firebird 3.0). A key filled by a generator and a trigger is not found and the call raises.
- **Types.** `SMALLINT`, `INTEGER`, `BIGINT`, `BOOLEAN`, `FLOAT`, `DOUBLE PRECISION`, `NUMERIC` and `DECIMAL`, `CHAR`, `VARCHAR`, text blobs, `DATE`, `TIME` and `TIMESTAMP` have typed columns (a computed integer expression is a `BIGINT`). Time zone types, `DECFLOAT`, `INT128` and binary blobs do not: declare them as `TSqlField`. A column over a domain is read as the type behind it. There is no typed GUID column.
- **Text.** Text comparison follows the column's collation: the default one is case sensitive, so `Like` and `Contains` do not ignore case unless the column uses a case-insensitive collation such as `UNICODE_CI`.
- **Metadata.** Column types are read from the `RDB$` system tables. Call `TSqlMetadataCache.Clear` after schema changes while the program runs.
- **Limits.** A single `IN` list holds 1500 values on 3.0 and 4.0 and 65535 on 5.0; longer lists are split as described in [Queries](queries.md#long-lists).

## InterBase

Tested with InterBase 15 Update 1 (WI-V15.1.0.42) and InterBase 2020 (WI-V14.5.0.864), Developer edition, through FireDAC (`DriverID=IB`), on Win64 with the 64-bit `ibclient64.dll` of each server; Win32, other versions and the embedded IBLite driver have not been tried. Your records and statements are the same as for the other databases. The Developer edition may only be used for development, on the computer it is installed on; check the licence of your edition before you use it for more.

- **Connection.** FireDAC ignores the `VendorLib` connection parameter for InterBase and takes the first `ibclient` on the path, which may be the one of another version, and the server then refuses the login. Put a `TFDPhysIBDriverLink` on the form (or create one) and set its `VendorLib` to the `ibclient64.dll` of the server. Create the database with `DEFAULT CHARACTER SET UTF8` and connect with `CharacterSet=UTF8`; text with letters outside the database's character set fails otherwise ("Cannot transliterate").
- **Version.** The dialect follows the server's version, which FireDAC knows from connecting (2020 is version 14). Older versions are not supported.
- **Names.** InterBase folds an unquoted name to upper case, so `[Table('Customers')]` finds `CUSTOMERS` and `[Column('CustomerID')]` its column `CUSTOMERID`: the library reads the names the database really has and writes them, quoting only where it must (lower case, spaces, reserved words such as `ACTIVE`, `USER`, `VALUE`, `YEAR`). A table alias you give in lower case is therefore quoted too. A name longer than the server allows (68 bytes on 2020, 67 on 15) raises an error.
- **Paging.** `Skip` and `Take` write `ROWS m TO n`, with no `ORDER BY` needed.
- **Time in UTC.** `TSql.UtcNow` raises an error: InterBase cannot tell its client the time in UTC. Pass the time as a parameter.
- **Key return.** InterBase has no identity columns and cannot return a key from an `INSERT`. A key is found when a table has a `BEFORE INSERT` trigger that fills it from a generator, and `InsertReturningKey` then reads the next number from the generator first and inserts the row with it, so that no other connection can get the same number. The trigger must keep a key that is given:

  ```sql
  CREATE TRIGGER TRG_CUSTOMERS FOR CUSTOMERS ACTIVE BEFORE INSERT POSITION 0 AS
  BEGIN
    IF (NEW.CUSTOMERID IS NULL) THEN NEW.CUSTOMERID = GEN_ID(GEN_CUSTOMERS, 1);
  END
  ```

  A trigger without the `IS NULL` test replaces any key it is given, so the call raises and tells you to add it; and writing a key to that table with `Execute` raises too, because the value would be lost. A table without such a trigger has no key to return: supply the key yourself with `Execute`. Only active `BEFORE INSERT` triggers are read, and only the form `NEW.column = GEN_ID(generator, n)`.
- **Types.** `SMALLINT`, `INTEGER`, `BOOLEAN`, `FLOAT`, `DOUBLE PRECISION`, `NUMERIC` and `DECIMAL`, `CHAR`, `VARCHAR`, text blobs, `DATE`, `TIME` and `TIMESTAMP` have typed columns. InterBase has no `BIGINT`: a 64-bit integer is `NUMERIC(18,0)`, which is a `TSqlColumn<Int64>`. `TIMESTAMP` keeps 4 decimals of a second, not 6. Binary blobs do not have a typed column: declare them as `TSqlField`. A column over a domain is read as the type behind it.
- **Text.** Text comparison follows the column's collation: the default one is case sensitive.
- **Metadata.** Column types are read from the `RDB$` system tables. Call `TSqlMetadataCache.Clear` after schema changes while the program runs.
- **Limits.** InterBase answers a statement with more than about 1055 parameters **wrongly and without an error**: the conditions on most of the parameters are ignored, whether they are in one `IN` list, several, or a chain of `OR`. The library therefore refuses a statement with more than 1000 parameters ("allows 1000: split the IsIn list or use a view"); run a longer list in several statements. Text parameters also have to fit in the server's 64 KB message, 4 bytes per character of the column, so a few hundred `VARCHAR(40)` values is the most; the server then reports "block size exceeds implementation restriction".
- **Not in InterBase.** `CHAR_LENGTH`, `TRIM` and `SUBSTRING ... FROM ... FOR` are not available, so `Raw` fragments must not use them.

## PostgreSQL

Tested with PostgreSQL 18, through FireDAC (`DriverID=PG`), on Win64; other versions and Win32 have not been tried. The 64-bit `libpq.dll` comes with the PostgreSQL download. Your records and statements are the same as for the other databases.

- **Names.** PostgreSQL folds an unquoted name to lower case, so `[Table('Customers')]` finds the table `customers` and `[Column('CustomerID')]` its column `customerid`: the library reads the names the database really has and writes them. A name is quoted in the SQL only where it must be (capitals, spaces, reserved words), so a table created with quotes, such as `"Order Details"`, is written as such. A table in another schema is named `other.things`.
- **Search path.** An unqualified name is looked up through the connection's `search_path`, and the answer is cached per server, port, database and user. A program that changes `search_path` on a connection must qualify its table names with the schema.
- **Time zone.** A `timestamptz` column is a `TDateTime` holding a UTC moment, so the session must be in UTC. Set it in the connection, `PGAdvanced=options=-cTimeZone=UTC`: FireDAC reads the zone when it connects, so a `SET TIME ZONE` afterwards is not enough, and the library raises an error when it meets a `timestamptz` column on another zone. (Delphi 11's driver cannot convert `timestamptz` itself, so there the UTC session is what makes the value right.) `timestamp` columns do not depend on the zone, and `TSql.UtcNow` is UTC either way.
- **Key return.** `InsertReturningKey` uses `RETURNING`, so one statement inserts and returns the key of a `serial` or identity column. A trigger that cancels the insert makes it raise.
- **Types.** Integers, `boolean`, `real`, `double precision`, `numeric`, text, `date`, `time`, `timestamp`, `timestamptz`, `uuid` and `bytea` have typed columns. `money`, `interval`, `json`, `jsonb` and arrays do not: declare them as `TSqlField`. A column over a domain is read as the type behind it.
- **Long lists.** More than 500 values in `IsIn` are sent as one `jsonb` parameter and unpacked by the server, as described in [Queries](queries.md#long-lists).
- **Metadata.** Column types are read from `pg_catalog`. Temporary tables are found on their own connection and never cached. Call `TSqlMetadataCache.Clear` after schema changes while the program runs.
- **Text.** Long text and text without a length are sent as memos, which FireDAC needs for values beyond its default size.
