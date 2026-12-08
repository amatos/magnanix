# Package:   Firelink (download manager; not in nixpkgs or homebrew-cask)
# Platforms: aarch64-darwin (.app.tar.gz), x86_64-linux (AppImage); used by
#            den.aspects.macos.firelink
#
# To update when Firelink releases a new version:
#   1. Find the latest version at https://github.com/nimbold/Firelink/releases
#   2. Run: nix store prefetch-file --hash-type sha256 https://github.com/nimbold/Firelink/releases/download/vX.Y.Z/Firelink_X.Y.Z_macOS-ARM64.app.tar.gz
#      and:  nix store prefetch-file --hash-type sha256 https://github.com/nimbold/Firelink/releases/download/vX.Y.Z/Firelink-X.Y.Z-x86_64.AppImage
#      (both hashes should match the release's SHA256SUMS file)
#   3. Replace `version` and both hashes below with the new values.
#   4. Switch to install the new version.
{
  lib,
  stdenvNoCC,
  fetchurl,
  appimageTools,
}:

let
  pname = "firelink";
  version = "1.6.0";
  baseUrl = "https://github.com/nimbold/Firelink/releases/download/v${version}";

  meta = {
    description = "Download manager with segmented, multi-mirror, BitTorrent and media downloads";
    homepage = "https://github.com/nimbold/Firelink";
    platforms = [
      "aarch64-darwin"
      "x86_64-linux"
    ];
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "firelink";
  };

  darwin = stdenvNoCC.mkDerivation {
    inherit pname version meta;

    src = fetchurl {
      url = "${baseUrl}/Firelink_${version}_macOS-ARM64.app.tar.gz";
      hash = "sha256-9XzSf1FeHQTKc9nh519qBGvKab1AYsQ3Mzmpd3w4iDg=";
    };

    sourceRoot = "Firelink.app";

    # Disable fixup to prevent shebang patching from breaking the code signature.
    dontFixup = true;

    installPhase = ''
      runHook preInstall
      mkdir -p "$out/Applications/Firelink.app"
      cp -R . "$out/Applications/Firelink.app"
      runHook postInstall
    '';
  };

  linux = appimageTools.wrapType2 {
    inherit pname version meta;

    src = fetchurl {
      url = "${baseUrl}/Firelink-${version}-x86_64.AppImage";
      hash = "sha256-aT+XrKRs9DSn9FxhDDQM5yzniF4UyWZLi35k/bWT8y8=";
    };
  };
in
if stdenvNoCC.hostPlatform.isDarwin then darwin else linux
