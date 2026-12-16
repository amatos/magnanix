# A NixOS VM test for den.aspects.attic.browser (the `attic-browser` check,
# Linux only). The leading `_` keeps import-tree from loading it as a flake
# module; outputs.nix imports it.
#
# It runs atticd on PostgreSQL as the server aspect does (without its sops
# secret), creates the `magnanix` cache, pushes a path to it, and checks that
# attic-browser's API reports it, that the page is served, and that its role
# can't read the cache's signing key.
{
  pkgs,
  # den.aspects.attic.browser.nixos, the aspect's NixOS module
  atticBrowser,
}:
let
  # The token-signing key atticd needs; a fresh one for the test.
  atticdEnv = pkgs.runCommand "atticd-env" { nativeBuildInputs = [ pkgs.openssl ]; } ''
    echo "ATTIC_SERVER_TOKEN_RS256_SECRET_BASE64=$(openssl genrsa -traditional 4096 | base64 -w0)" > $out
  '';
in
pkgs.testers.runNixOSTest {
  name = "attic-browser";

  nodes.machine = {
    imports = [ atticBrowser ];

    networking.hostName = "muninn";

    services.atticd = {
      enable = true;
      environmentFile = atticdEnv;
      settings = {
        listen = "[::]:8080";
        database.url = "postgresql:///atticd?host=/run/postgresql&user=atticd";
      };
    };
    services.postgresql = {
      enable = true;
      ensureDatabases = [ "atticd" ];
      ensureUsers = [
        {
          name = "atticd";
          ensureDBOwnership = true;
        }
      ];
    };

    environment.systemPackages = [
      pkgs.attic-client
      pkgs.curl
    ];

    virtualisation.memorySize = 2048;
  };

  testScript = ''
    import json

    def api(path):
        return json.loads(machine.succeed(f"curl -fsS 'http://localhost:8081{path}'"))

    machine.wait_for_unit("atticd.service")
    machine.wait_for_open_port(8080)

    with subtest("create the cache and push a path to it"):
        token = machine.succeed(
            "atticd-atticadm make-token --sub test --validity 1d"
            + " --pull '*' --push '*' --create-cache '*'"
        ).strip()
        machine.succeed(f"attic login local http://localhost:8080/ {token}")
        machine.succeed("attic cache create magnanix --public")
        # A path of its own, so no upstream signature makes attic skip it.
        machine.succeed("echo attic-browser > /tmp/attic-browser-test")
        path = machine.succeed("nix-store --add /tmp/attic-browser-test").strip()
        machine.succeed(f"attic push magnanix {path}")

    # Its grants fail until atticd has created its tables, so it may have
    # restarted by now.
    machine.wait_for_unit("attic-browser.service")
    machine.wait_for_open_port(8081)

    with subtest("/api/stats reports the cache and its storage"):
        stats = api("/api/stats")
        [cache] = stats["caches"]
        assert cache["name"] == "magnanix", stats
        assert cache["objects"] == 1, stats
        assert cache["nar_bytes"] > 0, stats
        assert stats["storage"]["nars"] == 1, stats
        assert stats["storage"]["chunks"] >= 1, stats
        assert stats["storage"]["disk_bytes"] > 0, stats
        assert stats["filesystem"]["total_bytes"] > 0, stats

    with subtest("/api/paths lists, filters and sorts the cache's paths"):
        for sort in ("pushed", "accessed", "size", "name"):
            paths = api(f"/api/paths?cache=magnanix&sort={sort}")
            assert paths["total"] == 1, paths
            [item] = paths["items"]
            assert item["store_path"] == path, paths
            assert item["created_by"] == "test", paths
            assert item["stored"] > 0, paths
        assert api("/api/paths?cache=magnanix&q=browser-TEST")["total"] == 1
        assert api("/api/paths?cache=magnanix&q=nothing-like-it")["total"] == 0
        assert api("/api/paths?cache=nosuchcache")["total"] == 0
        machine.fail("curl -fsS 'http://localhost:8081/api/paths?cache=magnanix&sort=bogus'")

    with subtest("the page is served, with CORS on the API"):
        page = machine.succeed("curl -fsS http://localhost:8081/")
        assert "Attic caches" in page and '"self": "muninn"' in page, page
        headers = machine.succeed("curl -fsS -D - -o /dev/null http://localhost:8081/api/stats")
        assert "Access-Control-Allow-Origin: *" in headers, headers

    with subtest("its role can't read the signing key"):
        def as_browser(sql):
            return (
                "systemd-run --wait --pipe -p DynamicUser=yes -p User=attic-browser"
                + f" psql -d atticd -tAc '{sql}'"
            )
        assert machine.succeed(as_browser("select count(*) from cache")).strip() == "1"
        machine.fail(as_browser("select keypair from cache"))
        machine.fail(as_browser("delete from object"))
  '';
}
