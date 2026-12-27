# Aspect:    den.aspects.cli.admin (included by base)
# Platforms: nixos, darwin
# Purpose:   Everyday tools that are also needed in a root shell (htop, jq,
#            ripgrep), installed system-wide so every account has them, root
#            included.
#
# Notes:
# - The per-user CLI tools are in den.aspects.cli.utils, and dig and nslookup
#   in den.aspects.cli.dnstools.
{
  den.aspects.cli.admin = {
    os = { pkgs, ... }: {
      environment.systemPackages = with pkgs; [
        htop # the classic interactive process viewer
        jq # JSON processor (used by the shell functions)
        ripgrep # rg — recursive grep that respects .gitignore
      ];
    };
  };
}
