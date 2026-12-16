#!/usr/bin/env python3
"""attic-browser: a read-only web view of an atticd server's caches.

Attic has no API that lists a cache's contents, so this reads atticd's
PostgreSQL database directly, as a role that may only SELECT the tables it
needs (never the cache's signing key). It serves:

  /            the page: every server's statistics, and one cache's contents
  /api/stats   this server's caches (objects, sizes) and storage totals
  /api/paths   one cache's store paths:
               ?cache=NAME&q=TEXT&sort=pushed|accessed|size|name
               &order=asc|desc&offset=N&limit=N

The page fetches /api/stats from every server in --servers, so the API answers
any origin (the data is no more private than the public cache itself).

Usage: attic-browser.py --name muninn --servers servers.json [--listen [::]:8081]
"""

import argparse
import datetime as dt
import decimal
import json
import os
import socket
import sys
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit

DEFAULT_DATABASE = "dbname=atticd host=/run/postgresql"

# ORDER BY expressions for /api/paths' `sort`. "name" sorts by what follows
# the store path's hash, so `hello-2.12` sorts under h.
SORTS = {
    "pushed": "o.created_at",
    "accessed": "o.last_accessed_at",
    "size": "n.nar_size",
    "name": "substring(o.store_path from '/[0-9a-z]{32}-(.*)$')",
}
MAX_LIMIT = 500

CACHES_SQL = """
SELECT c.name, c.is_public, c.priority, c.retention_period, c.created_at,
       count(o.id) AS objects,
       coalesce(sum(n.nar_size), 0) AS nar_bytes,
       max(o.created_at) AS last_pushed,
       max(o.last_accessed_at) AS last_accessed
FROM cache c
LEFT JOIN object o ON o.cache_id = c.id
LEFT JOIN nar n ON n.id = o.nar_id
WHERE c.deleted_at IS NULL
GROUP BY c.id
ORDER BY c.name
"""

# Only valid rows: pending uploads may have no file yet, and a
# deduplicated chunk row has no file of its own.
NARS_SQL = """
SELECT count(*) AS nars, coalesce(sum(nar_size), 0) AS nar_bytes
FROM nar WHERE state = 'V'
"""

CHUNKS_SQL = """
SELECT count(*) AS chunks,
       coalesce(sum(chunk_size), 0) AS chunk_bytes,
       coalesce(sum(file_size), 0) AS disk_bytes
FROM chunk WHERE state = 'V'
"""

PATHS_FROM = """
FROM object o
JOIN cache c ON c.id = o.cache_id
JOIN nar n ON n.id = o.nar_id
WHERE c.name = %(cache)s AND c.deleted_at IS NULL
"""

# `stored` is the compressed size of the NAR's chunks. Chunks can be shared
# between NARs, so these don't add up to the disk total.
PATHS_SELECT = """
SELECT o.store_path, n.nar_size, o.created_at, o.last_accessed_at,
       o.created_by, o.system,
       (SELECT coalesce(sum(ch.file_size), 0)
        FROM chunkref cr JOIN chunk ch ON ch.id = cr.chunk_id
        WHERE cr.nar_id = n.id) AS stored
"""


class BadRequest(ValueError):
    """A query parameter the API can't use; answered with 400."""


def escape_like(text):
    """Escape LIKE's wildcards so `text` matches literally."""
    return text.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")


def filesystem(path):
    """Size and free space of the filesystem holding `path`, or None."""
    try:
        st = os.statvfs(path)
    except OSError:
        return None
    return {
        "path": path,
        "total_bytes": st.f_blocks * st.f_frsize,
        "free_bytes": st.f_bavail * st.f_frsize,
    }


def stats(conn, fs_path):
    nars = conn.execute(NARS_SQL).fetchone()
    chunks = conn.execute(CHUNKS_SQL).fetchone()
    return {
        "caches": conn.execute(CACHES_SQL).fetchall(),
        "storage": {**nars, **chunks},
        "filesystem": filesystem(fs_path),
    }


def parse_paths_query(query):
    """Validate /api/paths' parameters (parse_qs output) into paths() kwargs."""

    def one(name, default=None):
        values = query.get(name)
        return values[0] if values else default

    def integer(name, default, low, high):
        raw = one(name)
        if raw is None:
            return default
        try:
            value = int(raw)
        except ValueError:
            raise BadRequest(f"{name} must be an integer") from None
        return max(low, min(high, value))

    cache = one("cache")
    if not cache:
        raise BadRequest("cache is required")
    sort = one("sort", "pushed")
    if sort not in SORTS:
        raise BadRequest(f"sort must be one of {', '.join(SORTS)}")
    order = one("order", "desc")
    if order not in ("asc", "desc"):
        raise BadRequest("order must be asc or desc")
    return {
        "cache": cache,
        "q": one("q", "").strip(),
        "sort": sort,
        "order": order,
        "offset": integer("offset", 0, 0, sys.maxsize),
        "limit": integer("limit", 100, 1, MAX_LIMIT),
    }


def paths(conn, cache, q, sort, order, offset, limit):
    """One page of a cache's store paths, and how many match in all."""
    where = PATHS_FROM
    params = {"cache": cache, "offset": offset, "limit": limit}
    if q:
        where += " AND o.store_path ILIKE %(q)s"
        params["q"] = f"%{escape_like(q)}%"
    total = conn.execute("SELECT count(*) AS total " + where, params).fetchone()
    # `sort` and `order` were checked against fixed values, so they're safe
    # to put in the SQL; everything from the user goes in as a parameter.
    direction = "ASC" if order == "asc" else "DESC"
    rows = conn.execute(
        PATHS_SELECT
        + where
        + f" ORDER BY {SORTS[sort]} {direction} NULLS LAST, o.id"
        + " LIMIT %(limit)s OFFSET %(offset)s",
        params,
    ).fetchall()
    return {"total": total["total"], "offset": offset, "limit": limit, "items": rows}


def to_json(value):
    def default(obj):
        if isinstance(obj, (dt.datetime, dt.date)):
            return obj.isoformat()
        # PostgreSQL's sum() of a bigint is a numeric, which psycopg gives as a
        # Decimal; byte counts are whole.
        if isinstance(obj, decimal.Decimal):
            return int(obj)
        raise TypeError(f"not JSON serializable: {type(obj).__name__}")

    return json.dumps(value, default=default).encode()


def connect(database):
    # Imported here so the tests need nothing beyond the standard library.
    import psycopg
    from psycopg.rows import dict_row

    return psycopg.connect(database, row_factory=dict_row, autocommit=True)


def render_page(name, servers, port):
    config = {"self": name, "port": port, "servers": servers}
    # `</` would end the <script> element early.
    blob = json.dumps(config).replace("</", "<\\/")
    return PAGE.replace("__CONFIG__", blob).encode()


def make_handler(page, database, fs_path, connect=connect):
    class Handler(BaseHTTPRequestHandler):
        server_version = "attic-browser"

        def send(self, status, body, content_type):
            self.send_response(status)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            if content_type.startswith("application/json"):
                self.send_header("Access-Control-Allow-Origin", "*")
            self.end_headers()
            self.wfile.write(body)

        def send_json(self, status, value):
            self.send(status, to_json(value), "application/json")

        def do_GET(self):
            url = urlsplit(self.path)
            if url.path == "/":
                self.send(HTTPStatus.OK, page, "text/html; charset=utf-8")
                return
            if url.path not in ("/api/stats", "/api/paths"):
                self.send_json(HTTPStatus.NOT_FOUND, {"error": "not found"})
                return
            try:
                if url.path == "/api/paths":
                    kwargs = parse_paths_query(parse_qs(url.query))
                with connect(database) as conn:
                    if url.path == "/api/stats":
                        result = stats(conn, fs_path)
                    else:
                        result = paths(conn, **kwargs)
            except BadRequest as e:
                self.send_json(HTTPStatus.BAD_REQUEST, {"error": str(e)})
                return
            except Exception as e:  # noqa: BLE001 - reported to the client
                self.log_error("database error: %s", e)
                self.send_json(
                    HTTPStatus.SERVICE_UNAVAILABLE, {"error": "database unavailable"}
                )
                return
            self.send_json(HTTPStatus.OK, result)

    return Handler


def parse_listen(listen):
    """`[::]:8081` or `0.0.0.0:8081` into (host, port)."""
    host, sep, port = listen.rpartition(":")
    if not sep or not port.isdigit():
        raise argparse.ArgumentTypeError(f"expected HOST:PORT, got {listen!r}")
    return host.strip("[]"), int(port)


class Server(ThreadingHTTPServer):
    daemon_threads = True

    def server_bind(self):
        # `::` also takes IPv4 connections.
        if self.address_family == socket.AF_INET6:
            self.socket.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, 0)
        super().server_bind()


def make_server(host, port, handler):
    class Bound(Server):
        address_family = socket.AF_INET6 if ":" in host else socket.AF_INET

    return Bound((host, port), handler)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--name", required=True, help="this server's name")
    parser.add_argument(
        "--servers",
        required=True,
        help="JSON file: [{name, lanHost, tailscaleHost}] of every server",
    )
    parser.add_argument("--listen", type=parse_listen, default="[::]:8081")
    parser.add_argument("--database", default=DEFAULT_DATABASE)
    parser.add_argument(
        "--filesystem",
        default="/var/lib",
        help="a path on the filesystem atticd stores to, for its free space",
    )
    args = parser.parse_args(argv)

    with open(args.servers) as f:
        servers = json.load(f)
    host, port = args.listen
    page = render_page(args.name, servers, port)
    handler = make_handler(page, args.database, args.filesystem)
    httpd = make_server(host, port, handler)
    print(f"attic-browser listening on {args.listen}", file=sys.stderr, flush=True)
    httpd.serve_forever()


PAGE = r"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Attic caches</title>
<style>
  :root {
    color-scheme: light dark;
    --bg: #fafafa; --fg: #1d1d1f; --dim: #6e6e73; --line: #e2e2e7;
    --card: #fff; --accent: #2f6fd6; --bad: #c0392b;
  }
  @media (prefers-color-scheme: dark) {
    :root {
      --bg: #161618; --fg: #ececf0; --dim: #9a9aa2; --line: #2e2e33;
      --card: #1f1f23; --accent: #7aa7ff; --bad: #ff6b5e;
    }
  }
  * { box-sizing: border-box; }
  body { margin: 0; background: var(--bg); color: var(--fg);
         font: 14px/1.45 system-ui, -apple-system, sans-serif; }
  main { max-width: 1200px; margin: 0 auto; padding: 24px 20px 48px; }
  h1 { font-size: 22px; margin: 0 0 4px; }
  h2 { font-size: 16px; margin: 32px 0 12px; }
  .dim { color: var(--dim); }
  .cards { display: grid; gap: 16px;
           grid-template-columns: repeat(auto-fit, minmax(320px, 1fr)); }
  .card { background: var(--card); border: 1px solid var(--line);
          border-radius: 10px; padding: 16px; }
  .card h3 { margin: 0 0 12px; font-size: 15px; display: flex;
             justify-content: space-between; align-items: baseline; }
  .card h3 a { color: inherit; text-decoration: none; }
  .tiles { display: grid; grid-template-columns: repeat(3, 1fr); gap: 12px; }
  .tile .v { font-size: 20px; font-weight: 600;
             font-variant-numeric: tabular-nums; }
  .tile .k { color: var(--dim); font-size: 12px; }
  .meter { height: 6px; background: var(--line); border-radius: 3px;
           margin: 14px 0 4px; overflow: hidden; }
  .meter div { height: 100%; background: var(--accent); }
  .err { color: var(--bad); }
  .controls { display: flex; flex-wrap: wrap; gap: 8px; margin-bottom: 12px; }
  .controls input, .controls select, .controls button {
    font: inherit; padding: 6px 10px; border: 1px solid var(--line);
    border-radius: 6px; background: var(--card); color: var(--fg); }
  .controls input { flex: 1 1 260px; }
  table { width: 100%; border-collapse: collapse; background: var(--card);
          border: 1px solid var(--line); border-radius: 10px;
          overflow: hidden; }
  th, td { text-align: left; padding: 7px 10px;
           border-bottom: 1px solid var(--line); white-space: nowrap; }
  th { font-size: 12px; color: var(--dim); font-weight: 500; }
  td.num, th.num { text-align: right; font-variant-numeric: tabular-nums; }
  td.path { white-space: normal; word-break: break-all;
            font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
            font-size: 12.5px; }
  td.path .hash { color: var(--dim); }
  .pager { display: flex; gap: 8px; align-items: center; margin-top: 12px; }
</style>
</head>
<body>
<main>
  <h1>Attic caches</h1>
  <div class="dim" id="subtitle"></div>

  <h2>Servers</h2>
  <div class="cards" id="cards"></div>

  <h2>Contents</h2>
  <div class="controls">
    <select id="server" aria-label="Server"></select>
    <select id="cache" aria-label="Cache"></select>
    <input id="q" type="search" placeholder="Filter store paths" aria-label="Filter">
    <select id="sort" aria-label="Sort by">
      <option value="pushed">Pushed</option>
      <option value="accessed">Last accessed</option>
      <option value="size">NAR size</option>
      <option value="name">Name</option>
    </select>
    <select id="order" aria-label="Order">
      <option value="desc">Descending</option>
      <option value="asc">Ascending</option>
    </select>
  </div>
  <table>
    <thead><tr>
      <th>Store path</th><th class="num">NAR size</th>
      <th class="num">Compressed</th><th>Pushed</th>
      <th>Last accessed</th><th>Pushed by</th>
    </tr></thead>
    <tbody id="rows"></tbody>
  </table>
  <div class="pager">
    <button id="prev">Previous</button>
    <button id="next">Next</button>
    <span class="dim" id="range"></span>
  </div>
</main>
<script>
const CONFIG = __CONFIG__;
const PAGE_SIZE = 100;

// Reach the other servers under the same kind of name this page was opened
// with: their Tailscale names over Tailscale, else their LAN names.
const viaTailscale = CONFIG.servers.some(s => s.tailscaleHost === location.hostname);
function base(server) {
  if (server.name === CONFIG.self) return "";
  const host = viaTailscale ? server.tailscaleHost : server.lanHost;
  return `${location.protocol}//${host}:${CONFIG.port}`;
}

async function api(server, path) {
  const res = await fetch(base(server) + path, { signal: AbortSignal.timeout(8000) });
  const body = await res.json();
  if (!res.ok) throw new Error(body.error || res.statusText);
  return body;
}

function bytes(n) {
  if (n == null) return "–";
  const units = ["B", "KiB", "MiB", "GiB", "TiB"];
  let i = 0;
  while (n >= 1024 && i < units.length - 1) { n /= 1024; i++; }
  return `${n.toFixed(i && n < 10 ? 1 : 0)} ${units[i]}`;
}
const count = n => Number(n).toLocaleString();
const when = s => s ? new Date(s).toLocaleString(undefined,
  { dateStyle: "medium", timeStyle: "short" }) : "–";

function el(tag, attrs = {}, ...children) {
  const e = document.createElement(tag);
  Object.assign(e, attrs);
  e.append(...children);
  return e;
}
function tile(value, label) {
  return el("div", { className: "tile" },
    el("div", { className: "v" }, value), el("div", { className: "k" }, label));
}

const caches = {};  // server name -> cache names

async function loadCard(server, card) {
  const title = el("h3", {}, el("a", { href: base(server) + "/" }, server.name));
  card.replaceChildren(title, el("div", { className: "dim" }, "Loading…"));
  try {
    const s = await api(server, "/api/stats");
    caches[server.name] = s.caches.map(c => c.name);
    const st = s.storage;
    const body = [
      el("div", { className: "tiles" },
        tile(count(st.nars), "NARs stored"),
        tile(bytes(st.nar_bytes), "NAR size (uncompressed)"),
        tile(bytes(st.disk_bytes), "On disk"),
        tile(count(st.chunks), "Chunks"),
        tile(st.disk_bytes ? (st.nar_bytes / st.disk_bytes).toFixed(1) + "×" : "–",
             "Dedup + compression"),
        tile(bytes(st.chunk_bytes), "Chunks (uncompressed)")),
    ];
    for (const c of s.caches) {
      body.push(el("div", { className: "tiles", style: "margin-top:14px" },
        tile(count(c.objects), `objects in ${c.name}`),
        tile(bytes(c.nar_bytes), "their NAR size"),
        tile(when(c.last_pushed), "last push")));
    }
    if (s.filesystem) {
      const fs = s.filesystem, used = fs.total_bytes - fs.free_bytes;
      body.push(el("div", { className: "meter" },
        el("div", { style: `width:${(100 * used / fs.total_bytes).toFixed(1)}%` })));
      body.push(el("div", { className: "dim" },
        `${fs.path}: ${bytes(fs.free_bytes)} free of ${bytes(fs.total_bytes)}`));
    }
    card.replaceChildren(title, ...body);
  } catch (e) {
    caches[server.name] = [];
    card.replaceChildren(title, el("div", { className: "err" }, `Unreachable: ${e.message}`));
  }
}

const $ = id => document.getElementById(id);
const state = { offset: 0 };

function currentServer() {
  return CONFIG.servers.find(s => s.name === $("server").value);
}

function fillCaches() {
  const names = caches[$("server").value] || [];
  $("cache").replaceChildren(...names.map(n => el("option", { value: n }, n)));
}

async function loadRows() {
  const server = currentServer(), cache = $("cache").value;
  const rows = $("rows");
  if (!cache) {
    rows.replaceChildren(el("tr", {}, el("td", { colSpan: 6, className: "dim" },
      "No cache on this server, or it can't be reached.")));
    $("range").textContent = "";
    return;
  }
  const params = new URLSearchParams({
    cache, q: $("q").value, sort: $("sort").value, order: $("order").value,
    offset: state.offset, limit: PAGE_SIZE });
  try {
    const r = await api(server, `/api/paths?${params}`);
    rows.replaceChildren(...r.items.map(i => {
      const m = i.store_path.match(/^(.*\/)([0-9a-z]{32})-(.*)$/);
      const path = m
        ? [el("span", { className: "hash" }, `${m[1]}${m[2]}-`), m[3]]
        : [i.store_path];
      return el("tr", {},
        el("td", { className: "path", title: i.store_path }, ...path),
        el("td", { className: "num" }, bytes(i.nar_size)),
        el("td", { className: "num" }, bytes(i.stored)),
        el("td", {}, when(i.created_at)),
        el("td", {}, when(i.last_accessed_at)),
        el("td", {}, i.created_by || "–"));
    }));
    const end = r.offset + r.items.length;
    $("range").textContent = r.total
      ? `${count(r.offset + 1)}–${count(end)} of ${count(r.total)}` : "No matches";
    $("prev").disabled = r.offset === 0;
    $("next").disabled = end >= r.total;
  } catch (e) {
    rows.replaceChildren(el("tr", {}, el("td", { colSpan: 6, className: "err" }, e.message)));
  }
}

function reload() { state.offset = 0; loadRows(); }

async function init() {
  $("subtitle").textContent = `Served by ${CONFIG.self}`;
  const cards = $("cards");
  const loads = CONFIG.servers.map(server => {
    const card = el("div", { className: "card" });
    cards.append(card);
    return loadCard(server, card);
  });
  $("server").replaceChildren(...CONFIG.servers.map(s =>
    el("option", { value: s.name, selected: s.name === CONFIG.self }, s.name)));
  await Promise.all(loads);
  fillCaches();
  loadRows();
}

let typing;
$("q").addEventListener("input", () => { clearTimeout(typing); typing = setTimeout(reload, 300); });
$("server").addEventListener("change", () => { fillCaches(); reload(); });
for (const id of ["cache", "sort", "order"]) $(id).addEventListener("change", reload);
$("prev").addEventListener("click", () => {
  state.offset = Math.max(0, state.offset - PAGE_SIZE); loadRows(); });
$("next").addEventListener("click", () => { state.offset += PAGE_SIZE; loadRows(); });
init();
</script>
</body>
</html>
"""

if __name__ == "__main__":
    main()
