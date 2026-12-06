import Foundation
import Testing
import TJSON

@Suite
struct MutableTests {

    @Test
    func literals() throws {
        let document = MutableJSONDocument([
            "name": "TJSON",
            "tags": ["json", "swift"],
            "stars": 5,
            "debt": -3,
            "ratio": 0.5,
            "archived": false,
            "license": nil,
            "nested": ["a": [1, [2, ["b": true]]]],
        ])
        #expect(try document.jsonString() == #"{"name":"TJSON","tags":["json","swift"],"stars":5,"debt":-3,"ratio":0.5,"archived":false,"license":null,"nested":{"a":[1,[2,{"b":true}]]}}"#)
        let root = try #require(document.root)
        #expect(root.isObject)
        #expect(root.count == 8)
        #expect(root["name"]?.string == "TJSON")
        #expect(root["stars"]?.isUnsignedInteger == true)
        #expect(root["stars"]?.int == 5)
        #expect(root["debt"]?.isSignedInteger == true)
        #expect(root["debt"]?.int64 == -3)
        #expect(root["ratio"]?.real == 0.5)
        #expect(root["archived"]?.bool == false)
        #expect(root["license"]?.isNull == true)
        #expect(root["tags"]?[1]?.string == "swift")
        #expect(root["missing"] == nil)
    }

    @Test
    func emptyDocument() throws {
        let document = MutableJSONDocument()
        #expect(document.root == nil)
        #expect(document.immutableCopy() == nil)
        #expect {
            try document.jsonString()
        } throws: { error in
            (error as? JSONWriteError)?.code == .invalidParameter
        }
        document.setRoot([1, 2])
        #expect(try document.jsonString() == "[1,2]")
        document.setRoot(nil)
        #expect(document.root == nil)
    }

    @Test
    func otherElements() throws {
        let document = MutableJSONDocument(.array([
            .unsignedInteger(.max),
            .integer(.min),
            .raw("1e400"),
            .string("a\"b\n"),
            .real(-0.0),
        ]))
        #expect(try document.jsonString() == #"[18446744073709551615,-9223372036854775808,1e400,"a\"b\n",-0.0]"#)
    }

    @Test
    func arrays() throws {
        let document = MutableJSONDocument([])
        let array = try #require(document.root?.array)
        #expect(array.isEmpty)
        #expect(array.first == nil)
        #expect(array.last == nil)
        array.append(2)
        array.append(3)
        array.prepend(1)
        #expect(try document.jsonString() == "[1,2,3]")
        #expect(array.insert("x", at: 1) != nil)
        #expect(array.insert("end", at: 4) != nil)
        #expect(array.insert("no", at: 6) == nil)
        #expect(array.insert("no", at: -1) == nil)
        #expect(try document.jsonString() == #"[1,"x",2,3,"end"]"#)
        #expect(array.count == 5)
        #expect(array.first?.int == 1)
        #expect(array.last?.string == "end")
        #expect(array[1]?.string == "x")
        #expect(array[5] == nil)
        #expect(array.map { $0.typeDescription } == ["uint", "string", "uint", "uint", "string"])

        #expect(array.replace(at: 1, with: ["k": nil])?.string == "x")
        #expect(array.replace(at: 5, with: 0) == nil)
        #expect(try document.jsonString() == #"[1,{"k":null},2,3,"end"]"#)

        #expect(array.remove(at: 1)?.isObject == true)
        #expect(array.remove(at: 9) == nil)
        #expect(array.removeFirst()?.int == 1)
        #expect(array.removeLast()?.string == "end")
        #expect(try document.jsonString() == "[2,3]")

        for value in 4 ... 8 {
            array.append(.integer(Int64(value)))
        }
        #expect(array.rotate(toStartAt: 2))
        #expect(!array.rotate(toStartAt: 7))
        #expect(try document.jsonString() == "[4,5,6,7,8,2,3]")
        #expect(array.removeSubrange(from: 1, count: 3))
        #expect(!array.removeSubrange(from: 3, count: 2))
        #expect(try document.jsonString() == "[4,8,2,3]")
        array.removeAll()
        #expect(array.isEmpty)
        #expect(array.removeFirst() == nil)
        #expect(array.removeLast() == nil)
        #expect(try document.jsonString() == "[]")
        array.append(true)
        #expect(try document.jsonString() == "[true]")
    }

    @Test
    func objects() throws {
        let document = MutableJSONDocument([:])
        let object = try #require(document.root?.object)
        #expect(object.isEmpty)
        object.setValue(1, forKey: "a")
        object.setValue("two", forKey: "b")
        object.append(key: "a", value: 3)
        #expect(try document.jsonString() == #"{"a":1,"b":"two","a":3}"#)
        #expect(object.count == 3)
        #expect(object["a"]?.int == 1)
        #expect(object["b"]?.string == "two")
        #expect(object["c"] == nil)

        object.setValue([true], forKey: "a")
        #expect(try document.jsonString() == #"{"a":[true],"b":"two"}"#)
        object.setValue(nil, forKey: "b")
        #expect(try document.jsonString() == #"{"a":[true]}"#)

        #expect(object.insert(key: "first", value: 0, at: 0) != nil)
        #expect(object.insert(key: "last", value: 9, at: 2) != nil)
        #expect(object.insert(key: "no", value: 9, at: 4) == nil)
        #expect(try document.jsonString() == #"{"first":0,"a":[true],"last":9}"#)
        #expect(object.map(\.key) == ["first", "a", "last"])
        #expect(object.map { $0.value.typeDescription } == ["uint", "array", "uint"])

        #expect(object.renameKey("a", to: "renamed"))
        #expect(!object.renameKey("a", to: "again"))
        #expect(object.rotate(toStartAt: 1))
        #expect(try document.jsonString() == #"{"renamed":[true],"last":9,"first":0}"#)

        #expect(object.removeValue(forKey: "last")?.int == 9)
        #expect(object.removeValue(forKey: "last") == nil)
        #expect(try document.jsonString() == #"{"renamed":[true],"first":0}"#)
        object.removeAll()
        #expect(try document.jsonString() == "{}")
        object.setValue("", forKey: "")
        #expect(try document.jsonString() == #"{"":""}"#)
    }

    @Test
    func setInPlace() throws {
        let document = MutableJSONDocument([1, "two", [3]])
        let root = try #require(document.root)
        root[0]?.set("one")
        root[1]?.set(["k": [nil]])
        root[2]?.set(2.5)
        #expect(try document.jsonString() == #"["one",{"k":[null]},2.5]"#)
        root[2]?.set(-7)
        root[0]?.set(nil)
        root[1]?.set(true)
        #expect(try document.jsonString() == "[null,true,-7]")
        root.set("scalar")
        #expect(try document.jsonString() == #""scalar""#)
    }

    @Test
    func staleViews() throws {
        let document = MutableJSONDocument(["a": [1, 2]])
        let value = try #require(document.root?["a"])
        let array = try #require(value.array)
        value.set(["k": 1])
        #expect(array.isEmpty)
        #expect(array.append(3) == nil)
        #expect(array.first == nil)
        #expect(Array(array).isEmpty)
        let object = try #require(value.object)
        value.set("text")
        #expect(object.isEmpty)
        #expect(object.setValue(1, forKey: "k") == nil)
        #expect(object["k"] == nil)
        #expect(try document.jsonString() == #"{"a":"text"}"#)
    }

    @Test
    func copies() throws {
        let text = #"{"a":[1,2.5,"s",null,true],"b":{"c":{}},"d":[]}"#
        let immutable = try JSONDocument(reading: text)
        let mutable = MutableJSONDocument(copying: immutable)
        #expect(try mutable.jsonString() == text)
        let copy = MutableJSONDocument(copying: mutable)
        mutable.root?.object?.removeAll()
        #expect(try copy.jsonString() == text)
        #expect(try mutable.jsonString() == "{}")
        let frozen = try #require(copy.immutableCopy())
        #expect(try frozen.jsonString() == text)
        #expect(frozen.root == immutable.root)

        let combined = MutableJSONDocument(["immutable": .value(immutable.root), "mutable": .mutableValue(try #require(copy.root?["b"]))])
        #expect(try combined.jsonString() == #"{"immutable":\#(text),"mutable":{"c":{}}}"#)

        let recursive = MutableJSONDocument([1])
        let root = try #require(recursive.root)
        root.array?.append(.mutableValue(root))
        root.array?.append(.mutableValue(root))
        #expect(try recursive.jsonString() == "[1,[1],[1,[1]]]")
    }

    @Test(arguments: [
        "[1,2]",
        "[[1,2],[3.5,4.5],[true,null],[5,\"s\"],[\"s\",6],[[],7],[{},{}]]",
        "[1,2,3]",
        "[1,\"two\",3.5,null,true,\"six\"]",
        "[[1,2,3],[4,[5],6],[7,8,{\"a\":9}],[\"a\",\"b\",\"c\"]]",
        "{\"a\":[1,2],\"b\":[1,2,3,4],\"c\":{\"d\":[[1,2],[3,4]],\"e\":[[],[],[]]}}",
    ])
    func copiesOfArrays(text: String) throws {
        let immutable = try JSONDocument(reading: text)
        let mutable = MutableJSONDocument(copying: immutable)
        #expect(try mutable.jsonString() == text)
        #expect(try MutableJSONDocument(copying: mutable).jsonString() == text)
        let frozen = try #require(mutable.immutableCopy())
        #expect(frozen.root == immutable.root)
        if let array = mutable.root?.array {
            array.append(0)
            #expect(try mutable.jsonString() == text.dropLast() + ",0]")
            array.removeLast()
            #expect(try mutable.jsonString() == text)
        }
    }

    @Test
    func equality() throws {
        let first = MutableJSONDocument(["a": 1, "b": [1, 2, ["c": nil]]])
        let second = MutableJSONDocument(["b": [1, 2, ["c": nil]], "a": 1])
        let third = MutableJSONDocument(["b": [1, 2, ["c": false]], "a": 1])
        #expect(first.root == second.root)
        #expect(first.root != third.root)
        #expect(try unwrap(first.root).isEqual(to: try unwrap(second.root)))
        #expect(first.root?["a"]?.equals("1") == false)
        #expect(MutableJSONDocument("abc").root?.equals("abc") == true)

        let left = try JSONDocument(reading: #"{"a":1,"b":[1,2]}"#)
        let right = try JSONDocument(reading: #" { "b" : [ 1 , 2 ] , "a" : 1 } "#)
        let other = try JSONDocument(reading: #"{"a":1,"b":[2,1]}"#)
        #expect(left.root == right.root)
        #expect(left.root != other.root)
        #expect(try JSONDocument(reading: "1").root != (try JSONDocument(reading: "1.0").root))
    }

    @Test
    func precisionOverrides() throws {
        let document = MutableJSONDocument([3.14159265358979, 0.1, 1])
        let root = try #require(document.root)
        #expect(root[0]?.setFixedPrecision(2) == true)
        #expect(root[1]?.setSinglePrecision(true) == true)
        #expect(root[2]?.setFixedPrecision(2) == false)
        #expect(root[2]?.setSinglePrecision(true) == false)
        #expect(try document.jsonString() == "[3.14,0.1,1]")
        #expect(try MutableJSONDocument([.real(Double(Float(0.1)))]).jsonString() == "[0.10000000149011612]")
        let single = MutableJSONDocument([.real(Double(Float(0.1)))])
        single.root?[0]?.setSinglePrecision(true)
        #expect(try single.jsonString() == "[0.1]")
    }

    @Test
    func unmanaged() throws {
        let document = try #require(UnsafeMutableJSONDocument.make())
        defer { document.free() }
        #expect(document.root == nil)
        let object = try #require(document.makeObject())
        document.root = object.value
        #expect(object.add(key: try unwrap(document.makeString("id")), value: try unwrap(document.makeUnsignedInteger(7))))
        #expect(object.add(key: try unwrap(document.makeString("neg" as String)), value: try unwrap(document.makeInteger(-7))))
        #expect(!object.add(key: try unwrap(document.makeNull()), value: try unwrap(document.makeNull())))
        let numbers = try #require([1.5, 2.5].withUnsafeBufferPointer { document.makeArray($0) })
        #expect(object.put(key: try unwrap(document.makeString("nums")), value: numbers.value))
        let ints = try #require([Int32(-1), 2].withUnsafeBufferPointer { document.makeArray($0) })
        let uints = try #require([UInt8(1), 255].withUnsafeBufferPointer { document.makeArray($0) })
        let flags = try #require([true, false].withUnsafeBufferPointer { document.makeArray($0) })
        let floats = try #require([Float(0.1)].withUnsafeBufferPointer { document.makeArray($0) })
        let names = try #require(document.makeArray(["a", "b"]))
        let list = try #require(document.makeArray())
        for item in [ints, uints, flags, floats, names] {
            list.append(item.value)
        }
        list.append(try #require(document.makeRaw("[raw]")))
        list.append(try #require(document.makeBool(true)))
        list.append(try #require(document.makeReal(Float(0.25))))
        list.append(try #require(document.make(["k": [nil, 1]])))
        #expect(object.add(key: try unwrap(document.makeString("list")), value: list.value))
        #expect(try document.jsonString() == #"{"id":7,"neg":-7,"nums":[1.5,2.5],"list":[[-1,2],[1,255],[true,false],[0.1],["a","b"],[raw],true,0.25,{"k":[null,1]}]}"#)

        #expect(try unwrap(document.makeString("id")).subtype == .noEscape)
        #expect(try unwrap(document.makeString("a\"b")).subtype == .none)
        #expect(try unwrap(document.makeString("id" as String)).subtype == .none)

        var iterator = object.makeIterator()
        var keys: [String] = []
        while let pair = iterator.next() {
            keys.append(try #require(pair.key.string))
            if pair.key.equals("neg") {
                #expect(iterator.removeCurrent()?.int64 == -7)
            }
        }
        #expect(keys == ["id", "neg", "nums", "list"])
        #expect(object.count == 3)
        var lookup = object.makeIterator()
        #expect(lookup.value(forKey: "list")?.isArray == true)
        #expect(lookup.value(forKey: "id")?.uint64 == 7)
        #expect(lookup.value(forKey: "neg") == nil)

        var elements = list.makeIterator()
        while let element = elements.next() {
            if !element.isArray {
                elements.removeCurrent()
            }
        }
        #expect(try list.value.jsonString() == #"[[-1,2],[1,255],[true,false],[0.1],["a","b"]]"#)

        let copy = try #require(document.copy())
        defer { copy.free() }
        #expect(try unwrap(copy.root).isEqual(to: try unwrap(document.root)))
        let immutable = try #require(document.immutableCopy())
        defer { immutable.free() }
        #expect(try immutable.jsonString() == (try document.jsonString()))
        let back = try #require(UnsafeMutableJSONDocument.make(copying: immutable))
        defer { back.free() }
        #expect(try back.jsonString(options: .pretty) == (try immutable.jsonString(options: .pretty)))

        var buffer = [UInt8](repeating: 0, count: 256)
        let written = try buffer.withUnsafeMutableBytes { try document.write(into: $0) }
        #expect(String(decoding: buffer[..<written], as: UTF8.self) == (try document.jsonString()))
        #expect {
            var small = [UInt8](repeating: 0, count: 8)
            _ = try small.withUnsafeMutableBytes { try document.write(into: $0) }
        } throws: { error in
            (error as? JSONWriteError)?.code == .memoryAllocation
        }
    }
}
