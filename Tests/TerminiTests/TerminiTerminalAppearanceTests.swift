import XCTest
import GhosttyKit
@testable import Termini

final class TerminiTerminalAppearanceTests: XCTestCase {
    private enum GhosttyTestBootstrap {
        static let initializeResult: Int32 = {
            var noArguments: [UnsafeMutablePointer<CChar>?] = [nil]
            return ghostty_init(0, &noArguments)
        }()
    }

    private func makeBaseConfig() -> ghostty_config_t {
        XCTAssertEqual(GhosttyTestBootstrap.initializeResult, GHOSTTY_SUCCESS)
        guard let config = ghostty_config_new() else {
            XCTFail("Expected a Ghostty config.")
            fatalError("Ghostty config unavailable")
        }
        ghostty_config_finalize(config)
        return config
    }

    private func fontSize(from config: ghostty_config_t?) -> Float {
        guard let config else {
            XCTFail("Expected a Ghostty config.")
            return 0
        }
        var fontSize: Float = 0
        let success = ghostty_config_get(config, &fontSize, "font-size", UInt("font-size".utf8.count))
        XCTAssertTrue(success)
        return fontSize
    }

    private func fontFamilies(from config: ghostty_config_t?) -> [String] {
        guard let config else { return [] }
        let count = Int(ghostty_config_font_family_count(config))
        return (0..<count).compactMap { index in
            String(cString: ghostty_config_font_family_get(config, UInt32(index)))
        }
    }

    private func color(_ key: String, from config: ghostty_config_t?) -> UInt32? {
        guard let config else { return nil }
        var value = ghostty_config_color_s()
        guard ghostty_config_get(config, &value, key, UInt(key.utf8.count)) else { return nil }
        return UInt32(value.r) << 16 | UInt32(value.g) << 8 | UInt32(value.b)
    }

    private func paletteColor(_ index: Int, from config: ghostty_config_t?) -> UInt32? {
        guard let config else { return nil }
        var palette = ghostty_config_palette_s()
        guard ghostty_config_get(config, &palette, "palette", UInt("palette".utf8.count)) else { return nil }
        let value = withUnsafeBytes(of: &palette.colors) { raw in
            raw.bindMemory(to: ghostty_config_color_s.self)[index]
        }
        return UInt32(value.r) << 16 | UInt32(value.g) << 8 | UInt32(value.b)
    }

    func testThemeConfigTextListsColorsAndFullPalette() {
        let text = TerminiTerminalTheme.fixture.ghosttyConfigText

        XCTAssertTrue(text.contains("background = #0D1321\n"))
        XCTAssertTrue(text.contains("foreground = #E6EDF7\n"))
        XCTAssertTrue(text.contains("cursor-color = #FF8A5B\n"))
        XCTAssertTrue(text.contains("selection-background = #243B53\n"))
        XCTAssertTrue(text.contains("palette = 0=#172033\n"))
        XCTAssertTrue(text.contains("palette = 15=#FFFFFF\n"))
    }

    func testThemeConfigFileIsStableForTheSameTheme() {
        let first = TerminiThemeConfigFile.path(for: .fixture)
        let second = TerminiThemeConfigFile.path(for: .fixture)

        XCTAssertNotNil(first)
        XCTAssertEqual(first, second)
    }

    func testConfigFactoryAppliesThemeAsConfigDefaults() {
        let baseConfig = makeBaseConfig()
        defer { ghostty_config_free(baseConfig) }

        let config = TerminiGhosttyConfigFactory.makeConfig(
            baseConfig: baseConfig,
            appearance: .init(theme: .fixture)
        )
        defer { ghostty_config_free(config) }

        XCTAssertEqual(config.map { ghostty_config_diagnostics_count($0) }, 0)
        XCTAssertEqual(color("background", from: config), 0x0D1321)
        XCTAssertEqual(color("foreground", from: config), 0xE6EDF7)
        XCTAssertEqual(paletteColor(1, from: config), 0xFF6B6B)
        XCTAssertEqual(paletteColor(15, from: config), 0xFFFFFF)
    }

    func testConfigFactoryReturnsToBaseColorsWhenThemeIsCleared() {
        let baseConfig = makeBaseConfig()
        defer { ghostty_config_free(baseConfig) }
        let baseBackground = color("background", from: baseConfig)

        let themed = TerminiGhosttyConfigFactory.makeConfig(
            baseConfig: baseConfig,
            appearance: .init(theme: .fixture)
        )
        defer { ghostty_config_free(themed) }
        let cleared = TerminiGhosttyConfigFactory.makeConfig(
            baseConfig: baseConfig,
            appearance: .default
        )
        defer { ghostty_config_free(cleared) }

        XCTAssertNotEqual(color("background", from: themed), baseBackground)
        XCTAssertEqual(color("background", from: cleared), baseBackground)
    }

    func testHostConfigFilesOverrideTheTheme() throws {
        let baseConfig = makeBaseConfig()
        defer { ghostty_config_free(baseConfig) }
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("termini-host-override-\(UUID().uuidString).ghostty")
        try "background = #123456\n".write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }

        let config = TerminiGhosttyConfigFactory.makeConfig(
            baseConfig: baseConfig,
            appearance: .init(theme: .fixture, extraConfigFilePaths: [file.path])
        )
        defer { ghostty_config_free(config) }

        XCTAssertEqual(color("background", from: config), 0x123456)
        XCTAssertEqual(color("foreground", from: config), 0xE6EDF7)
    }

    func testConfigFactoryAppliesFontSizeAndFontFamilyOverrides() {
        let baseConfig = makeBaseConfig()
        defer { ghostty_config_free(baseConfig) }

        let config = TerminiGhosttyConfigFactory.makeConfig(
            baseConfig: baseConfig,
            appearance: .init(
                fontSize: 18,
                fontFamily: .init(name: "SF Mono")
            )
        )
        defer { ghostty_config_free(config) }

        XCTAssertEqual(fontSize(from: config), 18)
        XCTAssertEqual(fontFamilies(from: config), ["SF Mono"])
    }

    func testConfigFactoryResetsToAmbientFontValuesWhenOverridesAreRemoved() {
        let baseConfig = makeBaseConfig()
        defer { ghostty_config_free(baseConfig) }

        ghostty_config_set_font_size(baseConfig, 15)
        _ = "JetBrains Mono".withCString { value in
            ghostty_config_set_font_family(baseConfig, value, UInt("JetBrains Mono".utf8.count))
        }
        ghostty_config_finalize(baseConfig)

        let customConfig = TerminiGhosttyConfigFactory.makeConfig(
            baseConfig: baseConfig,
            appearance: .init(
                fontSize: 20,
                fontFamily: .init(name: "SF Mono")
            )
        )
        defer { ghostty_config_free(customConfig) }

        XCTAssertEqual(fontSize(from: customConfig), 20)
        XCTAssertEqual(fontFamilies(from: customConfig), ["SF Mono"])

        let ambientConfig = TerminiGhosttyConfigFactory.makeConfig(
            baseConfig: baseConfig,
            appearance: .default
        )
        defer { ghostty_config_free(ambientConfig) }

        XCTAssertEqual(fontSize(from: ambientConfig), 15)
        XCTAssertEqual(fontFamilies(from: ambientConfig), ["JetBrains Mono"])
    }

    func testConfigFactoryTrimsWhitespaceOnlyFontFamilyOverrides() {
        let baseConfig = makeBaseConfig()
        defer { ghostty_config_free(baseConfig) }

        let config = TerminiGhosttyConfigFactory.makeConfig(
            baseConfig: baseConfig,
            appearance: .init(fontFamily: .init(name: "   "))
        )
        defer { ghostty_config_free(config) }

        XCTAssertEqual(fontFamilies(from: config), [])
    }
}
