import AppKit
import Foundation
import Vision
import ZislaCore
import ZislaKit

enum ScreenshotRecognitionMode: Sendable {
    case text
    case table
    case translate

    var title: String {
        switch self {
        case .text: "识图完成"
        case .table: "表格识别完成"
        case .translate: "翻译完成"
        }
    }
}

@MainActor
class ScreenshotRecognitionResultPanel: NSPanel {
    static let panelStyle: NSWindow.StyleMask = [.titled, .closable]
    let resultView: ScreenshotRecognitionResultView
    var onCopy: (@MainActor () -> Void)?
    private(set) var didFinish = false

    init(text: String, title: String, viewport: NSSize) {
        resultView = ScreenshotRecognitionResultView(text: text, title: title, viewport: viewport)
        super.init(contentRect: resultView.bounds, styleMask: Self.panelStyle, backing: .buffered, defer: false)
        self.title = title
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        contentView = resultView
        resultView.copyButton.target = self
        resultView.copyButton.action = #selector(copyResult(_:))
        resultView.closeButton.target = self
        resultView.closeButton.action = #selector(closeResult(_:))
    }

    func runModal() -> NSApplication.ModalResponse {
        NSApp.runModal(for: self)
    }

    @objc private func copyResult(_ sender: Any?) {
        finish(.alertFirstButtonReturn, copying: true)
    }

    @objc private func closeResult(_ sender: Any?) {
        close()
    }

    override func cancelOperation(_ sender: Any?) {
        close()
    }

    override func performClose(_ sender: Any?) {
        close()
    }

    override func sendEvent(_ event: NSEvent) {
        // Read-only text views consume Return before the default button sees it.
        if event.type == .keyDown,
           event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
           event.charactersIgnoringModifiers == "\r" {
            copyResult(nil)
            return
        }
        super.sendEvent(event)
    }

    override func close() {
        finish(.alertSecondButtonReturn, copying: false)
    }

    private func finish(_ response: NSApplication.ModalResponse, copying: Bool) {
        guard !didFinish else { return }
        didFinish = true
        if copying { onCopy?() }
        onCopy = nil
        // A screenshot may restore this window after aborting its original modal session.
        if NSApp.modalWindow === self {
            NSApp.stopModal(withCode: response)
            if let wake = NSEvent.otherEvent(
                with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, subtype: 0, data1: 0, data2: 0
            ) {
                NSApp.postEvent(wake, atStart: true)
            }
        }
        super.close()
    }
}

@MainActor
final class ScreenshotRecognitionResultView: NSView {
    let scrollView: NSScrollView
    let iconView: NSImageView
    let titleLabel: NSTextField
    let copyButton: NSButton
    let closeButton: NSButton

    init(text: String, title: String, viewport: NSSize) {
        let width = min(480, viewport.width - 40)
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: 0))
        textView.string = text
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.textColor = .labelColor
        textView.isHorizontallyResizable = false
        textView.textContainer!.containerSize = NSSize(width: width, height: .greatestFiniteMagnitude)
        textView.textContainer!.widthTracksTextView = true
        textView.layoutManager!.ensureLayout(for: textView.textContainer!)
        let textHeight = textView.layoutManager!.usedRect(for: textView.textContainer!).height
            + textView.textContainerInset.height * 2
        textView.frame.size.height = textHeight

        iconView = NSImageView(image: NSApp.applicationIconImage)
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.wantsLayer = true
        iconView.layer?.cornerRadius = 10
        iconView.layer?.cornerCurve = .continuous
        titleLabel = NSTextField(wrappingLabelWithString: title)
        titleLabel.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        copyButton = NSButton(title: AppLocalization.text("复制"), target: nil, action: nil)
        closeButton = NSButton(title: AppLocalization.text("关闭"), target: nil, action: nil)
        copyButton.bezelStyle = .rounded
        closeButton.bezelStyle = .rounded
        copyButton.keyEquivalent = "\r"
        closeButton.keyEquivalent = "\u{1b}"
        let footerHeight = max(copyButton.fittingSize.height, closeButton.fittingSize.height)
        let chromeHeight: CGFloat = 20 + 48 + 20 + 20 + footerHeight + 20
        let decorationHeight = NSWindow.frameRect(forContentRect: .zero,
                                                  styleMask: ScreenshotRecognitionResultPanel.panelStyle).height
        let bodyHeight = min(max(textHeight, 120), 400, min(640, viewport.height * 0.8) - decorationHeight - chromeHeight)
        scrollView = NSScrollView(frame: NSRect(
            x: 0, y: 0, width: width, height: bodyHeight
        ))
        scrollView.documentView = textView
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.scrollerStyle = .overlay
        ThinScrollChrome.apply(to: scrollView, scrollerStyle: .overlay, softensEdges: true)
        super.init(frame: NSRect(x: 0, y: 0, width: width + 40, height: bodyHeight + chromeHeight))

        let header = NSStackView(views: [iconView, titleLabel])
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 16
        let footer = NSStackView(views: [closeButton, copyButton])
        footer.orientation = .horizontal
        footer.alignment = .centerY
        footer.spacing = 8
        let direction: NSUserInterfaceLayoutDirection = AppLocalization.currentLanguage.isRightToLeft ? .rightToLeft : .leftToRight
        userInterfaceLayoutDirection = direction
        header.userInterfaceLayoutDirection = direction
        footer.userInterfaceLayoutDirection = direction
        for view in [header, scrollView, footer] {
            addSubview(view)
            view.translatesAutoresizingMaskIntoConstraints = false
        }
        NSLayoutConstraint.activate([
            header.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            header.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            header.topAnchor.constraint(equalTo: topAnchor, constant: 20),
            header.heightAnchor.constraint(equalToConstant: 48),
            iconView.widthAnchor.constraint(equalToConstant: 48),
            iconView.heightAnchor.constraint(equalToConstant: 48),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            scrollView.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 20),
            scrollView.heightAnchor.constraint(equalToConstant: bodyHeight),
            footer.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 20),
            footer.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            footer.topAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: 20),
            footer.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -20),
            footer.heightAnchor.constraint(equalToConstant: footerHeight)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

@MainActor
final class ScreenshotRecognitionWarmUp {
    static let shared = ScreenshotRecognitionWarmUp()
    private(set) var task: Task<Void, any Error>?

    func start(prepare: @escaping @Sendable () async throws -> Void = {
        guard let context = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
            let image = context.makeImage() else { return }
        _ = try ScreenshotRecognitionOperation().recognize(image)
    }) {
        guard task == nil else { return }
        task = Task.detached(priority: .utility, operation: prepare)
    }

    nonisolated func recognize(
        _ image: CGImage,
        operation: ScreenshotRecognitionOperation
    ) async throws -> [ScreenshotRecognizedFragment] {
        // A failed warm-up must still allow the user's request to try Vision.
        _ = await task?.result
        return try operation.recognize(image)
    }
}

final class ScreenshotRecognitionOperation: @unchecked Sendable {
    private let lock = NSLock()
    private var isCancelled = false
    private let request: VNRecognizeTextRequest

    init(request: VNRecognizeTextRequest = VNRecognizeTextRequest()) {
        self.request = request
    }

    func cancel() {
        lock.withLock { isCancelled = true }
        request.cancel()
    }

    func checkCancellation() throws {
        if lock.withLock({ isCancelled }) { throw CancellationError() }
    }

    func recognize(
        _ image: CGImage,
        recognitionLevel: VNRequestTextRecognitionLevel = .accurate,
        usesLanguageCorrection: Bool = true,
        perform: (CGImage, VNRecognizeTextRequest) throws -> [ScreenshotRecognizedFragment] = { image, request in
            try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
            return (request.results ?? []).compactMap { observation in
                guard let candidate = observation.topCandidates(1).first else { return nil }
                return ScreenshotRecognizedFragment(text: candidate.string, boundingBox: observation.boundingBox)
            }
        }
    ) throws -> [ScreenshotRecognizedFragment] {
        request.recognitionLevel = recognitionLevel
        request.usesLanguageCorrection = usesLanguageCorrection
        if let supportedLanguages = try? request.supportedRecognitionLanguages() {
            let preferredLanguages = ["zh-Hans", "zh-Hant", "en-US", "en"]
            let validLanguages = preferredLanguages.filter { supportedLanguages.contains($0) }
            if !validLanguages.isEmpty { request.recognitionLanguages = validLanguages }
        }
        try checkCancellation()
        let result = Result { try perform(image, request) }
        try checkCancellation()
        if recognitionLevel == .fast { return try result.get() }
        switch result {
        case let .success(fragments) where !fragments.isEmpty:
            return fragments
        case let .failure(error):
            let visionError = error as NSError
            if error is CancellationError || (visionError.domain == VNErrorDomain
                && visionError.code == VNErrorCode.requestCancelled.rawValue) {
                throw CancellationError()
            }
        default: break
        }
        // Accurate OCR can fail or return no text when the Neural Engine cannot load its model.
        let devices = try? request.supportedComputeStageDevices
        try checkCancellation()
        guard let cpu = devices?[.main]?.first(where: {
            if case .cpu = $0 { return true }
            return false
        }) else { return try result.get() }
        let previousDevice = request.computeDevice(for: .main)
        defer { request.setComputeDevice(previousDevice, for: .main) }
        request.setComputeDevice(cpu, for: .main)
        try checkCancellation()
        let retry = Result { try perform(image, request) }
        try checkCancellation()
        if case let .failure(error) = retry {
            let visionError = error as NSError
            if visionError.domain == VNErrorDomain && visionError.code == VNErrorCode.requestCancelled.rawValue {
                throw CancellationError()
            }
        }
        return try retry.get()
    }
}

struct ScreenshotRecognizedFragment: Equatable, Sendable {
    let text: String
    let boundingBox: CGRect
}

struct ScreenshotRecognizedTable: Equatable {
    struct Cell: Equatable, Hashable {
        let row: Int
        let column: Int
    }

    struct Merge: Equatable, Hashable {
        let row: Int
        let column: Int
        let rowSpan: Int
        let columnSpan: Int
    }

    var rows: [[String]]
    var merges: [Merge]
    var columnWidths: [Double] = []
    var rowHeights: [Double] = []
    var gridRowRange: Range<Int>?
    var titleRows: Set<Int> = []
    var verticalCells: Set<Cell> = []

    var isEmpty: Bool {
        rows.allSatisfy { $0.allSatisfy(\.isEmpty) }
    }
}

enum ScreenshotRecognitionFormatter {
    private struct ImageGrid {
        let width: Int
        let height: Int
        let pixels: [UInt8]
        let rows: [Int]
        let columns: [Int]

        func hasVerticalLine(at x: Int, from startY: Int, to endY: Int) -> Bool {
            let range = (startY + 2)..<max(startY + 2, endY - 1)
            guard !range.isEmpty else { return true }
            let darkCount = range.reduce(into: 0) { count, y in
                if ((x - 1)...(x + 1)).contains(where: { isDark(x: $0, y: y) }) {
                    count += 1
                }
            }
            return Double(darkCount) / Double(range.count) >= 0.65
        }

        func hasHorizontalLine(at y: Int, from startX: Int, to endX: Int) -> Bool {
            let range = (startX + 2)..<max(startX + 2, endX - 1)
            guard !range.isEmpty else { return true }
            let darkCount = range.reduce(into: 0) { count, x in
                if ((y - 1)...(y + 1)).contains(where: { isDark(x: x, y: $0) }) {
                    count += 1
                }
            }
            return Double(darkCount) / Double(range.count) >= 0.65
        }

        private func isDark(x: Int, y: Int) -> Bool {
            guard x >= 0, y >= 0, x < width, y < height else { return false }
            return pixels[y * width + x] < 190
        }
    }

    private struct TableRow {
        var fragments: [ScreenshotRecognizedFragment]

        var centerY: CGFloat {
            fragments.map(\.boundingBox.midY).reduce(0, +) / CGFloat(fragments.count)
        }

        var averageHeight: CGFloat {
            fragments.map(\.boundingBox.height).reduce(0, +) / CGFloat(fragments.count)
        }
    }

    static func plainText(from fragments: [ScreenshotRecognizedFragment]) -> String {
        orderedFragments(from: fragments)
            .map(\.text)
            .joined(separator: "\n")
    }

    static func tableText(from fragments: [ScreenshotRecognizedFragment]) -> String {
        table(from: fragments).rows
            .map { $0.joined(separator: "\t") }
            .joined(separator: "\n")
    }

    static func table(from fragments: [ScreenshotRecognizedFragment]) -> ScreenshotRecognizedTable {
        let rows = tableRows(from: fragments).sorted { $0.centerY > $1.centerY }
        let anchors = columnAnchors(in: rows)
        guard !anchors.isEmpty else { return ScreenshotRecognizedTable(rows: [], merges: []) }

        var merges: [ScreenshotRecognizedTable.Merge] = []
        var cells = rows.enumerated().map { rowIndex, row in
            var values = Array(repeating: "", count: anchors.count)
            var occupiedColumns = Set<Int>()
            for fragment in row.fragments.sorted(by: { $0.boundingBox.minX < $1.boundingBox.minX }) {
                let column = anchors.indices.min { left, right in
                    abs(anchors[left] - fragment.boundingBox.minX)
                        < abs(anchors[right] - fragment.boundingBox.minX)
                } ?? 0
                values[column] += values[column].isEmpty ? fragment.text : " \(fragment.text)"
                let endColumn = anchors.indices.last { anchors[$0] <= fragment.boundingBox.maxX } ?? column
                if endColumn > column,
                   occupiedColumns.isDisjoint(with: column...endColumn) {
                    merges.append(ScreenshotRecognizedTable.Merge(
                        row: rowIndex,
                        column: column,
                        rowSpan: 1,
                        columnSpan: endColumn - column + 1
                    ))
                    occupiedColumns.formUnion(column...endColumn)
                } else {
                    occupiedColumns.insert(column)
                }
            }
            return values
        }
        merges.append(contentsOf: mergeVerticalLabels(in: &cells, rows: rows))
        return ScreenshotRecognizedTable(rows: cells, merges: merges)
    }

    static func table(
        from fragments: [ScreenshotRecognizedFragment],
        image: CGImage
    ) -> ScreenshotRecognizedTable {
        guard let grid = imageGrid(in: image) else { return table(from: fragments) }
        return table(from: fragments, grid: grid)
    }

    private static func table(
        from fragments: [ScreenshotRecognizedFragment],
        grid: ImageGrid
    ) -> ScreenshotRecognizedTable {
        let rowCount = grid.rows.count - 1
        let columnCount = grid.columns.count - 1
        let gridBounds = CGRect(
            x: grid.columns[0],
            y: grid.rows[0],
            width: grid.columns[columnCount] - grid.columns[0],
            height: grid.rows[rowCount] - grid.rows[0]
        )
        let positioned = fragments.map { fragment in
            (
                fragment: fragment,
                point: CGPoint(
                    x: fragment.boundingBox.midX * CGFloat(grid.width),
                    y: (1 - fragment.boundingBox.midY) * CGFloat(grid.height)
                )
            )
        }
        let topRows = tableRows(from: positioned.filter { $0.point.y < gridBounds.minY }.map(\.fragment))
            .sorted { $0.centerY > $1.centerY }
        let bottomRows = tableRows(from: positioned.filter { $0.point.y > gridBounds.maxY }.map(\.fragment))
            .sorted { $0.centerY > $1.centerY }
        let fragmentHeights = fragments.map(\.boundingBox.height).sorted()
        let typicalTextHeight = fragmentHeights.isEmpty ? 0 : fragmentHeights[fragmentHeights.count / 2]
        let titleIndex = topRows.indices.filter { index in
            let row = topRows[index]
            let centerX = row.fragments.map(\.boundingBox.midX).reduce(0, +) / CGFloat(row.fragments.count)
            return row.averageHeight >= typicalTextHeight * 1.35 && abs(centerX - 0.5) <= 0.2
        }.max { topRows[$0].averageHeight < topRows[$1].averageHeight }
        var outputRows = topRows.map { outsideRow(from: $0, grid: grid) }
        var rowHeights = topRows.map { outsideRowHeight(for: $0, imageHeight: grid.height) }
        var titleRows = Set<Int>()
        var merges: [ScreenshotRecognizedTable.Merge] = []
        if let titleIndex {
            let title = topRows[titleIndex].fragments.sorted { $0.boundingBox.minX < $1.boundingBox.minX }
                .map(\.text).joined(separator: " ")
            outputRows[titleIndex] = Array(repeating: "", count: columnCount)
            outputRows[titleIndex][0] = title
            rowHeights[titleIndex] = max(rowHeights[titleIndex], 36)
            titleRows.insert(titleIndex)
            merges.append(.init(row: titleIndex, column: 0, rowSpan: 1, columnSpan: columnCount))
        }

        let gridOffset = outputRows.count
        var gridRows = Array(
            repeating: Array(repeating: "", count: columnCount),
            count: rowCount
        )
        var regions: [ScreenshotRecognizedTable.Cell: [ScreenshotRecognizedTable.Cell]] = [:]
        var cellRegion: [ScreenshotRecognizedTable.Cell: ScreenshotRecognizedTable.Cell] = [:]
        var visited = Set<ScreenshotRecognizedTable.Cell>()
        for row in 0..<rowCount {
            for column in 0..<columnCount {
                let start = ScreenshotRecognizedTable.Cell(row: row, column: column)
                guard visited.insert(start).inserted else { continue }
                var queue = [start]
                var component: [ScreenshotRecognizedTable.Cell] = []
                while let cell = queue.popLast() {
                    component.append(cell)
                    for neighbor in connectedNeighbors(of: cell, grid: grid) where visited.insert(neighbor).inserted {
                        queue.append(neighbor)
                    }
                }
                let minRow = component.map(\.row).min() ?? row
                let maxRow = component.map(\.row).max() ?? row
                let minColumn = component.map(\.column).min() ?? column
                let maxColumn = component.map(\.column).max() ?? column
                let isRectangle = component.count == (maxRow - minRow + 1) * (maxColumn - minColumn + 1)
                if isRectangle {
                    let anchor = ScreenshotRecognizedTable.Cell(row: minRow, column: minColumn)
                    regions[anchor] = component
                    component.forEach { cellRegion[$0] = anchor }
                    if component.count > 1 {
                        merges.append(.init(
                            row: gridOffset + minRow,
                            column: minColumn,
                            rowSpan: maxRow - minRow + 1,
                            columnSpan: maxColumn - minColumn + 1
                        ))
                    }
                } else {
                    for cell in component {
                        regions[cell] = [cell]
                        cellRegion[cell] = cell
                    }
                }
            }
        }

        var regionFragments: [ScreenshotRecognizedTable.Cell: [ScreenshotRecognizedFragment]] = [:]
        for item in positioned where gridBounds.contains(item.point) {
            guard let row = interval(containing: Int(item.point.y), in: grid.rows),
                  let column = interval(containing: Int(item.point.x), in: grid.columns),
                  let anchor = cellRegion[.init(row: row, column: column)]
            else { continue }
            regionFragments[anchor, default: []].append(item.fragment)
        }

        var verticalCells = Set<ScreenshotRecognizedTable.Cell>()
        for (anchor, component) in regions {
            guard let fragments = regionFragments[anchor], !fragments.isEmpty else { continue }
            let maxRow = component.map(\.row).max() ?? anchor.row
            let maxColumn = component.map(\.column).max() ?? anchor.column
            let pixelWidth = grid.columns[maxColumn + 1] - grid.columns[anchor.column]
            let pixelHeight = grid.rows[maxRow + 1] - grid.rows[anchor.row]
            let vertical = pixelHeight > Int(Double(pixelWidth) * 1.35)
                && fragments.map(\.text).joined().filter { !$0.isWhitespace }.count <= 12
            let value: String
            if vertical {
                value = orderedFragments(from: fragments).map(\.text).joined()
                    .filter { !$0.isWhitespace }
                verticalCells.insert(.init(row: gridOffset + anchor.row, column: anchor.column))
            } else {
                value = text(from: fragments)
            }
            gridRows[anchor.row][anchor.column] = value
        }
        outputRows.append(contentsOf: gridRows)
        rowHeights.append(contentsOf: zip(grid.rows, grid.rows.dropFirst()).map { start, end in
            min(max(Double(end - start) * 0.75, 18), 60)
        })

        outputRows.append(contentsOf: bottomRows.map { outsideRow(from: $0, grid: grid) })
        rowHeights.append(contentsOf: bottomRows.map { outsideRowHeight(for: $0, imageHeight: grid.height) })
        return ScreenshotRecognizedTable(
            rows: outputRows,
            merges: merges,
            columnWidths: zip(grid.columns, grid.columns.dropFirst()).map { start, end in
                min(max(Double(end - start) / 9, 2), 48)
            },
            rowHeights: rowHeights,
            gridRowRange: gridOffset..<(gridOffset + rowCount),
            titleRows: titleRows,
            verticalCells: verticalCells
        )
    }

    private static func imageGrid(in image: CGImage) -> ImageGrid? {
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 255, count: width * height)
        guard width >= 40, height >= 40,
              let context = CGContext(
                  data: &pixels,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: width,
                  space: CGColorSpaceCreateDeviceGray(),
                  bitmapInfo: CGImageAlphaInfo.none.rawValue
              )
        else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        let minimumLength = Int(Double(width) * 0.15)
        let candidates = (0..<height).compactMap { y -> (position: Int, start: Int, end: Int)? in
            guard let span = longestDarkRun(in: pixels, width: width, y: y),
                  span.end - span.start >= minimumLength
            else { return nil }
            return (y, span.start, span.end)
        }
        let horizontalLines = clusteredLines(candidates.map(\.position)) { positions in
            positions.max { left, right in
                let leftSpan = candidates.first { $0.position == left }!
                let rightSpan = candidates.first { $0.position == right }!
                return leftSpan.end - leftSpan.start < rightSpan.end - rightSpan.start
            } ?? positions[0]
        }
        guard horizontalLines.count >= 3,
              let widest = candidates.max(by: { $0.end - $0.start < $1.end - $1.start })
        else { return nil }
        let left = widest.start
        let right = widest.end
        let tableWidth = right - left
        guard tableWidth >= minimumLength else { return nil }
        let rows = horizontalLines.filter { y in
            guard let span = candidates.first(where: { $0.position == y }) else { return false }
            return min(span.end, right) - max(span.start, left) >= Int(Double(tableWidth) * 0.15)
        }
        guard rows.count >= 3 else { return nil }

        var verticalCandidates = [left, right]
        for (startY, endY) in zip(rows, rows.dropFirst()) where endY - startY >= 5 {
            for x in left...right {
                let range = (startY + 2)..<(endY - 1)
                let darkCount = range.reduce(into: 0) { count, y in
                    if pixels[y * width + x] < 190 { count += 1 }
                }
                if Double(darkCount) / Double(range.count) >= 0.72 {
                    verticalCandidates.append(x)
                }
            }
        }
        let columns = clusteredLines(verticalCandidates) { positions in
            Int((Double(positions.reduce(0, +)) / Double(positions.count)).rounded())
        }.filter { $0 >= left - 2 && $0 <= right + 2 }
        guard columns.count >= 2 else { return nil }
        return ImageGrid(width: width, height: height, pixels: pixels, rows: rows, columns: columns)
    }

    private static func longestDarkRun(
        in pixels: [UInt8],
        width: Int,
        y: Int
    ) -> (start: Int, end: Int)? {
        var best: (start: Int, end: Int)?
        var start: Int?
        var lastDark = 0
        var gap = 0
        for x in 0..<width {
            if pixels[y * width + x] < 190 {
                start = start ?? x
                lastDark = x
                gap = 0
            } else if start != nil {
                gap += 1
                if gap > 2 {
                    if best == nil || lastDark - start! > best!.end - best!.start {
                        best = (start!, lastDark)
                    }
                    start = nil
                }
            }
        }
        if let start, best == nil || lastDark - start > best!.end - best!.start {
            best = (start, lastDark)
        }
        return best
    }

    private static func clusteredLines(
        _ positions: [Int],
        representative: ([Int]) -> Int
    ) -> [Int] {
        var groups: [[Int]] = []
        for position in positions.sorted() {
            if let index = groups.indices.last, position - groups[index].last! <= 3 {
                groups[index].append(position)
            } else {
                groups.append([position])
            }
        }
        return groups.map(representative).sorted()
    }

    private static func connectedNeighbors(
        of cell: ScreenshotRecognizedTable.Cell,
        grid: ImageGrid
    ) -> [ScreenshotRecognizedTable.Cell] {
        let rowCount = grid.rows.count - 1
        let columnCount = grid.columns.count - 1
        var neighbors: [ScreenshotRecognizedTable.Cell] = []
        if cell.column > 0,
           !grid.hasVerticalLine(
               at: grid.columns[cell.column],
               from: grid.rows[cell.row],
               to: grid.rows[cell.row + 1]
           ) {
            neighbors.append(.init(row: cell.row, column: cell.column - 1))
        }
        if cell.column + 1 < columnCount,
           !grid.hasVerticalLine(
               at: grid.columns[cell.column + 1],
               from: grid.rows[cell.row],
               to: grid.rows[cell.row + 1]
           ) {
            neighbors.append(.init(row: cell.row, column: cell.column + 1))
        }
        if cell.row > 0,
           !grid.hasHorizontalLine(
               at: grid.rows[cell.row],
               from: grid.columns[cell.column],
               to: grid.columns[cell.column + 1]
           ) {
            neighbors.append(.init(row: cell.row - 1, column: cell.column))
        }
        if cell.row + 1 < rowCount,
           !grid.hasHorizontalLine(
               at: grid.rows[cell.row + 1],
               from: grid.columns[cell.column],
               to: grid.columns[cell.column + 1]
           ) {
            neighbors.append(.init(row: cell.row + 1, column: cell.column))
        }
        return neighbors
    }

    private static func interval(containing value: Int, in boundaries: [Int]) -> Int? {
        boundaries.indices.dropLast().first { value >= boundaries[$0] && value <= boundaries[$0 + 1] }
    }

    private static func outsideRow(from row: TableRow, grid: ImageGrid) -> [String] {
        var values = Array(repeating: "", count: grid.columns.count - 1)
        for fragment in row.fragments.sorted(by: { $0.boundingBox.minX < $1.boundingBox.minX }) {
            let x = Int(fragment.boundingBox.midX * CGFloat(grid.width))
            let column = interval(containing: x, in: grid.columns)
                ?? (x < grid.columns[0] ? 0 : values.count - 1)
            values[column] += values[column].isEmpty ? fragment.text : " \(fragment.text)"
        }
        return values
    }

    private static func outsideRowHeight(for row: TableRow, imageHeight: Int) -> Double {
        min(max(Double(row.averageHeight * CGFloat(imageHeight)) * 0.75 + 8, 18), 42)
    }

    private static func orderedFragments(
        from fragments: [ScreenshotRecognizedFragment]
    ) -> [ScreenshotRecognizedFragment] {
        tableRows(from: fragments)
            .sorted { $0.centerY > $1.centerY }
            .flatMap { row in
                row.fragments.sorted { $0.boundingBox.minX < $1.boundingBox.minX }
            }
    }

    private static func text(from fragments: [ScreenshotRecognizedFragment]) -> String {
        tableRows(from: fragments)
            .sorted { $0.centerY > $1.centerY }
            .map { row in
                row.fragments.sorted { $0.boundingBox.minX < $1.boundingBox.minX }
                    .map(\.text).joined(separator: " ")
            }
            .joined(separator: "\n")
    }

    private static func tableRows(from fragments: [ScreenshotRecognizedFragment]) -> [TableRow] {
        var rows: [TableRow] = []
        for fragment in fragments.sorted(by: strictReadingOrder) {
            let bestIndex = rows.indices.min { left, right in
                abs(rows[left].centerY - fragment.boundingBox.midY)
                    < abs(rows[right].centerY - fragment.boundingBox.midY)
            }
            if let bestIndex {
                let row = rows[bestIndex]
                let tolerance = max(row.averageHeight, fragment.boundingBox.height) * 0.65
                if abs(row.centerY - fragment.boundingBox.midY) <= tolerance {
                    rows[bestIndex].fragments.append(fragment)
                    continue
                }
            }
            rows.append(TableRow(fragments: [fragment]))
        }
        return rows
    }

    private static func columnAnchors(in rows: [TableRow]) -> [CGFloat] {
        let fragments = rows.filter { $0.fragments.count > 1 }.flatMap(\.fragments)
        let source = fragments.isEmpty ? rows.flatMap(\.fragments) : fragments
        let widths = source.map(\.boundingBox.width).filter { $0 > 0 }.sorted()
        guard !widths.isEmpty else { return [] }
        let tolerance = max(widths[widths.count / 2] * 0.6, 0.01)
        var anchors: [[CGFloat]] = []
        for position in source.map(\.boundingBox.minX).sorted() {
            if let index = anchors.indices.last,
               position - (anchors[index].reduce(0, +) / CGFloat(anchors[index].count)) <= tolerance {
                anchors[index].append(position)
            } else {
                anchors.append([position])
            }
        }
        return anchors.map { $0.reduce(0, +) / CGFloat($0.count) }
    }

    private static func mergeVerticalLabels(
        in cells: inout [[String]],
        rows: [TableRow]
    ) -> [ScreenshotRecognizedTable.Merge] {
        guard let columnCount = cells.first?.count else { return [] }
        var merges: [ScreenshotRecognizedTable.Merge] = []
        for column in 0..<columnCount {
            var run: [Int] = []
            for row in cells.indices {
                let value = cells[row][column]
                if value.count == 1,
                   !value.unicodeScalars.allSatisfy(CharacterSet.decimalDigits.contains),
                   let previous = run.last,
                   rows[previous].centerY - rows[row].centerY
                   <= max(rows[previous].averageHeight, rows[row].averageHeight) * 2.2 {
                    run.append(row)
                } else {
                    mergeVerticalLabelRun(&cells, column: column, rows: run, merges: &merges)
                    run = value.count == 1 && !value.unicodeScalars.allSatisfy(CharacterSet.decimalDigits.contains)
                        ? [row]
                        : []
                }
            }
            mergeVerticalLabelRun(&cells, column: column, rows: run, merges: &merges)
        }
        return merges
    }

    private static func mergeVerticalLabelRun(
        _ cells: inout [[String]],
        column: Int,
        rows: [Int],
        merges: inout [ScreenshotRecognizedTable.Merge]
    ) {
        guard rows.count >= 3 else { return }
        cells[rows[0]][column] = rows.map { cells[$0][column] }.joined()
        for row in rows.dropFirst() {
            cells[row][column] = ""
        }
        merges.append(ScreenshotRecognizedTable.Merge(
            row: rows[0],
            column: column,
            rowSpan: rows.count,
            columnSpan: 1
        ))
    }

    private static func strictReadingOrder(
        _ left: ScreenshotRecognizedFragment,
        _ right: ScreenshotRecognizedFragment
    ) -> Bool {
        // Pre-sort with a strict total order before row clustering; tolerance-based comparisons can cycle.
        if left.boundingBox.midY != right.boundingBox.midY {
            return left.boundingBox.midY > right.boundingBox.midY
        }
        if left.boundingBox.minX != right.boundingBox.minX {
            return left.boundingBox.minX < right.boundingBox.minX
        }
        if left.boundingBox.maxY != right.boundingBox.maxY {
            return left.boundingBox.maxY > right.boundingBox.maxY
        }
        if left.boundingBox.maxX != right.boundingBox.maxX {
            return left.boundingBox.maxX < right.boundingBox.maxX
        }
        return left.text < right.text
    }

}

enum ScreenshotXLSXExporter {
    enum ExportError: LocalizedError {
        case archiveFailed(String)

        var errorDescription: String? {
            switch self {
            case let .archiveFailed(message):
                AppLocalization.text("无法生成 XLSX：%@", message)
            }
        }
    }

    static func write(
        _ table: ScreenshotRecognizedTable,
        to destination: URL,
        checkCancellation: () throws -> Void = {}
    ) throws {
        let fileManager = FileManager.default
        let temporaryRoot = fileManager.temporaryDirectory
            .appendingPathComponent("zisla-xlsx-\(UUID().uuidString)", isDirectory: true)
        let package = temporaryRoot.appendingPathComponent("package", isDirectory: true)
        let relationships = package.appendingPathComponent("_rels", isDirectory: true)
        let workbook = package.appendingPathComponent("xl", isDirectory: true)
        let workbookRelationships = workbook.appendingPathComponent("_rels", isDirectory: true)
        let worksheets = workbook.appendingPathComponent("worksheets", isDirectory: true)
        let archive = temporaryRoot.appendingPathComponent("output.xlsx")
        defer { try? fileManager.removeItem(at: temporaryRoot) }

        try fileManager.createDirectory(at: relationships, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: workbookRelationships, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: worksheets, withIntermediateDirectories: true)
        try write(contentTypesXML, to: package.appendingPathComponent("[Content_Types].xml"))
        try write(rootRelationshipsXML, to: relationships.appendingPathComponent(".rels"))
        try write(workbookXML, to: workbook.appendingPathComponent("workbook.xml"))
        try write(workbookRelationshipsXML, to: workbookRelationships.appendingPathComponent("workbook.xml.rels"))
        try write(stylesXML, to: workbook.appendingPathComponent("styles.xml"))
        try write(worksheetXML(for: table), to: worksheets.appendingPathComponent("sheet1.xml"))

        let output = try AIAgentProcessRunner.runSynchronously(
            executableURL: URL(fileURLWithPath: "/usr/bin/zip"),
            arguments: ["-q", "-r", archive.path, "[Content_Types].xml", "_rels", "xl"],
            workingDirectoryURL: package,
            timeout: 5 * 60,
            maximumOutputBytes: 1,
            maximumErrorBytes: 256 * 1_024
        )
        if output.didTimeout {
            throw ExportError.archiveFailed(AppLocalization.text("压缩操作超时"))
        }
        guard output.status == 0 else {
            throw ExportError.archiveFailed(output.standardError)
        }
        try checkCancellation()
        try Data(contentsOf: archive).write(to: destination, options: .atomic)
    }

    static func worksheetXML(for table: ScreenshotRecognizedTable) -> String {
        let columnCount = max(table.rows.map(\.count).max() ?? 0, 1)
        let rowCount = max(table.rows.count, 1)
        let columns = (0..<columnCount).map { column in
            let width = table.columnWidths.indices.contains(column)
                ? table.columnWidths[column]
                : min(max(Double(table.rows.compactMap {
                    $0.indices.contains(column) ? $0[column].count : nil
                }.max() ?? 0) + 2, 10), 48)
            return "<col min=\"\(column + 1)\" max=\"\(column + 1)\" width=\"\(width)\" customWidth=\"1\"/>"
        }.joined()
        let sheetRows = table.rows.enumerated().map { rowIndex, row in
            let cells = (0..<columnCount).map { column in
                cellXML(
                    row: rowIndex,
                    column: column,
                    value: row.indices.contains(column) ? row[column] : "",
                    table: table
                )
            }.joined()
            let height = table.rowHeights.indices.contains(rowIndex) ? table.rowHeights[rowIndex] : 24
            return "<row r=\"\(rowIndex + 1)\" ht=\"\(height)\" customHeight=\"1\">\(cells)</row>"
        }.joined()
        let mergeReferences = Array(Set(table.merges.compactMap { mergeReference($0, table: table) })).sorted()
        let mergeXML = mergeReferences.isEmpty
            ? ""
            : "<mergeCells count=\"\(mergeReferences.count)\">"
            + mergeReferences.map { "<mergeCell ref=\"\($0)\"/>" }.joined()
            + "</mergeCells>"
        let dimension = "A1:\(cellReference(row: rowCount - 1, column: columnCount - 1))"
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          <dimension ref="\(dimension)"/>
          <sheetViews><sheetView showGridLines="0" workbookViewId="0"/></sheetViews>
          <sheetFormatPr defaultRowHeight="24"/>
          <cols>\(columns)</cols>
          <sheetData>\(sheetRows)</sheetData>
          \(mergeXML)
        </worksheet>
        """
    }

    private static func cellXML(
        row: Int,
        column: Int,
        value: String,
        table: ScreenshotRecognizedTable
    ) -> String {
        let reference = cellReference(row: row, column: column)
        let style: Int
        if table.titleRows.contains(row) {
            style = 4
        } else if table.verticalCells.contains(.init(row: row, column: column)) {
            style = 3
        } else if table.gridRowRange?.contains(row) ?? true {
            style = shouldCenter(value) ? 2 : 1
        } else {
            style = 0
        }
        guard !value.isEmpty else { return "<c r=\"\(reference)\" s=\"\(style)\"/>" }
        if isNumber(value) {
            return "<c r=\"\(reference)\" s=\"\(style)\"><v>\(value)</v></c>"
        }
        return "<c r=\"\(reference)\" s=\"\(style)\" t=\"inlineStr\"><is><t xml:space=\"preserve\">\(escapedXML(value))</t></is></c>"
    }

    private static func shouldCenter(_ value: String) -> Bool {
        value.isEmpty
            || isNumber(value)
            || (value.count <= 10 && value.rangeOfCharacter(from: CharacterSet(charactersIn: "，、,。；;")) == nil)
    }

    private static func isNumber(_ value: String) -> Bool {
        guard value.unicodeScalars.contains(where: CharacterSet.decimalDigits.contains),
              value.unicodeScalars.allSatisfy(CharacterSet(charactersIn: "+-.0123456789").contains),
              Double(value) != nil
        else { return false }
        return !(value.count > 1 && value.first == "0" && !value.hasPrefix("0."))
    }

    private static func mergeReference(
        _ merge: ScreenshotRecognizedTable.Merge,
        table: ScreenshotRecognizedTable
    ) -> String? {
        guard merge.row >= 0,
              merge.column >= 0,
              merge.rowSpan > 0,
              merge.columnSpan > 0,
              merge.row + merge.rowSpan <= table.rows.count,
              merge.column + merge.columnSpan <= (table.rows.map(\.count).max() ?? 0),
              merge.rowSpan > 1 || merge.columnSpan > 1
        else { return nil }
        return "\(cellReference(row: merge.row, column: merge.column)):"
            + cellReference(
                row: merge.row + merge.rowSpan - 1,
                column: merge.column + merge.columnSpan - 1
            )
    }

    private static func cellReference(row: Int, column: Int) -> String {
        var value = column + 1
        var name = ""
        while value > 0 {
            value -= 1
            name = String(UnicodeScalar(65 + value % 26)!) + name
            value /= 26
        }
        return "\(name)\(row + 1)"
    }

    private static func escapedXML(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func write(_ value: String, to url: URL) throws {
        try Data(value.utf8).write(to: url, options: .atomic)
    }

    private static let contentTypesXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
      <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
      <Default Extension="xml" ContentType="application/xml"/>
      <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
      <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
      <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
    </Types>
    """

    private static let rootRelationshipsXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
      <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
    </Relationships>
    """

    private static var workbookXML: String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
          <sheets><sheet name="\(xmlAttributeEscaped(AppLocalization.text("识别表格")))" sheetId="1" r:id="rId1"/></sheets>
        </workbook>
        """
    }

    private static func xmlAttributeEscaped(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static let workbookRelationshipsXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
      <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
      <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
    </Relationships>
    """

    private static let stylesXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
      <fonts count="2"><font><sz val="11"/><name val="PingFang SC"/></font><font><b/><sz val="18"/><name val="PingFang SC"/></font></fonts>
      <fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>
      <borders count="2"><border/><border><left style="thin"/><right style="thin"/><top style="thin"/><bottom style="thin"/><diagonal/></border></borders>
      <cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
      <cellXfs count="5"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/><xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="center" wrapText="1"/></xf><xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf><xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" textRotation="255" wrapText="1"/></xf><xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf></cellXfs>
      <cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>
    </styleSheet>
    """
}
