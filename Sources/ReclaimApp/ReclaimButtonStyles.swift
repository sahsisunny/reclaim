import SwiftUI

enum ReclaimButtonVariant {
    case primary(tint: Color)
    case secondary
    case destructive(prominent: Bool)
    case ghost
    case link(tint: Color)
}

struct ReclaimPrimaryButtonStyle: ButtonStyle {
    var tint: Color = .accentColor
    var fullWidth: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        ReclaimStyledButtonBody(
            configuration: configuration,
            variant: .primary(tint: tint),
            fullWidth: fullWidth
        )
    }
}

struct ReclaimSecondaryButtonStyle: ButtonStyle {
    var fullWidth: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        ReclaimStyledButtonBody(
            configuration: configuration,
            variant: .secondary,
            fullWidth: fullWidth
        )
    }
}

struct ReclaimDestructiveButtonStyle: ButtonStyle {
    var prominent: Bool = false
    var fullWidth: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        ReclaimStyledButtonBody(
            configuration: configuration,
            variant: .destructive(prominent: prominent),
            fullWidth: fullWidth
        )
    }
}

struct ReclaimGhostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ReclaimStyledButtonBody(
            configuration: configuration,
            variant: .ghost,
            fullWidth: false
        )
    }
}

struct ReclaimLinkButtonStyle: ButtonStyle {
    var tint: Color = .accentColor

    func makeBody(configuration: Configuration) -> some View {
        ReclaimStyledButtonBody(
            configuration: configuration,
            variant: .link(tint: tint),
            fullWidth: false
        )
    }
}

struct ReclaimTileButtonStyle: ButtonStyle {
    var tint: Color = .accentColor

    func makeBody(configuration: Configuration) -> some View {
        ReclaimTileButtonBody(configuration: configuration, tint: tint)
    }
}

extension ButtonStyle where Self == ReclaimPrimaryButtonStyle {
    static var reclaimPrimary: ReclaimPrimaryButtonStyle { ReclaimPrimaryButtonStyle() }
    static func reclaimPrimary(tint: Color = .accentColor, fullWidth: Bool = false) -> ReclaimPrimaryButtonStyle {
        ReclaimPrimaryButtonStyle(tint: tint, fullWidth: fullWidth)
    }
}

extension ButtonStyle where Self == ReclaimSecondaryButtonStyle {
    static var reclaimSecondary: ReclaimSecondaryButtonStyle { ReclaimSecondaryButtonStyle() }
    static func reclaimSecondary(fullWidth: Bool = false) -> ReclaimSecondaryButtonStyle {
        ReclaimSecondaryButtonStyle(fullWidth: fullWidth)
    }
}

extension ButtonStyle where Self == ReclaimDestructiveButtonStyle {
    static var reclaimDestructive: ReclaimDestructiveButtonStyle { ReclaimDestructiveButtonStyle() }
    static func reclaimDestructive(prominent: Bool = false, fullWidth: Bool = false) -> ReclaimDestructiveButtonStyle {
        ReclaimDestructiveButtonStyle(prominent: prominent, fullWidth: fullWidth)
    }
}

extension ButtonStyle where Self == ReclaimGhostButtonStyle {
    static var reclaimGhost: ReclaimGhostButtonStyle { ReclaimGhostButtonStyle() }
}

extension ButtonStyle where Self == ReclaimLinkButtonStyle {
    static var reclaimLink: ReclaimLinkButtonStyle { ReclaimLinkButtonStyle() }
    static func reclaimLink(tint: Color = .accentColor) -> ReclaimLinkButtonStyle {
        ReclaimLinkButtonStyle(tint: tint)
    }
}

extension ButtonStyle where Self == ReclaimTileButtonStyle {
    static var reclaimTile: ReclaimTileButtonStyle { ReclaimTileButtonStyle() }
    static func reclaimTile(tint: Color = .accentColor) -> ReclaimTileButtonStyle {
        ReclaimTileButtonStyle(tint: tint)
    }
}

// MARK: - Internal Implementations

private struct ReclaimStyledButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let variant: ReclaimButtonVariant
    let fullWidth: Bool

    @Environment(\.controlSize) private var controlSize
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    private var horizontalPadding: CGFloat {
        switch variant {
        case .ghost:
            return controlSize == .mini ? 4 : (controlSize == .small ? 6 : 8)
        case .link:
            return 8
        case .primary, .secondary, .destructive:
            switch controlSize {
            case .mini: return 8
            case .small: return 11
            case .large: return 18
            case .extraLarge: return 22
            default: return 14
            }
        }
    }

    private var verticalPadding: CGFloat {
        switch variant {
        case .ghost:
            return controlSize == .mini ? 3 : (controlSize == .small ? 4 : 6)
        case .link:
            return 4
        case .primary, .secondary, .destructive:
            switch controlSize {
            case .mini: return 3
            case .small: return 5
            case .large: return 9
            case .extraLarge: return 11
            default: return 7
            }
        }
    }

    private var cornerRadius: CGFloat {
        switch variant {
        case .ghost, .link:
            return 6
        case .primary, .secondary, .destructive:
            switch controlSize {
            case .mini, .small: return 7
            case .large, .extraLarge: return 10
            default: return 8
            }
        }
    }

    private var labelFont: Font {
        switch controlSize {
        case .mini: return .caption.weight(.medium)
        case .small: return .callout.weight(.medium)
        case .large, .extraLarge: return .body.weight(.semibold)
        default: return .body.weight(.medium)
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let isPressed = configuration.isPressed && isEnabled

        configuration.label
            .font(labelFont)
            .lineLimit(1)
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background {
                backgroundView(shape: shape, isPressed: isPressed)
            }
            .overlay {
                borderView(shape: shape)
            }
            .contentShape(shape)
            .scaleEffect(isPressed ? 0.98 : 1.0)
            .opacity(isEnabled ? (isPressed ? 0.92 : 1.0) : 0.85)
            .animation(.easeOut(duration: 0.12), value: isHovered)
            .animation(.easeOut(duration: 0.08), value: isPressed)
            .onHover { hovering in
                isHovered = hovering
            }
    }

    private var foregroundColor: Color {
        switch variant {
        case .primary:
            return isEnabled ? .white : Color.secondary.opacity(0.75)
        case .secondary:
            return isEnabled ? .primary : Color.secondary.opacity(0.65)
        case .destructive(let prominent):
            if !isEnabled {
                return Color.secondary.opacity(0.7)
            }
            return prominent ? .white : .red
        case .ghost:
            return isEnabled ? (isHovered ? .primary : .secondary) : Color.secondary.opacity(0.55)
        case .link(let tint):
            return isEnabled ? tint : Color.secondary.opacity(0.65)
        }
    }

    @ViewBuilder
    private func backgroundView(shape: RoundedRectangle, isPressed: Bool) -> some View {
        switch variant {
        case .primary(let tint):
            if isEnabled {
                shape.fill(
                    LinearGradient(
                        colors: [
                            tint.opacity(isHovered ? 1.0 : 0.94),
                            tint.opacity(isPressed ? 0.78 : (isHovered ? 0.88 : 0.82))
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: tint.opacity(isHovered ? 0.28 : 0.18), radius: isHovered ? 6 : 3, y: 1.5)
            } else {
                shape.fill(Color.primary.opacity(0.08))
            }
        case .secondary:
            shape.fill(Color.primary.opacity(!isEnabled ? 0.04 : (isPressed ? 0.13 : (isHovered ? 0.10 : 0.06))))
        case .destructive(let prominent):
            if !isEnabled {
                shape.fill(Color.primary.opacity(0.06))
            } else if prominent {
                shape.fill(
                    LinearGradient(
                        colors: [
                            Color.red.opacity(isHovered ? 1.0 : 0.94),
                            Color.red.opacity(isPressed ? 0.76 : 0.82)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: Color.red.opacity(0.22), radius: 4, y: 1.5)
            } else {
                shape.fill(Color.red.opacity(isPressed ? 0.22 : (isHovered ? 0.16 : 0.10)))
            }
        case .ghost:
            shape.fill(Color.primary.opacity(isPressed ? 0.14 : (isHovered ? 0.08 : 0)))
        case .link(let tint):
            shape.fill(tint.opacity(isPressed ? 0.16 : (isHovered ? 0.10 : 0)))
        }
    }

    @ViewBuilder
    private func borderView(shape: RoundedRectangle) -> some View {
        switch variant {
        case .primary:
            shape.strokeBorder(
                isEnabled ? Color.white.opacity(isHovered ? 0.28 : 0.18) : Color.primary.opacity(0.14),
                lineWidth: isEnabled ? 0.75 : 1
            )
        case .secondary:
            shape.strokeBorder(Color.primary.opacity(isHovered ? 0.24 : 0.13), lineWidth: 1)
        case .destructive(let prominent):
            shape.strokeBorder(
                !isEnabled
                    ? Color.primary.opacity(0.12)
                    : (prominent ? Color.white.opacity(0.22) : Color.red.opacity(isHovered ? 0.42 : 0.28)),
                lineWidth: 1
            )
        case .ghost, .link:
            EmptyView()
        }
    }
}

private struct ReclaimTileButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let tint: Color

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let isPressed = configuration.isPressed && isEnabled

        HStack(spacing: 8) {
            configuration.label
                .font(.body.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(isHovered ? tint : .secondary)
                .offset(x: isHovered ? 2 : 0)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            shape.fill(Color.primary.opacity(isPressed ? 0.11 : (isHovered ? 0.075 : 0.04)))
        )
        .overlay(
            shape.strokeBorder(
                isHovered ? tint.opacity(0.45) : Color.primary.opacity(0.12),
                lineWidth: 1
            )
        )
        .contentShape(shape)
        .scaleEffect(isPressed ? 0.985 : 1.0)
        .opacity(isEnabled ? 1.0 : 0.45)
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .animation(.easeOut(duration: 0.08), value: isPressed)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}
