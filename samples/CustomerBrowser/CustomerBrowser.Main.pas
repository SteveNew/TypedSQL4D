{*
 * CustomerBrowser.Main
 *
 * Copyright (c) 2026 Steffen Nyeland/FixedByCode
 * Licensed under the MIT License — see LICENSE in the repository root.
 *
 * TBrowserForm — the sample window, built in code so that it can be read top to bottom.
 *}

unit CustomerBrowser.Main;

interface

uses
  System.SysUtils, System.Classes, Vcl.Forms, Vcl.Controls, Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.Grids,
  Vcl.DBGrids, Vcl.Dialogs, System.UITypes, Data.DB, CustomerBrowser.Data;

type
  TBrowserForm = class(TForm)
  private
    FDriver: TComboBox;
    FServer, FDatabase, FName, FCity: TEdit;
    FPrevious, FNext: TButton;
    FPageLabel: TLabel;
    FSql: TMemo;
    FSource: TDataSource;
    FShop: TShopData;
    FData: TDataSet;
    FPage: Integer;
    function AddEdit(AParent: TWinControl; const ACaption: string; ALeft, ATop, AWidth: Integer): TEdit;
    function AddButton(AParent: TWinControl; const ACaption: string; ALeft, ATop: Integer;
      AClick: TNotifyEvent): TButton;
    procedure ConnectClick(Sender: TObject);
    procedure SearchClick(Sender: TObject);
    procedure PreviousClick(Sender: TObject);
    procedure NextClick(Sender: TObject);
    procedure Disconnect;
    procedure ShowPage;
  public
    destructor Destroy; override;
    procedure Build;
  end;

implementation

const
  PageSize = 5;

destructor TBrowserForm.Destroy;
begin
  Disconnect;
  inherited;
end;

function TBrowserForm.AddEdit(AParent: TWinControl; const ACaption: string;
  ALeft, ATop, AWidth: Integer): TEdit;
begin
  var Caption_ := TLabel.Create(Self);
  Caption_.Parent := AParent;
  Caption_.SetBounds(ALeft, ATop, AWidth, 16);
  Caption_.Caption := ACaption;
  Result := TEdit.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(ALeft, ATop + 18, AWidth, 24);
end;

function TBrowserForm.AddButton(AParent: TWinControl; const ACaption: string; ALeft, ATop: Integer;
  AClick: TNotifyEvent): TButton;
begin
  Result := TButton.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(ALeft, ATop, 110, 27);
  Result.Caption := ACaption;
  Result.OnClick := AClick;
end;

procedure TBrowserForm.Build;
begin
  Caption := 'TypedSQL4D - Customer browser';
  SetBounds(Left, Top, 760, 560);
  Position := poScreenCenter;

  var Header := TPanel.Create(Self);
  Header.Parent := Self;
  Header.Align := alTop;
  Header.Height := 120;
  Header.BevelOuter := bvNone;

  var Server, Database: string;
  DefaultSettings(Server, Database);
  FDriver := TComboBox.Create(Self);
  FDriver.Parent := Header;
  FDriver.Style := csDropDownList;
  FDriver.SetBounds(12, 26, 110, 24);
  FDriver.Items.CommaText := 'ADO,FireDAC';
  FDriver.ItemIndex := 0;
  FServer := AddEdit(Header, 'Server', 134, 8, 170);
  FServer.Text := Server;
  FDatabase := AddEdit(Header, 'Database', 316, 8, 170);
  FDatabase.Text := Database;
  AddButton(Header, 'Connect', 498, 25, ConnectClick);

  FName := AddEdit(Header, 'Name contains', 12, 62, 180);
  FCity := AddEdit(Header, 'City starts with', 204, 62, 180);
  AddButton(Header, 'Search', 396, 79, SearchClick).Default := True;
  FPrevious := AddButton(Header, '< Previous', 520, 79, PreviousClick);
  FNext := AddButton(Header, 'Next >', 634, 79, NextClick);
  FPageLabel := TLabel.Create(Self);
  FPageLabel.Parent := Header;
  FPageLabel.SetBounds(634, 30, 100, 16);

  FSql := TMemo.Create(Self);
  FSql.Parent := Self;
  FSql.Align := alBottom;
  FSql.Height := 170;
  FSql.ReadOnly := True;
  FSql.ScrollBars := ssBoth;
  FSql.WordWrap := False;
  FSql.Font.Name := 'Consolas';

  FSource := TDataSource.Create(Self);
  var Grid := TDBGrid.Create(Self);
  Grid.Parent := Self;
  Grid.Align := alClient;
  Grid.ReadOnly := True;
  Grid.DataSource := FSource;

  FPrevious.Enabled := False;
  FNext.Enabled := False;
end;

procedure TBrowserForm.Disconnect;
begin
  if FSource <> nil then
    FSource.DataSet := nil;
  FreeAndNil(FData);
  FreeAndNil(FShop);
end;

procedure TBrowserForm.ConnectClick(Sender: TObject);
begin
  Disconnect;
  FShop := TShopData.Create(TDriver(FDriver.ItemIndex), FServer.Text, FDatabase.Text);
  if MessageDlg('Create the sample tables Customer and Orders if they are missing?',
    mtConfirmation, [mbYes, mbNo], 0) = mrYes then
    FShop.Prepare;
  {$IFDEF DEBUG}
  FShop.Validate;   // a differing database is reported at connect, not in the middle of work
  {$ENDIF}
  FPage := 0;
  ShowPage;
end;

procedure TBrowserForm.SearchClick(Sender: TObject);
begin
  FPage := 0;
  ShowPage;
end;

procedure TBrowserForm.PreviousClick(Sender: TObject);
begin
  Dec(FPage);
  ShowPage;
end;

procedure TBrowserForm.NextClick(Sender: TObject);
begin
  Inc(FPage);
  ShowPage;
end;

procedure TBrowserForm.ShowPage;
begin
  if FShop = nil then
    raise Exception.Create('Connect first.');
  var Query := CustomerSearch(FName.Text, FCity.Text, FPage, PageSize);
  FSql.Lines.Text := FShop.Explain(Query);
  FSource.DataSet := nil;
  FreeAndNil(FData);
  FData := FShop.Page(Query);
  FSource.DataSet := FData;
  // ADO and FireDAC both report the rows of the page once it has been read to the end
  var Rows := 0;
  FData.DisableControls;
  try
    while not FData.Eof do
    begin
      Inc(Rows);
      FData.Next;
    end;
    FData.First;
  finally
    FData.EnableControls;
  end;
  FPageLabel.Caption := Format('Page %d', [FPage + 1]);
  FPrevious.Enabled := FPage > 0;
  FNext.Enabled := Rows = PageSize;
end;

end.
