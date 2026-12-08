#!/bin/sh
# Înainte de `serve`: creează sau actualizează contul de administrator PocketBase (superuser) din
# PB_ADMIN_EMAIL / PB_ADMIN_PASSWORD (din .env). .env e sursa adevărului: o parolă schimbată din admin
# revine la cea din .env la următoarea pornire.
#
# Doar pentru `serve`: comenzile de o singură dată (tar la restaurare, `superuser ...` manual) nu ating baza.
set -eu

if [ "${1:-}" = /pb/pocketbase ] && [ "${2:-}" = serve ] && [ -n "${PB_ADMIN_EMAIL:-}${PB_ADMIN_PASSWORD:-}" ]; then
  : "${PB_ADMIN_EMAIL:?PB_ADMIN_PASSWORD e setat, dar PB_ADMIN_EMAIL lipsește din .env}"
  : "${PB_ADMIN_PASSWORD:?PB_ADMIN_EMAIL e setat, dar PB_ADMIN_PASSWORD lipsește din .env}"
  /pb/pocketbase superuser upsert "$PB_ADMIN_EMAIL" "$PB_ADMIN_PASSWORD" \
    --dir=/pb/pb_data --migrationsDir=/pb/pb_migrations --automigrate=false
fi

exec "$@"
