import Foundation
import Testing
@testable import SATHomeiOS

struct SATHomeiOSTests {
    @Test func discoveryReferenceVector() throws {
        let data = Data([0x01, 0x05, 0x04, 0xEA, 0x04, 0, 0, 0x02, 0, 0, 1, 0, 0])
        let discovery = try #require(SATDiscoveryData(serviceData: data))
        #expect(discovery.productID == 0x0405)
        #expect(discovery.serialNumber == 1258)
        #expect(discovery.protocolVersion == 1)
        #expect(discovery.isOpenForAdding)
        #expect(SATDiscoveryData(serviceData: data + Data([99])) == discovery)
        #expect(SATDiscoveryData(serviceData: data.prefix(12)) == nil)
        #expect(SATDiscoveryData(serviceData: Data([2]) + data.dropFirst()) == nil)
    }

    @Test func invalidDeviceIdentityCannotBeAdded() throws {
        var bytes: [UInt8] = [1, 5, 4, 0xEA, 4, 0, 0, 3, 0, 0, 1, 0, 0]
        #expect(try #require(SATDiscoveryData(serviceData: Data(bytes))).isValid == false)
        bytes[7] = 2
        bytes[3] = 0
        bytes[4] = 0
        #expect(try #require(SATDiscoveryData(serviceData: Data(bytes))).isOpenForAdding == false)
    }

    @Test func messageInputPreservesBinaryAndCountsUTF8() {
        #expect(MessageFormat.hex.decode("00 80 FF\n41") == Data([0, 128, 255, 65]))
        #expect(MessageFormat.hex.decode("4") == nil)
        #expect(MessageFormat.hex.decode("GG") == nil)
        #expect(MessageFormat.hex.decode("+1") == nil)
        #expect(MessageFormat.text.decode("Привіт")?.count == 12)
    }

    @Test func onboardingStubKeepsOneDeviceAndEncodesHome() throws {
        let service = ScenarioOnboardingService()
        #expect(service.loadPassport().role == .owner)
        let home = service.createHome(named: "Мій дім")
        let device = SavedSATDevice(serialNumber: 1258, productID: 0x0405, peripheralID: UUID())
        let added = service.addDevice(device, to: home)
        let repeated = service.addDevice(device, to: added)
        #expect(repeated.id == home.id)
        #expect(repeated.devices.count == 1)
        let decoded = try JSONDecoder().decode(SATHome.self, from: JSONEncoder().encode(repeated))
        #expect(decoded.devices.first?.serialNumber == 1258)
        #expect(decoded.name == "Мій дім")
    }

    /// A home saved before iteration 30 has no device name; it must open without losses.
    @Test func homeWithoutDeviceNameDecodes() throws {
        let json = """
        {"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Мій дім","devices":[
        {"serialNumber":1258,"productID":1029,"peripheralID":"7F9619FF-8B86-D011-B42D-00C04FC964FF"}]}
        """
        let home = try JSONDecoder().decode(SATHome.self, from: Data(json.utf8))
        #expect(home.devices.count == 1)
        #expect(home.devices.first?.serialNumber == 1258)
        #expect(home.devices.first?.name == nil)
    }
}
