# Experimental macOS frame export

This source patch supports Hudson's isolated terminal proof. It adds no SwiftUI
code and preserves the layout of existing Ghostty configuration structs. It is
a private extension to pinned Ghostty source, not an upstream API.

## Ownership contract

`ghostty_surface_new_with_frame_export` creates an offscreen macOS surface with
an AppKit NSView as a platform anchor. No window is required. Pixel dimensions
come from the resize mailbox; local layer presentation is skipped, and rendering
uses event scheduling instead of a local display link.

The export callback runs after terminal render passes are encoded and before
their Metal command buffer is committed. Its texture and command buffer are
borrowed. Append a GPU copy into a host-owned bounded IOSurface pool. Never commit
or wait on the command buffer, modify the source, call surface APIs, wait for
external consumers, or access the source after GPU completion. Keep userdata
alive until `ghostty_surface_free` returns.

Engine target reuse waits for that same command buffer, including the export
copy. The host owns the destination's separate lease: publish after successful
producer completion and release after consumer GPU completion. The optional
`has_credit_cb` runs before GPU encoding: return false when the pool is full to
preserve dirty state and skip GPU frame work while parsing continues. The export
callback must still handle unavailable credit. On the engine app thread, call
`ghostty_surface_request_frame_export` when credit returns to schedule a current
frame even after output becomes idle. It performs no synchronous GPU wait.

This adds a GPU copy, avoids CPU frame serialization, and avoids holding engine
targets for an external process. Its latency/bandwidth cost needs a matched
benchmark before selecting a production export design.

## Build and test

Base source: `86836ac85f02af3443454f0731b176b1b73211bf` (Ghostty main,
2026-12-16). The frame-export changes are in `ghostty-86836ac85-embedding.patch`.
With a clean source checkout:

```sh
scripts/build-ghosttykit.sh --ghostty-dir /path/to/isolated/ghostty \
  --ref 86836ac85f02af3443454f0731b176b1b73211bf \
  --xcframework-target native
```

Subsequent builds omit `--ref`; the script refuses to switch dirty source.
`native` builds the current Mac architecture; the default is universal.

Zig 0.17.1 and Apple's Metal toolchain are required. Zig 0.17.1 links against
the stock Xcode 27 SDKs; the libSystem stub overlay that Zig 0.15.2 needed is
gone.

Hudson's `Tools/TerminalIsolationProbe/run.ts --terminal` uses the built native
XCFramework in an app-bundled XPC helper. It tests real PTY output/input, exported
glyph pixels, AppKit/Metal presentation, a stalled host main thread, frame-credit
saturation/recovery, and explicit PTY teardown.

The AppKit helper requires `XPCService.RunLoopType = NSRunLoop`. The default
`dispatch_main` can execute main-queue callbacks on a dispatch worker thread.
The fixture asserts AppKit initialization runs on the actual main thread.

Remaining product gates include input/IME/selection/accessibility, dynamic resize
pool generations, lifecycle recovery, peer signing, multiple panes, a second
consumer, and matched performance/soak tests. This does not enable Scout cutover.

## Compiler baseline — 2026-12-16

Xcode 27.3 (27C47), its stock macOS 27.3 and iOS 27.3 SDKs, and Zig 0.17.1
built the universal XCFramework (macOS arm64 + x86_64, iOS arm64, iOS Simulator
arm64 + x86_64) from this source and patch set. The Scout iOS app ran a tmux
session over SSH on a physical iPad with that framework.

The workflow `.github/workflows/ghostty-toolchain.yml` invokes
`scripts/validate-ghostty-toolchain.sh` on a clean pinned checkout with the
hosted runner's Xcode 27.2. It verifies Termini's C exports and keeps the native
framework plus toolchain, source and patch hashes. The Zig download has a fixed
SHA-256. No engine build cache is restored.

The 2026-09-16 evidence (Xcode 26.3, Zig 0.15.2, source `07d31666e`) covered
the previous base and does not carry over. Hudson's PTY/GPU fixture has not
been run on this base yet.
