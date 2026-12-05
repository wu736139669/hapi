import Foundation
import HapiClient
import Testing

/// App icon badge preference persistence (web `useAppBadgePreference` twin).
@MainActor
@Suite("App badge prefs")
struct AppBadgePrefsTests {

    private func makeDefaults() throws -> (UserDefaults, String) {
        let suiteName = "AppBadgePrefsTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        return (defaults, suiteName)
    }

    @Test func defaultsToEnabled() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        #expect(AppBadgePrefs(defaults: defaults).enabled)
    }

    @Test func roundTripsThroughUserDefaults() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        AppBadgePrefs(defaults: defaults).setEnabled(false)
        #expect(AppBadgePrefs(defaults: defaults).enabled == false)

        AppBadgePrefs(defaults: defaults).setEnabled(true)
        #expect(AppBadgePrefs(defaults: defaults).enabled)
    }

    @Test func corruptStoredValueFallsBackToEnabled() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set("no", forKey: AppBadgePrefs.enabledKey)
        #expect(AppBadgePrefs(defaults: defaults).enabled)
    }
}
