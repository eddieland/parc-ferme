import Testing

@testable import ParcFermeKit

struct AppIdentityTests {
    @Test func readsEveryValue() throws {
        let identity = try #require(AppIdentity(infoDictionary: Self.complete))
        #expect(identity.displayName == "Example App")
        #expect(identity.version == "1.2.3")
        #expect(identity.appGroupID == "group.example")
    }

    @Test(arguments: ["CFBundleDisplayName", "CFBundleShortVersionString", "AppGroupID"])
    func rejectsMissingOrUnexpandedValues(key: String) {
        for value in [nil, "", "$(SOME_SETTING)"] {
            var info = Self.complete
            info[key] = value
            #expect(AppIdentity(infoDictionary: info) == nil)
        }
    }

    @Test(arguments: [("Example App", "ExampleApp/1.2.3"), ("Été 2/3", "t23/1.2.3"), ("例", "App/1.2.3")])
    func userAgentIsAPlainNameAndVersion(name: String, expected: String) {
        var info = Self.complete
        info["CFBundleDisplayName"] = name
        #expect(AppIdentity(infoDictionary: info)?.userAgent == expected)
    }

    private static let complete = [
        "CFBundleDisplayName": "Example App", "CFBundleShortVersionString": "1.2.3", "AppGroupID": "group.example",
    ]
}
