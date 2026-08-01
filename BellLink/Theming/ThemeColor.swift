import SwiftUI
#if os(iOS)
import UIKit
#endif

/// RGBA color in linear sRGB components, each in `0...1`.
struct ThemeColor: Codable, Equatable, Hashable, Sendable {
    var r: Double
    var g: Double
    var b: Double
    var a: Double

    init(r: Double, g: Double, b: Double, a: Double = 1) {
        self.r = Self.clamp01(r)
        self.g = Self.clamp01(g)
        self.b = Self.clamp01(b)
        self.a = Self.clamp01(a)
    }

    init(hex: String, alpha: Double = 1) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        var v: UInt64 = 0
        guard !s.isEmpty, Scanner(string: s).scanHexInt64(&v) else {
            self.init(r: 0, g: 0, b: 0, a: alpha)
            return
        }
        if s.count <= 6 {
            self.init(
                r: Double((v >> 16) & 0xFF) / 255,
                g: Double((v >> 8) & 0xFF) / 255,
                b: Double(v & 0xFF) / 255,
                a: alpha
            )
        } else {
            self.init(
                r: Double((v >> 24) & 0xFF) / 255,
                g: Double((v >> 16) & 0xFF) / 255,
                b: Double((v >> 8) & 0xFF) / 255,
                a: Double(v & 0xFF) / 255
            )
        }
    }

    init(color: Color) {
        #if os(iOS)
        let ui = UIColor(color)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        if ui.getRed(&r, green: &g, blue: &b, alpha: &a) {
            self.init(r: Double(r), g: Double(g), b: Double(b), a: Double(a))
        } else if let rgb = ui.cgColor.converted(to: CGColorSpaceCreateDeviceRGB(), intent: .defaultIntent, options: nil) {
            let c = rgb.components ?? [0, 0, 0, 1]
            self.init(r: Double(c[0]), g: Double(c[safe: 1] ?? 0), b: Double(c[safe: 2] ?? 0), a: Double(c[safe: 3] ?? 1))
        } else {
            self.init(r: 0, g: 0, b: 0, a: 1)
        }
        #else
        if let rgb = NSColor(color).usingColorSpace(.sRGB) {
            self.init(
                r: Double(rgb.redComponent),
                g: Double(rgb.greenComponent),
                b: Double(rgb.blueComponent),
                a: Double(rgb.alphaComponent)
            )
        } else {
            self.init(r: 0, g: 0, b: 0, a: 1)
        }
        #endif
    }

    var color: Color {
        Color(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    var uiColor: UIColor {
        UIColor(red: r, green: g, blue: b, alpha: a)
    }

    /// `#RRGGBB` (alpha omitted when opaque).
    var hexString: String {
        let ri = Int((r * 255).rounded())
        let gi = Int((g * 255).rounded())
        let bi = Int((b * 255).rounded())
        if a >= 0.999 {
            return String(format: "#%02X%02X%02X", ri, gi, bi)
        }
        let ai = Int((a * 255).rounded())
        return String(format: "#%02X%02X%02X%02X", ri, gi, bi, ai)
    }

    func withAlpha(_ alpha: Double) -> ThemeColor {
        ThemeColor(r: r, g: g, b: b, a: alpha)
    }

    func blended(over background: ThemeColor) -> ThemeColor {
        let srcA = a
        let dstA = background.a * (1 - srcA)
        let outA = srcA + dstA
        guard outA > 0 else { return .init(r: 0, g: 0, b: 0, a: 0) }
        return ThemeColor(
            r: (r * srcA + background.r * dstA) / outA,
            g: (g * srcA + background.g * dstA) / outA,
            b: (b * srcA + background.b * dstA) / outA,
            a: outA
        )
    }

    /// Relative luminance (WCAG), assuming sRGB components.
    var relativeLuminance: Double {
        func lin(_ c: Double) -> Double {
            c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    private static func clamp01(_ v: Double) -> Double {
        min(max(v, 0), 1)
    }
}

private extension Array where Element == CGFloat {
    subscript(safe index: Int) -> CGFloat? {
        indices.contains(index) ? self[index] : nil
    }
}
