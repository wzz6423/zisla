import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

struct OrbitAttachment: Codable, Equatable, Sendable {
    let name: String
    var text: String?
    var jpeg: Data?

    static func read(_ url: URL) async throws -> Self {
        let info = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .contentTypeKey])
        guard info.isRegularFile == true, let size = info.fileSize, size > 0, size <= 8 * 1024 * 1024,
              let type = info.contentType else { throw OrbitPreset.Invalid.content }
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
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
        if type.conforms(to: .image) {
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? Int,
                  let height = properties[kCGImagePropertyPixelHeight] as? Int,
                  (1...8192).contains(width), (1...8192).contains(height), width * height <= 20_000_000 else {
                throw OrbitPreset.Invalid.content
            }
            if type.conforms(to: .jpeg) { return Self(name: name, jpeg: data) }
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
