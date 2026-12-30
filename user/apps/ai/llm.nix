{ pkgs, pkgs-unstable, pkgs-master, fff, lib, config, ... }:
let
  fff-mcp = fff.packages.${pkgs.stdenv.hostPlatform.system}.default;
  pi-pig = pkgs.callPackage ./pi-pig.nix {
    buildGoModule = pkgs-unstable.buildGo127Module;
    go = pkgs-unstable.go_1_27;
    agentDir = pigAgentDir;
  };
  pigAgentDir = "${config.home.homeDirectory}/.pig/agent";
  dsh = pkgs-unstable.callPackage ./dsh.nix { };

  # nixpkgs-master fetches zstd-compressed binaries; take checksums from
  # https://downloads.claude.ai/claude-code-releases/<version>/manifest.zst.json
  claude-code-unwrapped = pkgs-master.claude-code.override {
    manifest = {
      version = "2.1.358";
      platforms = {
        "darwin-arm64" = { binary = "claude.zst"; checksum = "10d701d71c8f1905ae74e59ce61f726a2a2e728f4759c0d3d8e700e15ea6d817"; };
        "darwin-x64" = { binary = "claude.zst"; checksum = "44833f3324092a27d7f2b4fe5a3f1103b10dbeaf51fb44650162fefec99537a3"; };
        "linux-arm64" = { binary = "claude.zst"; checksum = "06b31a022bdd171be6f45e47456ef284a6f0219c697a7ca806373a8c97e5d3fa"; };
        "linux-x64" = { binary = "claude.zst"; checksum = "b6c7bb2d1f4e027908d26d995486368c4e28b394a9f2534d3dadfbc1660b3612"; };
      };
    };
  };

  # Load pb straight from the live checkout instead of the pb-skills marketplace,
  # whose installed copy is a stale snapshot under <config dir>/plugins/cache.
  # Wrapping the binary (not a fish function) covers every launcher: claude,
  # claude-healix and claude-nm. The flag is accepted before subcommands,
  # and a missing dir on hosts without the checkout is ignored.
  claude-code = pkgs.symlinkJoin {
    name = "claude-code-${claude-code-unwrapped.version}";
    paths = [ claude-code-unwrapped ];
    nativeBuildInputs = [ pkgs.makeBinaryWrapper ];
    postBuild = ''
      wrapProgram $out/bin/claude \
        --add-flags "--plugin-dir ${config.home.homeDirectory}/dev/pixelbrush/pb-skills/plugins/pb" \
        --add-flags "--plugin-dir ${aiConfigs}/mods/statusbar" \
        --add-flags "--plugin-dir ${config.home.homeDirectory}/dev/pixelbrush/pb-skills/plugins/xp"
    '';
    inherit (claude-code-unwrapped) meta;
  };

  # nixpkgs builds tokscale from Rust source, which takes far too long. Upstream
  # publishes the same release as prebuilt per-platform binaries on npm, so pull
  # those instead. Bumping means a new version + four integrity hashes from
  # `npm view @tokscale/cli-<plat> dist.integrity`.
  tokscale =
    let
      version = "4.30.0";
      sources = {
        "x86_64-linux" = { plat = "linux-x64-gnu"; hash = "sha512-iqnu9mvPNYBj9c5y5b7rcFZ6jglh1haEuzaGAoZp+b0oQpXOcXpUqdZG578xm2/l/moNAVThelJEmSwX+NCVGw=="; };
        "aarch64-linux" = { plat = "linux-arm64-gnu"; hash = "sha512-rmrKeD5BflFEQk1ZGXElb2C476sTNCd+xJFp+dbauehn3TGLLSoeerZq33HkrZWsNmfuv8YME5409/w5uK3pTQ=="; };
        "x86_64-darwin" = { plat = "darwin-x64"; hash = "sha512-+cGcl8/5KpGNIbIgfOQc7r27HEtcL7xzsDcosNy+dJ63Fk6/Qbbp3Ue71QIP+ndQSPl8NYVIXUTlU2hQbQtupg=="; };
        "aarch64-darwin" = { plat = "darwin-arm64"; hash = "sha512-xpyE5+FV1im3qG7kS5kO7NMMrw3naiu6ZB+7zCwKVb/u+61iG8yhWf7IPbKJiygc37115191av6ljap93ytj9w=="; };
      };
      target = sources.${pkgs.stdenv.hostPlatform.system};
    in
    pkgs.stdenvNoCC.mkDerivation {
      pname = "tokscale";
      inherit version;
      src = pkgs.fetchurl {
        url = "https://registry.npmjs.org/@tokscale/cli-${target.plat}/-/cli-${target.plat}-${version}.tgz";
        inherit (target) hash;
      };
      nativeBuildInputs = pkgs.lib.optional pkgs.stdenv.hostPlatform.isLinux pkgs.autoPatchelfHook;
      installPhase = "install -Dm755 bin/tokscale $out/bin/tokscale";
      meta = {
        description = "Track token usage across AI coding agents from your terminal";
        homepage = "https://github.com/junhoyeo/tokscale";
        license = pkgs.lib.licenses.mit;
        platforms = builtins.attrNames sources;
        mainProgram = "tokscale";
      };
    };

  # opencode v2 ships as prebuilt bun binaries under the @opencode/cli npm
  # scope; nixpkgs' `opencode` is still the v1 source build. Bumping means a
  # new version + four hashes from
  # `npm view @opencode/cli-<plat>@<version> dist.integrity`.
  opencode =
    let
      version = "2.7.0";
      hashes = {
        "x86_64-linux" = { plat = "linux-x64"; hash = "sha512-BHQKQLSCXRDZwDoc1A1UpOoV/G1bvv8K0RZC9pOqJHyQ6P+O2qnbSdr7UyVRCDfpTS8MO8+KgfdbZYcgvjscZA=="; };
        "aarch64-linux" = { plat = "linux-arm64"; hash = "sha512-eBvKcAnEAWRGr+ZSanx7tPklWrtmvP5qjhWLMGrUeLm3uh11WUHJyjyXf7m2CU2VS4WwH9zIRpyzyU46khqnJw=="; };
        "x86_64-darwin" = { plat = "darwin-x64"; hash = "sha512-Ueypqt2MwhgSEs3rgK8WEsTOqIHbGL/d38UpWhXnvDfTKZPkS2hGvHWLSfChYca8HGRDGt4Gz+6NZkz3aMCK0g=="; };
        "aarch64-darwin" = { plat = "darwin-arm64"; hash = "sha512-KWjOvFcJLWEhCtnfD4IqbV2R7KuQiIw+4PY+MTz3itHddj9PuSQfuQpOLKbhCPf7N7IJnqr76wDFbjKC62B5kQ=="; };
      };
      target = hashes.${pkgs.stdenv.hostPlatform.system};
    in
    pkgs.stdenvNoCC.mkDerivation {
      pname = "opencode";
      inherit version;
      src = pkgs.fetchurl {
        url = "https://registry.npmjs.org/@opencode/cli-${target.plat}/-/cli-${target.plat}-${version}.tgz";
        inherit (target) hash;
      };
      nativeBuildInputs = [ pkgs.makeBinaryWrapper ]
        ++ pkgs.lib.optional pkgs.stdenv.hostPlatform.isLinux pkgs.autoPatchelfHook;
      installPhase = ''
        runHook preInstall
        install -Dm755 bin/opencode $out/bin/opencode
        wrapProgram $out/bin/opencode \
          --prefix PATH : ${lib.makeBinPath [ pkgs.ripgrep pkgs.sqlite ]} \
          --set OPENCODE_DISABLE_AUTOUPDATE true
        runHook postInstall
      '';
      # bun --compile binary: the JS payload is appended to the ELF, stripping
      # it corrupts the executable (nixpkgs' own opencode does the same).
      dontStrip = true;
      meta = {
        description = "AI coding agent built for the terminal";
        homepage = "https://github.com/anomalyco/opencode";
        platforms = builtins.attrNames hashes;
        mainProgram = "opencode";
      };
    };

  # Antigravity CLI (agy) ships as one prebuilt tarball per platform, listed in
  # per-platform manifests whose URLs carry a build id, so each URL is pinned
  # whole. Bump with `scripts/bump antigravity`. Its self-updater cannot write
  # to the store, so updates only come through the pin.
  antigravity =
    let
      version = "1.6.6";
      sources = {
        "x86_64-linux" = { url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/1.6.6-5246849309868032/linux-x64/cli_linux_x64.tar.gz"; hash = "sha512-wJS8JvKOX+GAitncaDYssePTuqAt28dDHaha7naiQIh1Vss09BKBDMlThRsy5cuWZwE3ldV0sbz7tjfIn0nJag=="; };
        "aarch64-linux" = { url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/1.6.6-5246849309868032/linux-arm/cli_linux_arm64.tar.gz"; hash = "sha512-ytvCCpQEPn/X0MVEG9uY+FRRcej5qk9s1oZWJ44S1qmxhTko4m4zQTO9bw7PJaqnRiLy92lg7pLzCMNC5kjpAA=="; };
        "x86_64-darwin" = { url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/1.6.6-5246849309868032/darwin-x64/cli_mac_x64.tar.gz"; hash = "sha512-iPX9MvNy7D4t/2hCLhNIty5kVUbGM+U4KNQrJ0Hr3Y5tTRa9jikHkJM3w/Y0Wqm5ba3IQLR5aGf31fKS6eZR6g=="; };
        "aarch64-darwin" = { url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/1.6.6-5246849309868032/darwin-arm/cli_mac_arm64.tar.gz"; hash = "sha512-ZkFxo5SXTK0/4GjMe7OziFr+Lk+vO7ZfHzwpa50tdkqYTXY8XXkgrRB+vTCkn5/lh2EiK40NW8nDgxXy62mvTA=="; };
      };
      target = sources.${pkgs.stdenv.hostPlatform.system};
    in
    pkgs.stdenvNoCC.mkDerivation {
      pname = "antigravity-cli";
      inherit version;
      src = pkgs.fetchurl { inherit (target) url hash; };
      sourceRoot = ".";
      nativeBuildInputs = pkgs.lib.optional pkgs.stdenv.hostPlatform.isLinux pkgs.autoPatchelfHook;
      installPhase = "install -Dm755 antigravity $out/bin/agy";
      dontStrip = true;
      meta = {
        description = "Google Antigravity agent for the terminal";
        homepage = "https://antigravity.google";
        platforms = builtins.attrNames sources;
        mainProgram = "agy";
      };
    };

  aiConfigs = "${config.home.homeDirectory}/dotfiles-nixos/user/apps/ai/configs";
  pbSkillsRepo = "${config.home.homeDirectory}/dev/pixelbrush/pb-skills";

  # Both Claude Code subscriptions share one config set: ~/.claude (default) and
  # ~/.claude-healix (selected with CLAUDE_CONFIG_DIR).
  claudeDirs = [ ".claude" ".claude-healix" ".claude-nm" ];
in
{
  home.packages = (with pkgs-unstable; [
    # opencode
    sox # voice for cc
    # gemini-cli
    # codex
    # nur.repos.charmbracelet.crush
  ]) ++ [
    dsh
    tokscale
    claude-code
    opencode
    antigravity
    pkgs-unstable.codex
    fff-mcp # on PATH so Claude/PiG MCP configs can reference `fff-mcp` by name
  ] ++ lib.optionals (lib.meta.availableOn pkgs.stdenv.hostPlatform pi-pig) [
    pi-pig
  ];

  # CLAUDE.md, the subagent statusline script and settings.json are out-of-store symlinks
  # to the live working tree so edits — including
  # Claude Code's own writes to settings.json — land directly in this repo
  # without a redeploy. Both subscription dirs in `claudeDirs` get the same set,
  # so there is nothing to hand-copy between them. Assumes the repo is checked
  # out at ~/dotfiles-nixos. fff-mcp is on PATH (see home.packages) so the static
  # Claude/OMP MCP configs can reference it by bare name instead of a store path.
  #
  # NOTE: Claude Code does NOT read `mcpServers` from settings.json — the key is
  # not in the settings schema and is silently ignored. MCP servers only load
  # from ~/.claude.json or a repo's .mcp.json. ~/.claude.json is mutable state
  # this flake does not manage, so on a fresh machine register fff manually:
  #     claude mcp add --scope user fff fff-mcp
  # Verify with `claude mcp list` (expect "fff: fff-mcp - ✔ Connected").
  home.file = (lib.foldl' lib.mergeAttrs { } (map
    (dir: {
      "${dir}/CLAUDE.md".source =
        config.lib.file.mkOutOfStoreSymlink "${aiConfigs}/CLAUDE.md";
      "${dir}/subagent-statusline.sh".source =
        config.lib.file.mkOutOfStoreSymlink "${aiConfigs}/subagent-statusline.sh";
    })
    claudeDirs)) // {
    # Non-Claude harnesses read their own global-instructions filename; point
    # them at the same canonical file so every agent gets identical rules.
    # opencode's global precedence makes ~/.config/opencode/AGENTS.md win over
    # the ~/.claude/CLAUDE.md fallback (first match wins), so this replaces —
    # not duplicates — that fallback.
    ".config/opencode/AGENTS.md".source =
      config.lib.file.mkOutOfStoreSymlink "${aiConfigs}/CLAUDE.md";
    ".gemini/AGENTS.md".source =
      config.lib.file.mkOutOfStoreSymlink "${aiConfigs}/CLAUDE.md";
    ".pig/agent/AGENTS.md".source =
      config.lib.file.mkOutOfStoreSymlink "${aiConfigs}/CLAUDE.md";
  };

  # settings.json can't go through home.file/mkOutOfStoreSymlink: that routes the
  # link through the read-only home-manager-files store dir, and Claude Code
  # rewrites settings.json atomically (write a sibling .tmp, then rename). It
  # resolves only the first symlink hop, so the .tmp lands in /nix/store → EROFS
  # (breaks plugin installs, /config, etc.). Create a *direct* out-of-store
  # symlink to the live repo file instead, so the sibling .tmp lands in the
  # writable repo dir and Claude's own edits still sync straight back into git.
  #
  # rename() replaces the symlink itself, so an in-place rewrite can still leave a
  # detached regular file behind (this happened to ~/.claude/settings.json). The
  # loop below heals that: a non-symlink target newer than the repo file is copied
  # back into the repo first — never discarded — then re-linked.
  #
  # The theme at "<config dir>/themes/base16.json" is deliberately not linked
  # here: scripts/theme-render writes it in place, and Claude Code only
  # hot-reloads the active theme by watching that directory for events on the
  # file itself.
  home.activation.claudeSettingsLink = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    settings="${aiConfigs}/settings.json"
    for dir in ${lib.concatMapStringsSep " " (d: ''"${config.home.homeDirectory}/${d}"'') claudeDirs}; do
      target="$dir/settings.json"
      run mkdir -p "$dir"
      if [ -f "$target" ] && [ ! -L "$target" ]; then
        if [ "$target" -nt "$settings" ]; then
          run cp -f "$target" "$settings"
        fi
        run rm -f "$target"
      fi
      run ln -sfn "$settings" "$target"
    done
  '';

  # opencode rewrites its global config in place (it injects "$schema" when
  # missing), so use a direct out-of-store symlink for the same reason as
  # Claude's settings above. The repo file already sets $schema, so no rewrite
  # should happen, but the direct link keeps writes inside the repo either way.
  home.activation.opencodeConfigLink = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run mkdir -p "${config.home.homeDirectory}/.config/opencode"
    run ln -sf "${config.home.homeDirectory}/dotfiles-nixos/user/apps/ai/configs/opencode.json" \
      "${config.home.homeDirectory}/.config/opencode/opencode.json"
  '';

  # agy's read_file permission boundary denies symlinks inside ~/.gemini/config/plugins/
  # whose targets resolve outside that dir (even though `agy plugin validate` accepts them),
  # so home.file / mkOutOfStoreSymlink fails at runtime. Delegate to pb-skills' `just sync-agy`
  # to copy real files and keep plugin.json (including version) in one place; local git hooks
  # in pb-skills refresh the copy between switches.
  home.activation.agyPbPlugin = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ -f "${pbSkillsRepo}/justfile" ] \
      && ${pkgs.just}/bin/just --justfile "${pbSkillsRepo}/justfile" --show sync-agy >/dev/null 2>&1; then
      run ${pkgs.coreutils}/bin/env \
        PATH="${lib.makeBinPath [ pkgs.just pkgs.rsync pkgs.jq pkgs.bash pkgs.coreutils ]}:$PATH" \
        ${pkgs.just}/bin/just --quiet --justfile "${pbSkillsRepo}/justfile" sync-agy
    else
      warnEcho "agyPbPlugin: no sync-agy recipe in ${pbSkillsRepo}; agy pb plugin not synced"
    fi
  '';

  # PiG gets a writable copy of its settings at activation, so runtime writes
  # never touch the repo. Hermes keeps its config and data under ~/.pi/agent,
  # its default root, even though only PiG runs it.
  home.activation.pigConfigLinks = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run mkdir -p "${pigAgentDir}" "${config.home.homeDirectory}/.pi/agent" "${config.home.homeDirectory}/.pi-lens"
    run ${pkgs.runtimeShell} -c '
      set -eu
      tmp=$(${pkgs.coreutils}/bin/mktemp "$2.XXXXXX")
      trap "${pkgs.coreutils}/bin/rm -f -- \"\$tmp\"" EXIT
      ${pkgs.coreutils}/bin/install -m 600 "$1" "$tmp"
      ${pkgs.coreutils}/bin/mv -fT "$tmp" "$2"
    ' -- "${./configs/pig-settings.json}" "${pigAgentDir}/settings.json"
    run ln -sfn "${aiConfigs}/pi-models.json" "${pigAgentDir}/models.json"
    run ln -sfn "${aiConfigs}/pi-claude-bridge.json" "${pigAgentDir}/claude-bridge.json"
    run ln -sfn "${aiConfigs}/pi-lens.json" "${config.home.homeDirectory}/.pi-lens/config.json"
    run ln -sfn "${aiConfigs}/hermes-memory-config.json" \
      "${config.home.homeDirectory}/.pi/agent/hermes-memory-config.json"
    # Links left by the removed Pi setup.
    for obsolete in \
      "${config.home.homeDirectory}/.pi/agent/settings.json" \
      "${config.home.homeDirectory}/.pi/agent/models.json" \
      "${config.home.homeDirectory}/.pi/agent/claude-bridge.json" \
      "${config.home.homeDirectory}/.pi/agent/extensions/pi-usage-status.ts" \
      "${pigAgentDir}/extensions/pi-usage-status.ts" \
      "${pigAgentDir}/extensions/pig-status" \
      "${pigAgentDir}/themes"; do
      if [ -L "$obsolete" ]; then
        run rm -f "$obsolete"
      fi
    done
    run mkdir -p "${pigAgentDir}/themes"
    oldTheme="${config.home.homeDirectory}/.pi/agent/themes/base16.json"
    if [ -f "$oldTheme" ] && [ ! -e "${pigAgentDir}/themes/base16.json" ]; then
      run cp "$oldTheme" "${pigAgentDir}/themes/base16.json"
    fi
  '';
}
