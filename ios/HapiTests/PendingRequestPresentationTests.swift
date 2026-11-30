import XCTest
@testable import Hapi
import HapiProtocol

final class PendingRequestPresentationTests: XCTestCase {
    private func request(
        _ tool: String,
        _ arguments: JSONValue?,
        kind: PendingRequestKind = .input,
        id: String = "req-1"
    ) -> ChatPendingRequest {
        ChatPendingRequest(
            id: id,
            tool: tool,
            toolCallId: "call-1",
            arguments: arguments,
            createdAt: 1,
            kind: kind
        )
    }

    func testAsyncQuestionRequiresNonBlockingRequestUserInput() {
        let async = request("request_user_input", .object([
            "isBlocking": .bool(false),
            "questions": .array([
                .object(["id": .string("q1"), "question": .string("Pick a branch")])
            ])
        ]))
        XCTAssertTrue(async.isAsyncQuestion)
        XCTAssertEqual(async.detailText, "Pick a branch")

        let blocking = request("request_user_input", .object(["isBlocking": .bool(true)]))
        XCTAssertFalse(blocking.isAsyncQuestion)

        let ask = request("AskUserQuestion", .object(["isBlocking": .bool(false)]))
        XCTAssertFalse(ask.isAsyncQuestion)
    }

    func testPermissionDetailFallsBackFromCommandToTool() {
        XCTAssertEqual(
            request("Bash", .object(["command": .string("rm -rf build")]), kind: .permission).detailText,
            "rm -rf build"
        )
        XCTAssertEqual(
            request("Read", .object(["file_path": .string("/tmp/a.txt")]), kind: .permission).detailText,
            "/tmp/a.txt"
        )
        XCTAssertEqual(request("Bash", nil, kind: .permission).detailText, "Bash")
    }

    func testFirstFocusTargetPrefersAnAsyncQuestion() {
        let permission = request("Bash", nil, kind: .permission, id: "approval")
        let async = request("request_user_input", .object([
            "isBlocking": .bool(false)
        ]), id: "question")
        XCTAssertEqual([permission, async].firstFocusTarget, async)
        XCTAssertEqual([permission].firstFocusTarget, permission)
        XCTAssertNil([ChatPendingRequest]().firstFocusTarget)
    }

    func testSyntheticToolUsesTheRequestKeyAsTheReplyTarget() {
        let tool = pendingRequestTool(request("request_user_input", .object([
            "isBlocking": .bool(false)
        ])))
        XCTAssertEqual(tool.id, "req-1")
        XCTAssertEqual(tool.permission?.id, "req-1")
        XCTAssertEqual(tool.state, .pending)
    }
}
