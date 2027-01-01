// Host tool. Ignore the status bar and reject an empty shell before accepting a simulator capture.
import Foundation
import ImageIO
import CoreGraphics

guard CommandLine.arguments.count == 3,
      let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { exit(2) }
let w = 320, h = 680
let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                        space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
let pixels = context.data!.assumingMemoryBound(to: UInt8.self)
var blue = 0
var edges = 0
for i in (w * 64)..<(w * (h - 35)) {
    let offset = i * 4
    if Int(pixels[offset + 2]) - Int(pixels[offset]) > 60 { blue += 1 }
    if abs(Int(pixels[offset]) - Int(pixels[offset - 4])) > 35 { edges += 1 }
}
print("UI pixels: \(blue), edges: \(edges)")
let message = CommandLine.arguments[2] == "message"
guard blue >= (message ? 250 : 35), edges > (message ? 600 : 260) else { exit(1) }
