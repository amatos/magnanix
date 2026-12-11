# Aspect:    den.aspects.cli.eza (included by base)
# Platforms: home-manager
# Purpose:   File colours for eza and everything that reads LS_COLORS (eza,
#            zsh completion and fzf-tab, fd, GNU ls, Nushell's ls): Dracula PRO
#            for users with magnanix.draculaPro and a checkout, the free
#            Dracula otherwise.
#
# Notes:
# - eza itself (and the ls/ll/la/lt aliases) comes from den.aspects.cli.utils.
# - Two generated files: eza's theme (~/.config/eza/theme.yml), which colours
#   permissions, sizes, users, git status and dates, and LS_COLORS
#   (~/.local/share/ls_colors), which colours file names. eza applies
#   LS_COLORS on top of its theme, so both must agree.
# - Dracula PRO is licensed, so its colours never enter this repo or the Nix
#   store. Activation reads them from the checkout's design/palette.md (as
#   Tower's themes do) and writes both files. Without the checkout it writes
#   free Dracula.
# - LS_COLORS comes from vivid's Dracula theme with the PRO colours swapped
#   in, so file names follow Dracula's dircolors (directories purple). eza's
#   theme keeps the old dotfiles' mapping for the rest.
# - Every shell loads LS_COLORS from the file at startup. zsh does it in
#   .zshenv, before oh-my-zsh, which otherwise sets a basic default.
# - eza looks in ~/Library/Application Support/eza on macOS, so
#   EZA_CONFIG_DIR points it at ~/.config/eza on every platform.
# - Dark only: neither can switch with the terminal's background, and Ghostty
#   always uses a dark Dracula theme.
{
  den.aspects.cli.eza = {
    homeManager =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        draculaPro = config.magnanix.draculaPro;
        palette = "${draculaPro.dir}/design/palette.md";
        ezaDir = "${config.xdg.configHome}/eza";
        lsColorsFile = "${config.xdg.dataHome}/ls_colors";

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

        # eza's theme with a role name for each colour; `fill` turns roles
        # into "#RRGGBB" values.
        template = c: rec {
          fg = role: { foreground = "#${c.${role}}"; };
          theme = {
            colourful = true;
            filekinds = {
              normal = fg "Foreground";
              directory = fg "Cyan";
              symlink = fg "Purple";
              pipe = fg "Comment";
              block_device = fg "Red";
              char_device = fg "Red";
              socket = fg "Selection";
              special = fg "Pink";
              executable = fg "Green";
              mount_point = fg "Orange";
            };
            perms = {
              user_read = fg "Foreground";
              user_write = fg "Orange";
              user_execute_file = fg "Green";
              user_execute_other = fg "Green";
              group_read = fg "Foreground";
              group_write = fg "Orange";
              group_execute = fg "Green";
              other_read = fg "Foreground";
              other_write = fg "Orange";
              other_execute = fg "Green";
              special_user_file = fg "Pink";
              special_other = fg "Comment";
              attribute = fg "Foreground";
            };
            size = {
              major = fg "Yellow";
              minor = fg "Purple";
              number_byte = fg "Foreground";
              number_kilo = fg "Foreground";
              number_mega = fg "Cyan";
              number_giga = fg "Pink";
              number_huge = fg "Pink";
              unit_byte = fg "Foreground";
              unit_kilo = fg "Cyan";
              unit_mega = fg "Pink";
              unit_giga = fg "Pink";
              unit_huge = fg "Orange";
            };
            users = {
              user_you = fg "Foreground";
              user_root = fg "Red";
              user_other = fg "Pink";
              group_yours = fg "Foreground";
              group_other = fg "Comment";
              group_root = fg "Red";
            };
            links = {
              normal = fg "Purple";
              multi_link_file = fg "Orange";
            };
            git = {
              new = fg "Green";
              modified = fg "Orange";
              deleted = fg "Red";
              renamed = fg "Cyan";
              typechange = fg "Pink";
              ignored = fg "Comment";
              conflicted = fg "Red";
            };
            git_repo = {
              branch_main = fg "Foreground";
              branch_other = fg "Pink";
              git_clean = fg "Green";
              git_dirty = fg "Red";
            };
            security_context = {
              colon = fg "Comment";
              user = fg "Foreground";
              role = fg "Pink";
              typ = fg "Comment";
              range = fg "Pink";
            };
            file_type = {
              image = fg "Orange";
              video = fg "Red";
              music = fg "Green";
              lossless = fg "Green";
              crypto = fg "Comment";
              document = fg "Foreground";
              compressed = fg "Pink";
              temp = fg "Red";
              compiled = fg "Cyan";
              build = fg "Comment";
              source = fg "Cyan";
            };
            punctuation = fg "Comment";
            date = fg "Orange";
            inode = fg "Foreground";
            blocks = fg "Foreground";
            header = fg "Foreground";
            octal = fg "Green";
            flags = fg "Pink";
            symlink_path = fg "Purple";
            control_char = fg "Cyan";
            broken_symlink = fg "Red";
            broken_path_overlay = fg "Comment";
          };
        };

        freeTheme = pkgs.writeText "eza-theme-dracula.json" (builtins.toJSON (template dracula).theme);
        # Each colour is "#<Role>"; activation swaps in the PRO hex value.
        proTemplate = pkgs.writeText "eza-theme-dracula-pro.json" (
          builtins.toJSON (template (lib.mapAttrs (role: _: role) dracula)).theme
        );

        # vivid's Dracula theme, the base for LS_COLORS. Its colour names map
        # onto the palette roles in `vividRoles`.
        vividDracula = pkgs.runCommandLocal "vivid-dracula.yml" { } ''
          cp ${pkgs.vivid.src}/themes/dracula.yml "$out"
        '';
        vividRoles = {
          black = "Background";
          currentline = "Selection";
          white = "Foreground";
          green = "Green";
          purple = "Purple";
          red = "Red";
          yellow = "Yellow";
          cyan = "Cyan";
          pink = "Pink";
          orange = "Orange";
        };

        # Writes the eza theme ($2) and LS_COLORS ($3) from the palette ($1),
        # or from free Dracula when $1 is empty, missing or incomplete.
        writeColors = pkgs.writeShellScript "file-colors" ''
          set -euo pipefail
          export PATH=${
            lib.makeBinPath [
              pkgs.coreutils
              pkgs.gawk
              pkgs.jq
              pkgs.vivid
              pkgs.yq-go
            ]
          }
          palette="$1"
          ezaOut="$2"
          lsOut="$3"

          # Write $2 to file $1 only when it changed.
          update() {
            mkdir -p "$(dirname "$1")"
            if [[ "$(cat "$1" 2>/dev/null)" != "$2" ]]; then
              printf '%s\n' "$2" > "$1"
            fi
          }

          ezaTheme=""
          lsColors=""
          if [[ -f "$palette" ]]; then
            # palette.md holds one table per variant: | Role | `#HEX` | ...
            # The flagship is "Base Dracula PRO" plus "Dracula PRO".
            colors="$(awk -F'|' '
              /^# Color Palette - Terminal/ { exit }
              /^## / { section = substr($0, 4); next }
              (section == "Base Dracula PRO" || section == "Dracula PRO") && $3 ~ /`#[0-9A-Fa-f]{6}`/ {
                role = $2; gsub(/ /, "", role)
                hex = $3; gsub(/[ `#]/, "", hex)
                print role "\t" toupper(hex)
              }' "$palette" \
              | jq -Rn 'reduce (inputs | split("\t")) as [$r, $h] ({}; .[$r] = $h)')"
            if ezaTheme="$(jq -e --argjson c "$colors" '
                  walk(if type == "string" and startswith("#")
                       then "#" + ($c[.[1:]] // error("missing color " + .[1:]))
                       else . end)' ${proTemplate})" \
              && vividColors="$(jq -e --argjson c "$colors" \
                  'map_values($c[.] // error("missing color " + .) | ascii_downcase)' \
                  <<<${lib.escapeShellArg (builtins.toJSON vividRoles)})" \
              && lsColors="$(C="$vividColors" yq '.colors *= env(C)' ${vividDracula} \
                  | vivid generate /dev/stdin)"; then
              :
            else
              echo "file colours: $palette lacks some Dracula PRO colours; using Dracula." >&2
              ezaTheme=""
              lsColors=""
            fi
          fi
          [[ -n "$ezaTheme" ]] || ezaTheme="$(cat ${freeTheme})"
          [[ -n "$lsColors" ]] || lsColors="$(vivid generate dracula)"

          update "$ezaOut" "$ezaTheme"
          update "$lsOut" "$lsColors"
        '';
      in
      {
        home.sessionVariables.EZA_CONFIG_DIR = ezaDir;

        # After the PRO checkout may have been cloned.
        home.activation.fileColors = lib.hm.dag.entryAfter [ "writeBoundary" "draculaProClone" ] ''
          if [[ -v DRY_RUN ]]; then
            echo ${lib.escapeShellArg "Would write ${ezaDir}/theme.yml and ${lsColorsFile}"}
          else
            run ${writeColors} ${
              lib.escapeShellArgs [
                (if draculaPro.enable then palette else "")
                "${ezaDir}/theme.yml"
                lsColorsFile
              ]
            }
          fi
        '';

        # LS_COLORS from the generated file, in every shell. zsh reads it in
        # .zshenv, before oh-my-zsh, which only sets its own default when
        # LS_COLORS is empty.
        programs = {
          zsh.envExtra = ''
            [[ -r ${lsColorsFile} ]] && export LS_COLORS="$(<${lsColorsFile})"
          '';
          bash.bashrcExtra = ''
            [[ -r ${lsColorsFile} ]] && export LS_COLORS="$(<${lsColorsFile})"
          '';
          fish.shellInit = ''
            test -r ${lsColorsFile}; and set -gx LS_COLORS (cat ${lsColorsFile})
          '';
          nushell.extraEnv = ''
            if (${builtins.toJSON lsColorsFile} | path exists) {
              $env.LS_COLORS = (open --raw ${builtins.toJSON lsColorsFile} | str trim)
            }
          '';
        };
      };
  };
}
