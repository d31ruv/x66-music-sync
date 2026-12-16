import AppKit

let size: CGFloat = 1024
let output = CommandLine.arguments[1]

let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
    let context = NSGraphicsContext.current!.cgContext
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -12), blur: 30, color: NSColor.black.withAlphaComponent(0.45).cgColor)
    context.addPath(tilePath)
    context.setFillColor(NSColor.black.cgColor)
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(tilePath)
    context.clip()
    let background = CGGradient(colorsSpace: nil, colors: [
        NSColor(calibratedRed: 0.13, green: 0.15, blue: 0.24, alpha: 1).cgColor,
        NSColor(calibratedRed: 0.04, green: 0.05, blue: 0.09, alpha: 1).cgColor,
    ] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(background, start: CGPoint(x: 0, y: tile.maxY), end: CGPoint(x: 0, y: tile.minY), options: [])

    let heights = [3, 5, 7, 4, 6, 8, 5]
    let columns = heights.count, rows = 8
    let gap: CGFloat = 14
    let area = tile.insetBy(dx: 92, dy: 110)
    let key = (area.width - gap * CGFloat(columns - 1)) / CGFloat(columns)
    let rowHeight = (area.height - gap * CGFloat(rows - 1)) / CGFloat(rows)

    for column in 0..<columns {
        let hue = 0.02 + Double(column) / Double(columns) * 0.78
        let lit = NSColor(calibratedHue: hue, saturation: 0.85, brightness: 1, alpha: 1)
        for row in 0..<rows {
            let rect = CGRect(x: area.minX + CGFloat(column) * (key + gap),
                              y: area.minY + CGFloat(row) * (rowHeight + gap),
                              width: key, height: rowHeight)
            let path = CGPath(roundedRect: rect, cornerWidth: 16, cornerHeight: 16, transform: nil)
            context.saveGState()
            if row < heights[column] {
                let fade = 0.55 + 0.45 * CGFloat(row + 1) / CGFloat(heights[column])
                context.setShadow(offset: .zero, blur: 28, color: lit.withAlphaComponent(0.8).cgColor)
                context.setFillColor(lit.withAlphaComponent(fade).cgColor)
            } else {
                context.setFillColor(NSColor.white.withAlphaComponent(0.07).cgColor)
            }
            context.addPath(path)
            context.fillPath()
            context.restoreGState()
        }
    }
    context.restoreGState()

    context.addPath(tilePath)
    context.setStrokeColor(NSColor.white.withAlphaComponent(0.12).cgColor)
    context.setLineWidth(3)
    context.strokePath()
    return true
}

let bitmap = NSBitmapImageRep(data: image.tiffRepresentation!)!
try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
