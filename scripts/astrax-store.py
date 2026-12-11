#!/usr/bin/env python3
"""Astrax Store backend: catalog index, queries, install / remove / launch.

Sources: pacman (AppStream of the Arch repos), Flatpak (Flathub AppStream) and AUR (RPC, on demand).
Everything the QML front end needs comes out as JSON on stdout, so the UI keeps nothing big in memory.
Python standard library only.

  astrax-store.py index [--force]                       build / refresh the catalog
  astrax-store.py query [--q TEXT] [--cat KEY] [--limit N] [--offset N] [--installed] [--featured]
  astrax-store.py app KEY                                detail of one entry
  astrax-store.py aur TEXT                               search the AUR (network)
  astrax-store.py install KIND REF                       KIND = pacman | flatpak | aur, streams JSON lines
  astrax-store.py remove  KIND REF
  astrax-store.py open    KIND REF
  astrax-store.py updates                                 packages with a newer version
  astrax-store.py categories                              category list with counts
"""
import gzip
import json
import os
import re
import sqlite3
import subprocess
import sys
import time
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET

HOME = os.path.expanduser("~")
CACHE = os.environ.get("XDG_CACHE_HOME", HOME + "/.cache") + "/astrax-store"
DB = CACHE + "/index.db"
STATE = CACHE + "/installed.json"

ARCH_XML = [
    ("/usr/share/swcatalog/xml/core.xml.gz", "/usr/share/swcatalog/icons/archlinux-arch-core"),
    ("/usr/share/swcatalog/xml/extra.xml.gz", "/usr/share/swcatalog/icons/archlinux-arch-extra"),
    ("/usr/share/swcatalog/xml/multilib.xml.gz", "/usr/share/swcatalog/icons/archlinux-arch-multilib"),
]
FLATHUB_DIR = "/var/lib/flatpak/appstream/flathub/x86_64/active"

# freedesktop main categories -> store buckets (key, label shown by the UI)
BUCKETS = [
    ("game", "Juegos", {"Game"}),
    ("dev", "Desarrollo", {"Development"}),
    ("media", "Multimedia", {"AudioVideo", "Audio", "Video", "Music", "Player", "Recorder"}),
    ("graphics", "Gráficos", {"Graphics"}),
    ("net", "Internet", {"Network"}),
    ("office", "Oficina", {"Office"}),
    ("science", "Ciencia y educación", {"Education", "Science"}),
    ("util", "Utilidades", {"Utility", "System", "Settings"}),
]


def bucket_of(cats):
    s = set(cats)
    for key, _label, members in BUCKETS:
        if s & members:
            return key
    return "util"


def text_of(el):
    return " ".join("".join(el.itertext()).split())


def parse_components(path, icon_dir, kind):
    """Yield dicts for every desktop-application of an AppStream file."""
    opener = gzip.open if path.endswith(".gz") else open
    try:
        f = opener(path, "rb")
    except OSError:
        return
    with f:
        for _ev, el in ET.iterparse(f, events=("end",)):
            if el.tag != "component":
                continue
            if el.get("type") not in ("desktop-application", "desktop"):
                el.clear()
                continue
            name = summary = None
            for ch in el:
                if ch.tag == "name" and not ch.attrib and name is None:
                    name = (ch.text or "").strip()
                elif ch.tag == "summary" and not ch.attrib and summary is None:
                    summary = (ch.text or "").strip()
            if not name:
                el.clear()
                continue
            cid = (el.findtext("id") or "").strip()
            pkg = (el.findtext("pkgname") or "").strip()
            cats = [c.text for c in el.findall("categories/category") if c.text]
            # icon: cached file shipped with the catalog
            icon = ""
            best = 0
            for ic in el.findall("icon"):
                if ic.get("type") == "cached" and ic.text:
                    w = int(ic.get("width") or 0)
                    if w >= best:
                        cand = None
                        for sub in ("128x128", "64x64", "48x48"):
                            p = f"{icon_dir}/{sub}/{ic.text}"
                            if os.path.exists(p):
                                cand = p
                                break
                        if cand:
                            icon, best = cand, w
            stock = ""
            for ic in el.findall("icon"):
                if ic.get("type") == "stock" and ic.text:
                    stock = ic.text
            shots = []
            for sc in el.findall("screenshots/screenshot"):
                thumbs = [(int(i.get("width") or 0), i.text) for i in sc.findall("image") if i.get("type") == "thumbnail" and i.text]
                src = [i.text for i in sc.findall("image") if i.get("type") == "source" and i.text]
                pick = None
                for w, u in sorted(thumbs):
                    if w >= 624:
                        pick = u
                        break
                if not pick and thumbs:
                    pick = sorted(thumbs)[-1][1]
                if not pick and src:
                    pick = src[0]
                if pick:
                    shots.append(pick)
                if len(shots) >= 6:
                    break
            desc = []
            d = el.find("description")
            if d is not None:
                for p in d.findall("p"):
                    t = text_of(p)
                    if t:
                        desc.append(t)
            dev = el.findtext("developer/name") or el.findtext("developer_name") or ""
            lic = el.findtext("project_license") or ""
            home = ""
            for u in el.findall("url"):
                if u.get("type") == "homepage" and u.text:
                    home = u.text
            ver = ""
            rel = el.find("releases/release")
            if rel is not None:
                ver = rel.get("version") or ""
            ref = cid
            if kind == "flatpak":
                for b in el.findall("bundle"):
                    if b.get("type") == "flatpak" and b.text:
                        ref = b.text.split("/")[1] if b.text.count("/") >= 3 else cid
            else:
                ref = pkg
            if not ref:
                el.clear()
                continue
            yield {
                "kind": kind, "ref": ref, "id": cid, "name": name, "summary": summary or "",
                "icon": icon, "stock": stock, "cat": bucket_of(cats), "cats": " ".join(cats),
                "shots": shots, "desc": "\n".join(desc)[:1200], "dev": dev.strip(), "license": lic,
                "home": home, "version": ver,
            }
            el.clear()


def source_mtime():
    m = 0.0
    for p, _ in ARCH_XML:
        try:
            m = max(m, os.path.getmtime(p))
        except OSError:
            pass
    try:
        m = max(m, os.path.getmtime(FLATHUB_DIR + "/appstream.xml.gz"))
    except OSError:
        pass
    return m


def build_index(force=False):
    os.makedirs(CACHE, exist_ok=True)
    stamp = CACHE + "/index.stamp"
    cur = str(source_mtime())
    if not force and os.path.exists(DB) and os.path.exists(stamp) and open(stamp).read() == cur:
        return False
    tmp = DB + ".new"
    if os.path.exists(tmp):
        os.remove(tmp)
    con = sqlite3.connect(tmp)
    con.executescript("""
        create table app(key text primary key, name text, summary text, cat text, icon text, stock text,
                         dev text, license text, home text, version text, shots text, descr text, cats text,
                         sources text);
        create virtual table fts using fts5(name, summary, cats, content='');
    """)
    merged = {}
    sources = [(p, d, "pacman") for p, d in ARCH_XML]
    sources.append((FLATHUB_DIR + "/appstream.xml.gz", FLATHUB_DIR + "/icons", "flatpak"))
    for path, icon_dir, kind in sources:
        for c in parse_components(path, icon_dir, kind):
            key = re.sub(r"[^a-z0-9]+", "", c["name"].lower())
            if not key:
                continue
            e = merged.get(key)
            src = {"kind": c["kind"], "ref": c["ref"]}
            if e is None:
                c["sources"] = [src]
                merged[key] = c
            else:
                if not any(s["kind"] == src["kind"] for s in e["sources"]):
                    e["sources"].append(src)
                # Flathub carries screenshots and the better description
                if not e["shots"] and c["shots"]:
                    e["shots"] = c["shots"]
                if len(c["desc"]) > len(e["desc"]):
                    e["desc"] = c["desc"]
                if not e["icon"] and c["icon"]:
                    e["icon"] = c["icon"]
    for i, (key, c) in enumerate(merged.items()):
        cur_ = con.execute(
            "insert into app values(?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
            (key, c["name"], c["summary"], c["cat"], c["icon"], c["stock"], c["dev"], c["license"], c["home"],
             c["version"], json.dumps(c["shots"]), c["desc"], c["cats"], json.dumps(c["sources"])))
        con.execute("insert into fts(rowid, name, summary, cats) values(?,?,?,?)",
                    (cur_.lastrowid, c["name"], c["summary"], c["cats"]))
    con.commit()
    con.close()
    os.replace(tmp, DB)
    with open(stamp, "w") as f:
        f.write(cur)
    return True


def db():
    build_index()
    return sqlite3.connect(DB)


# ---------------------------------------------------------------- installed state

def run_out(cmd, timeout=20):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout).stdout
    except Exception:
        return ""


def installed_state(max_age=20):
    try:
        if time.time() - os.path.getmtime(STATE) < max_age:
            with open(STATE) as f:
                return json.load(f)
    except Exception:
        pass
    pac = set(run_out(["pacman", "-Qq"]).split())
    fp = set(run_out(["flatpak", "list", "--app", "--columns=application"]).split())
    st = {"pacman": sorted(pac), "flatpak": sorted(fp)}
    os.makedirs(CACHE, exist_ok=True)
    with open(STATE, "w") as f:
        json.dump(st, f)
    return st


def invalidate_state():
    try:
        os.remove(STATE)
    except OSError:
        pass


def row_to_dict(r, st, full=False):
    key, name, summary, cat, icon, stock, dev, lic, home, ver, shots, descr, cats, sources = r
    srcs = json.loads(sources)
    pac = set(st["pacman"])
    fp = set(st["flatpak"])
    inst = None
    for s in srcs:
        if (s["kind"] == "pacman" and s["ref"] in pac) or (s["kind"] == "flatpak" and s["ref"] in fp):
            inst = s["kind"]
            break
    d = {"key": key, "name": name, "summary": summary, "cat": cat, "icon": ("file://" + icon) if icon else "",
         "stock": stock, "sources": srcs, "installed": inst, "version": ver, "dev": dev}
    sh = json.loads(shots)
    d["shot"] = sh[0] if sh else ""
    if full:
        d.update({"license": lic, "home": home, "shots": json.loads(shots), "desc": descr})
    return d


# ---------------------------------------------------------------- commands

def cmd_query(args):
    q = ""
    cat = ""
    limit, offset = 60, 0
    only_installed = featured = False
    it = iter(args)
    for a in it:
        if a == "--q":
            q = next(it, "")
        elif a == "--cat":
            cat = next(it, "")
        elif a == "--limit":
            limit = int(next(it, "60"))
        elif a == "--offset":
            offset = int(next(it, "0"))
        elif a == "--installed":
            only_installed = True
        elif a == "--featured":
            featured = True
    con = db()
    st = installed_state()
    cols = "key,name,summary,cat,icon,stock,dev,license,home,version,shots,descr,cats,sources"
    where, params = [], []
    if q.strip():
        terms = [re.sub(r"[^\w]", "", t) for t in q.split()]
        terms = [t for t in terms if t]
        if terms:
            match = " ".join(t + "*" for t in terms)
            rows = con.execute("select rowid from fts where fts match ? order by rank limit 400", (match,)).fetchall()
            ids = ",".join(str(r[0]) for r in rows) or "0"
            where.append(f"rowid in ({ids})")
    if cat:
        where.append("cat = ?")
        params.append(cat)
    if featured:
        # editorial pick: apps that ship screenshots and a description, stable order by name hash of the day
        where.append("shots != '[]' and length(descr) > 80 and icon != ''")
    sql = f"select {cols} from app"
    if where:
        sql += " where " + " and ".join(where)
    if featured:
        day = int(time.time() // 86400)
        sql += f" order by ((rowid * 2654435761 + {day}) % 1000003) limit ? offset ?"
    else:
        order = "(icon = '') asc, (shots = '[]') asc, name collate nocase"
        if q.strip():
            ql = q.strip().lower()
            order = "(lower(name) = ?) desc, (lower(name) like ?) desc, (lower(name) like ?) desc, " + order
            params += [ql, ql + "%", "%" + ql + "%"]
        sql += f" order by {order} limit ? offset ?"
    params += [limit if not only_installed else 100000, offset]
    out = []
    for r in con.execute(sql, params):
        d = row_to_dict(r, st)
        if only_installed and not d["installed"]:
            continue
        out.append(d)
        if len(out) >= limit:
            break
    print(json.dumps(out))


def cmd_home(_args):
    """Everything the Discover page needs in one call: the featured picks and a curated row per category."""
    con = db()
    st = installed_state()
    cols = "key,name,summary,cat,icon,stock,dev,license,home,version,shots,descr,cats,sources"
    day = int(time.time() // 86400)
    base = "shots != '[]' and length(descr) > 80 and icon != ''"
    order = f"((rowid * 2654435761 + {day}) % 1000003)"

    def pick(cat, n):
        sql = f"select {cols} from app where {base}" + (" and cat = ?" if cat else "") + f" order by {order} limit ?"
        params = ([cat] if cat else []) + [n]
        return [row_to_dict(r, st) for r in con.execute(sql, params)]

    out = {"featured": pick("", 5), "sections": []}
    for key, label, _ in BUCKETS:
        out["sections"].append({"key": key, "label": label, "apps": pick(key, 8)})
    print(json.dumps(out))


def cmd_app(args):
    con = db()
    r = con.execute("select key,name,summary,cat,icon,stock,dev,license,home,version,shots,descr,cats,sources "
                    "from app where key = ?", (args[0],)).fetchone()
    print(json.dumps(row_to_dict(r, installed_state(), full=True) if r else {}))


def cmd_categories(_args):
    con = db()
    counts = dict(con.execute("select cat, count(*) from app group by cat").fetchall())
    print(json.dumps([{"key": k, "label": lab, "count": counts.get(k, 0)} for k, lab, _ in BUCKETS]))


def cmd_aur(args):
    q = " ".join(args).strip()
    if len(q) < 2:
        print("[]")
        return
    url = "https://aur.archlinux.org/rpc/v5/search/" + urllib.parse.quote(q) + "?by=name-desc"
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "astrax-store"}), timeout=8) as r:
            data = json.load(r)
    except Exception as e:
        print(json.dumps({"error": str(e)}))
        return
    pac = set(installed_state()["pacman"])
    res = sorted(data.get("results", []), key=lambda x: -(x.get("Popularity") or 0))[:40]
    print(json.dumps([{
        "key": "aur:" + x["Name"], "name": x["Name"], "summary": x.get("Description") or "", "cat": "util",
        "icon": "", "stock": "", "sources": [{"kind": "aur", "ref": x["Name"]}],
        "installed": "aur" if x["Name"] in pac else None, "version": x.get("Version", ""),
        "dev": x.get("Maintainer") or "huérfano", "votes": x.get("NumVotes", 0),
        "popularity": round(x.get("Popularity") or 0, 2), "outdated": bool(x.get("OutOfDate")),
    } for x in res]))


def emit(**kw):
    print(json.dumps(kw), flush=True)


def stream(cmd, label):
    """Run cmd, forward lines as JSON, pull a percentage out of the output when there is one."""
    emit(type="start", label=label)
    p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1)
    pct = re.compile(r"(\d{1,3})(?:[.,]\d+)?\s?%")
    last = -1
    for line in p.stdout:
        line = line.rstrip()
        if not line:
            continue
        m = pct.findall(line)
        if m:
            v = min(100, int(m[-1]))
            if v != last:
                last = v
                emit(type="progress", value=v)
        emit(type="line", text=line[-200:])
    rc = p.wait()
    invalidate_state()
    emit(type="done", ok=rc == 0, code=rc)
    return rc


def need_name(ref):
    if not re.fullmatch(r"[A-Za-z0-9@._+\-]+", ref):
        emit(type="done", ok=False, code=2, error="nombre de paquete no válido")
        sys.exit(2)


def cmd_install(args):
    kind, ref = args[0], args[1]
    need_name(ref)
    if kind == "pacman":
        sys.exit(stream(["pkexec", "pacman", "-S", "--noconfirm", "--needed", ref], ref))
    if kind == "flatpak":
        sys.exit(stream(["flatpak", "install", "--user", "-y", "--noninteractive", "flathub", ref], ref))
    if kind == "aur":
        sys.exit(stream(["paru", "-S", "--noconfirm", "--needed", "--sudo", "pkexec", "--skipreview", ref], ref))
    emit(type="done", ok=False, code=2, error="origen desconocido")
    sys.exit(2)


def cmd_remove(args):
    kind, ref = args[0], args[1]
    need_name(ref)
    if kind in ("pacman", "aur"):
        sys.exit(stream(["pkexec", "pacman", "-Rns", "--noconfirm", ref], ref))
    if kind == "flatpak":
        sys.exit(stream(["flatpak", "uninstall", "-y", "--noninteractive", ref], ref))
    emit(type="done", ok=False, code=2, error="origen desconocido")
    sys.exit(2)


def cmd_upgrade(args):
    """Full upgrade of one source (Arch never gets partial upgrades, so it is all or nothing)."""
    kind = args[0] if args else ""
    if kind == "pacman":
        sys.exit(stream(["pkexec", "pacman", "-Syu", "--noconfirm"], "sistema"))
    if kind == "flatpak":
        sys.exit(stream(["flatpak", "update", "-y", "--noninteractive"], "flatpak"))
    emit(type="done", ok=False, code=2, error="origen desconocido")
    sys.exit(2)


def cmd_open(args):
    kind, ref = args[0], args[1]
    need_name(ref)
    if kind == "flatpak":
        cmd = ["flatpak", "run", ref]
    else:
        # the desktop file of the package: first .desktop it owns
        files = [l for l in run_out(["pacman", "-Ql", ref]).splitlines() if l.endswith(".desktop") and "/applications/" in l]
        if not files:
            emit(type="done", ok=False, code=1, error="sin lanzador")
            sys.exit(1)
        cmd = ["gio", "launch", files[0].split()[-1]]
    subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    emit(type="done", ok=True, code=0)


def cmd_updates(_args):
    out = []
    for line in run_out(["checkupdates"], 60).splitlines():
        p = line.split()
        if len(p) >= 4:
            out.append({"kind": "pacman", "ref": p[0], "from": p[1], "to": p[3]})
    for line in run_out(["flatpak", "remote-ls", "--updates", "--columns=application,version"], 60).splitlines():
        p = line.split("\t")
        if p and p[0]:
            out.append({"kind": "flatpak", "ref": p[0], "from": "", "to": p[1] if len(p) > 1 else ""})
    print(json.dumps(out))


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return
    cmd, args = sys.argv[1], sys.argv[2:]
    if cmd == "index":
        print(json.dumps({"rebuilt": build_index("--force" in args)}))
    elif cmd == "query":
        cmd_query(args)
    elif cmd == "home":
        cmd_home(args)
    elif cmd == "app":
        cmd_app(args)
    elif cmd == "categories":
        cmd_categories(args)
    elif cmd == "aur":
        cmd_aur(args)
    elif cmd == "install":
        cmd_install(args)
    elif cmd == "remove":
        cmd_remove(args)
    elif cmd == "open":
        cmd_open(args)
    elif cmd == "upgrade":
        cmd_upgrade(args)
    elif cmd == "updates":
        cmd_updates(args)
    else:
        print(__doc__)
        sys.exit(2)


if __name__ == "__main__":
    main()
