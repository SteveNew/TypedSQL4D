{*
 * Test.Ib.Support
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * OpenFireDAC, RecreateSchema, DropEverything — the InterBase test database.
 *}

unit Test.Ib.Support;

interface

uses
  System.SysUtils, Winapi.Windows, FireDAC.Comp.Client;

/// <summary>A FireDAC connection to the test database; the caller frees it.</summary>
function OpenFireDAC: TFDConnection;
/// <summary>The major version of the test server as the dialect names it: 14 (2020) or 15.</summary>
function ServerMajor: Integer;
/// <summary>Drops every table, view, trigger, generator and domain in the test database.</summary>
procedure DropEverything;
/// <summary>Drops everything in the test database and creates the test tables.</summary>
procedure RecreateSchema;

implementation

uses
  FireDAC.Phys.IB, TypedSql.Metadata;

const
  Variable = 'TYPEDSQL_TEST_INTERBASE';

var
  // FireDAC picks the first ibclient on the path unless it is told which one belongs to the server
  DriverLink: TFDPhysIBDriverLink;

/// Reads "key=value;key=value" from the environment variable.
function Setting(const AName: string; ARequired: Boolean): string;
begin
  Result := '';
  for var Part in GetEnvironmentVariable(Variable).Split([';']) do
  begin
    var Pair := Part.Split(['=']);
    if (Length(Pair) = 2) and SameText(Trim(Pair[0]), AName) then
      Result := Trim(Pair[1]);
  end;
  if ARequired and (Result = '') then
    raise Exception.CreateFmt('%s must be "server=...;port=...;database=<path>;user=...;password=..." (and ' +
      'optionally client=<path to ibclient64.dll of the server being tested>); "%s" is missing.',
      [Variable, AName]);
end;

function OpenFireDAC: TFDConnection;
begin
  var Database := Setting('database', True);
  // the tests drop everything in the database
  if not ChangeFileExt(ExtractFileName(Database), '').EndsWith('_test', True) then
    raise Exception.CreateFmt('Refusing to run against "%s": the database file name must end in _test.', [Database]);
  var Server := Setting('server', True);
  if not SameText(Server, 'localhost') and (Server <> '127.0.0.1') then
    raise Exception.CreateFmt('Refusing to run against "%s": only localhost is used for tests.', [Server]);
  var Client := Setting('client', False);
  if (Client <> '') and (DriverLink = nil) then
  begin
    // the client library loads its own libraries from its folder, which Windows only searches through PATH
    SetEnvironmentVariable('PATH', PChar(ExtractFilePath(Client) + ';' + GetEnvironmentVariable('PATH')));
    DriverLink := TFDPhysIBDriverLink.Create(nil);
    DriverLink.VendorLib := Client;
  end;
  Result := TFDConnection.Create(nil);
  try
    Result.Params.Add('DriverID=IB');
    Result.Params.Add('Protocol=TCPIP');
    Result.Params.Add('Server=' + Server);
    Result.Params.Add('Port=' + Setting('port', True));
    Result.Params.Add('Database=' + Database);
    Result.Params.Add('User_Name=' + Setting('user', True));
    Result.Params.Add('Password=' + Setting('password', False));
    // a database created without it cannot hold Unicode text
    Result.Params.Add('CharacterSet=UTF8');
    Result.Connected := True;
  except
    Result.Free;
    raise;
  end;
end;

function ServerMajor: Integer;
begin
  var Connection := OpenFireDAC;
  try
    Result := Connection.ConnectionMetaDataIntf.ServerVersion div 100000000;
  finally
    Connection.Free;
  end;
end;

procedure DropEverything;
begin
  var Connection := OpenFireDAC;
  try
    var Names := TFDQuery.Create(nil);
    try
      Names.Connection := Connection;
      // triggers first, since a table they write to cannot be dropped; then views, tables, generators and
      // domains: user objects only
      for var Pass in ['SELECT RDB$TRIGGER_NAME, ''TRIGGER'' FROM RDB$TRIGGERS WHERE COALESCE(RDB$SYSTEM_FLAG, 0) = 0',
        'SELECT RDB$RELATION_NAME, ''VIEW'' FROM RDB$RELATIONS WHERE COALESCE(RDB$SYSTEM_FLAG, 0) = 0 ' +
          'AND RDB$VIEW_BLR IS NOT NULL',
        'SELECT RDB$RELATION_NAME, ''TABLE'' FROM RDB$RELATIONS WHERE COALESCE(RDB$SYSTEM_FLAG, 0) = 0 ' +
          'AND RDB$VIEW_BLR IS NULL',
        'SELECT RDB$GENERATOR_NAME, ''GENERATOR'' FROM RDB$GENERATORS WHERE COALESCE(RDB$SYSTEM_FLAG, 0) = 0',
        'SELECT RDB$FIELD_NAME, ''DOMAIN'' FROM RDB$FIELDS WHERE COALESCE(RDB$SYSTEM_FLAG, 0) = 0 ' +
          'AND RDB$FIELD_NAME NOT LIKE ''RDB$%'' AND RDB$FIELD_NAME NOT LIKE ''SQL$%'''] do
      begin
        Names.Open(Pass);
        var Drops: TArray<string> := nil;
        while not Names.Eof do
        begin
          Drops := Drops + ['DROP ' + Names.Fields[1].AsString + ' "' + TrimRight(Names.Fields[0].AsString) + '"'];
          Names.Next;
        end;
        Names.Close;
        for var Drop in Drops do
          Connection.ExecSQL(Drop);
      end;
    finally
      Names.Free;
    end;
  finally
    Connection.Free;
  end;
  TSqlMetadataCache.Clear;
end;

procedure RecreateSchema;
const
  // InterBase has no identity columns and no BIGINT: a key is filled by a BEFORE INSERT trigger from a
  // generator (only when the key is NULL), and a 64-bit integer is NUMERIC(18,0)
  Statements: array[0..15] of string = (
    'CREATE DOMAIN SHORTNAME AS VARCHAR(20)',
    'CREATE TABLE CUSTOMERS (CUSTOMERID INTEGER NOT NULL PRIMARY KEY, ' +
      'COMPANYNAME VARCHAR(40) NOT NULL, CITY VARCHAR(15), CODE CHAR(10), NOTES BLOB SUB_TYPE TEXT, ' +
      'BALANCE NUMERIC(18,4), RATIO DECIMAL(9,2), "ACTIVE" BOOLEAN, BORN DATE, ALARM TIME, ' +
      'STAMP TIMESTAMP, BIG NUMERIC(18,0), SMALL SMALLINT, PRICE FLOAT, WEIGHT DOUBLE PRECISION, ' +
      'PAYLOAD BLOB, NICK SHORTNAME, DOUBLED COMPUTED BY (CUSTOMERID * 2))',
    'CREATE GENERATOR GEN_CUSTOMERS',
    'CREATE TRIGGER TRG_CUSTOMERS FOR CUSTOMERS ACTIVE BEFORE INSERT POSITION 0 AS BEGIN ' +
      'IF (NEW.CUSTOMERID IS NULL) THEN NEW.CUSTOMERID = GEN_ID(GEN_CUSTOMERS, 1); END',
    'CREATE TABLE "Order Details" (ORDERID INTEGER NOT NULL PRIMARY KEY, "Unit Price" NUMERIC(10,2))',
    'CREATE GENERATOR GEN_DETAILS',
    'CREATE TRIGGER TRG_DETAILS FOR "Order Details" ACTIVE BEFORE INSERT POSITION 0 AS BEGIN ' +
      'IF (NEW.ORDERID IS NULL) THEN NEW.ORDERID = GEN_ID(GEN_DETAILS, 1); END',
    'CREATE TABLE TAGS (TAGID INTEGER NOT NULL PRIMARY KEY, LABEL VARCHAR(100))',
    'CREATE GENERATOR GEN_TAGS',
    'CREATE TRIGGER TRG_TAGS FOR TAGS ACTIVE BEFORE INSERT POSITION 0 AS BEGIN ' +
      'IF (NEW.TAGID IS NULL) THEN NEW.TAGID = GEN_ID(GEN_TAGS, 1); END',
    'CREATE VIEW CITIES AS SELECT CUSTOMERID, CITY FROM CUSTOMERS',
    'CREATE TABLE PLAIN ("VALUE" INTEGER)',
    'CREATE TABLE ORDERS (ORDERID INTEGER NOT NULL PRIMARY KEY, CUSTOMERID INTEGER, ' +
      'TOTAL NUMERIC(10,2), ORDERDATE DATE)',
    'CREATE GENERATOR GEN_ORDERS',
    'CREATE TRIGGER TRG_ORDERS FOR ORDERS ACTIVE BEFORE INSERT POSITION 0 AS BEGIN ' +
      'IF (NEW.ORDERID IS NULL) THEN NEW.ORDERID = GEN_ID(GEN_ORDERS, 1); END',
    'CREATE TABLE "mixedCase" ("lowerColumn" INTEGER)');
begin
  DropEverything;
  var Connection := OpenFireDAC;
  try
    for var Sql in Statements do
      Connection.ExecSQL(Sql);
  finally
    Connection.Free;
  end;
  TSqlMetadataCache.Clear;
end;

initialization

finalization
  DriverLink.Free;

end.
