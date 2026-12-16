#!/usr/bin/env python3
# Tests for attic-browser.py.  Run with:
#   python3 -I test_attic_browser.py [path/to/attic-browser.py]
#
# The database is a fake that records the SQL it gets, so these need nothing
# beyond the standard library. The SQL itself runs against a real atticd in
# the `attic-browser` VM test (modules/flake/_attic-browser-test.nix).

import argparse
import datetime as dt
import decimal
import importlib.util
import json
import os
import sys
import threading
import unittest
import urllib.error
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = (
    sys.argv.pop(1) if len(sys.argv) > 1 else os.path.join(HERE, "attic-browser.py")
)

spec = importlib.util.spec_from_file_location("attic_browser", SCRIPT)
ab = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ab)

PUSHED = dt.datetime(2026, 12, 1, 8, 30, tzinfo=dt.UTC)
SERVERS = [
    {"name": "muninn", "lanHost": "muninn.lan", "tailscaleHost": "muninn.ts"},
    {"name": "huginn", "lanHost": "huginn.lan", "tailscaleHost": "huginn.ts"},
]


class FakeCursor:
    def __init__(self, rows):
        self.rows = rows

    def fetchone(self):
        return self.rows[0]

    def fetchall(self):
        return self.rows


class FakeConn:
    """Answers each execute() with the next scripted rows, recording the call."""

    def __init__(self, *results):
        self.results = list(results)
        self.calls = []

    def execute(self, sql, params=None):
        self.calls.append((sql, params))
        return FakeCursor(self.results.pop(0))

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        return False


class EscapeLike(unittest.TestCase):
    def test_wildcards_and_backslash_are_escaped(self):
        self.assertEqual(ab.escape_like(r"a%b_c\d"), r"a\%b\_c\\d")

    def test_plain_text_unchanged(self):
        self.assertEqual(ab.escape_like("hello-2.12"), "hello-2.12")


class ParsePathsQuery(unittest.TestCase):
    def test_defaults(self):
        self.assertEqual(
            ab.parse_paths_query({"cache": ["magnanix"]}),
            {
                "cache": "magnanix",
                "q": "",
                "sort": "pushed",
                "order": "desc",
                "offset": 0,
                "limit": 100,
            },
        )

    def test_values_are_used_and_query_trimmed(self):
        got = ab.parse_paths_query(
            {
                "cache": ["magnanix"],
                "q": ["  firefox "],
                "sort": ["size"],
                "order": ["asc"],
                "offset": ["200"],
                "limit": ["50"],
            }
        )
        self.assertEqual(got["q"], "firefox")
        self.assertEqual((got["sort"], got["order"]), ("size", "asc"))
        self.assertEqual((got["offset"], got["limit"]), (200, 50))

    def test_numbers_are_clamped(self):
        got = ab.parse_paths_query(
            {"cache": ["c"], "offset": ["-5"], "limit": ["100000"]}
        )
        self.assertEqual((got["offset"], got["limit"]), (0, ab.MAX_LIMIT))
        got = ab.parse_paths_query({"cache": ["c"], "limit": ["0"]})
        self.assertEqual(got["limit"], 1)

    def test_rejects_bad_input(self):
        for query in (
            {},
            {"cache": [""]},
            {"cache": ["c"], "sort": ["store_path; DROP TABLE object"]},
            {"cache": ["c"], "order": ["sideways"]},
            {"cache": ["c"], "offset": ["ten"]},
        ):
            with self.subTest(query=query), self.assertRaises(ab.BadRequest):
                ab.parse_paths_query(query)


class Paths(unittest.TestCase):
    def run_paths(self, **overrides):
        kwargs = {
            "cache": "magnanix",
            "q": "",
            "sort": "pushed",
            "order": "desc",
            "offset": 0,
            "limit": 100,
        }
        kwargs.update(overrides)
        item = {"store_path": "/nix/store/x-a", "nar_size": 1}
        conn = FakeConn([{"total": 7}], [item])
        return ab.paths(conn, **kwargs), conn.calls

    def test_counts_then_pages(self):
        result, calls = self.run_paths(offset=100, limit=50)
        self.assertEqual(result["total"], 7)
        self.assertEqual((result["offset"], result["limit"]), (100, 50))
        self.assertEqual(len(result["items"]), 1)
        (count_sql, _), (page_sql, page_params) = calls
        self.assertIn("count(*)", count_sql)
        self.assertIn("LIMIT %(limit)s OFFSET %(offset)s", page_sql)
        self.assertEqual(page_params["cache"], "magnanix")
        self.assertEqual((page_params["limit"], page_params["offset"]), (50, 100))

    def test_no_filter_without_query(self):
        _, calls = self.run_paths()
        for sql, params in calls:
            self.assertNotIn("ILIKE", sql)
            self.assertNotIn("q", params)

    def test_filter_is_a_parameter(self):
        _, calls = self.run_paths(q="50%_off")
        for sql, params in calls:
            self.assertIn("ILIKE %(q)s", sql)
            self.assertNotIn("50%", sql)
            self.assertEqual(params["q"], r"%50\%\_off%")

    def test_sort_and_order(self):
        _, calls = self.run_paths(sort="size", order="asc")
        self.assertIn("ORDER BY n.nar_size ASC NULLS LAST, o.id", calls[1][0])
        _, calls = self.run_paths(sort="name", order="desc")
        self.assertIn(ab.SORTS["name"] + " DESC", calls[1][0])


class Stats(unittest.TestCase):
    def test_combines_storage_rows(self):
        cache = {"name": "magnanix", "objects": 3, "nar_bytes": 300}
        conn = FakeConn(
            [{"nars": 2, "nar_bytes": 200}],
            [{"chunks": 4, "chunk_bytes": 180, "disk_bytes": 90}],
            [cache],
        )
        got = ab.stats(conn, HERE)
        self.assertEqual(got["caches"], [cache])
        self.assertEqual(
            got["storage"],
            {
                "nars": 2,
                "nar_bytes": 200,
                "chunks": 4,
                "chunk_bytes": 180,
                "disk_bytes": 90,
            },
        )
        self.assertEqual(got["filesystem"]["path"], HERE)
        self.assertGreater(got["filesystem"]["total_bytes"], 0)

    def test_queries_never_read_the_signing_key(self):
        for sql in (ab.CACHES_SQL, ab.NARS_SQL, ab.CHUNKS_SQL, ab.PATHS_SELECT):
            self.assertNotIn("keypair", sql)
            self.assertNotIn("*", sql.replace("count(*)", ""))

    def test_missing_filesystem(self):
        self.assertIsNone(ab.filesystem(os.path.join(HERE, "no", "such", "dir")))


class Helpers(unittest.TestCase):
    def test_to_json_dates(self):
        self.assertEqual(
            json.loads(ab.to_json({"at": PUSHED, "none": None})),
            {"at": "2026-12-01T08:30:00+00:00", "none": None},
        )

    def test_to_json_sums_are_integers(self):
        self.assertEqual(
            json.loads(ab.to_json({"bytes": decimal.Decimal(123456789012)})),
            {"bytes": 123456789012},
        )

    def test_to_json_rejects_unknown(self):
        with self.assertRaises(TypeError):
            ab.to_json({"x": object()})

    def test_parse_listen(self):
        self.assertEqual(ab.parse_listen("[::]:8081"), ("::", 8081))
        self.assertEqual(ab.parse_listen("127.0.0.1:80"), ("127.0.0.1", 80))
        for bad in ("8081", "host:", "host:http"):
            with self.subTest(bad=bad), self.assertRaises(argparse.ArgumentTypeError):
                ab.parse_listen(bad)

    def test_render_page_embeds_config_safely(self):
        servers = [{"name": "</script><b>", "lanHost": "a", "tailscaleHost": "b"}]
        page = ab.render_page("muninn", servers, 8081).decode()
        self.assertNotIn("__CONFIG__", page)
        self.assertNotIn("</script><b>", page)
        self.assertIn('"port": 8081', page)
        self.assertIn('"self": "muninn"', page)


class Http(unittest.TestCase):
    """The handler, served on localhost with a fake database."""

    def start(self, connect):
        page = ab.render_page("muninn", SERVERS, 0)
        handler = ab.make_handler(page, "dbname=test", HERE, connect=connect)
        handler.log_message = lambda *args: None
        httpd = ab.make_server("127.0.0.1", 0, handler)
        threading.Thread(target=httpd.serve_forever, daemon=True).start()
        self.addCleanup(httpd.server_close)
        self.addCleanup(httpd.shutdown)
        self.base = f"http://127.0.0.1:{httpd.server_address[1]}"

    def get(self, path):
        try:
            with urllib.request.urlopen(self.base + path) as res:
                return res.status, res.headers, res.read()
        except urllib.error.HTTPError as e:
            return e.code, e.headers, e.read()

    def test_page(self):
        self.start(lambda db: self.fail("the page needs no database"))
        status, headers, body = self.get("/")
        self.assertEqual(status, 200)
        self.assertTrue(headers["Content-Type"].startswith("text/html"))
        self.assertIn(b"Attic caches", body)
        self.assertIn(b"huginn.ts", body)

    def test_stats(self):
        conns = []

        def connect(database):
            self.assertEqual(database, "dbname=test")
            conn = FakeConn(
                [{"nars": 1, "nar_bytes": 10}],
                [{"chunks": 1, "chunk_bytes": 10, "disk_bytes": 4}],
                [{"name": "magnanix", "objects": 1, "last_pushed": PUSHED}],
            )
            conns.append(conn)
            return conn

        self.start(connect)
        status, headers, body = self.get("/api/stats")
        self.assertEqual(status, 200)
        self.assertEqual(headers["Access-Control-Allow-Origin"], "*")
        got = json.loads(body)
        self.assertEqual(got["storage"]["disk_bytes"], 4)
        self.assertEqual(got["caches"][0]["last_pushed"], "2026-12-01T08:30:00+00:00")
        self.assertEqual(len(conns), 1)

    def test_paths(self):
        rows = [{"store_path": "/nix/store/a-b", "created_at": PUSHED}]
        conn = FakeConn([{"total": 1}], rows)
        self.start(lambda db: conn)
        status, _, body = self.get("/api/paths?cache=magnanix&q=b&sort=name&order=asc")
        self.assertEqual(status, 200)
        self.assertEqual(json.loads(body)["total"], 1)
        self.assertEqual(conn.calls[0][1]["q"], "%b%")

    def test_bad_request_skips_the_database(self):
        self.start(lambda db: self.fail("connected for a bad request"))
        status, _, body = self.get("/api/paths?cache=magnanix&sort=bogus")
        self.assertEqual(status, 400)
        self.assertIn("sort", json.loads(body)["error"])

    def test_not_found(self):
        self.start(lambda db: self.fail("connected for an unknown path"))
        status, _, _ = self.get("/api/nope")
        self.assertEqual(status, 404)

    def test_database_down(self):
        def connect(database):
            raise OSError("connection refused")

        self.start(connect)
        status, _, body = self.get("/api/stats")
        self.assertEqual(status, 503)
        self.assertEqual(json.loads(body), {"error": "database unavailable"})


if __name__ == "__main__":
    unittest.main()
