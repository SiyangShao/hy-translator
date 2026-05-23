#!/usr/bin/env swift
import AppKit

let dir = ProcessInfo.processInfo.environment["ICONSET"] ?? "./icon.iconset"
let sizes = [16, 32, 64, 128, 256, 512, 1024]

func render(size: Int) -> Data? {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()
    NSColor(calibratedRed: 0.12, green: 0.34, blue: 0.78, alpha: 1).setFill()
    let rect = NSRect(x: 0, y: 0, width: size, height: size)
    let path = NSBezierPath(
        roundedRect: rect,
        xRadius: CGFloat(size) * 0.22,
        yRadius: CGFloat(size) * 0.22
    )
    path.fill()
    let font = NSFont.systemFont(ofSize: CGFloat(size) * 0.42, weight: .heavy)
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: NSColor.white,
    ]
    let text = NSAttributedString(string: "HY", attributes: attrs)
    let textSize = text.size()
    let origin = NSPoint(
        x: (CGFloat(size) - textSize.width) / 2,
        y: (CGFloat(size) - textSize.height) / 2 - CGFloat(size) * 0.02
    )
    text.draw(at: origin)
    image.unlockFocus()
    guard
        let tiff = image.tiffRepresentation,
        let rep = NSBitmapImageRep(data: tiff)
    else { return nil }
    return rep.representation(using: .png, properties: [:])
}

for size in sizes {
    guard let png = render(size: size) else { continue }
    let filename: String
    if size == 1024 {
        filename = "icon_512x512@2x.png"
    } else {
        filename = "icon_\(size)x\(size).png"
    }
    try? png.write(to: URL(fileURLWithPath: "\(dir)/\(filename)"))
    if size < 512 {
        try? png.write(to: URL(fileURLWithPath: "\(dir)/icon_\(size / 2)x\(size / 2)@2x.png"))
    }
}
