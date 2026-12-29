#!/usr/bin/env bash
# Builds the native libraries and generates the React Native bindings.
#
#   scripts/build.sh android
#   scripts/build.sh ios        iOS and Mac Catalyst, macOS only
#
# Needs: rustup, node, cargo-ndk and ANDROID_NDK_HOME for android, Xcode for ios.
set -euo pipefail

cd "$(dirname "$0")/.."

# rust-payjoin pins a nightly toolchain for its own formatting and lints. The
# libraries here are built with the stable version named in rust-toolchain.toml.
RUSTUP_TOOLCHAIN=$(sed -n 's/^channel = "\(.*\)"/\1/p' rust-toolchain.toml)
export RUSTUP_TOOLCHAIN=${RUSTUP_TOOLCHAIN:?no channel in rust-toolchain.toml}

# rust-payjoin does not commit a Cargo.lock; it tests against Cargo-recent.lock.
cp rust-payjoin/Cargo-recent.lock rust-payjoin/Cargo.lock
# ubrn reads the workspace without --locked, which would rewrite a lock file
# that no longer fits the manifests. This fails instead.
cargo metadata --locked --format-version 1 --manifest-path rust-payjoin/Cargo.toml > /dev/null

# The generator is a Rust program that npm ships as source, without a lock file.
# ubrn.Cargo.lock is the one cargo wrote for this version of it.
generator=node_modules/uniffi-bindgen-react-native
cp ubrn.Cargo.lock "$generator/Cargo.lock"
cargo build --locked --quiet --manifest-path "$generator/crates/ubrn_cli/Cargo.toml"
ubrn() {
  "$generator/target/debug/uniffi-bindgen-react-native" build "$1" --release --and-generate --config ubrn.config.yaml
}

# Keeps the paths of the build machine out of the libraries. Set after the
# generator is built: these flags are for the libraries only.
export RUSTFLAGS="--remap-path-prefix=$(pwd -P)=/rn-payjoin-ffi --remap-path-prefix=${CARGO_HOME:-$HOME/.cargo}=/cargo"

case "${1:-}" in
android)
  rustup target add aarch64-linux-android armv7-linux-androideabi i686-linux-android x86_64-linux-android
  # ubrn asks for 16 KB pages in the rustflags of each target, which cargo ignores once RUSTFLAGS is set.
  RUSTFLAGS+=' -C link-arg=-Wl,-z,max-page-size=16384'
  ubrn android
  # build.gradle always names this file, but ubrn writes it only with --native-bindings.
  # The module's native methods are found by JNI through their class and method names.
  echo '-keep class com.rnpayjoinffi.** { *; }' > android/proguard-rules.pro
  ;;
ios)
  # Without this the C code in the dependencies is compiled for the newest iOS
  # the SDK knows. 15.1 is what React Native itself targets.
  export IPHONEOS_DEPLOYMENT_TARGET=15.1
  rustup target add aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios aarch64-apple-ios-macabi x86_64-apple-ios-macabi
  ubrn ios

  # ubrn has no Mac Catalyst targets, so that slice is built here and the
  # framework is put together again with it.
  target=rust-payjoin/target
  for arch in aarch64 x86_64; do
    cargo build --release --locked --lib --manifest-path rust-payjoin/payjoin-ffi/Cargo.toml --target "$arch-apple-ios-macabi"
  done
  slices=$target/xcframework
  rm -rf "$slices" RnPayjoinFfiFramework.xcframework
  mkdir -p "$slices"/{ios,ios-simulator,maccatalyst}
  cp "$target/aarch64-apple-ios/release/libpayjoin_ffi.a" "$slices/ios/"
  cp "$target/lipo/ios-simulator/libpayjoin_ffi.a" "$slices/ios-simulator/"
  lipo -create "$target"/{aarch64,x86_64}-apple-ios-macabi/release/libpayjoin_ffi.a -output "$slices/maccatalyst/libpayjoin_ffi.a"
  # Debug info and the bitcode of the Rust standard library are over a third of
  # each archive and no app links them. Only the newest strip removes bitcode.
  objcopy=$(echo "$(rustc --print sysroot)"/lib/rustlib/*/bin/rust-objcopy)
  for archive in "$slices"/*/libpayjoin_ffi.a; do
    "$objcopy" --remove-section=__LLVM,__bitcode "$archive"
  done
  strip -S "$slices"/*/libpayjoin_ffi.a
  xcodebuild -create-xcframework \
    -library "$slices/ios/libpayjoin_ffi.a" \
    -library "$slices/ios-simulator/libpayjoin_ffi.a" \
    -library "$slices/maccatalyst/libpayjoin_ffi.a" \
    -output RnPayjoinFfiFramework.xcframework
  ;;
*)
  echo "usage: $0 android|ios" >&2
  exit 2
  ;;
esac
