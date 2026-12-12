#!/usr/bin/env swift
import Foundation
import AppKit

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output-icns-path>\n", stderr)
    exit(1)
}

let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
let defaultMasterURL = scriptURL
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .appendingPathComponent("resources/app_icon_1024.png")
let masterIconURL: URL = CommandLine.arguments.count >= 3
    ? URL(fileURLWithPath: CommandLine.arguments[2])
    : defaultMasterURL
let masterImage: NSImage? = FileManager.default.fileExists(atPath: masterIconURL.path)
    ? NSImage(contentsOf: masterIconURL)
    : nil

func renderIconPNG(size: Int) -> Data? {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }
    rep.size = NSSize(width: size, height: size)

    NSGraphicsContext.saveGraphicsState()
    if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
        ctx.imageInterpolation = .high
        NSGraphicsContext.current = ctx
    }

    if let masterImage {
        NSColor.clear.setFill()
        NSRect(x: 0, y: 0, width: size, height: size).fill()
        masterImage.draw(
            in: NSRect(x: 0, y: 0, width: size, height: size),
            from: .zero,
            operation: .copy,
            fraction: 1.0
        )
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }

    let rect = NSRect(x: 0, y: 0, width: size, height: size)
    let corner = CGFloat(size) * 0.22
    let bgPath = NSBezierPath(
        roundedRect: rect.insetBy(dx: CGFloat(size) * 0.04, dy: CGFloat(size) * 0.04),
        xRadius: corner,
        yRadius: corner
    )

    if let gradient = NSGradient(colors: [
        NSColor(srgbRed: 0.10, green: 0.11, blue: 0.18, alpha: 1.0),
        NSColor(srgbRed: 0.16, green: 0.18, blue: 0.28, alpha: 1.0)
    ]) {
        gradient.draw(in: bgPath, angle: -45)
    }

    NSColor(srgbRed: 0.54, green: 0.70, blue: 0.98, alpha: 0.35).setStroke()
    bgPath.lineWidth = max(1.5, CGFloat(size) * 0.015)
    bgPath.stroke()

    let pad = CGFloat(size) * 0.22
    let gap = CGFloat(size) * 0.07
    let tileSize = (CGFloat(size) - 2 * pad - gap) / 2.0
    let tileRadius = tileSize * 0.24

    let tileColors: [(CGFloat, CGFloat, CGFloat)] = [
        (0.54, 0.71, 0.98), // Blue
        (0.85, 0.47, 0.34), // Claude coral
        (0.13, 0.77, 0.37), // Running green
        (0.96, 0.62, 0.04)  // Waiting amber
    ]

    let origins: [(CGFloat, CGFloat)] = [
        (pad, pad + tileSize + gap),
        (pad + tileSize + gap, pad + tileSize + gap),
        (pad, pad),
        (pad + tileSize + gap, pad)
    ]

    for (idx, (ox, oy)) in origins.enumerated() {
        let r = NSRect(x: ox, y: oy, width: tileSize, height: tileSize)
        let path = NSBezierPath(roundedRect: r, xRadius: tileRadius, yRadius: tileRadius)
        let (cr, cg, cb) = tileColors[idx]
        NSColor(srgbRed: cr, green: cg, blue: cb, alpha: 0.92).setFill()
        path.fill()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

func appendBigEndian(_ value: UInt32, to data: inout Data) {
    var be = value.bigEndian
    withUnsafeBytes(of: &be) { data.append(contentsOf: $0) }
}

// Standard PNG-backed Apple ICNS chunk types
let specs: [(String, Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("ic11", 32),
    ("icp6", 64),
    ("ic12", 64),
    ("ic07", 128),
    ("ic13", 256),
    ("ic08", 256),
    ("ic14", 512),
    ("ic09", 512),
    ("ic10", 1024)
]

var chunksData = Data()
for (osType, px) in specs {
    guard let png = renderIconPNG(size: px), osType.utf8.count == 4 else { continue }
    chunksData.append(contentsOf: osType.utf8)
    appendBigEndian(UInt32(8 + png.count), to: &chunksData)
    chunksData.append(png)
}

var icnsData = Data("icns".utf8)
appendBigEndian(UInt32(8 + chunksData.count), to: &icnsData)
icnsData.append(chunksData)

try icnsData.write(to: outputURL, options: .atomic)
