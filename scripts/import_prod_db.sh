#!/usr/bin/env bash
# import-prod <host> [--photos]: replace the local database with the live one, and get its photos
set -euo pipefail

host=$1
export PGHOST=localhost PGUSER=$SUPER_USER PGPORT=$DB_PORT
dump=$(mktemp)
trap 'rm "$dump"' EXIT

read -rsp "Password for sudo on $host: " password
# shellcheck disable=SC2029
as_root() { ssh "$host" "sudo -S -p '' $1" <<<"$password"; }

as_root "-u postgres pg_dump app" | sed "s/ OWNER TO postgres;$/ OWNER TO $SUPER_USER;/" >"$dump"
dropdb --force app
createdb app
psql app -1 -v ON_ERROR_STOP=1 -q -f "$dump"
psql app -1 -v ON_ERROR_STOP=1 -q <<SQL
insert into data.user (user_name, password) values ('alice', 'pass'), ('bob', 'pass');
select settings.set('origin', $ORIGIN), settings.set('rp_id', $RP_ID),
	settings.set('image_server_secret', '$IMAGE_SERVER_SECRET'), settings.set('jwt_secret', '$JWT_SECRET'),
	settings.set('disable_user_verification', 'true');
SQL

if [ "${2-}" = --photos ]; then
	mkdir -p "$FILE_UPLOAD_PATH/cache"
	as_root "tar c -C /var/lib/receptdatabasen --exclude=./cache ." | tar xf - -C "$FILE_UPLOAD_PATH"
fi
