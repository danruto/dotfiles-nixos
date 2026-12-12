{ lib, buildGoModule, fetchurl, makeWrapper, nodejs, ripgrep, fd, python3, go
, agentDir ? null
}:

let
  version = "0.9.5";
  goVersion = "1.27.5";
  goSrcHash = "sha256-cri6xmlmaxpycG8HA7q/iTbzFhg6/UzcR5rbKlmzR3k=";
  upstreamRevision = "f60fd482c6cf5add50499e6d4850b88c6f783629";
  platforms = [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ];
  # PiG pins an exact Go patch release; build it when nixpkgs has not caught up yet.
  toolchain = if go.version == goVersion then go else go.overrideAttrs {
    version = goVersion;
    src = fetchurl {
      url = "https://go.dev/dl/go${goVersion}.src.tar.gz";
      hash = goSrcHash;
    };
  };
in
(buildGoModule.override { go = toolchain; }) {
  pname = "pig";
  inherit version;

  src = fetchurl {
    url = "https://github.com/MichaelKinsy/PiG/archive/refs/tags/v${version}.tar.gz";
    hash = "sha256-Cto86gYkCTuziBfaxjDkX5YheHeudc/pjiCsQHiJQMk=";
  };

  vendorHash = "sha256-NXfABKA59fD2LPggiht6Bj7RUF6MoOrU+j3vhREX8do=";
  proxyVendor = true;
  subPackages = [ "cmd/pig" ];
  # The extension host needs the Go compiler at runtime.
  allowGoReference = true;
  preBuild = ''
    required="go$(< .go-version)"
    actual="$(go env GOVERSION)"
    if [ "$actual" != "$required" ]; then
      echo "PiG ${version} pins $required, but the build uses $actual" >&2
      exit 1
    fi
    export GOFLAGS="$GOFLAGS -trimpath"
  '';
  env = {
    GOWORK = "off";
    CGO_ENABLED = "0";
  };
  postPatch = ''
    printf '\nreplace github.com/MichaelKinsy/PiG/extensions/sdk => ./extensions/sdk\n' >> go.mod
  '';
  ldflags = [ "-s" "-w" "-X github.com/MichaelKinsy/PiG/coding/cli.Build=${upstreamRevision}" ];

  nativeBuildInputs = [ makeWrapper ];
  nativeCheckInputs = [ nodejs ];
  doCheck = true;
  checkPhase = ''
    runHook preCheck
    export HOME="$TMPDIR/home" PIG_HOME="$TMPDIR/pig" PI_HOME="$TMPDIR/pi"
    export PIG_CODING_AGENT_DIR="$TMPDIR/pig/agent" PI_CODING_AGENT_DIR="$TMPDIR/pi/agent"
    mkdir -p "$HOME" "$PIG_CODING_AGENT_DIR" "$PI_CODING_AGENT_DIR"
    go test -trimpath ./coding/extension/host/subprocess \
      -run '^(TestHostEventBusListenerIsRetiredByRuntimeInvalidate|TestHostEventBusClosedConnectionForgetsRetainedSubscriptions|TestHostEventBusStaleUnsubscribeKeepsTheListenerThatReusedItsKey|TestNodeEventBusListenersRemovedOnReloadAndShutdown)$' \
      -count=1 -timeout=180s
    runHook postCheck
  '';

  # Keep credentials, sessions and installed packages separate from Pi.

  postInstall = ''
    mkdir -p "$out/libexec/pig"
    mv "$out/bin/pig" "$out/libexec/pig/pig"
    makeWrapper "$out/libexec/pig/pig" "$out/bin/pig" \
      --prefix PATH : ${lib.makeBinPath [ nodejs ripgrep fd python3 toolchain ]} \
      ${lib.optionalString (agentDir != null) "--set-default PIG_CODING_AGENT_DIR ${lib.escapeShellArg agentDir}"}
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    # The binary reports the Pi version baked into its source; the source must carry the pinned PiG release.
    upstream=$(sed -n 's/^const UpstreamVersion = "\([^"]*\)"$/\1/p' internal/coding/pigversion/pigversion.go)
    [ -n "$upstream" ]
    PIG_CODING_AGENT_DIR="$TMPDIR/agent" "$out/bin/pig" --version | grep -Fx "$upstream"
    grep -Fx "const PigVersion = \"${version}\"" internal/coding/pigversion/pigversion.go
    runHook postInstallCheck
  '';

  meta = {
    description = "Pi coding agent rewritten in Go with multi-language extension host";
    homepage = "https://pi-in-go.dev/";
    license = lib.licenses.mit;
    mainProgram = "pig";
    inherit platforms;
  };
}
