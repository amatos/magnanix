# Package:   Drop Down (menu bar organizer; not in nixpkgs or homebrew-cask)
# Platforms: aarch64-darwin (.dmg); used by den.aspects.macos.dropDown
#
# To update when Drop Down releases a new version:
#   1. Find the latest version and build number (sparkle:shortVersionString and
#      sparkle:version) at https://updates.getdropdown.app/appcast.xml
#   2. Run: nix store prefetch-file --hash-type sha256 https://updates.getdropdown.app/DropDown-X.Y.Z-BUILD.dmg
#   3. Replace `version`, `build` and the hash below with the new values.
#   4. Switch to install the new version.
{
  lib,
  stdenvNoCC,
  fetchurl,
}:

let
  version = "0.9.8";
  build = "12";
in
stdenvNoCC.mkDerivation {
  pname = "drop-down";
  inherit version;

  src = fetchurl {
    url = "https://updates.getdropdown.app/DropDown-${version}-${build}.dmg";
    hash = "sha256-OafcbTudBDwam86l9dhJ7fa3Olnz72xwpelsjb2MWzE=";
  };

  # hdiutil needs to mount a disk image; the Nix sandbox blocks that on Darwin.
  __noChroot = true;

  # Disable fixup to prevent shebang patching from breaking the code signature.
  dontFixup = true;

  unpackPhase = ''
    mnt=$(mktemp -d)
    /usr/bin/hdiutil attach -nobrowse -readonly -mountpoint "$mnt" "$src"
    /usr/bin/ditto "$mnt/Drop Down.app" "Drop Down.app"
    /usr/bin/hdiutil detach "$mnt"
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/Applications"
    /usr/bin/ditto "Drop Down.app" "$out/Applications/Drop Down.app"
    runHook postInstall
  '';

  meta = {
    description = "Menu bar organizer that keeps chosen icons in a panel under one chevron";
    homepage = "https://getdropdown.app";
    platforms = [ "aarch64-darwin" ];
    license = lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
