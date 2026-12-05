{ pkgs, lib, config, herdr, ... }:
let
  hc = pkgs.callPackage ./herdr-core.nix { };
in
{
  home.packages = [
    herdr.packages.${pkgs.stdenv.hostPlatform.system}.default
    hc
  ];

  # A new package leaves the running core on the old binary. `hc update` refuses
  # Nix copies, so restart the core from the new hc instead; terminals stay
  # alive. Skipped when no core is running, so a switch never starts one.
  home.activation.hcRestart = lib.hm.dag.entryAfter [ "reloadSystemd" ] ''
    hcVersion() {
      ${hc}/bin/hc server status --json 2>/dev/null | ${pkgs.jq}/bin/jq -r '.version // empty'
    }
    if ${pkgs.procps}/bin/pgrep -u "$(id -u)" -f 'herdr-core serve' >/dev/null; then
      running=$(hcVersion)
      if [ -n "$running" ] && [ "$running" != "${hc.version}" ]; then
        verboseEcho "hc core $running -> ${hc.version}"
        run ${hc}/bin/hc server restart >/dev/null \
          || warnEcho "hc server restart failed"
        if [ -z "''${DRY_RUN:-}" ] && [ "$(hcVersion)" != "${hc.version}" ]; then
          warnEcho "hc core is still $(hcVersion), not ${hc.version}; check: command -v herdr-core"
        fi
      fi
    fi
  '';

  # herdr writes back to config.toml at runtime (theme/sound/agent-view toggles,
  # onboarding=false). A read-only nix-store symlink makes those writes fail, so
  # point the symlink at the live working-tree copy instead — herdr's edits land
  # directly in this repo (commit or discard them as you like). scripts/theme-render
  # owns the marker-delimited [theme] block in that file; everything else is
  # hand-maintained. Assumes the repo is checked out at ~/dotfiles-nixos; adjust
  # the subpath if a host clones it elsewhere.
  home.file.".config/herdr/config.toml".source =
    config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/dotfiles-nixos/user/apps/terminal/configs/herdr/config.toml";
}
