import Foundation
import CoreGraphics

// MARK: - OFD Parser

public enum OFDParserError: Error {
    case notAZipFile
    case extractionFailed
    case missingOFDXml
    case parseError(String)
}

/// Parses OFD files by extracting the ZIP container and reading XML structure
public final class OFDParser: NSObject {
    private let ofdURL: URL
    private var extractDir: URL?
    private var docBaseDir: String = ""

    // State for nested XML parsing
    private var currentDoc = OFDDocument(docID: "", docRoot: "")
    private var currentPage: OFDPage?
    private var currentLayer: OFDLayer?
    private var currentTextObject: OFDTextObject?
    private var currentFonts: [OFDFont] = []
    private var currentPageArea = OFDPageArea.defaultA4
    private var pendingResourceIDs: [String: String] = [:]  // resource id -> path
    private var imagesDir: URL?

    // Parsing state
    private var parsingFonts = false
    private var parsingRes = false
    private var currentFont: OFDFont?
    private var currentElementName = ""

    public init(ofdURL: URL) {
        self.ofdURL = ofdURL
        super.init()
    }

    // MARK: - Main Parse Entry

    public func parse() throws -> OFDDocument {
        // 1. Extract ZIP
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ofd_preview_\(UUID().uuidString)")
        try extractZip(to: tempDir)
        extractDir = tempDir

        // 2. Find and parse OFD.xml
        let ofdXmlURL = tempDir.appendingPathComponent("OFD.xml")
        guard FileManager.default.fileExists(atPath: ofdXmlURL.path) else {
            throw OFDParserError.missingOFDXml
        }

        let docRoot = try parseOFDRoot(ofdXmlURL)
        docBaseDir = (docRoot as NSString).deletingLastPathComponent

        // 3. Parse Document.xml
        let docXmlURL = tempDir.appendingPathComponent(docRoot)
        guard FileManager.default.fileExists(atPath: docXmlURL.path) else {
            throw OFDParserError.parseError("Document.xml not found at \(docRoot)")
        }

        try parseDocumentXml(docXmlURL)

        // 4. Parse DocumentRes.xml for image/font resources
        let docDir = (docRoot as NSString).deletingLastPathComponent
        let resXmlURL = tempDir.appendingPathComponent("\(docDir)/DocumentRes.xml")
        if FileManager.default.fileExists(atPath: resXmlURL.path) {
            parseDocumentResXml(resXmlURL)
        }

        // Images are typically in Doc_N/Res/
        imagesDir = tempDir.appendingPathComponent("\(docDir)/Res")

        // 5. Parse each page Content.xml
        for i in 0..<currentDoc.pages.count {
            try parsePageContent(i)
        }

        // Apply public resources to document
        currentDoc.publicRes = OFDPublicRes(fonts: currentFonts)
        currentDoc.pageArea = currentPageArea

        return currentDoc
    }

    // MARK: - ZIP Extraction

    private func extractZip(to destination: URL) throws {
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", ofdURL.path, destination.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            throw OFDParserError.extractionFailed
        }
    }

    // MARK: - OFD Root Parsing

    private func parseOFDRoot(_ url: URL) throws -> String {
        let data = try Data(contentsOf: url)
        let parser = XMLParser(data: data)
        let delegate = OFDRootDelegate()
        parser.delegate = delegate
        guard parser.parse() else {
            throw OFDParserError.parseError(parser.parserError?.localizedDescription ?? "Unknown error")
        }
        guard let docRoot = delegate.docRoot else {
            throw OFDParserError.parseError("No DocRoot found in OFD.xml")
        }

        currentDoc = OFDDocument(
            docID: delegate.docID ?? "",
            docRoot: docRoot
        )
        return docRoot
    }

    // MARK: - Document XML Parsing

    private func parseDocumentXml(_ url: URL) throws {
        let data = try Data(contentsOf: url)
        let parser = XMLParser(data: data)
        parser.delegate = self

        parsingFonts = false
        parsingRes = false
        currentFonts = []
        currentPageArea = .defaultA4
        currentDoc.pages = []

        guard parser.parse() else {
            throw OFDParserError.parseError(parser.parserError?.localizedDescription ?? "Unknown error")
        }
    }

    // MARK: - DocumentRes XML Parsing

    private func parseDocumentResXml(_ url: URL) {
        guard let data = try? Data(contentsOf: url) else { return }
        let parser = XMLParser(data: data)
        let delegate = OFDResDelegate()
        parser.delegate = delegate
        parser.parse()
        // Map composite images to paths
        for img in delegate.compositeImages {
            pendingResourceIDs[img.id] = img.path
        }
        for img in delegate.multiMedias {
            pendingResourceIDs[img.id] = img.path
        }
    }

    // MARK: - Page Content Parsing

    private func parsePageContent(_ index: Int) throws {
        let page = currentDoc.pages[index]
        let contentURL = extractDir!.appendingPathComponent("\(docBaseDir)/\(page.baseLoc)")
        guard FileManager.default.fileExists(atPath: contentURL.path) else {
            return
        }

        let data = try Data(contentsOf: contentURL)
        let parser = XMLParser(data: data)
        parser.delegate = self

        currentPage = page
        currentLayer = nil
        currentTextObject = nil
        currentPage?.layers = []

        guard parser.parse() else {
            throw OFDParserError.parseError(parser.parserError?.localizedDescription ?? "Unknown error")
        }

        if let parsedPage = currentPage {
            currentDoc.pages[index] = parsedPage
        }
    }

    // MARK: - Cleanup

    public func cleanup() {
        if let dir = extractDir {
            try? FileManager.default.removeItem(at: dir)
        }
    }

    deinit {
        cleanup()
    }
}

// MARK: - XMLParserDelegate

extension OFDParser: XMLParserDelegate {

    public func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName: String?,
                attributes: [String: String] = [:]) {
        currentElementName = elementName

        switch elementName {
        case "PublicRes", "CommonData":
            parsingRes = true

        case "Fonts":
            parsingFonts = true

        case "Font":
            if parsingFonts {
                currentFont = OFDFont(
                    id: attributes["ID"] ?? "",
                    name: attributes["FontName"] ?? "",
                    familyName: attributes["FamilyName"]
                )
            }

        case "PageArea":
            if parsingRes {
                // This is the document-level page area in CommonData
                // We'll parse PhysicalBox in characters/endElement
            }

        case "PhysicalBox":
            // Handled in characters
            break

        case "Page":
            if let id = attributes["ID"], let baseLoc = attributes["BaseLoc"] {
                currentPage = OFDPage(id: id, baseLoc: baseLoc)
                currentDoc.pages.append(currentPage!)
            }

        case "Layer":
            if let id = attributes["ID"] {
                currentLayer = OFDLayer(id: id)
            }

        case "TextObject":
            if let id = attributes["ID"] {
                let boundary = parseBoundary(attributes["Boundary"])
                let fontSize = CGFloat(Double(attributes["Size"] ?? "10") ?? 10)
                let fontID = attributes["Font"] ?? "0"
                currentTextObject = OFDTextObject(
                    id: id,
                    boundary: boundary,
                    fontID: fontID,
                    fontSize: fontSize
                )
            }

        case "TextCode":
            if let xStr = attributes["X"], let yStr = attributes["Y"],
               let x = Double(xStr), let y = Double(yStr) {
                let code = OFDTextCode(
                    x: CGFloat(x),
                    y: CGFloat(y),
                    text: "",
                    deltaX: parseDeltaArray(attributes["DeltaX"]),
                    deltaY: parseDeltaArray(attributes["DeltaY"])
                )
                currentTextObject?.textCodes.append(code)
            }

        case "ImageObject":
            if let id = attributes["ID"] {
                let boundary = parseBoundary(attributes["Boundary"])
                let resID = attributes["ResourceID"] ?? ""
                var imgObj = OFDImageObject(
                    id: id,
                    boundary: boundary,
                    resourceID: resID
                )
                // Try to find the actual image file
                if let imgPath = pendingResourceIDs[resID], let imgDir = imagesDir {
                    let fullPath = imgDir.appendingPathComponent(imgPath).path
                    if FileManager.default.fileExists(atPath: fullPath) {
                        imgObj.imageData = try? Data(contentsOf: URL(fileURLWithPath: fullPath))
                        imgObj.imagePath = fullPath
                    }
                }
                currentLayer?.imageObjects.append(imgObj)
            }

        case "PathObject":
            if let id = attributes["ID"] {
                let boundary = parseBoundary(attributes["Boundary"])
                let lw = CGFloat(Double(attributes["LineWidth"] ?? "0.5") ?? 0.5)
                let pathObj = OFDPathObject(
                    id: id,
                    boundary: boundary,
                    lineWidth: lw
                )
                currentLayer?.pathObjects.append(pathObj)
            }

        case "FillColor":
            if let colorStr = attributes["Value"] {
                let color = parseOFDColor(colorStr)
                if currentTextObject != nil {
                    currentTextObject?.fillColor = color
                } else if let pathIdx = currentLayer?.pathObjects.indices.last {
                    currentLayer?.pathObjects[pathIdx].fillColor = color
                }
            }

        case "StrokeColor":
            if let colorStr = attributes["Value"] {
                let color = parseOFDColor(colorStr)
                if currentTextObject != nil {
                    currentTextObject?.strokeColor = color
                } else if let pathIdx = currentLayer?.pathObjects.indices.last {
                    currentLayer?.pathObjects[pathIdx].strokeColor = color
                }
            }

        default:
            break
        }
    }

    public func parser(_ parser: XMLParser, foundCharacters string: String) {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        switch currentElementName {
        case "TextCode":
            if var tc = currentTextObject?.textCodes.last {
                tc.text = trimmed
                let idx = currentTextObject!.textCodes.count - 1
                currentTextObject?.textCodes[idx] = tc
            }

        case "PhysicalBox":
            if parsingRes {
                let parts = trimmed.split(separator: " ").compactMap { Double($0) }
                if parts.count >= 4 {
                    currentPageArea = OFDPageArea(
                        x: CGFloat(parts[0]),
                        y: CGFloat(parts[1]),
                        width: CGFloat(parts[2]),
                        height: CGFloat(parts[3])
                    )
                }
            }

        default:
            break
        }
    }

    public func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName: String?) {
        switch elementName {
        case "Font":
            if parsingFonts, let font = currentFont {
                currentFonts.append(font)
                currentFont = nil
            }

        case "Fonts":
            parsingFonts = false

        case "PublicRes", "CommonData":
            parsingRes = false

        case "TextObject":
            if let obj = currentTextObject, var layer = currentLayer {
                layer.textObjects.append(obj)
                currentLayer = layer
                currentTextObject = nil
            }

        case "Layer":
            if let layer = currentLayer, let pageIdx = currentDoc.pages.indices.last {
                currentDoc.pages[pageIdx].layers.append(layer)
                currentLayer = nil
            }

        case "Page":
            currentPage = nil

        default:
            break
        }
    }
}

// MARK: - Helper Parsers

private func parseBoundary(_ str: String?) -> CGRect {
    guard let str = str else { return .zero }
    let parts = str.split(separator: " ").compactMap { Double($0) }
    guard parts.count >= 4 else { return .zero }
    // OFD Boundary: [x, y, width, height] in mm
    return CGRect(x: parts[0], y: parts[1], width: parts[2], height: parts[3])
}

private func parseDeltaArray(_ str: String?) -> [CGFloat]? {
    guard let str = str else { return nil }
    return str.split(separator: " ").compactMap { CGFloat(Double($0) ?? 0) }
}

private func parseOFDColor(_ str: String) -> CGColor {
    // OFD color: "r g b" with values 0-255, or "#RRGGBB"
    let trimmed = str.trimmingCharacters(in: .whitespaces)
    if trimmed.hasPrefix("#") {
        var hex = String(trimmed.dropFirst())
        if hex.count == 6 {
            hex = hex + "FF"
        }
        var val: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&val)
        let r = CGFloat((val >> 24) & 0xFF) / 255.0
        let g = CGFloat((val >> 16) & 0xFF) / 255.0
        let b = CGFloat((val >> 8) & 0xFF) / 255.0
        let a = CGFloat(val & 0xFF) / 255.0
        return CGColor(red: r, green: g, blue: b, alpha: a)
    }

    let parts = trimmed.split(separator: " ").compactMap { Double($0) }
    if parts.count >= 3 {
        let r = CGFloat(parts[0]) / 255.0
        let g = CGFloat(parts[1]) / 255.0
        let b = CGFloat(parts[2]) / 255.0
        return CGColor(red: r, green: g, blue: b, alpha: 1.0)
    }
    return CGColor(red: 0, green: 0, blue: 0, alpha: 1)
}

// MARK: - Simple XML Delegates

private class OFDRootDelegate: NSObject, XMLParserDelegate {
    var docID: String?
    var docRoot: String?
    private var currentElement = ""

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName: String?,
                attributes: [String: String] = [:]) {
        currentElement = elementName
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        switch currentElement {
        case "DocID": docID = trimmed
        case "DocRoot": docRoot = trimmed
        default: break
        }
    }
}

private class OFDResDelegate: NSObject, XMLParserDelegate {
    var compositeImages: [(id: String, path: String)] = []
    var multiMedias: [(id: String, path: String)] = []
    private var currentID: String?
    private var currentElement = ""

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName: String?,
                attributes: [String: String] = [:]) {
        currentElement = elementName
        if elementName == "CompositeGraphicUnit" || elementName == "MultiMedia" {
            currentID = attributes["ID"]
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let id = currentID else { return }
        if currentElement == "MediaFile" {
            compositeImages.append((id: id, path: trimmed))
            multiMedias.append((id: id, path: trimmed))
        }
    }
}
