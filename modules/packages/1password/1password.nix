# Aspect:    den.aspects._1password
# Platforms: nixos, darwin, home-manager
# Purpose:   The 1Password app and `op` CLI, with `op` shell completions and
#            1Password's SSH agent for ssh.
#
# Notes:
# - macOS: installed as Homebrew casks, not from nixpkgs. The app must live in
#   /Applications for browser integration and its code-signature checks.
# - NixOS: programs._1password(-gui), with the user as polkit policy owner so
#   CLI integration and system authentication (unlock with system password) work.
# - Completions call `op` by full path on macOS (/opt/homebrew/bin/op), so they
#   load even in shells where Homebrew isn't on PATH. On NixOS `op` is the
#   programs._1password wrapper in /run/wrappers/bin, which is always on PATH.
# - SSH: sets IdentityAgent to 1Password's agent socket and includes
#   ~/.ssh/1Password/config. This only takes effect for users who enable
#   programs.ssh themselves; enable the agent in 1Password > Settings > Developer.
# - NixOS: SSH logins with a forwarded agent use that agent instead, so
#   unattended deploys (update-all-magnanix) work while the local 1Password is
#   locked. Desktop sessions and SSH logins without forwarding still use 1Password.
{ den, ... }: {
  den.aspects._1password = {
    includes = [
      (den.batteries.unfree [
        "1password"
        "1password-cli"
        "1password-gui"
      ])

      # Parametric include: `user` is only available in user context, and the
      # NixOS config has no `home.username`.
      (
        { user, ... }:
        {
          nixos.programs = {
            _1password.enable = true;
            _1password-gui = {
              enable = true;
              # Certain features, including CLI integration and system authentication support,
              # require enabling PolKit integration on some desktop environments (e.g. Plasma).
              polkitPolicyOwners = [ user.userName ];
            };
          };
        }
      )
    ];

    homeManager =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        home = config.home.homeDirectory;

        # Where the 1Password app serves its SSH agent (Settings > Developer >
        # Use the SSH agent). The macOS path has a space, so it is quoted for ssh_config.
        agentSocket =
          if pkgs.stdenv.hostPlatform.isDarwin then
            "\"${home}/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock\""
          else
            "${home}/.1password/agent.sock";

        # The `op` CLI: the 1password-cli cask's link on macOS, the NixOS wrapper
        # (on PATH) elsewhere.
        op = if pkgs.stdenv.hostPlatform.isDarwin then "/opt/homebrew/bin/op" else "op";
      in
      {
        programs = {
          bash.initExtra = ''
            source <(${op} completion bash)
          '';

          fish.interactiveShellInit = ''
            ${op} completion fish | source
          '';

          zsh.initContent = ''
            eval "$(${op} completion zsh)"
            compdef _op op
          '';

          # Route SSH through the 1Password agent, on hosts that include this aspect.
          # This doesn't enable programs.ssh; it only takes effect for users whose
          # own config does (alberth's ssh aspect). The include is 1Password's SSH
          # bookmarks file; ssh skips it while it doesn't exist.
          ssh = {
            includes = [ "${home}/.ssh/1Password/config" ];
            settings = {
              "*".IdentityAgent = agentSocket;
            }
            # NixOS: in an SSH login that carries a forwarded agent (update-all-magnanix
            # from magnus), use that agent. The local 1Password stays locked when
            # nobody is logged into the desktop, so `git pull` in deploy-magnanix
            # would fail. ssh takes the first IdentityAgent it sees, so this block
            # must come before "*".
            // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
              forwarded-agent = lib.hm.dag.entryBefore [ "*" ] {
                header = ''Match exec "test -n \"$SSH_CONNECTION\" -a -S \"$SSH_AUTH_SOCK\""'';
                IdentityAgent = "SSH_AUTH_SOCK";
              };
            };
          };
        };
      };

    # On macOS, 1Password and its CLI come from Homebrew casks. The GUI must live
    # in /Applications for browser integration and its code-signature checks.
    darwin.homebrew.casks = [
      "1password"
      "1password-cli"
    ];
  };
}
