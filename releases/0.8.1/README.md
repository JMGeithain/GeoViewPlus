# GeoViewPlus 0.8.1 (Lazarus / Free Pascal)

Windows-Programm, das GEOS-Dateien von GeoWorks 1.x, GEOS 2.x (Ensemble, NewDeal, Breadbox)
und FreeGEOS anzeigt: Langnamen, Kopfdaten und Icons.
Vorbild: GeoView von Rainer Bettsteller (RABE-Soft, 2000).

Version 0.8 ist eine Übertragung von 0.7.3 (Python/Tkinter) nach **Lazarus / Free Pascal**.
Funktionen und Bedienung sind dieselben; Beschreibung der Funktionen und der Dateiformate:
siehe `releases/0.7.3/README.md`.

## Neu in 0.8.1 (Rückmeldung von Rainer Bettsteller)

* Liste: Spalte „Typ“ vor „DOS-Name“.
* Token einheitlich als Zeichen und ID: `„WP00“, 0` (das Token besteht aus 4 Zeichen und der ID).
  Token-Datenbank-Fenster und Suche: „Token-Zeichen“ und „Token-ID“; ebenso in den Exporten.
* „Ersteller“ und „Erzeugt von“ zu einer Zeile zusammengefasst, z. B.
  `„WP00“, 0 – GeoWrite (WRITE.GEO)` oder `„MPtr“, 16480 – App nicht in dieser Installation`.
* Bei Ordnern entfällt die Zeile „Icon: …“ (Ordner-Icons kommen immer aus der Token-Datenbank).
* Ein Knopf „Icon speichern als …“; PNG oder ICO wird im Speichern-Dialog gewählt.
* Start ohne Pfad (z. B. `GeoViewPlus` in der Eingabeaufforderung) zeigt den aktuellen Ordner.

## Warum Pascal

|  | 0.7.3 (Python, PyInstaller) | 0.8.0 (Lazarus) |
|---|---|---|
| Größe | ca. 26 MB (ZIP) | **ca. 3,2 MB**, eine einzige EXE ohne DLLs |
| Start | EXE entpackt sich bei jedem Start | sofort |
| Auswertung GeoWorks 1.28 komplett (alle Dateien, Icons, Token-DB) | 2,3 s | **0,2 s** |
| Ziehen und Ablegen | nur mit Zusatzpaket `tkinterdnd2` | eingebaut |

## Gleichheit mit 0.7.3

Der Kern `geoscore.pas` ist 1:1 aus `geoscore.py` übertragen. Das Testprogramm `test/dump.lpr`
und sein Gegenstück `test/dump.py` geben für eine ganze Installation alles aus: Dateiköpfe,
Token-Datenbank, alle Icon-Varianten (als Prüfsumme über die Pixel), App-Details, Ordnerdateien.
An GeoWorks 1.28, GeoWorks 2.01 (deutsch), FreeGEOS und Ensemble 4.13 sind beide Ausgaben
**zeichengleich** (über 11 000 Zeilen). Der Token-Datenbank-Export erzeugt dieselben Dateien;
alle PNG-Bilder sind pixelgleich, `index.html` und `index.csv` byte-gleich.

## Dateien

| Datei | Inhalt |
|---|---|
| `geoscore.pas` | Lese-Logik: Dateiköpfe, VM/DB, Token-Datenbank, Moniker, Icons in Apps, Ordnerdateien, Suche |
| `geostable.inc`, `cp437.inc` | Zeichentabellen (GEOS-Zeichensatz, DOS-Codepage 437) |
| `gvpimages.pas` | Icons als RGBA-Bild, Skalieren, PNG und ICO schreiben |
| `gvpcontext.pas` | Installation: Token-Datenbank, App-Verzeichnis (Hintergrund-Thread), Icon-Auflösung |
| `gvpexport.pas` | CSV-/HTML-Export, Export der Token-Datenbank, Explorer-Kontextmenü |
| `gvpforms.pas` | Suchfenster, Token-Datenbank-Fenster, Über-Dialog |
| `mainform.pas` | Hauptfenster |
| `GeoViewPlus.lpr`, `GeoViewPlus.lpi`, `GeoViewPlus.ico` | Lazarus-Projekt |
| `logo.inc` | JME-Logo für den Über-Dialog (eingebaut) |
| `make_exe.bat` | baut die EXE unter Windows mit `lazbuild` |
| `test/` | Vergleichstest Pascal ↔ Python |

Die Oberfläche wird im Programmtext aufgebaut (keine `.lfm`-Formulardateien).

## EXE bauen

Unter Windows mit installiertem Lazarus (ab 3.0): `make_exe.bat` ausführen, oder

    lazbuild GeoViewPlus.lpi

In der Lazarus-IDE: `GeoViewPlus.lpi` öffnen, Start → Kompilieren.

**32 Bit (auch für Windows 7):** mit der 32-Bit-Fassung von Lazarus genauso bauen, oder mit
64-Bit-Lazarus und installiertem Cross-Compiler i386-win32:

    lazbuild --os=win32 --cpu=i386 GeoViewPlus.lpi

**Unter Linux** für Windows bauen: [BUILD-Linux-Kreuzbau.md](BUILD-Linux-Kreuzbau.md) von Nico (nschulux).
Fertige Programme für 32 und 64 Bit liegen in `windows/`.

Vergleichstest (Konsole, Free Pascal mit LazUtils):

    fpc -O2 -Fu.. -Fi.. -Fu<lazarus>\components\lazutils\lib\x86_64-win64 test\dump.lpr
    test\dump.exe <Installation> > pas.txt
    python test\dump.py <Installation> > py.txt
    fc pas.txt py.txt
