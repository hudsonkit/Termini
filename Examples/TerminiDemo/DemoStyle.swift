#if os(macOS)
import CoreText
import Foundation
import Termini

/// One look for the demo window: a theme, a font and a few Ghostty settings,
/// all passed to the terminal through `TerminiTerminalAppearance`.
///
/// Paper is the default. Pick another in the Style menu, or launch with
/// `-demoStyle ink`.
enum DemoStyle: String, CaseIterable, Identifiable {
    case paper
    case ink
    case dragon

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ink: "Ink"
        case .paper: "Paper"
        case .dragon: "Dragon"
        }
    }

    var theme: TerminiTerminalTheme {
        switch self {
        case .ink: .flexokiDark
        case .paper: .flexokiLight
        case .dragon: .kanagawaDragon
        }
    }

    /// A font the demo bundles, or nil for Ghostty's built-in JetBrains Mono.
    var fontFamily: TerminiTerminalFontFamily? {
        switch self {
        case .ink: "Geist Mono"
        case .paper: "IBM Plex Mono"
        case .dragon: nil
        }
    }

    var fontSize: Double { 13 }

    /// The one theme color the window's own controls use.
    var accent: TerminiTerminalColor {
        switch self {
        case .ink: .init(hex: 0xDA702C)
        case .paper: .init(hex: 0xBC5215)
        case .dragon: .init(hex: 0xC4B28A)
        }
    }

    var appearance: TerminiTerminalAppearance {
        TerminiTerminalAppearance(
            theme: theme,
            fontSize: fontSize,
            fontFamily: fontFamily,
            // Padding, line height and cursor: Ghostty settings that
            // Termini has no property for go in a config file.
            extraConfigFilePaths: [ghosttyConfigPath].compactMap { $0 }
        )
    }

    private var ghosttyConfigPath: String? {
        Bundle.module.url(forResource: rawValue, withExtension: "ghostty", subdirectory: "Ghostty")?.path
    }
}

/// Registers the fonts in the demo's `Fonts` folder for this process, so
/// Ghostty can find them by family name. Nothing is installed.
enum DemoFonts {
    static func register() {
        guard let folder = Bundle.module.resourceURL?.appendingPathComponent("Fonts") else { return }
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)
        while let url = files?.nextObject() as? URL {
            guard ["otf", "ttf"].contains(url.pathExtension.lowercased()) else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

// MARK: - Themes

// Termini applies themes; it ships none. These are sample data, taken from
// their authors' published palettes. See Examples/TerminiDemo/NOTICE.md.
extension TerminiTerminalTheme {
    /// Flexoki Dark by Steph Ango (MIT), with Flexoki's iTerm2 ANSI mapping.
    /// Changed: bright black is base-600, not base-700, so comments and line
    /// numbers stay legible; selection is ui-2, not inverse.
    static let flexokiDark = TerminiTerminalTheme(
        id: "flexoki-dark",
        name: "Flexoki Dark",
        colorScheme: .dark,
        background: .init(hex: 0x100F0F),
        foreground: .init(hex: 0xCECDC3),
        cursor: .init(hex: 0xCECDC3),
        selectionBackground: .init(hex: 0x343331),
        selectionForeground: .init(hex: 0xCECDC3),
        ansiPalette: [
            .init(hex: 0x100F0F), .init(hex: 0xD14D41), .init(hex: 0x879A39), .init(hex: 0xD0A215),
            .init(hex: 0x4385BE), .init(hex: 0xCE5D97), .init(hex: 0x3AA99F), .init(hex: 0x878580),
            .init(hex: 0x6F6E69), .init(hex: 0xAF3029), .init(hex: 0x66800B), .init(hex: 0xAD8301),
            .init(hex: 0x205EA6), .init(hex: 0xA02F6F), .init(hex: 0x24837B), .init(hex: 0xCECDC3)
        ]
    )

    /// Flexoki Light by Steph Ango (MIT), with Flexoki's iTerm2 ANSI mapping.
    /// Changed: bright black is base-500, not base-300 (2.0:1 on paper);
    /// selection is ui, not inverse.
    static let flexokiLight = TerminiTerminalTheme(
        id: "flexoki-light",
        name: "Flexoki Light",
        colorScheme: .light,
        background: .init(hex: 0xFFFCF0),
        foreground: .init(hex: 0x100F0F),
        cursor: .init(hex: 0x100F0F),
        selectionBackground: .init(hex: 0xE6E4D9),
        selectionForeground: .init(hex: 0x100F0F),
        ansiPalette: [
            .init(hex: 0x100F0F), .init(hex: 0xAF3029), .init(hex: 0x66800B), .init(hex: 0xAD8301),
            .init(hex: 0x205EA6), .init(hex: 0xA02F6F), .init(hex: 0x24837B), .init(hex: 0x6F6E69),
            .init(hex: 0x878580), .init(hex: 0xD14D41), .init(hex: 0x879A39), .init(hex: 0xD0A215),
            .init(hex: 0x4385BE), .init(hex: 0xCE5D97), .init(hex: 0x3AA99F), .init(hex: 0xCECDC3)
        ]
    )

    /// Kanagawa Dragon by Tommaso Laurenzi (MIT), from kanagawa.nvim's
    /// Ghostty theme. Changed: bright black is dragonAsh, not dragonGray, so
    /// comments sit below the text the way they do in the editor theme.
    static let kanagawaDragon = TerminiTerminalTheme(
        id: "kanagawa-dragon",
        name: "Kanagawa Dragon",
        colorScheme: .dark,
        background: .init(hex: 0x181616),
        foreground: .init(hex: 0xC5C9C5),
        cursor: .init(hex: 0xC8C093),
        selectionBackground: .init(hex: 0x2D4F67),
        selectionForeground: .init(hex: 0xC8C093),
        ansiPalette: [
            .init(hex: 0x0D0C0C), .init(hex: 0xC4746E), .init(hex: 0x8A9A7B), .init(hex: 0xC4B28A),
            .init(hex: 0x8BA4B0), .init(hex: 0xA292A3), .init(hex: 0x8EA4A2), .init(hex: 0xC8C093),
            .init(hex: 0x737C73), .init(hex: 0xE46876), .init(hex: 0x87A987), .init(hex: 0xE6C384),
            .init(hex: 0x7FB4CA), .init(hex: 0x938AA9), .init(hex: 0x7AA89F), .init(hex: 0xC5C9C5)
        ]
    )
}
#endif
