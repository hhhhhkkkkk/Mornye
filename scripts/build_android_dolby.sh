#!/usr/bin/env bash
# Prepare the audio-only Media3 FFmpeg renderer (Dolby AC-3/E-AC-3/AC-4).
#
# The FFmpeg fork this used to build from (ferrellsl/ffmpeg-ac4) was deleted
# upstream, so the native library is now the prebuilt libffmpegJNI.so from
# the fa15 build, vendored under scripts/prebuilt/. The Media3 Java sources
# are still fetched and patched as before.
set -euo pipefail

output=$1
ndk=$2
media3=$3
shift 3
script_dir=$(cd "$(dirname "$0")" && pwd)
work="$output/work"
java="$output/java/androidx/media3/decoder/ffmpeg"
mkdir -p "$work" "$java"

fetch() {
    local url=$1 dest=$2 expected=$3
    if [[ ! -f "$dest" ]] || [[ "$(shasum -a 256 "$dest" | cut -d' ' -f1)" != "$expected" ]]; then
        curl -fLsS --retry 3 "$url" -o "$dest.part"
        [[ "$(shasum -a 256 "$dest.part" | cut -d' ' -f1)" == "$expected" ]] || {
            echo "Checksum mismatch for $url" >&2
            exit 1
        }
        mv "$dest.part" "$dest"
    fi
}

base="https://raw.githubusercontent.com/androidx/media/$media3/libraries/decoder_ffmpeg/src/main"
while read -r hash name; do
    fetch "$base/java/androidx/media3/decoder/ffmpeg/$name" "$work/$name" "$hash"
    cp "$work/$name" "$java/$name"
done <<'FILES'
64b5ff45fd9f60b6775d542bda141698e5d32cacdd04ddd96141e86f2c0a51f8 FfmpegAudioDecoder.java
230bcaef26ddd233f7f2ac0cdd7a5896d98e7d8dd8d4c9b2ea1942c483b05c48 FfmpegAudioRenderer.java
9e73968d0802b2d7f8add911ec4dc5a6e621777e997eca74332e173c5463ad7a FfmpegDecoderException.java
a0843232be53210aefe97d8bc0a0268ac781cc7ce72e2d47bf42cd07f8048880 FfmpegLibrary.java
FILES
patch -s -d "$java" -p0 < "$script_dir/media3_ac4.patch"

for abi in "$@"; do
    prebuilt="$script_dir/prebuilt/$abi/libffmpegJNI.so"
    if [[ ! -f "$prebuilt" ]]; then
        echo "No prebuilt libffmpegJNI.so for $abi" >&2
        exit 1
    fi
    mkdir -p "$output/jni/$abi"
    cp "$prebuilt" "$output/jni/$abi/libffmpegJNI.so"
done
