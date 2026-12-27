{*
 * Test.Mssql.Decimals
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TMssqlDecimalTests — high-precision decimals through both drivers against SQL Server.
 *}

unit Test.Mssql.Decimals;

interface

uses
  System.SysUtils, Data.DB, Data.FmtBcd, FireDAC.Comp.Client, FireDAC.DatS, FireDAC.Stan.Intf, FireDAC.Stan.Option,
  Data.Win.ADODB, DUnitX.TestFramework,
  TypedSql, TypedSql.Expressions, Test.Mssql.Support;

type
  [Table('Tiny')]
  TTiny = record
    Table: TSqlTable;
    Amount: TSqlColumn<TSqlDecimal>;
  end;

  [TestFixture]
  TMssqlDecimalTests = class
  private
    FFireDAC: TFDConnection;
    FAdo: TADOConnection;
    C: TCustomer;
    function Scalar(const ASql: string): string;
    procedure Check(AUseAdo, AWide: Boolean; const AValue: string);
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] [TestCase('ADO', 'True')] [TestCase('FireDAC', 'False')]
    procedure LongDecimalKeepsEveryDigit(AUseAdo: Boolean);
    [Test] [TestCase('ADO', 'True')] [TestCase('FireDAC', 'False')]
    procedure LargeMoneyKeepsEveryDigit(AUseAdo: Boolean);
    [Test] [TestCase('ADO', 'True')] [TestCase('FireDAC', 'False')]
    procedure OrdinaryValuesToo(AUseAdo: Boolean);
    [Test] [TestCase('ADO', 'True')] [TestCase('FireDAC', 'False')]
    procedure ProgramDecimalSeparatorChangesNothing(AUseAdo: Boolean);
    [Test] [TestCase('ADO', 'True')] [TestCase('FireDAC', 'False')]
    procedure ThirtyDecimalPlacesAreKept(AUseAdo: Boolean);
  end;

implementation

uses
  System.Variants, TypedSql.Statement, TypedSql.FireDAC, TypedSql.ADO;

procedure TMssqlDecimalTests.Setup;
begin
  RecreateSchema;
  FFireDAC := OpenFireDAC;
  FAdo := OpenADO;
  C := TSqlTables.Get<TCustomer>;
end;

procedure TMssqlDecimalTests.TearDown;
begin
  FAdo.Free;
  FFireDAC.Free;
end;

function TMssqlDecimalTests.Scalar(const ASql: string): string;
begin
  Result := VarToStrDef(FFireDAC.ExecSQLScalar(ASql), '<null>');
end;

/// Writes, searches and reads back one value through one driver.
procedure TMssqlDecimalTests.Check(AUseAdo, AWide: Boolean; const AValue: string);
begin
  var Column := C.Price.Field;   // either column, so untyped
  var ColumnName := 'Price';
  var Convert := 'CONVERT(varchar(60), Price, 2)';
  if AWide then
  begin
    Column := C.Wide.Field;
    ColumnName := 'Wide';
    Convert := 'CAST(Wide AS varchar(60))';
  end;
  var Value := StrToBcd(AValue, TFormatSettings.Invariant);
  FFireDAC.ExecSQL('DELETE FROM Customer');
  var Insert: ISqlStatement := TSql.InsertInto(C.Table).Value(C.Name, 'x').Value(Column, Value);
  var Search: ISqlStatement := TSql.Select([Column]).From(C.Table).Where(Column = Value);
  var Data: TDataSet;
  if AUseAdo then
  begin
    TSqlADO.Execute(FAdo, Insert);
    Assert.AreEqual(AValue, SqlRoundDecimalText(Scalar('SELECT ' + Convert + ' FROM Customer'), 20), 'stored');
    Data := TSqlADO.Open(FAdo, Search);
  end
  else
  begin
    TSqlFireDAC.Execute(FFireDAC, Insert);
    Assert.AreEqual(AValue, SqlRoundDecimalText(Scalar('SELECT ' + Convert + ' FROM Customer'), 20), 'stored');
    Data := TSqlFireDAC.Open(FFireDAC, Search);
  end;
  try
    Assert.IsFalse(Data.IsEmpty, 'found');
    // ADO itself holds about 28 digits when reading, whatever the column has; documented here
    // so that a change in the provider is noticed
    var Readable := AValue;
    if AUseAdo and (Length(AValue.Replace('-', '').Replace('.', '')) > 28) then
      Readable := Copy(AValue, 1, Pos('.', AValue) - 1);
    Assert.AreEqual(Readable,
      SqlRoundDecimalText(BcdToStr(Data.Fields[0].AsBCD, TFormatSettings.Invariant), 20), 'read back ' + ColumnName);
  finally
    Data.Free;
  end;
end;

procedure TMssqlDecimalTests.LongDecimalKeepsEveryDigit(AUseAdo: Boolean);
begin
  Check(AUseAdo, True, '1234567890123456789012345678.0123456789');
  Check(AUseAdo, True, '-1234567890123456789012345678.0123456789');
end;

procedure TMssqlDecimalTests.LargeMoneyKeepsEveryDigit(AUseAdo: Boolean);
begin
  // FireDAC reads money into a floating-point field by default, which rounds beyond about 15
  // digits; a map rule on the connection reads it as a decimal
  FFireDAC.FormatOptions.OwnMapRules := True;
  var Rule := FFireDAC.FormatOptions.MapRules.Add;
  Rule.SourceDataType := dtCurrency;
  Rule.TargetDataType := dtBCD;
  Check(AUseAdo, False, '922337203685477.5807');
  Check(AUseAdo, False, '-922337203685477.5807');
end;

procedure TMssqlDecimalTests.OrdinaryValuesToo(AUseAdo: Boolean);
begin
  Check(AUseAdo, True, '1.0000000001');
  Check(AUseAdo, False, '12.3456');
  Check(AUseAdo, True, '0');
end;

/// The value must not depend on how the program writes decimals, whatever Windows says.
procedure TMssqlDecimalTests.ProgramDecimalSeparatorChangesNothing(AUseAdo: Boolean);
begin
  var Saved := FormatSettings.DecimalSeparator;
  try
    for var Separator in [',', '.'] do
    begin
      FormatSettings.DecimalSeparator := Separator;
      FFireDAC.ExecSQL('DELETE FROM Customer');
      var Exact := StrToBcd('1.5', TFormatSettings.Invariant);
      var Floating: Double := 2.25;
      var Insert: ISqlStatement := TSql.InsertInto(C.Table).Value(C.Name, 'x').Value(C.Wide, Exact)
        .Value(C.Total, Floating);
      var Search: ISqlStatement := TSql.SelectFrom(C.Table).Where((C.Wide = Exact) and (C.Total = Floating));
      var Data: TDataSet;
      if AUseAdo then
      begin
        TSqlADO.Execute(FAdo, Insert);
        Data := TSqlADO.Open(FAdo, Search);
      end
      else
      begin
        TSqlFireDAC.Execute(FFireDAC, Insert);
        Data := TSqlFireDAC.Open(FFireDAC, Search);
      end;
      try
        Assert.AreEqual('1.5000000000/2.250000',
          Scalar('SELECT CONCAT(CAST(Wide AS varchar(60)), ''/'', CAST(Total AS varchar(60))) FROM Customer'),
          'stored with ' + Separator);
        Assert.IsFalse(Data.IsEmpty, 'found with ' + Separator);
      finally
        Data.Free;
      end;
    end;
  finally
    FormatSettings.DecimalSeparator := Saved;
  end;
end;

procedure TMssqlDecimalTests.ThirtyDecimalPlacesAreKept(AUseAdo: Boolean);
const
  Value = '0.000000000000000000000000000001';
begin
  FFireDAC.ExecSQL('DROP TABLE IF EXISTS Tiny');
  FFireDAC.ExecSQL('CREATE TABLE Tiny (Amount decimal(38,30))');
  try
    var T := TSqlTables.Get<TTiny>;
    var Exact := StrToBcd(Value, TFormatSettings.Invariant);
    var Insert: ISqlStatement := TSql.InsertInto(T.Table).Value(T.Amount, Exact);
    var Search: ISqlStatement := TSql.Select([TSql.CountAll.Named('N')]).From(T.Table).Where(T.Amount = Exact);
    var Data: TDataSet;
    if AUseAdo then
    begin
      TSqlADO.Execute(FAdo, Insert);
      Data := TSqlADO.Open(FAdo, Search);
    end
    else
    begin
      TSqlFireDAC.Execute(FFireDAC, Insert);
      Data := TSqlFireDAC.Open(FFireDAC, Search);
    end;
    try
      Assert.AreEqual(Value, Scalar('SELECT CAST(Amount AS varchar(60)) FROM Tiny'), 'stored');
      Assert.AreEqual(1, Data.Fields[0].AsInteger, 'found');
    finally
      Data.Free;
    end;
  finally
    FFireDAC.ExecSQL('DROP TABLE IF EXISTS Tiny');
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TMssqlDecimalTests);

end.
