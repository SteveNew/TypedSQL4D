{*
 * Test.Support
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * Render, Params, CheckSql, CheckRaises — assertion helpers shared by the unit tests.
 *}

unit Test.Support;

interface

uses
  System.SysUtils, System.Variants, Data.DB, DUnitX.TestFramework,
  TypedSql.Statement, TypedSql.Metadata, TypedSql.Dialects, TypedSql.Expressions;

/// <summary>Renders one condition against the given tables.</summary>
function Render(const ACondition: TSqlCondition; const ADialect: ISqlDialect;
  const AMetadata: ISqlMetadataSource; const ATables: array of TSqlTable): TSqlStatement;
/// <summary>All parameter descriptions joined by |.</summary>
function Params(const AStatement: TSqlStatement): string;
/// <summary>The parameter values joined by |.</summary>
function Values(const AStatement: TSqlStatement): string;
/// <summary>Renders a condition on both dialects and asserts text and values.</summary>
procedure CheckCondition(const ACondition: TSqlCondition; const ATables: array of TSqlTable;
  const ASql, AValues: string; const AMetadata: ISqlMetadataSource = nil);
/// <summary>Asserts that the call raises ETypedSqlError whose message contains AFragment.</summary>
procedure CheckRaises(const AProc: TProc; const AFragment: string = '');

/// <summary>Builds one column description.</summary>
function Col(const AName: string; AType: TFieldType; ASize: Integer = 0; APrecision: Integer = 0;
  AScale: Integer = 0; AIdentity: Boolean = False): TSqlColumnInfo;
/// <summary>Metadata for the sample Customer and Orders tables.</summary>
function SampleMetadata: ISqlMetadataSource;

implementation

function Col(const AName: string; AType: TFieldType; ASize, APrecision, AScale: Integer;
  AIdentity: Boolean): TSqlColumnInfo;
begin
  Result := Default(TSqlColumnInfo);
  Result.Name := AName;
  Result.DataType := AType;
  Result.Size := ASize;
  Result.Precision := APrecision;
  Result.Scale := AScale;
  Result.Identity := AIdentity;
end;

function SampleMetadata: ISqlMetadataSource;
begin
  var Source := TSqlMemoryMetadata.Create;
  var Info := Default(TSqlTableInfo);
  Info.Name := 'Customer';
  Info.Columns := [Col('Id', ftInteger, 0, 0, 0, True), Col('Name', ftWideString, 50),
    Col('City', ftString, 30), Col('Notes', ftWideMemo), Col('created_at', ftDateTime),
    Col('Active', ftBoolean), Col('Uid', ftGuid)];
  Source.Add(Info);
  Info.Name := 'Orders';
  Info.Columns := [Col('Id', ftInteger, 0, 0, 0, True), Col('CustomerId', ftInteger),
    Col('Total', ftBCD, 0, 10, 2), Col('OrderDate', ftDate), Col('Stock', ftInteger)];
  Source.Add(Info);
  Result := Source;
end;

function Render(const ACondition: TSqlCondition; const ADialect: ISqlDialect;
  const AMetadata: ISqlMetadataSource; const ATables: array of TSqlTable): TSqlStatement;
begin
  var Context := TSqlRenderContext.Create(ADialect, AMetadata);
  try
    for var Table in ATables do
      Context.RegisterTable(Table);
    var Text := RenderCondition(ACondition, Context);
    Result := Context.Statement(Text);
  finally
    Context.Free;
  end;
end;

function Params(const AStatement: TSqlStatement): string;
begin
  Result := '';
  for var Param in AStatement.Params do
  begin
    if Result <> '' then
      Result := Result + '|';
    Result := Result + Param.Describe;
  end;
end;

function Values(const AStatement: TSqlStatement): string;
begin
  Result := '';
  for var I := 0 to High(AStatement.Params) do
  begin
    Assert.AreEqual('p' + IntToStr(I + 1), AStatement.Params[I].Name);
    if I > 0 then
      Result := Result + '|';
    Result := Result + AStatement.Params[I].ValueText;
  end;
end;

procedure CheckCondition(const ACondition: TSqlCondition; const ATables: array of TSqlTable;
  const ASql, AValues: string; const AMetadata: ISqlMetadataSource);
begin
  var Dialects: TArray<ISqlDialect> := [SqlServerDialect, SQLiteDialect];
  for var Dialect in Dialects do
  begin
    var Statement := Render(ACondition, Dialect, AMetadata, ATables);
    Assert.AreEqual(ASql, Statement.Text, False);
    Assert.AreEqual(AValues, Values(Statement), False);
  end;
end;

procedure CheckRaises(const AProc: TProc; const AFragment: string);
begin
  try
    AProc();
  except
    on E: ETypedSqlError do
    begin
      if AFragment <> '' then
        Assert.IsTrue(Pos(AFragment, E.Message) > 0,
          Format('Message "%s" does not contain "%s"', [E.Message, AFragment]));
      Exit;
    end;
  end;
  Assert.Fail('Expected ETypedSqlError containing "' + AFragment + '"');
end;

end.
