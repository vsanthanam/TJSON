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
