import Foundation
import Testing
@testable import ZislaKit

struct MarkdownVaultEditorLogicTests {
    @Test
    func togglesHeadingsInlineWrappersListsAndSpecialTemplates() {
        let h1 = MarkdownVaultEditorLogic.apply(.heading1, to: "Hello", selection: NSRange(location: 0, length: 5))
        #expect(h1.text == "# Hello")
        let h2 = MarkdownVaultEditorLogic.apply(.heading2, to: h1.text, selection: NSRange(location: 0, length: 0))
        #expect(h2.text == "## Hello")
        let toggledOff = MarkdownVaultEditorLogic.apply(.heading2, to: h2.text, selection: NSRange(location: 0, length: 0))
        #expect(toggledOff.text == "Hello")

        let bold = MarkdownVaultEditorLogic.apply(.bold, to: "word", selection: NSRange(location: 0, length: 4))
        #expect(bold.text == "**word**")
        let unbold = MarkdownVaultEditorLogic.apply(.bold, to: bold.text, selection: bold.selectionRange)
        #expect(unbold.text == "word")

        let wiki = MarkdownVaultEditorLogic.apply(.wikilink, to: "Page", selection: NSRange(location: 0, length: 4))
        #expect(wiki.text == "[[Page]]")

        let urlLink = MarkdownVaultEditorLogic.apply(.link, to: "https://example.com", selection: NSRange(location: 0, length: 19))
        #expect(urlLink.text == "[](https://example.com)")

        let tasks = MarkdownVaultEditorLogic.apply(.taskList, to: "One\nTwo", selection: NSRange(location: 0, length: 7))
        #expect(tasks.text == "- [ ] One\n- [ ] Two")

        let numbered = MarkdownVaultEditorLogic.apply(.numberedList, to: "One\nTwo", selection: NSRange(location: 0, length: 7))
        #expect(numbered.text == "1. One\n2. Two")

        let table = MarkdownVaultEditorLogic.apply(.table, to: "", selection: NSRange(location: 0, length: 0))
        #expect(table.text.contains("| Column 1 | Column 2 | Column 3 |"))

        let fm = MarkdownVaultEditorLogic.apply(
            .frontmatter,
            to: "Body",
            selection: NSRange(location: 0, length: 0),
            now: Date(timeIntervalSince1970: 1_767_052_800)
        )
        #expect(fm.text.hasPrefix("---\n"))
        let fmAgain = MarkdownVaultEditorLogic.apply(.frontmatter, to: fm.text, selection: NSRange(location: 0, length: 0))
        #expect(fmAgain.text == fm.text)
    }

    @Test
    func continuesAndExitsListsTasksAndQuotesOnSmartEnter() {
        let taskNext = MarkdownVaultEditorLogic.smartEnter(in: "- [x] Done", selection: NSRange(location: 10, length: 0))
        #expect(taskNext?.text == "- [x] Done\n- [ ] ")

        let taskExit = MarkdownVaultEditorLogic.smartEnter(in: "  - [ ] ", selection: NSRange(location: 8, length: 0))
        #expect(taskExit?.text == "  ")

        let orderedNext = MarkdownVaultEditorLogic.smartEnter(in: "2. Second", selection: NSRange(location: 9, length: 0))
        #expect(orderedNext?.text == "2. Second\n3. ")

        let bulletNext = MarkdownVaultEditorLogic.smartEnter(in: "- Item", selection: NSRange(location: 6, length: 0))
        #expect(bulletNext?.text == "- Item\n- ")

        let bulletExit = MarkdownVaultEditorLogic.smartEnter(in: "- ", selection: NSRange(location: 2, length: 0))
        #expect(bulletExit?.text == "")

        let quoteNext = MarkdownVaultEditorLogic.smartEnter(in: "> [!NOTE]", selection: NSRange(location: 9, length: 0))
        #expect(quoteNext?.text == "> [!NOTE]\n> ")

        let inFence = "```\n- item"
        #expect(MarkdownVaultEditorLogic.smartEnter(in: inFence, selection: NSRange(location: (inFence as NSString).length, length: 0)) == nil)
        #expect(MarkdownVaultEditorLogic.smartEnter(in: "- item", selection: NSRange(location: 0, length: 2)) == nil)

        #expect(MarkdownVaultEditorLogic.lineStartLocation(forLine: 0, in: "a\nb\nc") == 0)
        #expect(MarkdownVaultEditorLogic.lineStartLocation(forLine: 2, in: "a\nb\nc") == 4)
        #expect(MarkdownVaultEditorLogic.lineStartLocation(forLine: 5, in: "a\nb") == nil)
    }
}
