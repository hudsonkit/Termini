#if os(macOS)
import AppKit
import XCTest
@testable import Termini

@MainActor
final class TerminiInitialGridTests: XCTestCase {
    func testFirstResizeMatchesTheGridThatProcessesBufferedOutput() throws {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: -20_000, y: -20_000, width: 476, height: 727),
            styleMask: [.borderless], backing: .buffered, defer: false
        )
        defer { window.orderOut(nil) }

        let controller = TerminiTerminalController()
        var sizes: [TerminiTerminalSize] = []
        var reply = ""
        controller.onSizeChange = { sizes.append($0) }
        controller.onTransportWrite = { reply += String(decoding: $0, as: UTF8.self) }
        let view = SurfaceContainerView(runtime: .shared)
        view.terminalAppearance = .init(theme: .fixture, fontSize: 13, fontFamily: "SF Mono")
        view.bind(controller: controller)
        window.contentView = view

        // Ask the parser for its bottom-right cell in the first buffered write.
        // The host uses the very first resize to start its PTY and replay.
        controller.processRemoteOutput(Data("\u{1b}[999;999H\u{1b}[6n".utf8))
        let deadline = Date(timeIntervalSinceNow: 5)
        while (reply.isEmpty || sizes.isEmpty) && Date() < deadline {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
        }

        let grid = try XCTUnwrap(controller.currentSize())
        XCTAssertEqual(reply, "\u{1b}[\(grid.rows);\(grid.columns)R")
        XCTAssertEqual(sizes, [grid])

        // A real viewport resize must still reach the host.
        window.setContentSize(NSSize(width: 620, height: 727))
        let resizeDeadline = Date(timeIntervalSinceNow: 5)
        while sizes.count < 2 && Date() < resizeDeadline {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
        }
        let resized = try XCTUnwrap(controller.currentSize())
        XCTAssertGreaterThan(resized.columns, grid.columns)
        XCTAssertEqual(sizes, [grid, resized])
    }

    func testFirstTmuxSizeReplyDuringStartupResizeMatchesAdvertisedGrid() throws {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: -20_000, y: -20_000, width: 476, height: 727),
            styleMask: [.borderless], backing: .buffered, defer: false
        )
        defer { window.orderOut(nil) }

        let controller = TerminiTerminalController()
        var sizes: [TerminiTerminalSize] = []
        var reply = ""
        controller.onSizeChange = { sizes.append($0) }
        controller.onTransportWrite = { reply += String(decoding: $0, as: UTF8.self) }
        let view = SurfaceContainerView(runtime: .shared)
        view.terminalAppearance = .init(theme: .fixture, fontSize: 13, fontFamily: "SF Mono")
        view.bind(controller: controller)
        window.contentView = view

        // A tmux attachment has size queries buffered while the host is still
        // laying out. Drive the real parser and a changing grid until the
        // first report. The cursor query also checks where output was parsed.
        controller.processRemoteOutput(Data("\u{1b}[18t\u{1b}[999;999H\u{1b}[6n".utf8))
        for step in 1...36 {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.005))
            if controller.currentSize() != nil { break }
            window.setContentSize(NSSize(width: 476 + step * 11, height: 727 - step * 8))
        }
        let deadline = Date(timeIntervalSinceNow: 5)
        while (!reply.hasSuffix("R") || sizes.isEmpty) && Date() < deadline {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
        }
        let grid = try XCTUnwrap(sizes.first)
        XCTAssertEqual(grid, controller.currentSize())
        XCTAssertEqual(reply, "\u{1b}[8;\(grid.rows);\(grid.columns)t\u{1b}[\(grid.rows);\(grid.columns)R")
        XCTAssertEqual(sizes, [grid])
    }
}
#endif
