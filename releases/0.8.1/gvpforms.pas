{ GeoViewPlus: search window, token database browser, about dialog.
  Möllerjaner (c) 2026 Johannes Möller }
unit gvpforms;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, SyncObjs, Forms, Controls, StdCtrls, ExtCtrls, ComCtrls, Dialogs, Graphics,
  geoscore, gvpimages, gvpcontext, gvpexport;

// Diese Unit enthält die Nebenfenster: Suche, Token-Datenbank-
// Browser und Info-Dialog. Alle Fenster werden im Code gebaut
// (keine .lfm-Dateien), damit alles an einer Stelle lesbar ist.
// CELL_W/CELL_H ist die feste Icon-Zelle in den Listen.
const
  APP_NAME = 'GeoViewPlus';
  APP_VERSION = '0.8.1';
  CELL_W = 52;
  CELL_H = 32;

type
  TJumpEvent = procedure(const APath: string) of object;
  TFolderFunc = function: string of object;

// Ein Suchtreffer: Pfad plus schon gelesener GEOS-Kopf, damit die
// Anzeige nichts erneut von der Platte lesen muss.
  THit = record
    Path: string;
    H: TGeosHeader;
  end;

// Suche im eigenen Thread, damit das Fenster bedienbar bleibt. Treffer
// landen in der Warteschlange HitQueue, durch Lock geschützt (Thread
// und Oberfläche greifen gleichzeitig zu). Count zählt geprüfte
// Dateien, Done meldet das Ende.
  TSearchThread = class(TThread)
  private
    FTop: string;
    FQuery: TSearchQuery;
    procedure Hit(const APath: string; const H: TGeosHeader);
    function StopFn: Boolean;
    procedure Prog(N: Integer);
  protected
    procedure Execute; override;
  public
    Lock: SyncObjs.TCriticalSection;
    HitQueue: array of THit;
    Count: Integer;
    Done: Boolean;
    constructor Create(const ATop: string; const AQuery: TSearchQuery);
    destructor Destroy; override;
  end;

// Suchfenster: Eingaben oben, Trefferliste darunter, Statuszeile unten.
// Ein Timer holt regelmäßig Treffer aus der Warteschlange in die Liste.
// FJump meldet den Doppelklick ans Hauptfenster, FFolderFn liefert den
// aktuellen Ordner als möglichen Suchbereich.
  TSearchForm = class(TForm)
  private
    FCtx: TGeosContext;
    FRoot: string;
    FFolderFn: TFolderFunc;
    FJump: TJumpEvent;
    FText, FToken, FCreator, FManuf: TEdit;
    FKind: TComboBox;
    FScopeInst, FScopeFolder: TRadioButton;
    FList: TListView;
    FImages: TImageList;
    FStatus: TStatusBar;
    FTimer: TTimer;
    FThread: TSearchThread;
    FTop: string;
    FResults: array of THit;
    FFound: Integer;
    procedure StartClick(Sender: TObject);
    procedure AsyncStart(Data: PtrInt);
    procedure CsvClick(Sender: TObject);
    procedure EditKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ListDbl(Sender: TObject);
    procedure ListKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Poll(Sender: TObject);
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure StopThread;
    function GetQuery: TSearchQuery;
  public
    constructor CreateSearch(AOwner: TComponent; ACtx: TGeosContext; const ARoot: string;
      AFolderFn: TFolderFunc; const Q: TSearchQuery; AJump: TJumpEvent);
    destructor Destroy; override;
  end;

// Token-Browser: zeigt alle Einträge der Token-Datenbank mit
// Icon. Gefüllt wird in kleinen Portionen per Timer, damit das
// Fenster sofort erscheint statt erst nach dem letzten Icon.
  TTokenForm = class(TForm)
  private
    FDB: TTokenDB;
    FList: TListView;
    FImages: TImageList;
    FItems: TTokenEntryList;
    FPos: Integer;
    FTimer: TTimer;
    procedure Fill(Sender: TObject);
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
  public
    constructor CreateFor(AOwner: TComponent; ADB: TTokenDB; const APath: string);
    destructor Destroy; override;
  end;

procedure ShowAbout(AOwner: TForm);
function CellBitmap(const Img: TRGBAImage): TBitmap;
function NewCellImageList(AOwner: TComponent): TImageList;
function SortTokens(DB: TTokenDB): TTokenEntryList;

implementation

uses
  LCLType;

// Das Logo liegt als PNG-Bytes in logo.inc und wird hier
// eingebunden, damit keine Bilddatei neben dem Programm nötig ist.
const
{$I logo.inc}

function CellBitmap(const Img: TRGBAImage): TBitmap;
begin
  Result := ToBitmap(FitCell(Img, CELL_W, CELL_H));
end;

function NewCellImageList(AOwner: TComponent): TImageList;
begin
  Result := TImageList.Create(AOwner);
  Result.Width := CELL_W;
  Result.Height := CELL_H;
end;

function SortTokens(DB: TTokenDB): TTokenEntryList;
begin
  Result := SortedEntries(DB);
end;

function AddColumn(LV: TListView; const Caption: string; W: Integer; Right: Boolean = False): TListColumn;
begin
  Result := LV.Columns.Add;
  Result.Caption := Caption;
  Result.Width := W;
  if Right then Result.Alignment := taRightJustify;
end;

{ ---------------------------------------------------------------------------
  search thread }

// Suchauftrag merken, Sperre anlegen und sofort loslaufen;
// FreeOnTerminate aus, weil das Fenster den Thread beim
// Schließen selbst stoppen und freigeben muss.
constructor TSearchThread.Create(const ATop: string; const AQuery: TSearchQuery);
begin
  FTop := ATop;
  FQuery := AQuery;
  Lock := SyncObjs.TCriticalSection.Create;
  FreeOnTerminate := False;
  inherited Create(False);
end;

destructor TSearchThread.Destroy;
begin
  Lock.Free;
  inherited Destroy;
end;

// Wird aus dem Such-Thread für jeden Treffer aufgerufen:
// Nur kurz unter Sperre in die Warteschlange legen und sofort
// weiter - die Oberfläche darf hier nicht angefasst werden.
procedure TSearchThread.Hit(const APath: string; const H: TGeosHeader);
var
  n: Integer;
begin
  Lock.Enter;
  try
    n := Length(HitQueue);
    SetLength(HitQueue, n + 1);
    HitQueue[n].Path := APath;
    HitQueue[n].H := H;
  finally
    Lock.Leave;
  end;
end;

// Rückfrage der Suche: Soll abgebrochen werden? Das ist genau
// das Terminated des Threads (Fenster zu oder neue Suche).
function TSearchThread.StopFn: Boolean;
begin
  Result := Terminated;
end;

// Fortschritt merken: so viele Dateien wurden schon geprüft;
// die Statuszeile liest den Wert beim nächsten Timer-Tick.
procedure TSearchThread.Prog(N: Integer);
begin
  Count := N;
end;

// Die eigentliche Suche (in geoscore) mit den drei Rückrufen
// Treffer/Stopp/Fortschritt. Fehler werden geschluckt, Done wird
// in jedem Fall gesetzt, damit die Anzeige sauber endet.
procedure TSearchThread.Execute;
begin
  try
    SearchFiles(FTop, FQuery, @Hit, @StopFn, @Prog);
  except
  end;
  Done := True;
end;

{ ---------------------------------------------------------------------------
  search window }

// Auswahl der Dateiart im Suchfenster; 'alle' bedeutet kein Filter.
const
  KINDS: array[0..6] of string = ('alle', 'Anwendungen', 'Treiber', 'Bibliotheken', 'Programme', 'Dokumente',
    'Daten');

// Suchfenster bauen: Panel mit Beschriftungen (Lbl) und Eingaben (Ed),
// vorbelegt aus Q; Art-Auswahl, Suchbereich (Installation/Ordner),
// Knöpfe Suchen/CSV; Liste füllt den Rest, Statuszeile erklärt die
// Eingaben. Mit Begriffen gestartet, sucht es per QueueAsyncCall selbst.
constructor TSearchForm.CreateSearch(AOwner: TComponent; ACtx: TGeosContext; const ARoot: string;
  AFolderFn: TFolderFunc; const Q: TSearchQuery; AJump: TJumpEvent);
var
  pnl, bp: TPanel;
  x: Integer;
  btn: TButton;
  k: string;

  function Lbl(const S: string; L, T: Integer): TLabel;
  begin
    Result := TLabel.Create(Self);
    Result.Parent := pnl;
    Result.Caption := S;
    Result.Left := L;
    Result.Top := T + 4;
  end;

  function Ed(const S: string; L, T, W: Integer): TEdit;
  begin
    Result := TEdit.Create(Self);
    Result.Parent := pnl;
    Result.Left := L;
    Result.Top := T;
    Result.Width := W;
    Result.Text := S;
    Result.OnKeyDown := @EditKey;
  end;

begin
  inherited CreateNew(AOwner);
  FCtx := ACtx;
  FRoot := ARoot;
  FFolderFn := AFolderFn;
  FJump := AJump;
  Caption := 'Suchen – ' + ARoot;
  Width := 980;
  Height := 600;
  Position := poOwnerFormCenter;
  OnClose := @FormClose;

  pnl := TPanel.Create(Self);
  pnl.Parent := Self;
  pnl.Align := alTop;
  pnl.Height := 104;
  pnl.BevelOuter := bvNone;

  Lbl('Name enthält:', 8, 8);
  FText := Ed(Q.Text, 100, 8, 200);
  Lbl('Token:', 312, 8);
  FToken := Ed(Q.Token, 360, 8, 60);
  Lbl('Ersteller:', 432, 8);
  FCreator := Ed(Q.Creator, 496, 8, 60);
  Lbl('Token-ID:', 568, 8);
  if Q.Manuf >= 0 then FManuf := Ed(IntToStr(Q.Manuf), 660, 8, 70) else FManuf := Ed('', 660, 8, 70);

  Lbl('Art:', 8, 42);
  FKind := TComboBox.Create(Self);
  FKind.Parent := pnl;
  FKind.Left := 100;
  FKind.Top := 42;
  FKind.Width := 130;
  FKind.Style := csDropDownList;
  for k in KINDS do FKind.Items.Add(k);
  FKind.ItemIndex := FKind.Items.IndexOf(Q.Kind);
  if FKind.ItemIndex < 0 then FKind.ItemIndex := 0;

  x := 100;
  FScopeInst := TRadioButton.Create(Self);
  FScopeInst.Parent := pnl;
  FScopeInst.Left := x;
  FScopeInst.Top := 76;
  FScopeInst.Caption := 'ganze Installation (' + ARoot + ')';
  FScopeInst.Checked := True;
  FScopeInst.AutoSize := True;
  FScopeFolder := TRadioButton.Create(Self);
  FScopeFolder.Parent := pnl;
  FScopeFolder.AnchorSideLeft.Control := FScopeInst;
  FScopeFolder.AnchorSideLeft.Side := asrRight;
  FScopeFolder.BorderSpacing.Left := 12;
  FScopeFolder.Top := 76;
  FScopeFolder.Caption := 'aktueller Ordner mit Unterordnern';
  FScopeFolder.AutoSize := True;

  bp := TPanel.Create(Self);
  bp.Parent := pnl;
  bp.Align := alRight;
  bp.BevelOuter := bvNone;
  bp.Width := 216;
  btn := TButton.Create(Self);
  btn.Parent := bp;
  btn.Caption := 'Suchen';
  btn.SetBounds(4, 8, 96, 60);
  btn.OnClick := @StartClick;
  btn := TButton.Create(Self);
  btn.Parent := bp;
  btn.Caption := 'Als CSV …';
  btn.SetBounds(108, 8, 100, 60);
  btn.OnClick := @CsvClick;

  FStatus := TStatusBar.Create(Self);
  FStatus.Parent := Self;
  FStatus.SimplePanel := True;
  FStatus.SimpleText := 'Suchbegriffe eingeben und „Suchen“ drücken. ' +
    'Token und Ersteller: genau 4 Zeichen, Groß-/Kleinschreibung zählt.';

  FImages := NewCellImageList(Self);
  FList := TListView.Create(Self);
  FList.Parent := Self;
  FList.Align := alClient;
  FList.BorderSpacing.Around := 8;
  FList.ViewStyle := vsReport;
  FList.ReadOnly := True;
  FList.RowSelect := True;
  FList.HideSelection := False;
  FList.SmallImages := FImages;
  AddColumn(FList, 'GEOS-Name', 260);
  AddColumn(FList, 'DOS-Name', 110);
  AddColumn(FList, 'Ordner', 230);
  AddColumn(FList, 'Typ', 150);
  AddColumn(FList, 'Token', 80);
  AddColumn(FList, 'Ersteller', 80);
  FList.OnDblClick := @ListDbl;
  FList.OnKeyDown := @ListKey;

  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 60;
  FTimer.OnTimer := @Poll;

  ActiveControl := FText;
  if (Q.Text <> '') or (Q.Token <> '') or (Q.Creator <> '') or (Q.Manuf >= 0) then
    Application.QueueAsyncCall(@AsyncStart, 0);
end;

// Offene Async-Aufrufe abmelden und den Such-Thread stoppen,
// bevor das Fenster verschwindet - sonst griffe er ins Leere.
destructor TSearchForm.Destroy;
begin
  Application.RemoveAsyncCalls(Self);
  StopThread;
  inherited Destroy;
end;

// Beim Schließen Suche stoppen und Fenster wirklich freigeben
// (caFree), statt es nur zu verstecken.
procedure TSearchForm.FormClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  StopThread;
  CloseAction := caFree;
end;

// Timer aus, Thread zum Anhalten auffordern und abwarten;
// erst dann freigeben, damit er keine Treffer mehr ablegt.
procedure TSearchForm.StopThread;
begin
  if FTimer <> nil then FTimer.Enabled := False;
  if FThread <> nil then
  begin
    FThread.Terminate;
    FThread.WaitFor;
    FreeAndNil(FThread);
  end;
end;

// Eingaben in eine Suchanfrage übersetzen: Leerzeichen an den
// Rändern weg, Token-ID nur übernehmen, wenn sie eine gültige
// Zahl ohne Vorzeichen ist - sonst gilt 'keine ID angegeben'.
function TSearchForm.GetQuery: TSearchQuery;
var
  m: Integer;
  s: string;
begin
  Result := NewQuery;
  Result.Text := Trim(FText.Text);
  Result.Token := Trim(FToken.Text);
  Result.Creator := Trim(FCreator.Text);
  s := Trim(FManuf.Text);
  if (s <> '') and TryStrToInt(s, m) and (m >= 0) and (Pos('-', s) = 0) and (Pos('+', s) = 0) then
    Result.Manuf := m;
  Result.Kind := FKind.Text;
end;

// Eingabetaste in einem Feld startet die Suche wie der Knopf;
// Key auf 0 setzen, damit kein Piepton/Weiterreichen folgt.
procedure TSearchForm.EditKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    Key := 0;
    StartClick(nil);
  end;
end;

procedure TSearchForm.AsyncStart(Data: PtrInt);
begin
  StartClick(nil);
end;

// Suche starten: Ohne jeden Begriff erst nachfragen, weil dann
// alle GEOS-Dateien gelistet würden. Alten Lauf stoppen,
// Suchbereich bestimmen (Installation oder aktueller Ordner),
// Liste und Bilder leeren und neuen Thread plus Timer starten.
procedure TSearchForm.StartClick(Sender: TObject);
var
  q: TSearchQuery;
  f: string;
begin
  q := GetQuery;
  if (q.Text = '') and (q.Token = '') and (q.Creator = '') and (q.Manuf < 0) and (q.Kind = 'alle') then
    if MessageDlg(APP_NAME, 'Ohne Suchbegriff werden alle GEOS-Dateien gelistet. Trotzdem suchen?',
      mtConfirmation, [mbYes, mbNo], 0) <> mrYes then Exit;
  StopThread;
  FTop := FRoot;
  if FScopeFolder.Checked and Assigned(FFolderFn) then
  begin
    f := FFolderFn();
    if f <> '' then FTop := f;
  end;
  FList.Items.Clear;
  FImages.Clear;
  FResults := nil;
  FFound := 0;
  FThread := TSearchThread.Create(FTop, q);
  FTimer.Enabled := True;
end;

// Timer-Tick: höchstens 40 Treffer unter Sperre aus der Warteschlange
// holen (Rest nächster Tick), damit die Oberfläche flüssig bleibt.
// Zeile mit Namen, Ordner relativ zum Suchbereich, Typ, Token/Erstel-
// ler; it.Data merkt den FResults-Index. Icon über FCtx.Resolve,
// Fehler lassen die Zeile ohne Bild. Am Ende Timer aus, Zahl anzeigen.
procedure TSearchForm.Poll(Sender: TObject);
var
  batch: array of THit;
  i, n, idx: Integer;
  it: TListItem;
  h: TGeosHeader;
  own: TIconSet;
  mon: TMoniker;
  src, rel, dir: string;
  bmp: TBitmap;
  done: Boolean;
begin
  if FThread = nil then Exit;
  done := FThread.Done;
  FThread.Lock.Enter;
  try
    n := Length(FThread.HitQueue);
    if n > 40 then n := 40;
    SetLength(batch, n);
    for i := 0 to n - 1 do batch[i] := FThread.HitQueue[i];
    if n > 0 then FThread.HitQueue := Copy(FThread.HitQueue, n, MaxInt);
  finally
    FThread.Lock.Leave;
  end;
  FList.Items.BeginUpdate;
  try
    for i := 0 to n - 1 do
    begin
      h := batch[i].H;
      Inc(FFound);
      SetLength(FResults, Length(FResults) + 1);
      FResults[High(FResults)] := batch[i];
      it := FList.Items.Add;
      if h.LongName <> '' then it.Caption := h.LongName else it.Caption := ExtractFileName(batch[i].Path);
      it.SubItems.Add(ExtractFileName(batch[i].Path));
      dir := ExtractFileDir(batch[i].Path);
      rel := ExtractRelativePath(IncludeTrailingPathDelimiter(FTop), IncludeTrailingPathDelimiter(dir));
      rel := ExcludeTrailingPathDelimiter(rel);
      if rel = '' then rel := '.';
      it.SubItems.Add(rel);
      it.SubItems.Add(IntToStr(h.Version) + '.x · ' + h.KindName);
      if h.TokenTrim <> '' then it.SubItems.Add(h.TokenTrim + '/' + IntToStr(h.TokenManuf)) else it.SubItems.Add('');
      if h.CreatorTrim <> '' then it.SubItems.Add(h.CreatorTrim + '/' + IntToStr(h.CreatorManuf))
      else it.SubItems.Add('');
      it.Data := Pointer(PtrUInt(High(FResults)));
      try
        own := FCtx.Resolve(batch[i].Path, h, src);
        if own <> nil then mon := own.BestIcon([1, 0, 2, 3]) else mon := nil;
        if mon <> nil then
        begin
          bmp := CellBitmap(MonikerImage(mon));
          try
            idx := FImages.Add(bmp, nil);
          finally
            bmp.Free;
          end;
          it.ImageIndex := idx;
        end;
      except
      end;
    end;
  finally
    FList.Items.EndUpdate;
  end;
  if done and (Length(FThread.HitQueue) = 0) then
  begin
    FTimer.Enabled := False;
    FStatus.SimpleText := Format('%d Treffer in %s. Doppelklick zeigt die Datei im Hauptfenster.', [FFound, FTop]);
    Exit;
  end;
  FStatus.SimpleText := Format('Suche … %d Dateien geprüft, %d Treffer', [FThread.Count, FFound]);
end;

// Treffer als CSV speichern: Ohne Treffer nur ein Hinweis.
// Sonst Dateidialog, dann je Zeile einen vorübergehenden TEntry
// aus Treffer und Dateidaten (Größe/Zeit) bauen und RowFor die
// Export-Zeile machen lassen - dieselbe Logik wie im Hauptfenster.
procedure TSearchForm.CsvClick(Sender: TObject);
var
  dlg: TSaveDialog;
  rows: array of TCsvRow;
  i: Integer;
  e: TEntry;
  hit: THit;
  sr: TSearchRec;
begin
  if FList.Items.Count = 0 then
  begin
    MessageDlg(APP_NAME, 'Keine Treffer zum Exportieren.', mtInformation, [mbOK], 0);
    Exit;
  end;
  dlg := TSaveDialog.Create(Self);
  try
    dlg.Title := 'Treffer als CSV speichern';
    dlg.FileName := 'GeoViewPlus_Suche.csv';
    dlg.DefaultExt := 'csv';
    dlg.Filter := 'CSV|*.csv';
    dlg.Options := dlg.Options + [ofOverwritePrompt];
    if not dlg.Execute then Exit;
    SetLength(rows, FList.Items.Count);
    for i := 0 to FList.Items.Count - 1 do
    begin
      hit := FResults[PtrUInt(FList.Items[i].Data)];
      e := TEntry.Create;
      try
        e.Name := ExtractFileName(hit.Path);
        if hit.H.LongName <> '' then e.Long := hit.H.LongName else e.Long := e.Name;
        e.HasHeader := True;
        e.Header := hit.H;
        if FindFirst(hit.Path, faAnyFile, sr) = 0 then
        begin
          e.HasSize := True;
          e.Size := sr.Size;
          e.HasTime := True;
          e.MTime := FileDateToDateTime(sr.Time);
          FindClose(sr);
        end;
        rows[i] := RowFor(e, ExtractFileDir(hit.Path));
      finally
        e.Free;
      end;
    end;
    WriteCsv(dlg.FileName, rows);
    FStatus.SimpleText := Format('%d Treffer gespeichert: %s', [Length(rows), dlg.FileName]);
  finally
    dlg.Free;
  end;
end;

// Doppelklick: Hauptfenster per FJump zur Datei springen lassen;
// das Suchfenster bleibt offen.
procedure TSearchForm.ListDbl(Sender: TObject);
begin
  if (FList.Selected <> nil) and Assigned(FJump) then
    FJump(FResults[PtrUInt(FList.Selected.Data)].Path);
end;

procedure TSearchForm.ListKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    Key := 0;
    ListDbl(nil);
  end;
end;

{ ---------------------------------------------------------------------------
  token database browser }

// Token-Browser aufbauen: Liste mit Name, Token, ID und Anzahl
// der Icon-Varianten. Die Einträge kommen sortiert herein;
// der Timer mit 1 ms füllt sie in Portionen (Fill).
constructor TTokenForm.CreateFor(AOwner: TComponent; ADB: TTokenDB; const APath: string);
begin
  inherited CreateNew(AOwner);
  FDB := ADB;
  Caption := 'Token-Datenbank – ' + APath;
  Width := 720;
  Height := 600;
  Position := poOwnerFormCenter;
  OnClose := @FormClose;
  FImages := NewCellImageList(Self);
  FList := TListView.Create(Self);
  FList.Parent := Self;
  FList.Align := alClient;
  FList.ViewStyle := vsReport;
  FList.ReadOnly := True;
  FList.RowSelect := True;
  FList.SmallImages := FImages;
  AddColumn(FList, 'Name', 280);
  AddColumn(FList, 'Token-Zeichen', 100);
  AddColumn(FList, 'Token-ID', 80);
  AddColumn(FList, 'Icon-Varianten', 200);
  FItems := SortTokens(ADB);
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 1;
  FTimer.OnTimer := @Fill;
end;

destructor TTokenForm.Destroy;
begin
  FItems.Free;
  inherited Destroy;
end;

procedure TTokenForm.FormClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  FTimer.Enabled := False;
  CloseAction := caFree;
end;

// Je Timer-Tick 40 Einträge eintragen, damit das Fenster nicht
// hängt, während hunderte Icons gezeichnet werden. Gezählt
// werden nur echte Grafiken; das beste Icon kommt in die Zelle.
// Sind alle drin, schaltet sich der Timer selbst ab.
procedure TTokenForm.Fill(Sender: TObject);
var
  k, n, g: Integer;
  e: TTokenEntry;
  mon, m: TMoniker;
  it: TListItem;
  bmp: TBitmap;
begin
  FList.Items.BeginUpdate;
  try
    for k := FPos to FPos + 39 do
    begin
      if k >= FItems.Count then Break;
      e := FItems[k];
      it := FList.Items.Add;
      if e.Name <> '' then it.Caption := e.Name else it.Caption := '–';
      it.SubItems.Add(e.Token);
      it.SubItems.Add(IntToStr(e.Manuf));
      g := 0;
      for m in e.Monikers do
        if m.IsGraphic then Inc(g);
      it.SubItems.Add(IntToStr(g) + ' Grafiken');
      mon := e.BestIcon([1, 0, 2, 3]);
      if mon <> nil then
      begin
        bmp := CellBitmap(MonikerImage(mon));
        try
          n := FImages.Add(bmp, nil);
        finally
          bmp.Free;
        end;
        it.ImageIndex := n;
      end;
    end;
  finally
    FList.Items.EndUpdate;
  end;
  Inc(FPos, 40);
  if FPos >= FItems.Count then FTimer.Enabled := False;
end;

{ ---------------------------------------------------------------------------
  about }

// Info-Dialog von Hand: Logo links, Titel/Text rechts, Schließen-Knopf
// unten rechts (Default+Cancel: Eingabe/Esc). AutoSize lässt das Fenster
// mit dem Text wachsen; Logo-Fehler lässt die Stelle leer statt den
// Dialog zu verhindern. ShowModal wartet, dann immer freigeben.
// Info-Dialog von Hand: Logo links, Titel/Text rechts, Schließen-Knopf
// unten rechts (Default+Cancel: Eingabe/Esc). AutoSize lässt das Fenster
// mit dem Text wachsen; Logo-Fehler lässt die Stelle leer statt den
// Dialog zu verhindern. ShowModal wartet, dann immer freigeben.
procedure ShowAbout(AOwner: TForm);
var
  d: TForm;
  img: TImage;
  title, text: TLabel;
  btn: TButton;
  png: TPortableNetworkGraphic;
begin
  d := TForm.CreateNew(AOwner);
  try
    d.Caption := 'Über ' + APP_NAME;
    d.BorderStyle := bsDialog;
    d.Position := poOwnerFormCenter;
    d.AutoSize := True;
    d.BorderSpacing.Around := 14;

    img := TImage.Create(d);
    img.Parent := d;
    img.SetBounds(14, 14, 104, 104);
    try
      png := LoadPngImage(LOGO_PNG);
      try
        img.Picture.Assign(png);
      finally
        png.Free;
      end;
    except
    end;

    title := TLabel.Create(d);
    title.Parent := d;
    title.Caption := APP_NAME + ' ' + APP_VERSION;
    title.Font.Size := 15;
    title.Font.Style := [fsBold];
    title.Left := 132;
    title.Top := 14;

    text := TLabel.Create(d);
    text.Parent := d;
    text.Left := 132;
    text.AnchorSideTop.Control := title;
    text.AnchorSideTop.Side := asrBottom;
    text.BorderSpacing.Top := 7;
    text.Caption := 'GEOS / GeoWorks File Information Viewer' + LineEnding + ' ' + LineEnding +
      'Erweiterte Neuimplementierung des klassischen' + LineEnding +
      'GeoView von Rainer Bettsteller (RABE-Soft, 2000/2001).' + LineEnding + ' ' + LineEnding +
      'Unterstützt GeoWorks 1.x, GEOS 2.x und FreeGEOS.' + LineEnding +
      'Icons werden direkt aus den Apps gelesen, Dokument-Icons' + LineEnding +
      'aus der erzeugenden App, sonst aus der Token-Datenbank.' + LineEnding + ' ' + LineEnding +
      'Entwickelt zum 25. Geithainer PC/GEOS-Treffen' + LineEnding +
      '2026 in Syhra.' + LineEnding + ' ' + LineEnding +
      'Projektleitung und Weiterentwicklung: Johannes Möller' + LineEnding +
      'KI-Unterstützung: ChatGPT (OpenAI), Grok (xAI) und Claude (Anthropic)' + LineEnding + ' ' + LineEnding +
      'Möllerjaner © 2026 Johannes Möller';

    btn := TButton.Create(d);
    btn.Parent := d;
    btn.Caption := 'Schließen';
    btn.ModalResult := mrOK;
    btn.Cancel := True;
    btn.Default := True;
    btn.AutoSize := True;
    btn.AnchorSideTop.Control := text;
    btn.AnchorSideTop.Side := asrBottom;
    btn.BorderSpacing.Top := 12;
    btn.AnchorSideRight.Control := text;
    btn.AnchorSideRight.Side := asrBottom;
    btn.Anchors := [akTop, akRight];
    d.ShowModal;
  finally
    d.Free;
  end;
end;

end.
