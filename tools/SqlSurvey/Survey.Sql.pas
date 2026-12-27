{*
 * Survey.Sql
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TSqlToken, SqlKind, TFinding, Judge — recognising SQL in text and judging what it uses.
 *}

unit Survey.Sql;

interface

uses
  System.SysUtils, System.Character, System.Generics.Collections;

const
  /// <summary>Stands in assembled SQL for a part that is not literal text.</summary>
  Hole = #1;

type
  /// <summary>What a SQL token is. A name is a quoted or bracketed identifier.</summary>
  TSqlTokenKind = (stWord, stName, stString, stNumber, stSymbol, stHole, stParameter, stVariable);

  /// <summary>One token of a SQL text.</summary>
  TSqlToken = record
    /// <summary>What it is.</summary>
    Kind: TSqlTokenKind;
    /// <summary>The text as written, without quotes or brackets.</summary>
    Text: string;
    /// <summary>For a word, the text in upper case; otherwise the text.</summary>
    Upper: string;
    /// <summary>True for a string written as N'...'.</summary>
    Unicode: Boolean;
  end;

  /// <summary>What a text is, as far as SQL goes.</summary>
  TSqlKind = (skNone, skSelect, skInsert, skUpdate, skDelete, skOtherStatement, skFragment);

  /// <summary>Whether TypedSQL4D could express a statement today.</summary>
  TVerdict = (vdExpressible, vdMissing, vdCannotTell);

  /// <summary>What was found out about one piece of SQL. The feature names are constants of this
  /// unit, never text from the SQL itself.</summary>
  TFinding = record
    /// <summary>Whether it could be written with TypedSQL4D.</summary>
    Verdict: TVerdict;
    /// <summary>Why it cannot tell; empty for other verdicts.</summary>
    Reasons: TArray<string>;
    /// <summary>For a text judged as another kind of statement, what kind it is.</summary>
    OtherKind: string;
    /// <summary>The features it needs that are missing.</summary>
    Missing: TArray<string>;
    /// <summary>What ties it to SQL Server.</summary>
    ServerSpecific: TArray<string>;
    /// <summary>How many values are put into the text instead of passed as parameters.</summary>
    GluedValues: Integer;
    /// <summary>How many parameters it has.</summary>
    Parameters: Integer;
  end;

/// <summary>Splits SQL into tokens, without comments.</summary>
function SqlTokenize(const AText: string): TArray<TSqlToken>;
/// <summary>Tells SQL statements and clauses from ordinary program text.</summary>
function SqlKind(const AText: string): TSqlKind;
/// <summary>Judges SQL against what TypedSQL4D can express. AConditional says that parts of it are
/// only added in some cases.</summary>
function Judge(const AText: string; AConditional: Boolean): TFinding;

implementation

const
  ReasonTable = 'table name built at run time';
  ReasonColumns = 'column names built at run time';
  ReasonCondition = 'condition built at run time';
  ReasonOrder = 'sort order or grouping built at run time';
  ReasonList = 'IN list built at run time';
  ReasonAdded = 'text added after a name or clause at run time';
  ReasonStops = 'the text stops in the middle';
  ReasonSometimes = 'lines added only in some cases';

function SqlTokenize(const AText: string): TArray<TSqlToken>;
var
  Tokens: TList<TSqlToken>;
  Position: Integer;

  function Peek(AOffset: Integer = 0): Char;
  begin
    if Position + AOffset <= Length(AText) then
      Result := AText[Position + AOffset]
    else
      Result := #0;
  end;

  procedure Add(AKind: TSqlTokenKind; const AValue: string; AUnicode: Boolean = False);
  begin
    var Token: TSqlToken;
    Token.Kind := AKind;
    Token.Text := AValue;
    Token.Upper := AValue;
    if AKind = stWord then
      Token.Upper := AValue.ToUpperInvariant;
    Token.Unicode := AUnicode;
    Tokens.Add(Token);
  end;

  function IsWordChar(AChar: Char): Boolean;
  begin
    Result := AChar.IsLetterOrDigit or (AChar = '_') or (AChar = '#') or (AChar = '$');
  end;

  function ReadWord: string;
  begin
    var Start := Position;
    // the first character may be the @ of a variable
    Inc(Position);
    while IsWordChar(Peek) or (Peek = '@') do
      Inc(Position);
    Result := Copy(AText, Start, Position - Start);
  end;

  function ReadUntil(AClose: Char): string;
  begin
    Result := '';
    Inc(Position);
    while Position <= Length(AText) do
    begin
      if Peek = AClose then
      begin
        Inc(Position);
        if Peek <> AClose then
          Exit;
      end;
      Result := Result + Peek;
      Inc(Position);
    end;
  end;

begin
  Tokens := TList<TSqlToken>.Create;
  try
    Position := 1;
    while Position <= Length(AText) do
    begin
      var Ch := Peek;
      if Ch = Hole then
      begin
        Add(stHole, Hole);
        Inc(Position);
      end
      else if Ch <= ' ' then
        Inc(Position)
      else if (Ch = '-') and (Peek(1) = '-') then
      begin
        while not CharInSet(Peek, [#0, #10]) do
          Inc(Position);
      end
      else if (Ch = '/') and (Peek(1) = '*') then
      begin
        var Stop := Pos('*/', AText, Position + 2);
        if Stop = 0 then
          Break;
        Position := Stop + 2;
      end
      else if Ch = '''' then
        Add(stString, ReadUntil(''''))
      else if CharInSet(Ch, ['N', 'n']) and (Peek(1) = '''') then
      begin
        Inc(Position);
        Add(stString, ReadUntil(''''), True);
      end
      else if Ch = '[' then
        Add(stName, ReadUntil(']'))
      else if (Ch = '"') or (Ch = '`') then
        Add(stName, ReadUntil(Ch))
      else if (Ch = ':') and (Peek(1).IsLetter or (Peek(1) = '_')) then
      begin
        Inc(Position);
        Add(stParameter, ReadWord);
      end
      else if Ch = '@' then
        Add(stVariable, ReadWord)
      else if Ch.IsDigit then
      begin
        var Start := Position;
        while Peek.IsLetterOrDigit or ((Peek = '.') and Peek(1).IsDigit) do
          Inc(Position);
        Add(stNumber, Copy(AText, Start, Position - Start));
      end
      else if IsWordChar(Ch) then
        Add(stWord, ReadWord)
      else
      begin
        var Symbol: string := Ch;
        if ((Ch = '<') and CharInSet(Peek(1), ['>', '='])) or ((Ch = '>') and (Peek(1) = '=')) or
          ((Ch = '!') and CharInSet(Peek(1), ['=', '<', '>'])) or ((Ch = ':') and (Peek(1) = ':')) or
          ((Ch = '|') and (Peek(1) = '|')) then
          Symbol := Symbol + Peek(1);
        Inc(Position, Length(Symbol));
        Add(stSymbol, Symbol);
      end;
    end;
    Result := Tokens.ToArray;
  finally
    Tokens.Free;
  end;
end;

type
  /// Decides whether tokens read as SQL or as a sentence that happens to use its words.
  TRecognizer = record
  private
    Tokens: TArray<TSqlToken>;
    function At(AIndex: Integer): TSqlToken;
    function Word(AIndex: Integer): string;
    function Symbol(AIndex: Integer; const AText: string): Boolean;
    function InCapitals(AIndex: Integer): Boolean;
    function SkipName(AIndex: Integer): Integer;
    function Closing(AIndex: Integer): Integer;
    function Find(AFrom: Integer; const AWord: string): Integer;
    function HasCondition(AFrom: Integer): Boolean;
    function TidyItem(AFirst, ALast: Integer): Boolean;
    function SelectAt(AStart: Integer): Boolean;
    function DeleteAt(AStart: Integer): Boolean;
    function WithAt(AStart: Integer): TSqlKind;
    function OtherAt(AStart: Integer): Boolean;
    function FragmentAt(AStart: Integer): Boolean;
    function KindAt(AStart: Integer): TSqlKind;
  end;

function TRecognizer.At(AIndex: Integer): TSqlToken;
begin
  if (AIndex >= 0) and (AIndex <= High(Tokens)) then
    Result := Tokens[AIndex]
  else
  begin
    Result := Default(TSqlToken);
    Result.Kind := stSymbol;
  end;
end;

function TRecognizer.Word(AIndex: Integer): string;
begin
  if At(AIndex).Kind = stWord then
    Result := At(AIndex).Upper
  else
    Result := '';
end;

function TRecognizer.Symbol(AIndex: Integer; const AText: string): Boolean;
begin
  Result := (At(AIndex).Kind = stSymbol) and (At(AIndex).Text = AText);
end;

function TRecognizer.InCapitals(AIndex: Integer): Boolean;
begin
  Result := (At(AIndex).Kind = stWord) and (At(AIndex).Text = At(AIndex).Upper);
end;

/// The index after a table or column name such as a.[b].c, or AIndex when there is none.
function TRecognizer.SkipName(AIndex: Integer): Integer;
begin
  Result := AIndex;
  if not (At(Result).Kind in [stWord, stName, stHole, stVariable]) then
    Exit;
  Inc(Result);
  while Symbol(Result, '.') do
  begin
    Inc(Result);
    if At(Result).Kind in [stWord, stName, stHole] then
      Inc(Result);
  end;
end;

/// The index of the parenthesis closing the one at AIndex.
function TRecognizer.Closing(AIndex: Integer): Integer;
begin
  var Depth := 0;
  for var I := AIndex to High(Tokens) do
    if Symbol(I, '(') then
      Inc(Depth)
    else if Symbol(I, ')') then
    begin
      Dec(Depth);
      if Depth = 0 then
        Exit(I);
    end;
  Result := Length(Tokens);
end;

/// The next occurrence of a word outside parentheses, or -1.
function TRecognizer.Find(AFrom: Integer; const AWord: string): Integer;
begin
  var Depth := 0;
  for var I := AFrom to High(Tokens) do
    if Symbol(I, '(') then
      Inc(Depth)
    else if Symbol(I, ')') then
      Dec(Depth)
    else if (Depth <= 0) and (Word(I) = AWord) then
      Exit(I);
  Result := -1;
end;

/// A comparison as SQL writes it, or something else a sentence does not contain.
function TRecognizer.HasCondition(AFrom: Integer): Boolean;
begin
  for var I := AFrom to High(Tokens) do
  begin
    if At(I).Kind in [stParameter, stVariable, stHole, stName, stString] then
      Exit(True);
    if Symbol(I, '=') or Symbol(I, '<>') or Symbol(I, '<') or Symbol(I, '>') or Symbol(I, '<=') or
      Symbol(I, '>=') or Symbol(I, '!=') then
      Exit(True);
    if (Word(I) = 'IS') and ((Word(I + 1) = 'NULL') or ((Word(I + 1) = 'NOT') and (Word(I + 2) = 'NULL'))) then
      Exit(True);
    if (Word(I) = 'IN') and Symbol(I + 1, '(') then
      Exit(True);
    if Symbol(I, '.') and (At(I - 1).Kind = stWord) and (At(I + 1).Kind = stWord) then
      Exit(True);
  end;
  Result := False;
end;

/// A column list entry as SQL writes it: a name, name AS alias, or an expression.
function TRecognizer.TidyItem(AFirst, ALast: Integer): Boolean;
begin
  if ALast < AFirst then
    Exit(False);
  var After := SkipName(AFirst);
  if After > ALast then
    Exit(True);
  if (Word(After) = 'AS') and (After + 1 = ALast) then
    Exit(True);
  // a.b alias
  if (After = ALast) and (After - AFirst > 1) then
    Exit(True);
  for var I := AFirst to ALast do
    if At(I).Kind in [stString, stParameter, stVariable, stHole, stNumber, stSymbol] then
      Exit(True);
  Result := False;
end;

function TRecognizer.SelectAt(AStart: Integer): Boolean;
begin
  var I := AStart + 1;
  while (Word(I) = 'DISTINCT') or (Word(I) = 'ALL') do
    Inc(I);
  if Word(I) = 'TOP' then
  begin
    Inc(I);
    if Symbol(I, '(') then
      I := Closing(I) + 1
    else
      Inc(I);
  end;
  var From := Find(I, 'FROM');
  if From < 0 then
  begin
    // SELECT @@IDENTITY, SELECT 1, SELECT GETDATE()
    if At(I).Kind in [stVariable, stHole, stString] then
      Exit(True);
    if (At(I).Kind = stNumber) and ((I = High(Tokens)) or InCapitals(AStart)) then
      Exit(True);
    Exit((At(I).Kind = stWord) and Symbol(I + 1, '('));
  end;
  if InCapitals(AStart) and InCapitals(From) then
    Exit(True);
  if From = High(Tokens) then
    Exit(False);
  var First := I;
  var Depth := 0;
  for var K := I to From do
  begin
    if Symbol(K, '(') then
      Inc(Depth)
    else if Symbol(K, ')') then
      Dec(Depth);
    if (K = From) or ((Depth = 0) and Symbol(K, ',')) then
    begin
      if not TidyItem(First, K - 1) then
        Exit(False);
      First := K + 1;
    end;
  end;
  Result := True;
end;

function TRecognizer.DeleteAt(AStart: Integer): Boolean;
begin
  var I := AStart + 1;
  if Word(I) = 'TOP' then
    I := Closing(I + 1) + 1;
  if Word(I) <> 'FROM' then
  begin
    var After := SkipName(I);
    Exit((After > I) and ((Word(After) = 'WHERE') or (Word(After) = 'FROM')) and HasCondition(After + 1));
  end;
  if InCapitals(AStart) and InCapitals(I) then
    Exit(True);
  var After := SkipName(I + 1);
  if After = I + 1 then
    Exit(False);
  var Next := Word(After);
  Result := (After > High(Tokens)) or (At(After).Kind = stHole) or Symbol(After, ';') or (Next = 'WHERE') or
    (Next = 'FROM') or (Next = 'OUTPUT') or (Next = 'INNER') or (Next = 'LEFT');
end;

/// WITH name AS (...) followed by a statement; skNone for a sentence that starts with With.
function TRecognizer.WithAt(AStart: Integer): TSqlKind;
begin
  var AsAt := Find(AStart + 1, 'AS');
  if (AsAt <= AStart + 1) or not Symbol(AsAt + 1, '(') then
    Exit(skNone);
  var I := Closing(AsAt + 1) + 1;
  while I <= High(Tokens) do
  begin
    if Word(I) = 'INSERT' then
      Exit(skInsert);
    if Word(I) = 'UPDATE' then
      Exit(skUpdate);
    if Word(I) = 'DELETE' then
      Exit(skDelete);
    if Word(I) = 'SELECT' then
      Break;
    if Symbol(I, '(') then
      I := Closing(I);
    Inc(I);
  end;
  Result := skSelect;
end;

function TRecognizer.OtherAt(AStart: Integer): Boolean;
begin
  var First := Word(AStart);
  var Second := Word(AStart + 1);
  var Capitals := InCapitals(AStart);
  if (First = 'EXEC') or (First = 'EXECUTE') then
  begin
    var After := SkipName(AStart + 1);
    if After = AStart + 1 then
      Exit(False);
    Exit(Capitals or (At(AStart + 1).Kind <> stWord) or (After > AStart + 2) or Second.Contains('_') or
      (At(After).Kind in [stParameter, stVariable, stString, stNumber]));
  end;
  if (First = 'CREATE') or (First = 'ALTER') or (First = 'DROP') then
  begin
    var I := AStart + 1;
    if (Word(I) = 'OR') and (Word(I + 1) = 'ALTER') then
      Inc(I, 2);
    while (Word(I) = 'UNIQUE') or (Word(I) = 'CLUSTERED') or (Word(I) = 'NONCLUSTERED') or (Word(I) = 'TEMPORARY') or
      (Word(I) = 'TEMP') do
      Inc(I);
    var What := Word(I);
    if not ((What = 'TABLE') or (What = 'VIEW') or (What = 'PROCEDURE') or (What = 'PROC') or (What = 'INDEX') or
      (What = 'TRIGGER') or (What = 'FUNCTION') or (What = 'DATABASE') or (What = 'SEQUENCE') or (What = 'SCHEMA') or
      (What = 'SYNONYM') or (What = 'TYPE')) then
      Exit(False);
    var After := SkipName(I + 1);
    Exit((Capitals and InCapitals(I)) or Symbol(After, '(') or (Word(After) = 'AS') or (Word(After) = 'ADD') or
      (Word(After) = 'ON'));
  end;
  if First = 'TRUNCATE' then
    Exit(Second = 'TABLE');
  if First = 'DECLARE' then
    Exit(At(AStart + 1).Kind = stVariable);
  if First = 'IF' then
    Exit(((Second = 'EXISTS') and Symbol(AStart + 2, '(')) or ((Second = 'NOT') and (Word(AStart + 2) = 'EXISTS') and
      Symbol(AStart + 3, '(')) or (At(AStart + 1).Kind = stVariable) or
      ((Second = 'OBJECT_ID') and Symbol(AStart + 2, '(')));
  if First = 'SET' then
    Exit((At(AStart + 1).Kind = stVariable) or (Second = 'NOCOUNT') or (Second = 'IDENTITY_INSERT') or
      (Second = 'DATEFORMAT') or ((Second = 'TRANSACTION') and (Word(AStart + 2) = 'ISOLATION')));
  if First = 'BEGIN' then
    Exit(Capitals and ((Second = 'TRAN') or (Second = 'TRANSACTION')));
  if First = 'MERGE' then
    Exit(Find(AStart + 1, 'USING') > 0);
  Result := False;
end;

function TRecognizer.FragmentAt(AStart: Integer): Boolean;
begin
  var First := Word(AStart);
  var Second := Word(AStart + 1);
  var Capitals := InCapitals(AStart);
  if (First = 'ORDER') or (First = 'GROUP') then
    Exit((Second = 'BY') and (AStart + 2 <= High(Tokens)));
  if (First = 'INNER') or (First = 'LEFT') or (First = 'RIGHT') or (First = 'FULL') or (First = 'CROSS') or
    (First = 'OUTER') then
    Exit(((Second = 'JOIN') or (Second = 'OUTER') or (Second = 'APPLY')) and (Capitals or HasCondition(AStart + 2)));
  if (First = 'JOIN') or (First = 'WHERE') or (First = 'AND') or (First = 'OR') or (First = 'HAVING') or
    (First = 'ON') then
    Exit(HasCondition(AStart + 1));
  if First = 'FROM' then
    Exit((AStart < High(Tokens)) and (Capitals or HasCondition(AStart + 1)));
  if First = 'UNION' then
    Exit(Capitals or (Second = 'SELECT'));
  if First = 'VALUES' then
    Exit(Symbol(AStart + 1, '('));
  Result := False;
end;

function TRecognizer.KindAt(AStart: Integer): TSqlKind;
begin
  var First := Word(AStart);
  Result := skNone;
  if First = 'SELECT' then
  begin
    if SelectAt(AStart) then
      Result := skSelect;
  end
  else if First = 'INSERT' then
  begin
    if Word(AStart + 1) = 'INTO' then
    begin
      var After := SkipName(AStart + 2);
      if (InCapitals(AStart) and InCapitals(AStart + 1)) or Symbol(After, '(') or (Word(After) = 'VALUES') or
        (Word(After) = 'SELECT') or (At(After).Kind = stHole) then
        Result := skInsert;
    end;
  end
  else if First = 'UPDATE' then
  begin
    var After := SkipName(AStart + 1);
    var SetAt := Find(AStart + 1, 'SET');
    if (After > AStart + 1) and (SetAt >= After) and (HasCondition(SetAt + 1) or (InCapitals(AStart) and
      InCapitals(SetAt))) then
      Result := skUpdate;
  end
  else if First = 'DELETE' then
  begin
    if DeleteAt(AStart) then
      Result := skDelete;
  end
  else if First = 'WITH' then
    Result := WithAt(AStart)
  else if OtherAt(AStart) then
    Result := skOtherStatement
  else if FragmentAt(AStart) then
    Result := skFragment;
end;

function SqlKind(const AText: string): TSqlKind;
begin
  var Recognizer: TRecognizer;
  Recognizer.Tokens := SqlTokenize(AText);
  var Count := Length(Recognizer.Tokens);
  if Count = 0 then
    Exit(skNone);
  // a question is a message to the user
  if (Count > 1) and Recognizer.Symbol(Count - 1, '?') and (Recognizer.At(Count - 2).Kind = stWord) then
    Exit(skNone);
  var Start := 0;
  var LedByHole := False;
  while (Recognizer.At(Start).Kind = stHole) or Recognizer.Symbol(Start, '(') or Recognizer.Symbol(Start, ';') do
  begin
    LedByHole := LedByHole or (Recognizer.At(Start).Kind = stHole);
    Inc(Start);
  end;
  Result := Recognizer.KindAt(Start);
  if LedByHole and (Result <> skNone) then
    Result := skFragment;
end;

type
  /// Walks the tokens of one text and notes what it uses.
  TJudge = record
  private
    R: TRecognizer;
    Finding: TFinding;
    Structural: Boolean;
    function Count: Integer;
    procedure Unknown(const AReason: string);
    function RunTimePart(AIndex: Integer): string;
    function OtherName: string;
    procedure Missing(const AName: string);
    procedure Server(const AName: string);
    function IsKeyword(const AWord: string): Boolean;
    function EndsOperand(AIndex: Integer): Boolean;
    function InsertTarget(AIndex: Integer): Boolean;
    function IsHint(AIndex: Integer): Boolean;
    function ClosesBetween(AIndex: Integer): Boolean;
    function ValuePosition(AIndex: Integer): Boolean;
    function IsProcedureCall: Boolean;
    function SecondStatement(AKind: TSqlKind): Integer;
    function SetOperators(AStop: Integer): TArray<Integer>;
    function SearchOperators: TArray<Integer>;
    procedure Holes;
    function StopsInTheMiddle: Boolean;
    procedure ServerFeatures;
    procedure Words(const AAllowed: TArray<Integer>);
    procedure Shape(AKind: TSqlKind; AStop: Integer);
    procedure Other;
  public
    function Run(const AText: string; AConditional: Boolean): TFinding;
  end;

function IsAny(const AText: string; const ANames: array of string): Boolean;
begin
  for var Name in ANames do
    if AText = Name then
      Exit(True);
  Result := False;
end;

procedure Include(var ANames: TArray<string>; const AName: string);
begin
  for var Existing in ANames do
    if Existing = AName then
      Exit;
  ANames := ANames + [AName];
end;

function TJudge.Count: Integer;
begin
  Result := Length(R.Tokens);
end;

procedure TJudge.Missing(const AName: string);
begin
  Include(Finding.Missing, AName);
end;

procedure TJudge.Server(const AName: string);
begin
  Include(Finding.ServerSpecific, AName);
end;

procedure TJudge.Unknown(const AReason: string);
begin
  Structural := True;
  Include(Finding.Reasons, AReason);
end;

function TJudge.IsKeyword(const AWord: string): Boolean;
begin
  Result := IsAny(AWord, ['SELECT', 'DISTINCT', 'ALL', 'WHERE', 'AND', 'OR', 'NOT', 'ON', 'BY', 'LIKE', 'BETWEEN', 'IN',
    'IS', 'FROM', 'JOIN', 'SET', 'VALUES', 'THEN', 'WHEN', 'ELSE', 'CASE', 'HAVING', 'TOP', 'AS', 'EXISTS', 'OVER',
    'INNER', 'OUTER', 'INTO', 'WITH', 'APPLY', 'PIVOT', 'UNPIVOT', 'OUTPUT', 'UNION', 'EXCEPT', 'INTERSECT', 'OFFSET',
    'LIMIT', 'FOR', 'OPTION', 'RETURN']);
end;

function TJudge.EndsOperand(AIndex: Integer): Boolean;
begin
  var Token := R.At(AIndex);
  case Token.Kind of
    stName, stString, stNumber, stHole, stParameter, stVariable:
      Result := True;
    stWord:
      Result := not IsKeyword(Token.Upper);
  else
    Result := R.Symbol(AIndex, ')');
  end;
end;

/// Whether the name ending at AIndex is the table of INSERT INTO, so a following ( lists columns.
function TJudge.InsertTarget(AIndex: Integer): Boolean;
begin
  var I := AIndex;
  while R.Symbol(I - 1, '.') do
    Dec(I, 2);
  Result := R.Word(I - 1) = 'INTO';
end;

/// Whether the parenthesis at AIndex holds a table hint.
function TJudge.IsHint(AIndex: Integer): Boolean;
begin
  Result := R.Symbol(AIndex, '(') and IsAny(R.Word(AIndex + 1), ['NOLOCK', 'ROWLOCK', 'UPDLOCK', 'HOLDLOCK', 'READPAST',
    'TABLOCK', 'TABLOCKX', 'PAGLOCK', 'XLOCK', 'READUNCOMMITTED', 'READCOMMITTED', 'REPEATABLEREAD', 'SERIALIZABLE',
    'NOEXPAND', 'FORCESEEK']);
end;

/// Whether the AND at AIndex belongs to a BETWEEN.
function TJudge.ClosesBetween(AIndex: Integer): Boolean;
begin
  for var I := AIndex - 1 downto 0 do
    if R.Word(I) = 'BETWEEN' then
      Exit(True)
    else if IsAny(R.Word(I), ['AND', 'OR', 'WHERE', 'ON', 'HAVING']) then
      Break;
  Result := False;
end;

/// Whether what stands at AIndex can only be a value.
function TJudge.ValuePosition(AIndex: Integer): Boolean;
begin
  if R.Symbol(AIndex + 1, '.') then
    Exit(False);
  var Before := R.At(AIndex - 1);
  if (Before.Kind = stSymbol) and IsAny(Before.Text, ['=', '<>', '<', '>', '<=', '>=', '!=', '+', '-', '*', '/', '%',
    '||']) then
    Exit(True);
  if IsAny(R.Word(AIndex - 1), ['LIKE', 'BETWEEN', 'TOP', 'OFFSET', 'LIMIT']) or
    ((R.Word(AIndex - 1) = 'AND') and ClosesBetween(AIndex - 1)) then
    Exit(True);
  if not (R.Symbol(AIndex - 1, '(') or R.Symbol(AIndex - 1, ',')) then
    Exit(False);
  var Depth := 0;
  for var I := AIndex - 1 downto 0 do
    if R.Symbol(I, ')') then
      Inc(Depth)
    else if R.Symbol(I, '(') then
    begin
      if Depth > 0 then
      begin
        Dec(Depth);
        Continue;
      end;
      var Name := R.Word(I - 1);
      Exit((Name <> '') and (IsAny(Name, ['IN', 'VALUES', 'TOP']) or (not IsKeyword(Name) and not InsertTarget(I - 1))));
    end;
  Result := False;
end;

/// Whether the text ends where SQL cannot end.
function TJudge.StopsInTheMiddle: Boolean;
begin
  var Last := Count - 1;
  Result := IsAny(R.Word(Last), ['SELECT', 'FROM', 'WHERE', 'AND', 'OR', 'NOT', 'ON', 'BY', 'SET', 'JOIN', 'INTO', 'VALUES',
    'HAVING', 'LIKE', 'IN', 'BETWEEN']) or R.Symbol(Last, ',') or R.Symbol(Last, '(') or R.Symbol(Last, '=') or
    R.Symbol(Last, '<') or R.Symbol(Last, '>') or R.Symbol(Last, '<=') or R.Symbol(Last, '>=') or R.Symbol(Last, '<>') or
    R.Symbol(Last, '+') or R.Symbol(Last, '.');
end;

/// What the part at AIndex, which is not a value, stands for.
function TJudge.RunTimePart(AIndex: Integer): string;
begin
  var Start := AIndex;
  while R.Symbol(Start - 1, '.') do
    Dec(Start, 2);
  // the rest of a name such as t_2024
  if R.Word(Start - 1).EndsWith('_') then
    Dec(Start);
  var Before := R.Word(Start - 1);
  if IsAny(Before, ['FROM', 'JOIN', 'INTO', 'UPDATE', 'DELETE', 'TABLE']) then
    Exit(ReasonTable);
  if Before = 'IN' then
    Exit(ReasonList);
  // after a finished name or value
  if not (IsAny(Before, ['SELECT', 'DISTINCT', 'ALL', 'SET', 'WHERE', 'AND', 'OR', 'NOT', 'ON', 'HAVING', 'BY']) or
    R.Symbol(Start - 1, ',') or R.Symbol(Start - 1, '(')) then
    Exit(ReasonAdded);
  // the clause it stands in
  for var I := Start - 1 downto 0 do
  begin
    var Word := R.Word(I);
    if IsAny(Word, ['SELECT', 'SET', 'INTO']) then
      Exit(ReasonColumns);
    if IsAny(Word, ['WHERE', 'ON', 'HAVING', 'AND', 'OR']) then
      Exit(ReasonCondition);
    if Word = 'BY' then
      Exit(ReasonOrder);
    if IsAny(Word, ['FROM', 'JOIN']) then
      Exit(ReasonTable);
  end;
  Result := ReasonAdded;
end;

procedure TJudge.Holes;
begin
  for var I := 0 to Count - 1 do
    case R.At(I).Kind of
      stString:
        if R.At(I).Text.Contains(Hole) then
          Inc(Finding.GluedValues);
      stName:
        if R.At(I).Text.Contains(Hole) then
          Unknown(RunTimePart(I));
      stHole:
        if ValuePosition(I) then
          Inc(Finding.GluedValues)
        else
          Unknown(RunTimePart(I));
      stParameter:
        Inc(Finding.Parameters);
      stSymbol:
        if R.Symbol(I, '?') then
          Inc(Finding.Parameters);
    end;
end;

procedure TJudge.ServerFeatures;
begin
  for var I := 0 to Count - 1 do
  begin
    var Token := R.At(I);
    if (Token.Kind in [stWord, stName]) and Token.Text.StartsWith('#') then
      Server('temporary table');
    if (Token.Kind in [stWord, stName]) and SameText(Token.Text, 'dbo') and R.Symbol(I + 1, '.') then
      Server('dbo prefix');
    if Token.Kind = stVariable then
      if Token.Text.StartsWith('@@') then
        Server('@@ variable')
      else
        Server('variables');
    if (Token.Kind = stString) and Token.Unicode then
      Server('N''...'' literal');
    if IsHint(I) then
      Server('table hint');
    var Word := R.Word(I);
    if (Word = 'TOP') and IsAny(R.Word(I - 1), ['SELECT', 'DISTINCT', 'ALL', 'DELETE', 'UPDATE', 'INSERT']) then
      Server('TOP');
    if R.Symbol(I + 1, '(') and IsAny(Word, ['ISNULL', 'GETDATE', 'GETUTCDATE', 'DATEADD', 'DATEDIFF', 'DATEPART',
      'SYSUTCDATETIME', 'CONVERT', 'LEN', 'CHARINDEX', 'PATINDEX', 'STUFF', 'NEWID', 'SCOPE_IDENTITY', 'IIF', 'FORMAT', 'EOMONTH']) and
      not InsertTarget(I) then
      Server(Word);
    if Word = 'APPLY' then
      Server('APPLY');
    if (Word = 'PIVOT') or (Word = 'UNPIVOT') then
      Server('PIVOT');
  end;
end;

/// Features that show in single words and symbols.
procedure TJudge.Words(const AAllowed: TArray<Integer>);

  function Allowed(AIndex: Integer): Boolean;
  begin
    for var Item in AAllowed do
      if Item = AIndex then
        Exit(True);
    Result := False;
  end;

begin
  var Common := R.Word(0) = 'WITH';
  for var I := 0 to Count - 1 do
  begin
    var Token := R.At(I);
    var Word := R.Word(I);
    if (Token.Kind in [stWord, stName]) and Token.Text.StartsWith('#') then
      Missing('temporary table');
    if (Token.Kind = stVariable) and not Token.Text.StartsWith('@@') then
      Missing('variables');
    if R.Symbol(I, '(') and (R.Word(I + 1) = 'SELECT') and (R.Word(I - 1) <> 'EXISTS') and
      not (Common and (R.Word(I - 1) = 'AS')) then
      Missing('sub-select');
    if (Word = 'EXISTS') and R.Symbol(I + 1, '(') then
      Missing('EXISTS');
    if Word = 'UNION' then
      Missing('UNION');
    if (Word = 'EXCEPT') or (Word = 'INTERSECT') then
      Missing('EXCEPT/INTERSECT');
    if Word = 'CASE' then
      Missing('CASE');
    if (Word = 'OVER') and R.Symbol(I + 1, '(') then
      Missing('window function');
    if (IsAny(Word, ['RIGHT', 'FULL']) and ((R.Word(I + 1) = 'JOIN') or (R.Word(I + 1) = 'OUTER'))) or
      ((Word = 'CROSS') and (R.Word(I + 1) = 'JOIN')) or (Word = 'NATURAL') then
      Missing('other join');
    if Word = 'APPLY' then
      Missing('APPLY');
    if (Word = 'PIVOT') or (Word = 'UNPIVOT') then
      Missing('PIVOT');
    if Word = 'OUTPUT' then
      Missing('OUTPUT');
    if Word = 'TOP' then
    begin
      var After := I + 2;
      if R.Symbol(I + 1, '(') then
        After := R.Closing(I + 1) + 1;
      if (R.Word(After) = 'PERCENT') or ((R.Word(After) = 'WITH') and (R.Word(After + 1) = 'TIES')) then
        Missing('TOP PERCENT or WITH TIES');
    end;
    if IsHint(I) then
      Missing('table hint');
    if IsAny(Word, ['CURRENT_TIMESTAMP', 'CURRENT_USER', 'SYSTEM_USER', 'SESSION_USER']) then
      Missing('function');
    // TSql.UtcNow
    if (Word <> '') and R.Symbol(I + 1, '(') and not IsKeyword(Word) and not IsHint(I + 1) and
      not (IsAny(Word, ['GETUTCDATE', 'SYSUTCDATETIME']) and R.Symbol(I + 2, ')')) and
      not IsAny(Word, ['COUNT', 'SUM', 'MIN', 'MAX', 'AVG']) and not InsertTarget(I) then
      Missing('function');
    if (Token.Kind = stSymbol) and IsAny(Token.Text, ['+', '-', '/', '%', '||', '*']) and EndsOperand(I - 1) and
      not Allowed(I) then
      if Token.Text <> '*' then
        Missing('arithmetic')
      else if (I < Count - 1) and (R.At(I + 1).Kind <> stSymbol) and (R.Word(I + 1) <> 'FROM') and
        (R.Word(I + 1) <> 'INTO') or R.Symbol(I + 1, '(') then
        Missing('arithmetic');
  end;
end;

/// Where a further statement starts in the same text, or the length of the text.
function TJudge.SecondStatement(AKind: TSqlKind): Integer;
begin
  var Depth := 0;
  var Seen := 0;
  for var I := 0 to Count - 1 do
  begin
    if R.Symbol(I, '(') then
      Inc(Depth)
    else if R.Symbol(I, ')') then
      Dec(Depth);
    if Depth > 0 then
      Continue;
    if R.Symbol(I, ';') and (I < Count - 1) then
      Exit(I);
    var Word := R.Word(I);
    if AKind = skSelect then
    begin
      if (Word = 'SELECT') and not IsAny(R.Word(I - 1), ['UNION', 'ALL', 'EXCEPT', 'INTERSECT']) then
        Inc(Seen);
    end
    else if (AKind in [skInsert, skUpdate, skDelete]) and IsAny(Word, ['INSERT', 'UPDATE', 'DELETE']) and
      not IsAny(R.Word(I - 1), ['ON', 'FOR', 'THEN']) then
      Inc(Seen);
    if Seen > 1 then
      Exit(I);
  end;
  Result := Count;
end;

/// The + and - of SET column = column + value, which TypedSQL4D has.
function TJudge.SetOperators(AStop: Integer): TArray<Integer>;
begin
  Result := nil;
  var SetAt := R.Find(0, 'SET');
  if SetAt < 0 then
    Exit;
  var I := SetAt + 1;
  while I < AStop do
  begin
    var Equals := R.SkipName(I);
    if (Equals > I) and R.Symbol(Equals, '=') then
    begin
      var Again := R.SkipName(Equals + 1);
      if (Again > Equals + 1) and SameText(R.At(Again - 1).Text, R.At(Equals - 1).Text) and
        (R.Symbol(Again, '+') or R.Symbol(Again, '-')) and
        (R.At(Again + 1).Kind in [stNumber, stString, stParameter, stHole]) and
        ((Again + 2 >= AStop) or R.Symbol(Again + 2, ',') or (R.Word(Again + 2) = 'WHERE')) then
        Result := Result + [Again];
    end;
    // on to the next assignment
    var Depth := 0;
    while (I < AStop) and not ((Depth = 0) and (R.Symbol(I, ',') or (R.Word(I) = 'WHERE'))) do
    begin
      if R.Symbol(I, '(') then
        Inc(Depth)
      else if R.Symbol(I, ')') then
        Dec(Depth);
      Inc(I);
    end;
    if R.Word(I) = 'WHERE' then
      Break;
    Inc(I);
  end;
end;

/// The + of LIKE '%' + value + '%', which is Contains, StartsWith or EndsWith.
function TJudge.SearchOperators: TArray<Integer>;

  function Percent(AIndex: Integer): Boolean;
  begin
    Result := (R.At(AIndex).Kind = stString) and (R.At(AIndex).Text = '%');
  end;

begin
  Result := nil;
  for var I := 0 to Count - 1 do
    if R.Word(I) = 'LIKE' then
    begin
      var Value := I + 1;
      var Before := Percent(Value) and R.Symbol(Value + 1, '+');
      if Before then
        Inc(Value, 2);
      if not (R.At(Value).Kind in [stParameter, stHole, stVariable]) then
        Continue;
      if Before then
        Result := Result + [Value - 1];
      if R.Symbol(Value + 1, '+') and Percent(Value + 2) then
        Result := Result + [Value + 1];
    end;
end;

/// Features of a whole statement, up to AStop where another one starts.
procedure TJudge.Shape(AKind: TSqlKind; AStop: Integer);

  function Found(AFrom: Integer; const AWord: string): Integer;
  begin
    Result := R.Find(AFrom, AWord);
    if Result >= AStop then
      Result := -1;
  end;

begin
  if R.Word(0) = 'WITH' then
    Missing('common table expression');
  var From := Found(0, 'FROM');
  if From >= 0 then
  begin
    var Depth := 0;
    for var I := From + 1 to AStop - 1 do
      if R.Symbol(I, '(') then
        Inc(Depth)
      else if R.Symbol(I, ')') then
        Dec(Depth)
      else if (Depth = 0) and IsAny(R.Word(I), ['WHERE', 'GROUP', 'ORDER', 'HAVING', 'UNION', 'EXCEPT', 'INTERSECT',
        'OPTION', 'FOR', 'SET']) then
        Break
      else if (Depth = 0) and R.Symbol(I, ',') then
        Missing('comma join');
  end;
  case AKind of
    skSelect:
      begin
        if From < 0 then
          Missing('SELECT without FROM');
        if Found(0, 'INTO') >= 0 then
          Missing('SELECT INTO');
      end;
    skInsert:
      begin
        if Found(0, 'SELECT') >= 0 then
          Missing('INSERT from SELECT');
        var Values := Found(0, 'VALUES');
        if (Values >= 0) and R.Symbol(Values + 1, '(') then
        begin
          var Close := R.Closing(Values + 1);
          if R.Symbol(Close + 1, ',') and R.Symbol(Close + 2, '(') then
            Missing('multi-row INSERT');
        end;
      end;
    skUpdate:
      if From >= 0 then
        Missing('UPDATE or DELETE with FROM');
    skDelete:
      begin
        var Plain := (From >= 0) and (From = Found(0, 'DELETE') + 1);
        if ((From >= 0) and not Plain) or (Plain and (Found(From + 1, 'FROM') >= 0)) then
          Missing('UPDATE or DELETE with FROM');
      end;
  end;
end;

function TJudge.IsProcedureCall: Boolean;
begin
  Result := (R.Word(0) = 'EXEC') or (R.Word(0) = 'EXECUTE') or (R.Symbol(0, '{') and
    ((R.Word(1) = 'CALL') or R.Symbol(1, '?'))) or ((Count > 0) and (R.At(0).Kind in [stWord, stName]) and
    (R.SkipName(0) = Count));
end;

/// The kind of a statement that does not read or change rows, always in words from this unit.
function TJudge.OtherName: string;
const
  Objects: array[0..10] of string = ('TABLE', 'VIEW', 'PROCEDURE', 'INDEX', 'TRIGGER', 'FUNCTION', 'DATABASE',
    'SEQUENCE', 'SCHEMA', 'SYNONYM', 'TYPE');
  Settings: array[0..2] of string = ('NOCOUNT', 'IDENTITY_INSERT', 'DATEFORMAT');
  Starts: array[0..8] of string = ('MERGE', 'DECLARE', 'IF', 'USE', 'GRANT', 'BACKUP', 'RESTORE', 'DBCC', 'PRAGMA');
begin
  var First := R.Word(0);
  if (First = 'EXEC') or (First = 'EXECUTE') then
    Exit('EXEC');
  if IsAny(First, ['CREATE', 'ALTER', 'DROP']) then
  begin
    var I := 1;
    while IsAny(R.Word(I), ['OR', 'ALTER', 'UNIQUE', 'CLUSTERED', 'NONCLUSTERED', 'TEMPORARY', 'TEMP']) do
      Inc(I);
    var What := R.Word(I);
    if What = 'PROC' then
      What := 'PROCEDURE';
    for var Name in Objects do
      if What = Name then
        Exit(First + ' ' + Name);
    Exit(First);
  end;
  if First = 'TRUNCATE' then
    Exit('TRUNCATE TABLE');
  if First = 'SET' then
  begin
    if R.At(1).Kind = stVariable then
      Exit('SET variable');
    for var Name in Settings do
      if R.Word(1) = Name then
        Exit('SET ' + Name);
    if R.Word(1) = 'TRANSACTION' then
      Exit('SET TRANSACTION ISOLATION LEVEL');
  end;
  if First = 'BEGIN' then
    Exit('BEGIN TRANSACTION');
  for var Name in Starts do
    if First = Name then
      Exit(Name);
  if (First = 'COMMIT') or (First = 'ROLLBACK') then
    Exit('COMMIT or ROLLBACK');
  if IsProcedureCall then
    Exit('procedure by name');
  Result := 'other or not recognised';
end;

/// A statement that is not a query or a change of rows.
procedure TJudge.Other;
begin
  for var I := 0 to Count - 1 do
    if (R.At(I).Kind in [stWord, stName]) and R.At(I).Text.StartsWith('#') then
      Missing('temporary table');
  var First := R.Word(0);
  if IsProcedureCall then
  begin
    Missing('stored procedure call');
    Server('stored procedure call');
  end
  else if IsAny(First, ['CREATE', 'ALTER', 'DROP', 'TRUNCATE']) then
    Missing('schema change')
  else if First = 'MERGE' then
  begin
    Missing('MERGE');
    Server('MERGE');
  end
  else if (First = 'DECLARE') or ((First = 'SET') and (R.At(1).Kind = stVariable)) then
    Missing('variables')
  else
    Missing('other statement');
end;

function TJudge.Run(const AText: string; AConditional: Boolean): TFinding;
begin
  Finding := Default(TFinding);
  Structural := False;
  R.Tokens := SqlTokenize(AText);
  var Kind := SqlKind(AText);
  Holes;
  if StopsInTheMiddle then
    Unknown(ReasonStops);
  if AConditional then
    Unknown(ReasonSometimes);
  ServerFeatures;
  case Kind of
    skSelect, skInsert, skUpdate, skDelete:
      begin
        var Stop := SecondStatement(Kind);
        var Allowed := SearchOperators;
        if Kind = skUpdate then
          Allowed := Allowed + SetOperators(Stop);
        Words(Allowed);
        Shape(Kind, Stop);
        if Stop < Count then
          Missing('several statements');
      end;
    skFragment:
      begin
        Words(SearchOperators);
        Structural := True;
      end;
  else
    Finding.OtherKind := OtherName;
    Other;
  end;
  if Finding.Missing <> nil then
    Finding.Verdict := vdMissing
  else if Structural then
    Finding.Verdict := vdCannotTell
  else
    Finding.Verdict := vdExpressible;
  if Finding.Verdict <> vdCannotTell then
    Finding.Reasons := nil;
  Result := Finding;
end;

function Judge(const AText: string; AConditional: Boolean): TFinding;
begin
  var Work: TJudge;
  Result := Work.Run(AText, AConditional);
end;

end.
