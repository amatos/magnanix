# Aspects:   den.aspects.attic.client (included by base, so every host)
#            den.aspects.attic.server (opt-in)
#            den.aspects.attic.push   (opt-in)
# Platforms: client: nixos, darwin, home-manager
#            server: nixos
#            push:   nixos, darwin
# Purpose:   This flake's Attic binary caches (`magnanix`), one on each home
#            server (modules/den/_home-servers.nix): muninn's, then huginn's.
#            Each is reached as <server>.home.matos.cc on the LAN or
#            <server>.ts.matos.cc over Tailscale.
#            - client: adds the caches as substituters and installs `attic`.
#            - server: runs atticd on port 8080.
#            - push:   runs one `attic watch-store` per server as root, pushing
#                      every new store path the host builds or downloads to
#                      every cache, and links its client config to
#                      /etc/attic-push for `sudo attic push` by hand.
#
# Notes:
# - Cache priorities are 41 (muninn) and 42 (huginn), after cache.nixos.org
#   (40), so the caches only serve what cache.nixos.org lacks (unfree packages
#   and this flake's own builds), and huginn's only what muninn's can't.
# - The caches are independent: each has its own signing key, token secret and
#   storage. huginn's only holds what was pushed after it was set up. A cache
#   whose server has no `atticPublicKey` yet is left out of the substituters.
# - connect-timeout = 5: a host that can't reach the cache loses a few seconds
#   instead of curl's default 300 s per substitution.
# - Each server's watcher only starts once amatos/secrets has the host's token
#   for it (`hosts/<host>/<pushTokenName>`); until then the build prints a
#   warning and everything else still switches.
# - Creating the cache and tokens is done by hand: see
#   documentation/binary-cache.md.
{ inputs, ... }:
let
  servers = import ../den/_home-servers.nix;
  port = 8080;

  # The cache (`attic cache create magnanix`) on every server.
  cacheName = "magnanix";

  # The name a host reaches `server` by: its LAN name, or its Tailscale name
  # once the `tailscale` aspect sets `local.attic.via`.
  hostFor = via: server: if via == "tailscale" then server.tailscaleHost else server.lanHost;

  # Nix settings for a host that reaches the servers `via` the LAN or Tailscale.
  # Nix trusts substituters from the system config, so no `trusted-substituters`
  # is needed. The priority in the URL overrides the one the cache advertises,
  # so the order doesn't depend on `attic cache configure` on each server.
  substituterSettings =
    via:
    let
      withKeys = builtins.filter (s: s.atticPublicKey != null) servers;
      indexed = builtins.genList (i: {
        server = builtins.elemAt withKeys i;
        priority = 41 + i;
      }) (builtins.length withKeys);
    in
    {
      extra-substituters = map (
        e: "http://${hostFor via e.server}:${toString port}/${cacheName}?priority=${toString e.priority}"
      ) indexed;
      extra-trusted-public-keys = map (s: s.atticPublicKey) withKeys;
      # Nix's default (0) leaves curl's 300 s, so a host away from the caches
      # would stall on every substitution. Applies to every substituter, not
      # just Attic.
      connect-timeout = 5;
    };

  # The nix-secrets secrets holding a host's push token for `server`, and
  # atticd's environment on the server `hostName`.
  tokenSecret = hostName: server: "hosts/${hostName}/${server.pushTokenName}";
  serverEnvSecret = hostName: "hosts/${hostName}/atticd_env";

  # Where a pushing host also links the watchers' client config, as an
  # XDG_CONFIG_HOME at a fixed path, so `sudo attic push` can use it by hand
  # (update-all-magnanix pushes the builds it makes for tenabrae this way).
  pushConfigHome = "attic-push";

  # What the push watchers on a host need, for both their systemd and launchd
  # forms: one per server the host has a token for.
  pushWatchers =
    {
      config,
      lib,
      pkgs,
    }:
    let
      hostName = config.networking.hostName;
      # nix-secrets fails evaluation when an enabled secret has no file in the
      # storage, so a server's watcher only exists once its token is there.
      # Until then every build warns instead, and the rest of the host still
      # builds and switches.
      hasToken = server: builtins.pathExists "${inputs.secrets}/${tokenSecret hostName server}.enc";
      withToken = builtins.filter hasToken servers;
      secretPath = server: config.security.nix-secrets.secrets.${tokenSecret hostName server}.path;

      # The client config, used as the watchers' XDG_CONFIG_HOME, with every
      # server the host has a token for. It reads each token from the secret's
      # file, so nothing has to run `attic login` or put the token on a command
      # line. watch-store never writes the config back, so a read-only store
      # path works.
      configHome = pkgs.writeTextFile {
        name = "attic-watch-store-config";
        destination = "/attic/config.toml";
        text = ''
          default-server = "${(builtins.head withToken).name}"
        ''
        + lib.concatMapStrings (server: ''

          [servers.${server.name}]
          endpoint = "http://${hostFor config.local.attic.via server}:${toString port}/"
          token-file = "${secretPath server}"
        '') withToken;
      };
    in
    {
      inherit configHome;
      enable = withToken != [ ];
      secrets = map (tokenSecret hostName) withToken;
      warnings = map (
        server:
        "attic.push: no `${tokenSecret hostName server}` in amatos/secrets, so this host doesn't push to ${server.name}'s Attic cache. See \"Pushing to the cache\" in documentation/binary-cache.md."
      ) (builtins.filter (s: !hasToken s) servers);

      # One watcher per server: { name = "attic-watch-store-muninn"; server; command; }.
      watchers = map (server: {
        inherit server;
        name = "attic-watch-store-${server.name}";
        command = "${lib.getExe' pkgs.attic-client "attic"} watch-store ${server.name}:${cacheName}";
      }) withToken;

      # /etc/${pushConfigHome}/attic/config.toml, for pushing by hand as root.
      etc."${pushConfigHome}/attic/config.toml".source = "${configHome}/attic/config.toml";
    };
in
{
  # Client side, on every host (through `base`): substitute from the caches, at
  # priorities 41 and up, after cache.nixos.org's 40, so they supply what
  # cache.nixos.org lacks (unfree packages, this flake's own builds).
  # The servers are reached by their LAN names by default; the `tailscale`
  # aspect switches them to their Tailscale names, the same way it switches the
  # mail relays.
  den.aspects.attic.client = {
    homeManager =
      { pkgs, ... }:
      {
        # `attic` CLI for pushing to the cache. Available to every user via `base`
        # (included in all hosts). Login state (`~/.config/attic/config.toml`) lives
        # in the user's home, not system-wide.
        home.packages = [ pkgs.attic-client ];
      };

    os =
      { lib, ... }:
      {
        options.local.attic.via = lib.mkOption {
          type = lib.types.enum [
            "lan"
            "tailscale"
          ];
          default = "lan";
          description = "How this host reaches the Attic servers: by their .home.matos.cc or .ts.matos.cc names (each server's allowed hosts).";
        };
      };

    darwin =
      { config, ... }:
      {
        determinateNix.customSettings = substituterSettings config.local.attic.via;
      };

    nixos =
      { config, ... }:
      {
        nix.settings = substituterSettings config.local.attic.via;
      };
  };

  # Attic binary cache server (NixOS). Serves the flake's build outputs, unfree
  # ones included, to the machines on the LAN and the tailnet.
  den.aspects.attic.server = {
    nixos =
      { config, pkgs, ... }:
      {
        services.atticd = {
          enable = true;

          # ATTIC_SERVER_TOKEN_RS256_SECRET_BASE64, the key atticd signs its access
          # tokens with. Replacing it invalidates every token issued so far.
          environmentFile =
            config.security.nix-secrets.secrets.${serverEnvSecret config.networking.hostName}.path;

          settings = {
            listen = "[::]:${toString port}";

            # atticd rejects any request whose Host header isn't one of these, before
            # doing anything else. With no fixed `api-endpoint`, it then builds the
            # URLs it returns from that Host header, so each client is answered under
            # the name it used. A fixed endpoint would send `attic push` from a
            # Tailscale client to the LAN name.
            allowed-hosts = map (host: "${host}:${toString port}") [
              "${config.networking.hostName}.home.matos.cc"
              "${config.networking.hostName}.ts.matos.cc"
            ];

            # Delete objects that were neither pushed nor downloaded in this long.
            # A cache can override it with `attic cache configure --retention-period`.
            garbage-collection.default-retention-period = "3 months";
          };
        };

        # systemd reads the environment file as root before starting atticd's
        # dynamic user, so the default root-only mode works. Don't set
        # owner/group: atticd uses DynamicUser, so there's no `atticd` user for
        # activation to look up, and it fails.
        security.nix-secrets.secrets.${serverEnvSecret config.networking.hostName}.enable = true;
        systemd.services.atticd.restartTriggers = [
          (config.local.nix-secrets.restartTrigger (serverEnvSecret config.networking.hostName))
        ];

        # On SIGTERM atticd waits for open downloads to finish, so with a client
        # mid-substitution it would sit out systemd's default 90 s and be killed
        # anyway, keeping the cache down that much longer during a deploy.
        systemd.services.atticd.serviceConfig.TimeoutStopSec = "10s";

        networking.firewall.allowedTCPPorts = [ port ];
      };
  };

  # Push every new store path this host builds to every cache, with one
  # `attic watch-store` per server. Paths cache.nixos.org already signs are
  # skipped (each cache's upstream filter). They run as root, which can read the
  # root-only token secrets, and reach the servers `via` the LAN or Tailscale
  # like the client. If a server is unreachable (server down, the host away
  # without Tailscale), its watcher exits and is restarted until it gets
  # through; the others carry on.
  den.aspects.attic.push = {
    nixos =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        push = pushWatchers { inherit config lib pkgs; };
      in
      {
        config = lib.mkMerge [
          { inherit (push) warnings; }

          (lib.mkIf push.enable {
            security.nix-secrets.secrets = lib.genAttrs push.secrets (_: {
              enable = true;
            });
            environment.etc = push.etc;

            systemd.services = lib.listToAttrs (
              map (
                w:
                lib.nameValuePair w.name {
                  description = "Push new Nix store paths to ${w.server.name}'s Attic cache";
                  wantedBy = [ "multi-user.target" ];
                  wants = [ "network-online.target" ];
                  # On a server, wait for its own atticd too.
                  after = [
                    "network-online.target"
                  ]
                  ++ lib.optional config.services.atticd.enable "atticd.service";
                  environment.XDG_CONFIG_HOME = "${push.configHome}";
                  restartTriggers = map config.local.nix-secrets.restartTrigger push.secrets;
                  # Keep retrying however long the server is away.
                  startLimitIntervalSec = 0;
                  serviceConfig = {
                    ExecStart = w.command;
                    Restart = "always";
                    # Back off from 10 s to 10 min over successive failures.
                    RestartSec = "10s";
                    RestartSteps = 10;
                    RestartMaxDelaySec = "10min";
                  };
                }
              ) push.watchers
            );
          })
        ];
      };

    darwin =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        push = pushWatchers { inherit config lib pkgs; };
        logFile = w: "/var/log/${w.name}.log";
      in
      {
        config = lib.mkMerge [
          { inherit (push) warnings; }

          (lib.mkIf push.enable {
            security.nix-secrets.secrets = lib.genAttrs push.secrets (_: {
              enable = true;
            });

            # Daemons rather than user agents: they run without anyone logged
            # in, and as root they can read the secrets.
            launchd.daemons = lib.listToAttrs (
              map (
                w:
                lib.nameValuePair w.name {
                  # `command` waits for /nix/store to mount, which ProgramArguments wouldn't.
                  inherit (w) command;
                  serviceConfig = {
                    EnvironmentVariables.XDG_CONFIG_HOME = "${push.configHome}";
                    RunAtLoad = true;
                    KeepAlive = true;
                    # launchd has no backoff; wait a minute between restarts.
                    ThrottleInterval = 60;
                    StandardOutPath = logFile w;
                    StandardErrorPath = logFile w;
                  };
                }
              ) push.watchers
            );

            # Each log gets a line per pushed path; keep five 1 MB files, compressed.
            environment.etc = push.etc // {
              "newsyslog.d/attic-watch-store.conf".text = ''
                # logfilename                    mode count size(KB) when flags
              ''
              + lib.concatMapStrings (w: ''
                ${logFile w}   644  5     1024     *    J
              '') push.watchers;
            };
          })
        ];
      };
  };
}
