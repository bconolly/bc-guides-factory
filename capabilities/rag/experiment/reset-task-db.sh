#!/usr/bin/env bash
set -euo pipefail
if [ "$#" != 1 ] || [ "$1" != ragrun ]; then
  echo "usage: reset-task-db.sh ragrun (the only agent user it resets the task database for)" >&2
  exit 2
fi
[ "$(id -u)" = 0 ] || { echo "reset-task-db.sh: run as root" >&2; exit 1; }
cd /
clusters=$(pg_lsclusters --no-header)
if grep -qE '^16 +ragtasks ' <<<"$clusters"; then
  pg_dropcluster --stop 16 ragtasks
fi
pg_createcluster -p 5440 -e UTF8 --locale=C.UTF-8 16 ragtasks
pg_ctlcluster 16 ragtasks start
su postgres -c 'createuser -p 5440 --createdb --no-superuser --no-createrole ragrun'
su postgres -c 'createdb -p 5440 -O ragrun ragrun'
