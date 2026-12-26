{ GeoViewPlus: main window.
  Shows long names, header data and icons of GEOS files from GeoWorks 1.x,
  GEOS 2.x (Ensemble, NewDeal, Breadbox) and FreeGEOS.

  Icon sources, in this order:
    applications: the icon stored in the application itself
    documents:    the document icon stored in the creating application
    then:         the token database (TOKEN.DB / TOKEN_DA.000)
    last:         a standard icon

  Idea: GeoView by Rainer Bettsteller (RABE-Soft, 2000).
  Möllerjaner (c) 2026 Johannes Möller }
// Gesamtablauf dieser Unit: Das Hauptfenster zeigt links die Eintraege eines
// Ordners und rechts die Details der Auswahl. OpenPath ist der zentrale
// Einstieg (Dialog, Pfadzeile, Drag&Drop, Startpfad), Refresh liest den
// Ordner neu ein, ein Timer loest die Icons danach in kleinen Paketen auf,
// damit das Fenster auch bei grossen Ordnern sofort bedienbar bleibt.
unit mainform;

{$mode objfpc}{$H+}

// Im Interface steht nur, was andere Units brauchen: das Hauptfenster
// selbst, die globale Fensterreferenz und der Startpfad von der
// Kommandozeile. Alles andere bleibt private im Fenster.
interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, ComCtrls, Menus, Dialogs, Graphics, LCLType,
  LCLIntf, geoscore, gvpimages, gvpcontext, gvpexport, gvpforms;

type
  // Ein Eintrag der Icon-Galerie rechts unten: die Moniker-Variante, ihr
  // fertig gerendertes Bitmap und das Rechteck, an dem sie gezeichnet wird.
  // Das Rechteck wird beim Layout berechnet und beim Klicken wieder benutzt.
  TGalleryItem = record
    Mon: TMoniker;
    Bmp: TBitmap;
    R: TRect;
  end;

  // Zustand des Fensters: FCtx kennt Installation, Token-Datenbank und den
  // App-Index. FEntries haelt alle Eintraege des aktuellen Ordners (Ordner,
  // Verknuepfungen, Dateien), FPending die davon noch ohne aufgeloestes
  // Icon. FCurrent ist die Auswahl, deren Details rechts stehen.
  TMainForm = class(TForm)
  private
    FCtx: TGeosContext;
    FFolder: string;
    FEntries: TEntryList;
    FPending: TList;
    FImages: TImageList;
    FOnlyGeos, FShowAdmin: TMenuItem;
    FPathEdit: TEdit;
    FList: TListView;
    FRight: TPanel;
    FStatus: TStatusBar;
    FTimer: TTimer;
    FCountGeos, FCountDirs: Integer;
    FStatusExtra: string;
    FSortCol: Integer;
    FSortRev: Boolean;
    FDirInfo: TDirInfo;
    FCurrent: TEntry;
    // Detailbereich rechts: grosses Icon mit Name und Icon-Herkunft oben,
    // darunter die Feldtabelle (selbst gezeichnet, damit leere Felder
    // verschwinden), Notizen und die Galerie aller Icon-Varianten.
    // Detailanzeige: ShowDetail fuellt Felder und Buttons je nach Eintragsart
    // (Ordner, Verknuepfung, GEOS-Datei, DOS-Datei), die Paint-Methoden
    // zeichnen Icon, Feldtabelle und Galerie aus diesem vorbereiteten Zustand.
    // detail pane
    FIconBox: TPaintBox;
    FIconPanel: TPanel;
    FBigBmp: TBitmap;
    FNameLabel, FSrcLabel: TLabel;
    FButtons: TPanel;
    FHead: TPanel;
    FIconH: Integer;
    FFieldsBox: TPaintBox;
    FFieldVals: array of string;
    FNotesLabel: TLabel;
    FNotes: TMemo;
    FLabelW: Integer;
    FGalleryScroll: TScrollBox;
    FGalleryBox: TPaintBox;
    FGallery: array of TGalleryItem;
    FSelMoniker: TMoniker;
    FBtnTok, FBtnCreator, FBtnApp: string;
    // Die privaten Methoden gliedern sich in Aufbau (Menue, Oberflaeche,
    // Detailbereich), Menue-Aktionen, Listenpflege und Detailanzeige.
    // So bleibt jede Methode fuer einen klaren Schritt zustaendig.
    procedure BuildMenu;
    procedure BuildUI;
    procedure BuildDetail(AParent: TWinControl);
    function AddMenu(AParent: TMenuItem; const ACaption: string; Handler: TNotifyEvent;
      AShortcut: TShortCut = 0): TMenuItem;
    procedure MenuSep(AParent: TMenuItem);
    // Menue-Aktionen sind bewusst duenne Huellen: Sie zeigen nur einen Dialog
    // oder schalten einen Zustand um und rufen dann OpenPath bzw. Refresh.
    // menu actions
    procedure DoOpenFolder(Sender: TObject);
    procedure DoOpenFile(Sender: TObject);
    procedure DoTokenDB(Sender: TObject);
    procedure DoExportCsv(Sender: TObject);
    procedure DoExportHtml(Sender: TObject);
    procedure DoQuit(Sender: TObject);
    procedure DoToggle(Sender: TObject);
    procedure DoRefresh(Sender: TObject);
    procedure DoSearch(Sender: TObject);
    procedure DoShowTokenDB(Sender: TObject);
    procedure DoExportTokenDB(Sender: TObject);
    procedure DoRegister(Sender: TObject);
    procedure DoUnregister(Sender: TObject);
    procedure DoAbout(Sender: TObject);
    procedure DoUp(Sender: TObject);
    procedure PathKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    // Listen-Ereignisse und die Icon-Aufloesung: Auswahl meldet sich hier,
    // der Timer arbeitet FPending ab, ResolveEntry entscheidet je Eintrag,
    // woher sein Icon kommt (App selbst, Ersteller-App, Token-DB, Standard).
    // list
    procedure ListSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure ListDbl(Sender: TObject);
    procedure ListKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ListColumnClick(Sender: TObject; Column: TListColumn);
    procedure FormDrop(Sender: TObject; const FileNames: array of string);
    procedure FormShowFirst(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure TimerTick(Sender: TObject);
    procedure IndexDone(Sender: TObject);
    procedure LoadIconsBatch(N: Integer);
    procedure ResolveEntry(E: TEntry);
    procedure EnsureIcons;
    procedure ClearList;
    procedure FillListView(Select: TEntry);
    procedure UpdateStatus;
    procedure ExportList(const Kind: string);
    function CurrentFolder: string;
    procedure JumpTo(const APath: string);
    // detail
    procedure ShowDetail;
    procedure ProgramDetails(E: TEntry; const H: TGeosHeader);
    procedure AddButton(const ACaption: string; AAction: Integer);
    procedure ButtonClick(Sender: TObject);
    procedure ButtonAction(Data: PtrInt);
    function FolderInfo(const APath: string; DN: TDirName): string;
    procedure IconPaint(Sender: TObject);
    procedure FieldsPaint(Sender: TObject);
    procedure LayoutFields;
    procedure LayoutHead;
    procedure FillGallery(AOwnerSet: TIconSet; Selected: TMoniker);
    procedure ClearGallery;
    procedure LayoutGallery;
    procedure GalleryPaint(Sender: TObject);
    procedure GalleryClick(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure GalleryResize(Sender: TObject);
    procedure RightResize(Sender: TObject);
    procedure DoSaveIcon(Sender: TObject);
  // Von aussen aufrufbar sind nur Erzeugen/Zerstoeren sowie OpenPath,
  // Refresh und OpenSearch, z. B. fuer Startpfad und Suchfenster-Ruecksprung.
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure OpenPath(const APath: string; const Select: string = '');
    procedure Refresh(const Select: string = '');
    procedure OpenSearch(const Q: TSearchQuery);
  end;

var
  MainWin: TMainForm;
  StartPath: string;

// Ab hier die Umsetzung. LazUTF8/LazFileUtils werden gebraucht, weil
// GEOS-Langnamen und Pfade UTF-8 sein koennen, DOS-Namen aber nicht.
implementation

uses
  LazUTF8, LazFileUtils, Math;

const
  // Die 17 Detailfelder in fester Reihenfolge. Die F_-Konstanten darunter
  // sind die Indizes in FFieldVals, damit ShowDetail Felder mit Namen statt
  // mit nackten Zahlen fuellt und nichts verrutscht, wenn sich etwas aendert.
  // Leere Werte werden beim Zeichnen uebersprungen, nicht als Luecke gezeigt.
  FIELD_NAMES: array[0..16] of string = ('Pfad', 'DOS-Name', 'Datei-Typ', 'GEOS-Version', 'Token', 'Ersteller',
    'Release', 'Protokoll', 'Größe', 'Erstellt', 'Letzte Änderung', 'Copyright', 'Interner Name', 'Eigenschaften',
    'Bibliotheken', 'Dokumentarten', 'Erzeugt von');
  F_PFAD = 0; F_DOS = 1; F_TYP = 2; F_VER = 3; F_TOKEN = 4; F_CREATOR = 5; F_RELEASE = 6; F_PROTO = 7;
  F_SIZE = 8; F_CREATED = 9; F_MTIME = 10; F_COPY = 11; F_INTERN = 12; F_ATTR = 13; F_LIBS = 14; F_DOCS = 15;
  F_BY = 16;
  ICON_BG = $C0C0C0;

  // Aktionsnummern der Detail-Buttons. Sie stehen im Tag des Buttons und
  // werden erst nach dem Klick ausgewertet (siehe ButtonClick), weil die
  // Aktion den Detailbereich neu aufbauen und den Button freigeben kann.
  ACT_SEARCH_DOCS = 1;
  ACT_GOTO_APP = 2;
  ACT_SIMILAR = 3;

// Aenderungszeit einer Datei; False heisst: nicht ermittelbar. Dann bleibt
// die Spalte leer, statt ein erfundenes Datum zu zeigen.
function FileMTime(const APath: string; out T: TDateTime): Boolean;
var
  age: LongInt;
begin
  age := FileAge(APath);
  Result := age <> -1;
  if Result then T := FileDateToDateTime(age) else T := 0;
end;

// Ordner haben keine Dateigroesse, aber eine Aenderungszeit. Sie wird ueber
// die Suche nach dem Ordner selbst geholt und gleich als Text geliefert.
function DirMTime(const APath: string): string;
var
  sr: TSearchRec;
begin
  Result := '';
  if FindFirst(ExcludeTrailingPathDelimiter(APath), faAnyFile or faDirectory, sr) = 0 then
  begin
    Result := FmtMTime(FileDateToDateTime(sr.Time));
    FindClose(sr);
  end;
end;

{ ---------------------------------------------------------------------------
  construction }

// Aufbau in fester Reihenfolge: erst Kontext und Listen anlegen, dann
// Menue und Oberflaeche bauen, dann Ereignisse verdrahten. Der Timer mit
// 15 ms Takt loest spaeter Icons paketweise auf und meldet den Fortschritt
// des App-Index, ohne die Oberflaeche zu blockieren. Ein Startpfad landet
// nur im Pfadfeld; geoeffnet wird er erst beim ersten Anzeigen.
constructor TMainForm.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner, 1);
  Caption := APP_NAME + ' ' + APP_VERSION;
  Width := 1180;
  Height := 720;
  Constraints.MinWidth := 900;
  Constraints.MinHeight := 520;
  Position := poScreenCenter;
  FCtx := TGeosContext.Create;
  FEntries := TEntryList.Create(True);
  FPending := TList.Create;
  FSortCol := -1;
  FIconH := 88;
  SetLength(FFieldVals, Length(FIELD_NAMES));
  BuildMenu;
  BuildUI;
  AllowDropFiles := True;
  OnDropFiles := @FormDrop;
  OnCloseQuery := @FormCloseQuery;
  OnShow := @FormShowFirst;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 15;
  FTimer.OnTimer := @TimerTick;
  if StartPath <> '' then FPathEdit.Text := StartPath;
end;

// Abbau in umgekehrter Reihenfolge und defensiv: erst ausstehende
// Async-Aufrufe und den Index-Thread stoppen, Timer aus, dann Galerie-
// Bitmaps, Eintraege und Kontext freigeben. So greift kein spaeter
// ausgeloestes Ereignis mehr auf bereits freigegebene Objekte zu.
destructor TMainForm.Destroy;
begin
  Application.RemoveAsyncCalls(Self);
  FCtx.StopIndex;
  FTimer.Enabled := False;
  ClearGallery;
  FBigBmp.Free;
  FPending.Free;
  FEntries.Free;
  FDirInfo.Free;
  FCtx.Free;
  inherited Destroy;
end;

// Beim Schliessen den Timer sofort stoppen, damit er waehrend des Abbaus
// keine Icons mehr aufloest; geschlossen werden darf immer.
procedure TMainForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  FTimer.Enabled := False;
  CanClose := True;
end;

// Kleine Fabrik fuer Menuepunkte: erzeugt den Punkt, setzt Beschriftung,
// Klickziel und Tastaturkuerzel und haengt ihn ans Elternmenue. Das haelt
// BuildMenu als reine, gut lesbare Aufzaehlung der Menue-Struktur.
function TMainForm.AddMenu(AParent: TMenuItem; const ACaption: string; Handler: TNotifyEvent;
  AShortcut: TShortCut): TMenuItem;
begin
  Result := TMenuItem.Create(Self);
  Result.Caption := ACaption;
  Result.OnClick := Handler;
  Result.ShortCut := AShortcut;
  AParent.Add(Result);
end;

procedure TMainForm.MenuSep(AParent: TMenuItem);
begin
  AddMenu(AParent, '-', nil);
end;

// Menues: Datei (Oeffnen, Token-DB, Export, Beenden), Ansicht (Filter und
// Aktualisieren), Extras (Suche, Token-DB ansehen/exportieren, unter
// Windows der Explorer-Eintrag) und Hilfe. Die beiden Ansicht-Schalter
// werden in Feldern gemerkt, weil Refresh ihren Zustand abfragt.
procedure TMainForm.BuildMenu;
var
  mm: TMainMenu;
  f, v, x, h: TMenuItem;
begin
  mm := TMainMenu.Create(Self);
  Menu := mm;
  f := AddMenu(mm.Items, '&Datei', nil);
  AddMenu(f, 'Ordner öffnen …', @DoOpenFolder, ShortCut(VK_O, [ssCtrl]));
  AddMenu(f, 'Datei öffnen …', @DoOpenFile);
  MenuSep(f);
  AddMenu(f, 'Token-Datenbank wählen …', @DoTokenDB);
  MenuSep(f);
  AddMenu(f, 'Ordnerliste als CSV exportieren …', @DoExportCsv);
  AddMenu(f, 'Ordnerliste als HTML exportieren …', @DoExportHtml);
  MenuSep(f);
  AddMenu(f, 'Beenden', @DoQuit);
  v := AddMenu(mm.Items, '&Ansicht', nil);
  FOnlyGeos := AddMenu(v, 'Nur GEOS-Dateien anzeigen', @DoToggle);
  FOnlyGeos.Checked := True;
  FShowAdmin := AddMenu(v, 'Verwaltungsdateien (@DIRNAME, @DIRECTO) anzeigen', @DoToggle);
  AddMenu(v, 'Aktualisieren', @DoRefresh, ShortCut(VK_F5, []));
  x := AddMenu(mm.Items, '&Extras', nil);
  AddMenu(x, 'Suchen …', @DoSearch, ShortCut(VK_F, [ssCtrl]));
  AddMenu(x, 'Token-Datenbank durchsehen …', @DoShowTokenDB);
  AddMenu(x, 'Alle Icons der Token-Datenbank exportieren …', @DoExportTokenDB);
  {$ifdef windows}
  MenuSep(x);
  AddMenu(x, '„Mit GeoViewPlus öffnen“ im Explorer eintragen', @DoRegister);
  AddMenu(x, '„Mit GeoViewPlus öffnen“ aus dem Explorer entfernen', @DoUnregister);
  {$endif}
  h := AddMenu(mm.Items, '&Hilfe', nil);
  AddMenu(h, 'Über ' + APP_NAME + ' …', @DoAbout);
end;

// Oberflaeche ohne Formulardatei, alles im Code: oben die Leiste mit
// Buttons und Pfadzeile, unten die Statuszeile, rechts der Detailbereich,
// links die Dateiliste. Die Reihenfolge des Erzeugens ist wichtig, weil
// sich alRight/alClient-Elemente in Erzeugungsreihenfolge anordnen.
procedure TMainForm.BuildUI;
var
  pnl: TPanel;
  b: TButton;
  sp: TSplitter;

  function Col(const Cap: string; W: Integer; Right: Boolean = False): TListColumn;
  begin
    Result := FList.Columns.Add;
    Result.Caption := Cap;
    Result.Width := W;
    if Right then Result.Alignment := taRightJustify;
  end;

begin
  pnl := TPanel.Create(Self);
  pnl.Parent := Self;
  pnl.Align := alTop;
  pnl.BevelOuter := bvNone;
  pnl.Height := 38;

  b := TButton.Create(Self);
  b.Parent := pnl;
  b.Caption := 'Ordner öffnen …';
  b.AutoSize := True;
  b.Align := alLeft;
  b.BorderSpacing.Around := 6;
  b.OnClick := @DoOpenFolder;
  b := TButton.Create(Self);
  b.Parent := pnl;
  b.Caption := '▲ übergeordnet';
  b.AutoSize := True;
  b.Align := alLeft;
  b.Left := 200;
  b.BorderSpacing.Around := 6;
  b.OnClick := @DoUp;
  b := TButton.Create(Self);
  b.Parent := pnl;
  b.Caption := 'Suchen …';
  b.AutoSize := True;
  b.Align := alRight;
  b.BorderSpacing.Around := 6;
  b.OnClick := @DoSearch;
  FPathEdit := TEdit.Create(Self);
  FPathEdit.Parent := pnl;
  FPathEdit.Align := alClient;
  FPathEdit.BorderSpacing.Around := 6;
  FPathEdit.BorderSpacing.Top := 8;
  FPathEdit.OnKeyDown := @PathKey;

  // Statuszeile vor dem Detailbereich anlegen, damit sie die volle Breite
  // unten bekommt. Danach rechts der Detailbereich, dann der Splitter,
  // zuletzt die Liste als alClient, die den restlichen Platz fuellt.
  FStatus := TStatusBar.Create(Self);
  FStatus.Parent := Self;
  FStatus.SimplePanel := True;
  FStatus.SimpleText := 'Bitte einen Ordner öffnen.';

  FRight := TPanel.Create(Self);
  FRight.Parent := Self;
  FRight.Align := alRight;
  FRight.Width := 480;
  FRight.BevelOuter := bvNone;
  FRight.BorderSpacing.Right := 8;
  FRight.BorderSpacing.Bottom := 4;
  BuildDetail(FRight);

  sp := TSplitter.Create(Self);
  sp.Parent := Self;
  sp.Align := alRight;
  sp.Width := 8;
  sp.ResizeAnchor := akRight;

  // Die Bildliste haelt die kleinen Listen-Icons in fester Zellgroesse.
  // Die Spalten zeigen Langname, Typ, DOS-Name, Token, Ersteller, Groesse
  // und Aenderungszeit; Groesse rechtsbuendig, wie man Zahlen liest.
  FImages := NewCellImageList(Self);
  FList := TListView.Create(Self);
  FList.Parent := Self;
  FList.Align := alClient;
  FList.BorderSpacing.Left := 8;
  FList.BorderSpacing.Bottom := 4;
  FList.ViewStyle := vsReport;
  FList.ReadOnly := True;
  FList.RowSelect := True;
  FList.HideSelection := False;
  FList.SmallImages := FImages;
  Col('GEOS-Name', 300);
  Col('Typ', 150);
  Col('DOS-Name', 110);
  Col('Token', 80);
  Col('Ersteller', 80);
  Col('Größe', 90, True);
  Col('Geändert', 115);
  FList.OnSelectItem := @ListSelect;
  FList.OnDblClick := @ListDbl;
  FList.OnKeyDown := @ListKey;
  FList.OnColumnClick := @ListColumnClick;
  ActiveControl := FList;
end;

// Detailbereich von oben nach unten: Kopf mit grossem Icon, Name,
// Icon-Herkunft und Aktions-Buttons, dann Feldtabelle, Notizen und
// Galerie. Die Top-Werte legen nur die Stapelreihenfolge der alTop-
// Elemente fest; die echten Hoehen berechnen LayoutHead/LayoutFields.
procedure TMainForm.BuildDetail(AParent: TWinControl);
var
  head, hd, bar: TPanel;
  lab: TLabel;
  b: TButton;
begin
  head := TPanel.Create(Self);
  FHead := head;
  head.Parent := AParent;
  head.Align := alTop;
  head.BevelOuter := bvNone;
  head.Height := 96;
  head.BorderSpacing.Top := 4;
  head.BorderSpacing.Bottom := 8;
  head.BorderSpacing.Left := 10;

  FIconPanel := TPanel.Create(Self);
  FIconPanel.Parent := head;
  FIconPanel.Align := alLeft;
  FIconPanel.BevelOuter := bvLowered;
  FIconPanel.Color := ICON_BG;
  FIconPanel.Width := 140;
  FIconPanel.Height := 88;
  FIconBox := TPaintBox.Create(Self);
  FIconBox.Parent := FIconPanel;
  FIconBox.Align := alClient;
  FIconBox.OnPaint := @IconPaint;

  hd := TPanel.Create(Self);
  hd.Parent := head;
  hd.Align := alClient;
  hd.BevelOuter := bvNone;
  hd.BorderSpacing.Left := 10;

  FNameLabel := TLabel.Create(Self);
  FNameLabel.Parent := hd;
  FNameLabel.Align := alTop;
  FNameLabel.WordWrap := True;
  FNameLabel.AutoSize := False;
  FNameLabel.Font.Size := 13;
  FNameLabel.Font.Style := [fsBold];
  FNameLabel.Caption := ' ';

  FSrcLabel := TLabel.Create(Self);
  FSrcLabel.Parent := hd;
  FSrcLabel.Align := alTop;
  FSrcLabel.Top := 100;
  FSrcLabel.WordWrap := True;
  FSrcLabel.AutoSize := False;
  FSrcLabel.BorderSpacing.Top := 4;
  FSrcLabel.Caption := ' ';

  FButtons := TPanel.Create(Self);
  FButtons.Parent := hd;
  FButtons.Align := alTop;
  FButtons.Top := 200;
  FButtons.BevelOuter := bvNone;
  FButtons.Height := 30;
  FButtons.BorderSpacing.Top := 6;

  // Feldtabelle und Galerie sind PaintBoxen statt vieler Labels: Nur so
  // lassen sich leere Felder auslassen, Werte umbrechen und die Galerie
  // als Raster mit Auswahlrahmen zeichnen. Notizen bleiben ein Memo,
  // damit man sie markieren und kopieren kann, aber schreibgeschuetzt.
  FFieldsBox := TPaintBox.Create(Self);
  FFieldsBox.Parent := AParent;
  FFieldsBox.Align := alTop;
  FFieldsBox.Top := 300;
  FFieldsBox.Height := 10;
  FFieldsBox.BorderSpacing.Left := 10;
  FFieldsBox.OnPaint := @FieldsPaint;

  FNotesLabel := TLabel.Create(Self);
  FNotesLabel.Parent := AParent;
  FNotesLabel.Align := alTop;
  FNotesLabel.Top := 400;
  FNotesLabel.Caption := 'Datei-Notizen:';
  FNotesLabel.Font.Color := $555555;
  FNotesLabel.BorderSpacing.Top := 8;
  FNotesLabel.BorderSpacing.Left := 10;

  FNotes := TMemo.Create(Self);
  FNotes.Parent := AParent;
  FNotes.Align := alTop;
  FNotes.Top := 500;
  FNotes.Height := 76;
  FNotes.ReadOnly := True;
  FNotes.WordWrap := True;
  FNotes.ScrollBars := ssVertical;
  FNotes.Color := $ECECEC;
  FNotes.BorderSpacing.Left := 10;

  bar := TPanel.Create(Self);
  bar.Parent := AParent;
  bar.Align := alTop;
  bar.Top := 600;
  bar.BevelOuter := bvNone;
  bar.Height := 34;
  bar.BorderSpacing.Left := 10;
  bar.BorderSpacing.Top := 4;
  lab := TLabel.Create(Self);
  lab.Parent := bar;
  lab.Caption := 'Icon-Varianten:';
  lab.Font.Color := $555555;
  lab.Align := alLeft;
  lab.Layout := tlCenter;
  b := TButton.Create(Self);
  b.Parent := bar;
  b.Caption := 'Icon speichern als …';
  b.AutoSize := True;
  b.Align := alRight;
  b.BorderSpacing.Around := 2;
  b.OnClick := @DoSaveIcon;

  FGalleryScroll := TScrollBox.Create(Self);
  FGalleryScroll.Parent := AParent;
  FGalleryScroll.Align := alClient;
  FGalleryScroll.Color := ICON_BG;
  FGalleryScroll.BorderSpacing.Left := 10;
  FGalleryScroll.HorzScrollBar.Visible := False;
  FGalleryScroll.VertScrollBar.Tracking := True;
  FGalleryScroll.OnResize := @GalleryResize;
  FGalleryBox := TPaintBox.Create(Self);
  FGalleryBox.Parent := FGalleryScroll;
  FGalleryBox.SetBounds(0, 0, 200, 150);
  FGalleryBox.OnPaint := @GalleryPaint;
  FGalleryBox.OnMouseDown := @GalleryClick;

  AParent.OnResize := @RightResize;
end;

// Erstes Anzeigen: erst jetzt ist die echte Fensterbreite bekannt, also
// Detailbereich auf 42 Prozent setzen und einen Startpfad oeffnen.
// OnShow wird geloescht, damit das nur ein einziges Mal passiert.
procedure TMainForm.FormShowFirst(Sender: TObject);
var
  s: string;
begin
  OnShow := nil;
  FRight.Width := Round(ClientWidth * 0.42);
  s := FPathEdit.Text;
  if s <> '' then OpenPath(s);
end;

{ ---------------------------------------------------------------------------
  navigation }

// Navigation: Ordner- und Datei-Dialog starten im aktuellen Ordner und
// geben das Ergebnis nur an OpenPath weiter. Auch eine einzelne Datei
// ist erlaubt; OpenPath oeffnet dann ihren Ordner und waehlt sie aus.
procedure TMainForm.DoOpenFolder(Sender: TObject);
var
  d: TSelectDirectoryDialog;
begin
  d := TSelectDirectoryDialog.Create(Self);
  try
    d.Title := 'GEOS-Ordner öffnen';
    if FFolder <> '' then d.InitialDir := FFolder;
    if d.Execute then OpenPath(d.FileName);
  finally
    d.Free;
  end;
end;

// Der Datei-Filter nennt die typischen GEOS-Endungen, laesst aber alle
// Dateien zu, weil GEOS-Dateien auch andere Endungen haben koennen.
procedure TMainForm.DoOpenFile(Sender: TObject);
var
  d: TOpenDialog;
begin
  d := TOpenDialog.Create(Self);
  try
    d.Title := 'GEOS-Datei öffnen';
    if FFolder <> '' then d.InitialDir := FFolder;
    d.Filter := 'GEOS-Dateien|*.GEO;*.geo;*.000;*.001;*.002;*.DB;*.db;*.VM;*.vm|Alle Dateien|*';
    if d.Execute then OpenPath(d.FileName);
  finally
    d.Free;
  end;
end;

// Token-Datenbank von Hand waehlen, z. B. wenn keine Installation erkannt
// wurde. Vorher die Liste leeren, weil Icons aus der alten Datenbank
// sonst stehen blieben; danach Refresh, damit alles neu aufgeloest wird.
// Eine unlesbare Datei wird gemeldet statt still ignoriert.
procedure TMainForm.DoTokenDB(Sender: TObject);
var
  d: TOpenDialog;
begin
  d := TOpenDialog.Create(Self);
  try
    d.Title := 'Token-Datenbank wählen';
    d.Filter := 'Token-Datenbank|TOKEN.DB;TOKEN_DA.000;token.db;token_da.000;*.DB;*.db;*.000|Alle Dateien|*';
    if d.Execute then
    begin
      ClearList;
      FCtx.LoadTokenDB(d.FileName);
      if FCtx.TokenDB = nil then
        MessageDlg(APP_NAME, 'Diese Datei ist keine lesbare Token-Datenbank.', mtError, [mbOK], 0);
      Refresh;
    end;
  finally
    d.Free;
  end;
end;

// Eine Ebene hoeher. Der bisherige Ordner wird als Auswahl mitgegeben,
// damit man nach dem Hochgehen sieht, wo man herkam. Am Wurzelordner
// passiert nichts, statt einen ungueltigen Pfad zu oeffnen.
procedure TMainForm.DoUp(Sender: TObject);
var
  par: string;
begin
  if FFolder = '' then Exit;
  par := ExcludeTrailingPathDelimiter(ExtractFileDir(ExcludeTrailingPathDelimiter(FFolder)));
  if (par <> '') and (par <> FFolder) then OpenPath(par, FFolder);
end;

procedure TMainForm.PathKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    Key := 0;
    OpenPath(FPathEdit.Text);
  end;
end;

// Doppelklick (und Eingabetaste) oeffnet Ordner und Verknuepfungsziele.
// Liegt das Ziel ausserhalb der Installation, etwa auf einem Emulator-
// Laufwerk, gibt es eine Erklaerung statt eines stillen Nichtstuns.
// Dateien werden hier nicht gestartet, das Programm ist ein Betrachter.
procedure TMainForm.ListDbl(Sender: TObject);
var
  e: TEntry;
  target: string;
begin
  if FList.Selected = nil then Exit;
  e := TEntry(FList.Selected.Data);
  if e.IsDir then OpenPath(e.Path)
  // Verknuepfung: Werte kommen aus dem Link-Datensatz, nicht aus einer
  // Datei. Das Ziel wird in den Notizen erklaert, samt lokalem Pfad,
  // wenn es innerhalb der Installation liegt.
  else if e.HasLink then
  begin
    target := FCtx.LinkTarget(e.Link);
    if target <> '' then OpenPath(target)
    else
      MessageDlg(APP_NAME, 'Das Ziel „' + e.Link.TargetText + '“ liegt außerhalb der Installation ' +
        '(z. B. ein Laufwerk im Emulator) und kann hier nicht geöffnet werden.', mtInformation, [mbOK], 0);
  end;
end;

procedure TMainForm.ListKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    Key := 0;
    ListDbl(nil);
  end
  else if Key = VK_BACK then
  begin
    Key := 0;
    DoUp(nil);
  end;
end;

// Drag&Drop: Nur der erste abgelegte Pfad wird geoeffnet, Ordner wie
// Datei; der Rest wird bewusst ignoriert, statt Fenster zu stapeln.
procedure TMainForm.FormDrop(Sender: TObject; const FileNames: array of string);
begin
  if Length(FileNames) > 0 then OpenPath(FileNames[0]);
end;

procedure TMainForm.JumpTo(const APath: string);
begin
  OpenPath(APath);
  BringToFront;
end;

function TMainForm.CurrentFolder: string;
begin
  Result := FFolder;
end;

// Zentraler Einstieg fuer jeden Pfadwechsel. Schritte: Anfuehrungszeichen
// aus eingefuegten Pfaden entfernen, relativ in absolut wandeln, bei einer
// Datei deren Ordner oeffnen und die Datei auswaehlen, fehlende Ordner
// melden. Dann alte Liste leeren, Ordner merken, Installation erkennen
// und den App-Index im Hintergrund starten, waehrend Refresh schon zeigt.
procedure TMainForm.OpenPath(const APath: string; const Select: string);
var
  p, sel: string;
begin
  p := Trim(APath);
  if (Length(p) >= 2) and (p[1] = '"') and (p[Length(p)] = '"') then p := Copy(p, 2, Length(p) - 2);
  if p = '' then Exit;
  p := ExpandFileName(p);
  sel := Select;
  if FileExists(p) and not DirectoryExists(p) then
  begin
    sel := p;
    p := ExtractFileDir(p);
  end;
  if not DirectoryExists(p) then
  begin
    MessageDlg(APP_NAME, 'Ordner nicht gefunden:' + LineEnding + p, mtError, [mbOK], 0);
    Exit;
  end;
  if (Length(p) > 3) then p := ExcludeTrailingPathDelimiter(p);
  ClearList;
  FFolder := p;
  FPathEdit.Text := p;
  if FCtx.OpenFor(p) then
  begin
    FCtx.StartIndex(p, @IndexDone);
    FStatusExtra := 'Suche Apps … 0 gefunden';
  end;
  Refresh(sel);
end;

// Der App-Index ist fertig: Dokumente, deren Icon bisher nur aus der
// Token-DB oder als Standard kam, werden erneut in die Warteschlange
// gestellt, weil jetzt die erstellende App gefunden sein kann. Icons aus
// der Datei selbst bleiben, sie sind schon die beste Quelle.
procedure TMainForm.IndexDone(Sender: TObject);
var
  e: TEntry;
begin
  FStatusExtra := '';
  // documents may now get their icon from the creating app
  for e in FEntries do
    if (not e.IsDir) and e.HasHeader and (e.Source <> 'aus der App selbst') and
      (e.Source <> 'aus der Datei selbst') then
    begin
      e.Resolved := False;
      if FPending.IndexOf(e) < 0 then FPending.Add(e);
    end;
  UpdateStatus;
  FTimer.Enabled := True;
end;

{ ---------------------------------------------------------------------------
  listing }

// Alles zum alten Ordner verwerfen: Auswahl, Listenzeilen, Bildliste,
// Warteschlange, Galerie und die Eintraege selbst (die Liste besitzt sie
// und gibt sie frei). Wichtig vor jedem Neuaufbau, damit keine Zeile auf
// einen bereits freigegebenen Eintrag zeigt.
procedure TMainForm.ClearList;
begin
  FCurrent := nil;
  FList.Items.Clear;
  FImages.Clear;
  FPending.Clear;
  ClearGallery;
  FEntries.Clear;
end;

function CompareLowerStr(List: TStringList; I1, I2: Integer): Integer;
begin
  Result := CompareStr(UTF8LowerCase(List[I1]), UTF8LowerCase(List[I2]));
end;

// Ordner neu einlesen, in drei Gruppen: Unterordner, Verknuepfungen aus
// der @DIRNAME.000 dieses Ordners und Dateien. Jeder Eintrag bekommt
// gleich seine Spaltentexte und kommt in die Icon-Warteschlange, damit
// die Liste sofort steht und Icons danach eintreffen. Die Auswahl wird
// nach Pfad wiederhergestellt, sonst der erste Eintrag gewaehlt.
procedure TMainForm.Refresh(const Select: string);
var
  sr: TSearchRec;
  dirs, files, allNames: TStringList;
  i, k: Integer;
  n, p, tok: string;
  e, target: TEntry;
  dn, cur: TDirName;
  h: TGeosHeader;
  names: array of string;
  mp: TNamedPositions;
  t: TDateTime;
begin
  if FFolder = '' then Exit;
  ClearList;
  FreeAndNil(FDirInfo);
  dirs := TStringList.Create;
  files := TStringList.Create;
  allNames := TStringList.Create;
  try
    if FindFirst(IncludeTrailingPathDelimiter(FFolder) + '*', faAnyFile or faDirectory, sr) = 0 then
    begin
      repeat
        if (sr.Name = '.') or (sr.Name = '..') then Continue;
        if sr.Attr and faDirectory <> 0 then dirs.Add(sr.Name) else files.Add(sr.Name);
      until FindNext(sr) <> 0;
      FindClose(sr);
    end;
    dirs.CustomSort(@CompareLowerStr);
    files.CustomSort(@CompareLowerStr);
    FCountGeos := 0;
    FCountDirs := dirs.Count;
    // Ordner zuerst: Langname und Token stehen in der @DIRNAME.000 des
    // Unterordners selbst. Erkannte GEOS-Installationen werden als solche
    // beschriftet, damit man sieht, wo ein System beginnt.
    // folders
    for i := 0 to dirs.Count - 1 do
    begin
      n := dirs[i];
      p := IncludeTrailingPathDelimiter(FFolder) + n;
      e := TEntry.Create;
      e.Path := p;
      e.IsDir := True;
      e.Name := n;
      dn := ReadDirName(p);
      e.DirName := dn;
      if (dn <> nil) and (dn.LongName <> '') then e.Long := dn.LongName else e.Long := n;
      e.Install := InstallKind(p);
      e.Cols[0] := n;
      if e.Install <> '' then e.Cols[1] := 'GEOS-Installation (' + e.Install + ')' else e.Cols[1] := 'Ordner';
      if dn <> nil then tok := TrimZ(dn.Token) else tok := '';
      if tok <> '' then e.Cols[2] := tok + '/' + IntToStr(dn.TokenManuf);
      e.Cols[5] := DirMTime(p);
      e.ImgIndex := -1;
      FEntries.Add(e);
      FPending.Add(e);
    end;
    // Verknuepfungen stehen nur in der @DIRNAME.000 des aktuellen Ordners,
    // nicht als echte Dateien. Sie bekommen einen kuenstlichen Pfad mit
    // @link-Nummer, damit Auswahl und Wiederfinden wie bei Dateien laufen.
    // links stored in this folder's @DIRNAME.000
    cur := ReadDirName(FFolder);
    try
      if cur <> nil then
        for k := 0 to High(cur.Links) do
        begin
          e := TEntry.Create;
          e.HasLink := True;
          e.Link := cur.Links[k];
          e.Path := IncludeTrailingPathDelimiter(FFolder) + '@link' + IntToStr(k);
          e.Name := '@DIRNAME.000';
          e.Long := e.Link.LongName;
          e.Cols[0] := '→ ' + e.Link.TargetText;
          if e.Link.IsDir then e.Cols[1] := 'Verknüpfung (Ordner)' else e.Cols[1] := 'Verknüpfung';
          tok := TrimZ(e.Link.Token);
          if tok <> '' then e.Cols[2] := tok + '/' + IntToStr(e.Link.TokenManuf);
          if TrimZ(e.Link.Creator) <> '' then
            e.Cols[3] := TrimRight(StringReplace(e.Link.Creator, #0, '', [rfReplaceAll])) + '/' +
              IntToStr(e.Link.CreatorManuf);
          e.ImgIndex := -1;
          FEntries.Add(e);
          FPending.Add(e);
        end;
    finally
      cur.Free;
    end;
    // Die @DIRECTO.000 enthaelt die GeoManager-Fensterdaten mit den Icon-
    // Positionen. Die Positionen werden ueber die DOS-Namen den Eintraegen
    // zugeordnet und spaeter in den Details angezeigt.
    // GeoManager window info and icon positions (@DIRECTO.000)
    FDirInfo := ReadDirInfo(FFolder);
    mp := nil;
    if (FDirInfo <> nil) and (Length(FDirInfo.Positions) > 0) then
    begin
      SetLength(names, files.Count + dirs.Count);
      for i := 0 to files.Count - 1 do names[i] := files[i];
      for i := 0 to dirs.Count - 1 do names[files.Count + i] := dirs[i];
      mp := MatchPositions(FDirInfo.Positions, names);
    end;
    for e in FEntries do
      for k := 0 to High(mp) do
        if mp[k].Name = e.Name then
        begin
          e.HasPos := True;
          e.PosX := mp[k].X;
          e.PosY := mp[k].Y;
        end;
    // Dateien: Verwaltungsdateien nur auf Wunsch zeigen, sonst wuerden sie
    // jede Liste zumuellen. Der Dateikopf entscheidet, ob es eine GEOS-Datei
    // ist; ohne Kopf und mit aktivem Filter faellt die Datei weg, sonst wird
    // sie als DOS-Datei gezeigt. Spalten fuellen sich aus Kopf, Groesse, Zeit.
    // files
    for i := 0 to files.Count - 1 do
    begin
      n := files[i];
      if ((UpperCase(n) = '@DIRNAME.000') or (UpperCase(n) = '@DIRECTO.000')) and not FShowAdmin.Checked then
        Continue;
      p := IncludeTrailingPathDelimiter(FFolder) + n;
      h := ParseHeader(ReadHead(p));
      if (not h.Valid) and FOnlyGeos.Checked then Continue;
      e := TEntry.Create;
      e.Path := p;
      e.Name := n;
      e.HasHeader := h.Valid;
      e.Header := h;
      e.HasSize := True;
      e.Size := FileSizeUtf8(p);
      e.HasTime := FileMTime(p, t);
      e.MTime := t;
      e.ImgIndex := -1;
      e.Cols[0] := n;
      e.Cols[4] := FmtSize(e.Size);
      if e.HasTime then e.Cols[5] := FmtMTime(e.MTime);
      if h.Valid then
      begin
        Inc(FCountGeos);
        e.Cols[1] := IntToStr(h.Version) + '.x · ' + h.KindName;
        if h.TokenTrim <> '' then e.Cols[2] := h.TokenTrim + '/' + IntToStr(h.TokenManuf);
        if h.CreatorTrim <> '' then
          e.Cols[3] := StringReplace(h.Creator, #0, '', [rfReplaceAll]) + '/' + IntToStr(h.CreatorManuf);
        if h.LongName <> '' then e.Long := h.LongName else e.Long := n;
      end
      else
      begin
        e.Cols[1] := 'DOS-Datei';
        e.Long := n;
      end;
      for k := 0 to High(mp) do
        if mp[k].Name = n then
        begin
          e.HasPos := True;
          e.PosX := mp[k].X;
          e.PosY := mp[k].Y;
        end;
      FEntries.Add(e);
      if h.Valid then FPending.Add(e);
    end;
  finally
    dirs.Free;
    files.Free;
    allNames.Free;
  end;
  // Auswahl bestimmen: gewuenschter Pfad, sonst erster Eintrag. Die alte
  // Sortierung wird verworfen, weil ein neuer Ordner in der natuerlichen
  // Reihenfolge (Ordner, Verknuepfungen, Dateien, je alphabetisch) startet.
  target := nil;
  for e in FEntries do
    if (Select <> '') and (CompareFilenames(e.Path, Select) = 0) then target := e;
  if (target = nil) and (FEntries.Count > 0) then target := FEntries[0];
  FSortCol := -1;
  FillListView(target);
  UpdateStatus;
  FTimer.Enabled := True;
end;

// Eintraege in die ListView uebertragen. BeginUpdate/EndUpdate verhindert
// Flackern und Zwischenzeichnungen. Jede Zeile merkt ihren Eintrag in
// Data, der Eintrag umgekehrt seine Zeile, damit spaeter eintreffende
// Icons und die Auswahl ohne Suche zugeordnet werden koennen.
procedure TMainForm.FillListView(Select: TEntry);
var
  e: TEntry;
  it, selItem: TListItem;
  i: Integer;
begin
  selItem := nil;
  FList.Items.BeginUpdate;
  try
    FList.Items.Clear;
    for e in FEntries do
    begin
      it := FList.Items.Add;
      it.Caption := e.Long;
      it.SubItems.Add(e.Cols[1]);
      it.SubItems.Add(e.Cols[0]);
      for i := 2 to 5 do it.SubItems.Add(e.Cols[i]);
      it.Data := e;
      it.ImageIndex := e.ImgIndex;
      e.Item := it;
      if e = Select then selItem := it;
    end;
  finally
    FList.Items.EndUpdate;
  end;
  if selItem <> nil then
  begin
    FList.Selected := selItem;
    FList.ItemFocused := selItem;
    selItem.MakeVisible(False);
    if FCurrent <> TEntry(selItem.Data) then
    begin
      FCurrent := TEntry(selItem.Data);
      ShowDetail;
    end;
  end;
end;

// Statuszeile als eine Zeile: Anzahl GEOS-Dateien und Ordner, erkannte
// Installation mit Token-Datenbank (relativ, damit es kurz bleibt) und
// entweder Index-Fortschritt oder Zahl der bekannten Apps.
procedure TMainForm.UpdateStatus;
var
  inst, db, apps: string;
begin
  if FCtx.Root <> '' then
  begin
    if FCtx.TokenDBPath <> '' then db := ExtractRelativePath(IncludeTrailingPathDelimiter(FCtx.Root), FCtx.TokenDBPath)
    else db := 'keine';
    inst := 'Installation: ' + FCtx.Root + ' · Token-Datenbank: ' + db;
  end
  else
    inst := 'keine GEOS-Installation erkannt (Ordner darüber oder daneben)';
  if FStatusExtra <> '' then apps := FStatusExtra else apps := IntToStr(FCtx.Apps.Count) + ' Apps bekannt';
  FStatus.SimpleText := Format('%d GEOS-Dateien · %d Ordner · %s · %s', [FCountGeos, FCountDirs, inst, apps]);
end;

// Timer-Takt: Index-Fortschritt melden und hoechstens 15 Icons aufloesen.
// Die Begrenzung haelt das Fenster fluessig, weil Icon-Aufloesung Dateien
// lesen und Bilder rendern muss. Ist nichts mehr offen, Timer aus,
// damit er nicht leer weiterlaeuft.
procedure TMainForm.TimerTick(Sender: TObject);
begin
  if FCtx.IndexRunning then
  begin
    FStatusExtra := Format('Suche Apps … %d gefunden', [FCtx.IndexCount]);
    UpdateStatus;
  end;
  if FPending.Count > 0 then LoadIconsBatch(15)
  else if not FCtx.IndexRunning then FTimer.Enabled := False;
end;

// Icon eines Eintrags aufloesen, nach der Reihenfolge aus dem Dateikopf:
// App selbst, erstellende App, Token-Datenbank, Standard. Ordner nehmen
// ihr Token aus der eigenen @DIRNAME.000, Installationen ein eigenes
// Symbol. Bleibt nichts, kommt ein eingebautes Symbol, und die Herkunft
// wird ehrlich benannt, damit man sie rechts nachlesen kann.
procedure TMainForm.ResolveEntry(E: TEntry);
var
  own: TIconSet;
  src, kind: string;
  mon: TMoniker;
  ent: TTokenEntry;
begin
  own := nil;
  if E.IsDir then
  begin
    if E.Install <> '' then src := 'GEOS-Installation' else src := 'Ordner-Symbol';
    if E.Install = '' then
    begin
      if (E.DirName <> nil) and (TrimZ(E.DirName.Token) <> '') and (FCtx.TokenDB <> nil) then
      begin
        ent := FCtx.TokenDB.Lookup(E.DirName.Token, E.DirName.TokenManuf);
        if (ent <> nil) and (ent.BestIconDefault <> nil) then
        begin
          own := ent;
          src := 'Ordner-Icon „' + E.DirName.Token + '“ aus der Token-Datenbank';
        end;
      end;
      if own = nil then own := FCtx.Standard('Verzeichnis');
    end;
  end
  else if E.HasLink then
    own := FCtx.ResolveLink(E.Link, src)
  else
    own := FCtx.Resolve(E.Path, E.Header, src);
  E.Owner := own;
  E.Source := src;
  if own <> nil then mon := own.BestIcon([1, 0, 2, 3]) else mon := nil;
  if mon <> nil then
    E.Img := MonikerImage(mon)
  else
  begin
    if E.Install <> '' then kind := 'install' else if E.IsDir then kind := 'folder' else kind := 'file';
    E.Img := BuiltinIcon(kind);
    if src = 'Standard-Icon' then E.Source := 'eingebautes Symbol (keine Token-Datenbank)';
  end;
  E.HasImg := True;
  E.Resolved := True;
end;

// Ein Paket aus der Warteschlange abarbeiten: aufloesen, als Zelle in die
// Bildliste legen, Zeile aktualisieren. Ist es die aktuelle Auswahl,
// auch den Detailbereich erneuern, damit grosses Icon und Galerie stimmen.
procedure TMainForm.LoadIconsBatch(N: Integer);
var
  k: Integer;
  e: TEntry;
  bmp: TBitmap;
begin
  for k := 1 to N do
  begin
    if FPending.Count = 0 then Break;
    e := TEntry(FPending[0]);
    FPending.Delete(0);
    ResolveEntry(e);
    bmp := CellBitmap(e.Img);
    try
      e.ImgIndex := FImages.Add(bmp, nil);
    finally
      bmp.Free;
    end;
    if e.Item <> nil then TListItem(e.Item).ImageIndex := e.ImgIndex;
    if e = FCurrent then ShowDetail;
  end;
end;

procedure TMainForm.EnsureIcons;
begin
  while FPending.Count > 0 do LoadIconsBatch(50);
end;

// Spaltenklick sortiert. Ordner bleiben immer oben, auch absteigend,
// weil man sonst die Navigation verliert. Sortiert wird stabil per
// Insertion Sort auf einer Kopie, damit gleiche Werte ihre Reihenfolge
// behalten; danach die Eintragsliste ohne Freigabe der Objekte umfuellen
// und die Auswahl erhalten. Erneuter Klick kehrt die Richtung um.
procedure TMainForm.ListColumnClick(Sender: TObject; Column: TListColumn);
var
  col, i, j: Integer;
  arr: array of TEntry;
  tmp: TEntry;
  sel: TEntry;

  function Less(A, B: TEntry): Boolean;   // key (not isdir, v) ascending
  var
    c: Integer;
  begin
    if A.IsDir <> B.IsDir then Exit(A.IsDir);
    case col of
      0: c := CompareStr(UTF8LowerCase(A.Long), UTF8LowerCase(B.Long));
      5:
        begin
          c := CompareValue(IfThen(A.HasSize, A.Size, -1), IfThen(B.HasSize, B.Size, -1));
        end;
      6: c := CompareValue(IfThen(A.HasTime, A.MTime, 0), IfThen(B.HasTime, B.MTime, 0));
      1: c := CompareStr(UTF8LowerCase(A.Cols[1]), UTF8LowerCase(B.Cols[1]));
      2: c := CompareStr(UTF8LowerCase(A.Cols[0]), UTF8LowerCase(B.Cols[0]));
    else
      c := CompareStr(UTF8LowerCase(A.Cols[col - 1]), UTF8LowerCase(B.Cols[col - 1]));
    end;
    Result := c < 0;
  end;

begin
  col := Column.Index;
  if col = FSortCol then FSortRev := not FSortRev else FSortRev := False;
  FSortCol := col;
  SetLength(arr, FEntries.Count);
  for i := 0 to FEntries.Count - 1 do arr[i] := FEntries[i];
  // stable insertion sort
  for i := 1 to High(arr) do
  begin
    tmp := arr[i];
    j := i - 1;
    if FSortRev then
      while (j >= 0) and Less(arr[j], tmp) do begin arr[j + 1] := arr[j]; Dec(j); end
    else
      while (j >= 0) and Less(tmp, arr[j]) do begin arr[j + 1] := arr[j]; Dec(j); end;
    arr[j + 1] := tmp;
  end;
  if FSortRev then
  begin
    // keep folders on top
    tmp := nil;
    j := 0;
    for i := 0 to High(arr) do
      if arr[i].IsDir then
      begin
        tmp := arr[i];
        Move(arr[j], arr[j + 1], (i - j) * SizeOf(TEntry));
        arr[j] := tmp;
        Inc(j);
      end;
  end;
  FEntries.FreeObjects := False;
  try
    FEntries.Clear;
    for i := 0 to High(arr) do FEntries.Add(arr[i]);
  finally
    FEntries.FreeObjects := True;
  end;
  sel := FCurrent;
  FillListView(sel);
end;

// Nur echte neue Auswahl loest ShowDetail aus; so gibt es keine doppelte
// Detailanzeige, wenn FillListView die Auswahl selbst setzt.
procedure TMainForm.ListSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if Selected and (Item <> nil) and (TEntry(Item.Data) <> FCurrent) then
  begin
    FCurrent := TEntry(Item.Data);
    ShowDetail;
  end;
end;

{ ---------------------------------------------------------------------------
  detail pane }

// Grosses Icon zentriert auf grauem Grund zeichnen. Grau ist der Grund,
// auf dem GEOS-Icons gedacht sind, und macht helle wie dunkle Icons
// gleichermassen sichtbar.
procedure TMainForm.IconPaint(Sender: TObject);
var
  c: TCanvas;
begin
  c := FIconBox.Canvas;
  c.Brush.Color := ICON_BG;
  c.FillRect(0, 0, FIconBox.Width, FIconBox.Height);
  if FBigBmp <> nil then
    c.Draw((FIconBox.Width - FBigBmp.Width) div 2, (FIconBox.Height - FBigBmp.Height) div 2, FBigBmp);
end;

// Text auf eine Pixelbreite umbrechen, gemessen mit der echten Schrift.
// Absaetze bleiben erhalten, Worte werden an Leerzeichen getrennt, und
// ueberlange Worte wie Pfade notfalls zeichenweise gebrochen, damit
// nichts abgeschnitten wird. Gebraucht fuer Kopf und Feldtabelle.
function WrapLines(C: TCanvas; const S: string; W: Integer): TStringList;
var
  para, words: TStringList;
  i, k: Integer;
  line, wd, cand: string;
  cp: Integer;
begin
  Result := TStringList.Create;
  para := TStringList.Create;
  words := TStringList.Create;
  try
    para.Text := S;
    if para.Count = 0 then para.Add('');
    for i := 0 to para.Count - 1 do
    begin
      words.Delimiter := ' ';
      words.StrictDelimiter := True;
      words.DelimitedText := para[i];
      line := '';
      for k := 0 to words.Count - 1 do
      begin
        wd := words[k];
        if line = '' then cand := wd else cand := line + ' ' + wd;
        if (C.TextWidth(cand) <= W) or (line = '') and (C.TextWidth(wd) <= W) then
        begin
          line := cand;
          Continue;
        end;
        if line <> '' then Result.Add(line);
        line := '';
        // break very long words (paths) by characters
        while C.TextWidth(wd) > W do
        begin
          cp := UTF8Length(wd);
          while (cp > 1) and (C.TextWidth(UTF8Copy(wd, 1, cp)) > W) do Dec(cp);
          Result.Add(UTF8Copy(wd, 1, cp));
          wd := UTF8Copy(wd, cp + 1, MaxInt);
        end;
        line := wd;
      end;
      Result.Add(line);
    end;
  finally
    para.Free;
    words.Free;
  end;
end;

// Kopfhoehe aus den umbrochenen Zeilen von Name und Herkunft plus
// Buttons berechnen, mindestens aber Icon-Hoehe. Nur bei Aenderung
// setzen, sonst wuerde das Layout sich selbst immer wieder anstossen.
procedure TMainForm.LayoutHead;
var
  w, h1, h2, hb, total: Integer;
  l: TStringList;
begin
  w := FHead.Width - FIconPanel.Width - 12;
  if w < 80 then w := 80;
  Canvas.Font := FNameLabel.Font;
  l := WrapLines(Canvas, FNameLabel.Caption, w);
  h1 := l.Count * Canvas.TextHeight('Äg') + 2;
  l.Free;
  Canvas.Font := FSrcLabel.Font;
  l := WrapLines(Canvas, FSrcLabel.Caption, w);
  h2 := l.Count * Canvas.TextHeight('Äg') + 2;
  l.Free;
  if FButtons.Visible then hb := FButtons.Height + 6 else hb := 0;
  if FNameLabel.Height <> h1 then FNameLabel.Height := h1;
  if FSrcLabel.Height <> h2 then FSrcLabel.Height := h2;
  total := Max(FIconH, h1 + 4 + h2 + hb);
  if FHead.Height <> total then FHead.Height := total;
end;

// Feldtabelle vermessen: Beschriftungsspalte so breit wie das laengste
// Feld, Werte daneben umbrochen. Die Gesamthoehe der gefuellten Felder
// wird die Hoehe der PaintBox; leere Felder kosten keinen Platz.
procedure TMainForm.LayoutFields;
var
  i, y, lh, vw: Integer;
  lines: TStringList;
  c: TCanvas;
begin
  c := Canvas;
  c.Font := FFieldsBox.Font;
  lh := c.TextHeight('Äg') + 2;
  FLabelW := 0;
  for i := 0 to High(FIELD_NAMES) do FLabelW := Max(FLabelW, c.TextWidth(FIELD_NAMES[i] + ':'));
  Inc(FLabelW, 4);
  vw := FFieldsBox.Width - FLabelW - 8;
  if vw < 60 then vw := 60;
  y := 0;
  for i := 0 to High(FFieldVals) do
    if FFieldVals[i] <> '' then
    begin
      lines := WrapLines(c, FFieldVals[i], vw);
      Inc(y, lines.Count * lh);
      lines.Free;
    end;
  if FFieldsBox.Height <> y + 2 then FFieldsBox.Height := y + 2;
  FFieldsBox.Invalidate;
end;

// Felder zeichnen: Beschriftung grau und rechtsbuendig an der Spalten-
// kante, Wert links daneben, mehrzeilig. Gleiche Rechnung wie in
// LayoutFields, damit Gemessenes und Gezeichnetes uebereinstimmen.
procedure TMainForm.FieldsPaint(Sender: TObject);
var
  i, k, y, lh, vw, tw: Integer;
  lines: TStringList;
  c: TCanvas;
begin
  c := FFieldsBox.Canvas;
  lh := c.TextHeight('Äg') + 2;
  vw := FFieldsBox.Width - FLabelW - 8;
  if vw < 60 then vw := 60;
  c.Brush.Style := bsClear;
  y := 0;
  for i := 0 to High(FFieldVals) do
    if FFieldVals[i] <> '' then
    begin
      c.Font.Color := $555555;
      tw := c.TextWidth(FIELD_NAMES[i] + ':');
      c.TextOut(FLabelW - tw, y, FIELD_NAMES[i] + ':');
      c.Font.Color := clWindowText;
      lines := WrapLines(c, FFieldVals[i], vw);
      for k := 0 to lines.Count - 1 do
        c.TextOut(FLabelW + 8, y + k * lh, lines[k]);
      Inc(y, lines.Count * lh);
      lines.Free;
    end;
end;

procedure TMainForm.RightResize(Sender: TObject);
begin
  LayoutHead;
  LayoutFields;
end;

// Detail-Button anlegen. Left weit rechts sorgt dafuer, dass alLeft die
// Buttons in Erzeugungsreihenfolge von links aneinanderreiht. Die Aktion
// steht im Tag, die zugehoerigen Werte in den FBtn-Feldern.
procedure TMainForm.AddButton(const ACaption: string; AAction: Integer);
var
  b: TButton;
begin
  b := TButton.Create(Self);
  b.Parent := FButtons;
  b.Caption := ACaption;
  b.AutoSize := True;
  b.Align := alLeft;
  b.Left := 10000;
  b.BorderSpacing.Right := 6;
  b.Tag := AAction;
  b.OnClick := @ButtonClick;
end;

// Klick nur einplanen, nicht sofort ausfuehren: Die Aktion kann den
// Detailbereich neu aufbauen und genau diesen Button freigeben,
// waehrend sein Klick noch laeuft.
procedure TMainForm.ButtonClick(Sender: TObject);
begin
  // run after the click: the action may rebuild the detail pane and free the button
  Application.QueueAsyncCall(@ButtonAction, TButton(Sender).Tag);
end;

// Die drei Detail-Aktionen: Dokumente einer App suchen, zur erstellenden
// App springen, aehnliche Dokumente suchen. Gesucht wird ueber ein
// vorbefuelltes Suchfenster, gesprungen ueber OpenPath.
procedure TMainForm.ButtonAction(Data: PtrInt);
var
  q: TSearchQuery;
  app: string;
begin
  case Data of
    ACT_SEARCH_DOCS:
      begin
        q := NewQuery;
        q.Creator := FBtnTok;
        q.Kind := 'Dokumente';
        OpenSearch(q);
      end;
    ACT_GOTO_APP:
      begin
        app := FBtnApp;
        OpenPath(app);
      end;
    ACT_SIMILAR:
      begin
        q := NewQuery;
        q.Token := FBtnTok;
        q.Creator := FBtnCreator;
        OpenSearch(q);
      end;
  end;
end;

// Zusatzdetails je nach Art: Bei Programmen Geode-Daten wie interner Name,
// Ressourcen, Bibliotheken und Dokumentarten, plus Such-Button, wenn die
// App Dokumente erzeugt. Bei Dokumenten die erstellende App suchen und
// entweder Sprung-Button anbieten oder ehrlich sagen, dass sie fehlt.
procedure TMainForm.ProgramDetails(E: TEntry; const H: TGeosHeader);
var
  tok, creator, app, s: string;
  gi: TGeodeInfo;
  ah: TGeosHeader;
  k: Integer;
begin
  tok := H.TokenTrim;
  creator := H.CreatorTrim;
  if Copy(H.TypeName, 1, 8) = 'Programm' then
  begin
    gi := GeodeInfo(LoadFile(E.Path));
    if gi.Valid then
    begin
      if gi.Ext <> '' then FFieldVals[F_INTERN] := gi.Name + '.' + gi.Ext else FFieldVals[F_INTERN] := gi.Name;
      FFieldVals[F_ATTR] := Format('%s · %d Ressourcen, %d Exporte', [gi.AttrText, gi.ResourceCount, gi.ExportCount]);
      FFieldVals[F_LIBS] := gi.LibsText;
      if H.IsApplication then
      begin
        s := '';
        for k := 0 to High(gi.DocumentTokens) do
        begin
          if s <> '' then s := s + ', ';
          s := s + '„' + gi.DocumentTokens[k].Token + '“/' + IntToStr(gi.DocumentTokens[k].Manuf);
        end;
        if s = '' then s := 'keine';
        FFieldVals[F_DOCS] := s;
      end;
    end;
    if (tok <> '') and H.IsApplication and gi.Valid and (Length(gi.DocumentTokens) > 0) then
    begin
      FBtnTok := tok;
      AddButton('Dokumente dieser App suchen …', ACT_SEARCH_DOCS);
    end;
  end
  else if creator <> '' then
  begin
    app := FCtx.FindApp(H.Creator, H.CreatorManuf);
    if app <> '' then
    begin
      ah := ParseHeader(ReadHead(app));
      FFieldVals[F_CREATOR] := FFieldVals[F_CREATOR] + ' – ' + ah.LongName + ' (' + ExtractFileName(app) + ')';
      FBtnApp := app;
      AddButton('→ Zur App', ACT_GOTO_APP);
    end
    else
      FFieldVals[F_CREATOR] := FFieldVals[F_CREATOR] + ' – App nicht in dieser Installation';
    FBtnTok := tok;
    FBtnCreator := creator;
    AddButton('Ähnliche Dokumente suchen …', ACT_SIMILAR);
  end;
end;

// Ordner-Info fuer den Notizbereich: Langname und Verknuepfungen aus der
// @DIRNAME.000 (nur die ersten Namen, sonst wird es unlesbar), dazu die
// GeoManager-Fensterdaten. Fehlt beides, steht da, warum: Unter
// GeoWorks 1.x gibt es keine langen Ordnernamen.
function TMainForm.FolderInfo(const APath: string; DN: TDirName): string;
var
  lines: TStringList;
  s: string;
  k: Integer;
  di: TDirInfo;
  d: TStringList;
begin
  lines := TStringList.Create;
  try
    if DN <> nil then
    begin
      lines.Add('Langname: ' + DN.LongName);
      if Length(DN.Links) > 0 then
      begin
        s := '';
        for k := 0 to Min(5, High(DN.Links)) do
        begin
          if k > 0 then s := s + ', ';
          s := s + DN.Links[k].LongName;
        end;
        if Length(DN.Links) > 6 then s := s + ' …';
        lines.Add(Format('Verknüpfungen darin: %d (%s)', [Length(DN.Links), s]));
      end;
    end;
    di := ReadDirInfo(APath);
    if di <> nil then
    begin
      lines.Add('GeoManager-Fenster (@DIRECTO.000):');
      d := TStringList.Create;
      d.Text := di.Describe;
      for k := 0 to d.Count - 1 do lines.Add('  ' + d[k]);
      d.Free;
      di.Free;
    end;
    if lines.Count = 0 then
      lines.Add('Keine GEOS-Ordnerdateien (@DIRNAME.000, @DIRECTO.000) – ' +
        'unter GeoWorks 1.x gibt es keine langen Ordnernamen.');
    Result := TrimRight(lines.Text);
  finally
    lines.Free;
  end;
end;

// Detailbereich fuer die Auswahl fuellen. Zuerst das grosse Icon: beste
// Variante des Besitzers, kleine Icons doppelt gross mit naechstem
// Nachbarn skaliert, damit sie scharf bleiben. Herkunft farbig: gruen
// aus Datei/App, grau aus der Datenbank, rot bei Standard-Icon.
procedure TMainForm.ShowDetail;
var
  e: TEntry;
  h: TGeosHeader;
  mon: TMoniker;
  img: TRGBAImage;
  i: Integer;
  tok, target, notes, src: string;
  dn: TDirName;
  ln: TGeosLink;
begin
  e := FCurrent;
  if e = nil then Exit;
  h := e.Header;
  if e.Owner <> nil then mon := e.Owner.BestIcon([2, 1, 0, 3]) else mon := nil;
  FreeAndNil(FBigBmp);
  if mon <> nil then
  begin
    if mon.BW <= 64 then img := MonikerImage(mon, 2) else img := MonikerImage(mon, 1);
    FBigBmp := ToBitmap(img, ICON_BG);
    FIconPanel.Width := Max(140, img.W + 8);
    FIconH := Max(88, img.H + 8);
  end
  else if e.HasImg then
  begin
    img := ScaleNearest(e.Img, e.Img.W * 2, e.Img.H * 2);
    FBigBmp := ToBitmap(img, ICON_BG);
    FIconPanel.Width := 140;
    FIconH := 88;
  end;
  FIconBox.Invalidate;
  FNameLabel.Caption := e.Long;
  src := e.Source;
  if (src <> '') and not e.IsDir then FSrcLabel.Caption := 'Icon: ' + src else FSrcLabel.Caption := '';
  if Pos('Standard', src) > 0 then FSrcLabel.Font.Color := $0000AA
  else if Pos('Datenbank', src) > 0 then FSrcLabel.Font.Color := $555555
  else FSrcLabel.Font.Color := $2C6E2C;
  // Vor dem Fuellen alle Felder und Buttons des vorigen Eintrags loeschen,
  // sonst blieben Reste stehen. Pfad und DOS-Name gelten fuer jede Art,
  // danach verzweigt es nach Ordner, Verknuepfung, GEOS- und DOS-Datei.
  for i := 0 to High(FFieldVals) do FFieldVals[i] := '';
  for i := FButtons.ControlCount - 1 downto 0 do FButtons.Controls[i].Free;
  FFieldVals[F_PFAD] := ExtractFileDir(e.Path);
  FFieldVals[F_DOS] := e.Name;
  FNotesLabel.Caption := 'Datei-Notizen:';
  if e.IsDir then
  begin
    dn := e.DirName;
    if e.Install <> '' then FFieldVals[F_TYP] := 'GEOS-Installation (' + e.Install + ')'
    else FFieldVals[F_TYP] := 'Ordner';
    if dn <> nil then FFieldVals[F_TYP] := FFieldVals[F_TYP] + ' – Langname aus @DIRNAME.000';
    if dn <> nil then
    begin
      FFieldVals[F_VER] := 'GEOS 2.x / FreeGEOS';
      tok := TrimZ(dn.Token);
      if tok <> '' then FFieldVals[F_TOKEN] := Format('„%s“, %d (Ordner-Icon)', [tok, dn.TokenManuf])
      else FFieldVals[F_TOKEN] := '–';
    end;
    FFieldVals[F_MTIME] := DirMTime(e.Path);
    FNotesLabel.Caption := 'Ordner-Info:';
    FNotes.Text := FolderInfo(e.Path, dn);
  end
  else if e.HasLink then
  begin
    ln := e.Link;
    FFieldVals[F_DOS] := '(gespeichert in @DIRNAME.000)';
    if ln.IsDir then FFieldVals[F_TYP] := 'Verknüpfung auf einen Ordner' else FFieldVals[F_TYP] := 'Verknüpfung';
    FFieldVals[F_VER] := 'GEOS 2.x / FreeGEOS';
    tok := TrimZ(ln.Token);
    if tok <> '' then FFieldVals[F_TOKEN] := Format('„%s“, %d', [tok, ln.TokenManuf])
    else FFieldVals[F_TOKEN] := '–';
    if TrimZ(ln.Creator) <> '' then
      FFieldVals[F_CREATOR] := Format('„%s“, %d', [ln.Creator, ln.CreatorManuf])
    else FFieldVals[F_CREATOR] := '–';
    FFieldVals[F_RELEASE] := Format('%d.%d.%d.%d', [ln.Release[0], ln.Release[1], ln.Release[2], ln.Release[3]]);
    FFieldVals[F_PROTO] := Format('%d.%d', [ln.Protocol[0], ln.Protocol[1]]);
    target := FCtx.LinkTarget(ln);
    FNotesLabel.Caption := 'Verknüpfung:';
    if target <> '' then
      FNotes.Text := 'Ziel: ' + ln.TargetText + LineEnding + 'Auf diesem Rechner: ' + target + LineEnding +
        '(Doppelklick öffnet das Ziel)'
    else
      FNotes.Text := 'Ziel: ' + ln.TargetText + LineEnding +
        'Das Ziel liegt außerhalb der Installation (z. B. Laufwerk im Emulator).';
  end
  // GEOS-Datei: Alle Felder aus dem Dateikopf, dazu ProgramDetails fuer
  // Geode- bzw. Ersteller-Angaben und die GeoManager-Position an die
  // Notizen angehaengt, wenn eine gespeichert ist.
  else if e.HasHeader then
  begin
    FFieldVals[F_TYP] := h.KindName;
    if h.Version = 1 then FFieldVals[F_VER] := 'GeoWorks 1.x' else FFieldVals[F_VER] := 'GEOS 2.x / FreeGEOS';
    tok := h.TokenTrim;
    if tok <> '' then FFieldVals[F_TOKEN] := Format('„%s“, %d', [tok, h.TokenManuf])
    else FFieldVals[F_TOKEN] := '–';
    if h.CreatorTrim <> '' then FFieldVals[F_CREATOR] := Format('„%s“, %d', [h.Creator, h.CreatorManuf])
    else FFieldVals[F_CREATOR] := '–';
    FFieldVals[F_RELEASE] := h.ReleaseStr;
    FFieldVals[F_PROTO] := h.ProtocolStr;
    FFieldVals[F_SIZE] := FmtSize(e.Size) + ' Bytes';
    if h.Created <> '' then FFieldVals[F_CREATED] := h.Created else FFieldVals[F_CREATED] := '–';
    if e.HasTime then FFieldVals[F_MTIME] := FmtMTime(e.MTime);
    if h.Notice <> '' then FFieldVals[F_COPY] := h.Notice else FFieldVals[F_COPY] := '–';
    ProgramDetails(e, h);
    notes := h.Notes;
    if e.HasPos then
    begin
      if notes <> '' then notes := notes + LineEnding + LineEnding;
      notes := notes + Format('Position im GeoManager-Fenster: x = %d, y = %d', [e.PosX, e.PosY]);
    end;
    FNotes.Text := notes;
  end
  else
  begin
    FFieldVals[F_TYP] := 'DOS-Datei (kein GEOS-Dateikopf)';
    FFieldVals[F_SIZE] := FmtSize(e.Size) + ' Bytes';
    if e.HasTime then FFieldVals[F_MTIME] := FmtMTime(e.MTime);
    FNotes.Text := '';
  end;
  // remove NUL characters from token texts (shown as „...“)
  for i := 0 to High(FFieldVals) do FFieldVals[i] := StringReplace(FFieldVals[i], #0, '', [rfReplaceAll]);
  FButtons.Visible := FButtons.ControlCount > 0;
  LayoutHead;
  LayoutFields;
  FillGallery(e.Owner, mon);
end;

{ ---------------------------------------------------------------------------
  icon gallery }

// Galerie leeren und ihre Bitmaps freigeben; die Moniker selbst gehoeren
// dem Besitzer und werden hier nicht angefasst. Auswahl zuruecksetzen,
// damit kein Speichern auf eine alte Variante zeigt.
procedure TMainForm.ClearGallery;
var
  i: Integer;
begin
  for i := 0 to High(FGallery) do FGallery[i].Bmp.Free;
  FGallery := nil;
  FSelMoniker := nil;
  if FGalleryBox <> nil then FGalleryBox.Invalidate;
end;

// Alle grafischen Varianten des Icon-Besitzers als Bitmaps sammeln;
// nichtgrafische Moniker bleiben weg. Die im Detail gezeigte Variante
// wird als ausgewaehlt markiert und ist die Vorgabe beim Speichern.
procedure TMainForm.FillGallery(AOwnerSet: TIconSet; Selected: TMoniker);
var
  m: TMoniker;
  n: Integer;
begin
  ClearGallery;
  FSelMoniker := Selected;
  if AOwnerSet <> nil then
    for m in AOwnerSet.Monikers do
      if m.IsGraphic then
      begin
        n := Length(FGallery);
        SetLength(FGallery, n + 1);
        FGallery[n].Mon := m;
        FGallery[n].Bmp := ToBitmap(MonikerImage(m), ICON_BG);
      end;
  LayoutGallery;
end;

// Galerie als fliessendes Raster: Zellen mindestens 86 Pixel breit,
// Umbruch am rechten Rand, Zeilenhoehe nach dem hoechsten Icon plus
// Beschriftung. Die PaintBox wird so hoch wie der Inhalt, damit die
// ScrollBox genau den Rest scrollen laesst.
procedure TMainForm.LayoutGallery;
var
  i, x, y, rowH, gw, w, hgt: Integer;
begin
  x := 8;
  y := 8;
  rowH := 0;
  gw := Max(FGalleryScroll.ClientWidth, 200);
  for i := 0 to High(FGallery) do
  begin
    w := Max(FGallery[i].Bmp.Width, 86);
    hgt := FGallery[i].Bmp.Height + 34;
    if (x + w > gw - 8) and (x > 8) then
    begin
      x := 8;
      y := y + rowH + 8;
      rowH := 0;
    end;
    FGallery[i].R := Rect(x, y, x + w, y + hgt);
    Inc(x, w + 12);
    rowH := Max(rowH, hgt);
  end;
  FGalleryBox.SetBounds(0, 0, gw, Max(y + rowH + 8, FGalleryScroll.ClientHeight));
  FGalleryBox.Invalidate;
end;

procedure TMainForm.GalleryResize(Sender: TObject);
begin
  LayoutGallery;
end;

// Varianten zentriert zeichnen, ausgewaehlte mit Rahmen. Darunter
// Groesse und Farbstufe, damit man S/W-, 16- und 256-Farben- sowie
// 24-Bit-Varianten unterscheiden kann, auch wenn sie gleich aussehen.
procedure TMainForm.GalleryPaint(Sender: TObject);
const
  FN: array[0..3] of string = ('S/W', '16 Farben', '256 Farben', '24 Bit');
var
  c: TCanvas;
  i, cx, ty: Integer;
  r: TRect;
  s: string;
begin
  c := FGalleryBox.Canvas;
  c.Brush.Color := ICON_BG;
  c.FillRect(0, 0, FGalleryBox.Width, FGalleryBox.Height);
  c.Font.Size := 8;
  for i := 0 to High(FGallery) do
  begin
    r := FGallery[i].R;
    cx := (r.Left + r.Right) div 2;
    if FGallery[i].Mon = FSelMoniker then
    begin
      c.Pen.Color := $B75700;
      c.Pen.Width := 2;
      c.Brush.Style := bsClear;
      c.Rectangle(r.Left - 3, r.Top - 3, r.Right + 3, r.Bottom);
      c.Brush.Style := bsSolid;
    end;
    c.Draw(cx - FGallery[i].Bmp.Width div 2, r.Top, FGallery[i].Bmp);
    c.Brush.Style := bsClear;
    c.Font.Color := clBlack;
    ty := r.Top + FGallery[i].Bmp.Height + 3;
    s := Format('%d×%d', [FGallery[i].Mon.BW, FGallery[i].Mon.BH]);
    c.TextOut(cx - c.TextWidth(s) div 2, ty, s);
    s := FN[FGallery[i].Mon.Fmt];
    c.TextOut(cx - c.TextWidth(s) div 2, ty + c.TextHeight(s), s);
    c.Brush.Style := bsSolid;
  end;
end;

procedure TMainForm.GalleryClick(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  i: Integer;
begin
  for i := 0 to High(FGallery) do
    if PtInRect(FGallery[i].R, Point(X, Y)) then
    begin
      FSelMoniker := FGallery[i].Mon;
      FGalleryBox.Invalidate;
      Exit;
    end;
end;

// Ausgewaehlte Variante als PNG oder ICO speichern. Eine getippte Endung
// gewinnt gegen die Dialogauswahl, sonst wird die gewaehlte Endung
// angehaengt. Dateiname-Vorschlag aus DOS-Name und Icon-Groesse.
procedure TMainForm.DoSaveIcon(Sender: TObject);
var
  m: TMoniker;
  d: TSaveDialog;
  img: TRGBAImage;
  fn: string;
begin
  m := FSelMoniker;
  if (m = nil) or (FCurrent = nil) then
  begin
    MessageDlg(APP_NAME, 'Bitte zuerst eine Datei mit Icon auswählen.', mtInformation, [mbOK], 0);
    Exit;
  end;
  d := TSaveDialog.Create(Self);
  try
    d.Title := 'Icon speichern als';
    d.FileName := Format('%s_%dx%d', [ChangeFileExt(FCurrent.Name, ''), m.BW, m.BH]);
    d.Filter := 'PNG-Bild (*.png)|*.png|Windows-Icon (*.ico)|*.ico';
    d.FilterIndex := 1;
    d.Options := d.Options + [ofOverwritePrompt];
    if not d.Execute then Exit;
    fn := d.FileName;
    // a typed extension .png/.ico wins, otherwise the chosen file type
    if (LowerCase(ExtractFileExt(fn)) <> '.png') and (LowerCase(ExtractFileExt(fn)) <> '.ico') then
      if d.FilterIndex = 2 then fn := fn + '.ico' else fn := fn + '.png';
    img := MonikerImage(m);
    if LowerCase(ExtractFileExt(fn)) = '.ico' then SaveIco(img, fn) else SavePng(img, fn);
    FStatus.SimpleText := 'Icon gespeichert: ' + fn;
  finally
    d.Free;
  end;
end;

{ ---------------------------------------------------------------------------
  menu actions }

procedure TMainForm.DoQuit(Sender: TObject);
begin
  Close;
end;

// Ansicht-Schalter umlegen und neu einlesen. Aktualisieren behaelt die
// Auswahl ueber ihren Pfad, damit man nach F5 an derselben Stelle steht.
procedure TMainForm.DoToggle(Sender: TObject);
begin
  TMenuItem(Sender).Checked := not TMenuItem(Sender).Checked;
  Refresh;
end;

procedure TMainForm.DoRefresh(Sender: TObject);
var
  sel: string;
begin
  if FCurrent <> nil then sel := FCurrent.Path else sel := '';
  Refresh(sel);
end;

// Suche oeffnen: Wurzel ist die erkannte Installation, sonst der aktuelle
// Ordner. Das Suchfenster bekommt Rueckrufe fuer aktuellen Ordner und
// Sprungziel, damit es das Hauptfenster nicht kennen muss.
procedure TMainForm.OpenSearch(const Q: TSearchQuery);
var
  root: string;
begin
  root := FCtx.Root;
  if root = '' then root := FFolder;
  if root = '' then
  begin
    MessageDlg(APP_NAME, 'Bitte zuerst einen Ordner öffnen.', mtInformation, [mbOK], 0);
    Exit;
  end;
  TSearchForm.CreateSearch(Self, FCtx, root, @CurrentFolder, Q, @JumpTo).Show;
end;

procedure TMainForm.DoSearch(Sender: TObject);
begin
  OpenSearch(NewQuery);
end;

procedure TMainForm.DoShowTokenDB(Sender: TObject);
begin
  if FCtx.TokenDB = nil then
  begin
    MessageDlg(APP_NAME, 'Keine Token-Datenbank geladen.' + LineEnding +
      'Bitte einen Ordner einer GEOS-Installation öffnen oder über „Datei → Token-Datenbank wählen“ eine auswählen.',
      mtInformation, [mbOK], 0);
    Exit;
  end;
  TTokenForm.CreateFor(Self, FCtx.TokenDB, FCtx.TokenDBPath).Show;
end;

// Ordnerliste als CSV oder HTML exportieren. Vorher EnsureIcons, damit
// auch das letzte Icon aufgeloest ist, nicht nur die sichtbaren. Zeilen
// und Bilder laufen in parallelen Arrays gleicher Reihenfolge; CSV nimmt
// nur die Zeilen, HTML bettet die Icons mit ein.
procedure TMainForm.ExportList(const Kind: string);
var
  d: TSaveDialog;
  nm: string;
  rows: array of TCsvRow;
  imgs: array of TRGBAImage;
  has: array of Boolean;
  i: Integer;
  e: TEntry;
  mon: TMoniker;
begin
  if FFolder = '' then
  begin
    MessageDlg(APP_NAME, 'Bitte zuerst einen Ordner öffnen.', mtInformation, [mbOK], 0);
    Exit;
  end;
  nm := ExtractFileName(ExcludeTrailingPathDelimiter(FFolder));
  if nm = '' then nm := 'GeoViewPlus';
  d := TSaveDialog.Create(Self);
  try
    d.Title := 'Ordnerliste exportieren';
    d.FileName := nm + '.' + Kind;
    d.DefaultExt := Kind;
    d.Filter := UpperCase(Kind) + '|*.' + Kind;
    d.Options := d.Options + [ofOverwritePrompt];
    if not d.Execute then Exit;
    EnsureIcons;
    SetLength(rows, FEntries.Count);
    SetLength(imgs, FEntries.Count);
    SetLength(has, FEntries.Count);
    for i := 0 to FEntries.Count - 1 do
    begin
      e := FEntries[i];
      rows[i] := RowFor(e);
      if e.Owner <> nil then mon := e.Owner.BestIcon([1, 0, 2, 3]) else mon := nil;
      if mon <> nil then
      begin
        imgs[i] := MonikerImage(mon);
        has[i] := True;
      end
      else
      begin
        imgs[i] := e.Img;
        has[i] := e.HasImg;
      end;
    end;
    if Kind = 'csv' then WriteCsv(d.FileName, rows)
    else
      WriteHtml(d.FileName, 'GEOS-Ordner ' + FFolder, Format('%d Einträge · exportiert mit %s %s',
        [FEntries.Count, APP_NAME, APP_VERSION]), imgs, has, rows);
    FStatus.SimpleText := 'Exportiert: ' + d.FileName;
  finally
    d.Free;
  end;
end;

procedure TMainForm.DoExportCsv(Sender: TObject);
begin
  ExportList('csv');
end;

procedure TMainForm.DoExportHtml(Sender: TObject);
begin
  ExportList('html');
end;

type
  // Kleiner Helfer, weil der Export eine Methode als Fortschritts-Rueckruf
  // braucht. ProcessMessages haelt das Fenster waehrend des Exports
  // reaktionsfaehig und zeigt den Zaehler in der Statuszeile.
  TProgressHelper = class
    Status: TStatusBar;
    procedure Prog(K, N: Integer);
  end;

procedure TProgressHelper.Prog(K, N: Integer);
begin
  Status.SimpleText := Format('Exportiere Icons … %d von %d', [K, N]);
  Application.ProcessMessages;
end;

// Alle Icons der Token-Datenbank in einen Zielordner exportieren, auf
// Wunsch mit allen Varianten. Sanduhr-Cursor und Fortschritt, weil das
// viele Dateien sein koennen; am Ende Anzahl und Uebersichtsdateien melden.
procedure TMainForm.DoExportTokenDB(Sender: TObject);
var
  d: TSelectDirectoryDialog;
  all: Boolean;
  n: Integer;
  ph: TProgressHelper;
begin
  if FCtx.TokenDB = nil then
  begin
    MessageDlg(APP_NAME, 'Keine Token-Datenbank geladen.', mtInformation, [mbOK], 0);
    Exit;
  end;
  d := TSelectDirectoryDialog.Create(Self);
  try
    d.Title := 'Zielordner für die Icons wählen (am besten ein leerer Ordner)';
    if not d.Execute then Exit;
    all := MessageDlg(APP_NAME, 'Zusätzlich alle Icon-Varianten (Größen, Farbstufen) als eigene PNG-Dateien speichern?',
      mtConfirmation, [mbYes, mbNo], 0) = mrYes;
    Screen.Cursor := crHourGlass;
    ph := TProgressHelper.Create;
    try
      ph.Status := FStatus;
      n := ExportTokenDB(FCtx.TokenDB, d.FileName, all, @ph.Prog);
    finally
      ph.Free;
      Screen.Cursor := crDefault;
    end;
    FStatus.SimpleText := Format('%d Icons exportiert nach %s', [n, d.FileName]);
    MessageDlg(APP_NAME, Format('%d Icons als PNG und ICO gespeichert.', [n]) + LineEnding +
      'Übersicht: index.html und index.csv in' + LineEnding + d.FileName, mtInformation, [mbOK], 0);
  finally
    d.Free;
  end;
end;

// Explorer-Eintrag nur nach ausdruecklicher Bestaetigung und nur fuers
// eigene Benutzerkonto eintragen bzw. entfernen. Fehler werden mit der
// Originalmeldung gezeigt statt verschluckt.
procedure TMainForm.DoRegister(Sender: TObject);
begin
  if MessageDlg(APP_NAME, 'Im Kontextmenü des Windows-Explorers wird für Ordner und GEOS-Dateien ' +
    '(.GEO, .000–.003, .DB, .VM) der Eintrag „Mit GeoViewPlus öffnen“ angelegt (nur für dein Benutzerkonto).' +
    LineEnding + LineEnding + 'Befehl: ' + LaunchCommand + LineEnding + LineEnding + 'Fortfahren?',
    mtConfirmation, [mbYes, mbNo], 0) <> mrYes then Exit;
  try
    RegisterContextMenu;
    MessageDlg(APP_NAME, 'Eingetragen. Unter Windows 11 steht der Eintrag unter „Weitere Optionen anzeigen“.',
      mtInformation, [mbOK], 0);
  except
    on ex: Exception do
      MessageDlg(APP_NAME, 'Eintragen fehlgeschlagen:' + LineEnding + ex.Message, mtError, [mbOK], 0);
  end;
end;

procedure TMainForm.DoUnregister(Sender: TObject);
begin
  try
    UnregisterContextMenu;
    MessageDlg(APP_NAME, 'Der Eintrag wurde aus dem Explorer entfernt.', mtInformation, [mbOK], 0);
  except
    on ex: Exception do
      MessageDlg(APP_NAME, 'Entfernen fehlgeschlagen:' + LineEnding + ex.Message, mtError, [mbOK], 0);
  end;
end;

// Info-Dialog aus der Formular-Unit anzeigen; hier steht nur der Aufruf,
// damit das Hauptfenster keine Dialog-Details kennen muss.
procedure TMainForm.DoAbout(Sender: TObject);
begin
  ShowAbout(Self);
end;

end.
