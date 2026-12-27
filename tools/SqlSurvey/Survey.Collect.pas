{*
 * Survey.Collect
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TPiece, TUse, Collect — assembling the text a source file builds, and noting where it goes.
 *}

unit Survey.Collect;

interface

uses
  System.SysUtils, System.Math, System.Generics.Collections, Survey.Source, Survey.Sql;

type
  /// <summary>Where a piece of text goes.</summary>
  TTarget = (tgQueryText, tgQueryAdd, tgForm, tgConstant, tgVariable, tgResult, tgOther);

  /// <summary>One text as the code puts it together.</summary>
  TPiece = record
    /// <summary>The text, with Hole for parts that are not literal.</summary>
    Text: string;
    /// <summary>The file it is in.</summary>
    FileName: string;
    /// <summary>The line where it starts.</summary>
    Line: Integer;
    /// <summary>Where it goes.</summary>
    Target: TTarget;
    /// <summary>The query, constant, variable, function or called routine.</summary>
    Name: string;
    /// <summary>The routine it is written in, or empty.</summary>
    Routine: string;
    /// <summary>True when a part of it is added only in some cases.</summary>
    Conditional: Boolean;
    /// <summary>True when it is written, or its query is run, inside a loop: the statement runs many times.</summary>
    Repeated: Boolean;
  end;

  /// <summary>A name that appears in what is given to a query, or put into another name.</summary>
  TUse = record
    /// <summary>The constant, variable or function.</summary>
    Name: string;
    /// <summary>The routine it is used in, or empty.</summary>
    Routine: string;
    /// <summary>The file of that use.</summary>
    FileName: string;
    /// <summary>The variable, constant or function it is put into; empty when given to a query.</summary>
    Into: string;
    /// <summary>True when Into is the result of a function.</summary>
    IntoResult: Boolean;
    /// <summary>True when it is the whole text, not joined with anything else.</summary>
    Whole: Boolean;
    /// <summary>True when it is the format string of Format.</summary>
    Formatted: Boolean;
  end;

/// <summary>Adds the pieces of text and the uses of names found in one file; a file ending in .dfm
/// is read as a form.</summary>
procedure Collect(const AFileName: string; const ATokens: TArray<TToken>; APieces: TList<TPiece>;
  AUses: TList<TUse>);
/// <summary>Replaces the specifiers of a Format string by Hole.</summary>
function FormatHoles(const AText: string): string;

implementation

type
  /// A run of tokens: First up to, not including, Stop.
  TSpan = record
    First, Stop: Integer;
  end;

  /// A piece that further code may still add to, and where it was started.
  TOpen = record
    Index: Integer;
    Path: string;
  end;

  TRoutine = record
    Name: string;
    IsFunction: Boolean;
  end;

  TCollector = class
  private
    FFileName: string;
    FTokens: TArray<TToken>;
    FPos: Integer;
    FPieces: TList<TPiece>;
    FUses: TList<TUse>;
    FOpen: TDictionary<string, TOpen>;
    FRoutines: TList<TRoutine>;
    FPath: TList<Integer>;
    FBranches: Integer;
    /// how many loops the code being read is inside
    FLoops: Integer;
    /// the tokens of anonymous method bodies, which have been read already
    FDone: TArray<Boolean>;
    function Tok(AIndex: Integer): TToken;
    function IsWord(AIndex: Integer; const AWord: string): Boolean;
    function IsOneOf(AIndex: Integer; const AWords: array of string): Boolean;
    function IsSymbol(AIndex: Integer; const ASymbol: string): Boolean;
    function AtEnd: Boolean;
    function AtHeader: Boolean;
    function AtSection: Boolean;
    procedure Skip(const AWord: string);
    procedure Rest;
    function Matching(AIndex, AStop: Integer): Integer;
    function Split(const ASpan: TSpan; const ASeparator: string): TArray<TSpan>;
    function ChainText(const ASpan: TSpan): string;
    function Routine: string;
    function PathText: string;
    procedure EnterBranch;
    procedure LeaveBranch;
    function NewPiece(ATarget: TTarget; const AName, AText: string; ALine: Integer): Integer;
    procedure AddUse(const AName, AInto: string; AIntoResult, AWhole, AFormatted: Boolean);
    procedure UsesOf(const ASpan: TSpan; const AInto: string; AIntoResult, AWhole: Boolean;
      AFormatted: Boolean = False);
    function Assemble(const ASpan: TSpan; const ASelf, AKey: string; var ASelfUsed: Boolean;
      out AText: string): Boolean;
    function Term(const ASpan: TSpan; const ASelf, AKey: string; var ASelfUsed: Boolean;
      out AText: string): Boolean;
    function Literal(const ASpan: TSpan; out AText: string): Boolean;
    procedure ScanCalls(const ASpan: TSpan);
    procedure Call(const AChain: string; const AArguments: TSpan);
    procedure Assignment(const ALeft, ARight: TSpan; AConstant: Boolean);
    procedure AddLine(const AKey: string; const AValue: TSpan);
    procedure Invoke(AFirst, AStop: Integer);
    procedure Simple;
    function SkipTo(const AWord: string): TSpan;
    procedure Branch;
    procedure LoopSource(const ACondition: TSpan);
    procedure Statement;
    procedure Statements(const AEnds: array of string);
    procedure CaseStatement;
    procedure TryStatement;
    procedure ConstSection;
    procedure Header(AImplementation: Boolean);
    function OpensTypeBody(AIndex: Integer): Boolean;
    procedure Pascal;
    procedure Form;
  public
    constructor Create(const AFileName: string; const ATokens: TArray<TToken>);
    destructor Destroy; override;
    procedure Run(APieces: TList<TPiece>; AUses: TList<TUse>);
  end;

function Span(AFirst, AStop: Integer): TSpan;
begin
  Result.First := AFirst;
  Result.Stop := AStop;
end;

function LastName(const AChain: string): string;
begin
  Result := Copy(AChain, AChain.LastIndexOf('.') + 2, MaxInt);
end;

function IsOneName(const AName: string; const ANames: array of string): Boolean;
begin
  for var Name in ANames do
    if SameText(AName, Name) then
      Exit(True);
  Result := False;
end;

/// A property whose text is what a query runs.
function IsQueryText(const AChain: string): Boolean;
begin
  Result := AChain.ToUpper.EndsWith('SQL.TEXT') or SameText(LastName(AChain), 'CommandText');
end;

function FormatHoles(const AText: string): string;
begin
  Result := '';
  var I := 1;
  while I <= Length(AText) do
  begin
    if AText[I] <> '%' then
      Result := Result + AText[I]
    else if (I < Length(AText)) and (AText[I + 1] = '%') then
    begin
      Result := Result + '%';
      Inc(I);
    end
    else
    begin
      var K := I + 1;
      while (K <= Length(AText)) and CharInSet(AText[K], ['0'..'9', '-', '.', '*', ':']) do
        Inc(K);
      if (K <= Length(AText)) and CharInSet(AText[K], ['d', 'e', 'f', 'g', 'm', 'n', 'p', 's', 'u', 'x', 'D', 'E', 'F',
        'G', 'M', 'N', 'P', 'S', 'U', 'X']) then
      begin
        Result := Result + Hole;
        I := K;
      end
      else
        Result := Result + '%';
    end;
    Inc(I);
  end;
end;

constructor TCollector.Create(const AFileName: string; const ATokens: TArray<TToken>);
begin
  inherited Create;
  FFileName := AFileName;
  FTokens := ATokens;
  SetLength(FDone, Length(ATokens));
  FPieces := TList<TPiece>.Create;
  FOpen := TDictionary<string, TOpen>.Create;
  FRoutines := TList<TRoutine>.Create;
  FPath := TList<Integer>.Create;
end;

destructor TCollector.Destroy;
begin
  FPath.Free;
  FRoutines.Free;
  FOpen.Free;
  FPieces.Free;
  inherited;
end;

function TCollector.Tok(AIndex: Integer): TToken;
begin
  if (AIndex >= 0) and (AIndex <= High(FTokens)) and not FDone[AIndex] then
    Result := FTokens[AIndex]
  else
  begin
    Result := Default(TToken);
    Result.Kind := tkSymbol;
  end;
end;

function TCollector.IsWord(AIndex: Integer; const AWord: string): Boolean;
begin
  var Token := Tok(AIndex);
  Result := (Token.Kind = tkIdentifier) and SameText(Token.Text, AWord);
end;

function TCollector.IsOneOf(AIndex: Integer; const AWords: array of string): Boolean;
begin
  var Token := Tok(AIndex);
  Result := (Token.Kind = tkIdentifier) and IsOneName(Token.Text, AWords);
end;

function TCollector.IsSymbol(AIndex: Integer; const ASymbol: string): Boolean;
begin
  var Token := Tok(AIndex);
  Result := (Token.Kind = tkSymbol) and (Token.Text = ASymbol);
end;

function TCollector.AtEnd: Boolean;
begin
  Result := FPos > High(FTokens);
end;

/// The start of a routine, which no statement is: a body that is still open has lost its end, as
/// happens when both branches of conditional code are read.
function TCollector.AtHeader: Boolean;
begin
  Result := IsOneOf(FPos, ['procedure', 'function', 'constructor', 'destructor']) and
    (Tok(FPos + 1).Kind = tkIdentifier) and (IsSymbol(FPos + 2, '.') or IsSymbol(FPos + 2, '(') or
    IsSymbol(FPos + 2, ';') or IsSymbol(FPos + 2, ':') or IsSymbol(FPos + 2, '<'));
end;

/// What may follow the body of a routine.
function TCollector.AtSection: Boolean;
begin
  Result := IsOneOf(FPos, ['procedure', 'function', 'constructor', 'destructor', 'operator', 'class', 'type', 'var',
    'const', 'resourcestring', 'threadvar', 'label', 'begin', 'asm', 'initialization', 'finalization',
    'implementation', 'exports', 'uses']) or IsSymbol(FPos, '[') or IsSymbol(FPos, '.') or
    (IsWord(FPos, 'end') and IsSymbol(FPos + 1, '.'));
end;

/// Passes a closing keyword, if it is there.
procedure TCollector.Skip(const AWord: string);
begin
  if IsWord(FPos, AWord) then
    Inc(FPos);
end;

/// Statements after what looked like the end of a body, when directives left an end too many.
procedure TCollector.Rest;
begin
  while not AtEnd and not AtSection do
    if IsSymbol(FPos, ';') or IsWord(FPos, 'end') then
      Inc(FPos)
    else
    begin
      var Before := FPos;
      Statement;
      if FPos = Before then
        Inc(FPos);
    end;
end;

/// The index of the bracket closing the one at AIndex, or AStop.
function TCollector.Matching(AIndex, AStop: Integer): Integer;
begin
  var Depth := 0;
  for var I := AIndex to AStop - 1 do
    if IsSymbol(I, '(') or IsSymbol(I, '[') then
      Inc(Depth)
    else if IsSymbol(I, ')') or IsSymbol(I, ']') then
    begin
      Dec(Depth);
      if Depth = 0 then
        Exit(I);
    end;
  Result := AStop;
end;

/// The parts of a span between separators that are outside brackets.
function TCollector.Split(const ASpan: TSpan; const ASeparator: string): TArray<TSpan>;
begin
  Result := nil;
  var Depth := 0;
  var First := ASpan.First;
  for var I := ASpan.First to ASpan.Stop - 1 do
    if IsSymbol(I, '(') or IsSymbol(I, '[') then
      Inc(Depth)
    else if IsSymbol(I, ')') or IsSymbol(I, ']') then
      Dec(Depth)
    else if (Depth = 0) and IsSymbol(I, ASeparator) then
    begin
      Result := Result + [Span(First, I)];
      First := I + 1;
    end;
  Result := Result + [Span(First, ASpan.Stop)];
end;

/// A dotted name such as Self.Query.SQL, or empty when the span is something else.
function TCollector.ChainText(const ASpan: TSpan): string;
begin
  Result := '';
  var I := ASpan.First;
  while I < ASpan.Stop do
  begin
    if Tok(I).Kind <> tkIdentifier then
      Exit('');
    Result := Result + Tok(I).Text;
    Inc(I);
    if (I < ASpan.Stop) and IsSymbol(I, '[') then
      I := Matching(I, ASpan.Stop) + 1;
    if I < ASpan.Stop then
    begin
      if not IsSymbol(I, '.') then
        Exit('');
      Result := Result + '.';
      Inc(I);
    end;
  end;
end;

function TCollector.Routine: string;
begin
  if FRoutines.Count > 0 then
    Result := FRoutines.Last.Name
  else
    Result := '';
end;

function TCollector.PathText: string;
begin
  Result := '';
  for var Item in FPath do
    Result := Result + Item.ToString + '.';
end;

procedure TCollector.EnterBranch;
begin
  Inc(FBranches);
  FPath.Add(FBranches);
end;

procedure TCollector.LeaveBranch;
begin
  FPath.Delete(FPath.Count - 1);
end;

function TCollector.NewPiece(ATarget: TTarget; const AName, AText: string; ALine: Integer): Integer;
begin
  var Piece := Default(TPiece);
  Piece.Text := AText;
  Piece.FileName := FFileName;
  Piece.Line := ALine;
  Piece.Target := ATarget;
  Piece.Name := AName;
  Piece.Routine := Routine;
  Piece.Repeated := FLoops > 0;
  Result := FPieces.Add(Piece);
end;

procedure TCollector.AddUse(const AName, AInto: string; AIntoResult, AWhole, AFormatted: Boolean);
begin
  // S := S + x says nothing new about S
  if SameText(AName, AInto) then
    Exit;
  var Item: TUse;
  Item.Name := AName;
  Item.Routine := Routine;
  Item.FileName := FFileName;
  Item.Into := AInto;
  Item.IntoResult := AIntoResult;
  Item.Whole := AWhole;
  Item.Formatted := AFormatted;
  FUses.Add(Item);
end;

/// The names whose text may be part of what the span gives to a query or to AInto.
procedure TCollector.UsesOf(const ASpan: TSpan; const AInto: string; AIntoResult, AWhole, AFormatted: Boolean);
begin
  var Parts := Split(ASpan, '+');
  var Whole := AWhole and (Length(Parts) = 1);
  for var Part in Parts do
  begin
    var I := Part.First;
    if I >= Part.Stop then
      Continue;
    if IsSymbol(I, '(') then
    begin
      UsesOf(Span(I + 1, Matching(I, Part.Stop)), AInto, AIntoResult, Whole, AFormatted);
      Continue;
    end;
    var Names: TArray<string> := nil;
    while (I < Part.Stop) and (Tok(I).Kind = tkIdentifier) do
    begin
      Names := Names + [Tok(I).Text];
      Inc(I);
      if (I < Part.Stop) and IsSymbol(I, '[') then
        I := Matching(I, Part.Stop) + 1;
      if (I >= Part.Stop) or not IsSymbol(I, '.') then
        Break;
      Inc(I);
    end;
    while (Length(Names) > 1) and IsOneName(Names[High(Names)], ['Text', 'Strings', 'CommaText', 'ToString']) do
      SetLength(Names, Length(Names) - 1);
    if Names = nil then
      Continue;
    var Name := Names[High(Names)];
    // these hand their first argument on as text
    if (I < Part.Stop) and IsSymbol(I, '(') and
      IsOneName(Name, ['Format', 'Trim', 'StringReplace', 'ReplaceStr', 'AnsiReplaceStr']) then
      UsesOf(Split(Span(I + 1, Matching(I, Part.Stop)), ',')[0], AInto, AIntoResult, Whole,
        AFormatted or SameText(Name, 'Format'))
    else if not SameText(Name, 'sLineBreak') then
      AddUse(Name, AInto, AIntoResult, Whole, AFormatted);
  end;
end;

/// The text of an expression joined with +; False when nothing in it is literal. ASelf is the name
/// being assigned and AKey its open piece, so that S := S + ... continues it.
function TCollector.Assemble(const ASpan: TSpan; const ASelf, AKey: string; var ASelfUsed: Boolean;
  out AText: string): Boolean;
begin
  AText := '';
  Result := False;
  for var Part in Split(ASpan, '+') do
  begin
    var Value: string;
    if Term(Part, ASelf, AKey, ASelfUsed, Value) then
      Result := True;
    AText := AText + Value;
  end;
end;

/// An expression on its own, outside any assignment to itself.
function TCollector.Literal(const ASpan: TSpan; out AText: string): Boolean;
begin
  var Used := False;
  Result := Assemble(ASpan, '', '', Used, AText);
end;

function TCollector.Term(const ASpan: TSpan; const ASelf, AKey: string; var ASelfUsed: Boolean;
  out AText: string): Boolean;
begin
  AText := Hole;
  var First := ASpan.First;
  var Count := ASpan.Stop - First;
  if Count <= 0 then
  begin
    AText := '';
    Exit(False);
  end;
  if (Count = 1) and (Tok(First).Kind = tkString) then
  begin
    AText := Tok(First).Text;
    Exit(True);
  end;
  if (Count = 1) and IsWord(First, 'sLineBreak') then
  begin
    AText := sLineBreak;
    Exit(False);
  end;
  if (ASelf <> '') and SameText(ChainText(ASpan), ASelf) then
  begin
    ASelfUsed := True;
    var Open: TOpen;
    if FOpen.TryGetValue(AKey.ToUpper, Open) then
      AText := FPieces[Open.Index].Text;
    Exit(False);
  end;
  if IsSymbol(First, '(') and (Matching(First, ASpan.Stop) = ASpan.Stop - 1) then
    Exit(Assemble(Span(First + 1, ASpan.Stop - 1), ASelf, AKey, ASelfUsed, AText));
  if IsWord(First, 'Format') and IsSymbol(First + 1, '(') and (Matching(First + 1, ASpan.Stop) = ASpan.Stop - 1) then
  begin
    var Arguments := Split(Span(First + 2, ASpan.Stop - 1), ',');
    var Value: string;
    Result := Assemble(Arguments[0], ASelf, AKey, ASelfUsed, Value);
    if Result then
      AText := FormatHoles(Value);
    for var I := 1 to High(Arguments) do
      ScanCalls(Arguments[I]);
    Exit;
  end;
  ScanCalls(ASpan);
  Result := False;
end;

/// Finds the calls in a span and the text passed to them.
procedure TCollector.ScanCalls(const ASpan: TSpan);
begin
  var I := ASpan.First;
  var Start := -1;
  while I < ASpan.Stop do
  begin
    if Tok(I).Kind = tkIdentifier then
    begin
      if (Start < 0) or not IsSymbol(I - 1, '.') then
        Start := I;
    end
    else if IsSymbol(I, '(') or IsSymbol(I, '[') then
    begin
      var Close := Matching(I, ASpan.Stop);
      if IsSymbol(I, '(') and (Start >= 0) and (Tok(I - 1).Kind = tkIdentifier) then
        Call(ChainText(Span(Start, I)), Span(I + 1, Close))
      else
        for var Item in Split(Span(I + 1, Close), ',') do
        begin
          var Text: string;
          Literal(Item, Text);
        end;
      I := Close;
    end
    else if not IsSymbol(I, '.') then
      Start := -1;
    Inc(I);
  end;
end;

procedure TCollector.Call(const AChain: string; const AArguments: TSpan);
begin
  var Name := LastName(AChain);
  var RunsSql := IsOneName(Name, ['Execute', 'ExecSQL', 'ExecSQLScalar', 'Open', 'OpenOrExecute']);
  var First := True;
  for var Argument in Split(AArguments, ',') do
  begin
    var Text: string;
    if (Argument.First < Argument.Stop) and IsSymbol(Argument.First, '[') then
      ScanCalls(Argument)
    else if Literal(Argument, Text) then
    begin
      if RunsSql and First then
        NewPiece(tgQueryText, AChain, Text, Tok(Argument.First).Line)
      else
        NewPiece(tgOther, Name, Text, Tok(Argument.First).Line);
    end
    else if RunsSql and First and AChain.Contains('.') then
      UsesOf(Argument, '', False, True);
    First := False;
  end;
end;

procedure TCollector.Assignment(const ALeft, ARight: TSpan; AConstant: Boolean);
begin
  var Chain := ChainText(ALeft);
  if Chain = '' then
  begin
    ScanCalls(ALeft);
    ScanCalls(ARight);
    Exit;
  end;
  var Target := tgVariable;
  var Name := LastName(Chain);
  var Key := Chain;
  if IsQueryText(Chain) then
  begin
    Target := tgQueryText;
    Name := Chain;
    if Chain.ToUpper.EndsWith('.TEXT') then
      Name := Copy(Chain, 1, Length(Chain) - Length('.Text'));
    Key := Name;
  end
  else if (FRoutines.Count > 0) and (SameText(Chain, 'Result') or
    (FRoutines.Last.IsFunction and SameText(Chain, Routine))) then
  begin
    Target := tgResult;
    Name := Routine;
    Key := 'Result';
  end
  else if AConstant then
    Target := tgConstant;

  var Used := False;
  var Text: string;
  var HasLiteral := Assemble(ARight, Chain, Key, Used, Text);
  if Target = tgQueryText then
    UsesOf(ARight, '', False, True)
  else
    UsesOf(ARight, Name, Target = tgResult, True);

  var Open: TOpen;
  if Used and FOpen.TryGetValue(Key.ToUpper, Open) then
  begin
    var Piece := FPieces[Open.Index];
    Piece.Conditional := Piece.Conditional or (Open.Path <> PathText);
    Piece.Text := Text;
    FPieces[Open.Index] := Piece;
  end
  else if HasLiteral or Used or (Target = tgQueryText) then
  begin
    Open.Index := NewPiece(Target, Name, Text, Tok(ALeft.First).Line);
    Open.Path := PathText;
    FOpen.AddOrSetValue(Key.ToUpper, Open);
  end
  else
    FOpen.Remove(Key.ToUpper);
end;

/// SQL.Add and its like: a further line of the text of a query.
procedure TCollector.AddLine(const AKey: string; const AValue: TSpan);
begin
  var Text: string;
  Literal(AValue, Text);
  var Open: TOpen;
  var Continued := FOpen.TryGetValue(AKey.ToUpper, Open);
  UsesOf(AValue, '', False, not Continued);
  if Continued then
  begin
    var Piece := FPieces[Open.Index];
    if Piece.Text = '' then
      Piece.Text := Text
    else
      Piece.Text := Piece.Text + sLineBreak + Text;
    Piece.Conditional := Piece.Conditional or (Open.Path <> PathText);
    FPieces[Open.Index] := Piece;
  end
  else
  begin
    Open.Index := NewPiece(tgQueryAdd, AKey, Text, Tok(AValue.First).Line);
    Open.Path := PathText;
    FOpen.Add(AKey.ToUpper, Open);
  end;
end;

/// A statement that is not an assignment.
procedure TCollector.Invoke(AFirst, AStop: Integer);
begin
  var Parenthesis := -1;
  for var I := AFirst to AStop - 1 do
    if IsSymbol(I, '(') then
    begin
      Parenthesis := I;
      Break;
    end;
  var Chain: string;
  var Arguments := Span(AStop, AStop);
  if Parenthesis < 0 then
    Chain := ChainText(Span(AFirst, AStop))
  else
  begin
    Chain := ChainText(Span(AFirst, Parenthesis));
    Arguments := Span(Parenthesis + 1, Matching(Parenthesis, AStop));
  end;
  if Chain = '' then
  begin
    ScanCalls(Span(AFirst, AStop));
    Exit;
  end;
  var Name := LastName(Chain);
  var Owner := Copy(Chain, 1, Length(Chain) - Length(Name) - 1);
  var OnSql := Owner.ToUpper.EndsWith('SQL');
  if OnSql and (Parenthesis >= 0) and IsOneName(Name, ['Add', 'Append']) then
    AddLine(Owner, Arguments)
  else if OnSql and (Parenthesis >= 0) and SameText(Name, 'Assign') then
  begin
    FOpen.Remove(Owner.ToUpper);
    UsesOf(Arguments, '', False, True);
  end
  else if OnSql and SameText(Name, 'Clear') then
    FOpen.Remove(Owner.ToUpper)
  else if SameText(Chain, 'Exit') and (Parenthesis >= 0) then
  begin
    var Text: string;
    if Literal(Arguments, Text) then
      NewPiece(tgResult, Routine, Text, Tok(AFirst).Line);
    if Routine <> '' then
      UsesOf(Arguments, Routine, True, True);
  end
  else
  begin
    ScanCalls(Span(AFirst, AStop));
    // running a query ends the text that was being added to it
    if IsOneName(Name, ['Open', 'ExecSQL', 'Execute']) then
    begin
      var Key := 'SQL';
      if Owner <> '' then
        Key := Owner.ToUpper + '.SQL';
      var Running: TOpen;
      // the text was set before the loop, but runs in it
      if (FLoops > 0) and FOpen.TryGetValue(Key, Running) then
      begin
        var Piece := FPieces[Running.Index];
        Piece.Repeated := True;
        FPieces[Running.Index] := Piece;
      end;
      FOpen.Remove(Key);
    end;
  end;
end;

/// An assignment or a call, up to the end of the statement.
procedure TCollector.Simple;
begin
  var First := FPos;
  var Depth := 0;
  var Conditionals := 0;
  var Assign := -1;
  while not AtEnd do
  begin
    if (Depth = 0) and (IsSymbol(FPos, ';') or IsOneOf(FPos, ['end', 'until', 'except', 'finally'])) then
      Break;
    if (Depth = 0) and IsWord(FPos, 'else') then
    begin
      if Conditionals = 0 then
        Break;
      Dec(Conditionals);
    end;
    if IsSymbol(FPos, '(') or IsSymbol(FPos, '[') then
      Inc(Depth)
    else if (IsSymbol(FPos, ')') or IsSymbol(FPos, ']')) and (Depth > 0) then
      Dec(Depth)
    else if (Depth = 0) and (Assign < 0) and IsSymbol(FPos, ':=') then
      Assign := FPos
    else if IsWord(FPos, 'if') then
      Inc(Conditionals)
    else if IsWord(FPos, 'begin') then
    begin
      // the body of an anonymous method; hidden afterwards from what reads the whole statement
      var Body := FPos;
      Inc(FPos);
      Statements(['end']);
      for var I := Body to Min(FPos, High(FTokens)) do
        FDone[I] := True;
    end;
    Inc(FPos);
  end;
  if FPos > Length(FTokens) then
    FPos := Length(FTokens);
  var Stop := FPos;

  var Constant := IsWord(First, 'const');
  if Constant or IsWord(First, 'var') then
    Inc(First);
  if Constant and (Assign < 0) then
    for var I := First to Stop - 1 do
      if IsSymbol(I, '=') then
      begin
        Assign := I;
        Break;
      end;

  if Assign < 0 then
  begin
    Invoke(First, Stop);
    Exit;
  end;
  var LeftStop := Assign;
  for var I := First to Assign - 1 do
    if IsSymbol(I, ':') then
    begin
      LeftStop := I;
      Break;
    end;
  Assignment(Span(First, LeftStop), Span(Assign + 1, Stop), Constant);
end;

/// The tokens up to a keyword such as then or do, which is passed.
function TCollector.SkipTo(const AWord: string): TSpan;
begin
  var Depth := 0;
  Result.First := FPos;
  while not AtEnd do
  begin
    if IsSymbol(FPos, '(') or IsSymbol(FPos, '[') then
      Inc(Depth)
    else if IsSymbol(FPos, ')') or IsSymbol(FPos, ']') then
      Dec(Depth)
    else if (Depth <= 0) and (IsWord(FPos, AWord) or IsSymbol(FPos, ';') or IsWord(FPos, 'begin')) then
      Break;
    Inc(FPos);
  end;
  Result.Stop := FPos;
  if IsWord(FPos, AWord) then
    Inc(FPos);
end;

/// for X in Source: what is in the source is put into the loop variable.
procedure TCollector.LoopSource(const ACondition: TSpan);
begin
  var First := ACondition.First;
  if IsWord(First, 'var') then
    Inc(First);
  for var I := First + 1 to ACondition.Stop - 1 do
    if IsWord(I, 'in') then
    begin
      if Tok(First).Kind = tkIdentifier then
        UsesOf(Span(I + 1, ACondition.Stop), Tok(First).Text, False, True);
      Break;
    end;
end;

/// A statement that runs only in some cases.
procedure TCollector.Branch;
begin
  EnterBranch;
  Statement;
  LeaveBranch;
end;

procedure TCollector.Statements(const AEnds: array of string);
begin
  while not AtEnd and not AtHeader and not IsOneOf(FPos, AEnds) do
  begin
    var Before := FPos;
    Statement;
    if FPos = Before then
      Inc(FPos);
  end;
end;

procedure TCollector.CaseStatement;
begin
  ScanCalls(SkipTo('of'));
  while not AtEnd and not AtHeader and not IsWord(FPos, 'end') do
  begin
    var Before := FPos;
    if IsWord(FPos, 'else') then
    begin
      Inc(FPos);
      EnterBranch;
      Statements(['end']);
      LeaveBranch;
    end
    else if IsSymbol(FPos, ';') then
      Inc(FPos)
    else
    begin
      while not AtEnd and not AtHeader and not IsSymbol(FPos, ':') and not IsWord(FPos, 'end') do
        Inc(FPos);
      if IsSymbol(FPos, ':') then
      begin
        Inc(FPos);
        Branch;
      end;
    end;
    if FPos = Before then
      Inc(FPos);
  end;
  Skip('end');
end;

procedure TCollector.TryStatement;
begin
  Statements(['except', 'finally', 'end']);
  if IsWord(FPos, 'except') then
  begin
    Inc(FPos);
    EnterBranch;
    while not AtEnd and not AtHeader and not IsWord(FPos, 'end') do
    begin
      var Before := FPos;
      if IsWord(FPos, 'on') then
      begin
        Inc(FPos);
        SkipTo('do');
      end
      else if IsWord(FPos, 'else') then
        Inc(FPos);
      Statement;
      if FPos = Before then
        Inc(FPos);
    end;
    LeaveBranch;
  end
  else if IsWord(FPos, 'finally') then
  begin
    Inc(FPos);
    Statements(['end']);
  end;
  Skip('end');
end;

procedure TCollector.Statement;
begin
  if AtEnd or AtHeader or IsOneOf(FPos, ['end', 'else', 'until', 'except', 'finally']) then
    Exit;
  if IsSymbol(FPos, ';') then
    Inc(FPos)
  else if IsWord(FPos, 'begin') then
  begin
    Inc(FPos);
    Statements(['end']);
    Skip('end');
  end
  else if IsWord(FPos, 'if') then
  begin
    Inc(FPos);
    ScanCalls(SkipTo('then'));
    Branch;
    if IsWord(FPos, 'else') then
    begin
      Inc(FPos);
      Branch;
    end;
  end
  else if IsOneOf(FPos, ['for', 'while']) then
  begin
    Inc(FPos);
    var Condition := SkipTo('do');
    ScanCalls(Condition);
    LoopSource(Condition);
    Inc(FLoops);
    Branch;
    Dec(FLoops);
  end
  else if IsWord(FPos, 'with') then
  begin
    Inc(FPos);
    SkipTo('do');
    Statement;
  end
  else if IsWord(FPos, 'repeat') then
  begin
    Inc(FPos);
    EnterBranch;
    Inc(FLoops);
    Statements(['until']);
    Dec(FLoops);
    LeaveBranch;
    if IsWord(FPos, 'until') then
    begin
      Inc(FPos);
      Simple;
    end;
  end
  else if IsWord(FPos, 'case') then
  begin
    Inc(FPos);
    CaseStatement;
  end
  else if IsWord(FPos, 'try') then
  begin
    Inc(FPos);
    TryStatement;
  end
  else if IsWord(FPos, 'asm') then
  begin
    while not AtEnd and not IsWord(FPos, 'end') do
      Inc(FPos);
    Inc(FPos);
  end
  else
    Simple;
end;

procedure TCollector.ConstSection;
begin
  while not AtEnd and (Tok(FPos).Kind = tkIdentifier) and (IsSymbol(FPos + 1, '=') or IsSymbol(FPos + 1, ':')) do
  begin
    var Name := Tok(FPos).Text;
    var Line := Tok(FPos).Line;
    var Depth := 0;
    var Value := -1;
    Inc(FPos);
    while not AtEnd do
    begin
      if IsSymbol(FPos, '(') or IsSymbol(FPos, '[') then
        Inc(Depth)
      else if IsSymbol(FPos, ')') or IsSymbol(FPos, ']') then
        Dec(Depth)
      else if (Depth <= 0) and IsSymbol(FPos, ';') then
        Break
      else if (Depth <= 0) and (Value < 0) and IsSymbol(FPos, '=') then
        Value := FPos + 1;
      Inc(FPos);
    end;
    if Value >= 0 then
    begin
      var Items: TArray<TSpan> := [Span(Value, FPos)];
      // an array of texts is one text per element
      if IsSymbol(Value, '(') and (Matching(Value, FPos) = FPos - 1) and
        (Length(Split(Span(Value + 1, FPos - 1), ',')) > 1) then
        Items := Split(Span(Value + 1, FPos - 1), ',');
      for var Item in Items do
      begin
        var Text: string;
        if Literal(Item, Text) then
          NewPiece(tgConstant, Name, Text, Line);
        UsesOf(Item, Name, False, True);
      end;
    end;
    Inc(FPos);
  end;
end;

procedure TCollector.Header(AImplementation: Boolean);
begin
  var Item: TRoutine;
  Item.IsFunction := IsWord(FPos, 'function');
  Item.Name := '';
  Inc(FPos);
  var Qualified := False;
  while Tok(FPos).Kind = tkIdentifier do
  begin
    Item.Name := Tok(FPos).Text;
    Inc(FPos);
    if IsSymbol(FPos, '<') then
    begin
      while not AtEnd and not IsSymbol(FPos, '>') do
        Inc(FPos);
      Inc(FPos);
    end;
    if not IsSymbol(FPos, '.') then
      Break;
    Qualified := True;
    Inc(FPos);
  end;
  var Depth := 0;
  while not AtEnd and not IsWord(FPos, 'begin') do
  begin
    if IsSymbol(FPos, '(') or IsSymbol(FPos, '[') then
      Inc(Depth)
    else if IsSymbol(FPos, ')') or IsSymbol(FPos, ']') then
      Dec(Depth)
    else if (Depth <= 0) and IsSymbol(FPos, ';') then
    begin
      Inc(FPos);
      Break;
    end;
    Inc(FPos);
  end;
  if AImplementation and (Item.Name <> '') and not IsOneOf(FPos, ['forward', 'external']) then
  begin
    // a method written with its class is never nested in another routine
    if Qualified then
      FRoutines.Clear;
    FRoutines.Add(Item);
  end;
end;

/// Whether a type declaration after = has members and its own end.
function TCollector.OpensTypeBody(AIndex: Integer): Boolean;
begin
  var I := AIndex + 1;
  if IsWord(I, 'packed') then
    Inc(I);
  if not IsOneOf(I, ['class', 'object', 'interface', 'dispinterface']) then
    Exit(False);
  Inc(I);
  if IsWord(I, 'of') then
    Exit(False);
  if IsSymbol(I, '(') then
    I := Matching(I, Length(FTokens)) + 1;
  Result := not IsSymbol(I, ';');
end;

procedure TCollector.Pascal;
begin
  var HasSection := False;
  for var I := 0 to High(FTokens) do
    if IsWord(I, 'implementation') then
      HasSection := True;
  var InImplementation := not HasSection;
  var TypeDepth := 0;
  while not AtEnd do
  begin
    if IsWord(FPos, 'implementation') then
    begin
      InImplementation := True;
      TypeDepth := 0;
      Inc(FPos);
    end
    else if IsOneOf(FPos, ['initialization', 'finalization']) then
    begin
      FRoutines.Clear;
      FOpen.Clear;
      Inc(FPos);
      Statements(['end', 'finalization']);
    end
    else if IsOneOf(FPos, ['begin', 'asm']) then
    begin
      Statement;
      Rest;
      if FRoutines.Count > 0 then
        FRoutines.Delete(FRoutines.Count - 1);
      FOpen.Clear;
    end
    else if IsOneOf(FPos, ['const', 'resourcestring']) then
    begin
      Inc(FPos);
      ConstSection;
    end
    else if IsOneOf(FPos, ['procedure', 'function', 'constructor', 'destructor', 'operator']) then
      Header(InImplementation and (TypeDepth = 0))
    else
    begin
      if IsWord(FPos, 'record') or (IsSymbol(FPos, '=') and OpensTypeBody(FPos)) then
        Inc(TypeDepth)
      else if IsWord(FPos, 'end') and (TypeDepth > 0) then
        Dec(TypeDepth);
      Inc(FPos);
    end;
  end;
end;

/// The SQL properties of a text form: ...SQL.Strings and CommandText.
procedure TCollector.Form;
begin
  while not AtEnd do
  begin
    if Tok(FPos).Kind <> tkIdentifier then
    begin
      Inc(FPos);
      Continue;
    end;
    var Line := Tok(FPos).Line;
    var Chain := Tok(FPos).Text;
    Inc(FPos);
    while IsSymbol(FPos, '.') and (Tok(FPos + 1).Kind = tkIdentifier) do
    begin
      Chain := Chain + '.' + Tok(FPos + 1).Text;
      Inc(FPos, 2);
    end;
    if not IsSymbol(FPos, '=') then
      Continue;
    var List := Chain.ToUpper.EndsWith('SQL.STRINGS');
    if not List and not SameText(LastName(Chain), 'CommandText') then
      Continue;
    Inc(FPos);
    if List then
    begin
      if not IsSymbol(FPos, '(') then
        Continue;
      Inc(FPos);
      Chain := Copy(Chain, 1, Length(Chain) - Length('.Strings'));
    end;
    var Text := '';
    var Joined := True;
    while (Tok(FPos).Kind = tkString) or IsSymbol(FPos, '+') do
    begin
      if IsSymbol(FPos, '+') then
        Joined := True
      else
      begin
        if not Joined then
        begin
          if not List then
            Break;
          Text := Text + sLineBreak;
        end;
        Text := Text + Tok(FPos).Text;
        Joined := False;
      end;
      Inc(FPos);
    end;
    if Text <> '' then
      NewPiece(tgForm, Chain, Text, Line);
  end;
end;

procedure TCollector.Run(APieces: TList<TPiece>; AUses: TList<TUse>);
begin
  FUses := AUses;
  if SameText(ExtractFileExt(FFileName), '.dfm') then
    Form
  else
    Pascal;
  // texts with nothing literal in them say nothing
  for var Piece in FPieces do
    if Piece.Text.Replace(Hole, '').Trim <> '' then
      APieces.Add(Piece);
end;

procedure Collect(const AFileName: string; const ATokens: TArray<TToken>; APieces: TList<TPiece>;
  AUses: TList<TUse>);
begin
  var Collector := TCollector.Create(AFileName, ATokens);
  try
    Collector.Run(APieces, AUses);
  finally
    Collector.Free;
  end;
end;

end.
