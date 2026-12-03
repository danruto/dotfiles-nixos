{ lib, stdenvNoCC, fetchurl }:
let
  version = "0.1.23";
  targets = {
    x86_64-linux = {
      name = "linux-x86_64";
      sha256 = "c2779a183d8dae5183e08a3492b7fcb24e95d5da26386428365a884a9c02066d";
    };
    aarch64-linux = {
      name = "linux-aarch64";
      sha256 = "7ea2d4a3ed1d5b8b93331f72666aabf6e219dc73c1791a84ab4ff4a6ef93483d";
    };
    x86_64-darwin = {
      name = "macos-x86_64";
      sha256 = "e0fb56a1ed6209bfff082ad78344e2b5847fbe3122db55df355d5bbb4c2a8e33";
    };
    aarch64-darwin = {
      name = "macos-aarch64";
      sha256 = "42627cb9328d181b80aaa82f64e4f404fd7df12f9f8c723269d7208d5ea76d09";
    };
  };
  target = targets.${stdenvNoCC.hostPlatform.system}
    or (throw "herdr-core: no prebuilt binary for ${stdenvNoCC.hostPlatform.system}");
in
stdenvNoCC.mkDerivation {
  pname = "herdr-core";
  inherit version;

  src = fetchurl {
    url = "https://releases.herdr.dev/core/${version}/herdr-core-${target.name}.tar.gz";
    inherit (target) sha256;
  };

  sourceRoot = ".";
  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    install -Dm755 herdr-core $out/bin/herdr-core
    ln -s herdr-core $out/bin/hc
  '';

  meta = {
    description = "Terminals for coding agents that stay alive after you leave";
    homepage = "https://github.com/herdrdev/herdr-core";
    license = lib.licenses.asl20;
    platforms = builtins.attrNames targets;
    mainProgram = "hc";
  };
}
