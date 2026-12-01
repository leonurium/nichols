#!/usr/bin/env swift
// Generates the Ultimate Bar app icon: a rounded-square tile with a bar
// silhouette and one eye peeking over it ("pet living on the bar").
// Outputs an .iconset directory for `iconutil`.
import AppKit
import Foundation

let sizes = [16, 32, 64, 128, 256, 512, 1024]

func drawIcon(size: Int) -> Data? {
    let s = CGFloat(size)
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8,
        bytesPerRow: 0, space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    ctx.setAllowsAntialiasing(true)
    ctx.interpolationQuality = .high

    // Background: vertical gradient tile with rounded corners.
    let inset = s * 0.06
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = s * 0.22
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    let colors = [
        CGColor(red: 0.09, green: 0.10, blue: 0.14, alpha: 1),
        CGColor(red: 0.03, green: 0.03, blue: 0.05, alpha: 1)
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 1]) {
        ctx.drawLinearGradient(gradient,
                               start: CGPoint(x: rect.midX, y: rect.maxY),
                               end: CGPoint(x: rect.midX, y: rect.minY),
                               options: [])
    }
    ctx.restoreGState()

    // Subtle inner border.
    ctx.addPath(path)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.10))
    ctx.setLineWidth(max(1, s * 0.006))
    ctx.strokePath()

    // The bar: a wide rounded rectangle near the bottom third.
    let barW = s * 0.62
    let barH = s * 0.17
    let barRect = CGRect(x: (s - barW) / 2, y: s * 0.24, width: barW, height: barH)
    let bar = CGPath(roundedRect: barRect, cornerWidth: barH * 0.32, cornerHeight: barH * 0.32, transform: nil)

    ctx.saveGState()
    ctx.addPath(bar)
    ctx.clip()
    let barColors = [
        CGColor(red: 1.0, green: 0.72, blue: 0.30, alpha: 1),
        CGColor(red: 1.0, green: 0.55, blue: 0.18, alpha: 1)
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: cs, colors: barColors, locations: [0, 1]) {
        ctx.drawLinearGradient(gradient,
                               start: CGPoint(x: barRect.minX, y: barRect.midY),
                               end: CGPoint(x: barRect.maxX, y: barRect.midY),
                               options: [])
    }
    ctx.restoreGState()

    // Head and ears as one continuous silhouette so nothing looks pasted on.
    let earBaseY = barRect.maxY - s * 0.005
    let centerX = s * 0.5
    let headW = s * 0.34
    let headH = s * 0.19
    let fur = CGColor(red: 0.91, green: 0.66, blue: 0.49, alpha: 1)

    // Head dome.
    let headRect = CGRect(x: centerX - headW / 2, y: earBaseY - headH * 0.7, width: headW, height: headH)
    ctx.addPath(CGPath(roundedRect: headRect,
                       cornerWidth: headW * 0.45, cornerHeight: headH * 0.55, transform: nil))
    ctx.setFillColor(fur)
    ctx.fillPath()

    // Ears rooted on the dome's top edge: short, broad, feline.
    let earH = s * 0.115
    let earW = s * 0.150
    let earRootY = headRect.maxY - headH * 0.12
    for side in [-1.0, 1.0] {
        let inward = centerX + CGFloat(side) * headW * 0.27
        let outward = inward + CGFloat(side) * earW * 0.46
        let ear = CGMutablePath()
        ear.move(to: CGPoint(x: inward - CGFloat(side) * earW * 0.34, y: earRootY))
        ear.addCurve(
            to: CGPoint(x: outward, y: earRootY + earH),
            control1: CGPoint(x: inward - CGFloat(side) * earW * 0.06, y: earRootY + earH * 0.62),
            control2: CGPoint(x: outward - CGFloat(side) * earW * 0.10, y: earRootY + earH * 0.92)
        )
        ear.addCurve(
            to: CGPoint(x: inward + CGFloat(side) * earW * 0.52, y: earRootY - headH * 0.10),
            control1: CGPoint(x: outward + CGFloat(side) * earW * 0.02, y: earRootY + earH * 0.30),
            control2: CGPoint(x: inward + CGFloat(side) * earW * 0.36, y: earRootY - headH * 0.04)
        )
        ear.closeSubpath()
        ctx.addPath(ear)
        ctx.setFillColor(fur)
        ctx.fillPath()
    }

    // Inner-ear warmth, drawn only where it sits on the ear body.
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: headRect, cornerWidth: headW * 0.45,
                       cornerHeight: headH * 0.55, transform: nil))
    ctx.clip()
    ctx.restoreGState()

    // A single eye, looking up — the "alive" cue.
    let eyeR = s * 0.030
    let eyeCenterY = headRect.minY + headH * 0.44
    let eyeRect = CGRect(x: centerX - eyeR, y: eyeCenterY - eyeR, width: eyeR * 2, height: eyeR * 2.15)
    ctx.setFillColor(CGColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1))
    ctx.addPath(CGPath(ellipseIn: eyeRect, transform: nil))
    ctx.fillPath()

    // Specular highlight.
    let specR = eyeR * 0.36
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.92))
    ctx.addPath(CGPath(ellipseIn: CGRect(x: eyeRect.midX - specR * 0.5,
                                          y: eyeRect.midY + eyeR * 0.30,
                                          width: specR * 2, height: specR * 2), transform: nil))
    ctx.fillPath()

    guard let image = ctx.makeImage() else { return nil }
    let rep = NSBitmapImageRep(cgImage: image)
    return rep.representation(using: .png, properties: [:])
}

let outputDir = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "Packaging/AppIcon.iconset"

try? FileManager.default.removeItem(atPath: outputDir)
try FileManager.default.createDirectory(atPath: outputDir, withIntermediateDirectories: true)

var failures: [Int] = []
for size in sizes {
    guard let data = drawIcon(size: size) else { failures.append(size); continue }
    let name = "icon_\(size)x\(size).png"
    let url = URL(fileURLWithPath: outputDir).appendingPathComponent(name)
    try data.write(to: url)

    // Retina variants (@2x) for the smaller logical sizes.
    if size <= 512 {
        let retinaName = "icon_\(size / 2)x\(size / 2)@2x.png"
        if size >= 32 {
            let retinaURL = URL(fileURLWithPath: outputDir).appendingPathComponent(retinaName)
            try data.write(to: retinaURL)
        }
    }
}

if failures.isEmpty {
    print("Wrote \(sizes.count) icon sizes to \(outputDir)")
} else {
    print("Failed sizes: \(failures)")
    exit(1)
}
