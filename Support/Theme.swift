import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

enum EQTheme {
    static let orange = Color(red: 0.98, green: 0.57, blue: 0.35)
    static let rose = Color(red: 0.89, green: 0.50, blue: 0.65)
    static let berry = Color(red: 0.67, green: 0.27, blue: 0.52)
    static let canvas = Color(red: 0.088, green: 0.071, blue: 0.101)
    static let surface = Color(red: 0.14, green: 0.11, blue: 0.16)
    static let elevated = Color(red: 0.20, green: 0.15, blue: 0.22)
    static func color(_ hex: String?) -> Color {
        guard let hex, let v = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) else { return rose }
        return Color(red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255)
    }
}
struct BrandMark: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "checklist").foregroundStyle(EQTheme.orange)
            Text("Executive").fontWeight(.light)
            Text("Queer").fontWeight(.light).foregroundStyle(EQTheme.rose)
        }
        .font(.title2)
        .accessibilityElement(children: .combine)
    }
}
struct Surface<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(EQTheme.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.055)))
    }
}
enum Clipboard {
    static func copy(_ value: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        #else
        UIPasteboard.general.string = value
        #endif
    }
}
