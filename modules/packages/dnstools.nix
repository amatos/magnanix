# Aspect:    den.aspects.cli.dnstools (included by base)
# Platforms: nixos, darwin
# Purpose:   The standard DNS tools, `dig` and `nslookup` (from BIND), installed
#            system-wide so every account has them, root included.
#
# Notes:
# - doggo, a friendlier dig, comes from den.aspects.cli.utils.
{
  den.aspects.cli.dnstools = {
    os = { pkgs, ... }: {
      environment.systemPackages = [ pkgs.dnsutils ];
    };
  };
}
