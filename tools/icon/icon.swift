// Renders the app icon: a clock whose face is an ear.
// Build & run:  xcrun swiftc tools/icon/icon.swift -o /tmp/icon && /tmp/icon TimeChime/Assets.xcassets/AppIcon.appiconset/icon.png
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func rgb(_ hex: UInt32) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}
func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: 1024 - y) } // y-down design coords

let n = 1024
let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!

// Background: M3 seed green.
ctx.setFillColor(rgb(0x219E6B))
ctx.fill(CGRect(x: 0, y: 0, width: n, height: n))


// Ear silhouette (right ear, viewed from the side; the open front edge is on the left).
let ear = CGMutablePath()
ear.move(to: p(330, 430))
ear.addCurve(to: p(560, 160), control1: p(320, 270), control2: p(430, 160))
ear.addCurve(to: p(780, 410), control1: p(690, 160), control2: p(780, 270))
ear.addCurve(to: p(660, 690), control1: p(780, 540), control2: p(720, 610))
ear.addCurve(to: p(540, 870), control1: p(610, 760), control2: p(620, 860))
ear.addCurve(to: p(430, 790), control1: p(480, 878), control2: p(430, 850))
// intertragic notch, then the tragus bump on the front edge
ear.addCurve(to: p(440, 680), control1: p(430, 740), control2: p(455, 715))
ear.addCurve(to: p(355, 590), control1: p(420, 640), control2: p(360, 640))
ear.addCurve(to: p(330, 430), control1: p(345, 540), control2: p(330, 490))
ear.closeSubpath()

// Soft shadow, then the white face.
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: CGColor(gray: 0, alpha: 0.22))
ctx.setFillColor(rgb(0xFFFFFF))
ctx.addPath(ear)
ctx.fillPath()
ctx.restoreGState()

// Helix: the inner rim that runs over the top, down the back, and curls into the
// bowl like a question mark. This is what makes the shape read as an ear.
ctx.setStrokeColor(rgb(0x7FD3A8))
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.setLineWidth(34)
ctx.move(to: p(410, 400))
ctx.addCurve(to: p(560, 230), control1: p(410, 300), control2: p(470, 230))
ctx.addCurve(to: p(710, 420), control1: p(650, 230), control2: p(710, 310))
ctx.addCurve(to: p(610, 640), control1: p(710, 520), control2: p(660, 580))
ctx.addCurve(to: p(520, 720), control1: p(575, 680), control2: p(560, 720))
ctx.strokePath()

// Clock hands pivot at the exact center of the icon, showing 3 o'clock.
let center = p(512, 512)
let ink = rgb(0x1E4833)
ctx.setStrokeColor(ink)
ctx.setLineWidth(40)
ctx.move(to: center); ctx.addLine(to: CGPoint(x: center.x, y: center.y + 125))   // minute
ctx.move(to: center); ctx.addLine(to: CGPoint(x: center.x + 90, y: center.y))    // hour
ctx.strokePath()
ctx.setFillColor(ink)
ctx.fillEllipse(in: CGRect(x: center.x - 30, y: center.y - 30, width: 60, height: 60))

let url = URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL
let dest = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
guard CGImageDestinationFinalize(dest) else { fatalError("failed to write icon") }
