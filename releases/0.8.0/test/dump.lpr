program dump;
{$mode objfpc}{$H+}
uses
  {$ifdef unix}cwstring,{$endif} Classes, SysUtils, md5, LazUTF8, geoscore;

var
  Out: TStringList;

function Q(const S: string): string;
var
  i: Integer;
begin
  Result := '[';
  for i := 1 to Length(S) do
    if Ord(S[i]) < 32 then Result := Result + '\x' + LowerCase(IntToHex(Ord(S[i]), 2))
    else Result := Result + S[i];
  Result := Result + ']';
end;

function Tok(const S: string): string;
var
  i: Integer;
begin
  Result := '';
  for i := 1 to Length(S) do Result := Result + LowerCase(IntToHex(Ord(S[i]), 2));
end;

function H8(V: LongWord): string;
begin
  Result := LowerCase(IntToHex(V, 1));
  while (Length(Result) > 1) and (Result[1] = '0') do Delete(Result, 1, 1);
end;

function MD(Mon: TMoniker): string;
var
  px: TBytes;
  w, h: Integer;
  dig: TMDDigest;
begin
  px := MonikerRGBA(Mon, w, h);
  if Length(px) = 0 then dig := MD5String('') else dig := MD5Buffer(px[0], Length(px));
  Result := Copy(MD5Print(dig), 1, 10);
end;

function MonStr(M: TMoniker): string;
begin
  if M.IsGraphic then
    Result := Format('%s G %s blank=%d %s', [LowerCase(IntToHex(M.EntryType, 4)), M.Describe, Ord(M.Blank), MD(M)])
  else
    Result := Format('%s T %s', [LowerCase(IntToHex(M.EntryType, 4)), Q(M.Text)]);
end;

procedure IconSet(const Prefix: string; S: TIconSet);
var
  b, m: TMoniker;
  bs: string;
begin
  b := S.BestIconDefault;
  if b <> nil then bs := MD(b) else bs := '-';
  Out.Add(Format('%s name=%s best=%s', [Prefix, Q(S.Name), bs]));
  for m in S.Monikers do Out.Add(Prefix + '  ' + MonStr(m));
end;

function CmpStr(List: TStringList; I1, I2: Integer): Integer;
begin
  Result := CompareStr(List[I1], List[I2]);
end;

function CmpLower(List: TStringList; I1, I2: Integer): Integer;
begin
  Result := CompareStr(UTF8LowerCase(List[I1]), UTF8LowerCase(List[I2]));
end;

procedure CollectDirs(const Dir: string; L: TStringList);
var
  sr: TSearchRec;
begin
  L.Add(Dir);
  if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*', faAnyFile or faDirectory, sr) = 0 then
  try
    repeat
      if (sr.Name <> '.') and (sr.Name <> '..') and (sr.Attr and faDirectory <> 0) then
        CollectDirs(IncludeTrailingPathDelimiter(Dir) + sr.Name, L);
    until FindNext(sr) <> 0;
  finally
    FindClose(sr);
  end;
end;

function Rel(const P, Root: string): string;
begin
  if P = Root then Exit('.');
  Result := Copy(P, Length(Root) + 2, MaxInt);
end;

procedure Dump(const Root: string);
var
  db: string;
  t: TTokenDB;
  e: TTokenEntry;
  dirs, files: TStringList;
  di, fi, k: Integer;
  dp, r, p, s: string;
  dn: TDirName;
  dinf: TDirInfo;
  sr: TSearchRec;
  mp: TNamedPositions;
  names: array of string;
  h: TGeosHeader;
  d: TBytes;
  gi: TGeodeInfo;
  ic: TGeodeIcons;
  sorted: TStringList;
begin
  db := FindTokenDB(Root);
  if db <> '' then Out.Add('TOKENDB ' + Rel(db, Root)) else Out.Add('TOKENDB -');
  if db <> '' then
  begin
    t := TTokenDB.Create(db);
    for e in t.Entries do
      IconSet(Format('T %s/%d %s:%s', [Tok(e.Token), e.Manuf, H8(e.Group), H8(e.Item)]), e);
    t.Free;
  end;
  dirs := TStringList.Create;
  CollectDirs(Root, dirs);
  dirs.CustomSort(@CmpStr);
  for di := 0 to dirs.Count - 1 do
  begin
    dp := dirs[di];
    r := Rel(dp, Root);
    files := TStringList.Create;
    if FindFirst(IncludeTrailingPathDelimiter(dp) + '*', faAnyFile, sr) = 0 then
    begin
      repeat
        if sr.Attr and faDirectory = 0 then files.Add(sr.Name);
      until FindNext(sr) <> 0;
      FindClose(sr);
    end;
    dn := ReadDirName(dp);
    if dn <> nil then
    begin
      Out.Add(Format('DIRNAME %s %s %s/%d', [r, Q(dn.LongName), Tok(dn.Token), dn.TokenManuf]));
      for k := 0 to High(dn.Links) do
        with dn.Links[k] do
          Out.Add(Format('  LINK %s t=%d %s/%d %s a=%s id=%s dir=%d %s', [Q(LongName), TypeId, Tok(Token),
            TokenManuf, Tok(Creator), H8(Attrs), H8(TargetId), Ord(IsDir), Q(TargetText)]));
      dn.Free;
    end;
    dinf := ReadDirInfo(dp);
    if dinf <> nil then
    begin
      Out.Add('DIRINFO ' + r + ' ' + StringReplace(dinf.Describe, LineEnding, ' | ', [rfReplaceAll]));
      SetLength(names, files.Count);
      for k := 0 to files.Count - 1 do names[k] := files[k];
      mp := MatchPositions(dinf.Positions, names);
      sorted := TStringList.Create;
      for k := 0 to High(mp) do sorted.Add(Format('  POS %s %d,%d', [mp[k].Name, mp[k].X, mp[k].Y]));
      sorted.CustomSort(@CmpStr);
      Out.AddStrings(sorted);
      sorted.Free;
      dinf.Free;
    end;
    files.CustomSort(@CmpLower);
    for fi := 0 to files.Count - 1 do
    begin
      p := IncludeTrailingPathDelimiter(dp) + files[fi];
      h := ReadHeader(p);
      if not h.Valid then Continue;
      s := r + '/' + files[fi];
      Out.Add(Format('F %s v%d %s %s %s/%d %s/%d %s %s %s app=%d', [s, h.Version, Q(h.LongName), h.KindName,
        Tok(h.Token), h.TokenManuf, Tok(h.Creator), h.CreatorManuf, h.ReleaseStr, h.ProtocolStr, Q(h.Created),
        Ord(h.IsApplication)]));
      Out.Add(Format('  notes=%s notice=%s', [Q(h.Notes), Q(h.Notice)]));
      if Copy(h.KindName, Length(h.KindName) - 6, 7) = '(Geode)' then
      begin
        d := LoadFile(p);
        gi := GeodeInfo(d);
        ic := ClassifyGeodeIcons(d);
        if gi.Valid then
        begin
          s := '';
          for k := 0 to High(gi.DocumentTokens) do
          begin
            if k > 0 then s := s + ' ';
            s := s + Tok(gi.DocumentTokens[k].Token) + '/' + IntToStr(gi.DocumentTokens[k].Manuf);
          end;
          Out.Add(Format('  INFO %s %s %s | %s | %d %d | %s', [Q(gi.Name), Q(gi.Ext), gi.AttrText, gi.LibsText,
            gi.ResourceCount, gi.ExportCount, s]));
        end;
        if ic.App <> nil then IconSet('  APP', ic.App);
        for k := 0 to High(ic.Documents) do IconSet('  DOC' + IntToStr(k), ic.Documents[k]);
        for k := 0 to High(ic.Others) do IconSet('  OTH' + IntToStr(k), ic.Others[k]);
        ic.Free;
      end;
    end;
    files.Free;
  end;
  dirs.Free;
end;

begin
  Out := TStringList.Create;
  Dump(ExcludeTrailingPathDelimiter(ParamStr(1)));
  Out.LineBreak := #10;
  Write(Out.Text);
  Out.Free;
end.
