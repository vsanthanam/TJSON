import Foundation
import Testing
import TJSON

private func withBytes<Result>(_ text: String, _ body: (UnsafeBufferPointer<UInt8>) throws -> Result) rethrows -> Result {
    var text = text
    return try text.withUTF8(body)
}

@Suite
struct HelperTests {

    @Test
    func objectAddHelpersWithLiteralKeys() throws {
        let document = try unwrap(UnsafeMutableJSONDocument.make())
        defer { document.free() }
        let object = try unwrap(document.makeObject())
        document.root = object.value
        #expect(object.addNull(forKey: "null", in: document))
        #expect(object.addBool(true, forKey: "yes", in: document))
        #expect(object.addBool(false, forKey: "no", in: document))
        #expect(object.addUnsignedInteger(.max, forKey: "unsigned", in: document))
        #expect(object.addInteger(.min, forKey: "signed", in: document))
        #expect(object.addReal(0.25, forKey: "double", in: document))
        #expect(object.addReal(Float(0.1), forKey: "float", in: document))
        #expect(object.addString("literal" as StaticString, forKey: "static", in: document))
        #expect(object.addString("literal", forKey: "inferred", in: document))
        let copied = String(repeating: "x", count: 3)
        #expect(object.addString(copied, forKey: "copied", in: document))
        let array = try unwrap(object.addArray(forKey: "array", in: document))
        let nested = try unwrap(object.addObject(forKey: "object", in: document))
        #expect(array.appendUnsignedInteger(1, in: document))
        #expect(nested.addNull(forKey: "inner", in: document))
        #expect(object.add(try unwrap(document.makeBool(true)), forKey: "value", in: document))
        #expect(try document.jsonString() == #"{"null":null,"yes":true,"no":false,"unsigned":18446744073709551615,"signed":-9223372036854775808,"double":0.25,"float":0.1,"static":"literal","inferred":"literal","copied":"xxx","array":[1],"object":{"inner":null},"value":true}"#)
        #expect(object.count == 13)
        #expect(object["float"]?.double == Double(Float(0.1)))
        #expect(object["static"]?.subtype == .noEscape)
        #expect(object["inferred"]?.subtype == JSONSubtype.none)
        #expect(object["copied"]?.subtype == JSONSubtype.none)

        var iterator = object.makeIterator()
        var keySubtypes: [JSONSubtype] = []
        while let pair = iterator.next() {
            keySubtypes.append(pair.key.subtype)
        }
        #expect(keySubtypes.allSatisfy { $0 == .noEscape })
    }

    @Test
    func literalKeysThatNeedEscapingAreNotMarked() throws {
        let document = try unwrap(UnsafeMutableJSONDocument.make())
        defer { document.free() }
        let object = try unwrap(document.makeObject())
        document.root = object.value
        #expect(object.addNull(forKey: "quo\"te", in: document))
        #expect(object.addNull(forKey: "caf\u{E9}", in: document))
        #expect(object.addNull(forKey: "this-key-is-thirty-three-bytes-ab", in: document))
        #expect(object.addNull(forKey: "exactly-thirty-two-bytes-long-ab", in: document))
        #expect(object.addString("tab\t", forKey: "clean", in: document))
        var subtypes: [JSONSubtype] = []
        var iterator = object.makeIterator()
        while let pair = iterator.next() {
            subtypes.append(pair.key.subtype)
        }
        #expect(subtypes == [JSONSubtype.none, JSONSubtype.none, JSONSubtype.none, .noEscape, .noEscape])
        #expect(object["clean"]?.subtype == JSONSubtype.none)
        #expect(try document.jsonString() == #"{"quo\"te":null,"café":null,"this-key-is-thirty-three-bytes-ab":null,"exactly-thirty-two-bytes-long-ab":null,"clean":"tab\t"}"#)
    }

    @Test
    func objectAddHelpersWithRuntimeKeys() throws {
        let document = try unwrap(UnsafeMutableJSONDocument.make())
        defer { document.free() }
        let object = try unwrap(document.makeObject())
        document.root = object.value
        for index in 0 ..< 3 {
            let key = "key\(index)"
            #expect(object.addInteger(Int64(index), forKey: key, in: document))
        }
        let runtime = "dyn" + String(3)
        #expect(object.addNull(forKey: runtime, in: document))
        #expect(object.addBool(true, forKey: runtime, in: document))
        #expect(object.addUnsignedInteger(7, forKey: runtime, in: document))
        #expect(object.addReal(1.5, forKey: runtime, in: document))
        #expect(object.addReal(Float(2.5), forKey: runtime, in: document))
        #expect(object.addString("lit", forKey: runtime, in: document))
        #expect(object.addString(runtime, forKey: runtime, in: document))
        #expect(object.addArray(forKey: runtime, in: document) != nil)
        #expect(object.addObject(forKey: runtime, in: document) != nil)
        #expect(object.add(try unwrap(document.makeNull()), forKey: runtime, in: document))
        #expect(try document.jsonString() == #"{"key0":0,"key1":1,"key2":2,"dyn3":null,"dyn3":true,"dyn3":7,"dyn3":1.5,"dyn3":2.5,"dyn3":"lit","dyn3":"dyn3","dyn3":[],"dyn3":{},"dyn3":null}"#)
        var iterator = object.makeIterator()
        while let pair = iterator.next() {
            #expect(pair.key.subtype == JSONSubtype.none)
        }

        try withBytes("bytes") { key throws in
            try withBytes("payload") { payload throws in
                let other = try unwrap(document.makeObject())
                #expect(other.addNull(forUTF8KeyNoCopy: key, in: document))
                #expect(other.addBool(false, forUTF8KeyNoCopy: key, in: document))
                #expect(other.addUnsignedInteger(1, forUTF8KeyNoCopy: key, in: document))
                #expect(other.addInteger(-1, forUTF8KeyNoCopy: key, in: document))
                #expect(other.addReal(0.5, forUTF8KeyNoCopy: key, in: document))
                #expect(other.addReal(Float(0.5), forUTF8KeyNoCopy: key, in: document))
                #expect(other.addString("s", forUTF8KeyNoCopy: key, in: document))
                #expect(other.addString(runtime, forUTF8KeyNoCopy: key, in: document))
                #expect(other.addString(utf8: payload, forUTF8KeyNoCopy: key, in: document))
                #expect(other.addString(utf8NoCopy: payload, forUTF8KeyNoCopy: key, in: document))
                #expect(other.addString(utf8: payload, forKey: "k", in: document))
                #expect(other.addString(utf8NoCopy: payload, forKey: "k", in: document))
                #expect(other.addString(utf8: payload, forKey: runtime, in: document))
                #expect(other.addString(utf8NoCopy: payload, forKey: runtime, in: document))
                #expect(other.addArray(forUTF8KeyNoCopy: key, in: document) != nil)
                #expect(other.addObject(forUTF8KeyNoCopy: key, in: document) != nil)
                #expect(other.add(try unwrap(document.makeNull()), forUTF8KeyNoCopy: key, in: document))
                #expect(try other.value.jsonString() == #"{"bytes":null,"bytes":false,"bytes":1,"bytes":-1,"bytes":0.5,"bytes":0.5,"bytes":"s","bytes":"dyn3","bytes":"payload","bytes":"payload","k":"payload","k":"payload","dyn3":"payload","dyn3":"payload","bytes":[],"bytes":{},"bytes":null}"#)
            }
        }
    }

    @Test
    func emptyKeysAndValues() throws {
        let document = try unwrap(UnsafeMutableJSONDocument.make())
        defer { document.free() }
        let object = try unwrap(document.makeObject())
        let empty = UnsafeBufferPointer<UInt8>(start: nil, count: 0)
        #expect(object.addNull(forUTF8KeyNoCopy: empty, in: document))
        #expect(object.addString(utf8: empty, forUTF8KeyNoCopy: empty, in: document))
        #expect(object.addString(utf8NoCopy: empty, forKey: "", in: document))
        #expect(object.addString("", forKey: String(), in: document))
        #expect(try object.value.jsonString() == #"{"":null,"":"","":"","":""}"#)
        #expect(object[utf8: empty]?.isNull == true)
        let array = try unwrap(document.makeArray())
        #expect(array.appendString(utf8: empty, in: document))
        #expect(array.appendString(utf8NoCopy: empty, in: document))
        #expect(array.appendString("", in: document))
        #expect(array.appendString(String(), in: document))
        #expect(try array.value.jsonString() == #"["","","",""]"#)
    }

    @Test
    func arrayAppendHelpers() throws {
        let document = try unwrap(UnsafeMutableJSONDocument.make())
        defer { document.free() }
        let array = try unwrap(document.makeArray())
        document.root = array.value
        #expect(array.appendNull(in: document))
        #expect(array.appendBool(true, in: document))
        #expect(array.appendUnsignedInteger(42, in: document))
        #expect(array.appendInteger(-42, in: document))
        #expect(array.appendReal(1.5, in: document))
        #expect(array.appendReal(Float(0.1), in: document))
        #expect(array.appendString("literal", in: document))
        let runtime = "run" + "time"
        #expect(array.appendString(runtime, in: document))
        try withBytes("bytes") { bytes throws in
            #expect(array.appendString(utf8: bytes, in: document))
            #expect(array.appendString(utf8NoCopy: bytes, in: document))
            let inner = try unwrap(array.appendArray(in: document))
            let object = try unwrap(array.appendObject(in: document))
            #expect(inner.appendNull(in: document))
            #expect(object.addBool(false, forKey: "k", in: document))
            #expect(try document.jsonString() == #"[null,true,42,-42,1.5,0.1,"literal","runtime","bytes","bytes",[null],{"k":false}]"#)
        }
        #expect(array.count == 12)
        #expect(array[6]?.subtype == .noEscape)
        #expect(array[7]?.subtype == JSONSubtype.none)
        #expect(array[3]?.isSignedInteger == true)
        #expect(array[2]?.isUnsignedInteger == true)
    }

    @Test
    func copiedStringsOutliveTheirSource() throws {
        let document = try unwrap(UnsafeMutableJSONDocument.make())
        defer { document.free() }
        let object = try unwrap(document.makeObject())
        let array = try unwrap(document.makeArray())
        let value = try unwrap(document.makeNull())
        do {
            let storage = UnsafeMutableBufferPointer<UInt8>.allocate(capacity: 4)
            defer { storage.deallocate() }
            _ = storage.initialize(from: Array("abcd".utf8))
            let bytes = UnsafeBufferPointer(storage)
            #expect(object.addString(utf8: bytes, forKey: String(decoding: bytes, as: UTF8.self), in: document))
            #expect(array.appendString(utf8: bytes, in: document))
            #expect(value.set(utf8: bytes, in: document))
            storage.update(repeating: 0x7A)
        }
        #expect(try object.value.jsonString() == #"{"abcd":"abcd"}"#)
        #expect(try array.value.jsonString() == #"["abcd"]"#)
        #expect(value.string == "abcd")
        #expect(value.set("replaced", in: document))
        #expect(value.string == "replaced")
        #expect(value.utf8?.count == 8)
    }

    @Test
    func keyOperationsWithBytes() throws {
        let document = try unwrap(UnsafeMutableJSONDocument.make())
        defer { document.free() }
        let object = try unwrap(document.makeObject())
        document.root = object.value
        for index in 0 ..< 6 {
            #expect(object.addInteger(Int64(index), forKey: "k\(index)", in: document))
        }
        try withBytes("k3") { key throws in
            #expect(object[utf8: key]?.int64 == 3)
            var iterator = object.makeIterator()
            let found = iterator.value(forUTF8Key: key)
            #expect(found?.int64 == 3)
            try withBytes("k1") { earlier throws in
                let wrapped = iterator.value(forUTF8Key: earlier)
                #expect(wrapped?.int64 == 1)
            }
            try withBytes("missing") { missing throws in
                let absent = iterator.value(forUTF8Key: missing)
                #expect(absent == nil)
                #expect(object[utf8: missing] == nil)
                #expect(object.removeValue(forUTF8Key: missing) == nil)
                #expect(!object.renameKey(utf8: missing, to: key, in: document))
            }
            try withBytes("renamed") { renamed throws in
                #expect(object.renameKey(utf8: key, to: renamed, in: document))
                #expect(object[utf8: renamed]?.int64 == 3)
                #expect(object[utf8: key] == nil)
            }
            #expect(object.removeValue(forUTF8Key: key) == nil)
        }
        try withBytes("k0") { key throws in
            #expect(object.removeValue(forUTF8Key: key)?.int64 == 0)
        }
        let keyValue = try unwrap(document.makeString("k5"))
        #expect(object.removeValue(forKey: keyValue)?.int64 == 5)
        #expect(object.removeValue(forKey: keyValue) == nil)
        #expect(object.removeValue(forKey: try unwrap(document.makeNull())) == nil)
        #expect(try document.jsonString() == #"{"k1":1,"k2":2,"renamed":3,"k4":4}"#)
    }

    @Test
    func builders() throws {
        let document = try unwrap(UnsafeMutableJSONDocument.make())
        defer { document.free() }
        try withBytes("one") { one throws in
            try withBytes("two\"") { two throws in
                let strings = [one, two]
                let copied = try unwrap(strings.withUnsafeBufferPointer { document.makeArray(utf8: $0) })
                let referenced = try unwrap(strings.withUnsafeBufferPointer { document.makeArray(utf8NoCopy: $0) })
                #expect(try copied.value.jsonString() == #"["one","two\""]"#)
                #expect(try referenced.value.jsonString() == #"["one","two\""]"#)
                #expect(copied[0]?.utf8?.baseAddress != one.baseAddress)
                #expect(referenced[0]?.utf8?.baseAddress == one.baseAddress)
                let pairs = [(key: one, value: two), (key: two, value: one)]
                let object = try unwrap(pairs.withUnsafeBufferPointer { document.makeObject(utf8NoCopy: $0) })
                #expect(try object.value.jsonString() == #"{"one":"two\"","two\"":"one"}"#)
                #expect(object["one"]?.utf8?.baseAddress == two.baseAddress)
                let raw = try unwrap(document.makeRaw(utf8: one))
                #expect(raw.isRaw)
                #expect(raw.rawUTF8?.baseAddress != one.baseAddress)
                #expect(try raw.jsonString() == "one")
            }
        }
        let none: [UnsafeBufferPointer<UInt8>] = []
        #expect(none.withUnsafeBufferPointer { document.makeArray(utf8: $0) }?.count == 0)
        #expect(none.withUnsafeBufferPointer { document.makeArray(utf8NoCopy: $0) }?.count == 0)
        let noPairs: [(key: UnsafeBufferPointer<UInt8>, value: UnsafeBufferPointer<UInt8>)] = []
        #expect(noPairs.withUnsafeBufferPointer { document.makeObject(utf8NoCopy: $0) }?.count == 0)
    }

    @Test
    func uncheckedAccessors() throws {
        let document = try unwrap(UnsafeMutableJSONDocument.make())
        defer { document.free() }
        let unsigned = try unwrap(document.makeUnsignedInteger(.max))
        let signed = try unwrap(document.makeInteger(-1))
        let real = try unwrap(document.makeReal(-2.5))
        #expect(unsigned.uncheckedUInt64 == .max)
        #expect(unsigned.uncheckedInt64 == -1)
        #expect(signed.uncheckedInt64 == -1)
        #expect(signed.uncheckedUInt64 == .max)
        #expect(real.uncheckedReal == -2.5)
        #expect(unsigned.int64 == nil)
        #expect(signed.uint64 == nil)
    }

    @Test
    func typedPointerGetters() throws {
        let document = try readUnmanaged(#"{"flag":true,"big":18446744073709551615,"neg":-7,"small":7,"real":1.5,"text":"hé","list":[1,2.5,"x"],"a/b":{"~":null}}"#)
        defer { document.free() }
        let root = document.root
        #expect(root.bool(atPointer: "/flag") == true)
        #expect(root.bool(atPointer: "/small") == nil)
        #expect(root.uint64(atPointer: "/big") == .max)
        #expect(root.int64(atPointer: "/big") == nil)
        #expect(root.int64(atPointer: "/neg") == -7)
        #expect(root.uint64(atPointer: "/neg") == nil)
        #expect(root.uint64(atPointer: "/small") == 7)
        #expect(root.int64(atPointer: "/small") == 7)
        #expect(root.uint64(atPointer: "/real") == nil)
        #expect(root.real(atPointer: "/real") == 1.5)
        #expect(root.real(atPointer: "/small") == nil)
        #expect(root.double(atPointer: "/small") == 7)
        #expect(root.double(atPointer: "/neg") == -7)
        #expect(root.double(atPointer: "/list/1") == 2.5)
        #expect(root.double(atPointer: "/text") == nil)
        #expect(root.string(atPointer: "/text") == "h\u{E9}")
        #expect(root.utf8(atPointer: "/text").map(Array.init) == [0x68, 0xC3, 0xA9])
        #expect(root.string(atPointer: "/list/2") == "x")
        #expect(root.string(atPointer: "/list/0") == nil)
        #expect(root.utf8(atPointer: "/missing") == nil)
        #expect(root.bool(atPointer: "/a~1b/~0") == nil)
        #expect(root.value(atPointer: "/a~1b/~0")?.isNull == true)
        #expect(root.bool(atPointer: "no-slash") == nil)
    }

    @Test
    func byteBufferPointers() throws {
        let document = try readUnmanaged(#"{"a":{"b":[10,20]},"":1}"#)
        defer { document.free() }
        let root = document.root
        try withBytes("/a/b/1") { pointer throws in
            #expect(root.value(atUTF8Pointer: pointer)?.uint64 == 20)
            #expect(document.value(atUTF8Pointer: pointer)?.uint64 == 20)
            #expect(try root.resolve(utf8Pointer: pointer).uint64 == 20)
            #expect(try document.resolve(utf8Pointer: pointer).uint64 == 20)
        }
        let empty = UnsafeBufferPointer<UInt8>(start: nil, count: 0)
        #expect(root.value(atUTF8Pointer: empty)?.isObject == true)
        #expect(try document.resolve(utf8Pointer: empty).isObject)
        try withBytes("/") { pointer throws in
            #expect(root.value(atUTF8Pointer: pointer)?.uint64 == 1)
        }
        try withBytes("/a/x") { pointer throws in
            #expect(root.value(atUTF8Pointer: pointer) == nil)
            #expect {
                try root.resolve(utf8Pointer: pointer)
            } throws: { error in
                guard let error = error as? JSONPointerError else { return false }
                return error.code == .resolve && error.position == 3
            }
        }
        try withBytes("a") { pointer throws in
            #expect {
                try document.resolve(utf8Pointer: pointer)
            } throws: { error in
                guard let error = error as? JSONPointerError else { return false }
                return error.code == .syntax && error.position == 0
            }
        }
    }

    @Test
    func mutableByteBufferPointersAndContext() throws {
        let source = try readUnmanaged(#"{"list":[1,2,3],"obj":{"x":1,"y":2}}"#)
        defer { source.free() }
        let document = try unwrap(UnsafeMutableJSONDocument.make(copying: source))
        defer { document.free() }
        let root = try unwrap(document.root)

        try withBytes("/list/1") { pointer throws in
            var context = UnsafeJSONPointerContext()
            #expect(root.value(atUTF8Pointer: pointer, context: &context)?.uint64 == 2)
            #expect(context.container?.isArray == true)
            #expect(context.previous?.uint64 == 1)
            #expect(context.removed == nil)
            #expect(try document.resolve(utf8Pointer: pointer, context: &context).uint64 == 2)
            let replaced = context.replace(with: try unwrap(document.makeString("two")))
            #expect(replaced)
            #expect(context.removed?.uint64 == 2)
            #expect(try document.jsonString() == #"{"list":[1,"two",3],"obj":{"x":1,"y":2}}"#)
        }
        try withBytes("/list/-") { pointer throws in
            var context = UnsafeJSONPointerContext()
            try root.add(try unwrap(document.makeUnsignedInteger(4)), atUTF8Pointer: pointer, in: document, context: &context)
            #expect(context.container?.count == 4)
            try document.add(try unwrap(document.makeUnsignedInteger(5)), atUTF8Pointer: pointer)
        }
        try withBytes("/obj/y") { pointer throws in
            var context = UnsafeJSONPointerContext()
            let old = try root.replace(atUTF8Pointer: pointer, with: try unwrap(document.makeNull()), context: &context)
            #expect(old.uint64 == 2)
            #expect(context.removed?.uint64 == 2)
            #expect(context.previous?.string == "x")
            #expect(try document.replace(atUTF8Pointer: pointer, with: try unwrap(document.makeBool(true))).isNull)
        }
        try withBytes("/made/up/path") { pointer throws in
            try root.set(try unwrap(document.makeUnsignedInteger(9)), atUTF8Pointer: pointer, in: document)
            #expect(root.value(atUTF8Pointer: pointer)?.uint64 == 9)
            try document.set(nil, atUTF8Pointer: pointer)
            #expect(root.value(atUTF8Pointer: pointer) == nil)
        }
        try withBytes("/not/there") { pointer throws in
            #expect {
                try document.set(try unwrap(document.makeNull()), atUTF8Pointer: pointer, createParents: false)
            } throws: { error in
                (error as? JSONPointerError)?.code == .resolve
            }
            #expect(root.value(atUTF8Pointer: pointer) == nil)
        }
        try withBytes("/obj/x") { pointer throws in
            var context = UnsafeJSONPointerContext()
            #expect(try root.remove(atUTF8Pointer: pointer, context: &context).uint64 == 1)
            #expect(context.removed?.uint64 == 1)
            #expect {
                try document.remove(atUTF8Pointer: pointer)
            } throws: { error in
                (error as? JSONPointerError)?.code == .resolve
            }
        }
        try withBytes("/list/0") { pointer throws in
            #expect(try document.remove(atUTF8Pointer: pointer).uint64 == 1)
        }
        #expect(try document.jsonString() == #"{"list":["two",3,4,5],"obj":{"y":true},"made":{"up":{}}}"#)

        var context = UnsafeJSONPointerContext()
        #expect(try root.resolve(pointer: "/list/3", context: &context).uint64 == 5)
        #expect(context.previous?.uint64 == 4)
        let appended = context.append(value: try unwrap(document.makeUnsignedInteger(6)))
        #expect(appended)
        let removed = context.remove()
        #expect(removed)
        #expect(context.removed?.uint64 == 6)
        #expect(try document.resolve(pointer: "/obj/y", context: &context).bool == true)
        let added = context.append(key: try unwrap(document.makeString("z")), value: try unwrap(document.makeNull()))
        #expect(added)
        #expect(try document.jsonString() == #"{"list":["two",3,4,5],"obj":{"y":true,"z":null},"made":{"up":{}}}"#)
    }

    @Test
    func writeNumberBufferSizes() throws {
        let document = try unwrap(UnsafeMutableJSONDocument.make())
        defer { document.free() }
        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 64, alignment: 1)
        defer { buffer.deallocate() }

        func text(_ value: UnsafeMutableJSONValue, _ size: Int) -> String? {
            buffer.initializeMemory(as: UInt8.self, repeating: 0xAA)
            guard let count = value.writeNumber(into: UnsafeMutableRawBufferPointer(rebasing: buffer[0 ..< size])) else { return nil }
            precondition(buffer[count] == 0)
            precondition(buffer[size ..< 64].allSatisfy { $0 == 0xAA })
            return String(decoding: buffer[0 ..< count], as: UTF8.self)
        }

        let largest = try unwrap(document.makeUnsignedInteger(.max))
        let smallest = try unwrap(document.makeInteger(.min))
        let real = try unwrap(document.makeReal(-1.2345678901234567e-308))
        #expect(text(largest, 21) == "18446744073709551615")
        #expect(text(smallest, 21) == "-9223372036854775808")
        #expect(text(largest, 20) == nil)
        #expect(text(smallest, 20) == nil)
        #expect(text(real, 40) == "-1.2345678901234567e-308")
        #expect(text(real, 39) == nil)
        #expect(text(try unwrap(document.makeReal(Float(0.1))), 40) == "0.1")
        #expect(text(try unwrap(document.makeReal(Double.infinity)), 40) == "Infinity")
        #expect(text(try unwrap(document.makeString("7")), 64) == nil)
        #expect(text(try unwrap(document.makeNull()), 64) == nil)
        #expect(largest.writeNumber(into: UnsafeMutableRawBufferPointer(start: nil, count: 0)) == nil)

        let parsed = try readUnmanaged("[18446744073709551615,-9223372036854775808,0.1]")
        defer { parsed.free() }
        var written: [String?] = []
        for index in 0 ..< 3 {
            let value = try unwrap(parsed.root[index])
            buffer.initializeMemory(as: UInt8.self, repeating: 0xAA)
            let size = index == 2 ? 40 : 21
            let count = value.writeNumber(into: UnsafeMutableRawBufferPointer(rebasing: buffer[0 ..< size]))
            #expect(buffer[size ..< 64].allSatisfy { $0 == 0xAA })
            #expect(value.writeNumber(into: UnsafeMutableRawBufferPointer(rebasing: buffer[0 ..< size - 1])) == nil)
            written.append(count.map { String(decoding: buffer[0 ..< $0], as: UTF8.self) })
        }
        #expect(written == ["18446744073709551615", "-9223372036854775808", "0.1"])
    }

    @Test
    func tagConstants() throws {
        #expect(JSONTag.typeMask == 0b0000_0111)
        #expect(JSONTag.subtypeMask == 0b0001_1000)
        #expect(JSONTag.reservedMask == 0b1110_0000)
        #expect(JSONTag.mask == 0xFF)
        #expect(JSONTag.typeBitCount == 3)
        #expect(JSONTag.subtypeBitCount == 2)
        #expect(JSONTag.reservedBitCount == 3)
        #expect(JSONTag.bitCount == 8)
        #expect(JSONWriteOptions.realNumberFormatBitCount == 8)
        #expect(JSONWriteOptions.fixedPrecisionBitCount == 4)

        let document = try unwrap(UnsafeMutableJSONDocument.make())
        defer { document.free() }
        let values = [
            try unwrap(document.makeNull()),
            try unwrap(document.makeBool(true)),
            try unwrap(document.makeInteger(-1)),
            try unwrap(document.makeReal(1.5)),
            try unwrap(document.makeString("literal")),
            try unwrap(document.makeArray()).value,
            try unwrap(document.makeObject()).value,
        ]
        for value in values {
            #expect(value.tag & JSONTag.typeMask == value.type.rawValue)
            #expect(value.tag & JSONTag.subtypeMask == value.subtype.rawValue)
            #expect(value.tag & JSONTag.reservedMask == 0)
        }
    }

    @Test
    func dynamicAllocator() throws {
        let allocator = try unwrap(JSONAllocator.makeDynamic())
        defer { JSONAllocator.destroyDynamic(allocator) }
        for round in 0 ..< 4 {
            let document = try unwrap(UnsafeMutableJSONDocument.make(allocator: allocator))
            let array = try unwrap(document.makeArray())
            document.root = array.value
            for index in 0 ..< 2000 {
                #expect(array.appendString("item \(index) of round \(round)", in: document))
            }
            #expect(array.count == 2000)
            #expect(array[1999]?.string == "item 1999 of round \(round)")
            let copy = try unwrap(document.immutableCopy(allocator: allocator))
            #expect(copy.root.count == 2000)
            copy.free()
            document.free()
        }
    }
}
