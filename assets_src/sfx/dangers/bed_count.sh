#!/bin/bash
# The bed count's sounds (godot/assets/sfx/dangers/bed_count/*.ogg), made from recordings the game already has and nothing
# else: no service, nothing downloaded. Needs ffmpeg. Run from the checkout root:  bash assets_src/sfx/dangers/bed_count.sh
#   curtain  the rings run along the rail, the cloth after them     (the tray's instruments, quickened; the gown)
#   breathe  somebody asleep, 4 s, over and over                    (the player's own winded breath, slowed and dulled)
#   stir     the warning: a breath that catches, fingers on a rail  (the same breath, quick and thin; the prison's bunk)
#   lunge    the frame is thrown and a hoarse gasp with it          (a far door's slam, the bunk, the breath, deepened)
#   hit      an arm on a body                                       (a thud, the gown)
#   stamp    the stamp on the chart                                 (a thud, quickened; paper)
# None of it is the Orderly's voice or its trolley, so nothing here says that the Orderly is near.
# Loudness by assets/sfx/MIX.md against the voice (V = -16.1 LUFS): each file is brought to its line below, peaks to -2 dB.
set -e
S=godot/assets/sfx; O=$S/dangers/bed_count; mkdir -p $O; W=$(mktemp -d)
P() { echo "aformat=channel_layouts=mono,aresample=44100,asetrate=44100*$1,aresample=44100"; }   # played at another speed
# make <name> <LUFS> <inputs...> -- <filter ending in [o]>
make() {
	n=$1; l=$2; shift 2; in=(); while [ "$1" != "--" ]; do in+=(-i "$S/$1.ogg"); shift; done; shift
	ffmpeg -v error -y "${in[@]}" -filter_complex "$1" -map "[o]" -ac 1 -ar 44100 $W/$n.wav
	# Short files are measured over three of themselves in a row: the meter needs its windows filled.
	i=$(ffmpeg -hide_banner -nostats -stream_loop 5 -i $W/$n.wav -af ebur128 -f null - 2>&1 | grep "I:" | tail -1 | awk '{print $2}')
	g=$(awk "BEGIN{print $l - ($i)}")
	ffmpeg -v error -y -i $W/$n.wav -af "volume=${g}dB,alimiter=limit=0.79:level=false:attack=1:release=60" -c:a libvorbis -q:a 4 -map_metadata -1 -bitexact $O/$n.ogg
	echo "$n: $i LUFS as cut, $l asked, $(stat -c %s $O/$n.ogg) bytes"
}
make curtain -22.1 orderly/instruments orderly/gown search/drawer_1 -- "[0]$(P 1.6),atrim=0.05:0.95,asetpts=PTS-STARTPTS,highpass=f=1200,afade=t=in:d=0.04,afade=t=out:st=0.55:d=0.35,volume=0.6[a];[1]$(P 1.35),atrim=0:1.1,volume=1.5,afade=t=out:st=0.7:d=0.4[b];[2]$(P 1.5),atrim=0:0.7,highpass=f=300,volume=0.5[c];[a][b][c]amix=inputs=3:normalize=0:duration=longest[o]"
make breathe -28.0 player/breath_winded -- "[0]$(P 0.62),atrim=0.0:4.0,asetpts=PTS-STARTPTS,lowpass=f=1500,highpass=f=140,volume='0.12+0.88*pow(sin(PI*t/2),2)':eval=frame,afade=t=in:d=0.2,afade=t=out:st=3.7:d=0.3,apad=whole_dur=4[o]"
make stir -18.6 player/breath_winded prison/bunk -- "[0]$(P 1.22),atrim=0:1.0,asetpts=PTS-STARTPTS,highpass=f=420,volume='0.25+0.75*pow(abs(sin(PI*4*t)),0.7)':eval=frame,afade=t=out:st=0.92:d=0.08[a];[1]$(P 0.92),silenceremove=start_periods=1:start_threshold=-40dB,atrim=0:0.55,asetpts=PTS-STARTPTS,volume=1.1,afade=t=out:st=0.3:d=0.25,adelay=430[b];[a][b]amix=inputs=2:normalize=0:duration=longest,atrim=0:1.05[o]"
make lunge -13.4 clinic/slam_2 prison/bunk player/breath_winded orderly/gown -- "[0]$(P 1.25),silenceremove=start_periods=1:start_threshold=-30dB,atrim=0:1.2,asetpts=PTS-STARTPTS,volume=0.9[a];[1]$(P 0.8),silenceremove=start_periods=1:start_threshold=-40dB,atrim=0:1.2,asetpts=PTS-STARTPTS,volume=1.3[b];[2]$(P 0.70),atrim=0.1:1.3,asetpts=PTS-STARTPTS,acrusher=bits=6:mix=0.35,volume=2.6,afade=t=in:d=0.02,afade=t=out:st=0.5:d=0.7[c];[3]$(P 1.4),atrim=0:1.0,volume=1.4[d];[a][b][c][d]amix=inputs=4:normalize=0:duration=longest,afade=t=out:st=0.9:d=0.5,atrim=0:1.4[o]"
make hit -21.0 orderly/thud orderly/gown -- "[0]$(P 1.1),volume=1.3[a];[1]$(P 1.7),atrim=0:0.5,afade=t=out:st=0.2:d=0.3[b];[a][b]amix=inputs=2:normalize=0:duration=longest,atrim=0:0.6[o]"
make stamp -21.0 orderly/thud search/paper -- "[0]$(P 1.75),volume=1.4[a];[1]$(P 1.2),atrim=0:0.6,volume=0.6,afade=t=out:st=0.3:d=0.3[b];[a][b]amix=inputs=2:normalize=0:duration=longest,atrim=0:0.7[o]"
rm -r $W
