# The whole app on one machine: Postgres, PostgREST and openresty, which also serves the frontend
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.receptdatabasen;
  user = "receptdatabasen";
  stateDir = "/var/lib/${user}";
  host = lib.last (lib.splitString "://" cfg.url);

  hardening = {
    User = user;
    EnvironmentFile = cfg.environmentFile;
    Restart = "on-failure";
    CapabilityBoundingSet = "";
    LockPersonality = true;
    NoNewPrivileges = true;
    PrivateDevices = true;
    PrivateTmp = true;
    ProtectControlGroups = true;
    ProtectHome = true;
    ProtectKernelModules = true;
    ProtectKernelTunables = true;
    ProtectSystem = "strict";
    RestrictAddressFamilies = [
      "AF_UNIX"
      "AF_INET"
    ];
    RestrictNamespaces = true;
    RestrictSUIDSGID = true;
    SystemCallArchitectures = "native";
  };
in
{
  options.services.receptdatabasen = {
    enable = lib.mkEnableOption "Receptdatabasen, on port 8081";

    package = lib.mkOption {
      type = lib.types.package;
      description = "openresty with the app's configuration and frontend.";
    };

    url = lib.mkOption {
      type = lib.types.str;
      example = "https://recept.example.com";
      description = "Where people find the app. Passkeys only work there.";
    };

    listanUrl = lib.mkOption {
      type = lib.types.str;
      default = "";
      example = "http://127.0.0.1:9000/api";
      description = "The API of the shopping list app.";
    };

    environmentFile = lib.mkOption {
      type = lib.types.path;
      description = "Sets JWT_SECRET, COOKIE_SESSION_SECRET, IMAGE_SERVER_SECRET and LISTAN_JWT_SECRET.";
    };
  };

  config = lib.mkIf cfg.enable {
    users.users.${user} = {
      isSystemUser = true;
      group = user;
    };
    users.groups.${user} = { };

    services.postgresql = {
      enable = true;
      package = pkgs.postgresql_19;
      extensions = ps: [ (ps.plpython3.withPackages (py: [ py.webauthn ])) ];
      ensureDatabases = [ "app" ];
      # PostgREST logs in as the role authenticator, without a password
      identMap = "${user} ${user} authenticator";
      authentication = "local app authenticator peer map=${user}";
    };

    systemd.services = {
      receptdatabasen-db = {
        description = "Create or migrate the recipe database";
        requires = [ "postgresql.target" ];
        after = [ "postgresql.target" ];
        path = [
          config.services.postgresql.finalPackage
          pkgs.sqitchPg
        ];
        environment = {
          DB_DIR = ../db/src;
          DB_USER = "authenticator";
          DB_ANON_ROLE = "anonymous";
          JWT_LIFETIME = "604860";
          RP_ID = "'${host}'";
          ORIGIN = "'${cfg.url}'";
          DISABLE_USER_VERIFICATION = "0";
          PGHOST = "/run/postgresql";
          SQITCH_FULLNAME = "Receptdatabasen";
          SQITCH_EMAIL = "receptdatabasen@localhost";
          TZ = "UTC";
        };
        script = ''
          missing() { [ "$(psql app -XAtc "select to_regnamespace('$1') is null")" = t ]; }
          migrate() { sqitch deploy "$@" --target db:pg:app --chdir ${../db}/migrations; }
          if missing api; then psql app -f "$DB_DIR/init.sql"; fi
          # a new database already has what the migrations do
          if missing sqitch; then migrate --log-only; fi
          migrate
        '';
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          User = "postgres";
          EnvironmentFile = cfg.environmentFile;
        };
      };

      receptdatabasen-rest = {
        description = "Recipe API";
        requires = [ "receptdatabasen-db.service" ];
        after = [ "receptdatabasen-db.service" ];
        environment = {
          PGRST_DB_URI = "postgresql://authenticator@/app?host=/run/postgresql";
          PGRST_DB_SCHEMAS = "api";
          PGRST_DB_ANON_ROLE = "anonymous";
          PGRST_DB_MAX_ROWS = "5000";
          PGRST_SERVER_HOST = "127.0.0.1";
          PGRST_SERVER_PORT = "3000";
        };
        script = "PGRST_JWT_SECRET=$JWT_SECRET exec ${lib.getExe pkgs.postgrest}";
        serviceConfig = hardening;
      };

      receptdatabasen = {
        description = "Receptdatabasen";
        wantedBy = [ "multi-user.target" ];
        requires = [ "receptdatabasen-rest.service" ];
        after = [ "receptdatabasen-rest.service" ];
        environment = {
          POSTGREST_HOST = "127.0.0.1";
          POSTGREST_PORT = "3000";
          COOKIE_SESSION_LIFETIME = "604800";
          FILE_UPLOAD_PATH = stateDir;
          LISTAN_API_URL = cfg.listanUrl;
          SITE_BASE_URL = cfg.url;
        };
        serviceConfig = hardening // {
          ExecStart = lib.getExe cfg.package;
          RuntimeDirectory = user;
          StateDirectory = [
            user
            "${user}/cache"
          ];
        };
      };
    };
  };
}
