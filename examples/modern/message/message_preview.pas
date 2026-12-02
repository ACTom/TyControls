unit message_preview;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, tyControls.Form, tyControls.PageControl,
  tyControls.TabSheet, tyControls.Panel, tyControls.TyLabel, tyControls.Button,
  tyControls.CharImage, tyControls.Image, tyControls.Memo, tyControls.Icons.Lucide,
  message_data,
  tyControls.Controller;

type
  TMessagePreviewForm = class(TTyForm)
    PreviewTheme: TTyStyleController;
    WindowBar: TTyTitleBar;
    Footer: TTyPanel;
    FooterRule: TTyPanel;
    ToggleFavoriteButton: TTyButton;
    SaveButton: TTyButton;
    CloseButton: TTyButton;
    PreviewPages: TTyPageControl;
    PhotoPage: TTyTabSheet;
    PhotoImage: TTyImage;
    MissingPhoto: TTyLabel;
    PhotoDetail: TTyLabel;
    FilePage: TTyTabSheet;
    FileSummary: TTyPanel;
    FileIcon: TTyCharImage;
    FileName: TTyLabel;
    FileMeta: TTyLabel;
    FileIntro: TTyLabel;
    FileSteps: TTyLabel;
    FileNote: TTyLabel;
    TextPage: TTyTabSheet;
    TextSummary: TTyPanel;
    PreviewText: TTyMemo;
    LucideIcons: TTyLucideIconFont;
    procedure FormCreate(Sender: TObject);
  private
    procedure SetTitle(const ATitle: string);
  public
    procedure ShowFavorite(const AItem: TFavorite; APhoto: TPicture);
    procedure ShowPhoto(const ATitle, ADetail: string; APhoto: TPicture);
    procedure ShowText(const ATitle, AText: string);
    procedure AfterConstruction; override;
  end;

implementation

uses
  modern_design_theme;

{$R *.lfm}

procedure TMessagePreviewForm.FormCreate(Sender: TObject);
begin
  Controller := TyDefaultController;
  ApplyChromeTheme(TyDefaultController);
  PreviewPages.TabHeight := 0;
end;

procedure TMessagePreviewForm.SetTitle(const ATitle: string);
begin
  Caption := ATitle;
  WindowBar.Caption := ATitle;
end;

procedure TMessagePreviewForm.ShowFavorite(const AItem: TFavorite; APhoto: TPicture);
begin
  case AItem.Category of
    fcPhoto: ShowPhoto(AItem.Title, AItem.Source, APhoto);
    fcFile:
      begin
        SetTitle(AItem.Title);
        PreviewPages.ActivePage := FilePage;
        FileName.Caption := FileTitle;
        FileMeta.Caption := rsPDFInfo;
        FileIntro.Caption := WalkIntro;
        FileSteps.Caption := WalkSteps;
        FileNote.Caption := WalkNote;
        ClientHeight := WindowBar.Height + FileSummary.Height + Footer.Height;
      end;
    else ShowText(AItem.Title, AItem.Content);
  end;
  ToggleFavoriteButton.Visible := True;
  SaveButton.Visible := AItem.Category = fcFile;
  if AItem.Saved then ToggleFavoriteButton.Caption := rsUnsave
  else ToggleFavoriteButton.Caption := rsSaveFavorite;
end;

procedure TMessagePreviewForm.ShowPhoto(const ATitle, ADetail: string; APhoto: TPicture);
begin
  SetTitle(ATitle);
  PreviewPages.ActivePage := PhotoPage;
  PhotoImage.AccessibleName := ATitle;
  PhotoImage.Picture.Assign(APhoto);
  PhotoDetail.Caption := StringReplace(ADetail, '&', '&&', [rfReplaceAll]);
  MissingPhoto.Visible := not PhotoImage.HasGraphic;
  ToggleFavoriteButton.Visible := False;
  SaveButton.Visible := False;
end;

procedure TMessagePreviewForm.ShowText(const ATitle, AText: string);
begin
  SetTitle(ATitle);
  PreviewPages.ActivePage := TextPage;
  PreviewText.Text := AText;
  PreviewText.AccessibleName := ATitle;
  ToggleFavoriteButton.Visible := False;
  SaveButton.Visible := False;
  ClientHeight := WindowBar.Height + TextSummary.Height + Footer.Height;
end;

procedure TMessagePreviewForm.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

end.
