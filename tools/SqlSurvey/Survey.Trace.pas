{*
 * Survey.Trace
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TFound, Trace — deciding how each piece of SQL reaches a query, also across units.
 *}

unit Survey.Trace;

interface

uses
  System.SysUtils, System.Generics.Collections, Survey.Collect, Survey.Sql;

type
  /// <summary>How SQL gets to a query; rcUnknown when the code does not show it.</summary>
  TReach = (rcDirect, rcAdded, rcForm, rcConstant, rcVariable, rcFunction, rcUnknown);

  /// <summary>One piece of SQL that was found.</summary>
  TFound = record
    /// <summary>The text and where it is written.</summary>
    Piece: TPiece;
    /// <summary>What kind of SQL it is.</summary>
    Kind: TSqlKind;
    /// <summary>How it reaches a query.</summary>
    Reach: TReach;
  end;

/// <summary>Follows the names given to queries back to the pieces they hold, and returns the
/// pieces that are SQL, in the order they were collected.</summary>
function Trace(APieces: TList<TPiece>; AUses: TList<TUse>): TArray<TFound>;

implementation

type
  /// Not reached, reached as part of a query, or reached as a query's whole text.
  TReached = (reNot, rePart, reWhole);

  /// How far something has been reached, and whether it went through Format on the way.
  TState = record
    Reached: TReached;
    Formatted: Boolean;
    /// Takes in another state; True when that added anything.
    function Add(const AOther: TState): Boolean;
  end;

  /// What one name holds in one place: its pieces, and the names it is filled from.
  TNamed = class
    Pieces, Flows: TList<Integer>;
    Done: TState;
    constructor Create;
    destructor Destroy; override;
  end;

  TTracer = class
  private
    FPieces: TList<TPiece>;
    FUses: TList<TUse>;
    FNamed: TObjectDictionary<string, TNamed>;
    /// the one file that declares a name for others to see, or empty when several do
    FDeclaredIn: TDictionary<string, string>;
    FPieceState, FUseState: TArray<TState>;
    FQueue: TQueue<Integer>;
    function Local(const AName, AFile, ARoutine: string; AResult: Boolean): string;
    function Global(const AName, AFile: string): string;
    function Named(const AKey: string): TNamed;
    procedure Declare(const AName, AFile: string);
    procedure Index;
    procedure Reach(AUse: Integer; const AState: TState);
    procedure Mark(ANamed: TNamed; const AState: TState);
    procedure Resolve(AUse: Integer);
  public
    constructor Create(APieces: TList<TPiece>; AUses: TList<TUse>);
    destructor Destroy; override;
    function Run: TArray<TFound>;
  end;

function TState.Add(const AOther: TState): Boolean;
begin
  Result := (AOther.Reached > Reached) or (AOther.Formatted and not Formatted);
  if AOther.Reached > Reached then
    Reached := AOther.Reached;
  Formatted := Formatted or AOther.Formatted;
end;

constructor TNamed.Create;
begin
  inherited;
  Pieces := TList<Integer>.Create;
  Flows := TList<Integer>.Create;
end;

destructor TNamed.Destroy;
begin
  Flows.Free;
  Pieces.Free;
  inherited;
end;

constructor TTracer.Create(APieces: TList<TPiece>; AUses: TList<TUse>);
begin
  inherited Create;
  FPieces := APieces;
  FUses := AUses;
  FNamed := TObjectDictionary<string, TNamed>.Create([doOwnsValues]);
  FDeclaredIn := TDictionary<string, string>.Create;
  FQueue := TQueue<Integer>.Create;
  SetLength(FPieceState, APieces.Count);
  SetLength(FUseState, AUses.Count);
  Index;
end;

destructor TTracer.Destroy;
begin
  FQueue.Free;
  FDeclaredIn.Free;
  FNamed.Free;
  inherited;
end;

function TTracer.Local(const AName, AFile, ARoutine: string; AResult: Boolean): string;
begin
  Result := ('L' + BoolToStr(AResult) + #2 + AName + #2 + AFile + #2 + ARoutine).ToUpper;
end;

function TTracer.Global(const AName, AFile: string): string;
begin
  Result := ('G' + #2 + AName + #2 + AFile).ToUpper;
end;

function TTracer.Named(const AKey: string): TNamed;
begin
  if not FNamed.TryGetValue(AKey, Result) then
  begin
    Result := TNamed.Create;
    FNamed.Add(AKey, Result);
  end;
end;

procedure TTracer.Declare(const AName, AFile: string);
begin
  var Existing: string;
  if not FDeclaredIn.TryGetValue(AName.ToUpper, Existing) then
    FDeclaredIn.Add(AName.ToUpper, AFile)
  else if not SameText(Existing, AFile) then
    FDeclaredIn[AName.ToUpper] := '';
end;

/// Files every piece and flow under the places it can be seen from.
procedure TTracer.Index;
begin
  for var I := 0 to FPieces.Count - 1 do
  begin
    var Piece := FPieces[I];
    if not (Piece.Target in [tgConstant, tgVariable, tgResult]) then
      Continue;
    var IsResult := Piece.Target = tgResult;
    if Piece.Routine <> '' then
      Named(Local(Piece.Name, Piece.FileName, Piece.Routine, IsResult)).Pieces.Add(I);
    if IsResult or (Piece.Routine = '') then
    begin
      Named(Global(Piece.Name, Piece.FileName)).Pieces.Add(I);
      Declare(Piece.Name, Piece.FileName);
    end;
  end;
  for var I := 0 to FUses.Count - 1 do
  begin
    var Item := FUses[I];
    if Item.Into = '' then
      Continue;
    if Item.Routine <> '' then
      Named(Local(Item.Into, Item.FileName, Item.Routine, Item.IntoResult)).Flows.Add(I);
    if Item.IntoResult or (Item.Routine = '') then
    begin
      Named(Global(Item.Into, Item.FileName)).Flows.Add(I);
      Declare(Item.Into, Item.FileName);
    end;
  end;
end;

procedure TTracer.Reach(AUse: Integer; const AState: TState);
begin
  var State := AState;
  State.Formatted := State.Formatted or FUses[AUse].Formatted;
  if FUseState[AUse].Add(State) then
    FQueue.Enqueue(AUse);
end;

/// A name was found to hold these pieces, and to be filled from these other names.
procedure TTracer.Mark(ANamed: TNamed; const AState: TState);
begin
  // a name used in many places is walked once
  if not ANamed.Done.Add(AState) then
    Exit;
  for var I in ANamed.Pieces do
    FPieceState[I].Add(AState);
  for var I in ANamed.Flows do
  begin
    var State := AState;
    if not FUses[I].Whole then
      State.Reached := rePart;
    Reach(I, State);
  end;
end;

/// Finds what a used name refers to: the routine's own variable or constant, else something visible
/// everywhere — preferably in the same file, and nothing when several other files declare it.
procedure TTracer.Resolve(AUse: Integer);
begin
  var Item := FUses[AUse];
  var Name := Item.Name;
  var OwnResult := SameText(Name, 'Result') and (Item.Routine <> '');
  if OwnResult then
    Name := Item.Routine;

  var Found: TNamed;
  if (Item.Routine <> '') and FNamed.TryGetValue(Local(Name, Item.FileName, Item.Routine, OwnResult), Found) then
    Mark(Found, FUseState[AUse])
  else if not OwnResult then
    if FNamed.TryGetValue(Global(Name, Item.FileName), Found) then
      Mark(Found, FUseState[AUse])
    else
    begin
      var Other: string;
      if FDeclaredIn.TryGetValue(Name.ToUpper, Other) and (Other <> '') and
        FNamed.TryGetValue(Global(Name, Other), Found) then
        Mark(Found, FUseState[AUse]);
    end;
end;

function TTracer.Run: TArray<TFound>;
begin
  // start from the names given to queries
  for var I := 0 to FUses.Count - 1 do
    if FUses[I].Into = '' then
    begin
      var State := Default(TState);
      State.Reached := rePart;
      if FUses[I].Whole then
        State.Reached := reWhole;
      Reach(I, State);
    end;
  while FQueue.Count > 0 do
    Resolve(FQueue.Dequeue);

  var List := TList<TFound>.Create;
  try
    for var I := 0 to FPieces.Count - 1 do
    begin
      var Found: TFound;
      Found.Piece := FPieces[I];
      if FPieceState[I].Formatted then
        Found.Piece.Text := FormatHoles(Found.Piece.Text);
      Found.Kind := SqlKind(Found.Piece.Text);
      var Wanted := True;
      case Found.Piece.Target of
        tgQueryText:
          Found.Reach := rcDirect;
        tgQueryAdd:
          Found.Reach := rcAdded;
        tgForm:
          Found.Reach := rcForm;
      else
        if FPieceState[I].Reached = reNot then
        begin
          Found.Reach := rcUnknown;
          Wanted := Found.Kind <> skNone;
        end
        else
        begin
          if Found.Piece.Target = tgConstant then
            Found.Reach := rcConstant
          else if Found.Piece.Target = tgVariable then
            Found.Reach := rcVariable
          else
            Found.Reach := rcFunction;
          // a value put into SQL is not SQL; a whole query text is, whatever it looks like
          Wanted := (Found.Kind <> skNone) or (FPieceState[I].Reached = reWhole);
        end;
      end;
      if Found.Kind = skNone then
        Found.Kind := skOtherStatement;
      if Wanted then
        List.Add(Found);
    end;
    Result := List.ToArray;
  finally
    List.Free;
  end;
end;

function Trace(APieces: TList<TPiece>; AUses: TList<TUse>): TArray<TFound>;
begin
  var Tracer := TTracer.Create(APieces, AUses);
  try
    Result := Tracer.Run;
  finally
    Tracer.Free;
  end;
end;

end.
