import Foundation
import GhosttyKit

enum TerminiGhosttyConfigFactory {
    static func makeConfig(
        baseConfig: ghostty_config_t?,
        appearance: TerminiTerminalAppearance
    ) -> ghostty_config_t? {
        guard let baseConfig, let config = ghostty_config_clone(baseConfig) else {
            return nil
        }

        var modified = false

        if let fontSize = appearance.clampedGhosttyFontSize {
            ghostty_config_set_font_size(config, Float(fontSize))
            modified = true
        }

        if let fontFamily = appearance.normalizedFontFamilyName {
            let didSetFamily = fontFamily.withCString { value in
                ghostty_config_set_font_family(config, value, UInt(fontFamily.utf8.count))
            }

            guard didSetFamily else {
                ghostty_config_free(config)
                return nil
            }
            modified = true
        }

        // The C API has no per-key colour setter, so the theme reaches Ghostty
        // as a config file. Host files load after it and can override it.
        if let theme = appearance.theme {
            guard let path = TerminiThemeConfigFile.path(for: theme) else {
                ghostty_config_free(config)
                return nil
            }
            path.withCString { ghostty_config_load_file(config, $0) }
            modified = true
        }

        for path in appearance.extraConfigFilePaths {
            path.withCString { ghostty_config_load_file(config, $0) }
            modified = true
        }

        if modified {
            ghostty_config_finalize(config)
        }

        return config
    }
}

/// Writes each theme's Ghostty config once, named by a hash of its text,
/// in the process's temporary directory.
enum TerminiThemeConfigFile {
    static func path(for theme: TerminiTerminalTheme) -> String? {
        let text = theme.ghosttyConfigText
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("Termini/themes", isDirectory: true)
        let file = directory.appendingPathComponent(
            String(format: "%016llx.ghostty", fnv1a64(text))
        )
        if FileManager.default.fileExists(atPath: file.path) {
            return file.path
        }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file, options: .atomic)
            return file.path
        } catch {
            return nil
        }
    }

    private static func fnv1a64(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x0000_0100_0000_01b3
        }
        return hash
    }
}

extension TerminiTerminalAppearance {
    var clampedGhosttyFontSize: Double? {
        fontSize.map { min(max($0, 1), 255) }
    }

    var normalizedFontFamilyName: String? {
        guard let fontFamily else { return nil }
        let trimmed = fontFamily.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// True when this appearance changes the surface config at all.
    var hasConfigOverride: Bool {
        clampedGhosttyFontSize != nil || normalizedFontFamilyName != nil
            || theme != nil || !extraConfigFilePaths.isEmpty
    }
}
