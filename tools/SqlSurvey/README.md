# SqlSurvey

Reads a Delphi code base and reports the SQL in it: how much there is, how it reaches the queries,
how much of it TypedSQL4D could express today, what is specific to SQL Server and how often values
are put into the SQL text instead of passed as parameters.

It needs no database and does not compile your code. It only reads your files, and it does not use
TypedSQL4D, so it is also useful on its own, for example before moving to another database.

## Running it

`pwsh build.ps1` builds it to `build\<version>-<platform>\survey\SqlSurvey.exe`. You can also open
`SqlSurvey.dpr` in the IDE and build it there.

```
SqlSurvey <folder> [<folder> ...] [-out <report folder>]
```

All `.pas`, `.dpr`, `.inc` and text `.dfm` files below the folders are read. `__history` and
`__recovery` folders are skipped. The report folder may not lie inside a scanned folder; without
`-out` it is `sql-survey-report` in the current folder, and existing reports there are replaced.

## The two reports

| File | Contents | Share it? |
|---|---|---|
| `summary.md` | Counts only. Every word in it is fixed in the tool: no file names, SQL, table names or names from your code. | Made to be shared. Read it first. |
| `details.md` | File, line, SQL and findings for every piece of SQL, and the files that were skipped. | **No.** It contains your SQL. |

## What the findings mean

| Finding | Meaning |
|---|---|
| Assigned directly, added line by line, in a form | `SQL.Text`, `CommandText`, `Execute`, `ExecSQL`, `SQL.Add` or a form property holds it |
| Through a constant, through a variable, returned by a function | It gets to a query by that name, also across units |
| Not traced | The code does not show that it reaches a query |
| Expressible today | TypedSQL4D can write it |
| Needs something missing | It uses at least one feature listed under "Missing" |
| Cannot tell | Part of its shape is decided at run time: a table name, a column list, a whole condition, or lines added only in some cases. `summary.md` counts each reason |
| Other statements by kind | Statements that do not read or change rows, by their first words, such as `CREATE TABLE`, `EXEC` or `SET NOCOUNT`. It also counts a query's whole text that is not recognised as SQL, such as a procedure name |
| Fragment | A single clause such as `AND a = 1`, on its own |
| Values glued into the text | A value is joined into the SQL instead of passed as a parameter |
| Written or run in a loop | The SQL is written, or its query is run, inside `for`, `while` or `repeat` in the same routine. Such a statement runs many times: a candidate for `Prepare`, and where values are glued into it, for `TSql.Param`. `summary.md` counts them, and how many of them glue values |

## How results are read

`summary.md` also counts how the code reads the fields of results: calls of `FieldByName`, uses of `Fields[...]`, and the typed accessors (`AsString`, `AsInteger`, `AsFloat` and so on). An accessor right after `ParamByName(...)` or `Params[...]` sets a parameter and is not counted. Compare these counts with the number of statements to see how much of the code reads results by hand, as opposed to grids and data-aware controls, which need no code. A field that is written through an accessor is counted too, and a field named by a variable is counted only when an accessor follows.

## Limits

The result is an **estimate** from reading text. Use it to see the size and the shape of the SQL,
then look at `details.md`.

- `GETUTCDATE()` and `SYSUTCDATETIME()` on their own count as expressible (`TSql.UtcNow`); inside `DATEADD` or other
  calculations they are still listed as missing. They stay in the SQL Server list either way.
- A loop is found by reading the routine, so a query run in a loop of another routine is not seen.
- SQL passed to your own helper methods (`Fetch('SELECT ...')`) is listed as not traced.
- A field or global filled in one routine and used in another is not traced.
- Names are matched by name, not by type. When several other files declare the same constant or
  function, none of them is chosen.
- All branches of conditional compilation are read. Where that leaves a routine with an `end` too
  many or too few, the tool carries on, but may attribute a few lines to the wrong routine.
- A file is read up to an unterminated string or comment; such files are counted as partly read and
  listed in `details.md`.
- A global variable initialised with SQL, and an `.inc` file holding bare statements, are not read.
- In forms, only `SQL.Strings` properties and `CommandText` are read. Forms saved in binary form are
  skipped; switch them to text in the IDE to include them.
- The values behind parameters are not followed, so the tool cannot say, for example, where a date
  column is compared with `Now`.
- Text that merely looks like SQL, such as expected SQL in unit tests, is counted too.
