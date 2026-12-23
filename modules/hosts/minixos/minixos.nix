# Hosts:     minixos-x86_64 and minixos-aarch64 (plain nixosSystem, NOT Den hosts)
# Platform:  x86_64-linux / aarch64-linux (NixOS)
# Purpose:   The smallest NixOS that nixos-anywhere can install on an existing
#            Linux machine over SSH, leaving it ready for a full magnanix host
#            configuration (`nixos-rebuild --target-host`). See
#            documentation/minixos.md.
#
# Notes:
# - Tracks the stable release like the servers it usually becomes: built with
#   nixpkgs-nixos-stable directly, since `channel` (modules/den/channels.nix) is a Den
#   host option and this isn't a Den host.
# - Deliberately outside Den, so it skips `base` (shells, Neovim, rex-server,
#   Attic, mail, ...): the closure stays small for the kexec installer.
# - Disk via disko, matching what the real host should declare later: GPT,
#   1 GiB ESP at /boot (systemd-boot, UEFI only), btrfs with the subvolumes
#   /, /home, /nix and /swap (4 GiB swapfile). The disk defaults to /dev/sda;
#   change `disk` below for an install (prefer /dev/disk/by-id/...). disko wipes it.
# - Hardware comes from facter.json next to this file, written by
#   `nixos-anywhere --generate-hardware-config nixos-facter`. Without it, the
#   generic all-hardware profile is used. It describes ONE machine: move it to
#   the real host's directory afterwards, don't commit it here.
# - Logins: alberth (wheel, passwordless sudo) and root, both by alberth's SSH
#   keys only. The magnanix openssh aspect turns root login off at the first
#   full switch.
{
  config,
  inputs,
  lib,
  ...
}:
let
  hostName = "minixos";

  # The disk disko partitions and formats. Everything on it is destroyed.
  disk = "/dev/sda";

  facterReport = ./facter.json;

  # Same keys as alberth's magnanix account (meta in modules/users/alberth/alberth.nix)
  inherit (config.den.aspects.alberth.meta) authorizedKeys;

  btrfsOptions = [
    "compress=zstd"
    "noatime"
  ];

  minixos =
    {
      lib,
      modulesPath,
      pkgs,
      ...
    }:
    {
      imports = [
        inputs.disko.nixosModules.disko
      ]
      # No facter report yet (plain `nix build`, CI): cover common hardware.
      ++ lib.optional (!builtins.pathExists facterReport) (modulesPath + "/profiles/all-hardware.nix");

      hardware.facter.reportPath = lib.mkIf (builtins.pathExists facterReport) facterReport;

      networking.hostName = hostName;
      # DHCP on every interface; the full host config can tighten this.
      networking.useDHCP = lib.mkDefault true;

      boot.loader = {
        systemd-boot.enable = true;
        efi.canTouchEfiVariables = true;
      };

      disko.devices.disk.main = {
        type = "disk";
        device = lib.mkDefault disk;
        content = {
          type = "gpt";
          partitions = {
            ESP = {
              size = "1G";
              type = "EF00";
              content = {
                type = "filesystem";
                format = "vfat";
                mountpoint = "/boot";
                mountOptions = [ "umask=0077" ];
              };
            };
            root = {
              size = "100%";
              content = {
                type = "btrfs";
                extraArgs = [ "-f" ];
                subvolumes = {
                  "/root" = {
                    mountpoint = "/";
                    mountOptions = btrfsOptions;
                  };
                  "/home" = {
                    mountpoint = "/home";
                    mountOptions = btrfsOptions;
                  };
                  "/nix" = {
                    mountpoint = "/nix";
                    mountOptions = btrfsOptions;
                  };
                  "/swap" = {
                    mountpoint = "/.swapvol";
                    swap.swapfile.size = "4G";
                  };
                };
              };
            };
          };
        };
      };

      services.openssh = {
        enable = true;
        settings = {
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
          PermitRootLogin = "prohibit-password";
        };
      };

      # Accounts only from here, as on magnanix hosts; keys are the only way in.
      users = {
        mutableUsers = false;
        users.root.openssh.authorizedKeys.keys = authorizedKeys;
        users.alberth = {
          isNormalUser = true;
          extraGroups = [ "wheel" ];
          openssh.authorizedKeys.keys = authorizedKeys;
        };
      };
      # No password exists to type, so sudo can't ask for one.
      security.sudo.wheelNeedsPassword = false;

      # Ready for the full magnanix deploy: flakes, and wheel may receive
      # unsigned closures from `nixos-rebuild --target-host`.
      nix.settings = {
        experimental-features = [
          "nix-command"
          "flakes"
        ];
        trusted-users = [
          "root"
          "@wheel"
        ];
      };

      environment.systemPackages = [ pkgs.git ];

      system.stateVersion = "26.05";
    };

  mkMinixos =
    system:
    inputs.nixpkgs-nixos-stable.lib.nixosSystem {
      modules = [
        minixos
        { nixpkgs.hostPlatform = system; }
      ];
    };
in
{
  flake.nixosConfigurations = lib.genAttrs' [ "x86_64-linux" "aarch64-linux" ] (
    system: lib.nameValuePair "${hostName}-${lib.head (lib.splitString "-" system)}" (mkMinixos system)
  );
}
