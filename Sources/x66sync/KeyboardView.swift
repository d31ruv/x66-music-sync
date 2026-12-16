import SwiftUI

struct KeyboardView: View {
    let colors: [UInt8: RGB]
    var onTap: ((Key) -> Void)?

    private static let origin = CGPoint(x: 26, y: 40)
    private static let size = CGSize(width: 742, height: 223)
    private static let padding = 14.0

    var body: some View {
        GeometryReader { geometry in
            let scale = geometry.size.width / (Self.size.width + Self.padding * 2)
            ZStack(alignment: .topLeading) {
                ForEach(x66Keys, id: \.light) { key in
                    keyCap(key, scale: scale)
                        .offset(x: (key.x - Self.origin.x + Self.padding) * scale,
                                y: (key.y - Self.origin.y + Self.padding) * scale)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 14 * scale).fill(Color(white: 0.1)))
        }
        .aspectRatio((Self.size.width + Self.padding * 2) / (Self.size.height + Self.padding * 2), contentMode: .fit)
    }

    private func keyCap(_ key: Key, scale: Double) -> some View {
        let color = colors[key.light] ?? .off
        return Text(key.label)
            .font(.system(size: 10 * scale, weight: .semibold))
            .foregroundStyle(color.isLight ? Color.black : Color.white)
            .frame(width: key.width * scale, height: key.height * scale)
            .background(RoundedRectangle(cornerRadius: 6 * scale).fill(color.swiftUI))
            .overlay(RoundedRectangle(cornerRadius: 6 * scale).strokeBorder(Color.white.opacity(0.12)))
            .contentShape(Rectangle())
            .onTapGesture { onTap?(key) }
    }
}

extension RGB {
    var swiftUI: Color { Color(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255) }

    var isLight: Bool { 0.299 * Double(r) + 0.587 * Double(g) + 0.114 * Double(b) > 150 }

    init(_ color: Color) {
        let c = NSColor(color).usingColorSpace(.sRGB) ?? .black
        self.init(r: UInt8(c.redComponent * 255), g: UInt8(c.greenComponent * 255), b: UInt8(c.blueComponent * 255))
    }
}
