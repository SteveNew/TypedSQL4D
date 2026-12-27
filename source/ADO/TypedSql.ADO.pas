{*
 * TypedSql.ADO
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TSqlADO — moves rendered statements into TADOQuery and executes them against SQL Server.
 *}

unit TypedSql.ADO;

interface

uses
  System.SysUtils, System.Variants, System.Win.ComObj, Data.DB, Data.FmtBcd, Data.Win.ADODB, Winapi.ADOInt,
  Winapi.Windows,
  TypedSql.Statement, TypedSql.Dialects, TypedSql.Metadata, TypedSql.Expressions, TypedSql.Prepared;

type
  /// <summary>Runs TypedSQL4D statements through ADO against SQL Server.</summary>
  TSqlADO = class
  private
    class function DialectOf(const AConnection: TADOConnection): ISqlDialect; static;
    class function MetadataFor(const AConnection: TADOConnection;
      const ADialect: ISqlDialect): ISqlMetadataSource; static;
    class function DriverParam(const AParam: TSqlParam): TSqlParam; static;
    class function ForDriver(const AStatement: TSqlStatement): TSqlStatement; static;
    class procedure AssignParamValue(const AParameter: TParameter; const AWanted: TSqlParam); overload; static;
    class procedure AssignParamValue(const AParameter: TParameter; const AValue: Variant; ASize: Integer); overload; static;
    class function SameShape(const AQuery: TADOQuery; const AStatement: TSqlStatement): Boolean; static;
    class procedure AssignStatement(const AQuery: TADOQuery; const AStatement: TSqlStatement); static;
    class function Render(const AConnection: TADOConnection; const ABuilder: ISqlStatement): TSqlStatement; static;
    class function NewQuery(const AConnection: TADOConnection): TADOQuery; static;
    class procedure OpenResult(const AQuery: TADOQuery; const AName: string); static;
  public
    /// <summary>Sets SQL and parameters on an existing query, which is closed if open. Calling it
    /// again with a statement of the same shape only assigns the new values, so the query stays
    /// prepared.</summary>
    class procedure Apply(const AQuery: TADOQuery; const ABuilder: ISqlStatement); static;
    /// <summary>Like Apply, for a statement that uses TSql.Param placeholders and runs many times: the
    /// statement is rendered and prepared once, and the returned handle sets the values before each run
    /// of the query (Query.ExecSQL or Query.Open). The query belongs to the caller and must not be
    /// given another statement while the handle is used.</summary>
    class function Prepare(const AQuery: TADOQuery; const ABuilder: ISqlStatement): TSqlPrepared; static;
    /// <summary>The dialect statements are rendered in for this connection: SQL Server, with the
    /// compatibility level the server reports. Use it to call Build, AsSql or DebugText on a statement.</summary>
    class function Dialect(const AConnection: TADOConnection): ISqlDialect; static;
    /// <summary>Creates, applies and opens a query. The caller frees it.</summary>
    class function Open(const AConnection: TADOConnection; const ABuilder: ISqlStatement): TADOQuery; static;
    /// <summary>Runs a statement and returns the number of rows affected.</summary>
    class function Execute(const AConnection: TADOConnection; const ABuilder: ISqlStatement): Integer; static;
    /// <summary>Inserts one row and returns its new key.</summary>
    class function InsertReturningKey(const AConnection: TADOConnection; const AInsert: ISqlInsert): Int64; static;
    /// <summary>Column metadata of the connection's database, read on demand and cached. It uses
    /// the connection, so use it only while the connection exists.</summary>
    class function Metadata(const AConnection: TADOConnection): ISqlMetadataSource; static;
  end;

implementation

type
  /// What Prepare returns: assigns values to the parameters of the query it prepared.
  TADOPrepared = class(TSqlPreparedBase)
  private
    FQuery: TADOQuery;
    FWanted: TArray<TSqlParam>;
    FParameters: TArray<TParameter>;
    FParamIndexes: TArray<Integer>;
    FConvert: TArray<Boolean>;
    function ParameterAt(AIndex: Integer): TParameter;
  protected
    procedure AssignValue(AIndex: Integer; const AValue: Variant); override;
    procedure AssignNull(AIndex: Integer); override;
    procedure RunExecSQL; override;
    procedure RunOpen; override;
  public
    constructor Create(const AQuery: TADOQuery; const ARendered, ADriver: TSqlStatement);
  end;

  /// Runs the dialect's metadata queries on the user's connection.
  TADORunner = class(TInterfacedObject, ISqlQueryRunner)
  private
    FConnection: TADOConnection;
  public
    constructor Create(const AConnection: TADOConnection);
    function OpenQuery(const ASql: string; const AParams: array of Variant): TDataSet;
  end;

constructor TADORunner.Create(const AConnection: TADOConnection);
begin
  inherited Create;
  FConnection := AConnection;
end;

function TADORunner.OpenQuery(const ASql: string; const AParams: array of Variant): TDataSet;
begin
  var Query := TADOQuery.Create(nil);
  try
    Query.Connection := FConnection;
    Query.SQL.Text := ASql;
    for var I := 0 to High(AParams) do
    begin
      var Param := Query.Parameters.ParamByName('p' + IntToStr(I + 1));
      var Text := VarToStr(AParams[I]);
      Param.DataType := ftWideString;
      Param.Size := Length(Text) + 1;
      Param.Value := Text;
    end;
    Query.Open;
  except
    Query.Free;
    raise;
  end;
  Result := Query;
end;

class function TSqlADO.DialectOf(const AConnection: TADOConnection): ISqlDialect;
begin
  if AConnection = nil then
    raise ETypedSqlError.Create('There is no connection: pass a TADOConnection.');
  AConnection.Connected := True;
  var Provider := UpperCase(AConnection.Provider);
  if not (Provider.StartsWith('MSOLEDBSQL') or Provider.StartsWith('SQLOLEDB') or
    Provider.StartsWith('SQLNCLI')) then
    raise ETypedSqlError.CreateFmt('ADO provider "%s" is not supported: use a SQL Server provider, ' +
      'preferably MSOLEDBSQL19.', [AConnection.Provider]);
  Result := SqlServerDialect;
end;

class function TSqlADO.MetadataFor(const AConnection: TADOConnection;
  const ADialect: ISqlDialect): ISqlMetadataSource;
begin
  var Connection := AConnection;
  Result := TSqlConnectionMetadata.Create(ADialect, TADORunner.Create(AConnection),
    function: string
    begin
      // from the connection's own properties, without a query
      Result := SqlMetadataKey('SqlServer', VarToStr(Connection.Properties['Data Source'].Value),
        Connection.DefaultDatabase, VarToStr(Connection.Properties['User ID'].Value));
    end);
end;

class function TSqlADO.Metadata(const AConnection: TADOConnection): ISqlMetadataSource;
begin
  Result := MetadataFor(AConnection, DialectOf(AConnection));
end;

/// Turns the driver-neutral parameter descriptions into the ones ADO handles correctly.
class function TSqlADO.DriverParam(const AParam: TSqlParam): TSqlParam;
begin
  var Param := AParam;
  var IsNull := VarIsNull(Param.Value);
  // converted here, so that every driver rounds a Double to the column's scale alike
  if (Param.DataType = ftFMTBcd) and (VarType(Param.Value) in [varSingle, varDouble]) then
    Param.Value := VarFMTBcdCreate(StrToBcd(SqlDecimalText(Param.Value, Param.Scale), TFormatSettings.Invariant));
  // ADO's decimal holds about 28 digits, at most 28 of them decimals, and silently drops the
  // rest; longer ones go as text,
  // which the server converts exactly
  if (Param.DataType = ftFMTBcd) and VarIsFMTBcd(Param.Value) then
  begin
    var Text := SqlBcdText(Param.Value);
    var Point := Pos('.', Text);
    var Decimals := 0;
    var Whole := Text;
    if Point > 0 then
    begin
      Decimals := Length(Text) - Point;
      Whole := Copy(Text, 1, Point - 1);
    end;
    Whole := Whole.Replace('-', '').TrimLeft(['0']);
    if Length(Whole) + Decimals > 28 then
    begin
      Param.DataType := ftString;
      Param.Size := Length(Text);
      Param.Precision := 0;
      Param.Scale := 0;
      Param.Value := Text;
    end;
  end;
  case Param.DataType of
    ftDate:
      // ADO sends the time of day along, and the server then compares more than the date; FireDAC
      // drops it. Int, because before 1899-12-30 the time is the fraction counted downwards
      if not IsNull then
        Param.Value := VarFromDateTime(Int(VarToDateTime(Param.Value)));
    ftDateTime, ftTimeStamp:
      begin
        // ADO drops the milliseconds of a date-time parameter; the ISO text keeps them
        Param.DataType := ftString;
        Param.Size := 23;
        if not IsNull then
          Param.Value := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss.zzz', VarToDateTime(Param.Value),
            TFormatSettings.Invariant);
      end;
    ftTime:
      begin
        Param.DataType := ftString;
        Param.Size := 12;
        if not IsNull then
          Param.Value := FormatDateTime('hh:nn:ss.zzz', VarToDateTime(Param.Value), TFormatSettings.Invariant);
      end;
    ftWideString, ftFixedWideChar, ftWideMemo:
      begin
        // -1 is nvarchar(max); the memo type would be ntext, which cannot be compared with it
        if (Param.DataType = ftWideMemo) or (Param.Size = 0) or
          (not IsNull and (Length(VarToStr(Param.Value)) > 4000)) then
        begin
          Param.DataType := ftWideString;
          Param.Size := -1;
        end;
      end;
    ftString, ftFixedChar, ftMemo:
      begin
        if (Param.DataType = ftMemo) or (Param.Size = 0) or
          (not IsNull and (Length(VarToStr(Param.Value)) > 8000)) then
        begin
          Param.DataType := ftString;
          Param.Size := -1;
        end;
      end;
    ftBlob:
      begin
        Param.DataType := ftVarBytes;
        Param.Size := -1;
      end;
    ftAutoInc:
      Param.DataType := ftInteger;
  end;
  // ftBCD stays: ADO sends it as money, which is what the money columns need; decimal columns
  // arrive as ftFMTBcd, which ADO sends as decimal with the stated precision and scale
  Result := Param;
end;

class function TSqlADO.ForDriver(const AStatement: TSqlStatement): TSqlStatement;
begin
  Result := AStatement;
  Result.Params := Copy(AStatement.Params);
  for var I := 0 to High(Result.Params) do
    Result.Params[I] := DriverParam(Result.Params[I]);
end;

function VariantChangeTypeEx(var ADest: TVarData; const ASource: TVarData; ALocale: DWORD;
  AFlags, AType: Word): HRESULT; stdcall; external 'oleaut32.dll' name 'VariantChangeTypeEx';

/// A binary decimal. Handed an FMTBcd variant, ADO receives text written with the program's decimal
/// separator and reads it with Windows', which can silently store ten times the value.
function AdoDecimal(const AValue: Variant): OleVariant;
const
  InvariantLocale = $007F;
  TypeDecimal = 14;
begin
  var Text: OleVariant := WideString(SqlBcdText(AValue));
  OleCheck(VariantChangeTypeEx(TVarData(Result), TVarData(Text), InvariantLocale, 0, TypeDecimal));
end;

/// The ADO type of a parameter type. TParameter.DataType cannot be compared: it is translated back
/// from this, and e.g. a date reads as a date-time and a small decimal as currency.
function AdoTypeOf(ADataType: TFieldType): Integer;
begin
  case ADataType of
    ftString:
      Result := adVarChar;
    ftWideString:
      Result := adVarWChar;
    ftFixedChar:
      Result := adChar;
    ftFixedWideChar:
      Result := adWChar;
    ftSmallint:
      Result := adSmallInt;
    ftInteger:
      Result := adInteger;
    ftLargeint:
      Result := adBigInt;
    ftByte:
      Result := adUnsignedTinyInt;
    ftFloat:
      Result := adDouble;
    ftSingle:
      Result := adSingle;
    ftBoolean:
      Result := adBoolean;
    ftDate:
      Result := adDate;
    ftBCD:
      Result := adCurrency;
    ftFMTBcd:
      Result := adDecimal;
    ftGuid:
      Result := adGUID;
    ftVarBytes:
      Result := adVarBinary;
  else
    // unknown to this table: never judged equal, so the parameter is simply set up again
    Result := -1;
  end;
end;

class function TSqlADO.SameShape(const AQuery: TADOQuery; const AStatement: TSqlStatement): Boolean;
begin
  // judged against the query itself: no state is kept between calls
  if (Trim(AQuery.SQL.Text) <> Trim(AStatement.Text)) or
    (AQuery.Parameters.Count <> Length(AStatement.Params)) then
    Exit(False);
  for var Wanted in AStatement.Params do
  begin
    var Param := AQuery.Parameters.FindParam(Wanted.Name);
    if (Param = nil) or (Integer(Param.ParameterObject.Type_) <> AdoTypeOf(Wanted.DataType)) or
      (Param.Size <> Wanted.Size) or
      (Param.Precision <> Wanted.Precision) or (Param.NumericScale <> Wanted.Scale) or
      (Param.Direction <> pdInput) then
      Exit(False);
  end;
  Result := True;
end;

class procedure TSqlADO.AssignStatement(const AQuery: TADOQuery; const AStatement: TSqlStatement);
begin
  var Reuse := SameShape(AQuery, AStatement);
  if not Reuse then
  begin
    AQuery.Prepared := False;
    AQuery.ParamCheck := True;
    // cleared first: assigning the same text again would keep the old parameter definitions
    AQuery.SQL.Clear;
    AQuery.SQL.Text := AStatement.Text;
  end;
  for var Wanted in AStatement.Params do
  begin
    var Param := AQuery.Parameters.ParamByName(Wanted.Name);
    if not Reuse then
    begin
      Param.DataType := Wanted.DataType;
      Param.Size := Wanted.Size;
      Param.Precision := Wanted.Precision;
      Param.NumericScale := Wanted.Scale;
      Param.Direction := pdInput;
      Param.Attributes := [paNullable];
    end;
    AssignParamValue(Param, Wanted);
  end;
  AQuery.Prepared := True;
end;

class procedure TSqlADO.AssignParamValue(const AParameter: TParameter; const AWanted: TSqlParam);
begin
  AssignParamValue(AParameter, AWanted.Value, AWanted.Size);
end;

class procedure TSqlADO.AssignParamValue(const AParameter: TParameter; const AValue: Variant; ASize: Integer);
begin
  if VarIsFMTBcd(AValue) then
    // assigned on the ADO object: Delphi's variants do not know the decimal type
    AParameter.ParameterObject.Value := AdoDecimal(AValue)
  else
    AParameter.Value := AValue;
  // assigning a value replaces an unbounded size with the value's length
  if ASize = -1 then
    AParameter.Size := -1;
end;

constructor TADOPrepared.Create(const AQuery: TADOQuery; const ARendered, ADriver: TSqlStatement);
begin
  inherited Create(ARendered);
  FQuery := AQuery;
  RememberSql(AQuery.SQL);
  FWanted := ADriver.Params;
  SetLength(FParameters, Length(FWanted));
  SetLength(FParamIndexes, Length(FWanted));
  SetLength(FConvert, Length(FWanted));
  for var I := 0 to High(FWanted) do
  begin
    FParameters[I] := AQuery.Parameters.ParamByName(FWanted[I].Name);
    FParamIndexes[I] := FParameters[I].Index;
    // dates, times and decimals are sent in another form than the value has
    FConvert[I] := ARendered.Params[I].DataType in [ftDate, ftDateTime, ftTimeStamp, ftTime, ftFMTBcd];
  end;
end;

/// The parameter, if the query still has the SQL and the parameter that were prepared.
function TADOPrepared.ParameterAt(AIndex: Integer): TParameter;
begin
  Result := FParameters[AIndex];
  if not SqlUnchanged(FQuery.SQL) or (FParamIndexes[AIndex] >= FQuery.Parameters.Count) or
    (FQuery.Parameters[FParamIndexes[AIndex]] <> Result) then
    RaiseStale;
end;

procedure TADOPrepared.AssignValue(AIndex: Integer; const AValue: Variant);
begin
  var Parameter := ParameterAt(AIndex);
  if FConvert[AIndex] then
  begin
    var Wanted := RenderedParam(AIndex);
    Wanted.Value := AValue;
    TSqlADO.AssignParamValue(Parameter, TSqlADO.DriverParam(Wanted));
  end
  else
    TSqlADO.AssignParamValue(Parameter, AValue, FWanted[AIndex].Size);
end;

procedure TADOPrepared.RunExecSQL;
begin
  if not SqlUnchanged(FQuery.SQL) then
    RaiseStale;
  FQuery.ExecSQL;
end;

procedure TADOPrepared.RunOpen;
begin
  if not SqlUnchanged(FQuery.SQL) then
    RaiseStale;
  FQuery.Close;
  FQuery.Open;
end;

procedure TADOPrepared.AssignNull(AIndex: Integer);
begin
  var Parameter := ParameterAt(AIndex);
  var Wanted := FWanted[AIndex];
  Wanted.Value := Null;
  TSqlADO.AssignParamValue(Parameter, Wanted);
end;

class function TSqlADO.Prepare(const AQuery: TADOQuery; const ABuilder: ISqlStatement): TSqlPrepared;
begin
  if (AQuery = nil) or (AQuery.Connection = nil) then
    raise ETypedSqlError.Create('The query has no Connection: assign TADOQuery.Connection first.');
  if ABuilder = nil then
    raise ETypedSqlError.Create('There is no statement to prepare: pass a builder from TSql.');
  var Dialect := DialectOf(AQuery.Connection);
  var Rendered := ABuilder.Build(Dialect, MetadataFor(AQuery.Connection, Dialect));
  var Statement := ForDriver(Rendered);
  AQuery.Close;
  AssignStatement(AQuery, Statement);
  Result := TSqlPrepared.Create(TADOPrepared.Create(AQuery, Rendered, Statement));
end;

class function TSqlADO.Render(const AConnection: TADOConnection; const ABuilder: ISqlStatement): TSqlStatement;
begin
  if ABuilder = nil then
    raise ETypedSqlError.Create('There is no statement to run: pass a builder from TSql.');
  var Dialect := DialectOf(AConnection);
  Result := ForDriver(ABuilder.Build(Dialect, MetadataFor(AConnection, Dialect)));
end;

class procedure TSqlADO.Apply(const AQuery: TADOQuery; const ABuilder: ISqlStatement);
begin
  if (AQuery = nil) or (AQuery.Connection = nil) then
    raise ETypedSqlError.Create('The query has no Connection: assign TADOQuery.Connection first.');
  // rendered before the query is touched, so that an error leaves it as it was
  var Statement := Render(AQuery.Connection, ABuilder);
  AQuery.Close;
  AssignStatement(AQuery, Statement);
end;

/// Opens the batch and moves to the result the library asked for: a trigger may have returned
/// result sets of its own before it.
class procedure TSqlADO.OpenResult(const AQuery: TADOQuery; const AName: string);
begin
  AQuery.Open;
  while not ((AQuery.FieldCount = 1) and SameText(AQuery.Fields[0].FieldName, AName)) do
  begin
    var Affected: Integer;
    var Following := AQuery.NextRecordset(Affected);
    if Following = nil then
      raise ETypedSqlError.CreateFmt('The server did not return the expected result %s.', [AName]);
    AQuery.Recordset := Following;
  end;
end;

class function TSqlADO.NewQuery(const AConnection: TADOConnection): TADOQuery;
begin
  if AConnection = nil then
    raise ETypedSqlError.Create('There is no connection: pass a TADOConnection.');
  Result := TADOQuery.Create(nil);
  Result.Connection := AConnection;
end;

class function TSqlADO.Open(const AConnection: TADOConnection; const ABuilder: ISqlStatement): TADOQuery;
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

class function TSqlADO.Execute(const AConnection: TADOConnection; const ABuilder: ISqlStatement): Integer;
begin
  var Query := NewQuery(AConnection);
  try
    var Statement := Render(AConnection, ABuilder);
    var Counting := '';
    if not Supports(ABuilder, ISqlSelect) then
      Counting := SqlServerDialect.CountingStatement(Statement.Text);
    if Counting = '' then
    begin
      AssignStatement(Query, Statement);
      Exit(Query.ExecSQL);
    end;
    Statement.Text := Counting;
    AssignStatement(Query, Statement);
    OpenResult(Query, SqlRowsResult);
    Result := Query.Fields[0].AsInteger;
  finally
    Query.Free;
  end;
end;

class function TSqlADO.Dialect(const AConnection: TADOConnection): ISqlDialect;
begin
  if AConnection = nil then
    raise ETypedSqlError.Create('There is no connection: pass a TADOConnection.');
  Result := DialectOf(AConnection);
end;

class function TSqlADO.InsertReturningKey(const AConnection: TADOConnection;
  const AInsert: ISqlInsert): Int64;
begin
  if AInsert = nil then
    raise ETypedSqlError.Create('There is no statement to run: pass TSql.InsertInto(...).');
  var Query := NewQuery(AConnection);
  try
    var Dialect := DialectOf(AConnection);
    AssignStatement(Query, ForDriver(AInsert.BuildReturningKey(Dialect, MetadataFor(AConnection, Dialect))));
    // the batch itself returns the key
    OpenResult(Query, SqlKeyResult);
    // an INSTEAD OF trigger leaves no row, or a key of 0
    if Query.IsEmpty or Query.Fields[0].IsNull or (Query.Fields[0].AsLargeInt = 0) then
      raise ETypedSqlError.Create('No new key was returned. With an INSTEAD OF trigger the row may nevertheless ' +
          'have been inserted: check before inserting again.');
    Result := Query.Fields[0].AsLargeInt;
  finally
    Query.Free;
  end;
end;

end.
