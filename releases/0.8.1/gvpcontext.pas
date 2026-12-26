{ GeoViewPlus: installation context (token database + application index)
  and the entries shown in the file list.
  Möllerjaner (c) 2026 Johannes Möller }
unit gvpcontext;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fgl, geoscore, gvpimages;

// Installations-Kontext: Wo ist die GEOS-Installation, welche Token-
// Datenbank gilt, welche Apps gibt es (für Dokument-Icons)? TEntry
// bündelt alles über eine Listenzeile, damit die Oberfläche nichts
// erneut lesen muss. DirName gehört dem Eintrag, Owner nicht (Cache).
type
  { one row of the file list }
  TEntry = class
  public
    Path: string;
    IsDir: Boolean;
    HasHeader: Boolean;
    Header: TGeosHeader;
    DirName: TDirName;              // owned
    HasLink: Boolean;
    Link: TGeosLink;
    Name: string;                   // DOS name
    Long: string;                   // shown name
    Install: string;                // '' or 'GeoWorks 1.x' / 'GEOS 2.x / FreeGEOS'
    HasSize: Boolean;
    Size: Int64;
    HasTime: Boolean;
    MTime: TDateTime;
    HasPos: Boolean;
    PosX, PosY: Integer;
    Resolved: Boolean;
    Owner: TIconSet;                // not owned (token DB or icon cache)
    Source: string;
    HasImg: Boolean;
    Img: TRGBAImage;
    Cols: array[0..5] of string;    // DOS-Name, Typ, Token, Ersteller, Größe, Geändert
    Item: TObject;                  // list view item
    ImgIndex: Integer;
    destructor Destroy; override;
  end;
  TEntryList = specialize TFPGObjectList<TEntry>;

// Der Index-Thread durchsucht im Hintergrund den WORLD-Ordner nach
// Programmen. Warum ein Thread: Das kann bei großen Installationen
// dauern und darf das Fenster nicht einfrieren. FGen (Generation)
// verrät ihm, ob sein Ergebnis noch zum aktuellen Ordner gehört.
  TGeosContext = class;

  TIndexThread = class(TThread)
  private
    FCtx: TGeosContext;
    FFolder: string;
    FGen: Integer;
    FApps: TStringList;
    procedure Finish;
  protected
    procedure Execute; override;
  public
    Count: Integer;
    OnDone: TNotifyEvent;
    constructor Create(ACtx: TGeosContext; const AFolder: string; AGen: Integer);
    destructor Destroy; override;
  end;

  TGeosContext = class
  private
    FKey: string;
    FIcons: TStringList;
    FThread: TIndexThread;
    FOnIndexDone: TNotifyEvent;
    procedure IndexDone(Sender: TObject);
  public
    Root: string;
    TokenDB: TTokenDB;
    TokenDBPath: string;
    Apps: TStringList;              // "token#1manuf" -> path, in order found
    Generation: Integer;
    IndexDoneFlag: Boolean;
    constructor Create;
    destructor Destroy; override;
    class function FindRoot(const Folder: string): string;
    function OpenFor(const Folder: string): Boolean;
    procedure StartIndex(const Folder: string; OnDone: TNotifyEvent);
    procedure StopIndex;
    function IndexCount: Integer;
    function IndexRunning: Boolean;
    procedure LoadTokenDB(const APath: string);
    function GeodeIcons(const APath: string): TGeodeIcons;
    function FindApp(const Tok: string; Manuf: Integer; AnyManuf: Boolean = True): string;
    function Resolve(const APath: string; const H: TGeosHeader; out Source: string): TIconSet;
    function ResolveLink(const L: TGeosLink; out Source: string): TIconSet;
    function LinkTarget(const L: TGeosLink): string;
    function Standard(const TypeName: string): TIconSet;
  end;

// Freie Helfer der Unit: InstallKind erkennt die GEOS-Generation,
// ReadHead liest nur den Dateikopf, FmtSize/FmtMTime formatieren
// für die Anzeige, TrimZ putzt Token-Texte, AppKey baut den
// Schlüssel für das App-Verzeichnis.
function InstallKind(const Folder: string): string;
function ReadHead(const APath: string; N: Integer = $110): TBytes;
function FmtSize(N: Int64): string;
function FmtMTime(T: TDateTime): string;
function TrimZ(const S: string): string;
function AppKey(const Tok: string; Manuf: Integer): string;

implementation

uses
  LazUTF8, LazFileUtils;

function TrimZ(const S: string): string;
begin
  Result := S;
  while (Result <> '') and (Result[Length(Result)] in [#0, ' ']) do Delete(Result, Length(Result), 1);
  while (Result <> '') and (Result[1] in [#0, ' ']) do Delete(Result, 1, 1);
end;

function AppKey(const Tok: string; Manuf: Integer): string;
begin
  Result := Tok + #1 + IntToStr(Manuf);
end;

function ReadHead(const APath: string; N: Integer): TBytes;
begin
  Result := LoadFile(APath, N);
end;

function FmtSize(N: Int64): string;
var
  s: string;
  i: Integer;
begin
  s := IntToStr(N);
  Result := '';
  for i := 1 to Length(s) do
  begin
    if (i > 1) and ((Length(s) - i + 1) mod 3 = 0) then Result := Result + '.';
    Result := Result + s[i];
  end;
end;

function FmtMTime(T: TDateTime): string;
begin
  Result := FormatDateTime('dd"."mm"."yyyy hh":"nn', T);
end;

// Installationsart am Signatur-Byte der Token-Datenbank erkennen:
// SIG_V1 bedeutet GeoWorks 1.x, sonst GEOS 2.x/FreeGEOS. Ohne
// Datenbank ist es keine (erkennbare) Installation: leerer Text.
function InstallKind(const Folder: string): string;
var
  db: string;
begin
  Result := '';
  db := FindTokenDB(Folder);
  if db = '' then Exit;
  if HasSig(ReadHead(db, 4), SIG_V1) then Result := 'GeoWorks 1.x' else Result := 'GEOS 2.x / FreeGEOS';
end;

{ TEntry }

destructor TEntry.Destroy;
begin
  DirName.Free;
  inherited Destroy;
end;

{ TIndexThread }

// Thread sofort starten (inherited Create(False)), aber nicht
// selbst freigeben (FreeOnTerminate aus), weil der Kontext ihn
// beim Ordnerwechsel gezielt stoppen und abwarten muss.
constructor TIndexThread.Create(ACtx: TGeosContext; const AFolder: string; AGen: Integer);
begin
  FCtx := ACtx;
  FFolder := AFolder;
  FGen := AGen;
  FApps := TStringList.Create;
  FreeOnTerminate := False;
  inherited Create(False);
end;

destructor TIndexThread.Destroy;
begin
  FApps.Free;
  inherited Destroy;
end;

// WORLD-Ordner rekursiv durchsuchen, sonst nur den aktuellen Ordner
// flach. Scan sammelt Dateien/Ordner getrennt und sortiert (stabiles
// Ergebnis); nur .geo-Programme mit gültigem Kopf kommen ins Verzeich-
// nis, je Token die erste App. Count zählt für den Fortschritt.
// Terminated/neue Generation bricht sofort ab (kein Überschreiben).
procedure TIndexThread.Execute;

  procedure Scan(const Dir: string; Recursive: Boolean);
  var
    sr: TSearchRec;
    files, dirs: TStringList;
    i: Integer;
    p: string;
    h: TGeosHeader;
  begin
    files := TStringList.Create;
    dirs := TStringList.Create;
    try
      if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*', faAnyFile or faDirectory, sr) = 0 then
      try
        repeat
          if (sr.Name = '.') or (sr.Name = '..') then Continue;
          if sr.Attr and faDirectory <> 0 then dirs.Add(sr.Name) else files.Add(sr.Name);
        until FindNext(sr) <> 0;
      finally
        FindClose(sr);
      end;
      files.Sort;
      dirs.Sort;
      for i := 0 to files.Count - 1 do
      begin
        if Terminated or (FGen <> FCtx.Generation) then Exit;
        if LowerCase(ExtractFileExt(files[i])) = '.geo' then
        begin
          p := IncludeTrailingPathDelimiter(Dir) + files[i];
          h := ParseHeader(ReadHead(p));
          if h.Valid and (Copy(h.TypeName, 1, 8) = 'Programm') then
            if FApps.IndexOfName(AppKey(h.Token, h.TokenManuf)) < 0 then
              FApps.Add(AppKey(h.Token, h.TokenManuf) + #2 + p);
          Inc(Count);
        end;
      end;
      if Recursive then
        for i := 0 to dirs.Count - 1 do
        begin
          if Terminated then Exit;
          Scan(IncludeTrailingPathDelimiter(Dir) + dirs[i], True);
        end;
    finally
      files.Free;
      dirs.Free;
    end;
  end;

var
  sr: TSearchRec;
  world: string;
begin
  FApps.NameValueSeparator := #2;
  try
    if FCtx.Root <> '' then
    begin
      world := '';
      if FindFirst(IncludeTrailingPathDelimiter(FCtx.Root) + '*', faDirectory, sr) = 0 then
      begin
        repeat
          if (UpperCase(sr.Name) = 'WORLD') and (sr.Attr and faDirectory <> 0) then
            world := IncludeTrailingPathDelimiter(FCtx.Root) + sr.Name;
        until (world <> '') or (FindNext(sr) <> 0);
        FindClose(sr);
      end;
      if world <> '' then Scan(world, True) else Scan(FCtx.Root, False);
    end
    else
      Scan(FFolder, False);
  except
    // unreadable folders: keep what was found
  end;
  if not Terminated then Synchronize(@Finish);
end;

// Läuft per Synchronize im Haupt-Thread: Erst hier darf das
// Ergebnis in den Kontext übernommen und die Oberfläche
// benachrichtigt werden. Ist die Generation veraltet, wird das
// Ergebnis verworfen statt falsch angezeigt.
procedure TIndexThread.Finish;
var
  i: Integer;
begin
  if FGen <> FCtx.Generation then Exit;
  FCtx.Apps.Clear;
  for i := 0 to FApps.Count - 1 do
    FCtx.Apps.Add(FApps.Names[i] + #2 + FApps.ValueFromIndex[i]);
  FCtx.IndexDoneFlag := True;
  if Assigned(OnDone) then OnDone(Self);
end;

{ TGeosContext }

// Apps: Token-Schlüssel -> Programmpfad, #2 trennt Name und Wert
// (#1 steckt schon im Schlüssel). FIcons ist der Cache der aus
// Geoden gelesenen Icons, sortiert für schnelle Suche und mit
// OwnsObjects, damit er seine Einträge selbst freigibt.
constructor TGeosContext.Create;
begin
  Apps := TStringList.Create;
  Apps.NameValueSeparator := #2;
  FIcons := TStringList.Create;
  FIcons.Sorted := True;
  FIcons.OwnsObjects := True;
end;

// Erst den Thread stoppen, dann Caches und Datenbank freigeben -
// in dieser Reihenfolge, damit der Thread nichts mehr anfasst,
// was schon weg ist.
destructor TGeosContext.Destroy;
begin
  StopIndex;
  FIcons.Free;
  Apps.Free;
  TokenDB.Free;
  inherited Destroy;
end;

// Installationswurzel finden: Vom Ordner aus nach oben steigen,
// bis eine Token-Datenbank oder eine GEOS.INI auftaucht. So
// funktioniert die Erkennung auch tief in Unterordnern. An der
// Laufwerkswurzel angekommen: leer zurückgeben.
class function TGeosContext.FindRoot(const Folder: string): string;
var
  cur, parent: string;
begin
  cur := ExcludeTrailingPathDelimiter(ExpandFileName(Folder));
  while True do
  begin
    if (FindTokenDB(cur) <> '') or FileExists(IncludeTrailingPathDelimiter(cur) + 'GEOS.INI') or
      FileExists(IncludeTrailingPathDelimiter(cur) + 'geos.ini') then
      Exit(cur);
    parent := ExcludeTrailingPathDelimiter(ExtractFileDir(cur));
    if (parent = cur) or (parent = '') then Exit('');
    cur := parent;
  end;
end;

// Kontext auf einen Ordner einstellen. Der Schlüssel (R+Wurzel oder
// F+Ordner) spart Arbeit: Gleiche Installation = Index/Cache bleiben
// gültig. Bei Wechsel Generation erhöhen (alte Threads ungültig),
// Verzeichnis/Cache leeren, Token-DB neu laden.
function TGeosContext.OpenFor(const Folder: string): Boolean;
var
  r, key: string;
begin
  r := FindRoot(Folder);
  if r <> '' then key := 'R' + r else key := 'F' + ExpandFileName(Folder);
  if key = FKey then Exit(False);
  FKey := key;
  Root := r;
  Inc(Generation);
  Apps.Clear;
  FIcons.Clear;
  IndexDoneFlag := False;
  if r <> '' then LoadTokenDB(FindTokenDB(r)) else LoadTokenDB('');
  Result := True;
end;

procedure TGeosContext.IndexDone(Sender: TObject);
begin
  if Assigned(FOnIndexDone) then FOnIndexDone(Self);
end;

// Index-Thread anhalten und wirklich abwarten (WaitFor), bevor
// weitergemacht wird; die Rückmeldung wird vorher abgeklemmt,
// damit kein veraltetes 'fertig' mehr ankommt.
procedure TGeosContext.StopIndex;
begin
  FOnIndexDone := nil;
  if FThread <> nil then
  begin
    FThread.Terminate;
    FThread.WaitFor;
    FreeAndNil(FThread);
  end;
end;

// Neuen Indexlauf starten; ein laufender wird vorher gestoppt,
// damit nie zwei Threads gleichzeitig dasselbe Verzeichnis füllen.
procedure TGeosContext.StartIndex(const Folder: string; OnDone: TNotifyEvent);
begin
  StopIndex;
  FOnIndexDone := OnDone;
  FThread := TIndexThread.Create(Self, Folder, Generation);
  FThread.OnDone := @IndexDone;
end;

function TGeosContext.IndexCount: Integer;
begin
  if FThread <> nil then Result := FThread.Count else Result := 0;
end;

function TGeosContext.IndexRunning: Boolean;
begin
  Result := (FThread <> nil) and not FThread.Finished and not IndexDoneFlag;
end;

// Token-Datenbank laden; Fehler (kaputte Datei) werden geschluckt
// und lassen TokenDB leer - das Programm arbeitet dann mit
// Standard-Icons weiter statt abzustürzen.
procedure TGeosContext.LoadTokenDB(const APath: string);
begin
  FreeAndNil(TokenDB);
  TokenDBPath := '';
  if APath = '' then Exit;
  try
    TokenDB := TTokenDB.Create(APath);
    TokenDBPath := APath;
  except
    FreeAndNil(TokenDB);
  end;
end;

// Icons einer Geode mit Cache: Jede Datei wird nur einmal gelesen
// und zerlegt, auch wenn viele Dokumente dieselbe App brauchen.
// Auch ein Fehlschlag (nil) wird gemerkt, damit nicht bei jeder
// Zeile erneut vergeblich gelesen wird.
function TGeosContext.GeodeIcons(const APath: string): TGeodeIcons;
var
  i: Integer;
  gi: TGeodeIcons;
begin
  i := FIcons.IndexOf(APath);
  if i >= 0 then Exit(TGeodeIcons(FIcons.Objects[i]));
  try
    gi := ClassifyGeodeIcons(LoadFile(APath));
  except
    gi := nil;
  end;
  FIcons.AddObject(APath, gi);
  Result := gi;
end;

// Programm zu einem Token suchen: erst exakt mit Hersteller-ID,
// auf Wunsch (AnyManuf) auch mit beliebiger ID - manche Dokumente
// tragen eine andere ID als die installierte App.
function TGeosContext.FindApp(const Tok: string; Manuf: Integer; AnyManuf: Boolean): string;
var
  i: Integer;
  k: string;
begin
  i := Apps.IndexOfName(AppKey(Tok, Manuf));
  if i >= 0 then Exit(Apps.ValueFromIndex[i]);
  Result := '';
  if not AnyManuf then Exit;
  k := Tok + #1;
  for i := 0 to Apps.Count - 1 do
    if Copy(Apps.Names[i], 1, Length(k)) = k then Exit(Apps.ValueFromIndex[i]);
end;

// Standard-Icon aus der Token-Datenbank je Dateityp: gAPP für
// Programme, gDAT für Dokumente, FLDR für Ordner, sonst FILE.
// Nur zurückgeben, wenn es auch ein brauchbares Bild hat.
function TGeosContext.Standard(const TypeName: string): TIconSet;
var
  tok: string;
  e: TTokenEntry;
begin
  Result := nil;
  if TokenDB = nil then Exit;
  if TypeName = 'Programm (Geode)' then tok := 'gAPP'
  else if TypeName = 'Dokument (VM-Datei)' then tok := 'gDAT'
  else if TypeName = 'Verzeichnis' then tok := 'FLDR'
  else tok := 'FILE';
  e := TokenDB.Lookup(tok);
  if (e <> nil) and (e.BestIconDefault <> nil) then Result := e;
end;

// Icon-Quelle, beste zuerst: 1. Programme: eigenes Icon aus der Datei.
// 2. Dokumente: Dokument-Icon aus der erzeugenden App (Creator-Token
// -> App im Index -> deren Icon-Liste). 3. Token-Datenbank.
// 4. Standard-Icon. Source beschreibt die Herkunft für Anzeige/Export.
function TGeosContext.Resolve(const APath: string; const H: TGeosHeader; out Source: string): TIconSet;
var
  gi: TGeodeIcons;
  app: string;
  l: TGeodeIconList;
  e: TTokenEntry;
begin
  if Copy(H.TypeName, 1, 8) = 'Programm' then
  begin
    gi := GeodeIcons(APath);
    if (gi <> nil) and (gi.App <> nil) and (gi.App.BestIconDefault <> nil) then
    begin
      if H.IsApplication then Source := 'aus der App selbst' else Source := 'aus der Datei selbst';
      Exit(gi.App);
    end;
  end
  else if TrimZ(H.Creator) <> '' then
  begin
    app := FindApp(H.Creator, H.CreatorManuf);
    if app <> '' then
    begin
      gi := GeodeIcons(app);
      if gi <> nil then l := gi.ForToken(H.Token, H.TokenManuf) else l := nil;
      if (l <> nil) and (l.BestIconDefault <> nil) then
      begin
        Source := 'Dokument-Icon aus ' + ExtractFileName(app);
        Exit(l);
      end;
    end;
  end;
  if (TokenDB <> nil) and (TrimZ(H.Token) <> '') then
  begin
    e := TokenDB.Lookup(H.Token, H.TokenManuf);
    if (e <> nil) and (e.BestIconDefault <> nil) then
    begin
      Source := 'aus der Token-Datenbank';
      Exit(e);
    end;
  end;
  Source := 'Standard-Icon';
  Result := Standard(H.TypeName);
end;

// Wie Resolve, aber für Verknüpfungen: Ziel-App über den Token
// finden (hier exakt mit Hersteller-ID, AnyManuf aus), sonst
// Token-Datenbank, sonst Standard je nach Ordner/Datei.
function TGeosContext.ResolveLink(const L: TGeosLink; out Source: string): TIconSet;
var
  app: string;
  gi: TGeodeIcons;
  e: TTokenEntry;
begin
  app := FindApp(L.Token, L.TokenManuf, False);
  if (app <> '') and not L.IsDir then
  begin
    gi := GeodeIcons(app);
    if (gi <> nil) and (gi.App <> nil) and (gi.App.BestIconDefault <> nil) then
    begin
      Source := 'aus ' + ExtractFileName(app);
      Exit(gi.App);
    end;
  end;
  if (TokenDB <> nil) and (TrimZ(L.Token) <> '') then
  begin
    e := TokenDB.Lookup(L.Token, L.TokenManuf);
    if (e <> nil) and (e.BestIconDefault <> nil) then
    begin
      Source := 'aus der Token-Datenbank';
      Exit(e);
    end;
  end;
  Source := 'Standard-Icon';
  if L.IsDir then Result := Standard('Verzeichnis') else Result := Standard('Daten-Datei');
end;

// Verknüpfungsziel wiederfinden: Standardpfad (StdPath) ab Installa-
// tionswurzel auflösen, dann jeden Pfadteil suchen. FindCase gleicht
// Groß-/Kleinschreibung ab; sonst werden GEOS-Langnamen verglichen,
// weil der Pfad Langnamen enthalten kann. Scheitert ein Teil: leer.
function TGeosContext.LinkTarget(const L: TGeosLink): string;
var
  cur, nxt, part, q, nm, sp: string;
  parts: TStringArray;
  sr: TSearchRec;
  dn: TDirName;
  h: TGeosHeader;
begin
  Result := '';
  if (L.StdPath < 0) or (Root = '') then Exit;
  sp := StandardPathDir(L.StdPath);
  if sp = #0 then Exit;
  cur := Root;
  for part in sp.Split('/') do
    if part <> '' then
    begin
      cur := FindCase(cur, part);
      if cur = '' then Exit;
    end;
  parts := L.Path.Split('\');
  for part in parts do
  begin
    if (part = '') or (part = '.') then Continue;
    nxt := FindCase(cur, part);
    if (nxt = '') and DirectoryExists(cur) then
    begin
      // match GEOS long names
      if FindFirst(IncludeTrailingPathDelimiter(cur) + '*', faAnyFile or faDirectory, sr) = 0 then
      try
        repeat
          if (sr.Name = '.') or (sr.Name = '..') then Continue;
          q := IncludeTrailingPathDelimiter(cur) + sr.Name;
          nm := '';
          if sr.Attr and faDirectory <> 0 then
          begin
            dn := ReadDirName(q);
            if dn <> nil then nm := dn.LongName;
            dn.Free;
          end
          else
          begin
            h := ParseHeader(ReadHead(q));
            if h.Valid then nm := h.LongName;
          end;
          if nm = part then
          begin
            nxt := q;
            Break;
          end;
        until FindNext(sr) <> 0;
      finally
        FindClose(sr);
      end;
    end;
    if nxt = '' then Exit('');
    cur := nxt;
  end;
  Result := cur;
end;

end.
