# Termini worker

The worker runs Ghostty in its own process, as an XPC service inside the host
app's bundle. It owns the PTY, the parser, scrollback and rendering, and hands
finished frames to the host as IOSurfaces. One worker process serves up to 16
sessions for its host. It is not a launch agent or a separately installed app.

Hosts use the `TerminiWorker` library: `TerminiWorkerSession` and its AppKit
view, `TerminiWorkerView`. A host that cannot link the library (a Node addon,
for example) compiles `Sources/TerminiWorker/TerminiWorkerProtocol.swift` on
its own; that file depends on nothing else.

## Build

```sh
TERMINI_GHOSTTY_XCFRAMEWORK=/path/GhosttyKit.xcframework \
TERMINI_GHOSTTY_BUILD_PROVENANCE=/path/provenance.json \
bun Tools/TerminiWorker/build.ts OUTPUT HOST_IDENTIFIER HOST_TEAM
```

The worker needs a GhosttyKit built with frame export
(`patches/ghostty/0.1.6/ghostty-terminal-frame-export.patch`). The release that
SwiftPM downloads for the `Termini` library does not include it yet, so the
worker is built by this script rather than by SwiftPM.

The compiler and SDK follow the selected Xcode toolchain through `xcrun`;
`TERMINI_MACOS_SDK` can select an older validated SDK without raising the
macOS 26.0 deployment target. Before linking, the builder checks the library's
SHA-256 against the provenance file. It writes a Release-optimized
`TerminiWorker` binary, the XPC `Info.plist`, and `engine-build.json`.

The host embeds the result as `Contents/XPCServices/TerminiWorker.xpc` and signs
it before it signs the app. Both sides check the other's code signature: the
host uses the embedded worker's designated requirement, and the worker requires
the host identifier and Developer ID team given to `build.ts`.

## Behavior

- **Frames.** The host imports BGRA IOSurfaces and draws them with one
  fullscreen Metal pass on a private queue: no pixel readback, text polling or
  per-frame SwiftUI updates. A frame lease is released only after the host's
  GPU work completes. The worker caps export memory at 288 MiB across all
  sessions, including retiring pools. Each session has three active buffers and
  at most one retiring pool; further resizes coalesce until old leases drain.
  The newest completed frame wins. Terminal bytes are never coalesced or
  dropped. The cap covers export buffers, not engine, GPU or PTY memory.
- **Input.** Input carries ordered sequence numbers, with one acknowledged
  request at a time per session. The host bounds queued input to 1 MiB and each
  message to 64 KiB, and rejects oversized input without ending the session.
  Input that arrives during startup waits under the same limits until the
  worker and the presentation pipeline are ready.
- **Clipboard.** The worker reads the clipboard only for an explicit host
  paste and writes it only for an explicit host copy. Clipboard escape
  sequences from programs do not reach the system clipboard.
- **Lifetime.** A session survives view reparenting and navigation. The worker
  hub holds sessions weakly; when the last owner drops a session, the worker
  closes it after outstanding GPU work drains. Hidden sessions keep processing
  PTY output but stop exporting frames. If the worker goes away, sessions
  report that they stopped; commands are never run again automatically.

## Checks

`swift test --filter TerminiWorkerTests` drives a session against an in-memory
service, with no worker process, PTY or XPC. It checks that startup input waits
and then drains in order, that dropping the last owner closes the worker
session, and that stopping a session discards its pending input and ignores a
late open reply.

In a host app, check: shell input, paste, `stty size` after a resize, tmux
attach, moving the view between windows, shutdown, and one worker serving all
panes.

## Limits

The worker takes the font and theme at session start (`fontFamily`,
`fontSize`, `fontStyle` and `theme` in `TerminiProcessSpecification`). A theme
is `#RRGGBB` colors that the worker loads into Ghostty's config, so a program
that resets its colors returns to the theme. Changing either while a session
runs is not wired through yet. Full terminal-content accessibility is still to do. IME
candidate windows anchor to the view, not the cursor.
