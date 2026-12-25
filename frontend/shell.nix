{
  mkShell,
  elmPackages,
  elm2nix,
  nodejs,
  terser,
}:
mkShell {
  packages = [
    elmPackages.elm
    elmPackages.elm-format
    elmPackages.elm-json
    elmPackages.elm-language-server
    elmPackages.elm-review
    elmPackages.elm-test
    elm2nix
    nodejs
    terser
  ];
}
