#!/usr/bin/env bash
# Revisa formato, análisis y todas las pruebas. Uso: tools/test.sh [server|app]; sin nada, las dos partes a la vez.
set -uo pipefail
cd "$(dirname "$0")/.."
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
SALIDAS="$(mktemp -d)"; trap 'rm -rf "$SALIDAS"' EXIT

revisar() { # nombre, carpeta, orden...
  local nombre="$1" carpeta="$2" inicio=$SECONDS; shift 2
  if (cd "$carpeta" && "$@") >"$SALIDAS/$nombre" 2>&1; then
    echo "✓ $nombre ($((SECONDS - inicio)) s)  $(grep -E 'Passed!|All tests passed' "$SALIDAS/$nombre" | sed 's/^ *//')"
  else
    cat "$SALIDAS/$nombre"; echo "✗ $nombre"; return 1
  fi
}

# Las dos del servidor van en orden porque comparten bin/ y obj/.
server() {
  if [ -z "${POS_PRUEBAS_PG:-}" ]; then tools/pg.sh || return 1; fi
  local mal=0
  revisar servidor-pruebas server dotnet test || mal=1
  revisar servidor-formato server dotnet format --no-restore --verify-no-changes || mal=1
  return $mal
}

app() {
  revisar app-paquetes app flutter pub get --enforce-lockfile || return 1
  local procesos=() mal=0
  revisar app-formato app dart format --output none --set-exit-if-changed lib test & procesos+=($!)
  revisar app-analisis app flutter analyze --no-pub & procesos+=($!)
  revisar app-pruebas app flutter test --no-pub & procesos+=($!)
  for p in "${procesos[@]}"; do wait "$p" || mal=1; done
  return $mal
}

case "${1:-todo}" in
  server) server ;;
  app) app ;;
  todo)
    server & s=$!; app & a=$!; mal=0
    wait $s || mal=1; wait $a || mal=1
    exit $mal ;;
  *) echo "Uso: tools/test.sh [server|app]"; exit 2 ;;
esac
