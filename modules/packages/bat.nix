# Aspect:    den.aspects.cli.bat (included by base)
# Platforms: home-manager
# Purpose:   bat's config: colours that follow the terminal's light/dark
#            background, italics, and .conf files highlighted as INI.
#
# Notes:
# - Theme: Dracula PRO (dark) and Dracula PRO Alucard (light) for users with
#   magnanix.draculaPro and a checkout; otherwise bat's built-in Dracula
#   (dark) and GitHub (light), since there is no free light Dracula.
# - The PRO themes are licensed, so they never enter the Nix store: activation
#   links them from the checkout into ~/.config/bat/themes, where Home
#   Manager's batCache step (`bat cache --build`) picks them up.
# - bat warns on every run when a theme it's told to use doesn't exist, and
#   headless hosts never clone the checkout. So ~/.config/bat/config is written
#   by activation, naming the PRO themes only when the checkout is there,
#   rather than by Home Manager (programs.bat.config).
# - --theme=auto:always asks the terminal for its background even when
#   output is piped (fzf-tab previews). With no terminal at all, bat falls
#   back to its own default theme.
# - bat stays the pager (PAGER, MANPAGER) and `cat`; see den.aspects.alberth
#   and den.aspects.cli.utils.
{
  den.aspects.cli.bat = {
    homeManager =
      {
        config,
        lib,
        ...
      }:
      let
        draculaPro = config.magnanix.draculaPro;
        proThemes = "${draculaPro.dir}/themes/sublime";
        batDir = "${config.xdg.configHome}/bat";

        # bat names a custom theme after its file, minus .tmTheme.
        proLinks = {
          "dracula-pro" = "${proThemes}/dracula-pro.tmTheme";
          "dracula-pro-alucard" = "${proThemes}/dracula-pro-alucard.tmTheme";
        };

        mkConfig = dark: light: ''
          # Written by Home Manager activation (modules/packages/bat.nix).
          --theme=auto:always
          --theme-dark=${dark}
          --theme-light=${light}
          --italic-text=always
          --map-syntax=*.conf:INI
        '';
      in
      {
        programs.bat.enable = true;

        # After the PRO checkout may have been cloned (draculaProClone) and
        # before Home Manager rebuilds bat's theme cache (batCache).
        home.activation.batConfig =
          lib.hm.dag.entryBetween [ "batCache" ] [ "linkGeneration" "draculaProClone" ]
            ''
              batDir=${lib.escapeShellArg batDir}
              run mkdir -p "$batDir/themes"
              if ${lib.boolToString draculaPro.enable} \
                ${
                  lib.concatMapStrings (src: "&& [[ -r ${lib.escapeShellArg src} ]] ") (lib.attrValues proLinks)
                }; then
                ${lib.concatStrings (
                  lib.mapAttrsToList (name: src: ''
                    run ln -sfn ${lib.escapeShellArg src} "$batDir/themes/${name}.tmTheme"
                  '') proLinks
                )}
                batConfig=${lib.escapeShellArg (mkConfig "dracula-pro" "dracula-pro-alucard")}
              else
                run rm -f ${
                  lib.concatMapStringsSep " " (name: ''"$batDir/themes/${name}.tmTheme"'') (lib.attrNames proLinks)
                }
                batConfig=${lib.escapeShellArg (mkConfig "Dracula" "GitHub")}
              fi
              if ! cmp -s <(printf '%s' "$batConfig") "$batDir/config"; then
                if [[ -v DRY_RUN ]]; then
                  echo "Would write $batDir/config"
                else
                  printf '%s' "$batConfig" > "$batDir/config"
                fi
              fi
            '';
      };
  };
}
