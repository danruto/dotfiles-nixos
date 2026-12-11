{ lib, buildNpmPackage, nodejs_24 }:

# json-render's Ink renderer as a CLI: Claude writes a spec, `genui show` opens it
# in an hc pane (Rex shows it beside the agent's tab). To bump: edit package.json,
# `npm install --package-lock-only`, then refresh npmDepsHash.
buildNpmPackage {
  pname = "genui";
  version = "0.1.0";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [ ./package.json ./package-lock.json ./genui.mjs ./genui.test.mjs ];
  };
  nodejs = nodejs_24;
  npmDepsHash = "sha256-7kqsxfa8MFWaHQkWWlOzhweITbbwLxjuKspVPrmFYXk=";
  dontNpmBuild = true;
  doCheck = true;
  checkPhase = "npm test";
  meta.mainProgram = "genui";
}
