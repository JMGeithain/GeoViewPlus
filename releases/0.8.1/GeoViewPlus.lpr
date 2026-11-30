{ GeoViewPlus – GEOS / GeoWorks File Information Viewer.
  Möllerjaner (c) 2026 Johannes Möller }
program GeoViewPlus;

{$mode objfpc}{$H+}

uses
  {$ifdef unix}cthreads, cwstring,{$endif}
  Interfaces, Forms, LazUTF8, LazFileUtils, mainform;

{$R *.res}

begin
  RequireDerivedFormResource := False;
  Application.Title := 'GeoViewPlus';
  Application.Scaled := True;
  Application.Initialize;
  // without a path: show the current folder (e.g. when started from the command line)
  if ParamCount > 0 then StartPath := ParamStrUTF8(1) else StartPath := GetCurrentDirUTF8;
  Application.CreateForm(TMainForm, MainWin);
  Application.Run;
end.
