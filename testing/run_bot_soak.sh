#!/usr/bin/env bash
# Play 100 rounds with three bots and a local client.
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"
engine=${1:-/workspace/game/nzportable64}
engine=$(cd "$(dirname "$engine")" && pwd)/$(basename "$engine")
assets=$(dirname "$engine")/nzp
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/nzp" "$work/qc"
# Compile in a scratch tree so a test-only progs.dat cannot be shipped.
cp -R bin progs source tools "$work/qc/"
cd "$work/qc"

# Keep the test progs, config and player data out of the game installation.
for asset in "$assets"/*; do
    case "${asset##*/}" in
        data|default.cfg|nzp.rc) cp -R "$asset" "$work/nzp/" ;;
        _cache|screenshots) ;;
        *.pk3|*.pak) ln -s "$asset" "$work/nzp/" ;;
        *) if [[ -d "$asset" ]]; then ln -s "$asset" "$work/nzp/"; fi ;;
    esac
done

run_game() {
    cp build/standard/progs.dat "$work/nzp/"
    (cd "$work" && "$engine" -basedir "$work" +vid_renderer headless "$@" +map nzp_warehouse) 2>&1 | tee "$work/game.log"
    if grep -Eiq 'Host_Error|bad builtin|Illegible server message|Program error|BOT_SOAK failed' "$work/game.log"; then
        exit 1
    fi
}

bash tools/qc-compiler-gnu.sh --bot-soak
run_game +cl_maxfps 5000 +host_framerate 0.066666 +sv_fastrounds 1 +sv_startround 1 +sv_botcount 3
awk '
    /^BOT_SOAK round / {
        if ($3 != ++round) { invalid = 1; exit 1 }
        swipes = $5
    }
    END { if (invalid || round != 100 || swipes <= 0) exit 1 }
' "$work/game.log"
echo "Bot squad reached round 100."
