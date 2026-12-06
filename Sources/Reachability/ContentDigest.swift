import Foundation

/// The 64-bit FNV-1a hash of a file's bytes, each `\r\n` and each lone `\r` read as `\n`, as positions count lines:
/// a checkout that differs from another only in its line endings has the same digests. It tells contents apart, and
/// authenticates nothing.
struct ContentDigest: Hashable, Sendable {
    let value: UInt64

    init(of data: Data) {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        var afterReturn = false
        data.withUnsafeBytes { bytes in
            for byte in bytes {
                let isLineFeed = byte == 0x0A
                if !(isLineFeed && afterReturn) {
                    hash = (hash ^ UInt64(byte == 0x0D ? 0x0A : byte)) &* 0x100_0000_01b3
                }
                afterReturn = byte == 0x0D
            }
        }
        value = hash
    }

    init(value: UInt64) {
        self.value = value
    }

    /// Sixteen lowercase hexadecimal digits.
    var hex: String {
        let digits = String(value, radix: 16)
        return String(repeating: "0", count: 16 - digits.count) + digits
    }
}
