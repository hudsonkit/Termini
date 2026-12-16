#if os(macOS)
import AppKit
import IOSurface
import XCTest
@testable import TerminiWorker

/// Drives a session against an in-memory service. No XPC worker, PTY, or app
/// bundle is involved.
@MainActor
final class TerminiWorkerSessionTests: XCTestCase {
    private final class Service: NSObject, TerminiWorkerService {
        var opened: ((String?) -> Void)?
        var inputTexts: [String] = []
        var closed: [String] = []
        var identifiers: [String] = []
        func open(_ identifier: String, specification: Data, reply: @escaping (String?) -> Void) {
            identifiers.append(identifier); opened = reply
        }
        func close(_ identifier: String, reply: @escaping () -> Void) { closed.append(identifier); reply() }
        func input(_ identifier: String, sequence: UInt64, event: Data, reply: @escaping (Bool) -> Void) {
            inputTexts.append((try? JSONDecoder().decode(TerminiInputEvent.self, from: event))?.text ?? "<undecodable>"); reply(true)
        }
        func configure(_ identifier: String, revision: UInt64, width: Int, height: Int, scale: Double, visible: Bool, focused: Bool, reply: @escaping (String?) -> Void) { reply(nil) }
        func acquire(_ identifier: String, reply: @escaping (IOSurface?, UInt64) -> Void) { reply(nil, 0) }
        func release(_ identifier: String, sequence: UInt64, reply: @escaping (Bool) -> Void) { reply(true) }
        func cancelAcquire(_ identifier: String, reply: @escaping () -> Void) { reply() }
        func selection(_ identifier: String, reply: @escaping (String) -> Void) { reply("") }
    }

    private func wait(_ description: String, until condition: () -> Bool) async {
        for _ in 0..<500 {
            if condition() { return }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTFail("Timed out: \(description)")
    }

    func testStartupInputDrainsInOrderAndLastOwnerClosesTheSession() async {
        _ = NSApplication.shared
        let service = Service()
        TerminiWorkerSession.installTestService(service)

        var session: TerminiWorkerSession? = TerminiWorkerSession()
        session!.start()
        XCTAssertTrue(session!.acceptsInput)
        XCTAssertFalse(session!.isRunning)
        session!.send(Data("first".utf8)); session!.send(Data("second".utf8))
        XCTAssertEqual(session!.queuedInputCount, 2)

        await wait("open request") { service.opened != nil }
        XCTAssertTrue(service.inputTexts.isEmpty, "input must wait for the worker")
        service.opened!(nil); service.opened = nil
        await wait("startup queue drained") { service.inputTexts.count == 2 }
        XCTAssertEqual(service.inputTexts, ["first", "second"])

        let identifier = service.identifiers[0]
        weak var released = session
        session = nil
        await wait("last owner closes the worker session") { released == nil && service.closed.contains(identifier) }

        let stopped = TerminiWorkerSession()
        stopped.start(); stopped.send(Data("must not reach the worker".utf8))
        await wait("second open request") { service.opened != nil }
        let reply = service.opened!; service.opened = nil
        stopped.stop(); reply(nil)
        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertFalse(stopped.acceptsInput)
        XCTAssertEqual(stopped.queuedInputCount, 0)
        XCTAssertEqual(service.inputTexts, ["first", "second"])
    }

    func testSpecificationRejectsUnsafeFontStyles() {
        XCTAssertTrue(TerminiProcessSpecification.isValidFontStyle("Semibold Italic"))
        XCTAssertFalse(TerminiProcessSpecification.isValidFontStyle(" Bold"))
        XCTAssertFalse(TerminiProcessSpecification.isValidFontStyle("Bold\nfont-family = x"))
        XCTAssertFalse(TerminiSystemFonts.isAllowedFilePath("/tmp/evil.otf"))
    }
}
#endif
