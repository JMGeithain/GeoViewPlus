import sys, os, hashlib
sys.path.insert(0, '/home/claude/geoviewplus/releases/0.7.3')
import geoscore as g

def q(s): return '[' + ''.join(c if ord(c) >= 32 else '\\x%02x' % ord(c) for c in s) + ']'
def md5(b): return hashlib.md5(b).hexdigest()[:10]
def tok(t): return t.encode('latin-1').hex()
def mon(m):
    if m.is_graphic:
        w, h, px = g.moniker_rgba(m)
        return f'{m.entry_type:04x} G {m.describe()} blank={int(m.blank)} {md5(px)}'
    return f'{m.entry_type:04x} T {q(m.text)}'
def iconset(prefix, s, out):
    b = s.best_icon()
    out.append(f'{prefix} name={q(s.name())} best={md5(g.moniker_rgba(b)[2]) if b else "-"}')
    for m in s.monikers: out.append(f'{prefix}  {mon(m)}')

def dump(root):
    out = []
    db = g.find_token_db(root)
    out.append(f'TOKENDB {os.path.relpath(db, root) if db else "-"}')
    if db:
        t = g.TokenDB(db)
        for e in t.entries.values():
            iconset(f'T {tok(e.token)}/{e.manuf} {e.group:x}:{e.item:x}', e, out)
    for dp, dns, fns in sorted(os.walk(root)):
        dns.sort(key=str.lower)
        rel = os.path.relpath(dp, root)
        dn = g.read_dirname(dp)
        if dn:
            out.append(f'DIRNAME {rel} {q(dn.long_name)} {tok(dn.token)}/{dn.token_manuf}')
            for l in dn.links:
                out.append(f'  LINK {q(l.long_name)} t={l.type_id} {tok(l.token)}/{l.token_manuf} {tok(l.creator)} a={l.attrs:x} id={l.target_id:x} dir={int(l.is_dir)} {q(l.target_text())}')
        di = g.read_dirinfo(dp)
        if di:
            out.append(f'DIRINFO {rel} ' + di.describe().replace('\n', ' | '))
            mp = g.match_positions(di.positions, fns)
            for k in sorted(mp): out.append(f'  POS {k} {mp[k][0]},{mp[k][1]}')
        for fn in sorted(fns, key=str.lower):
            p = os.path.join(dp, fn)
            h = g.read_header(p)
            if not h: continue
            r = os.path.join(rel, fn)
            out.append(f'F {r} v{h.version} {q(h.long_name)} {h.kind_name} {tok(h.token)}/{h.token_manuf} {tok(h.creator)}/{h.creator_manuf} {h.release_str} {h.protocol_str} {q(h.created)} app={int(h.is_application)}')
            out.append(f'  notes={q(h.notes)} notice={q(h.notice)}')
            if h.kind_name.endswith('(Geode)'):
                d = open(p, 'rb').read()
                try: gi = g.geode_info(d)
                except Exception: gi = None
                try: ic = g.classify_geode_icons(d)
                except Exception as ex: out.append('  ICONS-ERR'); continue
                if gi: out.append(f'  INFO {q(gi.name)} {q(gi.ext)} {gi.attr_text()} | {gi.libs_text()} | {gi.resources} {gi.exports} | ' + ' '.join(f'{tok(t)}/{m}' for t, m in gi.document_tokens))
                if ic.app: iconset('  APP', ic.app, out)
                for i, l in enumerate(ic.documents): iconset(f'  DOC{i}', l, out)
                for i, l in enumerate(ic.others): iconset(f'  OTH{i}', l, out)
    return out

print('\n'.join(dump(sys.argv[1])))
