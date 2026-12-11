# Aspects:   den.aspects.jujutsu          (included by alberth.dev)
#            den.aspects.jujutsu.signing  (opt-in, per user per host)
# Platforms: home-manager
# Purpose:   Jujutsu (`jj`), a Git-compatible version control system.
#            user.name and user.email come from the user's meta (fullName,
#            email).
#
# Notes:
# - Plain `jj` shows the log oldest-first (ui.default-command), and the log
#   shows each commit's signature status.
# - Signing is a separate aspect, like git.signing, because the GPG key (on a
#   YubiKey) isn't usable on every machine. Include it from a host's
#   `provides.<user>.includes` where it is.
# - Hosts with Kaleidoscope use it as jj's diff and merge tool; that config
#   lives in den.aspects.macos.kaleidoscope.
{ den, ... }:
{
  den.aspects.jujutsu = {
    homeManager =
      { config, ... }:
      let
        # Identity comes from the user aspect's meta (see modules/users/*), when set.
        meta = (den.aspects.${config.home.username} or { }).meta or { };
      in
      {
        programs.jujutsu = {
          enable = true;
          settings = {
            user =
              (if meta ? fullName then { name = meta.fullName; } else { })
              // (if meta ? email then { inherit (meta) email; } else { });

            ui = {
              default-command = [
                "log"
                "--reversed"
              ];
              show-cryptographic-signatures = true;
            };
          };
        };
      };

    # Signs the user's own commits with their GPG key (meta.gpgKey). Include it only
    # where that key is usable, e.g. from a host's `provides.<user>.includes`.
    signing.homeManager =
      { config, ... }:
      let
        meta = (den.aspects.${config.home.username} or { }).meta or { };
      in
      {
        programs.jujutsu.settings.signing = {
          behavior = "own"; # sign commits you author, not ones rewritten from others
          backend = "gpg";
          key = meta.gpgKey;
        };
      };
  };
}
