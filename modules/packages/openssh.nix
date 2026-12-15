# Aspect:    den.aspects.openssh
# Platforms: nixos, darwin
# Purpose:   SSH server, public keys only: no passwords, no keyboard-interactive
#            login, no root login. Users' keys come from
#            users.users.<name>.openssh.authorizedKeys (alberth's come from
#            meta.authorizedKeys).
#
# Notes:
# - NixOS: sshd with port 22 open. It also generates
#   /etc/ssh/ssh_host_ed25519_key, which sops-nix decrypts system secrets with.
# - macOS: Apple's sshd (System Settings > General > Sharing > Remote Login),
#   turned on at activation. Settings go in
#   /etc/ssh/sshd_config.d/100-nix-darwin.conf.
# - macOS: /etc/ssh/sshd_config.d/099-kex.conf puts mlkem768x25519-sha256 first
#   in KexAlgorithms, ahead of Apple's ecdh-sha2-nistp256. NixOS already lists
#   it first by default, and its sshd_config has no sshd_config.d to add to.
# - AllowUsers: only accounts with keys in users.users.<name>.openssh.authorizedKeys
#   may log in, so a system account that gains a shell can't. That includes
#   nix-ssh, the remote-build.server account. An account whose keys are set some
#   other way needs keys there too, or it is locked out.
# - The extra hardening (AllowUsers, LoginGraceTime, X11Forwarding,
#   PermitEmptyPasswords) is adapted from jpe-nix/nix-darwin
#   (modules/darwin/ssh-hardening.nix). Its MaxAuthTries 3 is left out: ssh
#   offers each agent key in turn, and with more than three keys in 1Password
#   the right one may never be tried. Key-only login makes guessing moot anyway.
let
  # Accounts that have SSH keys, other than root (which PermitRootLogin refuses).
  sshUsers =
    lib: users:
    lib.attrNames (
      lib.filterAttrs (
        name: user:
        name != "root"
        && (user.openssh.authorizedKeys.keys != [ ] || user.openssh.authorizedKeys.keyFiles != [ ])
      ) users
    );
in
{
  den.aspects.openssh = {
    # NixOS: sshd, with port 22 opened in the firewall. It also creates
    # /etc/ssh/ssh_host_ed25519_key, the key sops-nix decrypts system secrets with.
    nixos =
      { config, lib, ... }:
      {
        services.openssh = {
          enable = true;
          settings = {
            PasswordAuthentication = false;
            KbdInteractiveAuthentication = false;
            PermitRootLogin = "no";
            PermitEmptyPasswords = false;
            X11Forwarding = false;
            LoginGraceTime = 30;
            # null (no AllowUsers line) on a host where no account has keys
            AllowUsers =
              let
                users = sshUsers lib config.users.users;
              in
              if users == [ ] then null else users;
          };
        };
      };

    # macOS: Apple's own sshd, i.e. System Settings → General → Sharing → Remote
    # Login, turned on with launchctl at activation. The settings land in
    # /etc/ssh/sshd_config.d/100-nix-darwin.conf, which macOS's sshd_config includes.
    darwin =
      { config, lib, ... }:
      {
        services.openssh = {
          enable = true;
          extraConfig =
            let
              users = sshUsers lib config.users.users;
            in
            ''
              PasswordAuthentication no
              KbdInteractiveAuthentication no
              PermitRootLogin no
              PermitEmptyPasswords no
              X11Forwarding no
              LoginGraceTime 30
            ''
            + lib.optionalString (users != [ ]) ''
              AllowUsers ${lib.concatStringsSep " " users}
            '';
        };

        # Apple's 100-macos.conf includes /etc/ssh/crypto.conf, which puts
        # ecdh-sha2-nistp256 first. sshd keeps the first value it reads, so this
        # file must sort before it. The ^ moves ML-KEM to the front and keeps
        # every fallback.
        environment.etc."ssh/sshd_config.d/099-kex.conf".text = ''
          KexAlgorithms ^mlkem768x25519-sha256
        '';
      };
  };
}
