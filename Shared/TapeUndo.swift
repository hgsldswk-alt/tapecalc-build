import Foundation

struct TapeUndo {
    let before: Tape
    let after: Tape

    func apply(to current: Tape, limit: Int? = nil) throws -> Tape {
        guard current != after else { return before }
        let beforeIDs = Set(before.lines.map(\.id))
        let afterIDs = Set(after.lines.map(\.id))
        let added = afterIDs.subtracting(beforeIDs)
        var result = current
        result.lines.removeAll { added.contains($0.id) }

        for (index, line) in before.lines.enumerated() where !afterIDs.contains(line.id) {
            let following = Set(before.lines.dropFirst(index + 1).map(\.id))
            let insertion = result.lines.firstIndex { following.contains($0.id) } ?? result.lines.endIndex
            result.lines.insert(line, at: insertion)
        }
        if let limit, result.itemCount > max(limit, before.itemCount, current.itemCount) {
            throw TapeIssue.capacity(max(0, limit - current.itemCount))
        }
        if result.currency == after.currency { result.currency = before.currency }
        result.recalculate()
        return result
    }
}
