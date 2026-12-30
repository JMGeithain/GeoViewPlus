# GeoViewPlus

Windows-Programm zum Ansehen und Untersuchen von PC/GEOS-Dateien: Langnamen, Kopfdaten und Icons
von GeoWorks 1.x über GEOS 2.x (Ensemble, NewDeal, Breadbox) bis FreeGEOS.
Vorbild ist GeoView von Rainer Bettsteller.

## Aktuelle Version: 0.8.1

| Herunterladen | Für |
|---|---|
| [GeoViewPlus-0.8.1-win64.zip](https://github.com/JMGeithain/GeoViewPlus/raw/main/releases/0.8.1/windows/GeoViewPlus-0.8.1-win64.zip) | 64-Bit-Windows ab Windows 7 |
| [GeoViewPlus-0.8.1-win32.zip](https://github.com/JMGeithain/GeoViewPlus/raw/main/releases/0.8.1/windows/GeoViewPlus-0.8.1-win32.zip) | 32-Bit-Windows ab Windows 7, läuft auch auf 64-Bit-Windows |

ZIP entpacken und `GeoViewPlus.exe` starten. Eine Installation ist nicht nötig, weitere Dateien
auch nicht. Die Programme sind nicht signiert, deshalb kann Windows beim ersten Start warnen.

## Was das Programm kann

* **Dateiköpfe:** Langname, Typ, Token, Ersteller, Release, Protokoll, Notizen, Copyright.
* **Icons:** App-Icons direkt aus der App, Dokument-Icons aus der App, die das Dokument erzeugt hat,
  sonst aus der Token-Datenbank. Mono, 16 und 256 Farben mit Maske; speichern als PNG oder ICO.
* **Token-Datenbank:** eigenes Fenster zum Durchsehen (`TOKEN.DB` bzw. `TOKEN_DA.000`).
* **Ordner (GEOS 2.x/FreeGEOS):** Langname, Ordner-Icon und Verknüpfungen mit Ziel.
* **Suche** über eine ganze Installation nach Name, Token, Ersteller, Hersteller-ID und Art.
* **Details:** interner Name, Bibliotheken und Dokumentarten von Apps; bei Dokumenten der Sprung
  zur App, die sie erzeugt hat.
* **Export:** Ordnerliste und Suchtreffer als CSV oder HTML, alle Icons der Token-Datenbank als
  PNG und ICO.
* **Windows:** Ziehen und Ablegen, Eintrag „Mit GeoViewPlus öffnen“ im Explorer-Kontextmenü.

## Quelltext und Selberbauen

Seit 0.8.0 ist GeoViewPlus in **Lazarus / Free Pascal** geschrieben. Quelltext, Dateiübersicht,
Neuerungen und Bauanleitung: [releases/0.8.1](releases/0.8.1/README.md). Unter Windows genügt
`make_exe.bat` oder

    lazbuild GeoViewPlus.lpi

Windows-Programme unter Linux bauen: [Anleitung von Nico](releases/0.8.1/BUILD-Linux-Kreuzbau.md).

## Versionen

| Version | Inhalt |
|---|---|
| **0.8.1** | Rückmeldung von Rainer Bettsteller umgesetzt; fertige Programme für 32 und 64 Bit |
| 0.8.0 | Übertragung nach Lazarus / Free Pascal |
| [0.7.3](releases/0.7.3/README.md) | letzte Python-Fassung, mit Beschreibung der Dateiformate |
| 0.4.4.1 | erste veröffentlichte Fassung |

Frühere Arbeitsstände und alle Untersuchungsberichte: [docs/VERLAUF.md](docs/VERLAUF.md).

## Mitwirkende

* **Johannes Möller** – Projektleitung und Weiterentwicklung (Möllerjaner © 2026)
* **Rainer Bettsteller** – GeoView als Vorbild, Rückmeldungen zu 0.8.1
* **Nico Schu** (nschulux) – Windows-Programme für 32 und 64 Bit, Anleitung für den Bau unter Linux

GEOS-Originaldateien werden nicht in dieses Repository übernommen.
