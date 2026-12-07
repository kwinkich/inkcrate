#!/usr/bin/env swift
import AppKit

// Draws the Inkcrate app icon: a paper crate on an ink tile with a rust play
// mark. Usage: swift make-icon.swift /path/to/icon.png
guard CommandLine.arguments.count == 2 else {
    fputs("usage: make-icon.swift <output.png>\n", stderr)
    exit(2)
}

let size: CGFloat = 1024
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
guard let context = NSGraphicsContext.current?.cgContext else {
    fputs("no graphics context\n", stderr)
    exit(1)
}

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor {
    NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: 1)
}

let ink = color(14, 14, 13)
let paper = color(242, 239, 231)
let rust = color(224, 90, 63)

context.setFillColor(ink.cgColor)
let background = NSBezierPath(
    roundedRect: NSRect(x: 0, y: 0, width: size, height: size),
    xRadius: 190,
    yRadius: 190
)
background.fill()

let inset: CGFloat = 196
let box = NSRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
let border = NSBezierPath(roundedRect: box, xRadius: 44, yRadius: 44)
border.lineWidth = 30
paper.setStroke()
border.stroke()

let slat = NSBezierPath()
slat.lineWidth = 18
slat.lineCapStyle = .square
for fraction in [1.0 / 3.0, 2.0 / 3.0] {
    let x = box.minX + box.width * fraction
    slat.move(to: NSPoint(x: x, y: box.minY + 20))
    slat.line(to: NSPoint(x: x, y: box.maxY - 20))
    let y = box.minY + box.height * fraction
    slat.move(to: NSPoint(x: box.minX + 20, y: y))
    slat.line(to: NSPoint(x: box.maxX - 20, y: y))
}
paper.setStroke()
slat.stroke()

let play = NSBezierPath()
let center = NSPoint(x: size / 2, y: size / 2)
let radius: CGFloat = 150
play.move(to: NSPoint(x: center.x - radius * 0.55, y: center.y + radius))
play.line(to: NSPoint(x: center.x - radius * 0.55, y: center.y - radius))
play.line(to: NSPoint(x: center.x + radius * 0.85, y: center.y))
play.close()
rust.setFill()
rust.setStroke()
play.lineWidth = 24
play.fill()
play.stroke()

image.unlockFocus()

guard
    let tiff = image.tiffRepresentation,
    let rep = NSBitmapImageRep(data: tiff),
    let png = rep.representation(using: .png, properties: [:])
else {
    fputs("failed to render icon\n", stderr)
    exit(1)
}

do {
    try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
} catch {
    fputs("failed to write icon: \(error)\n", stderr)
    exit(1)
}
