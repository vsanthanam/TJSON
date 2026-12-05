import Foundation
import Testing
import TJSON

@Suite
struct ExtrasTests {

    func temporaryPath(_ name: String) -> String {
        FileManager.default.temporaryDirectory.appendingPathComponent("tjson-\(UUID().uuidString)-\(name)").path
    }

    @Test
    func version() {
        #expect(YYJSONVersion.string == "0.13.0")
        #expect(YYJSONVersion.string == "\(YYJSONVersion.major).\(YYJSONVersion.minor).\(YYJSONVersion.patch)")
        #expect(YYJSONVersion.hex == UInt32(YYJSONVersion.major << 16 | YYJSONVersion.minor << 8 | YYJSONVersion.patch))
    }

    @Test
    func files() throws {
        let path = temporaryPath("files.json")
        defer { try? FileManager.default.removeItem(atPath: path) }
        let text = #"{"a":[1,2.5,"s"],"b":{"c":null}}"#
        try JSONDocument(reading: text).write(toFile: path, options: .pretty)
        let document = try JSONDocument(contentsOfFile: path)
        #expect(try document.jsonString() == text)
        #expect(try String(contentsOfFile: path, encoding: .utf8) == (try document.jsonString(options: .pretty)))

        try MutableJSONDocument(copying: document).write(toFile: path)
        #expect(try String(contentsOfFile: path, encoding: .utf8) == text)
        try MutableJSONDocument(copying: document).root?["a"]?.write(toFile: path)
        #expect(try JSONDocument(contentsOfFile: path).jsonString() == #"[1,2.5,"s"]"#)

        #expect {
            try JSONDocument(contentsOfFile: path + ".missing")
        } throws: { error in
            (error as? JSONReadError)?.code == .fileOpen
        }
        try "[1,".write(toFile: path, atomically: false, encoding: .utf8)
        #expect {
            try JSONDocument(contentsOfFile: path)
        } throws: { error in
            (error as? JSONReadError)?.code == .unexpectedEnd
        }
        try "".write(toFile: path, atomically: false, encoding: .utf8)
        #expect {
            try JSONDocument(contentsOfFile: path)
        } throws: { error in
            (error as? JSONReadError)?.code == .invalidParameter
        }
        try " \n".write(toFile: path, atomically: false, encoding: .utf8)
        #expect {
            try JSONDocument(contentsOfFile: path)
        } throws: { error in
            (error as? JSONReadError)?.code == .emptyContent
        }
        #expect {
            try JSONDocument(reading: "1").write(toFile: path + "/nope/x.json")
        } throws: { error in
            (error as? JSONWriteError)?.code == .fileOpen
        }
    }

    @Test
    func fileStreams() throws {
        let path = temporaryPath("streams.json")
        defer { try? FileManager.default.removeItem(atPath: path) }
        let source = try readUnmanaged(#"[{"k":"v"},2]"#)
        defer { source.free() }
        let mutable = try #require(UnsafeMutableJSONDocument.make(copying: source))
        defer { mutable.free() }

        let output = try #require(fopen(path, "wb"))
        try source.write(to: output)
        try source.root.write(to: output, options: .newlineAtEnd)
        try mutable.write(to: output)
        try #require(mutable.root).write(to: output)
        fclose(output)
        #expect(try String(contentsOfFile: path, encoding: .utf8) == #"[{"k":"v"},2][{"k":"v"},2]\#n[{"k":"v"},2][{"k":"v"},2]"#)

        try #"  {"stream":true}  "#.write(toFile: path, atomically: false, encoding: .utf8)
        let input = try #require(fopen(path, "rb"))
        defer { fclose(input) }
        #expect(fgetc(input) == 0x20)
        let document = try UnsafeJSONDocument.read(from: input)
        defer { document.free() }
        #expect(try document.jsonString() == #"{"stream":true}"#)
        #expect(document.readSize == 18)
    }

    @Test
    func locations() throws {
        let text = "[1,\n  x]"
        #expect {
            try JSONDocument(reading: text)
        } throws: { error in
            guard let error = error as? JSONReadError, let location = error.location(in: text) else { return false }
            return error.position == 6 && location.line == 2 && location.column == 3 && location.characterIndex == 6
                && location.description == "line 2, column 3"
        }
        let unicode = "[\"é😀\",\n\"日本\", ?]"
        #expect {
            try JSONDocument(reading: unicode)
        } throws: { error in
            guard let error = error as? JSONReadError, let location = error.location(in: unicode) else { return false }
            return error.position == 21 && location.line == 2 && location.column == 7 && location.characterIndex == 13
        }
        #expect(JSONTextLocation(byteOffset: 0, in: "abc") == JSONTextLocation(byteOffset: 0, in: "xyz"))
        #expect(JSONTextLocation(byteOffset: 3, in: "abc")?.column == 4)
        #expect(JSONTextLocation(byteOffset: 4, in: "abc") == nil)
        #expect(JSONTextLocation(byteOffset: -1, in: "abc") == nil)
        #expect(JSONTextLocation(byteOffset: 2, in: "a\n")?.line == 2)
    }

    @Test
    func numbers() throws {
        #expect(try JSONNumber(parsing: "123") == .unsignedInteger(123))
        #expect(try JSONNumber(parsing: "-5") == .signedInteger(-5))
        #expect(try JSONNumber(parsing: "1.5e3") == .real(1500))
        #expect(try JSONNumber(parsing: "18446744073709551615") == .unsignedInteger(.max))
        #expect(try JSONNumber(parsing: "18446744073709551616") == .real(18_446_744_073_709_551_616))
        #expect(try JSONNumber(parsing: "-9223372036854775808") == .signedInteger(.min))
        #expect(try JSONNumber(parsing: "123456789012345678901234567890", options: .bignumAsRaw) == .raw("123456789012345678901234567890"))
        #expect(try JSONNumber(parsing: "1.25", options: .numberAsRaw) == .raw("1.25"))
        #expect(try JSONNumber(parsing: "Infinity", options: .allowInfAndNaN) == .real(.infinity))
        #expect(try JSONNumber(parsing: "0x1F", options: .allowExtendedNumbers) == .unsignedInteger(31))
        for text in ["", "abc", "1.", "01", "+1", "Infinity", "12abc", "1 "] {
            #expect(throws: JSONReadError.self) {
                try JSONNumber(parsing: text)
            }
        }
        let prefix = try Array("12abc".utf8CString).withUnsafeBufferPointer { buffer in
            try buffer.withMemoryRebound(to: UInt8.self) { try JSONNumber.read(from: $0.baseAddress!) }
        }
        #expect(prefix.number == .unsignedInteger(12))
        #expect(prefix.byteCount == 2)

        let document = try #require(UnsafeMutableJSONDocument.make())
        defer { document.free() }
        let value = try #require(document.makeNull())
        let consumed = try Array("-2.5e-1,".utf8CString).withUnsafeBufferPointer { buffer in
            try buffer.withMemoryRebound(to: UInt8.self) { try value.setNumber(parsing: $0.baseAddress!) }
        }
        #expect(consumed == 7)
        #expect(value.real == -0.25)
    }

    @Test
    func memoryUsage() throws {
        #expect(UnsafeJSONDocument.maximumMemoryUsage(forInputLength: 100) == 100 * 13 + 256)
        #expect(UnsafeJSONDocument.maximumMemoryUsage(forInputLength: 100, inPlace: true) == 100 * 12 + 256)
        #expect(UnsafeJSONDocument.maximumMemoryUsage(forInputLength: 10, options: .stopWhenDone) == 256 * 13 + 256)
        #expect(UnsafeJSONDocument.maximumMemoryUsage(forInputLength: .max) == 0)

        let text = Array(#"{"values":[1,2,3,4,5,6,7,8,9,10],"name":"pool"}"#.utf8)
        let size = UnsafeJSONDocument.maximumMemoryUsage(forInputLength: text.count)
        let memory = UnsafeMutableRawBufferPointer.allocate(byteCount: size, alignment: 16)
        defer { memory.deallocate() }
        let allocator = try #require(JSONAllocator.pool(buffer: memory))
        let document = try text.withUnsafeBytes { try UnsafeJSONDocument.read($0, allocator: allocator) }
        #expect(document.root["name"]?.string == "pool")
        document.free()
    }

    @Test
    func inPlaceSetters() throws {
        let document = try readUnmanaged(#"[1,"a",{"k":2},[3],4.5,"s"]"#)
        defer { document.free() }
        let root = document.root
        #expect(try unwrap(root[0]).set(true))
        #expect(try unwrap(root[1]).set(3.5))
        #expect(try unwrap(root[2]).set(1) == false)
        #expect(try unwrap(root[3]).setNull() == false)
        #expect(root.set(false) == false)
        #expect(try unwrap(root[2]?["k"]).set(Int64(-2)))
        #expect(try unwrap(root[4]).setFixedPrecision(3))
        #expect(try unwrap(root[5]).setStringNeedsNoEscaping(true))
        #expect(try unwrap(root[5]).subtype == .noEscape)
        #expect(try unwrap(root[0]).setFixedPrecision(3) == false)
        #expect(try unwrap(root[0]).setStringNeedsNoEscaping(true) == false)
        #expect(try document.jsonString() == #"[true,3.5,{"k":-2},[3],4.5,"s"]"#)
        #expect(try unwrap(root[0]).set(UInt64.max))
        #expect(try unwrap(root[1]).setNull())
        #expect(try unwrap(root[4]).set(Float(0.1)))
        #expect(try unwrap(root[5]).set(7))
        #expect(try document.jsonString() == #"[18446744073709551615,null,{"k":-2},[3],0.1,7]"#)

        let bytes = Array("te\"xt".utf8)
        let first = try unwrap(root[0])
        let second = try unwrap(root[1])
        let third = try unwrap(root[2])
        let results = bytes.withUnsafeBufferPointer { buffer in
            (first.set(utf8NoCopy: buffer), second.set(rawUTF8NoCopy: buffer), third.set(utf8NoCopy: buffer), try? document.jsonString())
        }
        #expect(results.0)
        #expect(results.1)
        #expect(!results.2)
        #expect(results.3 == #"["te\"xt",te"xt,{"k":-2},[3],0.1,7]"#)
    }

    @Test
    func unmanagedEquality() throws {
        let first = try readUnmanaged(#"{"a":[1,{"b":null}],"c":"d"}"#)
        defer { first.free() }
        let second = try readUnmanaged(#"{"c":"d","a":[1,{"b":null}]}"#)
        defer { second.free() }
        #expect(first.root.isEqual(to: second.root))
        #expect(!first.root.isEqual(to: try unwrap(second.root["a"])))
        #expect(try unwrap(first.root["a"]).isEqual(to: try unwrap(second.root["a"])))
    }
}
