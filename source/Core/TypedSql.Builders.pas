{*
 * TypedSql.Builders
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TSqlSelectBuilder, TSqlInsertBuilder and others — implementations of the builder interfaces;
 * they store structure and render late.
 *}

unit TypedSql.Builders;

interface

uses
  System.SysUtils, System.Variants, System.Generics.Collections, System.Rtti, Data.FmtBcd,
  TypedSql.Statement, TypedSql.Metadata, TypedSql.Dialects, TypedSql.Expressions;

type
  /// <summary>Base of all builders.</summary>
  TSqlBuilderBase = class(TInterfacedObject, ISqlStatement)
  protected
    /// <summary>Renders the SQL text, adding parameters to the context.</summary>
    function RenderText(const AContext: TSqlRenderContext): string; virtual; abstract;
  public
    /// <summary>Renders SQL text and parameters for a dialect.</summary>
    function Build(const ADialect: ISqlDialect; const AMetadata: ISqlMetadataSource = nil): TSqlStatement;
    /// <summary>The SQL text only; values appear as :p1, :p2.</summary>
    function AsSql(const ADialect: ISqlDialect; const AMetadata: ISqlMetadataSource = nil): string;
    /// <summary>The SQL text and parameters as readable text.</summary>
    function DebugText(const ADialect: ISqlDialect; const AMetadata: ISqlMetadataSource = nil): string;
  end;

  /// <summary>SELECT, written in SQL clause order; one object serves every step.</summary>
  TSqlSelectBuilder = class(TSqlBuilderBase, ISqlStatement, ISqlSelect, ISqlSubquery, ISelectFromStep, ISelectJoinStep,
    ISelectOnStep, ISelectWhereStep, ISelectGroupByStep, ISelectHavingStep, ISelectOrderByStep,
    ISelectPagingStep, ISelectTakeStep)
  private type
    TJoin = record
      Keyword: string;
      Table: TSqlTable;
      Condition: TSqlCondition;
    end;
    TOrder = record
      Field: TSqlField;
      Descending: Boolean;
    end;
  private
    FFrom: TSqlTable;
    FJoins: TArray<TJoin>;
    FFields: TArray<TSqlField>;
    FFilter: TSqlCondition;
    FHaving: TSqlCondition;
    FGroups: TArray<TSqlField>;
    FOrders: TArray<TOrder>;
    FDistinct: Boolean;
    FSkip, FTake: Integer;
    FJoinKeyword: string;
    FJoinTable: TSqlTable;
    procedure AddOrder(const AField: TSqlField; ADescending: Boolean);
    function OrderText(const AOrder: TOrder; const AContext: TSqlRenderContext): string;
    function StartJoin(const AKeyword: string; const ATable: TSqlTable): ISelectOnStep;
    procedure RequireNoOpenJoin;
    function SelectList(const AContext: TSqlRenderContext): string;
  protected
    function RenderText(const AContext: TSqlRenderContext): string; override;
  public
    /// <summary>Starts with the column list; empty for all columns of the From table.</summary>
    constructor Create(const AFields: array of TSqlColumnRef; ADistinct: Boolean);
    /// <summary>The first table.</summary>
    function From(const ATable: TSqlTable): ISelectJoinStep;
    /// <summary>Inner join.</summary>
    function Join(const ATable: TSqlTable): ISelectOnStep;
    /// <summary>Left outer join.</summary>
    function LeftJoin(const ATable: TSqlTable): ISelectOnStep;
    /// <summary>The join condition.</summary>
    function On(const ACondition: TSqlCondition): ISelectJoinStep;
    /// <summary>Adds a filter.</summary>
    function Where(const AFilter: TSqlCondition): ISelectWhereStep;
    /// <summary>Adds the filter only when AApply is True.</summary>
    function WhereIf(AApply: Boolean; const AFilter: TSqlCondition): ISelectWhereStep;
    /// <summary>Groups the rows.</summary>
    function GroupBy(const AFields: array of TSqlColumnRef): ISelectHavingStep;
    /// <summary>Filters the groups.</summary>
    function Having(const AFilter: TSqlCondition): ISelectOrderByStep;
    /// <summary>Ascending order.</summary>
    function OrderBy(const AField: TSqlColumnRef): ISelectOrderByStep;
    /// <summary>Descending order.</summary>
    function OrderByDesc(const AField: TSqlColumnRef): ISelectOrderByStep;
    /// <summary>Skips rows.</summary>
    function Skip(ACount: Integer): ISelectTakeStep;
    /// <summary>Returns at most this many rows.</summary>
    function RenderSubquery(const AContext: TSqlRenderContext; ASingleColumn: Boolean; const AUse: string): string;
    function Take(ACount: Integer): ISqlSelect;
  end;

  /// <summary>Column = value pairs shared by INSERT and UPDATE.</summary>
  TSqlAssignments = record
  private type
    TItem = record
      Field: TSqlField;
      Source: TSqlField;
      Value: TSqlValue;
      FromField: Boolean;
    end;
  private
    FItems: TArray<TItem>;
  public
    /// <summary>Adds an assignment of a value.</summary>
    procedure Add(const AField: TSqlField; const AValue: TSqlValue);
    /// <summary>Adds an assignment of a column or expression.</summary>
    procedure AddField(const AField, ASource: TSqlField);
    /// <summary>Number of assignments.</summary>
    function Count: Integer;
    /// <summary>Checks one target column and returns its SQL name.</summary>
    function Target(AIndex: Integer; const AContext: TSqlRenderContext; ANames: TList<string>): string;
    /// <summary>SQL for the right-hand side of one assignment.</summary>
    function Source(AIndex: Integer; const AContext: TSqlRenderContext): string;
  end;

  /// <summary>INSERT.</summary>
  TSqlInsertBuilder = class(TSqlBuilderBase, ISqlStatement, ISqlInsert, IInsertValueStep, IInsertValueMoreStep)
  private
    FTable: TSqlTable;
    FValues: TSqlAssignments;
    FKeyColumn: string;
    FKeyType: string;
    // set when the key is read before the insert: the generator, the key column's plain name and the
    // name of the parameter that was added for it
    FKeyGenerator: string;
    FKeyName: string;
    FKeyParam: string;
  protected
    function RenderText(const AContext: TSqlRenderContext): string; override;
  public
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
    /// <summary>Gives a TDateTime column the server's time, TSql.UtcNow.</summary>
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
    /// <summary>Starts an INSERT.</summary>
    constructor Create(const ATable: TSqlTable);
    /// <summary>Gives a column its value.</summary>
    function Value(const AField: TSqlField; const AValue: Variant): IInsertValueMoreStep; overload;
    /// <summary>Gives a column a GUID.</summary>
    function Value(const AField: TSqlField; const AValue: TGUID): IInsertValueMoreStep; overload;
    /// <summary>Gives a column an exact decimal.</summary>
    function Value(const AField: TSqlField; const AValue: TBcd): IInsertValueMoreStep; overload;
    /// <summary>Inserts NULL into a column.</summary>
    function ValueNull(const AField: TSqlColumnRef): IInsertValueMoreStep;
    /// <summary>Renders the insert so that the new key can be read.</summary>
    function BuildReturningKey(const ADialect: ISqlDialect; const AMetadata: ISqlMetadataSource = nil): TSqlStatement;
  end;

  /// <summary>UPDATE.</summary>
  TSqlUpdateBuilder = class(TSqlBuilderBase, ISqlStatement, IUpdateSetStep, IUpdateSetMoreStep, IUpdateWhereStep)
  private
    FTable: TSqlTable;
    FValues: TSqlAssignments;
    FFilter: TSqlCondition;
    FAllRows: Boolean;
  protected
    function RenderText(const AContext: TSqlRenderContext): string; override;
  public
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
    /// <summary>Starts an UPDATE.</summary>
    constructor Create(const ATable: TSqlTable);
    /// <summary>Sets a column to a value.</summary>
    function SetValue(const AField: TSqlField; const AValue: Variant): IUpdateSetMoreStep; overload;
    /// <summary>Sets a column to a column or computed value.</summary>
    function SetValue(const AField, AValue: TSqlField): IUpdateSetMoreStep; overload;
    /// <summary>Sets a column to a GUID.</summary>
    function SetValue(const AField: TSqlField; const AValue: TGUID): IUpdateSetMoreStep; overload;
    /// <summary>Sets a column to an exact decimal.</summary>
    function SetValue(const AField: TSqlField; const AValue: TBcd): IUpdateSetMoreStep; overload;
    /// <summary>Sets a column to NULL.</summary>
    function SetNull(const AField: TSqlColumnRef): IUpdateSetMoreStep;
    /// <summary>Adds a filter.</summary>
    function Where(const AFilter: TSqlCondition): IUpdateWhereStep;
    /// <summary>Adds the filter only when AApply is True.</summary>
    function WhereIf(AApply: Boolean; const AFilter: TSqlCondition): IUpdateWhereStep;
    /// <summary>Allows every row to change.</summary>
    function AllRows: ISqlStatement;
  end;

  /// <summary>DELETE.</summary>
  TSqlDeleteBuilder = class(TSqlBuilderBase, ISqlStatement, IDeleteWhereStep, IDeleteWhereMoreStep)
  private
    FTable: TSqlTable;
    FFilter: TSqlCondition;
    FAllRows: Boolean;
  protected
    function RenderText(const AContext: TSqlRenderContext): string; override;
  public
    /// <summary>Starts a DELETE.</summary>
    constructor Create(const ATable: TSqlTable);
    /// <summary>Adds a filter.</summary>
    function Where(const AFilter: TSqlCondition): IDeleteWhereMoreStep;
    /// <summary>Adds the filter only when AApply is True.</summary>
    function WhereIf(AApply: Boolean; const AFilter: TSqlCondition): IDeleteWhereMoreStep;
    /// <summary>Allows every row to be removed.</summary>
    function AllRows: ISqlStatement;
  end;

/// <summary>A table as written after FROM or JOIN: name and optional alias.</summary>
function TableSource(const ATable: TSqlTable; const AContext: TSqlRenderContext): string;

implementation

type
  /// Asks the source once per table while one statement is built: asking a connection can cost a
  /// query, and rendering asks for every column and value. Nothing is kept after the build.
  TStatementMetadata = class(TInterfacedObject, ISqlMetadataSource, ISqlListSupport)
  private
    FSource: ISqlMetadataSource;
    FNames: TArray<string>;
    FFound: TArray<Boolean>;
    FTables: TArray<TSqlTableInfo>;
    constructor Create(const ASource: ISqlMetadataSource);
  public
    class function Over(const ASource: ISqlMetadataSource): ISqlMetadataSource; static;
    function TryGetTable(const ATableName: string; out AInfo: TSqlTableInfo): Boolean;
    function SupportsJsonLists: Boolean;
  end;

constructor TStatementMetadata.Create(const ASource: ISqlMetadataSource);
begin
  inherited Create;
  FSource := ASource;
end;

class function TStatementMetadata.Over(const ASource: ISqlMetadataSource): ISqlMetadataSource;
begin
  if ASource = nil then
    Exit(nil);
  Result := TStatementMetadata.Create(ASource);
end;

function TStatementMetadata.TryGetTable(const ATableName: string; out AInfo: TSqlTableInfo): Boolean;
begin
  // a statement names few tables, so a list is enough
  for var I := 0 to High(FNames) do
    if SameText(FNames[I], ATableName) then
    begin
      AInfo := FTables[I];
      Exit(FFound[I]);
    end;
  Result := FSource.TryGetTable(ATableName, AInfo);
  FNames := FNames + [ATableName];
  FFound := FFound + [Result];
  FTables := FTables + [AInfo];
end;

function TStatementMetadata.SupportsJsonLists: Boolean;
begin
  var Support: ISqlListSupport;
  Result := not Supports(FSource, ISqlListSupport, Support) or Support.SupportsJsonLists;
end;

function TableSource(const ATable: TSqlTable; const AContext: TSqlRenderContext): string;
begin
  Result := AContext.TableText(ATable);
  if ATable.Alias <> '' then
    Result := Result + ' ' + AContext.Dialect.QuoteName(ATable.Alias);
end;

function TSqlBuilderBase.Build(const ADialect: ISqlDialect; const AMetadata: ISqlMetadataSource): TSqlStatement;
begin
  var Context := TSqlRenderContext.Create(ADialect, TStatementMetadata.Over(AMetadata));
  try
    var Text := RenderText(Context);
    Result := Context.Statement(Text);
  finally
    Context.Free;
  end;
end;

function TSqlBuilderBase.AsSql(const ADialect: ISqlDialect; const AMetadata: ISqlMetadataSource): string;
begin
  Result := Build(ADialect, AMetadata).Text;
end;

function TSqlBuilderBase.DebugText(const ADialect: ISqlDialect; const AMetadata: ISqlMetadataSource): string;
begin
  Result := Build(ADialect, AMetadata).DebugText;
end;

constructor TSqlSelectBuilder.Create(const AFields: array of TSqlColumnRef; ADistinct: Boolean);
begin
  inherited Create;
  for var Ref in AFields do
    FFields := FFields + [Ref.Field];
  FDistinct := ADistinct;
  FSkip := -1;
  FTake := -1;
end;

function TSqlSelectBuilder.From(const ATable: TSqlTable): ISelectJoinStep;
begin
  FFrom := ATable;
  Result := Self;
end;

procedure TSqlSelectBuilder.RequireNoOpenJoin;
begin
  if FJoinKeyword <> '' then
    raise ETypedSqlError.CreateFmt('The join with table %s needs a condition: call .On(...) on what ' +
      'Join returned.', [FJoinTable.Name]);
end;

function TSqlSelectBuilder.StartJoin(const AKeyword: string; const ATable: TSqlTable): ISelectOnStep;
begin
  RequireNoOpenJoin;
  FJoinKeyword := AKeyword;
  FJoinTable := ATable;
  Result := Self;
end;

function TSqlSelectBuilder.Join(const ATable: TSqlTable): ISelectOnStep;
begin
  Result := StartJoin('INNER JOIN', ATable);
end;

function TSqlSelectBuilder.LeftJoin(const ATable: TSqlTable): ISelectOnStep;
begin
  Result := StartJoin('LEFT JOIN', ATable);
end;

function TSqlSelectBuilder.On(const ACondition: TSqlCondition): ISelectJoinStep;
begin
  if FJoinKeyword = '' then
    raise ETypedSqlError.Create('There is no join waiting for a condition: call .Join first.');
  var Item: TJoin;
  Item.Keyword := FJoinKeyword;
  Item.Table := FJoinTable;
  Item.Condition := ACondition;
  FJoins := FJoins + [Item];
  FJoinKeyword := '';
  Result := Self;
end;

function TSqlSelectBuilder.Where(const AFilter: TSqlCondition): ISelectWhereStep;
begin
  FFilter := FFilter and AFilter;
  Result := Self;
end;

function TSqlSelectBuilder.WhereIf(AApply: Boolean; const AFilter: TSqlCondition): ISelectWhereStep;
begin
  if AApply then
    Result := Where(AFilter)
  else
    Result := Self;
end;

function TSqlSelectBuilder.GroupBy(const AFields: array of TSqlColumnRef): ISelectHavingStep;
begin
  for var Ref in AFields do
    FGroups := FGroups + [Ref.Field];
  Result := Self;
end;

function TSqlSelectBuilder.Having(const AFilter: TSqlCondition): ISelectOrderByStep;
begin
  FHaving := FHaving and AFilter;
  Result := Self;
end;

procedure TSqlSelectBuilder.AddOrder(const AField: TSqlField; ADescending: Boolean);
begin
  var Item: TOrder;
  Item.Field := AField;
  Item.Descending := ADescending;
  FOrders := FOrders + [Item];
end;

function TSqlSelectBuilder.OrderBy(const AField: TSqlColumnRef): ISelectOrderByStep;
begin
  AddOrder(AField.Field, False);
  Result := Self;
end;

function TSqlSelectBuilder.OrderByDesc(const AField: TSqlColumnRef): ISelectOrderByStep;
begin
  AddOrder(AField.Field, True);
  Result := Self;
end;

function TSqlSelectBuilder.Skip(ACount: Integer): ISelectTakeStep;
begin
  if ACount < 0 then
    raise ETypedSqlError.CreateFmt('Skip(%d): the number of rows to skip cannot be negative.', [ACount]);
  FSkip := ACount;
  Result := Self;
end;

function TSqlSelectBuilder.Take(ACount: Integer): ISqlSelect;
begin
  if ACount < 1 then
    raise ETypedSqlError.CreateFmt('Take(%d): ask for at least one row, or leave Take out.', [ACount]);
  FTake := ACount;
  Result := Self;
end;

function TSqlSelectBuilder.OrderText(const AOrder: TOrder; const AContext: TSqlRenderContext): string;
begin
  Result := '';
  // a name given in the select list is used as is
  if AOrder.Field.Alias <> '' then
    for var Selected in FFields do
      if SameText(Selected.Alias, AOrder.Field.Alias) then
        Result := AContext.Dialect.QuoteName(Selected.Alias);
  if Result = '' then
    Result := AOrder.Field.RenderExpression(AContext);
  if AOrder.Descending then
    Result := Result + ' DESC';
end;

function TSqlSelectBuilder.SelectList(const AContext: TSqlRenderContext): string;
begin
  if Length(FFields) = 0 then
  begin
    if FFrom.Alias <> '' then
      Exit(AContext.Dialect.QuoteName(FFrom.Alias) + '.*');
    Exit(AContext.TableText(FFrom) + '.*');
  end;
  Result := '';
  var Names := TDictionary<string, Boolean>.Create;
  try
    for var Field in FFields do
    begin
      var Text := Field.RenderExpression(AContext);
      var Name := Field.AsName;
      if Name = '' then
        raise ETypedSqlError.CreateFmt('The selected expression %s has no column name: give it ' +
          'one with Named.', [Text]);
      if Names.ContainsKey(AnsiLowerCase(Name)) then
        raise ETypedSqlError.CreateFmt('Two selected columns are both named "%s": give one of ' +
          'them another name with Named.', [Name]);
      Names.Add(AnsiLowerCase(Name), True);
      if Field.Alias <> '' then
        Text := Text + ' AS ' + AContext.Dialect.QuoteName(Field.Alias);
      if Result <> '' then
        Result := Result + ', ';
      Result := Result + Text;
    end;
  finally
    Names.Free;
  end;
end;

function TSqlSelectBuilder.RenderSubquery(const AContext: TSqlRenderContext; ASingleColumn: Boolean;
  const AUse: string): string;
begin
  if Length(FOrders) > 0 then
    raise ETypedSqlError.CreateFmt('Remove OrderBy from the subquery for %s: it has no meaning there.', [AUse]);
  if FSkip >= 0 then
    raise ETypedSqlError.CreateFmt('Remove Skip from the subquery for %s: it has no meaning there.', [AUse]);
  if FTake >= 0 then
    raise ETypedSqlError.CreateFmt('Remove Take from the subquery for %s: it has no meaning there.', [AUse]);
  if ASingleColumn and (Length(FFields) <> 1) then
    if Length(FFields) = 0 then
      raise ETypedSqlError.CreateFmt('A subquery for %s selects one column; this one selects all columns of ' +
        '%s: use TSql.Select([column]).From(...).', [AUse, FFrom.Name])
    else
      raise ETypedSqlError.CreateFmt('A subquery for %s selects one column; this one selects %d.',
        [AUse, Length(FFields)]);
  var Qualify := AContext.QualifyColumns;
  var Arithmetic := AContext.AllowArithmetic;
  AContext.QualifyColumns := True;
  AContext.AllowArithmetic := False;
  try
    Result := RenderText(AContext);
  finally
    AContext.QualifyColumns := Qualify;
    AContext.AllowArithmetic := Arithmetic;
    AContext.UnregisterTable(FFrom);
    for var Item in FJoins do
      AContext.UnregisterTable(Item.Table);
  end;
end;

function TSqlSelectBuilder.RenderText(const AContext: TSqlRenderContext): string;
begin
  RequireNoOpenJoin;
  if (FSkip >= 0) and (Length(FOrders) = 0) then
    raise ETypedSqlError.Create('Skip without OrderBy: paging needs a stable order. Add .OrderBy(...), ' +
      'preferably ending in a unique column.');
  AContext.RegisterTable(FFrom);
  for var Item in FJoins do
    AContext.RegisterTable(Item.Table);
  // rendered strictly in textual order so that parameters are numbered that way
  Result := 'SELECT ';
  if FDistinct then
    Result := Result + 'DISTINCT ';
  Result := Result + AContext.Dialect.TopClause(FSkip, FTake);
  Result := Result + SelectList(AContext);
  Result := Result + ' FROM ' + TableSource(FFrom, AContext);
  for var Item in FJoins do
  begin
    if Item.Condition.IsEmpty then
      raise ETypedSqlError.CreateFmt('The join with table %s needs a condition.', [Item.Table.Name]);
    Result := Result + ' ' + Item.Keyword + ' ' + TableSource(Item.Table, AContext);
    Result := Result + ' ON ' + RenderCondition(Item.Condition, AContext);
  end;
  if not FFilter.IsEmpty then
    Result := Result + ' WHERE ' + RenderCondition(FFilter, AContext);
  for var I := 0 to High(FGroups) do
  begin
    if I = 0 then
      Result := Result + ' GROUP BY '
    else
      Result := Result + ', ';
    Result := Result + FGroups[I].RenderExpression(AContext);
  end;
  if not FHaving.IsEmpty then
    Result := Result + ' HAVING ' + RenderCondition(FHaving, AContext);
  for var I := 0 to High(FOrders) do
  begin
    if I = 0 then
      Result := Result + ' ORDER BY '
    else
      Result := Result + ', ';
    Result := Result + OrderText(FOrders[I], AContext);
  end;
  Result := Result + AContext.Dialect.PagingClause(FSkip, FTake);
end;

// --- changes -----------------------------------------------------------------

procedure TSqlAssignments.Add(const AField: TSqlField; const AValue: TSqlValue);
begin
  var Item: TItem;
  Item.Field := AField;
  Item.Value := AValue;
  Item.FromField := False;
  FItems := FItems + [Item];
end;

procedure TSqlAssignments.AddField(const AField, ASource: TSqlField);
begin
  var Item: TItem;
  Item.Field := AField;
  Item.Source := ASource;
  Item.FromField := True;
  FItems := FItems + [Item];
end;

function TSqlAssignments.Count: Integer;
begin
  Result := Length(FItems);
end;

function TSqlAssignments.Target(AIndex: Integer; const AContext: TSqlRenderContext; ANames: TList<string>): string;
begin
  var Field := FItems[AIndex].Field;
  var Name := Field.ColumnName;
  if Name = '' then
    raise ETypedSqlError.Create('Only a table column can be assigned, not a computed expression.');
  // also verifies that the column belongs to the table being changed
  Result := Field.RenderExpression(AContext);
  for var Used in ANames do
    if SameText(Used, Name) then
      raise ETypedSqlError.CreateFmt('Column %s is assigned twice.', [Name]);
  ANames.Add(Name);
  var Column: TSqlColumnInfo;
  if Field.TryColumnInfo(AContext, Column) and
    (Column.Computed or Column.KeyOverwritten or (Column.Identity and not AContext.Dialect.AllowsExplicitKeys)) then
    raise ETypedSqlError.CreateFmt('Column %s is assigned by the database: leave it out.', [Column.Name]);
end;

function TSqlAssignments.Source(AIndex: Integer; const AContext: TSqlRenderContext): string;
begin
  if not FItems[AIndex].FromField then
  begin
    // the target column decides the parameter type
    Exit(AContext.AddValueFor(FItems[AIndex].Value, FItems[AIndex].Field));
  end;
  if SqlRenderParam(FItems[AIndex].Source, FItems[AIndex].Field, True, AContext, Result) then
    Exit;
  AContext.AllowArithmetic := True;
  try
    Result := FItems[AIndex].Source.RenderExpression(AContext);
  finally
    AContext.AllowArithmetic := False;
  end;
end;

function FilterClause(const AFilter: TSqlCondition; AAllRows: Boolean; const AVerb: string;
  const AContext: TSqlRenderContext): string;
begin
  if not AAllRows and (AFilter.IsEmpty or AFilter.IsAlwaysTrue) then
    raise ETypedSqlError.CreateFmt('%s without Where: call .AllRows if you really mean every row', [AVerb]);
  if AFilter.IsEmpty then
    Exit('');
  Result := ' WHERE ' + RenderCondition(AFilter, AContext);
end;

/// A value given for a typed column; GUIDs are marked as such.
function TypedValue(const AValue: TValue): TSqlValue;
begin
  if AValue.TypeInfo = TypeInfo(TGUID) then
    Result := TSqlValue.OfGuid(AValue.AsType<TGUID>)
  else
    Result := TSqlValue.Of_(SqlTypedValue(AValue));
end;

/// An insert has no row: besides values, only expressions that read none (TSql.UtcNow, TSql.Param) fit.
procedure CheckInsertSource(const ATable: TSqlTable; const AColumn, ASource: TSqlField);
begin
  if not SqlIsRowless(ASource) then
    raise ETypedSqlError.CreateFmt('Insert into %s: column %s takes a value, a TSql.Param or TSql.UtcNow; an ' +
      'insert has no row to read another column or expression from.', [ATable.Name, AColumn.ColumnName]);
end;

constructor TSqlInsertBuilder.Create(const ATable: TSqlTable);
begin
  inherited Create;
  FTable := ATable;
end;

function TSqlInsertBuilder.Value(const AField: TSqlField; const AValue: Variant): IInsertValueMoreStep;
begin
  FValues.Add(AField, TSqlValue.Of_(AValue));
  Result := Self;
end;

function TSqlInsertBuilder.Value(const AField: TSqlField; const AValue: TGUID): IInsertValueMoreStep;
begin
  FValues.Add(AField, TSqlValue.OfGuid(AValue));
  Result := Self;
end;

function TSqlInsertBuilder.Value(const AField: TSqlField; const AValue: TBcd): IInsertValueMoreStep;
begin
  FValues.Add(AField, TSqlValue.Of_(VarFMTBcdCreate(AValue)));
  Result := Self;
end;

function TSqlInsertBuilder.ValueNull(const AField: TSqlColumnRef): IInsertValueMoreStep;
begin
  Result := Value(AField.Field, Null);
end;

function TSqlInsertBuilder.RenderText(const AContext: TSqlRenderContext): string;
begin
  if FValues.Count = 0 then
    raise ETypedSqlError.CreateFmt('Insert into %s has no values: call .Value at least once.', [FTable.Name]);
  AContext.QualifyColumns := False;
  AContext.RegisterTable(FTable);
  var Columns := '';
  var Names := TList<string>.Create;
  try
    for var I := 0 to FValues.Count - 1 do
    begin
      if I > 0 then
        Columns := Columns + ', ';
      Columns := Columns + FValues.Target(I, AContext, Names);
    end;
    if FKeyGenerator <> '' then
      for var Used in Names do
        if SameText(Used, FKeyName) then
          raise ETypedSqlError.CreateFmt('The key %s is given a value and also asked for: either leave it out ' +
            'to have the new key returned, or use Execute when you supply the key yourself.', [FKeyName]);
  finally
    Names.Free;
  end;
  var Sources := '';
  for var I := 0 to FValues.Count - 1 do
  begin
    if I > 0 then
      Sources := Sources + ', ';
    Sources := Sources + FValues.Source(I, AContext);
  end;
  if FKeyGenerator <> '' then
  begin
    // the key read beforehand goes in with the row: a number nobody else can have
    Columns := Columns + ', ' + FKeyColumn;
    var Placeholder := AContext.AddParam(TSqlValue.Of_(Int64(0)));
    FKeyParam := Copy(Placeholder, 2, MaxInt);
    Sources := Sources + ', ' + Placeholder;
  end;
  Result := 'INSERT INTO ' + AContext.TableText(FTable) + ' (' + Columns + ')';
  if FKeyGenerator <> '' then
    Result := Result + ' VALUES (' + Sources + ')'
  else if FKeyColumn <> '' then
    Result := AContext.Dialect.KeyReturningInsert(Result, ' VALUES (' + Sources + ')', FKeyColumn, FKeyType)
  else
    Result := Result + ' VALUES (' + Sources + ')';
end;

function TSqlInsertBuilder.BuildReturningKey(const ADialect: ISqlDialect;
  const AMetadata: ISqlMetadataSource): TSqlStatement;
begin
  // shared with the build below, so that the table is asked for once
  var Metadata := TStatementMetadata.Over(AMetadata);
  // SQLite returns the key through a separate query, see ISqlDialect.LastKeyQuery
  if (ADialect <> nil) and (ADialect.LastKeyQuery <> '') then
  begin
    // the follow-up query reports a rowid whether or not the table's key is one
    var Known: TSqlTableInfo;
    var Ignored: TSqlColumnInfo;
    if (Metadata <> nil) and Metadata.TryGetTable(FTable.Name, Known) and
      not Known.TryGetIdentity(Ignored) then
      raise ETypedSqlError.CreateFmt('Table %s has no identity column (INTEGER PRIMARY KEY), so no ' +
        'key can be returned: use Execute and supply the key yourself.', [FTable.Name]);
    Exit(Build(ADialect, Metadata));
  end;
  if ADialect = nil then
    Exit(Build(ADialect, Metadata));   // raises: there is no dialect
  var Info: TSqlTableInfo;
  if (Metadata = nil) or not Metadata.TryGetTable(FTable.Name, Info) then
    raise ETypedSqlError.CreateFmt('Returning the new key from %s needs metadata for the table, ' +
      'and none is available.', [FTable.Name]);
  var Key: TSqlColumnInfo;
  if not Info.TryGetIdentity(Key) then
    raise ETypedSqlError.CreateFmt('Table %s has no identity column, so no key can be returned: ' +
      'use Execute and supply the key yourself.', [FTable.Name]);
  if Key.KeyOverwritten then
    raise ETypedSqlError.CreateFmt('The trigger of table %s sets %s even when a value is given, so a new key ' +
      'cannot be fetched safely first. Change the trigger to IF (NEW.%s IS NULL) THEN NEW.%s = GEN_ID(...), ' +
      'or use Execute and supply the key yourself.', [FTable.Name, Key.Name, Key.Name, Key.Name]);
  FKeyType := ADialect.KeyTypeName(Key);
  FKeyColumn := ADialect.QuoteName(Key.Name);
  if Key.KeyGenerator <> '' then
  begin
    FKeyGenerator := Key.KeyGenerator;
    FKeyName := Key.Name;
  end;
  try
    Result := Build(ADialect, Metadata);
    if FKeyGenerator <> '' then
    begin
      Result.KeyQuery := ADialect.KeyGeneratorQuery(FKeyGenerator);
      Result.KeyParam := FKeyParam;
    end;
  finally
    FKeyColumn := '';
    FKeyGenerator := '';
    FKeyName := '';
    FKeyParam := '';
  end;
end;

function TSqlInsertBuilder.Value(const AColumn: TSqlColumn<Integer>; const AValue: Integer): IInsertValueMoreStep;
begin
  FValues.Add(AColumn.Field, TypedValue(TValue.From<Integer>(AValue)));
  Result := Self;
end;

function TSqlInsertBuilder.Value(const AColumn: TSqlColumn<Int64>; const AValue: Int64): IInsertValueMoreStep;
begin
  FValues.Add(AColumn.Field, TypedValue(TValue.From<Int64>(AValue)));
  Result := Self;
end;

function TSqlInsertBuilder.Value(const AColumn: TSqlColumn<string>; const AValue: string): IInsertValueMoreStep;
begin
  FValues.Add(AColumn.Field, TypedValue(TValue.From<string>(AValue)));
  Result := Self;
end;

function TSqlInsertBuilder.Value(const AColumn: TSqlColumn<Boolean>; const AValue: Boolean): IInsertValueMoreStep;
begin
  FValues.Add(AColumn.Field, TypedValue(TValue.From<Boolean>(AValue)));
  Result := Self;
end;

function TSqlInsertBuilder.Value(const AColumn: TSqlColumn<Double>; const AValue: Double): IInsertValueMoreStep;
begin
  FValues.Add(AColumn.Field, TypedValue(TValue.From<Double>(AValue)));
  Result := Self;
end;

function TSqlInsertBuilder.Value(const AColumn: TSqlColumn<Currency>; const AValue: Currency): IInsertValueMoreStep;
begin
  FValues.Add(AColumn.Field, TypedValue(TValue.From<Currency>(AValue)));
  Result := Self;
end;

function TSqlInsertBuilder.Value(const AColumn: TSqlColumn<TDateTime>; const AValue: TDateTime): IInsertValueMoreStep;
begin
  FValues.Add(AColumn.Field, TypedValue(TValue.From<TDateTime>(AValue)));
  Result := Self;
end;

function TSqlInsertBuilder.Value(const AColumn, ASource: TSqlColumn<TDateTime>): IInsertValueMoreStep;
begin
  CheckInsertSource(FTable, AColumn.Field, ASource.Field);
  FValues.AddField(AColumn.Field, ASource.Field);
  Result := Self;
end;

function TSqlInsertBuilder.Value(const AColumn, ASource: TSqlColumn<Integer>): IInsertValueMoreStep;
begin
  CheckInsertSource(FTable, AColumn.Field, ASource.Field);
  FValues.AddField(AColumn.Field, ASource.Field);
  Result := Self;
end;

function TSqlInsertBuilder.Value(const AColumn, ASource: TSqlColumn<Int64>): IInsertValueMoreStep;
begin
  CheckInsertSource(FTable, AColumn.Field, ASource.Field);
  FValues.AddField(AColumn.Field, ASource.Field);
  Result := Self;
end;

function TSqlInsertBuilder.Value(const AColumn, ASource: TSqlColumn<string>): IInsertValueMoreStep;
begin
  CheckInsertSource(FTable, AColumn.Field, ASource.Field);
  FValues.AddField(AColumn.Field, ASource.Field);
  Result := Self;
end;

function TSqlInsertBuilder.Value(const AColumn, ASource: TSqlColumn<Boolean>): IInsertValueMoreStep;
begin
  CheckInsertSource(FTable, AColumn.Field, ASource.Field);
  FValues.AddField(AColumn.Field, ASource.Field);
  Result := Self;
end;

function TSqlInsertBuilder.Value(const AColumn, ASource: TSqlColumn<Double>): IInsertValueMoreStep;
begin
  CheckInsertSource(FTable, AColumn.Field, ASource.Field);
  FValues.AddField(AColumn.Field, ASource.Field);
  Result := Self;
end;

function TSqlInsertBuilder.Value(const AColumn, ASource: TSqlColumn<Currency>): IInsertValueMoreStep;
begin
  CheckInsertSource(FTable, AColumn.Field, ASource.Field);
  FValues.AddField(AColumn.Field, ASource.Field);
  Result := Self;
end;

function TSqlInsertBuilder.Value(const AColumn, ASource: TSqlColumn<TDate>): IInsertValueMoreStep;
begin
  CheckInsertSource(FTable, AColumn.Field, ASource.Field);
  FValues.AddField(AColumn.Field, ASource.Field);
  Result := Self;
end;

function TSqlInsertBuilder.Value(const AColumn, ASource: TSqlColumn<TTime>): IInsertValueMoreStep;
begin
  CheckInsertSource(FTable, AColumn.Field, ASource.Field);
  FValues.AddField(AColumn.Field, ASource.Field);
  Result := Self;
end;

function TSqlInsertBuilder.Value(const AColumn, ASource: TSqlColumn<TGUID>): IInsertValueMoreStep;
begin
  CheckInsertSource(FTable, AColumn.Field, ASource.Field);
  FValues.AddField(AColumn.Field, ASource.Field);
  Result := Self;
end;

function TSqlInsertBuilder.Value(const AColumn: TSqlColumn<TDate>; const AValue: TDate): IInsertValueMoreStep;
begin
  FValues.Add(AColumn.Field, TypedValue(TValue.From<TDate>(AValue)));
  Result := Self;
end;

function TSqlInsertBuilder.Value(const AColumn: TSqlColumn<TTime>; const AValue: TTime): IInsertValueMoreStep;
begin
  FValues.Add(AColumn.Field, TypedValue(TValue.From<TTime>(AValue)));
  Result := Self;
end;

function TSqlInsertBuilder.Value(const AColumn: TSqlColumn<TGUID>; const AValue: TGUID): IInsertValueMoreStep;
begin
  FValues.Add(AColumn.Field, TypedValue(TValue.From<TGUID>(AValue)));
  Result := Self;
end;

function TSqlInsertBuilder.Value(const AColumn: TSqlColumn<TSqlDecimal>; const AValue: TSqlDecimal): IInsertValueMoreStep;
begin
  FValues.Add(AColumn.Field, TypedValue(TValue.From<TSqlDecimal>(AValue)));
  Result := Self;
end;

constructor TSqlUpdateBuilder.Create(const ATable: TSqlTable);
begin
  inherited Create;
  FTable := ATable;
end;

function TSqlUpdateBuilder.SetValue(const AField: TSqlField; const AValue: Variant): IUpdateSetMoreStep;
begin
  FValues.Add(AField, TSqlValue.Of_(AValue));
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AField, AValue: TSqlField): IUpdateSetMoreStep;
begin
  FValues.AddField(AField, AValue);
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AField: TSqlField; const AValue: TGUID): IUpdateSetMoreStep;
begin
  FValues.Add(AField, TSqlValue.OfGuid(AValue));
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AField: TSqlField; const AValue: TBcd): IUpdateSetMoreStep;
begin
  FValues.Add(AField, TSqlValue.Of_(VarFMTBcdCreate(AValue)));
  Result := Self;
end;

function TSqlUpdateBuilder.SetNull(const AField: TSqlColumnRef): IUpdateSetMoreStep;
begin
  Result := SetValue(AField.Field, Null);
end;

function TSqlUpdateBuilder.Where(const AFilter: TSqlCondition): IUpdateWhereStep;
begin
  FFilter := FFilter and AFilter;
  Result := Self;
end;

function TSqlUpdateBuilder.WhereIf(AApply: Boolean; const AFilter: TSqlCondition): IUpdateWhereStep;
begin
  if AApply then
    Result := Where(AFilter)
  else
    Result := Self;
end;

function TSqlUpdateBuilder.AllRows: ISqlStatement;
begin
  FAllRows := True;
  Result := Self;
end;

function TSqlUpdateBuilder.RenderText(const AContext: TSqlRenderContext): string;
begin
  if FValues.Count = 0 then
    raise ETypedSqlError.CreateFmt('Update of %s changes nothing: call .SetValue at least once.', [FTable.Name]);
  AContext.QualifyColumns := False;
  AContext.RegisterTable(FTable);
  AContext.SetDmlTarget(FTable);
  Result := 'UPDATE ' + AContext.TableText(FTable) + ' SET ';
  var Names := TList<string>.Create;
  try
    for var I := 0 to FValues.Count - 1 do
    begin
      if I > 0 then
        Result := Result + ', ';
      Result := Result + FValues.Target(I, AContext, Names) + ' = ';
      Result := Result + FValues.Source(I, AContext);
    end;
  finally
    Names.Free;
  end;
  Result := Result + FilterClause(FFilter, FAllRows, 'Update', AContext);
end;

function TSqlUpdateBuilder.SetValue(const AColumn: TSqlColumn<Integer>; const AValue: Integer): IUpdateSetMoreStep;
begin
  FValues.Add(AColumn.Field, TypedValue(TValue.From<Integer>(AValue)));
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn, ASource: TSqlColumn<Integer>): IUpdateSetMoreStep;
begin
  FValues.AddField(AColumn.Field, ASource.Field);
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn: TSqlColumn<Integer>; const ASource: TSqlField): IUpdateSetMoreStep;
begin
  FValues.AddField(AColumn.Field, ASource);
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn: TSqlColumn<Int64>; const AValue: Int64): IUpdateSetMoreStep;
begin
  FValues.Add(AColumn.Field, TypedValue(TValue.From<Int64>(AValue)));
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn, ASource: TSqlColumn<Int64>): IUpdateSetMoreStep;
begin
  FValues.AddField(AColumn.Field, ASource.Field);
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn: TSqlColumn<Int64>; const ASource: TSqlField): IUpdateSetMoreStep;
begin
  FValues.AddField(AColumn.Field, ASource);
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn: TSqlColumn<string>; const AValue: string): IUpdateSetMoreStep;
begin
  FValues.Add(AColumn.Field, TypedValue(TValue.From<string>(AValue)));
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn, ASource: TSqlColumn<string>): IUpdateSetMoreStep;
begin
  FValues.AddField(AColumn.Field, ASource.Field);
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn: TSqlColumn<string>; const ASource: TSqlField): IUpdateSetMoreStep;
begin
  FValues.AddField(AColumn.Field, ASource);
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn: TSqlColumn<Boolean>; const AValue: Boolean): IUpdateSetMoreStep;
begin
  FValues.Add(AColumn.Field, TypedValue(TValue.From<Boolean>(AValue)));
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn, ASource: TSqlColumn<Boolean>): IUpdateSetMoreStep;
begin
  FValues.AddField(AColumn.Field, ASource.Field);
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn: TSqlColumn<Boolean>; const ASource: TSqlField): IUpdateSetMoreStep;
begin
  FValues.AddField(AColumn.Field, ASource);
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn: TSqlColumn<Double>; const AValue: Double): IUpdateSetMoreStep;
begin
  FValues.Add(AColumn.Field, TypedValue(TValue.From<Double>(AValue)));
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn, ASource: TSqlColumn<Double>): IUpdateSetMoreStep;
begin
  FValues.AddField(AColumn.Field, ASource.Field);
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn: TSqlColumn<Double>; const ASource: TSqlField): IUpdateSetMoreStep;
begin
  FValues.AddField(AColumn.Field, ASource);
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn: TSqlColumn<Currency>; const AValue: Currency): IUpdateSetMoreStep;
begin
  FValues.Add(AColumn.Field, TypedValue(TValue.From<Currency>(AValue)));
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn, ASource: TSqlColumn<Currency>): IUpdateSetMoreStep;
begin
  FValues.AddField(AColumn.Field, ASource.Field);
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn: TSqlColumn<Currency>; const ASource: TSqlField): IUpdateSetMoreStep;
begin
  FValues.AddField(AColumn.Field, ASource);
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn: TSqlColumn<TDateTime>; const AValue: TDateTime): IUpdateSetMoreStep;
begin
  FValues.Add(AColumn.Field, TypedValue(TValue.From<TDateTime>(AValue)));
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn, ASource: TSqlColumn<TDateTime>): IUpdateSetMoreStep;
begin
  FValues.AddField(AColumn.Field, ASource.Field);
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn: TSqlColumn<TDateTime>; const ASource: TSqlField): IUpdateSetMoreStep;
begin
  FValues.AddField(AColumn.Field, ASource);
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn: TSqlColumn<TDate>; const AValue: TDate): IUpdateSetMoreStep;
begin
  FValues.Add(AColumn.Field, TypedValue(TValue.From<TDate>(AValue)));
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn, ASource: TSqlColumn<TDate>): IUpdateSetMoreStep;
begin
  FValues.AddField(AColumn.Field, ASource.Field);
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn: TSqlColumn<TDate>; const ASource: TSqlField): IUpdateSetMoreStep;
begin
  FValues.AddField(AColumn.Field, ASource);
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn: TSqlColumn<TTime>; const AValue: TTime): IUpdateSetMoreStep;
begin
  FValues.Add(AColumn.Field, TypedValue(TValue.From<TTime>(AValue)));
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn, ASource: TSqlColumn<TTime>): IUpdateSetMoreStep;
begin
  FValues.AddField(AColumn.Field, ASource.Field);
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn: TSqlColumn<TTime>; const ASource: TSqlField): IUpdateSetMoreStep;
begin
  FValues.AddField(AColumn.Field, ASource);
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn: TSqlColumn<TGUID>; const AValue: TGUID): IUpdateSetMoreStep;
begin
  FValues.Add(AColumn.Field, TypedValue(TValue.From<TGUID>(AValue)));
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn, ASource: TSqlColumn<TGUID>): IUpdateSetMoreStep;
begin
  FValues.AddField(AColumn.Field, ASource.Field);
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn: TSqlColumn<TGUID>; const ASource: TSqlField): IUpdateSetMoreStep;
begin
  FValues.AddField(AColumn.Field, ASource);
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn: TSqlColumn<TSqlDecimal>; const AValue: TSqlDecimal): IUpdateSetMoreStep;
begin
  FValues.Add(AColumn.Field, TypedValue(TValue.From<TSqlDecimal>(AValue)));
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn, ASource: TSqlColumn<TSqlDecimal>): IUpdateSetMoreStep;
begin
  FValues.AddField(AColumn.Field, ASource.Field);
  Result := Self;
end;

function TSqlUpdateBuilder.SetValue(const AColumn: TSqlColumn<TSqlDecimal>; const ASource: TSqlField): IUpdateSetMoreStep;
begin
  FValues.AddField(AColumn.Field, ASource);
  Result := Self;
end;

constructor TSqlDeleteBuilder.Create(const ATable: TSqlTable);
begin
  inherited Create;
  FTable := ATable;
end;

function TSqlDeleteBuilder.Where(const AFilter: TSqlCondition): IDeleteWhereMoreStep;
begin
  FFilter := FFilter and AFilter;
  Result := Self;
end;

function TSqlDeleteBuilder.WhereIf(AApply: Boolean; const AFilter: TSqlCondition): IDeleteWhereMoreStep;
begin
  if AApply then
    Result := Where(AFilter)
  else
    Result := Self;
end;

function TSqlDeleteBuilder.AllRows: ISqlStatement;
begin
  FAllRows := True;
  Result := Self;
end;

function TSqlDeleteBuilder.RenderText(const AContext: TSqlRenderContext): string;
begin
  AContext.QualifyColumns := False;
  AContext.RegisterTable(FTable);
  AContext.SetDmlTarget(FTable);
  Result := 'DELETE FROM ' + AContext.TableText(FTable) +
    FilterClause(FFilter, FAllRows, 'Delete', AContext);
end;

end.
