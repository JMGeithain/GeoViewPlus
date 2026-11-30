{ GeoViewPlus – GEOS / GeoWorks File Information Viewer.
  Möllerjaner (c) 2026 Johannes Möller }
program GeoViewPlus;

{$mode objfpc}{$H+}

uses
  {$ifdef unix}cthreads, cwstring,{$endif}
  Interfaces, Forms, LazUTF8, mainform;

{$R *.res}

begin
  RequireDerivedFormResource := False;
  Application.Title := 'GeoViewPlus';
  Application.Scaled := True;
  Application.Initialize;
  if ParamCount > 0 then StartPath := ParamStrUTF8(1) else StartPath := '';
  Application.CreateForm(TMainForm, MainWin);
  Application.Run;
end.
