import Foundation
import LyricCore

extension MediaItem {
    /// Changes when the item points at another file, so a relinked song never shows the old waveform.
    var waveformCacheName: String {
        switch storage {
        case .embedded(let name): return "\(name).waveform"
        case .linked(_, let path):
            // FNV-1a, as Swift's own hashes differ on every launch.
            let hash = path.utf8.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
            return "\(id.uuidString)-\(String(hash, radix: 16)).waveform"
        }
    }
}
