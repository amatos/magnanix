# Aspects:   den.aspects.remote-build.server (opt-in, NixOS hosts that build for others)
#            den.aspects.remote-build.client (opt-in, hosts that send builds out)
# Platforms: server: nixos
#            client: darwin
# Purpose:   Lets magnus build Linux derivations, so a plain
#            `nix build .#nixosConfigurations.<linux host>...` works on the Mac:
#            - x86_64-linux on fortuna (first choice), then muninn, then huginn
#            - aarch64-linux on the same three, under QEMU emulation
#            Determinate's Native Linux Builder on magnus is turned off.
#
# Notes:
# - Transport: magnus's nix-daemon connects over SSH (ssh-ng) as `nix-ssh`, a
#   system user whose only command is `nix-daemon --stdio` (nix.sshServe). It is
#   a trusted Nix user, so it can build, but it has no shell and no other access.
#   Only the key in `clientKeys` may log in as it.
# - Client key: /etc/nix/builder_ed25519 on magnus (root-only, the path the
#   Determinate module uses). Generated off-host and installed by hand; see
#   documentation/remote-builders.md.
# - Builders' host keys are pinned below (publicHostKey), so root on magnus
#   needs no known_hosts entry. They are the same keys the hosts decrypt sops
#   secrets with; re-pin here if one is ever replaced.
# - aarch64-linux on the x86_64 builders runs under QEMU user emulation
#   (binfmt): several times slower than native, so it suits configs whose heavy
#   parts come from a cache (tenabrae), not compiling big packages.
# - Determinate's Native Linux Builder is disabled, not left as a fallback. Its
#   VM reads magnus's case-insensitive /nix/store, where Nix renames Linux
#   files that differ only by case (`sd_bus_error_map.3.gz~nix~case~hack~1`).
#   It also counts as a local builder, so every `preferLocalBuild` derivation
#   (buildEnv, runCommandLocal, writeText, ...) went to it even when fortuna
#   was up. mjolnir's (now huginn's) man-paths was built there with symlinks to the renamed
#   names, and mandb.service failed the switch.
#   With it off, Linux builds fail on magnus when neither builder answers.
# - Builders fetch dependencies from the caches themselves
#   (builders-use-substitutes) rather than through magnus. What they build is
#   pushed to Attic by their own attic.push watcher.
# - An unreachable builder is skipped (fortuna off or in Windows), so muninn
#   takes the build, or huginn when muninn is down too.
let
  inherit (import ../den/_variables.nix) lanDomain;

  homeServers = import ../den/_home-servers.nix;

  # magnus's nix-daemon key (the public half of /etc/nix/builder_ed25519).
  clientKeys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKLYdwZLvOBZLI8qD2s/JGhAjC4mMd5r0MEEtqnaJqvq root@magnus nix builder"
  ];

  # Remote x86_64-linux builders, fastest first. Reached by their LAN names. publicHostKey is the
  # base64 of the host's /etc/ssh/ssh_host_ed25519_key.pub line
  # (`printf %s "ssh-ed25519 AAAA..." | base64`), the form /etc/nix/machines takes;
  # the home servers' are in modules/den/_home-servers.nix.
  builders = [
    {
      hostName = "fortuna.${lanDomain}";
      # ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHFsOjzSAXwa4AZFoumRkmXhY3k4+ni9Mj9rKoJ6brW+
      publicHostKey = "c3NoLWVkMjU1MTkgQUFBQUMzTnphQzFsWkRJMU5URTVBQUFBSUhGc09qelNBWHdhNEFaRm91bVJrbVhoWTNrNCtuaTlNajlyS29KNmJyVys=";
      maxJobs = 8;
      speedFactor = 4;
      supportedFeatures = [
        "benchmark"
        "big-parallel"
        "kvm"
        "nixos-test"
      ];
    }
  ]
  # muninn, then huginn: 4-core machines, slower than fortuna.
  ++ map (server: {
    hostName = server.lanHost;
    inherit (server) publicHostKey;
    maxJobs = 4;
    speedFactor = 1;
    supportedFeatures = [
      "benchmark"
      "big-parallel"
      "kvm"
      "nixos-test"
    ];
  }) homeServers;
in
{
  # A NixOS host that accepts builds from the client key, for its own system
  # and, on x86_64, aarch64-linux through QEMU.
  den.aspects.remote-build.server = {
    nixos =
      { lib, pkgs, ... }:
      {
        nix.sshServe = {
          enable = true;
          protocol = "ssh-ng";
          write = true;
          trusted = true;
          keys = clientKeys;
        };

        # Registers QEMU with binfmt_misc and adds aarch64-linux to Nix's
        # extra-platforms (and the emulator to the build sandbox).
        boot.binfmt.emulatedSystems = lib.optional pkgs.stdenv.hostPlatform.isx86_64 "aarch64-linux";
      };
  };

  # A Mac that sends its Linux builds to the builders above. The Native Linux
  # Builder is disabled explicitly (see Notes).
  den.aspects.remote-build.client = {
    darwin = {
      determinateNix = {
        determinateNixd.builder.state = "disabled";

        distributedBuilds = true;
        buildMachines = map (b: {
          inherit (b)
            hostName
            maxJobs
            publicHostKey
            speedFactor
            supportedFeatures
            ;
          protocol = "ssh-ng";
          sshUser = "nix-ssh";
          sshKey = "/etc/nix/builder_ed25519";
          systems = [
            "x86_64-linux"
            "aarch64-linux"
          ];
        }) builders;
        customSettings.builders-use-substitutes = true;
      };
    };
  };
}
