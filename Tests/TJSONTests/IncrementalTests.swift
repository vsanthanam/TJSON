import Foundation
import Testing
import TJSON

@Suite
struct IncrementalTests {

    static let text = #"{"users":[{"id":1,"name":"Ada","tags":["a","b"],"score":9.75},{"id":2,"name":"Lin \"quoted\" é","tags":[],"score":-1e-3}],"total":2,"ok":true,"none":null}"#

    @Test(arguments: [1, 2, 3, 7, 16, 64, 1000])
    func chunks(size: Int) throws {
        let bytes = Array(Self.text.utf8)
        let reader = try JSONIncrementalReader(capacity: bytes.count)
        #expect(reader.capacity == bytes.count)
        #expect(try reader.read() == nil)
        var document: JSONDocument?
        var offset = 0
        while offset < bytes.count {
            let end = min(offset + size, bytes.count)
            reader.append(bytes[offset ..< end])
            offset = end
            #expect(reader.count == offset)
            document = try reader.read()
            #expect((document == nil) == (offset < bytes.count))
        }
        let expected = try JSONDocument(reading: Self.text)
        let result = try #require(document)
        #expect(result.root == expected.root)
        #expect(try result.jsonString() == (try expected.jsonString()))
        #expect(result.readSize == bytes.count)
        #expect(result.valueCount == expected.valueCount)
        #expect {
            try reader.read()
        } throws: { error in
            (error as? JSONReadError)?.code == .invalidParameter
        }
    }

    @Test
    func documentOutlivesReader() throws {
        var document: JSONDocument?
        do {
            let reader = try JSONIncrementalReader(capacity: Self.text.utf8.count)
            Self.text.utf8.withContiguousStorageIfAvailable { reader.append(UnsafeRawBufferPointer($0)) }
            document = try reader.read()
        }
        #expect(document?.root["users"]?[1]?["name"]?.string == "Lin \"quoted\" é")
        #expect(document?.root["total"]?.int == 2)
    }

    @Test
    func failures() throws {
        let invalid = Array(#"{"a":[1,2,x]}"#.utf8)
        let reader = try JSONIncrementalReader(capacity: invalid.count)
        reader.append(invalid[..<6])
        #expect(try reader.read() == nil)
        reader.append(invalid[6...])
        #expect {
            try reader.read()
        } throws: { error in
            guard let error = error as? JSONReadError else { return false }
            return error.code == .unexpectedCharacter && error.position == 10
        }

        let truncated = Array(#"{"a":[1,2"#.utf8)
        let short = try JSONIncrementalReader(capacity: truncated.count)
        short.append(truncated)
        #expect {
            try short.read()
        } throws: { error in
            (error as? JSONReadError)?.code == .unexpectedEnd
        }

        let waiting = try JSONIncrementalReader(capacity: 64)
        waiting.append(Array("[1,2]".utf8))
        #expect(try waiting.read() == nil)

        let trailing = Array("[1,2] x".utf8)
        let garbage = try JSONIncrementalReader(capacity: trailing.count)
        garbage.append(trailing)
        #expect {
            try garbage.read()
        } throws: { error in
            (error as? JSONReadError)?.code == .unexpectedContent
        }

        #expect(throws: JSONReadError.self) {
            try JSONIncrementalReader(capacity: -1)
        }
        let empty = try JSONIncrementalReader(capacity: 0)
        #expect(throws: JSONReadError.self) {
            try empty.read()
        }
    }

    @Test(arguments: [997, 4096, 65536, Int.max])
    func longStringsInChunks(size: Int) throws {
        let plain = (0x20...0x7F).filter { $0 != 0x22 && $0 != 0x5C }.map { Character(Unicode.Scalar(UInt8($0))) }
        let stops = ["", "\\n", "\\\"", "\\\\", "\\u00e9", "é", "€", "😀"]
        let filler = "\"" + String(repeating: "long strings send a document to the second incremental reader; ", count: 4) + "\""
        let lead = "[" + Array(repeating: filler, count: 1200).joined(separator: ",")
        #expect(lead.utf8.count >= 1 << 18)
        var text = lead
        for length in 0...90 {
            let run = String((0..<length).map { plain[($0 * 7 + length) % plain.count] })
            for stop in stops {
                for tail in [0, 1, 7, 8, 9, 30] {
                    let rest = String((0..<tail).map { plain[($0 * 11 + length + 3) % plain.count] })
                    text += ",\"" + run + stop + rest + "\",\"\\t" + run + stop + rest + "\""
                }
            }
        }
        text += "]"

        func read(_ text: String) throws -> String {
            let bytes = Array(text.utf8)
            let reader = try #require(bytes.withUnsafeBytes { UnsafeJSONIncrementalReader.make($0) })
            defer { reader.free() }
            var available = 0
            while true {
                try #require(available < bytes.count)
                available = size > bytes.count - available ? bytes.count : available + size
                if let document = try reader.read(availableCount: available) {
                    defer { document.free() }
                    #expect(available == bytes.count)
                    return try document.jsonString()
                }
            }
        }

        #expect(try read(text) == (try JSONDocument(reading: text).jsonString()))
        for length in [0, 1, 7, 8, 9, 15, 16, 17, 23, 24, 25, 31, 32, 33, 47, 48, 49, 90] {
            let run = String((0..<length).map { plain[($0 * 7 + length) % plain.count] })
            for control in ["\u{01}", "\n", "\u{1F}"] {
                #expect(throws: JSONReadError.self) { try read(lead + ",\"" + run + control + "\"]") }
                #expect(throws: JSONReadError.self) { try read(lead + ",\"\\t" + run + control + "x\"]") }
            }
        }
    }

    @Test
    func scalarsAndOptions() throws {
        for text in ["123", "\"s\"", "true", "null", "-1.5", "[]", "{}"] {
            let bytes = Array(text.utf8)
            let reader = try JSONIncrementalReader(capacity: bytes.count)
            reader.append(bytes)
            let document = try #require(try reader.read())
            #expect(try document.jsonString() == text)
        }
        let padded = Array("[1] trailing".utf8)
        let reader = try JSONIncrementalReader(capacity: padded.count, options: .stopWhenDone)
        reader.append(padded)
        let document = try #require(try reader.read())
        #expect(try document.jsonString() == "[1]")
        #expect(document.readSize == 3)
    }

    @Test
    func unmanaged() throws {
        let bytes = Array(Self.text.utf8)
        let expected = try JSONDocument(reading: Self.text)

        let copying = try #require(bytes.withUnsafeBytes { UnsafeJSONIncrementalReader.make($0) })
        var available = 0
        var result: UnsafeJSONDocument?
        while result == nil {
            available = min(available + 5, bytes.count)
            result = try copying.read(availableCount: available)
        }
        copying.free()
        #expect(available == bytes.count)
        #expect(try result?.jsonString() == (try expected.jsonString()))
        result?.free()

        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: bytes.count + UnsafeJSONDocument.paddingSize, alignment: 1)
        defer { buffer.deallocate() }
        #expect(UnsafeJSONIncrementalReader.make(inPlace: buffer, count: bytes.count + 1) == nil)
        let inPlace = try #require(UnsafeJSONIncrementalReader.make(inPlace: buffer, count: bytes.count))
        defer { inPlace.free() }
        var filled = 0
        var document: UnsafeJSONDocument?
        while document == nil {
            let end = min(filled + 9, bytes.count)
            buffer.baseAddress!.advanced(by: filled).copyMemory(from: Array(bytes[filled ..< end]), byteCount: end - filled)
            filled = end
            document = try inPlace.read(availableCount: filled)
        }
        #expect(filled == bytes.count)
        #expect(try document?.jsonString() == (try expected.jsonString()))
        document?.free()
    }
}
