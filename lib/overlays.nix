# Overlay lists, shared between the threaded pkgs instances (lib/mkPkgs.nix)
# and the system-level nixpkgs.overlays module (lib/mkSystem.nix).
let
  # Workaround for bug #437058 — skip i3ipc's pytest in the Nix build.
  i3ipcOverlay = (final: prev: {
    pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
      (python-final: python-prev: {
        i3ipc = python-prev.i3ipc.overridePythonAttrs (oldAttrs: {
          doCheck = false;
          checkPhase = ''
            echo "Skipping pytest in Nix build"
          '';
          installCheckPhase = ''
            echo "Skipping install checks in Nix build"
          '';
        });
      })
    ];
  });

  # yaak links libgit2-sys and libsqlite3-sys against system libraries, but the
  # nixpkgs recipe provides neither.
  yaakOverlay = (final: prev: {
    yaak = prev.yaak.overrideAttrs (oldAttrs: {
      buildInputs = (oldAttrs.buildInputs or [ ]) ++ [ prev.libgit2 prev.sqlite ];
    });
  });

  # Newer cargo moved build-script output, so the recipe's path to the generated
  # man page no longer exists. Install the copy shipped in the source instead.
  # This does nothing once the nixpkgs recipe stops using the old path.
  televisionOverlay = (final: prev: {
    television = prev.television.overrideAttrs (oldAttrs: {
      postInstall = builtins.replaceStrings
        [ "target/${prev.stdenv.hostPlatform.rust.cargoShortTarget}/assets/tv.1" ]
        [ "man/tv.1" ]
        oldAttrs.postInstall;
    });
  });

  # The nixpkgs name differs from the Python project name, which fails the
  # metadata check in newer nixpkgs.
  protonVpnOverlay = (final: prev: prev.lib.optionalAttrs prev.stdenv.hostPlatform.isLinux {
    proton-vpn = prev.proton-vpn.overrideAttrs {
      pname = "proton-vpn-gtk-app";
    };
  });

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

  common = [ i3ipcOverlay yaakOverlay televisionOverlay protonVpnOverlay ];
in
{
  inherit common;
  # Darwin system nixpkgs needs the direnv/fish fixups.
  darwin = common ++ [ darwinOverlay ];
}
