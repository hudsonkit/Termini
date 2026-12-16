# Ghostty patches for GhosttyKit 0.2.0

Base: Ghostty `86836ac85f02af3443454f0731b176b1b73211bf` (main, 2026-12-16).
`scripts/build-ghosttykit.sh` applies every `*.patch` here in name order. The
two patches change different files.

- `ghostty-86836ac85-embedding.patch` adds Termini's embedding API:
  - `write_to_host_cb` and `ghostty_surface_process_output`, so the host app
    (for example an SSH client) owns the byte stream instead of a local PTY;
  - font configuration setters;
  - frame export for isolated workers (see [FRAME-EXPORT.md](FRAME-EXPORT.md)).
- `ghostty-86836ac85-ios-build.patch` puts back the iOS build that upstream
  removed in `7a171895d` (2026-08-12): the iOS device library, a universal
  (arm64 + x86_64) iOS Simulator library, the iOS metallib, and an iOS 14
  minimum. Ghostty's runtime still supports iOS; only the build was removed.
  It also turns on Blocks when translate-c reads Apple's iOS SDK headers,
  which declare block types without checking for them.

## Why this base

GhosttyKit 0.1.6 (Ghostty `07d31666e`) used a libxev whose kqueue backend
dropped Mach-port wakeups on iOS. The renderer and IO threads never woke, so an
iOS terminal stayed blank. libxev `7bf2b2f9` fixed that, and this base includes
it. The source needs Zig 0.17 (`minimum_zig_version` 0.17.0) and builds with
Xcode 27.
