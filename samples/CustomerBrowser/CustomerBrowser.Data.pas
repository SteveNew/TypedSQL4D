{*
 * CustomerBrowser.Data
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TShopData, SmokeTest — the sample's database work, with either ADO or FireDAC.
 *}

unit CustomerBrowser.Data;

interface

uses
  System.SysUtils, Data.DB, Data.Win.ADODB, FireDAC.Comp.Client, TypedSql;

type
  TDriver = (drvADO, drvFireDAC);

  /// <summary>One connection to the sample database through the chosen driver.</summary>
  TShopData = class
  private
    FDriver: TDriver;
    FAdo: TADOConnection;
    FFireDAC: TFDConnection;
    procedure RunScript(const ASql: string);
    function Count(const ABuilder: ISqlStatement): Integer;
    function InsertKey(const AInsert: ISqlInsert): Int64;
    procedure Execute(const ABuilder: ISqlStatement);
  public
    constructor Create(ADriver: TDriver; const AServer, ADatabase: string);
    destructor Destroy; override;
    /// <summary>Creates the sample tables and a few rows, if they are not there yet.</summary>
    procedure Prepare;
    /// <summary>An open dataset for one page of customers; the caller frees it.</summary>
    function Page(const AQuery: ISqlSelect): TDataSet;
    /// <summary>Raises when the database no longer matches the sample's table records.</summary>
    procedure Validate;
    /// <summary>The SQL and parameters the query becomes.</summary>
    function Explain(const AQuery: ISqlStatement): string;
  end;

/// <summary>The search as a query: only filled-in fields become conditions.</summary>
function CustomerSearch(const AName, ACity: string; APage, APageSize: Integer): ISqlSelect;
/// <summary>Where the sample connects, from TYPEDSQL_TEST_SQLSERVER when it is set.</summary>
procedure DefaultSettings(out AServer, ADatabase: string);
/// <summary>Runs the data layer once with both drivers; raises when something fails.</summary>
procedure SmokeTest;

implementation

uses
  System.Variants, FireDAC.Stan.Def, FireDAC.Stan.Async, FireDAC.DApt, FireDAC.Phys.MSSQL,
  FireDAC.VCLUI.Wait, TypedSql.ADO, TypedSql.FireDAC, Shop.Schema;

procedure DefaultSettings(out AServer, ADatabase: string);
begin
  AServer := 'localhost';
  ADatabase := '';
  for var Part in GetEnvironmentVariable('TYPEDSQL_TEST_SQLSERVER').Split([';']) do
  begin
    var Pair := Part.Split(['=']);
    if Length(Pair) <> 2 then
      Continue;
    if SameText(Trim(Pair[0]), 'server') then
      AServer := Trim(Pair[1])
    else if SameText(Trim(Pair[0]), 'database') then
      ADatabase := Trim(Pair[1]);
  end;
end;

constructor TShopData.Create(ADriver: TDriver; const AServer, ADatabase: string);
begin
  inherited Create;
  FDriver := ADriver;
  if (AServer = '') or (ADatabase = '') then
    raise Exception.Create('Enter a server and a database.');
  if ADriver = drvADO then
  begin
    FAdo := TADOConnection.Create(nil);
    FAdo.LoginPrompt := False;
    FAdo.ConnectionString := Format('Provider=MSOLEDBSQL19;Data Source=%s;Initial Catalog=%s;' +
      'Integrated Security=SSPI;Use Encryption for Data=Mandatory;Trust Server Certificate=True',
      [AServer, ADatabase]);
    FAdo.Connected := True;
  end
  else
  begin
    FFireDAC := TFDConnection.Create(nil);
    FFireDAC.Params.Add('DriverID=MSSQL');
    FFireDAC.Params.Add('Server=' + AServer);
    FFireDAC.Params.Add('Database=' + ADatabase);
    FFireDAC.Params.Add('OSAuthent=Yes');
    FFireDAC.Params.Add('ODBCDriver=ODBC Driver 18 for SQL Server');
    FFireDAC.Params.Add('ODBCAdvanced=TrustServerCertificate=yes');
    FFireDAC.Connected := True;
  end;
end;

destructor TShopData.Destroy;
begin
  FAdo.Free;
  FFireDAC.Free;
  inherited;
end;

/// Creating a schema is outside the library, so these are the only SQL strings in the sample.
procedure TShopData.RunScript(const ASql: string);
begin
  if FDriver = drvADO then
    FAdo.Execute(ASql)
  else
    FFireDAC.ExecSQL(ASql);
end;

function TShopData.Page(const AQuery: ISqlSelect): TDataSet;
begin
  if FDriver = drvADO then
    Result := TSqlADO.Open(FAdo, AQuery)
  else
    Result := TSqlFireDAC.Open(FFireDAC, AQuery);
end;

function TShopData.Count(const ABuilder: ISqlStatement): Integer;
begin
  var Data: TDataSet;
  if FDriver = drvADO then
    Data := TSqlADO.Open(FAdo, ABuilder)
  else
    Data := TSqlFireDAC.Open(FFireDAC, ABuilder);
  try
    Result := Data.Fields[0].AsInteger;
  finally
    Data.Free;
  end;
end;

function TShopData.InsertKey(const AInsert: ISqlInsert): Int64;
begin
  if FDriver = drvADO then
    Result := TSqlADO.InsertReturningKey(FAdo, AInsert)
  else
    Result := TSqlFireDAC.InsertReturningKey(FFireDAC, AInsert);
end;

procedure TShopData.Execute(const ABuilder: ISqlStatement);
begin
  if FDriver = drvADO then
    TSqlADO.Execute(FAdo, ABuilder)
  else
    TSqlFireDAC.Execute(FFireDAC, ABuilder);
end;

procedure TShopData.Prepare;
const
  Names: array[0..11] of string = ('Anne', 'Bo', 'Carl', 'Dorte', 'Erik', 'Freja', 'Gorm', 'Hanne',
    'Ib', 'Jonna', 'Karl', 'Lone');
  Cities: array[0..2] of string = ('Aarhus', 'Odense', 'Vejle');
begin
  // Name and City are accent-insensitive, so that under Danish rules "Å" also finds the old
  // spelling "Aa" (Aarhus). With an accent-sensitive collation they sort together but do not match.
  RunScript('IF OBJECT_ID(''Customer'') IS NULL CREATE TABLE Customer (Id int IDENTITY PRIMARY KEY, ' +
    'Name nvarchar(50) COLLATE Danish_Norwegian_CI_AI NOT NULL, ' +
    'City nvarchar(50) COLLATE Danish_Norwegian_CI_AI, Country char(2), created_at datetime2(0))');
  RunScript('IF OBJECT_ID(''Orders'') IS NULL CREATE TABLE Orders (Id int IDENTITY PRIMARY KEY, ' +
    'CustomerId int NOT NULL, Total decimal(10,2), OrderDate date)');
  TSqlMetadataCache.Clear;

  var C := TSqlTables.Get<TCustomer>;
  var O := TSqlTables.Get<TOrders>;
  if Count(TSql.Select([TSql.CountAll.Named('N')]).From(C.Table)) > 0 then
    Exit;
  for var I := 0 to High(Names) do
  begin
    var Created: TDateTime := Now - I;
    var Customer := InsertKey(TSql.InsertInto(C.Table).Value(C.Name, Names[I])
      .Value(C.City, Cities[I mod 3]).Value(C.Country, 'DK').Value(C.Created, Created));
    var Day: TDate := Date - I;
    var Total: Double := 100 + I * 25;
    Execute(TSql.InsertInto(O.Table).Value(O.CustomerId, Customer).Value(O.Total, Total)
      .Value(O.OrderDate, Day));
  end;
end;

procedure TShopData.Validate;
begin
  var Metadata: ISqlMetadataSource;
  if FDriver = drvADO then
    Metadata := TSqlADO.Metadata(FAdo)
  else
    Metadata := TSqlFireDAC.Metadata(FFireDAC);
  TSqlValidation.Check(Metadata, [TypeInfo(TCustomer), TypeInfo(TOrders)]);
end;

function TShopData.Explain(const AQuery: ISqlStatement): string;
begin
  var Metadata: ISqlMetadataSource;
  if FDriver = drvADO then
    Metadata := TSqlADO.Metadata(FAdo)
  else
    Metadata := TSqlFireDAC.Metadata(FFireDAC);
  Result := AQuery.DebugText(SqlServerDialect, Metadata);
end;

function CustomerSearch(const AName, ACity: string; APage, APageSize: Integer): ISqlSelect;
begin
  var C := TSqlTables.Get<TCustomer>('c');
  Result := TSql.Select([C.Id, C.Name, C.City, C.Country])
    .From(C.Table)
    .WhereIf(AName <> '', C.Name.Contains(AName))
    .WhereIf(ACity <> '', C.City.StartsWith(ACity))
    .OrderBy(C.Name).OrderBy(C.Id)
    .Skip(APage * APageSize).Take(APageSize);
end;

procedure SmokeTest;
begin
  var Server, Database: string;
  DefaultSettings(Server, Database);
  for var Driver := Low(TDriver) to High(TDriver) do
  begin
    var Shop := TShopData.Create(Driver, Server, Database);
    try
      Shop.Prepare;
      Shop.Validate;
      var Query := CustomerSearch('', 'O', 0, 3);
      var Data := Shop.Page(Query);
      try
        if Data.IsEmpty then
          raise Exception.Create('The sample search found nothing.');
      finally
        Data.Free;
      end;
      Shop.Explain(Query);
      // the accent-insensitive column lets the Danish letter find the old spelling "Aa"
      var Danish := Shop.Page(CustomerSearch('', #$00C5, 0, 3));
      try
        if Danish.IsEmpty then
          raise Exception.CreateFmt('Searching for a city starting with %s did not find Aarhus.', [#$00C5]);
      finally
        Danish.Free;
      end;
    finally
      Shop.Free;
    end;
  end;
end;

end.
