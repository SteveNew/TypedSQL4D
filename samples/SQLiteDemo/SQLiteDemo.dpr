{*
 * SQLiteDemo
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * Console sample — a real round trip against an in-memory SQLite database through FireDAC.
 *}

program SQLiteDemo;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  System.Variants,
  FireDAC.Stan.Def,
  FireDAC.Stan.Async,
  FireDAC.DApt,
  FireDAC.Comp.Client,
  FireDAC.Phys.SQLite,
  FireDAC.Phys.SQLiteWrapper.Stat,
  FireDAC.ConsoleUI.Wait,
  TypedSql,
  TypedSql.FireDAC,
  Shop.Schema in '..\Shared\Shop.Schema.pas';

/// Creating a schema is outside the library, so these are the only SQL strings in the sample.
procedure CreateSampleDatabase(const AConnection: TFDConnection);
begin
  AConnection.Params.Add('DriverID=SQLite');
  AConnection.Params.Add('Database=:memory:');
  AConnection.Connected := True;
  AConnection.ExecSQL('CREATE TABLE Customer (Id INTEGER PRIMARY KEY, Name NVARCHAR(50) NOT NULL, ' +
    'City VARCHAR(30), Country CHAR(2), created_at DATETIME)');
  AConnection.ExecSQL('CREATE TABLE Orders (Id INTEGER PRIMARY KEY, CustomerId INTEGER NOT NULL, ' +
    'Total DECIMAL(10,2), OrderDate DATE)');
end;

procedure Heading(const ATitle: string);
begin
  Writeln;
  Writeln('=== ', ATitle);
end;

function AddCustomer(const AConnection: TFDConnection; const AName, ACity, ACountry: string): Int64;
begin
  // the records are checked against the database: a renamed column shows up here, not in a query
  TSqlValidation.Check(TSqlFireDAC.Metadata(AConnection), [TypeInfo(TCustomer), TypeInfo(TOrders)]);

  var C := TSqlTables.Get<TCustomer>;
  var Now_: TDateTime := Now;
  Result := TSqlFireDAC.InsertReturningKey(AConnection,
    TSql.InsertInto(C.Table).Value(C.Name, AName).Value(C.City, ACity)
      .Value(C.Country, ACountry).Value(C.Created, Now_));
end;

/// Many rows through one query: while the SQL stays the same, only the values are assigned.
procedure AddOrders(const AConnection: TFDConnection; ACustomerId: Int64; const ATotals: array of Currency);
begin
  var O := TSqlTables.Get<TOrders>;
  var Today: TDate := Date;
  var Query := TFDQuery.Create(nil);
  try
    Query.Connection := AConnection;
    for var Total in ATotals do
    begin
      TSqlFireDAC.Apply(Query, TSql.InsertInto(O.Table)
        .Value(O.CustomerId, ACustomerId).Value(O.Total, Total).Value(O.OrderDate, Today));
      Query.ExecSQL;
    end;
  finally
    Query.Free;
  end;
end;

procedure ShowOrders(const AConnection: TFDConnection; const ACity: string);
begin
  var C := TSqlTables.Get<TCustomer>('c');
  var O := TSqlTables.Get<TOrders>('o');
  var Filter: TSqlCondition;                  // starts empty
  if ACity <> '' then
    Filter := Filter and (C.City = ACity);

  var Query := TSqlFireDAC.Open(AConnection,
    TSql.Select([C.Name, C.City, O.Total])
      .From(C.Table)
      .Join(O.Table).On(O.CustomerId = C.Id)
      .Where(Filter)
      .OrderBy(C.Name).OrderBy(O.Total));
  try
    while not Query.Eof do
    begin
      // columns are named without strings
      Writeln(Format('  %-12s %-8s %10.2f', [Query.FieldByName(C.Name.AsName).AsString,
        Query.FieldByName(C.City.AsName).AsString, Query.FieldByName(O.Total.AsName).AsCurrency]));
      Query.Next;
    end;
  finally
    Query.Free;
  end;
end;

procedure Run(const AConnection: TFDConnection);
begin
  var C := TSqlTables.Get<TCustomer>;
  var O := TSqlTables.Get<TOrders>;

  Heading('Insert and get the new keys');
  var Anne := AddCustomer(AConnection, 'Anne', 'Aarhus', 'DK');
  var Bo := AddCustomer(AConnection, 'Bo', 'Odense', 'DK');
  Writeln('  Anne = ', Anne, ', Bo = ', Bo);
  AddOrders(AConnection, Anne, [120.50, 80, 995]);
  AddOrders(AConnection, Bo, [42]);

  Heading('All orders');
  ShowOrders(AConnection, '');
  Heading('Only Odense');
  ShowOrders(AConnection, 'Odense');

  Heading('Update from the current value, then delete');
  Writeln('  updated: ', TSqlFireDAC.Execute(AConnection,
    TSql.Update(O.Table).SetValue(O.Total, O.Total + 10).Where(O.CustomerId = Anne)));
  Writeln('  deleted: ', TSqlFireDAC.Execute(AConnection,
    TSql.DeleteFrom(O.Table).Where(O.CustomerId = Bo)));
  ShowOrders(AConnection, '');

  Heading('A delete filtered only by an empty condition is refused');
  try
    var Filter: TSqlCondition;                  // nothing was added to it
    TSqlFireDAC.Execute(AConnection, TSql.DeleteFrom(C.Table).Where(Filter));
  except
    on E: ETypedSqlError do
      Writeln('  ', E.Message);
  end;

  Heading('The SQL, with types read from the database');
  var Typed := TSqlTables.Get<TCustomer>('c');
  Writeln(TSql.SelectFrom(Typed.Table).Where(Typed.City = 'Aarhus')
    .DebugText(SQLiteDialect, TSqlFireDAC.Metadata(AConnection)));
end;

begin
  try
    var Connection := TFDConnection.Create(nil);
    try
      CreateSampleDatabase(Connection);
      Run(Connection);
    finally
      Connection.Free;
    end;
  except
    on E: Exception do
    begin
      Writeln(E.ClassName, ': ', E.Message);
      ExitCode := 1;
    end;
  end;
  // keep the window open when started from the IDE
  if DebugHook <> 0 then
  begin
    Writeln;
    Write('Press Enter to close.');
    Readln;
  end;
end.
