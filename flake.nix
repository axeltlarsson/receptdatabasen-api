{
  description = "Receptdatabasen";
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
    process-compose-flake.url = "github:Platonic-Systems/process-compose-flake";
    services-flake.url = "github:juspay/services-flake";
  };

  outputs =
    inputs@{
      self,
      nixpkgs,
      flake-parts,
      services-flake,
      process-compose-flake,
    }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [ process-compose-flake.flakeModule ];
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      perSystem =
        {
          config,
          self',
          pkgs,
          lib,
          system,
          ...
        }:
        let
          # For integration tests we create a python env with the necessary dependencies
          py-pkgs = pkgs.python3Packages;

          soft-webauthn = py-pkgs.buildPythonPackage rec {
            pname = "soft-webauthn";
            version = "0.1.4";
            src = pkgs.fetchPypi {
              inherit pname version;
              sha256 = "sha256-6WUTNC5pu/3lpgrcsDqw1WLXDV0uIO5yA/z7308bBtA=";
            };
            doCheck = false;
            pyproject = true;
            build-system = [ py-pkgs.setuptools ];
            pythonRelaxDeps = [ "fido2" ];
            dependencies = with py-pkgs; [
              cryptography
              fido2
            ];

            pythonImportsCheck = [ "soft_webauthn" ];
          };
          pythonEnv = pkgs.python3.withPackages (ps: [
            ps.requests
            ps.pytest
            ps.webauthn
            soft-webauthn
          ]);

          import-prod = pkgs.writeShellApplication {
            name = "import-prod";
            runtimeInputs = [
              pkgs.docker
              pkgs.docker-compose
              pkgs.postgresql_19
            ];
            text = pkgs.lib.strings.fileContents ./scripts/import_prod_db.sh;
          };

          # one of geos's tests fails on a Mac
          pgcli =
            (pkgs.python3Packages.overrideScope (
              _: prev: {
                shapely = prev.shapely.override { geos = pkgs.geos.overrideAttrs { doCheck = false; }; };
              }
            )).pgcli;

          db = pkgs.writeShellApplication {
            name = "db";
            runtimeInputs = [
              pgcli
              pkgs.pspg
            ];
            text = ''
              pgcli "postgresql://$SUPER_USER:$SUPER_USER_PASSWORD@localhost:$DB_PORT/$DB_NAME"
            '';
          };

          hot-reload = pkgs.writeShellApplication {
            name = "hot-reload";
            runtimeInputs = [
              pkgs.fswatch
              pkgs.jq
              pkgs.postgresql_19
            ];
            text = pkgs.lib.strings.fileContents ./scripts/hot-reload.sh;
          };

          frontend-dev-shell = pkgs.callPackage ./frontend/shell.nix { };
          frontend-dist = pkgs.callPackage ./frontend { };

          openresty-dev-shell = pkgs.callPackage ./openresty/shell.nix { };
          openresty-package = pkgs.callPackage ./openresty/default.nix { frontendHtml = frontend-dist; };

          # CI script that runs our linters/static type checkers etc
          # You can run this locally in the same dev shell with `nix develop -c ci` or nix flake check -L which is how CI runs it as well!
          ci = pkgs.writeShellApplication {
            name = "ci";
            runtimeInputs = [
              nixfmt
              pkgs.ruff
            ];
            text = ''
              ruff format --check --diff tests nix
              ruff check tests nix/fake_listan.py
              nixfmt --check flake.nix nix/*.nix
            '';
          };

          nixfmt = pkgs.nixfmt;
        in
        {
          devShells.default = pkgs.mkShell {
            buildInputs = [
              # db
              import-prod
              db
              pkgs.sqitchPg

              # top-level
              pythonEnv
              pkgs.ruff
              pkgs.pyright
              hot-reload
              pkgs.bash-language-server
              pkgs.shellcheck

              ci

              pkgs.postgrest
            ];

            inputsFrom = [
              openresty-dev-shell
              frontend-dev-shell
            ];

            # source the .env file
            shellHook = ''
              set -a
              source .env
              set +a
            '';
          };

          packages = {
            frontend-dist = frontend-dist;
            openresty-receptdb = openresty-package;

            inherit (self.checks.${system}.default) driverInteractive;
          };

          formatter = nixfmt;

          checks.default = pkgs.testers.nixosTest {
            name = "receptdatabasen";
            nodes.server = {
              imports = [ self.nixosModules.default ];
              services.receptdatabasen = {
                enable = true;
                url = "http://localhost:1234";
                listanUrl = "http://listan.test:9000/api";
                environmentFile = pkgs.writeText "secrets" ''
                  JWT_SECRET=3ARDEfnJWEXlnJE0GRp5NRFUiLbuNZlF
                  COOKIE_SESSION_SECRET=SkNUZkQNePjYlOfBbLM641wqzFhi0I7u
                  IMAGE_SERVER_SECRET=fQGUNzfLgA6l5wMazvRcDJ2IuauIMSiR
                  LISTAN_JWT_SECRET=b6tWWsskVX6Id7LbqKWy6eHAiVumExzR
                '';
              };
              # sample users, cookies without https, and passkeys from a fake device
              systemd.services.receptdatabasen-db.environment = {
                DEVELOPMENT = "1";
                DISABLE_USER_VERIFICATION = lib.mkForce "1";
                RP_ID = lib.mkForce "'localhost'";
              };
              systemd.services.receptdatabasen.environment.DEVELOPMENT = "1";
              services.resolved.enable = true;
              networking.hosts."127.0.0.1" = [ "listan.test" ];
              systemd.services.listan = {
                wantedBy = [ "multi-user.target" ];
                script = "${pythonEnv}/bin/python3 ${./nix/fake_listan.py}";
              };
              virtualisation.memorySize = 2048;
            };
            testScript = ''
              passkeys = "${pythonEnv}/bin/pytest -p no:cacheprovider ${./tests/passkeys.py}"
              photo = "${pkgs.nixos-icons}/share/icons/hicolor/512x512/apps/nix-snowflake.png"
              ${builtins.readFile ./nix/integration_test.py}
            '';
          };

          # run the ci script as a check
          checks.ci = pkgs.runCommand "ci" { } ''
            # checks expects an out path , so we need to create it explicitly
            mkdir -p $out

            # copy over source to a temp dir so we can run the `ci` script self-contained
            # as nix flake check -L without changing the `ci` script itself
            # inspo https://github.com/numtide/treefmt-nix/blob/2fba33a182602b9d49f0b2440513e5ee091d838b/module-options.nix#L156
            PRJ=$TMP/receptdatabasen
            cp -r ${self} $PRJ
            chmod -R a+w $PRJ
            cd $PRJ

            ${ci}/bin/ci
            echo "✅ All CI checks passed!"
          '';

          process-compose."dev" =
            { config, ... }:
            {
              imports = [
                services-flake.processComposeModules.default
                # db is in its own module
                ./db/service.nix
              ];

              cli.options = {
                no-server = false;
              };

              settings.processes = {
                # since this is "dev" we use the dev versions
                postgrest = {
                  command = "postgrest";
                  depends_on."db".condition = "process_healthy";
                };
                openresty-receptdb = {
                  command = "op";
                  depends_on."db".condition = "process_healthy";
                  # Actually /live is more of a liveness probe than a readiness probe, but we keep it simple
                  # and only implement a liveness probe for now which is more than good enough for dev
                  # We have to call it a readiness probe though to make it work with process-compose - liveness doesn't
                  # allow us a specific state to depend on for hot-reload
                  readiness_probe = {
                    initial_delay_seconds = 1;
                    http_get = {
                      host = "localhost";
                      path = "/live";
                      port = 8081;
                    };
                  };
                };
                frontend.command = "(cd frontend; npm run start)";
                hot-reload = {
                  command = "hot-reload";
                  depends_on."postgrest".condition = "process_started";
                  depends_on."db".condition = "process_started";
                  depends_on."openresty-receptdb".condition = "process_healthy";
                };
              };
            };

        };
      flake.nixosModules.default =
        { lib, pkgs, ... }:
        {
          imports = [ ./nix/module.nix ];
          services.receptdatabasen.package =
            lib.mkDefault
              self.packages.${pkgs.stdenv.hostPlatform.system}.openresty-receptdb;
        };
    };
}
