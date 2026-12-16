import CleanupPlanner
import PlatformAbstraction
import RulesEngine
import SwiftUI

extension FileKind {
    var systemImage: String {
        switch self {
        case .folder: "folder.fill"
        case .app: "app.badge"
        case .archive: "archivebox.fill"
        case .audio: "waveform"
        case .video: "film.fill"
        case .image: "photo.fill"
        case .document: "doc.text.fill"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .developer: "hammer.fill"
        case .cache: "tray.full.fill"
        case .log: "doc.plaintext"
        case .diskImage: "opticaldiscdrive.fill"
        case .backup: "externaldrive.badge.timemachine"
        case .system: "gearshape.fill"
        case .other: "doc.fill"
        }
    }
}

extension RiskLevel {
    var systemImage: String {
        switch self {
        case .safe: "checkmark.shield.fill"
        case .review: "exclamationmark.triangle.fill"
        case .advanced: "exclamationmark.octagon.fill"
        }
    }
}

extension CleanupActionType {
    var systemImage: String {
        switch self {
        case .moveToTrash: "trash"
        case .deletePermanently: "trash.slash.fill"
        case .moveToFolder: "folder.badge.arrow.right"
        case .compressArchive: "doc.zipper"
        case .ignoreForever: "eye.slash"
        }
    }
}

extension ProtectedCategory {
    var systemImage: String {
        switch self {
        case .systemVolumeOrOS: "internaldrive.fill"
        case .coreLibrary: "building.columns.fill"
        case .sipProtected: "lock.shield.fill"
        case .appOwnBundle: "app.badge.checkmark"
        case .mediaOrMailLibrary: "photo.on.rectangle.angled"
        case .openFile: "doc.badge.clock"
        case .recentlyModified: "clock.arrow.circlepath"
        case .userDocumentNeedsReview: "person.text.rectangle"
        case .applicationUninstallFlow: "shippingbox.fill"
        }
    }
}

extension AppearanceMode {
    var systemImage: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max.fill"
        case .dark: "moon.stars.fill"
        }
    }
}

extension SizeUnitStyle {
    var systemImage: String {
        switch self {
        case .decimal: "number.circle"
        case .binary: "cpu"
        }
    }
}

extension ColorPaletteMode {
    var systemImage: String {
        switch self {
        case .standard: "paintpalette"
        case .colorBlindSafe: "eye"
        case .highContrast: "circle.lefthalf.striped.horizontal"
        }
    }
}
