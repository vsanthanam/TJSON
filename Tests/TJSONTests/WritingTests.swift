import Foundation
import Testing
import TJSON

@Suite
struct WritingTests {

    func write(_ text: String, read: JSONReadOptions = [], _ options: JSONWriteOptions = []) throws -> String {
        try JSONDocument(reading: text, options: read).jsonString(options: options)
    }

    @Test
    func minified() throws {
        let text = #" { "a" : [ 1 , -2 , 3.5 , true , false , null ] , "b" : { } , "c" : [ ] , "d" : "x" } "#
        #expect(try write(text) == #"{"a":[1,-2,3.5,true,false,null],"b":{},"c":[],"d":"x"}"#)
        #expect(try write("[]") == "[]")
        #expect(try write("{}") == "{}")
        #expect(try write("\"s\"") == "\"s\"")
        #expect(try write("-0") == "0")
        #expect(try write("null", .newlineAtEnd) == "null\n")
    }

    @Test
    func pretty() throws {
        let text = #"{"a":[1,2],"b":{},"c":[],"d":{"e":null}}"#
        #expect(try write(text, .pretty) == """
        {
            "a": [
                1,
                2
            ],
            "b": {},
            "c": [],
            "d": {
                "e": null
            }
        }
        """)
        #expect(try write(text, .prettyTwoSpaces) == """
        {
          "a": [
            1,
            2
          ],
          "b": {},
          "c": [],
          "d": {
            "e": null
          }
        }
        """)
        #expect(try write(#"{"a":[1]}"#, .prettyTabs) == "{\n\t\"a\": [\n\t\t1\n\t]\n}")
        #expect(try write(#"{"a":[1]}"#, [.pretty, .newlineAtEnd]) == "{\n    \"a\": [\n        1\n    ]\n}\n")
        #expect(try write("[1,[2,{\"a\":3}]]", .trailingCommas) == "[1,[2,{\"a\":3,},],]")
        #expect(try write("[1,{}]", [.prettyTwoSpaces, .trailingCommas]) == "[\n  1,\n  {},\n]")
    }

    @Test
    func stringEscapes() throws {
        #expect(try write(#""a\"b\\c\/d\b\f\n\r\t\u0001\u001f""#) == #""a\"b\\c/d\b\f\n\r\t\u0001\u001F""#)
        #expect(try write(#""a/b""#, .escapeSlashes) == #""a\/b""#)
        #expect(try write("\"é中😀\"") == "\"é中😀\"")
        #expect(try write("\"é中😀\"", .escapeUnicode) == #""\u00E9\u4E2D\uD83D\uDE00""#)
        #expect(try write("\"é中😀\"", [.escapeUnicode, .lowercaseHex]) == #""\u00e9\u4e2d\ud83d\ude00""#)
        #expect(try write(#""\u001f""#, .lowercaseHex) == #""\u001f""#)
        let long = String(repeating: "0123456789abcdef", count: 300) + "\n" + String(repeating: "é", count: 99)
        #expect(try JSONDocument(reading: try write("\"\(long.replacingOccurrences(of: "\n", with: "\\n"))\"")).root.string == long)
    }

    @Test(arguments: [[], .escapeSlashes, .escapeUnicode, [.escapeSlashes, .escapeUnicode]] as [JSONWriteOptions])
    func longStrings(options: JSONWriteOptions) throws {
        func quoted(_ text: String, slashes: Bool, unicode: Bool) -> String {
            var out = "\""
            for scalar in text.unicodeScalars {
                switch scalar {
                case "\"": out += "\\\""
                case "\\": out += "\\\\"
                case "\n": out += "\\n"
                case "/" where slashes: out += "\\/"
                case _ where scalar.value < 0x20 || (unicode && scalar.value >= 0x80):
                    out += "\\u" + String(repeating: "0", count: 4 - String(scalar.value, radix: 16).count) + String(scalar.value, radix: 16, uppercase: true)
                default: out.unicodeScalars.append(scalar)
                }
            }
            return out + "\""
        }
        let plain = String(repeating: "The quick brown fox jumps over the lazy dog, 0123456789 times. ", count: 6)
        let slashes = options.contains(.escapeSlashes)
        let unicode = options.contains(.escapeUnicode)
        for special in ["\"", "\\", "/", "\n", "\u{1}", "\u{7F}", "é", "中"] {
            for offset in 0 ..< 200 {
                var text = plain
                text.insert(contentsOf: special, at: text.index(text.startIndex, offsetBy: offset))
                let input = quoted(text, slashes: false, unicode: false)
                let output = quoted(text, slashes: slashes, unicode: unicode)
                #expect(try JSONDocument(reading: input).jsonString(options: options) == output)
                #expect(try JSONDocument(reading: "[\(input)]").jsonString(options: options) == "[\(output)]")
            }
        }
        let input = quoted(plain, slashes: false, unicode: false)
        #expect(try JSONDocument(reading: input).jsonString(options: options) == input)
        #expect(try JSONDocument(reading: "{\(input):\(input)}").jsonString(options: options) == "{\(input):\(input)}")
    }

    @Test(arguments: [[], .escapeSlashes, .escapeUnicode, [.escapeSlashes, .escapeUnicode]] as [JSONWriteOptions])
    func documentsOfLongStrings(options: JSONWriteOptions) throws {
        func quoted(_ text: String, slashes: Bool, unicode: Bool) -> String {
            var out = "\""
            for scalar in text.unicodeScalars {
                switch scalar {
                case "\"": out += "\\\""
                case "\\": out += "\\\\"
                case "\n": out += "\\n"
                case "/" where slashes: out += "\\/"
                case _ where scalar.value < 0x20 || (unicode && scalar.value >= 0x80):
                    out += "\\u" + String(repeating: "0", count: 4 - String(scalar.value, radix: 16).count) + String(scalar.value, radix: 16, uppercase: true)
                default: out.unicodeScalars.append(scalar)
                }
            }
            return out + "\""
        }
        let plain = String(repeating: "The quick brown fox jumps over the lazy dog, 0123456789 times. ", count: 4)
        let slashes = options.contains(.escapeSlashes)
        let unicode = options.contains(.escapeUnicode)
        for special in ["\"", "\\", "/", "\n", "\u{1}", "\u{7F}", "é", "中"] {
            var inputs: [String] = []
            var outputs: [String] = []
            for index in 0 ..< 1200 {
                var text = plain
                text.insert(contentsOf: special, at: text.index(text.startIndex, offsetBy: index % 200))
                inputs.append(quoted(text, slashes: false, unicode: false))
                outputs.append(quoted(text, slashes: slashes, unicode: unicode))
            }
            let array = try JSONDocument(reading: "[" + inputs.joined(separator: ",") + "]")
            #expect(try array.jsonString(options: options) == "[" + outputs.joined(separator: ",") + "]")
            #expect(try array.jsonString(options: options.union(.pretty)) == "[\n    " + outputs.joined(separator: ",\n    ") + "\n]")
            let mutableArray = MutableJSONDocument(copying: array)
            #expect(try mutableArray.jsonString(options: options) == "[" + outputs.joined(separator: ",") + "]")
            #expect(try mutableArray.jsonString(options: options.union(.pretty)) == "[\n    " + outputs.joined(separator: ",\n    ") + "\n]")

            let pairs = stride(from: 0, to: 1200, by: 2).map { inputs[$0] + ":" + inputs[$0 + 1] }
            let written = stride(from: 0, to: 1200, by: 2).map { outputs[$0] + ":" + outputs[$0 + 1] }
            let spaced = stride(from: 0, to: 1200, by: 2).map { outputs[$0] + ": " + outputs[$0 + 1] }
            let object = try JSONDocument(reading: "{" + pairs.joined(separator: ",") + "}")
            #expect(try object.jsonString(options: options) == "{" + written.joined(separator: ",") + "}")
            #expect(try object.jsonString(options: options.union(.pretty)) == "{\n    " + spaced.joined(separator: ",\n    ") + "\n}")
            let mutableObject = MutableJSONDocument(copying: object)
            #expect(try mutableObject.jsonString(options: options) == "{" + written.joined(separator: ",") + "}")
            #expect(try mutableObject.jsonString(options: options.union(.pretty)) == "{\n    " + spaced.joined(separator: ",\n    ") + "\n}")
        }
    }

    @Test
    func invalidUnicode() throws {
        let bytes: [UInt8] = [0x22, 0x61, 0xFF, 0x62, 0x22]
        let document = try JSONDocument(reading: bytes, options: .allowInvalidUnicode)
        #expect {
            try document.jsonBytes()
        } throws: { error in
            (error as? JSONWriteError)?.code == .invalidString
        }
        #expect(try document.jsonBytes(options: .allowInvalidUnicode) == bytes)
        #expect(try document.jsonString(options: [.allowInvalidUnicode, .escapeUnicode]) == #""a\uFFFDb""#)
    }

    @Test(arguments: [
        ("0.0", "0.0"),
        ("-0.0", "-0.0"),
        ("1.0", "1.0"),
        ("1.5", "1.5"),
        ("0.1", "0.1"),
        ("100000000000000000000.0", "100000000000000000000.0"),
        ("1e21", "1e21"),
        ("1e-5", "0.00001"),
        ("1e-7", "1e-7"),
        ("123456789.125", "123456789.125"),
        ("0.30000000000000004", "0.30000000000000004"),
        ("5e-324", "5e-324"),
        ("1.7976931348623157e308", "1.7976931348623157e308"),
        ("2.2250738585072014E-308", "2.2250738585072014e-308"),
        ("18446744073709551616", "18446744073709552000.0"),
        ("18446744073709551615", "18446744073709551615"),
        ("-9223372036854775808", "-9223372036854775808"),
    ])
    func numbers(text: String, expected: String) throws {
        #expect(try write(text) == expected)
    }

    @Test
    func infAndNaN() throws {
        let text = "[NaN,Infinity,-Infinity]"
        #expect {
            try write(text, read: .allowInfAndNaN)
        } throws: { error in
            (error as? JSONWriteError)?.code == .nanOrInf
        }
        #expect(try write(text, read: .allowInfAndNaN, .allowInfAndNaN) == "[NaN,Infinity,-Infinity]")
        #expect(try write(text, read: .allowInfAndNaN, .infAndNaNAsNull) == "[null,null,null]")
        #expect(try write(text, read: .allowInfAndNaN, [.infAndNaNAsNull, .allowInfAndNaN]) == "[null,null,null]")
    }

    @Test(arguments: [
        "[1,2,3,4]",
        "[1.5,-2,3e30,4,5.25]",
        "[1,2,3,\"x\"]",
        "[1,2,3,4,\"x\",5,6,7,8]",
        "[1,\"x\",3,4,5]",
        "[0.5,1.5,2.5,[3.5,4.5,5.5,6.5,[7.5]],8.5]",
        "{\"a\":[1,2,3,4,5],\"b\":[[1,2,3,4],[5,6,7,8]],\"c\":[1,2,3,{\"d\":4}]}",
        "[[1,2,3,4,5,6],{\"a\":1,\"b\":2,\"c\":3,\"d\":4},[true,1,2,3,4]]",
    ])
    func arraysOfNumbers(text: String) throws {
        let document = try JSONDocument(reading: text)
        let mutable = MutableJSONDocument(copying: document)
        #expect(try document.jsonString() == text)
        #expect(try mutable.jsonString() == text)
        for options in [.pretty, .prettyTwoSpaces, .prettyTabs, .trailingCommas, [.pretty, .trailingCommas]] as [JSONWriteOptions] {
            let written = try document.jsonString(options: options)
            #expect(try mutable.jsonString(options: options) == written)
            #expect(try JSONDocument(reading: written, options: .allowTrailingCommas).jsonString() == text)
        }
        #expect(try document.jsonString(options: .pretty).split(separator: "\n").allSatisfy { $0.last != " " })
    }

    @Test
    func numbersUnderDeepIndentation() throws {
        indirect enum Node {
            case scalar(String)
            case array([Node])
        }
        func minified(_ node: Node) -> String {
            switch node {
            case let .scalar(text): text
            case let .array(items): "[" + items.map(minified).joined(separator: ",") + "]"
            }
        }
        func indented(_ node: Node, _ unit: String, _ level: Int = 0) -> String {
            switch node {
            case let .scalar(text):
                return text
            case let .array(items):
                let inner = String(repeating: unit, count: level + 1)
                return "[\n" + items.map { inner + indented($0, unit, level + 1) }.joined(separator: ",\n") + "\n" + String(repeating: unit, count: level) + "]"
            }
        }
        let leaves: [[Node]] = [
            [.scalar("0.5")],
            [.scalar("-1.25"), .scalar("3")],
            [.scalar("1"), .scalar("2.5"), .scalar("-3e30"), .scalar("4"), .scalar("5.75")],
            [.scalar("\"x\""), .scalar("1.5"), .scalar("true"), .scalar("2.5"), .scalar("null"), .scalar("3")],
        ]
        var node = Node.array(leaves.map(Node.array))
        for _ in 1 ... 13 {
            let text = minified(node)
            let document = try JSONDocument(reading: text)
            let mutable = MutableJSONDocument(copying: document)
            #expect(try mutable.jsonString() == text)
            for (options, unit) in [(JSONWriteOptions.pretty, "    "), (.prettyTwoSpaces, "  "), (.prettyTabs, "\t")] {
                let expected = indented(node, unit)
                #expect(try document.jsonString(options: options) == expected)
                #expect(try mutable.jsonString(options: options) == expected)
            }
            node = .array([.scalar("7.5"), node, .scalar("8")])
        }
    }

    @Test
    func longArraysOfNumbers() throws {
        let values = (0 ..< 20000).map { $0 % 3 == 0 ? "\($0)" : "\(Double($0) / 7)" }
        let text = "[" + values.joined(separator: ",") + "]"
        let document = try JSONDocument(reading: text)
        let mutable = MutableJSONDocument(copying: document)
        #expect(try document.jsonString() == text)
        #expect(try mutable.jsonString() == text)
        let pretty = "[\n" + values.map { "    " + $0 }.joined(separator: ",\n") + "\n]"
        #expect(try document.jsonString(options: .pretty) == pretty)
        #expect(try mutable.jsonString(options: .pretty) == pretty)
        let nested = "{\"a\":[" + text + "," + text + "]}"
        #expect(try JSONDocument(reading: nested).jsonString() == nested)
        #expect(try JSONDocument(reading: text).jsonString(options: .singlePrecision) == (try JSONDocument(reading: try document.jsonString(options: .singlePrecision)).jsonString(options: .singlePrecision)))
    }

    @Test
    func floatFormatsInLongArrays() throws {
        let values = (0 ..< 2000).map { Double($0) / 7 }
        let text = "[" + values.map { "\($0)" }.joined(separator: ",") + "]"
        let document = try JSONDocument(reading: text)
        let mutable = MutableJSONDocument(copying: document)
        for options: JSONWriteOptions in [.singlePrecision, .fixedPrecision(3)] {
            let each = try values.map { try write("\($0)", options) }
            let expected = "[" + each.joined(separator: ",") + "]"
            #expect(try document.jsonString(options: options) == expected)
            #expect(try mutable.jsonString(options: options) == expected)
            let pretty = "[\n" + each.map { "    " + $0 }.joined(separator: ",\n") + "\n]"
            #expect(try document.jsonString(options: [options, .pretty]) == pretty)
            #expect(try mutable.jsonString(options: [options, .pretty]) == pretty)
        }
    }

    @Test
    func shortArraysOfNumbersInMutableDocuments() throws {
        let text = "[[0.1,-2.5],[3,-4],[1e30,5e-30],[0.25],{\"a\":[1.5,2.5,3.5]},[6.02214076e23,-0.0]]"
        let document = try JSONDocument(reading: text)
        let mutable = MutableJSONDocument(copying: document)
        for options: JSONWriteOptions in [[], .escapeUnicode, .escapeSlashes, .singlePrecision, .fixedPrecision(3), .pretty, [.pretty, .fixedPrecision(3)]] {
            #expect(try mutable.jsonString(options: options) == document.jsonString(options: options))
        }
        #expect(try mutable.jsonString() == text)
        let extremes = "[[1e300,5e-324],[-1.7976931348623157e308,2.2250738585072014e-308]]"
        #expect(try MutableJSONDocument(copying: JSONDocument(reading: extremes)).jsonString() == extremes)
        let nonFinite = "[[1.5,NaN],[Infinity,2.5]]"
        let copy = try MutableJSONDocument(copying: JSONDocument(reading: nonFinite, options: .allowInfAndNaN))
        #expect {
            try copy.jsonString()
        } throws: { error in
            (error as? JSONWriteError)?.code == .nanOrInf
        }
        #expect(try copy.jsonString(options: .allowInfAndNaN) == nonFinite)
        #expect(try copy.jsonString(options: .infAndNaNAsNull) == "[[1.5,null],[null,2.5]]")
    }

    @Test
    func infAndNaNInArraysOfNumbers() throws {
        let text = "[1,2,3,4,NaN,6,7,8,9]"
        for pretty in [false, true] {
            let options: JSONWriteOptions = pretty ? .pretty : []
            #expect {
                try write(text, read: .allowInfAndNaN, options)
            } throws: { error in
                (error as? JSONWriteError)?.code == .nanOrInf
            }
            #expect {
                try MutableJSONDocument(copying: JSONDocument(reading: text, options: .allowInfAndNaN)).jsonString(options: options)
            } throws: { error in
                (error as? JSONWriteError)?.code == .nanOrInf
            }
        }
        #expect(try write(text, read: .allowInfAndNaN, .allowInfAndNaN) == text)
        #expect(try write(text, read: .allowInfAndNaN, .infAndNaNAsNull) == "[1,2,3,4,null,6,7,8,9]")
    }

    @Test
    func floatFormats() throws {
        #expect(try write("[0.1,3.141592653589793,1e30]", .singlePrecision) == "[0.1,3.1415927,1e30]")
        #expect(try write("[0.1,3.141592653589793,2.5,100.0]", .fixedPrecision(2)) == "[0.1,3.14,2.5,100.0]")
        #expect(try write("[1.23456789,0.000001234]", .fixedPrecision(5)) == "[1.23457,0.0]")
        #expect(try write("12345.678", .fixedPrecision(1)) == "12345.7")
    }

    @Test
    func rawValues() throws {
        #expect(try write("[1.50,1e999,-0.0e0]", read: .numberAsRaw) == "[1.50,1e999,-0.0e0]")
    }

    @Test
    func writeIntoBuffer() throws {
        let document = try JSONDocument(reading: #"{"a":[1,2,3],"b":"text"}"#)
        let expected = Array(#"{"a":[1,2,3],"b":"text"}"#.utf8)
        try document.withUnsafeDocument { unsafe in
            let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 256, alignment: 1)
            defer { buffer.deallocate() }
            let count = try unsafe.write(into: buffer)
            #expect(Array(buffer[0 ..< count]) == expected)
            #expect(buffer[count] == 0)

            let small = UnsafeMutableRawBufferPointer(rebasing: buffer[0 ..< 8])
            #expect {
                try unsafe.write(into: small)
            } throws: { error in
                (error as? JSONWriteError)?.code == .memoryAllocation
            }

            let allocated = try unsafe.write(options: .pretty)
            defer { JSONAllocator.default.free(nil, allocated.baseAddress) }
            #expect(String(decoding: allocated, as: UTF8.self) == (try document.jsonString(options: .pretty)))
            #expect(allocated.baseAddress?[allocated.count] == 0)
        }
    }

    @Test
    func writeNumber() throws {
        func text(_ json: String) throws -> String? {
            try JSONDocument(reading: json, options: .allowInfAndNaN).withUnsafeDocument { document in
                var bytes = [UInt8](repeating: 0, count: 40)
                let count = bytes.withUnsafeMutableBytes { document.root.writeNumber(into: $0) }
                return count.map { String(decoding: bytes[0 ..< $0], as: UTF8.self) }
            }
        }
        #expect(try text("123") == "123")
        #expect(try text("-123") == "-123")
        #expect(try text("1.5e300") == "1.5e300")
        #expect(try text("-1.7976931348623157e308") == "-1.7976931348623157e308")
        #expect(try text("NaN") == "NaN")
        #expect(try text("-Infinity") == "-Infinity")
        #expect(try text("\"1\"") == nil)
    }

    @Test
    func writeToFile() throws {
        let path = NSTemporaryDirectory() + "tjson-\(UUID().uuidString).json"
        defer { try? FileManager.default.removeItem(atPath: path) }
        let document = try JSONDocument(reading: #"{"list":[1,2,3],"text":"é"}"#)
        try document.write(toFile: path, options: .pretty)
        let written = try #require(FileManager.default.contents(atPath: path))
        #expect(String(decoding: written, as: UTF8.self) == (try document.jsonString(options: .pretty)))

        #expect {
            try document.write(toFile: NSTemporaryDirectory() + "missing-\(UUID().uuidString)/out.json")
        } throws: { error in
            (error as? JSONWriteError)?.code == .fileOpen
        }
    }

    @Test
    func subvalueAndRoundTrip() throws {
        let text = #"{"a":{"b":[1,2,{"c":"d"}]},"e":[[],{}],"f":-1.25e-9}"#
        let document = try JSONDocument(reading: text)
        #expect(try document.root["a"]?["b"]?.jsonString() == #"[1,2,{"c":"d"}]"#)
        #expect(try document.root["a"]?["b"]?[2]?.jsonString(options: .prettyTwoSpaces) == "{\n  \"c\": \"d\"\n}")
        #expect(try document.root["f"]?.jsonString() == "-1.25e-9")
        for options in [[], .pretty, .prettyTwoSpaces, .prettyTabs, [.pretty, .newlineAtEnd]] as [JSONWriteOptions] {
            let rewritten = try JSONDocument(reading: try document.jsonString(options: options))
            #expect(try rewritten.jsonString() == text)
        }
    }
}
