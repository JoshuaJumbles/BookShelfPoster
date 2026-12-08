import Foundation

/// Deterministic pseudo-randomness, so a book looks the same on every
/// launch and in every export. (`Hasher` is seeded per process.)
enum StableRandom {
    /// FNV-1a over the string's UTF-8 bytes.
    static func hash(_ string: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x0000_0100_0000_01b3
        }
        return hash
    }

    /// A value in `0..<1` derived from `key` and `salt`.
    static func unit(_ key: String, salt: String) -> Double {
        Double(hash(key + "#" + salt) % 10_000) / 10_000
    }
}

/// SplitMix64: small seeded generator for procedural texture.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9e37_79b9_7f4a_7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
        z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
        return z ^ (z >> 31)
    }
}
