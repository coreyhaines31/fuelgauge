import Foundation

enum JSONLineReader {
    static let maximumLineBytes = 8 << 20

    struct Result {
        let offset: UInt64
        let skipped: Int
    }

    static func read(_ url: URL, from offset: UInt64, chunkSize: Int = 1 << 20,
                     maximumLineBytes: Int = maximumLineBytes, consume: (Data) -> Void) throws -> Result {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let size = try handle.seekToEnd()
        var position = offset > size ? 0 : offset
        try handle.seek(toOffset: position)
        var completeOffset = position
        var pending = Data()
        var skipping = false
        var skipped = 0
        while position < size {
            let count = Int(min(UInt64(max(1, chunkSize)), size - position))
            guard let chunk = try handle.read(upToCount: count), !chunk.isEmpty else { break }
            var start = chunk.startIndex
            while start < chunk.endIndex {
                let newline = chunk[start...].firstIndex(of: 0x0A)
                let end = newline ?? chunk.endIndex
                if !skipping {
                    if pending.count + end - start > maximumLineBytes {
                        pending = Data()
                        skipping = true
                    } else {
                        pending.append(contentsOf: chunk[start..<end])
                    }
                }
                position += UInt64(end - start)
                guard let newline else { break }
                position += 1
                completeOffset = position
                if skipping { skipped += 1 } else if !pending.isEmpty { consume(pending) }
                pending = Data()
                skipping = false
                start = chunk.index(after: newline)
            }
        }
        return Result(offset: completeOffset, skipped: skipped + (skipping ? 1 : 0))
    }
}
