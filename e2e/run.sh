#!/usr/bin/env bash
# Builds the example app against artifacts/rn-payjoin-ffi.tgz, runs it on one
# platform and passes on the result of its payjoin round trip.
#
#   e2e/run.sh android     device picked by adb (set ANDROID_SERIAL to choose)
#   e2e/run.sh ios         simulator named by IOS_SIMULATOR (default: booted)
#   e2e/run.sh catalyst    this Mac
#
# The app talks to a payjoin-mailroom directory built from the submodule and to
# the relay in e2e/server.mjs, both on localhost.
set -euo pipefail

cd "$(dirname "$0")/.."
platform=${1:-}
work=$(mktemp -d)

RUSTUP_TOOLCHAIN=$(sed -n 's/^channel = "\(.*\)"/\1/p' rust-toolchain.toml)
export RUSTUP_TOOLCHAIN
cp rust-payjoin/Cargo-recent.lock rust-payjoin/Cargo.lock
cargo build --release --locked -p payjoin-mailroom --manifest-path rust-payjoin/Cargo.toml

(cd example && npm install)

case "$platform" in
android)
  abi=$(adb shell getprop ro.product.cpu.abi | tr -d '\r')
  (cd example/android && ./gradlew assembleRelease -PreactNativeArchitectures="$abi")
  adb install -r example/android/app/build/outputs/apk/release/app-release.apk
  adb reverse tcp:18087 tcp:18087
  adb reverse tcp:18088 tcp:18088
  launch() { adb shell am start -n com.payjoinexample/.MainActivity; }
  ;;
ios)
  simulator=${IOS_SIMULATOR:-booted}
  (cd example/ios && pod install)
  xcodebuild -workspace example/ios/PayjoinExample.xcworkspace -scheme PayjoinExample -configuration Release \
    -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath example/ios/build ONLY_ACTIVE_ARCH=YES
  xcrun simctl install "$simulator" example/ios/build/Build/Products/Release-iphonesimulator/PayjoinExample.app
  launch() { xcrun simctl launch "$simulator" org.reactjs.native.example.PayjoinExample; }
  ;;
catalyst)
  (cd example/ios && pod install)
  # React Native's pods target iOS 15.1, which has no Mac Catalyst counterpart.
  xcodebuild -workspace example/ios/PayjoinExample.xcworkspace -scheme PayjoinExample -configuration Release \
    -destination 'platform=macOS,variant=Mac Catalyst' -derivedDataPath example/ios/build ONLY_ACTIVE_ARCH=YES \
    CODE_SIGNING_ALLOWED=NO IPHONEOS_DEPLOYMENT_TARGET=15.6
  launch() { example/ios/build/Build/Products/Release-maccatalyst/PayjoinExample.app/Contents/MacOS/PayjoinExample & }
  ;;
*)
  echo "usage: $0 android|ios|catalyst" >&2
  exit 2
  ;;
esac

printf 'listener = "127.0.0.1:18087"\nstorage_dir = "%s"\n' "$work" > "$work/mailroom.toml"
rust-payjoin/target/release/payjoin-mailroom --config "$work/mailroom.toml" &
trap 'kill $(jobs -p)' EXIT
until curl -sf -o /dev/null http://127.0.0.1:18087/.well-known/ohttp-gateway; do sleep 1; done

node e2e/server.mjs &
server=$!
launch
wait "$server"
