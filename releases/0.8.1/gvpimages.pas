{ GeoViewPlus: RGBA pictures of monikers, scaling, PNG and ICO files.
  Möllerjaner (c) 2026 Johannes Möller }
unit gvpimages;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Graphics, IntfGraphics, GraphType, FPImage, FPWritePNG, geoscore;

// Bild-Werkzeugkiste: kennt nur rohe RGBA-Pixel, keine Fenster/Listen,
// damit Anzeige, Export und Token-Browser dieselben Bilder nutzen.
// TRGBAImage.Px: je Pixel 4 Byte R,G,B,A, zeilenweise von oben links;
// A=0 heißt voll durchsichtig.
type
  { A plain RGBA picture (4 bytes per pixel, row by row) }
  TRGBAImage = record
    W, H: Integer;
    Px: TBytes;
  end;

// Schnittstelle: MonikerImage macht aus einem GEOS-Icon ein RGBA-Bild,
// ScaleNearest/ScaleBox skalieren, FitCell zentriert in fester Zelle,
// Paste klebt Bilder übereinander, BuiltinIcon zeichnet Ersatz-Icons,
// ToBitmap/PngBytes wandeln um, SavePng/SaveIco schreiben Dateien.
function MonikerImage(Mon: TMoniker; Scale: Integer = 1): TRGBAImage;
function NewImage(W, H: Integer): TRGBAImage;
function ScaleNearest(const Img: TRGBAImage; NW, NH: Integer): TRGBAImage;
function ScaleBox(const Img: TRGBAImage; NW, NH: Integer): TRGBAImage;
function FitCell(const Img: TRGBAImage; CW, CH: Integer): TRGBAImage;
procedure Paste(var Dst: TRGBAImage; const Src: TRGBAImage; X, Y: Integer);
function BuiltinIcon(const Kind: string): TRGBAImage;
function ToBitmap(const Img: TRGBAImage; Background: TColor = clNone): TBitmap;
function PngBytes(const Img: TRGBAImage): TBytes;
procedure SavePng(const Img: TRGBAImage; const FileName: string);
procedure SaveIco(const Img: TRGBAImage; const FileName: string);
function LoadPngImage(const Data: array of Byte): TPortableNetworkGraphic;

implementation

// Neues, leeres Bild anlegen: SetLength gibt den Speicher, FillChar
// setzt alle Pixel auf 0, also schwarz und voll durchsichtig.
// So ist der Hintergrund später unsichtbar statt zufällig gefärbt.
function NewImage(W, H: Integer): TRGBAImage;
begin
  Result.W := W;
  Result.H := H;
  SetLength(Result.Px, W * H * 4);
  if Length(Result.Px) > 0 then FillChar(Result.Px[0], Length(Result.Px), 0);
end;

// Vergrößern ohne Weichzeichner (Nearest Neighbour): Jedes Zielpixel
// kopiert das Quellpixel an der umgerechneten Stelle (sx/sy). Warum:
// GEOS-Icons sind Pixelkunst; Glätten würde sie matschig machen.
// Move kopiert die 4 Byte eines Pixels am Stück.
function ScaleNearest(const Img: TRGBAImage; NW, NH: Integer): TRGBAImage;
var
  x, y, sx, sy: Integer;
begin
  Result := NewImage(NW, NH);
  if (Img.W = 0) or (Img.H = 0) then Exit;
  for y := 0 to NH - 1 do
  begin
    sy := y * Img.H div NH;
    for x := 0 to NW - 1 do
    begin
      sx := x * Img.W div NW;
      Move(Img.Px[(sy * Img.W + sx) * 4], Result.Px[(y * NW + x) * 4], 4);
    end;
  end;
end;

{ area average for shrinking (premultiplied alpha) }
// Verkleinern mit Flächenmittel: Jedes Zielpixel mittelt alle Quell-
// pixel seines Rechtecks (x0..x1, y0..y1), sonst gingen feine Linien
// verloren. Farben alpha-gewichtet (prämultipliziert), damit Durch-
// sichtiges keine dunklen Ränder gibt. Vergrößern: ScaleNearest.
function ScaleBox(const Img: TRGBAImage; NW, NH: Integer): TRGBAImage;
var
  x, y, sx, sy, x0, x1, y0, y1, n, a, i: Integer;
  r, g, b, aa: Int64;
begin
  if (NW >= Img.W) or (NH >= Img.H) then Exit(ScaleNearest(Img, NW, NH));
  Result := NewImage(NW, NH);
  for y := 0 to NH - 1 do
  begin
    y0 := y * Img.H div NH; y1 := (y + 1) * Img.H div NH; if y1 <= y0 then y1 := y0 + 1;
    for x := 0 to NW - 1 do
    begin
      x0 := x * Img.W div NW; x1 := (x + 1) * Img.W div NW; if x1 <= x0 then x1 := x0 + 1;
      r := 0; g := 0; b := 0; aa := 0; n := 0;
      for sy := y0 to y1 - 1 do
        for sx := x0 to x1 - 1 do
        begin
          i := (sy * Img.W + sx) * 4;
          a := Img.Px[i + 3];
          r := r + Img.Px[i] * a; g := g + Img.Px[i + 1] * a; b := b + Img.Px[i + 2] * a;
          aa := aa + a;
          Inc(n);
        end;
      i := (y * NW + x) * 4;
      if aa > 0 then
      begin
        Result.Px[i] := r div aa; Result.Px[i + 1] := g div aa; Result.Px[i + 2] := b div aa;
        Result.Px[i + 3] := aa div n;
      end;
    end;
  end;
end;

// Quelle an Position X/Y auf das Ziel kleben. Pixel außerhalb des
// Ziels werden übersprungen (Clipping), damit Aufrufer nicht selbst
// prüfen müssen; voll durchsichtige Quellpixel lassen den
// Hintergrund stehen, statt ihn mit Schwarz zu übermalen.
procedure Paste(var Dst: TRGBAImage; const Src: TRGBAImage; X, Y: Integer);
var
  sx, sy, dx, dy, si, di: Integer;
begin
  for sy := 0 to Src.H - 1 do
  begin
    dy := Y + sy;
    if (dy < 0) or (dy >= Dst.H) then Continue;
    for sx := 0 to Src.W - 1 do
    begin
      dx := X + sx;
      if (dx < 0) or (dx >= Dst.W) then Continue;
      si := (sy * Src.W + sx) * 4;
      if Src.Px[si + 3] = 0 then Continue;
      di := (dy * Dst.W + dx) * 4;
      Move(Src.Px[si], Dst.Px[di], 4);
    end;
  end;
end;

// MonikerRGBA (aus geoscore) liefert die rohen Pixel des Icons;
// Scale>1 vergrößert ganzzahlig und scharf, z. B. für die
// Detailansicht, ohne das Original zu verändern.
function MonikerImage(Mon: TMoniker; Scale: Integer): TRGBAImage;
begin
  Result.Px := MonikerRGBA(Mon, Result.W, Result.H);
  if Scale > 1 then Result := ScaleNearest(Result, Result.W * Scale, Result.H * Scale);
end;

{ Center an icon in a fixed cell so lists stay aligned (shrinks large icons) }
// Icon in feste Zelle (z. B. 52x32 in Listen) einpassen: Zu Großes
// wird seitenverhältnis-treu verkleinert; nw*CH > nh*CW entscheidet
// ohne Gleitkomma, ob Breite oder Höhe begrenzt. Danach mittig ein-
// kleben, damit alle Listenzeilen gleich ausgerichtet sind.
function FitCell(const Img: TRGBAImage; CW, CH: Integer): TRGBAImage;
var
  src: TRGBAImage;
  nw, nh: Integer;
begin
  Result := NewImage(CW, CH);
  src := Img;
  if (src.W > CW) or (src.H > CH) then
  begin
    nw := src.W; nh := src.H;
    if nw * CH > nh * CW then begin nh := nh * CW div nw; nw := CW; end
    else begin nw := nw * CH div nh; nh := CH; end;
    if nw < 1 then nw := 1;
    if nh < 1 then nh := 1;
    src := ScaleNearest(src, nw, nh);
  end;
  Paste(Result, src, (CW - src.W) div 2, (CH - src.H) div 2);
end;

{ small drawn icons for when no token database is available }
// Ersatz-Icons von Hand, wenn keine Token-Datenbank da ist (Ordner
// außerhalb einer Installation). Px setzt ein deckendes Pixel mit
// Bereichsprüfung, Rect ein Rechteck mit schwarzem Rand und Füllung.
// So sieht man Ordner/Installation/Datei statt leerer Flächen.
function BuiltinIcon(const Kind: string): TRGBAImage;
var
  img: TRGBAImage;

  procedure Px(X, Y: Integer; R, G, B: Byte);
  var
    i: Integer;
  begin
    if (X < 0) or (Y < 0) or (X >= img.W) or (Y >= img.H) then Exit;
    i := (Y * img.W + X) * 4;
    img.Px[i] := R; img.Px[i + 1] := G; img.Px[i + 2] := B; img.Px[i + 3] := 255;
  end;

  procedure Rect(X0, Y0, X1, Y1: Integer; R, G, B: Byte);
  var
    x, y: Integer;
  begin
    for y := Y0 to Y1 do
      for x := X0 to X1 do
        if (x = X0) or (x = X1) or (y = Y0) or (y = Y1) then Px(x, y, 0, 0, 0)
        else Px(x, y, R, G, B);
  end;

const
  // 3x5 letters G E O S for the installation icon
  FONT: array[0..3] of array[0..4] of string = (
    ('###', '#..', '#.#', '#.#', '###'),
    ('###', '#..', '##.', '#..', '###'),
    ('###', '#.#', '#.#', '#.#', '###'),
    ('###', '#..', '###', '..#', '###'));
var
  x, y, k: Integer;
begin
  img := NewImage(48, 30);
  if Kind = 'folder' then
  begin
    Rect(6, 6, 20, 10, 255, 255, 85);
    Rect(6, 9, 41, 27, 255, 255, 85);
  end
  else if Kind = 'install' then
  begin
    Rect(6, 6, 20, 10, 85, 255, 255);
    Rect(6, 9, 41, 27, 85, 255, 255);
    for k := 0 to 3 do
      for y := 0 to 4 do
        for x := 0 to 2 do
          if FONT[k][y][x + 1] = '#' then Px(15 + k * 5 + x, 15 + y, 0, 0, 170);
  end
  else
  begin
    for y := 2 to 28 do
      for x := 14 to 36 do
        if not ((x > 30) and (y < 8) and (x - 30 > y - 2)) then
        begin
          if (x = 14) or (x = 36) or (y = 28) or ((y = 2) and (x <= 30)) or ((x - 30 = y - 2) and (x >= 30)) then
            Px(x, y, 0, 0, 0)
          else
            Px(x, y, 255, 255, 255);
        end;
    for y := 2 to 8 do Px(30, y, 0, 0, 0);
    for x := 30 to 36 do Px(x, 8, 0, 0, 0);
  end;
  Result := img;
end;

// RGBA-Bild in ein LCL-TBitmap für ImageListen umwandeln. Mit Hinter-
// grundfarbe wird vorher alpha-verrechnet und deckend gemacht, wo die
// Oberfläche keine Transparenz kann. TLazIntfImage ist die neutrale
// Zwischenstufe; *257 dehnt Farbwerte von 8 auf 16 Bit (TFPColor).
function ToBitmap(const Img: TRGBAImage; Background: TColor): TBitmap;
var
  li: TLazIntfImage;
  x, y, i, a, br, bg, bb: Integer;
  c: TFPColor;
  rgb: LongInt;
  src: TRGBAImage;
begin
  src := Img;
  if Background <> clNone then
  begin
    // opaque picture on a background colour
    rgb := ColorToRGB(Background);
    br := rgb and $FF; bg := (rgb shr 8) and $FF; bb := (rgb shr 16) and $FF;
    src.Px := Copy(Img.Px, 0, Length(Img.Px));
    for i := 0 to Img.W * Img.H - 1 do
    begin
      a := src.Px[i * 4 + 3];
      src.Px[i * 4] := (src.Px[i * 4] * a + br * (255 - a)) div 255;
      src.Px[i * 4 + 1] := (src.Px[i * 4 + 1] * a + bg * (255 - a)) div 255;
      src.Px[i * 4 + 2] := (src.Px[i * 4 + 2] * a + bb * (255 - a)) div 255;
      src.Px[i * 4 + 3] := 255;
    end;
  end;
  Result := TBitmap.Create;
  li := TLazIntfImage.Create(0, 0, [riqfRGB, riqfAlpha]);
  try
    li.DataDescription.Init_BPP32_B8G8R8A8_BIO_TTB(src.W, src.H);
    li.SetSize(src.W, src.H);
    for y := 0 to src.H - 1 do
      for x := 0 to src.W - 1 do
      begin
        i := (y * src.W + x) * 4;
        c.red := src.Px[i] * 257; c.green := src.Px[i + 1] * 257; c.blue := src.Px[i + 2] * 257;
        c.alpha := src.Px[i + 3] * 257;
        li.Colors[x, y] := c;
      end;
    Result.LoadFromIntfImage(li);
  finally
    li.Free;
  end;
end;


// Bild als PNG in den Speicher schreiben (nicht gleich in eine Datei),
// weil sowohl SavePng als auch der ICO-Export und die HTML-Vorschau
// (Base64) die Bytes brauchen. UseAlpha erhält die Transparenz,
// WordSized/Indexed aus hält es bei einfachen 8-Bit-RGBA-PNGs.
function PngBytes(const Img: TRGBAImage): TBytes;
var
  mi: TFPMemoryImage;
  wr: TFPWriterPNG;
  ms: TMemoryStream;
  x, y, i: Integer;
  c: TFPColor;
begin
  mi := TFPMemoryImage.Create(Img.W, Img.H);
  wr := TFPWriterPNG.Create;
  ms := TMemoryStream.Create;
  try
    for y := 0 to Img.H - 1 do
      for x := 0 to Img.W - 1 do
      begin
        i := (y * Img.W + x) * 4;
        c.red := Img.Px[i] * 257; c.green := Img.Px[i + 1] * 257; c.blue := Img.Px[i + 2] * 257;
        c.alpha := Img.Px[i + 3] * 257;
        mi.Colors[x, y] := c;
      end;
    wr.UseAlpha := True;
    wr.WordSized := False;
    wr.Indexed := False;
    mi.SaveToStream(ms, wr);
    SetLength(Result, ms.Size);
    if ms.Size > 0 then Move(ms.Memory^, Result[0], ms.Size);
  finally
    ms.Free;
    wr.Free;
    mi.Free;
  end;
end;

procedure WriteBytes(const FileName: string; const B: TBytes);
var
  fs: TFileStream;
begin
  fs := TFileStream.Create(FileName, fmCreate);
  try
    if Length(B) > 0 then fs.WriteBuffer(B[0], Length(B));
  finally
    fs.Free;
  end;
end;

procedure SavePng(const Img: TRGBAImage; const FileName: string);
begin
  WriteBytes(FileName, PngBytes(Img));
end;

{ icon centred on a square canvas, saved as .ico with PNG images of 16..64 px }
// Windows-ICO: Icon mittig auf quadratische Fläche, Winziges ganz-
// zahlig auf mind. 16 px. Stufen 16/32/48/64, soweit ohne Vergrößern
// möglich (kleinere per ScaleBox), jede als PNG im ICO. Kopf: 0, Typ 1,
// Anzahl; je Bild 16-Byte-Eintrag (Größe, 32 Bit, Länge, Offset).
// W16/W32 schreiben Little-Endian, wie das Format es verlangt.
procedure SaveIco(const Img: TRGBAImage; const FileName: string);
var
  side, f, n, i, off: Integer;
  sq: TRGBAImage;
  sizes: array of Integer;
  pngs: array of TBytes;
  ms: TMemoryStream;

  procedure W16(V: Word);
  begin
    V := NtoLE(V);
    ms.WriteBuffer(V, 2);
  end;

  procedure W32(V: LongWord);
  begin
    V := NtoLE(V);
    ms.WriteBuffer(V, 4);
  end;

begin
  side := Img.W;
  if Img.H > side then side := Img.H;
  sq := NewImage(side, side);
  Paste(sq, Img, (side - Img.W) div 2, (side - Img.H) div 2);
  if side < 16 then
  begin
    f := (16 + side - 1) div side;
    sq := ScaleNearest(sq, side * f, side * f);
    side := side * f;
  end;
  sizes := nil;
  for n in [16, 32, 48, 64] do
    if n <= side then
    begin
      SetLength(sizes, Length(sizes) + 1);
      sizes[High(sizes)] := n;
    end;
  if Length(sizes) = 0 then
  begin
    SetLength(sizes, 1);
    sizes[0] := side;
  end;
  SetLength(pngs, Length(sizes));
  for i := 0 to High(sizes) do
    if sizes[i] = side then pngs[i] := PngBytes(sq)
    else pngs[i] := PngBytes(ScaleBox(sq, sizes[i], sizes[i]));
  ms := TMemoryStream.Create;
  try
    W16(0); W16(1); W16(Length(sizes));
    off := 6 + 16 * Length(sizes);
    for i := 0 to High(sizes) do
    begin
      ms.WriteByte(sizes[i] and $FF);
      ms.WriteByte(sizes[i] and $FF);
      ms.WriteByte(0); ms.WriteByte(0);
      W16(1); W16(32);
      W32(Length(pngs[i]));
      W32(off);
      Inc(off, Length(pngs[i]));
    end;
    for i := 0 to High(sizes) do ms.WriteBuffer(pngs[i][0], Length(pngs[i]));
    ms.SaveToFile(FileName);
  finally
    ms.Free;
  end;
end;

// Eingebettete PNG-Bytes (z. B. das Logo aus logo.inc) über einen
// Speicherstrom in ein anzeigbares Bild laden; der Aufrufer gibt das
// Ergebnis wieder frei.
function LoadPngImage(const Data: array of Byte): TPortableNetworkGraphic;
var
  ms: TMemoryStream;
begin
  Result := TPortableNetworkGraphic.Create;
  ms := TMemoryStream.Create;
  try
    ms.WriteBuffer(Data[0], Length(Data));
    ms.Position := 0;
    Result.LoadFromStream(ms);
  finally
    ms.Free;
  end;
end;

end.
