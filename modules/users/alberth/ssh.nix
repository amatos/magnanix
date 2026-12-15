# User:      alberth (den.aspects.alberth.ssh)
# Platforms: home-manager
# Purpose:   alberth's SSH client config (~/.ssh/config), starting from an empty
#            config (enableDefaultConfig = false) with keepalives and ML-KEM
#            key exchange first for every host, agent forwarding to magnanix's own hosts, and github.com and
#            unifi (short name and FQDN) entries.
#
# Notes:
# - The 1Password SSH agent (IdentityAgent) is added by den.aspects._1password,
#   so it's only set on hosts that run 1Password.
# - Agent forwarding is limited to the hosts in `ownHosts` (short, LAN and
#   Tailscale names), so `git push` works from them while other servers never
#   get to use the agent's keys. unifi is left out on purpose.
let
  inherit (import ../../den/_variables.nix) lanDomain tailnetDomain;

  # magnanix's long-lived hosts (not the minixos install image or the test VMs).
  ownHosts = [
    "fortuna"
    "huginn"
    "magnus"
    "muninn"
    "tenabrae"
  ];
  hostPatterns = builtins.concatStringsSep " " (
    builtins.concatMap (name: [
      name
      "${name}.${lanDomain}"
      "${name}.${tailnetDomain}"
    ]) ownHosts
  );
in
{
  den.aspects.alberth.ssh = {
    # The 1Password agent (IdentityAgent) comes from den.aspects._1password, so it
    # is only set on hosts that run 1Password.
    homeManager = {
      programs.ssh = {
        enable = true;
        enableDefaultConfig = false;
        settings = {
          # Probe idle connections every 2 minutes, so NAT and firewalls don't drop them.
          "*" = {
            ServerAliveInterval = 120;
            # Try post-quantum ML-KEM, then sntrup761, and keep every other fallback.
            # macOS's /etc/ssh/crypto.conf puts ecdh-sha2-nistp256 first, and
            # ~/.ssh/config is read before it, so this line wins.
            KexAlgorithms = "^mlkem768x25519-sha256,sntrup761x25519-sha512";
          };
          ${hostPatterns}.ForwardAgent = true;
          "github.com" = {
            HostName = "github.com";
            User = "git";
          };
          "unifi unifi.${lanDomain}" = {
            HostName = "unifi.${lanDomain}";
            User = "root";
          };
        };
      };
    };
  };
}
