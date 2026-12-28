import AppKit
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

struct OrbitAttachment: Codable, Equatable, Sendable {
    enum PasteSource: Equatable, Sendable {
        case file(URL)
        case image(Data, name: String, contentTypeIdentifier: String)
    }

    let name: String
    var text: String?
    var jpeg: Data?

    private static let pastedImageTypes: [NSPasteboard.PasteboardType] = [
        .png,
        .tiff,
        NSPasteboard.PasteboardType("public.jpeg"),
        NSPasteboard.PasteboardType("public.heic"),
        NSPasteboard.PasteboardType("org.webmproject.webp"),
        NSPasteboard.PasteboardType("com.compuserve.gif"),
    ]

    static func pasteSource(from pasteboard: NSPasteboard = .general) -> PasteSource? {
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           let url = urls.first(where: { $0.isFileURL && FileManager.default.fileExists(atPath: $0.path) }) {
            return .file(url)
        }
        for item in pasteboard.pasteboardItems ?? [] {
            if let raw = item.string(forType: .fileURL),
               let url = URL(string: raw),
               url.isFileURL,
               FileManager.default.fileExists(atPath: url.path) {
                return .file(url)
            }
        }
        for type in pastedImageTypes {
            if let data = pasteboard.data(forType: type), !data.isEmpty {
                let identifier = type.rawValue
                let ext = UTType(identifier)?.preferredFilenameExtension ?? "img"
                return .image(data, name: "Pasted Image.\(ext)", contentTypeIdentifier: identifier)
            }
        }
        for type in pasteboard.types ?? [] {
            guard let utType = UTType(type.rawValue), utType.conforms(to: .image),
                  let data = pasteboard.data(forType: type), !data.isEmpty else { continue }
            let ext = utType.preferredFilenameExtension ?? "img"
            return .image(data, name: "Pasted Image.\(ext)", contentTypeIdentifier: utType.identifier)
        }
        return nil
    }

    static func read(_ url: URL) async throws -> Self {
        let resolved = url.resolvingSymlinksInPath()
        let info = try resolved.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .contentTypeKey])
        guard info.isRegularFile == true, let size = info.fileSize, size > 0, size <= 8 * 1024 * 1024 else {
            throw OrbitPreset.Invalid.content
        }
        let type = info.contentType ?? UTType(filenameExtension: resolved.pathExtension) ?? .data
        let data = try Data(contentsOf: resolved, options: .mappedIfSafe)
        return try read(name: url.lastPathComponent, data: data, type: type)
    }

    static func readImage(_ data: Data, name: String, contentTypeIdentifier: String) throws -> Self {
        guard data.count <= 8 * 1024 * 1024,
              let type = UTType(contentTypeIdentifier), type.conforms(to: .image) else {
            throw OrbitPreset.Invalid.content
        }
        return try read(name: name, data: data, type: type)
    }

    private static func read(name: String, data: Data, type: UTType) throws -> Self {
        guard !data.isEmpty, data.count <= 8 * 1024 * 1024 else { throw OrbitPreset.Invalid.content }
        let sniffedImageSource: CGImageSource? = type.conforms(to: .image)
            ? CGImageSourceCreateWithData(data as CFData, nil)
            : (type == .data ? CGImageSourceCreateWithData(data as CFData, nil).flatMap {
                CGImageSourceGetType($0) != nil ? $0 : nil
            } : nil)
        if type.conforms(to: .image) || sniffedImageSource != nil {
            guard let source = sniffedImageSource,
                  let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? Int,
                  let height = properties[kCGImagePropertyPixelHeight] as? Int,
                  (1...8192).contains(width), (1...8192).contains(height), width * height <= 20_000_000 else {
                throw OrbitPreset.Invalid.content
            }
            if type.conforms(to: .jpeg) || CGImageSourceGetType(source) as String? == UTType.jpeg.identifier {
                return Self(name: name, jpeg: data)
            }
            let result = NSMutableData()
            guard let output = CGImageDestinationCreateWithData(result, UTType.jpeg.identifier as CFString, 1, nil)
            else { throw OrbitPreset.Invalid.content }
            CGImageDestinationAddImageFromSource(output, source, 0, [kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary)
            guard CGImageDestinationFinalize(output) else { throw OrbitPreset.Invalid.content }
            return Self(name: name, jpeg: result as Data)
        }
        let contents: String?
        if type.conforms(to: .pdf) {
            contents = PDFDocument(data: data)?.string
        } else {
            contents = String(data: data, encoding: .utf8)
        }
        guard let contents, !contents.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !contents.contains("\0"), contents.utf8.count <= 65536 else { throw OrbitPreset.Invalid.content }
        return Self(name: name, text: contents)
    }
}
