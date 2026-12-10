#!/usr/bin/env bash
set -euo pipefail

root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
base="$root/build/audio-native-qualification/omg"
pin=4f8ff13e48fb9e96a59b0b1a607b9d33ac01a869
mkdir -p "$base"/{cargo-home,sandbox-home,target}
git -C "$root" check-ignore "$base/source" >/dev/null
if [[ ! -d "$base/source/.git" ]]; then
    git -c credential.helper= clone --no-checkout https://github.com/JustGoscha/omg-audio.git "$base/source"
    git -C "$base/source" checkout --detach "$pin"
fi
[[ "$(git -C "$base/source" rev-parse HEAD)" == "$pin" ]]
[[ -z "$(git -C "$base/source" status --porcelain)" ]]
cd "$base/source"
toolchain=$(rustc --print sysroot)
env -i PATH="$PATH" HOME="$base/sandbox-home" CARGO_HOME="$base/cargo-home" \
    RUSTUP_HOME="${RUSTUP_HOME:-$HOME/.rustup}" CARGO_TARGET_DIR="$base/target" \
    CARGO_BUILD_JOBS=3 cargo fetch --locked --target x86_64-unknown-linux-gnu 2>&1 | tee "$base/fetch.log"
bwrap --unshare-all --die-with-parent --ro-bind /usr /usr \
    --ro-bind /etc/alternatives /etc/alternatives \
    --symlink usr/lib /lib --symlink usr/lib64 /lib64 --symlink usr/bin /bin \
    --proc /proc --dev /dev --tmpfs /tmp --bind "$base" /work \
    --ro-bind "$toolchain" /rust --chdir /work/source --clearenv \
    --setenv PATH /rust/bin:/usr/bin --setenv HOME /work/sandbox-home \
    --setenv CARGO_HOME /work/cargo-home --setenv CARGO_TARGET_DIR /work/target \
    /rust/bin/cargo build --offline --locked --release -p omg-godot -j 3 2>&1 | tee "$base/build-linux.log"
sha256sum Cargo.lock "$base/target/release/libomg_godot.so" | tee "$base/checksums.txt"
