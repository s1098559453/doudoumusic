import SwiftUI

/// 液态玻璃表面：
/// - Xcode 26+（Swift 6.2 编译器）且系统 iOS 26+ → 系统 Liquid Glass（iOS 27 同名 API 继续生效）
/// - 其他情况 → ultraThinMaterial + 高光描边回退
struct GlassSurfaceModifier: ViewModifier {
    var cornerRadius: CGFloat = 24
    var tint: Color?

    #if compiler(>=6.2)
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .glassEffect(glassStyle, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            legacyBody(content)
        }
    }

    @available(iOS 26.0, *)
    private var glassStyle: Glass {
        if let tint {
            return Glass.regular.tint(tint)
        }
        return .regular
    }
    #else
    func body(content: Content) -> some View {
        legacyBody(content)
    }
    #endif

    /// 旧 SDK / 旧系统的玻璃回退：毛玻璃 + 渐变描边 + 投影
    private func legacyBody(_ content: Content) -> some View {
        content
            .background(
                .ultraThinMaterial,
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.42),
                                Color.white.opacity(0.08),
                                Color.white.opacity(0.18),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: .black.opacity(0.28), radius: 18, x: 0, y: 10)
    }
}

extension View {
    func glassSurface(cornerRadius: CGFloat = 24, tint: Color? = nil) -> some View {
        modifier(GlassSurfaceModifier(cornerRadius: cornerRadius, tint: tint))
    }
}

/// 点击缩放反馈
struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// 深色底 + 缓慢漂移的紫/粉/青三团光斑，给玻璃提供折射内容
struct AppBackground: View {
    @State private var drifting = false

    var body: some View {
        GeometryReader { geometry in
            let w = geometry.size.width
            let h = geometry.size.height
            ZStack {
                Theme.background
                Circle()
                    .fill(Theme.accent.opacity(0.55))
                    .frame(width: min(440, max(w, 320)), height: min(440, max(w, 320)))
                    .blur(radius: 110)
                    .offset(x: drifting ? -140 : 110, y: drifting ? -280 : -200)
                Circle()
                    .fill(Theme.accent2.opacity(0.42))
                    .frame(width: min(400, max(w, 320)), height: min(400, max(w, 320)))
                    .blur(radius: 120)
                    .offset(x: drifting ? 160 : -120, y: drifting ? 300 : 200)
                Circle()
                    .fill(Theme.accent3.opacity(0.26))
                    .frame(width: min(360, max(w, 320)), height: min(360, max(w, 320)))
                    .blur(radius: 130)
                    .offset(x: drifting ? -80 : 130, y: drifting ? 140 : 420)
                LinearGradient(
                    colors: [Color.black.opacity(0.25), Color.clear, Color.black.opacity(0.35)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .frame(width: w, height: h)
            .clipped()
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 10).repeatForever(autoreverses: true), value: drifting)
        .onAppear { drifting = true }
        .allowsHitTesting(false)
    }
}

/// 三段式自动换行布局（热门搜索、搜索历史用）
@available(iOS 16.0, *)
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxX: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxX = max(maxX, x)
        }
        return CGSize(width: maxX, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = bounds.width
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: bounds.minX + x, y: bounds.minY + y),
                anchor: .topLeading,
                proposal: ProposedViewSize(size)
            )
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
