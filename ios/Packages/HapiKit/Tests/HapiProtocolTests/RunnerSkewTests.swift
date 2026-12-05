import Foundation
import HapiProtocol
import Testing

@Suite("Runner skew")
struct RunnerSkewTests {

    private func metadata(
        capabilities: [String]? = nil,
        startedCliMtimeMs: Double? = nil,
        installedCliMtimeMs: Double? = nil,
        supervisedRestart: Bool? = nil
    ) -> MachineMetadata {
        MachineMetadata(
            host: "mac-mini",
            platform: "darwin",
            happyCliVersion: "0.36.5",
            capabilities: capabilities,
            startedCliMtimeMs: startedCliMtimeMs,
            installedCliMtimeMs: installedCliMtimeMs,
            supervisedRestart: supervisedRestart
        )
    }

    private func machine(_ metadata: MachineMetadata?) -> Machine {
        Machine(
            id: "m1",
            namespace: "default",
            seq: 1,
            createdAt: 0,
            updatedAt: 0,
            active: true,
            activeAt: 0,
            metadata: metadata,
            metadataVersion: 1,
            runnerStateVersion: 1
        )
    }

    @Test func missingOrEmptyCapabilitiesAreSkewed() {
        #expect(RunnerSkew.isCapabilitySkewed(nil))
        #expect(RunnerSkew.isCapabilitySkewed([]))
    }

    @Test func currentRequiredCapabilitiesAreNotSkewed() {
        #expect(!RunnerSkew.isCapabilitySkewed(["agent-availability", "cursor-chat-store-status"]))
        #expect(!RunnerSkew.isCapabilitySkewed(["agent-availability", "cursor-chat-store-status", "agent-quotas"]))
        #expect(RunnerSkew.isCapabilitySkewed(["agent-availability"]))
    }

    @Test func binaryUpdatedOnlyWhenBothMtimesDiffer() {
        #expect(RunnerSkew.cliBinaryUpdatedOnDisk(metadata(startedCliMtimeMs: 100, installedCliMtimeMs: 200)))
        #expect(!RunnerSkew.cliBinaryUpdatedOnDisk(metadata(startedCliMtimeMs: 200, installedCliMtimeMs: 200)))
        #expect(!RunnerSkew.cliBinaryUpdatedOnDisk(metadata(startedCliMtimeMs: 100)))
        #expect(!RunnerSkew.cliBinaryUpdatedOnDisk(nil))
    }

    @Test func restartNeedsANewerBinaryAndASupervisor() {
        let restarted = machine(metadata(
            startedCliMtimeMs: 100,
            installedCliMtimeMs: 200,
            supervisedRestart: true
        ))
        #expect(RunnerSkew.canRestartRunner(restarted))

        let sameBinary = machine(metadata(
            startedCliMtimeMs: 200,
            installedCliMtimeMs: 200,
            supervisedRestart: true
        ))
        #expect(!RunnerSkew.canRestartRunner(sameBinary))

        let unsupervised = machine(metadata(
            startedCliMtimeMs: 100,
            installedCliMtimeMs: 200,
            supervisedRestart: false
        ))
        #expect(!RunnerSkew.canRestartRunner(unsupervised))
    }
}
