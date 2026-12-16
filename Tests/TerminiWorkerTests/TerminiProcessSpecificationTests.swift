#if os(macOS)
import CoreText
import Foundation
import XCTest
@testable import TerminiWorker

final class TerminiProcessSpecificationTests: XCTestCase {
    func testDefaultSpecKeepsTheWireShape() throws {
        let data = try JSONEncoder().encode(TerminiProcessSpecification())
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(Set(object.keys), ["executable", "arguments", "environment", "workingDirectory", "fontFamily", "fontSize", "version"])
    }

    func testSpecWithoutOverridesDecodes() throws {
        let plain = #"{"executable":"/bin/zsh","arguments":["-l"],"environment":{},"workingDirectory":"/tmp","fontFamily":"Menlo","fontSize":13,"version":1}"#
        let spec = try JSONDecoder().decode(TerminiProcessSpecification.self, from: Data(plain.utf8))
        XCTAssertNil(spec.fontStyle)
        XCTAssertNil(spec.fontFilePaths)
    }

    func testSpecWithOverridesRoundTripsWithoutChangingWireVersion() throws {
        let spec = TerminiProcessSpecification(fontFamily: "SF Mono", fontSize: 13, fontStyle: "Light", fontFilePaths: TerminiSystemFonts.sfMonoFilePaths)
        XCTAssertEqual(try JSONDecoder().decode(TerminiProcessSpecification.self, from: JSONEncoder().encode(spec)), spec)
        XCTAssertEqual(spec.version, 1)
    }

    func testStyleCannotExtendTheConfigurationLine() {
        for style in ["Light", "Semi Bold", "W3"] {
            XCTAssertTrue(TerminiProcessSpecification.isValidFontStyle(style), style)
        }
        for style in ["", " Light", "Light ", "Light\nfont-family = X", "a=b", "\"Light\"", "Li\0ght", "Légère", String(repeating: "a", count: 65)] {
            XCTAssertFalse(TerminiProcessSpecification.isValidFontStyle(style), style)
        }
    }

    func testThemeBecomesColorLinesOnly() throws {
        let theme = TerminiWorkerTheme(background: "#0D1321", foreground: "#e6edf7", cursor: "#6CE5B1",
                                       selectionBackground: "#22304A", palette: ["#000000", "#FF6B6B"])
        XCTAssertEqual(theme.configurationText, """
        background = #0D1321
        foreground = #e6edf7
        cursor-color = #6CE5B1
        selection-background = #22304A
        palette = 0=#000000
        palette = 1=#FF6B6B

        """)
        let spec = TerminiProcessSpecification(theme: theme)
        XCTAssertEqual(try JSONDecoder().decode(TerminiProcessSpecification.self, from: JSONEncoder().encode(spec)), spec)
        XCTAssertEqual(spec.version, 1)
    }

    func testThemeRejectsAnythingButHexColors() {
        for color in ["red", "#12345", "#1234567", "#GGGGGG", " #123456", "#123456\nfont-family = X", "#12345\0"] {
            XCTAssertNil(TerminiWorkerTheme(background: color, foreground: "#FFFFFF").configurationText, color)
            XCTAssertNil(TerminiWorkerTheme(background: "#000000", foreground: "#FFFFFF", cursor: color).configurationText, color)
            XCTAssertNil(TerminiWorkerTheme(background: "#000000", foreground: "#FFFFFF", palette: [color]).configurationText, color)
        }
        XCTAssertNil(TerminiWorkerTheme(background: "#000000", foreground: "#FFFFFF",
                                        palette: Array(repeating: "#000000", count: 17)).configurationText)
    }

    func testFontRegistrationRejectsNonSystemAndTraversalPaths() {
        for path in ["/Users/test/Fonts/custom.otf", "/System/Library/Fonts/../../../Users/test/Fonts/custom.otf", "/System/Library/Fonts/file.conf", "SF-Mono-Light.otf", "/System/Library/Fonts/a\0.ttf"] {
            XCTAssertFalse(TerminiSystemFonts.isAllowedFilePath(path), path)
        }
        XCTAssertFalse(TerminiSystemFonts.register(Array(repeating: "/System/Library/Fonts/a.ttf", count: 33)))
    }

    func testInstalledSFMonoLightRegistersInThisProcess() throws {
        guard TerminiSystemFonts.sfMonoFilePaths.contains(where: { $0.hasSuffix("/SF-Mono-Light.otf") }) else {
            throw XCTSkip("This macOS installation does not include Terminal's SF Mono Light font")
        }
        XCTAssertTrue(TerminiSystemFonts.registeredSFMono)
        let font = CTFontCreateWithName("SFMono-Light" as CFString, 13, nil)
        XCTAssertEqual(CTFontCopyPostScriptName(font) as String, "SFMono-Light")
        XCTAssertEqual(CTFontCopyFamilyName(font) as String, "SF Mono")
        // Registering an installed face again still succeeds.
        XCTAssertTrue(TerminiSystemFonts.register(TerminiSystemFonts.sfMonoFilePaths))
    }
}
#endif
