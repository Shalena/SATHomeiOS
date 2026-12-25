import Foundation
import CoreBluetooth

enum SATTransport {
    static let headerSize = 2
    static let maximumFragmentSize = 512
    static let service = CBUUID(string: "aeb0b7b8-a70d-4e4e-a309-978294303e12")
    static let rx = CBUUID(string: "aeb0b7b9-a70d-4e4e-a309-978294303e12")
    static let tx = CBUUID(string: "aeb0b7ba-a70d-4e4e-a309-978294303e12")
}

struct SATWriteLimits {
    let maximumWithResponse: Int
    let maximumWithoutResponse: Int

    var fragmentSize: Int {
        max(0, min(SATTransport.maximumFragmentSize, min(maximumWithResponse, maximumWithoutResponse)))
    }

    var payloadSize: Int { max(0, fragmentSize - SATTransport.headerSize) }
}

/// Outgoing SAT message that is being written fragment by fragment.
struct SATPendingWrite {
    let message: Data
    let messageID: UUID
    /// DEBUG protocol request: kept out of «Обмін даними» and the dev console.
    var isProtocol = false
    /// Start of the next fragment; moves as soon as a fragment is written.
    var offset = 0
    /// The fragment awaiting its write result, repeated as is after ATT 0x80.
    var fragment = Data()
    /// First ATT 0x80 for the current fragment.
    var busySince: Date?
}

/// ATT 0x80 means the fragment was not accepted: repeat the same fragment
/// (same offset, same bytes) after 50–100 ms, for up to 20 s in total.
enum SATBusyRetry {
    static let delay: Duration = .milliseconds(75)
    static let limit: TimeInterval = 20

    /// The transfer to repeat, or nil when 20 s have passed since the first 0x80.
    static func next(after transfer: SATPendingWrite, now: Date) -> SATPendingWrite? {
        let since = transfer.busySince ?? now
        guard now.timeIntervalSince(since) < limit else { return nil }
        var retry = transfer
        retry.busySince = since
        return retry
    }
}

struct SATMessageAssembly {
    static func fragment(message: Data, offset: Int, end: Int) -> Data {
        let header = UInt16(offset == 0 ? message.count : offset) | (offset == 0 ? 0x8000 : 0)
        var result = Data([UInt8(truncatingIfNeeded: header), UInt8(header >> 8)])
        result.append(message.subdata(in: offset..<end))
        return result
    }

    private var expectedLength = 0
    private var bytes = Data()
    enum FragmentError: Error { case invalid }

    mutating func accept(_ fragment: Data) throws -> Data? {
        let value = Array(fragment)
        guard (3...512).contains(value.count) else { return try reject() }
        let header = UInt16(value[0]) | UInt16(value[1]) << 8
        let number = Int(header & 0x7fff)
        if header & 0x8000 != 0 {
            guard (1...1024).contains(number) else { return try reject() }
            expectedLength = number
            bytes.removeAll(keepingCapacity: true)
        } else {
            guard expectedLength > 0, number > 0, number == bytes.count else { return try reject() }
        }
        guard value.count - 2 <= expectedLength - bytes.count else { return try reject() }
        bytes.append(contentsOf: value.dropFirst(2))
        guard bytes.count == expectedLength else { return nil }
        let message = bytes
        self = SATMessageAssembly()
        return message
    }

    private mutating func reject() throws -> Data? {
        self = SATMessageAssembly()
        throw FragmentError.invalid
    }
}
