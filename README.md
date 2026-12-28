# rn-payjoin-ffi

React Native bindings for [payjoin-ffi](https://github.com/payjoin/rust-payjoin/tree/master/payjoin-ffi), the foreign-language interface of the Payjoin Dev Kit, with prebuilt libraries for Android, iOS and Mac Catalyst.

The package adds no API of its own. It exports what [uniffi-bindgen-react-native](https://github.com/jhugman/uniffi-bindgen-react-native) generates from payjoin-ffi, the same API as the [`payjoin`](https://www.npmjs.com/package/payjoin) WebAssembly package, which React Native cannot run because Hermes has no WebAssembly. The package version is the payjoin-ffi version it was built from.

| Platform     | Architectures                      |
| ------------ | ---------------------------------- |
| Android      | arm64-v8a, armeabi-v7a, x86, x86_64 |
| iOS          | arm64 device, arm64 and x86_64 simulator |
| Mac Catalyst | arm64, x86_64                      |

Tested with React Native 0.88, Hermes and the New Architecture.

## Install

The package is published as a tarball attached to each [release](https://github.com/BlueWallet/rn-payjoin-ffi/releases), not to npm:

```sh
npm install https://github.com/BlueWallet/rn-payjoin-ffi/releases/download/v0.27.0/rn-payjoin-ffi.tgz
cd ios && pod install
```

`package-lock.json` records the hash of the tarball. Nothing is downloaded or run at install time.

## Use

```ts
import { SenderBuilder, Uri } from 'rn-payjoin-ffi';

const pjUri = Uri.parse(bip21).checkPjSupported();
const sender = new SenderBuilder(originalPsbtBase64, pjUri).buildRecommended(250n).save(persister);
const { request, ohttpCtx } = sender.createV2PostRequest(relayUrl);
const response = await fetch(request.url, { method: 'POST', headers: { 'Content-Type': request.contentType }, body: request.body });
const polling = sender.processResponse(await response.arrayBuffer(), ohttpCtx).save(persister);
```

[`example/e2e.ts`](example/e2e.ts) is a complete payjoin, sender and receiver. The [payjoin-ffi documentation](https://github.com/payjoin/rust-payjoin/tree/master/payjoin-ffi) describes the API.

## Where the binaries come from

Every release is built by [the CI workflow](.github/workflows/ci.yml) of this repository from the `rust-payjoin` submodule, pinned to a payjoin-ffi release tag, with the Rust version in `rust-toolchain.toml` and rust-payjoin's own `Cargo-recent.lock`. There is no Rust code in this repository.

The tarball carries a build provenance attestation:

```sh
gh attestation verify rn-payjoin-ffi.tgz --repo BlueWallet/rn-payjoin-ffi
```

## Build

Needs rustup, Node, Xcode, the Android NDK (`ANDROID_NDK_HOME`) and [cargo-ndk](https://github.com/bbqsrc/cargo-ndk).

```sh
git submodule update --init
npm ci
scripts/build.sh android
scripts/build.sh ios      # iOS and Mac Catalyst, macOS only
scripts/pack.sh           # artifacts/rn-payjoin-ffi.tgz
```

`android/`, `ios/`, `cpp/` and `src/` are generated and not committed.

## Test

`e2e/run.sh android|ios|catalyst` builds the app in `example/` against the packed tarball, in release mode, and runs it. On launch the app carries out a BIP77 payjoin between a sender and a receiver that both live in it, through a [payjoin-mailroom](https://github.com/payjoin/rust-payjoin/tree/master/payjoin-mailroom) directory built from the submodule and the relay in `e2e/server.mjs`, both on localhost. The coins are made up and nothing is broadcast.

## Update payjoin-ffi

```sh
git -C rust-payjoin fetch --tags
git -C rust-payjoin checkout payjoin-ffi-<version>
```

Set the same version in `package.json`, build, run the tests, and tag `v<version>`.

## License

MIT. payjoin-ffi is licensed under MIT or Apache-2.0.
