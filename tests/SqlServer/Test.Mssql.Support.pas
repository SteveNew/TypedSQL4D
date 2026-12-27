{*
 * Test.Mssql.Support
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TCustomer, TOrders, OpenFireDAC, OpenADO, RecreateSchema — the SQL Server test database.
 *}

unit Test.Mssql.Support;

interface

uses
  System.SysUtils, FireDAC.Comp.Client, Data.Win.ADODB, Data.FmtBcd, TypedSql, TypedSql.Expressions;

type
  [Table('Customer')]
  TCustomer = record
    Table: TSqlTable;
    Id: TSqlColumn<Integer>;
    Name, City, Code, Notes, Plain: TSqlColumn<string>;
    Created, Stamp3, Stamp7, Minute: TSqlColumn<TDateTime>;
    Born: TSqlColumn<TDate>;
    Alarm: TSqlColumn<TTime>;
    Active: TSqlColumn<Boolean>;
    Uid: TSqlColumn<TGUID>;
    Total, Wide: TSqlColumn<TSqlDecimal>;
    Price: TSqlColumn<Currency>;
    Big: TSqlColumn<Int64>;
    Twice: TSqlColumn<Integer>;
  end;

  [Table('Orders')]
  TOrders = record
    Table: TSqlTable;
    Id, CustomerId: TSqlColumn<Integer>;
    Total: TSqlColumn<Currency>;
    OrderDate: TSqlColumn<TDate>;
  end;

/// <summary>A FireDAC connection to the test database; the caller frees it.</summary>
function OpenFireDAC: TFDConnection;
/// <summary>An ADO connection to the test database; the caller frees it.</summary>
function OpenADO(const AExtra: string = ''): TADOConnection;
/// <summary>Drops every table and view in the test database.</summary>
procedure DropEverything;
/// <summary>Drops everything in the test database and creates the test tables.</summary>
procedure RecreateSchema;

implementation

const
  Variable = 'TYPEDSQL_TEST_SQLSERVER';

procedure ReadSettings(out AServer, ADatabase: string);
begin
  AServer := '';
  ADatabase := '';
  for var Part in GetEnvironmentVariable(Variable).Split([';']) do
  begin
    var Pair := Part.Split(['=']);
    if Length(Pair) <> 2 then
      Continue;
    if SameText(Trim(Pair[0]), 'server') then
      AServer := Trim(Pair[1])
    else if SameText(Trim(Pair[0]), 'database') then
      ADatabase := Trim(Pair[1]);
  end;
  if (AServer = '') or (ADatabase = '') then
    raise Exception.Create(Variable + ' must be "server=...;database=...".');
  // the tests drop everything in the database
  if not ADatabase.EndsWith('_Test', True) then
    raise Exception.CreateFmt('Refusing to run against "%s": the database name must end in _Test.', [ADatabase]);
end;

function OpenFireDAC: TFDConnection;
begin
  var Server, Database: string;
  ReadSettings(Server, Database);
  Result := TFDConnection.Create(nil);
  try
    Result.Params.Add('DriverID=MSSQL');
    Result.Params.Add('Server=' + Server);
    Result.Params.Add('Database=' + Database);
    Result.Params.Add('OSAuthent=Yes');
    Result.Params.Add('ODBCDriver=ODBC Driver 18 for SQL Server');
    Result.Params.Add('ODBCAdvanced=TrustServerCertificate=yes');
    Result.Connected := True;
  except
    Result.Free;
    raise;
  end;
end;

function OpenADO(const AExtra: string): TADOConnection;
begin
  var Server, Database: string;
  ReadSettings(Server, Database);
  Result := TADOConnection.Create(nil);
  try
    Result.LoginPrompt := False;
    Result.ConnectionString := Format('Provider=MSOLEDBSQL19;Data Source=%s;Initial Catalog=%s;' +
      'Integrated Security=SSPI;Use Encryption for Data=Mandatory;Trust Server Certificate=True;%s',
      [Server, Database, AExtra]);
    Result.Connected := True;
  except
    Result.Free;
    raise;
  end;
end;

procedure DropEverything;
const
  DropAll =
    'DECLARE @s nvarchar(max) = N''''; ' +
    'SELECT @s += N''DROP '' + CASE type WHEN ''V'' THEN N''VIEW '' WHEN ''SN'' THEN N''SYNONYM '' ELSE N''TABLE '' END + ' +
    'QUOTENAME(SCHEMA_NAME(schema_id)) + N''.'' + QUOTENAME(name) + N''; '' ' +
    'FROM sys.objects WHERE type IN (''U'', ''V'', ''SN'') AND is_ms_shipped = 0 ' +
    'ORDER BY CASE type WHEN ''U'' THEN 1 ELSE 0 END; ' +
    'EXEC sys.sp_executesql @s';
begin
  var Connection := OpenFireDAC;
  try
    Connection.ExecSQL(DropAll);
  finally
    Connection.Free;
  end;
  TSqlMetadataCache.Clear;
end;

procedure RecreateSchema;
const
  Tables: array[0..1] of string = (
    'CREATE TABLE Customer (Id int IDENTITY PRIMARY KEY, Name nvarchar(50) NOT NULL, City varchar(30), ' +
    'Code char(10), Notes nvarchar(max), Plain varchar(max), Created datetime, Stamp3 datetime2(3), ' +
    'Stamp7 datetime2(7), Born date, Alarm time, Active bit, Uid uniqueidentifier, Total decimal(18,6), ' +
    'Wide decimal(38,10), Price money, Big bigint, Twice AS (Id * 2), Minute smalldatetime)',
    'CREATE TABLE Orders (Id int IDENTITY PRIMARY KEY, CustomerId int, Total decimal(10,2), OrderDate date)');
begin
  DropEverything;
  var Connection := OpenFireDAC;
  try
    for var Sql in Tables do
      Connection.ExecSQL(Sql);
  finally
    Connection.Free;
  end;
  TSqlMetadataCache.Clear;
end;

end.
