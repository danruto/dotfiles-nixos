{ lib
, stdenv
, fetchurl
, autoPatchelfHook
}:

let
  version = "1.12.0";
  targets = {
    x86_64-linux = {
      name = "x86_64-unknown-linux-gnu";
      sha256 = "40b729dcca96d4fe6e5bc9e1da78c0d86f85cf768816bc71feb053da361e40f8";
    };
    aarch64-linux = {
      name = "aarch64-unknown-linux-gnu";
      sha256 = "a99a2117fc5673523d1ca15338a5e33287134d6ec9d205e5179a0948131c1614";
    };
    aarch64-darwin = {
      name = "aarch64-apple-darwin";
      sha256 = "ef22720363cdaa4d66f8d5421ef60a54a847cbeeb252065448ca92881702823b";
    };
  };
  target = targets.${stdenv.hostPlatform.system}
    or (throw "elio: unsupported system ${stdenv.hostPlatform.system}");
in
stdenv.mkDerivation {
  pname = "elio";
  inherit version;

  src = fetchurl {
    url = "https://github.com/elio-fm/elio/releases/download/v${version}/elio-${version}-${target.name}.tar.gz";
    inherit (target) sha256;
  };

  nativeBuildInputs = lib.optionals stdenv.hostPlatform.isLinux [ autoPatchelfHook ];
  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [ stdenv.cc.cc.lib ];

  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 elio $out/bin/elio
    runHook postInstall
  '';

  meta = {
    description = "Snappy, batteries-included terminal file manager with rich previews, inline images, bulk actions, and trash support";
    homepage = "https://github.com/elio-fm/elio";
    license = lib.licenses.mit;
    mainProgram = "elio";
    platforms = builtins.attrNames targets;
  };
}
