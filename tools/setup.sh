#!/usr/bin/env bash
# Instala Flutter y .NET en un contenedor Ubuntu 24.04 limpio. Se puede correr varias veces.
set -euo pipefail
RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
source "$RAIZ/tools/versiones.env"
FLUTTER_DIR="${FLUTTER_DIR:-/opt/flutter-$FLUTTER_VERSION}"
SUDO=""; [ "$(id -u)" = 0 ] || SUDO=sudo

# .NET sale del archivo oficial de Ubuntu; lo demás es para compilar la app en Linux y probar con PostgreSQL.
faltan=()
for p in "$DOTNET_PAQUETE" postgresql clang cmake ninja-build pkg-config libgtk-3-dev \
  ca-certificates curl git unzip xz-utils; do
  [ "$(dpkg-query -W -f='${db:Status-Status}' "$p" 2>/dev/null)" = installed ] || faltan+=("$p")
done
if [ ${#faltan[@]} -gt 0 ]; then
  $SUDO apt-get update -qq
  $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends "${faltan[@]}" >/dev/null
fi

if [ ! -x "$FLUTTER_DIR/bin/flutter" ]; then
  tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
  curl -fsSL --retry 3 -o "$tmp/flutter.tar.xz" \
    "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz"
  echo "$FLUTTER_SHA256  $tmp/flutter.tar.xz" | sha256sum -c --quiet
  tar -xJf "$tmp/flutter.tar.xz" -C "$tmp"
  $SUDO mv -T "$tmp/flutter" "$FLUTTER_DIR"
fi
git config --global --get-all safe.directory | grep -qxF "$FLUTTER_DIR" \
  || git config --global --add safe.directory "$FLUTTER_DIR"
$SUDO ln -sf "$FLUTTER_DIR/bin/flutter" "$FLUTTER_DIR/bin/dart" /usr/local/bin/

flutter config --no-analytics >/dev/null
(cd "$RAIZ/app" && flutter pub get)
(cd "$RAIZ/server" && dotnet restore)
echo "Listo: $(flutter --version | head -1) y .NET $(cd "$RAIZ/server" && dotnet --version)"
