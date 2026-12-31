# User:      alberth (den.aspects.alberth.ssh, den.aspects.alberth.sshYubikey)
# Platforms: home-manager
# Purpose:   alberth's SSH client config (~/.ssh/config), starting from an empty
#            config (enableDefaultConfig = false) with keepalives and ML-KEM
#            key exchange first for every host, agent forwarding to magnanix's own hosts, and github.com,
#            tartvm and unifi (short name and FQDN) entries.
#
# Notes:
# - The 1Password SSH agent (IdentityAgent) is added by den.aspects._1password,
#   so it's only set on hosts that run 1Password.
# - GitHub's host keys are pinned system-wide (programs.ssh.knownHosts), so a
#   non-interactive `git pull` (deploy-magnanix) never has to ask to trust them.
# - Agent forwarding is limited to the hosts in `ownHosts` (short, LAN and
#   Tailscale names), so `git push` works from them while other servers never
#   get to use the agent's keys. unifi is left out on purpose.
# - sshYubikey (included by alberth.commonDesktop) adds the FIDO2 key held by the
#   YubiKey that stays plugged into each desktop, for `ownHosts` only. ssh tries
#   it after the agent's keys. ~/.ssh/id_ed25519_sk only points at the key in the
#   YubiKey, so it's made by hand on each desktop; see documentation/ssh.md.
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
    # GitHub's host keys, as published at https://api.github.com/meta
    # (`ssh_keys`), in the system-wide known_hosts. alberth's git reaches GitHub
    # over SSH only, and deploy-magnanix runs `git pull` in a non-interactive
    # `ssh <host> deploy-magnanix`, where ssh can't ask to trust an unknown key
    # and fails with "Host key verification failed".
    os.programs.ssh.knownHosts =
      builtins.mapAttrs
        (_: publicKey: {
          hostNames = [ "github.com" ];
          inherit publicKey;
        })
        {
          github-ed25519 = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl";
          github-ecdsa = "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBEmKSENjQEezOmxkZMy7opKgwFB9nkt5YRrYMjNuG5N87uRgg6CLrbo5wAdT/y6v0mKV0U2w0WZ2YB/++Tpockg=";
          github-rsa = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQCj7ndNxQowgcQnjshcLrqPEiiphnt+VTTvDP6mHBL9j1aNUkY4Ue1gvwnGLVlOhGeYrnZaMgRK6+PKCUXaDbC7qtbW8gIkhL7aGCsOr/C56SJMy/BCZfxd1nWzAOxSDPgVsmerOBYfNqltV9/hWCqBywINIR+5dIg6JTJ72pcEpEjcYgXkE2YEFXV1JHnsKgbLWNlhScqb2UmyRkQyytRLtL+38TGxkxCflmO+5Z8CSSNY7GidjMIZ7Q4zMjA2n1nGrlTDkzwDCsw+wqFPGQA179cnfGWOWRVruj16z6XyvxvjJwbz0wQZ75XK5tKSb7FNyeIEs4TT4jk+S4dhPeAUC5y+bDYirYgM4GC7uEnztnZyaVWQ7B381AK4Qdrwt51ZqExKbQpTUNn+EjqoTwvqNj4kqx5QUCI0ThS/YkOxJCXmPUWZbhjpCg56i+2aB6CmK2JGhn57K5mj0MNdBXA4/WnwH6XoPWJzK5Nyu2zB3nAZp+S5hpQs+p1vN1/wsjk=";
        };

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
          "tartvm tartvm.${lanDomain}" = {
            HostName = "tartvm.${lanDomain}";
            User = "ephemeral";
          };
          "unifi unifi.${lanDomain}" = {
            HostName = "unifi.${lanDomain}";
            User = "root";
          };
        };
      };
    };
  };

  den.aspects.alberth.sshYubikey.homeManager =
    { lib, pkgs, ... }:
    {
      programs.ssh = {
        # Apple's ssh has no built-in FIDO2 support.
        package = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin pkgs.openssh;
        settings.${hostPatterns}.IdentityFile = "~/.ssh/id_ed25519_sk";
      };
    };
}
