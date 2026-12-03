#!/usr/bin/env bash
# Builds a slim, LGPL-only FFmpeg for Extract Audio: only what is needed to
# open the supported video types and save their sound.
#
# Run from the MSYS2 UCRT64 shell (C:\Users\USER\msys64\ucrt64.exe). One-off setup:
#   pacman -S --needed make diffutils mingw-w64-ucrt-x86_64-gcc \
#     mingw-w64-ucrt-x86_64-nasm mingw-w64-ucrt-x86_64-lame mingw-w64-ucrt-x86_64-zlib
#   bash tools/build-ffmpeg.sh
#
# Output: ffmpeg/ffmpeg.exe (next to Install.cmd), its licence and BUILD-INFO.txt.
# The installer copies that folder; ExtractAudio.ps1 looks for ffmpeg\ffmpeg.exe beside itself.
set -euo pipefail

FFMPEG_VERSION="${FFMPEG_VERSION:-9.1}"
# FFmpeg release signing key (https://ffmpeg.org/ffmpeg-devel.asc)
FFMPEG_KEY="FCF986EA15E6E293A5644F10B4322F04D67658D8"

HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="$HERE/../ffmpeg"
WORK="${WORK:-$HOME/ffbuild}"      # no spaces: FFmpeg's configure dislikes them
JOBS="${JOBS:-$(nproc)}"

[ "${MSYSTEM:-}" = "UCRT64" ] || { echo "Run this from the MSYS2 UCRT64 shell."; exit 1; }
mkdir -p "$WORK" "$OUT"
cd "$WORK"

# 1. Source, checked against FFmpeg's release key
tarball="ffmpeg-$FFMPEG_VERSION.tar.xz"
[ -f "$tarball" ] || curl -sSfLO "https://ffmpeg.org/releases/$tarball"
[ -f "$tarball.asc" ] || curl -sSfLO "https://ffmpeg.org/releases/$tarball.asc"
export GNUPGHOME="$WORK/gnupg"; mkdir -p "$GNUPGHOME"; chmod 700 "$GNUPGHOME"
gpg --batch --list-keys "$FFMPEG_KEY" >/dev/null 2>&1 || {
    curl -sSf https://ffmpeg.org/ffmpeg-devel.asc | gpg --batch --import 2>/dev/null; }
gpg --batch --status-fd 1 --verify "$tarball.asc" "$tarball" 2>/dev/null \
    | grep -q "VALIDSIG $FFMPEG_KEY" || { echo "Signature check FAILED for $tarball"; exit 1; }
echo "Source signature OK ($tarball)"
rm -rf "ffmpeg-$FFMPEG_VERSION" build
tar -xf "$tarball"
mkdir build && cd build

join() { local IFS=,; echo "$*"; }

# 2. What goes in. Containers: the video types on the right-click menu.
DEMUXERS=(mov matroska avi asf flv mpegts mpegps mxf)
# Sound formats found inside those videos (decoded only for MP3/WAV/fallback)
DECODERS=(aac aac_latm ac3 eac3 dca truehd mlp mp1 mp2 mp3 mp1float mp2float mp3float
    flac opus vorbis alac wmav1 wmav2 wmapro wmalossless amrnb amrwb s302m
    adpcm_ima_qt adpcm_ima_wav adpcm_ms adpcm_swf nellymoser speex
    pcm_s8 pcm_u8 pcm_s16le pcm_s16be pcm_s24le pcm_s24be pcm_s32le pcm_s32be
    pcm_f32le pcm_f32be pcm_f64le pcm_f64be pcm_alaw pcm_mulaw pcm_bluray pcm_dvd)
# Output sound formats: MP3, FLAC (lossless fallback), WAV
ENCODERS=(libmp3lame flac pcm_s16le pcm_s24le pcm_s32le pcm_f32le pcm_f64le)
# Output files, incl. untouched copies (.m4a .mp3 .mp2 .opus .ogg .flac .ac3 .eac3 .dts .thd .wma .wav)
MUXERS=(ipod mp4 mov mp3 mp2 wav w64 flac ogg opus ac3 eac3 dts truehd asf matroska null)
PARSERS=(aac aac_latm ac3 dca mlp mpegaudio flac opus vorbis h264 hevc mpegvideo mpeg4video vc1)
FILTERS=(aformat aresample anull acopy null format pan)

"../ffmpeg-$FFMPEG_VERSION/configure" \
    --prefix="$WORK/out" --arch=x86_64 --target-os=mingw32 \
    --enable-static --disable-shared --pkg-config=false --extra-ldflags=-static \
    --extra-libs="-lmpg123 -lshlwapi" \
    --disable-everything --disable-autodetect --disable-network \
    --disable-doc --disable-debug --disable-ffplay --disable-ffprobe \
    --disable-avdevice --disable-swscale \
    --enable-w32threads --enable-zlib --enable-libmp3lame \
    --enable-protocol=file,pipe --enable-bsfs \
    --enable-demuxer="$(join "${DEMUXERS[@]}")" \
    --enable-decoder="$(join "${DECODERS[@]}")" \
    --enable-encoder="$(join "${ENCODERS[@]}")" \
    --enable-muxer="$(join "${MUXERS[@]}")" \
    --enable-parser="$(join "${PARSERS[@]}")" \
    --enable-filter="$(join "${FILTERS[@]}")"

make -j"$JOBS"
strip ffmpeg.exe

# 3. Must not need any DLL that is not part of Windows
deps=$(objdump -p ffmpeg.exe | awk '/DLL Name/ {print tolower($3)}' | sort -u)
bad=$(echo "$deps" | grep -vE '^(kernel32|user32|advapi32|shell32|ole32|bcrypt|msvcrt|ucrtbase|ws2_32|shlwapi|psapi|api-ms-win-[a-z0-9-]+)\.dll$' || true)
[ -z "$bad" ] || { echo "Unexpected DLL dependencies:"; echo "$bad"; exit 1; }

# 4. Copy out with licences and a record of how it was built
rm -f "$OUT/ffprobe.exe"
cp ffmpeg.exe "$OUT/"
cp "../ffmpeg-$FFMPEG_VERSION/COPYING.LGPLv2.1" "$OUT/"
{
    echo "FFmpeg $FFMPEG_VERSION, slim LGPL build for Extract Audio"
    echo "Source: https://ffmpeg.org/releases/$tarball (signature checked)"
    echo "Built: $(date -u +%Y-%m-%d) with $(gcc --version | head -1)"
    echo "Includes LAME (libmp3lame, LGPL), mpg123 (LGPL, needed by MSYS2's LAME) and zlib, linked statically."
    echo "Windows DLLs used: $(echo $deps)"
    echo
    ./ffmpeg.exe -hide_banner -buildconf
} > "$OUT/BUILD-INFO.txt"

ls -l "$OUT"
echo "Done: $OUT"
