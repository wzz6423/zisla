import SwiftUI
import ZislaKit

enum MediaProcessingActivity: Hashable, Identifiable, CaseIterable {
    case image(ImageToolOperation)
    case pdf(PDFToolOperation)
    case audio(AudioToolOperation)

    static var allCases: [Self] {
        ImageToolOperation.allCases.map(Self.image)
            + PDFToolOperation.allCases.map(Self.pdf)
            + AudioToolOperation.allCases.map(Self.audio)
    }

    var id: String {
        switch self {
        case .image(let operation): "image.\(operation.rawValue)"
        case .pdf(let operation): "pdf.\(operation.rawValue)"
        case .audio(let operation): "audio.\(operation.rawValue)"
        }
    }

    var title: String {
        switch self {
        case .image(let operation): operation.title
        case .pdf(let operation): operation.title
        case .audio(let operation): operation.title
        }
    }

    var toolTitle: String {
        switch self {
        case .image: "图片工具"
        case .pdf: "PDF 工具"
        case .audio: "音频工具"
        }
    }

    var symbol: String {
        switch self {
        case .image(let operation): operation.symbol
        case .pdf(let operation): operation.symbol
        case .audio(let operation): operation.symbol
        }
    }

    enum Effect {
        case compress, convert, resize, compare, transform, watermark, obscure, scan, extract
        case merge, split, rotate, render, text, pageNumbers, crop, encrypt, decrypt, metadata, waveform
    }

    var effect: Effect {
        switch self {
        case .image(.compress), .audio(.compress): .compress
        case .image(.convert), .pdf(.imagesToPDF), .pdf(.officeToPDF), .audio(.convert): .convert
        case .image(.resize): .resize
        case .image(.smallest): .compare
        case .image(.transform): .transform
        case .image(.watermark), .pdf(.watermark): .watermark
        case .image(.obscure): .obscure
        case .image(.recognize): .scan
        case .image(.extract), .audio(.extract): .extract
        case .pdf(.merge), .audio(.merge): .merge
        case .pdf(.split), .audio(.split), .audio(.splitChannels): .split
        case .pdf(.rotate): .rotate
        case .pdf(.render): .render
        case .pdf(.extractText): .text
        case .pdf(.pageNumbers): .pageNumbers
        case .pdf(.crop), .audio(.trim), .audio(.removeSegment): .crop
        case .pdf(.protect): .encrypt
        case .pdf(.unlock): .decrypt
        case .pdf(.metadata), .audio(.metadata): .metadata
        case .audio: .waveform
        }
    }

    var tint: Color {
        switch effect {
        case .encrypt, .decrypt: .mint
        case .watermark: .purple
        case .compress, .compare: .zislaInfo
        case .scan, .text, .pageNumbers: .orange
        default:
            if case .audio = self { .pink } else { .blue }
        }
    }
}

enum MediaProcessingDebugState {
    static let settingSection = SettingsSection.imageTools

    static var isActive: Bool {
        #if DEBUG
            isActive(environment: ProcessInfo.processInfo.environment)
        #else
            false
        #endif
    }

    static func isActive(environment: [String: String]) -> Bool {
        environment["ZISLA_DEBUG_MOTION"] == "processing"
    }
}
