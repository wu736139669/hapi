import XCTest
@testable import Hapi
@testable import HapiProtocol

final class ConversationOutlineTests: XCTestCase {
    private func user(
        _ id: String,
        text: String,
        invokedAt: Int? = 1,
        status: String? = nil
    ) -> VisibleChatBlock {
        .block(.userText(UserTextBlock(
            id: id,
            localId: nil,
            createdAt: 1,
            invokedAt: invokedAt,
            text: text,
            attachments: nil,
            status: status,
            originalText: nil,
            meta: nil
        )))
    }

    private func agent(_ id: String, text: String) -> VisibleChatBlock {
        .block(.agentText(AgentTextBlock(
            id: id,
            localId: nil,
            createdAt: 2,
            invokedAt: nil,
            durationMs: nil,
            usage: nil,
            model: nil,
            text: text,
            meta: nil
        )))
    }

    func testListsUserPromptsOnlyAndSkipsLocalEchoes() {
        let items = ConversationOutlineBuilder.items(from: [
            user("a", text: "First prompt"),
            agent("b", text: "Assistant answer"),
            user("c", text: "Uninvoked echo", invokedAt: nil),
            user("d", text: "Failed send", invokedAt: nil, status: "failed"),
            user("e", text: "Second prompt")
        ])
        XCTAssertEqual(items.map(\.id), ["a", "d", "e"])
        XCTAssertEqual(items.map(\.label), ["First prompt", "Failed send", "Second prompt"])
    }

    func testCollapsesWhitespaceAndTruncatesTheLabel() {
        XCTAssertEqual(
            ConversationOutlineBuilder.truncateLabel("  one\n\n two\tthree  "),
            "one two three"
        )
        let long = String(repeating: "a", count: 120)
        let label = ConversationOutlineBuilder.truncateLabel(long)
        XCTAssertEqual(label.count, ConversationOutlineBuilder.maxLabelLength)
        XCTAssertTrue(label.hasSuffix("..."))
        XCTAssertEqual(ConversationOutlineBuilder.truncateLabel("   \n  "), "")
    }

    func testEmptyTextGetsAPlaceholderLabel() {
        let items = ConversationOutlineBuilder.items(from: [user("a", text: "  ")])
        XCTAssertEqual(items.count, 1)
        XCTAssertFalse(items[0].label.trimmingCharacters(in: .whitespaces).isEmpty)
    }
}
