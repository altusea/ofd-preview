import Foundation
import CoreGraphics

// MARK: - OFD Document Structure

/// Represents a parsed OFD document
public struct OFDDocument {
    public let docID: String
    public let docRoot: String  // e.g. "Doc_0/Document.xml"
    public var pages: [OFDPage] = []
    public var publicRes: OFDPublicRes?
    public var pageArea: OFDPageArea?

    /// Doc_0 base directory derived from docRoot
    public var docBaseDir: String {
        (docRoot as NSString).deletingLastPathComponent
    }

    public init(docID: String, docRoot: String) {
        self.docID = docID
        self.docRoot = docRoot
    }
}

/// Page area / physical box
public struct OFDPageArea {
    public let x: CGFloat
    public let y: CGFloat
    public let width: CGFloat
    public let height: CGFloat

    public var sizeInPoints: CGSize {
        CGSize(width: width * mmToPoint, height: height * mmToPoint)
    }

    public static let defaultA4 = OFDPageArea(x: 0, y: 0, width: 210, height: 297)

    public init(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

/// Public resources (fonts, etc.)
public struct OFDPublicRes {
    public var fonts: [OFDFont] = []

    public init(fonts: [OFDFont] = []) {
        self.fonts = fonts
    }
}

public struct OFDFont {
    public let id: String
    public let name: String
    public let familyName: String?

    public init(id: String, name: String, familyName: String?) {
        self.id = id
        self.name = name
        self.familyName = familyName
    }
}

/// A single page in the document
public struct OFDPage {
    public let id: String
    public let baseLoc: String
    public var layers: [OFDLayer] = []
    public var pageArea: OFDPageArea = .defaultA4

    public init(id: String, baseLoc: String) {
        self.id = id
        self.baseLoc = baseLoc
    }
}

/// A layer containing drawable objects
public struct OFDLayer {
    public let id: String
    public var textObjects: [OFDTextObject] = []
    public var imageObjects: [OFDImageObject] = []
    public var pathObjects: [OFDPathObject] = []

    public init(id: String) {
        self.id = id
    }
}

/// Text object on a page
public struct OFDTextObject {
    public let id: String
    public let boundary: CGRect
    public let fontID: String
    public let fontSize: CGFloat
    public var textCodes: [OFDTextCode] = []
    public var fillColor: CGColor?
    public var strokeColor: CGColor?

    public init(id: String, boundary: CGRect, fontID: String, fontSize: CGFloat) {
        self.id = id
        self.boundary = boundary
        self.fontID = fontID
        self.fontSize = fontSize
    }
}

/// Individual text run with position
public struct OFDTextCode {
    public let x: CGFloat
    public let y: CGFloat
    public var text: String
    public var deltaX: [CGFloat]?
    public var deltaY: [CGFloat]?

    public init(x: CGFloat, y: CGFloat, text: String, deltaX: [CGFloat]?, deltaY: [CGFloat]?) {
        self.x = x
        self.y = y
        self.text = text
        self.deltaX = deltaX
        self.deltaY = deltaY
    }
}

/// Image object on a page
public struct OFDImageObject {
    public let id: String
    public let boundary: CGRect
    public let resourceID: String
    public var imageData: Data?
    public var imagePath: String?

    public init(id: String, boundary: CGRect, resourceID: String) {
        self.id = id
        self.boundary = boundary
        self.resourceID = resourceID
    }
}

/// Path object
public struct OFDPathObject {
    public let id: String
    public let boundary: CGRect
    public var strokeColor: CGColor?
    public var fillColor: CGColor?
    public var lineWidth: CGFloat

    public init(id: String, boundary: CGRect, lineWidth: CGFloat) {
        self.id = id
        self.boundary = boundary
        self.lineWidth = lineWidth
    }
}

/// mm to points conversion at 72 DPI
public let mmToPoint: CGFloat = 72.0 / 25.4
