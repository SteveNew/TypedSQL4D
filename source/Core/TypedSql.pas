{*
 * TypedSql
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TSql and re-exported types — the one unit user code adds.
 *}

unit TypedSql;

interface

uses
  TypedSql.Statement, TypedSql.Metadata, TypedSql.Dialects, TypedSql.Expressions, TypedSql.Builders,
  TypedSql.Schema, TypedSql.Validation, TypedSql.Prepared;

type
  /// <summary>A statement prepared once, whose TSql.Param values are set before each run.</summary>
  TSqlPrepared = TypedSql.Prepared.TSqlPrepared;
  /// <summary>A table instance in a query.</summary>
  TSqlTable = TypedSql.Expressions.TSqlTable;
  /// <summary>A column or computed expression.</summary>
  TSqlField = TypedSql.Expressions.TSqlField;
  /// <summary>A condition; starts out empty.</summary>
  TSqlCondition = TypedSql.Expressions.TSqlCondition;
  /// <summary>A complete statement that can be rendered and run.</summary>
  ISqlStatement = TypedSql.Expressions.ISqlStatement;
  /// <summary>A step of a SELECT written in SQL clause order.</summary>
  ISelectFromStep = TypedSql.Expressions.ISelectFromStep;
  /// <summary>A step of a SELECT written in SQL clause order.</summary>
  ISelectJoinStep = TypedSql.Expressions.ISelectJoinStep;
  /// <summary>A step of a SELECT written in SQL clause order.</summary>
  ISelectOnStep = TypedSql.Expressions.ISelectOnStep;
  /// <summary>A step of a SELECT written in SQL clause order.</summary>
  ISelectWhereStep = TypedSql.Expressions.ISelectWhereStep;
  /// <summary>A step of a SELECT written in SQL clause order.</summary>
  ISelectGroupByStep = TypedSql.Expressions.ISelectGroupByStep;
  /// <summary>A step of a SELECT written in SQL clause order.</summary>
  ISelectHavingStep = TypedSql.Expressions.ISelectHavingStep;
  /// <summary>A step of a SELECT written in SQL clause order.</summary>
  ISelectOrderByStep = TypedSql.Expressions.ISelectOrderByStep;
  /// <summary>A step of a SELECT written in SQL clause order.</summary>
  ISelectPagingStep = TypedSql.Expressions.ISelectPagingStep;
  /// <summary>A step of a SELECT written in SQL clause order.</summary>
  ISelectTakeStep = TypedSql.Expressions.ISelectTakeStep;
  /// <summary>A complete INSERT, as InsertReturningKey takes it.</summary>
  ISqlInsert = TypedSql.Expressions.ISqlInsert;
  /// <summary>A step of an INSERT, UPDATE or DELETE.</summary>
  IInsertValueStep = TypedSql.Expressions.IInsertValueStep;
  /// <summary>A step of an INSERT, UPDATE or DELETE.</summary>
  IInsertValueMoreStep = TypedSql.Expressions.IInsertValueMoreStep;
  /// <summary>A step of an INSERT, UPDATE or DELETE.</summary>
  IUpdateSetStep = TypedSql.Expressions.IUpdateSetStep;
  /// <summary>A step of an INSERT, UPDATE or DELETE.</summary>
  IUpdateSetMoreStep = TypedSql.Expressions.IUpdateSetMoreStep;
  /// <summary>A step of an INSERT, UPDATE or DELETE.</summary>
  IUpdateWhereStep = TypedSql.Expressions.IUpdateWhereStep;
  /// <summary>A step of an INSERT, UPDATE or DELETE.</summary>
  IDeleteWhereStep = TypedSql.Expressions.IDeleteWhereStep;
  /// <summary>A step of an INSERT, UPDATE or DELETE.</summary>
  IDeleteWhereMoreStep = TypedSql.Expressions.IDeleteWhereMoreStep;
  /// <summary>A column or expression in a list; typed and untyped columns convert to it.</summary>
  TSqlColumnRef = TypedSql.Expressions.TSqlColumnRef;
  /// <summary>The value type of large decimal columns.</summary>
  TSqlDecimal = TypedSql.Expressions.TSqlDecimal;
  /// <summary>Hand-written SQL, see TSql.Raw.</summary>
  TSqlRaw = TypedSql.Expressions.TSqlRaw;
  /// <summary>A complete SELECT: it returns rows.</summary>
  ISqlSelect = TypedSql.Expressions.ISqlSelect;
  /// <summary>A rendered statement.</summary>
  TSqlStatement = TypedSql.Statement.TSqlStatement;
  /// <summary>Raised for every error detected by TypedSQL4D.</summary>
  ETypedSqlError = TypedSql.Statement.ETypedSqlError;

  /// <summary>Database-specific rendering rules.</summary>
  ISqlDialect = TypedSql.Dialects.ISqlDialect;
  /// <summary>One parameter of a rendered statement.</summary>
  TSqlParam = TypedSql.Statement.TSqlParam;
  /// <summary>Supplies table metadata while a statement is rendered.</summary>
  ISqlMetadataSource = TypedSql.Metadata.ISqlMetadataSource;
  /// <summary>The shared metadata cache; call Clear after schema changes.</summary>
  TSqlMetadataCache = TypedSql.Metadata.TSqlMetadataCache;
  /// <summary>Metadata supplied by the program itself.</summary>
  TSqlMemoryMetadata = TypedSql.Metadata.TSqlMemoryMetadata;
  /// <summary>Metadata for one table or view.</summary>
  TSqlTableInfo = TypedSql.Metadata.TSqlTableInfo;
  /// <summary>Metadata for one column.</summary>
  TSqlColumnInfo = TypedSql.Metadata.TSqlColumnInfo;
  /// <summary>Creates filled table records.</summary>
  TSqlTables = TypedSql.Schema.TSqlTables;
  /// <summary>Names the table a record describes.</summary>
  TableAttribute = TypedSql.Schema.TableAttribute;
  /// <summary>Names a column that differs from the field name.</summary>
  ColumnAttribute = TypedSql.Schema.ColumnAttribute;

  /// <summary>Checks declared records against a database.</summary>
  TSqlValidation = TypedSql.Validation.TSqlValidation;

  /// <summary>Entry point: starts every statement.</summary>
  TSql = class
  public
    /// <summary>INSERT into a table.</summary>
    class function InsertInto(const ATable: TSqlTable): IInsertValueStep; static;
    /// <summary>UPDATE a table.</summary>
    class function Update(const ATable: TSqlTable): IUpdateSetStep; static;
    /// <summary>DELETE from a table.</summary>
    class function DeleteFrom(const ATable: TSqlTable): IDeleteWhereStep; static;
    /// <summary>The escape hatch: SQL written by hand, with ? for each value. Prefer a database
    /// view for anything larger.</summary>
    class function Raw(const ASql: string; const AValues: array of Variant): TSqlRaw; static;
    /// <summary>All of the conditions must hold. Empty ones are ignored.</summary>
    class function AllOf(const AConditions: array of TSqlCondition): TSqlCondition; static;
    /// <summary>At least one of the conditions must hold. Empty ones are ignored; an empty list
    /// adds no filter at all.</summary>
    class function AnyOf(const AConditions: array of TSqlCondition): TSqlCondition; static;
    /// <summary>SELECT these columns; continue with From.</summary>
    class function Select(const AFields: array of TSqlColumnRef): ISelectFromStep; static;
    /// <summary>SELECT DISTINCT these columns; continue with From.</summary>
    class function SelectDistinct(const AFields: array of TSqlColumnRef): ISelectFromStep; static;
    /// <summary>All columns of a table: the short form for simple lookups.</summary>
    class function SelectFrom(const ATable: TSqlTable): ISelectJoinStep; static;
    /// <summary>All columns of a table, without duplicate rows, e.g. each customer once when
    /// joined to its orders.</summary>
    class function SelectDistinctFrom(const ATable: TSqlTable): ISelectJoinStep; static;
    /// <summary>COUNT(*).</summary>
    class function CountAll: TSqlField; static;
    /// <summary>The database server's current date and time in UTC, for Value, SetValue,
    /// conditions and Select. Only for TSqlColumn&lt;TDateTime&gt;.</summary>
    class function UtcNow: TSqlColumn<TDateTime>; static;
    /// <summary>True when the subquery returns at least one row. Usually correlated: the subquery's Where
    /// compares its columns with columns of the outer statement. The subquery needs table aliases of its
    /// own and has no OrderBy, Skip or Take.</summary>
    class function Exists(const ASubquery: ISqlSelect): TSqlCondition; static;
    /// <summary>True when the subquery returns no row. Prefer it to NotIn(subquery): a NULL among the
    /// selected values makes NotIn match nothing.</summary>
    class function NotExists(const ASubquery: ISqlSelect): TSqlCondition; static;
    /// <summary>A placeholder for a value that is given after the statement is rendered, with
    /// TSqlPrepared.SetValue. Valid wherever a value of type T is: an insert value, an update's SetValue
    /// and the comparisons =, &lt;&gt;, &lt;, &lt;=, &gt; and &gt;=. T is Integer, Int64, string, Boolean, Double, Currency,
    /// TDateTime, TDate, TTime or TGUID.</summary>
    class function Param<T>: TSqlColumn<T>; static;
  end;

/// <summary>The SQL Server 2016+ dialect.</summary>
function SqlServerDialect: ISqlDialect;
/// <summary>The SQLite dialect.</summary>
function SQLiteDialect: ISqlDialect;

implementation

function SqlServerDialect: ISqlDialect;
begin
  Result := TypedSql.Dialects.SqlServerDialect;
end;

function SQLiteDialect: ISqlDialect;
begin
  Result := TypedSql.Dialects.SQLiteDialect;
end;

class function TSql.AllOf(const AConditions: array of TSqlCondition): TSqlCondition;
begin
  for var Condition in AConditions do
    Result := Result and Condition;
end;

class function TSql.AnyOf(const AConditions: array of TSqlCondition): TSqlCondition;
begin
  for var Condition in AConditions do
    Result := Result or Condition;
end;

function SelectColumns(const AFields: array of TSqlColumnRef; ADistinct: Boolean): ISelectFromStep;
begin
  if Length(AFields) = 0 then
    raise ETypedSqlError.Create('Select needs at least one column: use TSql.SelectFrom(Table) for all of them.');
  Result := TSqlSelectBuilder.Create(AFields, ADistinct);
end;

class function TSql.Select(const AFields: array of TSqlColumnRef): ISelectFromStep;
begin
  Result := SelectColumns(AFields, False);
end;

class function TSql.SelectDistinct(const AFields: array of TSqlColumnRef): ISelectFromStep;
begin
  Result := SelectColumns(AFields, True);
end;

class function TSql.SelectFrom(const ATable: TSqlTable): ISelectJoinStep;
begin
  var Steps: ISelectFromStep := TSqlSelectBuilder.Create([], False);
  Result := Steps.From(ATable);
end;

class function TSql.SelectDistinctFrom(const ATable: TSqlTable): ISelectJoinStep;
begin
  var Steps: ISelectFromStep := TSqlSelectBuilder.Create([], True);
  Result := Steps.From(ATable);
end;

class function TSql.CountAll: TSqlField;
begin
  Result := SqlCountAll;
end;

class function TSql.Param<T>: TSqlColumn<T>;
begin
  Result := TSqlColumn<T>.NewParam;
end;

class function TSql.UtcNow: TSqlColumn<TDateTime>;
begin
  Result := SqlUtcNow;
end;

class function TSql.InsertInto(const ATable: TSqlTable): IInsertValueStep;
begin
  Result := TSqlInsertBuilder.Create(ATable);
end;

class function TSql.Update(const ATable: TSqlTable): IUpdateSetStep;
begin
  Result := TSqlUpdateBuilder.Create(ATable);
end;

class function TSql.Exists(const ASubquery: ISqlSelect): TSqlCondition;
begin
  Result := SqlExists(ASubquery, False);
end;

class function TSql.NotExists(const ASubquery: ISqlSelect): TSqlCondition;
begin
  Result := SqlExists(ASubquery, True);
end;

class function TSql.DeleteFrom(const ATable: TSqlTable): IDeleteWhereStep;
begin
  Result := TSqlDeleteBuilder.Create(ATable);
end;

class function TSql.Raw(const ASql: string; const AValues: array of Variant): TSqlRaw;
begin
  Result := SqlRaw(ASql, AValues);
end;

end.
