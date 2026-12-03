#!/bin/sh
# Kill TCP connections to the Terraria server that have been silent too long.
#
# Scanners/bots open a connection, send a handshake and then go quiet. Vanilla
# Terraria never times them out, so each one holds a player slot forever and
# the server eventually reports "This server is full". Real players send
# packets continuously, so a long receive silence means a dead/bot connection.
#
# Needs root (ss -K requires CAP_NET_ADMIN). Install via /etc/cron.d, e.g.:
#   */5 * * * * root /home/gamer/git/terraria-server/kill-idle-conns.sh
#
# Env: PORT (default 7777), MAX_IDLE_SEC (default 300), DRY_RUN=1 to only print.

PORT=${PORT:-7777}
MAX_IDLE_SEC=${MAX_IDLE_SEC:-300}

ss -tniH state established "( sport = :$PORT )" |
awk -v max_ms="$((MAX_IDLE_SEC * 1000))" '
    /^[0-9]/ { peer = $4; next }           # connection line: recv-q send-q local peer
    peer != "" {
        if (match($0, /lastrcv:[0-9]+/)) {
            idle = substr($0, RSTART + 8, RLENGTH - 8)
            if (idle + 0 > max_ms) print peer, int(idle / 1000)
        }
        peer = ""
    }
' |
while read -r peer idle_sec; do
    ip=${peer%:*}
    p=${peer##*:}
    msg="killing idle connection $peer on :$PORT (silent ${idle_sec}s)"
    if [ "${DRY_RUN:-0}" = 1 ]; then
        echo "DRY_RUN: $msg"
    else
        logger -t terraria-idle-kill "$msg"
        ss -K state established dst "$ip" "( sport = :$PORT and dport = :$p )" >/dev/null
    fi
done
