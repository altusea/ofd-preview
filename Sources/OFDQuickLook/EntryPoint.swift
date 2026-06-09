import Foundation
import CoreGraphics
import QuickLook
import ImageIO
import UniformTypeIdentifiers

// MARK: - Quick Look Entry Points (C ABI)

/// Generate a preview for the given URL
@_cdecl("GeneratePreviewForURL")
public func GeneratePreviewForURL(
    _ thisInterface: UnsafeMutableRawPointer,
    _ preview: QLPreviewRequest,
    _ url: CFURL,
    _ contentTypeUTI: CFString,
    _ options: CFDictionary
) -> OSStatus {
    let fileURL = url as URL
    let parser = OFDParser(ofdURL: fileURL)

    guard let doc = try? parser.parse(),
          let image = OFDRenderer.renderDocument(doc),
          let imageData = createPNGData(from: image)
    else {
        parser.cleanup()
        return noErr
    }

    parser.cleanup()

    QLPreviewRequestSetDataRepresentation(
        preview,
        imageData as CFData,
        kUTTypePNG,
        [kQLPreviewPropertyWidthKey: image.width,
         kQLPreviewPropertyHeightKey: image.height] as CFDictionary
    )

    return noErr
}

/// Generate a thumbnail
@_cdecl("GenerateThumbnailForURL")
public func GenerateThumbnailForURL(
    _ thisInterface: UnsafeMutableRawPointer,
    _ thumbnail: QLThumbnailRequest,
    _ url: CFURL,
    _ contentTypeUTI: CFString,
    _ options: CFDictionary,
    _ maxSize: CGSize
) -> OSStatus {
    let fileURL = url as URL
    let parser = OFDParser(ofdURL: fileURL)

    guard let doc = try? parser.parse(),
          let image = OFDRenderer.renderThumbnail(doc, maxSize: maxSize)
    else {
        parser.cleanup()
        return noErr
    }

    parser.cleanup()

    QLThumbnailRequestSetImage(
        thumbnail,
        image,
        [kQLPreviewPropertyWidthKey: image.width,
         kQLPreviewPropertyHeightKey: image.height] as CFDictionary
    )

    return noErr
}

/// Cancel preview generation
@_cdecl("CancelPreviewGeneration")
public func CancelPreviewGeneration(
    _ thisInterface: UnsafeMutableRawPointer,
    _ preview: QLPreviewRequest
) {
    // No-op
}

// MARK: - Helpers

private func createPNGData(from image: CGImage) -> Data? {
    let data = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(
        data, UTType.png.identifier as CFString, 1, nil
    ) else { return nil }

    CGImageDestinationAddImage(destination, image, [
        kCGImagePropertyDPIWidth: 72,
        kCGImagePropertyDPIHeight: 72
    ] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { return nil }
    return data as Data
}
