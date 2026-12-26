{ GeoViewPlus – GEOS / GeoWorks File Information Viewer.
  Möllerjaner (c) 2026 Johannes Möller }
// Dies ist der Programm-Einstieg: Die .lpr-Datei startet nur die
// Anwendung und übergibt alles Weitere an das Hauptfenster (mainform).
// Die eigentliche Logik steht bewusst in den Units, nicht hier.
program GeoViewPlus;

{$mode objfpc}{$H+}

// cthreads muss unter Unix als Erste geladen werden, damit Threads
// (Index- und Such-Thread) sicher laufen; cwstring sorgt für korrekte
// Unicode-Umwandlung. Interfaces/Forms bringen die LCL-Oberfläche,
// LazUTF8/LazFileUtils die UTF-8-Dateinamen.
uses
  {$ifdef unix}cthreads, cwstring,{$endif}
  Interfaces, Forms, LazUTF8, LazFileUtils, mainform;

{$R *.res}

// Die Formulare werden im Code gebaut, nicht aus .lfm-Ressourcen,
// darum RequireDerivedFormResource aus. Scaled lässt die LCL die
// Oberfläche auf hochauflösenden Bildschirmen mitskalieren.
begin
  RequireDerivedFormResource := False;
  Application.Title := 'GeoViewPlus';
  Application.Scaled := True;
  Application.Initialize;
  // without a path: show the current folder (e.g. when started from the command line)
  if ParamCount > 0 then StartPath := ParamStrUTF8(1) else StartPath := GetCurrentDirUTF8;
// Erst jetzt wird das Hauptfenster erzeugt; es liest StartPath und
// zeigt diesen Ordner. Application.Run übernimmt danach die
// Nachrichtenschleife, bis das Fenster geschlossen wird.
  Application.CreateForm(TMainForm, MainWin);
  Application.Run;
end.
