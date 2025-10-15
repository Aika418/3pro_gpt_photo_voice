import SwiftUI

// UDフォント用のカスタムモディファイア
struct UDFontModifier: ViewModifier {
    let size: CGFloat
    
    func body(content: Content) -> some View {
        content
            .font(.custom("BIZ UDPGothic", size: size))
    }
}

// 便利な拡張
extension View {
    func udFont(size: CGFloat) -> some View {
        self.modifier(UDFontModifier(size: size))
    }
    
    func udFont(_ style: Font.TextStyle) -> some View {
        let size: CGFloat
        switch style {
        case .largeTitle: size = 34
        case .title: size = 28
        case .title2: size = 22
        case .title3: size = 20
        case .headline: size = 17
        case .body: size = 17
        case .callout: size = 16
        case .subheadline: size = 15
        case .footnote: size = 13
        case .caption: size = 12
        case .caption2: size = 11
        @unknown default: size = 17
        }
        return self.modifier(UDFontModifier(size: size))
    }
}
