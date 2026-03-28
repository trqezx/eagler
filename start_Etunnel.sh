#!/bin/sh

TUNNEL_NAME="eaglerserver"
FOLDER="/home/rxqtzx-byte/Eagler"

if ! command -v code &>/dev/null; then
  echo "[ERROR] 'code' CLI not found."
  exit 1
fi

if [ ! -d "$FOLDER" ]; then
  echo "[ERROR] Folder does not exist: $FOLDER"
  echo exit 1
fi

echo "Starting VS Code tunnel '${TUNNEL_NAME}' in ${FOLDER} ..."
cd "$FOLDER" || exit 1

exec code tunnel --name "$TUNNEL_NAME" --accept-server-license-terms
