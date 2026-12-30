#!/bin/bash
# native.sh <folder> <group> <pack>   builds one group of native libraries with scripts/configure_frameworks.sh and packs what the app needs into <pack>/native.tar
# native.sh <folder> use <packs>      unpacks every group and lets the same script check them and make headers and generated sources
set -euo pipefail
root=$1; group=$2; pack=$3
cd "$root"
export CMAKE_POLICY_VERSION_MINIMUM=3.5 CARGO_PROFILE_RELEASE_STRIP=false
# The stamps of the libraries name the version of cargo, so every job uses the same one and not the newest of the image.
rustup toolchain install "$(sed -n 's/^channel *= *"\(.*\)"/\1/p' rust/rust-toolchain.toml)" --profile minimal --no-self-update
rustup default "$(sed -n 's/^channel *= *"\(.*\)"/\1/p' rust/rust-toolchain.toml)"

# The script always builds all libraries. This is a copy with fewer of them; everything else stays as it is.
part() {
    python3 -I - "$@" <<'PY'
import re, sys
from pathlib import Path
mode, libraries = sys.argv[1], sys.argv[2:]
text = Path("scripts/configure_frameworks.sh").read_text()
def names(which):
    return re.findall(r'"([^"]+)"', re.search(rf"declare -a {which}=\((.*?)\)", text)[1])
pairs = dict(zip(names("libs"), names("libname"), strict=True))
if mode == "use":
    libraries = list(pairs)
    text, count = re.subn(r'(?m)^sh "\$ROOT_DIR/scripts/time-step\.sh" (?:tlottie|tinyasr|litehtml-parser) .*\n', "", text)
    assert count == 3, count
else:
    text, count = re.subn(r'(?m)^sh "\$ROOT_DIR/scripts/time-step\.sh" (?:telegram-api|flat-serialization|lean-sync-core) .*\n', "", text)
    assert count == 3, count
    text, tail = text.split("DIRECTORY_PAIRS=(")
for which, values in (("libs", libraries), ("libname", [pairs[name] for name in libraries])):
    text = re.sub(rf"declare -a {which}=\(.*?\)", f"declare -a {which}=(" + " ".join(f'"{value}"' for value in values) + ")", text)
Path("scripts/ci-part.sh").write_text(text)
PY
    bash scripts/ci-part.sh
    rm scripts/ci-part.sh
}

if [ "$group" = use ]; then
    for file in "$pack"/*/native.tar; do tar -xf "$file"; rm "$file"; done
    part use 2>&1 | tee "$root.native.log" | grep -E '^(framework-stamp|build-timing|error)|error:' || { tail -80 "$root.native.log"; exit 1; }
    if grep -q '^framework-stamp:.*\(requires a rebuild\|repairing\)' "$root.native.log"; then echo "::warning title=Native libraries::a cached library did not match and was built again"; fi
    exit 0
fi

arm64="$(mktemp -d)/arm64.xcconfig"
echo 'ARCHS = arm64' > "$arm64"
log="$root.$group.log"
build() { part build "$@" >> "$log" 2>&1 || { grep -E 'error[: ]' "$log" | sort -u | head -40; tail -120 "$log"; exit 1; }; }
codecs=(OpenH264 OpenSSL libopus libvpx mozjpeg libwebp dav1d ffmpeg)
others=()
case $group in
    codecs)
        softwareupdate --install-rosetta --agree-to-license || true
        libraries=("${codecs[@]}" tde2e)
        # Mozjpeg takes a header from its x86_64 build.
        build mozjpeg
        XCODE_XCCONFIG_FILE="$arm64" build "${libraries[@]}" ;;
    webrtc)
        libraries=(webrtc)
        tar -xf "$pack/../codecs/native.tar"
        XCODE_XCCONFIG_FILE="$arm64" build "${codecs[@]}" webrtc
        [ "$(grep -c 'framework-stamp:.*requires a rebuild' "$log")" = 1 ] || { echo "the codecs were built again"; grep framework-stamp "$log"; exit 1; } ;;
    engines) libraries=(wallet-engine mtproto-engine); build "${libraries[@]}" ;;
    nova)
        libraries=(nova-engine speech-native); build "${libraries[@]}"
        for name in tlottie tinyasr litehtml-parser; do
            echo "=== $name" >> "$log"
            sh scripts/time-step.sh $name sh core-xprojects/$name/build.sh >> "$log" 2>&1 || { tail -80 "$log"; exit 1; }
        done
        others=(core-xprojects/{tlottie/build/libtlottie.a,tinyasr/build/libtinyasr.a,litehtml-parser/build/stamp} third-party/twidget/litehtml/html5/LiteHTMLParser.{xcframework,sha256}) ;;
esac
grep -E '^(framework-stamp|build-timing)' "$log"

. scripts/framework-inputs.sh
{
    for library in "${libraries[@]}"; do
        folder=$(framework_build_dir "$PWD" "$library")
        framework_required_outputs "$PWD" "$library"
        echo "$folder/.framework-stamp"
        find "$folder" -type f \( -name '*.h' -o -name '*.inc' -o -name manifest.sha256 \)
    done
    for other in "${others[@]+"${others[@]}"}"; do find "$PWD/$other" -type f; done
} | sed "s|^$PWD/||" | sort -u > "$root.files"
mkdir -p "$pack"
tar -cf "$pack/native.tar" -T "$root.files"
echo "$(wc -l < "$root.files") files, $(($(stat -f %z "$pack/native.tar") >> 20)) MB before compression"
