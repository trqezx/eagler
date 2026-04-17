#!/bin/bash

# UUIDs
RATON_UUID="a9605132-b09a-3f92-9298-62339d1e8f40"
H5ATI_UUID="cffdbfd7-3699-30c0-94ee-300f516fb315"

PLAYERDATA="$HOME/Mserver/server/world/playerdata"
STATS="$HOME/Mserver/server/world/stats"
ADVANCEMENTS="$HOME/Mserver/server/world/advancements"

# Get last modified time of each playerdata file
RATON_FILE="$PLAYERDATA/$RATON_UUID.dat"
H5ATI_FILE="$PLAYERDATA/$H5ATI_UUID.dat"

if [ ! -f "$RATON_FILE" ] && [ ! -f "$H5ATI_FILE" ]; then
    echo "[ERROR] Neither playerdata file found. Have either of them joined before?"
    exit 1
fi

if [ ! -f "$RATON_FILE" ]; then
    echo "[INFO] No raton data found, nothing to sync."
    exit 0
fi

if [ ! -f "$H5ATI_FILE" ]; then
    echo "[INFO] No h5a_ti data found, copying raton -> h5a_ti."
    NEWER="raton"
else
    RATON_TIME=$(stat -c %Y "$RATON_FILE")
    H5ATI_TIME=$(stat -c %Y "$H5ATI_FILE")

    if [ "$RATON_TIME" -gt "$H5ATI_TIME" ]; then
        NEWER="raton"
    else
        NEWER="h5a_ti"
    fi
fi

echo "[INFO] Last played as: $NEWER"
echo "[INFO] Syncing data..."

if [ "$NEWER" = "raton" ]; then
    SRC="$RATON_UUID"
    DST="$H5ATI_UUID"
else
    SRC="$H5ATI_UUID"
    DST="$RATON_UUID"
fi

# Sync playerdata
if [ -f "$PLAYERDATA/$SRC.dat" ]; then
    cp "$PLAYERDATA/$SRC.dat" "$PLAYERDATA/$DST.dat"
    echo "[OK] playerdata synced ($NEWER -> other)"
fi

# Sync stats
if [ -f "$STATS/$SRC.json" ]; then
    cp "$STATS/$SRC.json" "$STATS/$DST.json"
    echo "[OK] stats synced"
fi

# Sync advancements
if [ -f "$ADVANCEMENTS/$SRC.json" ]; then
    cp "$ADVANCEMENTS/$SRC.json" "$ADVANCEMENTS/$DST.json"
    echo "[OK] advancements synced"
fi

echo "[DONE] Sync complete. Both players now share the same data."
