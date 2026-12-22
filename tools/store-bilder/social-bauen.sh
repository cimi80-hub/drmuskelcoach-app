#!/bin/bash
# Baut den Social-Media-Clip: social-bauen.sh <de|en> <Arbeitsordner> <Ziel.mp4>
set -euo pipefail
H=$(cd "$(dirname "$0")" && pwd)
node "$H/social-1.5.js" "$1" "$2"; python3 "$H/clip-beat.py" 25 "$2/beat.wav"
ffmpeg -v error -y -framerate 30 -i "$2/f_$1/%04d.jpg" -i "$2/beat.wav" -vf "scale=in_range=full:out_range=tv,format=yuv420p" -c:v libx264 -preset medium -crf 18 -maxrate 12M -bufsize 20M -color_primaries bt709 -color_trc bt709 -colorspace bt709 -c:a aac -b:a 256k -ar 44100 -shortest -movflags +faststart "$3"
