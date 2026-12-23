import Testing

@testable import ParcFermeKit

struct AppIdentityTests {
    @Test func readsBothValues() throws {
        let identity = try #require(
            AppIdentity(infoDictionary: ["CFBundleDisplayName": "Example", "AppGroupID": "group.example"]))
        #expect(identity.displayName == "Example")
        #expect(identity.appGroupID == "group.example")
    }

    @Test(arguments: [
        [:],
        ["CFBundleDisplayName": "Example"],
        ["AppGroupID": "group.example"],
        ["CFBundleDisplayName": "", "AppGroupID": "group.example"],
        ["CFBundleDisplayName": "Example", "AppGroupID": "$(APP_GROUP_ID)"],
    ])
    func rejectsMissingOrUnexpandedValues(info: [String: String]) {
        #expect(AppIdentity(infoDictionary: info) == nil)
    }
}
