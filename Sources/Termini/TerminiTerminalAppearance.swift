import Foundation

public enum TerminiTerminalColorScheme: String, CaseIterable, Codable, Identifiable, Sendable {
    case dark
    case light

    public var id: Self { self }
}

public struct TerminiTerminalColor: Hashable, Codable, Sendable {
    public var red: UInt8
    public var green: UInt8
    public var blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public init(hex: UInt32) {
        self.red = UInt8((hex >> 16) & 0xFF)
        self.green = UInt8((hex >> 8) & 0xFF)
        self.blue = UInt8(hex & 0xFF)
    }

    var ghosttyHex: String {
        String(format: "#%02X%02X%02X", red, green, blue)
    }
}

public struct TerminiTerminalTheme: Hashable, Codable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var colorScheme: TerminiTerminalColorScheme
    public var background: TerminiTerminalColor
    public var foreground: TerminiTerminalColor
    public var cursor: TerminiTerminalColor
    public var selectionBackground: TerminiTerminalColor?
    public var selectionForeground: TerminiTerminalColor?
    public var ansiPalette: [TerminiTerminalColor]

    public init(
        id: String,
        name: String,
        colorScheme: TerminiTerminalColorScheme,
        background: TerminiTerminalColor,
        foreground: TerminiTerminalColor,
        cursor: TerminiTerminalColor,
        selectionBackground: TerminiTerminalColor? = nil,
        selectionForeground: TerminiTerminalColor? = nil,
        ansiPalette: [TerminiTerminalColor]
    ) {
        precondition(ansiPalette.count == 16, "Ghostty themes require a 16-color ANSI palette.")
        self.id = id
        self.name = name
        self.colorScheme = colorScheme
        self.background = background
        self.foreground = foreground
        self.cursor = cursor
        self.selectionBackground = selectionBackground
        self.selectionForeground = selectionForeground
        self.ansiPalette = ansiPalette
    }

    /// The theme as Ghostty config lines. Termini loads these into each
    /// surface's config, so the theme is the terminal's default palette:
    /// a program that resets colors (OSC 104/110/111, terminfo `oc`) returns
    /// to the theme, not to Ghostty's built-in colors.
    var ghosttyConfigText: String {
        var lines = [
            "background = \(background.ghosttyHex)",
            "foreground = \(foreground.ghosttyHex)",
            "cursor-color = \(cursor.ghosttyHex)",
        ]
        if let selectionBackground {
            lines.append("selection-background = \(selectionBackground.ghosttyHex)")
        }
        if let selectionForeground {
            lines.append("selection-foreground = \(selectionForeground.ghosttyHex)")
        }
        lines += ansiPalette.enumerated().map { index, color in
            "palette = \(index)=\(color.ghosttyHex)"
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

public struct TerminiTerminalFontFamily: Hashable, Codable, Sendable, Identifiable, ExpressibleByStringLiteral {
    public var name: String

    public var id: String { name }

    public init(name: String) {
        self.name = name
    }

    public init(stringLiteral value: StringLiteralType) {
        self.init(name: value)
    }
}

public struct TerminiTerminalAppearance: Hashable, Codable, Sendable {
    public var theme: TerminiTerminalTheme?
    public var fontSize: Double?
    public var fontFamily: TerminiTerminalFontFamily?
    /// Extra libghostty config files to load into each surface's config (applied
    /// after fonts, before finalize). Host apps can use this to inject colours
    /// or any other ghostty config keys the C API has no per-key setter for.
    public var extraConfigFilePaths: [String]

    public init(
        theme: TerminiTerminalTheme? = nil,
        fontSize: Double? = nil,
        fontFamily: TerminiTerminalFontFamily? = nil,
        extraConfigFilePaths: [String] = []
    ) {
        self.theme = theme
        self.fontSize = fontSize
        self.fontFamily = fontFamily
        self.extraConfigFilePaths = extraConfigFilePaths
    }

    public static let `default` = TerminiTerminalAppearance()
}
