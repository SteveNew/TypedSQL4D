{*
 * TypedSql.Schema
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TableAttribute, ColumnAttribute, TSqlTables — hand-written table records filled through RTTI.
 *}

unit TypedSql.Schema;

interface

uses
  System.SysUtils, System.TypInfo, System.Rtti, System.SyncObjs, System.Generics.Collections,
  TypedSql.Statement, TypedSql.Expressions;

type
  /// <summary>Names the database table or view a record describes.</summary>
  TableAttribute = class(TCustomAttribute)
  private
    FName: string;
  public
    /// <summary>Table or view name, optionally with schema.</summary>
    constructor Create(const AName: string);
    /// <summary>The declared name.</summary>
    property Name: string read FName;
  end;

  /// <summary>Names the column when it differs from the field name.</summary>
  ColumnAttribute = class(TCustomAttribute)
  private
    FName: string;
  public
    /// <summary>Column name.</summary>
    constructor Create(const AName: string);
    /// <summary>The declared name.</summary>
    property Name: string read FName;
  end;

  /// <summary>Creates filled table records.</summary>
  TSqlTables = class
  private type
    TColumnSlot = record
      Offset: Integer;
      Name: string;
      ValueType: string;   // T of TSqlColumn<T>; empty for TSqlField
    end;
    TShape = record
      TableName: string;
      TableOffset: Integer;
      Columns: TArray<TColumnSlot>;
    end;
  private
    // The only global mutable state: RTTI is read once per record type (design decision D1).
    // FLock guards the cache because threads may ask for tables at the same time.
    class var FLock: TCriticalSection;
    class var FShapes: TDictionary<PTypeInfo, TShape>;
    class constructor CreateCache;
    class destructor DestroyCache;
    class function ReadShape(ATypeInfo: PTypeInfo): TShape; static;
    class function ShapeOf(ATypeInfo: PTypeInfo): TShape; static;
    class procedure Fill(AInstance: Pointer; ATypeInfo: PTypeInfo; const AAlias: string); static;
  public
    /// <summary>A record of type T with its Table and every field filled in.
    /// Without an alias the table name is used.</summary>
    class function Get<T: record>(const AAlias: string = ''): T; static;
    /// <summary>The table and column names a record declares; used by validation.</summary>
    class procedure Describe(ATypeInfo: PTypeInfo; out ATableName: string;
      out AColumnNames: TArray<string>); overload; static;
    /// <summary>As above, with the value type of every column: the full name of T for a
    /// TSqlColumn&lt;T&gt;, empty for a TSqlField.</summary>
    class procedure Describe(ATypeInfo: PTypeInfo; out ATableName: string;
      out AColumnNames, AValueTypes: TArray<string>); overload; static;
  end;

implementation

constructor TableAttribute.Create(const AName: string);
begin
  inherited Create;
  FName := AName;
end;

constructor ColumnAttribute.Create(const AName: string);
begin
  inherited Create;
  FName := AName;
end;

class constructor TSqlTables.CreateCache;
begin
  FLock := TCriticalSection.Create;
  FShapes := TDictionary<PTypeInfo, TShape>.Create;
end;

class destructor TSqlTables.DestroyCache;
begin
  FShapes.Free;
  FLock.Free;
end;

/// The T of a TSqlColumn<T> field, from its RTTI name; raises for a type that is not supported.
function TypedValueName(const AFieldType, AField, ARecord: string): string;
const
  Supported: array[0..10] of string = ('System.Integer', 'System.Int64', 'System.string', 'System.Boolean',
    'System.Double', 'System.Currency', 'System.TDateTime', 'System.TDate', 'System.TTime', 'System.TGUID',
    'TypedSql.Expressions.TSqlDecimal');
begin
  Result := Copy(AFieldType, Pos('<', AFieldType) + 1, Length(AFieldType) - Pos('<', AFieldType) - 1);
  for var Name in Supported do
    if SameText(Name, Result) then
      Exit(Name);
  raise ETypedSqlError.CreateFmt('Field %s of record %s: TSqlColumn<%s> is not supported. Use Integer, ' +
    'Int64, string, Boolean, Double, Currency, TDateTime, TDate, TTime, TGUID or TSqlDecimal, or declare ' +
    'a TSqlField.', [AField, ARecord, Result]);
end;

class function TSqlTables.ReadShape(ATypeInfo: PTypeInfo): TShape;
begin
  var TypeName := string(ATypeInfo.Name);
  Result := Default(TShape);
  Result.TableOffset := -1;
  var Context := TRttiContext.Create;
  var RecordType := Context.GetType(ATypeInfo);
  for var Attribute in RecordType.GetAttributes do
    if Attribute is TableAttribute then
      Result.TableName := TableAttribute(Attribute).Name;
  if Result.TableName = '' then
    raise ETypedSqlError.CreateFmt('Record %s has no [Table(''name'')] attribute: add it above the record.',
      [TypeName]);
  for var Field in RecordType.GetFields do
  begin
    if (Field.FieldType <> nil) and (Field.FieldType.Handle = TypeInfo(TSqlTable)) then
    begin
      if Result.TableOffset >= 0 then
        raise ETypedSqlError.CreateFmt('Record %s has more than one TSqlTable field: keep one.', [TypeName]);
      Result.TableOffset := Field.Offset;
    end
    else if (Field.FieldType <> nil) and ((Field.FieldType.Handle = TypeInfo(TSqlField)) or
      Field.FieldType.Name.StartsWith('TSqlColumn<')) then
    begin
      var Slot: TColumnSlot;
      Slot.Offset := Field.Offset;
      Slot.ValueType := '';
      if Field.FieldType.Handle <> TypeInfo(TSqlField) then
      begin
        Slot.ValueType := TypedValueName(Field.FieldType.Name, Field.Name, TypeName);
        // TSqlColumn<T> holds exactly one TSqlField
        var Inner := Field.FieldType.GetFields;
        if (Length(Inner) <> 1) or (Inner[0].FieldType.Handle <> TypeInfo(TSqlField)) then
          raise ETypedSqlError.CreateFmt('Field %s of record %s is not a TypedSQL4D column.',
            [Field.Name, TypeName]);
        Inc(Slot.Offset, Inner[0].Offset);
      end;
      Slot.Name := Field.Name;
      for var Attribute in Field.GetAttributes do
        if Attribute is ColumnAttribute then
          Slot.Name := ColumnAttribute(Attribute).Name;
      Result.Columns := Result.Columns + [Slot];
    end
    else
      raise ETypedSqlError.CreateFmt('Field %s of record %s must be a column (TSqlColumn<T> or TSqlField) or the TSqlTable.',
        [Field.Name, TypeName]);
  end;
  if Result.TableOffset < 0 then
    raise ETypedSqlError.CreateFmt('Record %s needs a field of type TSqlTable, usually named Table.',
      [TypeName]);
end;

class function TSqlTables.ShapeOf(ATypeInfo: PTypeInfo): TShape;
begin
  FLock.Enter;
  try
    if not FShapes.TryGetValue(ATypeInfo, Result) then
    begin
      Result := ReadShape(ATypeInfo);
      FShapes.Add(ATypeInfo, Result);
    end;
  finally
    FLock.Leave;
  end;
end;

type
  PSqlTable = ^TSqlTable;
  PSqlField = ^TSqlField;

class procedure TSqlTables.Fill(AInstance: Pointer; ATypeInfo: PTypeInfo; const AAlias: string);
begin
  var Shape := ShapeOf(ATypeInfo);
  var Table := TSqlTable.Create(Shape.TableName, AAlias);
  PSqlTable(PByte(AInstance) + Shape.TableOffset)^ := Table;
  for var Slot in Shape.Columns do
    PSqlField(PByte(AInstance) + Slot.Offset)^ := Table.Column(Slot.Name);
end;

class function TSqlTables.Get<T>(const AAlias: string): T;
begin
  Result := Default(T);
  Fill(@Result, TypeInfo(T), AAlias);
end;

class procedure TSqlTables.Describe(ATypeInfo: PTypeInfo; out ATableName: string;
  out AColumnNames: TArray<string>);
begin
  var ValueTypes: TArray<string>;
  Describe(ATypeInfo, ATableName, AColumnNames, ValueTypes);
end;

class procedure TSqlTables.Describe(ATypeInfo: PTypeInfo; out ATableName: string;
  out AColumnNames, AValueTypes: TArray<string>);
begin
  if (ATypeInfo = nil) or (ATypeInfo.Kind <> tkRecord) and (ATypeInfo.Kind <> tkMRecord) then
    raise ETypedSqlError.Create('Pass TypeInfo of a table record.');
  var Shape := ShapeOf(ATypeInfo);
  ATableName := Shape.TableName;
  AColumnNames := nil;
  AValueTypes := nil;
  for var Slot in Shape.Columns do
  begin
    AColumnNames := AColumnNames + [Slot.Name];
    AValueTypes := AValueTypes + [Slot.ValueType];
  end;
end;

end.
