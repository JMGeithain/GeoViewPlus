{ GeoViewPlus: CSV / HTML export, token database export, Explorer context menu.
  Möllerjaner (c) 2026 Johannes Möller }
unit gvpexport;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, geoscore, gvpimages, gvpcontext;

// Schreibt Ergebnisse nach außen: CSV-/HTML-Listen, Export aller
// Token-Icons und (Windows) den Explorer-Kontextmenü-Eintrag. Bekommt
// fertige Zeilen (TCsvRow), weiß nichts von Fenstern.
// TExportProgress meldet den Fortschritt an die Oberfläche.
type
  TCsvRow = array of string;
  TExportProgress = procedure(K, N: Integer) of object;

// Die Spalten der CSV-Datei in fester Reihenfolge. RowFor füllt
// sie über die Namen, damit Reihenfolge und Inhalt nicht
// auseinanderlaufen können.
const
  CSV_COLUMNS: array[0..16] of string = ('GEOS-Name', 'DOS-Name', 'Ordner', 'Typ', 'GEOS-Version', 'Token',
    'Token-ID', 'Ersteller', 'Ersteller-Token-ID', 'Release', 'Protokoll', 'Größe', 'Erstellt',
    'Geändert', 'Copyright', 'Notizen', 'Icon-Quelle');

function RowFor(E: TEntry; const FolderLabel: string = ''): TCsvRow;
procedure WriteCsv(const APath: string; const Rows: array of TCsvRow);
procedure WriteHtml(const APath, Title, Subtitle: string; const Images: array of TRGBAImage;
  const HasImage: array of Boolean; const Rows: array of TCsvRow);
function SafeTokenName(const Tok: string; Manuf: Integer): string;
function ExportTokenDB(DB: TTokenDB; const Folder: string; AllVariants: Boolean;
  Progress: TExportProgress): Integer;
function HtmlEscape(const S: string): string;
function SortedEntries(DB: TTokenDB): TTokenEntryList;

{ Windows Explorer context menu (current user only) }
function LaunchCommand: string;
procedure RegisterContextMenu;
procedure UnregisterContextMenu;

implementation

uses
  base64, LazUTF8 {$ifdef windows}, Registry{$endif};

// Sonderzeichen für HTML entschärfen: Dateinamen und Notizen
// dürfen die Seite nicht zerbrechen oder als Markup wirken.
// Zeichenweise ersetzen, & zuerst gedacht - hier in einem Durchlauf,
// damit schon ersetzte Teile nicht doppelt ersetzt werden.
function HtmlEscape(const S: string): string;
var
  i: Integer;
begin
  Result := '';
  for i := 1 to Length(S) do
    case S[i] of
      '&': Result := Result + '&amp;';
      '<': Result := Result + '&lt;';
      '>': Result := Result + '&gt;';
      '"': Result := Result + '&quot;';
      '''': Result := Result + '&#x27;';
    else Result := Result + S[i];
    end;
end;

function ColIndex(const Name: string): Integer;
var
  i: Integer;
begin
  for i := 0 to High(CSV_COLUMNS) do
    if CSV_COLUMNS[i] = Name then Exit(i);
  Result := -1;
end;

// Listeneintrag in Export-Zeile übersetzen; Put schreibt über den
// Spaltennamen. Je Art andere Felder: Ordner/Installation, Verknüp-
// fung (Ziel in Notizen), GEOS-Datei (alle Kopfdaten), DOS-Datei.
// Token-IDs nur mit Token; Umbrüche in Notizen werden Leerzeichen,
// damit eine CSV-Zeile eine Zeile bleibt. Größe/Zeit zuletzt für alle.
function RowFor(E: TEntry; const FolderLabel: string): TCsvRow;

  procedure Put(const Col, V: string);
  begin
    Result[ColIndex(Col)] := V;
  end;

var
  t: string;
begin
  SetLength(Result, Length(CSV_COLUMNS));
  Put('GEOS-Name', E.Long);
  Put('DOS-Name', E.Name);
  Put('Ordner', FolderLabel);
  Put('Icon-Quelle', E.Source);
  if E.IsDir then
  begin
    if E.Install <> '' then Put('Typ', 'GEOS-Installation') else Put('Typ', 'Ordner');
    if E.DirName <> nil then
    begin
      t := TrimZ(E.DirName.Token);
      Put('Token', t);
      if t <> '' then Put('Token-ID', IntToStr(E.DirName.TokenManuf));
    end;
  end
  else if E.HasLink then
  begin
    Put('Typ', 'Verknüpfung');
    Put('GEOS-Version', '2.x');
    Put('Token', TrimZ(E.Link.Token));
    Put('Token-ID', IntToStr(E.Link.TokenManuf));
    Put('Ersteller', TrimZ(E.Link.Creator));
    if TrimZ(E.Link.Creator) <> '' then Put('Ersteller-Token-ID', IntToStr(E.Link.CreatorManuf));
    Put('Notizen', 'Ziel: ' + E.Link.TargetText);
  end
  else if E.HasHeader then
  begin
    with E.Header do
    begin
      Put('Typ', KindName);
      Put('GEOS-Version', IntToStr(Version) + '.x');
      Put('Token', TokenTrim);
      Put('Token-ID', IntToStr(TokenManuf));
      Put('Ersteller', CreatorTrim);
      if CreatorTrim <> '' then Put('Ersteller-Token-ID', IntToStr(CreatorManuf));
      Put('Release', ReleaseStr);
      Put('Protokoll', ProtocolStr);
      Put('Erstellt', Created);
      Put('Copyright', Notice);
      Put('Notizen', StringReplace(StringReplace(Notes, #13, ' ', [rfReplaceAll]), #10, ' ', [rfReplaceAll]));
    end;
  end
  else
    Put('Typ', 'DOS-Datei');
  if E.HasSize then Put('Größe', IntToStr(E.Size));
  if E.HasTime then Put('Geändert', FmtMTime(E.MTime));
end;

// Ein CSV-Feld sichern: Enthält es Trennzeichen, Anführungszeichen
// oder Zeilenumbruch, wird es in Anführungszeichen gesetzt und
// innere verdoppelt - so bleibt die Datei in Excel lesbar.
function CsvField(const S: string): string;
begin
  if (Pos(';', S) > 0) or (Pos('"', S) > 0) or (Pos(#13, S) > 0) or (Pos(#10, S) > 0) then
    Result := '"' + StringReplace(S, '"', '""', [rfReplaceAll]) + '"'
  else
    Result := S;
end;

function CsvLine(const R: array of string): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(R) do
  begin
    if i > 0 then Result := Result + ';';
    Result := Result + CsvField(R[i]);
  end;
  Result := Result + #13#10;
end;

// Text als UTF-8 schreiben; auf Wunsch mit BOM am Anfang, damit
// Excel die Umlaute richtig erkennt statt sie zu verhunzen.
procedure WriteText(const APath, Text: string; Bom: Boolean);
var
  fs: TFileStream;
const
  BOM_BYTES: array[0..2] of Byte = ($EF, $BB, $BF);
begin
  fs := TFileStream.Create(APath, fmCreate);
  try
    if Bom then fs.WriteBuffer(BOM_BYTES, 3);
    if Text <> '' then fs.WriteBuffer(Text[1], Length(Text));
  finally
    fs.Free;
  end;
end;

{ semicolon CSV, UTF-8 with BOM so Excel shows umlauts correctly }
// CSV schreiben: Kopfzeile aus CSV_COLUMNS, dann alle Zeilen;
// erst als ein Text gesammelt, dann in einem Zug geschrieben.
procedure WriteCsv(const APath: string; const Rows: array of TCsvRow);
var
  s: string;
  i: Integer;
begin
  s := CsvLine(CSV_COLUMNS);
  for i := 0 to High(Rows) do s := s + CsvLine(Rows[i]);
  WriteText(APath, s, True);
end;

// Das Aussehen der HTML-Listen steckt als CSS im Kopf der Datei,
// damit die exportierte Seite ohne Zusatzdateien auskommt.
// td.ic ist die graue Icon-Zelle; pixelated hält die kleinen
// Icons scharf statt weichgerechnet.
const
  HTML_CSS = 'body{font:13px Segoe UI,Arial,sans-serif;margin:24px;color:#222;background:#f4f4f2}' + LineEnding +
    'h1{font-size:19px;margin:0 0 4px}p.sub{color:#555;margin:0 0 14px}' + LineEnding +
    'table{border-collapse:collapse;background:#fff;width:100%}' + LineEnding +
    'th,td{padding:4px 8px;border-bottom:1px solid #e3e3e0;text-align:left;vertical-align:middle}' + LineEnding +
    'th{background:#e9e9e5;font-weight:600}td.ic{width:60px;text-align:center;background:#c0c0c0}' + LineEnding +
    'td.ic img{image-rendering:pixelated}.mono{font-family:Consolas,monospace;font-size:12px}' + LineEnding +
    '.small{color:#666;font-size:11px}';

// Icon als PNG-Bytes in Base64 verwandeln, damit es direkt in die
// HTML-Datei eingebettet werden kann (data:-Adresse) und keine
// Bilddateien daneben liegen müssen.
function PngBase64(const Img: TRGBAImage): string;
var
  b: TBytes;
  s: RawByteString;
begin
  b := PngBytes(Img);
  SetLength(s, Length(b));
  if Length(b) > 0 then Move(b[0], s[1], Length(b));
  Result := EncodeStringBase64(s);
end;

function Thousands(const V: string): string;
var
  n: Int64;
begin
  if TryStrToInt64(V, n) then Result := FmtSize(n) else Result := V;
end;

// HTML-Liste: SHOW wählt die Spalten (weniger als CSV, dafür Icon);
// Ordner-Spalte nur, wenn Ordner angegeben sind. Token/Ersteller mit
// '/ID', Größen mit Tausenderpunkten, Technik-Spalten Monospace, alles
// durch HtmlEscape. Zeilen sammeln, am Ende als eine Datei schreiben.
procedure WriteHtml(const APath, Title, Subtitle: string; const Images: array of TRGBAImage;
  const HasImage: array of Boolean; const Rows: array of TCsvRow);
const
  SHOW: array[0..10] of string = ('GEOS-Name', 'DOS-Name', 'Ordner', 'Typ', 'Token', 'Ersteller', 'Release',
    'Protokoll', 'Größe', 'Geändert', 'Copyright');
var
  withFolder: Boolean;
  out: TStringList;
  i, k, ci: Integer;
  line, v, cls, text, c: string;
begin
  withFolder := False;
  for i := 0 to High(Rows) do
    if Rows[i][2] <> '' then withFolder := True;
  out := TStringList.Create;
  try
    line := '<!DOCTYPE html><html lang="de"><head><meta charset="utf-8"><title>' + HtmlEscape(Title) +
      '</title><style>' + HTML_CSS + '</style></head><body><h1>' + HtmlEscape(Title) + '</h1>' +
      '<p class="sub">' + HtmlEscape(Subtitle) + '</p><table><tr><th>Icon</th>';
    for c in SHOW do
      if withFolder or (c <> 'Ordner') then line := line + '<th>' + HtmlEscape(c) + '</th>';
    out.Add(line + '</tr>');
    for i := 0 to High(Rows) do
    begin
      if HasImage[i] then line := '<img src="data:image/png;base64,' + PngBase64(Images[i]) + '">'
      else line := '';
      line := '<tr><td class="ic">' + line + '</td>';
      for k := 0 to High(SHOW) do
      begin
        c := SHOW[k];
        if (c = 'Ordner') and not withFolder then Continue;
        ci := ColIndex(c);
        v := Rows[i][ci];
        if ((c = 'Token') or (c = 'Ersteller')) and (v <> '') then v := v + '/' + Rows[i][ci + 1];
        if (c = 'Größe') and (v <> '') then v := Thousands(v);
        if (c = 'DOS-Name') or (c = 'Token') or (c = 'Ersteller') or (c = 'Release') or (c = 'Protokoll') or
          (c = 'Größe') then cls := ' class="mono"'
        else if c = 'Copyright' then cls := ' class="small"'
        else cls := '';
        if c = 'GEOS-Name' then text := '<b>' + HtmlEscape(v) + '</b>' else text := HtmlEscape(v);
        line := line + '<td' + cls + '>' + text + '</td>';
      end;
      out.Add(line + '</tr>');
    end;
    out.Add('</table><p class="small">Erstellt mit GeoViewPlus</p></body></html>');
    out.LineBreak := #10;
    WriteText(APath, TrimRight(out.Text), False);
  finally
    out.Free;
  end;
end;

{ file name for a token that stays unique on case-insensitive Windows file systems }
// Eindeutiger Dateiname aus einem Token, auch auf Windows: lesbarer
// Teil (Sonderzeichen '_') + Hex aller Bytes + Hersteller-ID. Warum
// Hex: Tokens nur in Schreibweise/Sonderzeichen verschieden würden
// sonst dieselbe Datei überschreiben.
function SafeTokenName(const Tok: string; Manuf: Integer): string;
var
  i: Integer;
  readable, hex: string;
begin
  readable := '';
  hex := '';
  for i := 1 to Length(Tok) do
  begin
    if Tok[i] in ['0'..'9', 'A'..'Z', 'a'..'z'] then readable := readable + Tok[i] else readable := readable + '_';
    hex := hex + IntToHex(Ord(Tok[i]), 2);
  end;
  Result := readable + '-' + hex + '_' + IntToStr(Manuf);
end;

// Vergleich für die Sortierung: erst Token ohne Rücksicht auf
// Groß-/Kleinschreibung, bei Gleichheit die Hersteller-ID.
function CompareTokens(const A, B: TTokenEntry): Integer;
begin
  Result := CompareStr(LowerCase(A.Token), LowerCase(B.Token));
  if Result = 0 then Result := A.Manuf - B.Manuf;
end;

{ stable sort by (lower-case token, manufacturer), like Python's sorted() }
// Token-Einträge sortiert zurückgeben (Einfügesortierung, stabil und
// hier schnell genug): Jedes Element rückt nach links an seinen Platz.
// Die Ergebnisliste besitzt die Einträge nicht (Create(False)) - sie
// gehören weiter der Datenbank.
function SortedEntries(DB: TTokenDB): TTokenEntryList;
var
  arr: array of TTokenEntry;
  i, j: Integer;
  tmp: TTokenEntry;
begin
  SetLength(arr, DB.Entries.Count);
  for i := 0 to DB.Entries.Count - 1 do arr[i] := DB.Entries[i];
  for i := 1 to High(arr) do
  begin
    tmp := arr[i];
    j := i - 1;
    while (j >= 0) and (CompareTokens(tmp, arr[j]) < 0) do
    begin
      arr[j + 1] := arr[j];
      Dec(j);
    end;
    arr[j + 1] := tmp;
  end;
  Result := TTokenEntryList.Create(False);
  for i := 0 to High(arr) do Result.Add(arr[i]);
end;

{ write icons of every token as PNG and ICO plus index.csv / index.html; returns the count }
// Alle Token-Icons exportieren: je Token PNG+ICO des besten Icons, auf
// Wunsch alle Varianten als PNG (Name mit Größe/Formatkürzel FN), dazu
// index.csv/index.html; %COUNT% wird am Ende ersetzt (Anzahl steht erst
// dann fest). Ohne brauchbares Icon überspringen; Fortschritt nur alle
// 25 Einträge melden. Rückgabe: Anzahl exportierter Tokens.
function ExportTokenDB(DB: TTokenDB; const Folder: string; AllVariants: Boolean;
  Progress: TExportProgress): Integer;
const
  FN: array[0..3] of string = ('sw', '16', '256', '24');
var
  items: TTokenEntryList;
  e: TTokenEntry;
  best, m: TMoniker;
  base, csv: string;
  img: TRGBAImage;
  k: Integer;
  html: TStringList;
begin
  Result := 0;
  ForceDirectories(Folder);
  items := SortedEntries(DB);
  html := TStringList.Create;
  try
    csv := CsvLine(['Token-Zeichen', 'Token-ID', 'Name', 'Datei', 'Icon']);
    html.Add('<!DOCTYPE html><html lang="de"><head><meta charset="utf-8"><title>Icons der Token-Datenbank</title>' +
      '<style>' + HTML_CSS + '</style></head><body><h1>Icons der Token-Datenbank</h1>' +
      '<p class="sub">' + HtmlEscape(DB.Path) + ' · %COUNT% Tokens</p><table><tr><th>Icon</th><th>Token-Zeichen</th>' +
      '<th>Token-ID</th><th>Name</th><th>Datei</th><th>Icon-Variante</th></tr>');
    for k := 0 to items.Count - 1 do
    begin
      e := items[k];
      best := e.BestIconDefault;
      if best = nil then Continue;
      base := SafeTokenName(e.Token, e.Manuf);
      img := MonikerImage(best);
      SavePng(img, IncludeTrailingPathDelimiter(Folder) + base + '.png');
      SaveIco(img, IncludeTrailingPathDelimiter(Folder) + base + '.ico');
      if AllVariants then
        for m in e.Monikers do
          if m.IsGraphic and not m.Blank then
            SavePng(MonikerImage(m), IncludeTrailingPathDelimiter(Folder) +
              Format('%s_%dx%d_%s.png', [base, m.BW, m.BH, FN[m.Fmt]]));
      csv := csv + CsvLine([e.Token, IntToStr(e.Manuf), e.Name, base + '.png', best.Describe]);
      if e.Name <> '' then
        html.Add('<tr><td class="ic"><img src="' + HtmlEscape(base + '.png') + '"></td><td class="mono">' +
          HtmlEscape(e.Token) + '</td><td class="mono">' + IntToStr(e.Manuf) + '</td><td><b>' + HtmlEscape(e.Name) +
          '</b></td><td class="mono">' + HtmlEscape(base + '.png') + '</td><td class="small">' +
          HtmlEscape(best.Describe) + '</td></tr>')
      else
        html.Add('<tr><td class="ic"><img src="' + HtmlEscape(base + '.png') + '"></td><td class="mono">' +
          HtmlEscape(e.Token) + '</td><td class="mono">' + IntToStr(e.Manuf) + '</td><td><b>–</b></td>' +
          '<td class="mono">' + HtmlEscape(base + '.png') + '</td><td class="small">' + HtmlEscape(best.Describe) +
          '</td></tr>');
      Inc(Result);
      if Assigned(Progress) and (k mod 25 = 0) then Progress(k, items.Count);
    end;
    WriteText(IncludeTrailingPathDelimiter(Folder) + 'index.csv', csv, True);
    html.Add('</table><p class="small">Erstellt mit GeoViewPlus</p></body></html>');
    html[0] := StringReplace(html[0], '%COUNT%', IntToStr(Result), []);
    html.LineBreak := #10;
    WriteText(IncludeTrailingPathDelimiter(Folder) + 'index.html', TrimRight(html.Text), False);
  finally
    html.Free;
    items.Free;
  end;
end;

{ Explorer context menu }

// Für diese Dateiendungen (plus Ordner) wird der Explorer-
// Eintrag 'Mit GeoViewPlus öffnen' angeboten.
const
  CONTEXT_EXTS: array[0..6] of string = ('.geo', '.000', '.001', '.002', '.003', '.db', '.vm');

function LaunchCommand: string;
begin
  Result := '"' + ParamStrUTF8(0) + '" "%1"';
end;

{$ifdef windows}
function ContextKeys: TStringArray;
var
  i: Integer;
begin
  SetLength(Result, 1 + Length(CONTEXT_EXTS));
  Result[0] := 'Software\Classes\Directory\shell\GeoViewPlus';
  for i := 0 to High(CONTEXT_EXTS) do
    Result[i + 1] := 'Software\Classes\SystemFileAssociations\' + CONTEXT_EXTS[i] + '\shell\GeoViewPlus';
end;
{$endif}

// Kontextmenü nur für den aktuellen Benutzer (HKEY_CURRENT_USER, keine
// Adminrechte): je Schlüssel Beschriftung+Icon, darunter command mit
// Startbefehl. Fehler gibt klare Meldung statt halbem Eintrag;
// außerhalb von Windows wird das so gemeldet.
procedure RegisterContextMenu;
{$ifdef windows}
var
  r: TRegistry;
  key: string;
begin
  r := TRegistry.Create;
  try
    r.RootKey := HKEY_CURRENT_USER;
    for key in ContextKeys do
    begin
      if not r.OpenKey(key, True) then raise Exception.Create('Schlüssel nicht anlegbar: ' + key);
      r.WriteString('', 'Mit GeoViewPlus öffnen');
      r.WriteString('Icon', ParamStrUTF8(0));
      r.CloseKey;
      if not r.OpenKey(key + '\command', True) then raise Exception.Create('Schlüssel nicht anlegbar: ' + key);
      r.WriteString('', LaunchCommand);
      r.CloseKey;
    end;
  finally
    r.Free;
  end;
end;
{$else}
begin
  raise Exception.Create('Nur unter Windows möglich.');
end;
{$endif}

// Einträge wieder entfernen: erst den command-Unterschlüssel,
// dann den Schlüssel selbst, für Ordner und alle Endungen.
// Außerhalb von Windows gibt es nichts zu tun.
procedure UnregisterContextMenu;
{$ifdef windows}
var
  r: TRegistry;
  key: string;
begin
  r := TRegistry.Create;
  try
    r.RootKey := HKEY_CURRENT_USER;
    for key in ContextKeys do
    begin
      r.DeleteKey(key + '\command');
      r.DeleteKey(key);
    end;
  finally
    r.Free;
  end;
end;
{$else}
begin
end;
{$endif}

end.
