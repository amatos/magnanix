# Aspect:    none (plain data, not a module; import-tree skips `_` files)
# Platforms: n/a
# Purpose:   The home servers that every other host gets its time (NTP), mail
#            relay (SMTP), binary cache (Attic) and remote builds from, in
#            failover order: muninn is the primary, huginn the secondary.
#
# Notes:
# - Read with `import ../den/_home-servers.nix`. Clients try the servers in
#   list order, so moving an entry changes which one is the primary.
# - Each server is reached as <name>.home.matos.cc on the LAN (a UniFi client
#   DNS record) and <name>.ts.matos.cc over Tailscale (generated from the
#   Tailscale API in dns-matos-cc).
# - lanAddress: the UniFi DHCP reservation. Only for hosts whose name lookups
#   can't be trusted before the clock is set (tenabrae's NTP).
# - relayLanName: the relay's LAN name, a UniFi CNAME to the server. Tailscale
#   clients use the server's .ts name instead: ts.matos.cc only holds the
#   records generated from Tailscale.
# - atticPublicKey: the server's `magnanix` cache signing key, as printed by
#   `attic cache info magnanix` on it. Each server's cache has its own key.
#   null until the cache is created: clients then leave that cache out.
# - pushTokenName: the push token's key in the pushing host's secrets file
#   (hosts/<host>.yaml in amatos/secrets), one per server (each atticd signs
#   its own tokens).
# - publicHostKey: /etc/ssh/ssh_host_ed25519_key.pub, base64-encoded
#   (`printf %s "ssh-ed25519 AAAA..." | base64`), pinned for remote builds.
#   The same key, as age (`ssh-to-age`), is the host's `host_<name>` in
#   .sops.yaml in amatos/secrets.
let
  inherit (import ./_variables.nix) lanDomain tailnetDomain;

  lan = name: "${name}.${lanDomain}";
  ts = name: "${name}.${tailnetDomain}";

  server =
    attrs:
    attrs
    // {
      lanHost = lan attrs.name;
      tailscaleHost = ts attrs.name;
    };
in
[
  (server {
    name = "muninn";
    lanAddress = "10.0.4.129";
    relayLanName = lan "smtp";
    atticPublicKey = "magnanix:CqwRoN5bzF5FNtDByVxLzNm/O8lpZ+++pVopZr80TLY=";
    pushTokenName = "attic_push_token";
    # ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDnw8CzTXukohE1iQu3LBAJlpAxJWGCLfOpRcWWK8Frg
    publicHostKey = "c3NoLWVkMjU1MTkgQUFBQUMzTnphQzFsWkRJMU5URTVBQUFBSURudzhDelRYdWtvaEUxaVF1M0xCQUpscEF4SldHQ0xmT3BSY1dXSzhGcmc=";
  })
  (server {
    name = "huginn";
    lanAddress = "10.0.6.156";
    relayLanName = lan "smtp2";
    atticPublicKey = "magnanix:Y4YNtfmN9j5kaGzS7zUAlz7/Lcc6CyG+hG6r4kOqUBY=";
    pushTokenName = "attic_push_token_huginn";
    # ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIVt8q5fskMCL2kTFvL6ugi0Bcp4hC94rLfJj3+wyhPu
    publicHostKey = "c3NoLWVkMjU1MTkgQUFBQUMzTnphQzFsWkRJMU5URTVBQUFBSUlWdDhxNWZza01DTDJrVEZ2TDZ1Z2kwQmNwNGhDOTRyTGZKajMrd3loUHU=";
  })
]
