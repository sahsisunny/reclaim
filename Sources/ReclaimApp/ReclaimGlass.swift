import SwiftUI

/// Native Liquid Glass container grouping adjacent glass surfaces so they lens and morph together on macOS 26+.
/// Falls back cleanly to a direct layout container on macOS 15 Sequoia.
struct ReclaimGlassContainer<Content: View>: View {
    let spacing: CGFloat?
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}

extension View {
    /// Conditionally applies a view transformation cleanly inside SwiftUI builders.
    @ViewBuilder
    func reclaimIf<Transformed: View>(
        _ condition: Bool,
        transform: (Self) -> Transformed
    ) -> some View {
        if condition {
            transform(self)
        } else {
            self
        }
    }

    /// Applies native Liquid Glass (`Glass.regular`) in a continuous rounded rectangle on macOS 26+,
    /// falling back to translucent vibrancy `Material` on macOS 15.
    @ViewBuilder
    func reclaimGlassSurface(
        cornerRadius: CGFloat = 12,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            let base = tint.map { Glass.regular.tint($0) } ?? Glass.regular
            self
                .glassEffect(base.interactive(interactive), in: shape)
        } else {
            reclaimMaterialFallback(shape: shape, tint: tint)
        }
        #else
        reclaimMaterialFallback(shape: shape, tint: tint)
        #endif
    }

    /// Applies native Liquid Glass in a `Capsule` shape on macOS 26+, or vibrancy `Material` on macOS 15.
    @ViewBuilder
    func reclaimGlassCapsule(
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        let shape = Capsule()
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            let base = tint.map { Glass.regular.tint($0) } ?? Glass.regular
            self
                .glassEffect(base.interactive(interactive), in: shape)
        } else {
            reclaimMaterialFallback(shape: shape, tint: tint)
        }
        #else
        reclaimMaterialFallback(shape: shape, tint: tint)
        #endif
    }

    /// Applies native Liquid Glass in a `Circle` shape on macOS 26+, or vibrancy `Material` on macOS 15.
    @ViewBuilder
    func reclaimGlassCircle(
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        let shape = Circle()
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            let base = tint.map { Glass.regular.tint($0) } ?? Glass.regular
            self
                .glassEffect(base.interactive(interactive), in: shape)
        } else {
            reclaimMaterialFallback(shape: shape, tint: tint)
        }
        #else
        reclaimMaterialFallback(shape: shape, tint: tint)
        #endif
    }

    /// Translucent chrome bar background for headers and docked bars that sit beneath floating glass controls.
    @ViewBuilder
    func reclaimGlassChromeBar() -> some View {
        self.background(.ultraThinMaterial)
    }

    @ViewBuilder
    private func reclaimMaterialFallback<S: InsettableShape>(shape: S, tint: Color?) -> some View {
        self
            .background {
                ZStack {
                    shape.fill(.regularMaterial)
                    if let tint {
                        shape.fill(tint.opacity(0.10))
                    }
                }
            }
            .overlay {
                shape.strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
            }
    }
}
