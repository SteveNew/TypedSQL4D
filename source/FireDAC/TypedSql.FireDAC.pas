{*
 * TypedSql.FireDAC
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TSqlFireDAC — moves rendered statements into TFDQuery and executes them.
 *}

unit TypedSql.FireDAC;

interface

uses
  System.SysUtils, System.Variants, Data.DB, Data.FmtBcd,
  FireDAC.Stan.Intf, FireDAC.Stan.Option, FireDAC.Stan.Param, FireDAC.Stan.Def, FireDAC.DatS,
  FireDAC.Comp.Client, FireDAC.Phys.Intf, FireDAC.Phys.SQLiteDef,
  TypedSql.Statement, TypedSql.Dialects, TypedSql.Metadata, TypedSql.Expressions, TypedSql.Prepared;

type
  /// <summary>Runs TypedSQL4D statements through FireDAC.</summary>
  TSqlFireDAC = class
  private
    class function DialectOf(const AConnection: TFDCustomConnection): ISqlDialect; static;
    class function NewQuery(const AConnection: TFDCustomConnection): TFDQuery; static;
    class procedure OpenResult(const AQuery: TFDQuery; const AName: string); static;
    class function MetadataFor(const AConnection: TFDCustomConnection;
      const ADialect: ISqlDialect): ISqlMetadataSource; static;
    class procedure Configure(const AQuery: TFDQuery; const ADialect: ISqlDialect); static;
    class function DriverParam(const AParam: TSqlParam; const ADialect: ISqlDialect): TSqlParam; static;
    class function ForDriver(const AStatement: TSqlStatement; const ADialect: ISqlDialect): TSqlStatement; static;
    class function SameShape(const AQuery: TFDQuery; const AStatement: TSqlStatement): Boolean; static;
    class procedure AssignStatement(const AQuery: TFDQuery; const AStatement: TSqlStatement); static;
  public
    /// <summary>The dialect statements are rendered in for this connection. For Firebird it follows the
    /// server's version, which FireDAC knows from connecting, so that the limits of 3.0, 4.0 and 5.0 apply. For
    /// InterBase it is 2020 or 15.</summary>
    class function Dialect(const AConnection: TFDCustomConnection): ISqlDialect; static;
    /// <summary>Sets SQL and parameters on an existing query, which is closed if open. Calling it
    /// again with a statement of the same shape only assigns the new values, so the query stays
    /// prepared.</summary>
    class procedure Apply(const AQuery: TFDQuery; const ABuilder: ISqlStatement); static;
    /// <summary>Like Apply, for a statement that uses TSql.Param placeholders and runs many times: the
    /// statement is rendered and prepared once, and the returned handle sets the values before each run
    /// of the query (Query.ExecSQL or Query.Open). The query belongs to the caller and must not be
    /// given another statement while the handle is used.</summary>
    class function Prepare(const AQuery: TFDQuery; const ABuilder: ISqlStatement): TSqlPrepared; static;
    /// <summary>Creates, applies and opens a query. The caller frees it.</summary>
    class function Open(const AConnection: TFDCustomConnection; const ABuilder: ISqlStatement): TFDQuery; static;
    /// <summary>Runs a statement and returns the number of rows affected.</summary>
    class function Execute(const AConnection: TFDCustomConnection; const ABuilder: ISqlStatement): Integer; static;
    /// <summary>Inserts one row and returns its new key.</summary>
    class function InsertReturningKey(const AConnection: TFDCustomConnection;
      const AInsert: ISqlInsert): Variant; static;
    /// <summary>Column metadata of the connection's database, read on demand and cached. It uses
    /// the connection, so use it only while the connection exists.</summary>
    class function Metadata(const AConnection: TFDCustomConnection): ISqlMetadataSource; static;
  end;

implementation

uses
  FireDAC.Phys.SQLiteWrapper;

type
  /// What Prepare returns: assigns values to the parameters of the query it prepared.
  TFireDACPrepared = class(TSqlPreparedBase)
  private
    FQuery: TFDQuery;
    FDialect: ISqlDialect;
    FParamObjects: TArray<TFDParam>;
    FParamIndexes: TArray<Integer>;
    FConvert: TArray<Boolean>;
    function ParamAt(AIndex: Integer): TFDParam;
  protected
    procedure AssignValue(AIndex: Integer; const AValue: Variant); override;
    procedure AssignNull(AIndex: Integer); override;
    procedure RunExecSQL; override;
    procedure RunOpen; override;
  public
    constructor Create(const AQuery: TFDQuery; const ADialect: ISqlDialect; const AStatement: TSqlStatement);
  end;

  /// Runs the dialect's metadata queries on the user's connection.
  TFireDACRunner = class(TInterfacedObject, ISqlQueryRunner, ISqlDirectQueryRunner)
  private
    FConnection: TFDCustomConnection;
  public
    constructor Create(const AConnection: TFDCustomConnection);
    function OpenQuery(const ASql: string; const AParams: array of Variant): TDataSet;
    function TryFirstValue(const ASql: string; const AParams: array of Variant; out AHasRow: Boolean;
      out AValue: string): Boolean;
  end;

constructor TFireDACRunner.Create(const AConnection: TFDCustomConnection);
begin
  inherited Create;
  FConnection := AConnection;
end;

function TFireDACRunner.OpenQuery(const ASql: string; const AParams: array of Variant): TDataSet;
begin
  var Query := TFDQuery.Create(nil);
  try
    Query.Connection := FConnection;
    Query.ResourceOptions.MacroCreate := False;
    Query.ResourceOptions.MacroExpand := False;
    Query.ResourceOptions.EscapeExpand := False;
    // metadata must be complete whatever row limit the connection has
    Query.FetchOptions.Mode := fmAll;
    Query.FetchOptions.RecsMax := -1;
    Query.FetchOptions.RecsSkip := -1;
    Query.SQL.Text := ASql;
    for var I := 0 to High(AParams) do
      Query.ParamByName('p' + IntToStr(I + 1)).AsWideString := VarToStr(AParams[I]);
    Query.Open;
  except
    Query.Free;
    raise;
  end;
  Result := Query;
end;

/// Runs on the native SQLite handle: a TFDQuery for every such question costs far more than the
/// question itself. Other drivers, and a connection not yet open, are left to OpenQuery.
function TFireDACRunner.TryFirstValue(const ASql: string; const AParams: array of Variant;
  out AHasRow: Boolean; out AValue: string): Boolean;
begin
  AHasRow := False;
  AValue := '';
  if not FConnection.Connected or (FConnection.CliObj = nil) or
    not (TObject(FConnection.CliObj) is TSQLiteDatabase) then
    Exit(False);
  // the values must live as long as the statement, which refers to them
  var Texts: TArray<string>;
  SetLength(Texts, Length(AParams));
  var Statement := TSQLiteStatement.Create(TSQLiteDatabase(FConnection.CliObj));
  try
    Statement.Prepare(ASql);
    for var I := 0 to High(AParams) do
    begin
      Texts[I] := VarToStr(AParams[I]);
      var Bind := TSQLiteBind.Create(Statement.Params);
      Bind.Index := I;             // the wrapper counts from 0
      Bind.ExtDataType := etUString;
      Bind.SetData(PWideChar(Texts[I]), Length(Texts[I]));
    end;
    var Column := TSQLiteColumn.Create(Statement.Columns);
    Column.Index := 0;
    Column.ExtDataType := etUString;
    Statement.Execute;
    AHasRow := Statement.Fetch;
    if AHasRow then
    begin
      var Data: Pointer := nil;
      var Size := 0;
      if Column.GetData(Data, Size) then
        SetString(AValue, PWideChar(Data), Size);
    end;
  finally
    Statement.Free;
  end;
  Result := True;
end;

const
  // The mapping rules an SQLite query needs. FireDAC applies them forwards to results and
  // backwards to parameters, where the first rule with a matching target wins: so every "stays as
  // it is" rule must precede the conversions into the same type.
  KeptTypes: array[0..3] of TFDDataType = (dtWideString, dtWideMemo, dtWideHMemo, dtInt64);
  // ANSI text types lose characters; narrow integer types would silently wrap 64-bit values
  ReadAs: array[0..8, 0..1] of TFDDataType = (
    (dtAnsiString, dtWideString), (dtMemo, dtWideMemo), (dtHMemo, dtWideHMemo),
    (dtSByte, dtInt64), (dtByte, dtInt64), (dtInt16, dtInt64), (dtUInt16, dtInt64),
    (dtInt32, dtInt64), (dtUInt32, dtInt64));
  RuleCount = Length(KeptTypes) + 9;

procedure RuleTypes(AIndex: Integer; out ASource, ATarget: TFDDataType);
begin
  if AIndex < Length(KeptTypes) then
  begin
    ASource := KeptTypes[AIndex];
    ATarget := KeptTypes[AIndex];
  end
  else
  begin
    ASource := ReadAs[AIndex - Length(KeptTypes), 0];
    ATarget := ReadAs[AIndex - Length(KeptTypes), 1];
  end;
end;

/// True when the rules are already in place, ahead of any others.
function HasSQLiteRules(const AOptions: TFDFormatOptions): Boolean;
begin
  if not AOptions.OwnMapRules or (AOptions.MapRules.Count < RuleCount) then
    Exit(False);
  for var I := 0 to RuleCount - 1 do
  begin
    var Source, Target: TFDDataType;
    RuleTypes(I, Source, Target);
    if (AOptions.MapRules[I].SourceDataType <> Source) or (AOptions.MapRules[I].TargetDataType <> Target) then
      Exit(False);
  end;
  Result := True;
end;

type
  /// What the adapter does differently for one database: the same steps for every database, the
  /// differences here and chosen once, by RulesFor.
  TFireDACRules = class
  public
    /// Prepares a query before it runs.
    class procedure Configure(const AQuery: TFDQuery); virtual;
    /// True when DriverParam can change the parameters of a statement.
    class function ChangesParams: Boolean; virtual;
    /// A parameter as the driver wants it.
    class function DriverParam(const AParam: TSqlParam): TSqlParam; virtual;
    /// True when the driver needs the value of this parameter converted whenever it is set.
    class function ConvertsParam(const AParam: TSqlParam): Boolean; virtual;
    /// The key under which the metadata of a connection is cached.
    class function MetadataKey(const AConnection: TFDCustomConnection; const ADialect: ISqlDialect;
      const ARunner: ISqlQueryRunner; const AServer, AUser: string): string; virtual; abstract;
  end;
  TFireDACRulesClass = class of TFireDACRules;

  TSQLiteRules = class(TFireDACRules)
  public
    class procedure Configure(const AQuery: TFDQuery); override;
    class function MetadataKey(const AConnection: TFDCustomConnection; const ADialect: ISqlDialect;
      const ARunner: ISqlQueryRunner; const AServer, AUser: string): string; override;
  end;

  TSqlServerRules = class(TFireDACRules)
  public
    class function ChangesParams: Boolean; override;
    class function DriverParam(const AParam: TSqlParam): TSqlParam; override;
    class function ConvertsParam(const AParam: TSqlParam): Boolean; override;
    class function MetadataKey(const AConnection: TFDCustomConnection; const ADialect: ISqlDialect;
      const ARunner: ISqlQueryRunner; const AServer, AUser: string): string; override;
  end;

  TPostgreSqlRules = class(TFireDACRules)
  public
    class procedure Configure(const AQuery: TFDQuery); override;
    class function ChangesParams: Boolean; override;
    class function DriverParam(const AParam: TSqlParam): TSqlParam; override;
    class function MetadataKey(const AConnection: TFDCustomConnection; const ADialect: ISqlDialect;
      const ARunner: ISqlQueryRunner; const AServer, AUser: string): string; override;
  end;

  TFirebirdRules = class(TFireDACRules)
  public
    class function MetadataKey(const AConnection: TFDCustomConnection; const ADialect: ISqlDialect;
      const ARunner: ISqlQueryRunner; const AServer, AUser: string): string; override;
  end;

  TInterBaseRules = class(TFireDACRules)
  public
    class function MetadataKey(const AConnection: TFDCustomConnection; const ADialect: ISqlDialect;
      const ARunner: ISqlQueryRunner; const AServer, AUser: string): string; override;
  end;

/// The current database of a SQL Server connection. The driver follows USE and answers without a
/// round trip; a MetaCurCatalog setting would only repeat itself, so then the server is asked.
function CurrentDatabaseOf(const AConnection: TFDCustomConnection; const ADialect: ISqlDialect;
  const ARunner: ISqlQueryRunner): string;
begin
  Result := '';
  if AConnection.Connected and (AConnection.ResultConnectionDef.Params.Values['MetaCurCatalog'] = '') then
    Result := AConnection.CurrentCatalog;
  if Result = '' then
    Result := ADialect.CurrentDatabase(ARunner);
end;

class procedure TFireDACRules.Configure(const AQuery: TFDQuery);
begin
end;

class function TFireDACRules.ChangesParams: Boolean;
begin
  Result := False;
end;

class function TFireDACRules.DriverParam(const AParam: TSqlParam): TSqlParam;
begin
  Result := AParam;
end;

class function TFireDACRules.ConvertsParam(const AParam: TSqlParam): Boolean;
begin
  Result := False;
end;

class procedure TSQLiteRules.Configure(const AQuery: TFDQuery);
begin
  var Options := AQuery.FormatOptions;
  if HasSQLiteRules(Options) then
    Exit;
  if not Options.OwnMapRules then
  begin
    Options.OwnMapRules := True;
    Options.MapRules.Assign(AQuery.Connection.FormatOptions.MapRules);
  end;
  // placed first, so that rules of the connection or the query cannot damage values
  for var I := 0 to RuleCount - 1 do
  begin
    var Source, Target: TFDDataType;
    RuleTypes(I, Source, Target);
    var Rule := Options.MapRules.Add;
    Rule.SourceDataType := Source;
    Rule.TargetDataType := Target;
    Rule.Index := I;
  end;
end;

class function TSQLiteRules.MetadataKey(const AConnection: TFDCustomConnection; const ADialect: ISqlDialect;
  const ARunner: ISqlQueryRunner; const AServer, AUser: string): string;
begin
  // the file really opened, because a relative path names another file once the current directory
  // has changed
  Result := SqlMetadataKey('SQLite', '', ADialect.DatabaseFile(ARunner), AUser);
end;

class function TSqlServerRules.ChangesParams: Boolean;
begin
  Result := True;
end;

class function TSqlServerRules.DriverParam(const AParam: TSqlParam): TSqlParam;
begin
  Result := AParam;
  // converted here, so that every driver rounds a Double to the column's scale alike
  if (Result.DataType = ftFMTBcd) and (VarType(Result.Value) in [varSingle, varDouble]) then
    Result.Value := VarFMTBcdCreate(StrToBcd(SqlDecimalText(Result.Value, Result.Scale), TFormatSettings.Invariant));
  var Text := '';
  if not VarIsNull(Result.Value) then
    Text := VarToStr(Result.Value);
  // FireDAC rejects sized strings beyond these limits; unbounded ones must be memos
  if (Result.DataType in [ftWideString, ftFixedWideChar]) and ((Result.Size = 0) or (Length(Text) > 4000)) then
  begin
    Result.DataType := ftWideMemo;
    Result.Size := 0;
  end
  else if (Result.DataType in [ftString, ftFixedChar]) and ((Result.Size = 0) or (Length(Text) > 8000)) then
  begin
    Result.DataType := ftMemo;
    Result.Size := 0;
  end;
end;

class function TSqlServerRules.ConvertsParam(const AParam: TSqlParam): Boolean;
begin
  // only a decimal has a value the driver needs converted
  Result := AParam.DataType = ftFMTBcd;
end;

class function TSqlServerRules.MetadataKey(const AConnection: TFDCustomConnection; const ADialect: ISqlDialect;
  const ARunner: ISqlQueryRunner; const AServer, AUser: string): string;
begin
  // the current database, because after USE the connection's settings still name the old one
  Result := SqlMetadataKey('SqlServer', AServer, CurrentDatabaseOf(AConnection, ADialect, ARunner), AUser);
end;

class procedure TPostgreSqlRules.Configure(const AQuery: TFDQuery);
begin
  // a timestamptz would arrive converted to the time zone of this PC; the session is in UTC, so the
  // plain timestamp is the UTC moment. Delphi 11 has no such type: its driver already reads a plain timestamp.
  {$IF CompilerVersion >= 36.0}
  var Options := AQuery.FormatOptions;
  if Options.OwnMapRules and (Options.MapRules.Count > 0) and
    (Options.MapRules[0].SourceDataType = dtDateTimeStampOff) and
    (Options.MapRules[0].TargetDataType = dtDateTimeStamp) then
    Exit;
  if not Options.OwnMapRules then
  begin
    Options.OwnMapRules := True;
    Options.MapRules.Assign(AQuery.Connection.FormatOptions.MapRules);
  end;
  var Rule := Options.MapRules.Add;
  Rule.SourceDataType := dtDateTimeStampOff;
  Rule.TargetDataType := dtDateTimeStamp;
  Rule.Index := 0;
  {$IFEND}
end;

class function TPostgreSqlRules.ChangesParams: Boolean;
begin
  Result := True;
end;

class function TPostgreSqlRules.DriverParam(const AParam: TSqlParam): TSqlParam;
begin
  Result := AParam;
  // FireDAC rejects a text longer than the size it was given: an unbounded or long one must be a memo
  var Text := '';
  if not VarIsNull(Result.Value) then
    Text := VarToStr(Result.Value);
  if (Result.DataType in [ftWideString, ftFixedWideChar, ftString, ftFixedChar]) and
    ((Result.Size = 0) or (Length(Text) > Result.Size)) then
  begin
    Result.DataType := ftWideMemo;
    Result.Size := 0;
  end;
end;

class function TPostgreSqlRules.MetadataKey(const AConnection: TFDCustomConnection; const ADialect: ISqlDialect;
  const ARunner: ISqlQueryRunner; const AServer, AUser: string): string;
begin
  // from the connection's settings, so that nothing is asked of the server: a PostgreSQL connection cannot
  // change its database. The search path is not part of the key: a program that switches it on one
  // connection has to qualify its table names.
  var Params := AConnection.ResultConnectionDef.Params;
  Result := SqlMetadataKey('PostgreSQL', AServer + ':' + Params.Values['Port'], Params.Values['Database'], AUser);
end;

class function TFirebirdRules.MetadataKey(const AConnection: TFDCustomConnection; const ADialect: ISqlDialect;
  const ARunner: ISqlQueryRunner; const AServer, AUser: string): string;
begin
  // from the connection's settings, so that nothing is asked of the server: a connection cannot change
  // its database. The database is a path or an alias, and the server may be empty (embedded).
  var Params := AConnection.ResultConnectionDef.Params;
  Result := SqlMetadataKey('Firebird', AServer + ':' + Params.Values['Port'], Params.Values['Database'], AUser);
end;

class function TInterBaseRules.MetadataKey(const AConnection: TFDCustomConnection; const ADialect: ISqlDialect;
  const ARunner: ISqlQueryRunner; const AServer, AUser: string): string;
begin
  // from the connection's settings, so that nothing is asked of the server: a connection cannot change
  // its database, which is a path or an alias
  var Params := AConnection.ResultConnectionDef.Params;
  Result := SqlMetadataKey('InterBase', AServer + ':' + Params.Values['Port'], Params.Values['Database'], AUser);
end;

/// The one place that tells the databases apart.
function RulesFor(const ADialect: ISqlDialect): TFireDACRulesClass;
begin
  case ADialect.Kind of
    sdSQLite: Result := TSQLiteRules;
    sdSqlServer: Result := TSqlServerRules;
    sdPostgreSQL: Result := TPostgreSqlRules;
    sdFirebird: Result := TFirebirdRules;
    sdInterBase: Result := TInterBaseRules;
  else
    raise ETypedSqlError.Create('This database is not supported by the FireDAC adapter yet.');
  end;
end;

class function TSqlFireDAC.MetadataFor(const AConnection: TFDCustomConnection;
  const ADialect: ISqlDialect): ISqlMetadataSource;
begin
  var Runner: ISqlQueryRunner := TFireDACRunner.Create(AConnection);
  var Settings := AConnection.ResultConnectionDef.Params;
  var User := Settings.UserName;
  var Server := Settings.Values['Server'];
  var Dialect := ADialect;
  Result := TSqlConnectionMetadata.Create(ADialect, Runner,
    function: string
    begin
      Result := RulesFor(Dialect).MetadataKey(AConnection, Dialect, Runner, Server, User);
    end);
end;

class function TSqlFireDAC.Metadata(const AConnection: TFDCustomConnection): ISqlMetadataSource;
begin
  if AConnection = nil then
    raise ETypedSqlError.Create('There is no connection: pass a TFDConnection.');
  Result := MetadataFor(AConnection, DialectOf(AConnection));
end;

class function TSqlFireDAC.DialectOf(const AConnection: TFDCustomConnection): ISqlDialect;
begin
  var Definition := AConnection.ResultConnectionDef.Params;
  var Driver := Definition.DriverID;
  if SameText(Driver, 'SQLite') then
  begin
    var Format := (Definition as TFDPhysSQLiteConnectionDefParams).DateTimeFormat;
    if Format <> dtfString then
      raise ETypedSqlError.Create('SQLite connections must use DateTimeFormat=String: remove the ' +
        'DateTimeFormat setting from the connection, or set it to String.');
    Exit(SQLiteDialect);
  end;
  if SameText(Driver, 'MSSQL') then
    Exit(SqlServerDialect);
  if SameText(Driver, 'PG') then
    Exit(PostgreSQLDialect);
  if SameText(Driver, 'FB') then
  begin
    // the version is known to FireDAC from connecting: nothing is asked of the server
    if not AConnection.Connected then
      AConnection.Open;
    Exit(FirebirdDialect(AConnection.ConnectionMetaDataIntf.ServerVersion div 100000000));
  end;
  if SameText(Driver, 'IB') then
  begin
    // the version is known to FireDAC from connecting: nothing is asked of the server. InterBase 2020 is
    // version 14 and InterBase 15 is 15. The client library must be the one of the server: register it with
    // a TFDPhysIBDriverLink and its VendorLib, or FireDAC takes the first one on the path
    if not AConnection.Connected then
      AConnection.Open;
    Exit(InterBaseDialect(AConnection.ConnectionMetaDataIntf.ServerVersion div 100000000));
  end;
  raise ETypedSqlError.CreateFmt('FireDAC driver "%s" is not supported: use SQLite, MSSQL, PG, FB or IB.', [Driver]);
end;

class function TSqlFireDAC.Dialect(const AConnection: TFDCustomConnection): ISqlDialect;
begin
  if AConnection = nil then
    raise ETypedSqlError.Create('There is no connection: pass a TFDConnection.');
  Result := DialectOf(AConnection);
end;

class procedure TSqlFireDAC.Configure(const AQuery: TFDQuery; const ADialect: ISqlDialect);
begin
  // send the text exactly as rendered: FireDAC's preprocessor would read "!" and "{" as syntax
  AQuery.ResourceOptions.ParamCreate := True;
  AQuery.ResourceOptions.MacroCreate := False;
  AQuery.ResourceOptions.MacroExpand := False;
  AQuery.ResourceOptions.EscapeExpand := False;
  var Options := AQuery.FormatOptions;
  // FireDAC would otherwise cut trailing blanks off values, e.g. the padding of char(n) columns
  // that ADO returns
  Options.StrsTrim := False;
  RulesFor(ADialect).Configure(AQuery);
end;

class function TSqlFireDAC.DriverParam(const AParam: TSqlParam; const ADialect: ISqlDialect): TSqlParam;
begin
  Result := RulesFor(ADialect).DriverParam(AParam);
end;

class function TSqlFireDAC.ForDriver(const AStatement: TSqlStatement; const ADialect: ISqlDialect): TSqlStatement;
begin
  Result := AStatement;
  if not RulesFor(ADialect).ChangesParams then
    Exit;
  Result.Params := Copy(AStatement.Params);
  for var I := 0 to High(Result.Params) do
    Result.Params[I] := DriverParam(Result.Params[I], ADialect);
end;

class function TSqlFireDAC.SameShape(const AQuery: TFDQuery; const AStatement: TSqlStatement): Boolean;
begin
  // judged against the query itself: no state is kept between calls
  if (Trim(AQuery.SQL.Text) <> Trim(AStatement.Text)) or
    (AQuery.Params.Count <> Length(AStatement.Params)) then
    Exit(False);
  for var Wanted in AStatement.Params do
  begin
    var Param := AQuery.Params.FindParam(Wanted.Name);
    if (Param = nil) or (Param.DataType <> Wanted.DataType) or (Param.Size <> Wanted.Size) or
      (Param.Precision <> Wanted.Precision) or (Param.NumericScale <> Wanted.Scale) then
      Exit(False);
  end;
  Result := True;
end;

class procedure TSqlFireDAC.AssignStatement(const AQuery: TFDQuery; const AStatement: TSqlStatement);
begin
  var Reuse := SameShape(AQuery, AStatement);
  if not Reuse then
  begin
    AQuery.Unprepare;
    AQuery.SQL.Text := AStatement.Text;
  end;
  for var Wanted in AStatement.Params do
  begin
    var Param := AQuery.ParamByName(Wanted.Name);
    if not Reuse then
    begin
      Param.DataType := Wanted.DataType;
      Param.Size := Wanted.Size;
      Param.Precision := Wanted.Precision;
      Param.NumericScale := Wanted.Scale;
    end;
    if VarIsNull(Wanted.Value) then
      Param.Clear
    else
      Param.Value := Wanted.Value;
  end;
end;

class procedure TSqlFireDAC.Apply(const AQuery: TFDQuery; const ABuilder: ISqlStatement);
begin
  if (AQuery = nil) or (AQuery.Connection = nil) then
    raise ETypedSqlError.Create('The query has no Connection: assign TFDQuery.Connection first.');
  if ABuilder = nil then
    raise ETypedSqlError.Create('There is no statement to apply: pass a builder from TSql.');
  var Dialect := DialectOf(AQuery.Connection);
  // rendered before the query is touched, so that an error leaves it as it was
  var Statement := ForDriver(ABuilder.Build(Dialect, MetadataFor(AQuery.Connection, Dialect)), Dialect);
  AQuery.Close;
  Configure(AQuery, Dialect);
  AssignStatement(AQuery, Statement);
end;

constructor TFireDACPrepared.Create(const AQuery: TFDQuery; const ADialect: ISqlDialect;
  const AStatement: TSqlStatement);
begin
  inherited Create(AStatement);
  FQuery := AQuery;
  FDialect := ADialect;
  RememberSql(AQuery.SQL);
  SetLength(FParamObjects, Length(AStatement.Params));
  SetLength(FParamIndexes, Length(AStatement.Params));
  SetLength(FConvert, Length(AStatement.Params));
  for var I := 0 to High(AStatement.Params) do
  begin
    FParamObjects[I] := AQuery.ParamByName(AStatement.Params[I].Name);
    FParamIndexes[I] := FParamObjects[I].Index;
    FConvert[I] := RulesFor(ADialect).ConvertsParam(AStatement.Params[I]);
  end;
end;

/// The parameter, if the query still has the SQL and the parameter that were prepared. FireDAC keeps
/// a parameter object when the new SQL has one of the same name, so the text is compared too.
function TFireDACPrepared.ParamAt(AIndex: Integer): TFDParam;
begin
  Result := FParamObjects[AIndex];
  if not SqlUnchanged(FQuery.SQL) or (FParamIndexes[AIndex] >= FQuery.Params.Count) or
    (FQuery.Params[FParamIndexes[AIndex]] <> Result) then
    RaiseStale;
end;

procedure TFireDACPrepared.AssignValue(AIndex: Integer; const AValue: Variant);
begin
  var Param := ParamAt(AIndex);
  if FConvert[AIndex] then
  begin
    var Wanted := RenderedParam(AIndex);
    Wanted.Value := AValue;
    Param.Value := TSqlFireDAC.DriverParam(Wanted, FDialect).Value;
  end
  else
    Param.Value := AValue;
end;

procedure TFireDACPrepared.AssignNull(AIndex: Integer);
begin
  ParamAt(AIndex).Clear;
end;

procedure TFireDACPrepared.RunExecSQL;
begin
  if not SqlUnchanged(FQuery.SQL) then
    RaiseStale;
  FQuery.ExecSQL;
end;

procedure TFireDACPrepared.RunOpen;
begin
  if not SqlUnchanged(FQuery.SQL) then
    RaiseStale;
  FQuery.Close;
  FQuery.Open;
end;

class function TSqlFireDAC.Prepare(const AQuery: TFDQuery; const ABuilder: ISqlStatement): TSqlPrepared;
begin
  if (AQuery = nil) or (AQuery.Connection = nil) then
    raise ETypedSqlError.Create('The query has no Connection: assign TFDQuery.Connection first.');
  if ABuilder = nil then
    raise ETypedSqlError.Create('There is no statement to prepare: pass a builder from TSql.');
  var Dialect := DialectOf(AQuery.Connection);
  var Rendered := ABuilder.Build(Dialect, MetadataFor(AQuery.Connection, Dialect));
  var Statement := ForDriver(Rendered, Dialect);
  AQuery.Close;
  Configure(AQuery, Dialect);
  AssignStatement(AQuery, Statement);
  Result := TSqlPrepared.Create(TFireDACPrepared.Create(AQuery, Dialect, Rendered));
end;

/// Opens the batch and moves to the result the library asked for: a trigger may have returned
/// result sets of its own before it.
class procedure TSqlFireDAC.OpenResult(const AQuery: TFDQuery; const AName: string);
begin
  AQuery.FetchOptions.AutoClose := False;
  AQuery.Open;
  while AQuery.Active do
  begin
    if (AQuery.FieldCount = 1) and SameText(AQuery.Fields[0].FieldName, AName) then
      Exit;
    AQuery.NextRecordSet;
  end;
  raise ETypedSqlError.CreateFmt('The server did not return the expected result %s.', [AName]);
end;

class function TSqlFireDAC.NewQuery(const AConnection: TFDCustomConnection): TFDQuery;
begin
  if AConnection = nil then
    raise ETypedSqlError.Create('There is no connection: pass a TFDConnection.');
  Result := TFDQuery.Create(nil);
  Result.Connection := AConnection;
end;

class function TSqlFireDAC.Open(const AConnection: TFDCustomConnection; const ABuilder: ISqlStatement): TFDQuery;
begin
  Result := NewQuery(AConnection);
  try
    Apply(Result, ABuilder);
    Result.Open;
  except
    Result.Free;
    raise;
  end;
end;

class function TSqlFireDAC.Execute(const AConnection: TFDCustomConnection; const ABuilder: ISqlStatement): Integer;
begin
  var Query := NewQuery(AConnection);
  try
    if ABuilder = nil then
      raise ETypedSqlError.Create('There is no statement to run: pass a builder from TSql.');
    var Dialect := DialectOf(AConnection);
    var Statement := ForDriver(ABuilder.Build(Dialect, MetadataFor(AConnection, Dialect)), Dialect);
    var Counting := '';
    if not Supports(ABuilder, ISqlSelect) then
      Counting := Dialect.CountingStatement(Statement.Text);
    if Counting <> '' then
      Statement.Text := Counting;
    Configure(Query, Dialect);
    AssignStatement(Query, Statement);
    if Counting = '' then
    begin
      Query.ExecSQL;
      Exit(Query.RowsAffected);
    end;
    OpenResult(Query, SqlRowsResult);
    Result := Query.Fields[0].AsInteger;
  finally
    Query.Free;
  end;
end;

class function TSqlFireDAC.InsertReturningKey(const AConnection: TFDCustomConnection;
  const AInsert: ISqlInsert): Variant;
begin
  if AInsert = nil then
    raise ETypedSqlError.Create('There is no statement to run: pass TSql.InsertInto(...).');
  var Query := NewQuery(AConnection);
  try
    var Dialect := DialectOf(AConnection);
    var Statement := ForDriver(AInsert.BuildReturningKey(Dialect, MetadataFor(AConnection, Dialect)), Dialect);
    Configure(Query, Dialect);
    AssignStatement(Query, Statement);
    if (Statement.KeyQuery = '') and (Dialect.LastKeyQuery = '') then
    begin
      // SQL Server, PostgreSQL and Firebird: the statement itself returns the key
      OpenResult(Query, SqlKeyResult);
      // a trigger that replaces or cancels the insert leaves no row, or a key of 0
      if Query.IsEmpty or Query.Fields[0].IsNull or (Query.Fields[0].AsLargeInt = 0) then
        raise ETypedSqlError.Create('No new key was returned. A trigger may have replaced or cancelled the insert, ' +
          'and the row may nevertheless have been inserted: check before inserting again.');
      Exit(Query.Fields[0].AsLargeInt);
    end;
    if Statement.KeyQuery <> '' then
    begin
      // InterBase cannot return the key of an insert: the next number is taken from the generator first and
      // inserted with the row, so that no other connection can have it
      var Next: Int64 := AConnection.ExecSQLScalar(Statement.KeyQuery);
      Query.ParamByName(Statement.KeyParam).AsLargeInt := Next;
      Query.ExecSQL;
      if Query.RowsAffected <> 1 then
        raise ETypedSqlError.CreateFmt('No row was inserted (%d rows affected), so there is no new key.',
          [Query.RowsAffected]);
      Exit(Next);
    end;
    Query.ExecSQL;
    // otherwise the database would report the key of an earlier insert
    if Query.RowsAffected <> 1 then
      raise ETypedSqlError.CreateFmt('No row was inserted (%d rows affected), so there is no new key.',
        [Query.RowsAffected]);
    var Key: Int64 := AConnection.ExecSQLScalar(Dialect.LastKeyQuery);
    Result := Key;
  finally
    Query.Free;
  end;
end;

end.
