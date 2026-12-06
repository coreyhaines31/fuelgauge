import Foundation
@testable import FuelGaugeCore
import Testing

struct JSONLineReaderTests {
    private func withFile(_ data: Data, check: (URL) throws -> Void) throws {
        let folder = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "log.jsonl")
        try data.write(to: url)
        try check(url)
    }

    @Test func resumesAnIncompleteLineAcrossChunkBoundaries() throws {
        try withFile(Data("a\nbb\npartial".utf8)) { url in
            var lines: [Data] = []
            let first = try JSONLineReader.read(url, from: 0, chunkSize: 3) { lines.append($0) }
            #expect(lines == [Data("a".utf8), Data("bb".utf8)])
            #expect(first.offset == 5)
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: Data([10]))
            lines = []
            let next = try JSONLineReader.read(url, from: first.offset, chunkSize: 3) { lines.append($0) }
            #expect(lines == [Data("partial".utf8)])
            #expect(next.offset == 13)
        }
    }

    @Test func skipsAnOversizedRecordWithoutLosingTheFollowingRecord() throws {
        let data = Data(repeating: 65, count: 80) + Data("\nok\n".utf8)
        try withFile(data) { url in
            var lines: [Data] = []
            let result = try JSONLineReader.read(url, from: 0, chunkSize: 7, maximumLineBytes: 8) { lines.append($0) }
            #expect(lines == [Data("ok".utf8)])
            #expect(result.skipped == 1)
            #expect(result.offset == UInt64(data.count))
        }
    }

    @Test func startsAgainWhenTheFileShrinks() throws {
        try withFile(Data("ok\n".utf8)) { url in
            var lines: [Data] = []
            let result = try JSONLineReader.read(url, from: 100) { lines.append($0) }
            #expect(result.offset == 3)
            #expect(lines == [Data("ok".utf8)])
        }
    }

    @Test func doesNotChaseRecordsAppendedDuringTheRead() throws {
        try withFile(Data("first\n".utf8)) { url in
            let writer = try FileHandle(forWritingTo: url)
            defer { try? writer.close() }
            try writer.seekToEnd()
            var lines: [Data] = []
            let result = try JSONLineReader.read(url, from: 0, chunkSize: 2) { line in
                lines.append(line)
                try? writer.write(contentsOf: Data("later\n".utf8))
            }
            #expect(lines == [Data("first".utf8)])
            #expect(result.offset == 6)
            lines = []
            _ = try JSONLineReader.read(url, from: result.offset) { lines.append($0) }
            #expect(lines == [Data("later".utf8)])
        }
    }
}
