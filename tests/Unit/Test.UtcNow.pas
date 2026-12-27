{*
 * Test.UtcNow
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TUtcNowTests — TSql.UtcNow, the server's UTC time, in inserts, updates, conditions and selects.
 *}

unit Test.UtcNow;

interface

uses
  System.SysUtils, DUnitX.TestFramework, TypedSql, TypedSql.Expressions, TypedSql.Dialects, TypedSql.Metadata, Test.Support;

type
  [Table('Customer')]
  TStamped = record
    Table: TSqlTable;
    Id: TSqlColumn<Integer>;
    Name: TSqlColumn<string>;
    [Column('created_at')] Created: TSqlColumn<TDateTime>;
    Changed: TSqlColumn<TDateTime>;
    Loose: TSqlField;
  end;

  [TestFixture]
  TUtcNowTests = class
  private
    T: TStamped;
    /// ^ in AText stands for the server time as the dialect writes it
    procedure Check(const AStatement: ISqlStatement; const AText: string; AParams: Integer);
  public
    [Setup] procedure Setup;
    [Test] procedure InsertsServerTime;
    [Test] procedure InsertsServerTimeOnly;
    [Test] procedure UpdatesToServerTime;
    [Test] procedure UpdatesAnUntypedColumn;
    [Test] procedure ComparesWithServerTime;
    [Test] procedure SelectsServerTime;
    [Test] procedure ADateTimeValueStaysAParameter;
    [Test] procedure OnlyServerTimeIsAnExpressionInAnInsert;
    [Test] procedure ComparedServerTimeIsRoundedAsAStampInTheColumn;
  end;

implementation

procedure TUtcNowTests.Setup;
begin
  T := TSqlTables.Get<TStamped>('c');
end;

procedure TUtcNowTests.Check(const AStatement: ISqlStatement; const AText: string; AParams: Integer);
begin
  var Server := AStatement.Build(SqlServerDialect);
  Assert.AreEqual(AText.Replace('^', 'SYSUTCDATETIME()'), Server.Text, False);
  Assert.AreEqual(AParams, Integer(Length(Server.Params)));
  var Lite := AStatement.Build(SQLiteDialect);
  Assert.AreEqual(AText.Replace('^', 'strftime(''%Y-%m-%d %H:%M:%f'',''now'')'), Lite.Text, False);
  Assert.AreEqual(AParams, Integer(Length(Lite.Params)));
end;

procedure TUtcNowTests.InsertsServerTime;
begin
  Check(TSql.InsertInto(T.Table).Value(T.Name, 'Acme').Value(T.Created, TSql.UtcNow),
    'INSERT INTO Customer (Name, created_at) VALUES (:p1, ^)', 1);
end;

procedure TUtcNowTests.InsertsServerTimeOnly;
begin
  Check(TSql.InsertInto(T.Table).Value(T.Created, TSql.UtcNow).Value(T.Changed, TSql.UtcNow),
    'INSERT INTO Customer (created_at, Changed) VALUES (^, ^)', 0);
end;

procedure TUtcNowTests.UpdatesToServerTime;
begin
  Check(TSql.Update(T.Table).SetValue(T.Created, TSql.UtcNow).Where(T.Id = 1),
    'UPDATE Customer SET created_at = ^ WHERE Id = :p1', 1);
end;

procedure TUtcNowTests.UpdatesAnUntypedColumn;
begin
  Check(TSql.Update(T.Table).SetValue(T.Loose, TSql.UtcNow.Field).AllRows, 'UPDATE Customer SET Loose = ^', 0);
end;

procedure TUtcNowTests.ComparesWithServerTime;
begin
  Check(TSql.SelectFrom(T.Table).Where((T.Created <= TSql.UtcNow) and (TSql.UtcNow > T.Changed)),
    'SELECT c.* FROM Customer c WHERE c.created_at <= ^ AND ^ > c.Changed', 0);
end;

procedure TUtcNowTests.SelectsServerTime;
begin
  Check(TSql.Select([TSql.UtcNow.Named('ServerTime')]).From(T.Table), 'SELECT ^ AS ServerTime FROM Customer c', 0);
end;

procedure TUtcNowTests.ADateTimeValueStaysAParameter;
begin
  var Moment: TDateTime := EncodeDate(2026, 2, 1);
  Check(TSql.InsertInto(T.Table).Value(T.Created, EncodeDate(2026, 1, 15)).Value(T.Changed, Moment),
    'INSERT INTO Customer (created_at, Changed) VALUES (:p1, :p2)', 2);
end;

procedure TUtcNowTests.OnlyServerTimeIsAnExpressionInAnInsert;
begin
  CheckRaises(procedure begin TSql.InsertInto(T.Table).Value(T.Changed, T.Created); end, 'no row');
  CheckRaises(procedure begin TSql.InsertInto(T.Table).Value(T.Changed, T.Created.Max); end, 'no row');
  CheckRaises(procedure begin TSql.InsertInto(T.Table).Value(T.Changed, TSql.UtcNow + 1.0); end, 'no row');
end;

procedure TUtcNowTests.ComparedServerTimeIsRoundedAsAStampInTheColumn;
begin
  var Info := Default(TSqlTableInfo);
  Info.Name := 'T';
  Info.Columns := [SqlServerColumnInfo('A', 'datetime', 8, 23, 3), SqlServerColumnInfo('B', 'smalldatetime', 4, 16, 0),
    SqlServerColumnInfo('C', 'datetime2', 7, 23, 3), SqlServerColumnInfo('D', 'datetime2', 8, 27, 7),
    SqlServerColumnInfo('E', 'datetime2', 6, 19, 0)];
  var Source := TSqlMemoryMetadata.Create;
  var Metadata: ISqlMetadataSource := Source;
  Source.Add(Info);
  var Table := TSqlTable.Create('T');
  var Now_ := TSql.UtcNow.Field;
  Assert.AreEqual('SELECT T.* FROM T WHERE T.A <= CAST(SYSUTCDATETIME() AS datetime) AND ' +
    'CAST(SYSUTCDATETIME() AS smalldatetime) > T.B AND T.C = CAST(SYSUTCDATETIME() AS datetime2(3)) AND ' +
    'T.D <= SYSUTCDATETIME() AND T.E <= CAST(SYSUTCDATETIME() AS datetime2(0))',
    TSql.SelectFrom(Table).Where((Table.Column('A') <= Now_) and (Now_ > Table.Column('B')) and
      (Table.Column('C') = Now_) and (Table.Column('D') <= Now_) and (Table.Column('E') <= Now_))
      .AsSql(SqlServerDialect, Metadata), False);
  // an assignment is rounded by the database itself
  Assert.AreEqual('UPDATE T SET A = SYSUTCDATETIME()',
    TSql.Update(Table).SetValue(Table.Column('A'), Now_).AllRows.AsSql(SqlServerDialect, Metadata), False);
end;

initialization
  TDUnitX.RegisterTestFixture(TUtcNowTests);

end.
