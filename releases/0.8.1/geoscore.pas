{ GeoViewPlus core: GEOS file headers, VM/DB files, token databases, monikers,
  icons inside applications, folder files (@DIRNAME.000, @DIRECTO.000), search.

  Free Pascal port of geoscore.py (GeoViewPlus 0.7.3), kept 1:1 in logic.
  Supports GeoWorks 1.x (signature C7 45 CF 53) and GEOS 2.x .. FreeGEOS
  (signature C7 45 C1 53).  Read-only; never modifies files.

  Möllerjaner (c) 2026 Johannes Möller }
{ Überblick: Diese Unit ist die reine Lese-Logik von GeoViewPlus, ohne Oberfläche. }
{ Sie liest Dateiköpfe, VM-/DB-Dateien, die Token-Datenbank, Moniker (Icons/Text), }
{ Icons im Inneren von Apps (Geodes), Ordnerdateien und führt die Suche aus. }
{ Vorbild ist GeoView von Rainer Bettsteller; angezeigt werden Langnamen, }
{ Kopfdaten und Icons von GeoWorks 1.x, GEOS 2.x (Ensemble, NewDeal, Breadbox) }
{ und FreeGEOS. Der Kern ist 1:1 aus geoscore.py (0.7.3) übertragen, damit }
{ Pascal- und Python-Ausgaben zeichengleich bleiben (Vergleichstest in test/). }
{ Wichtig: Alles ist nur lesend, keine GEOS-Datei wird verändert. }
{ Zwei Generationen stehen nebeneinander: 1.x mit Signatur C7 45 CF 53 und }
{ 200 Byte Kopf, 2.x bis FreeGEOS mit C7 45 C1 53 und 256 Byte Kopf. }
{ Fast jede Zahl unten ist ein Format-Offset; er wird jeweils erklärt, }
{ damit man die Bytes einer echten Datei danebenlegen und nachprüfen kann. }
unit geoscore;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}

interface

uses
  Classes, SysUtils, fgl;

type
  EGeos = class(Exception);

  TRGB = record
    R, G, B: Byte;
  end;
  TPalette = array of TRGB;

  { File header }
  TGeosHeader = record
    Valid: Boolean;
    Version: Integer;               // 1 or 2
    LongName: string;
    TypeId: Integer;
    TypeName: string;
    Flags: Integer;
    Release: array[0..3] of Word;
    Protocol: array[0..1] of Word;
    Token: string;                  // 4 chars, may contain #0
    TokenManuf: Integer;
    Creator: string;
    CreatorManuf: Integer;
    Notes: string;
    Notice: string;
    Created: string;
    GeodeAttrs: Integer;            // -1 = unknown
    function GeodeKind: string;
    function IsApplication: Boolean;
    function KindName: string;
    function ReleaseStr: string;
    function ProtocolStr: string;
    function TokenTrim: string;
    function CreatorTrim: string;
  end;

  { VM file }
  TVMFile = class
  public
    D: TBytes;
    V2: Boolean;
    Base: Integer;
    H: TBytes;
    LastHandle, MapBlock, DbMap: Integer;
    constructor Create(const AData: TBytes);
    procedure Info(Hid: Integer; out Sig, Flags, Uid, Size: Integer; out Pos: LongWord);
    function IsUsed(Hid: Integer): Boolean;
    function Block(Hid: Integer): TBytes;
    function DbItem(Group, Item: Integer): TBytes;
    function DbMapItem: TBytes;
  end;

  { Monikers }
  TMoniker = class
  public
    EntryType, Kind, Width, Height: Integer;
    Text: string;
    HasBitmap: Boolean;
    BW, BH, Fmt: Integer;           // fmt 0 mono, 1 16 colours, 2 256 colours, 3 24 bit
    HasMask: Boolean;
    MaskBytes, DataBytes: Integer;
    Pixels: TBytes;                 // BH rows of (mask + data)
    Palette: TPalette;              // empty = default palette
    Raw: TBytes;
    function IsGraphic: Boolean;
    function Blank: Boolean;
    function Describe: string;
    function RowByte(Y, I: Integer): Byte;      // data part
    function MaskByte(Y, I: Integer): Byte;
  end;
  TMonikerList = specialize TFPGObjectList<TMoniker>;

  TIntArray = array of Integer;

  { A list of monikers: token entry or icon list inside an application }
  TIconSet = class
  public
    Monikers: TMonikerList;
    constructor Create;
    destructor Destroy; override;
    function Name: string;
    function HasText: Boolean;
    function IsTool: Boolean;
    function BestIcon(const Prefer: array of Integer): TMoniker;
    function BestIconDefault: TMoniker;
  end;

  TTokenEntry = class(TIconSet)
  public
    Token: string;
    Manuf, Group, Item: Integer;
  end;
  TTokenEntryList = specialize TFPGObjectList<TTokenEntry>;

  TTokenDB = class
  private
    FGroups: array of Boolean;
    function MonikerList(Group, Item: Integer; L: TMonikerList): Boolean;
    function TryEntry(const Data: TBytes; Off: Integer): TTokenEntry;
    function FindExact(const Tok: string; Manuf: Integer): TTokenEntry;
    procedure Load;
  public
    Path: string;
    VM: TVMFile;
    Version: Integer;
    Entries: TTokenEntryList;
    constructor Create(const APath: string);
    destructor Destroy; override;
    function Lookup(const Tok: string; Manuf: Integer = 0): TTokenEntry;
  end;

  { Icons inside applications }
  TGeodeIconList = class(TIconSet)
  public
    Resource, Chunk: Integer;
    InAppObject: Boolean;
  end;
  TGeodeIconListList = specialize TFPGObjectList<TGeodeIconList>;

  TTokenRef = record
    Token: string;
    Manuf: Integer;
  end;
  TTokenRefs = array of TTokenRef;

  TGeodeIcons = class
  public
    All: TGeodeIconListList;        // owns every list
    App: TGeodeIconList;
    Documents: array of TGeodeIconList;
    Others: array of TGeodeIconList;
    DocumentTokens: TTokenRefs;
    constructor Create;
    destructor Destroy; override;
    function ForToken(const Tok: string; Manuf: Integer = 0): TGeodeIconList;
  end;

  { Folder files }
  TGeosLink = record
    LongName: string;
    TypeId: Integer;
    Token: string;
    TokenManuf: Integer;
    Creator: string;
    CreatorManuf: Integer;
    Attrs: Integer;
    TargetId: LongWord;
    StdPath: Integer;               // -1 = no standard path (drive link)
    Path: string;
    Release: array[0..3] of Word;
    Protocol: array[0..1] of Word;
    function IsDir: Boolean;
    function TargetText: string;
  end;
  TGeosLinks = array of TGeosLink;

  TDirName = class
  public
    LongName: string;
    Token: string;
    TokenManuf: Integer;
    Links: TGeosLinks;
  end;

  TIconPos = record
    X, Y: SmallInt;
    Flags: Byte;
    FileId: LongWord;
  end;
  TIconPositions = array of TIconPos;

  TDirInfo = class
  public
    Protocol: Integer;
    WinSize, WinPos: array[0..1] of Word;
    View, Sort, Types, Attrs: string;
    Positions: TIconPositions;
    WindowValid: Boolean;
    function Describe: string;
  end;

  TNamedPos = record
    Name: string;
    X, Y: Integer;
  end;
  TNamedPositions = array of TNamedPos;

  { Application details }
  TLibRef = record
    Name: string;
    Major, Minor: Integer;
  end;

  TGeodeInfo = record
    Valid: Boolean;
    Name, Ext: string;
    Attrs: Integer;
    Libraries: array of TLibRef;
    ResourceCount, ExportCount: Integer;
    DocumentTokens: TTokenRefs;
    function AttrText: string;
    function LibsText: string;
  end;

  { Search }
  TSearchQuery = record
    Text: string;
    Token: string;
    Creator: string;
    Manuf: Integer;                 // -1 = any
    Kind: string;                   // alle, Anwendungen, Treiber, Bibliotheken, Programme, Dokumente, Daten
    Version: Integer;               // 0 = any
    function Matches(const AName: string; const H: TGeosHeader): Boolean;
  end;

  TSearchHit = procedure(const APath: string; const H: TGeosHeader) of object;
  TSearchStop = function: Boolean of object;
  TSearchProgress = procedure(N: Integer) of object;

{ Die beiden Signaturen sind die ersten vier Bytes jeder GEOS-Datei. }
{ Sie unterscheiden allein die Generation: CF steht für 1.x, C1 für 2.x. }
{ PALETTE16 ist die feste GEOS-16-Farben-Palette (VGA-Standardwerte), }
{ Index 0 schwarz bis 15 weiß; Icons mit 4 Bit je Pixel zeigen hierher. }
{ Die Werte 170/85/255 sind die üblichen Zweidrittel-, Drittel- und Vollstufen. }
const
  SIG_V1: array[0..3] of Byte = ($C7, $45, $CF, $53);
  SIG_V2: array[0..3] of Byte = ($C7, $45, $C1, $53);

  PALETTE16: array[0..15] of TRGB = (
    (R: 0; G: 0; B: 0), (R: 0; G: 0; B: 170), (R: 0; G: 170; B: 0), (R: 0; G: 170; B: 170),
    (R: 170; G: 0; B: 0), (R: 170; G: 0; B: 170), (R: 170; G: 85; B: 0), (R: 170; G: 170; B: 170),
    (R: 85; G: 85; B: 85), (R: 85; G: 85; B: 255), (R: 85; G: 255; B: 85), (R: 85; G: 255; B: 255),
    (R: 255; G: 85; B: 85), (R: 255; G: 85; B: 255), (R: 255; G: 255; B: 85), (R: 255; G: 255; B: 255));

{ helpers }
function GeosText(const D: TBytes; AFrom, ATo: Integer): string;
function LoadFile(const APath: string; MaxBytes: Integer = -1): TBytes;
function HasSig(const D: TBytes; const Sig: array of Byte): Boolean;

{ header }
function ParseHeader(const D: TBytes): TGeosHeader;
function ReadHeader(const APath: string): TGeosHeader;

{ monikers }
function DescribeEntryType(T: Integer): string;
function ParseMoniker(EntryType: Integer; const M: TBytes; Version: Integer = 2): TMoniker;
function MonikerRGBA(Mon: TMoniker; out W, H: Integer): TBytes;
function Palette256(I: Integer): TRGB;

{ token database }
function FindTokenDB(const Root: string): string;

{ icons inside applications }
function GeodeIconLists(const D: TBytes): TGeodeIconListList;
function GeodeDocumentTokens(const D: TBytes): TTokenRefs;
function ClassifyGeodeIcons(const D: TBytes): TGeodeIcons;
function GeodeInfo(const D: TBytes): TGeodeInfo;

{ folders }
function FindCase(const Folder, AName: string): string;
function ParseDirName(const D: TBytes): TDirName;
function ReadDirName(const Folder: string): TDirName;
function ParseDirInfo(const D: TBytes): TDirInfo;
function ReadDirInfo(const Folder: string): TDirInfo;
function FileIdHash(const Text: string; Start: LongWord = 0): LongWord;
function MatchPositions(const Positions: TIconPositions; const DosNames: array of string): TNamedPositions;
function StandardPathDir(SP: Integer): string;

{ search }
function NewQuery: TSearchQuery;
procedure SearchFiles(const Root: string; const Q: TSearchQuery; OnHit: TSearchHit;
  Stop: TSearchStop = nil; Progress: TSearchProgress = nil);

implementation

uses
  LazUTF8;

const
{$I geostable.inc}
{$I cp437.inc}

  ICON_DIMS: array[0..2, 0..1] of Integer = ((64, 40), (48, 30), (32, 20));

{ ---------------------------------------------------------------------------
  byte helpers (out-of-range reads raise EGeos, like struct.error in Python) }

{ Byte-Helfer: Alle GEOS-Zahlen sind Little-Endian, also niederwertiges Byte zuerst. }
{ RdB liest ein Byte, RdW ein Wort (2 Byte), RdD ein Doppelwort (4 Byte). }
{ Jeder Zugriff prüft die Grenzen und wirft sonst EGeos, statt still }
{ fremde Bytes zu lesen; das entspricht struct.error im Python-Original. }
{ Aufrufer fangen EGeos dort, wo eine kaputte Datei einfach kein Treffer ist. }
{ RdSW ist dieselbe Wort-Lesung, aber vorzeichenbehaftet (Koordinaten). }
function RdB(const D: TBytes; Off: Integer): Integer; inline;
begin
  if (Off < 0) or (Off >= Length(D)) then raise EGeos.Create('range');
  Result := D[Off];
end;

function RdW(const D: TBytes; Off: Integer): Integer; inline;
begin
  if (Off < 0) or (Off + 2 > Length(D)) then raise EGeos.Create('range');
  Result := D[Off] or (D[Off + 1] shl 8);
end;

function RdSW(const D: TBytes; Off: Integer): SmallInt;
begin
  Result := SmallInt(RdW(D, Off));
end;

function RdD(const D: TBytes; Off: Integer): LongWord; inline;
begin
  if (Off < 0) or (Off + 4 > Length(D)) then raise EGeos.Create('range');
  Result := LongWord(D[Off]) or (LongWord(D[Off + 1]) shl 8) or (LongWord(D[Off + 2]) shl 16) or
    (LongWord(D[Off + 3]) shl 24);
end;

{ Python-like slice d[a:b] (clamped) }
function Slice(const D: TBytes; A, B: Integer): TBytes;
begin
  if A < 0 then A := 0;
  if B > Length(D) then B := Length(D);
  if B <= A then Exit(nil);
  SetLength(Result, B - A);
  Move(D[A], Result[0], B - A);
end;

function Latin(const D: TBytes; A, B: Integer): string;
var
  i: Integer;
begin
  Result := '';
  for i := A to B - 1 do
    if (i >= 0) and (i < Length(D)) then
      Result := Result + Chr(D[i]);
end;

function HasSig(const D: TBytes; const Sig: array of Byte): Boolean;
var
  i: Integer;
begin
  Result := Length(D) >= 4;
  if Result then
    for i := 0 to 3 do
      if D[i] <> Sig[i] then Exit(False);
end;

{ GeosText übersetzt ein Textfeld im GEOS-Zeichensatz nach UTF-8. }
{ Bytes unter 80h sind ASCII und bleiben, darüber hilft GEOS_HIGH, }
{ damit Umlaute und Sonderzeichen im Langnamen richtig erscheinen. }
{ Ein Nullbyte beendet den Text, der Rest des festen Feldes ist Füllung. }
{ Darum wird immer ein Bereich von-bis übergeben, nie eine Länge geraten. }
function GeosText(const D: TBytes; AFrom, ATo: Integer): string;
var
  i: Integer;
  b: Byte;
begin
  Result := '';
  if ATo > Length(D) then ATo := Length(D);
  for i := AFrom to ATo - 1 do
  begin
    b := D[i];
    if b = 0 then Break;
    if b < $80 then Result := Result + Chr(b)
    else Result := Result + GEOS_HIGH[b - $80];
  end;
end;

function TrimTok(const S: string): string;
begin
  Result := S;
  while (Result <> '') and (Result[Length(Result)] in [#0, ' ']) do Delete(Result, Length(Result), 1);
  while (Result <> '') and (Result[1] in [#0, ' ']) do Delete(Result, 1, 1);
end;

function Printable4(const D: TBytes; Off: Integer): Boolean;
var
  i: Integer;
begin
  if Off + 4 > Length(D) then Exit(False);
  for i := Off to Off + 3 do
    if (D[i] < 32) or (D[i] >= 127) then Exit(False);
  Result := True;
end;

{ LoadFile liest eine Datei ganz oder nur die ersten MaxBytes. }
{ Für Köpfe reichen wenige hundert Bytes, das macht die Suche schnell. }
{ Geöffnet wird nur lesend und ohne Sperre (fmShareDenyNone), damit }
{ auch Dateien in einer laufenden Installation gelesen werden können. }
{ Jeder Fehler ergibt nil statt einer Ausnahme: nicht lesbar heißt kein Treffer. }
function LoadFile(const APath: string; MaxBytes: Integer): TBytes;
var
  fs: TFileStream;
  n: Int64;
begin
  Result := nil;
  try
    fs := TFileStream.Create(APath, fmOpenRead or fmShareDenyNone);
    try
      n := fs.Size;
      if (MaxBytes >= 0) and (n > MaxBytes) then n := MaxBytes;
      SetLength(Result, n);
      if n > 0 then fs.ReadBuffer(Result[0], n);
    finally
      fs.Free;
    end;
  except
    Result := nil;
  end;
end;

{ ---------------------------------------------------------------------------
  file header }

{ FmtDT deutet das 2.x-Feld Erstellt als DOS-Datum plus DOS-Zeit. }
{ Unteres Wort Datum: Jahr ab 1980 in Bits 15-9, Monat 8-5, Tag 4-0. }
{ Oberes Wort Zeit: Stunde Bits 15-11, Minute 10-5, Sekunden/2 Bits 4-0, }
{ darum werden die Sekunden verdoppelt und sind immer gerade. }
{ Null oder unplausible Werte ergeben leer statt eines Fantasiedatums. }
function FmtDT(V: LongWord): string;
var
  date, time, y, m, d, hh, mm, ss: Integer;
begin
  Result := '';
  if V = 0 then Exit;
  date := V and $FFFF;
  time := V shr 16;
  y := 1980 + (date shr 9); m := (date shr 5) and 15; d := date and 31;
  hh := time shr 11; mm := (time shr 5) and 63; ss := (time and 31) * 2;
  if not ((m >= 1) and (m <= 12) and (d >= 1) and (d <= 31) and (hh < 24) and (mm < 60)) then Exit;
  Result := Format('%.2d.%.2d.%d %.2d:%.2d:%.2d', [d, m, y, hh, mm, ss]);
end;

function TypeNameV1(T: Integer): string;
begin
  case T of
    0: Result := 'Programm (Geode)';
    1: Result := 'Dokument (VM-Datei)';
    2: Result := 'Daten-Datei';
  else Result := 'Typ ' + IntToStr(T);
  end;
end;

function TypeNameV2(T: Integer): string;
begin
  case T of
    0: Result := 'DOS-Datei';
    1: Result := 'Programm (Geode)';
    2: Result := 'Dokument (VM-Datei)';
    3: Result := 'Daten-Datei';
    4: Result := 'Verzeichnis';
    5: Result := 'Verknüpfung';
  else Result := 'Typ ' + IntToStr(T);
  end;
end;

{ GeodeKind liest die Art eines Programms aus den GeodeAttrs-Bits: }
{ 2000h Treiber, 4000h Bibliothek, 0200h Anwendung, sonst Programm. }
{ Die Reihenfolge zählt: Ein Treiber mit Anwendungsbit bleibt Treiber, }
{ eine Bibliothek mit Anwendungsteil erkennt erst KindName gesondert. }
{ IsApplication ist großzügig, damit auch Programme ohne klares Bit }
{ als App gelten; ohne Attrs entscheidet allein der Typname. }
function TGeosHeader.GeodeKind: string;
begin
  Result := '';
  if (GeodeAttrs < 0) or (Copy(TypeName, 1, 8) <> 'Programm') then Exit;
  if GeodeAttrs and $2000 <> 0 then Result := 'Treiber'
  else if GeodeAttrs and $4000 <> 0 then Result := 'Bibliothek'
  else if GeodeAttrs and $0200 <> 0 then Result := 'Anwendung'
  else Result := 'Programm';
end;

function TGeosHeader.IsApplication: Boolean;
begin
  if GeodeAttrs >= 0 then
    Result := (GeodeKind = 'Anwendung') or (GeodeKind = 'Programm')
  else
    Result := Copy(TypeName, 1, 8) = 'Programm';
end;

function TGeosHeader.KindName: string;
var
  k: string;
begin
  k := GeodeKind;
  if k = '' then Exit(TypeName);
  if (k = 'Bibliothek') and (GeodeAttrs and $0200 <> 0) then
    Exit('Bibliothek mit Anwendungsteil (Geode)');
  Result := k + ' (Geode)';
end;

function TGeosHeader.ReleaseStr: string;
begin
  Result := Format('%d.%d.%d.%d', [Release[0], Release[1], Release[2], Release[3]]);
end;

function TGeosHeader.ProtocolStr: string;
begin
  Result := Format('%d.%d', [Protocol[0], Protocol[1]]);
end;

function TGeosHeader.TokenTrim: string;
begin
  Result := TrimTok(Token);
end;

function TGeosHeader.CreatorTrim: string;
begin
  Result := TrimTok(Creator);
end;

{ ParseHeader ist das Herz der Kopf-Lesung; geprüft an GeoWorks 1.28, }
{ GeoWorks 2.01 deutsch und FreeGEOS. Mindestens C8h Bytes müssen da sein, }
{ sonst ist es kein vollständiger Kopf und Valid bleibt falsch. }
{ 2.x, Kopf 100h: Langname 04h-27h, Typ 28h, Flags 2Ah, Release 2Ch }
{ (vier Wörter), Protokoll 34h (zwei Wörter), Token 38h plus ID 3Ch, }
{ Ersteller 3Eh plus ID 42h, Notizen 44h-A7h, Copyright A8h-C7h, }
{ Erstellt C8h als DOS-Datum/Zeit. GeodeAttrs stehen bei Programmen }
{ (Typ 1) bei 100h, also direkt hinter dem eigentlichen Kopf. }
{ 1.x, Kopf C8h: Typ 04h, Flags 06h, Release 08h, Protokoll 10h, }
{ Token 14h plus ID 18h, Ersteller 1Ah plus ID 1Eh, Langname 20h-43h, }
{ Notizen und Copyright wie 2.x bei 44h und A8h; ein Erstellt-Feld fehlt. }
{ GeodeAttrs stehen bei 1.x-Programmen (Typ 0) bei E2h im Kopf. }
{ Warum Langname per GeosText, Token per Latin? Langname darf Umlaute }
{ enthalten, Token ist ein ASCII-Schlüssel und muss bytegenau bleiben. }
{ Erst 2.x prüfen, dann 1.x: Die Signaturen schließen sich aus, }
{ die Reihenfolge ist nur Lesbarkeit, kein Vorrang. }
function ParseHeader(const D: TBytes): TGeosHeader;
var
  i: Integer;
begin
  Result := Default(TGeosHeader);
  Result.GeodeAttrs := -1;
  if Length(D) < $C8 then Exit;
  if HasSig(D, SIG_V2) and (Length(D) >= $100) then
  begin
    Result.Valid := True;
    Result.Version := 2;
    Result.LongName := GeosText(D, $04, $28);
    Result.TypeId := RdW(D, $28);
    Result.TypeName := TypeNameV2(Result.TypeId);
    Result.Flags := RdW(D, $2A);
    for i := 0 to 3 do Result.Release[i] := RdW(D, $2C + 2 * i);
    for i := 0 to 1 do Result.Protocol[i] := RdW(D, $34 + 2 * i);
    Result.Token := Latin(D, $38, $3C);
    Result.TokenManuf := RdW(D, $3C);
    Result.Creator := Latin(D, $3E, $42);
    Result.CreatorManuf := RdW(D, $42);
    Result.Notes := GeosText(D, $44, $A8);
    Result.Notice := GeosText(D, $A8, $C8);
    Result.Created := FmtDT(RdD(D, $C8));
    if (Result.TypeId = 1) and (Length(D) >= $102) then Result.GeodeAttrs := RdW(D, $100);
  end
  else if HasSig(D, SIG_V1) then
  begin
    Result.Valid := True;
    Result.Version := 1;
    Result.TypeId := RdW(D, $04);
    Result.Flags := RdW(D, $06);
    Result.LongName := GeosText(D, $20, $44);
    Result.TypeName := TypeNameV1(Result.TypeId);
    for i := 0 to 3 do Result.Release[i] := RdW(D, $08 + 2 * i);
    for i := 0 to 1 do Result.Protocol[i] := RdW(D, $10 + 2 * i);
    Result.Token := Latin(D, $14, $18);
    Result.TokenManuf := RdW(D, $18);
    Result.Creator := Latin(D, $1A, $1E);
    Result.CreatorManuf := RdW(D, $1E);
    Result.Notes := GeosText(D, $44, $A8);
    Result.Notice := GeosText(D, $A8, $C8);
    if (Result.TypeId = 0) and (Length(D) >= $E4) then Result.GeodeAttrs := RdW(D, $E2);
  end;
end;

function ReadHeader(const APath: string): TGeosHeader;
begin
  Result := ParseHeader(LoadFile(APath, $110));
end;

{ ---------------------------------------------------------------------------
  VM files and the DB layer }

{ VM-Dateien sind GEOS-Container aus Blöcken mit Handles; Dokumente, }
{ Token-Datenbank und @DIRECTO.000 sind solche Dateien. }
{ Direkt hinter dem GEOS-Kopf steht der VM-Kopf: bei 1.x ab C8h, bei 2.x ab 100h. }
{ Dort: Signatur ADEB bei +0, Größe des Kopfblocks bei +2, }
{ seine Dateiposition bei +4. Fehlt ADEB, ist es keine VM-Datei. }
{ Entscheidend: Bei 2.x zählen alle gespeicherten Dateipositionen erst }
{ nach dem 256-Byte-Kopf, darum Base 100h; bei 1.x zählen sie ab Dateianfang. }
{ Der Kopfblock selbst beginnt mit FBh und enthält die Handle-Tabelle: }
{ letztes Handle bei +8, Map-Block bei +14h, DB-Map bei +1Eh (nur 2.x). }
{ 1.x hat kein eigenes DB-Map-Feld; dort ist der Map-Block zugleich DB-Map. }
{ Ohne diese Unterscheidung läse man bei einer Generation falsche Blöcke. }
constructor TVMFile.Create(const AData: TBytes);
var
  gfh, hsize: Integer;
  hpos: LongWord;
begin
  D := AData;
  V2 := HasSig(D, SIG_V2);
  if V2 then gfh := $100 else gfh := $C8;
  if RdW(D, gfh) <> $ADEB then raise EGeos.Create('keine VM-Datei');
  hsize := RdW(D, gfh + 2);
  hpos := RdD(D, gfh + 4);
  // 2.x: file positions are counted after the 256-byte GEOS header
  if V2 then Base := $100 else Base := 0;
  H := Slice(D, Base + Int64(hpos), Base + Int64(hpos) + hsize);
  if RdW(H, 0) <> $FB then raise EGeos.Create('VM-Kopfblock ungültig');
  LastHandle := RdW(H, 8);
  MapBlock := RdW(H, $14);
  // 1.x has no separate DB map field: the VM map block is the DB map
  if V2 then DbMap := RdW(H, $1E) else DbMap := MapBlock;
end;

{ Jeder Handle-Eintrag im Kopfblock ist 12 Byte groß und beginnt ab 20h. }
{ Darum sind gültige Handles 20h, 2Ch, 38h und so weiter (Schritt 12). }
{ Im Eintrag: Signatur-Byte bei +2, Flags +3, UID +4, Größe +6, }
{ Dateiposition +8 als Doppelwort. Info liest nur diese Felder, }
{ damit IsUsed und Block dieselbe Deutung benutzen. }
procedure TVMFile.Info(Hid: Integer; out Sig, Flags, Uid, Size: Integer; out Pos: LongWord);
begin
  Sig := RdB(H, Hid + 2);
  Flags := RdB(H, Hid + 3);
  Uid := RdW(H, Hid + 4);
  Size := RdW(H, Hid + 6);
  Pos := RdD(H, Hid + 8);
end;

function TVMFile.IsUsed(Hid: Integer): Boolean;
var
  s, f, u, z: Integer;
  p: LongWord;
begin
  Result := False;
  if (Hid < $20) or (Hid >= LastHandle) or ((Hid - $20) mod 12 <> 0) then Exit;
  try
    Info(Hid, s, f, u, z, p);
    Result := s >= $FE;
  except
    Result := False;
  end;
end;

function TVMFile.Block(Hid: Integer): TBytes;
var
  s, f, u, z: Integer;
  p: LongWord;
begin
  if (Hid < $20) or (Hid >= LastHandle) or ((Hid - $20) mod 12 <> 0) then
    raise EGeos.Create('Block');
  Info(Hid, s, f, u, z, p);
  if s < $FE then raise EGeos.Create('Block');
  Result := Slice(D, Base + Int64(p), Base + Int64(p) + z);
end;

{ Die DB-Schicht liegt über VM: Eine Gruppe ist ein VM-Block, }
{ ein Item darin ein Eintrag mit Offset-Angaben. }
{ Schritt 1: Gruppenblock lesen, bei Item steht der Item-Block-Index (ibi), }
{ bei Item+2 der Chunk-Offset darin. Schritt 2: Im Gruppenblock bei ibi+2 }
{ steht das Handle des Item-Blocks. Schritt 3: Dort bei chunk steht der }
{ Zeiger auf die Daten; davor bei ptr-2 ihre Länge plus 2, darum minus 2. }
{ Zeiger 0 oder FFFFh heißt kein Eintrag und ergibt nil, kein Fehler. }
{ So kommt man von Token-Tabelle zu Moniker-Liste zu einzelnem Moniker. }
function TVMFile.DbItem(Group, Item: Integer): TBytes;
var
  g, ib: TBytes;
  ibi, chunk, iblock, ptr, size: Integer;
begin
  g := Block(Group);
  ibi := RdW(g, Item);
  chunk := RdW(g, Item + 2);
  iblock := RdW(g, ibi + 2);
  ib := Block(iblock);
  ptr := RdW(ib, chunk);
  if (ptr = 0) or (ptr = $FFFF) or (ptr >= Length(ib)) then Exit(nil);
  size := RdW(ib, ptr - 2) - 2;
  Result := Slice(ib, ptr, ptr + size);
end;

function TVMFile.DbMapItem: TBytes;
var
  m: TBytes;
begin
  m := Block(DbMap);
  Result := DbItem(RdW(m, 4), RdW(m, 6));
end;

{ ---------------------------------------------------------------------------
  Monikers }

{ Palette256 baut die Standard-256-Farben-Palette von GEOS nach: }
{ 0-15 die 16 Grundfarben, 16-31 eine Graurampe von schwarz bis weiß, }
{ 32-247 ein 6x6x6-Farbwürfel (216 Farben, Stufen 0,51,102,153,204,255). }
{ Darüber gibt es keine Farbe; schwarz ist der ehrliche Ersatz. }
{ Eine eigene Palette im Moniker geht dieser Standardpalette immer vor. }
function Palette256(I: Integer): TRGB;
const
  LV: array[0..5] of Byte = (0, 51, 102, 153, 204, 255);
var
  k: Integer;
begin
  if I < 16 then Exit(PALETTE16[I]);
  if I < 32 then
  begin
    Result.R := Trunc((I - 16) * 255 / 15);
    Result.G := Result.R;
    Result.B := Result.R;
    Exit;
  end;
  k := I - 32;
  if k < 216 then
  begin
    Result.R := LV[k div 36];
    Result.G := LV[(k div 6) mod 6];
    Result.B := LV[k mod 6];
  end
  else
  begin
    Result.R := 0; Result.G := 0; Result.B := 0;
  end;
end;

{ DescribeEntryType zerlegt das Moniker-Typwort in lesbare Teile: }
{ Bits 15-12 Größe (tiny, standard, large, huge), Bits 11-8 Stil }
{ (Text, Text kurz, Grafiktext, Icon, Werkzeug), Bit 6 Grafik ja/nein, }
{ Bits 5-4 Bildseitenverhältnis (VGA, EGA, CGA), Bits 3-0 Farbigkeit. }
{ Ohne Bit 6 ist es ein Text-Moniker, dann zählt nur der Stil. }
{ Unbekannte Werte werden als Zahl gezeigt statt falsch benannt. }
function DescribeEntryType(T: Integer): string;
const
  SIZES: array[0..3] of string = ('tiny', 'standard', 'large', 'huge');
  STYLES: array[0..4] of string = ('Text', 'Text kurz', 'Grafiktext', 'Icon', 'Werkzeug');
  ASPECTS: array[0..3] of string = ('VGA', 'EGA', 'CGA', '?');
  COLORS: array[0..8] of string = ('?', 'S/W', 'Grau 2', 'Grau 4', 'Grau 8', 'Farbe 2', 'Farbe 4',
    'Farbe 8', 'Farbe 24');
var
  st, c: string;
begin
  if (T shr 8) and 15 <= 4 then st := STYLES[(T shr 8) and 15] else st := IntToStr((T shr 8) and 15);
  if T and $40 = 0 then Exit('Text (' + st + ')');
  if T and 15 <= 8 then c := COLORS[T and 15] else c := IntToStr(T and 15);
  Result := SIZES[(T shr 12) and 3] + ', ' + c + ', ' + ASPECTS[(T shr 4) and 3];
end;

{ UnpackBits ist das PackBits-Verfahren der GEOS-Bitmaps: }
{ Steuerbyte unter 128: die nächsten Steuerbyte+1 Bytes wörtlich kopieren. }
{ Steuerbyte über 128: das nächste Byte 257-Steuerbyte mal wiederholen, }
{ so werden große einfarbige Flächen eines Icons winzig gespeichert. }
{ 128 selbst ist Füllung ohne Ausgabe. Ziel ist immer genau Need Bytes, }
{ vorher mit Nullen gefüllt, damit abgebrochene Daten nicht abstürzen. }
function UnpackBits(const Src: TBytes; Start, Need: Integer): TBytes;
var
  outLen, i, c, k, n: Integer;
begin
  SetLength(Result, Need);
  FillChar(Result[0], Need, 0);
  outLen := 0;
  i := Start;
  while (i < Length(Src)) and (outLen < Need) do
  begin
    c := Src[i];
    Inc(i);
    if c < 128 then
    begin
      n := c + 1;
      for k := 0 to n - 1 do
      begin
        if (i + k >= Length(Src)) or (outLen >= Need) then Break;
        Result[outLen] := Src[i + k];
        Inc(outLen);
      end;
      Inc(i, n);
    end
    else if c > 128 then
    begin
      n := 257 - c;
      if i < Length(Src) then
        for k := 0 to n - 1 do
        begin
          if outLen >= Need then Break;
          Result[outLen] := Src[i];
          Inc(outLen);
        end;
      Inc(i);
    end;
  end;
end;

{ RowByte und MaskByte adressieren eine Zeile der entpackten Pixeldaten: }
{ Jede Zeile ist Masken-Bytes gefolgt von Daten-Bytes, darum der Versatz. }
{ So muss kein Aufrufer das Zeilenlayout selbst nachrechnen. }
function TMoniker.IsGraphic: Boolean;
begin
  Result := HasBitmap;
end;

function TMoniker.RowByte(Y, I: Integer): Byte;
begin
  Result := Pixels[Y * (MaskBytes + DataBytes) + MaskBytes + I];
end;

function TMoniker.MaskByte(Y, I: Integer): Byte;
begin
  Result := Pixels[Y * (MaskBytes + DataBytes) + I];
end;

{ Blank erkennt leere Platzhalter-Icons, damit sie nicht als bestes Icon gelten. }
{ Mit Maske entscheidet die Maske: alles null heißt nichts sichtbar. }
{ Mono ohne Maske: alles null heißt weiß und leer. }
{ Bei Farbe ohne Maske gilt eine gleichmäßige Fläche als leer, }
{ weil echte Icons nie aus einer einzigen Farbe bestehen. }
function TMoniker.Blank: Boolean;
var
  y, i, row: Integer;
  first: Byte;
begin
  if not HasBitmap then Exit(True);
  row := MaskBytes + DataBytes;
  if HasMask then
  begin
    for y := 0 to BH - 1 do
      for i := 0 to MaskBytes - 1 do
        if MaskByte(y, i) <> 0 then Exit(False);
    Exit(True);
  end;
  if Fmt = 0 then
  begin
    for y := 0 to BH - 1 do
      for i := 0 to DataBytes - 1 do
        if RowByte(y, i) <> 0 then Exit(False);
    Exit(True);
  end;
  // all rows identical and the first row uniform
  if (BH = 0) or (DataBytes = 0) then Exit(True);
  first := RowByte(0, 0);
  for y := 0 to BH - 1 do
    for i := 0 to DataBytes - 1 do
      if Pixels[y * row + MaskBytes + i] <> first then Exit(False);
  Result := True;
end;

function TMoniker.Describe: string;
const
  FN: array[0..3] of string = ('mono', '16 Farben', '256 Farben', '24 Bit');
var
  m: string;
begin
  if HasBitmap then
  begin
    if HasMask then m := ' +Maske' else m := '';
    Result := Format('%d×%d %s%s – %s', [BW, BH, FN[Fmt], m, DescribeEntryType(EntryType)]);
  end
  else
    Result := 'Text „' + Text + '“';
end;

{ FindBitmap sucht die Bitmap in einem Grafik-Moniker. Sie steht nicht }
{ an fester Stelle, weil davor ein GString-Kopf variabler Länge liegt. }
{ Gesucht wird ein Kopf mit Breite bei +3, Höhe bei +5 passend zum Moniker, }
{ Kompression bei +7 nur 0 oder 1, Typ bei +8 ohne Bit 20h und Format unter 4. }
{ Erst diese Mehrfach-Prüfung macht einen Zufallstreffer unwahrscheinlich. }
{ Gesucht wird nur in den ersten 64 Bytes; weiter hinten wäre es kein Kopf. }
{ Rückgabe Off zeigt auf Breite/Höhe, also drei Bytes nach dem Fundanfang. }
function FindBitmap(const M: TBytes; W, H: Integer; out Off: Integer): Boolean;
var
  o, last: Integer;
  comp, btype: Integer;
begin
  Result := False;
  last := Length(M) - 8;
  if last > 64 then last := 64;
  for o := 5 to last - 1 do
  begin
    if o + 3 + 6 > Length(M) then Break;
    comp := M[o + 7];
    btype := M[o + 8];
    if (RdW(M, o + 3) = W) and (RdW(M, o + 5) = H) and (comp in [0, 1]) and (btype and $20 = 0) and
      (btype and 7 < 4) then
    begin
      Off := o + 3;
      Exit(True);
    end;
  end;
end;

{ ParseMoniker deutet einen Moniker: Byte 0 Typ, Wort 1 Breite, Wort 3 Höhe. }
{ Bit 40h im Typ trennt Grafik von Text. Text-Moniker tragen den Namen, }
{ z. B. den App-Namen in der Icon-Liste; 1.x Text ab Byte 6 (mit Höhe }
{ und Merkzeichen), 2.x ab Byte 4 (ohne Höhe), darum der Versionsunterschied. }
{ Bei Grafik liefert FindBitmap den Bitmap-Kopf: Breite +0, Höhe +2, }
{ Kompression +4, Bitmap-Typ +5. Dessen untere drei Bits sind das Format: }
{ 0 mono, 1 16 Farben, 2 256 Farben, 3 24 Bit; Bit 10h heißt Maske davor. }
{ Bit 08h heißt komplexe Bitmap (CBitmap): Daten-Offset bei +12, }
{ Paletten-Offset bei +14, beide relativ zum Bitmap-Kopf; Bit 40h plus }
{ Paletten-Offset ungleich null heißt eigene Palette mit Anzahl-Wort }
{ und je drei Bytes Rot, Grün, Blau, höchstens 256 Einträge. }
{ Zeilenbreite folgt aus Format: mono und Maske 1 Bit je Pixel, }
{ 16 Farben ein halbes Byte, 256 Farben ein Byte, 24 Bit drei Bytes, }
{ jeweils auf ganze Bytes aufgerundet. Need ist Zeile mal Höhe. }
{ Kompression 1 geht durch UnpackBits, sonst werden die Bytes kopiert; }
{ fehlende Bytes bleiben null, damit ein kaputtes Icon nicht alles stoppt. }
{ HasBitmap wird erst ganz am Ende gesetzt: halb gedeutet ist kein Icon. }
function ParseMoniker(EntryType: Integer; const M: TBytes; Version: Integer): TMoniker;
var
  off, bw, bh, comp, btype, dataOff, palOff, n, p, i, row, payloadOff, need: Integer;
  pal: TPalette;
begin
  Result := TMoniker.Create;
  Result.EntryType := EntryType;
  Result.Raw := M;
  if Length(M) < 5 then Exit;
  Result.Kind := M[0];
  Result.Width := RdW(M, 1);
  Result.Height := RdW(M, 3);
  if Result.Kind and $40 = 0 then
  begin
    // text moniker. 1.x: type, width, height, mnemonic, text; 2.x: type, width, mnemonic, text
    if Version = 1 then Result.Text := GeosText(M, 6, Length(M))
    else Result.Text := GeosText(M, 4, Length(M));
    Result.Width := 0;
    Result.Height := 0;
    Exit;
  end;
  if not FindBitmap(M, Result.Width, Result.Height, off) then Exit;
  bw := RdW(M, off);
  bh := RdW(M, off + 2);
  comp := M[off + 4];
  btype := M[off + 5];
  Result.Fmt := btype and 7;
  Result.HasMask := btype and $10 <> 0;
  pal := nil;
  payloadOff := off + 6;
  if (btype and $08 <> 0) and (Length(M) >= off + 20) then      // complex bitmap (CBitmap)
  begin
    dataOff := RdW(M, off + 12);
    palOff := RdW(M, off + 14);
    if (btype and $40 <> 0) and (palOff <> 0) then
    begin
      n := RdW(M, off + palOff);
      if n > 256 then n := 256;
      p := off + palOff + 2;
      SetLength(pal, n);
      for i := 0 to n - 1 do
      begin
        // Python: tuple(m[p+3i : p+3i+3]) – short tuples only at a truncated end
        if p + 3 * i + 2 < Length(M) then
        begin
          pal[i].R := M[p + 3 * i]; pal[i].G := M[p + 3 * i + 1]; pal[i].B := M[p + 3 * i + 2];
        end;
      end;
    end;
    payloadOff := off + dataOff;
  end;
  if Result.HasMask then Result.MaskBytes := (bw + 7) div 8 else Result.MaskBytes := 0;
  case Result.Fmt of
    0: Result.DataBytes := (bw + 7) div 8;
    1: Result.DataBytes := (bw + 1) div 2;
    2: Result.DataBytes := bw;
    3: Result.DataBytes := bw * 3;
  end;
  row := Result.MaskBytes + Result.DataBytes;
  need := row * bh;
  if comp = 1 then
    Result.Pixels := UnpackBits(M, payloadOff, need)
  else
  begin
    SetLength(Result.Pixels, need);
    if need > 0 then FillChar(Result.Pixels[0], need, 0);
    for i := 0 to need - 1 do
      if payloadOff + i < Length(M) then Result.Pixels[i] := M[payloadOff + i];
  end;
  Result.BW := bw;
  Result.BH := bh;
  Result.Palette := pal;
  Result.HasBitmap := True;
end;

{ MonikerRGBA macht aus den gepackten Pixeln ein RGBA-Bild für PNG/ICO }
{ und die Anzeige: vier Bytes je Pixel, zeilenweise von oben links. }
{ Die Maske entscheidet über Sichtbarkeit: Bit 1 undurchsichtig, 0 durchsichtig, }
{ Bitreihenfolge von links, also Schieben um 7 minus x mod 8. }
{ Mono: gesetztes Bit schwarz, sonst weiß; ohne Maske bleibt alles sichtbar. }
{ 16 Farben: zwei Pixel je Byte, linkes Pixel im hohen Halbbyte. }
{ 256 Farben: ein Palettenindex je Pixel, eigene Palette vor Standard. }
{ 24 Bit: Rot, Grün, Blau direkt hintereinander, keine Palette nötig. }
{ Alpha ist nur 255 oder 0, weil GEOS-Masken keine Halbtransparenz kennen. }
function MonikerRGBA(Mon: TMoniker; out W, H: Integer): TBytes;
var
  x, y, i, v, opaque, bit: Integer;
  b: Byte;
  rgb: TRGB;
begin
  W := Mon.BW;
  H := Mon.BH;
  SetLength(Result, W * H * 4);
  for y := 0 to H - 1 do
    for x := 0 to W - 1 do
    begin
      if Mon.HasMask then opaque := (Mon.MaskByte(y, x shr 3) shr (7 - (x and 7))) and 1
      else opaque := 1;
      case Mon.Fmt of
        0:
          begin
            bit := (Mon.RowByte(y, x shr 3) shr (7 - (x and 7))) and 1;
            if bit <> 0 then begin rgb.R := 0; rgb.G := 0; rgb.B := 0; end
            else begin rgb.R := 255; rgb.G := 255; rgb.B := 255; end;
            if (not Mon.HasMask) and (bit = 0) then opaque := 1;
          end;
        1:
          begin
            b := Mon.RowByte(y, x shr 1);
            if x and 1 = 0 then rgb := PALETTE16[b shr 4] else rgb := PALETTE16[b and 15];
          end;
        2:
          begin
            v := Mon.RowByte(y, x);
            if (Length(Mon.Palette) > 0) and (v < Length(Mon.Palette)) then rgb := Mon.Palette[v]
            else rgb := Palette256(v);
          end;
      else
        begin
          rgb.R := Mon.RowByte(y, x * 3); rgb.G := Mon.RowByte(y, x * 3 + 1); rgb.B := Mon.RowByte(y, x * 3 + 2);
        end;
      end;
      i := (y * W + x) * 4;
      Result[i] := rgb.R;
      Result[i + 1] := rgb.G;
      Result[i + 2] := rgb.B;
      if opaque <> 0 then Result[i + 3] := 255 else Result[i + 3] := 0;
    end;
end;

{ ---------------------------------------------------------------------------
  icon sets }

constructor TIconSet.Create;
begin
  Monikers := TMonikerList.Create(True);
end;

destructor TIconSet.Destroy;
begin
  Monikers.Free;
  inherited Destroy;
end;

function TIconSet.Name: string;
var
  m: TMoniker;
begin
  for m in Monikers do
    if m.Text <> '' then Exit(m.Text);
  Result := '';
end;

function TIconSet.HasText: Boolean;
begin
  Result := Name <> '';
end;

function TIconSet.IsTool: Boolean;
var
  m: TMoniker;
  any: Boolean;
begin
  any := False;
  for m in Monikers do
    if m.IsGraphic then
    begin
      any := True;
      if (m.EntryType shr 8) and 15 <> 4 then Exit(False);
    end;
  Result := any;
end;

{ BestIcon wählt die anzuzeigende Variante aus dem Satz. }
{ Leere Platzhalter fallen heraus, außer alle sind leer; dann bleibt }
{ lieber ein leeres Icon als gar keines in der Liste. }
{ Bewertung: Wunschgröße zuerst (Prefer-Reihenfolge), dann VGA vor EGA }
{ vor CGA (Bits 5-4), Farbe vor Mono. Kleinere Punktzahl gewinnt. }
{ Streng kleiner beim Vergleich behält bei Gleichstand den ersten Treffer, }
{ genau wie die stabile Sortierung im Python-Original. }
{ Standard-Wunsch ist standard, large, tiny, huge (1,2,0,3). }
function TIconSet.BestIcon(const Prefer: array of Integer): TMoniker;
var
  m: TMoniker;
  bestScore, s, idx, k, size: Integer;
  useBlank: Boolean;
begin
  Result := nil;
  // Python: g = graphic; g = [not blank] or g; sorted by (prefer index, aspect, colour first)
  useBlank := True;
  for m in Monikers do
    if m.IsGraphic and not m.Blank then useBlank := False;
  bestScore := MaxInt;
  for m in Monikers do
  begin
    if not m.IsGraphic then Continue;
    if (not useBlank) and m.Blank then Continue;
    size := (m.EntryType shr 12) and 3;
    idx := 9;
    for k := 0 to High(Prefer) do
      if Prefer[k] = size then begin idx := k; Break; end;
    s := idx * 100 + ((m.EntryType shr 4) and 3) * 10;
    if m.Fmt < 1 then Inc(s);
    if s < bestScore then          // strict "<" keeps the first of equal scores (stable sort)
    begin
      bestScore := s;
      Result := m;
    end;
  end;
end;

function TIconSet.BestIconDefault: TMoniker;
begin
  Result := BestIcon([1, 2, 0, 3]);
end;

{ ---------------------------------------------------------------------------
  token database }

{ Die Token-Datenbank ordnet jedem Token seine Icon-Varianten zu; }
{ sie ist der Rückfall, wenn App oder erzeugende App kein Icon liefern. }
{ Datei ist SYSTEM TOKEN.DB bei 1.x bzw. PRIVDATA TOKEN_DA.000 bei 2.x. }
{ Zuerst werden alle belegten VM-Handles markiert (Schritt 12 ab 20h), }
{ damit TryEntry später Gruppen-Handles gegen echte Blöcke prüfen kann. }
{ Das Feld ist 65536 groß, weil ein Handle ein Wort ist; direkter Zugriff }
{ ist hier einfacher und schneller als eine Suche in einer Liste. }
constructor TTokenDB.Create(const APath: string);
var
  hid: Integer;
begin
  Path := APath;
  Entries := TTokenEntryList.Create(True);
  VM := TVMFile.Create(LoadFile(APath));
  if VM.V2 then Version := 2 else Version := 1;
  SetLength(FGroups, 65536);
  hid := $20;
  while hid < VM.LastHandle do
  begin
    if VM.IsUsed(hid) then FGroups[hid] := True;
    Inc(hid, 12);
  end;
  Load;
end;

destructor TTokenDB.Destroy;
begin
  Entries.Free;
  VM.Free;
  inherited Destroy;
end;

{ Eine Moniker-Liste ist ein DB-Item aus 6-Byte-Einträgen: }
{ Typwort bei +0, Gruppe bei +2, Item bei +4 des eigentlichen Monikers. }
{ Länge muss durch 6 teilbar sein, sonst ist es keine solche Liste. }
{ Jeder Eintrag wird sofort zum Moniker gedeutet, mit DB-Version, }
{ weil Text-Moniker in 1.x und 2.x verschieden aufgebaut sind. }
function TTokenDB.MonikerList(Group, Item: Integer; L: TMonikerList): Boolean;
var
  ml: TBytes;
  i: Integer;
begin
  ml := VM.DbItem(Group, Item);
  if (Length(ml) = 0) or (Length(ml) mod 6 <> 0) then Exit(False);
  i := 0;
  while i < Length(ml) do
  begin
    L.Add(ParseMoniker(RdW(ml, i), VM.DbItem(RdW(ml, i + 2), RdW(ml, i + 4)), Version));
    Inc(i, 6);
  end;
  Result := True;
end;

{ TryEntry prüft einen möglichen Token-Tabelleneintrag an einer Stelle: }
{ vier druckbare Token-Zeichen, Hersteller-ID bei +4, Gruppe bei +6, }
{ Item bei +8. Gruppe muss ein belegtes VM-Handle sein, Item mindestens }
{ 0Eh und gerade; so fallen Lücken und Zufallsbytes heraus. }
{ Entscheidend ist der letzte Test: Die Moniker-Liste muss sich wirklich }
{ lesen lassen und darf nicht leer sein. Erst dann gilt der Eintrag. }
{ Bei Misserfolg wird der halb gebaute Eintrag freigegeben, nichts bleibt liegen. }
function TTokenDB.TryEntry(const Data: TBytes; Off: Integer): TTokenEntry;
var
  manuf, group, item: Integer;
  e: TTokenEntry;
begin
  Result := nil;
  if not Printable4(Data, Off) then Exit;
  if Off + 10 > Length(Data) then Exit;
  manuf := RdW(Data, Off + 4);
  group := RdW(Data, Off + 6);
  item := RdW(Data, Off + 8);
  if not FGroups[group] or (item < $0E) or (item and 1 <> 0) then Exit;
  e := TTokenEntry.Create;
  try
    if not MonikerList(group, item, e.Monikers) or (e.Monikers.Count = 0) then
    begin
      e.Free;
      Exit;
    end;
  except
    e.Free;
    Exit;
  end;
  e.Token := Latin(Data, Off, Off + 4);
  e.Manuf := manuf;
  e.Group := group;
  e.Item := item;
  Result := e;
end;

function TTokenDB.FindExact(const Tok: string; Manuf: Integer): TTokenEntry;
var
  e: TTokenEntry;
begin
  for e in Entries do
    if (e.Token = Tok) and (e.Manuf = Manuf) then Exit(e);
  Result := nil;
end;

{ Load liest die Token-Tabelle aus dem DB-Map-Item. }
{ 2.x: reine Folge von 24-Byte-Einträgen, der erste Platz ist ungenutzt, }
{ aber TryEntry sortiert ihn wie jeden ungültigen Eintrag aus. }
{ 1.x: 10 Byte Kopf, dann 26-Byte-Einträge mit noch ungeklärten Lücken; }
{ darum wird geprüft gesucht: Treffer springt 26 weiter, sonst 2 Byte. }
{ Der 2-Byte-Schritt hält die Wortausrichtung und findet jeden Anfang. }
{ Add behält den ersten Eintrag je Token plus ID und verwirft Doppel. }
{ So wurde die Zuordnung Token zu Icon gelöst, die lange offen war. }
procedure TTokenDB.Load;
var
  data: TBytes;
  off: Integer;
  e: TTokenEntry;

  procedure Add(X: TTokenEntry);
  begin
    if FindExact(X.Token, X.Manuf) = nil then Entries.Add(X) else X.Free;
  end;

begin
  data := VM.DbMapItem;
  if Version = 2 then
  begin
    // array of TokenEntry (24 bytes); first slot is unused
    off := 0;
    while off < Length(data) - 23 do
    begin
      e := TryEntry(data, off);
      if e <> nil then Add(e);
      Inc(off, 24);
    end;
  end
  else
  begin
    // 1.x map item: 10-byte header, then 26-byte entries interleaved with gaps
    // whose meaning is not yet known -> validated scan
    off := 10;
    while off < Length(data) - 10 do
    begin
      e := TryEntry(data, off);
      if e <> nil then
      begin
        Add(e);
        Inc(off, 26);
      end
      else
        Inc(off, 2);
    end;
  end;
end;

function TTokenDB.Lookup(const Tok: string; Manuf: Integer): TTokenEntry;
var
  e: TTokenEntry;
begin
  Result := FindExact(Tok, Manuf);
  if Result <> nil then Exit;
  for e in Entries do
    if e.Token = Tok then Exit(e);
end;

function FindTokenDB(const Root: string): string;
const
  RELS: array[0..3] of string = ('SYSTEM/TOKEN.DB', 'TOKEN.DB', 'privdata/token_da.000', 'PRIVDATA/TOKEN_DA.000');
var
  rel, p: string;
  parts: TStringArray;
  cur, part: string;
begin
  Result := '';
  if Root = '' then Exit;
  for rel in RELS do
  begin
    // case-insensitive walk of each path component
    parts := rel.Split('/');
    cur := Root;
    for part in parts do
    begin
      p := FindCase(cur, part);
      if p = '' then begin cur := ''; Break; end;
      cur := p;
    end;
    if (cur <> '') and FileExists(cur) then Exit(cur);
  end;
end;

{ ---------------------------------------------------------------------------
  icons stored inside applications (geodes) }

{ Icons in Apps: Eine Geode besteht aus Ressourcen, manche davon sind }
{ LMEM-Bereiche mit Chunks; eine Icon-Liste ist ein solcher Chunk. }
type
  TChunk = record
    Handle: Integer;
    Data: TBytes;
  end;
  TChunks = array of TChunk;

{ LMemChunks zerlegt eine Ressource in ihre Chunks: Bei +2 steht der }
{ Offset der Handle-Tabelle, bei +10 die Anzahl ihrer Einträge. }
{ Jeder Eintrag ist ein Wort: der Zeiger auf die Chunk-Daten; davor bei }
{ Zeiger-2 steht die Länge plus 2. Handle ist die Stelle in der Tabelle }
{ selbst (Offset plus 2 mal Index), so verweisen andere Chunks darauf. }
{ Zeiger 0, FFFFh, zu klein oder außerhalb heißt leerer Chunk, übersprungen. }
{ Grenzen wie mindestens 10h Tabellen-Offset und höchstens 4000 Einträge }
{ schützen vor Ressourcen, die gar kein LMEM sind, aber so aussehen. }
function LMemChunks(const R: TBytes): TChunks;
var
  off, n, i, h, p, size, cnt: Integer;
begin
  Result := nil;
  if Length(R) < $14 then Exit;
  off := RdW(R, 2);
  n := RdW(R, 10);
  if (off < $10) or (off + 2 * n > Length(R)) or (n > 4000) then Exit;
  SetLength(Result, n);
  cnt := 0;
  for i := 0 to n - 1 do
  begin
    h := off + 2 * i;
    p := RdW(R, h);
    if (p = 0) or (p = $FFFF) or (p < 2) or (p > Length(R)) then Continue;
    size := RdW(R, p - 2) - 2;
    if (size >= 0) and (p + size <= Length(R)) then
    begin
      Result[cnt].Handle := h;
      Result[cnt].Data := Slice(R, p, p + size);
      Inc(cnt);
    end;
  end;
  SetLength(Result, cnt);
end;

function FindChunk(const C: TChunks; H: Integer; out Data: TBytes): Boolean;
var
  i: Integer;
begin
  for i := 0 to High(C) do
    if C[i].Handle = H then
    begin
      Data := C[i].Data;
      Exit(True);
    end;
  Result := False;
end;

type
  TResArray = array of TBytes;

{ 2.x-Geode-Kopf ab 100h: Ressourcenzahl 108h, Importe 10Ah, Exporte 10Ch, }
{ App-Chunk 114h, App-Ressource 116h. Danach Bibliotheksliste ab 158h }
{ mit 14 Byte je Import und Exportliste mit 4 Byte je Export; }
{ erst dahinter beginnt die Ressourcentabelle, darum diese Rechnung. }
{ 1.x-Geode-Kopf ab C0h: Exporte +52h, Importe +54h, Ressourcen +58h, }
{ App-Chunk +1Ch, App-Ressource +1Eh, Listen ab +60h, gleiche Satzgrößen. }
{ Ressourcentabelle: erst alle Größen als Wörter, dann alle Positionen }
{ als Doppelwörter; Position zählt bei 2.x ab 100h, bei 1.x ab Anfang. }
{ Mehr als 1000 Ressourcen oder Tabelle außerhalb heißt keine Geode; }
{ dann werden auch App-Chunk und App-Ressource auf unbekannt gesetzt. }
{ Jeder Fehler ergibt leer statt Teil-Ergebnissen, die falsch wirken. }
function GetResources(const D: TBytes; out AppChunk, AppRes: Integer): TResArray;
var
  nres, nimp, nexp, tab, base, h, i: Integer;
  p: LongWord;
  s: Integer;
begin
  Result := nil;
  AppChunk := -1;
  AppRes := -1;
  try
    if HasSig(D, SIG_V2) then
    begin
      nres := RdW(D, $108); nimp := RdW(D, $10A); nexp := RdW(D, $10C);
      AppChunk := RdW(D, $114); AppRes := RdW(D, $116);
      tab := $158 + 14 * nimp + 4 * nexp;
      base := $100;
    end
    else if HasSig(D, SIG_V1) then
    begin
      h := $C0;
      nexp := RdW(D, h + $52); nimp := RdW(D, h + $54);
      nres := RdW(D, h + $58);
      AppChunk := RdW(D, h + $1C); AppRes := RdW(D, h + $1E);
      tab := h + $60 + 14 * nimp + 4 * nexp;
      base := 0;
    end
    else
      Exit;
    if (tab + 6 * nres > Length(D)) or (nres > 1000) then
    begin
      AppChunk := -1; AppRes := -1;
      Exit;
    end;
    SetLength(Result, nres);
    for i := 0 to nres - 1 do
    begin
      s := RdW(D, tab + 2 * i);
      p := RdD(D, tab + 2 * nres + 4 * i);
      Result[i] := Slice(D, base + Int64(p), base + Int64(p) + s);
    end;
  except
    Result := nil;
    AppChunk := -1; AppRes := -1;
  end;
end;

{ GeodeIconLists findet jede Icon-Liste in der App, ohne schon zu deuten, }
{ welche zur App und welche zu Dokumenten gehört; das macht Classify. }
{ Zuerst alle Ressourcen in Chunks zerlegen; kaputte Ressourcen bleiben leer. }
{ Ein Chunk ist nur dann eine Liste, wenn seine Länge durch 6 teilbar ist }
{ und jedes Typwort Bit 80h trägt; das trennt Listen von Zufallsdaten. }
{ Jeder 6-Byte-Eintrag: Typ +0, Moniker-Chunk +2, Moniker-Ressource +4. }
{ Ressource 4000h heißt dieselbe Ressource, sonst zählen die unteren }
{ 12 Bits als Ressourcennummer. Ziel-Chunk muss existieren, sonst fällt }
{ die ganze Liste; eine halbe Liste wäre ein falsches Icon. }
{ Mindestens ein Moniker muss Grafik oder Text sein, sonst ist es Müll. }
{ InAppObject merkt, ob die Liste in der App-Objekt-Ressource liegt; }
{ das ist später das stärkste Zeichen für das App-Icon. }
function GeodeIconLists(const D: TBytes): TGeodeIconListList;
var
  appChunk, appRes, version, ri, k, i, t, mchunk, mres, target: Integer;
  res: TResArray;
  chunks: array of TChunks;
  c, md: TBytes;
  ok, anyUseful: Boolean;
  lst: TGeodeIconList;
  mon: TMoniker;
begin
  Result := TGeodeIconListList.Create(True);
  res := GetResources(D, appChunk, appRes);
  if Length(res) = 0 then Exit;
  if HasSig(D, SIG_V2) then version := 2 else version := 1;
  SetLength(chunks, Length(res));
  for ri := 0 to High(res) do
    try
      chunks[ri] := LMemChunks(res[ri]);
    except
      chunks[ri] := nil;
    end;
  for ri := 0 to High(res) do
    for k := 0 to High(chunks[ri]) do
    begin
      c := chunks[ri][k].Data;
      if (Length(c) < 6) or (Length(c) mod 6 <> 0) then Continue;
      ok := True;
      i := 0;
      while i < Length(c) do
      begin
        if RdW(c, i) and $80 = 0 then begin ok := False; Break; end;
        Inc(i, 6);
      end;
      if not ok then Continue;
      lst := TGeodeIconList.Create;
      anyUseful := False;
      i := 0;
      while i < Length(c) do
      begin
        t := RdW(c, i); mchunk := RdW(c, i + 2); mres := RdW(c, i + 4);
        if mres = $4000 then target := ri else target := mres and $0FFF;
        if (target > High(chunks)) or not FindChunk(chunks[target], mchunk, md) then
        begin
          ok := False;
          Break;
        end;
        mon := ParseMoniker(t, md, version);
        lst.Monikers.Add(mon);
        if mon.IsGraphic or (mon.Text <> '') then anyUseful := True;
        Inc(i, 6);
      end;
      if ok and anyUseful then
      begin
        lst.Resource := ri;
        lst.Chunk := chunks[ri][k].Handle;
        lst.InAppObject := (appRes >= 0) and (ri = appRes);
        Result.Add(lst);
      end
      else
        lst.Free;
    end;
end;

{ GeodeDocumentTokens liest, welche Dokumentarten eine App anlegt; }
{ die App meldet sie in den Daten ihres Dokument-Controllers. }
{ 2.x-Muster: 04 C0 00 02 00 00 00 00 00 plus Token, bei manchen Apps }
{ zusätzlich 07 6C 0A 00 plus Token. Token ist vier Zeichen plus ID-Wort. }
{ 1.x-Muster: 18 E7 plus Dokument-Token plus App-Token; nur wenn das }
{ App-Token mit dem Kopf-Token bei 14h übereinstimmt, ist es echt, }
{ sonst wären Zufallsbytes in Code oder Daten falsche Dokumentarten. }
{ AddTok nimmt nur druckbare Tokens und jedes Paar nur einmal, }
{ in Fundreihenfolge, weil diese Reihenfolge zur Icon-Zuordnung gehört. }
{ Nach einem Treffer geht es hinter dem ganzen Satz weiter, }
{ damit dieselben Bytes nicht noch einmal als Anfang zählen. }
function GeodeDocumentTokens(const D: TBytes): TTokenRefs;
const
  PRE_A: array[0..8] of Byte = ($04, $C0, $00, $02, $00, $00, $00, $00, $00);
  PRE_B: array[0..3] of Byte = ($07, $6C, $0A, $00);
var
  i, n, plen: Integer;
  v1: Boolean;
  appTok: TBytes;

  function MatchAt(Pos: Integer; const Pre: array of Byte): Boolean;
  var
    k: Integer;
  begin
    if Pos + Length(Pre) > Length(D) then Exit(False);
    for k := 0 to High(Pre) do
      if D[Pos + k] <> Pre[k] then Exit(False);
    Result := True;
  end;

  procedure AddTok(Off: Integer);
  var
    t: string;
    m, k: Integer;
  begin
    if not Printable4(D, Off) then Exit;
    t := Latin(D, Off, Off + 4);
    m := D[Off + 4] or (D[Off + 5] shl 8);
    for k := 0 to High(Result) do
      if (Result[k].Token = t) and (Result[k].Manuf = m) then Exit;
    n := Length(Result);
    SetLength(Result, n + 1);
    Result[n].Token := t;
    Result[n].Manuf := m;
  end;

var
  k: Integer;
  same: Boolean;
begin
  Result := nil;
  v1 := HasSig(D, SIG_V1);
  i := 0;
  if v1 then
  begin
    appTok := Slice(D, $14, $1A);
    while i + 14 <= Length(D) do
    begin
      if (D[i] = $18) and (D[i + 1] = $E7) and (Length(appTok) = 6) then
      begin
        same := True;
        for k := 0 to 5 do
          if D[i + 8 + k] <> appTok[k] then begin same := False; Break; end;
        if same then
        begin
          AddTok(i + 2);
          Inc(i, 14);
          Continue;
        end;
      end;
      Inc(i);
    end;
  end
  else
  begin
    while i < Length(D) do
    begin
      plen := 0;
      if MatchAt(i, PRE_A) then plen := Length(PRE_A)
      else if MatchAt(i, PRE_B) then plen := Length(PRE_B);
      if (plen > 0) and (i + plen + 6 <= Length(D)) then
      begin
        AddTok(i + plen);
        Inc(i, plen + 6);
        Continue;
      end;
      Inc(i);
    end;
  end;
end;

constructor TGeodeIcons.Create;
begin
  All := TGeodeIconListList.Create(True);
end;

destructor TGeodeIcons.Destroy;
begin
  All.Free;
  inherited Destroy;
end;

function TGeodeIcons.ForToken(const Tok: string; Manuf: Integer): TGeodeIconList;
var
  i: Integer;
begin
  for i := 0 to High(DocumentTokens) do
    if (i <= High(Documents)) and (DocumentTokens[i].Token = Tok) then Exit(Documents[i]);
  Result := nil;
end;

function DimCount(L: TIconSet): Integer;
var
  m: TMoniker;
  k: Integer;
begin
  Result := 0;
  for m in L.Monikers do
    if m.IsGraphic then
      for k := 0 to 2 do
        if (m.BW = ICON_DIMS[k, 0]) and (m.BH = ICON_DIMS[k, 1]) then
        begin
          Inc(Result);
          Break;
        end;
end;

{ ClassifyGeodeIcons sortiert alle Listen einer App in App-Icon, }
{ Dokument-Icons und Rest. Besitz aller Listen geht ans Ergebnis über, }
{ damit nichts doppelt freigegeben wird oder verloren geht. }
{ Werkzeug-Listen und Listen ohne Grafik scheiden zuerst aus. }
{ App-Icon-Wahl in drei Stufen: in App-Objekt-Ressource mit Namen, }
{ dann dort ohne Namen, dann irgendeine Liste mit Namen. }
{ Der Name ist das Zeichen, weil nur die App-Liste den App-Namen trägt. }
{ Dokument-Kandidaten sind der Rest ohne Namen, aber mit Icon-Größen; }
{ sie werden stabil nach DimCount absteigend sortiert, beste zuerst. }
{ Dann werden sie der Reihe nach den gemeldeten Dokument-Tokens zugeordnet, }
{ höchstens so viele, wie es Tokens und Kandidaten gibt. }
{ Alles Übrige bleibt Others und wird in der Galerie trotzdem gezeigt. }
{ Reihenfolge der Icon-Herkunft insgesamt: App selbst, erzeugende App, }
{ Token-Datenbank, zuletzt Standard-Icon; hier entsteht Stufe eins und zwei. }
function ClassifyGeodeIcons(const D: TBytes): TGeodeIcons;
var
  lists: TGeodeIconListList;
  graphic, rest, cands: array of TGeodeIconList;
  l, tmp: TGeodeIconList;
  i, j, n: Integer;
  isDoc: Boolean;
begin
  Result := TGeodeIcons.Create;
  lists := GeodeIconLists(D);
  // move ownership of all lists into the result
  while lists.Count > 0 do
    Result.All.Add(lists.Extract(lists[0]));
  lists.Free;
  graphic := nil;
  for l in Result.All do
    if (not l.IsTool) and (l.BestIconDefault <> nil) then
    begin
      SetLength(graphic, Length(graphic) + 1);
      graphic[High(graphic)] := l;
    end;
  Result.App := nil;
  for l in graphic do
    if l.InAppObject and l.HasText then begin Result.App := l; Break; end;
  if Result.App = nil then
    for l in graphic do
      if l.InAppObject then begin Result.App := l; Break; end;
  if Result.App = nil then
    for l in graphic do
      if l.HasText then begin Result.App := l; Break; end;
  rest := nil;
  for l in graphic do
    if l <> Result.App then
    begin
      SetLength(rest, Length(rest) + 1);
      rest[High(rest)] := l;
    end;
  Result.DocumentTokens := GeodeDocumentTokens(D);
  cands := nil;
  for l in rest do
    if (not l.HasText) and (DimCount(l) > 0) then
    begin
      SetLength(cands, Length(cands) + 1);
      cands[High(cands)] := l;
    end;
  // stable sort by descending DimCount (insertion sort)
  for i := 1 to High(cands) do
  begin
    tmp := cands[i];
    j := i - 1;
    while (j >= 0) and (DimCount(cands[j]) < DimCount(tmp)) do
    begin
      cands[j + 1] := cands[j];
      Dec(j);
    end;
    cands[j + 1] := tmp;
  end;
  n := Length(Result.DocumentTokens);
  if n > Length(cands) then n := Length(cands);
  SetLength(Result.Documents, n);
  for i := 0 to n - 1 do Result.Documents[i] := cands[i];
  Result.Others := nil;
  for l in rest do
  begin
    isDoc := False;
    for i := 0 to n - 1 do
      if Result.Documents[i] = l then isDoc := True;
    if not isDoc then
    begin
      SetLength(Result.Others, Length(Result.Others) + 1);
      Result.Others[High(Result.Others)] := l;
    end;
  end;
end;

{ ---------------------------------------------------------------------------
  application details }

{ AttrText übersetzt die GeodeAttrs-Bits in Worte: 8000h Prozess, }
{ 4000h Bibliothek, 2000h Treiber, 1000h hält Datei offen, 0800h System, }
{ 0400h mehrfach startbar, 0200h Anwendung. Kein Bit ergibt einen Strich. }
function TGeodeInfo.AttrText: string;
const
  BITS: array[0..6] of Integer = ($8000, $4000, $2000, $1000, $0800, $0400, $0200);
  NAMES: array[0..6] of string = ('Prozess', 'Bibliothek', 'Treiber', 'hält Datei offen', 'System',
    'mehrfach startbar', 'Anwendung');
var
  i: Integer;
begin
  Result := '';
  for i := 0 to 6 do
    if Attrs and BITS[i] <> 0 then
    begin
      if Result <> '' then Result := Result + ', ';
      Result := Result + NAMES[i];
    end;
  if Result = '' then Result := '–';
end;

function TGeodeInfo.LibsText: string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(Libraries) do
  begin
    if Result <> '' then Result := Result + ', ';
    Result := Result + Format('%s %d.%d', [Libraries[i].Name, Libraries[i].Major, Libraries[i].Minor]);
  end;
  if Result = '' then Result := '–';
end;

{ GeodeInfo sammelt die App-Details für die Detailansicht. }
{ 2.x: Attrs 100h, Zahlen 108h-10Ch, interner Name 12Ch-133h, }
{ Erweiterung 134h-137h, Bibliotheksliste ab 158h. }
{ 1.x-Kopf ab C0h: Attrs +22h, Name +34h, Erweiterung +3Ch, }
{ Exporte +52h, Importe +54h, Ressourcen +58h, Liste ab +60h. }
{ Jeder Import-Satz ist 14 Byte: Name 8 Byte, dann Haupt- und }
{ Neben-Protokoll als Wörter bei +10 und +12; dazwischen bleibt ein Wort frei. }
{ Höchstens 64 Bibliotheken werden gezeigt, mehr wäre ein Lesefehler. }
{ Bei jedem Fehler ist das Ergebnis ungültig statt halb gefüllt. }
{ Dokument-Tokens kommen aus GeodeDocumentTokens, nicht aus dem Kopf. }
function GeodeInfo(const D: TBytes): TGeodeInfo;
var
  nres, nimp, nexp, attrs, libStart, h, i, p, cnt: Integer;
  nm, ex: string;
begin
  Result := Default(TGeodeInfo);
  try
    if HasSig(D, SIG_V2) then
    begin
      nres := RdW(D, $108); nimp := RdW(D, $10A); nexp := RdW(D, $10C);
      attrs := RdW(D, $100);
      nm := Latin(D, $12C, $134); ex := Latin(D, $134, $138);
      libStart := $158;
    end
    else if HasSig(D, SIG_V1) then
    begin
      h := $C0;
      nexp := RdW(D, h + $52); nimp := RdW(D, h + $54);
      nres := RdW(D, h + $58);
      attrs := RdW(D, h + $22);
      nm := Latin(D, h + $34, h + $3C); ex := Latin(D, h + $3C, h + $40);
      libStart := h + $60;
    end
    else
      Exit;
    cnt := nimp;
    if cnt > 64 then cnt := 64;
    SetLength(Result.Libraries, cnt);
    for i := 0 to cnt - 1 do
    begin
      p := libStart + 14 * i;
      Result.Libraries[i].Name := TrimTok(Latin(D, p, p + 8));
      Result.Libraries[i].Major := RdW(D, p + 10);
      Result.Libraries[i].Minor := RdW(D, p + 12);
    end;
    Result.Name := TrimTok(nm);
    Result.Ext := TrimTok(ex);
    Result.Attrs := attrs;
    Result.ResourceCount := nres;
    Result.ExportCount := nexp;
    Result.DocumentTokens := GeodeDocumentTokens(D);
    Result.Valid := True;
  except
    Result := Default(TGeodeInfo);
  end;
end;

{ ---------------------------------------------------------------------------
  folder files of GEOS 2.x / FreeGEOS }

{ Standardpfade sind GEOS-Nummern für feste Ordner der Installation: }
{ 01h Hauptordner, 03h WORLD, 05h DOCUMENT, 07h SYSTEM und so weiter, }
{ immer ungerade Nummern in Zweierschritten. Verknüpfungen speichern }
{ diese Nummer statt eines absoluten Pfades und bleiben so gültig, }
{ wenn die Installation woanders liegt. Unbekannt ergibt das Nullzeichen, }
{ damit Aufrufer es von leer (Hauptordner) unterscheiden können. }
function StandardPathDir(SP: Integer): string;
begin
  case SP of
    $01: Result := '';
    $03: Result := 'WORLD';
    $05: Result := 'DOCUMENT';
    $07: Result := 'SYSTEM';
    $09: Result := 'PRIVDATA';
    $0B: Result := 'PRIVDATA/STATE';
    $0D: Result := 'USERDATA/FONT';
    $0F: Result := 'PRIVDATA/SPOOL';
    $11: Result := 'SYSTEM/SYSAPPL';
    $13: Result := 'USERDATA';
    $15: Result := 'SYSTEM/MOUSE';
    $17: Result := 'SYSTEM/PRINTER';
    $19: Result := 'SYSTEM/FS';
    $1B: Result := 'SYSTEM/VIDEO';
    $1D: Result := 'SYSTEM/SWAP';
    $1F: Result := 'SYSTEM/KBD';
    $21: Result := 'SYSTEM/FONT';
    $23: Result := 'SYSTEM/IMPEX';
    $25: Result := 'SYSTEM/TASK';
    $27: Result := 'USERDATA/HELP';
    $29: Result := 'USERDATA/TEMPLATE';
    $2B: Result := 'SYSTEM/POWER';
    $2D: Result := 'DOSROOM';
    $2F: Result := 'SYSTEM/HWR';
    $31: Result := 'PRIVDATA/WASTE';
    $33: Result := 'PRIVDATA/BACKUP';
    $35: Result := 'SYSTEM/PAGER';
    $37: Result := 'USERDATA/COMPO';
  else Result := #0;                      // unknown
  end;
end;

function StandardPathName(SP: Integer): string;
begin
  case SP of
    $01: Result := 'GEOS-Hauptordner';
    $03: Result := 'WORLD';
    $05: Result := 'DOCUMENT';
    $07: Result := 'SYSTEM';
    $09: Result := 'PRIVDATA';
    $11: Result := 'SYSTEM\SYSAPPL';
    $13: Result := 'USERDATA';
    $29: Result := 'Vorlagen';
    $31: Result := 'Papierkorb';
  else
    Result := StandardPathDir(SP);
    if Result = #0 then Result := Format('Standardpfad 0x%x', [SP]);
  end;
end;

function TGeosLink.IsDir: Boolean;
begin
  Result := Attrs and $10 <> 0;
end;

function TGeosLink.TargetText: string;
var
  b: string;
begin
  if StdPath < 0 then Exit(Path);
  b := StandardPathName(StdPath);
  if (Path = '') or (Path = '.') then Result := b else Result := b + '\' + Path;
end;

function FindCase(const Folder, AName: string): string;
var
  sr: TSearchRec;
  p: string;
begin
  Result := '';
  p := IncludeTrailingPathDelimiter(Folder) + AName;
  if FileExists(p) or DirectoryExists(p) then Exit(p);
  if FindFirst(IncludeTrailingPathDelimiter(Folder) + '*', faAnyFile or faDirectory, sr) = 0 then
  try
    repeat
      if UTF8LowerCase(sr.Name) = UTF8LowerCase(AName) then
        Exit(IncludeTrailingPathDelimiter(Folder) + sr.Name);
    until FindNext(sr) <> 0;
  finally
    FindClose(sr);
  end;
end;

{ ParseDirName liest @DIRNAME.000, nur 2.x: GeoWorks 1.x kennt keine }
{ langen Ordnernamen. Der GEOS-Kopf trägt Langname und Token des Ordners, }
{ z. B. ein eigenes Ordner-Icon; danach ab 100h die Verknüpfungen. }
{ Jeder Satz beginnt mit LN00 und ist 71h Byte Kopf plus drei Teile: }
{ Längen bei +6Bh, +6Dh, +6Fh für Daten-, Pfad- und Zusatzteil. }
{ Im Kopf wie im Dateikopf: Langname +04h, Release +2Ch, Protokoll +34h, }
{ Token +38h, Ersteller +3Eh, Typ +28h; dazu Attribute +54h und }
{ Ziel-ID +57h als Doppelwort. Der Pfad steht im zweiten Teil. }
{ Beginnt der Datenteil mit Nullbyte, folgt bei +1 die Standardpfad-Nummer; }
{ sonst ist es ein Laufwerksziel wie A:\. mit Laufwerksbuchstaben. }
{ Nächster Satz steht hinter Kopf plus allen drei Teilen; fehlt LN00, }
{ ist die Liste zu Ende. Ein Lesefehler verwirft alles statt Halbwissen. }
function ParseDirName(const D: TBytes): TDirName;
var
  h: TGeosHeader;
  i, ds, ps, ex, n, k: Integer;
  body: TBytes;
  ln: TGeosLink;
begin
  Result := nil;
  h := ParseHeader(D);
  if (not h.Valid) or (h.Version <> 2) then Exit;
  Result := TDirName.Create;
  Result.LongName := h.LongName;
  Result.Token := h.Token;
  Result.TokenManuf := h.TokenManuf;
  i := $100;
  try
    while (i + $71 <= Length(D)) and (Latin(D, i, i + 4) = 'LN00') do
    begin
      ln := Default(TGeosLink);
      ln.TypeId := RdW(D, i + $28);
      ds := RdW(D, i + $6B); ps := RdW(D, i + $6D); ex := RdW(D, i + $6F);
      body := Slice(D, i + $71, i + $71 + ds + ps + ex);
      ln.Path := GeosText(body, ds, ds + ps);
      if (ds >= 3) and (Length(body) >= 3) and (body[0] = 0) then ln.StdPath := RdW(body, 1)
      else ln.StdPath := -1;
      ln.LongName := GeosText(D, i + 4, i + $28);
      ln.Token := Latin(D, i + $38, i + $3C);
      ln.TokenManuf := RdW(D, i + $3C);
      ln.Creator := Latin(D, i + $3E, i + $42);
      ln.CreatorManuf := RdW(D, i + $42);
      ln.Attrs := RdB(D, i + $54);
      ln.TargetId := RdD(D, i + $57);
      for k := 0 to 3 do ln.Release[k] := RdW(D, i + $2C + 2 * k);
      for k := 0 to 1 do ln.Protocol[k] := RdW(D, i + $34 + 2 * k);
      n := Length(Result.Links);
      SetLength(Result.Links, n + 1);
      Result.Links[n] := ln;
      i := i + $71 + ds + ps + ex;
    end;
  except
    // keep the links read so far (Python would raise; read_dirname returns None then)
    FreeAndNil(Result);
  end;
end;

function ReadDirName(const Folder: string): TDirName;
var
  p: string;
begin
  Result := nil;
  p := FindCase(Folder, '@DIRNAME.000');
  if (p = '') or not FileExists(p) then Exit;
  try
    Result := ParseDirName(LoadFile(p));
  except
    Result := nil;
  end;
end;

{ Ratio deutet Fensterangaben von GeoManager: Ohne Bit 8000h sind es Punkte. }
{ Mit Bit ist es ein Anteil des Bildschirms: Bits 13-10 ganzer Teil, }
{ untere 10 Bits Bruchteil in 1024steln, angezeigt als Prozent. }
function Ratio(V: Integer): string;
var
  val: Double;
begin
  if V and $8000 = 0 then Exit(IntToStr(V) + ' Punkte');
  val := ((V shr 10) and 15) + (V and $3FF) / 1024;
  Result := Format('%.0f %%', [val * 100]);
end;

function TDirInfo.Describe: string;
begin
  if WindowValid then
    Result := 'Fenstergröße: ' + Ratio(WinSize[0]) + ' × ' + Ratio(WinSize[1]) + ' des Bildschirms' + LineEnding +
      'Fensterposition: ' + Ratio(WinPos[0]) + ' von links, ' + Ratio(WinPos[1]) + ' von oben' + LineEnding +
      'Ansicht: ' + View + LineEnding + 'Sortierung: ' + Sort + LineEnding +
      'Angezeigt: ' + Types + '; ' + Attrs
  else
    Result := 'Fensterangaben: nicht gespeichert (keine gültigen Werte in der Datei)';
  if Length(Positions) > 0 then
    Result := Result + LineEnding + 'Gespeicherte Symbol-Positionen: ' + IntToStr(Length(Positions))
  else
    Result := Result + LineEnding +
      'Gespeicherte Symbol-Positionen: keine (erst ab NewDeal 3.2a / Ensemble 4 mit ISUI)';
end;

function FlagText(Value: Integer; const Bits: array of Integer; const Names: array of string): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(Bits) do
    if Value and Bits[i] <> 0 then
    begin
      if Result <> '' then Result := Result + ', ';
      Result := Result + Names[i];
    end;
  if Result = '' then Result := '–';
end;

function CoordOk(V: Integer): Boolean;
begin
  Result := ((V and $8000 <> 0) and (V and $4000 = 0) and (((V shr 10) and 15) <= 1)) or (V < $1000);
end;

{ ParseDirInfo liest @DIRECTO.000, die VM-Datei von GeoManager (DirInfo). }
{ Der Map-Block trägt die Fensterdaten: Protokoll +10h, Zeiger auf das }
{ Positions-Array +11h, Fenstergröße +13h und +15h, Position +17h und +19h, }
{ Ansicht +1Bh, Sortierung +1Ch, Attribute +1Dh, Dateitypen +1Eh, je ein Byte. }
{ Beim Array-Zeiger steht davor die Länge plus 2, wie bei DB-Items. }
{ Array-Kopf: Anzahl +0, Satzgröße +2, Kopfzeilengröße +6 wenn vorhanden, }
{ sonst 8. Jeder Satz: X +0, Y +2 vorzeichenbehaftet, Flags +4, FileID +5. }
{ FileID ist der Hash des DOS-Pfades und ordnet Position zu Datei zu. }
{ WindowValid verlangt alle Koordinaten plausibel und Ansicht/Typen als }
{ genau eine der Stufen 1,2,4,8; sonst gelten die Angaben als nicht gespeichert. }
{ Ansicht, Sortierung, Typen und Attribute sind Bitlisten für die Anzeige. }
{ Die VM-Datei wird nach dem Map-Block sofort freigegeben, die Bytes bleiben. }
function ParseDirInfo(const D: TBytes): TDirInfo;
var
  vm: TVMFile;
  m, chunk: TBytes;
  arr, ptr, count, esize, hsize, k, mode, sort, attrs, types, n: Integer;
begin
  vm := TVMFile.Create(D);
  try
    m := vm.Block(vm.MapBlock);
  finally
    vm.Free;
  end;
  Result := TDirInfo.Create;
  try
    Result.Protocol := RdB(m, $10);
    arr := RdW(m, $11);
    Result.WinSize[0] := RdW(m, $13); Result.WinSize[1] := RdW(m, $15);
    Result.WinPos[0] := RdW(m, $17); Result.WinPos[1] := RdW(m, $19);
    mode := RdB(m, $1B); sort := RdB(m, $1C); attrs := RdB(m, $1D); types := RdB(m, $1E);
    ptr := RdW(m, arr);
    chunk := Slice(m, ptr, ptr + RdW(m, ptr - 2) - 2);
    count := RdW(chunk, 0);
    esize := RdW(chunk, 2);
    if Length(chunk) >= 8 then hsize := RdW(chunk, 6) else hsize := 8;
    Result.Positions := nil;
    for k := 0 to count - 1 do
      if hsize + (k + 1) * esize <= Length(chunk) then
      begin
        n := Length(Result.Positions);
        SetLength(Result.Positions, n + 1);
        Result.Positions[n].X := RdSW(chunk, hsize + k * esize);
        Result.Positions[n].Y := RdSW(chunk, hsize + k * esize + 2);
        Result.Positions[n].Flags := RdB(chunk, hsize + k * esize + 4);
        Result.Positions[n].FileId := RdD(chunk, hsize + k * esize + 5);
      end;
    Result.WindowValid := CoordOk(Result.WinSize[0]) and CoordOk(Result.WinSize[1]) and
      CoordOk(Result.WinPos[0]) and CoordOk(Result.WinPos[1]) and (mode in [1, 2, 4, 8]) and
      (types in [1, 2, 4, 8]) and (sort > 0) and (sort < $40) and (attrs < $80);
    Result.View := FlagText(mode, [8, 4, 2, 1], ['nur Namen', 'Namen und Details', 'große Symbole', 'kleine Symbole']);
    Result.Sort := FlagText(sort, [$20, $10, 8, 4, 2, 1], ['Erstelldatum', 'Name', 'Erweiterung', 'Datum', 'Größe',
      'DOS-Reihenfolge']);
    Result.Types := FlagText(types, [8, 4, 2, 1], ['alle Dateien', 'nur Ordner', 'nur Programme', 'nur Daten']);
    Result.Attrs := FlagText(attrs, [$40, $20, $10, 8, 4, 2, 1], ['alle Attribute', 'schreibgeschützte', 'Archiv',
      'versteckte', 'System', 'kompakt', 'Ordner-Info-Zeile']);
  except
    FreeAndNil(Result);
    raise;
  end;
end;

function ReadDirInfo(const Folder: string): TDirInfo;
var
  p: string;
begin
  Result := nil;
  p := FindCase(Folder, '@DIRECTO.000');
  if (p = '') or not FileExists(p) then Exit;
  try
    Result := ParseDirInfo(LoadFile(p));
  except
    Result := nil;
  end;
end;

{ DOS names inside GEOS are code page 437; characters outside it -> '?' }
{ DOS-Namen stehen in GEOS in Codepage 437; für den FileID-Hash müssen }
{ die Namen exakt in diese Bytes zurück, Umlaute inklusive. }
{ Zeichen außerhalb der Codepage werden Fragezeichen, wie unter DOS. }
{ CP437_HIGH ist die Rückwärtstabelle für Bytes ab 128. }
function ToCP437(const S: string): RawByteString;
var
  u: UnicodeString;
  i, k: Integer;
  c: Word;
begin
  u := UTF8Decode(S);
  SetLength(Result, Length(u));
  for i := 1 to Length(u) do
  begin
    c := Ord(u[i]);
    if c < 128 then Result[i] := Chr(c)
    else
    begin
      Result[i] := '?';
      for k := 0 to 127 do
        if CP437_HIGH[k] = c then begin Result[i] := Chr(128 + k); Break; end;
    end;
  end;
end;

{ Der FileID-Hash ist einfach: id gleich id mal 33 plus Zeichen, }
{ über den DOS-Pfad, Backslash ausgenommen, alles modulo 2 hoch 32. }
{ Startwert ist der unbekannte Ordner-Anteil, den MatchPositions sucht. }
{ QWord verhindert, dass die Multiplikation vor dem Maskieren überläuft. }
function FileIdHashRaw(const S: RawByteString; Start: LongWord): LongWord;
var
  i: Integer;
  v: QWord;
begin
  v := Start;
  for i := 1 to Length(S) do
    if S[i] <> '\' then
      v := (v * 33 + Ord(S[i])) and $FFFFFFFF;
  Result := LongWord(v);
end;

function FileIdHash(const Text: string; Start: LongWord): LongWord;
begin
  Result := FileIdHashRaw(ToCP437(Text), Start);
end;

{ InvMod32 berechnet die Umkehrung einer ungeraden Zahl modulo 2 hoch 32 }
{ mit Newton-Schritten; jede Runde verdoppelt die richtigen Bits, }
{ fünf Runden reichen für 32 Bit. Damit lässt sich der Hash rückwärts }
{ rechnen, statt alle möglichen Ordnerpfade durchzuprobieren. }
function InvMod32(A: LongWord): LongWord;
var
  x: QWord;
  i: Integer;
begin
  // Newton iteration for the inverse of an odd number modulo 2^32
  x := A;
  for i := 1 to 5 do
    x := (x * ((2 - QWord(A) * x) and $FFFFFFFF)) and $FFFFFFFF;
  Result := LongWord(x);
end;

function PowMod32(B: LongWord; E: Integer): LongWord;
var
  r: QWord;
  i: Integer;
begin
  r := 1;
  for i := 1 to E do r := (r * B) and $FFFFFFFF;
  Result := LongWord(r);
end;

{ MatchPositions ordnet gespeicherte Symbol-Positionen den Dateien zu. }
{ Problem: Die FileID enthält den ganzen DOS-Pfad im Emulator, }
{ der Ordner-Anteil ist hier unbekannt, nur die Dateinamen sind bekannt. }
{ Hash eines Namens mit Startwert s ist s mal 33 hoch Länge plus Namens-Hash. }
{ Also ist s gleich FileID minus Namens-Hash, mal Umkehrung von 33 hoch Länge. }
{ Jede Position mit jedem Namen ergibt einen Kandidaten für s; }
{ der richtige Ordner-Anteil taucht bei vielen Dateien immer wieder auf, }
{ falsche Paare streuen. Darum gewinnt der häufigste Kandidat. }
{ Bei nur einem Treffer und mehreren Positionen wird nichts zugeordnet, }
{ weil ein einzelner Zufallstreffer keine Zuordnung beweist. }
{ Danach wird vorwärts geprüft: Nur Namen, deren Hash mit dem gewählten }
{ Startwert exakt die FileID ergibt, bekommen die Position. }
{ Namen werden vorher groß und in Codepage 437 gebracht, wie unter DOS. }
{ Gleicher Name zweimal: Der letzte Wert gewinnt, wie im Python-Dict. }
{ Geprüft an Ensemble 4.13: 70 von 72 Positionen richtig zugeordnet. }
function MatchPositions(const Positions: TIconPositions; const DosNames: array of string): TNamedPositions;
type
  TCand = record
    Value: LongWord;
    Count, First: Integer;
  end;
var
  names: array of RawByteString;
  hashes, invs: array of LongWord;
  cands: array of TCand;
  i, j, k, nc, best, order: Integer;
  v, base: LongWord;
  found: Boolean;
begin
  Result := nil;
  if Length(Positions) = 0 then Exit;
  SetLength(names, Length(DosNames));
  SetLength(hashes, Length(DosNames));
  SetLength(invs, Length(DosNames));
  for j := 0 to High(DosNames) do
  begin
    names[j] := ToCP437(UTF8UpperCase(DosNames[j]));
    hashes[j] := FileIdHashRaw(names[j], 0);
    invs[j] := InvMod32(PowMod32(33, Length(names[j])));
  end;
  cands := nil;
  nc := 0;
  order := 0;
  for i := 0 to High(Positions) do
    for j := 0 to High(names) do
    begin
      v := LongWord((QWord(LongWord(Positions[i].FileId - hashes[j])) * invs[j]) and $FFFFFFFF);
      found := False;
      for k := 0 to nc - 1 do
        if cands[k].Value = v then
        begin
          Inc(cands[k].Count);
          found := True;
          Break;
        end;
      if not found then
      begin
        if nc >= Length(cands) then SetLength(cands, nc * 2 + 64);
        cands[nc].Value := v;
        cands[nc].Count := 1;
        cands[nc].First := order;
        Inc(nc);
      end;
      Inc(order);
    end;
  if nc = 0 then Exit;
  best := 0;
  for k := 1 to nc - 1 do
    if cands[k].Count > cands[best].Count then best := k;
  base := cands[best].Value;
  if cands[best].Count < 2 then
    if Length(Positions) >= 2 then Exit;
  for i := 0 to High(Positions) do
    for j := 0 to High(names) do
      if FileIdHashRaw(names[j], base) = Positions[i].FileId then
      begin
        // same name may appear twice (Python dict keeps the last value)
        found := False;
        for k := 0 to High(Result) do
          if Result[k].Name = DosNames[j] then
          begin
            Result[k].X := Positions[i].X;
            Result[k].Y := Positions[i].Y;
            found := True;
          end;
        if not found then
        begin
          SetLength(Result, Length(Result) + 1);
          Result[High(Result)].Name := DosNames[j];
          Result[High(Result)].X := Positions[i].X;
          Result[High(Result)].Y := Positions[i].Y;
        end;
      end;
end;

{ ---------------------------------------------------------------------------
  search }

{ NewQuery setzt die Vorgabe: Hersteller-ID -1 heißt beliebig, Art alle. }
{ Matches prüft alle gesetzten Felder; leere Felder schränken nichts ein. }
{ Text sucht als Teilwort in Langname oder DOS-Name, ohne Groß-/Kleinschreibung. }
{ Token und Ersteller müssen exakt passen, Hersteller-ID darf auf Token }
{ oder Ersteller passen. Art nutzt Typname und GeodeKind gemeinsam, }
{ damit Anwendungen auch Programme ohne Anwendungsbit einschließt. }
function NewQuery: TSearchQuery;
begin
  Result := Default(TSearchQuery);
  Result.Manuf := -1;
  Result.Kind := 'alle';
end;

function TSearchQuery.Matches(const AName: string; const H: TGeosHeader): Boolean;
var
  t, k: string;
begin
  Result := False;
  if Text <> '' then
  begin
    t := UTF8LowerCase(Text);
    if (Pos(t, UTF8LowerCase(H.LongName)) = 0) and (Pos(t, UTF8LowerCase(AName)) = 0) then Exit;
  end;
  if (Token <> '') and (H.TokenTrim <> Token) then Exit;
  if (Creator <> '') and (H.CreatorTrim <> Creator) then Exit;
  if (Manuf >= 0) and (Manuf <> H.TokenManuf) and (Manuf <> H.CreatorManuf) then Exit;
  if (Version <> 0) and (H.Version <> Version) then Exit;
  if (Kind = 'Programme') and (Copy(H.TypeName, 1, 8) <> 'Programm') then Exit;
  k := H.GeodeKind;
  if (Kind = 'Anwendungen') and not ((k = 'Anwendung') or (k = 'Programm')) then Exit;
  if (Kind = 'Treiber') and (k <> 'Treiber') then Exit;
  if (Kind = 'Bibliotheken') and (k <> 'Bibliothek') then Exit;
  if (Kind = 'Dokumente') and (Copy(H.TypeName, 1, 8) <> 'Dokument') then Exit;
  if (Kind = 'Daten') and (Copy(H.TypeName, 1, 5) <> 'Daten') then Exit;
  Result := True;
end;

function CompareLower(List: TStringList; I1, I2: Integer): Integer;
var
  a, b: string;
begin
  a := LowerCase(List[I1]);
  b := LowerCase(List[I2]);
  if a < b then Result := -1 else if a > b then Result := 1 else Result := 0;
end;

{ SearchFiles durchsucht eine Installation oder einen Ordner mit Unterordnern. }
{ Gelesen werden nur die Dateiköpfe, darum ist auch eine ganze }
{ GeoWorks-Installation schnell durchsucht; die Oberfläche läuft im Hintergrund. }
{ Je Ordner erst Dateien, dann Unterordner, beide alphabetisch sortiert, }
{ damit Trefferreihenfolge stabil und wiederholbar ist. }
{ @DIRNAME.000 und @DIRECTO.000 sind Verwaltungsdateien, keine Treffer. }
{ Stop wird vor jeder Datei gefragt, Fortschritt alle 200 Dateien gemeldet; }
{ so bleibt Abbrechen reaktionsschnell, ohne die Anzeige zu fluten. }
{ Ein Treffer muss gültigen Kopf haben und zur Abfrage passen; }
{ OnHit bekommt Pfad und Kopf und entscheidet selbst über die Anzeige. }
{ Punkt und Doppelpunkt werden übersprungen, sonst liefe die Suche endlos. }
procedure SearchFiles(const Root: string; const Q: TSearchQuery; OnHit: TSearchHit; Stop: TSearchStop;
  Progress: TSearchProgress);
var
  n: Integer;
  stopped: Boolean;

  procedure Walk(const Dir: string);
  var
    sr: TSearchRec;
    files, dirs: TStringList;
    i: Integer;
    p, up: string;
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
      files.CustomSort(@CompareLower);
      dirs.CustomSort(@CompareLower);
      for i := 0 to files.Count - 1 do
      begin
        if Assigned(Stop) and Stop() then begin stopped := True; Exit; end;
        Inc(n);
        if Assigned(Progress) and (n mod 200 = 0) then Progress(n);
        up := UpperCase(files[i]);
        if (up = '@DIRNAME.000') or (up = '@DIRECTO.000') then Continue;
        p := IncludeTrailingPathDelimiter(Dir) + files[i];
        h := ReadHeader(p);
        if h.Valid and Q.Matches(files[i], h) then OnHit(p, h);
      end;
      for i := 0 to dirs.Count - 1 do
      begin
        if stopped then Exit;
        Walk(IncludeTrailingPathDelimiter(Dir) + dirs[i]);
      end;
    finally
      files.Free;
      dirs.Free;
    end;
  end;

begin
  n := 0;
  stopped := False;
  Walk(Root);
end;

end.
