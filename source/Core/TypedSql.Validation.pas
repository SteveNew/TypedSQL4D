{*
 * TypedSql.Validation
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TSqlValidation — checks that the tables, columns and value types declared in records match a
 * database.
 *}

unit TypedSql.Validation;

interface

uses
  System.SysUtils, System.TypInfo, System.Rtti, System.Generics.Collections, Data.DB,
  System.Generics.Defaults,
  TypedSql.Statement, TypedSql.Metadata, TypedSql.Schema;

type
  /// <summary>Compares declared records with a database, including the value type of every
  /// TSqlColumn&lt;T&gt;. Check takes the records you list; CheckAll finds them itself.</summary>
  TSqlValidation = class
  private
    class function Discover(const AMatch: TFunc<TRttiType, Boolean>): TArray<PTypeInfo>; static;
  public
    /// <summary>One line for every record, table or column that does not match; empty when all
    /// is well. ASource comes from an adapter, e.g. TSqlADO.Metadata(Connection). The metadata
    /// cache is cleared first.</summary>
    class function Problems(const ASource: ISqlMetadataSource;
      const ARecords: array of PTypeInfo): TArray<string>; static;
    /// <summary>Raises one error listing every problem.</summary>
    class procedure Check(const ASource: ISqlMetadataSource; const ARecords: array of PTypeInfo); static;
    /// <summary>Every record with a [Table] attribute that the program contains, sorted by name. Records
    /// that the program uses are always found. A record that is declared in an implementation section is
    /// never found; one that nothing refers to is found only when the project sets {$STRONGLINKTYPES ON}.
    /// </summary>
    class function FindTables: TArray<PTypeInfo>; overload; static;
    /// <summary>Like FindTables, only the records declared in the named units: a name ending in .* stands
    /// for every unit that starts with what is before it, e.g. 'Shop.*'. Names are not case sensitive.</summary>
    class function FindTables(const AUnits: array of string): TArray<PTypeInfo>; overload; static;
    /// <summary>Like FindTables, only the records for which AFilter returns True.</summary>
    class function FindTables(const AFilter: TFunc<TRttiType, Boolean>): TArray<PTypeInfo>; overload; static;
    /// <summary>Problems for every record FindTables finds. Raises when it finds none, because then nothing
    /// would be checked. A program that uses several databases must pass the units or a filter, or the
    /// records of the other databases are reported as missing.</summary>
    class function ProblemsAll(const ASource: ISqlMetadataSource): TArray<string>; overload; static;
    /// <summary>Problems for the records of the named units, see FindTables.</summary>
    class function ProblemsAll(const ASource: ISqlMetadataSource; const AUnits: array of string): TArray<string>;
      overload; static;
    /// <summary>Problems for the records that AFilter accepts.</summary>
    class function ProblemsAll(const ASource: ISqlMetadataSource; const AFilter: TFunc<TRttiType, Boolean>):
      TArray<string>; overload; static;
    /// <summary>Raises one error listing every problem of every record FindTables finds.</summary>
    class procedure CheckAll(const ASource: ISqlMetadataSource); overload; static;
    /// <summary>Raises one error listing every problem of the records of the named units.</summary>
    class procedure CheckAll(const ASource: ISqlMetadataSource; const AUnits: array of string); overload; static;
    /// <summary>Raises one error listing every problem of the records that AFilter accepts.</summary>
    class procedure CheckAll(const ASource: ISqlMetadataSource; const AFilter: TFunc<TRttiType, Boolean>);
      overload; static;
  end;

implementation

const
  IntegerTypes = [ftByte, ftShortint, ftSmallint, ftWord, ftInteger, ftAutoInc];
  TextTypes = [ftString, ftWideString, ftFixedChar, ftFixedWideChar, ftMemo, ftWideMemo];
  DecimalTypes = [ftBCD, ftFMTBcd];

/// A decimal column without fraction that holds at most ADigits digits.
function IsWholeNumber(const AColumn: TSqlColumnInfo; ADigits: Integer): Boolean;
begin
  Result := (AColumn.DataType in DecimalTypes) and (AColumn.Scale = 0) and (AColumn.Precision > 0) and
    (AColumn.Precision <= ADigits);
end;

/// Whether every value of the column fits in a TSqlColumn of the type named AValueType.
function Fits(const AValueType: string; const AColumn: TSqlColumnInfo): Boolean;
begin
  if AColumn.DataType = ftUnknown then
    Exit(True);   // nothing is known to hold against the declaration
  if AValueType = 'Integer' then
    Result := (AColumn.DataType in IntegerTypes) or IsWholeNumber(AColumn, 9) or
      AColumn.FlexibleStorage and (AColumn.DataType = ftLargeint)
  else if AValueType = 'Int64' then
    Result := (AColumn.DataType in IntegerTypes + [ftLargeint]) or IsWholeNumber(AColumn, 18)
  else if AValueType = 'string' then
    Result := AColumn.DataType in TextTypes
  else if AValueType = 'Boolean' then
    Result := AColumn.DataType = ftBoolean
  else if AValueType = 'Double' then
    Result := AColumn.DataType in [ftFloat, ftSingle]
  else if AValueType = 'Currency' then
    // Currency holds four decimals; money is precision 19
    Result := (AColumn.DataType in DecimalTypes) and (AColumn.Scale <= 4) and (AColumn.Precision <= 19) or
      AColumn.FlexibleStorage and (AColumn.DataType = ftFloat)
  else if AValueType = 'TSqlDecimal' then
    Result := (AColumn.DataType in DecimalTypes) or AColumn.FlexibleStorage and (AColumn.DataType = ftFloat)
  else if AValueType = 'TDate' then
    Result := AColumn.DataType = ftDate
  else if AValueType = 'TTime' then
    Result := AColumn.DataType = ftTime
  else if AValueType = 'TDateTime' then
    Result := AColumn.DataType in [ftDateTime, ftTimeStamp]
  else
    Result := (AValueType = 'TGUID') and (AColumn.DataType = ftGuid);
end;

/// What the column holds, in words, and the declaration that suits it.
procedure Explain(const AColumn: TSqlColumnInfo; out AHolds, ADeclare: string);

  procedure Say(const AText, AValueType: string);
  begin
    AHolds := AText;
    ADeclare := 'TSqlColumn<' + AValueType + '>';
  end;

begin
  if AColumn.DataType in [ftInteger, ftAutoInc] then
    Say('a 32-bit integer', 'Integer')
  else if AColumn.DataType in IntegerTypes then
    Say('a small integer', 'Integer')
  else if AColumn.DataType = ftLargeint then
    Say('a 64-bit integer', 'Int64')
  else if AColumn.DataType in TextTypes then
    Say('text', 'string')
  else if AColumn.DataType = ftBoolean then
    Say('a Boolean', 'Boolean')
  else if AColumn.DataType in [ftFloat, ftSingle] then
    Say('floating point', 'Double')
  else if AColumn.DataType in DecimalTypes then
  begin
    var Suited := 'TSqlDecimal';
    if IsWholeNumber(AColumn, 9) then
      Suited := 'Integer'
    else if IsWholeNumber(AColumn, 18) then
      Suited := 'Int64'
    else if (AColumn.Scale <= 4) and (AColumn.Precision <= 19) then
      Suited := 'Currency';
    Say(Format('decimal(%d,%d)', [AColumn.Precision, AColumn.Scale]), Suited);
  end
  else if AColumn.DataType = ftDate then
    Say('a date', 'TDate')
  else if AColumn.DataType = ftTime then
    Say('a time', 'TTime')
  else if AColumn.DataType in [ftDateTime, ftTimeStamp] then
    Say('a date and time', 'TDateTime')
  else if AColumn.DataType = ftGuid then
    Say('a GUID', 'TGUID')
  else
  begin
    AHolds := 'of a type that has no typed column';
    ADeclare := 'TSqlField';
  end;
end;

class function TSqlValidation.Problems(const ASource: ISqlMetadataSource;
  const ARecords: array of PTypeInfo): TArray<string>;
begin
  if ASource = nil then
    raise ETypedSqlError.Create('There is no metadata source: pass e.g. TSqlADO.Metadata(Connection).');
  if Length(ARecords) = 0 then
    raise ETypedSqlError.Create('List the records to validate: nothing was checked.');
  // a stale entry must not make a changed database pass
  TSqlMetadataCache.Clear;
  Result := nil;
  for var Info in ARecords do
  begin
    var RecordName := string(Info.Name);
    var TableName: string;
    var Columns, ValueTypes: TArray<string>;
    try
      TSqlTables.Describe(Info, TableName, Columns, ValueTypes);
    except
      on E: ETypedSqlError do
      begin
        Result := Result + [E.Message];
        Continue;
      end;
    end;
    var Table: TSqlTableInfo;
    var Found := False;
    try
      Found := ASource.TryGetTable(TableName, Table);
    except
      // e.g. a database that does not exist: this record's problem, the others are still checked
      on E: Exception do
      begin
        Result := Result + [Format('Record %s: table %s could not be read: %s',
          [RecordName, TableName, E.Message])];
        Continue;
      end;
    end;
    if not Found then
    begin
      Result := Result + [Format('Record %s: table %s does not exist (or is not visible to this user).',
        [RecordName, TableName])];
      Continue;
    end;
    for var I := 0 to High(Columns) do
    begin
      var Column: TSqlColumnInfo;
      if not Table.TryGetColumn(Columns[I], Column) then
      begin
        Result := Result + [Format('Record %s: column %s.%s does not exist.',
          [RecordName, TableName, Columns[I]])];
        Continue;
      end;
      if ValueTypes[I] = '' then
        Continue;   // a TSqlField makes no claim about the type
      // 'System.Integer' and 'Data.FmtBcd.TBcd' without their units
      var Declared := ValueTypes[I].Substring(ValueTypes[I].LastIndexOf('.') + 1);
      if Fits(Declared, Column) then
        Continue;
      var Holds, Suited: string;
      Explain(Column, Holds, Suited);
      Result := Result + [Format('Record %s: column %s.%s is %s, not TSqlColumn<%s>: declare %s.',
        [RecordName, TableName, Columns[I], Holds, Declared, Suited])];
    end;
  end;
end;

class procedure TSqlValidation.Check(const ASource: ISqlMetadataSource; const ARecords: array of PTypeInfo);
begin
  var Found := Problems(ASource, ARecords);
  if Length(Found) > 0 then
    raise ETypedSqlError.Create('Schema validation failed:' + sLineBreak + string.Join(sLineBreak, Found));
end;

/// The unit a type is declared in: its qualified name without the name itself.
function UnitOf(const AType: TRttiType): string;
begin
  Result := AType.QualifiedName;
  var Cut := Length(Result) - Length(AType.Name) - 1;
  if Cut > 0 then
    Result := Copy(Result, 1, Cut);
end;

function UnitMatches(const AUnit: string; const APatterns: TArray<string>): Boolean;
begin
  for var Pattern in APatterns do
    if Pattern.EndsWith('.*') then
    begin
      if AUnit.StartsWith(Copy(Pattern, 1, Length(Pattern) - 1), True) then
        Exit(True);
    end
    else if SameText(AUnit, Pattern) then
      Exit(True);
  Result := False;
end;

class function TSqlValidation.Discover(const AMatch: TFunc<TRttiType, Boolean>): TArray<PTypeInfo>;
begin
  var Context := TRttiContext.Create;
  var Found := TList<TRttiType>.Create;
  try
    for var RttiType in Context.GetTypes do
      if RttiType.TypeKind = tkRecord then
        for var Attribute in RttiType.GetAttributes do
          if Attribute is TableAttribute then
          begin
            if not Assigned(AMatch) or AMatch(RttiType) then
              Found.Add(RttiType);
            Break;
          end;
    Found.Sort(TComparer<TRttiType>.Construct(
      function(const ALeft, ARight: TRttiType): Integer
      begin
        Result := CompareText(ALeft.QualifiedName, ARight.QualifiedName);
      end));
    SetLength(Result, Found.Count);
    for var I := 0 to Found.Count - 1 do
      Result[I] := Found[I].Handle;
  finally
    Found.Free;
  end;
end;

class function TSqlValidation.FindTables: TArray<PTypeInfo>;
begin
  Result := Discover(nil);
end;

class function TSqlValidation.FindTables(const AUnits: array of string): TArray<PTypeInfo>;
begin
  var Patterns: TArray<string>;
  SetLength(Patterns, Length(AUnits));
  for var I := 0 to High(AUnits) do
    Patterns[I] := AUnits[I];
  Result := Discover(
    function(AType: TRttiType): Boolean
    begin
      Result := UnitMatches(UnitOf(AType), Patterns);
    end);
end;

class function TSqlValidation.FindTables(const AFilter: TFunc<TRttiType, Boolean>): TArray<PTypeInfo>;
begin
  Result := Discover(AFilter);
end;

/// Problems for the found records; none found is an error, because then nothing would be checked.
function ProblemsOf(const ASource: ISqlMetadataSource; const AFound: TArray<PTypeInfo>): TArray<string>;
begin
  if Length(AFound) = 0 then
    raise ETypedSqlError.Create('No table record was found, so nothing was checked: check the unit names or the ' +
      'filter. A record that nothing refers to is only found when the project sets {$STRONGLINKTYPES ON}, and ' +
      'a record declared in an implementation section is never found: list it with Check instead.');
  Result := TSqlValidation.Problems(ASource, AFound);
end;

class function TSqlValidation.ProblemsAll(const ASource: ISqlMetadataSource): TArray<string>;
begin
  Result := ProblemsOf(ASource, FindTables);
end;

class function TSqlValidation.ProblemsAll(const ASource: ISqlMetadataSource;
  const AUnits: array of string): TArray<string>;
begin
  Result := ProblemsOf(ASource, FindTables(AUnits));
end;

class function TSqlValidation.ProblemsAll(const ASource: ISqlMetadataSource;
  const AFilter: TFunc<TRttiType, Boolean>): TArray<string>;
begin
  Result := ProblemsOf(ASource, FindTables(AFilter));
end;

/// Raises the problems as one error.
procedure RaiseProblems(const AProblems: TArray<string>);
begin
  if Length(AProblems) > 0 then
    raise ETypedSqlError.Create('Schema validation failed:' + sLineBreak + string.Join(sLineBreak, AProblems));
end;

class procedure TSqlValidation.CheckAll(const ASource: ISqlMetadataSource);
begin
  RaiseProblems(ProblemsAll(ASource));
end;

class procedure TSqlValidation.CheckAll(const ASource: ISqlMetadataSource; const AUnits: array of string);
begin
  RaiseProblems(ProblemsAll(ASource, AUnits));
end;

class procedure TSqlValidation.CheckAll(const ASource: ISqlMetadataSource; const AFilter: TFunc<TRttiType, Boolean>);
begin
  RaiseProblems(ProblemsAll(ASource, AFilter));
end;

end.
