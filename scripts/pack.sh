#!/usr/bin/env bash
# Packs what scripts/build.sh produced into artifacts/rn-payjoin-ffi.tgz.
set -euo pipefail

cd "$(dirname "$0")/.."

libraries=(
  android/src/main/jniLibs/{arm64-v8a,armeabi-v7a,x86,x86_64}/libpayjoin_ffi.so
  RnPayjoinFfiFramework.xcframework/{ios-arm64,ios-arm64_x86_64-simulator,ios-arm64_x86_64-maccatalyst}/libpayjoin_ffi.a
)
for built in "${libraries[@]}" android/proguard-rules.pro; do
  [[ -e $built ]] || { echo "missing $built: run scripts/build.sh android and ios first" >&2; exit 1; }
done
if LC_ALL=C grep -q -a -F -e "$HOME" -e "$(pwd -P)" -e "${CARGO_HOME:-$HOME/.cargo}" "${libraries[@]}"; then
  echo "the libraries name paths of this machine: they were not built by scripts/build.sh" >&2
  exit 1
fi

# The version is the payjoin-ffi version; 0.27.0-1 is a rebuild of 0.27.0.
version=$(node -p "require('./package.json').version")
ffi=$(sed -n 's/^version = "\(.*\)"/\1/p' rust-payjoin/payjoin-ffi/Cargo.toml | head -1)
[[ $version == "$ffi" || $version == "$ffi"-* ]] || { echo "package.json says $version, the submodule is payjoin-ffi $ffi" >&2; exit 1; }

npm run build
rm -rf artifacts
mkdir artifacts
npm pack --pack-destination artifacts
mv artifacts/rn-payjoin-ffi-*.tgz artifacts/rn-payjoin-ffi.tgz
