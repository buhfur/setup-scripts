#!/usr/bin/env bash
set -Eeuo pipefail

BOX="nx2navi"
IMAGE="registry.fedoraproject.org/fedora-toolbox:latest"
DOWNLOADS="/home/deck/Downloads"
LOG="$DOWNLOADS/nx2navi-distrobox.log"

exec > >(tee -a "$LOG") 2>&1

info() { printf '\n[INFO] %s\n' "$*"; }
fail() { printf '\n[ERROR] %s\n' "$*" >&2; exit 1; }
trap 'printf "\n[ERROR] Setup failed at line %s. See %s\n" "$LINENO" "$LOG" >&2' ERR

[[ $EUID -ne 0 ]] || fail "Run as deck, not root."
command -v distrobox >/dev/null || fail "Distrobox is not installed or not on PATH."

APPIMAGE=$(find "$DOWNLOADS" -maxdepth 1 -type f \
    -iname '*nx2navi*.appimage' | sort -V | tail -n 1)
[[ -n "$APPIMAGE" ]] || fail "No NX2navi AppImage found in $DOWNLOADS"
info "Found AppImage: $APPIMAGE"
chmod +x "$APPIMAGE"

info "Checking existing containers"
BOXES=$(distrobox list --no-color)
if awk -F '|' -v box="$BOX" '
    { gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2) }
    $2 == box { found=1 }
    END { exit !found }
' <<< "$BOXES"; then
    info "Reusing container: $BOX"
else
    info "Creating Fedora container: $BOX"
    distrobox create --name "$BOX" --image "$IMAGE" --yes
fi

info "Installing dependencies inside $BOX"
distrobox enter --name "$BOX" -- bash -c '
    set -Eeuo pipefail
    if command -v dnf >/dev/null; then
        sudo dnf install -y \
            clang lld SDL3-devel opus-devel libvpx-devel \
            libdav1d-devel libzstd-devel vulkan-headers \
            vulkan-loader-devel libstdc++-static libatomic \
            gcc-c++ mesa-vulkan-drivers vulkan-tools
    elif command -v pacman >/dev/null; then
        sudo pacman -Syu --needed --noconfirm \
            clang lld sdl3 opus libvpx dav1d zstd \
            vulkan-headers vulkan-icd-loader gcc \
            vulkan-radeon vulkan-tools
    elif command -v apt-get >/dev/null; then
        sudo apt-get update
        sudo apt-get install -y \
            clang lld libsdl3-dev libopus-dev libvpx-dev \
            libdav1d-dev libzstd-dev libvulkan-dev \
            g++ mesa-vulkan-drivers vulkan-tools
    else
        echo "Unsupported container package manager." >&2
        exit 1
    fi
    echo "[INFO] Compiler verification"
    clang --version
    ld.lld --version
    echo "[INFO] Vulkan verification"
    vulkaninfo --summary || echo "[WARNING] Vulkan verification failed; trying launcher anyway."
'

info "Launching NX2navi inside $BOX"
info "Log file: $LOG"
distrobox enter --name "$BOX" -- env APPIMAGE_EXTRACT_AND_RUN=1 "$APPIMAGE"
