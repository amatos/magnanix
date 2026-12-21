# User:      alberth (den.aspects.alberth.github)
# Platforms: home-manager
# Purpose:   alberth's GitHub credentials from sops: a token for gh (GH_TOKEN)
#            and an RSA 4096 SSH key on disk for git, so neither needs
#            `gh auth login` or a forwarded agent.
#
# Notes:
# - Included by alberth.dev, so only hosts with gh get them. Each host also
#   needs alberth's age key (~/.config/sops-nix/key.txt) and a place in
#   users/alberth.yaml's rule in amatos/secrets' .sops.yaml.
# - Both secrets live in users/alberth.yaml: `github_token` (a classic PAT with
#   gh's default scopes: repo, read:org, gist, workflow) and `github_ssh_key`
#   (an OpenSSH private key without a passphrase). See documentation/git.md.
# - GH_TOKEN goes in hm-session-vars.sh (home.sessionVariablesExtra), which
#   zsh, bash, fish and nushell all load once per login. A rotated token takes
#   effect in the next login shell.
# - gh reads GH_TOKEN before its own config, so `gh auth login` isn't needed
#   and refuses to run while it's set.
# - The key goes in a `Match host github.com` block that turns the agent off
#   (IdentityAgent none), so ssh uses the file and never 1Password or a
#   forwarded agent. ssh always offers an agent's keys before key files, so
#   turning the agent off is the only way to put the file first.
# - The block is an Include listed before 1Password's bookmarks file: ssh keeps
#   the first IdentityAgent it reads, and Home Manager writes every Include
#   above its Host blocks. Listing the file there also puts it ahead of the
#   bookmarks' IdentityFile lines, which have no private key without the agent.
# - It only matches while the key file is readable (`exec test -r`), so a host
#   whose secret isn't decrypted falls back to the agent.
{
  den.aspects.alberth.github.homeManager =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      tokenPath = lib.escapeShellArg config.sops.secrets.github_token.path;
      keyPath = config.sops.secrets.github_ssh_key.path;
    in
    {
      sops.secrets = {
        github_token = { };
        github_ssh_key = { };
      };

      home.sessionVariablesExtra = ''
        if [ -r ${tokenPath} ]; then
          export GH_TOKEN="$(cat ${tokenPath})"
        fi
      '';

      programs.ssh.includes = lib.mkBefore [
        "${pkgs.writeText "ssh-github-local-key" ''
          Match host github.com exec "test -r ${lib.escapeShellArg keyPath}"
            IdentityAgent none
            IdentityFile "${keyPath}"
        ''}"
      ];
    };
}
