#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output_png_path>\n", stderr)
    exit(1)
}
let outPath = CommandLine.arguments[1]
let size = 1024
let rect = CGRect(x: 0, y: 0, width: size, height: size)

let colorSpace = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(
    data: nil,
    width: size,
    height: size,
    bitsPerComponent: 8,
    bytesPerRow: size * 4,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fputs("Failed to create graphics context\n", stderr)
    exit(1)
}

// 1. Rounded macOS squircle-like background
let inset: CGFloat = 96
let bgRect = rect.insetBy(dx: inset, dy: inset)
let bgPath = CGPath(roundedRect: bgRect, cornerWidth: 190, cornerHeight: 190, transform: nil)

ctx.saveGState()
ctx.addPath(bgPath)
ctx.clip()

// Deep twilight-to-midnight sky gradient
let skyColors = [
    NSColor(calibratedRed: 0.08, green: 0.14, blue: 0.28, alpha: 1.0).cgColor,
    NSColor(calibratedRed: 0.14, green: 0.25, blue: 0.48, alpha: 1.0).cgColor,
    NSColor(calibratedRed: 0.22, green: 0.38, blue: 0.62, alpha: 1.0).cgColor
] as CFArray
if let grad = CGGradient(colorsSpace: colorSpace, colors: skyColors, locations: [0.0, 0.55, 1.0]) {
    ctx.drawLinearGradient(
        grad,
        start: CGPoint(x: 512, y: bgRect.maxY),
        end: CGPoint(x: 512, y: bgRect.minY),
        options: []
    )
}

// Subtle twinkling stars in upper sky
let stars: [(CGFloat, CGFloat, CGFloat)] = [
    (260, 790, 6), (340, 845, 4), (720, 830, 7), (790, 750, 5), (640, 860, 4.5), (210, 700, 4)
]
ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: 0.78).cgColor)
for (sx, sy, sr) in stars {
    ctx.fillEllipse(in: CGRect(x: sx - sr, y: sy - sr, width: sr * 2, height: sr * 2))
}

// Rain streaks
ctx.setLineCap(.round)
ctx.setStrokeColor(NSColor(calibratedRed: 0.76, green: 0.90, blue: 1.0, alpha: 0.65).cgColor)
let drops: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
    (280, 660, 52, 8), (370, 580, 64, 9), (460, 650, 56, 8),
    (560, 610, 68, 9), (660, 660, 54, 8), (740, 570, 60, 8),
    (320, 470, 48, 7), (710, 450, 52, 7)
]
for (dx, dy, len, lw) in drops {
    ctx.setLineWidth(lw)
    ctx.beginPath()
    ctx.move(to: CGPoint(x: dx, y: dy))
    ctx.addLine(to: CGPoint(x: dx - len * 0.22, y: dy - len))
    ctx.strokePath()
}

// Fluffy translucent cloud
ctx.setFillColor(NSColor(calibratedRed: 0.94, green: 0.97, blue: 1.0, alpha: 0.92).cgColor)
ctx.fillEllipse(in: CGRect(x: 270, y: 615, width: 200, height: 155))
ctx.fillEllipse(in: CGRect(x: 380, y: 645, width: 250, height: 185))
ctx.fillEllipse(in: CGRect(x: 540, y: 615, width: 200, height: 150))
ctx.fill(CGRect(x: 360, y: 615, width: 290, height: 95))

// Clear umbrella in center-bottom
let uCenter = CGPoint(x: 512, y: 390)
let uRadius: CGFloat = 175
// Handle
ctx.setStrokeColor(NSColor(calibratedWhite: 0.95, alpha: 0.9).cgColor)
ctx.setLineWidth(14)
ctx.beginPath()
ctx.move(to: CGPoint(x: uCenter.x, y: uCenter.y + uRadius + 24))
ctx.addLine(to: CGPoint(x: uCenter.x, y: uCenter.y - 120))
ctx.addArc(center: CGPoint(x: uCenter.x - 26, y: uCenter.y - 120), radius: 26, startAngle: 0, endAngle: -.pi, clockwise: true)
ctx.strokePath()

// Canopy
let canopy = CGMutablePath()
canopy.addArc(center: uCenter, radius: uRadius, startAngle: 0, endAngle: .pi, clockwise: false)
canopy.closeSubpath()
ctx.addPath(canopy)
ctx.setFillColor(NSColor(calibratedRed: 0.72, green: 0.89, blue: 1.0, alpha: 0.36).cgColor)
ctx.fillPath()

ctx.addPath(canopy)
ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: 0.85).cgColor)
ctx.setLineWidth(10)
ctx.strokePath()

// Gloss highlight on umbrella
ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: 0.65).cgColor)
ctx.setLineWidth(12)
ctx.beginPath()
ctx.addArc(center: uCenter, radius: uRadius - 22, startAngle: .pi * 0.56, endAngle: .pi * 0.83, clockwise: false)
ctx.strokePath()

// Mini town silhouette along bottom edge
let townY = bgRect.minY
ctx.setFillColor(NSColor(calibratedRed: 0.06, green: 0.09, blue: 0.16, alpha: 0.95).cgColor)
let bldgs: [(CGFloat, CGFloat, CGFloat)] = [
    (120, 110, 145), (240, 95, 195), (345, 110, 130),
    (580, 105, 155), (695, 120, 210), (825, 100, 140)
]
for (bx, bw, bh) in bldgs {
    ctx.fill(CGRect(x: bx, y: townY, width: bw, height: bh))
}

// Warm lit windows on mini town
ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.45, alpha: 0.95).cgColor)
let wins: [(CGFloat, CGFloat)] = [
    (150, townY + 85), (185, townY + 85), (150, townY + 50),
    (270, townY + 135), (295, townY + 95), (270, townY + 55),
    (610, townY + 100), (645, townY + 65),
    (730, townY + 150), (765, townY + 150), (730, townY + 105), (765, townY + 65)
]
for (wx, wy) in wins {
    ctx.fill(CGRect(x: wx, y: wy, width: 18, height: 22))
}

ctx.restoreGState()

// Subtle outer border highlight
ctx.addPath(bgPath)
ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: 0.18).cgColor)
ctx.setLineWidth(6)
ctx.strokePath()

guard let cgImage = ctx.makeImage() else {
    fputs("Failed to make CGImage\n", stderr)
    exit(1)
}

let rep = NSBitmapImageRep(cgImage: cgImage)
guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fputs("Failed to encode PNG\n", stderr)
    exit(1)
}
try pngData.write(to: URL(fileURLWithPath: outPath))
