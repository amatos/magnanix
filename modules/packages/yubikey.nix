# Aspect:    den.aspects.cli.yubikey (included by base)
# Platforms: nixos, home-manager
# Purpose:   YubiKey Manager (`ykman`), and on NixOS the pcscd smartcard daemon,
#            which gpg (see gpg.nix), OpenSC and ykman talk to the key through.
#
# Notes:
# - NixOS: only members of the `pcsc` group may use the smartcard reader from
#   outside the active desktop session, which is where gpg's scdaemon runs. Add
#   each user who uses a YubiKey to it; see documentation/yubikey.md.
{
  den.aspects.cli.yubikey = {
    nixos = {
      services.pcscd.enable = true;

      users.groups.pcsc = { };

      # pcsc-lite's polkit policy only lets processes in the active local logind
      # session use the reader. gpg-agent and scdaemon often run outside it (Plasma
      # starts apps in systemd user scopes), so pcscd rejects them ("is NOT
      # authorized for action: access_pcsc") and gpg reports "Service is not
      # running". Let the `pcsc` group in from anywhere. Not every user: system
      # service accounts would then reach the card too (see documentation/yubikey.md).
      security.polkit.extraConfig = ''
        polkit.addRule(function(action, subject) {
          if ((action.id == "org.debian.pcsc-lite.access_pcsc" ||
               action.id == "org.debian.pcsc-lite.access_card") &&
              subject.isInGroup("pcsc")) {
            return polkit.Result.YES;
          }
        });
      '';
    };

    homeManager = { pkgs, ... }: {
      home = {
        packages = [
          pkgs.yubikey-manager
        ];
      };
    };
  };
}
