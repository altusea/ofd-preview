import Foundation
import CoreGraphics
import CoreText
import ImageIO

// MARK: - OFD Renderer

public final class OFDRenderer {

    /// Preferred Chinese fonts in order of priority (available on macOS)
    public static let chineseFontFallbacks = [
        "PingFang SC",
        "STSongti-SC",
        "STHeitiSC-Light",
        "STKaiti-SC",
        "Heiti SC",
        "Songti SC",
        "Kaiti SC",
        "STSong",
        "STHeiti",
        "STKaiti",
        "Apple LiGothic",
        "PingFang HK",
        "PingFang TC",
        "Hiragino Sans GB",
    ]

    /// Render all pages of the document stacked vertically
    public static func renderDocument(_ doc: OFDDocument) -> CGImage? {
        let padding: CGFloat = 10
        let separator: CGFloat = 4  // gap between pages

        // Calculate total height
        var totalHeight: CGFloat = padding * 2
        let maxWidth = doc.pages.map { $0.pageArea.sizeInPoints.width }.max() ?? 595 // A4 width

        for page in doc.pages {
            totalHeight += page.pageArea.sizeInPoints.height + separator
        }
        if !doc.pages.isEmpty {
            totalHeight -= separator  // remove trailing separator
        }

        guard totalHeight > padding * 2 else { return nil }

        let width = max(maxWidth, 1)
        let height = max(totalHeight, 1)

        guard let context = CGContext(
            data: nil,
            width: Int(width),
            height: Int(height),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        // White background
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))

        // Flip Y coordinate for CG drawing (PDF-like)
        context.translateBy(x: 0, y: height)
        context.scaleBy(x: 1, y: -1)

        var currentY = padding

        for page in doc.pages {
            let pageSize = page.pageArea.sizeInPoints
            let pageX = (width - pageSize.width) / 2

            // Draw page background
            context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            context.fill(CGRect(x: pageX, y: currentY, width: pageSize.width, height: pageSize.height))

            // Draw page border (subtle gray)
            context.setStrokeColor(CGColor(gray: 0.8, alpha: 1))
            context.setLineWidth(1)
            context.stroke(CGRect(x: pageX, y: currentY, width: pageSize.width, height: pageSize.height))

            // Save state, translate to page origin
            context.saveGState()
            context.translateBy(x: pageX, y: currentY + pageSize.height)
            context.scaleBy(x: 1, y: -1)

            renderPage(page, in: context, fonts: doc.publicRes?.fonts ?? [])

            context.restoreGState()

            currentY += pageSize.height + separator
        }

        return context.makeImage()
    }

    /// Render a single page thumbnail
    public static func renderThumbnail(_ doc: OFDDocument, maxSize: CGSize) -> CGImage? {
        guard let firstPage = doc.pages.first else { return nil }

        let pageSize = firstPage.pageArea.sizeInPoints

        // Scale to fit maxSize while maintaining aspect ratio
        let scaleX = maxSize.width / pageSize.width
        let scaleY = maxSize.height / pageSize.height
        let scale = min(scaleX, scaleY)

        let thumbWidth = pageSize.width * scale
        let thumbHeight = pageSize.height * scale

        guard let context = CGContext(
            data: nil,
            width: Int(thumbWidth),
            height: Int(thumbHeight),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        // White background
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: thumbWidth, height: thumbHeight))

        // Apply scale
        context.saveGState()
        context.translateBy(x: 0, y: thumbHeight)
        context.scaleBy(x: scale, y: -scale)

        renderPage(firstPage, in: context, fonts: doc.publicRes?.fonts ?? [])

        context.restoreGState()

        return context.makeImage()
    }

    // MARK: - Page Rendering

    private static func renderPage(_ page: OFDPage, in context: CGContext, fonts: [OFDFont]) {
        // First draw paths/lines (background)
        for layer in page.layers {
            for pathObj in layer.pathObjects {
                renderPathObject(pathObj, in: context)
            }
        }

        // Then images
        for layer in page.layers {
            for imgObj in layer.imageObjects {
                renderImageObject(imgObj, in: context)
            }
        }

        // Then text (foreground)
        for layer in page.layers {
            for textObj in layer.textObjects {
                renderTextObject(textObj, in: context, fonts: fonts)
            }
        }
    }

    // MARK: - Text Rendering

    private static func renderTextObject(_ obj: OFDTextObject, in context: CGContext, fonts: [OFDFont]) {
        let fontName = resolveFontName(fontID: obj.fontID, fonts: fonts)
        let fontSizePt = obj.fontSize * mmToPoint

        let ctFont = CTFontCreateWithName(fontName as CFString, fontSizePt, nil)
        renderTextCodes(obj.textCodes, font: ctFont, in: context, fillColor: obj.fillColor)

        // Apply stroke if specified
        if let stroke = obj.strokeColor {
            context.saveGState()
            context.setTextDrawingMode(.fillStroke)
            context.setStrokeColor(stroke)
            context.setLineWidth(0.5)
            renderTextCodes(obj.textCodes, font: ctFont, in: context, fillColor: stroke)
            context.restoreGState()
        }
    }

    private static func renderTextCodes(_ codes: [OFDTextCode], font: CTFont,
                                         in context: CGContext,
                                         fillColor: CGColor?) {
        for code in codes {
            let xPt = code.x * mmToPoint
            let yPt = code.y * mmToPoint

            let color = fillColor ?? CGColor(red: 0, green: 0, blue: 0, alpha: 1)
            let attrString = CFAttributedStringCreate(nil, code.text as CFString, [
                kCTFontAttributeName: font,
                kCTForegroundColorAttributeName: color
            ] as CFDictionary)!

            let line = CTLineCreateWithAttributedString(attrString)
            context.textPosition = CGPoint(x: xPt, y: yPt)
            CTLineDraw(line, context)
        }
    }

    // MARK: - Image Rendering

    private static func renderImageObject(_ obj: OFDImageObject, in context: CGContext) {
        guard let imageData = obj.imageData,
              let dataProvider = CGDataProvider(data: imageData as CFData),
              let image = CGImage(
                pngDataProviderSource: dataProvider,
                decode: nil,
                shouldInterpolate: true,
                intent: .defaultIntent
              ) ?? CGImage(
                jpegDataProviderSource: dataProvider,
                decode: nil,
                shouldInterpolate: true,
                intent: .defaultIntent
              )
        else { return }

        let rect = CGRect(
            x: obj.boundary.origin.x * mmToPoint,
            y: obj.boundary.origin.y * mmToPoint,
            width: obj.boundary.size.width * mmToPoint,
            height: obj.boundary.size.height * mmToPoint
        )

        context.saveGState()
        // Images in OFD use bottom-left origin in page coordinate space
        context.draw(image, in: rect)
        context.restoreGState()
    }

    // MARK: - Path Rendering

    private static func renderPathObject(_ obj: OFDPathObject, in context: CGContext) {
        context.saveGState()

        if let stroke = obj.strokeColor {
            context.setStrokeColor(stroke)
            context.setLineWidth(obj.lineWidth * mmToPoint)
        }
        if let fill = obj.fillColor {
            context.setFillColor(fill)
        }

        // Draw the boundary as a rectangle (simplified path rendering)
        let rect = CGRect(
            x: obj.boundary.origin.x * mmToPoint,
            y: obj.boundary.origin.y * mmToPoint,
            width: obj.boundary.size.width * mmToPoint,
            height: obj.boundary.size.height * mmToPoint
        )

        if obj.fillColor != nil {
            context.fill(rect)
        }
        if obj.strokeColor != nil {
            context.stroke(rect)
        }

        context.restoreGState()
    }

    // MARK: - Font Resolution

    private static func resolveFontName(fontID: String, fonts: [OFDFont]) -> String {
        // Try to find the exact font
        if let font = fonts.first(where: { $0.id == fontID }) {
            let name = font.familyName ?? font.name
            // Check if font exists on system
            let testFont = CTFontCreateWithName(name as CFString, 12, nil)
            if (CTFontCopyFamilyName(testFont) as String) == name {
                return name
            }
            // Try common Chinese font mappings
            let mapped = mapOFDFontToSystem(name)
            let mappedFont = CTFontCreateWithName(mapped as CFString, 12, nil)
            if (CTFontCopyFamilyName(mappedFont) as String) != ".AppleSystemUIFont" {
                return mapped
            }
        }
        // Fallback: find first available Chinese font
        for name in chineseFontFallbacks {
            let font = CTFontCreateWithName(name as CFString, 12, nil)
            if (CTFontCopyFamilyName(font) as String) != ".AppleSystemUIFont" {
                return name
            }
        }
        return "Helvetica"
    }

    /// Map common OFD Chinese font names to macOS system fonts
    private static func mapOFDFontToSystem(_ ofdName: String) -> String {
        let name = ofdName.lowercased()
        if name.contains("simsun") || name.contains("宋体") { return "STSongti-SC" }
        if name.contains("simhei") || name.contains("黑体") { return "STHeitiSC-Light" }
        if name.contains("simkai") || name.contains("楷体") { return "STKaiti-SC" }
        if name.contains("simfang") || name.contains("仿宋") { return "STFangsong" }
        if name.contains("microsoft yahei") || name.contains("微软雅黑") { return "PingFang SC" }
        if name.contains("arial") { return "Arial" }
        if name.contains("times") { return "Times New Roman" }
        if name.contains("courier") { return "Courier" }
        return "PingFang SC"
    }
}
