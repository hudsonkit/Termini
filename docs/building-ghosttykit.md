# Build GhosttyKit

Termini links Ghostty through `GhosttyKit.xcframework`. An app that uses
Termini gets a prebuilt copy from SwiftPM (see [Install](../README.md#install)).
Build GhosttyKit yourself only to change the patches, to port Termini to
another Ghostty revision, or to publish a GhosttyKit release.

## What GhosttyKit 0.2.0 contains

- **Source:** Ghostty `86836ac85f02af3443454f0731b176b1b73211bf` (main,
  2026-12-16).
- **Patches:** the files in [`patches/ghostty/0.2.0`](../patches/ghostty/0.2.0/README.md).
  `scripts/build-ghosttykit.sh` applies every `*.patch` file there in name
  order.
  - `ghostty-86836ac85-embedding.patch` adds Termini's embedding API:
    `write_to_host_cb` and `ghostty_surface_process_output`, so the host app
    owns the byte stream instead of a local PTY; font config setters; and frame
    export for isolated workers (see
    [`FRAME-EXPORT.md`](../patches/ghostty/0.2.0/FRAME-EXPORT.md)).
  - `ghostty-86836ac85-ios-build.patch` puts back the iOS build that upstream
    removed in `7a171895d` (2026-08-12): the iOS device library, a universal
    iOS Simulator library, the iOS metallib and an iOS 14 minimum.
- **Slices:** macOS (arm64, x86_64), iOS (arm64), iOS Simulator (arm64,
  x86_64).

GhosttyKit 0.1.6 used Ghostty `07d31666e`. Its libxev dropped Mach-port wakeups
on iOS, so the renderer and IO threads never woke and iOS terminals stayed
blank. libxev `7bf2b2f9` fixed that, and the 0.2.0 base includes the fix.

## Toolchain

- **Zig 0.17.** Ghostty at this base declares `minimum_zig_version` 0.17.0.
  `build-ghosttykit.sh` stops if `zig version` is not 0.17.x. Zig 0.17.1 is
  the validated version.
- **Xcode 27** with its stock macOS and iOS SDKs and Apple's Metal toolchain.
  Zig 0.17.1 links against the stock Xcode 27 SDKs. The libSystem stub overlay
  that Zig 0.15.2 needed is gone.
- **git**, to clone Ghostty and apply the patches.

On 2026-12-16, Xcode 27.3 (27C47) with its stock macOS 27.3 and iOS 27.3 SDKs
and Zig 0.17.1 built the universal XCFramework from this source and patch set.
An iOS app ran a tmux session over SSH on a physical iPad with that framework.

## Build and install

To build the pinned source and install it for local development, run:

```sh
./scripts/build-ghosttykit.sh --fetch --ref 86836ac85f02af3443454f0731b176b1b73211bf
```

The script does these steps:

1. Clones Ghostty into `vendor/ghostty` if that folder has no checkout.
2. Fetches `origin` and checks out the given ref.
3. Applies the patches. It skips a patch that is already applied, and it stops
   if a patch does not apply cleanly.
4. Builds the XCFramework with `zig build`.
5. Installs the result at `vendor/ghostty/macos/GhosttyKit.xcframework`.
6. Checks that the iOS Simulator slice can link universal consumers.

`Package.swift` uses the installed framework from then on. To go back to the
release download, delete `vendor/ghostty/macos/GhosttyKit.xcframework`.

The script refuses to switch refs in a checkout that has uncommitted changes,
and applied patches count as changes. For later builds of the same checkout,
leave out `--ref`.

| Option | Environment variable | Default |
|---|---|---|
| `--ghostty-dir PATH` | `GHOSTTY_DIR` | `vendor/ghostty` |
| `--ref REF` | `GHOSTTY_REF` | none: build the current checkout |
| `--fetch` | | off |
| `--optimize MODE` | `GHOSTTY_OPTIMIZE` | `ReleaseFast` |
| `--xcframework-target TARGET` | `GHOSTTY_XCFRAMEWORK_TARGET` | `universal` (`native` builds only the current Mac architecture) |
| `--patch-dir PATH` | `GHOSTTY_PATCH_DIR` | `patches/ghostty/0.2.0` |
| | `GHOSTTY_REPO` | `https://github.com/ghostty-org/ghostty.git` |

To install a framework that you built elsewhere, run:

```sh
./scripts/install-ghosttykit.sh /path/to/GhosttyKit.xcframework
```

The install script also writes `vendor/ghosttykit-metadata.json`, which records
the source commit of the framework.

## Port to another Ghostty revision

Put the ported patches in a new folder under `patches/ghostty/` and pass it to
the build with `--patch-dir`. Use `--ref` for the new Ghostty commit.

## Publish a GhosttyKit release

1. Package the installed framework:

   ```sh
   ./scripts/package-ghosttykit-release.sh
   ```

   The script checks that the iOS Simulator slice is a universal arm64 and
   x86_64 archive, so an artifact without Intel simulator support cannot be
   published by accident. It writes `dist/GhosttyKit.xcframework.zip` and
   prints the SwiftPM checksum.
2. Attach the zip to a release in this repository with the tag
   `ghosttykit-<version>`.
3. Set `releaseGhosttyKitURL` and `releaseGhosttyKitChecksum` in
   `Package.swift` to the new release.

## Validate the compiler

`scripts/validate-ghostty-toolchain.sh CLEAN_GHOSTTY_SOURCE EVIDENCE_DIR`
builds the pinned source with an unmodified Xcode 27 SDK in a clean checkout.
It checks the machine (arm64), Zig 0.17.1, Xcode 27, the pinned commit and a
clean source tree. Then it applies the patches, builds a native framework and
verifies Termini's C exports. The evidence folder keeps the log, the native
framework, and the toolchain, source and patch hashes.

The workflow [`.github/workflows/ghostty-toolchain.yml`](../.github/workflows/ghostty-toolchain.yml)
runs this script on pull requests that change `patches/ghostty/**`, the script
or the workflow. It uses the
hosted runner's Xcode 27.2 and downloads Zig with a fixed SHA-256. It restores
no engine build cache.
