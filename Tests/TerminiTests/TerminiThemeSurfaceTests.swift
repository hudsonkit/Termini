#if os(macOS)
import AppKit
import SwiftUI
import XCTest
@testable import Termini

/// Reads a live surface's colors back through the terminal's own color
/// queries, the way a program running in it would.
@MainActor
final class TerminiThemeSurfaceTests: XCTestCase {
    private var window: NSWindow?

    override func tearDown() async throws {
        await MainActor.run {
            window?.orderOut(nil)
            window = nil
        }
    }

    func testThemeColorsSurviveColorResets() throws {
        _ = NSApplication.shared
        let controller = TerminiTerminalController()
        var replies = ""
        controller.onTransportWrite = { replies += String(decoding: $0, as: UTF8.self) }

        // Borderless and far off screen: the surface needs a window, the
        // person running the tests does not need to see it.
        let window = NSWindow(
            contentRect: NSRect(x: -20_000, y: -20_000, width: 480, height: 320),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = NSHostingView(
            rootView: TerminiTerminalView(
                controller: controller,
                appearance: .init(theme: .fixture)
            )
        )
        self.window = window

        let query = "\u{1B}]10;?\u{07}\u{1B}]11;?\u{07}\u{1B}]4;1;?\u{07}"

        controller.processRemoteOutput(Data(query.utf8))
        try waitForReplies(count: 3) { replies }
        assertThemeColors(in: replies, "before the reset")

        replies = ""
        let reset = "\u{1B}]104\u{07}\u{1B}]110\u{07}\u{1B}]111\u{07}"
        controller.processRemoteOutput(Data((reset + query).utf8))
        try waitForReplies(count: 3) { replies }
        assertThemeColors(in: replies, "after the reset")
    }

    private func assertThemeColors(in replies: String, _ when: String) {
        let text = replies.lowercased()
        XCTAssertTrue(text.contains("]10;rgb:e6e6/eded/f7f7"), "foreground \(when): \(replies.debugDescription)")
        XCTAssertTrue(text.contains("]11;rgb:0d0d/1313/2121"), "background \(when): \(replies.debugDescription)")
        XCTAssertTrue(text.contains("]4;1;rgb:ffff/6b6b/6b6b"), "palette 1 \(when): \(replies.debugDescription)")
    }

    private func waitForReplies(count: Int, _ replies: () -> String) throws {
        let deadline = Date(timeIntervalSinceNow: 5)
        while Date() < deadline {
            if replies().components(separatedBy: "rgb:").count - 1 >= count { return }
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
        }
        XCTFail("Timed out waiting for \(count) color replies, got \(replies().debugDescription)")
    }
}
#endif
