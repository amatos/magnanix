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
}
