<p align="center">
  <img src=".github/assets/readme-hero.svg" alt="Termini: Ghostty's terminal engine for macOS and iOS apps" width="100%" />
</p>

<p align="center">
  <strong>Put Ghostty's terminal in your SwiftUI app, and keep the byte stream in your own code.</strong><br />
  A Swift package around libghostty for macOS and iOS: a local shell, SSH, or a transport you write.
</p>

<p align="center">
  <a href="#platforms-and-requirements"><img alt="Platforms: macOS 14 and iOS 17" src="https://img.shields.io/badge/platforms-macOS_14_%7C_iOS_17-ff8a5b?style=flat-square&labelColor=0d1321" /></a>
  <a href="#install"><img alt="Swift Package Manager" src="https://img.shields.io/badge/SwiftPM-compatible-e6edf7?style=flat-square&labelColor=0d1321" /></a>
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-e6edf7?style=flat-square&labelColor=0d1321" /></a>
</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#embed-a-terminal">Embed a terminal</a> ·
  <a href="#how-termini-works">How it works</a> ·
  <a href="#ssh">SSH</a> ·
  <a href="docs/building-ghosttykit.md">Build GhosttyKit</a>
</p>

---

Termini is a Swift package that wraps libghostty, the engine of the
[Ghostty](https://ghostty.org) terminal, for macOS and iOS apps. Ghostty parses
the terminal stream and renders it with Metal, with true color and font
ligatures. Termini puts that surface in a SwiftUI view.

Termini runs Ghostty without a child process. Your app supplies the bytes that
the terminal shows, and your app receives the bytes that the user types. Because
of this, an SSH client can use Ghostty on iOS, where an app cannot start a local
shell.

Termini adds these parts to libghostty:

- **A SwiftUI view.** `TerminiTerminalView` hosts a Ghostty surface on macOS
  (AppKit) and on iOS (UIKit).
- **A byte stream that your app owns.** A Ghostty patch adds `write_to_host_cb`
  and `ghostty_surface_process_output` to the C API. `TerminiTerminalController`
  wraps both, so output from any transport reaches the screen, and input from
  the screen reaches your transport.
- **Theme and font setters.** The patch adds `ghostty_config_set_font_size` and
  `ghostty_config_set_font_family`. Termini loads your theme into Ghostty's
  config.
- **Two ready transports.** A local login shell on macOS (`forkpty`) and SSH on
  macOS and iOS (SwiftNIO SSH).
- **An iOS build of Ghostty.** Upstream Ghostty removed its iOS build. A second
  patch puts it back. Ghostty's runtime still runs on iOS.
- **A prebuilt engine.** SwiftPM downloads `GhosttyKit.xcframework` from this
  repository's releases. You do not need Zig or a Ghostty checkout to use
  Termini.

## Platforms and requirements

| | macOS | iOS |
|---|---|---|
| Minimum version | 14 | 17 |
| Local shell (`TerminiLocalPTYWorkspace`) | Yes | No. The app sandbox blocks `fork` and PTYs. |
| SSH (`TerminiSSHWorkspace`) | Yes | Yes |
| Your own transport (`TerminiTerminalController`) | Yes | Yes |
| Terminal in its own process (`TerminiWorker`) | Yes | No |

To use the package, you need Swift 5.9 or later (Xcode 15 or later).

To build GhosttyKit from source, you also need Zig 0.17 and Xcode 27. Only
Termini maintainers and people who port Termini to another Ghostty revision
need to do that. See [Build GhosttyKit](docs/building-ghosttykit.md).

## Install

In Xcode, select **File → Add Package Dependencies…** and enter this URL:

```
https://github.com/arach/Termini.git
```

In a `Package.swift`, add the package and the products that you need:

```swift
dependencies: [
    .package(url: "https://github.com/arach/Termini.git", from: "0.2.0")
],
targets: [
    .target(
        name: "YourApp",
        dependencies: [
            .product(name: "Termini", package: "Termini"),
            // Add only if you need SSH:
            .product(name: "TerminiSSH", package: "Termini"),
        ]
    )
]
```

### Choose products

| Your app | Depend on | Transport |
|---|---|---|
| macOS, local shell | `Termini` | Local PTY through `TerminiLocalPTYWorkspace` |
| macOS, remote shell | `Termini` and `TerminiSSH` | SSH through `TerminiSSHWorkspace` |
| iOS | `Termini` and `TerminiSSH` | SSH, or your own transport |
| macOS, terminal in its own process | `TerminiWorker` | Local PTY inside the worker |

`Termini` holds the view, the controller, the appearance model and the macOS
local PTY transport. It depends only on `GhosttyKit`. `TerminiSSH` is the only
product that pulls in SwiftNIO and NIOSSH, so a macOS app that only needs a
local shell does not carry them.

`TerminiWorker` is the host side of an out-of-process terminal. See
[Run the terminal in its own process](#run-the-terminal-in-its-own-process-macos).

### GhosttyKit

`GhosttyKit` is a binary target. On the first package resolve, SwiftPM
downloads `GhosttyKit.xcframework.zip` from this repository's
`ghosttykit-<version>` release and checks its SHA-256. `Package.swift` pins
`ghosttykit-0.2.0`: Ghostty `86836ac85` (main, 2026-12-16) with the patches in
[`patches/ghostty/0.2.0`](patches/ghostty/0.2.0/README.md). The XCFramework
contains these slices:

- macOS: arm64 and x86_64
- iOS: arm64
- iOS Simulator: arm64 and x86_64

## Embed a terminal

### macOS: a local shell

```swift
import SwiftUI
import Termini

struct ContentView: View {
    @State private var workspace = TerminiLocalPTYWorkspace()

    var body: some View {
        TerminiTerminalView(controller: workspace.controller)
            .task { workspace.start() }
            .onDisappear { workspace.stop() }
    }
}
```

`TerminiLocalPTYWorkspace` starts your `$SHELL` as a login shell (`/bin/zsh`
if `SHELL` is not set) in your home folder. To start a different program, give
it a `TerminiProcessSpec`:

```swift
@State private var workspace = TerminiLocalPTYWorkspace(
    processSpec: TerminiProcessSpec(
        executableURL: URL(fileURLWithPath: "/usr/bin/top"),
        arguments: ["-o", "cpu"],
        workingDirectoryURL: URL(fileURLWithPath: NSHomeDirectory())
    )
)
```

Termini does not change the activation policy of your app. An app bundle needs
no change. An executable that you start with `swift run` cannot take keyboard
focus until it calls `NSApp.setActivationPolicy(.regular)`, as
[`Examples/TerminiDemo`](Examples/TerminiDemo/App.swift) does.

### iOS and macOS: SSH

```swift
import SwiftUI
import Termini
import TerminiSSH

struct ContentView: View {
    @State private var workspace = TerminiSSHWorkspace(
        connection: .init(
            host: "build.example.com",
            username: "me",
            authenticationMode: .privateKey,
            privateKeyPEM: privateKeyPEM,  // load it from the keychain
            startupCommand: "tmux new -A -s main"
        )
    )

    var body: some View {
        TerminiTerminalView(controller: workspace.controller)
            .task { await workspace.connect() }
            .onDisappear { Task { await workspace.disconnect() } }
    }
}
```

Call `connect()`, `disconnect()` or `toggleConnection()` from your own
controls. `workspace.status` and `workspace.statusMessage` report the
connection state.
`workspace.canConnect` is `true` when the connection settings are complete and
no connection attempt is in progress.
The first connection to a host stores its key fingerprint. For key formats and
host key policies, see [SSH](#ssh).

### Any transport

`TerminiTerminalController` connects the view to a byte stream. Use it directly
for a socket, a pipe, a relay or any other transport. In this example,
`MyTransport` is your own type:

```swift
import Foundation
import Termini

@MainActor
func connect(_ controller: TerminiTerminalController, to transport: MyTransport) {
    // Terminal input (keys, paste, mouse reports, replies) → transport.
    controller.onTransportWrite = { data in
        transport.send(data)
    }

    // Grid size → transport, for a remote PTY.
    controller.onSizeChange = { size in
        transport.resize(columns: size.columns, rows: size.rows)
    }

    // Program output → screen. The controller runs on the main actor.
    transport.onReceive = { data in
        Task { @MainActor in controller.processRemoteOutput(data) }
    }
}
```

Then show the controller with `TerminiTerminalView(controller: controller)`.

- The controller keeps output that arrives before the view appears, and shows
  it when the surface is ready.
- `onTransportWrite` receives all input. On iOS, `onInputText` and
  `onDeleteBackward` can take typed text before Ghostty encodes it. Both are
  optional.
- `currentSize()`, `visibleText()`, `focus()` and `blur()` act on the live
  surface.

### Theme and fonts

To set only the font size, pass it to the view:

```swift
TerminiTerminalView(controller: workspace.controller, fontSize: 13)
```

For colors and a font family, pass a `TerminiTerminalAppearance`. Termini ships
no themes. Your app defines the colors:

```swift
let theme = TerminiTerminalTheme(
    id: "midnight",
    name: "Midnight",
    colorScheme: .dark,
    background: .init(hex: 0x0D1321),
    foreground: .init(hex: 0xE6EDF7),
    cursor: .init(hex: 0xFF8A5B),
    ansiPalette: palette  // exactly 16 colors
)

TerminiTerminalView(
    controller: workspace.controller,
    appearance: .init(theme: theme, fontSize: 13, fontFamily: "SF Mono")
)
```

- Termini writes the theme as a Ghostty config file and loads it into the
  surface's config. A program that resets its colors (OSC 104, 110 or 111)
  returns to your theme, not to Ghostty's default colors.
- To set a Ghostty config key that has no property in Termini, put it in a file
  and add the path to `extraConfigFilePaths`. These files load after the theme
  and can override it.
- Termini clamps the font size to 1–255 points.

## How Termini works

```
  your transport                TerminiTerminalController           Ghostty surface
  local PTY, SSH or your own                                        parse, render with Metal

  output bytes  ────────────▶  processRemoteOutput(_:)  ─────────▶  ghostty_surface_process_output
  input bytes   ◀────────────  onTransportWrite         ◀─────────  write_to_host_cb
  PTY size      ◀────────────  onSizeChange             ◀─────────  surface size
```

A workspace owns a controller and a transport. `TerminiTerminalView` renders
the controller. Most apps use only a workspace and the view. To bring your own
transport, use the controller without a workspace.

Termini always registers `write_to_host_cb`, so Ghostty never starts a process
of its own. On macOS, the local shell runs in `TerminiLocalPTYProcess`. Its
bytes reach Ghostty through the same controller path as SSH bytes.

The public API is small on purpose, so the rendering backend can change without
changes to your app.

| Type | Module | Role |
|---|---|---|
| `TerminiTerminalView` | `Termini` | SwiftUI view that hosts the Ghostty surface |
| `TerminiTerminalController` | `Termini` | Connects the view to a transport |
| `TerminiTerminalAppearance` | `Termini` | Theme, font size and font family |
| `TerminiLocalPTYWorkspace` | `Termini` (macOS) | `@Observable` lifecycle of a local shell |
| `TerminiLocalPTYProcess` | `Termini` (macOS) | `forkpty` process transport |
| `TerminiSSHWorkspace` | `TerminiSSH` | `@Observable` lifecycle of an SSH session |
| `TerminiSSHSession` | `TerminiSSH` | NIOSSH client connected to a controller |
| `TerminiConnectionConfig` | `TerminiSSH` | SSH connection settings, with validation |

Other behavior:

- **Clipboard.** On macOS, OSC 52 writes text to the system clipboard when
  Ghostty's clipboard policy allows the write.
- **Links.** Termini opens detected URLs and OSC 8 hyperlinks with the
  platform's default app.
- **iOS keyboard.** `TerminiTerminalView(controller:showsSystemKeyboard:)` with
  `false` hides the software keyboard. A hardware keyboard still types into the
  terminal.

## SSH

`TerminiSSH` authenticates with a password or a private key. It reads these
key formats:

- OpenSSH `ssh-ed25519` keys
- PEM P-256, P-384 and P-521 keys

It does not read encrypted private keys.

`TerminiSSH` uses trust on first use by default:

- The first successful connection stores the server's `SHA256:` fingerprint.
- Later connections to the same `host:port` must present the same fingerprint.
- To connect only to a host that is already trusted, set `hostKeyPolicy` to
  `.requireStoredHostKey`.
- To pin a fingerprint, set `hostKeyFingerprint`.
- `.acceptAny` skips the check. Use it only for local debugging.

`startupCommand` runs after the shell starts. By default, Termini types the
command into the interactive shell. With `useExecRequest: true`, Termini sends
it as an SSH exec request. An exec request gives a clean byte stream and a real
exit status, which a protocol channel such as `tmux -C` needs. To send the
remote bytes to your own code instead of the terminal, set
`TerminiSSHSession.onRawOutput`.

## Run the terminal in its own process (macOS)

`TerminiWorker` runs Ghostty, the PTY and the renderer in an XPC service inside
your app. Finished frames come back to the app as IOSurfaces. The
`TerminiWorker` library links nothing from Ghostty. The worker itself is built
by [`Tools/TerminiWorker`](Tools/TerminiWorker/README.md), not by SwiftPM.

## Run the demos

macOS, a local login shell in a window:

```sh
swift run TerminiDemo
```

iOS, an SSH client: generate the Xcode project with
[XcodeGen](https://github.com/yonaskolb/XcodeGen), then run the
`TerminiIOSDemo` scheme.

```sh
xcodegen generate
open TerminiDemos.xcodeproj
```

To make the iOS demo connect at launch, set the `TERMBRIDGEKIT_SSH_*` variables
in the scheme.

### Environment variables

| Variable | Effect |
|---|---|
| `TERMBRIDGEKIT_SSH_HOST`, `TERMBRIDGEKIT_SSH_USER` | Required to load a connection. |
| `TERMBRIDGEKIT_SSH_PASSWORD` or `TERMBRIDGEKIT_SSH_PRIVATE_KEY` | Required. Write line breaks in the key as `\n`. |
| `TERMBRIDGEKIT_SSH_PORT`, `_NAME`, `_TERM`, `_COMMAND` | Optional. `_COMMAND` defaults to `tmux new -A -s termbridgekit`. |
| `TERMBRIDGEKIT_SSH_HOST_KEY_POLICY`, `_HOST_KEY_FINGERPRINT` | Optional host key settings. |
| `TERMBRIDGEKIT_DEBUG_INPUT=1` | Logs keyboard and mouse events. |

`TerminiConnectionConfig.demoEnvironment()` and
`workspace.loadEnvironmentConfigurationIfAvailable()` read the SSH variables.
The `TERMBRIDGEKIT_` prefix remains from the project's previous name.

## Develop Termini

Build and test like any SwiftPM package:

```sh
swift build
swift test
```

To build against your own GhosttyKit, put it at
`vendor/ghostty/macos/GhosttyKit.xcframework`. When that folder exists,
`Package.swift` uses it instead of the release download. This script copies a
framework there:

```sh
./scripts/install-ghosttykit.sh /path/to/GhosttyKit.xcframework
```

SwiftPM caches the evaluated manifest. If you remove `vendor/` and the build
fails with `local binary target 'GhosttyKit' ... does not contain a binary
artifact`, build once with `swift build --manifest-cache none` to read the
manifest again.

To build GhosttyKit from source, change the patches or publish a release, see
[Build GhosttyKit](docs/building-ghosttykit.md).

### Repository layout

```
Sources/
  Termini/        View, controller, appearance, macOS local PTY
  TerminiSSH/     SSH session, host key checks, SSH workspace
  TerminiWorker/  Host side of the out-of-process worker
Tools/
  TerminiWorker/  The worker (XPC service) and its build script
Examples/
  TerminiDemo/    macOS demo app (swift run TerminiDemo)
  TerminiIOSDemo/ iOS demo app (XcodeGen and Xcode)
Tests/            XCTest suites for the libraries
docs/             Build GhosttyKit from source
patches/          Ghostty patches, one folder per GhosttyKit version
scripts/          Build, install, verify and package GhosttyKit
vendor/           Local GhosttyKit override (ignored by git)
project.yml       XcodeGen spec for the demo apps
Package.swift     Products, targets and the GhosttyKit binary target
```

## History

- Termini 0.2.0 moves to GhosttyKit 0.2.0 (Ghostty `86836ac85` with the iOS
  build restored) and adds `TerminiWorker`. Termini now loads a theme into
  Ghostty's config, so a program that resets its colors returns to the theme.
  Termini no longer ships theme presets: `midnightBloom`, `emberGlow`,
  `jadeNight`, `paperLantern`, `blueprint` and `presets` were removed. To
  upgrade from 0.1.x, define your own `TerminiTerminalTheme` (see
  [Theme and fonts](#theme-and-fonts)).
- Termini was named `TermBridgeKit` until version 0.1.0. A few environment
  variables still use the `TERMBRIDGEKIT_` prefix. GhosttyKit releases are
  published in this repository as `ghosttykit-<version>`.
- Before the rename, TermBridgeKit 0.2.0 moved SSH into its own product, now
  `TerminiSSH`, so a macOS app with only a local shell does not carry SwiftNIO
  or NIOSSH. No renderer or SSH type was removed. SSH code from before the
  split needs one more line, `import TerminiSSH`.

## License

Termini is released under the [MIT License](LICENSE).

`GhosttyKit.xcframework` contains Ghostty's terminal engine, © Mitchell
Hashimoto and the Ghostty contributors, also under the MIT License. See
[`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) for the full notice.
