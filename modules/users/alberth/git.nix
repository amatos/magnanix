# User:      alberth (den.aspects.alberth.git)
# Platforms: home-manager
# Purpose:   alberth talks to GitHub over SSH only. git rewrites every GitHub
#            HTTPS URL to SSH (url.<base>.insteadOf), and gh's HTTPS credential
#            helper is turned off.
#
# Notes:
# - insteadOf only matches the start of a URL, so `https://amatos@github.com/`
#   (the form magnanix's own checkout uses) needs its own entry.
# - Fetches need an SSH key too, public repos included: the sops key file from
#   alberth.github where it's deployed; otherwise the local 1Password agent, or,
#   in an SSH login to a host in ssh.nix's `ownHosts`, the forwarded agent (on
#   NixOS hosts with 1Password too; see den.aspects._1password).
# - Turning off gitCredentialHelper only removes git's credential.helper
#   entries. gh still uses its own token for `gh pr`, `gh api` and the rest.
# - Nix's `github:` flake inputs are fetched as tarballs through GitHub's API,
#   not with git, so they are unaffected.
{
  den.aspects.alberth.git = {
    homeManager =
      { lib, ... }:
      {
        programs.git.settings.url = {
          "git@github.com:".insteadOf = [
            "https://github.com/"
            "https://amatos@github.com/"
            "git://github.com/"
          ];
          "git@gist.github.com:".insteadOf = "https://gist.github.com/";
        };

        # Set by den.aspects.github on hosts with gh; a no-op elsewhere.
        programs.gh.gitCredentialHelper.enable = lib.mkForce false;
      };
  };
}
