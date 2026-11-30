program mp; {$mode objfpc}{$H+}
uses {$ifdef unix}cwstring,{$endif} SysUtils, geoscore;
var n,i,x,y,f: Integer; id: LongWord; P: TIconPositions; N2: array of string; r: TNamedPositions; s: string;
begin
  ReadLn(n); SetLength(P,n);
  for i:=0 to n-1 do begin ReadLn(x,y,f,id); P[i].X:=x; P[i].Y:=y; P[i].FileId:=id; end;
  ReadLn(n); SetLength(N2,n); for i:=0 to n-1 do ReadLn(N2[i]);
  r:=MatchPositions(P,N2);
  for i:=0 to High(r) do WriteLn(r[i].Name,' ',r[i].X,',',r[i].Y);
end.
