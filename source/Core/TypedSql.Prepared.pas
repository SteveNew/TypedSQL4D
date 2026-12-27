{*
 * TypedSql.Prepared
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TSqlPrepared, TSqlPreparedBase — the handle of a statement rendered once, whose TSql.Param values are set before each run.
 *}

unit TypedSql.Prepared;

interface

uses
  System.SysUtils, System.Classes, System.Variants, TypedSql.Statement, TypedSql.Expressions;

type
  /// <summary>Internal: what an adapter provides behind a TSqlPrepared.</summary>
  ISqlPreparedCore = interface
    ['{5A93E1B7-0C42-4D86-B3F9-7E1A8C26D054}']
    /// <summary>Gives every parameter of the placeholder this value.</summary>
    procedure SetValue(AId: Integer; const AValue: Variant; AIsGuid: Boolean);
    /// <summary>Gives every parameter of the placeholder SQL NULL.</summary>
    procedure SetNull(AId: Integer);
    /// <summary>Raises unless every placeholder was set since the last run; then runs the query.</summary>
    procedure ExecSQL;
    /// <summary>Raises unless every placeholder was set since the last run; then opens the query.</summary>
    procedure Open;
  end;

  /// <summary>Internal: the part of an adapter's prepared handle that does not depend on the driver.
  /// A descendant assigns a converted value to the parameter at an index of the statement.</summary>
  TSqlPreparedBase = class(TInterfacedObject, ISqlPreparedCore)
  private
    FPlaceholders: TArray<TSqlPlaceholder>;
    FParams: TArray<TSqlParam>;
    FSqlLines: TArray<string>;
    /// per placeholder: set since the last run
    FIsSet: TArray<Boolean>;
    procedure CheckAllSet;
  protected
    /// <summary>Remembers the query's SQL, to notice that it was changed.</summary>
    procedure RememberSql(const ALines: TStrings);
    /// <summary>False when the query's SQL differs from what RememberSql saw. Compares the lines without
    /// building the whole text.</summary>
    function SqlUnchanged(const ALines: TStrings): Boolean;
    /// <summary>The parameter as rendered, before any driver conversion.</summary>
    function RenderedParam(AIndex: Integer): TSqlParam;
    /// <summary>Gives the parameter at AIndex the value, which already suits the parameter's type. Raises when
    /// the query was changed.</summary>
    procedure AssignValue(AIndex: Integer; const AValue: Variant); virtual; abstract;
    /// <summary>Gives the parameter at AIndex SQL NULL. Raises when the query was changed.</summary>
    procedure AssignNull(AIndex: Integer); virtual; abstract;
    /// <summary>Raises: the query's SQL or parameters were changed after Prepare.</summary>
    procedure RaiseStale;
    /// <summary>Runs the query as ExecSQL. Raises when the query was changed.</summary>
    procedure RunExecSQL; virtual; abstract;
    /// <summary>Closes the query if it is open, then opens it. Raises when the query was changed.</summary>
    procedure RunOpen; virtual; abstract;
  public
    /// <summary>For the statement as it was rendered, before any driver conversion.</summary>
    constructor Create(const AStatement: TSqlStatement);
    /// <summary>Sets the placeholder's parameters.</summary>
    procedure SetValue(AId: Integer; const AValue: Variant; AIsGuid: Boolean);
    /// <summary>Sets the placeholder's parameters to NULL.</summary>
    procedure SetNull(AId: Integer);
    /// <summary>Raises unless every placeholder was set since the last run; then runs the query.</summary>
    procedure ExecSQL;
    /// <summary>Raises unless every placeholder was set since the last run; then opens the query.</summary>
    procedure Open;
  end;

  /// <summary>A statement rendered and prepared once. Set the value of every TSql.Param it uses, then run it
  /// with ExecSQL or Open of this handle; repeat for the next row. ExecSQL and Open raise when a placeholder was
  /// not set since the last run, because it would silently repeat its last value. Valid until the query's SQL or
  /// parameters are changed, e.g. by Apply or another Prepare on the same query. If you run the query yourself
  /// (the dataset's own ExecSQL or Open), nothing is checked: a placeholder that is not set keeps its last
  /// value, or is NULL if it never had one.</summary>
  TSqlPrepared = record
  private
    FCore: ISqlPreparedCore;
  private
    procedure Put(const AParam: TSqlField; const AValue: Variant; AIsGuid: Boolean);
    procedure PutNull(const AParam: TSqlField);
  public
    /// <summary>Wraps what an adapter's Prepare made.</summary>
    constructor Create(const ACore: ISqlPreparedCore);
    /// <summary>Runs the statement (an insert, update or delete) on the query it was prepared on. Raises, and
    /// runs nothing, when a placeholder was not set since the last run: call SetValue or SetNull for every
    /// TSql.Param before each run. Raises when the query was changed after Prepare.</summary>
    procedure ExecSQL;
    /// <summary>Opens the query it was prepared on (a select), after closing it if it is open, so that the new
    /// values are used. Raises, and opens nothing, when a placeholder was not set since the last run. Raises when
    /// the query was changed after Prepare.</summary>
    procedure Open;
    /// <summary>Sets the value of a TSql.Param&lt;Integer&gt;, wherever the statement uses it. Raises when the
    /// placeholder is not part of the statement, or the value does not fit its parameter.</summary>
    procedure SetValue(const AParam: TSqlColumn<Integer>; const AValue: Integer); overload;
    /// <summary>Sets the value of a TSql.Param&lt;Int64&gt;, wherever the statement uses it. Raises when the
    /// placeholder is not part of the statement, or the value does not fit its parameter.</summary>
    procedure SetValue(const AParam: TSqlColumn<Int64>; const AValue: Int64); overload;
    /// <summary>Sets the value of a TSql.Param&lt;string&gt;, wherever the statement uses it. Raises when the
    /// placeholder is not part of the statement, or the value does not fit its parameter.</summary>
    procedure SetValue(const AParam: TSqlColumn<string>; const AValue: string); overload;
    /// <summary>Sets the value of a TSql.Param&lt;Boolean&gt;, wherever the statement uses it. Raises when the
    /// placeholder is not part of the statement, or the value does not fit its parameter.</summary>
    procedure SetValue(const AParam: TSqlColumn<Boolean>; const AValue: Boolean); overload;
    /// <summary>Sets the value of a TSql.Param&lt;Double&gt;, wherever the statement uses it. Raises when the
    /// placeholder is not part of the statement, or the value does not fit its parameter.</summary>
    procedure SetValue(const AParam: TSqlColumn<Double>; const AValue: Double); overload;
    /// <summary>Sets the value of a TSql.Param&lt;Currency&gt;, wherever the statement uses it. Raises when the
    /// placeholder is not part of the statement, or the value does not fit its parameter.</summary>
    procedure SetValue(const AParam: TSqlColumn<Currency>; const AValue: Currency); overload;
    /// <summary>Sets the value of a TSql.Param&lt;TDateTime&gt;, wherever the statement uses it. Raises when the
    /// placeholder is not part of the statement, or the value does not fit its parameter.</summary>
    procedure SetValue(const AParam: TSqlColumn<TDateTime>; const AValue: TDateTime); overload;
    /// <summary>Sets the value of a TSql.Param&lt;TDate&gt;, wherever the statement uses it. Raises when the
    /// placeholder is not part of the statement, or the value does not fit its parameter.</summary>
    procedure SetValue(const AParam: TSqlColumn<TDate>; const AValue: TDate); overload;
    /// <summary>Sets the value of a TSql.Param&lt;TTime&gt;, wherever the statement uses it. Raises when the
    /// placeholder is not part of the statement, or the value does not fit its parameter.</summary>
    procedure SetValue(const AParam: TSqlColumn<TTime>; const AValue: TTime); overload;
    /// <summary>Sets the value of a TSql.Param&lt;TGUID&gt;, wherever the statement uses it. Raises when the
    /// placeholder is not part of the statement, or the value does not fit its parameter.</summary>
    procedure SetValue(const AParam: TSqlColumn<TGUID>; const AValue: TGUID); overload;
    /// <summary>Sets a TSql.Param&lt;Integer&gt; to SQL NULL. Raises where the statement compares it with a
    /// column, because that never matches: use IsNull there.</summary>
    procedure SetNull(const AParam: TSqlColumn<Integer>); overload;
    /// <summary>Sets a TSql.Param&lt;Int64&gt; to SQL NULL. Raises where the statement compares it with a
    /// column, because that never matches: use IsNull there.</summary>
    procedure SetNull(const AParam: TSqlColumn<Int64>); overload;
    /// <summary>Sets a TSql.Param&lt;string&gt; to SQL NULL. Raises where the statement compares it with a
    /// column, because that never matches: use IsNull there.</summary>
    procedure SetNull(const AParam: TSqlColumn<string>); overload;
    /// <summary>Sets a TSql.Param&lt;Boolean&gt; to SQL NULL. Raises where the statement compares it with a
    /// column, because that never matches: use IsNull there.</summary>
    procedure SetNull(const AParam: TSqlColumn<Boolean>); overload;
    /// <summary>Sets a TSql.Param&lt;Double&gt; to SQL NULL. Raises where the statement compares it with a
    /// column, because that never matches: use IsNull there.</summary>
    procedure SetNull(const AParam: TSqlColumn<Double>); overload;
    /// <summary>Sets a TSql.Param&lt;Currency&gt; to SQL NULL. Raises where the statement compares it with a
    /// column, because that never matches: use IsNull there.</summary>
    procedure SetNull(const AParam: TSqlColumn<Currency>); overload;
    /// <summary>Sets a TSql.Param&lt;TDateTime&gt; to SQL NULL. Raises where the statement compares it with a
    /// column, because that never matches: use IsNull there.</summary>
    procedure SetNull(const AParam: TSqlColumn<TDateTime>); overload;
    /// <summary>Sets a TSql.Param&lt;TDate&gt; to SQL NULL. Raises where the statement compares it with a
    /// column, because that never matches: use IsNull there.</summary>
    procedure SetNull(const AParam: TSqlColumn<TDate>); overload;
    /// <summary>Sets a TSql.Param&lt;TTime&gt; to SQL NULL. Raises where the statement compares it with a
    /// column, because that never matches: use IsNull there.</summary>
    procedure SetNull(const AParam: TSqlColumn<TTime>); overload;
    /// <summary>Sets a TSql.Param&lt;TGUID&gt; to SQL NULL. Raises where the statement compares it with a
    /// column, because that never matches: use IsNull there.</summary>
    procedure SetNull(const AParam: TSqlColumn<TGUID>); overload;
  end;

implementation

constructor TSqlPreparedBase.Create(const AStatement: TSqlStatement);
begin
  inherited Create;
  FPlaceholders := AStatement.Placeholders;
  FParams := AStatement.Params;
  SetLength(FIsSet, Length(FPlaceholders));
end;

procedure TSqlPreparedBase.CheckAllSet;
begin
  var Missing: TArray<string> := nil;
  for var I := 0 to High(FPlaceholders) do
    if not FIsSet[I] then
      Missing := Missing + [FParams[FPlaceholders[I].ParamIndex].Name];
  if Missing <> nil then
    raise ETypedSqlError.CreateFmt('The prepared statement was run with placeholders that were not set: %s. ' +
      'Call SetValue or SetNull for every TSql.Param before each run; otherwise it would repeat the last value.',
      [string.Join(', ', Missing)]);
  for var I := 0 to High(FIsSet) do
    FIsSet[I] := False;
end;

procedure TSqlPreparedBase.ExecSQL;
begin
  CheckAllSet;
  RunExecSQL;
end;

procedure TSqlPreparedBase.Open;
begin
  CheckAllSet;
  RunOpen;
end;

procedure TSqlPreparedBase.RememberSql(const ALines: TStrings);
begin
  SetLength(FSqlLines, ALines.Count);
  for var I := 0 to ALines.Count - 1 do
    FSqlLines[I] := ALines[I];
end;

function TSqlPreparedBase.SqlUnchanged(const ALines: TStrings): Boolean;
begin
  Result := ALines.Count = Length(FSqlLines);
  if Result then
    for var I := 0 to High(FSqlLines) do
      if ALines[I] <> FSqlLines[I] then
        Exit(False);
end;

function TSqlPreparedBase.RenderedParam(AIndex: Integer): TSqlParam;
begin
  Result := FParams[AIndex];
end;

procedure TSqlPreparedBase.RaiseStale;
begin
  raise ETypedSqlError.Create('The prepared statement is no longer valid: the query was changed after ' +
    'Prepare. Call Prepare again.');
end;

procedure TSqlPreparedBase.SetValue(AId: Integer; const AValue: Variant; AIsGuid: Boolean);
begin
  var Found := False;
  for var I := 0 to High(FPlaceholders) do
    if FPlaceholders[I].Id = AId then
    begin
      Found := True;
      AssignValue(FPlaceholders[I].ParamIndex,
        SqlFitValue(FParams[FPlaceholders[I].ParamIndex], AValue, AIsGuid, FPlaceholders[I].MaxLength));
      FIsSet[I] := True;
    end;
  if not Found then
    raise ETypedSqlError.Create('This parameter is not part of the prepared statement: use the TSql.Param ' +
      'that was written into the statement.');
end;

procedure TSqlPreparedBase.SetNull(AId: Integer);
begin
  var Found := False;
  for var I := 0 to High(FPlaceholders) do
    if FPlaceholders[I].Id = AId then
    begin
      if not FPlaceholders[I].Nullable then
        raise ETypedSqlError.Create('NULL never equals anything: this parameter is compared with a column, ' +
          'so write IsNull in the statement instead of setting NULL.');
      Found := True;
      AssignNull(FPlaceholders[I].ParamIndex);
      FIsSet[I] := True;
    end;
  if not Found then
    raise ETypedSqlError.Create('This parameter is not part of the prepared statement: use the TSql.Param ' +
      'that was written into the statement.');
end;

constructor TSqlPrepared.Create(const ACore: ISqlPreparedCore);
begin
  FCore := ACore;
end;

procedure TSqlPrepared.ExecSQL;
begin
  if FCore = nil then
    raise ETypedSqlError.Create('There is no prepared statement: get one from TSqlFireDAC.Prepare or TSqlADO.Prepare.');
  FCore.ExecSQL;
end;

procedure TSqlPrepared.Open;
begin
  if FCore = nil then
    raise ETypedSqlError.Create('There is no prepared statement: get one from TSqlFireDAC.Prepare or TSqlADO.Prepare.');
  FCore.Open;
end;

procedure TSqlPrepared.Put(const AParam: TSqlField; const AValue: Variant; AIsGuid: Boolean);
begin
  if FCore = nil then
    raise ETypedSqlError.Create('There is no prepared statement: get one from TSqlFireDAC.Prepare or TSqlADO.Prepare.');
  var Id: Integer;
  if not SqlPlaceholderId(AParam, Id) then
    raise ETypedSqlError.Create('This is not a TSql.Param: only a placeholder written into the statement can be set.');
  FCore.SetValue(Id, AValue, AIsGuid);
end;

procedure TSqlPrepared.PutNull(const AParam: TSqlField);
begin
  if FCore = nil then
    raise ETypedSqlError.Create('There is no prepared statement: get one from TSqlFireDAC.Prepare or TSqlADO.Prepare.');
  var Id: Integer;
  if not SqlPlaceholderId(AParam, Id) then
    raise ETypedSqlError.Create('This is not a TSql.Param: only a placeholder written into the statement can be set.');
  FCore.SetNull(Id);
end;

procedure TSqlPrepared.SetValue(const AParam: TSqlColumn<Integer>; const AValue: Integer);
begin
  Put(AParam.Field, AValue, False);
end;

procedure TSqlPrepared.SetValue(const AParam: TSqlColumn<Int64>; const AValue: Int64);
begin
  Put(AParam.Field, AValue, False);
end;

procedure TSqlPrepared.SetValue(const AParam: TSqlColumn<string>; const AValue: string);
begin
  Put(AParam.Field, AValue, False);
end;

procedure TSqlPrepared.SetValue(const AParam: TSqlColumn<Boolean>; const AValue: Boolean);
begin
  Put(AParam.Field, AValue, False);
end;

procedure TSqlPrepared.SetValue(const AParam: TSqlColumn<Double>; const AValue: Double);
begin
  Put(AParam.Field, AValue, False);
end;

procedure TSqlPrepared.SetValue(const AParam: TSqlColumn<Currency>; const AValue: Currency);
begin
  Put(AParam.Field, AValue, False);
end;

procedure TSqlPrepared.SetValue(const AParam: TSqlColumn<TDateTime>; const AValue: TDateTime);
begin
  Put(AParam.Field, VarFromDateTime(AValue), False);
end;

procedure TSqlPrepared.SetValue(const AParam: TSqlColumn<TDate>; const AValue: TDate);
begin
  Put(AParam.Field, VarFromDateTime(AValue), False);
end;

procedure TSqlPrepared.SetValue(const AParam: TSqlColumn<TTime>; const AValue: TTime);
begin
  Put(AParam.Field, VarFromDateTime(AValue), False);
end;

procedure TSqlPrepared.SetValue(const AParam: TSqlColumn<TGUID>; const AValue: TGUID);
begin
  Put(AParam.Field, GUIDToString(AValue), True);
end;

procedure TSqlPrepared.SetNull(const AParam: TSqlColumn<Integer>);
begin
  PutNull(AParam.Field);
end;

procedure TSqlPrepared.SetNull(const AParam: TSqlColumn<Int64>);
begin
  PutNull(AParam.Field);
end;

procedure TSqlPrepared.SetNull(const AParam: TSqlColumn<string>);
begin
  PutNull(AParam.Field);
end;

procedure TSqlPrepared.SetNull(const AParam: TSqlColumn<Boolean>);
begin
  PutNull(AParam.Field);
end;

procedure TSqlPrepared.SetNull(const AParam: TSqlColumn<Double>);
begin
  PutNull(AParam.Field);
end;

procedure TSqlPrepared.SetNull(const AParam: TSqlColumn<Currency>);
begin
  PutNull(AParam.Field);
end;

procedure TSqlPrepared.SetNull(const AParam: TSqlColumn<TDateTime>);
begin
  PutNull(AParam.Field);
end;

procedure TSqlPrepared.SetNull(const AParam: TSqlColumn<TDate>);
begin
  PutNull(AParam.Field);
end;

procedure TSqlPrepared.SetNull(const AParam: TSqlColumn<TTime>);
begin
  PutNull(AParam.Field);
end;

procedure TSqlPrepared.SetNull(const AParam: TSqlColumn<TGUID>);
begin
  PutNull(AParam.Field);
end;

end.
