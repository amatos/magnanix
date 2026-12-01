# Aspect:    den.aspects.determinate (added to every host via den.default.includes)
# Platforms: nixos, darwin
# Purpose:   Hands the Nix installation to Determinate Nix and writes the
#            settings every host shares to /etc/nix/nix.custom.conf.
#
# Notes:
# - On macOS Determinate owns Nix, so nix-darwin's nix.* options are switched
#   off: never use nix.gc, nix.optimise or nix.settings in a darwin block. Use
#   determinateNix.customSettings and
#   determinateNix.determinateNixd.garbageCollector.strategy instead.
# - Put a setting in `sharedSettings` if every host should have it, or straight
#   in the darwin/nixos block if only one platform should.
{ den, inputs, ... }:
let
  versions = import ./_versions.nix;

  # Determinate Nix settings shared by every host. nix-darwin takes them as
  # `determinateNix.customSettings`; NixOS takes them as `nix.settings`.
  sharedSettings = {
    # Enables parallel evaluation (remove this setting or set the value to 1 to disable)
    eval-cores = 0;
    extra-experimental-features = [
      "build-time-fetch-tree" # Enables build-time flake inputs
    ];
  };
in
{
  # Determinate Nix: the upstream module, plus this flake's own settings.
  den.aspects.determinate = {
    darwin =
      { lib, ... }:
      {
        imports = [ inputs.determinate.darwinModules.default ];

        determinateNix = {
          # Enable Determinate to handle the Nix configuration (nix-darwin's own Nix
          # management is switched off). This is the module's default, but being
          # explicit keeps it that way if the default ever changes.
          enable = true;

          # Custom Determinate Nix settings, written to /etc/nix/nix.custom.conf
          customSettings = sharedSettings;
        };

        # Restart Determinate Nixd when /etc/determinate/config.json changes. The
        # upstream module only rewrites the file; nixd reads it, and regenerates
        # /etc/nix/nix.conf from it, only when it starts. Without this, turning the
        # Native Linux Builder off (remote-build.nix) left `external-builders` in
        # nix.conf until nixd restarted, so preferLocalBuild Linux derivations kept
        # going to the disabled builder and failed.
        #
        # mkAfter: run after Home Manager's activation, which still needs the daemon.
        # The restart interrupts builds running through the daemon at that moment
        # (update-all-magnanix builds tenabrae on magnus while magnus switches), but
        # it only happens when config.json changes. The first activation with this
        # only records the current config.
        system.activationScripts.postActivation.text = lib.mkAfter ''
          determinate_config="$(readlink -f /etc/determinate/config.json || true)"
          determinate_stamp=/var/db/magnanix/determinate-config
          if [ -n "$determinate_config" ]; then
            if [ -f "$determinate_stamp" ] && [ "$(cat "$determinate_stamp")" != "$determinate_config" ]; then
              echo "restarting Determinate Nixd (/etc/determinate/config.json changed)..." >&2
              launchctl kickstart -k system/systems.determinate.nix-daemon || true
            fi
            mkdir -p "$(dirname "$determinate_stamp")"
            printf '%s\n' "$determinate_config" >"$determinate_stamp"
          fi
        '';
      };

    nixos = {
      imports = [ inputs.determinate.nixosModules.default ];

      # Unlike nix-darwin, the NixOS module has no `customSettings` option. It takes
      # the ordinary `nix.settings` and moves the generated nix.conf to
      # /etc/nix/nix.custom.conf, which Determinate Nixd's own nix.conf includes.
      nix.settings = sharedSettings;
    };
  };

  # Determinate module; the branch or tag is set in ./_versions.nix
  flake-file.inputs.determinate = {
    url = "github:DeterminateSystems/determinate/${versions.determinate}";
    inputs.nixpkgs.follows = "nixpkgs";
    # Keep the nixpkgs that Determinate's own `nix` input pins. Making it follow
    # ours (what auto-follow would do) changed the nixostron closure.
    inputs.nix.inputs.nixpkgs.autoFollow = false;
  };

  den.default.includes = [ den.aspects.determinate ];
}
