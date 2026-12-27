{*
 * CompileChecks
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * Statements that must not compile — run.ps1 compiles the file once per CASE line and expects that error.
 *}

program CompileChecks;

{$APPTYPE CONSOLE}

uses
  System.SysUtils, TypedSql, TypedSql.Expressions;

type
  [Table('Typed')]
  TTyped = record
    Table: TSqlTable;
    Id: TSqlColumn<Integer>;
    Name: TSqlColumn<string>;
    Exact: TSqlColumn<TSqlDecimal>;
    Day: TSqlColumn<TDate>;
  end;

procedure Run(const AStatement: ISqlStatement);
begin
end;

var
  C, O: TSqlTable;
  T: TTyped;

begin
  C := TSqlTable.Create('Customer', 'c');
  O := TSqlTable.Create('Orders', 'o');
  T := TSqlTables.Get<TTyped>('t');
  Run(TSql.Select([T.Id, T.Name]).From(T.Table).Where(T.Id = 1).OrderBy(T.Name));
  Run(TSql.InsertInto(T.Table).Value(T.Name, 'a'));
  Run(TSql.Update(T.Table).SetValue(T.Id, T.Id + 1).AllRows);
  // without any CASE defined the program must compile: these are the valid forms
  Run(TSql.Select([C.Column('Name')]).From(C));
  Run(TSql.SelectFrom(C).Join(O).On(O.Column('CustomerId') = C.Column('Id')).Where(C.Column('Id') = 1));
  Run(TSql.InsertInto(C).Value(C.Column('Name'), 'a'));
  Run(TSql.Update(C).SetValue(C.Column('Name'), 'a').Where(C.Column('Id') = 1));
  Run(TSql.Update(C).SetNull(C.Column('Name')).AllRows);
  Run(TSql.DeleteFrom(C).Where(C.Column('Id') = 1));
  Run(TSql.DeleteFrom(C).AllRows);

{$IFDEF SelectWithoutFrom}                 // CASE SelectWithoutFrom E2010
  Run(TSql.Select([C.Column('Name')]));
{$ENDIF}
{$IFDEF WhereBeforeFrom}                   // CASE WhereBeforeFrom E2003
  Run(TSql.Select([C.Column('Name')]).Where(C.Column('Id') = 1).From(C));
{$ENDIF}
{$IFDEF JoinWithoutOn}                     // CASE JoinWithoutOn E2010
  Run(TSql.SelectFrom(C).Join(O));
  Run(TSql.InsertInto(C).Value(C.Column('Name'), 'a'));
  Run(TSql.Update(C).SetValue(C.Column('Name'), 'a').Where(C.Column('Id') = 1));
  Run(TSql.Update(C).SetNull(C.Column('Name')).AllRows);
  Run(TSql.DeleteFrom(C).Where(C.Column('Id') = 1));
  Run(TSql.DeleteFrom(C).AllRows);
{$ENDIF}
{$IFDEF WhereAfterJoin}                    // CASE WhereAfterJoin E2003
  Run(TSql.SelectFrom(C).Join(O).Where(C.Column('Id') = 1));
  Run(TSql.InsertInto(C).Value(C.Column('Name'), 'a'));
  Run(TSql.Update(C).SetValue(C.Column('Name'), 'a').Where(C.Column('Id') = 1));
  Run(TSql.Update(C).SetNull(C.Column('Name')).AllRows);
  Run(TSql.DeleteFrom(C).Where(C.Column('Id') = 1));
  Run(TSql.DeleteFrom(C).AllRows);
{$ENDIF}
{$IFDEF JoinAfterWhere}                    // CASE JoinAfterWhere E2003
  Run(TSql.SelectFrom(C).Where(C.Column('Id') = 1).Join(O));
{$ENDIF}
{$IFDEF HavingWithoutGroupBy}              // CASE HavingWithoutGroupBy E2003
  Run(TSql.SelectFrom(C).Having(C.Column('Id') = 1));
{$ENDIF}
{$IFDEF WhereAfterOrderBy}                 // CASE WhereAfterOrderBy E2003
  Run(TSql.SelectFrom(C).OrderBy(C.Column('Id')).Where(C.Column('Id') = 1));
{$ENDIF}
{$IFDEF SkipAfterTake}                     // CASE SkipAfterTake E2003
  Run(TSql.SelectFrom(C).Take(1).Skip(1));
{$ENDIF}
{$IFDEF InsertWithoutValue}    // CASE InsertWithoutValue E2010
  Run(TSql.InsertInto(C));
{$ENDIF}
{$IFDEF UpdateWithoutSet}    // CASE UpdateWithoutSet E2003
  Run(TSql.Update(C).Where(C.Column('Id') = 1));
{$ENDIF}
{$IFDEF UpdateWithoutWhere}    // CASE UpdateWithoutWhere E2010
  Run(TSql.Update(C).SetValue(C.Column('Name'), 'a'));
{$ENDIF}
{$IFDEF UpdateAllRowsWithoutSet}    // CASE UpdateAllRowsWithoutSet E2003
  Run(TSql.Update(C).AllRows);
{$ENDIF}
{$IFDEF DeleteWithoutWhere}    // CASE DeleteWithoutWhere E2010
  Run(TSql.DeleteFrom(C));
{$ENDIF}
{$IFDEF UpdateWhereIfFirst}    // CASE UpdateWhereIfFirst E2003
  Run(TSql.Update(C).SetNull(C.Column('Name')).WhereIf(True, C.Column('Id') = 1));
{$ENDIF}
{$IFDEF DeleteWhereIfFirst}    // CASE DeleteWhereIfFirst E2003
  Run(TSql.DeleteFrom(C).WhereIf(True, C.Column('Id') = 1));
{$ENDIF}
{$IFDEF SetAfterWhere}    // CASE SetAfterWhere E2003
  Run(TSql.Update(C).SetNull(C.Column('Name')).Where(C.Column('Id') = 1).SetNull(C.Column('City')));
{$ENDIF}
{$IFDEF AllRowsAfterWhere}    // CASE AllRowsAfterWhere E2003
  Run(TSql.DeleteFrom(C).Where(C.Column('Id') = 1).AllRows);
{$ENDIF}
{$IFDEF WhereAfterAllRows}    // CASE WhereAfterAllRows E2003
  Run(TSql.DeleteFrom(C).AllRows.Where(C.Column('Id') = 1));
{$ENDIF}
{$IFDEF OldFromFirstSyntax}    // CASE OldFromFirstSyntax E2003
  Run(TSql.From(C));
{$ENDIF}
{$IFDEF OldAggregateFunction}    // CASE OldAggregateFunction E2003
  Run(TSql.Select([TSql.Sum(O.Column('Total'))]).From(O));
{$ENDIF}
{$IFDEF OldJoinWithCondition}    // CASE OldJoinWithCondition E2034
  Run(TSql.SelectFrom(C).Join(O, C.Column('Id') = 1));
{$ENDIF}
{$IFDEF ColumnAsString}    // CASE ColumnAsString E2010
  var S: string := C.Column('Name');
{$ENDIF}
{$IFDEF ColumnInValueList}    // CASE ColumnInValueList E2250
  Run(TSql.SelectFrom(C).Where(C.Column('Id').IsIn([C.Column('Name')])));
{$ENDIF}
{$IFDEF ColumnAsRawValue}    // CASE ColumnAsRawValue E2010
  Run(TSql.SelectFrom(C).Where(TSql.Raw('x = ?', [C.Column('Name')])));
{$ENDIF}
{$IFDEF TextPlusColumn}    // CASE TextPlusColumn E2010
  Run(TSql.Update(C).SetValue(C.Column('Name'), 'Mr ' + C.Column('Name')).AllRows);
{$ENDIF}
{$IFDEF ColumnAsPattern}    // CASE ColumnAsPattern E2250
  Run(TSql.SelectFrom(C).Where(C.Column('Name').StartsWith(C.Column('City'))));
{$ENDIF}
{$IFDEF ColumnInserted}    // CASE ColumnInserted E2250
  Run(TSql.InsertInto(C).Value(C.Column('Name'), C.Column('City')));
{$ENDIF}
{$IFDEF ColumnAsBound}    // CASE ColumnAsBound E2010
  Run(TSql.SelectFrom(C).Where(C.Column('Name').Between(C.Column('City'), 'z')));
{$ENDIF}
{$IFDEF ColumnAsVariant}    // CASE ColumnAsVariant E2010
  var V: Variant := C.Column('Name');
{$ENDIF}
{$IFDEF ValueLeftOfArithmetic}    // CASE ValueLeftOfArithmetic E2015
  Run(TSql.Update(O).SetValue(O.Column('Stock'), 1 - O.Column('Stock')).AllRows);
{$ENDIF}
{$IFDEF TypedWrongNumber}    // CASE TypedWrongNumber E2010
  Run(TSql.SelectFrom(T.Table).Where(T.Id = 'abc'));
{$ENDIF}
{$IFDEF TypedWrongText}    // CASE TypedWrongText E2015
  Run(TSql.SelectFrom(T.Table).Where(T.Name = 42));
{$ENDIF}
{$IFDEF TypedColumnsOfOtherTypes}    // CASE TypedColumnsOfOtherTypes E2015
  Run(TSql.SelectFrom(T.Table).Where(T.Id = T.Name));
{$ENDIF}
{$IFDEF TypedInsertWrong}    // CASE TypedInsertWrong E2250
  Run(TSql.InsertInto(T.Table).Value(T.Name, 42));
{$ENDIF}
{$IFDEF TypedSetWrong}    // CASE TypedSetWrong E2250
  Run(TSql.Update(T.Table).SetValue(T.Id, 'abc').AllRows);
{$ENDIF}
{$IFDEF TypedSetColumnWrong}    // CASE TypedSetColumnWrong E2250
  Run(TSql.Update(T.Table).SetValue(T.Id, T.Name).AllRows);
{$ENDIF}
{$IFDEF TypedInsertColumn}    // CASE TypedInsertColumn E2250
  Run(TSql.InsertInto(T.Table).Value(T.Name, T.Id));
{$ENDIF}
{$IFDEF TypedListWrong}    // CASE TypedListWrong E2250
  Run(TSql.SelectFrom(T.Table).Where(T.Id.IsIn(['a'])));
{$ENDIF}
{$IFDEF TypedColumnInList}    // CASE TypedColumnInList E2250
  Run(TSql.SelectFrom(T.Table).Where(T.Name.IsIn([T.Name])));
{$ENDIF}
{$IFDEF TypedColumnAsPattern}    // CASE TypedColumnAsPattern E2010
  Run(TSql.SelectFrom(T.Table).Where(T.Name.StartsWith(T.Name)));
{$ENDIF}
{$IFDEF TypedColumnAsBound}    // CASE TypedColumnAsBound E2010
  Run(TSql.SelectFrom(T.Table).Where(T.Name.Between(T.Name, 'z')));
{$ENDIF}
{$IFDEF TypedColumnAsString}    // CASE TypedColumnAsString E2010
  var S: string := T.Name;
{$ENDIF}
{$IFDEF TypedColumnAsRaw}    // CASE TypedColumnAsRaw E2010
  Run(TSql.SelectFrom(T.Table).Where(TSql.Raw('x = ?', [T.Name])));
{$ENDIF}
{$IFDEF TypedColumnForUntyped}    // CASE TypedColumnForUntyped E2250
  Run(TSql.SelectFrom(T.Table).Where(T.Name.Field.IsIn([T.Name])));
{$ENDIF}
{$IFDEF ValueLeftOfTyped}    // CASE ValueLeftOfTyped E2015
  Run(TSql.SelectFrom(T.Table).Where(1 = T.Id));
{$ENDIF}
{$IFDEF DecimalComparedWithText}    // CASE DecimalComparedWithText E2010
  Run(TSql.SelectFrom(T.Table).Where(T.Exact = '12'));
{$ENDIF}
{$IFDEF DecimalInsertedText}    // CASE DecimalInsertedText E2250
  Run(TSql.InsertInto(T.Table).Value(T.Exact, '12'));
{$ENDIF}
{$IFDEF DecimalListText}    // CASE DecimalListText E2250
  Run(TSql.SelectFrom(T.Table).Where(T.Exact.IsIn(['12'])));
{$ENDIF}
{$IFDEF DecimalBoolean}    // CASE DecimalBoolean E2015
  Run(TSql.SelectFrom(T.Table).Where(T.Exact = True));
{$ENDIF}
{$IFDEF UtcNowIntoInteger}    // CASE UtcNowIntoInteger E2250
  Run(TSql.InsertInto(T.Table).Value(T.Id, TSql.UtcNow));
{$ENDIF}
{$IFDEF UtcNowIntoText}    // CASE UtcNowIntoText E2250
  Run(TSql.InsertInto(T.Table).Value(T.Name, TSql.UtcNow));
{$ENDIF}
{$IFDEF UtcNowIntoDate}    // CASE UtcNowIntoDate E2250
  Run(TSql.InsertInto(T.Table).Value(T.Day, TSql.UtcNow));
{$ENDIF}
{$IFDEF UtcNowUpdatesDate}    // CASE UtcNowUpdatesDate E2250
  Run(TSql.Update(T.Table).SetValue(T.Day, TSql.UtcNow).AllRows);
{$ENDIF}
{$IFDEF UtcNowComparedWithInteger}    // CASE UtcNowComparedWithInteger E2015
  Run(TSql.SelectFrom(T.Table).Where(T.Id = TSql.UtcNow));
{$ENDIF}
{$IFDEF ParamStringIntoInteger}    // CASE ParamStringIntoInteger E2250
  Run(TSql.InsertInto(T.Table).Value(T.Id, TSql.Param<string>));
{$ENDIF}
{$IFDEF ParamStringComparedWithInteger}    // CASE ParamStringComparedWithInteger E2015
  Run(TSql.SelectFrom(T.Table).Where(T.Id = TSql.Param<string>));
{$ENDIF}
{$IFDEF ParamIntegerIntoText}    // CASE ParamIntegerIntoText E2250
  Run(TSql.Update(T.Table).SetValue(T.Name, TSql.Param<Integer>).AllRows);
{$ENDIF}
{$IFDEF DecimalColumnAsString}    // CASE DecimalColumnAsString E2010
  var S: string := T.Exact;
{$ENDIF}
{$IFDEF ExistsWithInteger}    // CASE ExistsWithInteger E2010
  Run(TSql.SelectFrom(T.Table).Where(TSql.Exists(5)));
{$ENDIF}
{$IFDEF IsInHalfWrittenSelect}    // CASE IsInHalfWrittenSelect E2250
  Run(TSql.SelectFrom(T.Table).Where(T.Id.IsIn(TSql.Select([T.Id]))));
{$ENDIF}
end.
