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
      version = "4.28.0";
      sources = {
        "x86_64-linux" = { plat = "linux-x64-gnu"; hash = "sha512-wZlF+LIN94MXQvN2EZmzjDsaXr8Gc9kHSzPYbWlDDMqr1LE4HcK4KsWqpHqiEAgwdeP24ZJEBGP4Kdh8/WhDXg=="; };
        "aarch64-linux" = { plat = "linux-arm64-gnu"; hash = "sha512-znqaLin8Zqc5QMxTtoWCCTxNMSZ+7I/tXyGNwcbZhzmhmTLzE/zeFJS71jO4DIRe1zio4Nwrbat1K1TV1la2hw=="; };
        "x86_64-darwin" = { plat = "darwin-x64"; hash = "sha512-6dnVme4xT15nYXBBcHEnxmPRmRMChErN+PwuL4TmgeJpzDbZNe31PeFCKVjJWzDJFC4q9A7vl3fGk2enZJLjAQ=="; };
        "aarch64-darwin" = { plat = "darwin-arm64"; hash = "sha512-fHcE2xCr6PVKhXrccThad/oJQq8+XzYwc4FH/yyoFG22t9Q5O//bPiZF4e7Rftt0u/q5dURJELyoWOTYVRigFQ=="; };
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
      version = "2.6.7";
      hashes = {
        "x86_64-linux" = { plat = "linux-x64"; hash = "sha512-4pfpm0qmYurFPWJe30ev/hw6BTub0mgdLkBgqukTsQxwOh/DIF0erJsB0mSbT6VSMJS8i/ZyHlMOQVAvSfbvRA=="; };
        "aarch64-linux" = { plat = "linux-arm64"; hash = "sha512-AorHS/AjYMOe28JI/EWBVpNLf7eQSMpU8sGf8rK8SENixtiKGtYxPRGdwPvNUVtyf+5tuVgiwmmOiZdiS4K1Ug=="; };
        "x86_64-darwin" = { plat = "darwin-x64"; hash = "sha512-co0JHA+WZ+C+/0DY4kt15R5+IVCOPWLJZO/nlOef4NxoKC6w7q7Ljq9YykTpQfN2jcsNTLUaxjF1vs+i3+ZACg=="; };
        "aarch64-darwin" = { plat = "darwin-arm64"; hash = "sha512-mgAUxpX7mVpQRyMUaEFw2/bZI6GiVSr56aCCEShJGHRB+AYIG9bZhj/+v4VCITClBbUVKxu8PV1Q6F2tWAYtHw=="; };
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
      version = "1.6.4";
      sources = {
        "x86_64-linux" = { url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/1.6.4-4620199824064512/linux-x64/cli_linux_x64.tar.gz"; hash = "sha512-7FhEwxMM14uczbEOyb9vbslgkztMw+/nwjxqgLRjVZHSpLPMnY4lxa/gtgrd3KNFLL6mcRK63kLwkkCtXh0ycg=="; };
        "aarch64-linux" = { url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/1.6.4-4620199824064512/linux-arm/cli_linux_arm64.tar.gz"; hash = "sha512-TMymTdfriq/MBRM1D01/O0bHHCpxdR7KMpoMSStMWf5ifZ50F4bcug+wLHAUN0c5LrE4BXPOBilpCGiv7kCSZQ=="; };
        "x86_64-darwin" = { url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/1.6.4-4620199824064512/darwin-x64/cli_mac_x64.tar.gz"; hash = "sha512-ci7vLLEQwxHtoOoWHMhyNNh1kfUsOvPIf08cZAcf1MvPJzrE9GcPBtLxffwt+qSTwOzPO2ctWOl0U9pO3caNPg=="; };
        "aarch64-darwin" = { url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/1.6.4-4620199824064512/darwin-arm/cli_mac_arm64.tar.gz"; hash = "sha512-4lD9+7cgNJnmbxUWZoN4pCaVzkUAgIz8K+1XFXnA9WfWb9eRjGB4ICFoVkLPSsHMs3H4eF5bPGm26pe2tDwx6Q=="; };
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
