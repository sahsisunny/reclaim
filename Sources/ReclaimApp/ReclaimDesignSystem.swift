import SwiftUI

/// Unified layout metrics used across every page in Reclaim so spacing, card geometry,
/// and horizontal alignment remain consistent app-wide.
enum ReclaimDesignTokens {
    static let pageMaxWidth: CGFloat = 920
    static let pagePadding: CGFloat = 24
    static let sectionSpacing: CGFloat = 16
    static let cardPadding: CGFloat = 18
    static let cardCornerRadius: CGFloat = 14
    static let rowCornerRadius: CGFloat = 10
}

/// Canonical macOS standard typography scale shared across every screen and control in Reclaim.
/// Built strictly from standard system text styles with no hardcoded custom point sizes.
enum ReclaimTypography {
    static let pageTitle = Font.title2.bold()
    static let displayTitle = Font.title3.weight(.semibold)
    static let sectionTitle = Font.headline
    static let body = Font.body
    static let bodyMedium = Font.body.weight(.medium)
    static let bodyStrong = Font.body.weight(.semibold)
    static let bodyNumeric = Font.body.monospacedDigit()
    static let bodyMono = Font.system(.body, design: .monospaced)
    static let secondary = Font.callout
    static let secondaryMono = Font.system(.callout, design: .monospaced)
    static let caption = Font.caption
}

/// Centered scrollable page canvas with consistent padding and max readable width (`920pt`).
struct ReclaimPageScrollView<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat = ReclaimDesignTokens.sectionSpacing, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacing) {
                content()
            }
            .padding(ReclaimDesignTokens.pagePadding)
            .frame(maxWidth: ReclaimDesignTokens.pageMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Consistent secondary top control bar placed below the window toolbar on interactive pages.
struct ReclaimControlBar<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                content()
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.bar)

            Divider()
        }
    }
}

/// Standard Reclaim card container (`14pt` continuous corners, system background + hairline border).
struct ReclaimCard<Content: View>: View {
    let tint: Color?
    let padding: CGFloat
    @ViewBuilder let content: () -> Content

    init(tint: Color? = nil, padding: CGFloat = ReclaimDesignTokens.cardPadding, @ViewBuilder content: @escaping () -> Content) {
        self.tint = tint
        self.padding = padding
        self.content = content
    }

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .reclaimCardSurface(tint: tint, cornerRadius: ReclaimDesignTokens.cardCornerRadius)
    }
}

/// Standard section card featuring a tinted `30x30` SF Symbol header badge, title, subtitle, divider, and body.
struct ReclaimSectionCard<Content: View, Trailing: View>: View {
    let icon: String
    let tint: Color
    let title: String
    let subtitle: String?
    @ViewBuilder let trailing: () -> Trailing
    @ViewBuilder let content: () -> Content

    init(
        icon: String,
        tint: Color,
        title: String,
        subtitle: String? = nil,
        @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() },
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.icon = icon
        self.tint = tint
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing
        self.content = content
    }

    var body: some View {
        ReclaimCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: icon)
                        .font(ReclaimTypography.sectionTitle)
                        .foregroundStyle(tint)
                        .frame(width: 30, height: 30)
                        .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(ReclaimTypography.sectionTitle)
                        if let subtitle, !subtitle.isEmpty {
                            Text(subtitle)
                                .font(ReclaimTypography.secondary)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    trailing()
                }

                Divider().opacity(0.45)

                content()
            }
        }
    }
}

/// Standard callout / status banner inside a card container (`14pt` corners, subtle tint).
struct ReclaimBanner<Trailing: View>: View {
    let icon: String
    let tint: Color
    let title: String
    let message: String?
    @ViewBuilder let trailing: () -> Trailing

    init(
        icon: String,
        tint: Color,
        title: String,
        message: String? = nil,
        @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }
    ) {
        self.icon = icon
        self.tint = tint
        self.title = title
        self.message = message
        self.trailing = trailing
    }

    var body: some View {
        ReclaimCard(tint: tint, padding: 14) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(tint)
                    .frame(width: 28, height: 28)
                    .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(ReclaimTypography.sectionTitle)
                    if let message, !message.isEmpty {
                        Text(message)
                            .font(ReclaimTypography.secondary)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: 8)

                trailing()
            }
        }
    }
}

/// Unified capsule search field used across Settings, Explorer, Categories, and Unreadable Areas.
struct ReclaimSearchField: View {
    let placeholder: String
    @Binding var text: String
    var width: CGFloat? = 200
    var focusBinding: FocusState<Bool>.Binding? = nil

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(ReclaimTypography.secondary)
                .foregroundStyle(.secondary)

            if let focusBinding {
                TextField(placeholder, text: $text)
                    .textFieldStyle(.plain)
                    .font(ReclaimTypography.body)
                    .focused(focusBinding)
            } else {
                TextField(placeholder, text: $text)
                    .textFieldStyle(.plain)
                    .font(ReclaimTypography.body)
            }

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(ReclaimTypography.secondary)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .frame(width: width, height: 30)
        .reclaimGlassCapsule()
    }
}

/// Uniform capsule badge for counts, statuses, and risk tiers.
struct ReclaimStatusPill: View {
    let text: String
    var systemImage: String? = nil
    var tint: Color = .secondary

    var body: some View {
        Group {
            if let systemImage {
                Label(text, systemImage: systemImage)
            } else {
                Text(text)
            }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(tint.opacity(0.14), in: Capsule())
    }
}

extension View {
    /// Applies the canonical Reclaim card surface (clean background + optional subtle tint + 1pt hairline border).
    func reclaimCardSurface(tint: Color? = nil, cornerRadius: CGFloat = ReclaimDesignTokens.cardCornerRadius) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return self
            .background {
                ZStack {
                    shape.fill(.background)
                    if let tint {
                        shape.fill(tint.opacity(0.06))
                    }
                }
            }
            .overlay {
                shape.strokeBorder(
                    tint?.opacity(0.28) ?? Color.primary.opacity(0.10),
                    lineWidth: 1
                )
            }
    }

    /// Applies the canonical nested item row surface inside cards (`10pt` corners).
    func reclaimRowSurface(cornerRadius: CGFloat = ReclaimDesignTokens.rowCornerRadius) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return self
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(.quaternary.opacity(0.26), in: shape)
            .overlay {
                shape.strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
            }
    }
}
