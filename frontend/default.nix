{
  lib,
  stdenv,
  importNpmLock,
  nodejs,
  elmPackages,
  terser,
}:

stdenv.mkDerivation {
  pname = "receptdatabasen-frontend";
  version = (lib.importJSON ./package.json).version;

  src = ./.;

  nativeBuildInputs = [
    nodejs
    elmPackages.elm
    elmPackages.elm-test
    terser
    importNpmLock.hooks.linkNodeModulesHook
  ];

  npmDeps = importNpmLock.buildNodeModules {
    npmRoot = ./.;
    inherit nodejs;
  };

  # `elm2nix convert` and `elm2nix snapshot` make these, and they have to follow elm.json
  postConfigure = elmPackages.fetchElmDeps {
    elmPackages = import ./elm-srcs.nix;
    elmVersion = elmPackages.elm.version;
    registryDat = ./registry.dat;
  };

  buildPhase = ''
    runHook preBuild
    npm run build
    runHook postBuild
  '';

  doCheck = true;
  checkPhase = ''
    runHook preCheck
    elm-test
    runHook postCheck
  '';

  installPhase = ''
    runHook preInstall
    cp -r dist $out
    runHook postInstall
  '';
}
