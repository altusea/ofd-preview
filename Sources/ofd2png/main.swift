import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import OFDQuickLook

/// Convert OFD files to PNG images
/// Usage: ofd2png input.ofd [output.png]

let args = CommandLine.arguments

guard args.count >= 2 else {
    print("Usage: ofd2png <input.ofd> [output.png]")
    print("")
    print("Converts OFD (Open Fixed-layout Document) files to PNG images.")
    print("If output path is not specified, defaults to input filename with .png extension.")
    exit(1)
}

let inputPath = args[1]
let outputPath: String
if args.count >= 3 {
    outputPath = args[2]
} else {
    let inputURL = URL(fileURLWithPath: inputPath)
    let baseName = inputURL.deletingPathExtension().lastPathComponent
    outputPath = "\(baseName).png"
}

let inputURL = URL(fileURLWithPath: inputPath)

// Check file exists
guard FileManager.default.fileExists(atPath: inputPath) else {
    print("❌ File not found: \(inputPath)")
    exit(1)
}

print("📄 Parsing: \(inputPath)")

let parser = OFDParser(ofdURL: inputURL)
defer { parser.cleanup() }

do {
    let doc = try parser.parse()
    let pageCount = doc.pages.count
    print("   ✅ Parsed \(pageCount) page(s)")

    guard let image = OFDRenderer.renderDocument(doc) else {
        print("❌ Failed to render document")
        exit(1)
    }

    print("   🎨 Rendered: \(image.width)×\(image.height)px")

    // Save as PNG
    let data = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(
        data, UTType.png.identifier as CFString, 1, nil
    ) else {
        print("❌ Failed to create image destination")
        exit(1)
    }

    CGImageDestinationAddImage(destination, image, [
        kCGImagePropertyDPIWidth: 72,
        kCGImagePropertyDPIHeight: 72
    ] as CFDictionary)

    guard CGImageDestinationFinalize(destination) else {
        print("❌ Failed to finalize image")
        exit(1)
    }

    try (data as Data).write(to: URL(fileURLWithPath: outputPath))
    print("   💾 Saved: \(outputPath)")
    print("✅ Done!")

} catch {
    print("❌ Error: \(error.localizedDescription)")
    exit(1)
}
