{*
 * SqlPreview
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * Console sample — builds typical queries and prints the SQL and parameters for SQL Server and SQLite; no database needed.
 *}

program SqlPreview;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Data.DB,
  TypedSql,
  Shop.Schema in '..\Shared\Shop.Schema.pas';

procedure Heading(const ATitle: string);
begin
  Writeln;
  Writeln('=== ', ATitle, ' ', StringOfChar('=', 70 - Length(ATitle)));
end;

procedure Show(const ATitle: string; const ABuilder: ISqlStatement);
begin
  Heading(ATitle);
  Writeln('-- SQL Server');
  Writeln(ABuilder.DebugText(SqlServerDialect));
  Writeln('-- SQLite');
  Writeln(ABuilder.DebugText(SQLiteDialect));
end;

procedure ShowRefused(const ATitle: string; const AAction: TProc);
begin
  Heading(ATitle);
  try
    AAction();
    Writeln('(no error)');
  except
    on E: ETypedSqlError do
      Writeln('ETypedSqlError: ', E.Message);
  end;
end;

procedure Queries;
begin
  // the argument is the alias in the SQL; leave it out to use the table name
  var C := TSqlTables.Get<TCustomer>('c');
  var O := TSqlTables.Get<TOrders>('o');

  Show('All customers', TSql.SelectFrom(TSqlTables.Get<TCustomer>.Table));

  // parentheses are required: in Delphi "and" binds tighter than "="
  Show('Join, filter and order',
    TSql.Select([C.Name, C.City, O.Total])
      .From(C.Table)
      .Join(O.Table).On(O.CustomerId = C.Id)
      .Where((C.Country = 'DK') and (O.Total > 1000))
      .OrderBy(C.Name));

  // two columns called Id: one of them gets another name
  Show('Lists, text search and result names',
    TSql.Select([C.Id, C.Name, O.Id.Named('OrderId')])
      .From(C.Table)
      .LeftJoin(O.Table).On(O.CustomerId = C.Id)
      .Where(C.Country.IsIn(['DK', 'SE', 'NO']))
      .Where(TSql.AnyOf([C.Name.StartsWith('A_'), C.City.IsNull])));

  Show('Paging (Skip requires OrderBy)',
    TSql.SelectFrom(C.Table).OrderBy(C.Name).OrderBy(C.Id).Skip(40).Take(20));

  Show('Totals per customer',
    TSql.Select([O.CustomerId, TSql.CountAll.Named('Orders'), O.Total.Sum.Named('Revenue')])
      .From(O.Table)
      .GroupBy([O.CustomerId])
      .Having(O.Total.Sum > 5000)
      .OrderByDesc(O.Total.Sum.Named('Revenue')));

  // the escape hatch for what the builder cannot express; values are still parameters
  Show('Raw (use sparingly)',
    TSql.SelectFrom(C.Table).Where(TSql.Raw('UPPER(c.Name) = ?', ['ACME'])));
end;

/// What a search form would do: only the filled-in fields become conditions.
procedure OptionalFilters(const AName, ACity: string; AOnlyDanish: Boolean);
begin
  var C := TSqlTables.Get<TCustomer>('c');
  var Filter: TSqlCondition;                  // starts empty
  if AName <> '' then
    Filter := Filter and C.Name.Contains(AName);
  if AOnlyDanish then
    Filter := Filter and (C.Country = 'DK');

  Show(Format('Optional filters: name="%s", city="%s", only Danish=%s',
    [AName, ACity, BoolToStr(AOnlyDanish, True)]),
    TSql.SelectFrom(C.Table).Where(Filter).WhereIf(ACity <> '', C.City = ACity));
end;

procedure Changes;
begin
  var C := TSqlTables.Get<TCustomer>;
  var O := TSqlTables.Get<TOrders>;
  var CutOff: TDateTime := EncodeDate(2020, 1, 1);

  Show('Insert',
    TSql.InsertInto(C.Table).Value(C.Name, 'Acme').Value(C.City, 'Aarhus'));
  Show('Update based on the current value',
    TSql.Update(O.Table).SetValue(O.Total, O.Total + 25).Where(O.Id = 7));
  Show('Delete',
    TSql.DeleteFrom(C.Table).Where(C.Created < CutOff));
end;

/// Column metadata gives parameters their real types. The adapters will read it from the
/// database; here a little of it is typed in by hand to show the difference.
function CustomerMetadata: ISqlMetadataSource;

  function Column(const AName: string; AType: TFieldType; ASize: Integer): TSqlColumnInfo;
  begin
    Result := Default(TSqlColumnInfo);
    Result.Name := AName;
    Result.DataType := AType;
    Result.Size := ASize;
  end;

begin
  var Info := Default(TSqlTableInfo);
  Info.Name := 'Customer';
  Info.Columns := [Column('Id', ftInteger, 0), Column('Name', ftWideString, 100),
    Column('City', ftString, 50)];
  Info.Columns[0].Identity := True;
  var Source := TSqlMemoryMetadata.Create;
  Source.Add(Info);
  Result := Source;
end;

procedure WithMetadata;
begin
  var C := TSqlTables.Get<TCustomer>;
  var Metadata := CustomerMetadata;

  Heading('With metadata: nvarchar and varchar parameters differ');
  Writeln(TSql.SelectFrom(C.Table).Where((C.Name = 'Acme') and (C.City = 'Aarhus'))
    .DebugText(SqlServerDialect, Metadata));

  var Insert := TSql.InsertInto(C.Table).Value(C.Name, 'Acme');
  Heading('Insert returning the new key');
  Writeln('-- SQL Server');
  Writeln(Insert.BuildReturningKey(SqlServerDialect, Metadata).DebugText);
  Writeln('-- SQLite: the insert, then ', SQLiteDialect.LastKeyQuery);
  Writeln(Insert.BuildReturningKey(SQLiteDialect, Metadata).DebugText);
end;

procedure SafetyRails;
begin
  var C := TSqlTables.Get<TCustomer>;

  ShowRefused('Delete filtered only by an empty condition',
    procedure
    begin
      var Filter: TSqlCondition;                  // nothing was added to it
      TSql.DeleteFrom(C.Table).Where(Filter).Build(SqlServerDialect);
    end);
  ShowRefused('Paging without an order',
    procedure
    begin
      TSql.SelectFrom(C.Table).Skip(10).Build(SqlServerDialect);
    end);
end;

begin
  try
    Writeln('TypedSQL4D - SQL preview (no database is used)');
    Queries;
    OptionalFilters('', '', False);
    OptionalFilters('son', 'Odense', True);
    Changes;
    WithMetadata;
    SafetyRails;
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
