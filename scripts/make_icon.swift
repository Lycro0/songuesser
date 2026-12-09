import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Draws the 1024x1024 app icon (dark green gradient + glowing sound-wave bars).
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"
let size = 1024
let cs = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                          space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { fatalError("context") }

let bg = CGGradient(colorsSpace: cs, colors: [
    CGColor(red: 0.01, green: 0.03, blue: 0.02, alpha: 1),
    CGColor(red: 0.03, green: 0.27, blue: 0.15, alpha: 1)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: 1024), end: CGPoint(x: 1024, y: 0), options: [])

let glow = CGGradient(colorsSpace: cs, colors: [
    CGColor(red: 0.25, green: 0.9, blue: 0.5, alpha: 0.35),
    CGColor(red: 0.25, green: 0.9, blue: 0.5, alpha: 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 512), startRadius: 0,
                       endCenter: CGPoint(x: 512, y: 512), endRadius: 540, options: [])

let green = CGColor(red: 0.25, green: 0.9, blue: 0.5, alpha: 1)
ctx.setShadow(offset: .zero, blur: 50, color: CGColor(red: 0.25, green: 0.9, blue: 0.5, alpha: 0.8))
let heights: [CGFloat] = [190, 350, 540, 760, 540, 410, 280]
let barW: CGFloat = 70, gap: CGFloat = 38
let total = CGFloat(heights.count) * barW + CGFloat(heights.count - 1) * gap
let startX = (1024 - total) / 2
for (i, h) in heights.enumerated() {
    let rect = CGRect(x: startX + CGFloat(i) * (barW + gap), y: 512 - h / 2, width: barW, height: h)
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: barW / 2, cornerHeight: barW / 2, transform: nil))
    ctx.setFillColor(i == 3 ? CGColor(red: 0.85, green: 1, blue: 0.9, alpha: 1) : green)
    ctx.fillPath()
}

guard let img = ctx.makeImage(),
      let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out) as CFURL, UTType.png.identifier as CFString, 1, nil)
else { fatalError("image") }
CGImageDestinationAddImage(dest, img, nil)
guard CGImageDestinationFinalize(dest) else { fatalError("write") }
print("wrote \(out)")
