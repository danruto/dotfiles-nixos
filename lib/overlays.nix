# Overlay lists, shared between the threaded pkgs instances (lib/mkPkgs.nix)
# and the system-level nixpkgs.overlays module (lib/mkSystem.nix).
let
  darwinOverlay = (final: prev: {
    direnv = prev.direnv.overrideAttrs (oldAttrs: {
      env = (oldAttrs.env or { }) // {
        CGO_ENABLED = 1;
      };
      doCheck = false;
      doInstallCheck = false;
    });

    # macOS strips the linker-signed adhoc signature off fish's binary,
    # leaving a tainted page that the kernel rejects with SIGKILL on launch.
    # Re-sign as the final build step so the embedded hashes match the file.
    fish = prev.fish.overrideAttrs (oldAttrs: {
      postFixup = (oldAttrs.postFixup or "") + ''
        ${prev.darwin.sigtool}/bin/codesign --force --sign - $out/bin/fish
      '';
    });
  });

  # An override here changes the package hash, so it is built from source
  # instead of downloaded. Remove each one once nixpkgs has the fix.
  common = [ ];
in
{
  inherit common;
  # Darwin system nixpkgs needs the direnv/fish fixups.
  darwin = common ++ [ darwinOverlay ];
}
