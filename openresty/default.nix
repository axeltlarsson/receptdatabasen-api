# Derivation for openresty-receptdb
# Packages openresty with the local nginx config and Lua sources in the repo
# optionally embeds the frontend’s built files if passed in as the frontendHtml argument
{
  pkgs,
  lib,
  frontendHtml ? null,
  ...
}:

let
  # Reuse your common dependencies for Lua modules, etc.
  openresty-deps = import ./common.nix { inherit pkgs; };

in
pkgs.stdenv.mkDerivation {
  pname = "openresty-receptdb";
  version = "1.0.0";

  src = ./.;
  dontUnpack = true;

  buildInputs = [
    pkgs.openresty
    pkgs.cacert
    pkgs.makeWrapper
  ]
  ++ openresty-deps;

  phases = [
    "installPhase"
    "fixupPhase"
    "postInstall"
  ];

  installPhase = ''
    # Copy the local nginx config
    mkdir -p $out/nginx/prod
    cp -r $src/nginx/* $out/nginx
    cp -r $src/nginx_prod/* $out/nginx/prod

    # Copy the local Lua sources
    mkdir -p $out/lua
    cp -r $src/lua/* $out/lua

    # where lua_package_path in nginx.conf finds them
    mkdir -p $out/lua/vendor
    ${lib.concatMapStringsSep "\n" (dep: ''
      cp -r ${dep}/share/lua/5.1/* $out/lua/vendor
    '') openresty-deps}

    # Optionally embed the frontend’s built files if passed in
    ${
      if frontendHtml != null then
        ''
          mkdir -p $out/html
          cp -r ${frontendHtml}/* $out/html
        ''
      else
        ""
    }
  '';

  fixupPhase = ''
    substituteInPlace "$out/nginx/nginx.conf" \
      --replace-fail "/etc/ssl/certs/ca-certificates.crt" "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt" \
      --replace-fail "access_log /dev/stdout" "access_log syslog:server=unix:/dev/log,nohostname"
  '';

  # A final wrapper script in $out/bin to run openresty for this app
  postInstall = ''
    mkdir -p $out/bin

    # nginx writes temporary files next to the site, so that can't be in the store
    cat > $out/bin/.openresty-receptdb-unwrapped <<EOF
    #!${pkgs.runtimeShell}
    set -euo pipefail
    cd "\''${RUNTIME_DIRECTORY:-\$(mktemp -d)}"
    ln -sfn $out/html $out/lua .
    exec ${pkgs.openresty}/bin/openresty \
      -p "\$PWD" \
      -c $out/nginx/nginx.conf \
      -e stderr \
      -g "daemon off; error_log stderr info; pid nginx.pid;"
    EOF
    chmod +x $out/bin/.openresty-receptdb-unwrapped

    # Use makeWrapper to create the final wrapper with all environment variables
    makeWrapper $out/bin/.openresty-receptdb-unwrapped $out/bin/openresty-receptdb \
      --set SSL_CERT_FILE "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt" \
      --set LUA_SSL_TRUSTED_CERT "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt"
  '';

  allowSubstitutes = true;

  meta = {
    description = "Receptdatabasen openresty config - Lua, nginx config and the frontend baked in";
    mainProgram = "openresty-receptdb";
  };
}
