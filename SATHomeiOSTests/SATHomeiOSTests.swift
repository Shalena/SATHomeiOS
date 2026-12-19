import Foundation
import Testing
@testable import SATHomeiOS

struct SATHomeiOSTests {
    @Test func discoveryReferenceVector() throws {
        let data = Data([0x01, 0x05, 0x04, 0xEA, 0x04, 0, 0, 0x02, 0, 0, 1, 0, 0])
        let discovery = try #require(SATDiscoveryData(data: data))
        #expect(discovery.productID == 0x0405)
        #expect(discovery.serialNumber == 1258)
        #expect(discovery.protocolVersion == 1)
        #expect(discovery.isOpenForAdding)
        #expect(SATDiscoveryData(data: data + Data([99])) == discovery)
        #expect(SATDiscoveryData(data: data.prefix(12)) == nil)
        #expect(SATDiscoveryData(data: Data([2]) + data.dropFirst()) == nil)
    }

    @Test func invalidDeviceIdentityCannotBeAdded() throws {
        var bytes: [UInt8] = [1, 5, 4, 0xEA, 4, 0, 0, 3, 0, 0, 1, 0, 0]
        #expect(try #require(SATDiscoveryData(data: Data(bytes))).isValid == false)
        bytes[7] = 2
        bytes[3] = 0
        bytes[4] = 0
        #expect(try #require(SATDiscoveryData(data: Data(bytes))).isOpenForAdding == false)
    }

    @Test func embeddedSingleAndMultipleFragmentVectors() throws {
        var single = SATMessageAssembly()
        #expect(try single.accept(Data([3, 0x80, 0x41, 0x42, 0x43])) == Data("ABC".utf8))
        var multi = SATMessageAssembly()
        #expect(try multi.accept(Data([5, 0x80, 0x41, 0x42])) == nil)
        #expect(try multi.accept(Data([2, 0, 0x43, 0x44, 0x45])) == Data("ABCDE".utf8))
    }

    @Test(arguments: [1, 18, 19, 36, 255, 1024])
    func binaryRoundTripAtDefaultMTU(length: Int) throws {
        let data = Data((0..<length).map { UInt8(truncatingIfNeeded: $0) })
        var assembly = SATMessageAssembly()
        var offset = 0
        var output: Data?
        while offset < data.count {
            let end = min(offset + 18, data.count)
            let fragment = SATMessageAssembly.fragment(message: data, offset: offset, end: end)
            #expect(fragment.count <= 20)
            output = try assembly.accept(fragment)
            offset = end
        }
        #expect(output == data)
    }

    @Test func badOffsetResetsAssembly() throws {
        var assembly = SATMessageAssembly()
        _ = try assembly.accept(Data([5, 0x80, 0x41, 0x42]))
        #expect(throws: SATMessageAssembly.FragmentError.self) {
            try assembly.accept(Data([3, 0, 0x44, 0x45]))
        }
        #expect(throws: SATMessageAssembly.FragmentError.self) {
            try assembly.accept(Data([2, 0, 0x43, 0x44, 0x45]))
        }
        #expect(try assembly.accept(Data([1, 0x80, 0xFF])) == Data([0xFF]))
    }

    @Test func satWriteLimitsRespectBothAPIsAndProtocolCap() {
        let negotiated = SATWriteLimits(maximumWithResponse: 512, maximumWithoutResponse: 253)
        #expect(negotiated.fragmentSize == 253)
        #expect(negotiated.payloadSize == 251)
        #expect(SATWriteLimits(maximumWithResponse: 100, maximumWithoutResponse: 253).fragmentSize == 100)
        #expect(SATWriteLimits(maximumWithResponse: 1024, maximumWithoutResponse: 514).fragmentSize == 512)
        for limit in [-1, 0, 1, 2] {
            #expect(SATWriteLimits(maximumWithResponse: 512, maximumWithoutResponse: limit).payloadSize == 0)
            #expect(SATWriteLimits(maximumWithResponse: limit, maximumWithoutResponse: 253).payloadSize == 0)
        }
    }

    @Test func sat1024ByteMessageUsesFiveOrdinaryWritesAt253ByteLimit() throws {
        let data = Data((0..<1024).map { UInt8(truncatingIfNeeded: $0) })
        for (writeLimit, expectedSizes) in [
            (253, [253, 253, 253, 253, 22]),
            (20, Array(repeating: 20, count: 56) + [18])
        ] {
            let limits = SATWriteLimits(maximumWithResponse: 512, maximumWithoutResponse: writeLimit)
            var offset = 0
            var sizes: [Int] = []
            var assembly = SATMessageAssembly()
            var received: Data?
            while offset < data.count {
                let end = min(offset + limits.payloadSize, data.count)
                let fragment = SATMessageAssembly.fragment(message: data, offset: offset, end: end)
                #expect(fragment.count <= limits.fragmentSize)
                if writeLimit == 253, offset == 251 { #expect(fragment.prefix(2) == Data([0xFB, 0])) }
                sizes.append(fragment.count)
                received = try assembly.accept(fragment)
                offset = end
            }
            #expect(sizes == expectedSizes)
            #expect(received == data)
        }
    }

    @Test func satFragmentsRemainValidWhenWriteLimitsChangeMidMessage() throws {
        let data = Data((0..<1024).map { UInt8(truncatingIfNeeded: $0) })
        let apiLimits = [20, 253, 97, 512]
        var offset = 0
        var index = 0
        var assembly = SATMessageAssembly()
        var received: Data?
        while offset < data.count {
            let limits = SATWriteLimits(maximumWithResponse: 512, maximumWithoutResponse: apiLimits[index % apiLimits.count])
            let end = min(offset + limits.payloadSize, data.count)
            let fragment = SATMessageAssembly.fragment(message: data, offset: offset, end: end)
            #expect(fragment.count <= limits.maximumWithoutResponse)
            #expect(fragment.count <= SATTransport.maximumFragmentSize)
            received = try assembly.accept(fragment)
            offset = end
            index += 1
        }
        #expect(received == data)
    }

    @Test(arguments: [
        Data(), Data([1]), Data([1, 0x80]),
        Data([0, 0x80, 1]), Data([1, 0x84, 1]),
        Data([1, 0x80, 1, 2]), Data(repeating: 0, count: 513)
    ])
    func invalidFragmentsAreRejected(fragment: Data) {
        var assembly = SATMessageAssembly()
        #expect(throws: SATMessageAssembly.FragmentError.self) {
            try assembly.accept(fragment)
        }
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
}
