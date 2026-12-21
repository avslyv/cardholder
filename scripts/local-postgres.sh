#!/bin/sh
# A private cluster for this checkout, isolated from the system database.
set -eu
umask 077
cd "$(dirname "$0")/.."
data="$PWD/.build/postgres"
export PGHOST="$data" PGPORT=15438 PGUSER=cardholder
unset PGSERVICE PGDATABASE PGHOSTADDR PGOPTIONS
case "$1" in
  up)
    if [ ! -f "$data/PG_VERSION" ]; then
      initdb -D "$data" -U "$PGUSER" --encoding=UTF8 --locale=C \
        --auth-local=trust --auth-host=reject
    fi
    if ! pg_ctl -D "$data" status >/dev/null; then
      pg_ctl -D "$data" -l "$data/server.log" \
        -o "-h '' -k '$PGHOST' -p $PGPORT" -w start
    fi
    if [ "$(psql -XAt -d postgres -v ON_ERROR_STOP=1 -c "SELECT 1 FROM pg_database WHERE datname='cardholder'")" != 1 ]; then
      createdb cardholder
    fi
    ;;
  down)
    if [ -f "$data/PG_VERSION" ] && pg_ctl -D "$data" status >/dev/null; then
      pg_ctl -D "$data" -m fast -w stop
    fi
    ;;
  *) echo "usage: $0 up|down" >&2; exit 2 ;;
esac
