{*
 * TypedSql.Dialects
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * ISqlDialect, SqlServerDialect, SQLiteDialect — everything database-specific: quoting, paging, escaping, limits.
 *}

unit TypedSql.Dialects;

interface

uses
  System.SysUtils, Data.DB, TypedSql.Statement, TypedSql.Metadata;

type
  /// <summary>The supported databases.</summary>
  TSqlDialectKind = (sdSqlServer, sdSQLite, sdPostgreSQL, sdFirebird, sdInterBase);

  /// <summary>Database-specific rendering rules.</summary>
  ISqlDialect = interface
    ['{2F4A9D3C-8B17-4E6A-A0D2-5C7E1B9F3A48}']
    /// <summary>Which database this is.</summary>
    function Kind: TSqlDialectKind;
    /// <summary>Quotes an identifier, only when it needs it.</summary>
    function QuoteName(const AName: string): string;
    /// <summary>Quotes a table name that may contain a schema, part by part.</summary>
    function QuoteTableName(const AName: string): string;
    /// <summary>Text to place after SELECT; -1 means not set.</summary>
    function TopClause(ASkip, ATake: Integer): string;
    /// <summary>Text to place after ORDER BY; -1 means not set.</summary>
    function PagingClause(ASkip, ATake: Integer): string;
    /// <summary>Escapes a value used inside a LIKE pattern with ESCAPE '!'.</summary>
    function EscapeLike(const AValue: string): string;
    /// <summary>The most parameters one statement may have.</summary>
    function MaxParams: Integer;
    /// <summary>The most values one IN (...) list may hold; 0 means no limit of its own. A longer list
    /// is written as several lists joined by OR (AND when negated).</summary>
    function MaxInListItems: Integer;
    /// <summary>The longest name the database accepts, in the unit it counts; 0 means no limit that
    /// is checked. A longer name raises, naming the limit.</summary>
    function MaxNameLength: Integer;
    /// <summary>The expression for the database server's current date and time in UTC.</summary>
    function UtcNow: string;
    /// <summary>Query that returns the last inserted key; empty when the insert returns it itself.</summary>
    function LastKeyQuery: string;
    /// <summary>SQL type name of a key column, for dialects that return keys through a table variable.</summary>
    function KeyTypeName(const AColumn: TSqlColumnInfo): string;
    /// <summary>An insert that also returns the new key as a result named SqlKeyResult, put together from
    /// the parts AInsertInto ("INSERT INTO t (columns)") and AValues (" VALUES (...)") and the quoted
    /// key column; a dialect that returns the key by a separate query (LastKeyQuery) leaves the insert as it is.</summary>
    function KeyReturningInsert(const AInsertInto, AValues, AKeyColumn, AKeyType: string): string;
    /// <summary>The query that returns the next value of a key generator, for databases that fill a key
    /// from a generator and cannot return it from the insert; empty when the dialect does not need it.</summary>
    function KeyGeneratorQuery(const AGenerator: string): string;
    /// <summary>True when a program may supply the value of an identity column itself.</summary>
    function AllowsExplicitKeys: Boolean;
    /// <summary>A form of a change statement that returns its own row count as a result, for
    /// databases whose triggers would otherwise replace it; empty when not needed.</summary>
    function CountingStatement(const AText: string): string;
    /// <summary>Reads the metadata of a table; False when there is no such table.</summary>
    function TryReadTable(const ARunner: ISqlQueryRunner; const ATableName: string;
      out AInfo: TSqlTableInfo; out ACacheable: Boolean): Boolean;
    /// <summary>True when the connection has a private table of this name, which must be read
    /// from the connection instead of the shared cache.</summary>
    function IsConnectionLocal(const ARunner: ISqlQueryRunner; const ATableName: string): Boolean;
    /// <summary>The file the connection's main database is in; empty when it has none.</summary>
    function DatabaseFile(const ARunner: ISqlQueryRunner): string;
    /// <summary>The database the connection is in right now; empty when the dialect does not ask.</summary>
    function CurrentDatabase(const ARunner: ISqlQueryRunner): string;
    /// <summary>False when no version of the database can unpack a JSON list, so that a long IsIn list
    /// is always one parameter per value.</summary>
    function JsonListsExist: Boolean;
    /// <summary>True when the database can unpack a long IsIn list from one JSON parameter.</summary>
    function SupportsJsonLists(const ARunner: ISqlQueryRunner): Boolean;
    /// <summary>True when the database keeps a decimal as a floating point number, so that a decimal
    /// without a column to say otherwise is bound as one.</summary>
    function StoresDecimalsAsFloat: Boolean;
    /// <summary>True when only the database itself can say whether it unpacks a JSON list, so that
    /// SupportsJsonLists must be asked and its answer cached; False when every version can.</summary>
    function JsonListsNeedProbe: Boolean;
    /// <summary>The most values written into one JSON parameter of a long IsIn list; 0 means all of them.</summary>
    function JsonListBlock: Integer;
    /// <summary>The query that reads the values of the JSON parameter AParamName back as rows, in a
    /// column of type AListType where the database wants one.</summary>
    function JsonListSource(const AParamName, AListType: string): string;
    /// <summary>The type the values of a long IsIn list are read back as: the column's, or without a
    /// column (DataType ftUnknown) one that holds every value; False when the list cannot be sent as JSON.</summary>
    function TryJsonListType(const AParams: TArray<TSqlParam>; const AColumn: TSqlColumnInfo;
      out AType: string): Boolean;
    /// <summary>True when a time of day can be carried in a JSON list.</summary>
    function JsonCarriesTime: Boolean;
    /// <summary>True when a GUID can be carried in a JSON list.</summary>
    function JsonCarriesGuid: Boolean;
    /// <summary>The text of a date and time inside a JSON list, in the form the database reads back.</summary>
    function JsonDateTime(const AMoment: TDateTime): string;
    /// <summary>True when the database tells names apart by case, so that a table is rendered with the
    /// casing the database reports (when it is known) and not the one the record declares.</summary>
    function NamesAreCaseSensitive: Boolean;
  end;

const
  /// <summary>Name of the result column that holds a returned key on SQL Server.</summary>
  SqlKeyResult = 'TypedSqlKey';
  /// <summary>Name of the result column that holds a statement's row count.</summary>
  SqlRowsResult = 'TypedSqlRows';

/// <summary>Column metadata from a row of SQL Server's catalog; AMaxLength is in bytes.</summary>
function SqlServerColumnInfo(const AName, ATypeName: string; AMaxLength, APrecision, AScale: Integer): TSqlColumnInfo;
/// <summary>Column metadata for a type as declared in an SQLite table.</summary>
function SQLiteColumnInfo(const AName, ADeclaredType: string): TSqlColumnInfo;
/// <summary>Column metadata for a PostgreSQL column: ATypeName is the catalog's name of the base type
/// (int4, varchar, ...) and ATypeMod its modifier (the length plus 4, the precision and scale of a
/// numeric, the decimals of a time), -1 when it has none.</summary>
function PostgreSqlColumnInfo(const AName, ATypeName: string; ATypeMod: Integer): TSqlColumnInfo;
/// <summary>Column metadata for a Firebird column, from the catalog's field type code (RDB$FIELD_TYPE),
/// sub-type, scale (zero or negative), length in bytes, precision, and length in characters.</summary>
function FirebirdColumnInfo(const AName: string; AType, ASubType, AScale, ALength, APrecision,
  ACharLength: Integer): TSqlColumnInfo;
/// <summary>Column metadata for an InterBase column, from the same catalog fields as FirebirdColumnInfo.
/// BOOLEAN is code 17, and a 64-bit integer is NUMERIC(18,0) (there is no BIGINT).</summary>
function InterBaseColumnInfo(const AName: string; AType, ASubType, AScale, ALength, APrecision,
  ACharLength: Integer): TSqlColumnInfo;
/// <summary>Reads the source of a BEFORE INSERT trigger: True when it assigns the generator's next value
/// to NEW.AColumn, with the generator's name; AGuarded tells whether it does so only when the column
/// is NULL (so that a given value is kept).</summary>
function InterBaseTriggerKey(const ASource, AColumn: string; out AGenerator: string; out AGuarded: Boolean): Boolean;
type
  /// <summary>Metadata of one connection, as adapters use it: private tables are read from the
  /// connection, everything else is shared through the cache.</summary>
  TSqlConnectionMetadata = class(TInterfacedObject, ISqlMetadataSource, ISqlListSupport)
  private
    FDialect: ISqlDialect;
    FRunner: ISqlQueryRunner;
    FKeyOf: TFunc<string>;
    FShared: ISqlMetadataSource;
    FLoader: TSqlTableLoader;
  public
    /// <summary>AKeyOf supplies the cache key; it is asked on first use.</summary>
    constructor Create(const ADialect: ISqlDialect; const ARunner: ISqlQueryRunner; const AKeyOf: TFunc<string>);
    /// <summary>Looks a table up, loading it on first use.</summary>
    function TryGetTable(const ATableName: string; out AInfo: TSqlTableInfo): Boolean;
    /// <summary>Whether the database can unpack a long IsIn list; asked once per database.</summary>
    function SupportsJsonLists: Boolean;
  end;

// The functions below are named after each product's own spelling (SQLite, PostgreSQL). The first three take no
// argument because one set of rules covers every version they support; Firebird and InterBase take the server's major
// version because their limits and features differ by version. The adapters pick the right dialect from the
// connection (TSqlFireDAC.Dialect, TSqlADO.Dialect); call these only to render a statement without a connection.

/// <summary>The SQL Server 2016+ dialect. One set of rules covers every supported version.</summary>
function SqlServerDialect: ISqlDialect;
/// <summary>The SQLite dialect. One set of rules covers every supported version.</summary>
function SQLiteDialect: ISqlDialect;
/// <summary>The PostgreSQL dialect. One set of rules covers every supported version.</summary>
function PostgreSQLDialect: ISqlDialect;
/// <summary>The Firebird dialect for a major version: 3, 4 or 5. A newer version is treated as 5;
/// an older one raises. The versions differ in name length, list length and the server's UTC time.</summary>
function FirebirdDialect(AMajorVersion: Integer): ISqlDialect;

/// <summary>The InterBase dialect for a major version: 14 (InterBase 2020) or 15. A newer version is treated as 15;
/// an older one is refused.</summary>
function InterBaseDialect(AMajorVersion: Integer): ISqlDialect;

implementation

uses
  System.Generics.Collections, System.Generics.Defaults, System.StrUtils, TypedSql.ListTypes;

const
  // T-SQL and SQLite keywords; a name in this list is always bracketed
  ReservedWords =
    ' abort action add after all alter always analyze and any as asc attach authorization autoincrement' +
    ' backup before begin between break browse bulk by cascade case cast check checkpoint close clustered' +
    ' coalesce collate column commit compute conflict constraint contains containstable continue convert' +
    ' create cross current current_date current_time current_timestamp current_user cursor database date' +
    ' dbcc deallocate declare default deferrable deferred delete deny desc detach disk distinct distributed' +
    ' do double drop dump each else end errlvl escape except exclude exclusive exec execute exists exit' +
    ' explain external fail fetch file fillfactor filter first following for foreign freetext freetexttable' +
    ' from full function generated glob goto grant group groups having holdlock identity identity_insert' +
    ' identitycol if ignore immediate in index indexed initially inner insert instead intersect into is' +
    ' isnull join key kill last left like limit lineno load match materialized merge national natural' +
    ' no nocheck nonclustered not nothing notnull null nullif nulls of off offset offsets on open' +
    ' opendatasource openquery openrowset openxml option or order others outer over partition percent' +
    ' pivot plan pragma preceding precision primary print proc procedure public query raise raiserror' +
    ' range read readtext reconfigure recursive references regexp reindex release rename replace' +
    ' replication restore restrict return returning revert revoke right rollback row rowcount rowguidcol' +
    ' rows rule save savepoint schema securityaudit select semantickeyphrasetable' +
    ' semanticsimilaritydetailstable semanticsimilaritytable session_user set setuser shutdown some' +
    ' statistics system_user table tablesample temp temporary textsize then ties time to top tran' +
    ' transaction trigger truncate try_convert tsequal type unbounded union unique unpivot update' +
    ' updatetext use user using vacuum values varying view virtual waitfor when where while window with' +
    ' within without writetext ';

type
  TSqlDialectBase = class(TInterfacedObject, ISqlDialect)
  public
    function Kind: TSqlDialectKind; virtual; abstract;
    function QuoteName(const AName: string): string; virtual;
    function QuoteTableName(const AName: string): string;
    function TopClause(ASkip, ATake: Integer): string; virtual;
    function PagingClause(ASkip, ATake: Integer): string; virtual; abstract;
    function EscapeLike(const AValue: string): string; virtual;
    function MaxParams: Integer; virtual; abstract;
    function MaxInListItems: Integer; virtual;
    function MaxNameLength: Integer; virtual;
    function UtcNow: string; virtual; abstract;
    function LastKeyQuery: string; virtual;
    function KeyTypeName(const AColumn: TSqlColumnInfo): string; virtual;
    function KeyReturningInsert(const AInsertInto, AValues, AKeyColumn, AKeyType: string): string; virtual;
    function KeyGeneratorQuery(const AGenerator: string): string; virtual;
    function AllowsExplicitKeys: Boolean; virtual;
    function CountingStatement(const AText: string): string; virtual;
    function TryReadTable(const ARunner: ISqlQueryRunner; const ATableName: string;
      out AInfo: TSqlTableInfo; out ACacheable: Boolean): Boolean; virtual;
    function IsConnectionLocal(const ARunner: ISqlQueryRunner; const ATableName: string): Boolean; virtual;
    function DatabaseFile(const ARunner: ISqlQueryRunner): string; virtual;
    function CurrentDatabase(const ARunner: ISqlQueryRunner): string; virtual;
    function JsonListsExist: Boolean; virtual;
    function SupportsJsonLists(const ARunner: ISqlQueryRunner): Boolean; virtual;
    function StoresDecimalsAsFloat: Boolean; virtual;
    function JsonListsNeedProbe: Boolean; virtual;
    function JsonListBlock: Integer; virtual;
    function JsonListSource(const AParamName, AListType: string): string; virtual; abstract;
    function TryJsonListType(const AParams: TArray<TSqlParam>; const AColumn: TSqlColumnInfo;
      out AType: string): Boolean; virtual; abstract;
    function JsonCarriesTime: Boolean; virtual;
    function JsonCarriesGuid: Boolean; virtual;
    function JsonDateTime(const AMoment: TDateTime): string; virtual; abstract;
    function NamesAreCaseSensitive: Boolean; virtual;
  end;

  TSqlServerDialectImpl = class(TSqlDialectBase)
  public
    function Kind: TSqlDialectKind; override;
    function TopClause(ASkip, ATake: Integer): string; override;
    function PagingClause(ASkip, ATake: Integer): string; override;
    function EscapeLike(const AValue: string): string; override;
    function MaxParams: Integer; override;
    function UtcNow: string; override;
    function KeyTypeName(const AColumn: TSqlColumnInfo): string; override;
    function KeyReturningInsert(const AInsertInto, AValues, AKeyColumn, AKeyType: string): string; override;
    function TryReadTable(const ARunner: ISqlQueryRunner; const ATableName: string;
      out AInfo: TSqlTableInfo; out ACacheable: Boolean): Boolean; override;
    function IsConnectionLocal(const ARunner: ISqlQueryRunner; const ATableName: string): Boolean; override;
    function CountingStatement(const AText: string): string; override;
    function CurrentDatabase(const ARunner: ISqlQueryRunner): string; override;
    function SupportsJsonLists(const ARunner: ISqlQueryRunner): Boolean; override;
    function JsonListsNeedProbe: Boolean; override;
    function JsonListSource(const AParamName, AListType: string): string; override;
    function TryJsonListType(const AParams: TArray<TSqlParam>; const AColumn: TSqlColumnInfo;
      out AType: string): Boolean; override;
    function JsonCarriesTime: Boolean; override;
    function JsonCarriesGuid: Boolean; override;
    function JsonDateTime(const AMoment: TDateTime): string; override;
  end;

  TSQLiteDialectImpl = class(TSqlDialectBase)
  public
    function Kind: TSqlDialectKind; override;
    function QuoteName(const AName: string): string; override;
    function PagingClause(ASkip, ATake: Integer): string; override;
    function MaxParams: Integer; override;
    function UtcNow: string; override;
    function LastKeyQuery: string; override;
    function TryReadTable(const ARunner: ISqlQueryRunner; const ATableName: string;
      out AInfo: TSqlTableInfo; out ACacheable: Boolean): Boolean; override;
    function IsConnectionLocal(const ARunner: ISqlQueryRunner; const ATableName: string): Boolean; override;
    function DatabaseFile(const ARunner: ISqlQueryRunner): string; override;
    function AllowsExplicitKeys: Boolean; override;
    function StoresDecimalsAsFloat: Boolean; override;
    function JsonListBlock: Integer; override;
    function JsonListSource(const AParamName, AListType: string): string; override;
    function TryJsonListType(const AParams: TArray<TSqlParam>; const AColumn: TSqlColumnInfo;
      out AType: string): Boolean; override;
    function JsonDateTime(const AMoment: TDateTime): string; override;
  end;

  TPostgreSQLDialectImpl = class(TSqlDialectBase)
  public
    function Kind: TSqlDialectKind; override;
    function QuoteName(const AName: string): string; override;
    function PagingClause(ASkip, ATake: Integer): string; override;
    function MaxParams: Integer; override;
    function UtcNow: string; override;
    function KeyReturningInsert(const AInsertInto, AValues, AKeyColumn, AKeyType: string): string; override;
    function NamesAreCaseSensitive: Boolean; override;
    function JsonCarriesTime: Boolean; override;
    function JsonCarriesGuid: Boolean; override;
    function JsonListSource(const AParamName, AListType: string): string; override;
    function TryJsonListType(const AParams: TArray<TSqlParam>; const AColumn: TSqlColumnInfo;
      out AType: string): Boolean; override;
    function JsonDateTime(const AMoment: TDateTime): string; override;
    function TryReadTable(const ARunner: ISqlQueryRunner; const ATableName: string;
      out AInfo: TSqlTableInfo; out ACacheable: Boolean): Boolean; override;
  end;

var
  // The reserved words as a set, filled once when the program starts and only read afterwards.
  GReservedSet: TDictionary<string, Boolean>;

function IsReservedWord(const AName: string): Boolean;
begin
  Result := GReservedSet.ContainsKey(AName);
end;

function NeedsQuoting(const AName: string): Boolean;
begin
  if (AName = '') or not CharInSet(AName[1], ['A'..'Z', 'a'..'z', '_']) then
    Exit(True);
  for var Ch in AName do
    if not CharInSet(Ch, ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
      Exit(True);
  Result := IsReservedWord(AName);
end;

function TSqlDialectBase.QuoteName(const AName: string): string;
begin
  if NeedsQuoting(AName) then
    Result := '[' + StringReplace(AName, ']', ']]', [rfReplaceAll]) + ']'
  else
    Result := AName;
end;

function TSqlDialectBase.QuoteTableName(const AName: string): string;
begin
  var Parts := AName.Split(['.']);
  for var I := 0 to High(Parts) do
    Parts[I] := QuoteName(Parts[I]);
  Result := string.Join('.', Parts);
end;

function TSqlDialectBase.TopClause(ASkip, ATake: Integer): string;
begin
  Result := '';
end;

function TSqlDialectBase.EscapeLike(const AValue: string): string;
begin
  Result := StringReplace(AValue, '!', '!!', [rfReplaceAll]);
  Result := StringReplace(Result, '%', '!%', [rfReplaceAll]);
  Result := StringReplace(Result, '_', '!_', [rfReplaceAll]);
end;

function TSqlServerDialectImpl.UtcNow: string;
begin
  Result := 'SYSUTCDATETIME()';
end;

function TSQLiteDialectImpl.UtcNow: string;
begin
  // the text form in which date-time values are stored, so that they compare
  Result := 'strftime(''%Y-%m-%d %H:%M:%f'',''now'')';
end;

function TSqlDialectBase.LastKeyQuery: string;
begin
  Result := '';
end;

function TSqlDialectBase.KeyTypeName(const AColumn: TSqlColumnInfo): string;
begin
  Result := '';
end;

function TSqlDialectBase.KeyReturningInsert(const AInsertInto, AValues, AKeyColumn, AKeyType: string): string;
begin
  Result := AInsertInto + AValues;
end;

function TSqlDialectBase.KeyGeneratorQuery(const AGenerator: string): string;
begin
  Result := '';
end;

function TSqlDialectBase.AllowsExplicitKeys: Boolean;
begin
  Result := False;
end;

function TSqlDialectBase.TryReadTable(const ARunner: ISqlQueryRunner; const ATableName: string;
  out AInfo: TSqlTableInfo; out ACacheable: Boolean): Boolean;
begin
  raise ETypedSqlError.Create('This database has no metadata reader.');
end;

function TSqlDialectBase.NamesAreCaseSensitive: Boolean;
begin
  Result := False;
end;

function TSqlDialectBase.StoresDecimalsAsFloat: Boolean;
begin
  Result := False;
end;

function TSqlDialectBase.MaxInListItems: Integer;
begin
  Result := 0;
end;

function TSqlDialectBase.MaxNameLength: Integer;
begin
  Result := 0;
end;

function TSqlDialectBase.JsonListsExist: Boolean;
begin
  Result := True;
end;

function TSqlDialectBase.JsonListsNeedProbe: Boolean;
begin
  Result := False;
end;

function TSqlDialectBase.JsonListBlock: Integer;
begin
  Result := 0;
end;

function TSqlDialectBase.JsonCarriesTime: Boolean;
begin
  Result := False;
end;

function TSqlDialectBase.JsonCarriesGuid: Boolean;
begin
  Result := False;
end;

function TSqlDialectBase.SupportsJsonLists(const ARunner: ISqlQueryRunner): Boolean;
begin
  Result := True;
end;

function TSqlDialectBase.IsConnectionLocal(const ARunner: ISqlQueryRunner; const ATableName: string): Boolean;
begin
  Result := False;
end;

function TSqlDialectBase.DatabaseFile(const ARunner: ISqlQueryRunner): string;
begin
  Result := '';
end;

/// The first column of the query's first row; False when there is no row. Asked directly where
/// the runner can, because these questions are asked for every statement.
function FirstValue(const ARunner: ISqlQueryRunner; const ASql: string; const AParams: array of Variant;
  out AValue: string): Boolean;
begin
  var Direct: ISqlDirectQueryRunner;
  if Supports(ARunner, ISqlDirectQueryRunner, Direct) and Direct.TryFirstValue(ASql, AParams, Result, AValue) then
    Exit;
  AValue := '';
  var Found := ARunner.OpenQuery(ASql, AParams);
  try
    Result := not Found.IsEmpty;
    if Result then
      AValue := Found.Fields[0].AsString;
  finally
    Found.Free;
  end;
end;

function TSqlServerDialectImpl.SupportsJsonLists(const ARunner: ISqlQueryRunner): Boolean;
begin
  // OPENJSON depends on the database's compatibility level, not only on the server's version
  var Level: string;
  Result := FirstValue(ARunner, 'SELECT compatibility_level FROM sys.databases WHERE database_id = DB_ID()',
    [], Level) and (StrToIntDef(Level, 0) >= 130);
end;

function TSQLiteDialectImpl.DatabaseFile(const ARunner: ISqlQueryRunner): string;
begin
  FirstValue(ARunner, 'SELECT file FROM pragma_database_list WHERE name = ''main''', [], Result);
end;

function TSQLiteDialectImpl.IsConnectionLocal(const ARunner: ISqlQueryRunner; const ATableName: string): Boolean;
begin
  var Ignored: string;
  Result := FirstValue(ARunner, 'SELECT 1 FROM sqlite_temp_master WHERE name = :p1 COLLATE NOCASE ' +
    'AND type IN (''table'', ''view'')', [ATableName], Ignored);
end;

function TSQLiteDialectImpl.TryReadTable(const ARunner: ISqlQueryRunner; const ATableName: string;
  out AInfo: TSqlTableInfo; out ACacheable: Boolean): Boolean;
begin
  AInfo := Default(TSqlTableInfo);
  ACacheable := False;
  var Schema := '';
  var Name := ATableName;
  var Dot := Pos('.', Name);
  if Dot > 0 then
  begin
    Schema := Copy(Name, 1, Dot - 1);
    Name := Copy(Name, Dot + 1, MaxInt);
  end;

  // which schema the name resolves to, its declared casing and whether it has a rowid
  var WithoutRowId := False;
  var List := ARunner.OpenQuery('SELECT schema, name, wr FROM pragma_table_list WHERE name = :p1 ' +
    'COLLATE NOCASE ORDER BY schema <> ''temp'', schema <> ''main''', [Name]);
  try
    while not List.Eof and (Schema <> '') and not SameText(List.Fields[0].AsString, Schema) do
      List.Next;
    if List.Eof then
      Exit(False);
    // only the main schema is the same for every connection to this database
    ACacheable := SameText(List.Fields[0].AsString, 'main');
    if Schema = '' then
      Schema := List.Fields[0].AsString;
    AInfo.Name := List.Fields[1].AsString;
    WithoutRowId := List.Fields[2].AsInteger <> 0;
  finally
    List.Free;
  end;

  var KeyColumns := 0;
  var IntegerKey := -1;
  var Columns := ARunner.OpenQuery('SELECT name, type, "notnull", pk, hidden FROM ' +
    'pragma_table_xinfo(:p1, :p2)', [Name, Schema]);
  try
    while not Columns.Eof do
    begin
      var Column := SQLiteColumnInfo(Columns.Fields[0].AsString, Columns.Fields[1].AsString);
      Column.Nullable := Columns.Fields[2].AsInteger = 0;
      Column.Computed := Columns.Fields[4].AsInteger >= 2;
      if Columns.Fields[3].AsInteger > 0 then
      begin
        Inc(KeyColumns);
        // only exactly INTEGER makes the column an alias of the rowid
        if SameText(Trim(Columns.Fields[1].AsString), 'INTEGER') then
          IntegerKey := Length(AInfo.Columns);
      end;
      AInfo.Columns := AInfo.Columns + [Column];
      Columns.Next;
    end;
  finally
    Columns.Free;
  end;
  if (KeyColumns = 1) and (IntegerKey >= 0) and not WithoutRowId then
  begin
    // a key that is the rowid needs no index; "INTEGER PRIMARY KEY DESC", for one, gets its own
    var Index := ARunner.OpenQuery('SELECT 1 FROM pragma_index_list(:p1, :p2) WHERE origin = ''pk''',
      [Name, Schema]);
    try
      AInfo.Columns[IntegerKey].Identity := Index.IsEmpty;
    finally
      Index.Free;
    end;
  end;
  Result := Length(AInfo.Columns) > 0;
end;

function TSQLiteDialectImpl.AllowsExplicitKeys: Boolean;
begin
  Result := True;
end;

function TSqlServerDialectImpl.Kind: TSqlDialectKind;
begin
  Result := sdSqlServer;
end;

function TSqlServerDialectImpl.JsonListsNeedProbe: Boolean;
begin
  // OPENJSON needs compatibility level 130, which a database restored from an older server may not have
  Result := True;
end;

function TSqlServerDialectImpl.JsonListSource(const AParamName, AListType: string): string;
begin
  Result := 'SELECT v FROM OPENJSON(:' + AParamName + ') WITH (v ' + AListType + ' ''$'')';
end;

function TSqlServerDialectImpl.TryJsonListType(const AParams: TArray<TSqlParam>; const AColumn: TSqlColumnInfo;
  out AType: string): Boolean;
begin
  Result := TrySqlServerListType(AParams, AColumn, AType);
end;

function TSqlServerDialectImpl.JsonCarriesTime: Boolean;
begin
  Result := True;
end;

function TSqlServerDialectImpl.JsonCarriesGuid: Boolean;
begin
  Result := True;
end;

function TSqlServerDialectImpl.JsonDateTime(const AMoment: TDateTime): string;
begin
  Result := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss.zzz', AMoment, TFormatSettings.Invariant);
end;

function TSqlServerDialectImpl.TopClause(ASkip, ATake: Integer): string;
begin
  if (ASkip < 0) and (ATake >= 0) then
    Result := Format('TOP (%d) ', [ATake])
  else
    Result := '';
end;

function TSqlServerDialectImpl.PagingClause(ASkip, ATake: Integer): string;
begin
  if ASkip < 0 then
    Exit('');
  Result := Format(' OFFSET %d ROWS', [ASkip]);
  if ATake >= 0 then
    Result := Result + Format(' FETCH NEXT %d ROWS ONLY', [ATake]);
end;

function TSqlServerDialectImpl.EscapeLike(const AValue: string): string;
begin
  Result := StringReplace(inherited EscapeLike(AValue), '[', '![', [rfReplaceAll]);
end;

function TSqlServerDialectImpl.MaxParams: Integer;
begin
  // 2100, less the two that sp_executesql uses itself
  Result := 2098;
end;

function TSqlServerDialectImpl.KeyReturningInsert(const AInsertInto, AValues, AKeyColumn, AKeyType: string): string;
begin
  // the key goes through a table variable, so that a trigger on the table does not get in the way
  Result := 'SET NOCOUNT ON; DECLARE @k TABLE (KeyValue ' + AKeyType + '); ' + AInsertInto +
    ' OUTPUT INSERTED.' + AKeyColumn + ' INTO @k' + AValues + '; SELECT KeyValue AS ' + SqlKeyResult + ' FROM @k';
end;

function TSqlServerDialectImpl.KeyTypeName(const AColumn: TSqlColumnInfo): string;
begin
  case AColumn.DataType of
    ftByte:
      Exit('tinyint');
    ftSmallint:
      Exit('smallint');
    ftInteger, ftAutoInc:
      Exit('int');
    ftLargeint:
      Exit('bigint');
    ftBCD, ftFMTBcd:
      if AColumn.Scale = 0 then
        Exit(Format('decimal(%d,0)', [AColumn.Precision]));
  end;
  raise ETypedSqlError.CreateFmt('Column %s cannot be returned as a key: only integer and ' +
    'decimal(p,0) identity columns are supported.', [AColumn.Name]);
end;

function TSQLiteDialectImpl.Kind: TSqlDialectKind;
begin
  Result := sdSQLite;
end;

function TSQLiteDialectImpl.StoresDecimalsAsFloat: Boolean;
begin
  Result := True;
end;

function TSQLiteDialectImpl.JsonListBlock: Integer;
begin
  // json_each slows down quadratically with the length of one array
  Result := 1000;
end;

function TSQLiteDialectImpl.JsonListSource(const AParamName, AListType: string): string;
begin
  Result := 'SELECT value FROM json_each(:' + AParamName + ')';
end;

function TSQLiteDialectImpl.TryJsonListType(const AParams: TArray<TSqlParam>; const AColumn: TSqlColumnInfo;
  out AType: string): Boolean;
begin
  // json_each needs no type, but the check that every value fits one decides whether the list is sent
  // as JSON at all, and it must stay the same
  Result := TrySqlServerListType(AParams, AColumn, AType);
end;

function TSQLiteDialectImpl.JsonDateTime(const AMoment: TDateTime): string;
begin
  // SQLite compares text: the form FireDAC writes, with midnight as the date alone
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', AMoment, TFormatSettings.Invariant);
  if Result.EndsWith(' 00:00:00.000') then
    Result := Copy(Result, 1, 10);
end;

function TSQLiteDialectImpl.QuoteName(const AName: string): string;
begin
  if Pos(']', AName) > 0 then
    raise ETypedSqlError.CreateFmt('SQLite cannot quote the name %s: remove the ] character.', [AName]);
  Result := inherited QuoteName(AName);
end;

function TSQLiteDialectImpl.PagingClause(ASkip, ATake: Integer): string;
begin
  if ASkip >= 0 then
  begin
    // LIMIT -1 means no limit
    Result := Format(' LIMIT %d OFFSET %d', [ATake, ASkip]);
  end
  else if ATake >= 0 then
    Result := Format(' LIMIT %d', [ATake])
  else
    Result := '';
end;

function TSQLiteDialectImpl.MaxParams: Integer;
begin
  Result := 999;
end;

function TSQLiteDialectImpl.LastKeyQuery: string;
begin
  Result := 'SELECT last_insert_rowid()';
end;

function SqlServerColumnInfo(const AName, ATypeName: string; AMaxLength, APrecision, AScale: Integer): TSqlColumnInfo;
begin
  var Column := Default(TSqlColumnInfo);
  Column.Name := AName;
  var Kind := LowerCase(ATypeName);

  // max_length is in bytes and -1 for (max)
  var Characters := AMaxLength;
  if Characters < 0 then
    Characters := 0;

  if Kind = 'varchar' then
  begin
    Column.DataType := ftString;
    Column.Size := Characters;
  end
  else if Kind = 'nvarchar' then
  begin
    Column.DataType := ftWideString;
    Column.Size := Characters div 2;
  end
  else if Kind = 'char' then
  begin
    Column.DataType := ftFixedChar;
    Column.Size := Characters;
  end
  else if Kind = 'nchar' then
  begin
    Column.DataType := ftFixedWideChar;
    Column.Size := Characters div 2;
  end
  else if Kind = 'text' then
    Column.DataType := ftMemo
  else if Kind = 'ntext' then
    Column.DataType := ftWideMemo
  else if Kind = 'tinyint' then
    Column.DataType := ftByte
  else if Kind = 'smallint' then
    Column.DataType := ftSmallint
  else if Kind = 'int' then
    Column.DataType := ftInteger
  else if Kind = 'bigint' then
    Column.DataType := ftLargeint
  else if Kind = 'bit' then
    Column.DataType := ftBoolean
  else if (Kind = 'decimal') or (Kind = 'numeric') then
  begin
    Column.DataType := ftFMTBcd;
    Column.Precision := APrecision;
    Column.Scale := AScale;
  end
  else if (Kind = 'money') or (Kind = 'smallmoney') then
  begin
    Column.DataType := ftBCD;
    Column.Precision := APrecision;
    Column.Scale := AScale;
  end
  else if Kind = 'real' then
    Column.DataType := ftSingle    // a double parameter would not equal the stored value
  else if Kind = 'float' then
    Column.DataType := ftFloat
  else if Kind = 'date' then
    Column.DataType := ftDate
  else if Kind = 'time' then
    Column.DataType := ftTime
  else if Kind = 'datetime2' then
  begin
    Column.DataType := ftDateTime;
    // storing rounds the server's 7 decimals, often upwards
    if AScale < 7 then
      Column.ClockCastType := Format('datetime2(%d)', [AScale]);
  end
  else if (Kind = 'datetime') or (Kind = 'smalldatetime') then
  begin
    Column.DataType := ftDateTime;
    Column.ClockCastType := Kind;
    // a more precise parameter would not equal the stored, rounded value
    if Kind = 'datetime' then
      Column.CastType := Kind
    else
      // casting to smalldatetime would round the value to a minute before comparing
      Column.CastType := 'datetime2(7)';
  end
  else if Kind = 'uniqueidentifier' then
    Column.DataType := ftGuid
  else if (Kind = 'binary') or (Kind = 'varbinary') or (Kind = 'image') then
    Column.DataType := ftBlob
  else if Kind = 'timestamp' then
  begin
    Column.DataType := ftBlob;
    Column.Computed := True;    // rowversion: the server assigns it
  end
  else
    Column.DataType := ftUnknown;
  Result := Column;
end;

function TSqlDialectBase.CurrentDatabase(const ARunner: ISqlQueryRunner): string;
begin
  Result := '';
end;

function TSqlServerDialectImpl.CurrentDatabase(const ARunner: ISqlQueryRunner): string;
begin
  var Found := ARunner.OpenQuery('SELECT DB_NAME()', []);
  try
    Result := Found.Fields[0].AsString;
  finally
    Found.Free;
  end;
end;

function TSqlDialectBase.CountingStatement(const AText: string): string;
begin
  Result := '';
end;

function TSqlServerDialectImpl.CountingStatement(const AText: string): string;
begin
  // @@ROWCOUNT right after the statement is its own count; the session's NOCOUNT is put back
  // the CATCH restores the setting too: a failing batch would otherwise leave it on
  Result := 'DECLARE @quiet int = @@OPTIONS & 512; SET NOCOUNT ON; BEGIN TRY ' + AText +
    '; DECLARE @rows int = @@ROWCOUNT; IF @quiet = 0 SET NOCOUNT OFF; SELECT @rows AS ' + SqlRowsResult +
    '; END TRY BEGIN CATCH IF @quiet = 0 SET NOCOUNT OFF; THROW; END CATCH';
end;

function TSqlServerDialectImpl.IsConnectionLocal(const ARunner: ISqlQueryRunner; const ATableName: string): Boolean;
begin
  Result := ATableName.StartsWith('#');
end;

/// Reads the columns of an object; AObjectName is as OBJECT_ID takes it, ACatalog is empty or
/// "database." for the catalog views to read.
procedure ReadSqlServerColumns(const ARunner: ISqlQueryRunner; const ACatalog, AObjectName,
  ATableName: string; var AInfo: TSqlTableInfo);
begin
  // user_type_id = system_type_id picks the base type behind alias types
  var Columns := ARunner.OpenQuery('SELECT c.name, t.name, c.max_length, c.precision, c.scale, ' +
    'c.is_nullable, c.is_identity, c.is_computed, o.name FROM ' + ACatalog + 'sys.columns c ' +
    'JOIN ' + ACatalog + 'sys.objects o ON o.object_id = c.object_id ' +
    'LEFT JOIN ' + ACatalog + 'sys.types t ON t.user_type_id = c.system_type_id ' +
    'WHERE c.object_id = OBJECT_ID(:p1) ORDER BY c.column_id', [AObjectName]);
  try
    while not Columns.Eof do
    begin
      var Column := SqlServerColumnInfo(Columns.Fields[0].AsString, Columns.Fields[1].AsString,
        Columns.Fields[2].AsInteger, Columns.Fields[3].AsInteger, Columns.Fields[4].AsInteger);
      Column.Nullable := Columns.Fields[5].AsBoolean;
      Column.Identity := Columns.Fields[6].AsBoolean;
      Column.Computed := Column.Computed or Columns.Fields[7].AsBoolean;
      if ATableName <> '' then
        AInfo.Name := ATableName
      else
        AInfo.Name := Columns.Fields[8].AsString;
      AInfo.Columns := AInfo.Columns + [Column];
      Columns.Next;
    end;
  finally
    Columns.Free;
  end;
end;

function TSqlServerDialectImpl.TryReadTable(const ARunner: ISqlQueryRunner; const ATableName: string;
  out AInfo: TSqlTableInfo; out ACacheable: Boolean): Boolean;
begin
  AInfo := Default(TSqlTableInfo);
  ACacheable := not ATableName.StartsWith('#');
  if not ACacheable then
  begin
    ReadSqlServerColumns(ARunner, 'tempdb.', 'tempdb..' + QuoteName(ATableName), ATableName, AInfo);
    Exit(Length(AInfo.Columns) > 0);
  end;

  // database.schema.table: the catalog views of that database describe it
  var Catalog := '';
  var Parts := ATableName.Split(['.']);
  if Length(Parts) = 3 then
    Catalog := QuoteName(Parts[0]) + '.';
  var ObjectName := QuoteTableName(ATableName);
  ReadSqlServerColumns(ARunner, Catalog, ObjectName, '', AInfo);

  if Length(AInfo.Columns) = 0 then
  begin
    // a synonym has no columns of its own: read those of what it stands for
    var Target := '';
    var TargetDatabase := '';
    var Synonym := ARunner.OpenQuery('SELECT base_object_name, PARSENAME(base_object_name, 3) FROM ' +
      Catalog + 'sys.synonyms WHERE object_id = OBJECT_ID(:p1) AND PARSENAME(base_object_name, 4) IS NULL',
      [ObjectName]);
    try
      if not Synonym.IsEmpty then
      begin
        Target := Synonym.Fields[0].AsString;
        TargetDatabase := Synonym.Fields[1].AsString;
      end;
    finally
      Synonym.Free;
    end;
    if Target <> '' then
    begin
      if TargetDatabase <> '' then
        Catalog := QuoteName(TargetDatabase) + '.'
      else if Catalog <> '' then
        Target := Catalog + Target;
      ReadSqlServerColumns(ARunner, Catalog, Target, ATableName, AInfo);
    end;
  end;
  Result := Length(AInfo.Columns) > 0;
end;

function PostgreSqlColumnInfo(const AName, ATypeName: string; ATypeMod: Integer): TSqlColumnInfo;
begin
  Result := Default(TSqlColumnInfo);
  Result.Name := AName;
  var Kind := LowerCase(ATypeName);
  // the length, precision and decimals are stored with a header of 4
  var Detail := ATypeMod - 4;
  if Kind = 'int2' then
    Result.DataType := ftSmallint
  else if Kind = 'int4' then
    Result.DataType := ftInteger
  else if Kind = 'int8' then
    Result.DataType := ftLargeint
  else if Kind = 'bool' then
    Result.DataType := ftBoolean
  else if Kind = 'float4' then
    Result.DataType := ftSingle
  else if Kind = 'float8' then
    Result.DataType := ftFloat
  else if Kind = 'numeric' then
  begin
    Result.DataType := ftFMTBcd;
    if ATypeMod >= 4 then
    begin
      Result.Precision := (Detail shr 16) and $FFFF;
      Result.Scale := Detail and $FFFF;
    end;
  end
  else if (Kind = 'varchar') or (Kind = 'text') then
  begin
    Result.DataType := ftWideString;
    if (Kind = 'varchar') and (ATypeMod >= 4) then
      Result.Size := Detail;
  end
  else if Kind = 'bpchar' then
  begin
    Result.DataType := ftFixedWideChar;
    if ATypeMod >= 4 then
      Result.Size := Detail;
  end
  else if Kind = 'date' then
    Result.DataType := ftDate
  else if Kind = 'time' then
    Result.DataType := ftTime
  else if (Kind = 'timestamp') or (Kind = 'timestamptz') then
  begin
    // a timestamptz is a UTC moment: TryReadTable insists on a session in UTC
    Result.DataType := ftDateTime;
    // fewer than the default six decimals round what is stored, so a clock is cast to match
    if (ATypeMod >= 0) and (ATypeMod < 6) then
      Result.ClockCastType := Format('%s(%d)', [Kind, ATypeMod]);
  end
  else if Kind = 'uuid' then
    Result.DataType := ftGuid
  else if Kind = 'bytea' then
    Result.DataType := ftBlob
  else
    Result.DataType := ftUnknown;
end;

function SQLiteColumnInfo(const AName, ADeclaredType: string): TSqlColumnInfo;

  function Has(const AText, APart: string): Boolean;
  begin
    Result := Pos(APart, AText) > 0;
  end;

begin
  Result := Default(TSqlColumnInfo);
  Result.Name := AName;
  Result.FlexibleStorage := True;
  var Declared := UpperCase(Trim(ADeclaredType));
  var Length := 0;
  var Open := Pos('(', Declared);
  if Open > 0 then
  begin
    var Inside := Copy(Declared, Open + 1, MaxInt).Split([',', ')']);
    Length := StrToIntDef(Trim(Inside[0]), 0);
    Declared := Trim(Copy(Declared, 1, Open - 1));
  end;
  // the order matters: the names overlap
  if (Declared = 'GUID') or (Declared = 'UNIQUEIDENTIFIER') then
    Result.DataType := ftGuid
  else if (Declared = 'DATETIME') or (Declared = 'TIMESTAMP') then
    Result.DataType := ftDateTime
  else if Declared = 'DATE' then
    Result.DataType := ftDate
  else if Declared = 'TIME' then
    Result.DataType := ftTime
  else if Has(Declared, 'BOOL') then
    Result.DataType := ftBoolean
  else if Has(Declared, 'INT') then
    Result.DataType := ftLargeint    // SQLite integers are 64-bit
  else if Has(Declared, 'CHAR') or Has(Declared, 'TEXT') or Has(Declared, 'CLOB') then
  begin
    // always wide: SQLite stores Unicode, an ANSI parameter would corrupt it
    if Has(Declared, 'CHAR') and (Length > 0) then
    begin
      Result.DataType := ftWideString;
      Result.Size := Length;
    end
    else
      Result.DataType := ftWideMemo;
  end
  else if Has(Declared, 'REAL') or Has(Declared, 'FLOA') or Has(Declared, 'DOUB') or
    Has(Declared, 'DEC') or Has(Declared, 'NUM') or Has(Declared, 'MONEY') then
    // stored as REAL; a BCD parameter would cut decimals
    Result.DataType := ftFloat
  else if Has(Declared, 'BLOB') then
    Result.DataType := ftBlob
  else
    Result.DataType := ftUnknown;

  // SQLite stores any length, but FireDAC cannot read back text longer than it takes the column
  // to be: the declared length, 1 for a bare NCHAR, 32767 where it knows none
  if not (Result.DataType in [ftWideString, ftWideMemo, ftUnknown]) then
    Exit;
  const UnsizedTextLimit = 32767;   // FireDAC's default MaxStringSize
  if Length > 0 then
    Result.MaxLength := Length
  else if Declared = 'NCHAR' then
    Result.MaxLength := 1
  else if (Result.DataType = ftUnknown) or (Declared = 'CHAR') or (Declared = 'CHARACTER') or
    (Declared = 'VARCHAR') or (Declared = 'VARCHAR2') or (Declared = 'NVARCHAR') or
    (Declared = 'NVARCHAR2') then
    Result.MaxLength := UnsizedTextLimit;
end;

function SqlServerDialect: ISqlDialect;
begin
  Result := TSqlServerDialectImpl.Create;
end;

constructor TSqlConnectionMetadata.Create(const ADialect: ISqlDialect; const ARunner: ISqlQueryRunner;
  const AKeyOf: TFunc<string>);
begin
  inherited Create;
  FDialect := ADialect;
  FRunner := ARunner;
  FKeyOf := AKeyOf;
  var Dialect := ADialect;
  var Runner := ARunner;
  FLoader :=
    function(const ATableName: string; out AInfo: TSqlTableInfo; out ACacheable: Boolean): Boolean
    begin
      Result := Dialect.TryReadTable(Runner, ATableName, AInfo, ACacheable);
    end;
end;

function TSqlConnectionMetadata.TryGetTable(const ATableName: string; out AInfo: TSqlTableInfo): Boolean;
begin
  if FDialect.IsConnectionLocal(FRunner, ATableName) then
  begin
    var Cacheable: Boolean;
    Exit(FLoader(ATableName, AInfo, Cacheable));
  end;
  if FShared = nil then
    FShared := TSqlCachedMetadata.Create(FKeyOf(), FLoader);
  Result := FShared.TryGetTable(ATableName, AInfo);
end;

function TSqlConnectionMetadata.SupportsJsonLists: Boolean;
begin
  // a dialect whose every supported version has JSON lists needs no asking
  if not FDialect.JsonListsNeedProbe then
    Exit(True);
  var Dialect := FDialect;
  var Runner := FRunner;
  var Key := FKeyOf();
  if Key <> '' then
    Key := Key + '|jsonlists';
  Result := TSqlMetadataCache.Flag(Key,
    function: Boolean
    begin
      Result := Dialect.SupportsJsonLists(Runner);
    end);
end;

function SQLiteDialect: ISqlDialect;
begin
  Result := TSQLiteDialectImpl.Create;
end;

const
  // the keywords PostgreSQL refuses as a plain name: those that pg_get_keywords() calls reserved, with
  // or without the right to be a function or type name (PostgreSQL 18.7)
  PostgreSqlWords =
    ' all analyse analyze and any array as asc asymmetric authorization binary both case cast check' +
    ' collate collation column concurrently constraint create cross current_catalog current_date' +
    ' current_role current_schema current_time current_timestamp current_user default deferrable desc' +
    ' distinct do else end except false fetch for foreign freeze from full grant group having ilike in' +
    ' initially inner intersect into is isnull join lateral leading left like limit localtime' +
    ' localtimestamp natural not notnull null offset on only or order outer overlaps placing primary' +
    ' references returning right select session_user similar some symmetric system_user table' +
    ' tablesample then to trailing true union unique user using variadic verbose when where window with ';

function NeedsPostgreSqlQuoting(const AName: string): Boolean;
begin
  // unquoted, PostgreSQL folds a name to lower case: a name with anything else in it must be quoted
  if (AName = '') or not CharInSet(AName[1], ['a'..'z', '_']) then
    Exit(True);
  for var Ch in AName do
    if not CharInSet(Ch, ['a'..'z', '0'..'9', '_', '$']) then
      Exit(True);
  Result := Pos(' ' + AName + ' ', PostgreSqlWords) > 0;
end;

function TPostgreSQLDialectImpl.TryReadTable(const ARunner: ISqlQueryRunner; const ATableName: string;
  out AInfo: TSqlTableInfo; out ACacheable: Boolean): Boolean;
begin
  AInfo := Default(TSqlTableInfo);
  ACacheable := False;
  Result := False;
  var Schema := '';
  var Name := ATableName;
  var Dot := Pos('.', Name);
  if Dot > 0 then
  begin
    Schema := Copy(Name, 1, Dot - 1);
    Name := Copy(Name, Dot + 1, MaxInt);
  end;

  // the table a name means: in the schema named, else the first one on the search path that has it;
  // the name as written wins over another that differs only in case
  var Wanted := -1;
  var Found := '';
  var Kinds := '''r'', ''p'', ''v'', ''m'', ''f''';
  var List: TDataSet;
  if Schema <> '' then
    List := ARunner.OpenQuery('SELECT c.oid, n.nspname, c.relname, c.relpersistence FROM pg_class c ' +
      'JOIN pg_namespace n ON n.oid = c.relnamespace WHERE c.relkind IN (' + Kinds + ') ' +
      'AND lower(c.relname) = lower(:p1) AND lower(n.nspname) = lower(:p2)', [Name, Schema])
  else
    List := ARunner.OpenQuery('SELECT c.oid, n.nspname, c.relname, c.relpersistence FROM pg_class c ' +
      'JOIN pg_namespace n ON n.oid = c.relnamespace WHERE c.relkind IN (' + Kinds + ') ' +
      'AND lower(c.relname) = lower(:p1) AND pg_table_is_visible(c.oid) ' +
      'ORDER BY array_position(current_schemas(true), n.nspname::name)', [Name]);
  try
    while not List.Eof do
    begin
      if (Wanted < 0) or (List.Fields[2].AsString = Name) and (Found <> Name) then
      begin
        Wanted := List.Fields[0].AsInteger;
        Found := List.Fields[2].AsString;
        if Schema <> '' then
          AInfo.Name := List.Fields[1].AsString + '.' + Found
        else
          AInfo.Name := Found;
        // a temporary table is the connection's own
        ACacheable := List.Fields[3].AsString <> 't';
      end;
      List.Next;
    end;
  finally
    List.Free;
  end;
  if Wanted < 0 then
    Exit;

  // a domain reads as the type behind it; a serial column is an integer drawing from a sequence
  var ZoneColumn := '';
  var Columns := ARunner.OpenQuery('SELECT a.attname, bt.typname, ' +
    'CASE WHEN t.typtype = ''d'' THEN t.typtypmod ELSE a.atttypmod END, a.attnotnull, a.attidentity, ' +
    'a.attgenerated, coalesce(pg_get_expr(d.adbin, d.adrelid) LIKE ''nextval(%'', false) ' +
    'FROM pg_attribute a JOIN pg_type t ON t.oid = a.atttypid ' +
    'JOIN pg_type bt ON bt.oid = CASE WHEN t.typtype = ''d'' THEN t.typbasetype ELSE t.oid END ' +
    'LEFT JOIN pg_attrdef d ON d.adrelid = a.attrelid AND d.adnum = a.attnum ' +
    'WHERE a.attrelid = CAST(:p1 AS oid) AND a.attnum > 0 AND NOT a.attisdropped ORDER BY a.attnum', [Wanted]);
  try
    while not Columns.Eof do
    begin
      var Column := PostgreSqlColumnInfo(Columns.Fields[0].AsString, Columns.Fields[1].AsString,
        Columns.Fields[2].AsInteger);
      Column.Nullable := not Columns.Fields[3].AsBoolean;
      Column.Identity := (Columns.Fields[4].AsString <> '') or Columns.Fields[6].AsBoolean;
      Column.Computed := Columns.Fields[5].AsString <> '';
      if (ZoneColumn = '') and SameText(Columns.Fields[1].AsString, 'timestamptz') then
        ZoneColumn := Column.Name;
      AInfo.Columns := AInfo.Columns + [Column];
      Columns.Next;
    end;
  finally
    Columns.Free;
  end;
  // a timestamptz is shown and read in the session's time zone, so only a session in UTC makes
  // TDateTime values the UTC moments they are taken for
  if ZoneColumn <> '' then
  begin
    var Zone := ARunner.OpenQuery('SELECT current_setting(''TimeZone'')', []);
    try
      var ZoneName := LowerCase(Zone.Fields[0].AsString);
      if (ZoneName <> 'utc') and (ZoneName <> 'etc/utc') and (ZoneName <> 'etc/uct') and (ZoneName <> 'uct') and
        (ZoneName <> 'zulu') and (ZoneName <> 'etc/zulu') then
        raise ETypedSqlError.CreateFmt('Column %s of %s is timestamptz, and this session''s time zone is %s. ' +
          'TDateTime values are read and written as UTC: set the zone to UTC in the connection ' +
          '(PGAdvanced=options=-cTimeZone=UTC). A SET TIME ZONE after connecting is not enough, ' +
          'because FireDAC works out the zone when it connects.', [ZoneColumn, AInfo.Name,
          Zone.Fields[0].AsString]);
    finally
      Zone.Free;
    end;
  end;
  Result := Length(AInfo.Columns) > 0;
end;

function TPostgreSQLDialectImpl.Kind: TSqlDialectKind;
begin
  Result := sdPostgreSQL;
end;

function TPostgreSQLDialectImpl.QuoteName(const AName: string): string;
begin
  if NeedsPostgreSqlQuoting(AName) then
    Result := '"' + StringReplace(AName, '"', '""', [rfReplaceAll]) + '"'
  else
    Result := AName;
end;

function TPostgreSQLDialectImpl.PagingClause(ASkip, ATake: Integer): string;
begin
  Result := '';
  if ATake >= 0 then
    Result := Format(' LIMIT %d', [ATake]);
  if ASkip >= 0 then
    Result := Result + Format(' OFFSET %d', [ASkip]);
end;

function TPostgreSQLDialectImpl.MaxParams: Integer;
begin
  // the protocol counts parameters in 16 bits
  Result := 65535;
end;

function TPostgreSQLDialectImpl.UtcNow: string;
begin
  // a timestamp without time zone, like the columns the library maps to TDateTime
  Result := '(NOW() AT TIME ZONE ''UTC'')';
end;

function TPostgreSQLDialectImpl.KeyReturningInsert(const AInsertInto, AValues, AKeyColumn, AKeyType: string): string;
begin
  // one statement with one result, named as the adapter expects it
  Result := AInsertInto + AValues + ' RETURNING ' + AKeyColumn + ' AS ' + QuoteName(SqlKeyResult);
end;

function TPostgreSQLDialectImpl.NamesAreCaseSensitive: Boolean;
begin
  Result := True;
end;

function TPostgreSQLDialectImpl.JsonCarriesTime: Boolean;
begin
  Result := True;
end;

function TPostgreSQLDialectImpl.JsonCarriesGuid: Boolean;
begin
  Result := True;
end;

function TPostgreSQLDialectImpl.JsonListSource(const AParamName, AListType: string): string;
begin
  Result := 'SELECT v::' + AListType + ' FROM jsonb_array_elements_text(CAST(:' + AParamName + ' AS jsonb)) AS j(v)';
end;

function TPostgreSQLDialectImpl.TryJsonListType(const AParams: TArray<TSqlParam>; const AColumn: TSqlColumnInfo;
  out AType: string): Boolean;
begin
  Result := TrySqlPostgreSqlListType(AParams, AColumn, AType);
end;

function TPostgreSQLDialectImpl.JsonDateTime(const AMoment: TDateTime): string;
begin
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', AMoment, TFormatSettings.Invariant);
end;

function PostgreSQLDialect: ISqlDialect;
begin
  Result := TPostgreSQLDialectImpl.Create;
end;

// --- Firebird ------------------------------------------------------------------

const
  // reserved and keyword names, upper case: an unquoted name that is one of them is refused or means something else
  FirebirdWords =
    ' ABS ACCENT ACOS ACTION ACTIVE ADD ADMIN AFTER ALL ALTER ALWAYS AND ANY AS ASC ASCENDING ASCII_CHAR ' +
    '  ASCII_VAL ASIN AT ATAN ATAN2 AUTO AUTODDL AUTONOMOUS AVG BACKUP BASED BASENAME BASE_NAME BEFORE BEGIN ' +
    '  BETWEEN BIGINT BINARY BIN_AND BIN_NOT BIN_OR BIN_SHL BIN_SHR BIN_XOR BIT_LENGTH BLOB BLOBEDIT BLOCK ' +
    '  BOOLEAN BOTH BREAK BUFFER BY CACHE CALLER CASCADE CASE CAST CEIL CEILING CHAR CHARACTER CHARACTER_LENGTH ' +
    '  CHAR_LENGTH CHAR_TO_UUID CHECK CHECK_POINT_LEN CHECK_POINT_LENGTH CLOSE COALESCE COLLATE COLLATION ' +
    '  COLUMN COMMENT COMMIT COMMITTED COMMON COMPILETIME COMPUTED CONDITIONAL CONNECT CONSTRAINT CONTAINING ' +
    '  CONTINUE COS COSH COT COUNT CREATE CROSS CSTRING CUME_DIST CURRENT CURRENT_CONNECTION CURRENT_DATE ' +
    '  CURRENT_ROLE CURRENT_TIME CURRENT_TIMESTAMP CURRENT_TRANSACTION CURRENT_USER CURSOR DATA DATABASE DATE ' +
    '  DATEADD DATEDIFF DAY DB_KEY DEBUG DEC DECFLOAT DECIMAL DECLARE DECODE DEFAULT DELETE DELETING DENSE_RANK ' +
    '  DESC DESCENDING DESCRIBE DESCRIPTOR DIFFERENCE DISCONNECT DISPLAY DISTINCT DO DOMAIN DOUBLE DROP ECHO ' +
    '  EDIT ELSE END ENTRY_POINT ESCAPE EVENT EXCEPTION EXECUTE EXISTS EXIT EXP EXTERN EXTERNAL EXTRACT FALSE ' +
    '  FETCH FILE FILTER FIRST FIRSTNAME FIRST_VALUE FLOAT FLOOR FOLLOWING FOR FOREIGN FOUND FREE_IT FROM FULL ' +
    '  FUNCTION GDSCODE GENERATED GENERATOR GEN_ID GEN_UUID GLOBAL GOTO GRANT GRANTED GROUP GROUP_COMMIT_WAIT ' +
    '  GROUP_COMMIT_WAIT_TIME HASH HAVING HELP HOUR IF IIF IMMEDIATE IN INACTIVE INDEX INDICATOR INIT INNER ' +
    '  INPUT INPUT_TYPE INSENSITIVE INSERT INSERTING INT INT128 INTEGER INTO IS ISOLATION ISQL JOIN KEY LAG ' +
    '  LAST LASTNAME LAST_VALUE LATERAL LC_MESSAGES LC_TYPE LEAD LEADING LEAVE LEFT LENGTH LEV LEVEL LIKE LIST ' +
    '  LN LOCAL LOCALTIME LOCALTIMESTAMP LOCK LOG LOG10 LOGFILE LOG_BUFFER_SIZE LOG_BUF_SIZE LONG LOWER LPAD ' +
    '  MANUAL MAPPING MATCHED MATCHING MAX MAXIMUM MAXIMUM_SEGMENT MAXVALUE MAX_SEGMENT MERGE MESSAGE ' +
    '  MIDDLENAME MILLISECOND MIN MINIMUM MINUTE MINVALUE MOD MODULE_NAME MONTH NAMES NATIONAL NATURAL NCHAR ' +
    '  NEXT NO NOAUTO NOT NTH_VALUE NTILE NULL NULLIF NULLS NUMERIC NUM_LOG_BUFFERS NUM_LOG_BUFS OCTET_LENGTH ' +
    '  OF OFFSET ON ONLY OPEN OPTION OR ORDER OS_NAME OUTER OUTPUT OUTPUT_TYPE OVER OVERFLOW OVERLAY PAGE ' +
    '  PAGELENGTH PAGES PAGE_SIZE PARAMETER PARTITION PASSWORD PERCENT PERCENT_RANK PFD PI PLACING PLAN ' +
    '  POSITION POST_EVENT POWER PRECEDING PRECISION PREPARE PRESERVE PRIMARY PRIVILEGES PROCEDURE PROTECTED ' +
    '  PUBLIC PUBLICATION QUIT RAND RANGE RANK RAW_PARTITIONS READ REAL RECORD_VERSION RECREATE RECURSIVE ' +
    '  REFERENCES RELEASE REPLACE RESERV RESERVING RESETTING RESTART RESTRICT RETAIN RETURN RETURNING ' +
    '  RETURNING_VALUES RETURNS REVERSE REVOKE RIGHT ROLE ROLLBACK ROUND ROW ROWS ROW_COUNT ROW_NUMBER RPAD ' +
    '  RUNTIME SAVEPOINT SCALAR_ARRAY SCHEMA SECOND SEGMENT SELECT SENSITIVE SEQUENCE SET SHADOW SHARED SHELL ' +
    '  SHOW SIGN SIMILAR SIN SINGULAR SINH SIZE SKIP SMALLINT SNAPSHOT SOME SORT SOURCE SPACE SQLCODE SQLERROR ' +
    '  SQLWARNING SQRT STABILITY START STARTING STARTS STATEMENT STATIC STATISTICS SUBSTRING SUB_TYPE SUM ' +
    '  SUSPEND TABLE TAN TANH TEMPORARY TERMINATOR THEN TIES TIME TIMESTAMP TIMEZONE_HOUR TIMEZONE_MINUTE TO ' +
    '  TRAILING TRANSACTION TRANSLATE TRANSLATION TRIGGER TRIM TRUE TRUNC TWO_PHASE TYPE UNBOUNDED UNCOMMITTED ' +
    '  UNION UNIQUE UNKNOWN UPDATE UPDATING UPPER USER USING UUID_TO_CHAR VALUE VALUES VARBINARY VARCHAR ' +
    '  VARIABLE VARYING VERSION VIEW WAIT WEEK WEEKDAY WHEN WHENEVER WHERE WHILE WINDOW WITH WITHOUT WORK WRITE ' +
    '  YEAR YEARDAY ';

/// Firebird and InterBase fold an unquoted name to upper case: a name with anything else in it, or a
/// word of the database's own, must be quoted.
function NeedsUpperFoldQuoting(const AName, AWords: string): Boolean;
begin
  if (AName = '') or not CharInSet(AName[1], ['A'..'Z']) then
    Exit(True);
  for var Ch in AName do
    if not CharInSet(Ch, ['A'..'Z', '0'..'9', '_', '$']) then
      Exit(True);
  Result := Pos(' ' + AName + ' ', AWords) > 0;
end;

function NeedsFirebirdQuoting(const AName: string): Boolean;
begin
  Result := NeedsUpperFoldQuoting(AName, FirebirdWords);
end;

function FirebirdColumnInfo(const AName: string; AType, ASubType, AScale, ALength, APrecision,
  ACharLength: Integer): TSqlColumnInfo;
begin
  Result := Default(TSqlColumnInfo);
  Result.Name := AName;
  Result.Nullable := True;
  // NUMERIC and DECIMAL are stored in an integer type with a negative scale
  if (AType in [7, 8, 16]) and ((ASubType in [1, 2]) or (AScale < 0)) then
  begin
    Result.DataType := ftFMTBcd;
    Result.Scale := -AScale;
    Result.Precision := APrecision;
    if Result.Precision = 0 then
      case AType of
        7: Result.Precision := 4;
        8: Result.Precision := 9;
      else
        Result.Precision := 18;
      end;
    Exit;
  end;
  case AType of
    7: Result.DataType := ftSmallint;
    8: Result.DataType := ftInteger;
    16: Result.DataType := ftLargeint;
    23: Result.DataType := ftBoolean;
    10: Result.DataType := ftSingle;
    27: Result.DataType := ftFloat;
    12: Result.DataType := ftDate;
    13: Result.DataType := ftTime;
    35: Result.DataType := ftDateTime;
    37, 14:
      begin
        // text is always Unicode here, whatever the character set: ANSI would corrupt it
        if AType = 37 then
          Result.DataType := ftWideString
        else
          Result.DataType := ftFixedWideChar;
        Result.Size := ACharLength;
        if Result.Size = 0 then
          Result.Size := ALength;
      end;
    261:
      if ASubType = 1 then
        Result.DataType := ftWideMemo
      else
        Result.DataType := ftBlob;
  else
    // DECFLOAT, INT128 and the time zone types have no typed column
    Result.DataType := ftUnknown;
  end;
end;

type
  TFirebirdDialectImpl = class(TSqlDialectBase)
  private
    FMajor: Integer;
  public
    constructor Create(AMajorVersion: Integer);
    function Kind: TSqlDialectKind; override;
    function QuoteName(const AName: string): string; override;
    function PagingClause(ASkip, ATake: Integer): string; override;
    function MaxParams: Integer; override;
    function MaxInListItems: Integer; override;
    function MaxNameLength: Integer; override;
    function UtcNow: string; override;
    function KeyReturningInsert(const AInsertInto, AValues, AKeyColumn, AKeyType: string): string; override;
    function NamesAreCaseSensitive: Boolean; override;
    function JsonListsExist: Boolean; override;
    function JsonListSource(const AParamName, AListType: string): string; override;
    function TryJsonListType(const AParams: TArray<TSqlParam>; const AColumn: TSqlColumnInfo;
      out AType: string): Boolean; override;
    function JsonDateTime(const AMoment: TDateTime): string; override;
    function TryReadTable(const ARunner: ISqlQueryRunner; const ATableName: string;
      out AInfo: TSqlTableInfo; out ACacheable: Boolean): Boolean; override;
  end;

constructor TFirebirdDialectImpl.Create(AMajorVersion: Integer);
begin
  inherited Create;
  if AMajorVersion < 3 then
    raise ETypedSqlError.CreateFmt('Firebird %d is not supported: use Firebird 3.0 or later.', [AMajorVersion]);
  FMajor := AMajorVersion;
end;

function TFirebirdDialectImpl.Kind: TSqlDialectKind;
begin
  Result := sdFirebird;
end;

function TFirebirdDialectImpl.QuoteName(const AName: string): string;
begin
  // 3.0 counts the length in bytes of the UTF-8 form, later versions in characters
  var Size := Length(AName);
  var Counted := 'characters';
  var Versions := '4.0 and later';
  if FMajor < 4 then
  begin
    Size := TEncoding.UTF8.GetByteCount(AName);
    Counted := 'bytes';
    Versions := '3.0';
  end;
  if Size > MaxNameLength then
    raise ETypedSqlError.CreateFmt('The name %s is %d %s long, and Firebird %s allows %d: use a shorter ' +
      'name in the [Table] or [Column] attribute, or declare a view with shorter names.',
      [AName, Size, Counted, Versions, MaxNameLength]);
  if NeedsFirebirdQuoting(AName) then
    Result := '"' + StringReplace(AName, '"', '""', [rfReplaceAll]) + '"'
  else
    Result := AName;
end;

function TFirebirdDialectImpl.PagingClause(ASkip, ATake: Integer): string;
begin
  Result := '';
  if ASkip >= 0 then
    Result := Format(' OFFSET %d ROWS', [ASkip]);
  if ATake >= 0 then
    Result := Result + Format(' FETCH FIRST %d ROWS ONLY', [ATake]);
end;

function TFirebirdDialectImpl.MaxParams: Integer;
begin
  // the protocol counts parameters in 16 bits
  Result := 65535;
end;

function TFirebirdDialectImpl.MaxInListItems: Integer;
begin
  // 3.0 and 4.0 refuse a longer list ("Implementation limit exceeded"); 5.0 raised it
  if FMajor >= 5 then
    Result := 65535
  else
    Result := 1500;
end;

function TFirebirdDialectImpl.MaxNameLength: Integer;
begin
  if FMajor >= 4 then
    Result := 63
  else
    Result := 31;
end;

function TFirebirdDialectImpl.UtcNow: string;
begin
  if FMajor < 4 then
    raise ETypedSqlError.Create('TSql.UtcNow needs Firebird 4.0 or later: Firebird 3.0 cannot tell its ' +
      'client the time in UTC. On 3.0, pass the time as a parameter instead.');
  // the zone's offset taken off the local time: UTC whatever zone the session is in (a cast of
  // CURRENT_TIMESTAMP AT TIME ZONE 'UTC' would be converted back to the session's zone)
  Result := 'DATEADD(MINUTE, -(EXTRACT(TIMEZONE_HOUR FROM CURRENT_TIMESTAMP) * 60 + ' +
    'EXTRACT(TIMEZONE_MINUTE FROM CURRENT_TIMESTAMP)), LOCALTIMESTAMP)';
end;

function TFirebirdDialectImpl.KeyReturningInsert(const AInsertInto, AValues, AKeyColumn, AKeyType: string): string;
begin
  Result := AInsertInto + AValues + ' RETURNING ' + AKeyColumn + ' AS ' + QuoteName(SqlKeyResult);
end;

function TFirebirdDialectImpl.NamesAreCaseSensitive: Boolean;
begin
  Result := True;
end;

function TFirebirdDialectImpl.JsonListsExist: Boolean;
begin
  Result := False;
end;

function TFirebirdDialectImpl.JsonListSource(const AParamName, AListType: string): string;
begin
  raise ETypedSqlError.Create('Firebird cannot unpack a list from one parameter.');
end;

function TFirebirdDialectImpl.TryJsonListType(const AParams: TArray<TSqlParam>; const AColumn: TSqlColumnInfo;
  out AType: string): Boolean;
begin
  AType := '';
  Result := False;
end;

function TFirebirdDialectImpl.JsonDateTime(const AMoment: TDateTime): string;
begin
  raise ETypedSqlError.Create('Firebird cannot unpack a list from one parameter.');
end;

function TFirebirdDialectImpl.TryReadTable(const ARunner: ISqlQueryRunner; const ATableName: string;
  out AInfo: TSqlTableInfo; out ACacheable: Boolean): Boolean;
begin
  AInfo := Default(TSqlTableInfo);
  // Firebird has no connection-private tables: what one connection sees, all do
  ACacheable := True;
  Result := False;
  // the table's real name: the one written wins over another that differs only in case
  var List := ARunner.OpenQuery('SELECT TRIM(RDB$RELATION_NAME) FROM RDB$RELATIONS ' +
    'WHERE UPPER(TRIM(RDB$RELATION_NAME)) = UPPER(CAST(:p1 AS VARCHAR(255)))', [ATableName]);
  try
    while not List.Eof do
    begin
      if (AInfo.Name = '') or (List.Fields[0].AsString = ATableName) then
        AInfo.Name := List.Fields[0].AsString;
      List.Next;
    end;
  finally
    List.Free;
  end;
  if AInfo.Name = '' then
    Exit;

  // a domain is read as the type behind it; identity and computed columns cannot be written
  var Columns := ARunner.OpenQuery('SELECT TRIM(rf.RDB$FIELD_NAME), f.RDB$FIELD_TYPE, ' +
    'COALESCE(f.RDB$FIELD_SUB_TYPE, 0), COALESCE(f.RDB$FIELD_SCALE, 0), COALESCE(f.RDB$FIELD_LENGTH, 0), ' +
    'COALESCE(f.RDB$FIELD_PRECISION, 0), COALESCE(f.RDB$CHARACTER_LENGTH, 0), ' +
    'CASE WHEN COALESCE(rf.RDB$NULL_FLAG, 0) = 1 OR COALESCE(f.RDB$NULL_FLAG, 0) = 1 THEN 1 ELSE 0 END, ' +
    'COALESCE(rf.RDB$IDENTITY_TYPE, -1), CASE WHEN f.RDB$COMPUTED_SOURCE IS NOT NULL THEN 1 ELSE 0 END ' +
    'FROM RDB$RELATION_FIELDS rf JOIN RDB$FIELDS f ON f.RDB$FIELD_NAME = rf.RDB$FIELD_SOURCE ' +
    'WHERE rf.RDB$RELATION_NAME = CAST(:p1 AS VARCHAR(255)) ORDER BY rf.RDB$FIELD_POSITION', [AInfo.Name]);
  try
    while not Columns.Eof do
    begin
      var Column := FirebirdColumnInfo(Columns.Fields[0].AsString, Columns.Fields[1].AsInteger,
        Columns.Fields[2].AsInteger, Columns.Fields[3].AsInteger, Columns.Fields[4].AsInteger,
        Columns.Fields[5].AsInteger, Columns.Fields[6].AsInteger);
      Column.Nullable := Columns.Fields[7].AsInteger = 0;
      Column.Identity := Columns.Fields[8].AsInteger >= 0;
      Column.Computed := Columns.Fields[9].AsInteger = 1;
      AInfo.Columns := AInfo.Columns + [Column];
      Columns.Next;
    end;
  finally
    Columns.Free;
  end;
  Result := Length(AInfo.Columns) > 0;
end;

function FirebirdDialect(AMajorVersion: Integer): ISqlDialect;
begin
  Result := TFirebirdDialectImpl.Create(AMajorVersion);
end;

// --- InterBase -----------------------------------------------------------------

const
  // the keywords of the InterBase 15 language reference, with those FireDAC knows: upper case
  InterBaseWords =
    ' ACTION ACTIVE ADD ADMIN AFTER ALL ALTER AND ANY AS ASC ASCENDING AT AUTO AUTODDL AVG BASED BASENAME' +
    '  BASE_NAME BEFORE BEGIN BETWEEN BLOB BLOBEDIT BOOLEAN BUFFER BY CACHE CASCADE CASE CAST CHAR' +
    '  CHARACTER CHARACTER_LENGTH CHAR_LENGTH CHECK CHECK_POINT_LEN CHECK_POINT_LENGTH CLOSE COALESCE' +
    '  COLLATE COLLATION COLUMN COMMIT COMMITTED COMPILETIME COMPUTED CONDITIONAL CONNECT CONSTRAINT' +
    '  CONTAINING CONTINUE COUNT CREATE CSTRING CURRENT CURRENT_DATE CURRENT_TIME CURRENT_TIMESTAMP CURSOR' +
    '  DATABASE DATE DAY DB_KEY DEBUG DEC DECIMAL DECLARE DECRYPT DEFAULT DELETE DESC DESCENDING DESCRIBE' +
    '  DESCRIPTOR DISCONNECT DISPLAY DISTINCT DO DOMAIN DOUBLE DROP ECHO EDIT ELSE ENCRYPT ENCRYPTION END' +
    '  ENTRY_POINT ESCAPE EVENT EXCEPTION EXECUTE EXISTS EXIT EXTERN EXTERNAL EXTRACT FALSE FETCH FILE' +
    '  FILTER FLOAT FOR FOREIGN FOUND FREE_IT FROM FULL FUNCTION GDSCODE GENERATOR GEN_ID GLOBAL GOTO' +
    '  GRANT GROUP GROUP_COMMIT_WAIT GROUP_COMMIT_WAIT_TIME HAVING HELP HOUR IF IMMEDIATE IN INACTIVE' +
    '  INDEX INDICATOR INIT INNER INPUT INPUT_TYPE INSERT INT INTEGER INTO IS ISOLATION ISQL JOIN KEY' +
    '  LC_MESSAGES LC_TYPE LEFT LENGTH LEV LEVEL LIKE LOGFILE LOG_BUFFER_SIZE LOG_BUF_SIZE LONG MANUAL MAX' +
    '  MAXIMUM MAXIMUM_SEGMENT MAX_SEGMENT MERGE MESSAGE MIN MINIMUM MINUTE MODULE_NAME MONTH NAMES' +
    '  NATIONAL NATURAL NCHAR NO NOAUTO NOT NULL NULLIF NUMERIC NUM_LOG_BUFFERS NUM_LOG_BUFS OCTET_LENGTH' +
    '  OF ON ONLY OPEN OPTION OR ORDER OUTER OUTPUT OUTPUT_TYPE OVERFLOW PAGE PAGELENGTH PAGES PAGE_SIZE' +
    '  PARAMETER PARAMETERS PASSWORD PERCENT PLAN POSITION POST_EVENT PRECISION PREPARE PRESERVE PRIMARY' +
    '  PRIVILEGES PROCEDURE PROTECTED PUBLIC QUIT RAW_PARTITIONS RDB$DB_KEY READ REAL RECORD_VERSION' +
    '  REFERENCES RELEASE RESERV RESERVING RESTRICT RETAIN RETURN RETURNING_VALUES RETURNS REVOKE RIGHT' +
    '  ROLE ROLLBACK ROW ROWS RUNTIME SCHEMA SECOND SEGMENT SELECT SET SHADOW SHARED SHELL SHOW SINGULAR' +
    '  SIZE SMALLINT SNAPSHOT SOME SORT SQLCODE SQLERROR SQLWARNING STABILITY STARTING STARTS STATEMENT' +
    '  STATIC STATISTICS SUB_TYPE SUM SUSPEND TABLE TABLESPACE TEMPORARY TERMINATOR THEN TIES TIME' +
    '  TIMESTAMP TO TRANSACTION TRANSLATE TRANSLATION TRIGGER TRIM TRUE TYPE UNCOMMITTED UNION UNIQUE' +
    '  UNKNOWN UPDATE UPPER USER USING VALUE VALUES VARCHAR VARIABLE VARYING VERSION VIEW WAIT WEEKDAY' +
    '  WHEN WHENEVER WHERE WHILE WITH WORK WRITE YEAR YEARDAY ';

function InterBaseColumnInfo(const AName: string; AType, ASubType, AScale, ALength, APrecision,
  ACharLength: Integer): TSqlColumnInfo;
begin
  if (AType = 16) and (AScale = 0) then
  begin
    // NUMERIC(18,0) is how a 64-bit integer is declared
    Result := Default(TSqlColumnInfo);
    Result.Name := AName;
    Result.Nullable := True;
    Result.DataType := ftLargeint;
    Exit;
  end;
  if AType = 17 then
    AType := 23;
  Result := FirebirdColumnInfo(AName, AType, ASubType, AScale, ALength, APrecision, ACharLength);
end;

/// Where the column NEW.x, as it is written in a trigger, is followed by ASuffix; 0 when nowhere. AText has no
/// blanks and AUpper is its upper case.
function FindTriggerRef(const AText, AUpper, ARef, ASuffix: string; AQuoted: Boolean): Integer;
begin
  var Pattern := UpperCase(ARef + ASuffix);
  Result := PosEx(Pattern, AUpper);
  // a quoted name is exact: the same letters in another case are another column
  while (Result > 0) and AQuoted and (Copy(AText, Result, Length(ARef)) <> ARef) do
    Result := PosEx(Pattern, AUpper, Result + 1);
end;

function InterBaseTriggerKey(const ASource, AColumn: string; out AGenerator: string; out AGuarded: Boolean): Boolean;
begin
  Result := False;
  AGenerator := '';
  AGuarded := False;
  // without blanks, so that the layout of the source does not matter
  var Text := '';
  for var Ch in ASource do
    if Ch > ' ' then
      Text := Text + Ch;
  var UpperText := UpperCase(Text);

  for var Quoted := False to True do
  begin
    // an unquoted name in the trigger is the upper case name; only that column can be meant
    if not Quoted and (AColumn <> UpperCase(AColumn)) then
      Continue;
    var Ref := 'NEW.' + AColumn;
    if Quoted then
      Ref := 'NEW."' + AColumn + '"';
    var At := FindTriggerRef(Text, UpperText, Ref, '=GEN_ID(', Quoted);
    if At = 0 then
      Continue;
    var Name := Copy(Text, At + Length(Ref) + Length('=GEN_ID('), MaxInt);
    var Comma := Pos(',', Name);
    if Comma = 0 then
      Continue;
    Name := Copy(Name, 1, Comma - 1);
    if (Length(Name) > 1) and (Name[1] = '"') then
      AGenerator := Copy(Name, 2, Length(Name) - 2)
    else
      AGenerator := UpperCase(Name);
    AGuarded := FindTriggerRef(Text, UpperText, Ref, 'ISNULL', Quoted) > 0;
    Exit(True);
  end;
end;

type
  TInterBaseDialectImpl = class(TSqlDialectBase)
  private
    FMajor: Integer;
  public
    constructor Create(AMajorVersion: Integer);
    function Kind: TSqlDialectKind; override;
    function QuoteName(const AName: string): string; override;
    function PagingClause(ASkip, ATake: Integer): string; override;
    function MaxParams: Integer; override;
    function MaxInListItems: Integer; override;
    function MaxNameLength: Integer; override;
    function UtcNow: string; override;
    function KeyGeneratorQuery(const AGenerator: string): string; override;
    function AllowsExplicitKeys: Boolean; override;
    function NamesAreCaseSensitive: Boolean; override;
    function JsonListsExist: Boolean; override;
    function JsonListSource(const AParamName, AListType: string): string; override;
    function TryJsonListType(const AParams: TArray<TSqlParam>; const AColumn: TSqlColumnInfo;
      out AType: string): Boolean; override;
    function JsonDateTime(const AMoment: TDateTime): string; override;
    function TryReadTable(const ARunner: ISqlQueryRunner; const ATableName: string;
      out AInfo: TSqlTableInfo; out ACacheable: Boolean): Boolean; override;
  end;

constructor TInterBaseDialectImpl.Create(AMajorVersion: Integer);
begin
  inherited Create;
  if AMajorVersion < 14 then
    raise ETypedSqlError.CreateFmt('InterBase %d is not supported: use InterBase 2020 or later.', [AMajorVersion]);
  FMajor := AMajorVersion;
end;

function TInterBaseDialectImpl.Kind: TSqlDialectKind;
begin
  Result := sdInterBase;
end;

function TInterBaseDialectImpl.QuoteName(const AName: string): string;
begin
  // the limit counts the bytes of the UTF-8 form
  var Size := TEncoding.UTF8.GetByteCount(AName);
  if Size > MaxNameLength then
    raise ETypedSqlError.CreateFmt('The name %s is %d bytes long, and %s allows %d: use a shorter ' +
      'name in the [Table] or [Column] attribute, or declare a view with shorter names.',
      [AName, Size, IfThen(FMajor >= 15, 'InterBase 15', 'InterBase 2020'), MaxNameLength]);
  if NeedsUpperFoldQuoting(AName, InterBaseWords) then
    Result := '"' + StringReplace(AName, '"', '""', [rfReplaceAll]) + '"'
  else
    Result := AName;
end;

function TInterBaseDialectImpl.PagingClause(ASkip, ATake: Integer): string;
begin
  // ROWS counts from 1 and has no separate offset: skipping 5 rows starts at row 6
  if ATake = 0 then
    Result := ' ROWS 0'
  else if ASkip > 0 then
    if ATake > 0 then
      Result := Format(' ROWS %d TO %d', [ASkip + 1, Int64(ASkip) + ATake])
    else
      Result := Format(' ROWS %d TO 2147483647', [ASkip + 1])
  else if ATake > 0 then
    Result := Format(' ROWS %d', [ATake])
  else
    Result := '';
end;

function TInterBaseDialectImpl.MaxParams: Integer;
begin
  // InterBase 15 answers a statement with more than about 1055 parameters wrongly, without an error: the
  // conditions on the parameters between the first and the 1056th are ignored (checked with an OR chain and
  // with IN lists, ascending or not). The server's own limit is higher (8000 integers, fewer text values,
  // then "block size exceeds implementation restriction"), but it is of no use.
  Result := 1000;
end;

function TInterBaseDialectImpl.MaxInListItems: Integer;
begin
  // the server's own limit is 1500, but a statement is limited to 1000 parameters anyway, see MaxParams
  Result := 0;
end;

function TInterBaseDialectImpl.MaxNameLength: Integer;
begin
  // measured: 2020 took 68, 15 refused 68 and took 67
  if FMajor >= 15 then
    Result := 67
  else
    Result := 68;
end;

function TInterBaseDialectImpl.UtcNow: string;
begin
  raise ETypedSqlError.Create('TSql.UtcNow cannot be used on InterBase: InterBase cannot tell its client the ' +
    'time in UTC. On InterBase, pass the time as a parameter instead.');
end;

function TInterBaseDialectImpl.KeyGeneratorQuery(const AGenerator: string): string;
begin
  Result := 'SELECT GEN_ID(' + QuoteName(AGenerator) + ', 1) FROM RDB$DATABASE';
end;

function TInterBaseDialectImpl.AllowsExplicitKeys: Boolean;
begin
  // a trigger guarded by IS NULL keeps a key that is given; one that is not is found by the metadata
  // reader and refused where the key is assigned
  Result := True;
end;

function TInterBaseDialectImpl.NamesAreCaseSensitive: Boolean;
begin
  Result := True;
end;

function TInterBaseDialectImpl.JsonListsExist: Boolean;
begin
  Result := False;
end;

function TInterBaseDialectImpl.JsonListSource(const AParamName, AListType: string): string;
begin
  raise ETypedSqlError.Create('InterBase cannot unpack a list from one parameter.');
end;

function TInterBaseDialectImpl.TryJsonListType(const AParams: TArray<TSqlParam>; const AColumn: TSqlColumnInfo;
  out AType: string): Boolean;
begin
  AType := '';
  Result := False;
end;

function TInterBaseDialectImpl.JsonDateTime(const AMoment: TDateTime): string;
begin
  raise ETypedSqlError.Create('InterBase cannot unpack a list from one parameter.');
end;

function TInterBaseDialectImpl.TryReadTable(const ARunner: ISqlQueryRunner; const ATableName: string;
  out AInfo: TSqlTableInfo; out ACacheable: Boolean): Boolean;
begin
  AInfo := Default(TSqlTableInfo);
  // InterBase has no connection-private tables: what one connection sees, all do
  ACacheable := True;
  Result := False;
  // names are CHAR columns, padded with blanks; the real name: the one written wins over another
  // that differs only in case
  var List := ARunner.OpenQuery('SELECT RDB$RELATION_NAME FROM RDB$RELATIONS ' +
    'WHERE UPPER(RDB$RELATION_NAME) = UPPER(CAST(:p1 AS VARCHAR(255)))', [ATableName]);
  try
    while not List.Eof do
    begin
      var Found := TrimRight(List.Fields[0].AsString);
      if (AInfo.Name = '') or (Found = ATableName) then
        AInfo.Name := Found;
      List.Next;
    end;
  finally
    List.Free;
  end;
  if AInfo.Name = '' then
    Exit;

  // a domain is read as the type behind it; InterBase has no identity columns
  var Columns := ARunner.OpenQuery('SELECT rf.RDB$FIELD_NAME, f.RDB$FIELD_TYPE, ' +
    'COALESCE(f.RDB$FIELD_SUB_TYPE, 0), COALESCE(f.RDB$FIELD_SCALE, 0), COALESCE(f.RDB$FIELD_LENGTH, 0), ' +
    'COALESCE(f.RDB$FIELD_PRECISION, 0), COALESCE(f.RDB$CHARACTER_LENGTH, 0), ' +
    'CASE WHEN COALESCE(rf.RDB$NULL_FLAG, 0) = 1 OR COALESCE(f.RDB$NULL_FLAG, 0) = 1 THEN 1 ELSE 0 END, ' +
    'CASE WHEN f.RDB$COMPUTED_SOURCE IS NOT NULL THEN 1 ELSE 0 END ' +
    'FROM RDB$RELATION_FIELDS rf JOIN RDB$FIELDS f ON f.RDB$FIELD_NAME = rf.RDB$FIELD_SOURCE ' +
    'WHERE rf.RDB$RELATION_NAME = CAST(:p1 AS VARCHAR(255)) ORDER BY rf.RDB$FIELD_POSITION', [AInfo.Name]);
  try
    while not Columns.Eof do
    begin
      var Column := InterBaseColumnInfo(TrimRight(Columns.Fields[0].AsString), Columns.Fields[1].AsInteger,
        Columns.Fields[2].AsInteger, Columns.Fields[3].AsInteger, Columns.Fields[4].AsInteger,
        Columns.Fields[5].AsInteger, Columns.Fields[6].AsInteger);
      Column.Nullable := Columns.Fields[7].AsInteger = 0;
      Column.Computed := Columns.Fields[8].AsInteger = 1;
      AInfo.Columns := AInfo.Columns + [Column];
      Columns.Next;
    end;
  finally
    Columns.Free;
  end;
  if Length(AInfo.Columns) = 0 then
    Exit;

  // the key is filled by a BEFORE INSERT trigger from a generator: found from the source of the
  // triggers that are active, in the order they fire
  var Sources: TArray<string> := nil;
  var Triggers := ARunner.OpenQuery('SELECT RDB$TRIGGER_SOURCE FROM RDB$TRIGGERS ' +
    'WHERE RDB$RELATION_NAME = CAST(:p1 AS VARCHAR(255)) AND RDB$TRIGGER_TYPE = 1 ' +
    'AND COALESCE(RDB$TRIGGER_INACTIVE, 0) = 0 ORDER BY RDB$TRIGGER_SEQUENCE', [AInfo.Name]);
  try
    while not Triggers.Eof do
    begin
      Sources := Sources + [Triggers.Fields[0].AsString];
      Triggers.Next;
    end;
  finally
    Triggers.Free;
  end;
  for var I := 0 to High(AInfo.Columns) do
    for var Source in Sources do
    begin
      var Generator: string;
      var Guarded: Boolean;
      if InterBaseTriggerKey(Source, AInfo.Columns[I].Name, Generator, Guarded) then
      begin
        AInfo.Columns[I].Identity := True;
        AInfo.Columns[I].KeyGenerator := Generator;
        AInfo.Columns[I].KeyOverwritten := not Guarded;
        Break;
      end;
    end;
  Result := True;
end;

function InterBaseDialect(AMajorVersion: Integer): ISqlDialect;
begin
  Result := TInterBaseDialectImpl.Create(AMajorVersion);
end;

initialization
  GReservedSet := TDictionary<string, Boolean>.Create(TIStringComparer.Ordinal);
  for var Word in ReservedWords.Split([' '], TStringSplitOptions.ExcludeEmpty) do
    GReservedSet.AddOrSetValue(Word, True);

finalization
  GReservedSet.Free;

end.
