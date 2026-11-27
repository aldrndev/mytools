#!/usr/bin/env bash
set -euo pipefail

# Builds `packages/rust-core` native artifacts for Android jniLibs, iOS staticlib, and macOS dylib.
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
RUST_CRATE="$ROOT_DIR/packages/rust-core"
MOBILE_DIR="$ROOT_DIR/apps/mobile"

MODE="${1:-host}"

case "$MODE" in
  host|macos)
    echo "[rust-core] Building release dylib for host/macOS..."
    cargo build --manifest-path "$RUST_CRATE/Cargo.toml" --release
    mkdir -p "$MOBILE_DIR/macos/Frameworks"
    cp "$RUST_CRATE/target/release/libpdf_editor_core.dylib" "$MOBILE_DIR/macos/Frameworks/"
    ;;
  android)
    if ! command -v cargo-ndk >/dev/null 2>&1; then
      echo "Installing cargo-ndk..."
      cargo install cargo-ndk
    fi
    echo "[rust-core] Building Android jniLibs (arm64-v8a, armeabi-v7a, x86_64)..."
    cargo ndk \
      -t arm64-v8a \
      -t armeabi-v7a \
      -t x86_64 \
      -o "$MOBILE_DIR/android/app/src/main/jniLibs" \
      build --manifest-path "$RUST_CRATE/Cargo.toml" --release
    ;;
  ios)
    echo "[rust-core] Building iOS static libraries (aarch64-apple-ios & aarch64-apple-ios-sim)..."
    cargo build --manifest-path "$RUST_CRATE/Cargo.toml" --target aarch64-apple-ios --release
    cargo build --manifest-path "$RUST_CRATE/Cargo.toml" --target aarch64-apple-ios-sim --release
    mkdir -p "$MOBILE_DIR/ios/RustLibs/device" "$MOBILE_DIR/ios/RustLibs/sim"
    cp "$RUST_CRATE/target/aarch64-apple-ios/release/libpdf_editor_core.a" "$MOBILE_DIR/ios/RustLibs/device/"
    cp "$RUST_CRATE/target/aarch64-apple-ios-sim/release/libpdf_editor_core.a" "$MOBILE_DIR/ios/RustLibs/sim/"
    ;;
  *)
    echo "Usage: $0 [host|android|ios]"
    exit 1
    ;;
esac
