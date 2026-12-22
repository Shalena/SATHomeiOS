// Run from the repository root:
// swift -module-cache-path /tmp/sat-branding-module-cache Tools/Branding/render_app_icon.swift
// Uses macOS's native SVG renderer; the application has no added dependency.
import AppKit
import ImageIO
import UniformTypeIdentifiers

let source = URL(fileURLWithPath: "Assets.xcassets/SATLogo.imageset/SATLogo.svg")
let destination = URL(fileURLWithPath: "Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png")
let size = 1024
guard let logo = NSImage(contentsOf: source),
      let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                              bytesPerRow: size * 4, space: colorSpace,
                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
else { fatalError("Cannot load the approved SVG or create the sRGB context") }

context.setFillColor(CGColor(gray: 1, alpha: 1))
context.fill(CGRect(x: 0, y: 0, width: size, height: size))
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
logo.draw(in: CGRect(x: 0, y: 0, width: size, height: size), from: .zero,
          operation: .sourceOver, fraction: 1)
NSGraphicsContext.restoreGraphicsState()

guard let image = context.makeImage(),
      let output = CGImageDestinationCreateWithURL(destination as CFURL, UTType.png.identifier as CFString, 1, nil)
else { fatalError("Cannot encode the App Icon") }
CGImageDestinationAddImage(output, image, nil)
guard CGImageDestinationFinalize(output) else { fatalError("Cannot write the App Icon") }
print("Rendered approved SVG to 1024 × 1024 opaque sRGB App Icon")
