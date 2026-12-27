# Host:      huginn (den.aspects.huginn)
# Platform:  x86_64-linux (NixOS), physical machine
# Purpose:   Headless home server, the secondary to muninn: a second Attic
#            binary cache, a second SMTP smart relay to Fastmail, a second NTP
#            server and a second remote builder. Clients try muninn first and
#            fall back to huginn (modules/den/_home-servers.nix). See
#            documentation/huginn.md.
#
# Notes:
# - Formerly mjolnir: same machine, disk and SSH host key, renamed in place.
# - Tracks the stable NixOS release (`channel = "stable"`; see
#   modules/den/channels.nix).
# - Disk: GPT, 1 GiB ESP, ext4 root via disko (_disk-config.nix).
# - The relay's ports (25, 465) and NTP (UDP 123) are opened only on the LAN
#   NIC and tailscale0.
# - Requests certificates for huginn.home.matos.cc and huginn.ts.matos.cc; the
#   relay serves huginn.home's.
# - Its Attic cache is separate from muninn's (own signing key and tokens);
#   every pushing host pushes to both.
# - Secrets: hosts/huginn.yaml in amatos/secrets; the host key is `host_huginn`
#   in its .sops.yaml.
{ den, ... }:
let
  hostName = "huginn";
  certbotOwners = (import ../../den/_variables.nix).primaryEmail;
  lanInterface = "enp0s31f6";
in
{
  den = {
    # Den sets nixpkgs.hostPlatform from this key; it matches the x86_64-linux in
    # facter.json.
    hosts.x86_64-linux.huginn = {
      inherit hostName;
      # Server: tracks the stable release (modules/den/channels.nix)
      channel = "stable";
    };

    aspects.huginn = {
      includes = [
        den.aspects.certbot
        den.aspects.disko
        den.aspects.nix-access-tokens
        den.aspects.tailscale
        den.aspects.unattendedBoot

        # Headless server: SSH (keys only) is the way in. It also creates
        # /etc/ssh/ssh_host_ed25519_key, the key sops-nix decrypts system secrets with.
        den.aspects.openssh

        # Second binary cache, and push what huginn builds to both
        den.aspects.attic.server
        den.aspects.attic.push

        # Second SMTP smart relay to Fastmail
        den.aspects.mail.relay

        # Second NTP server for the LAN and the tailnet
        den.aspects.ntp.server

        # magnus's last-resort Linux builder, after fortuna and muninn
        den.aspects.remote-build.server
      ];

      nixos = {
        # The leading `_` keeps import-tree from loading these as flake modules.
        imports = [
          ./_disk-config.nix
        ];

        hardware.facter.reportPath = ./facter.json;
        system.stateVersion = "26.05";

        local = {
          mail.relay.interfaces = [
            lanInterface
            "tailscale0"
          ];

          ntp.server.interfaces = [
            lanInterface
            "tailscale0"
          ];

          certbot = {
            email = certbotOwners;
          };
        };
      };
    };

    # alberth is the primary user on huginn (system.primaryUser on macOS, wheel on NixOS).
    aspects.huginn.provides.alberth.includes = [ den.batteries.primary-user ];
  };
}
