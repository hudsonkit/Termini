#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif
import GhosttyKit

/// Ghostty borrows this context until ghostty_surface_free returns. Queued
/// writes keep the context alive without extending the view's lifetime.
@MainActor
final class TerminiSurfaceContext {
    private(set) weak var view: SurfaceContainerView?

    init(_ view: SurfaceContainerView) {
        self.view = view
    }
}

/// Minimal wrapper around libghostty runtime so we can create surfaces and tick the engine.
@MainActor
final class TerminiRuntime: ObservableObject {
    static let shared = TerminiRuntime()

    private let config: ghostty_config_t?
    private(set) var app: ghostty_app_t?

    /// Backstop timer in case the runtime doesn’t wake us up (see startTickLoop).
    private var tickTimer: Timer?
    private var notificationTokens: [NSObjectProtocol] = []
    private var hasPendingWakeupTick = false
    private let debugInputLogging = ProcessInfo.processInfo.environment["TERMBRIDGEKIT_DEBUG_INPUT"] == "1"

    // Termini is a library: it never changes the host app's activation
    // policy or brings the app forward. Executables that need a regular app
    // (the demo, `swift run`) do that themselves.
    private init() {
        #if canImport(AppKit)
        if debugInputLogging {
            NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { event in
                NSLog("[TerminiRuntime] global monitor saw \(event.type == .keyDown ? "down" : "up") keyCode=\(event.keyCode) mods=0x\(String(event.modifierFlags.rawValue, radix: 16)) windowKey=\(event.window?.isKeyWindow == true) appActive=\(NSApp.isActive)")
                return event
            }
        }
        #endif

        // libghostty requires global init prior to any other calls.
        // Ghostty reads no arguments from an embedding app, but its header
        // requires a non-null argv.
        var noArguments: [UnsafeMutablePointer<CChar>?] = [nil]
        let initResult = noArguments.withUnsafeMutableBufferPointer { argv in
            ghostty_init(0, argv.baseAddress!)
        }
        guard initResult == GHOSTTY_SUCCESS else {
            assertionFailure("ghostty_init failed with code \(initResult)")
            self.config = nil
            return
        }

        // Prepare configuration with defaults.
        self.config = ghostty_config_new()
        guard let config else {
            return
        }

        #if os(iOS)
        // Ghostty's XDG lookup cannot discover a home directory inside an iOS
        // app sandbox. Give the synchronous config load an explicit root so
        // embedded surfaces can honor font maps and other renderer settings.
        // Restore the process environment immediately afterward because
        // Termini does not own configuration lookup for the rest of the app.
        let previousXDGConfigHome = getenv("XDG_CONFIG_HOME").map { String(cString: $0) }
        let terminiXDGConfigHome = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
            .appendingPathComponent(".config", isDirectory: true)
            .path
        setenv("XDG_CONFIG_HOME", terminiXDGConfigHome, 1)
        ghostty_config_load_default_files(config)
        ghostty_config_finalize(config)
        if let previousXDGConfigHome {
            setenv("XDG_CONFIG_HOME", previousXDGConfigHome, 1)
        } else {
            unsetenv("XDG_CONFIG_HOME")
        }
        #else
        ghostty_config_load_default_files(config)
        ghostty_config_finalize(config)
        #endif

        // Build runtime callbacks.
        var runtime = ghostty_runtime_config_s(
            userdata: Unmanaged.passUnretained(self).toOpaque(),
            supports_selection_clipboard: false,
            wakeup_cb: { userdata in
                TerminiRuntime.wakeup(userdata)
            },
            action_cb: { app, target, action in
                TerminiRuntime.handleAction(app: app, target: target, action: action)
            },
            read_clipboard_cb: { userdata, location, state, mimes, mimeCount, list in
                TerminiRuntime.readClipboard(
                    userdata,
                    location: location,
                    state: state,
                    mimes: mimes,
                    mimeCount: mimeCount,
                    list: list
                )
            },
            confirm_read_clipboard_cb: { userdata, confirm, state, _ in
                TerminiRuntime.confirmReadClipboard(userdata, confirm: confirm, state: state)
            },
            write_clipboard_cb: { userdata, location, content, count, requiresConfirmation in
                TerminiRuntime.writeClipboard(
                    userdata,
                    location: location,
                    content: content,
                    count: count,
                    requiresConfirmation: requiresConfirmation
                )
            },
            write_to_host_cb: { surfaceUserdata, bytes, count in
                TerminiRuntime.writeToHost(surfaceUserdata, bytes, count)
            },
            close_surface_cb: { _, _ in
            }
        )

        // Create the Ghostty app.
        self.app = ghostty_app_new(&runtime, config)
        if let app {
            #if canImport(AppKit)
            ghostty_app_set_focus(app, NSApp.isActive)
            #else
            ghostty_app_set_focus(app, true)
            #endif
        }

        // Kick off a gentle tick loop so background work proceeds.
        startTickLoop()
        observeAppFocus()
    }

    deinit {
        notificationTokens.forEach(NotificationCenter.default.removeObserver)
        tickTimer?.invalidate()
        if let app {
            ghostty_app_free(app)
        }
        if let config {
            ghostty_config_free(config)
        }
    }

    // MARK: - Callbacks

    private static func wakeup(_ userdata: UnsafeMutableRawPointer?) {
        guard let userdata else { return }
        let runtime = Unmanaged<TerminiRuntime>.fromOpaque(userdata).takeUnretainedValue()
        Task { @MainActor in
            runtime.scheduleWakeupTick()
        }
    }

    private static func handleAction(
        app: ghostty_app_t?,
        target: ghostty_target_s,
        action: ghostty_action_s
    ) -> Bool {
        switch action.tag {
        case GHOSTTY_ACTION_OPEN_URL:
            return TerminiOpenURLAction.handle(action.action.open_url)
        default:
            return true
        }
    }

    private static func surfaceView(
        from userdata: UnsafeMutableRawPointer?
    ) -> SurfaceContainerView? {
        guard let userdata else { return nil }
        return Unmanaged<TerminiSurfaceContext>.fromOpaque(userdata).takeUnretainedValue().view
    }

    private static func readClipboard(
        _ userdata: UnsafeMutableRawPointer?,
        location: ghostty_clipboard_e,
        state: UnsafeMutableRawPointer,
        mimes: UnsafePointer<UnsafePointer<CChar>>,
        mimeCount: Int,
        list: Bool
    ) -> ghostty_clipboard_read_result_e {
        #if canImport(AppKit)
        guard let view = surfaceView(from: userdata) else {
            return GHOSTTY_CLIPBOARD_READ_UNSUPPORTED
        }
        let requested = (0..<mimeCount).map { String(cString: mimes[$0]) }
        return view.readClipboard(location: location, state: state, mimes: requested, list: list)
        #else
        return GHOSTTY_CLIPBOARD_READ_UNSUPPORTED
        #endif
    }

    private static func confirmReadClipboard(
        _ userdata: UnsafeMutableRawPointer?,
        confirm: UnsafePointer<ghostty_clipboard_confirm_s>,
        state: UnsafeMutableRawPointer
    ) {
        #if canImport(AppKit)
        guard let view = surfaceView(from: userdata) else { return }
        // Termini confirms clipboard reads without a prompt. Complete with
        // exactly the text Ghostty would disclose, so the clipboard is not
        // read a second time.
        let request = confirm.pointee
        var text: String?
        if let contents = request.contents {
            for index in 0..<request.contents_len where String(cString: contents[index].mime) == "text/plain" {
                let entry = contents[index]
                text = String(
                    decoding: UnsafeRawBufferPointer(start: entry.data, count: entry.len),
                    as: UTF8.self
                )
                break
            }
        }
        view.completeClipboardRequest(text, state: state, confirmed: true)
        #endif
    }

    private static func writeClipboard(
        _ userdata: UnsafeMutableRawPointer?,
        location: ghostty_clipboard_e,
        content: UnsafePointer<ghostty_clipboard_content_s>?,
        count: Int,
        requiresConfirmation: Bool
    ) {
        #if canImport(AppKit)
        guard let view = surfaceView(from: userdata) else { return }
        view.writeClipboard(
            location: location,
            content: content,
            count: count,
            requiresConfirmation: requiresConfirmation
        )
        #endif
    }

    nonisolated private static func writeToHost(
        _ surfaceUserdata: UnsafeMutableRawPointer?,
        _ bytes: UnsafePointer<UInt8>?,
        _ count: Int
    ) {
        guard let surfaceUserdata, let bytes, count > 0 else { return }
        // The IO thread only borrows userdata and bytes for this callback.
        // Capture both now and resolve the weak view on the main queue.
        let context = Unmanaged<TerminiSurfaceContext>.fromOpaque(surfaceUserdata).takeUnretainedValue()
        let data = Data(bytes: bytes, count: count)
        DispatchQueue.main.async {
            context.view?.handleTransportWrite(data)
        }
    }

    // MARK: - Ticking

    func tick() {
        guard let app else { return }
        ghostty_app_tick(app)
    }

    private func scheduleWakeupTick() {
        guard !hasPendingWakeupTick else { return }
        hasPendingWakeupTick = true

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.hasPendingWakeupTick = false
            self.tick()
        }
    }

    // The tick loop is a slow backstop, not a 60 Hz drive. Real work is pushed
    // through `wakeup_cb` → `scheduleWakeupTick()`: libghostty asks for a tick
    // whenever its mailbox has messages, so ticking blindly at 60 Hz just
    // burned 60 wakeups + 60 main-queue dispatches per second forever
    // (blocking App Nap and draining battery while the app sat idle). Keep a
    // once-a-second safety net with wide tolerance so a missed wakeup can never
    // wedge the engine, and let the OS coalesce the wakeup with other timers.
    private func startTickLoop() {
        let timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            DispatchQueue.main.async {
                self?.tick()
            }
        }
        timer.tolerance = 0.5
        tickTimer = timer
    }

    private func observeAppFocus() {
        let center = NotificationCenter.default
        #if canImport(AppKit)
        let become = center.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let app = self.app else { return }
                ghostty_app_set_focus(app, true)
            }
        }
        let resign = center.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let app = self.app else { return }
                ghostty_app_set_focus(app, false)
            }
        }
        notificationTokens.append(contentsOf: [become, resign])
        #elseif canImport(UIKit)
        let become = center.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let app = self.app else { return }
                ghostty_app_set_focus(app, true)
            }
        }
        let resign = center.addObserver(
            forName: UIApplication.willResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let app = self.app else { return }
                ghostty_app_set_focus(app, false)
            }
        }
        notificationTokens.append(contentsOf: [become, resign])
        #endif
    }

    func keyboardDidChange() {
        guard let app else { return }
        ghostty_app_keyboard_changed(app)
    }

    func makeSurfaceConfig(for appearance: TerminiTerminalAppearance) -> ghostty_config_t? {
        TerminiGhosttyConfigFactory.makeConfig(
            baseConfig: config,
            appearance: appearance
        )
    }

}
