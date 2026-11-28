import SwiftUI

// Values from apps/mobile/src/theme.ts, resolved against the system appearance.
enum PP {
    static func color(_ light: Int, _ dark: Int) -> Color {
        Color(UIColor { traits in
            let n = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((n >> 16) & 255)/255, green: CGFloat((n >> 8) & 255)/255,
                           blue: CGFloat(n & 255)/255, alpha: 1)
        })
    }
    static let bg = color(0xF2F4F1,0x0A0F0C), card = color(0xFFFFFF,0x131A16)
    static let text = color(0x0D1B14,0xEAF1ED), muted = color(0x5B6A62,0x93A29A)
    static let border = color(0xE1E6E2,0x24302A), brand = color(0x0A7F52,0x2BBF85)
    static let onBrand = color(0xFFFFFF,0x04130C), soft = color(0xE1F3EA,0x12261D)
    static let hero = color(0x0D1B14,0x16251D), onHero = color(0xF2F7F4,0xF2F7F4)
    static let heroMuted = color(0x9DB3A8,0x9DB3A8), input = color(0xFFFFFF,0x0E1411)
    static let title = Font.system(size: 28, weight: .heavy), heading = Font.system(size: 20, weight: .bold)
}

extension View {
    func panel(_ color: Color = PP.card) -> some View {
        padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18).fill(color))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(PP.border.opacity(0.65)))
    }
    func field() -> some View {
        padding(.horizontal, 12).frame(minHeight: 48).background(PP.input)
            .cornerRadius(12).overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(PP.border))
    }
    func smallLabel() -> some View { font(.system(size: 13, weight: .medium)).foregroundColor(PP.muted) }
    func pill(selected: Bool = false) -> some View {
        font(.system(size: 13, weight: .bold)).padding(.horizontal, 12).padding(.vertical, 8)
            .foregroundColor(selected ? PP.onBrand : PP.brand).background(selected ? PP.brand : PP.soft).clipShape(Capsule())
    }
}
struct ActionStyle: ButtonStyle {
    var secondary = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 16, weight: .bold)).frame(maxWidth: .infinity).frame(minHeight: 50)
            .foregroundColor(secondary ? PP.brand : PP.onBrand).background(secondary ? PP.soft : PP.brand)
            .cornerRadius(14).opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.48)
    }
}
