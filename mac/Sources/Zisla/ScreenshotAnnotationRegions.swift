import AppKit
import Foundation

struct ScreenshotDetectedRegion: Identifiable, Equatable, Sendable {
    enum Kind: Sendable {
        case text
        case paragraph
        case link
        case rectangle
    }

    let id: UUID
    let rect: CGRect
    let text: String
    let kind: Kind

    init(id: UUID = UUID(), rect: CGRect, text: String, kind: Kind = .text) {
        self.id = id
        self.rect = rect
        self.text = text
        self.kind = kind
    }
}

enum ScreenshotDetectedRegionGeometry {
    static func regions(from fragments: [ScreenshotRecognizedFragment], imageSize: CGSize) -> [ScreenshotDetectedRegion] {
        let lines = fragments.compactMap { fragment -> ScreenshotDetectedRegion? in
            guard !fragment.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let rect = imageRect(from: fragment.boundingBox, imageSize: imageSize) else { return nil }
            return ScreenshotDetectedRegion(rect: rect, text: fragment.text)
        }.sorted {
            if $0.rect.minY == $1.rect.minY { return $0.rect.minX < $1.rect.minX }
            return $0.rect.minY < $1.rect.minY
        }

        var groups: [[ScreenshotDetectedRegion]] = []
        var activeGroups: [Int] = []
        for line in lines {
            activeGroups.removeAll { index in
                let previous = groups[index].last!.rect
                return line.rect.minY - previous.maxY > previous.height / 0.7 * 0.8
            }
            let matching = activeGroups.filter { index in
                let previous = groups[index].last!.rect
                let height = max(previous.height, line.rect.height)
                let heightRatio = min(previous.height, line.rect.height) / height
                let verticalGap = line.rect.minY - previous.maxY
                let overlap = min(previous.maxX, line.rect.maxX) - max(previous.minX, line.rect.minX)
                let aligned = abs(previous.minX - line.rect.minX) <= height
                    || overlap >= min(previous.width, line.rect.width) * 0.6
                return heightRatio >= 0.7 && aligned && verticalGap >= -height * 0.25 && verticalGap <= height * 0.8
            }.min { left, right in
                abs(groups[left].last!.rect.maxY - line.rect.minY)
                    < abs(groups[right].last!.rect.maxY - line.rect.minY)
            }
            guard let matching else {
                groups.append([line])
                activeGroups.append(groups.count - 1)
                continue
            }
            groups[matching].append(line)
        }

        let paragraphs = groups.filter { $0.count > 1 }.map { group in
            ScreenshotDetectedRegion(
                rect: group.dropFirst().reduce(group[0].rect) { $0.union($1.rect) },
                text: group.map(\.text).joined(separator: "\n"),
                kind: .paragraph
            )
        }
        return lines + paragraphs
    }

    static func imageRect(from normalizedBox: CGRect, imageSize: CGSize) -> CGRect? {
        guard imageSize.width.isFinite, imageSize.height.isFinite,
              imageSize.width > 0, imageSize.height > 0,
              normalizedBox.origin.x.isFinite, normalizedBox.origin.y.isFinite,
              normalizedBox.width.isFinite, normalizedBox.height.isFinite,
              normalizedBox.width > 0, normalizedBox.height > 0 else { return nil }
        let box = normalizedBox.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard !box.isNull, box.width > 0, box.height > 0 else { return nil }
        return CGRect(
            x: box.minX * imageSize.width,
            y: (1 - box.maxY) * imageSize.height,
            width: box.width * imageSize.width,
            height: box.height * imageSize.height
        )
    }

    static func preferredRegion(at point: CGPoint, in regions: [ScreenshotDetectedRegion]) -> ScreenshotDetectedRegion? {
        regions.filter { $0.rect.contains(point) }.min { left, right in
            let leftArea = left.rect.width * left.rect.height
            let rightArea = right.rect.width * right.rect.height
            if leftArea == rightArea { return left.kind == .link && right.kind != .link }
            return leftArea < rightArea
        }
    }
}

enum ScreenshotRegionCommentLayout {
    static let fontSize: CGFloat = 13
    static let horizontalPadding: CGFloat = 10
    static let verticalPadding: CGFloat = 6
    static let cornerRadius: CGFloat = 8

    static func frame(for text: String, below anchor: CGRect, in imageSize: CGSize) -> CGRect {
        guard !text.isEmpty, imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let maximumWidth = min(280, imageSize.width)
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: fontSize, weight: .medium)]
        let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
        let measured = (text as NSString).boundingRect(
            with: CGSize(width: max(1, maximumWidth - horizontalPadding * 2), height: .greatestFiniteMagnitude),
            options: options,
            attributes: attributes
        )
        let width = min(maximumWidth, max(80, ceil(measured.width) + horizontalPadding * 2))
        let height = min(imageSize.height, ceil(measured.height) + verticalPadding * 2)
        var y = anchor.maxY + 6
        if y + height > imageSize.height { y = anchor.minY - height - 6 }
        y = min(max(y, 0), imageSize.height - height)
        let x = min(max(anchor.minX, 0), imageSize.width - width)
        return CGRect(x: x, y: y, width: width, height: height)
    }
}
