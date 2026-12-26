#!/usr/bin/env bash
# The Orderly's quiet wheels, cut from the two recordings the game already has (nothing generated). Needs ffmpeg.
#   trolley_roll_soft.ogg   the roll with its top taken off (two poles at 1250 Hz), so no squeak is left in it. Three
#                           rounds of the loop go through the filter and the middle one is kept: the join stays whole.
#   trolley_squeak_1..3.ogg single squeaks out of the squeaking recording, without the roll under them.
# How loud each plays is in godot/client/trolley_sound.gd. Run from anywhere: bash assets_src/sfx/orderly/make_wheels.sh
set -euo pipefail
cd "$(dirname "$0")/../../../godot/assets/sfx/orderly"
out=(-ac 1 -ar 44100 -c:a libvorbis -b:a 80k -map_metadata -1 -fflags +bitexact -flags:a +bitexact)
ffmpeg -v error -y -i trolley_roll.ogg -af "aloop=loop=2:size=224910,lowpass=f=1250:p=2,atrim=start_sample=224910:end_sample=449820,asetpts=N/SR/TB" "${out[@]}" trolley_roll_soft.ogg
cut() { # name, from (s), length (s), gain (dB: the three takes even)
  ffmpeg -v error -y -i trolley_squeak.ogg -af "highpass=f=900:p=2,atrim=$2:$(awk "BEGIN{print $2+$3}"),asetpts=N/SR/TB,afade=t=in:d=0.015,afade=t=out:st=$(awk "BEGIN{print $3-0.08}"):d=0.08,volume=$4dB" "${out[@]}" "$1.ogg"
}
cut trolley_squeak_1 1.50 0.30 0
cut trolley_squeak_2 4.48 0.42 0
cut trolley_squeak_3 7.60 0.22 0
