# Aspect:    den.aspects.cli.lspci (included by base)
# Platforms: nixos, darwin
# Purpose:   `lspci` for listing PCI devices on every host: pciutils on NixOS,
#            and on macOS an alias to `system_profiler SPPCIDataType`.
#
# Notes:
# - nixpkgs' pciutils builds for macOS but can't read the PCI bus there: it
#   needs root plus the debug=0x144 boot arg, which on Apple Silicon means
#   lowering security in recovery. system_profiler lists the PCIe and
#   Thunderbolt devices instead, though without lspci's flags or output format.
# - The macOS alias is system-wide (environment.shellAliases), like the
#   clipboard aliases in shell-aliases.nix; Nushell doesn't get it.
{
  den.aspects.cli.lspci = {
    nixos =
      { pkgs, ... }:
      {
        environment.systemPackages = [ pkgs.pciutils ];
      };

    darwin = {
      environment.shellAliases.lspci = "system_profiler SPPCIDataType";
    };
  };
}
