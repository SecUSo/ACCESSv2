#!/bin/bash
# Builds the database dump for the read-only public instance from a production dump.
#
#   tools/make-readonly-dump.sh <input.sql.gz> <output.sql.gz>
#
# The input is loaded into a temporary MariaDB container, cleaned there and dumped again:
#  - DEFINER clauses and the old database name `secuso-access` are removed (they break the
#    import into a database with another name or without the original DB account)
#  - everything personal the public pages do not show is removed: e-mail addresses,
#    password hashes, session IPs, register dates, account status/admin flags, invite codes,
#    accounts without discussion posts and the admin-only suggestion data
#    (title, name and organization of post authors stay, they are shown at the posts)
#  - at the end, the application user is restricted to SELECT
#
# Environment (optional):
#   MARIADB_IMAGE  image for the temporary container, should match production (default mariadb:lts)
#   APP_DB         database name in production (default access)
#   APP_USER       application DB user in production (default access)
set -euo pipefail

IN=${1:?usage: $0 <input.sql.gz> <output.sql.gz>}
OUT=${2:?usage: $0 <input.sql.gz> <output.sql.gz>}
IMAGE=${MARIADB_IMAGE:-mariadb:lts}
APP_DB=${APP_DB:-access}
APP_USER=${APP_USER:-access}
NAME=accessv2-dumpprep-$$

docker run -d --rm --name "$NAME" -e MARIADB_ALLOW_EMPTY_ROOT_PASSWORD=1 \
    -e MARIADB_DATABASE="$APP_DB" "$IMAGE" >/dev/null
trap 'docker stop "$NAME" >/dev/null' EXIT

# TCP is only available once the final server runs (the init server uses skip-networking)
until docker exec "$NAME" mariadb -h127.0.0.1 -uroot -e 'SELECT 1' >/dev/null 2>&1; do sleep 1; done

zcat "$IN" \
    | sed -E -e 's/DEFINER=`[^`]+`@`[^`]+`//' -e 's/`secuso-access`\.//g' \
    | docker exec -i "$NAME" mariadb -uroot "$APP_DB"

docker exec -i "$NAME" mariadb -uroot "$APP_DB" <<'SQL'
-- Suggestion working data: only read by the admin area (contains user ids and free text).
-- suggestion_changelog stays, it is the public timeline on the scheme pages.
DELETE FROM auth_suggestions;
DELETE FROM auth_suggestions_classification;
DELETE FROM auth_suggestions_new_classes;
DELETE FROM auth_suggestions_subfeatures;
DELETE FROM classification_suggestion;
DELETE FROM classification_suggestion_values;
DELETE FROM subfeature_suggestion;

-- Accounts: only authors of discussion posts are shown (title, name, organization).
DELETE FROM users WHERE Id NOT IN (
    SELECT post_authorid FROM discuss_auth UNION SELECT post_authorid FROM discuss_feature
    UNION SELECT post_authorid FROM discuss_subfeature UNION SELECT post_authorid FROM discuss_thread_auth
    UNION SELECT post_authorid FROM discuss_thread_feature UNION SELECT post_authorid FROM discuss_thread_subfeature);
UPDATE users SET EMail = NULL, Password = NULL, Salt = '', SessionIpv4 = NULL,
    RegisterDate = NULL, AccountStatus = 'disabled', IsAdmin = 0;

DELETE FROM invite_codes;
SQL

{
    docker exec "$NAME" mariadb-dump -uroot --single-transaction --skip-dump-date "$APP_DB" \
        | sed -E -e 's/DEFINER=`[^`]+`@`[^`]+`//' -e '/^\/\*M!999999\\- enable the sandbox mode \*\//d'
    cat <<SQL

-- Read-only instance: the application user may only read.
REVOKE ALL PRIVILEGES ON \`$APP_DB\`.* FROM '$APP_USER'@'%';
GRANT SELECT ON \`$APP_DB\`.* TO '$APP_USER'@'%';
SQL
} | gzip > "$OUT"

echo "Written: $OUT"
