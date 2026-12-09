import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Draws the 1024x1024 app icon: bright pastel yellow with dark sound-wave bars.
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"
let size = 1024
let cs = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                          space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { fatalError("context") }

let bg = CGGradient(colorsSpace: cs, colors: [
    CGColor(red: 1.00, green: 0.95, blue: 0.62, alpha: 1),
    CGColor(red: 1.00, green: 0.89, blue: 0.42, alpha: 1)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 512, y: 1024), end: CGPoint(x: 512, y: 0), options: [])

let ink = CGColor(red: 0.09, green: 0.09, blue: 0.08, alpha: 1)
let heights: [CGFloat] = [175, 360, 545, 300, 440, 215]
let barW: CGFloat = 52, pitch: CGFloat = 90
let total = CGFloat(heights.count - 1) * pitch + barW
let startX = (1024 - total) / 2
for (i, h) in heights.enumerated() {
    let rect = CGRect(x: startX + CGFloat(i) * pitch, y: 512 - h / 2, width: barW, height: h)
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: barW / 2, cornerHeight: barW / 2, transform: nil))
    ctx.setFillColor(ink)
    ctx.fillPath()
}

guard let img = ctx.makeImage(),
      let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out) as CFURL, UTType.png.identifier as CFString, 1, nil)
else { fatalError("image") }
CGImageDestinationAddImage(dest, img, nil)
guard CGImageDestinationFinalize(dest) else { fatalError("write") }
print("wrote \(out)")
