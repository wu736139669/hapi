import Foundation
import HapiProtocol
import Testing

@Suite("External refs")
struct ExternalRefTests {
    private func summary(metadata: String) throws -> SessionSummary {
        let row = """
            {"id":"s1","active":true,"thinking":false,"activeAt":0,"updatedAt":0,"metadata":\(metadata),\
            "metadataVersion":1,"agentStateVersion":1,"todosUpdatedAt":0,"pendingRequestsCount":0,\
            "pendingRequestKinds":[],"pendingRequests":[],"backgroundTaskCount":0,\
            "futureScheduledMessageCount":0}
            """
        return try JSONDecoder().decode(SessionSummary.self, from: Data(row.utf8))
    }

    @Test func summaryMetadataDecodesPrimaryPullRequestAndUnknownKinds() throws {
        let decoded = try summary(metadata: """
            {"path":"/work/hapi","host":"mac","externalRefs":[\
            {"kind":"github_pr","repo":"tiann/hapi","number":1163,\
            "url":"https://github.com/tiann/hapi/pull/1163","role":"primary","source":"user",\
            "openState":"open","checks":"pass","merge":"clean","statusCheckedAt":1},\
            {"kind":"linear_issue","id":"abc"}]}
            """)
        let refs = decoded.metadata?.externalRefs
        #expect(refs?.count == 2)
        #expect(refs?[0].repo == "tiann/hapi")
        #expect(refs?[0].number == 1163)
        #expect(refs?[0].checks == "pass")
        #expect(refs?[1].kind == "linear_issue")
        #expect(decoded.metadata?.primaryGithubPullRequest?.number == 1163)
    }

    @Test func summaryWithoutRefsDecodes() throws {
        let decoded = try summary(metadata: #"{"path":"/work/hapi","host":"mac"}"#)
        #expect(decoded.metadata?.externalRefs == nil)
        #expect(decoded.metadata?.primaryGithubPullRequest == nil)
    }

    @Test func nonPrimaryPullRequestIsNotTheRowChip() throws {
        let decoded = try summary(metadata: """
            {"path":"/work/hapi","host":"mac","externalRefs":[\
            {"kind":"github_pr","repo":"tiann/hapi","number":1,\
            "url":"https://github.com/tiann/hapi/pull/1","role":"secondary"}]}
            """)
        #expect(decoded.metadata?.primaryGithubPullRequest == nil)
    }
}
