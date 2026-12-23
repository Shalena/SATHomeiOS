// macOS authoring tool, never part of the iOS application target.
// Run from repository root with the approved package path as the last argument.
import Foundation
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 2 else { fatalError("Supply the approved package path") }
let package = URL(fileURLWithPath: CommandLine.arguments[1])
for (source, destination) in [
    ("product_boiler.webp", "Assets.xcassets/SATProductBoiler.imageset/product_boiler.png"),
    ("footer_texture_reference.webp", "Assets.xcassets/SATFooterTexture.imageset/footer_texture.png")
] {
    let input = package.appendingPathComponent("assets/" + source)
    let outputURL = URL(fileURLWithPath: destination)
    guard let imageSource = CGImageSourceCreateWithURL(input as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(imageSource, 0, nil),
          let output = CGImageDestinationCreateWithURL(outputURL as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { fatalError("Cannot convert supplied image: " + source) }
    CGImageDestinationAddImage(output, image, nil)
    guard CGImageDestinationFinalize(output) else { fatalError("Cannot save converted image") }
    print(source, image.width, image.height, "alpha:", image.alphaInfo.rawValue, "->", destination)
}
