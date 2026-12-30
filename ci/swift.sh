#!/bin/bash
# swift.sh tests|pictures: Swift from swift.org with its signature checked, and on Linux the libraries of the window.
set -euo pipefail
swift=6.4.4
site="https://download.swift.org/swift-$swift-release"
cd "$RUNNER_TEMP"
if [ "$RUNNER_OS" = Linux ]; then
    sudo apt-get update -q > /dev/null
    packages="clang-18 lld-18 pkg-config libcurl4-openssl-dev libxml2-dev libglib2.0-dev zlib1g-dev"
    [ "$1" = tests ] || packages+=" libasound2-dev libpulse-dev libpipewire-0.3-dev libgbm-dev libdrm-dev libegl-dev libgl-dev libx11-dev libx11-xcb-dev
        libxcomposite-dev libxdamage-dev libxext-dev libxfixes-dev libxrandr-dev libxtst-dev libxcb-randr0-dev libxcb-xfixes0-dev libwayland-dev libfontconfig-dev
        libfreetype-dev libxkbcommon-dev libxkbcommon-x11-dev libxcb1-dev libwebkit2gtk-4.1-dev mesa-vulkan-drivers fonts-dejavu-core"
    sudo apt-get install -y -q --no-install-recommends $packages > /dev/null
    name="swift-$swift-RELEASE-ubuntu24.04"
    curl -fsSL --retry 5 -O "$site/ubuntu2404/swift-$swift-RELEASE/$name.tar.gz" -O "$site/ubuntu2404/swift-$swift-RELEASE/$name.tar.gz.sig"
    curl -fsSL --compressed --retry 5 https://www.swift.org/keys/all-keys.asc | gpg --quiet --import
    gpg --verify "$name.tar.gz.sig" "$name.tar.gz"
    mkdir swift && tar xzf "$name.tar.gz" -C swift --strip-components=1 && rm "$name.tar.gz"
    echo "$RUNNER_TEMP/swift/usr/bin" >> "$GITHUB_PATH"; export PATH="$RUNNER_TEMP/swift/usr/bin:$PATH"
else
    curl -fsSL --retry 5 -o swift.exe "$site/windows10/swift-$swift-RELEASE/swift-$swift-RELEASE-windows10.exe"
    powershell -NoProfile -Command '
        $ErrorActionPreference = "Stop"
        $s = Get-AuthenticodeSignature swift.exe
        if ($s.Status -ne "Valid") { throw "The signature of the Swift installer is $($s.Status)" }
        "Signed by $($s.SignerCertificate.Subject)"
        $p = Start-Process -Wait -PassThru ./swift.exe -ArgumentList "/quiet","/norestart","OptionsInstallAssertsToolchain=0","OptionsInstallNoAssertsToolchain=1"
        if ($p.ExitCode -notin 0,3010) { throw "The Swift installer ended with $($p.ExitCode)" }
        $sdk = [Environment]::GetEnvironmentVariable("SDKROOT", "User"); if (!$sdk) { $sdk = [Environment]::GetEnvironmentVariable("SDKROOT", "Machine") }
        if (!$sdk) { throw "The Swift installer set no SDKROOT" }
        [IO.File]::WriteAllText("$pwd/sdk", $sdk)'
    echo "SDKROOT=$(cat sdk)" >> "$GITHUB_ENV"; SDKROOT="$(cat sdk)"; export SDKROOT
    rm swift.exe
    home="$(cygpath "$LOCALAPPDATA")/Programs/Swift"
    for folder in "$home"/Toolchains/*/usr/bin "$home"/Runtimes/*/usr/bin; do
        cygpath -w "$folder" >> "$GITHUB_PATH"; export PATH="$folder:$PATH"
    done
fi
swift --version
cargo --version
