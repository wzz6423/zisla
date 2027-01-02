import Foundation
import Testing
@testable import ZislaKit

struct MarkdownVaultPreviewHTMLTests {
    private let tinyPNG = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=")!

    @Test
    func rendersStrictCSPHeadingsAlignedTablesCalloutsMathFootnotesAndHighlights() {
        let body = """
        # Intro
        ## Details

        | Left | Center | Right |
        | :--- | :---: | ---: |
        | a \\| b | ==hi== | $x^2$ |

        > [!WARNING] Heads up
        > Body line with footnote[^1]

        $$
        E = mc^2
        $$

        [^1]: Footnote text
        """
        let rendered = MarkdownVaultPreviewHTML.render(body: body, isDark: false)
        #expect(rendered.html.contains("default-src 'none'"))
        #expect(rendered.html.contains("color-scheme: light"))
        #expect(rendered.html.contains("id=\"folio-h-0\""))
        #expect(rendered.html.contains("id=\"folio-h-1\""))
        #expect(rendered.html.contains("<div class=\"folio-table-wrap\">"))
        #expect(rendered.html.contains("text-align:center"))
        #expect(rendered.html.contains("text-align:right"))
        #expect(rendered.html.contains("a | b"))
        #expect(rendered.html.contains("<mark>hi</mark>"))
        #expect(rendered.html.contains("class=\"folio-math\">x^2</span>"))
        #expect(rendered.html.contains("class=\"folio-callout folio-callout-warning\""))
        #expect(rendered.html.contains("Heads up"))
        #expect(rendered.html.contains("class=\"folio-math-block\">E = mc^2</div>"))
        #expect(rendered.html.contains("id=\"folio-fn-1\""))
        #expect(rendered.html.contains("href=\"#folio-fn-1\""))
    }

    @Test
    func rendersInteractiveTaskToggleLinksWithLineOffsetAndCodeCopyBlocksSafely() {
        let body = """
        - [ ] First task
        - [x] Done task

        ```swift
        // comment
        let tag = "<script>alert(1)</script>"
        ```
        """
        let rendered = MarkdownVaultPreviewHTML.render(
            body: body,
            bodyLineOffset: 4,
            isDark: true,
            copyLabel: "Copy code"
        )
        #expect(rendered.html.contains("href=\"folio-task://toggle/4\""))
        #expect(rendered.html.contains("href=\"folio-task://toggle/5\""))
        #expect(rendered.html.contains("folio-task is-checked"))
        #expect(rendered.html.contains("href=\"folio-copy://code/0\""))
        #expect(rendered.html.contains("Copy code"))
        #expect(rendered.html.contains("tok-k"))
        #expect(rendered.html.contains("tok-c"))
        #expect(rendered.html.contains("&lt;script&gt;alert(1)&lt;/script&gt;"))
        #expect(!rendered.html.contains("<script>alert(1)</script>"))
        #expect(rendered.codeBlocks == ["// comment\nlet tag = \"<script>alert(1)</script>\""])
    }

    @Test
    func inlinesContainedVaultImagesAndRejectsTraversalAndSymlinkEscapes() throws {
        let vault = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-preview-vault-\(UUID().uuidString)", isDirectory: true)
        let outside = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-preview-outside-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: vault.appendingPathComponent("notes"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: vault.appendingPathComponent("assets"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: vault)
            try? FileManager.default.removeItem(at: outside)
        }

        let safeImage = vault.appendingPathComponent("assets/ok.png")
        let outsideImage = outside.appendingPathComponent("secret.png")
        try tinyPNG.write(to: safeImage)
        try tinyPNG.write(to: outsideImage)

        let escapingLink = vault.appendingPathComponent("assets/escape.png")
        try FileManager.default.createSymbolicLink(at: escapingLink, withDestinationURL: outsideImage)

        let body = """
        ![Safe](../assets/ok.png)
        ![[assets/ok.png|Embedded]]
        ![Traversal](../../\(outside.lastPathComponent)/secret.png)
        ![Symlink](../assets/escape.png)
        ![Absolute](\(outsideImage.path))
        """
        let rendered = MarkdownVaultPreviewHTML.render(
            body: body,
            vaultRootURL: vault,
            noteRelativePath: "notes/test.md"
        )
        let dataURLOccurrences = rendered.html.components(separatedBy: "src=\"data:image/png;base64,").count - 1
        #expect(dataURLOccurrences == 2)
        #expect(!rendered.html.contains(outsideImage.path))
        #expect(!rendered.html.contains("escape.png"))
        #expect(rendered.html.contains("folio-img-missing"))
    }

    @Test
    func rendersWikilinksAutolinksWithoutNestedAnchorsAndEscapesUnsafeSchemes() {
        let body = """
        See [[Architecture|Arch Guide]] and [[Roadmap#Q2]]
        Bare https://example.com/docs.
        Wrapped [https://example.com/one](https://example.com/one)
        Bad [click](javascript:alert(1)) and <img src=x onerror=alert(1)>
        """
        let rendered = MarkdownVaultPreviewHTML.render(body: body)
        #expect(rendered.html.contains("href=\"folio-wiki://open/Architecture\">Arch Guide</a>"))
        #expect(rendered.html.contains("href=\"folio-wiki://open/Roadmap\">Roadmap#Q2</a>"))
        #expect(rendered.html.contains("<a href=\"https://example.com/docs\">https://example.com/docs</a>."))
        #expect(rendered.html.contains("<a href=\"https://example.com/one\">https://example.com/one</a>"))
        #expect(!rendered.html.contains("<a href=\"https://example.com/one\"><a "))
        #expect(!rendered.html.contains("javascript:alert"))
        #expect(!rendered.html.contains("<img src=x"))
        #expect(rendered.html.contains("&lt;img src=x onerror=alert(1)&gt;"))
    }
}
