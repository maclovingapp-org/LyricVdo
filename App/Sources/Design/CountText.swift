/// Sentences with a count, each written out whole for one and for many.
enum CountText {
    static func found(_ count: Int, of total: Int) -> String {
        total == 1 ? "Found the line in the song." : "Found \(count) of \(total) lines in the song."
    }
    static func heard(_ count: Int) -> String { count == 1 ? "Heard 1 line." : "Heard \(count) lines." }
    static func timed(_ count: Int, of total: Int) -> String {
        guard total == 1 else { return "\(count) of \(total) lines timed" }
        return count == 1 ? "The line is timed" : "The line is not timed"
    }
    static func beats(_ count: Int) -> String {
        switch count {
        case 0: "Find the beat to have something to snap to. Works best on songs with a steady rhythm."
        case 1: "1 beat. Lines snap to it when you drag."
        default: "\(count) beats. Lines snap to them when you drag."
        }
    }
}
