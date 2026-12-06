import Foundation
import Testing

@testable import Hana

@Suite("Device bookmark store")
struct HanaDeviceBookmarkStoreTests {
    @Test("persists device-only bookmarks and removes duplicates")
    func addLoadAndDelete() throws {
        let suiteName = "HanaDeviceBookmarkStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let url = try #require(URL(string: "https://example.com/watch/abc"))
        HanaDeviceBookmarkStore.add(title: " Example ", url: url, defaults: defaults)
        HanaDeviceBookmarkStore.add(title: "Duplicate", url: url, defaults: defaults)

        let loaded = HanaDeviceBookmarkStore.load(defaults: defaults)
        #expect(loaded.count == 1)
        #expect(loaded.first?.title == "Example")
        #expect(loaded.first?.url == url)

        if let bookmark = loaded.first {
            HanaDeviceBookmarkStore.delete(bookmark, defaults: defaults)
        }
        #expect(HanaDeviceBookmarkStore.load(defaults: defaults).isEmpty)
    }
}
