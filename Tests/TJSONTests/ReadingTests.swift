import Testing
import TJSON

@Suite
struct ReadingTests {

    @Test
    func scalars() throws {
        #expect(try JSONDocument(reading: "null").root.isNull)
        #expect(try JSONDocument(reading: "true").root.bool == true)
        #expect(try JSONDocument(reading: "false").root.bool == false)
        #expect(try JSONDocument(reading: "0").root.uint64 == 0)
        #expect(try JSONDocument(reading: "-0").root.int64 == 0)
        #expect(try JSONDocument(reading: "-0").root.isSignedInteger)
        #expect(try JSONDocument(reading: "-0.0").root.real?.sign == .minus)
        #expect(try JSONDocument(reading: "\"\"").root.string == "")
        #expect(try JSONDocument(reading: " \t\r\n 42 \n").root.int == 42)
    }

    @Test
    func integers() throws {
        let max = try JSONDocument(reading: "18446744073709551615").root
        #expect(max.isUnsignedInteger)
        #expect(max.uint64 == .max)
        #expect(max.int64 == nil)
        #expect(max.double == 18_446_744_073_709_551_615.0)

        let min = try JSONDocument(reading: "-9223372036854775808").root
        #expect(min.isSignedInteger)
        #expect(min.int64 == .min)
        #expect(min.uint64 == nil)

        let overflow = try JSONDocument(reading: "18446744073709551616").root
        #expect(overflow.isReal)
        #expect(overflow.real == 18_446_744_073_709_551_616.0)

        let underflow = try JSONDocument(reading: "-9223372036854775809").root
        #expect(underflow.isReal)
        #expect(underflow.real == -9_223_372_036_854_775_809.0)
    }

    @Test(arguments: [
        ("1.0", 1.0),
        ("0.1", 0.1),
        ("-123.456e7", -123.456e7),
        ("1e22", 1e22),
        ("1e23", 1e23),
        ("5e-324", 5e-324),
        ("2.2250738585072011e-308", 2.2250738585072011e-308),
        ("1.7976931348623157e308", 1.7976931348623157e308),
        ("0.30000000000000004", 0.30000000000000004),
        ("9007199254740993.0", 9_007_199_254_740_992.0),
        ("9007199254740995.0", 9_007_199_254_740_996.0),
        ("1.00000000000000011102230246251565404236316680908203125", 1.0),
        ("1.00000000000000011102230246251565404236316680908203126", 1.0000000000000002),
        ("123456789012345678901234567890", 123_456_789_012_345_678_901_234_567_890.0),
        ("1e-400", 0.0),
    ])
    func reals(text: String, expected: Double) throws {
        let value = try JSONDocument(reading: text).root
        #expect(value.isReal)
        #expect(value.real?.bitPattern == expected.bitPattern)
    }

    @Test
    func strings() throws {
        #expect(try JSONDocument(reading: #""hello""#).root.string == "hello")
        #expect(try JSONDocument(reading: #""a\"b\\c\/d\b\f\n\r\t""#).root.string == "a\"b\\c/d\u{8}\u{C}\n\r\t")
        #expect(try JSONDocument(reading: #""\u00e9\u4E2D\uD83D\uDE00""#).root.string == "é中😀")
        #expect(try JSONDocument(reading: "\"é中😀\"").root.string == "é中😀")
        #expect(try JSONDocument(reading: #""\u0000""#).root.count == 1)
        let long = String(repeating: "abcdefghij", count: 1000)
        #expect(try JSONDocument(reading: "\"\(long)\"").root.string == long)
        #expect(try JSONDocument(reading: #""plain""#).root.subtype == .noEscape)
        #expect(try JSONDocument(reading: #""esc\n""#).root.subtype == .none)
    }

    @Test
    func containers() throws {
        let document = try JSONDocument(reading: #"{"a":[1,2,{"b":null}],"c":{"d":[[],{}]},"e":"f"}"#)
        let root = document.root
        #expect(root.isObject)
        #expect(root.count == 3)
        #expect(document.valueCount == 16)
        #expect(root["a"]?.count == 3)
        #expect(root["a"]?[0]?.int == 1)
        #expect(root["a"]?[2]?["b"]?.isNull == true)
        #expect(root["a"]?[3] == nil)
        #expect(root["a"]?[-1] == nil)
        #expect(root["c"]?["d"]?[0]?.isArray == true)
        #expect(root["c"]?["d"]?[1]?.isObject == true)
        #expect(root["e"]?.string == "f")
        #expect(root["missing"] == nil)
        #expect(root[0] == nil)
        #expect(root.object?.map { $0.key.string } == ["a", "c", "e"])
        #expect(root["a"]?.array?.compactMap(\.int) == [1, 2])
        #expect(root["a"]?.array?.last?.isObject == true)
    }

    @Test
    func flatArrayAccess() throws {
        let root = try JSONDocument(reading: "[10,20,30,40,50]").root
        let array = try #require(root.array)
        #expect(array.count == 5)
        #expect(array.first?.int == 10)
        #expect(array.last?.int == 50)
        #expect(array[3]?.int == 40)
        #expect(array[5] == nil)
        #expect(array.map { $0.int ?? -1 } == [10, 20, 30, 40, 50])
    }

    @Test
    func objectIteratorLookup() throws {
        let document = try JSONDocument(reading: #"{"a":1,"b":2,"c":3,"a":4}"#)
        let object = try #require(document.root.object)
        #expect(object.count == 4)
        #expect(object["a"]?.int == 1)
        var iterator = object.makeIterator()
        #expect(iterator.value(forKey: "b")?.int == 2)
        #expect(iterator.value(forKey: "c")?.int == 3)
        #expect(iterator.value(forKey: "a")?.int == 4)
        #expect(iterator.value(forKey: "a")?.int == 1)
        #expect(iterator.value(forKey: "z") == nil)
    }

    @Test
    func deepNesting() throws {
        let depth = 20000
        let text = String(repeating: "[", count: depth) + String(repeating: "]", count: depth)
        var value = try JSONDocument(reading: text).root
        var seen = 1
        while let inner = value[0] {
            value = inner
            seen += 1
        }
        #expect(seen == depth)
    }

    @Test(arguments: [
        ("", JSONReadError.Code.invalidParameter, 0),
        ("   ", .emptyContent, 0),
        ("[1,2", .unexpectedEnd, 4),
        ("[1,]", .jsonStructure, 2),
        ("[1 2]", .unexpectedCharacter, 3),
        ("{\"a\"}", .unexpectedCharacter, 4),
        ("{1:2}", .unexpectedCharacter, 1),
        ("[1]x", .unexpectedContent, 3),
        ("01", .invalidNumber, 0),
        ("1.", .unexpectedEnd, 2),
        ("1.e3", .invalidNumber, 2),
        ("-", .unexpectedEnd, 1),
        ("1e999", .invalidNumber, 0),
        ("\"abc", .unexpectedEnd, 4),
        ("\"\\x\"", .invalidString, 1),
        ("\"\\uD800\"", .invalidString, 1),
        ("\"\u{1}\"", .invalidString, 1),
        ("tru", .unexpectedEnd, 3),
        ("truu", .literal, 0),
        ("nul", .unexpectedEnd, 3),
        ("NaN", .unexpectedCharacter, 0),
        ("[1,2] // c", .unexpectedContent, 6),
    ])
    func errors(text: String, code: JSONReadError.Code, position: Int) {
        #expect {
            try JSONDocument(reading: text)
        } throws: { error in
            guard let error = error as? JSONReadError else { return false }
            return error.code == code && error.position == position
        }
    }

    @Test
    func invalidUTF8() throws {
        let bytes: [UInt8] = [0x22, 0x61, 0xFF, 0x62, 0x22]
        #expect(throws: JSONReadError.self) {
            try JSONDocument(reading: bytes)
        }
        let lenient = try JSONDocument(reading: bytes, options: .allowInvalidUnicode)
        #expect(lenient.root.count == 3)
        #expect(lenient.root.withUTF8 { Array($0) } == [0x61, 0xFF, 0x62])
    }

    @Test
    func stopWhenDone() throws {
        let text = "{\"a\":1}\n{\"a\":2}\n[3]"
        var bytes = Array(text.utf8)
        var values: [Int] = []
        while !bytes.isEmpty {
            let document = try JSONDocument(reading: bytes, options: .stopWhenDone)
            values.append(document.root["a"]?.int ?? document.root[0]?.int ?? -1)
            bytes.removeFirst(document.readSize)
            while bytes.first == 0x0A { bytes.removeFirst() }
        }
        #expect(values == [1, 2, 3])
    }

    @Test
    func trailingCommasAndComments() throws {
        let text = "/* head */ [1, 2, // two\n 3,] // tail"
        #expect(throws: JSONReadError.self) {
            try JSONDocument(reading: text)
        }
        let document = try JSONDocument(reading: text, options: [.allowTrailingCommas, .allowComments])
        #expect(document.root.array?.compactMap(\.int) == [1, 2, 3])
        #expect(throws: JSONReadError.self) {
            try JSONDocument(reading: "[1 /* open", options: .allowComments)
        }
    }

    @Test
    func infAndNaN() throws {
        let document = try JSONDocument(reading: "[NaN, -nan, Infinity, -inf, INF]", options: .allowInfAndNaN)
        let values = document.root.array?.compactMap(\.real) ?? []
        #expect(values.count == 5)
        #expect(values[0].isNaN)
        #expect(values[1].isNaN)
        #expect(values[2] == .infinity)
        #expect(values[3] == -.infinity)
        #expect(values[4] == .infinity)
        #expect(try JSONDocument(reading: "1e999", options: .allowInfAndNaN).root.real == .infinity)
    }

    @Test
    func rawNumbers() throws {
        let raw = try JSONDocument(reading: "[1, -2.50, 1e999]", options: .numberAsRaw).root
        #expect(raw.array?.map(\.type) == [.raw, .raw, .raw])
        #expect(raw.array?.map(\.rawString) == ["1", "-2.50", "1e999"])

        let big = try JSONDocument(reading: "[1, 18446744073709551616, 1e999, 1.5]", options: .bignumAsRaw).root
        #expect(big.array?.map(\.type) == [.number, .raw, .raw, .number])
        #expect(big[1]?.rawString == "18446744073709551616")
    }

    @Test
    func byteOrderMark() throws {
        let bytes: [UInt8] = [0xEF, 0xBB, 0xBF] + Array("[1]".utf8)
        #expect(throws: JSONReadError.self) {
            try JSONDocument(reading: bytes)
        }
        #expect(try JSONDocument(reading: bytes, options: .allowBOM).root[0]?.int == 1)
    }

    @Test
    func json5() throws {
        let text = """
        {
            // comment
            unquoted: 'single',
            hex: 0x1F,
            positive: +1,
            leading: .5,
            trailing: 5.,
            escaped: "a\\x41\\
        b",
            list: [1, 2,],
        }
        """
        #expect(throws: JSONReadError.self) {
            try JSONDocument(reading: text)
        }
        let root = try JSONDocument(reading: text, options: .json5).root
        #expect(root["unquoted"]?.string == "single")
        #expect(root["hex"]?.int == 31)
        #expect(root["positive"]?.int == 1)
        #expect(root["leading"]?.real == 0.5)
        #expect(root["trailing"]?.real == 5.0)
        #expect(root["escaped"]?.string == "aAb")
        #expect(root["list"]?.count == 2)
    }

    @Test
    func readInPlace() throws {
        let text = Array(#"{"key":"va\nlue","n":[1,2.5]}"#.utf8)
        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: text.count + UnsafeJSONDocument.paddingSize, alignment: 1)
        defer { buffer.deallocate() }
        buffer.copyBytes(from: text)
        let document = try UnsafeJSONDocument.read(inPlace: buffer, count: text.count)
        defer { document.free() }
        #expect(document.root["key"]?.string == "va\nlue")
        #expect(document.root["n"]?[1]?.real == 2.5)
        #expect(document.readSize == text.count)

        #expect(throws: JSONReadError.self) {
            try UnsafeJSONDocument.read(inPlace: buffer, count: buffer.count)
        }
    }

    @Test
    func customAllocator() throws {
        let storage = UnsafeMutableRawBufferPointer.allocate(byteCount: 1 << 16, alignment: 16)
        defer { storage.deallocate() }
        let allocator = try #require(JSONAllocator.pool(buffer: storage))
        let document = try JSONDocument(reading: #"{"a":[1,2,3],"b":"text"}"#, allocator: allocator)
        #expect(document.root["a"]?.count == 3)
        #expect(document.root["b"]?.string == "text")

        let tiny = UnsafeMutableRawBufferPointer.allocate(byteCount: 256, alignment: 16)
        defer { tiny.deallocate() }
        if let small = JSONAllocator.pool(buffer: tiny) {
            let big = "[" + String(repeating: "1,", count: 4000) + "1]"
            #expect {
                try JSONDocument(reading: big, allocator: small)
            } throws: { error in
                (error as? JSONReadError)?.code == .memoryAllocation
            }
        }
    }

    @Test
    func sharedAcrossTasks() async throws {
        let document = try JSONDocument(reading: "[" + (0 ..< 1000).map(String.init).joined(separator: ",") + "]")
        let root = document.root
        let sums = await withTaskGroup(of: Int.self) { group in
            for _ in 0 ..< 8 {
                group.addTask {
                    root.array?.reduce(0) { $0 + ($1.int ?? 0) } ?? 0
                }
            }
            var results: [Int] = []
            for await sum in group {
                results.append(sum)
            }
            return results
        }
        #expect(sums == Array(repeating: 499_500, count: 8))
    }

    @Test
    func whiteSpaceBeforeClosingBrackets() throws {
        let gaps = ["", " ", "  ", "   ", "    ", "\n", "\n ", "\n  ", "\n   ", "\n        ", "\n         ", "\r\n    ", "\n\t", "\t\n  ", " \n", "  \n\n   ", "\n" + String(repeating: " ", count: 70), "\n" + String(repeating: " ", count: 71)]
        for gap in gaps {
            let array = "[\n    [\n        1,\n        2" + gap + "],\n    [" + gap + "]," + gap + "\n    3" + gap + "]"
            #expect(try JSONDocument(reading: array).jsonString() == "[[1,2],[],3]")
            let object = "{\n    \"a\": {\n        \"b\": 1" + gap + "},\n    \"c\": {" + gap + "}," + gap + "\n    \"d\": [\n        true" + gap + "]" + gap + "}"
            #expect(try JSONDocument(reading: object).jsonString() == "{\"a\":{\"b\":1},\"c\":{},\"d\":[true]}")
        }
    }

    @Test
    func plainRunsOfEveryLengthInStrings() throws {
        let plain = (0x20...0x7F).filter { $0 != 0x22 && $0 != 0x5C }.map { Character(Unicode.Scalar(UInt8($0))) }
        let stops: [(source: String, written: String)] = [
            ("", ""), ("\\n", "\\n"), ("\\\"", "\\\""), ("\\\\", "\\\\"), ("\\u00e9", "é"), ("é", "é"), ("€", "€"), ("😀", "😀"),
        ]
        for length in 0...90 {
            let run = String((0..<length).map { plain[($0 * 7 + length) % plain.count] })
            for stop in stops {
                for tail in [0, 1, 7, 8, 9, 30] {
                    let rest = String((0..<tail).map { plain[($0 * 11 + length + 3) % plain.count] })
                    let source = "\"" + run + stop.source + rest + "\""
                    let written = "\"" + run + stop.written + rest + "\""
                    #expect(try JSONDocument(reading: source).jsonString() == written)
                    #expect(try JSONDocument(reading: "[" + source + ",1]").jsonString() == "[" + written + ",1]")
                    #expect(try JSONDocument(reading: "[\"\\t" + run + stop.source + rest + "\"]").jsonString() == "[\"\\t" + run + stop.written + rest + "\"]")
                }
            }
            for control in ["\u{01}", "\n", "\u{1F}"] {
                #expect(throws: (any Error).self) { try JSONDocument(reading: "\"" + run + control + "\"") }
                #expect(throws: (any Error).self) { try JSONDocument(reading: "\"\\t" + run + control + "x\"") }
            }
            #expect(throws: (any Error).self) { try JSONDocument(reading: "\"" + run) }
            #expect(throws: (any Error).self) { try JSONDocument(reading: "\"\\t" + run) }
        }
    }

    @Test(arguments: [false, true])
    func plainRunsInDocumentsOfLongStrings(indented: Bool) throws {
        let plain = (0x20...0x7F).filter { $0 != 0x22 && $0 != 0x5C }.map { Character(Unicode.Scalar(UInt8($0))) }
        let stops: [(source: String, written: String)] = [
            ("", ""), ("\\n", "\\n"), ("\\\"", "\\\""), ("\\\\", "\\\\"), ("\\u00e9", "é"), ("é", "é"), ("€", "€"), ("😀", "😀"),
        ]
        let separator = indented ? ",\n  " : ","
        let opening = indented ? "[\n  " : "["
        let closing = indented ? "\n]" : "]"
        let filler = "\"" + String(repeating: "long strings send a document to the second pair of readers; ", count: 4) + "\""
        let lead = opening + Array(repeating: filler, count: 1200).joined(separator: separator)
        #expect(lead.utf8.count >= 1 << 18)

        var source = lead
        var written = "[" + Array(repeating: filler, count: 1200).joined(separator: ",")
        for length in 0...90 {
            let run = String((0..<length).map { plain[($0 * 7 + length) % plain.count] })
            for stop in stops {
                for tail in [0, 1, 7, 8, 9, 30] {
                    let rest = String((0..<tail).map { plain[($0 * 11 + length + 3) % plain.count] })
                    source += separator + "\"" + run + stop.source + rest + "\"" + separator + "\"\\t" + run + stop.source + rest + "\""
                    written += ",\"" + run + stop.written + rest + "\",\"\\t" + run + stop.written + rest + "\""
                }
            }
        }
        #expect(try JSONDocument(reading: source + closing).jsonString() == written + "]")

        for length in [0, 1, 7, 8, 9, 15, 16, 17, 23, 24, 25, 31, 32, 33, 47, 48, 49, 90] {
            let run = String((0..<length).map { plain[($0 * 7 + length) % plain.count] })
            for control in ["\u{01}", "\n", "\u{1F}"] {
                #expect(throws: (any Error).self) { try JSONDocument(reading: lead + separator + "\"" + run + control + "\"" + closing) }
                #expect(throws: (any Error).self) { try JSONDocument(reading: lead + separator + "\"\\t" + run + control + "x\"" + closing) }
            }
            #expect(throws: (any Error).self) { try JSONDocument(reading: lead + separator + "\"" + run) }
            #expect(throws: (any Error).self) { try JSONDocument(reading: lead + separator + "\"\\t" + run) }
        }
    }
}
