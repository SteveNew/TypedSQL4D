{*
 * TypedSql.Metadata
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TSqlColumnInfo, TSqlTableInfo, ISqlMetadataSource, TSqlMemoryMetadata — column metadata used while rendering.
 *}

unit TypedSql.Metadata;

interface

uses
  System.SysUtils, System.SyncObjs, System.Generics.Collections, Data.DB;

type
  /// <summary>Metadata for one column.</summary>
  TSqlColumnInfo = record
    /// <summary>Column name with the casing used by the database.</summary>
    Name: string;
    /// <summary>Parameter type that matches the column.</summary>
    DataType: TFieldType;
    /// <summary>String length; 0 on a string column means unbounded.</summary>
    Size: Integer;
    /// <summary>Decimal precision.</summary>
    Precision: Integer;
    /// <summary>Decimal scale.</summary>
    Scale: Integer;
    /// <summary>True when the column accepts NULL.</summary>
    Nullable: Boolean;
    /// <summary>True when the database assigns the value.</summary>
    Identity: Boolean;
    /// <summary>True for computed columns.</summary>
    Computed: Boolean;
    /// <summary>The longest text, in UTF-16 units, that may be written to a column whose database
    /// does not enforce a length itself but which could not be read back beyond it; 0 means no
    /// limit.</summary>
    MaxLength: Integer;
    /// <summary>Not empty when values compared with or assigned to the column must be cast to
    /// this type, because the driver's parameter type would not match it exactly.</summary>
    CastType: string;
    /// <summary>Not empty when the server's time compared with the column must be cast to this
    /// type, so that it is rounded as a time stored in the column is.</summary>
    ClockCastType: string;
    /// <summary>True when the declared type does not fix what is stored, as in SQLite: schema
    /// validation then accepts the typed columns the stored values fit.</summary>
    FlexibleStorage: Boolean;
    /// <summary>Not empty when a trigger of the table fills the column from this generator while it is
    /// NULL (InterBase, which has no identity columns): the new key can then be fetched before the insert.</summary>
    KeyGenerator: string;
    /// <summary>True when the trigger fills the column even when a value is given, so that a value
    /// written to it is lost and a fetched key could not be trusted.</summary>
    KeyOverwritten: Boolean;
  end;

  /// <summary>Metadata for one table or view.</summary>
  TSqlTableInfo = record
    /// <summary>Table name.</summary>
    Name: string;
    /// <summary>The columns of the table.</summary>
    Columns: TArray<TSqlColumnInfo>;
    /// <summary>Finds a column by name, ignoring case.</summary>
    function TryGetColumn(const AName: string; out AColumn: TSqlColumnInfo): Boolean;
    /// <summary>Finds the identity column, if the table has one.</summary>
    function TryGetIdentity(out AColumn: TSqlColumnInfo): Boolean;
  end;

  /// <summary>Supplies table metadata while a statement is rendered.</summary>
  ISqlMetadataSource = interface
    ['{7B0C6E1A-3D55-4B7E-9C1F-2A8E5D0F4B61}']
    /// <summary>Returns False when nothing is known about the table.</summary>
    function TryGetTable(const ATableName: string; out AInfo: TSqlTableInfo): Boolean;
  end;

  /// <summary>Metadata supplied by the program itself, held in memory.</summary>
  TSqlMemoryMetadata = class(TInterfacedObject, ISqlMetadataSource)
  private
    FTables: TDictionary<string, TSqlTableInfo>;
  public
    /// <summary>Creates an empty source.</summary>
    constructor Create;
    /// <summary>Frees the source.</summary>
    destructor Destroy; override;
    /// <summary>Adds or replaces the metadata of a table.</summary>
    procedure Add(const AInfo: TSqlTableInfo);
    /// <summary>Looks a table up by name, ignoring case.</summary>
    function TryGetTable(const ATableName: string; out AInfo: TSqlTableInfo): Boolean;
  end;

  /// <summary>A metadata source that also knows whether its database can unpack a long IsIn list
  /// from one JSON parameter. Without it, rendering assumes that it can.</summary>
  ISqlListSupport = interface
    ['{8E41B7A2-6C03-4F59-AD18-72B9E5C4F036}']
    /// <summary>False when long lists must be sent as one parameter per value.</summary>
    function SupportsJsonLists: Boolean;
  end;

  /// <summary>Runs a metadata query on the connection being used; supplied by an adapter.</summary>
  ISqlQueryRunner = interface
    ['{A41D7C58-2E96-4B03-8F1A-6C9D0B5E7A32}']
    /// <summary>An open dataset for the query, with :name parameters bound in order. The caller
    /// frees it.</summary>
    function OpenQuery(const ASql: string; const AParams: array of Variant): TDataSet;
  end;

  /// <summary>A runner that can also answer a one-value query more cheaply than by opening a
  /// dataset. Dialects use it for the questions asked on every statement.</summary>
  ISqlDirectQueryRunner = interface(ISqlQueryRunner)
    ['{5C2F8A17-9E43-4D6B-B0A8-3F71C4E9D256}']
    /// <summary>Runs the query, with :name parameters bound in order. False when this connection
    /// cannot be asked directly: use OpenQuery then. AHasRow tells whether there was a row and
    /// AValue holds its first column.</summary>
    function TryFirstValue(const ASql: string; const AParams: array of Variant; out AHasRow: Boolean;
      out AValue: string): Boolean;
  end;

  /// <summary>Reads one table from a database. ACacheable: False when the answer only holds for
  /// the connection that asked, such as a temporary table.</summary>
  TSqlTableLoader = reference to function(const ATableName: string; out AInfo: TSqlTableInfo;
    out ACacheable: Boolean): Boolean;

  /// <summary>The process-wide metadata cache. This is global mutable state by design (§9);
  /// access is guarded by a lock.</summary>
  TSqlMetadataCache = class
  private
    class var FLock: TCriticalSection;
    class var FTables: TDictionary<string, TSqlTableInfo>;
    class var FFlags: TDictionary<string, Boolean>;
    class var FGeneration: Integer;
    class constructor CreateCache;
    class destructor DestroyCache;
    class function TryGet(const AKey: string; out AInfo: TSqlTableInfo; out AGeneration: Integer): Boolean; static;
    class procedure Store(const AKey: string; const AInfo: TSqlTableInfo; AGeneration: Integer); static;
  public
    /// <summary>Forgets everything; call after the schema changed while the program runs.</summary>
    class procedure Clear; static;
    /// <summary>A yes-or-no fact about a database: loaded on first use and remembered until
    /// Clear. An empty key is never remembered.</summary>
    class function Flag(const AKey: string; const ALoad: TFunc<Boolean>): Boolean; static;
  end;

  /// <summary>Metadata read on demand from a database and shared through the cache.</summary>
  TSqlCachedMetadata = class(TInterfacedObject, ISqlMetadataSource)
  private
    FKey: string;
    FLoader: TSqlTableLoader;
  public
    /// <summary>AKey identifies the database; an empty key never caches.</summary>
    constructor Create(const AKey: string; const ALoader: TSqlTableLoader);
    /// <summary>Looks a table up, loading it on first use.</summary>
    function TryGetTable(const ATableName: string; out AInfo: TSqlTableInfo): Boolean;
  end;

/// <summary>Cache key of a database; empty for databases that must not be cached.</summary>
function SqlMetadataKey(const AKind, AServer, ADatabase, AUser: string): string;

implementation

function TSqlTableInfo.TryGetColumn(const AName: string; out AColumn: TSqlColumnInfo): Boolean;
begin
  for var Column in Columns do
    if SameText(Column.Name, AName) then
    begin
      AColumn := Column;
      Exit(True);
    end;
  AColumn := Default(TSqlColumnInfo);
  Result := False;
end;

function TSqlTableInfo.TryGetIdentity(out AColumn: TSqlColumnInfo): Boolean;
begin
  for var Column in Columns do
    if Column.Identity then
    begin
      AColumn := Column;
      Exit(True);
    end;
  AColumn := Default(TSqlColumnInfo);
  Result := False;
end;

constructor TSqlMemoryMetadata.Create;
begin
  inherited Create;
  FTables := TDictionary<string, TSqlTableInfo>.Create;
end;

destructor TSqlMemoryMetadata.Destroy;
begin
  FTables.Free;
  inherited;
end;

procedure TSqlMemoryMetadata.Add(const AInfo: TSqlTableInfo);
begin
  FTables.AddOrSetValue(AnsiLowerCase(AInfo.Name), AInfo);
end;

function TSqlMemoryMetadata.TryGetTable(const ATableName: string; out AInfo: TSqlTableInfo): Boolean;
begin
  Result := FTables.TryGetValue(AnsiLowerCase(ATableName), AInfo);
  if not Result then
    AInfo := Default(TSqlTableInfo);
end;

class constructor TSqlMetadataCache.CreateCache;
begin
  FLock := TCriticalSection.Create;
  FTables := TDictionary<string, TSqlTableInfo>.Create;
  FFlags := TDictionary<string, Boolean>.Create;
end;

class destructor TSqlMetadataCache.DestroyCache;
begin
  FFlags.Free;
  FTables.Free;
  FLock.Free;
end;

class function TSqlMetadataCache.TryGet(const AKey: string; out AInfo: TSqlTableInfo;
  out AGeneration: Integer): Boolean;
begin
  FLock.Enter;
  try
    AGeneration := FGeneration;
    Result := FTables.TryGetValue(AKey, AInfo);
  finally
    FLock.Leave;
  end;
end;

class procedure TSqlMetadataCache.Store(const AKey: string; const AInfo: TSqlTableInfo;
  AGeneration: Integer);
begin
  FLock.Enter;
  try
    // something loaded before a Clear is already stale
    if AGeneration = FGeneration then
      FTables.AddOrSetValue(AKey, AInfo);
  finally
    FLock.Leave;
  end;
end;

class procedure TSqlMetadataCache.Clear;
begin
  FLock.Enter;
  try
    Inc(FGeneration);
    FTables.Clear;
    FFlags.Clear;
  finally
    FLock.Leave;
  end;
end;

class function TSqlMetadataCache.Flag(const AKey: string; const ALoad: TFunc<Boolean>): Boolean;
begin
  if AKey = '' then
    Exit(ALoad());
  var Generation: Integer;
  FLock.Enter;
  try
    if FFlags.TryGetValue(AKey, Result) then
      Exit;
    Generation := FGeneration;
  finally
    FLock.Leave;
  end;
  // loaded outside the lock, like a table
  Result := ALoad();
  FLock.Enter;
  try
    if Generation = FGeneration then
      FFlags.AddOrSetValue(AKey, Result);
  finally
    FLock.Leave;
  end;
end;

constructor TSqlCachedMetadata.Create(const AKey: string; const ALoader: TSqlTableLoader);
begin
  inherited Create;
  FKey := AKey;
  FLoader := ALoader;
end;

function TSqlCachedMetadata.TryGetTable(const ATableName: string; out AInfo: TSqlTableInfo): Boolean;
begin
  var Cacheable: Boolean;
  if FKey = '' then
    Exit(FLoader(ATableName, AInfo, Cacheable));
  var Entry := FKey + #0 + AnsiLowerCase(ATableName);
  var Generation: Integer;
  if TSqlMetadataCache.TryGet(Entry, AInfo, Generation) then
    Exit(True);
  // loaded outside the lock: a slow database must not block other connections
  Cacheable := True;
  Result := FLoader(ATableName, AInfo, Cacheable);
  if Result and Cacheable then
    TSqlMetadataCache.Store(Entry, AInfo, Generation);
end;

function SqlMetadataKey(const AKind, AServer, ADatabase, AUser: string): string;
begin
  var Database := ADatabase;
  if SameText(AKind, 'SQLite') then
  begin
    // every in-memory or temporary database is private to its connection
    if (Database = '') or SameText(Database, ':memory:') or Database.StartsWith('file::memory:', True) or
      (Pos('mode=memory', LowerCase(Database)) > 0) then
      Exit('');
    if not Database.StartsWith('file:', True) then
      Database := ExpandFileName(Database);
  end
  else if Database = '' then
    Exit('');
  Result := AnsiLowerCase(AKind + '|' + AServer + '|' + Database + '|' + AUser);
end;

end.
