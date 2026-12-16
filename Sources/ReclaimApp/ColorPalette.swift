import AppKit
import PlatformAbstraction
import RulesEngine
import SwiftUI

/// Provides calm, refined macOS colors for file categories, ages, and risk badges
/// across Standard, Color-Blind-Safe, and High-Contrast palettes.
enum ReclaimPalette {
    static func color(for kind: FileKind, mode: ColorPaletteMode) -> Color {
        switch mode {
        case .standard:
            return standardColor(for: kind)
        case .colorBlindSafe:
            return colorBlindSafeColor(for: kind)
        case .highContrast:
            return highContrastColor(for: kind)
        }
    }

    static func color(forAgeTimestamp timestamp: Int32, referenceDate: Date, mode: ColorPaletteMode) -> Color {
        guard timestamp > 0 else {
            return mode == .highContrast ? Color.gray : Color(nsColor: .tertiaryLabelColor)
        }
        let ageDays = max(0, referenceDate.timeIntervalSince1970 - TimeInterval(timestamp)) / 86_400
        switch mode {
        case .standard:
            if ageDays < 7 { return Color(red: 0.24, green: 0.68, blue: 0.56) }
            if ageDays < 30 { return Color(red: 0.31, green: 0.57, blue: 0.85) }
            if ageDays < 180 { return Color(red: 0.60, green: 0.53, blue: 0.82) }
            if ageDays < 365 { return Color(red: 0.86, green: 0.62, blue: 0.29) }
            return Color(red: 0.78, green: 0.39, blue: 0.36)
        case .colorBlindSafe:
            // Okabe-Ito inspired progression
            if ageDays < 7 { return Color(red: 0.00, green: 0.62, blue: 0.45) }
            if ageDays < 30 { return Color(red: 0.34, green: 0.71, blue: 0.91) }
            if ageDays < 180 { return Color(red: 0.00, green: 0.45, blue: 0.70) }
            if ageDays < 365 { return Color(red: 0.90, green: 0.62, blue: 0.00) }
            return Color(red: 0.84, green: 0.37, blue: 0.00)
        case .highContrast:
            if ageDays < 7 { return Color(red: 0.08, green: 0.76, blue: 0.48) }
            if ageDays < 30 { return Color(red: 0.14, green: 0.58, blue: 0.98) }
            if ageDays < 180 { return Color(red: 0.58, green: 0.36, blue: 0.98) }
            if ageDays < 365 { return Color(red: 0.98, green: 0.68, blue: 0.08) }
            return Color(red: 0.95, green: 0.24, blue: 0.24)
        }
    }

    static func color(forFolderIndex index: Int, mode: ColorPaletteMode) -> Color {
        let palette: [Color]
        switch mode {
        case .standard:
            palette = [
                Color(red: 0.31, green: 0.56, blue: 0.85),
                Color(red: 0.25, green: 0.67, blue: 0.58),
                Color(red: 0.57, green: 0.49, blue: 0.84),
                Color(red: 0.86, green: 0.59, blue: 0.29),
                Color(red: 0.78, green: 0.43, blue: 0.55),
                Color(red: 0.36, green: 0.68, blue: 0.77),
                Color(red: 0.53, green: 0.66, blue: 0.38),
                Color(red: 0.72, green: 0.52, blue: 0.41)
            ]
        case .colorBlindSafe:
            palette = [
                Color(red: 0.00, green: 0.45, blue: 0.70),
                Color(red: 0.90, green: 0.62, blue: 0.00),
                Color(red: 0.00, green: 0.62, blue: 0.45),
                Color(red: 0.80, green: 0.47, blue: 0.65),
                Color(red: 0.34, green: 0.71, blue: 0.91),
                Color(red: 0.84, green: 0.37, blue: 0.00),
                Color(red: 0.94, green: 0.89, blue: 0.26)
            ]
        case .highContrast:
            palette = [
                Color(red: 0.12, green: 0.54, blue: 0.98),
                Color(red: 0.96, green: 0.62, blue: 0.05),
                Color(red: 0.05, green: 0.76, blue: 0.46),
                Color(red: 0.88, green: 0.28, blue: 0.68),
                Color(red: 0.12, green: 0.78, blue: 0.92),
                Color(red: 0.95, green: 0.30, blue: 0.18),
                Color(red: 0.60, green: 0.38, blue: 0.98)
            ]
        }
        let safeIdx = abs(index) % palette.count
        return palette[safeIdx]
    }

    static func riskColor(_ risk: RiskLevel, mode: ColorPaletteMode) -> Color {
        switch (risk, mode) {
        case (.safe, .standard):
            return Color(red: 0.20, green: 0.68, blue: 0.42)
        case (.review, .standard):
            return Color(red: 0.87, green: 0.62, blue: 0.16)
        case (.advanced, .standard):
            return Color(red: 0.84, green: 0.30, blue: 0.28)
        case (.safe, .colorBlindSafe):
            return Color(red: 0.00, green: 0.62, blue: 0.45)
        case (.review, .colorBlindSafe):
            return Color(red: 0.90, green: 0.62, blue: 0.00)
        case (.advanced, .colorBlindSafe):
            return Color(red: 0.84, green: 0.37, blue: 0.00)
        case (.safe, .highContrast):
            return Color(red: 0.06, green: 0.78, blue: 0.42)
        case (.review, .highContrast):
            return Color(red: 0.98, green: 0.70, blue: 0.02)
        case (.advanced, .highContrast):
            return Color(red: 0.96, green: 0.18, blue: 0.18)
        }
    }

    // MARK: - Kind Palettes

    private static func standardColor(for kind: FileKind) -> Color {
        switch kind {
        case .folder: Color(red: 0.33, green: 0.58, blue: 0.86)
        case .app: Color(red: 0.39, green: 0.50, blue: 0.88)
        case .archive: Color(red: 0.78, green: 0.53, blue: 0.33)
        case .audio: Color(red: 0.79, green: 0.43, blue: 0.60)
        case .video: Color(red: 0.60, green: 0.45, blue: 0.82)
        case .image: Color(red: 0.25, green: 0.67, blue: 0.62)
        case .document: Color(red: 0.35, green: 0.66, blue: 0.45)
        case .code: Color(red: 0.31, green: 0.66, blue: 0.78)
        case .developer: Color(red: 0.85, green: 0.58, blue: 0.26)
        case .cache: Color(red: 0.84, green: 0.46, blue: 0.38)
        case .log: Color(red: 0.64, green: 0.58, blue: 0.50)
        case .diskImage: Color(red: 0.74, green: 0.42, blue: 0.42)
        case .backup: Color(red: 0.52, green: 0.64, blue: 0.38)
        case .system: Color(red: 0.52, green: 0.56, blue: 0.64)
        case .other: Color(red: 0.56, green: 0.60, blue: 0.65)
        }
    }

    private static func colorBlindSafeColor(for kind: FileKind) -> Color {
        // Okabe-Ito colorblind-safe palette variations
        switch kind {
        case .folder: Color(red: 0.00, green: 0.45, blue: 0.70)
        case .app: Color(red: 0.34, green: 0.71, blue: 0.91)
        case .archive: Color(red: 0.90, green: 0.62, blue: 0.00)
        case .audio: Color(red: 0.80, green: 0.47, blue: 0.65)
        case .video: Color(red: 0.52, green: 0.34, blue: 0.70)
        case .image: Color(red: 0.00, green: 0.62, blue: 0.45)
        case .document: Color(red: 0.22, green: 0.72, blue: 0.56)
        case .code: Color(red: 0.20, green: 0.58, blue: 0.82)
        case .developer: Color(red: 0.84, green: 0.37, blue: 0.00)
        case .cache: Color(red: 0.94, green: 0.78, blue: 0.20)
        case .log: Color(red: 0.55, green: 0.55, blue: 0.58)
        case .diskImage: Color(red: 0.72, green: 0.32, blue: 0.14)
        case .backup: Color(red: 0.14, green: 0.50, blue: 0.38)
        case .system: Color(red: 0.42, green: 0.46, blue: 0.54)
        case .other: Color(red: 0.62, green: 0.65, blue: 0.68)
        }
    }

    private static func highContrastColor(for kind: FileKind) -> Color {
        switch kind {
        case .folder: Color(red: 0.10, green: 0.52, blue: 0.98)
        case .app: Color(red: 0.36, green: 0.36, blue: 0.98)
        case .archive: Color(red: 0.94, green: 0.52, blue: 0.08)
        case .audio: Color(red: 0.92, green: 0.22, blue: 0.58)
        case .video: Color(red: 0.64, green: 0.24, blue: 0.96)
        case .image: Color(red: 0.04, green: 0.76, blue: 0.62)
        case .document: Color(red: 0.12, green: 0.78, blue: 0.32)
        case .code: Color(red: 0.08, green: 0.72, blue: 0.92)
        case .developer: Color(red: 0.98, green: 0.66, blue: 0.02)
        case .cache: Color(red: 0.95, green: 0.24, blue: 0.24)
        case .log: Color(red: 0.58, green: 0.52, blue: 0.44)
        case .diskImage: Color(red: 0.84, green: 0.16, blue: 0.30)
        case .backup: Color(red: 0.42, green: 0.76, blue: 0.12)
        case .system: Color(red: 0.44, green: 0.48, blue: 0.58)
        case .other: Color(red: 0.52, green: 0.55, blue: 0.60)
        }
    }
}
