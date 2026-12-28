#!/usr/bin/env bash
# Builds the native libraries and generates the React Native bindings.
#
#   scripts/build.sh android
#   scripts/build.sh ios        (macOS only)
#
# Needs: rustup, node, cargo-ndk and ANDROID_NDK_HOME for android, Xcode for ios.
set -euo pipefail

cd "$(dirname "$0")/.."

# rust-payjoin pins a nightly toolchain for its own formatting and lints. The
# libraries here are built with the stable version named in rust-toolchain.toml.
RUSTUP_TOOLCHAIN=$(sed -n 's/^channel = "\(.*\)"/\1/p' rust-toolchain.toml)
export RUSTUP_TOOLCHAIN

# rust-payjoin does not commit a Cargo.lock; it tests against Cargo-recent.lock.
cp rust-payjoin/Cargo-recent.lock rust-payjoin/Cargo.lock

case "${1:-}" in
android)
  rustup target add aarch64-linux-android armv7-linux-androideabi i686-linux-android x86_64-linux-android
  npm run ubrn:android
  # build.gradle always names this file, but ubrn writes it only with --native-bindings.
  # The module's native methods are found by JNI through their class and method names.
  echo '-keep class com.rnpayjoinffi.** { *; }' > android/proguard-rules.pro
  ;;
ios)
  # Without this the C code in the dependencies is compiled for the newest iOS
  # the SDK knows. 15.1 is what React Native itself targets.
  export IPHONEOS_DEPLOYMENT_TARGET=15.1
  rustup target add aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios aarch64-apple-ios-macabi x86_64-apple-ios-macabi
  npm run ubrn:ios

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
  # Debug info is over a third of each archive and no app links it.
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
