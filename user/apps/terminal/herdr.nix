{ pkgs, lib, config, herdr, ... }:
let
  hc = pkgs.callPackage ./herdr-core.nix { };
in
{
  home.packages = [
    herdr.packages.${pkgs.stdenv.hostPlatform.system}.default
    hc
  ];

  # The hc core runs from its own copy of the binary, so a new package alone
  # leaves the old core running. `hc update --from` swaps it in place and keeps
  # every terminal alive. Skipped when no core is running, so a switch never
  # starts one.
  home.activation.hcUpdate = lib.hm.dag.entryAfter [ "reloadSystemd" ] ''
    if ${pkgs.procps}/bin/pgrep -u "$(id -u)" -f 'herdr-core serve' >/dev/null; then
      running=$(${hc}/bin/hc server status --json 2>/dev/null | ${pkgs.jq}/bin/jq -r '.version // empty')
      if [ -n "$running" ] && [ "$running" != "${hc.version}" ]; then
        verboseEcho "hc core $running -> ${hc.version}"
        run ${hc}/bin/hc update --from ${hc}/bin/herdr-core \
          || warnEcho "hc update to ${hc.version} failed; run: hc update --from ${hc}/bin/herdr-core"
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
