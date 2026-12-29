# rn-payjoin-ffi

React Native bindings for [payjoin-ffi](https://github.com/payjoin/rust-payjoin/tree/master/payjoin-ffi), the foreign-language interface of the Payjoin Dev Kit, with prebuilt libraries for Android, iOS and Mac Catalyst.

The package adds no API of its own. It exports what [uniffi-bindgen-react-native](https://github.com/jhugman/uniffi-bindgen-react-native) generates from payjoin-ffi, the same API as the [`payjoin`](https://www.npmjs.com/package/payjoin) WebAssembly package, which React Native cannot run because Hermes has no WebAssembly.

The package version is the payjoin-ffi version it was built from. A rebuild of the same payjoin-ffi version gets a numbered suffix, `0.27.0-1` after `0.27.0`, as uniffi-bindgen-react-native does. Tools that compare versions read the suffix as a pre-release, so go by the release date. A `beta` suffix marks a release made before the package itself is settled.

| Platform     | Architectures                      |
| ------------ | ---------------------------------- |
| Android      | arm64-v8a, armeabi-v7a, x86, x86_64 |
| iOS          | arm64 device, arm64 and x86_64 simulator |
| Mac Catalyst | arm64, x86_64                      |

Tested with React Native 0.88, Hermes and the New Architecture.

## Install

The package is published as a tarball attached to each [release](https://github.com/BlueWallet/rn-payjoin-ffi/releases), not to npm:

```sh
npm install https://github.com/BlueWallet/rn-payjoin-ffi/releases/download/v0.27.0-beta.1/rn-payjoin-ffi.tgz
npm install --save-exact uniffi-bindgen-react-native@0.31.0-8
cd ios && pod install
```

`package-lock.json` records the hash of the tarball, and the package has no install script.

The second line is for iOS. The generated code needs the C++ headers of uniffi-bindgen-react-native. As a dependency of the app that package is linked from `node_modules`, where the lock file pins it; otherwise CocoaPods fetches the same headers from a git tag. Its version has to be the one this package depends on.

## Use

```ts
import { SenderBuilder, Uri } from 'rn-payjoin-ffi';

const pjUri = Uri.parse(bip21).checkPjSupported();
const sender = new SenderBuilder(originalPsbtBase64, pjUri).buildRecommended(250n).save(persister);
const { request, ohttpCtx } = sender.createV2PostRequest(relayUrl);
const response = await fetch(request.url, { method: 'POST', headers: { 'Content-Type': request.contentType }, body: request.body });
const polling = sender.processResponse(await response.arrayBuffer(), ohttpCtx).save(persister);
```

[`example/e2e.ts`](example/e2e.ts) drives both a sender and a receiver. The [payjoin-ffi documentation](https://github.com/payjoin/rust-payjoin/tree/master/payjoin-ffi) describes the API.

## Where the binaries come from

Every release is built by [the CI workflow](.github/workflows/ci.yml) of this repository from the `rust-payjoin` submodule, pinned to a payjoin-ffi release tag, with the Rust version in `rust-toolchain.toml` and rust-payjoin's own `Cargo-recent.lock`. There is no Rust code in this repository.

The tarball carries a build provenance attestation. To check a download before installing it:

```sh
gh attestation verify rn-payjoin-ffi.tgz --repo BlueWallet/rn-payjoin-ffi \
  --signer-workflow BlueWallet/rn-payjoin-ffi/.github/workflows/ci.yml --source-ref refs/tags/v0.27.0-beta.1
```

## Build

Needs rustup, Node, Xcode, the Android NDK (`ANDROID_NDK_HOME`) and [cargo-ndk](https://github.com/bbqsrc/cargo-ndk). The versions releases are built with are at the top of [the CI workflow](.github/workflows/ci.yml).

```sh
git submodule update --init
npm ci
scripts/build.sh android
scripts/build.sh ios      # iOS and Mac Catalyst, macOS only
scripts/pack.sh           # artifacts/rn-payjoin-ffi.tgz
```

`android/`, `ios/`, `cpp/` and `src/` are generated and not committed.

## Test

`e2e/run.sh android|ios|catalyst` builds the app in `example/` against the packed tarball, in release mode, and runs it. On launch the app takes a sender and a receiver, both living in it, through a BIP77 session: the original PSBT goes out, the receiver checks it and answers, the proposal comes back. They talk through a [payjoin-mailroom](https://github.com/payjoin/rust-payjoin/tree/master/payjoin-mailroom) directory built from the submodule and the relay in `e2e/server.mjs`, both on localhost.

This tests the bindings and the transport on each platform, not payjoin itself, which rust-payjoin tests. The coins are made up, the receiver adds no input of its own, and nothing is broadcast.

## Update payjoin-ffi

```sh
git -C rust-payjoin fetch --tags
git -C rust-payjoin checkout payjoin-ffi-<version>
```

Set the same version in `package.json`, commit both, and tag `v<version>` once CI is green. The tag makes CI build, test and publish the release.

uniffi-bindgen-react-native is pinned in three places that have to agree: `package.json`, `example/package.json` and `ubrn.Cargo.lock`. For a new version of it, write the lock file again:

```sh
rm node_modules/uniffi-bindgen-react-native/Cargo.lock
cargo generate-lockfile --manifest-path node_modules/uniffi-bindgen-react-native/Cargo.toml
cp node_modules/uniffi-bindgen-react-native/Cargo.lock ubrn.Cargo.lock
```

## License

MIT. payjoin-ffi is licensed under MIT or Apache-2.0.
