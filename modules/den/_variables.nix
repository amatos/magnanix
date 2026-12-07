# Aspect:    none (plain data, not a module; import-tree skips `_` files)
# Platforms: n/a
# Purpose:   Site-wide values that several hosts and aspects share, so each
#            one is set in a single place.
#
# Notes:
# - Read with `import ../den/_variables.nix` (path relative to the reader).
# - These belong to the setup, not to a user: a user's own identity stays in
#   their `meta` (e.g. modules/users/alberth/alberth.nix), even when the
#   values happen to match today.
# - Input branches live in ./_versions.nix, not here.
{
  # Where system mail goes and who owns its certificates: the sender that
  # Postfix rewrites outgoing mail to, the forward for root/postmaster, the
  # Fastmail account the SMTP relays log in as, and the Let's Encrypt
  # account email of every host that requests certificates.
  primaryEmail = "alberth@matos.cc";

  # DNS suffixes: LAN names are <name>.lanDomain (UniFi client records and
  # CNAMEs), Tailscale names <name>.tailnetDomain (generated from the
  # Tailscale API in dns-matos-cc).
  lanDomain = "home.matos.cc";
  tailnetDomain = "ts.matos.cc";

  # The LAN, trusted by the SMTP relays and NTP servers (alongside the
  # tailnet, whose ranges are Tailscale's own and stay where they're used).
  lanSubnet = "10.0.4.0/22";

  # NixOS hosts' system time zone (modules/packages/tzdata.nix). macOS sets
  # its own in System Settings.
  timeZone = "America/New_York";

  # The YubiKey whose age identity sops uses when it's plugged in (it needs no
  # PIN or touch): `yubikey-identities` in the dev shell
  # (modules/flake/outputs.nix). YUBIKEY_PREFERRED_SERIAL overrides it.
  preferredYubikeySerial = "13125942";
}
