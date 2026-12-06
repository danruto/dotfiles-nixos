{ pkgs, lib, ... }:
let
  hc = pkgs.callPackage ./herdr-core.nix { };
in
{
  home.packages = [ hc ];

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
}
