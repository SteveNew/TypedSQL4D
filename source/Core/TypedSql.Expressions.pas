{*
 * TypedSql.Expressions
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TSqlTable, TSqlField, TSqlColumn, TSqlDecimal, TSqlCondition, TSqlRenderContext — records and
 * operators that build SQL structures.
 *}

unit TypedSql.Expressions;

interface

uses
  System.SysUtils, System.SyncObjs, System.Variants, System.TypInfo, System.Generics.Collections, Data.DB, Data.FmtBcd,
  TypedSql.Statement, TypedSql.Metadata, TypedSql.Dialects, System.Rtti, System.Math, TypedSql.JsonLists;

type
  TSqlRenderContext = class;
  ISqlSelect = interface;

  /// <summary>Internal: a value expression that can be rendered.</summary>
  ISqlExpr = interface
    ['{91C3A7F0-52B8-4D1E-8A64-0E9B7C2D5F13}']
    /// <summary>SQL text of the expression.</summary>
    function Render(const AContext: TSqlRenderContext): string;
    /// <summary>Column name for a plain column; empty for computed expressions.</summary>
    function ColumnName: string;
    /// <summary>Metadata that decides the type of values used with this expression.</summary>
    function TryTargetColumn(const AContext: TSqlRenderContext; out AColumn: TSqlColumnInfo;
      out ADisplayName: string): Boolean;
  end;

  /// <summary>Internal: a condition node that can be rendered.</summary>
  ISqlPredicate = interface
    ['{4E8D2B61-7A09-4C35-B1F8-6D3E9A0C7B24}']
    /// <summary>SQL text of the condition.</summary>
    function Render(const AContext: TSqlRenderContext): string;
    /// <summary>True when the condition cannot restrict any row.</summary>
    function AlwaysTrue: Boolean;
    /// <summary>True when the condition can never hold.</summary>
    function AlwaysFalse: Boolean;
  end;

  /// <summary>A condition. An uninitialised condition is empty and adds nothing.</summary>
  TSqlCondition = record
  private
    FNode: ISqlPredicate;
    class function From(const ANode: ISqlPredicate): TSqlCondition; static;
  public
    /// <summary>Makes every new condition empty.</summary>
    class operator Initialize(out ADest: TSqlCondition);
    /// <summary>True when the condition adds nothing.</summary>
    function IsEmpty: Boolean;
    /// <summary>True when the condition cannot restrict any row, such as NotIn([]).</summary>
    function IsAlwaysTrue: Boolean;
    /// <summary>Both must hold. An empty side is ignored.</summary>
    class operator LogicalAnd(const A, B: TSqlCondition): TSqlCondition;
    /// <summary>Either must hold. An empty side is ignored.</summary>
    class operator LogicalOr(const A, B: TSqlCondition): TSqlCondition;
    /// <summary>Negates the condition. An empty condition stays empty.</summary>
    class operator LogicalNot(const A: TSqlCondition): TSqlCondition;
  end;

  /// <summary>A column or computed expression. Comparisons return conditions.</summary>
  TSqlField = record
  private
    FExpr: ISqlExpr;
    FAlias: string;
    class function From(const AExpr: ISqlExpr): TSqlField; static;
  public
    /// <summary>The same expression under another name in the result.</summary>
    function Named(const AAlias: string): TSqlField;
    /// <summary>Name of the field in the result dataset, the Named alias or the column name:
    /// Query.FieldByName(Column.AsName).</summary>
    function AsName: string;
    /// <summary>Used by builders: SQL text of the expression, without its alias.</summary>
    function RenderExpression(const AContext: TSqlRenderContext): string;
    /// <summary>Column name for a plain column; empty for computed expressions.</summary>
    function ColumnName: string;
    /// <summary>Metadata of the column behind this field.</summary>
    function TryColumnInfo(const AContext: TSqlRenderContext; out AColumn: TSqlColumnInfo): Boolean;
    /// <summary>The Named alias; empty when none was given.</summary>
    property Alias: string read FAlias;

    /// <summary>Column equals column.</summary>
    class operator Equal(const A, B: TSqlField): TSqlCondition;
    /// <summary>Equals a value; Null renders IS NULL.</summary>
    class operator Equal(const A: TSqlField; const B: Variant): TSqlCondition;
    /// <summary>Equals an exact decimal.</summary>
    class operator Equal(const A: TSqlField; const B: TBcd): TSqlCondition;
    /// <summary>Differs from an exact decimal.</summary>
    class operator NotEqual(const A: TSqlField; const B: TBcd): TSqlCondition;
    /// <summary>Less than an exact decimal.</summary>
    class operator LessThan(const A: TSqlField; const B: TBcd): TSqlCondition;
    /// <summary>At most an exact decimal.</summary>
    class operator LessThanOrEqual(const A: TSqlField; const B: TBcd): TSqlCondition;
    /// <summary>Greater than an exact decimal.</summary>
    class operator GreaterThan(const A: TSqlField; const B: TBcd): TSqlCondition;
    /// <summary>At least an exact decimal.</summary>
    class operator GreaterThanOrEqual(const A: TSqlField; const B: TBcd): TSqlCondition;
    /// <summary>Equals a GUID.</summary>
    class operator Equal(const A: TSqlField; const B: TGUID): TSqlCondition;
    /// <summary>Column differs from column.</summary>
    class operator NotEqual(const A, B: TSqlField): TSqlCondition;
    /// <summary>Differs from a value; Null renders IS NOT NULL.</summary>
    class operator NotEqual(const A: TSqlField; const B: Variant): TSqlCondition;
    /// <summary>Differs from a GUID.</summary>
    class operator NotEqual(const A: TSqlField; const B: TGUID): TSqlCondition;
    /// <summary>Less than a column.</summary>
    class operator LessThan(const A, B: TSqlField): TSqlCondition;
    /// <summary>Less than a value.</summary>
    class operator LessThan(const A: TSqlField; const B: Variant): TSqlCondition;
    /// <summary>At most a column.</summary>
    class operator LessThanOrEqual(const A, B: TSqlField): TSqlCondition;
    /// <summary>At most a value.</summary>
    class operator LessThanOrEqual(const A: TSqlField; const B: Variant): TSqlCondition;
    /// <summary>Greater than a column.</summary>
    class operator GreaterThan(const A, B: TSqlField): TSqlCondition;
    /// <summary>Greater than a value.</summary>
    class operator GreaterThan(const A: TSqlField; const B: Variant): TSqlCondition;
    /// <summary>At least a column.</summary>
    class operator GreaterThanOrEqual(const A, B: TSqlField): TSqlCondition;
    /// <summary>At least a value.</summary>
    class operator GreaterThanOrEqual(const A: TSqlField; const B: Variant): TSqlCondition;

    /// <summary>COUNT of the non-null values.</summary>
    function Count: TSqlField;
    /// <summary>COUNT of the different non-null values.</summary>
    function CountDistinct: TSqlField;
    /// <summary>SUM.</summary>
    function Sum: TSqlField;
    /// <summary>MIN; values compared with it take the column's type.</summary>
    function Min: TSqlField;
    /// <summary>MAX; values compared with it take the column's type.</summary>
    function Max: TSqlField;
    /// <summary>AVG.</summary>
    function Avg: TSqlField;

    /// <summary>IS NULL.</summary>
    function IsNull: TSqlCondition;
    /// <summary>IS NOT NULL.</summary>
    function IsNotNull: TSqlCondition;
    /// <summary>One of the values. An empty list matches nothing.</summary>
    function IsIn(const AValues: array of Variant): TSqlCondition; overload;
    /// <summary>None of the values. An empty list matches everything.</summary>
    function NotIn(const AValues: array of Variant): TSqlCondition; overload;
    /// <summary>One of the values the subquery selects. The subquery selects exactly one column, has no
    /// OrderBy, Skip or Take, and needs table aliases of its own.</summary>
    function IsIn(const ASubquery: ISqlSelect): TSqlCondition; overload;
    /// <summary>None of the values the subquery selects. A NULL among them makes this match no row, as in
    /// SQL: prefer TSql.NotExists.</summary>
    function NotIn(const ASubquery: ISqlSelect): TSqlCondition; overload;
    /// <summary>One of the GUIDs. An empty list matches nothing. For an untyped field only: a TSqlColumn&lt;TGUID&gt;
    /// takes its GUIDs in IsIn. This has its own name because an IsIn overload for GUIDs would make IsIn([]) on an
    /// untyped field ambiguous to the compiler.</summary>
    function IsInGuids(const AValues: array of TGUID): TSqlCondition;
    /// <summary>None of the GUIDs. An empty list matches everything. For an untyped field only: see
    /// IsInGuids.</summary>
    function NotInGuids(const AValues: array of TGUID): TSqlCondition;
    /// <summary>Within the two values, both included.</summary>
    function Between(const ALow, AHigh: Variant): TSqlCondition;
    /// <summary>Matches a LIKE pattern as given.</summary>
    function Like(const APattern: string): TSqlCondition; overload;
    /// <summary>Starts with the text; wildcards in it are ordinary characters.</summary>
    function StartsWith(const AText: string): TSqlCondition; overload;
    /// <summary>Ends with the text; wildcards in it are ordinary characters.</summary>
    function EndsWith(const AText: string): TSqlCondition; overload;
    /// <summary>Contains the text; wildcards in it are ordinary characters.</summary>
    function Contains(const AText: string): TSqlCondition; overload;

    /// <summary>Sum with a column. Supported in SetValue only.</summary>
    class operator Add(const A, B: TSqlField): TSqlField;
    /// <summary>Sum with a value. Supported in SetValue only.</summary>
    class operator Add(const A: TSqlField; const B: Variant): TSqlField;
    /// <summary>Difference to a column. Supported in SetValue only.</summary>
    class operator Subtract(const A, B: TSqlField): TSqlField;
    /// <summary>Difference to a value. Supported in SetValue only.</summary>
    class operator Subtract(const A: TSqlField; const B: Variant): TSqlField;
  end;

  /// <summary>A value of a decimal column too large or too precise for Currency. Integers,
  /// Currency and TBcd values keep every digit; a floating point value is sent as a Double.</summary>
  TSqlDecimal = record
  private
    FValue: Variant;
  public
    /// <summary>An exact decimal.</summary>
    class operator Implicit(const A: TBcd): TSqlDecimal;
    /// <summary>An integer, exactly.</summary>
    class operator Implicit(const A: Int64): TSqlDecimal;
    /// <summary>An unsigned integer, exactly.</summary>
    class operator Implicit(const A: UInt64): TSqlDecimal;
    /// <summary>A Currency value, exactly.</summary>
    class operator Implicit(const A: Currency): TSqlDecimal;
    /// <summary>A floating point value, as precise as a Double.</summary>
    class operator Implicit(const A: Extended): TSqlDecimal;
    /// <summary>The value that is sent to the database.</summary>
    property AsVariant: Variant read FValue;
  end;

  /// <summary>Internal: the comparison a typed column asks for.</summary>
  TSqlComparison = (cmpEqual, cmpNotEqual, cmpLess, cmpLessOrEqual, cmpGreater, cmpGreaterOrEqual);

  /// <summary>A column or expression in a list such as Select, GroupBy or OrderBy. Typed and
  /// untyped columns both convert to it; you never need to write its name.</summary>
  TSqlColumnRef = record
  private
    FField: TSqlField;
  public
    /// <summary>An untyped column or expression.</summary>
    class operator Implicit(const A: TSqlField): TSqlColumnRef;
    /// <summary>The column or expression.</summary>
    property Field: TSqlField read FField;
  end;

  /// <summary>A column holding values of type T: Integer, Int64, string, Boolean, Double,
  /// Currency, TDateTime, TDate, TTime, TGUID or TSqlDecimal. Comparing or assigning a value of another
  /// type does not compile. NULL is written with IsNull, SetNull and ValueNull.</summary>
  TSqlColumn<T> = record
  private
    FField: TSqlField;   // the only data field: TSqlTables fills it through RTTI
  public
    /// <summary>Equal to a value.</summary>
    class operator Equal(const A: TSqlColumn<T>; const B: T): TSqlCondition;
    /// <summary>Equal to a column.</summary>
    class operator Equal(const A, B: TSqlColumn<T>): TSqlCondition;
    /// <summary>Equal to an untyped column or expression.</summary>
    class operator Equal(const A: TSqlColumn<T>; const B: TSqlField): TSqlCondition;
    /// <summary>Untyped column or expression: equal to the typed column.</summary>
    class operator Equal(const A: TSqlField; const B: TSqlColumn<T>): TSqlCondition;
    /// <summary>Differs from a value.</summary>
    class operator NotEqual(const A: TSqlColumn<T>; const B: T): TSqlCondition;
    /// <summary>Differs from a column.</summary>
    class operator NotEqual(const A, B: TSqlColumn<T>): TSqlCondition;
    /// <summary>Differs from an untyped column or expression.</summary>
    class operator NotEqual(const A: TSqlColumn<T>; const B: TSqlField): TSqlCondition;
    /// <summary>Untyped column or expression: differs from the typed column.</summary>
    class operator NotEqual(const A: TSqlField; const B: TSqlColumn<T>): TSqlCondition;
    /// <summary>Less than a value.</summary>
    class operator LessThan(const A: TSqlColumn<T>; const B: T): TSqlCondition;
    /// <summary>Less than a column.</summary>
    class operator LessThan(const A, B: TSqlColumn<T>): TSqlCondition;
    /// <summary>Less than an untyped column or expression.</summary>
    class operator LessThan(const A: TSqlColumn<T>; const B: TSqlField): TSqlCondition;
    /// <summary>Untyped column or expression: less than the typed column.</summary>
    class operator LessThan(const A: TSqlField; const B: TSqlColumn<T>): TSqlCondition;
    /// <summary>At most a value.</summary>
    class operator LessThanOrEqual(const A: TSqlColumn<T>; const B: T): TSqlCondition;
    /// <summary>At most a column.</summary>
    class operator LessThanOrEqual(const A, B: TSqlColumn<T>): TSqlCondition;
    /// <summary>At most an untyped column or expression.</summary>
    class operator LessThanOrEqual(const A: TSqlColumn<T>; const B: TSqlField): TSqlCondition;
    /// <summary>Untyped column or expression: at most the typed column.</summary>
    class operator LessThanOrEqual(const A: TSqlField; const B: TSqlColumn<T>): TSqlCondition;
    /// <summary>Greater than a value.</summary>
    class operator GreaterThan(const A: TSqlColumn<T>; const B: T): TSqlCondition;
    /// <summary>Greater than a column.</summary>
    class operator GreaterThan(const A, B: TSqlColumn<T>): TSqlCondition;
    /// <summary>Greater than an untyped column or expression.</summary>
    class operator GreaterThan(const A: TSqlColumn<T>; const B: TSqlField): TSqlCondition;
    /// <summary>Untyped column or expression: greater than the typed column.</summary>
    class operator GreaterThan(const A: TSqlField; const B: TSqlColumn<T>): TSqlCondition;
    /// <summary>At least a value.</summary>
    class operator GreaterThanOrEqual(const A: TSqlColumn<T>; const B: T): TSqlCondition;
    /// <summary>At least a column.</summary>
    class operator GreaterThanOrEqual(const A, B: TSqlColumn<T>): TSqlCondition;
    /// <summary>At least an untyped column or expression.</summary>
    class operator GreaterThanOrEqual(const A: TSqlColumn<T>; const B: TSqlField): TSqlCondition;
    /// <summary>Untyped column or expression: at least the typed column.</summary>
    class operator GreaterThanOrEqual(const A: TSqlField; const B: TSqlColumn<T>): TSqlCondition;
    /// <summary>Sum with a value. Supported in SetValue only.</summary>
    class operator Add(const A: TSqlColumn<T>; const B: T): TSqlColumn<T>;
    /// <summary>Sum with a column. Supported in SetValue only.</summary>
    class operator Add(const A, B: TSqlColumn<T>): TSqlColumn<T>;
    /// <summary>Difference to a value. Supported in SetValue only.</summary>
    class operator Subtract(const A: TSqlColumn<T>; const B: T): TSqlColumn<T>;
    /// <summary>Difference to a column. Supported in SetValue only.</summary>
    class operator Subtract(const A, B: TSqlColumn<T>): TSqlColumn<T>;
    /// <summary>Lets the column appear in Select, GroupBy, OrderBy, SetNull and ValueNull.</summary>
    class operator Implicit(const A: TSqlColumn<T>): TSqlColumnRef;
    /// <summary>IS NULL.</summary>
    function IsNull: TSqlCondition;
    /// <summary>IS NOT NULL.</summary>
    function IsNotNull: TSqlCondition;
    /// <summary>One of the values. An empty list matches nothing.</summary>
    function IsIn(const AValues: array of T): TSqlCondition; overload;
    /// <summary>None of the values. An empty list matches everything.</summary>
    function NotIn(const AValues: array of T): TSqlCondition; overload;
    /// <summary>One of the values the subquery selects. The subquery selects exactly one column, has no
    /// OrderBy, Skip or Take, and needs table aliases of its own.</summary>
    function IsIn(const ASubquery: ISqlSelect): TSqlCondition; overload;
    /// <summary>None of the values the subquery selects. A NULL among them makes this match no row, as in
    /// SQL: prefer TSql.NotExists.</summary>
    function NotIn(const ASubquery: ISqlSelect): TSqlCondition; overload;
    /// <summary>Within the two values, both included.</summary>
    function Between(const ALow, AHigh: T): TSqlCondition;
    /// <summary>Matches a LIKE pattern as given. String columns only.</summary>
    function Like(const APattern: string): TSqlCondition;
    /// <summary>Starts with the text. String columns only.</summary>
    function StartsWith(const AText: string): TSqlCondition;
    /// <summary>Ends with the text. String columns only.</summary>
    function EndsWith(const AText: string): TSqlCondition;
    /// <summary>Contains the text. String columns only.</summary>
    function Contains(const AText: string): TSqlCondition;
    /// <summary>COUNT of the non-null values.</summary>
    function Count: TSqlColumn<Int64>;
    /// <summary>COUNT of the different non-null values.</summary>
    function CountDistinct: TSqlColumn<Int64>;
    /// <summary>SUM.</summary>
    function Sum: TSqlColumn<T>;
    /// <summary>MIN.</summary>
    function Min: TSqlColumn<T>;
    /// <summary>MAX.</summary>
    function Max: TSqlColumn<T>;
    /// <summary>AVG.</summary>
    function Avg: TSqlColumn<Double>;
    /// <summary>The same column under another name in the result.</summary>
    function Named(const AAlias: string): TSqlColumn<T>;
    /// <summary>Name of the field in the result dataset: Query.FieldByName(Column.AsName).</summary>
    function AsName: string;
    /// <summary>The untyped column, e.g. for a method of your own that takes TSqlField.</summary>
    property Field: TSqlField read FField;
    /// <summary>Internal: a placeholder for a value given later; use TSql.Param.</summary>
    class function NewParam: TSqlColumn<T>; static;
  end;

  /// <summary>SQL written by hand (TSql.Raw), usable as a condition or as an expression.</summary>
  TSqlRaw = record
  private
    FExpr: ISqlExpr;
    FPredicate: ISqlPredicate;
  public
    /// <summary>The expression under a name, for use in Select.</summary>
    function Named(const AAlias: string): TSqlField;
    /// <summary>Use as a condition.</summary>
    class operator Implicit(const A: TSqlRaw): TSqlCondition;
    /// <summary>Use as an expression.</summary>
    class operator Implicit(const A: TSqlRaw): TSqlField;
    /// <summary>Use in a list such as Select or OrderBy.</summary>
    class operator Implicit(const A: TSqlRaw): TSqlColumnRef;
  end;

  /// <summary>A table instance in a query: name plus optional alias.</summary>
  TSqlTable = record
  private
    FName: string;
    FAlias: string;
  public
    /// <summary>Creates a table instance. Without an alias the table name qualifies columns.</summary>
    class function Create(const AName: string; const AAlias: string = ''): TSqlTable; static;
    /// <summary>A column of this table.</summary>
    function Column(const AName: string): TSqlField;
    /// <summary>The alias, or the name when there is no alias.</summary>
    function Qualifier: string;
    /// <summary>Table name as declared.</summary>
    property Name: string read FName;
    /// <summary>Alias; empty when none was given.</summary>
    property Alias: string read FAlias;
  end;

  /// <summary>A complete statement: it can be rendered, shown and run by an adapter.</summary>
  ISqlStatement = interface
    ['{C3F1A9E2-6B4D-4A08-9E57-1D2C8B7F0A36}']
    /// <summary>Renders SQL text and parameters for a dialect.</summary>
    function Build(const ADialect: ISqlDialect; const AMetadata: ISqlMetadataSource = nil): TSqlStatement;
    /// <summary>The SQL text only; values appear as :p1, :p2. To run a statement use an
    /// adapter: assigning this text to a query leaves its parameters unset.</summary>
    function AsSql(const ADialect: ISqlDialect; const AMetadata: ISqlMetadataSource = nil): string;
    /// <summary>The SQL text and parameters as readable text.</summary>
    function DebugText(const ADialect: ISqlDialect; const AMetadata: ISqlMetadataSource = nil): string;
  end;

  ISelectJoinStep = interface;
  ISelectOnStep = interface;

  /// <summary>A complete SELECT: it returns rows.</summary>
  ISqlSelect = interface(ISqlStatement)
    ['{8A6E2C14-0D9B-4F73-B5A1-7C4E9F3D2B80}']
  end;

  /// <summary>Internal: a SELECT that can be rendered inside another statement, into its context.</summary>
  ISqlSubquery = interface
    ['{2D7B5E90-6C14-4A3F-8E21-B09F4D6A7C58}']
    /// <summary>SQL text of the select, for IN or EXISTS. AUse names the use in error messages.
    /// ASingleColumn: the select must select exactly one column.</summary>
    function RenderSubquery(const AContext: TSqlRenderContext; ASingleColumn: Boolean;
      const AUse: string): string;
  end;

  /// <summary>After Skip: Take, or the statement is complete.</summary>
  ISelectTakeStep = interface(ISqlSelect)
    ['{496015E2-2BB2-4248-B9FE-3C7CD422FD46}']
    /// <summary>Returns at most this many rows.</summary>
    function Take(ACount: Integer): ISqlSelect;
  end;

  /// <summary>Paging, or the statement is complete.</summary>
  ISelectPagingStep = interface(ISqlSelect)
    ['{E2CFF7B6-49B8-473A-9C9F-299674652EC0}']
    /// <summary>Skips rows; requires OrderBy.</summary>
    function Skip(ACount: Integer): ISelectTakeStep;
    /// <summary>Returns at most this many rows.</summary>
    function Take(ACount: Integer): ISqlSelect;
  end;

  /// <summary>Ordering and what may follow it.</summary>
  ISelectOrderByStep = interface(ISelectPagingStep)
    ['{5102C6F4-5C59-4491-A03C-449925D35EEA}']
    /// <summary>Ascending order; repeated calls add further keys.</summary>
    function OrderBy(const AField: TSqlColumnRef): ISelectOrderByStep;
    /// <summary>Descending order.</summary>
    function OrderByDesc(const AField: TSqlColumnRef): ISelectOrderByStep;
  end;

  /// <summary>After GroupBy: Having and what may follow it.</summary>
  ISelectHavingStep = interface(ISelectOrderByStep)
    ['{470A12A9-AA8E-4438-8153-9B891A853FD8}']
    /// <summary>Filters the groups.</summary>
    function Having(const AFilter: TSqlCondition): ISelectOrderByStep;
  end;

  /// <summary>Grouping and what may follow it.</summary>
  ISelectGroupByStep = interface(ISelectOrderByStep)
    ['{B716EAF5-F509-404D-A346-57F937C20039}']
    /// <summary>Groups the rows.</summary>
    function GroupBy(const AFields: array of TSqlColumnRef): ISelectHavingStep;
  end;

  /// <summary>Filtering and what may follow it.</summary>
  ISelectWhereStep = interface(ISelectGroupByStep)
    ['{505FE81C-9DC0-4BF9-8757-1217741BBD09}']
    /// <summary>Adds a filter; repeated calls must all hold. An empty filter adds nothing.</summary>
    function Where(const AFilter: TSqlCondition): ISelectWhereStep;
    /// <summary>Adds the filter only when AApply is True.</summary>
    function WhereIf(AApply: Boolean; const AFilter: TSqlCondition): ISelectWhereStep;
  end;

  /// <summary>After From: joins and what may follow them.</summary>
  ISelectJoinStep = interface(ISelectWhereStep)
    ['{01ADB590-77DA-4F32-8AF0-97D4354CFF4E}']
    /// <summary>Inner join; follow with On.</summary>
    function Join(const ATable: TSqlTable): ISelectOnStep;
    /// <summary>Left outer join; follow with On.</summary>
    function LeftJoin(const ATable: TSqlTable): ISelectOnStep;
  end;

  /// <summary>After Join: only On.</summary>
  ISelectOnStep = interface
    ['{C9D86540-0B4E-4D34-92A2-04D25F4F1386}']
    /// <summary>The condition that joins the table.</summary>
    function On(const ACondition: TSqlCondition): ISelectJoinStep;
  end;

  /// <summary>After the column list: only From.</summary>
  ISelectFromStep = interface
    ['{31E2344F-F04E-4198-A56A-6133B3401CD3}']
    /// <summary>The first table of the statement.</summary>
    function From(const ATable: TSqlTable): ISelectJoinStep;
  end;

  IInsertValueMoreStep = interface;
  IUpdateSetMoreStep = interface;

  /// <summary>A complete INSERT: it has at least one value.</summary>
  ISqlInsert = interface(ISqlStatement)
    ['{71DA44CB-2E05-4BB3-B90A-8556C7C6215C}']
    /// <summary>Renders the insert so that the new key can be read.</summary>
    function BuildReturningKey(const ADialect: ISqlDialect; const AMetadata: ISqlMetadataSource = nil): TSqlStatement;
  end;

  /// <summary>After InsertInto: a first value.</summary>
  IInsertValueStep = interface
    ['{0CDF57F7-A776-4E83-8D26-24931F585ADC}']
    /// <summary>Gives a column its value.</summary>
    function Value(const AField: TSqlField; const AValue: Variant): IInsertValueMoreStep; overload;
    /// <summary>Gives a column a GUID.</summary>
    function Value(const AField: TSqlField; const AValue: TGUID): IInsertValueMoreStep; overload;
    /// <summary>Gives a column an exact decimal.</summary>
    function Value(const AField: TSqlField; const AValue: TBcd): IInsertValueMoreStep; overload;
    /// <summary>Inserts NULL into a column.</summary>
    function ValueNull(const AField: TSqlColumnRef): IInsertValueMoreStep;
    /// <summary>Gives a Integer column its value.</summary>
    function Value(const AColumn: TSqlColumn<Integer>; const AValue: Integer): IInsertValueMoreStep; overload;
    /// <summary>Gives a Int64 column its value.</summary>
    function Value(const AColumn: TSqlColumn<Int64>; const AValue: Int64): IInsertValueMoreStep; overload;
    /// <summary>Gives a string column its value.</summary>
    function Value(const AColumn: TSqlColumn<string>; const AValue: string): IInsertValueMoreStep; overload;
    /// <summary>Gives a Boolean column its value.</summary>
    function Value(const AColumn: TSqlColumn<Boolean>; const AValue: Boolean): IInsertValueMoreStep; overload;
    /// <summary>Gives a Double column its value.</summary>
    function Value(const AColumn: TSqlColumn<Double>; const AValue: Double): IInsertValueMoreStep; overload;
    /// <summary>Gives a Currency column its value.</summary>
    function Value(const AColumn: TSqlColumn<Currency>; const AValue: Currency): IInsertValueMoreStep; overload;
    /// <summary>Gives a TDateTime column its value.</summary>
    function Value(const AColumn: TSqlColumn<TDateTime>; const AValue: TDateTime): IInsertValueMoreStep; overload;
    /// <summary>Gives a TDateTime column the server's time, TSql.UtcNow. A placeholder, TSql.Param&lt;TDateTime&gt;, takes its
    /// value later. Nothing else can be taken from an expression: an insert has no row to read.</summary>
    function Value(const AColumn, ASource: TSqlColumn<TDateTime>): IInsertValueMoreStep; overload;
    /// <summary>Gives a Integer column a placeholder, TSql.Param&lt;Integer&gt;, whose value is set after rendering.</summary>
    function Value(const AColumn, ASource: TSqlColumn<Integer>): IInsertValueMoreStep; overload;
    /// <summary>Gives a Int64 column a placeholder, TSql.Param&lt;Int64&gt;, whose value is set after rendering.</summary>
    function Value(const AColumn, ASource: TSqlColumn<Int64>): IInsertValueMoreStep; overload;
    /// <summary>Gives a string column a placeholder, TSql.Param&lt;string&gt;, whose value is set after rendering.</summary>
    function Value(const AColumn, ASource: TSqlColumn<string>): IInsertValueMoreStep; overload;
    /// <summary>Gives a Boolean column a placeholder, TSql.Param&lt;Boolean&gt;, whose value is set after rendering.</summary>
    function Value(const AColumn, ASource: TSqlColumn<Boolean>): IInsertValueMoreStep; overload;
    /// <summary>Gives a Double column a placeholder, TSql.Param&lt;Double&gt;, whose value is set after rendering.</summary>
    function Value(const AColumn, ASource: TSqlColumn<Double>): IInsertValueMoreStep; overload;
    /// <summary>Gives a Currency column a placeholder, TSql.Param&lt;Currency&gt;, whose value is set after rendering.</summary>
    function Value(const AColumn, ASource: TSqlColumn<Currency>): IInsertValueMoreStep; overload;
    /// <summary>Gives a TDate column a placeholder, TSql.Param&lt;TDate&gt;, whose value is set after rendering.</summary>
    function Value(const AColumn, ASource: TSqlColumn<TDate>): IInsertValueMoreStep; overload;
    /// <summary>Gives a TTime column a placeholder, TSql.Param&lt;TTime&gt;, whose value is set after rendering.</summary>
    function Value(const AColumn, ASource: TSqlColumn<TTime>): IInsertValueMoreStep; overload;
    /// <summary>Gives a TGUID column a placeholder, TSql.Param&lt;TGUID&gt;, whose value is set after rendering.</summary>
    function Value(const AColumn, ASource: TSqlColumn<TGUID>): IInsertValueMoreStep; overload;
    /// <summary>Gives a TDate column its value.</summary>
    function Value(const AColumn: TSqlColumn<TDate>; const AValue: TDate): IInsertValueMoreStep; overload;
    /// <summary>Gives a TTime column its value.</summary>
    function Value(const AColumn: TSqlColumn<TTime>; const AValue: TTime): IInsertValueMoreStep; overload;
    /// <summary>Gives a TGUID column its value.</summary>
    function Value(const AColumn: TSqlColumn<TGUID>; const AValue: TGUID): IInsertValueMoreStep; overload;
    /// <summary>Gives a TSqlDecimal column its value.</summary>
    function Value(const AColumn: TSqlColumn<TSqlDecimal>; const AValue: TSqlDecimal): IInsertValueMoreStep; overload;
  end;

  /// <summary>An INSERT with values: more values, or run it.</summary>
  IInsertValueMoreStep = interface(ISqlInsert)
    ['{13DA2D97-1E67-4FC9-8DA1-4C9449341EA2}']
    /// <summary>Gives a column its value.</summary>
    function Value(const AField: TSqlField; const AValue: Variant): IInsertValueMoreStep; overload;
    /// <summary>Gives a column a GUID.</summary>
    function Value(const AField: TSqlField; const AValue: TGUID): IInsertValueMoreStep; overload;
    /// <summary>Gives a column an exact decimal.</summary>
    function Value(const AField: TSqlField; const AValue: TBcd): IInsertValueMoreStep; overload;
    /// <summary>Inserts NULL into a column.</summary>
    function ValueNull(const AField: TSqlColumnRef): IInsertValueMoreStep;
    /// <summary>Gives a Integer column its value.</summary>
    function Value(const AColumn: TSqlColumn<Integer>; const AValue: Integer): IInsertValueMoreStep; overload;
    /// <summary>Gives a Int64 column its value.</summary>
    function Value(const AColumn: TSqlColumn<Int64>; const AValue: Int64): IInsertValueMoreStep; overload;
    /// <summary>Gives a string column its value.</summary>
    function Value(const AColumn: TSqlColumn<string>; const AValue: string): IInsertValueMoreStep; overload;
    /// <summary>Gives a Boolean column its value.</summary>
    function Value(const AColumn: TSqlColumn<Boolean>; const AValue: Boolean): IInsertValueMoreStep; overload;
    /// <summary>Gives a Double column its value.</summary>
    function Value(const AColumn: TSqlColumn<Double>; const AValue: Double): IInsertValueMoreStep; overload;
    /// <summary>Gives a Currency column its value.</summary>
    function Value(const AColumn: TSqlColumn<Currency>; const AValue: Currency): IInsertValueMoreStep; overload;
    /// <summary>Gives a TDateTime column its value.</summary>
    function Value(const AColumn: TSqlColumn<TDateTime>; const AValue: TDateTime): IInsertValueMoreStep; overload;
    /// <summary>Gives a TDateTime column the server's time, TSql.UtcNow. A placeholder, TSql.Param&lt;TDateTime&gt;, takes its
    /// value later. Nothing else can be taken from an expression: an insert has no row to read.</summary>
    function Value(const AColumn, ASource: TSqlColumn<TDateTime>): IInsertValueMoreStep; overload;
    /// <summary>Gives a Integer column a placeholder, TSql.Param&lt;Integer&gt;, whose value is set after rendering.</summary>
    function Value(const AColumn, ASource: TSqlColumn<Integer>): IInsertValueMoreStep; overload;
    /// <summary>Gives a Int64 column a placeholder, TSql.Param&lt;Int64&gt;, whose value is set after rendering.</summary>
    function Value(const AColumn, ASource: TSqlColumn<Int64>): IInsertValueMoreStep; overload;
    /// <summary>Gives a string column a placeholder, TSql.Param&lt;string&gt;, whose value is set after rendering.</summary>
    function Value(const AColumn, ASource: TSqlColumn<string>): IInsertValueMoreStep; overload;
    /// <summary>Gives a Boolean column a placeholder, TSql.Param&lt;Boolean&gt;, whose value is set after rendering.</summary>
    function Value(const AColumn, ASource: TSqlColumn<Boolean>): IInsertValueMoreStep; overload;
    /// <summary>Gives a Double column a placeholder, TSql.Param&lt;Double&gt;, whose value is set after rendering.</summary>
    function Value(const AColumn, ASource: TSqlColumn<Double>): IInsertValueMoreStep; overload;
    /// <summary>Gives a Currency column a placeholder, TSql.Param&lt;Currency&gt;, whose value is set after rendering.</summary>
    function Value(const AColumn, ASource: TSqlColumn<Currency>): IInsertValueMoreStep; overload;
    /// <summary>Gives a TDate column a placeholder, TSql.Param&lt;TDate&gt;, whose value is set after rendering.</summary>
    function Value(const AColumn, ASource: TSqlColumn<TDate>): IInsertValueMoreStep; overload;
    /// <summary>Gives a TTime column a placeholder, TSql.Param&lt;TTime&gt;, whose value is set after rendering.</summary>
    function Value(const AColumn, ASource: TSqlColumn<TTime>): IInsertValueMoreStep; overload;
    /// <summary>Gives a TGUID column a placeholder, TSql.Param&lt;TGUID&gt;, whose value is set after rendering.</summary>
    function Value(const AColumn, ASource: TSqlColumn<TGUID>): IInsertValueMoreStep; overload;
    /// <summary>Gives a TDate column its value.</summary>
    function Value(const AColumn: TSqlColumn<TDate>; const AValue: TDate): IInsertValueMoreStep; overload;
    /// <summary>Gives a TTime column its value.</summary>
    function Value(const AColumn: TSqlColumn<TTime>; const AValue: TTime): IInsertValueMoreStep; overload;
    /// <summary>Gives a TGUID column its value.</summary>
    function Value(const AColumn: TSqlColumn<TGUID>; const AValue: TGUID): IInsertValueMoreStep; overload;
    /// <summary>Gives a TSqlDecimal column its value.</summary>
    function Value(const AColumn: TSqlColumn<TSqlDecimal>; const AValue: TSqlDecimal): IInsertValueMoreStep; overload;
  end;

  /// <summary>A filtered UPDATE: more filters, or run it.</summary>
  IUpdateWhereStep = interface(ISqlStatement)
    ['{C4EF97AC-AD05-47E3-B827-8B4612BCE60D}']
    /// <summary>Adds a filter; repeated calls must all hold.</summary>
    function Where(const AFilter: TSqlCondition): IUpdateWhereStep;
    /// <summary>Adds the filter only when AApply is True.</summary>
    function WhereIf(AApply: Boolean; const AFilter: TSqlCondition): IUpdateWhereStep;
  end;

  /// <summary>After Update: a first assignment.</summary>
  IUpdateSetStep = interface
    ['{47326934-A68E-4AC8-AB34-4E1E436FD450}']
    /// <summary>Sets a column to a value.</summary>
    function SetValue(const AField: TSqlField; const AValue: Variant): IUpdateSetMoreStep; overload;
    /// <summary>Sets a column to another column or to a computed value.</summary>
    function SetValue(const AField, AValue: TSqlField): IUpdateSetMoreStep; overload;
    /// <summary>Sets a column to a GUID.</summary>
    function SetValue(const AField: TSqlField; const AValue: TGUID): IUpdateSetMoreStep; overload;
    /// <summary>Sets a column to an exact decimal.</summary>
    function SetValue(const AField: TSqlField; const AValue: TBcd): IUpdateSetMoreStep; overload;
    /// <summary>Sets a column to NULL.</summary>
    function SetNull(const AField: TSqlColumnRef): IUpdateSetMoreStep;
    /// <summary>Sets a Integer column to a value.</summary>
    function SetValue(const AColumn: TSqlColumn<Integer>; const AValue: Integer): IUpdateSetMoreStep; overload;
    /// <summary>Sets a Integer column to another column or a computed value.</summary>
    function SetValue(const AColumn, ASource: TSqlColumn<Integer>): IUpdateSetMoreStep; overload;
    /// <summary>Sets a Integer column to an untyped column or expression.</summary>
    function SetValue(const AColumn: TSqlColumn<Integer>; const ASource: TSqlField): IUpdateSetMoreStep; overload;
    /// <summary>Sets a Int64 column to a value.</summary>
    function SetValue(const AColumn: TSqlColumn<Int64>; const AValue: Int64): IUpdateSetMoreStep; overload;
    /// <summary>Sets a Int64 column to another column or a computed value.</summary>
    function SetValue(const AColumn, ASource: TSqlColumn<Int64>): IUpdateSetMoreStep; overload;
    /// <summary>Sets a Int64 column to an untyped column or expression.</summary>
    function SetValue(const AColumn: TSqlColumn<Int64>; const ASource: TSqlField): IUpdateSetMoreStep; overload;
    /// <summary>Sets a string column to a value.</summary>
    function SetValue(const AColumn: TSqlColumn<string>; const AValue: string): IUpdateSetMoreStep; overload;
    /// <summary>Sets a string column to another column or a computed value.</summary>
    function SetValue(const AColumn, ASource: TSqlColumn<string>): IUpdateSetMoreStep; overload;
    /// <summary>Sets a string column to an untyped column or expression.</summary>
    function SetValue(const AColumn: TSqlColumn<string>; const ASource: TSqlField): IUpdateSetMoreStep; overload;
    /// <summary>Sets a Boolean column to a value.</summary>
    function SetValue(const AColumn: TSqlColumn<Boolean>; const AValue: Boolean): IUpdateSetMoreStep; overload;
    /// <summary>Sets a Boolean column to another column or a computed value.</summary>
    function SetValue(const AColumn, ASource: TSqlColumn<Boolean>): IUpdateSetMoreStep; overload;
    /// <summary>Sets a Boolean column to an untyped column or expression.</summary>
    function SetValue(const AColumn: TSqlColumn<Boolean>; const ASource: TSqlField): IUpdateSetMoreStep; overload;
    /// <summary>Sets a Double column to a value.</summary>
    function SetValue(const AColumn: TSqlColumn<Double>; const AValue: Double): IUpdateSetMoreStep; overload;
    /// <summary>Sets a Double column to another column or a computed value.</summary>
    function SetValue(const AColumn, ASource: TSqlColumn<Double>): IUpdateSetMoreStep; overload;
    /// <summary>Sets a Double column to an untyped column or expression.</summary>
    function SetValue(const AColumn: TSqlColumn<Double>; const ASource: TSqlField): IUpdateSetMoreStep; overload;
    /// <summary>Sets a Currency column to a value.</summary>
    function SetValue(const AColumn: TSqlColumn<Currency>; const AValue: Currency): IUpdateSetMoreStep; overload;
    /// <summary>Sets a Currency column to another column or a computed value.</summary>
    function SetValue(const AColumn, ASource: TSqlColumn<Currency>): IUpdateSetMoreStep; overload;
    /// <summary>Sets a Currency column to an untyped column or expression.</summary>
    function SetValue(const AColumn: TSqlColumn<Currency>; const ASource: TSqlField): IUpdateSetMoreStep; overload;
    /// <summary>Sets a TDateTime column to a value.</summary>
    function SetValue(const AColumn: TSqlColumn<TDateTime>; const AValue: TDateTime): IUpdateSetMoreStep; overload;
    /// <summary>Sets a TDateTime column to another column or a computed value.</summary>
    function SetValue(const AColumn, ASource: TSqlColumn<TDateTime>): IUpdateSetMoreStep; overload;
    /// <summary>Sets a TDateTime column to an untyped column or expression.</summary>
    function SetValue(const AColumn: TSqlColumn<TDateTime>; const ASource: TSqlField): IUpdateSetMoreStep; overload;
    /// <summary>Sets a TDate column to a value.</summary>
    function SetValue(const AColumn: TSqlColumn<TDate>; const AValue: TDate): IUpdateSetMoreStep; overload;
    /// <summary>Sets a TDate column to another column or a computed value.</summary>
    function SetValue(const AColumn, ASource: TSqlColumn<TDate>): IUpdateSetMoreStep; overload;
    /// <summary>Sets a TDate column to an untyped column or expression.</summary>
    function SetValue(const AColumn: TSqlColumn<TDate>; const ASource: TSqlField): IUpdateSetMoreStep; overload;
    /// <summary>Sets a TTime column to a value.</summary>
    function SetValue(const AColumn: TSqlColumn<TTime>; const AValue: TTime): IUpdateSetMoreStep; overload;
    /// <summary>Sets a TTime column to another column or a computed value.</summary>
    function SetValue(const AColumn, ASource: TSqlColumn<TTime>): IUpdateSetMoreStep; overload;
    /// <summary>Sets a TTime column to an untyped column or expression.</summary>
    function SetValue(const AColumn: TSqlColumn<TTime>; const ASource: TSqlField): IUpdateSetMoreStep; overload;
    /// <summary>Sets a TGUID column to a value.</summary>
    function SetValue(const AColumn: TSqlColumn<TGUID>; const AValue: TGUID): IUpdateSetMoreStep; overload;
    /// <summary>Sets a TGUID column to another column or a computed value.</summary>
    function SetValue(const AColumn, ASource: TSqlColumn<TGUID>): IUpdateSetMoreStep; overload;
    /// <summary>Sets a TGUID column to an untyped column or expression.</summary>
    function SetValue(const AColumn: TSqlColumn<TGUID>; const ASource: TSqlField): IUpdateSetMoreStep; overload;
    /// <summary>Sets a TSqlDecimal column to a value.</summary>
    function SetValue(const AColumn: TSqlColumn<TSqlDecimal>; const AValue: TSqlDecimal): IUpdateSetMoreStep; overload;
    /// <summary>Sets a TSqlDecimal column to another column or a computed value.</summary>
    function SetValue(const AColumn, ASource: TSqlColumn<TSqlDecimal>): IUpdateSetMoreStep; overload;
    /// <summary>Sets a TSqlDecimal column to an untyped column or expression.</summary>
    function SetValue(const AColumn: TSqlColumn<TSqlDecimal>; const ASource: TSqlField): IUpdateSetMoreStep; overload;
  end;

  /// <summary>An UPDATE with assignments: more of them, then Where or AllRows.</summary>
  IUpdateSetMoreStep = interface(IUpdateSetStep)
    ['{863E6ED3-80DF-4A47-94ED-DFB8826AC19E}']
    /// <summary>Chooses the rows to change; repeated calls must all hold.</summary>
    function Where(const AFilter: TSqlCondition): IUpdateWhereStep;
    /// <summary>Changes every row.</summary>
    function AllRows: ISqlStatement;
  end;

  /// <summary>A filtered DELETE: more filters, or run it.</summary>
  IDeleteWhereMoreStep = interface(ISqlStatement)
    ['{023E997B-0512-4251-8AF5-17969AD7775B}']
    /// <summary>Adds a filter; repeated calls must all hold.</summary>
    function Where(const AFilter: TSqlCondition): IDeleteWhereMoreStep;
    /// <summary>Adds the filter only when AApply is True.</summary>
    function WhereIf(AApply: Boolean; const AFilter: TSqlCondition): IDeleteWhereMoreStep;
  end;

  /// <summary>After DeleteFrom: Where or AllRows.</summary>
  IDeleteWhereStep = interface
    ['{809F700E-516A-455F-A551-87516E3E41C0}']
    /// <summary>Chooses the rows to remove; repeated calls must all hold.</summary>
    function Where(const AFilter: TSqlCondition): IDeleteWhereMoreStep;
    /// <summary>Removes every row.</summary>
    function AllRows: ISqlStatement;
  end;

  /// <summary>A value on its way to becoming a parameter.</summary>
  TSqlValue = record
    /// <summary>The value.</summary>
    Value: Variant;
    /// <summary>True when the value was given as a TGUID.</summary>
    IsGuid: Boolean;
    /// <summary>Wraps a Variant.</summary>
    class function Of_(const AValue: Variant): TSqlValue; static;
    /// <summary>Wraps a GUID.</summary>
    class function OfGuid(const AValue: TGUID): TSqlValue; static;
    /// <summary>True for Null and Unassigned.</summary>
    function IsNull: Boolean;
  end;

  /// <summary>Collects tables and parameters while a statement is rendered.</summary>
  TSqlRenderContext = class
  private
    FDialect: ISqlDialect;
    FMetadata: ISqlMetadataSource;
    FTables: TDictionary<string, TSqlTable>;
    FParams: TList<TSqlParam>;
    FPlaceholders: TList<TSqlPlaceholder>;
    // the last column looked up: one value asks about its column several times
    FLastTable: string;
    FLastColumn: string;
    FLastFound: Boolean;
    FLastInfo: TSqlColumnInfo;
    FQualifyColumns: Boolean;
    FAllowArithmetic: Boolean;
    FListsRefused: Boolean;
    FDmlTarget: TSqlTable;
    function TypedParam(const AValue: TSqlValue; const ATarget: ISqlExpr; out AColumn: TSqlColumnInfo): TSqlParam;
    /// False, with nothing added, when the list must be sent as one parameter per value.
    function TryAddJsonList(const AExpr: ISqlExpr; const AValues: TArray<TSqlValue>; ANegated: Boolean;
      out ASql: string): Boolean;
  public
    /// <summary>Creates a context for one rendering.</summary>
    constructor Create(const ADialect: ISqlDialect; const AMetadata: ISqlMetadataSource);
    /// <summary>Frees the context.</summary>
    destructor Destroy; override;
    /// <summary>Makes a table known. Raises when its qualifier is already used.</summary>
    procedure RegisterTable(const ATable: TSqlTable);
    /// <summary>Forgets a table registered for a subquery, once the subquery is rendered, so that a later
    /// subquery may use the same alias.</summary>
    procedure UnregisterTable(const ATable: TSqlTable);
    /// <summary>The table an UPDATE or DELETE writes: it has no alias in the statement, so a subquery
    /// refers to it by its name.</summary>
    procedure SetDmlTarget(const ATable: TSqlTable);
    /// <summary>Raises unless the table was registered.</summary>
    procedure RequireTable(const ATable: TSqlTable; const AColumnName: string);
    /// <summary>SQL text for a column of a registered table.</summary>
    function ColumnReference(const ATable: TSqlTable; const AName: string): string;
    /// <summary>SQL text for the name of a table; with the casing the database reports when it tells
    /// names apart by case and knows the table.</summary>
    function TableText(const ATable: TSqlTable): string;
    /// <summary>Looks up metadata for a column.</summary>
    function TryColumnInfo(const ATable: TSqlTable; const AName: string;
      out AColumn: TSqlColumnInfo): Boolean;
    /// <summary>Adds a parameter for a value and returns its :name.</summary>
    function AddParam(const AValue: TSqlValue; const ATarget: ISqlExpr = nil): string;
    /// <summary>Adds a parameter for a TSql.Param, typed from ATarget as a value would be, with no value.</summary>
    function AddPlaceholder(AId: Integer; const ADefault: TSqlValue; const ATarget: ISqlExpr;
      ANullable: Boolean): string;
    /// <summary>Adds a parameter holding a LIKE pattern, which is always text.</summary>
    function AddPatternParam(const APattern: string; const ATarget: ISqlExpr): string;
    /// <summary>Adds a parameter for a value assigned to a column.</summary>
    function AddValueFor(const AValue: TSqlValue; const AField: TSqlField): string;
    /// <summary>The finished statement. Raises when the dialect's parameter limit is exceeded.</summary>
    function Statement(const AText: string): TSqlStatement;
    /// <summary>The dialect being rendered for.</summary>
    property Dialect: ISqlDialect read FDialect;
    /// <summary>Metadata source; may be nil.</summary>
    property Metadata: ISqlMetadataSource read FMetadata;
    /// <summary>False in INSERT, UPDATE and DELETE, where columns are not qualified.</summary>
    property QualifyColumns: Boolean read FQualifyColumns write FQualifyColumns;
    /// <summary>True only while the value of SetValue is rendered.</summary>
    property AllowArithmetic: Boolean read FAllowArithmetic write FAllowArithmetic;
  end;

/// <summary>An aggregate over a field. ATypedLikeField: values compared with it take the field's type.</summary>
function SqlAggregate(const AFunction: string; const AField: TSqlField; ATypedLikeField: Boolean;
  ADistinct: Boolean = False): TSqlField;
/// <summary>Hand-written SQL with ? placeholders; use TSql.Raw.</summary>
function SqlRaw(const ASql: string; const AValues: array of Variant): TSqlRaw;
/// <summary>Internal, for TSqlColumn: the value as the Variant that is sent.</summary>
function SqlTypedValue(const AValue: TValue): Variant;
/// <summary>Internal, for TSqlColumn: a comparison with a value.</summary>
function SqlTypedCompare(const AField: TSqlField; AComparison: TSqlComparison; const AValue: TValue): TSqlCondition;
/// <summary>Internal, for TSqlColumn: IN or NOT IN a list of values.</summary>
function SqlTypedList(const AField: TSqlField; const AValues: TArray<TValue>; ANegated: Boolean): TSqlCondition;
/// <summary>Internal, for TSqlColumn: the field, after checking that it holds text.</summary>
function SqlTextField(const AField: TSqlField; AValueType: PTypeInfo): TSqlField;
/// <summary>COUNT(*).</summary>
function SqlCountAll: TSqlField;
/// <summary>The database server's current time in UTC; use TSql.UtcNow.</summary>
function SqlUtcNow: TSqlColumn<TDateTime>;
/// <summary>Internal: True for an expression that reads no row, so that an insert can use it.</summary>
function SqlIsRowless(const AField: TSqlField): Boolean;
/// <summary>Internal: a placeholder of the given value type, which must be one TSql.Param supports.</summary>
function SqlNewParam(ATypeInfo: PTypeInfo; const ADefault: TValue): ISqlExpr;
/// <summary>Internal, for TSqlPrepared: the parameter holding the value, converted as its type needs.
/// Raises when the value does not suit the type, or the text is longer than the parameter or AMaxLength allow.</summary>
function SqlParamWithValue(const AParam: TSqlParam; const AValue: Variant; AIsGuid: Boolean;
  AMaxLength: Integer): TSqlParam;
/// <summary>Internal, for TSqlPrepared: like SqlParamWithValue, returning only the value, and cheaper when the
/// value already has the parameter's kind, which it nearly always has.</summary>
function SqlFitValue(const AParam: TSqlParam; const AValue: Variant; AIsGuid: Boolean;
  AMaxLength: Integer): Variant;
/// <summary>Internal: True, with its id, when the field is a TSql.Param.</summary>
function SqlPlaceholderId(const AField: TSqlField; out AId: Integer): Boolean;
/// <summary>Internal: when ASource is a TSql.Param, renders it typed like a value for ATarget and returns True.</summary>
function SqlRenderParam(const ASource, ATarget: TSqlField; ANullable: Boolean; const AContext: TSqlRenderContext;
  out ASql: string): Boolean;
/// <summary>Internal, for TSql: EXISTS or NOT EXISTS over a subquery.</summary>
function SqlExists(const ASubquery: ISqlSelect; ANegated: Boolean): TSqlCondition;
/// <summary>SQL text of a condition; empty conditions give an empty string.</summary>
function RenderCondition(const ACondition: TSqlCondition; const AContext: TSqlRenderContext): string;

implementation

type
  /// marks an expression that reads no row
  ISqlRowless = interface
    ['{7D0B5E2A-1C94-4F6B-8A37-52E9C4D1B6F0}']
  end;

  /// marks the server's clock, which is rounded as the column it is compared with rounds
  ISqlServerClock = interface
    ['{2B6F83C4-9D15-4E70-A8B2-31C7E05F94AD}']
  end;

  /// a placeholder: a parameter whose value is given after rendering
  ISqlParamExpr = interface
    ['{C41E7A09-35D8-4B62-9F10-8A6D2E73B5C1}']
    function Id: Integer;
    function RenderFor(const AContext: TSqlRenderContext; const ATarget: ISqlExpr; ANullable: Boolean): string;
  end;

  TUtcNowExpr = class(TInterfacedObject, ISqlExpr, ISqlRowless, ISqlServerClock)
  public
    function Render(const AContext: TSqlRenderContext): string;
    function ColumnName: string;
    function TryTargetColumn(const AContext: TSqlRenderContext; out AColumn: TSqlColumnInfo;
      out ADisplayName: string): Boolean;
  end;

  TParamExpr = class(TInterfacedObject, ISqlExpr, ISqlRowless, ISqlParamExpr)
  private
    FId: Integer;
    FDefault: TSqlValue;
  public
    constructor Create(AId: Integer; const ADefault: TSqlValue);
    function Render(const AContext: TSqlRenderContext): string;
    function ColumnName: string;
    function TryTargetColumn(const AContext: TSqlRenderContext; out AColumn: TSqlColumnInfo;
      out ADisplayName: string): Boolean;
    function Id: Integer;
    function RenderFor(const AContext: TSqlRenderContext; const ATarget: ISqlExpr; ANullable: Boolean): string;
  end;

  TColumnExpr = class(TInterfacedObject, ISqlExpr)
  private
    FTable: TSqlTable;
    FName: string;
  public
    constructor Create(const ATable: TSqlTable; const AName: string);
    function Render(const AContext: TSqlRenderContext): string;
    function ColumnName: string;
    function TryTargetColumn(const AContext: TSqlRenderContext; out AColumn: TSqlColumnInfo;
      out ADisplayName: string): Boolean;
  end;

  TAggregateExpr = class(TInterfacedObject, ISqlExpr)
  private
    FFunction: string;
    FInner: ISqlExpr;
    FTypedLikeInner: Boolean;
    FDistinct: Boolean;
  public
    constructor Create(const AFunction: string; const AInner: ISqlExpr; ATypedLikeInner: Boolean;
      ADistinct: Boolean = False);
    function Render(const AContext: TSqlRenderContext): string;
    function ColumnName: string;
    function TryTargetColumn(const AContext: TSqlRenderContext; out AColumn: TSqlColumnInfo;
      out ADisplayName: string): Boolean;
  end;

  TArithmeticExpr = class(TInterfacedObject, ISqlExpr)
  private
    FLeft, FRight: ISqlExpr;
    FOperator: string;
    FValue: TSqlValue;
    procedure RequireNumberColumn(const AExpr: ISqlExpr; const AContext: TSqlRenderContext);
  public
    constructor Create(const ALeft: ISqlExpr; const AOperator: string; const ARight: ISqlExpr);
    constructor CreateValue(const ALeft: ISqlExpr; const AOperator: string; const AValue: TSqlValue);
    function Render(const AContext: TSqlRenderContext): string;
    function ColumnName: string;
    function TryTargetColumn(const AContext: TSqlRenderContext; out AColumn: TSqlColumnInfo;
      out ADisplayName: string): Boolean;
  end;

  TRawNode = class(TInterfacedObject, ISqlExpr, ISqlPredicate)
  private
    FParts: TArray<string>;
    FValues: TArray<TSqlValue>;
    function Text(const AContext: TSqlRenderContext): string;
    function RenderValue(const AContext: TSqlRenderContext): string;
    function RenderCondition(const AContext: TSqlRenderContext): string;
    function ISqlExpr.Render = RenderValue;
    function ISqlPredicate.Render = RenderCondition;
  public
    constructor Create(const AParts: TArray<string>; const AValues: TArray<TSqlValue>);
    function ColumnName: string;
    function TryTargetColumn(const AContext: TSqlRenderContext; out AColumn: TSqlColumnInfo;
      out ADisplayName: string): Boolean;
    function AlwaysTrue: Boolean;
    function AlwaysFalse: Boolean;
  end;

  TComparison = class(TInterfacedObject, ISqlPredicate)
  private
    FLeft, FRight: ISqlExpr;
    FOperator: string;
    FValue: TSqlValue;
  public
    constructor Create(const ALeft: ISqlExpr; const AOperator: string; const ARight: ISqlExpr);
    constructor CreateValue(const ALeft: ISqlExpr; const AOperator: string; const AValue: TSqlValue);
    function Render(const AContext: TSqlRenderContext): string;
    function AlwaysTrue: Boolean;
    /// <summary>True when the condition can never hold.</summary>
    function AlwaysFalse: Boolean;
  end;

  TNullTest = class(TInterfacedObject, ISqlPredicate)
  private
    FExpr: ISqlExpr;
    FNegated: Boolean;
  public
    constructor Create(const AExpr: ISqlExpr; ANegated: Boolean);
    function Render(const AContext: TSqlRenderContext): string;
    function AlwaysTrue: Boolean;
    /// <summary>True when the condition can never hold.</summary>
    function AlwaysFalse: Boolean;
  end;

  TJunction = class(TInterfacedObject, ISqlPredicate)
  private
    FLeft, FRight: ISqlPredicate;
    FIsOr: Boolean;
  public
    constructor Create(const ALeft, ARight: ISqlPredicate; AIsOr: Boolean);
    function Render(const AContext: TSqlRenderContext): string;
    function AlwaysTrue: Boolean;
    /// <summary>True when the condition can never hold.</summary>
    function AlwaysFalse: Boolean;
  end;

  /// <summary>EXISTS (subquery), or an expression IN (subquery); either may be negated.</summary>
  TSubqueryPredicate = class(TInterfacedObject, ISqlPredicate)
  private
    FExpr: ISqlExpr;
    FQuery: ISqlSelect;
    FNegated: Boolean;
  public
    constructor Create(const AExpr: ISqlExpr; const AQuery: ISqlSelect; ANegated: Boolean);
    function Render(const AContext: TSqlRenderContext): string;
    function AlwaysTrue: Boolean;
    function AlwaysFalse: Boolean;
  end;

  TInList = class(TInterfacedObject, ISqlPredicate)
  private
    FExpr: ISqlExpr;
    FValues: TArray<TSqlValue>;
    FNegated: Boolean;
  public
    constructor Create(const AExpr: ISqlExpr; const AValues: TArray<TSqlValue>; ANegated: Boolean);
    function Render(const AContext: TSqlRenderContext): string;
    function AlwaysTrue: Boolean;
    /// <summary>True when the condition can never hold.</summary>
    function AlwaysFalse: Boolean;
  end;

  TRange = class(TInterfacedObject, ISqlPredicate)
  private
    FExpr: ISqlExpr;
    FLow, FHigh: TSqlValue;
  public
    constructor Create(const AExpr: ISqlExpr; const ALow, AHigh: TSqlValue);
    function Render(const AContext: TSqlRenderContext): string;
    function AlwaysTrue: Boolean;
    /// <summary>True when the condition can never hold.</summary>
    function AlwaysFalse: Boolean;
  end;

  TLikeKind = (lkPattern, lkStartsWith, lkEndsWith, lkContains);

  TLikeMatch = class(TInterfacedObject, ISqlPredicate)
  private
    FExpr: ISqlExpr;
    FText: string;
    FKind: TLikeKind;
  public
    constructor Create(const AExpr: ISqlExpr; const AText: string; AKind: TLikeKind);
    function Render(const AContext: TSqlRenderContext): string;
    function AlwaysTrue: Boolean;
    /// <summary>True when the condition can never hold.</summary>
    function AlwaysFalse: Boolean;
  end;

  TNegation = class(TInterfacedObject, ISqlPredicate)
  private
    FInner: ISqlPredicate;
  public
    constructor Create(const AInner: ISqlPredicate);
    function Render(const AContext: TSqlRenderContext): string;
    function AlwaysTrue: Boolean;
    /// <summary>True when the condition can never hold.</summary>
    function AlwaysFalse: Boolean;
  end;

// --- parameter inference -----------------------------------------------------

const
  InferredStringSize = 4000;

procedure InferType(const AValue: TSqlValue; var AParam: TSqlParam);

  procedure Text(AType: TFieldType);
  begin
    AParam.DataType := AType;
    // a fixed size keeps plans reusable; longer values are sent unbounded
    if Length(VarToStr(AValue.Value)) <= InferredStringSize then
      AParam.Size := InferredStringSize
    else
      AParam.Size := 0;
  end;

begin
  if AValue.IsGuid then
  begin
    AParam.DataType := ftGuid;
    Exit;
  end;
  if AValue.IsNull then
  begin
    AParam.DataType := ftWideString;
    AParam.Size := InferredStringSize;
    Exit;
  end;
  case VarType(AValue.Value) of
    varByte, varShortInt, varSmallint, varWord, varInteger:
      AParam.DataType := ftInteger;
    varLongWord, varInt64, varUInt64:
      AParam.DataType := ftLargeint;
    varSingle, varDouble:
      AParam.DataType := ftFloat;
    varCurrency:
      begin
        AParam.DataType := ftBCD;
        AParam.Precision := 19;
        AParam.Scale := 4;
      end;
    varBoolean:
      AParam.DataType := ftBoolean;
    varDate:
      AParam.DataType := ftDateTime;
    varUString, varOleStr:
      Text(ftWideString);
    varString:
      Text(ftString);
  else
    raise ETypedSqlError.CreateFmt('A value of type %s cannot be used as a parameter: pass a ' +
      'number, string, Boolean, date or TGUID.', [VarTypeAsText(VarType(AValue.Value))]);
  end;
end;

// --- typing from column metadata ---------------------------------------------

const
  StringTypes = [ftString, ftFixedChar, ftWideString, ftFixedWideChar, ftMemo, ftWideMemo];
  IntegerTypes = [ftSmallint, ftInteger, ftWord, ftShortint, ftByte, ftLargeint, ftAutoInc, ftLongWord];
  NumberTypes = [ftFloat, ftSingle, ftCurrency, ftBCD, ftFMTBcd, ftExtended];
  DateTypes = [ftDate, ftTime, ftDateTime, ftTimeStamp, ftTimeStampOffset];

function IsIntegerVariant(const AValue: Variant): Boolean;
begin
  case VarType(AValue) of
    varByte, varShortInt, varSmallint, varWord, varInteger, varLongWord, varInt64, varUInt64:
      Result := True;
  else
    Result := False;
  end;
end;

function IsFractionalVariant(const AValue: Variant): Boolean;
begin
  case VarType(AValue) of
    varSingle, varDouble, varCurrency:
      Result := True;
  else
    Result := False;
  end;
end;

function TryWholeNumber(const AValue: Variant; out ANumber: Int64): Boolean;
const
  Limit = 9.2E18;
begin
  ANumber := 0;
  if VarType(AValue) = varBoolean then
  begin
    ANumber := Ord(Boolean(AValue));
    Exit(True);
  end;
  if VarType(AValue) = varUInt64 then
  begin
    var Unsigned: UInt64 := AValue;
    if Unsigned > UInt64(High(Int64)) then
      Exit(False);
    ANumber := Int64(Unsigned);
    Exit(True);
  end;
  if IsIntegerVariant(AValue) then
  begin
    ANumber := AValue;
    Exit(True);
  end;
  if not IsFractionalVariant(AValue) then
    Exit(False);
  var Number: Double := AValue;
  if (Abs(Number) > Limit) or (Frac(Number) <> 0) then
    Exit(False);
  ANumber := Trunc(Number);
  Result := True;
end;

function InRange(ANumber: Int64; AType: TFieldType): Boolean;
begin
  case AType of
    ftByte:
      Result := (ANumber >= 0) and (ANumber <= High(Byte));
    ftShortint:
      Result := (ANumber >= Low(ShortInt)) and (ANumber <= High(ShortInt));
    ftSmallint:
      Result := (ANumber >= Low(SmallInt)) and (ANumber <= High(SmallInt));
    ftWord:
      Result := (ANumber >= 0) and (ANumber <= High(Word));
    ftInteger, ftAutoInc:
      Result := (ANumber >= Low(Integer)) and (ANumber <= High(Integer));
    ftLongWord:
      Result := (ANumber >= 0) and (ANumber <= High(Cardinal));
  else
    Result := True;
  end;
end;

/// Converts an FMTBcd value to suit a column of the given type; False when it cannot be kept.
function TryConvertDecimal(const AValue: Variant; AType: TFieldType; var AParam: TSqlParam): Boolean;
begin
  var Invariant := TFormatSettings.Invariant;
  var Text := SqlBcdText(AValue);
  if AType = ftFMTBcd then
  begin
    var Rounded := SqlRoundDecimalText(Text, AParam.Scale);
    var Whole := Rounded.TrimLeft(['-']);
    if Pos('.', Whole) > 0 then
      Whole := Copy(Whole, 1, Pos('.', Whole) - 1);
    if Whole = '0' then
      Whole := '';
    Result := (AParam.Precision = 0) or (Length(Whole) <= AParam.Precision - AParam.Scale);
    if Result then
      AParam.Value := VarFMTBcdCreate(StrToBcd(Rounded, Invariant));
  end
  else if AType = ftBCD then
  begin
    // money: exactly a Currency
    var Money: Currency;
    Result := TryStrToCurr(SqlRoundDecimalText(Text, 4), Money, Invariant);
    if Result then
      AParam.Value := Money;
  end
  else if AType in IntegerTypes then
  begin
    var Number: Int64;
    Result := (SqlRoundDecimalText(Text, 0) = Text) and TryStrToInt64(Text, Number) and InRange(Number, AType);
    if Result then
      AParam.Value := Number;
  end
  else if AType in NumberTypes then
  begin
    // floating point: only when nothing is lost
    var Number: Double := StrToFloat(Text, Invariant);
    Result := SqlDecimalText(Number, 100) = Text;
    if Result then
      AParam.Value := Number;
  end
  else
    Result := False;
end;

/// Types an FMTBcd value for which no column metadata exists.
procedure InferDecimal(const AValue: TSqlValue; const ADialect: ISqlDialect; var AParam: TSqlParam);
begin
  if ADialect.StoresDecimalsAsFloat then
  begin
    AParam.DataType := ftFloat;
    if not TryConvertDecimal(AValue.Value, ftFloat, AParam) then
      raise ETypedSqlError.CreateFmt('Value %s cannot be kept exactly by this database, which stores ' +
        'decimals as floating point.', [SqlBcdText(AValue.Value)]);
    Exit;
  end;
  // the value's own precision and scale: exactness matters more than a reusable plan here
  var Text := SqlBcdText(AValue.Value).TrimLeft(['-']);
  var Dot := Pos('.', Text);
  var Whole := Text;
  var Fraction := '';
  if Dot > 0 then
  begin
    Whole := Copy(Text, 1, Dot - 1);
    Fraction := Copy(Text, Dot + 1, MaxInt);
  end;
  if Whole = '0' then
    Whole := '';
  AParam.DataType := ftFMTBcd;
  AParam.Scale := Length(Fraction);
  AParam.Precision := Length(Whole) + Length(Fraction);
  if AParam.Precision = 0 then
    AParam.Precision := 1;
end;

/// Converts the value in AParam to suit the column; False when it cannot.
function TryConvert(const AValue: TSqlValue; AType: TFieldType; var AParam: TSqlParam): Boolean;
begin
  var Value := AValue.Value;
  if VarIsFMTBcd(Value) then
    Exit(TryConvertDecimal(Value, AType, AParam));
  if AType in StringTypes then
  begin
    Result := VarIsStr(Value) or IsIntegerVariant(Value);
    if Result then
      AParam.Value := VarToStr(Value);
  end
  else if AType in IntegerTypes then
  begin
    var Number: Int64;
    Result := TryWholeNumber(Value, Number) and InRange(Number, AType);
    if Result then
      AParam.Value := Number;
  end
  else if AType in NumberTypes then
    Result := IsIntegerVariant(Value) or IsFractionalVariant(Value)
  else if AType = ftBoolean then
  begin
    var Number: Int64;
    Result := (VarType(Value) = varBoolean) or
      (IsIntegerVariant(Value) and TryWholeNumber(Value, Number) and (Number in [0, 1]));
    if Result and (VarType(Value) <> varBoolean) then
      AParam.Value := Number = 1;
  end
  else if AType in DateTypes then
  begin
    // TDate and TTime reach us as plain doubles
    Result := VarType(Value) in [varDate, varDouble];
    if Result then
      AParam.Value := VarFromDateTime(Double(Value));
  end
  else if AType = ftGuid then
  begin
    Result := AValue.IsGuid;
    if not Result and VarIsStr(Value) then
      try
        StringToGUID(VarToStr(Value));
        Result := True;
      except
        on EConvertError do
          Result := False;
      end;
  end
  else
    Result := True;
end;

function SqlParamWithValue(const AParam: TSqlParam; const AValue: Variant; AIsGuid: Boolean;
  AMaxLength: Integer): TSqlParam;
begin
  Result := AParam;
  Result.Value := AValue;
  var Value := TSqlValue.Of_(AValue);
  Value.IsGuid := AIsGuid;
  if not TryConvert(Value, AParam.DataType, Result) then
    raise ETypedSqlError.CreateFmt('Value %s cannot be used for parameter %s (%s).',
      [Result.ValueText, AParam.Name, GetEnumName(TypeInfo(TFieldType), Ord(AParam.DataType))]);
  if (AParam.DataType in StringTypes) and (AParam.DataType <> ftMemo) and (AParam.DataType <> ftWideMemo) then
  begin
    var Length_ := Length(VarToStr(Result.Value));
    if (AParam.Size > 0) and (Length_ > AParam.Size) then
      raise ETypedSqlError.CreateFmt('Text of length %d does not fit parameter %s, which holds at most %d: ' +
        'shorten it, or declare the column wider.', [Length_, AParam.Name, AParam.Size]);
    if (AMaxLength > 0) and (Length_ > AMaxLength) then
      raise ETypedSqlError.CreateFmt('Text of length %d is too long for its column, which can be read back ' +
        'with at most %d: shorten it, or declare the column as TEXT.', [Length_, AMaxLength]);
  end;
end;

function SqlFitValue(const AParam: TSqlParam; const AValue: Variant; AIsGuid: Boolean;
  AMaxLength: Integer): Variant;
begin
  var Kind := VarType(AValue);
  var Fits := False;
  case AParam.DataType of
    ftString, ftFixedChar, ftWideString, ftFixedWideChar:
      begin
        if (Kind = varUString) or (Kind = varString) or (Kind = varOleStr) then
        begin
          var Length_ := Length(VarToStr(AValue));
          if ((AParam.Size > 0) and (Length_ > AParam.Size)) or ((AMaxLength > 0) and (Length_ > AMaxLength)) then
            Exit(SqlParamWithValue(AParam, AValue, AIsGuid, AMaxLength).Value);   // raises
          Exit(AValue);
        end;
      end;
    ftInteger, ftSmallint:
      Fits := (Kind in [varInteger, varSmallint, varShortInt, varByte, varWord]) and
        ((AParam.DataType = ftInteger) or (Kind in [varSmallint, varShortInt, varByte]));
    ftLargeint:
      Fits := Kind in [varInteger, varSmallint, varShortInt, varByte, varWord, varInt64];
    ftFloat, ftSingle, ftBCD, ftCurrency, ftFMTBcd:
      Fits := Kind in [varDouble, varSingle, varCurrency];
    ftBoolean:
      Fits := Kind = varBoolean;
    ftDate, ftTime, ftDateTime, ftTimeStamp:
      Fits := Kind = varDate;
    ftGuid:
      Fits := AIsGuid;
  end;
  if Fits then
    Result := AValue
  else
    Result := SqlParamWithValue(AParam, AValue, AIsGuid, AMaxLength).Value;
end;

procedure TypeFromColumn(const AValue: TSqlValue; const AColumn: TSqlColumnInfo;
  const ADisplayName: string; var AParam: TSqlParam);
begin
  AParam.DataType := AColumn.DataType;
  AParam.Size := AColumn.Size;
  AParam.Precision := AColumn.Precision;
  AParam.Scale := AColumn.Scale;
  if AValue.IsNull then
    Exit;
  if not TryConvert(AValue, AColumn.DataType, AParam) then
    raise ETypedSqlError.CreateFmt('Value %s cannot be used for column %s (%s).',
      [AParam.ValueText, ADisplayName, GetEnumName(TypeInfo(TFieldType), Ord(AColumn.DataType))]);
  // an integer in a floating-point column is sent as one: a double cannot hold every Int64, while
  // SQLite's NUMERIC columns can
  if (AColumn.DataType in [ftFloat, ftSingle]) and IsIntegerVariant(AParam.Value) then
    AParam.DataType := ftLargeint;
  // never truncate: a value longer than the column grows the parameter
  if (AColumn.DataType in StringTypes) and (AParam.Size > 0) and
    (Length(VarToStr(AParam.Value)) > AParam.Size) then
    AParam.Size := Length(VarToStr(AParam.Value));
  // beyond what a sized parameter can hold it becomes unbounded
  if (AParam.Size > 4000) and (AColumn.DataType in [ftWideString, ftFixedWideChar]) then
    AParam.Size := 0;
  if (AParam.Size > 8000) and (AColumn.DataType in [ftString, ftFixedChar]) then
    AParam.Size := 0;
end;

// --- TSqlValue ---------------------------------------------------------------

class function TSqlValue.Of_(const AValue: Variant): TSqlValue;
begin
  // only an explicit Null means NULL: an uninitialised Variant in "<> V" would match every row
  if VarIsEmpty(AValue) then
    raise ETypedSqlError.Create('The value is Unassigned: give the Variant a value, or pass Null if ' +
      'you mean SQL NULL.');
  Result.Value := AValue;
  Result.IsGuid := False;
end;

class function TSqlValue.OfGuid(const AValue: TGUID): TSqlValue;
begin
  Result.Value := GUIDToString(AValue);
  Result.IsGuid := True;
end;

function TSqlValue.IsNull: Boolean;
begin
  Result := VarIsNull(Value) or VarIsEmpty(Value);
end;

// --- TSqlTable ---------------------------------------------------------------

class function TSqlTable.Create(const AName, AAlias: string): TSqlTable;
begin
  Result.FName := AName;
  Result.FAlias := AAlias;
end;

function TSqlTable.Column(const AName: string): TSqlField;
begin
  Result := TSqlField.From(TColumnExpr.Create(Self, AName));
end;

function TSqlTable.Qualifier: string;
begin
  if FAlias <> '' then
    Result := FAlias
  else
    Result := FName;
end;

// --- TSqlRenderContext -------------------------------------------------------

constructor TSqlRenderContext.Create(const ADialect: ISqlDialect; const AMetadata: ISqlMetadataSource);
begin
  inherited Create;
  if ADialect = nil then
    raise ETypedSqlError.Create('No dialect: pass SqlServerDialect or SQLiteDialect.');
  FDialect := ADialect;
  FMetadata := AMetadata;
  FTables := TDictionary<string, TSqlTable>.Create;
  FParams := TList<TSqlParam>.Create;
  FPlaceholders := TList<TSqlPlaceholder>.Create;
  FQualifyColumns := True;
end;

destructor TSqlRenderContext.Destroy;
begin
  FPlaceholders.Free;
  FParams.Free;
  FTables.Free;
  inherited;
end;

procedure TSqlRenderContext.RegisterTable(const ATable: TSqlTable);
begin
  if ATable.Name = '' then
    raise ETypedSqlError.Create('A table is empty: obtain it with TSqlTables.Get<T> before using it.');
  var Key := AnsiLowerCase(ATable.Qualifier);
  if FTables.ContainsKey(Key) then
    raise ETypedSqlError.CreateFmt('Two tables use the alias "%s": pass a different alias to ' +
      'TSqlTables.Get<T> for one of them.', [ATable.Qualifier]);
  FTables.Add(Key, ATable);
end;

procedure TSqlRenderContext.UnregisterTable(const ATable: TSqlTable);
begin
  FTables.Remove(AnsiLowerCase(ATable.Qualifier));
end;

procedure TSqlRenderContext.SetDmlTarget(const ATable: TSqlTable);
begin
  FDmlTarget := ATable;
end;

procedure TSqlRenderContext.RequireTable(const ATable: TSqlTable; const AColumnName: string);
begin
  var Known: TSqlTable;
  if not FTables.TryGetValue(AnsiLowerCase(ATable.Qualifier), Known) or
    not SameText(Known.Name, ATable.Name) then
    raise ETypedSqlError.CreateFmt('Column %s.%s belongs to table %s (alias "%s"), which is not ' +
      'in the statement: add it with From or Join.',
      [ATable.Qualifier, AColumnName, ATable.Name, ATable.Qualifier]);
end;

function TSqlRenderContext.TryColumnInfo(const ATable: TSqlTable; const AName: string;
  out AColumn: TSqlColumnInfo): Boolean;
begin
  if (FLastColumn <> '') and (FLastColumn = AName) and (FLastTable = ATable.Name) then
  begin
    AColumn := FLastInfo;
    Exit(FLastFound);
  end;
  var Info: TSqlTableInfo;
  Result := (FMetadata <> nil) and FMetadata.TryGetTable(ATable.Name, Info) and
    Info.TryGetColumn(AName, AColumn);
  if not Result then
    AColumn := Default(TSqlColumnInfo);
  FLastTable := ATable.Name;
  FLastColumn := AName;
  FLastFound := Result;
  FLastInfo := AColumn;
end;

function TSqlRenderContext.TableText(const ATable: TSqlTable): string;
begin
  var Name := ATable.Name;
  var Info: TSqlTableInfo;
  if FDialect.NamesAreCaseSensitive and (FMetadata <> nil) and (Pos('.', Name) = 0) and
    FMetadata.TryGetTable(Name, Info) and (Info.Name <> '') then
    Name := Info.Name;
  Result := FDialect.QuoteTableName(Name);
end;

function TSqlRenderContext.ColumnReference(const ATable: TSqlTable; const AName: string): string;
begin
  RequireTable(ATable, AName);
  var Name := AName;
  var Column: TSqlColumnInfo;
  if TryColumnInfo(ATable, AName, Column) then
    Name := Column.Name;
  Result := FDialect.QuoteName(Name);
  if not FQualifyColumns then
    Exit;
  if (FDmlTarget.Name <> '') and SameText(FDmlTarget.Qualifier, ATable.Qualifier) then
    Result := TableText(ATable) + '.' + Result
  else if ATable.Alias <> '' then
    Result := FDialect.QuoteName(ATable.Alias) + '.' + Result
  else
    Result := TableText(ATable) + '.' + Result;
end;

function NewParam(const AValue: TSqlValue; AIndex: Integer): TSqlParam;
begin
  Result := Default(TSqlParam);
  Result.Name := 'p' + IntToStr(AIndex);
  if AValue.IsNull then
    Result.Value := Null
  else
    Result.Value := AValue.Value;
end;

function TSqlRenderContext.TypedParam(const AValue: TSqlValue; const ATarget: ISqlExpr;
  out AColumn: TSqlColumnInfo): TSqlParam;
begin
  Result := NewParam(AValue, FParams.Count + 1);
  var DisplayName: string;
  if (ATarget = nil) or not ATarget.TryTargetColumn(Self, AColumn, DisplayName) then
    AColumn := Default(TSqlColumnInfo);
  if AColumn.DataType <> ftUnknown then
    TypeFromColumn(AValue, AColumn, DisplayName, Result)
  else if VarIsFMTBcd(AValue.Value) then
    InferDecimal(AValue, FDialect, Result)
  else
  begin
    InferType(AValue, Result);
    // a database that keeps decimals as floating point does not compare a BCD parameter as a number, so
    // without a column to say otherwise a Currency is bound the way the database stores decimals
    if FDialect.StoresDecimalsAsFloat and (Result.DataType = ftBCD) then
    begin
      var Number: Double := AValue.Value;
      Result.DataType := ftFloat;
      Result.Precision := 0;
      Result.Scale := 0;
      Result.Value := Number;
    end;
  end;
end;

function TSqlRenderContext.AddParam(const AValue: TSqlValue; const ATarget: ISqlExpr): string;
begin
  var Column: TSqlColumnInfo;
  var Param := TypedParam(AValue, ATarget, Column);
  FParams.Add(Param);
  Result := ':' + Param.Name;
  if Column.CastType <> '' then
    Result := 'CAST(' + Result + ' AS ' + Column.CastType + ')';
end;

function TSqlRenderContext.TryAddJsonList(const AExpr: ISqlExpr; const AValues: TArray<TSqlValue>;
  ANegated: Boolean; out ASql: string): Boolean;
const
  Operators: array[Boolean] of string = (' IN (', ' NOT IN (');
  Joins: array[Boolean] of string = (' OR ', ' AND ');
begin
  ASql := '';
  if not FDialect.JsonListsExist then
    Exit(False);
  var Support: ISqlListSupport;
  if Supports(FMetadata, ISqlListSupport, Support) and not Support.SupportsJsonLists then
  begin
    FListsRefused := True;
    Exit(False);
  end;
  // every value is converted and checked exactly as its own parameter would be
  var Typed: TArray<TSqlParam>;
  SetLength(Typed, Length(AValues));
  var Column: TSqlColumnInfo;
  for var I := 0 to High(AValues) do
    Typed[I] := TypedParam(AValues[I], AExpr, Column);
  var ListType: string;
  if not FDialect.TryJsonListType(Typed, Column, ListType) then
    Exit(False);
  var Block := FDialect.JsonListBlock;
  if Block = 0 then
    Block := Length(Typed);
  // all of it written before any parameter is added, so that giving up leaves nothing behind
  var Arrays: TArray<string> := nil;
  var First := 0;
  while First < Length(Typed) do
  begin
    var Json: string;
    if not TrySqlJsonArray(Typed, First, Min(Block, Length(Typed) - First), FDialect, Json) then
      Exit(False);
    Arrays := Arrays + [Json];
    Inc(First, Block);
  end;
  for var I := 0 to High(Arrays) do
  begin
    if I > 0 then
      ASql := ASql + Joins[ANegated];
    var Target := AExpr.Render(Self);
    var Param := Default(TSqlParam);
    Param.Name := 'p' + IntToStr(FParams.Count + 1);
    Param.DataType := ftWideMemo;
    Param.Value := Arrays[I];
    FParams.Add(Param);
    ASql := ASql + Target + Operators[ANegated] + FDialect.JsonListSource(Param.Name, ListType) + ')';
  end;
  if Length(Arrays) > 1 then
    ASql := '(' + ASql + ')';
  Result := True;
end;

function TSqlRenderContext.AddValueFor(const AValue: TSqlValue; const AField: TSqlField): string;
begin
  var Column: TSqlColumnInfo;
  var DisplayName: string;
  // refused here, or the row could be saved and never read again
  if (AField.FExpr <> nil) and AField.FExpr.TryTargetColumn(Self, Column, DisplayName) and
    (Column.MaxLength > 0) and not AValue.IsNull and VarIsStr(AValue.Value) and
    (Length(VarToStr(AValue.Value)) > Column.MaxLength) then
    raise ETypedSqlError.CreateFmt('Text of length %d is too long for column %s, which can be ' +
      'read back with at most %d: shorten it, or declare the column as TEXT.',
      [Length(VarToStr(AValue.Value)), DisplayName, Column.MaxLength]);
  Result := AddParam(AValue, AField.FExpr);
end;

function TSqlRenderContext.AddPlaceholder(AId: Integer; const ADefault: TSqlValue; const ATarget: ISqlExpr;
  ANullable: Boolean): string;
begin
  var Column: TSqlColumnInfo;
  var Param := TypedParam(ADefault, ATarget, Column);
  // the default only decided the type
  Param.Value := Null;
  FParams.Add(Param);
  var Placeholder: TSqlPlaceholder;
  Placeholder.Id := AId;
  Placeholder.ParamIndex := FParams.Count - 1;
  Placeholder.Nullable := ANullable;
  Placeholder.MaxLength := Column.MaxLength;
  FPlaceholders.Add(Placeholder);
  Result := ':' + Param.Name;
  if Column.CastType <> '' then
    Result := 'CAST(' + Result + ' AS ' + Column.CastType + ')';
end;

function TSqlRenderContext.AddPatternParam(const APattern: string; const ATarget: ISqlExpr): string;
begin
  var Column: TSqlColumnInfo;
  var DisplayName: string;
  if (ATarget <> nil) and ATarget.TryTargetColumn(Self, Column, DisplayName) and
    (Column.DataType in StringTypes) then
  begin
    Result := AddParam(TSqlValue.Of_(APattern), ATarget);
    // a fixed-length parameter is padded with blanks, which LIKE treats as part of the pattern
    if Column.DataType in [ftFixedChar, ftFixedWideChar] then
    begin
      var Param := FParams.Last;
      if Column.DataType = ftFixedChar then
        Param.DataType := ftString
      else
        Param.DataType := ftWideString;
      FParams[FParams.Count - 1] := Param;
    end;
  end
  else
    Result := AddParam(TSqlValue.Of_(APattern));
end;

function TSqlRenderContext.Statement(const AText: string): TSqlStatement;
begin
  if FParams.Count > FDialect.MaxParams then
  begin
    var Reason := '';
    if FListsRefused then
      Reason := ' A long list could not be sent as one parameter, because this database''s ' +
        'compatibility level is below 130.';
    raise ETypedSqlError.CreateFmt('The statement needs %d parameters but this database allows %d: ' +
      'split the IsIn list or use a view.%s', [FParams.Count, FDialect.MaxParams, Reason]);
  end;
  Result.Text := AText;
  Result.Params := FParams.ToArray;
  Result.Placeholders := FPlaceholders.ToArray;
end;

// --- nodes -------------------------------------------------------------------

constructor TColumnExpr.Create(const ATable: TSqlTable; const AName: string);
begin
  inherited Create;
  FTable := ATable;
  FName := AName;
end;

function TColumnExpr.Render(const AContext: TSqlRenderContext): string;
begin
  Result := AContext.ColumnReference(FTable, FName);
end;

function TColumnExpr.ColumnName: string;
begin
  Result := FName;
end;

function TColumnExpr.TryTargetColumn(const AContext: TSqlRenderContext; out AColumn: TSqlColumnInfo;
  out ADisplayName: string): Boolean;
begin
  ADisplayName := FTable.Name + '.' + FName;
  Result := AContext.TryColumnInfo(FTable, FName, AColumn);
end;

function RequireExpr(const AField: TSqlField): ISqlExpr;
begin
  if AField.FExpr = nil then
    raise ETypedSqlError.Create('A field is empty: obtain it with TSqlTables.Get<T> before using it.');
  Result := AField.FExpr;
end;

constructor TComparison.Create(const ALeft: ISqlExpr; const AOperator: string; const ARight: ISqlExpr);
begin
  inherited Create;
  FLeft := ALeft;
  FOperator := AOperator;
  FRight := ARight;
end;

constructor TComparison.CreateValue(const ALeft: ISqlExpr; const AOperator: string;
  const AValue: TSqlValue);
begin
  inherited Create;
  FLeft := ALeft;
  FOperator := AOperator;
  FValue := AValue;
end;

/// One side of a comparison of two expressions. The server's time, compared with a column that
/// stores fewer decimals, is rounded as the column rounds; without that a row just stamped would
/// often be later than "now".
function RenderOperand(const AExpr, AOther: ISqlExpr; const AContext: TSqlRenderContext): string;
begin
  var Param: ISqlParamExpr;
  if Supports(AExpr, ISqlParamExpr, Param) then
    // compared with a column NULL would match nothing, so the placeholder is not nullable
    Exit(Param.RenderFor(AContext, AOther, False));
  Result := AExpr.Render(AContext);
  var Column: TSqlColumnInfo;
  var DisplayName: string;
  if Supports(AExpr, ISqlServerClock) and AOther.TryTargetColumn(AContext, Column, DisplayName) and
    (Column.ClockCastType <> '') then
    Result := 'CAST(' + Result + ' AS ' + Column.ClockCastType + ')';
end;

function TComparison.Render(const AContext: TSqlRenderContext): string;
begin
  // left side first: parameters are numbered in textual order
  if FRight <> nil then
    Exit(RenderOperand(FLeft, FRight, AContext) + ' ' + FOperator + ' ' + RenderOperand(FRight, FLeft, AContext));
  Result := FLeft.Render(AContext) + ' ' + FOperator + ' ';
  Result := Result + AContext.AddParam(FValue, FLeft);
end;

function TComparison.AlwaysTrue: Boolean;
begin
  Result := False;
end;

constructor TNullTest.Create(const AExpr: ISqlExpr; ANegated: Boolean);
begin
  inherited Create;
  FExpr := AExpr;
  FNegated := ANegated;
end;

function TNullTest.Render(const AContext: TSqlRenderContext): string;
begin
  if FNegated then
    Result := FExpr.Render(AContext) + ' IS NOT NULL'
  else
    Result := FExpr.Render(AContext) + ' IS NULL';
end;

function TNullTest.AlwaysTrue: Boolean;
begin
  Result := False;
end;

constructor TJunction.Create(const ALeft, ARight: ISqlPredicate; AIsOr: Boolean);
begin
  inherited Create;
  FLeft := ALeft;
  FRight := ARight;
  FIsOr := AIsOr;
end;

function TJunction.Render(const AContext: TSqlRenderContext): string;
begin
  var Left := FLeft.Render(AContext);
  var Right := FRight.Render(AContext);
  if FIsOr then
    Result := '(' + Left + ' OR ' + Right + ')'
  else
    Result := Left + ' AND ' + Right;
end;

function TJunction.AlwaysTrue: Boolean;
begin
  if FIsOr then
    Result := FLeft.AlwaysTrue or FRight.AlwaysTrue
  else
    Result := FLeft.AlwaysTrue and FRight.AlwaysTrue;
end;

constructor TNegation.Create(const AInner: ISqlPredicate);
begin
  inherited Create;
  FInner := AInner;
end;

function TNegation.Render(const AContext: TSqlRenderContext): string;
begin
  Result := 'NOT (' + FInner.Render(AContext) + ')';
end;

function TNegation.AlwaysTrue: Boolean;
begin
  Result := FInner.AlwaysFalse;
end;

constructor TSubqueryPredicate.Create(const AExpr: ISqlExpr; const AQuery: ISqlSelect; ANegated: Boolean);
begin
  inherited Create;
  FExpr := AExpr;
  FQuery := AQuery;
  FNegated := ANegated;
end;

function TSubqueryPredicate.Render(const AContext: TSqlRenderContext): string;
const
  Operators: array[Boolean] of string = (' IN (', ' NOT IN (');
  Exists: array[Boolean] of string = ('EXISTS (', 'NOT EXISTS (');
begin
  var Use := 'IsIn';
  if FExpr = nil then
    Use := 'Exists'
  else if FNegated then
    Use := 'NotIn';
  var Sub: ISqlSubquery;
  if (FQuery = nil) or not Supports(FQuery, ISqlSubquery, Sub) then
    raise ETypedSqlError.CreateFmt('The subquery for %s is not a statement built with TSql.Select or ' +
      'TSql.SelectFrom: build it with those.', [Use]);
  // the left side first: parameters are numbered in textual order
  if FExpr = nil then
    Result := Exists[FNegated]
  else
    Result := FExpr.Render(AContext) + Operators[FNegated];
  Result := Result + Sub.RenderSubquery(AContext, FExpr <> nil, Use) + ')';
end;

function TSubqueryPredicate.AlwaysTrue: Boolean;
begin
  Result := False;
end;

function TSubqueryPredicate.AlwaysFalse: Boolean;
begin
  Result := False;
end;

constructor TInList.Create(const AExpr: ISqlExpr; const AValues: TArray<TSqlValue>; ANegated: Boolean);
begin
  inherited Create;
  FExpr := AExpr;
  FValues := AValues;
  FNegated := ANegated;
end;

function TInList.Render(const AContext: TSqlRenderContext): string;
const
  Operators: array[Boolean] of string = (' IN (', ' NOT IN (');
  Joins: array[Boolean] of string = (' OR ', ' AND ');
  Constants: array[Boolean] of string = ('1 = 0', '1 = 1');
begin
  // "IN ()" is not valid SQL
  if Length(FValues) = 0 then
    Exit(Constants[FNegated]);
  if (Length(FValues) > SqlListThreshold) and AContext.TryAddJsonList(FExpr, FValues, FNegated, Result) then
    Exit;
  // a database that limits one list gets several, each of the most it takes
  var Limit := AContext.Dialect.MaxInListItems;
  if Limit <= 0 then
    Limit := Length(FValues);
  Result := '';
  var First := 0;
  while First < Length(FValues) do
  begin
    if First > 0 then
      Result := Result + Joins[FNegated];
    Result := Result + FExpr.Render(AContext) + Operators[FNegated];
    var Last := Min(First + Limit, Length(FValues)) - 1;
    for var I := First to Last do
    begin
      if I > First then
        Result := Result + ', ';
      Result := Result + AContext.AddParam(FValues[I], FExpr);
    end;
    Result := Result + ')';
    First := Last + 1;
  end;
  if Length(FValues) > Limit then
    Result := '(' + Result + ')';
end;

function TInList.AlwaysTrue: Boolean;
begin
  Result := FNegated and (Length(FValues) = 0);
end;

constructor TRange.Create(const AExpr: ISqlExpr; const ALow, AHigh: TSqlValue);
begin
  inherited Create;
  FExpr := AExpr;
  FLow := ALow;
  FHigh := AHigh;
end;

function TRange.Render(const AContext: TSqlRenderContext): string;
begin
  Result := FExpr.Render(AContext) + ' BETWEEN ' + AContext.AddParam(FLow, FExpr);
  Result := Result + ' AND ' + AContext.AddParam(FHigh, FExpr);
end;

function TRange.AlwaysTrue: Boolean;
begin
  Result := False;
end;

constructor TLikeMatch.Create(const AExpr: ISqlExpr; const AText: string; AKind: TLikeKind);
begin
  inherited Create;
  FExpr := AExpr;
  FText := AText;
  FKind := AKind;
end;

function TLikeMatch.Render(const AContext: TSqlRenderContext): string;
begin
  Result := FExpr.Render(AContext) + ' LIKE ';
  if FKind = lkPattern then
    Exit(Result + AContext.AddPatternParam(FText, FExpr));
  // escaped here, not when built: the rules depend on the database
  var Pattern := AContext.Dialect.EscapeLike(FText);
  if FKind in [lkEndsWith, lkContains] then
    Pattern := '%' + Pattern;
  if FKind in [lkStartsWith, lkContains] then
    Pattern := Pattern + '%';
  Result := Result + AContext.AddPatternParam(Pattern, FExpr) + ' ESCAPE ''!''';
end;

function TLikeMatch.AlwaysTrue: Boolean;
begin
  Result := False;
end;

constructor TAggregateExpr.Create(const AFunction: string; const AInner: ISqlExpr; ATypedLikeInner: Boolean;
  ADistinct: Boolean);
begin
  inherited Create;
  FFunction := AFunction;
  FInner := AInner;
  FTypedLikeInner := ATypedLikeInner;
  FDistinct := ADistinct;
end;

function TAggregateExpr.Render(const AContext: TSqlRenderContext): string;
begin
  if FInner = nil then
    Result := FFunction + '(*)'
  else
  if FDistinct then
    Result := FFunction + '(DISTINCT ' + FInner.Render(AContext) + ')'
  else
    Result := FFunction + '(' + FInner.Render(AContext) + ')';
end;

function TAggregateExpr.ColumnName: string;
begin
  Result := '';
end;

function TAggregateExpr.TryTargetColumn(const AContext: TSqlRenderContext; out AColumn: TSqlColumnInfo;
  out ADisplayName: string): Boolean;
begin
  Result := FTypedLikeInner and FInner.TryTargetColumn(AContext, AColumn, ADisplayName);
  if not Result then
  begin
    AColumn := Default(TSqlColumnInfo);
    ADisplayName := '';
  end;
end;

function TComparison.AlwaysFalse: Boolean;
begin
  Result := False;
end;

function TNullTest.AlwaysFalse: Boolean;
begin
  Result := False;
end;

function TInList.AlwaysFalse: Boolean;
begin
  Result := not FNegated and (Length(FValues) = 0);
end;

function TRange.AlwaysFalse: Boolean;
begin
  Result := False;
end;

function TLikeMatch.AlwaysFalse: Boolean;
begin
  Result := False;
end;

function TJunction.AlwaysFalse: Boolean;
begin
  if FIsOr then
    Result := FLeft.AlwaysFalse and FRight.AlwaysFalse
  else
    Result := FLeft.AlwaysFalse or FRight.AlwaysFalse;
end;

function TNegation.AlwaysFalse: Boolean;
begin
  Result := FInner.AlwaysTrue;
end;

constructor TArithmeticExpr.Create(const ALeft: ISqlExpr; const AOperator: string; const ARight: ISqlExpr);
begin
  inherited Create;
  FLeft := ALeft;
  FOperator := AOperator;
  FRight := ARight;
end;

constructor TArithmeticExpr.CreateValue(const ALeft: ISqlExpr; const AOperator: string;
  const AValue: TSqlValue);
begin
  inherited Create;
  FLeft := ALeft;
  FOperator := AOperator;
  FValue := AValue;
end;

procedure TArithmeticExpr.RequireNumberColumn(const AExpr: ISqlExpr; const AContext: TSqlRenderContext);
begin
  var Column: TSqlColumnInfo;
  var DisplayName: string;
  // on text or dates SQLite would silently store a meaningless number
  if AExpr.TryTargetColumn(AContext, Column, DisplayName) and
    not (Column.DataType in IntegerTypes + NumberTypes + [ftUnknown]) then
    raise ETypedSqlError.CreateFmt('+ and - work on numbers only, and column %s is not a number.',
      [DisplayName]);
end;

function TArithmeticExpr.Render(const AContext: TSqlRenderContext): string;
begin
  if not AContext.AllowArithmetic then
    raise ETypedSqlError.Create('+ and - on fields are supported in SetValue only.');
  RequireNumberColumn(FLeft, AContext);
  Result := FLeft.Render(AContext) + ' ' + FOperator + ' ';
  if FRight <> nil then
  begin
    RequireNumberColumn(FRight, AContext);
    var Right := FRight.Render(AContext);
    if TObject(FRight) is TArithmeticExpr then
      Right := '(' + Right + ')';
    Exit(Result + Right);
  end;
  if FValue.IsGuid or FValue.IsNull or
    not (IsIntegerVariant(FValue.Value) or IsFractionalVariant(FValue.Value) or VarIsFMTBcd(FValue.Value)) then
    raise ETypedSqlError.Create('+ and - work on numbers only: pass a number.');
  Result := Result + AContext.AddParam(FValue, FLeft);
end;

function TArithmeticExpr.ColumnName: string;
begin
  Result := '';
end;

function TArithmeticExpr.TryTargetColumn(const AContext: TSqlRenderContext; out AColumn: TSqlColumnInfo;
  out ADisplayName: string): Boolean;
begin
  Result := FLeft.TryTargetColumn(AContext, AColumn, ADisplayName);
end;

constructor TRawNode.Create(const AParts: TArray<string>; const AValues: TArray<TSqlValue>);
begin
  inherited Create;
  FParts := AParts;
  FValues := AValues;
end;

function TRawNode.Text(const AContext: TSqlRenderContext): string;
begin
  Result := FParts[0];
  for var I := 0 to High(FValues) do
    Result := Result + AContext.AddParam(FValues[I]) + FParts[I + 1];
end;

function TRawNode.RenderValue(const AContext: TSqlRenderContext): string;
begin
  Result := Text(AContext);
end;

function TRawNode.RenderCondition(const AContext: TSqlRenderContext): string;
begin
  // parentheses: the text may contain OR
  Result := '(' + Text(AContext) + ')';
end;

function TRawNode.ColumnName: string;
begin
  Result := '';
end;

function TRawNode.TryTargetColumn(const AContext: TSqlRenderContext; out AColumn: TSqlColumnInfo;
  out ADisplayName: string): Boolean;
begin
  AColumn := Default(TSqlColumnInfo);
  ADisplayName := '';
  Result := False;
end;

function TRawNode.AlwaysTrue: Boolean;
begin
  Result := False;
end;

function TRawNode.AlwaysFalse: Boolean;
begin
  Result := False;
end;

/// Splits at every ? that is not inside a string literal or a quoted name.
function SplitAtPlaceholders(const ASql: string): TArray<string>;
begin
  Result := nil;
  var Part := '';
  var Closing: Char := #0;
  for var Ch in ASql do
  begin
    if Closing <> #0 then
    begin
      // a doubled quote closes and reopens, which comes to the same
      if Ch = Closing then
        Closing := #0;
    end
    else if (Ch = '''') or (Ch = '"') then
      Closing := Ch
    else if Ch = '[' then
      Closing := ']'
    else if Ch = '?' then
    begin
      Result := Result + [Part];
      Part := '';
      Continue;
    end;
    Part := Part + Ch;
  end;
  Result := Result + [Part];
end;

// --- TSqlCondition -----------------------------------------------------------

function TSqlCondition.IsAlwaysTrue: Boolean;
begin
  Result := (FNode <> nil) and FNode.AlwaysTrue;
end;

class operator TSqlCondition.Initialize(out ADest: TSqlCondition);
begin
  ADest.FNode := nil;
end;

class function TSqlCondition.From(const ANode: ISqlPredicate): TSqlCondition;
begin
  Result.FNode := ANode;
end;

function TSqlCondition.IsEmpty: Boolean;
begin
  Result := FNode = nil;
end;

class operator TSqlCondition.LogicalAnd(const A, B: TSqlCondition): TSqlCondition;
begin
  if A.IsEmpty then
    Result := From(B.FNode)
  else if B.IsEmpty then
    Result := From(A.FNode)
  else
    Result := From(TJunction.Create(A.FNode, B.FNode, False));
end;

class operator TSqlCondition.LogicalOr(const A, B: TSqlCondition): TSqlCondition;
begin
  if A.IsEmpty then
    Result := From(B.FNode)
  else if B.IsEmpty then
    Result := From(A.FNode)
  else
    Result := From(TJunction.Create(A.FNode, B.FNode, True));
end;

class operator TSqlCondition.LogicalNot(const A: TSqlCondition): TSqlCondition;
begin
  if A.IsEmpty then
    Result := From(nil)
  else
    Result := From(TNegation.Create(A.FNode));
end;

function SqlAggregate(const AFunction: string; const AField: TSqlField; ATypedLikeField: Boolean;
  ADistinct: Boolean): TSqlField;
begin
  Result := TSqlField.From(TAggregateExpr.Create(AFunction, RequireExpr(AField), ATypedLikeField, ADistinct));
end;

function SqlRaw(const ASql: string; const AValues: array of Variant): TSqlRaw;
begin
  var Parts := SplitAtPlaceholders(ASql);
  if High(Parts) <> Length(AValues) then
    raise ETypedSqlError.CreateFmt('Raw has %d ? placeholder(s) but %d value(s): pass one value per placeholder.',
      [High(Parts), Length(AValues)]);
  var List: TArray<TSqlValue>;
  SetLength(List, Length(AValues));
  for var I := 0 to High(AValues) do
    List[I] := TSqlValue.Of_(AValues[I]);
  var Node := TRawNode.Create(Parts, List);
  Result.FExpr := Node;
  Result.FPredicate := Node;
end;

function TSqlRaw.Named(const AAlias: string): TSqlField;
begin
  Result := TSqlField.From(FExpr).Named(AAlias);
end;

class operator TSqlRaw.Implicit(const A: TSqlRaw): TSqlCondition;
begin
  Result := TSqlCondition.From(A.FPredicate);
end;

class operator TSqlRaw.Implicit(const A: TSqlRaw): TSqlField;
begin
  Result := TSqlField.From(A.FExpr);
end;

function TUtcNowExpr.Render(const AContext: TSqlRenderContext): string;
begin
  Result := AContext.Dialect.UtcNow;
end;

function TUtcNowExpr.ColumnName: string;
begin
  Result := '';
end;

function TUtcNowExpr.TryTargetColumn(const AContext: TSqlRenderContext; out AColumn: TSqlColumnInfo;
  out ADisplayName: string): Boolean;
begin
  AColumn := Default(TSqlColumnInfo);
  ADisplayName := '';
  Result := False;
end;

function SqlUtcNow: TSqlColumn<TDateTime>;
begin
  Result.FField := TSqlField.From(TUtcNowExpr.Create);
end;

function SqlIsRowless(const AField: TSqlField): Boolean;
begin
  Result := Supports(AField.FExpr, ISqlRowless);
end;

var
  GParamIds: Integer;

constructor TParamExpr.Create(AId: Integer; const ADefault: TSqlValue);
begin
  inherited Create;
  FId := AId;
  FDefault := ADefault;
end;

function TParamExpr.Id: Integer;
begin
  Result := FId;
end;

function TParamExpr.Render(const AContext: TSqlRenderContext): string;
begin
  Result := RenderFor(AContext, nil, True);
end;

function TParamExpr.RenderFor(const AContext: TSqlRenderContext; const ATarget: ISqlExpr;
  ANullable: Boolean): string;
begin
  Result := AContext.AddPlaceholder(FId, FDefault, ATarget, ANullable);
end;

function TParamExpr.ColumnName: string;
begin
  Result := '';
end;

function TParamExpr.TryTargetColumn(const AContext: TSqlRenderContext; out AColumn: TSqlColumnInfo;
  out ADisplayName: string): Boolean;
begin
  AColumn := Default(TSqlColumnInfo);
  ADisplayName := '';
  Result := False;
end;

function SqlNewParam(ATypeInfo: PTypeInfo; const ADefault: TValue): ISqlExpr;
begin
  var Default_: TSqlValue;
  if ATypeInfo = TypeInfo(TGUID) then
    Default_ := TSqlValue.OfGuid(TGUID.Empty)
  else if (ATypeInfo = TypeInfo(Integer)) or (ATypeInfo = TypeInfo(Int64)) or (ATypeInfo = TypeInfo(string)) or
    (ATypeInfo = TypeInfo(Boolean)) or (ATypeInfo = TypeInfo(Double)) or (ATypeInfo = TypeInfo(Currency)) or
    (ATypeInfo = TypeInfo(TDateTime)) or (ATypeInfo = TypeInfo(TDate)) or (ATypeInfo = TypeInfo(TTime)) then
    Default_ := TSqlValue.Of_(SqlTypedValue(ADefault))
  else
    raise ETypedSqlError.CreateFmt('TSql.Param<%s> is not supported: use Integer, Int64, string, Boolean, ' +
      'Double, Currency, TDateTime, TDate, TTime or TGUID.', [string(ATypeInfo.Name)]);
  Result := TParamExpr.Create(TInterlocked.Increment(GParamIds), Default_);
end;

function SqlPlaceholderId(const AField: TSqlField; out AId: Integer): Boolean;
begin
  var Param: ISqlParamExpr;
  Result := Supports(AField.FExpr, ISqlParamExpr, Param);
  if Result then
    AId := Param.Id;
end;

function SqlRenderParam(const ASource, ATarget: TSqlField; ANullable: Boolean; const AContext: TSqlRenderContext;
  out ASql: string): Boolean;
begin
  var Param: ISqlParamExpr;
  Result := Supports(ASource.FExpr, ISqlParamExpr, Param);
  if Result then
    ASql := Param.RenderFor(AContext, ATarget.FExpr, ANullable);
end;

function SqlCountAll: TSqlField;
begin
  Result := TSqlField.From(TAggregateExpr.Create('COUNT', nil, False));
end;

function SqlExists(const ASubquery: ISqlSelect; ANegated: Boolean): TSqlCondition;
begin
  Result := TSqlCondition.From(TSubqueryPredicate.Create(nil, ASubquery, ANegated));
end;

function RenderCondition(const ACondition: TSqlCondition; const AContext: TSqlRenderContext): string;
begin
  if ACondition.IsEmpty then
    Result := ''
  else
    Result := ACondition.FNode.Render(AContext);
end;

// --- TSqlField ---------------------------------------------------------------

function CompareFields(const A: TSqlField; const AOperator: string; const B: TSqlField): TSqlCondition;
begin
  Result := TSqlCondition.From(TComparison.Create(RequireExpr(A), AOperator, RequireExpr(B)));
end;

function CompareValue(const A: TSqlField; const AOperator: string; const B: TSqlValue): TSqlCondition;
begin
  if B.IsNull then
  begin
    if AOperator = '=' then
      Exit(TSqlCondition.From(TNullTest.Create(RequireExpr(A), False)));
    if AOperator = '<>' then
      Exit(TSqlCondition.From(TNullTest.Create(RequireExpr(A), True)));
    raise ETypedSqlError.CreateFmt('Column %s cannot be compared to Null with "%s": use IsNull ' +
      'or IsNotNull.', [A.AsName, AOperator]);
  end;
  Result := TSqlCondition.From(TComparison.CreateValue(RequireExpr(A), AOperator, B));
end;

class function TSqlField.From(const AExpr: ISqlExpr): TSqlField;
begin
  Result.FExpr := AExpr;
  Result.FAlias := '';
end;

function TSqlField.Named(const AAlias: string): TSqlField;
begin
  Result := Self;
  Result.FAlias := AAlias;
end;

function TSqlField.AsName: string;
begin
  if FAlias <> '' then
    Result := FAlias
  else if FExpr <> nil then
    Result := FExpr.ColumnName
  else
    Result := '';
end;

class operator TSqlField.Equal(const A, B: TSqlField): TSqlCondition;
begin
  Result := CompareFields(A, '=', B);
end;

class operator TSqlField.Equal(const A: TSqlField; const B: Variant): TSqlCondition;
begin
  Result := CompareValue(A, '=', TSqlValue.Of_(B));
end;

class operator TSqlField.Equal(const A: TSqlField; const B: TGUID): TSqlCondition;
begin
  Result := CompareValue(A, '=', TSqlValue.OfGuid(B));
end;

class operator TSqlField.NotEqual(const A, B: TSqlField): TSqlCondition;
begin
  Result := CompareFields(A, '<>', B);
end;

class operator TSqlField.NotEqual(const A: TSqlField; const B: Variant): TSqlCondition;
begin
  Result := CompareValue(A, '<>', TSqlValue.Of_(B));
end;

class operator TSqlField.NotEqual(const A: TSqlField; const B: TGUID): TSqlCondition;
begin
  Result := CompareValue(A, '<>', TSqlValue.OfGuid(B));
end;

class operator TSqlField.LessThan(const A, B: TSqlField): TSqlCondition;
begin
  Result := CompareFields(A, '<', B);
end;

class operator TSqlField.LessThan(const A: TSqlField; const B: Variant): TSqlCondition;
begin
  Result := CompareValue(A, '<', TSqlValue.Of_(B));
end;

class operator TSqlField.LessThanOrEqual(const A, B: TSqlField): TSqlCondition;
begin
  Result := CompareFields(A, '<=', B);
end;

class operator TSqlField.LessThanOrEqual(const A: TSqlField; const B: Variant): TSqlCondition;
begin
  Result := CompareValue(A, '<=', TSqlValue.Of_(B));
end;

class operator TSqlField.GreaterThan(const A, B: TSqlField): TSqlCondition;
begin
  Result := CompareFields(A, '>', B);
end;

class operator TSqlField.GreaterThan(const A: TSqlField; const B: Variant): TSqlCondition;
begin
  Result := CompareValue(A, '>', TSqlValue.Of_(B));
end;

class operator TSqlField.GreaterThanOrEqual(const A, B: TSqlField): TSqlCondition;
begin
  Result := CompareFields(A, '>=', B);
end;

class operator TSqlField.GreaterThanOrEqual(const A: TSqlField; const B: Variant): TSqlCondition;
begin
  Result := CompareValue(A, '>=', TSqlValue.Of_(B));
end;

function TSqlField.ColumnName: string;
begin
  Result := RequireExpr(Self).ColumnName;
end;

function TSqlField.TryColumnInfo(const AContext: TSqlRenderContext; out AColumn: TSqlColumnInfo): Boolean;
begin
  var DisplayName: string;
  Result := RequireExpr(Self).TryTargetColumn(AContext, AColumn, DisplayName);
end;

class operator TSqlField.Add(const A, B: TSqlField): TSqlField;
begin
  Result := From(TArithmeticExpr.Create(RequireExpr(A), '+', RequireExpr(B)));
end;

class operator TSqlField.Add(const A: TSqlField; const B: Variant): TSqlField;
begin
  Result := From(TArithmeticExpr.CreateValue(RequireExpr(A), '+', TSqlValue.Of_(B)));
end;

procedure RaiseValueOnTheLeft(const AColumn: TSqlField);
begin
  raise ETypedSqlError.CreateFmt('A value was added to or subtracted from column ''%s'' with the ' +
    'column on the right. Put the column on the left (Column + value); to build text from ' +
    'the column name use .AsName.', [AColumn.AsName]);
end;

class operator TSqlField.Subtract(const A, B: TSqlField): TSqlField;
begin
  Result := From(TArithmeticExpr.Create(RequireExpr(A), '-', RequireExpr(B)));
end;

class operator TSqlField.Subtract(const A: TSqlField; const B: Variant): TSqlField;
begin
  Result := From(TArithmeticExpr.CreateValue(RequireExpr(A), '-', TSqlValue.Of_(B)));
end;

function TSqlField.RenderExpression(const AContext: TSqlRenderContext): string;
begin
  Result := RequireExpr(Self).Render(AContext);
end;

class operator TSqlField.Equal(const A: TSqlField; const B: TBcd): TSqlCondition;
begin
  Result := CompareValue(A, '=', TSqlValue.Of_(VarFMTBcdCreate(B)));
end;

class operator TSqlField.NotEqual(const A: TSqlField; const B: TBcd): TSqlCondition;
begin
  Result := CompareValue(A, '<>', TSqlValue.Of_(VarFMTBcdCreate(B)));
end;

class operator TSqlField.LessThan(const A: TSqlField; const B: TBcd): TSqlCondition;
begin
  Result := CompareValue(A, '<', TSqlValue.Of_(VarFMTBcdCreate(B)));
end;

class operator TSqlField.LessThanOrEqual(const A: TSqlField; const B: TBcd): TSqlCondition;
begin
  Result := CompareValue(A, '<=', TSqlValue.Of_(VarFMTBcdCreate(B)));
end;

class operator TSqlField.GreaterThan(const A: TSqlField; const B: TBcd): TSqlCondition;
begin
  Result := CompareValue(A, '>', TSqlValue.Of_(VarFMTBcdCreate(B)));
end;

class operator TSqlField.GreaterThanOrEqual(const A: TSqlField; const B: TBcd): TSqlCondition;
begin
  Result := CompareValue(A, '>=', TSqlValue.Of_(VarFMTBcdCreate(B)));
end;

function TSqlField.Count: TSqlField;
begin
  Result := SqlAggregate('COUNT', Self, False);
end;

function TSqlField.CountDistinct: TSqlField;
begin
  Result := SqlAggregate('COUNT', Self, False, True);
end;

function TSqlField.Sum: TSqlField;
begin
  Result := SqlAggregate('SUM', Self, False);
end;

function TSqlField.Min: TSqlField;
begin
  Result := SqlAggregate('MIN', Self, True);
end;

function TSqlField.Max: TSqlField;
begin
  Result := SqlAggregate('MAX', Self, True);
end;

function TSqlField.Avg: TSqlField;
begin
  Result := SqlAggregate('AVG', Self, False);
end;

function TSqlField.IsNull: TSqlCondition;
begin
  Result := TSqlCondition.From(TNullTest.Create(RequireExpr(Self), False));
end;

function TSqlField.IsNotNull: TSqlCondition;
begin
  Result := TSqlCondition.From(TNullTest.Create(RequireExpr(Self), True));
end;

function InList(const AField: TSqlField; const AValues: array of Variant; ANegated: Boolean): TSqlCondition;
begin
  var List: TArray<TSqlValue>;
  SetLength(List, Length(AValues));
  for var I := 0 to High(AValues) do
  begin
    List[I] := TSqlValue.Of_(AValues[I]);
    if List[I].IsNull then
      raise ETypedSqlError.CreateFmt('The IsIn / NotIn list for column %s contains Null, which ' +
        'never matches: use IsNull or IsNotNull.', [AField.AsName]);
  end;
  Result := TSqlCondition.From(TInList.Create(RequireExpr(AField), List, ANegated));
end;

function GuidList(const AField: TSqlField; const AValues: array of TGUID; ANegated: Boolean): TSqlCondition;
begin
  var List: TArray<TSqlValue>;
  SetLength(List, Length(AValues));
  for var I := 0 to High(AValues) do
    List[I] := TSqlValue.OfGuid(AValues[I]);
  Result := TSqlCondition.From(TInList.Create(RequireExpr(AField), List, ANegated));
end;

function TSqlField.IsIn(const ASubquery: ISqlSelect): TSqlCondition;
begin
  Result := TSqlCondition.From(TSubqueryPredicate.Create(RequireExpr(Self), ASubquery, False));
end;

function TSqlField.NotIn(const ASubquery: ISqlSelect): TSqlCondition;
begin
  Result := TSqlCondition.From(TSubqueryPredicate.Create(RequireExpr(Self), ASubquery, True));
end;

function TSqlField.IsIn(const AValues: array of Variant): TSqlCondition;
begin
  Result := InList(Self, AValues, False);
end;

function TSqlField.NotIn(const AValues: array of Variant): TSqlCondition;
begin
  Result := InList(Self, AValues, True);
end;

function TSqlField.IsInGuids(const AValues: array of TGUID): TSqlCondition;
begin
  Result := GuidList(Self, AValues, False);
end;

function TSqlField.NotInGuids(const AValues: array of TGUID): TSqlCondition;
begin
  Result := GuidList(Self, AValues, True);
end;

function TSqlField.Between(const ALow, AHigh: Variant): TSqlCondition;
begin
  var Low := TSqlValue.Of_(ALow);
  var High := TSqlValue.Of_(AHigh);
  if Low.IsNull or High.IsNull then
    raise ETypedSqlError.CreateFmt('Between on column %s needs two values, not Null.', [AsName]);
  Result := TSqlCondition.From(TRange.Create(RequireExpr(Self), Low, High));
end;

function LikeMatch(const AField: TSqlField; const AText: string; AKind: TLikeKind): TSqlCondition;
begin
  Result := TSqlCondition.From(TLikeMatch.Create(RequireExpr(AField), AText, AKind));
end;

function TSqlField.Like(const APattern: string): TSqlCondition;
begin
  Result := LikeMatch(Self, APattern, lkPattern);
end;

function TSqlField.StartsWith(const AText: string): TSqlCondition;
begin
  Result := LikeMatch(Self, AText, lkStartsWith);
end;

function TSqlField.EndsWith(const AText: string): TSqlCondition;
begin
  Result := LikeMatch(Self, AText, lkEndsWith);
end;

function TSqlField.Contains(const AText: string): TSqlCondition;
begin
  Result := LikeMatch(Self, AText, lkContains);
end;

// --- values of typed columns -------------------------------------------------

function SqlTypedValue(const AValue: TValue): Variant;
begin
  if (AValue.TypeInfo = TypeInfo(TDateTime)) or (AValue.TypeInfo = TypeInfo(TDate)) or
    (AValue.TypeInfo = TypeInfo(TTime)) then
    Result := VarFromDateTime(AValue.AsExtended)
  else if AValue.TypeInfo = TypeInfo(Currency) then
    Result := AValue.AsCurrency
  else if AValue.TypeInfo = TypeInfo(TSqlDecimal) then
    Result := AValue.AsType<TSqlDecimal>.AsVariant
  else if AValue.TypeInfo = TypeInfo(TGUID) then
    Result := GUIDToString(AValue.AsType<TGUID>)
  else
    Result := AValue.AsVariant;
end;

function SqlTypedCompare(const AField: TSqlField; AComparison: TSqlComparison; const AValue: TValue): TSqlCondition;
begin
  if AValue.TypeInfo = TypeInfo(TGUID) then
    case AComparison of
      cmpEqual:
        Exit(AField = AValue.AsType<TGUID>);
      cmpNotEqual:
        Exit(AField <> AValue.AsType<TGUID>);
    else
      raise ETypedSqlError.CreateFmt('Column %s holds GUIDs, which can only be compared for ' +
        'equality.', [AField.AsName]);
    end;
  var Value := SqlTypedValue(AValue);
  case AComparison of
    cmpEqual:
      Result := AField = Value;
    cmpNotEqual:
      Result := AField <> Value;
    cmpLess:
      Result := AField < Value;
    cmpLessOrEqual:
      Result := AField <= Value;
    cmpGreater:
      Result := AField > Value;
  else
    Result := AField >= Value;
  end;
end;

function SqlTypedList(const AField: TSqlField; const AValues: TArray<TValue>; ANegated: Boolean): TSqlCondition;
begin
  if (Length(AValues) > 0) and (AValues[0].TypeInfo = TypeInfo(TGUID)) then
  begin
    var Guids: TArray<TGUID>;
    SetLength(Guids, Length(AValues));
    for var I := 0 to High(AValues) do
      Guids[I] := AValues[I].AsType<TGUID>;
    if ANegated then
      Exit(AField.NotInGuids(Guids));
    Exit(AField.IsInGuids(Guids));
  end;
  var List: TArray<Variant>;
  SetLength(List, Length(AValues));
  for var I := 0 to High(AValues) do
    List[I] := SqlTypedValue(AValues[I]);
  if ANegated then
    Result := AField.NotIn(List)
  else
    Result := AField.IsIn(List);
end;

function SqlTextField(const AField: TSqlField; AValueType: PTypeInfo): TSqlField;
begin
  if AValueType <> TypeInfo(string) then
    raise ETypedSqlError.CreateFmt('Text matching works on text columns only: %s is declared as %s.',
      [AField.AsName, string(AValueType.Name)]);
  Result := AField;
end;
// --- TSqlDecimal -------------------------------------------------------------

class operator TSqlDecimal.Implicit(const A: TBcd): TSqlDecimal;
begin
  Result.FValue := VarFMTBcdCreate(A);
end;

class operator TSqlDecimal.Implicit(const A: Int64): TSqlDecimal;
begin
  // through text: the runtime library's own conversion keeps 15 digits
  Result.FValue := VarFMTBcdCreate(StrToBcd(IntToStr(A), TFormatSettings.Invariant));
end;

class operator TSqlDecimal.Implicit(const A: UInt64): TSqlDecimal;
begin
  Result.FValue := VarFMTBcdCreate(StrToBcd(UIntToStr(A), TFormatSettings.Invariant));
end;

class operator TSqlDecimal.Implicit(const A: Currency): TSqlDecimal;
begin
  Result.FValue := VarFMTBcdCreate(StrToBcd(CurrToStr(A, TFormatSettings.Invariant), TFormatSettings.Invariant));
end;

class operator TSqlDecimal.Implicit(const A: Extended): TSqlDecimal;
begin
  var Value: Double := A;
  Result.FValue := Value;
end;
// --- TSqlColumnRef -----------------------------------------------------------

class operator TSqlColumnRef.Implicit(const A: TSqlField): TSqlColumnRef;
begin
  Result.FField := A;
end;

class operator TSqlRaw.Implicit(const A: TSqlRaw): TSqlColumnRef;
begin
  var Field: TSqlField := A;
  Result := Field;
end;

// --- TSqlColumn<T> -----------------------------------------------------------

class function TSqlColumn<T>.NewParam: TSqlColumn<T>;
begin
  Result.FField := TSqlField.From(SqlNewParam(TypeInfo(T), TValue.From<T>(Default(T))));
end;

class operator TSqlColumn<T>.Equal(const A: TSqlColumn<T>; const B: T): TSqlCondition;
begin
  Result := SqlTypedCompare(A.FField, cmpEqual, TValue.From<T>(B));
end;

class operator TSqlColumn<T>.Equal(const A, B: TSqlColumn<T>): TSqlCondition;
begin
  Result := A.FField = B.FField;
end;

class operator TSqlColumn<T>.Equal(const A: TSqlColumn<T>; const B: TSqlField): TSqlCondition;
begin
  Result := A.FField = B;
end;

class operator TSqlColumn<T>.Equal(const A: TSqlField; const B: TSqlColumn<T>): TSqlCondition;
begin
  Result := A = B.FField;
end;

class operator TSqlColumn<T>.NotEqual(const A: TSqlColumn<T>; const B: T): TSqlCondition;
begin
  Result := SqlTypedCompare(A.FField, cmpNotEqual, TValue.From<T>(B));
end;

class operator TSqlColumn<T>.NotEqual(const A, B: TSqlColumn<T>): TSqlCondition;
begin
  Result := A.FField <> B.FField;
end;

class operator TSqlColumn<T>.NotEqual(const A: TSqlColumn<T>; const B: TSqlField): TSqlCondition;
begin
  Result := A.FField <> B;
end;

class operator TSqlColumn<T>.NotEqual(const A: TSqlField; const B: TSqlColumn<T>): TSqlCondition;
begin
  Result := A <> B.FField;
end;

class operator TSqlColumn<T>.LessThan(const A: TSqlColumn<T>; const B: T): TSqlCondition;
begin
  Result := SqlTypedCompare(A.FField, cmpLess, TValue.From<T>(B));
end;

class operator TSqlColumn<T>.LessThan(const A, B: TSqlColumn<T>): TSqlCondition;
begin
  Result := A.FField < B.FField;
end;

class operator TSqlColumn<T>.LessThan(const A: TSqlColumn<T>; const B: TSqlField): TSqlCondition;
begin
  Result := A.FField < B;
end;

class operator TSqlColumn<T>.LessThan(const A: TSqlField; const B: TSqlColumn<T>): TSqlCondition;
begin
  Result := A < B.FField;
end;

class operator TSqlColumn<T>.LessThanOrEqual(const A: TSqlColumn<T>; const B: T): TSqlCondition;
begin
  Result := SqlTypedCompare(A.FField, cmpLessOrEqual, TValue.From<T>(B));
end;

class operator TSqlColumn<T>.LessThanOrEqual(const A, B: TSqlColumn<T>): TSqlCondition;
begin
  Result := A.FField <= B.FField;
end;

class operator TSqlColumn<T>.LessThanOrEqual(const A: TSqlColumn<T>; const B: TSqlField): TSqlCondition;
begin
  Result := A.FField <= B;
end;

class operator TSqlColumn<T>.LessThanOrEqual(const A: TSqlField; const B: TSqlColumn<T>): TSqlCondition;
begin
  Result := A <= B.FField;
end;

class operator TSqlColumn<T>.GreaterThan(const A: TSqlColumn<T>; const B: T): TSqlCondition;
begin
  Result := SqlTypedCompare(A.FField, cmpGreater, TValue.From<T>(B));
end;

class operator TSqlColumn<T>.GreaterThan(const A, B: TSqlColumn<T>): TSqlCondition;
begin
  Result := A.FField > B.FField;
end;

class operator TSqlColumn<T>.GreaterThan(const A: TSqlColumn<T>; const B: TSqlField): TSqlCondition;
begin
  Result := A.FField > B;
end;

class operator TSqlColumn<T>.GreaterThan(const A: TSqlField; const B: TSqlColumn<T>): TSqlCondition;
begin
  Result := A > B.FField;
end;

class operator TSqlColumn<T>.GreaterThanOrEqual(const A: TSqlColumn<T>; const B: T): TSqlCondition;
begin
  Result := SqlTypedCompare(A.FField, cmpGreaterOrEqual, TValue.From<T>(B));
end;

class operator TSqlColumn<T>.GreaterThanOrEqual(const A, B: TSqlColumn<T>): TSqlCondition;
begin
  Result := A.FField >= B.FField;
end;

class operator TSqlColumn<T>.GreaterThanOrEqual(const A: TSqlColumn<T>; const B: TSqlField): TSqlCondition;
begin
  Result := A.FField >= B;
end;

class operator TSqlColumn<T>.GreaterThanOrEqual(const A: TSqlField; const B: TSqlColumn<T>): TSqlCondition;
begin
  Result := A >= B.FField;
end;

class operator TSqlColumn<T>.Add(const A: TSqlColumn<T>; const B: T): TSqlColumn<T>;
begin
  Result.FField := A.FField + SqlTypedValue(TValue.From<T>(B));
end;

class operator TSqlColumn<T>.Add(const A, B: TSqlColumn<T>): TSqlColumn<T>;
begin
  Result.FField := A.FField + B.FField;
end;

class operator TSqlColumn<T>.Subtract(const A: TSqlColumn<T>; const B: T): TSqlColumn<T>;
begin
  Result.FField := A.FField - SqlTypedValue(TValue.From<T>(B));
end;

class operator TSqlColumn<T>.Subtract(const A, B: TSqlColumn<T>): TSqlColumn<T>;
begin
  Result.FField := A.FField - B.FField;
end;

class operator TSqlColumn<T>.Implicit(const A: TSqlColumn<T>): TSqlColumnRef;
begin
  Result := A.FField;
end;

function TSqlColumn<T>.IsNull: TSqlCondition;
begin
  Result := FField.IsNull;
end;

function TSqlColumn<T>.IsNotNull: TSqlCondition;
begin
  Result := FField.IsNotNull;
end;

function TSqlColumn<T>.IsIn(const ASubquery: ISqlSelect): TSqlCondition;
begin
  Result := FField.IsIn(ASubquery);
end;

function TSqlColumn<T>.NotIn(const ASubquery: ISqlSelect): TSqlCondition;
begin
  Result := FField.NotIn(ASubquery);
end;

function TSqlColumn<T>.IsIn(const AValues: array of T): TSqlCondition;
begin
  var List: TArray<TValue>;
  SetLength(List, Length(AValues));
  for var I := 0 to High(AValues) do
    List[I] := TValue.From<T>(AValues[I]);
  Result := SqlTypedList(FField, List, False);
end;

function TSqlColumn<T>.NotIn(const AValues: array of T): TSqlCondition;
begin
  var List: TArray<TValue>;
  SetLength(List, Length(AValues));
  for var I := 0 to High(AValues) do
    List[I] := TValue.From<T>(AValues[I]);
  Result := SqlTypedList(FField, List, True);
end;

function TSqlColumn<T>.Between(const ALow, AHigh: T): TSqlCondition;
begin
  Result := FField.Between(SqlTypedValue(TValue.From<T>(ALow)), SqlTypedValue(TValue.From<T>(AHigh)));
end;

function TSqlColumn<T>.Like(const APattern: string): TSqlCondition;
begin
  Result := SqlTextField(FField, TypeInfo(T)).Like(APattern);
end;

function TSqlColumn<T>.StartsWith(const AText: string): TSqlCondition;
begin
  Result := SqlTextField(FField, TypeInfo(T)).StartsWith(AText);
end;

function TSqlColumn<T>.EndsWith(const AText: string): TSqlCondition;
begin
  Result := SqlTextField(FField, TypeInfo(T)).EndsWith(AText);
end;

function TSqlColumn<T>.Contains(const AText: string): TSqlCondition;
begin
  Result := SqlTextField(FField, TypeInfo(T)).Contains(AText);
end;

function TSqlColumn<T>.Count: TSqlColumn<Int64>;
begin
  Result.FField := FField.Count;
end;

function TSqlColumn<T>.CountDistinct: TSqlColumn<Int64>;
begin
  Result.FField := FField.CountDistinct;
end;

function TSqlColumn<T>.Sum: TSqlColumn<T>;
begin
  Result.FField := FField.Sum;
end;

function TSqlColumn<T>.Min: TSqlColumn<T>;
begin
  Result.FField := FField.Min;
end;

function TSqlColumn<T>.Max: TSqlColumn<T>;
begin
  Result.FField := FField.Max;
end;

function TSqlColumn<T>.Avg: TSqlColumn<Double>;
begin
  Result.FField := FField.Avg;
end;

function TSqlColumn<T>.Named(const AAlias: string): TSqlColumn<T>;
begin
  Result.FField := FField.Named(AAlias);
end;

function TSqlColumn<T>.AsName: string;
begin
  Result := FField.AsName;
end;

end.
