import SwiftUI

/// iOS 16+ 使用 NavigationStack，iOS 15 回退到 NavigationView（stack 风格）
struct CompatNavigationStack<Content: View>: View {
    private let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        if #available(iOS 16.0, *) {
            NavigationStack {
                content()
            }
        } else {
            NavigationView {
                content()
            }
            .navigationViewStyle(.stack)
        }
    }
}

/// iOS 16+ 使用自定义 FlowLayout（Layout 协议），iOS 15 回退为纵向排列
struct CompatFlowLayout<Content: View>: View {
    var spacing: CGFloat = 8
    private let content: () -> Content

    init(spacing: CGFloat = 8, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        if #available(iOS 16.0, *) {
            FlowLayout(spacing: spacing) {
                content()
            }
        } else {
            VStack(alignment: .leading, spacing: spacing) {
                content()
            }
        }
    }
}

extension View {
    /// iOS 16+ 的半屏 sheet detents；iOS 15 保持默认高度
    @ViewBuilder
    func compatSheetDetents() -> some View {
        if #available(iOS 16.0, *) {
            self.presentationDetents([.medium, .large])
        } else {
            self
        }
    }

    /// iOS 16+ 滑动收起键盘；iOS 15 保持默认行为
    @ViewBuilder
    func compatScrollDismissesKeyboard() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollDismissesKeyboard(.interactively)
        } else {
            self
        }
    }
}
