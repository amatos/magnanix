# Aspects:   den.aspects.ghostty           (the terminal)
#            den.aspects.ghostty.terminfo  (included by base)
# Platforms: ghostty: home-manager; terminfo: nixos, darwin
# Purpose:   Ghostty terminal and its config. `terminfo` installs Ghostty's
#            terminfo system-wide, so every host can serve SSH sessions coming
#            from Ghostty even if it doesn't run Ghostty itself.
#
# Notes (changes from Ghostty's defaults):
# - Theme: built-in Dracula. Users with magnanix.draculaPro get Dracula PRO's
#   colors layered on through an optional include (`?` prefix), so a missing
#   checkout falls back to Dracula instead of an error.
# - Font: Ioskeley Mono Term Nerd Font (ioskeley-mono.term-nf, from
#   den.aspects.fonts), size 14 (default 13). Ghostty falls back to its
#   built-in font if it isn't installed.
# - copy-on-select = "clipboard": selections also go to the system clipboard,
#   so Cmd-V and other apps can paste them.
# - middle-click-action = "clipboard-paste": middle-click pastes the system
#   clipboard (the default, the selection clipboard, does nothing on macOS).
# - New windows start in the home directory instead of the previous window's
#   working directory; new tabs and splits still inherit it.
# - Shell integration adds sudo (keep terminfo under sudo), ssh-terminfo
#   (install terminfo on remote hosts) and ssh-env (fall back to
#   TERM=xterm-256color where that's impossible).
# - macOS uses `ghostty-bin` (the upstream app bundle); `ghostty` doesn't
#   build there.
# - On macOS the config goes to Ghostty's preferred path,
#   ~/Library/Application Support/com.mitchellh.ghostty/config.ghostty (the
#   file Cmd+, opens), instead of ~/.config/ghostty/config. Themes stay in
#   ~/.config/ghostty/themes, the only user directory Ghostty searches for
#   theme names.
{
  den.aspects.ghostty = {
    # Lets hosts that don't run Ghostty still serve SSH sessions coming from it.
    terminfo = {
      nixos = { pkgs, ... }: {
        environment.systemPackages = [ pkgs.ghostty.terminfo ];
      };

      darwin = { pkgs, ... }: {
        environment.systemPackages = [ pkgs.ghostty-bin.terminfo ];
      };
    };

    homeManager =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        # Users who own Dracula PRO opt in with `magnanix.draculaPro` (see
        # modules/den/dracula-pro.nix); everyone else gets Ghostty's built-in Dracula.
        # The flagship `pro` variant is included over Dracula (see `config-file`
        # below), and each PRO variant is symlinked into ~/.config/ghostty/themes
        # as `dracula-pro-<variant>` (`pro` as plain `dracula-pro`).
        draculaPro = config.magnanix.draculaPro;
        draculaProThemes = "${draculaPro.dir}/themes/ghostty";
        draculaProVariants = [
          "pro"
          "alucard"
          "blade"
          "buffy"
          "lincoln"
          "morbius"
          "nosferatu"
          "van-helsing"
        ];
        themeName = variant: if variant == "pro" then "dracula-pro" else "dracula-pro-${variant}";

        # On macOS Ghostty loads ~/.config/ghostty/config and then this file, and
        # Cmd+, opens this one whenever it exists, so the config lives here.
        isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
        appSupportConfig = "Library/Application Support/com.mitchellh.ghostty/config.ghostty";
      in
      {
        programs.ghostty = {
          enable = true;
          # The `ghostty` package doesn't build on macOS; `ghostty-bin` is the upstream app bundle.
          package = if pkgs.stdenv.hostPlatform.isDarwin then pkgs.ghostty-bin else pkgs.ghostty;

          # Written to ~/.config/ghostty/config (on macOS, to `appSupportConfig`
          # instead) and checked with `ghostty +validate-config` whenever it changes.
          settings = {
            # Ghostty's built-in Dracula, always available.
            theme = "Dracula";

            # Dracula PRO's colors on top, when the checkout exists. The leading `?`
            # makes the include optional: before the checkout is cloned (a fresh
            # host, where activation can't reach GitHub) Ghostty silently keeps
            # Dracula instead of failing on a missing theme. Included files load
            # after this config, and their colors override the theme's.
            config-file = lib.mkIf draculaPro.enable "?${draculaProThemes}/pro";

            # ioskeley-mono.term-nf, installed by den.aspects.fonts.
            font-family = "IoskeleyMonoTerm Nerd Font Mono";
            # Ghostty's default is 13.
            font-size = 14;

            # Ghostty's default (`true`) copies selections only to its own selection
            # clipboard, which macOS lacks a system equivalent of; `clipboard` also
            # copies to the system clipboard, so Cmd+V and other apps can paste it.
            copy-on-select = "clipboard";

            # Ghostty's default (`primary-paste`) pastes the selection clipboard,
            # which does nothing on macOS; `clipboard-paste` pastes the system
            # clipboard, so middle-click pastes what copy-on-select copied.
            middle-click-action = "clipboard-paste";

            # New windows start in the home directory; Ghostty's default (`true`)
            # starts them in the previously focused window's working directory.
            # New tabs and splits keep inheriting it
            # (`tab-/split-inherit-working-directory`, both `true` by default).
            window-inherit-working-directory = false;
            # Where a terminal starts when it doesn't inherit a directory. The
            # default is `home` only when Ghostty is launched from the Dock,
            # Finder or a desktop launcher, and otherwise the directory it was
            # launched from (`inherit`); `home` makes new windows start there
            # however Ghostty was started.
            working-directory = "home";

            # Added to Ghostty's defaults (listed features are toggled, the rest
            # keep their defaults). `sudo` keeps Ghostty's terminfo under sudo;
            # `ssh-terminfo` installs it on remote hosts on first connect, for
            # machines outside magnanix that lack the `terminfo` part above;
            # `ssh-env` falls back to TERM=xterm-256color where that's impossible.
            shell-integration-features = "sudo,ssh-env,ssh-terminfo";
          };
        };

        # On macOS, write the generated config to Ghostty's preferred path instead
        # of the XDG one Home Manager uses (see `appSupportConfig` above).
        home.file.${appSupportConfig} = lib.mkIf isDarwin {
          inherit (config.xdg.configFile."ghostty/config") source;
          # Ghostty creates a comments-only template here the first time Cmd+,
          # finds no config, which would otherwise block activation.
          force = true;
          onChange = "${lib.getExe config.programs.ghostty.package} +validate-config --config-file=${lib.escapeShellArg "${config.home.homeDirectory}/${appSupportConfig}"}";
        };

        # Lets modules/den/dracula-pro.nix clone the checkout on this host.
        magnanix.draculaPro.usedBy = lib.mkIf draculaPro.enable [ "ghostty" ];

        # The PRO variants as named themes, to try one by hand (for example
        # `theme = dracula-pro-blade`). Nothing in the generated config names them,
        # so these links dangling before the checkout exists is harmless.
        xdg.configFile = lib.mkMerge [
          (lib.mkIf draculaPro.enable (
            lib.listToAttrs (
              map (
                variant:
                lib.nameValuePair "ghostty/themes/${themeName variant}" {
                  source = config.lib.file.mkOutOfStoreSymlink "${draculaProThemes}/${variant}";
                }
              ) draculaProVariants
            )
          ))

          # The config is written to `appSupportConfig` on macOS instead.
          { "ghostty/config".enable = !isDarwin; }
        ];
      };
  };
}
