#if os(macOS)
import AppKit
import XCTest
@testable import Termini

@MainActor
final class TerminiTransportLifetimeTests: XCTestCase {
    func testClosingSurfaceDropsQueuedWrites() throws {
        _ = NSApplication.shared
        let controller = TerminiTerminalController()
        var writes: [Data] = []
        controller.onTransportWrite = { writes.append($0) }
        weak var closed: SurfaceContainerView?

        try autoreleasepool {
            let window = NSWindow(
                contentRect: NSRect(x: -20_000, y: -20_000, width: 480, height: 320),
                styleMask: [.borderless], backing: .buffered, defer: false
            )
            window.isReleasedWhenClosed = false
            let view = SurfaceContainerView(runtime: .shared)
            closed = view
            view.bind(controller: controller)
            window.contentView = view

            // Confirm the real parser and transport are live before closing.
            let query = Data("\u{1b}[2;3H\u{1b}[6n".utf8)
            controller.processRemoteOutput(query)
            let deadline = Date(timeIntervalSinceNow: 5)
            while writes.isEmpty && Date() < deadline {
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
            }
            XCTAssertEqual(writes, [Data("\u{1b}[2;3R".utf8)])
            writes.removeAll()

            // Close in the same main-loop turn as the input. Keep the controller
            // alive so a stale write can't pass just because its listener left.
            let key = try XCTUnwrap(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: "a",
                charactersIgnoringModifiers: "a", isARepeat: false, keyCode: 0
            ))
            view.keyDown(with: key)
            controller.processRemoteOutput(query)
            window.contentView = nil
            window.close()
            CATransaction.flush()
        }

        XCTAssertNil(closed)
        let drained = expectation(description: "queued transport writes drained")
        DispatchQueue.main.async { drained.fulfill() }
        wait(for: [drained], timeout: 5)
        XCTAssertTrue(writes.isEmpty)
        withExtendedLifetime(controller) {}
    }
}
#endif
