{ pkgs, pkgs-unstable, pkgs-master, fff, lib, config, ... }:
let
  # Standalone home (e.g. orb-arch via `make hm/switch`) skips Pi: its install
  # activation shells out to a global npm install that fails on read-only/Nix
  # store setups, and Pi isn't wanted on that profile anyway.
  # piEnabled = platform != "standalone";
  piEnabled = true;

  fff-mcp = fff.packages.${pkgs.stdenv.hostPlatform.system}.default;
  lazypi = pkgs.callPackage ./lazypi.nix { };
  pi-pig = pkgs.callPackage ./pi-pig.nix {
    buildGoModule = pkgs-unstable.buildGo127Module;
    go = pkgs-unstable.go_1_27;
    agentDir = "${config.home.homeDirectory}/.pig/agent";
  };
  pigSettings = builtins.toFile "pig-settings.json" (builtins.toJSON (import ./pig-settings.nix {
    inherit lib;
    base = builtins.fromJSON (builtins.readFile ./configs/pi-settings.json);
    overlay = builtins.fromJSON (builtins.readFile ./configs/pig-settings.json);
  }));
  piAgentDirs = [ ".pi/agent" ".pig/agent" ];
  dsh = pkgs-unstable.callPackage ./dsh.nix { };

  # nixpkgs-master fetches zstd-compressed binaries; take checksums from
  # https://downloads.claude.ai/claude-code-releases/<version>/manifest.zst.json
  claude-code-unwrapped = pkgs-master.claude-code.override {
    manifest = {
      version = "2.1.346";
      platforms = {
        "darwin-arm64" = { binary = "claude.zst"; checksum = "c9458c623c8ed12e01f97fd75e7bacb5e401a624b7da2ede0c346e44d30541a3"; };
        "darwin-x64" = { binary = "claude.zst"; checksum = "dd96b243c25703ceb0368a64b1e8f9c97b94c3a0c3f8793c5ed368f12a0ad810"; };
        "linux-arm64" = { binary = "claude.zst"; checksum = "051e9b4128d7d97658950b0a9d0f86d9dafdfa202c2c2cd9442cae1dbbfa9b1a"; };
        "linux-x64" = { binary = "claude.zst"; checksum = "1f7663578db0a763a9cc295f4176fdcf9c680c019345f4925a77e35f43a3553e"; };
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
        --add-flags "--plugin-dir ${config.home.homeDirectory}/dev/pixelbrush/pb-skills/plugins/genui"
    '';
    inherit (claude-code-unwrapped) meta;
  };

  # nixpkgs builds tokscale from Rust source, which takes far too long. Upstream
  # publishes the same release as prebuilt per-platform binaries on npm, so pull
  # those instead. Bumping means a new version + four integrity hashes from
  # `npm view @tokscale/cli-<plat> dist.integrity`.
  tokscale =
    let
      version = "4.25.0";
      sources = {
        "x86_64-linux" = { plat = "linux-x64-gnu"; hash = "sha512-PaZJY3JzWZxaKOofXiTSsy2iUp/C29B7U58LCxEiRSP2yMy+YWukbg3T5931JUcaJqhziO0zOrtFpujJr/68hA=="; };
        "aarch64-linux" = { plat = "linux-arm64-gnu"; hash = "sha512-AcPaNKyZTKbNfRIvv36KVSQol3BRFODmhdJkPX9GIuQhIGwQR1/kEMz3mSsA+5H61Gcsn5n6cStuORZXycB3pw=="; };
        "x86_64-darwin" = { plat = "darwin-x64"; hash = "sha512-0YLvo1BvUxIk5TzjsGLgIU7Ir4QcxKmmPXXtC8vsA4Zxd91f04T+eBD7cXC0fcX35cQjk30FNbDDO3PsNGmt6g=="; };
        "aarch64-darwin" = { plat = "darwin-arm64"; hash = "sha512-zcQ9XzjJaqAuVn+q5mmQm4cgRxAhhuQ0CE7d6jgAotExEtgQvObKp9oO+hn3keLJQWY6xiRZVTtx6l/Zh+71Bg=="; };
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

  pi-coding-agent = pkgs-master.callPackage ./pi.nix { };

  # opencode v2 ships as prebuilt bun binaries under the @opencode/cli npm
  # scope; nixpkgs' `opencode` is still the v1 source build. Bumping means a
  # new version + four hashes from
  # `npm view @opencode/cli-<plat>@<version> dist.integrity`.
  opencode =
    let
      version = "2.5.1";
      hashes = {
        "x86_64-linux" = { plat = "linux-x64"; hash = "sha512-U0NG5ofVscMnoZoDas9NUfZ+6dDc26Tm1yhBBpcR2LioteLzy4dyKjxYVFTFjS0UinqiKLn0iJfbDzG4XUONjg=="; };
        "aarch64-linux" = { plat = "linux-arm64"; hash = "sha512-2CZ0V0Fd5be4B1K+eh9B8UISg+LxifXlwsiOMGCCgZswYeqVrPLu7XbXA0+WYk/sAAC6sydUer8YJxoEJJwMpA=="; };
        "x86_64-darwin" = { plat = "darwin-x64"; hash = "sha512-bZXX3uIV/1FHUwdE4nyiqDvD8d5o7CqGIKylB3TU5SxFA4C0dC1BnqBEP+N3t37Fv9T9ttv/oFI+gEQI1rrLGg=="; };
        "aarch64-darwin" = { plat = "darwin-arm64"; hash = "sha512-MrYv7MmRl4WB5o2Vo/B4JrfRMR1pvb7ModuSb0uWBngZ8nS0ZxNKMsrTgKv/mcZEtIwAOXzNq6amQILneAsxVQ=="; };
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
      version = "1.5.30";
      sources = {
        "x86_64-linux" = { url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/1.5.30-6546581994995712/linux-x64/cli_linux_x64.tar.gz"; hash = "sha512-3lKllDd3gQBc+W4oc24V+eGYq+xsRzo2ato8lgcnmNN6YyfIr05il+m62l86FBnGhliNhdCaxZo4M1Ul2Z3IaA=="; };
        "aarch64-linux" = { url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/1.5.30-6546581994995712/linux-arm/cli_linux_arm64.tar.gz"; hash = "sha512-nYzSQCF1WLa/140RKPYZciZuLahGHxwKCZ4hEEKEeGPFC8mHMjLzknsSOQFYX6qFEzdbYUzUMYgXRStBVi8Ogw=="; };
        "x86_64-darwin" = { url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/1.5.30-6546581994995712/darwin-x64/cli_mac_x64.tar.gz"; hash = "sha512-ismU8PJOCBflZB6/1RUX05L2KVcPhGLL28CKJt95YJvck5gGZwzh4Q+g3UTR4m9Si4X0//07WBIIjMqZy/rf7A=="; };
        "aarch64-darwin" = { url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/1.5.30-6546581994995712/darwin-arm/cli_mac_arm64.tar.gz"; hash = "sha512-5vyyxFxz+zhl3X4VxBpC2TwtIBM92ZiZ9042n54lgKQM1CsjHAR5SOLUGu90AICKamS2UAKjIaWuMw9sZMA5xg=="; };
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
    fff-mcp # on PATH so Claude/Pi MCP configs can reference `fff-mcp` by name
  ] ++ lib.optionals piEnabled [
    pi-coding-agent
    lazypi
  ] ++ lib.optionals (piEnabled && lib.meta.availableOn pkgs.stdenv.hostPlatform pi-pig) [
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
  # PiG inherits Pi settings with its own overlay; MCP definitions stay separate.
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
  } // lib.optionalAttrs piEnabled (lib.foldl' lib.mergeAttrs { } (map
    (dir: {
      "${dir}/AGENTS.md".source =
        config.lib.file.mkOutOfStoreSymlink "${aiConfigs}/CLAUDE.md";
    })
    piAgentDirs));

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

  # Pi settings stay writable in the repo. PiG gets a writable copy of the
  # merged settings at activation; runtime writes never touch the shared base.
  # Auth, sessions and package installations remain separate.
  home.activation.piConfigLinks = lib.mkIf piEnabled (lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run mkdir -p "${config.home.homeDirectory}/.pi/agent"
    run ln -sfn "${aiConfigs}/pi-settings.json" "${config.home.homeDirectory}/.pi/agent/settings.json"
    run mkdir -p "${config.home.homeDirectory}/.pig/agent"
    run ${pkgs.runtimeShell} -c '
      set -eu
      tmp=$(${pkgs.coreutils}/bin/mktemp "$2.XXXXXX")
      trap "${pkgs.coreutils}/bin/rm -f -- \"\$tmp\"" EXIT
      ${pkgs.coreutils}/bin/install -m 600 "$1" "$tmp"
      ${pkgs.coreutils}/bin/mv -fT "$tmp" "$2"
    ' -- "${pigSettings}" "${config.home.homeDirectory}/.pig/agent/settings.json"
    for dir in ${lib.concatMapStringsSep " " (d: ''"${config.home.homeDirectory}/${d}"'') piAgentDirs}; do
      run mkdir -p "$dir/extensions"
      run ln -sfn "${aiConfigs}/pi-models.json" "$dir/models.json"
      run ln -sfn "${aiConfigs}/pi-claude-bridge.json" "$dir/claude-bridge.json"
    done
    run ln -sfn "${config.home.homeDirectory}/dev/pixelbrush/pig-plugins/status/pi-text.ts" \
      "${config.home.homeDirectory}/.pi/agent/extensions/pi-usage-status.ts"
    for obsolete in \
      "${config.home.homeDirectory}/.pig/agent/extensions/pi-usage-status.ts" \
      "${config.home.homeDirectory}/.pig/agent/extensions/pig-status"; do
      if [ -L "$obsolete" ]; then
        run rm -f "$obsolete"
      fi
    done
    run mkdir -p "${config.home.homeDirectory}/.pi/agent/themes"
    run ln -sfn "${config.home.homeDirectory}/.pi/agent/themes" \
      "${config.home.homeDirectory}/.pig/agent/themes"
  '');
}
