#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "$0")"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
export HOME=$work
scripts=$HOME/.local/share/nautilus/scripts
mkdir -p "$scripts"
old='Convert MP4 to MOV and Delete MP4'
echo retired > "$scripts/$old"
echo retired > "$scripts/Resize JPG (Custom %)"
./deploy.sh --dry-run --with-jpeg --edition free
[[ ! -f "$HOME/.local/share/resolve-convert/defaults" ]]
./deploy.sh --cli-only --edition free --codec dnxhr-sq --proxy-codec dnxhr-lb
[[ -f "$scripts/$old" && ! -e "$scripts/Convert MP4 to MOV" ]]
[[ $("$HOME/.local/bin/resolve-convert" --show-settings) == 'free dnxhr-sq dnxhr-lb' ]]
if ./deploy.sh --edition free --codec copy; then exit 1; fi
if ./deploy.sh --edition free --proxy-codec h264; then exit 1; fi
if ./deploy.sh --edition invalid; then exit 1; fi
[[ -f "$scripts/$old" && ! -e "$HOME/.local/bin/resize-jpg" ]]
./deploy.sh --edition free --with-jpeg --dry-run
[[ $("$HOME/.local/bin/resolve-convert" --show-settings) == 'free dnxhr-sq dnxhr-lb' ]]
./install.sh --edition both
[[ -x "$scripts/Free - Convert MP4 to MOV" && ! -e "$HOME/.local/bin/resolve-convert-gui" ]]
[[ $("$HOME/.local/bin/resolve-convert" --show-settings) == 'both auto auto' ]]
./install.sh --edition studio
[[ ! -e "$scripts/Free - Convert MP4 to MOV" ]]
[[ -s "$HOME/.local/share/resolve-convert/retired/Resize JPG (Custom %)" ]]
[[ ! -e "$scripts/$old" && -s "$HOME/.local/share/resolve-convert/retired/$old" ]]
[[ -x "$HOME/.local/bin/resolve-convert" && ! -e "$HOME/.local/bin/resize-jpg" ]]
if compgen -G "$scripts/Resize JPG*" >/dev/null; then exit 1; fi
./deploy.sh --with-jpeg
[[ ! -e "$scripts/Resize JPG (Custom %)" && -x "$scripts/Resize JPG (Custom percent)" ]]
[[ -x "$HOME/.local/bin/resize-jpg" && -x "$scripts/Resize JPG to half size" ]]
./deploy.sh
[[ -x "$HOME/.local/bin/resize-jpg" && -x "$scripts/Resize JPG to half size" ]]
export PATH="$HOME/.local/bin:$PATH"
cat > "$HOME/.local/bin/notify-send" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "$HOME/notifications.log"
EOF
chmod +x "$HOME/.local/bin/notify-send"
export DISPLAY=:test
cat > "$HOME/.local/bin/zenity" <<'EOF'
#!/usr/bin/env bash
if [[ -n ${CANCEL_STAGE:-} ]]; then
    while IFS= read -r line; do
        if [[ $line == *"$CANCEL_STAGE"* ]]; then
            while [[ ! -f "$HOME/encoder.pid" ]]; do sleep 0.02; done
            exit 1
        fi
    done
else
    cat >> "$HOME/progress.log"
fi
EOF
chmod +x "$HOME/.local/bin/zenity"
cd "$work"

ffmpeg -v error -f lavfi -i testsrc2=size=320x180:rate=25:duration=1 \
    -f lavfi -i sine=duration=1:sample_rate=48000 -c:v libx264 -c:a aac \
    -timecode 01:02:03:00 'DJI test.MP4'
# Different tones make accidental reuse of master audio detectable.
ffmpeg -v error -i 'DJI test.MP4' -f lavfi -i sine=frequency=880:duration=1:sample_rate=48000 \
    -map 0:v:0 -map 1:a:0 -vf scale=160:90 -timecode 01:02:03:00 \
    -c:v libx264 -c:a aac -f mp4 'DJI test.LrF'
for name in missing mismatch broken; do cp 'DJI test.MP4' "$name.mp4"; done
ffmpeg -v error -f lavfi -i testsrc2=size=160x90:rate=30:duration=1 -c:v libx264 -f mp4 mismatch.LRF
echo invalid > broken.lrf
"$scripts/Convert MP4 to MOV and generate Proxy" 'DJI test.MP4' missing.mp4 mismatch.mp4 broken.mp4
probe() {
    ffprobe -v error -select_streams "$2" -show_entries "stream=$3" -of csv=p=0 "$1"
}
proxy='Proxy/DJI test.mov'
[[ $(probe "$proxy" v:0 codec_name,width) == h264,160 ]]
[[ $(probe "$proxy" a:0 codec_name) == pcm_s24le ]]
[[ $(probe "$proxy" v:0 nb_frames) == 25 ]]
audio_digest() {
    ffmpeg -v error -i "$1" -map 0:a:0 -c:a pcm_s24le -f hash -
}
[[ $(audio_digest "$proxy") == "$(audio_digest 'DJI test.LrF')" ]]
[[ $(audio_digest "$proxy") != "$(audio_digest 'DJI test.mov')" ]]
for name in missing mismatch broken; do
    [[ -s "$name.mp4" && -s "$name.mov" ]]
    [[ $(probe "Proxy/$name.mov" v:0 codec_name,width) == h264,320 ]]
done
[[ -s 'DJI test.LrF' && -s mismatch.LRF && -s broken.lrf ]]
if resolve-convert -d -- 'DJI test.MP4'; then exit 1; fi
cp 'DJI test.MP4' full.mp4
cp 'DJI test.LrF' full.LRF
resolve-convert --auto-proxy --full-verify -- full.mp4
[[ $(probe Proxy/full.mov v:0 codec_name,width) == h264,160 ]]
# Identical video and audio layout, different audio content: reject stale masters.
ffmpeg -v error -i full.mov -i Proxy/full.mov -map 0:v:0 -map 1:a:0 -c copy stale.mov
cp full.mp4 stale.mp4
if resolve-convert --full-verify --auto-proxy -- stale.mp4; then exit 1; fi
[[ ! -e Proxy/stale.mov ]]
# Pad with a sparse MP4 free box to test the size boundary without encoding 1 GB.
cp full.mp4 large.mp4
printf '\000\000\000\000free' >> large.mp4
truncate -s 1000000000 large.mp4
resolve-convert -- large.mp4 | grep -F '16 video samples.'
truncate -s 1000000001 large.mp4
resolve-convert --auto-proxy -- large.mp4 | grep -F '32 video samples.'
[[ -s Proxy/large.mov ]]
# Lower-rate LRF, with a gap in both timelines. The proxy must keep the gap.
ffmpeg -v error -f lavfi -i testsrc2=size=320x180:rate=60:duration=2 -i full.mp4 \
    -map 0:v -map 1:a -vf 'select=not(between(n\,12\,17))' -fps_mode passthrough -c:v libx264 -c:a copy fast.mp4
ffmpeg -v error -f lavfi -i testsrc2=size=160x90:rate=30:duration=2 \
    -vf 'select=not(between(n\,6\,8))' -fps_mode passthrough -c:v libx264 -f mp4 fast.LRF
"$scripts/Convert MP4 to MOV and generate Proxy" fast.mp4
[[ $(probe Proxy/fast.mov v:0 codec_name,width) == h264,160 ]]
[[ $(audio_digest Proxy/fast.mov) == "$(audio_digest fast.mov)" ]]
# The final LRF frame represents just one master frame on odd-length clips.
ffmpeg -v error -f lavfi -i testsrc2=size=320x180:rate=60:duration=1 -frames:v 59 -c:v libx264 odd.mp4
ffmpeg -v error -f lavfi -i testsrc2=size=160x90:rate=30:duration=1 -c:v libx264 -f mp4 odd.LRF
"$scripts/Convert MP4 to MOV and generate Proxy" odd.mp4
[[ $(probe Proxy/odd.mov v:0 width,nb_frames) == 160,59 ]]
# Free must not copy a camera codec into either a master or a proxy.
# Simulate a full filesystem without filling the test runner's actual disk.
cp full.mp4 nospace.mp4
printf '%s\n' '#!/bin/sh' 'echo Avail; echo 0' > "$HOME/.local/bin/df"
chmod +x "$HOME/.local/bin/df"
if resolve-convert --edition free -- nospace.mp4; then exit 1; fi
[[ ! -e nospace.mov && -s nospace.mp4 ]]
rm "$HOME/.local/bin/df"
cp full.mp4 free.mp4
cp full.LRF free.LRF
resolve-convert --edition free --full-verify --auto-proxy -- free.mp4
[[ $(probe free.mov v:0 codec_name,profile) == 'dnxhd,DNXHR HQ' ]]
[[ $(probe Proxy/free.mov v:0 codec_name,width) == prores,160 ]]
[[ $(audio_digest Proxy/free.mov) == "$(audio_digest free.mov)" ]]
if resolve-convert --edition free -- full.mp4; then exit 1; fi
ffmpeg -v error -f lavfi -i testsrc2=size=320x180:rate=25:duration=1 -pix_fmt yuv420p10le -c:v libx264 ten.mp4
resolve-convert --edition free -- ten.mp4
[[ $(probe ten.mov v:0 profile,pix_fmt) == 'DNXHR HQX,yuv422p10le' ]]
cp full.mp4 small.mp4
resolve-convert --edition free --codec dnxhr-sq --proxy-codec dnxhr-lb --master-proxy -- small.mp4
[[ $(probe small.mov v:0 profile) == 'DNXHR SQ' ]]
[[ $(probe Proxy/small.mov v:0 profile) == 'DNXHR LB' ]]
cp odd.mp4 freeodd.mp4
cp odd.LRF freeodd.LRF
resolve-convert --edition free --auto-proxy -- freeodd.mp4
[[ $(probe Proxy/freeodd.mov v:0 codec_name,width,nb_frames) == prores,160,59 ]]
# One missing frame: build LRFs from the odd and even master pictures.
ffmpeg -v error -f lavfi -i testsrc2=size=320x180:rate=60 -frames:v 121 \
    -timecode 01:02:03:02 -c:v libx264 -crf 12 shifted.mp4
for side in start stop; do
    parity=0
    if [[ $side == start ]]; then parity=1; fi
    ffmpeg -v error -i shifted.mp4 -map 0:v:0 -vf "select=eq(mod(n\\,2)\\,$parity),setpts=N/(30*TB),scale=160:90:flags=area" \
        -r 30 -frames:v 60 -c:v libx264 -crf 12 -timecode 01:02:03:04 -f mp4 "$side.LRF"
    [[ $(resolve-lrf-alignment shifted.mp4 "$side.LRF" 60 121) == "$side" ]]
done
cp start.LRF shifted.LRF
"$scripts/Convert MP4 to MOV and generate Proxy" shifted.mp4
[[ $(probe Proxy/shifted.mov v:0 width,nb_frames) == 160,121 ]]
# Same two-label discrepancy but the master frame count is exactly twice the LRF.
ffmpeg -v error -i shifted.mp4 -frames:v 120 -c:v libx264 -crf 12 -timecode 01:02:03:02 even.mp4
cp start.LRF even.LRF
resolve-convert --progress-lines --no-hardware --auto-proxy -- even.mp4 > even.log
[[ $(probe Proxy/even.mov v:0 width,nb_frames) == 160,120 ]]
grep -q '^# .*LRF H.264 proxy' even.log
grep -qx 100 even.log
if grep -qvE '^(# |[0-9]+$)' even.log; then exit 1; fi
# Still images give no evidence for choosing which end to pad.
ffmpeg -v error -f lavfi -i color=size=320x180:rate=60 -frames:v 121 -c:v libx264 still.mp4
ffmpeg -v error -f lavfi -i color=size=160x90:rate=30 -frames:v 60 -c:v libx264 -f mp4 still.LRF
resolve-convert --auto-proxy -- still.mp4
[[ $(probe Proxy/still.mov v:0 width,nb_frames) == 320,121 ]]
cp fast.mp4 original.mp4
cp fast.LRF original.LRF
"$scripts/Convert MP4 to MOV and generate Proxy from Master" original.mp4
[[ $(probe Proxy/original.mov v:0 codec_name,width) == h264,320 ]]
[[ $(audio_digest Proxy/original.mov) == "$(audio_digest original.mov)" ]]
grep -q 'LRF H.264 proxy' progress.log
grep -q 'Master H.264 proxy (no matching LRF)' progress.log
grep -qx '100' progress.log
cp missing.mov third.MOV
"$scripts/Generate Proxy from MOV" third.MOV
[[ $(probe Proxy/third.MOV v:0 codec_name) == prores ]]
if "$scripts/Convert MP4 to MOV" nonexistent.mp4; then exit 1; fi
grep -q 'Last error: nonexistent.mp4' progress.log
[[ ! -e notifications.log ]]
"$scripts/Convert MOV to MP4" third.MOV
[[ $(probe third.mp4 v:0 codec_name) == h264 ]]
[[ $(probe third.mp4 a:0 codec_name) == aac ]]

# Ubuntu releases ship either ImageMagick 6 or 7.
if command -v magick >/dev/null; then
    magick -size 100x80 xc:red 'sample image.JPG'
    identify_cmd=(magick identify)
else
    convert -size 100x80 xc:red 'sample image.JPG'
    identify_cmd=(identify)
fi
"$scripts/Resize JPG to half size" 'sample image.JPG'
[[ $("${identify_cmd[@]}" -format '%wx%h' 'sample image_50pct.JPG') == 50x40 ]]
# Simulate a slow encoder and a user cancelling after the temporary file exists.
export REAL_FFMPEG
REAL_FFMPEG=$(command -v ffmpeg)
cat > "$HOME/.local/bin/ffmpeg" <<'EOF'
#!/usr/bin/env bash
if [[ ${!#} == */output.mov && -n ${TEST_ETA:-} ]]; then
    printf 'out_time_us=500000\nspeed=N/A\nprogress=continue\n'
    printf 'out_time_us=627900\nspeed= 0.0001x\nprogress=continue\n'
    exec "$REAL_FFMPEG" "$@"
fi
if [[ ${!#} == */output.mov || ${!#} == */generated.mov ]]; then
    echo partial > "${!#}"
    echo "$$" > "$HOME/encoder.pid"
    exec sleep 20
fi
exec "$REAL_FFMPEG" "$@"
EOF
chmod +x "$HOME/.local/bin/ffmpeg"
cp full.mp4 eta.mp4
TEST_ETA=1 "$scripts/Convert MP4 to MOV" eta.mp4
grep -A1 'eta.mp4.*01:02:01 left in step' progress.log | grep -qx 62
cp full.mp4 cancel.mp4
cp full.mp4 later.mp4
for stage in 'Original MP4' 'Master H.264 proxy'; do
    rc=0
    CANCEL_STAGE="$stage" timeout 10 "$scripts/Convert MP4 to MOV and generate Proxy from Master" \
        cancel.mp4 later.mp4 || rc=$?
    [[ $rc == 130 && -s cancel.mp4 && ! -e later.mov && ! -e Proxy/cancel.mov ]]
    [[ ! -d /proc/$(cat encoder.pid) ]]
    [[ -z $(find . -name '.resolve-*') ]]
    rm encoder.pid
    if [[ $stage == 'Original MP4' ]]; then
        [[ ! -e cancel.mov ]]
        cp full.mov cancel.mov
    else
        cmp full.mov cancel.mov
    fi
done
echo 'Smoke tests passed.'
