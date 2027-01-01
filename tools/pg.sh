#!/usr/bin/env bash
# Levanta un PostgreSQL solo de desarrollo y pruebas en localhost:54329 (usuario y base "pos", sin contraseña).
# Uso: tools/pg.sh [iniciar|parar]. Los datos son inventados: no usar para nada real.
set -euo pipefail
PUERTO=54329
BIN="$(ls -d /usr/lib/postgresql/*/bin | sort -V | tail -1)"
DATOS="/var/tmp/pos-pg-$(basename "$(dirname "$BIN")")"
# PostgreSQL no corre como root; en un contenedor se usa el usuario postgres.
como() { if [ "$(id -u)" = 0 ]; then (cd / && runuser -u postgres -- "$@"); else "$@"; fi; }

case "${1:-iniciar}" in
  iniciar) ;;
  parar) como "$BIN/pg_ctl" -D "$DATOS" -m fast stop; exit ;;
  *) echo "Uso: tools/pg.sh [iniciar|parar]"; exit 2 ;;
esac
if ! como test -f "$DATOS/PG_VERSION"; then
  como "$BIN/initdb" -D "$DATOS" -U pos -A trust -E UTF8 --locale=C.UTF-8 >/dev/null
fi
if ! como "$BIN/pg_ctl" -D "$DATOS" status >/dev/null; then
  como "$BIN/pg_ctl" -D "$DATOS" -w -l "$DATOS/servidor.log" \
    -o "-p $PUERTO -c listen_addresses=localhost -c unix_socket_directories=''" start >/dev/null
fi
psql -h localhost -p "$PUERTO" -U pos -d postgres -tAc "select 1 from pg_database where datname='pos'" | grep -q 1 \
  || createdb -h localhost -p "$PUERTO" -U pos pos
echo "PostgreSQL listo en localhost:$PUERTO"
