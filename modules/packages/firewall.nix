# Aspect:    den.aspects.macos.firewall (included by base)
# Platforms: darwin (the darwin class is ignored on NixOS hosts)
# Purpose:   Turns on the macOS application firewall (System Settings >
#            Network > Firewall) in stealth mode, so incoming connections
#            reach only apps that are allowed to accept them.
#
# Notes:
# - Adapted from jpe-nix/nix-darwin (modules/darwin/application-firewall.nix).
# - Signed software is allowed in automatically: Apple's own (sshd for Remote
#   Login, Screen Sharing) and downloaded apps with a valid Developer ID. A
#   listener that isn't signed that way (most Nix-built servers) is blocked,
#   or macOS asks the first time it listens; allow it under Firewall > Options.
# - Stealth mode: no answer to pings or to probes of closed ports.
# - Little Snitch (macos.littleSnitch) handles outgoing connections; this is the
#   incoming side.
# - To turn the firewall off on one host, move this include from base to the
#   hosts that keep it. Leaving it out stops nix-darwin from touching the
#   firewall, so also turn it off in System Settings; setting `enable = false`
#   alone isn't enough while the other options are set, because each of
#   socketfilterfw's setters turns the firewall back on.
{
  den.aspects.macos.firewall = {
    darwin.networking.applicationFirewall = {
      enable = true;
      enableStealthMode = true;
      allowSigned = true;
      allowSignedApp = true;
      blockAllIncoming = false;
    };
  };
}
