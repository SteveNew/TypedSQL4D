{*
 * Test.PreparedCheck
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TPreparedCheckTests — ExecSQL and Open of a prepared handle refuse to run while a placeholder was not set.
 *}

unit Test.PreparedCheck;

interface

uses
  System.SysUtils, DUnitX.TestFramework, TypedSql, TypedSql.Expressions, TypedSql.Dialects, TypedSql.Statement,
  TypedSql.Prepared, Test.Params, Test.Support;

type
  /// A handle that records what it was given and how often it ran, in place of a driver.
  TRecordingPrepared = class(TSqlPreparedBase)
  protected
    procedure AssignValue(AIndex: Integer; const AValue: Variant); override;
    procedure AssignNull(AIndex: Integer); override;
    procedure RunExecSQL; override;
    procedure RunOpen; override;
  public
    Assigned: Integer;
    Executed: Integer;
    Opened: Integer;
  end;

  [TestFixture]
  TPreparedCheckTests = class
  private
    T: TParamCustomer;
    Core: TRecordingPrepared;
    Handle: TSqlPrepared;
    Name, City: TSqlColumn<string>;
    Key: TSqlColumn<Integer>;
    procedure Prepare(const AStatement: ISqlStatement);
  public
    [Setup] procedure Setup;
    [Test] procedure RunsWhenEveryPlaceholderIsSet;
    [Test] procedure ForgottenPlaceholderStopsTheRunAndIsNamed;
    [Test] procedure EveryRunNeedsFreshValues;
    [Test] procedure SettingNullCountsAsSet;
    [Test] procedure OnePlaceholderUsedTwiceNeedsOneValue;
    [Test] procedure OpenChecksToo;
    [Test] procedure AFailedCheckKeepsWhatWasSet;
  end;

implementation

procedure TRecordingPrepared.AssignValue(AIndex: Integer; const AValue: Variant);
begin
  Inc(Assigned);
end;

procedure TRecordingPrepared.AssignNull(AIndex: Integer);
begin
  Inc(Assigned);
end;

procedure TRecordingPrepared.RunExecSQL;
begin
  Inc(Executed);
end;

procedure TRecordingPrepared.RunOpen;
begin
  Inc(Opened);
end;

procedure TPreparedCheckTests.Setup;
begin
  T := TSqlTables.Get<TParamCustomer>;
  Name := TSql.Param<string>;
  City := TSql.Param<string>;
  Key := TSql.Param<Integer>;
end;

procedure TPreparedCheckTests.Prepare(const AStatement: ISqlStatement);
begin
  Core := TRecordingPrepared.Create(AStatement.Build(SqlServerDialect, nil));
  Handle := TSqlPrepared.Create(Core);
end;

procedure TPreparedCheckTests.RunsWhenEveryPlaceholderIsSet;
begin
  Prepare(TSql.Update(T.Table).SetValue(T.Name, Name).SetValue(T.City, City).Where(T.Id = Key));
  Handle.SetValue(Name, 'Ann');
  Handle.SetValue(City, 'Aarhus');
  Handle.SetValue(Key, 1);
  Handle.ExecSQL;
  Assert.AreEqual(1, Core.Executed);
end;

procedure TPreparedCheckTests.ForgottenPlaceholderStopsTheRunAndIsNamed;
begin
  Prepare(TSql.Update(T.Table).SetValue(T.Name, Name).SetValue(T.City, City).Where(T.Id = Key));
  Handle.SetValue(Name, 'Ann');
  Handle.SetValue(Key, 1);
  // City is p2: the message names it and says what to do
  CheckRaises(procedure begin Handle.ExecSQL; end, 'not set: p2');
  CheckRaises(procedure begin Handle.ExecSQL; end, 'SetValue or SetNull');
  Assert.AreEqual(0, Core.Executed, 'nothing may run with a placeholder missing');
end;

procedure TPreparedCheckTests.EveryRunNeedsFreshValues;
begin
  Prepare(TSql.Update(T.Table).SetValue(T.City, City).Where(T.Id = Key));
  Handle.SetValue(City, 'Aarhus');
  Handle.SetValue(Key, 1);
  Handle.ExecSQL;
  // the next row forgot the key: it would silently repeat the last one
  Handle.SetValue(City, 'Odense');
  CheckRaises(procedure begin Handle.ExecSQL; end, 'not set: p2');
  Handle.SetValue(Key, 2);
  Handle.ExecSQL;
  Assert.AreEqual(2, Core.Executed);
end;

procedure TPreparedCheckTests.SettingNullCountsAsSet;
begin
  Prepare(TSql.Update(T.Table).SetValue(T.City, City).Where(T.Id = Key));
  Handle.SetNull(City);
  Handle.SetValue(Key, 1);
  Handle.ExecSQL;
  Assert.AreEqual(1, Core.Executed);
end;

procedure TPreparedCheckTests.OnePlaceholderUsedTwiceNeedsOneValue;
begin
  Prepare(TSql.SelectFrom(T.Table).Where((T.Id = Key) or (T.Id > Key)));
  Handle.SetValue(Key, 1);
  Handle.Open;
  Assert.AreEqual(1, Core.Opened);
end;

procedure TPreparedCheckTests.OpenChecksToo;
begin
  Prepare(TSql.SelectFrom(T.Table).Where(T.Id = Key));
  CheckRaises(procedure begin Handle.Open; end, 'not set: p1');
  Assert.AreEqual(0, Core.Opened);
  Handle.SetValue(Key, 1);
  Handle.Open;
  Assert.AreEqual(1, Core.Opened);
end;

procedure TPreparedCheckTests.AFailedCheckKeepsWhatWasSet;
begin
  Prepare(TSql.Update(T.Table).SetValue(T.City, City).Where(T.Id = Key));
  Handle.SetValue(City, 'Aarhus');
  CheckRaises(procedure begin Handle.ExecSQL; end, 'not set: p2');
  // City need not be set again: only the missing key
  Handle.SetValue(Key, 1);
  Handle.ExecSQL;
  Assert.AreEqual(1, Core.Executed);
end;

initialization
  TDUnitX.RegisterTestFixture(TPreparedCheckTests);

end.
