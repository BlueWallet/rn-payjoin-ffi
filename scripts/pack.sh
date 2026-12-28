#!/usr/bin/env bash
# Packs what scripts/build.sh produced into artifacts/rn-payjoin-ffi.tgz.
set -euo pipefail

cd "$(dirname "$0")/.."

for built in android/src/main/jniLibs/arm64-v8a/libpayjoin_ffi.so RnPayjoinFfiFramework.xcframework/Info.plist; do
  [[ -e $built ]] || { echo "missing $built: run scripts/build.sh android and ios first" >&2; exit 1; }
done

npm run build
rm -rf artifacts
mkdir artifacts
npm pack --pack-destination artifacts
mv artifacts/rn-payjoin-ffi-*.tgz artifacts/rn-payjoin-ffi.tgz
