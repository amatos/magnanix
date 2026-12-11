# Aspect:    den.aspects.cli.btop (included by base)
# Platforms: home-manager
# Purpose:   btop, the full-screen resource monitor, with a Dracula theme:
#            Dracula PRO for users with magnanix.draculaPro and a checkout, the
#            free Dracula otherwise.
#
# Notes:
# - The theme maps Dracula's colour roles onto btop's fields, following
#   btop's own dracula.theme. Its gradients use extra shades of each colour
#   that aren't in the palette; here a gradient runs between palette colours
#   or stays on one.
# - Dracula PRO is licensed, so its colours never enter this repo or the Nix
#   store. Activation reads them through magnanix.draculaPro.flagshipColors
#   and writes ~/.config/btop/themes/dracula-magnanix.theme. Without the
#   checkout it writes free Dracula under the same name, so btop.conf can
#   always name it.
# - save_config_on_exit is off: btop.conf is a read-only link into the Nix
#   store, so btop can't save its settings there.
{
  den.aspects.cli.btop = {
    homeManager =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        draculaPro = config.magnanix.draculaPro;
        themeName = "dracula-magnanix";
        themeFile = "${config.xdg.configHome}/btop/themes/${themeName}.theme";

        # Free Dracula, by the role names Dracula PRO's palette.md uses.
        dracula = {
          Background = "282A36";
          Selection = "44475A";
          Foreground = "F8F8F2";
          Comment = "6272A4";
          Cyan = "8BE9FD";
          Green = "50FA7B";
          Orange = "FFB86C";
          Pink = "FF79C6";
          Purple = "BD93F9";
          Red = "FF5555";
          Yellow = "F1FA8C";
        };

        # btop field -> palette role.
        roles = {
          main_bg = "Background";
          main_fg = "Foreground";
          title = "Foreground";
          hi_fg = "Comment";
          selected_bg = "Pink";
          selected_fg = "Foreground";
          inactive_fg = "Selection";
          graph_text = "Foreground";
          meter_bg = "Selection";
          proc_misc = "Purple";
          cpu_box = "Purple";
          mem_box = "Green";
          net_box = "Red";
          proc_box = "Cyan";
          div_line = "Selection";
          temp_start = "Purple";
          temp_mid = "Pink";
          temp_end = "Red";
          cpu_start = "Purple";
          cpu_mid = "Cyan";
          cpu_end = "Green";
          free_start = "Pink";
          free_mid = "Pink";
          free_end = "Pink";
          cached_start = "Cyan";
          cached_mid = "Cyan";
          cached_end = "Cyan";
          available_start = "Orange";
          available_mid = "Orange";
          available_end = "Orange";
          used_start = "Green";
          used_mid = "Green";
          used_end = "Green";
          download_start = "Purple";
          download_mid = "Green";
          download_end = "Cyan";
          upload_start = "Purple";
          upload_mid = "Pink";
          upload_end = "Pink";
          process_start = "Green";
          process_mid = "Cyan";
          process_end = "Comment";
        };

        # Writes the theme ($2) from Dracula PRO's colours (printed by $1,
        # magnanix.draculaPro.flagshipColors), or from free Dracula when $1 is
        # empty or fails, or the palette is incomplete.
        writeTheme = pkgs.writeShellScript "btop-theme" ''
          set -euo pipefail
          export PATH=${
            lib.makeBinPath [
              pkgs.coreutils
              pkgs.jq
            ]
          }
          proColors="$1"
          out="$2"

          # btop's theme format: theme[field]="#RRGGBB", one per line.
          render='to_entries | sort_by(.key) | map("theme[\(.key)]=\"#\(.value)\"") | .[]'
          roles=${lib.escapeShellArg (builtins.toJSON roles)}

          theme=""
          if [[ -n "$proColors" ]] && colors="$("$proColors")"; then
            if ! theme="$(jq -er --argjson c "$colors" \
                "map_values(\$c[.] // error(\"missing color \" + .)) | $render" <<<"$roles")"; then
              echo "btop: Dracula PRO's palette lacks some colours; using Dracula." >&2
              theme=""
            fi
          fi
          if [[ -z "$theme" ]]; then
            theme="$(jq -r --argjson c ${lib.escapeShellArg (builtins.toJSON dracula)} \
              "map_values(\$c[.]) | $render" <<<"$roles")"
          fi

          mkdir -p "$(dirname "$out")"
          # Rewrite only on change.
          if [[ "$(cat "$out" 2>/dev/null)" != "$theme" ]]; then
            printf '%s\n' "$theme" > "$out"
          fi
        '';
      in
      {
        programs.btop = {
          enable = true;
          settings = {
            color_theme = themeName;
            save_config_on_exit = false;
          };
        };

        # After the PRO checkout may have been cloned.
        home.activation.btopTheme = lib.hm.dag.entryAfter [ "writeBoundary" "draculaProClone" ] ''
          if [[ -v DRY_RUN ]]; then
            echo ${lib.escapeShellArg "Would write ${themeFile}"}
          else
            run ${writeTheme} ${
              lib.escapeShellArgs [
                (if draculaPro.enable then "${draculaPro.flagshipColors}" else "")
                themeFile
              ]
            }
          fi
        '';
      };
  };
}
