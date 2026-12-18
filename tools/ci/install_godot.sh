#!/usr/bin/env bash
# Installs Godot + export templates for CI (Linux). Exports GODOT to $GITHUB_ENV.
set -euo pipefail
V="${GODOT_VERSION:-4.8}"
BASE="https://github.com/godotengine/godot-builds/releases/download/${V}-stable"
mkdir -p "$HOME/godot" && cd "$HOME/godot"
curl -fsSL -o g.zip "$BASE/Godot_v${V}-stable_linux.x86_64.zip"
unzip -q -o g.zip && chmod +x "Godot_v${V}-stable_linux.x86_64"
if [ "${WITH_TEMPLATES:-1}" = "1" ]; then
  curl -fsSL -o t.tpz "$BASE/Godot_v${V}-stable_export_templates.tpz"
  mkdir -p "$HOME/.local/share/godot/export_templates/${V}.stable"
  unzip -q -o t.tpz -d tpl && cp -r tpl/templates/* "$HOME/.local/share/godot/export_templates/${V}.stable/"
fi
echo "GODOT=$HOME/godot/Godot_v${V}-stable_linux.x86_64" >> "${GITHUB_ENV:-/dev/null}"
