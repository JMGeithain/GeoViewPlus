# GeoViewPlus 0.8.1 – Windows-EXE unter Linux bauen (Kreuzbau)

Ergänzung zum Abschnitt „EXE bauen“ in [README.md](README.md). Der normale Weg bleibt
`make_exe.bat` bzw. `lazbuild` unter Windows. Hier steht, wie `GeoViewPlus.exe` (32 Bit) und
`GeoViewPlus-x64.exe` (64 Bit) unter Linux x86-64 mit Free Pascal 3.2.4 und Lazarus 3.0
gekreuzt gebaut wurden. Der Quelltext bleibt dabei unverändert.

## Fertige EXEs

Die gekreuzten Builds liegen in `windows/`:

| Datei | Ziel | SHA-256 |
|---|---|---|
| `windows/GeoViewPlus.exe` | 32 Bit (i386), Windows 7 oder neuer | `394b372617d3e3efc38b4d71e0b18bde831086dd1366a2fedb38575435169d13` |
| `windows/GeoViewPlus-x64.exe` | 64 Bit (x86-64), Windows 7 oder neuer | `b1776f55de3aa87c286931dd79bf9ac411bd4ecea3c2b2c8e636d8a9514b829a` |
| `windows/GeoViewPlus-0.8.1-win32.zip` | 32 Bit, EXE und README | `cbf4a0614d05442d40b2466a7d40285f59fbf5180c1348324bdd620c10e0e06e` |
| `windows/GeoViewPlus-0.8.1-win64.zip` | 64 Bit, EXE und README | `bffdb64e2edc9c4061186fb43a843577b1ce75c4797b1b9a058b54cb916cad9e` |

Beide EXEs sind native Windows-Programme (PE, GUI-Subsystem, Untergruppe 4.0) ohne DLLs.
Das Manifest enthält Common-Controls 6.0, `asInvoker`, DPI-Awareness und die supportedOS-Einträge
bis Windows 10. **Ein Laufzeittest auf Windows stand beim Erstellen dieses PRs noch aus.**

## Voraussetzungen (Linux x86-64, ohne root)

* `make`, `gcc`, `binutils`, `curl`, `unzip`, `dpkg-deb`
* Free Pascal 3.2.4 (Quelltext) und ein nativer `ppcx64` 3.2.4 als Bootstrap
* Lazarus 3.0 (Quelltext)
* mingw-w64-Binutils für beide Ziele (`i686-w64-mingw32-*`, `x86_64-w64-mingw32-*`),
  z. B. aus den Ubuntu-Paketen `binutils-mingw-w64-i686` und `binutils-mingw-w64-x86-64`
  nach `$HOME/sysroot` entpackt

## 1. FPC-Kreuzcompiler bauen

Im FPC-Quelltextverzeichnis, je Ziel einmal. Für 32 Bit:

    make all CPU_TARGET=i386 OS_TARGET=win32 \
      CROSSBINDIR=$HOME/sysroot/usr/bin BINUTILSPREFIX=i686-w64-mingw32- \
      FPC=$HOME/fpc-boot/lib/fpc/3.2.4/ppcx64
    make crossinstall CPU_TARGET=i386 OS_TARGET=win32 \
      CROSSBINDIR=$HOME/sysroot/usr/bin BINUTILSPREFIX=i686-w64-mingw32- \
      INSTALL_PREFIX=$HOME/fpc-cross FPC=$HOME/fpc/compiler/ppcross386

Danach liegen `ppcross386` und die Win32-Units unter
`$HOME/fpc-cross/lib/fpc/3.2.4/units/i386-win32`. Für 64 Bit dieselben Aufrufe mit
`CPU_TARGET=x86_64`, `OS_TARGET=win64`, `BINUTILSPREFIX=x86_64-w64-mingw32-`,
`INSTALL_PREFIX=$HOME/fpc-cross64` und `FPC=$HOME/fpc/compiler/ppcrossx64`.

Dazu je ein Wrapper, der Compiler und Unit-Pfaddatei startet:

    fpc   -> ppcross386 -n -Twin32 -Pi386   @$HOME/fpc-win32.cfg
    fpc64 -> ppcrossx64 -n -Twin64 -Px86_64 @$HOME/fpc-win64.cfg

Die `.cfg` enthält eine `-Fu`-Zeile pro Unit-Verzeichnis unter dem jeweiligen `units/`-Ordner.

## 2. Lazarus für die Ziele bauen

Im Lazarus-Quelltextverzeichnis die benötigten Teile mit dem Kreuz-FPC bauen (für 64 Bit mit
`fpc64`), z. B.:

    make -C packager/registration FPC=$HOME/bin/fpc
    make -C components/lazutils FPC=$HOME/bin/fpc
    make -C components/freetype FPC=$HOME/bin/fpc
    make -C lcl LCL_PLATFORM=win32 FPC=$HOME/bin/fpc

Die Win32-LCL-Unit liegt danach unter `lcl/units/<ziel>/win32/` (also `i386-win32` bzw.
`x86_64-win64`). Der LCL-Lauf endet beim Qt5-Interface mit einem Fehler; das ist harmlos,
die Win32-Unit ist vorher fertig.

## 3. Ressource erzeugen

`GeoViewPlus.lpr` bindet `GeoViewPlus.res` ein (Icon, Manifest, Versionsinfo). Die Datei entsteht
aus dem Lazarus-Projekt, z. B. mit `lazbuild` (unter Linux `lazbuild-3.0`):

    lazbuild GeoViewPlus.lpi

Die `.res` wird vor dem Kompilieren geschrieben. Ein Abbruch des Kompilierlaufs (weil `lazbuild`
die LCL-Pfade nicht findet) ist dabei harmlos.

## 4. Projekt kompilieren

Im Projektverzeichnis (`releases/0.8.1`), mit `L=$HOME/lazarus-src`.

**32 Bit:**

    mkdir -p lib/i386-win32
    fpc -MObjFPC -Scghi -O2 -Xs -WG -vew -l -dLCL -dLCLwin32 \
      -Fu. -Fu$L/lcl/units/i386-win32 -Fu$L/lcl/units/i386-win32/win32 \
      -Fu$L/components/lazutils/lib/i386-win32 -Fu$L/components/freetype/lib/i386-win32 \
      -Fu$L/packager/units/i386-win32 -FE. -FUlib/i386-win32 GeoViewPlus.lpr

**64 Bit:**

    mkdir -p lib/x86_64-win64
    fpc64 -MObjFPC -Scghi -O2 -Xs -WG -vew -l -dLCL -dLCLwin32 \
      -Fu. -Fu$L/lcl/units/x86_64-win64 -Fu$L/lcl/units/x86_64-win64/win32 \
      -Fu$L/components/lazutils/lib/x86_64-win64 -Fu$L/components/freetype/lib/x86_64-win64 \
      -Fu$L/packager/units/x86_64-win64 -FE. -FUlib/x86_64-win64 GeoViewPlus.lpr

Beide Läufe erzeugen `GeoViewPlus.exe` im Projektverzeichnis. Die 64-Bit-EXE wurde für die
Ablage in `windows/` in `GeoViewPlus-x64.exe` umbenannt.

Die Warnungen (nicht initialisierte Funktionsergebnisse, veraltetes `Time`) sind bekannt und
ändern den erzeugten Code nicht.

## Geprüft

Die Kommandos in Abschnitt 4 wurden in einer frischen Kopie von `releases/0.8.1` erneut
ausgeführt. Beide EXEs waren byte-gleich mit den Dateien in `windows/` (gleicher SHA-256).
