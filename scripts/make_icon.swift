import AppKit
import CoreGraphics

let S: CGFloat = 1024
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: Int(S), height: Int(S), bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: colorSpace, components: [r/255, g/255, b/255, a])!
}

// 翻转坐标系：以左上角为原点
ctx.translateBy(x: 0, y: S)
ctx.scaleBy(x: 1, y: -1)

let inset: CGFloat = 64
let iconRect = CGRect(x: inset, y: inset, width: S - inset * 2, height: S - inset * 2)
let corner: CGFloat = 200
let squircle = CGPath(roundedRect: iconRect, cornerWidth: corner, cornerHeight: corner, transform: nil)

// 外部投影
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 18), blur: 34, color: rgb(10, 20, 60, 0.32))
ctx.addPath(squircle)
ctx.setFillColor(rgb(33, 72, 190))
ctx.fillPath()
ctx.restoreGState()

// 背景渐变
ctx.saveGState()
ctx.addPath(squircle)
ctx.clip()

let bgColors = [rgb(107, 166, 255), rgb(48, 109, 245), rgb(25, 58, 164)] as CFArray
let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0, 0.55, 1])!
ctx.drawLinearGradient(bgGradient, start: CGPoint(x: 360, y: 90), end: CGPoint(x: 680, y: 950), options: [])

// 左上高光
let glowColors = [rgb(255, 255, 255, 0.30), rgb(255, 255, 255, 0.0)] as CFArray
let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 360, y: 250), startRadius: 10, endCenter: CGPoint(x: 360, y: 250), endRadius: 520, options: [])

// 底部柔和暗角
let shadeColors = [rgb(8, 20, 80, 0.0), rgb(8, 20, 80, 0.30)] as CFArray
let shade = CGGradient(colorsSpace: colorSpace, colors: shadeColors, locations: [0, 1])!
ctx.drawLinearGradient(shade, start: CGPoint(x: 512, y: 650), end: CGPoint(x: 512, y: 960), options: [])

// 悬停涟漪圆环
let ringCenter = CGPoint(x: 530, y: 505)
let rings: [(CGFloat, CGFloat, CGFloat)] = [
    (160, 26, 0.30),
    (255, 22, 0.19),
    (345, 18, 0.11)
]
for (radius, width, alpha) in rings {
    let rect = CGRect(x: ringCenter.x - radius, y: ringCenter.y - radius, width: radius * 2, height: radius * 2)
    ctx.addEllipse(in: rect)
    ctx.setStrokeColor(rgb(255, 255, 255, alpha))
    ctx.setLineWidth(width)
    ctx.strokePath()
}

// 中心淡光盘
let centerGlow = [rgb(255, 255, 255, 0.16), rgb(255, 255, 255, 0.0)] as CFArray
let centerGradient = CGGradient(colorsSpace: colorSpace, colors: centerGlow, locations: [0, 1])!
ctx.drawRadialGradient(centerGradient, startCenter: ringCenter, startRadius: 0, endCenter: ringCenter, endRadius: 190, options: [])

ctx.restoreGState()

// 鼠标指针
let tip = CGPoint(x: 388, y: 288)
let pts: [CGPoint] = [
    CGPoint(x: 0, y: 0),
    CGPoint(x: 0, y: 330),
    CGPoint(x: 86, y: 252),
    CGPoint(x: 146, y: 392),
    CGPoint(x: 214, y: 362),
    CGPoint(x: 154, y: 220),
    CGPoint(x: 262, y: 220)
]
let cursorPath = CGMutablePath()
for (i, p) in pts.enumerated() {
    let q = CGPoint(x: tip.x + p.x, y: tip.y + p.y)
    if i == 0 { cursorPath.move(to: q) } else { cursorPath.addLine(to: q) }
}
cursorPath.closeSubpath()

// 指针投影
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 20), blur: 30, color: rgb(10, 20, 70, 0.35))
ctx.addPath(cursorPath)
ctx.setFillColor(rgb(255, 255, 255))
ctx.fillPath()
ctx.restoreGState()

// 指针深蓝描边 + 白色填充
ctx.addPath(cursorPath)
ctx.setFillColor(rgb(255, 255, 255))
ctx.fillPath()
ctx.addPath(cursorPath)
ctx.setStrokeColor(rgb(21, 48, 140))
ctx.setLineWidth(20)
ctx.setLineJoin(.round)
ctx.strokePath()

// 指针尖端橙色触发点
let dot = CGRect(x: tip.x - 30, y: tip.y - 30, width: 60, height: 60)
ctx.setShadow(offset: .zero, blur: 24, color: rgb(255, 170, 30, 0.75))
ctx.addEllipse(in: dot)
ctx.setFillColor(rgb(255, 180, 48))
ctx.fillPath()
ctx.setShadow(offset: .zero, blur: 0, color: nil)
ctx.addEllipse(in: dot.insetBy(dx: 14, dy: 14))
ctx.setFillColor(rgb(255, 245, 220))
ctx.fillPath()

// 内描边高光
ctx.addPath(squircle)
ctx.setStrokeColor(rgb(255, 255, 255, 0.22))
ctx.setLineWidth(6)
ctx.strokePath()

let image = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: image)
let png = rep.representation(using: .png, properties: [:])!
try! png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
print("wrote \(CommandLine.arguments[1])")
