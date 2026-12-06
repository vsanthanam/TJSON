import Foundation
import Testing
import TJSON

@Suite
struct PointerPatchTests {

    static let rfc6901 = #"{"foo":["bar","baz"],"":0,"a/b":1,"c%d":2,"e^f":3,"g|h":4,"i\\j":5,"k\"l":6," ":7,"m~n":8}"#

    @Test(arguments: [
        ("", rfc6901),
        ("/foo", #"["bar","baz"]"#),
        ("/foo/0", #""bar""#),
        ("/foo/1", #""baz""#),
        ("/", "0"),
        ("/a~1b", "1"),
        ("/c%d", "2"),
        ("/e^f", "3"),
        ("/g|h", "4"),
        (#"/i\j"#, "5"),
        (#"/k"l"#, "6"),
        ("/ ", "7"),
        ("/m~0n", "8"),
    ])
    func resolves(pointer: String, expected: String) throws {
        let document = try JSONDocument(reading: Self.rfc6901)
        #expect(try document.resolve(pointer: pointer).jsonString() == expected)
        #expect(try document.value(atPointer: pointer)?.jsonString() == expected)
        #expect(try document.root.resolve(pointer: pointer).jsonString() == expected)
        let mutable = MutableJSONDocument(copying: document)
        #expect(try mutable.resolve(pointer: pointer).jsonString() == expected)
        #expect(try mutable.value(atPointer: pointer)?.jsonString() == expected)
        #expect(try mutable.root?.resolve(pointer: pointer).jsonString() == expected)
    }

    @Test(arguments: [
        ("foo", JSONPointerError.Code.syntax),
        ("/foo/2", .resolve),
        ("/foo/-", .resolve),
        ("/foo/01", .resolve),
        ("/missing", .resolve),
        ("/foo/0/deeper", .resolve),
        ("/m~2n", .syntax),
        ("/m~", .syntax),
    ])
    func failures(pointer: String, code: JSONPointerError.Code) throws {
        let document = try JSONDocument(reading: Self.rfc6901)
        #expect(document.value(atPointer: pointer) == nil)
        #expect {
            try document.resolve(pointer: pointer)
        } throws: { error in
            (error as? JSONPointerError)?.code == code
        }
        let mutable = MutableJSONDocument(copying: document)
        #expect(mutable.value(atPointer: pointer) == nil)
        #expect {
            try mutable.resolve(pointer: pointer)
        } throws: { error in
            (error as? JSONPointerError)?.code == code
        }
    }

    @Test
    @available(*, deprecated)
    func deprecatedAliases() throws {
        let source = try readUnmanaged(Self.rfc6901)
        defer { source.free() }
        #expect(source.getPointer("/foo/1")?.string == "baz")
        #expect(source.getPointer("")?.type == .object)
        #expect(source.getPointer("/missing") == nil)
        #expect(source.root.getPointer("/foo")?.getPointer("/0")?.string == "bar")
        #expect(source.root.getPointer("foo") == nil)

        let mutable = try #require(UnsafeMutableJSONDocument.make(copying: source))
        defer { mutable.free() }
        #expect(mutable.getPointer("/foo/1")?.string == "baz")
        #expect(mutable.getPointer("/missing") == nil)
        let root = try #require(mutable.root)
        #expect(root.getPointer("/foo")?.getPointer("/0")?.string == "bar")
        #expect(root.getPointer("foo") == nil)
    }

    @Test
    func nestedLookup() throws {
        let document = try JSONDocument(reading: #"{"users":[{"name":"a","tags":[]},{"name":"b","tags":["x","y"]}]}"#)
        #expect(document.value(atPointer: "/users/1/tags/1")?.string == "y")
        #expect(document.value(atPointer: "/users/1")?.value(atPointer: "/name")?.string == "b")
        #expect(document.value(atPointer: "/users/2") == nil)
        #expect(document.withUnsafeDocument { $0.value(atPointer: "/users/0/name")?.string } == "a")
        let tags = try document.withUnsafeDocument { unsafe throws(JSONPointerError) in
            try unsafe.resolve(pointer: "/users/0/tags").count
        }
        #expect(tags == 0)
    }

    static func longObjectValue(_ shape: Int, _ i: Int) -> String {
        switch shape {
        case 0: "\(i)"
        case 1: #"{"id":\#(i),"tags":["a","b"]}"#
        case 2: i % 7 == 3 ? "[" + Array(repeating: "0", count: i % 5).joined(separator: ",") + "]" : "\(i)"
        default: i < 9 ? "\(i)" : #"{"id":\#(i)}"#
        }
    }

    @Test(arguments: 0 ..< 4)
    func longObjects(shape: Int) throws {
        let value = { Self.longObjectValue(shape, $0) }
        let count = 200
        let text = "{" + (0 ..< count).map { #""k\#($0)":\#(value($0))"# }.joined(separator: ",") + "}"
        let document = MutableJSONDocument(copying: try JSONDocument(reading: text))
        let root = try #require(document.root)
        for i in 0 ..< count {
            #expect(try document.resolve(pointer: "/k\(i)").jsonString() == value(i))
            #expect(try root["k\(i)"]?.jsonString() == value(i))
        }
        #expect(document.value(atPointer: "/k\(count)") == nil)
        #expect(document.value(atPointer: "/k") == nil)
        #expect(root["k\(count)"] == nil)
        #expect(root["k"] == nil)

        let original = try JSONDocument(reading: text)
        let patch = #"{"k7":null,"k190":{"id":"patched"},"added":[1,2]}"#
        let merged = try #require(document.applyingMergePatch(.value(try JSONDocument(reading: patch).root)).immutableCopy())
        let expected = try #require(original.applyingMergePatch(try JSONDocument(reading: patch).root).immutableCopy())
        #expect(merged.root == expected.root)
        #expect(merged.root["k7"] == nil)
        #expect(merged.root["added"]?.count == 2)
        let same = try #require(document.applyingMergePatch(.value(original.root)).immutableCopy())
        #expect(same.root == original.root)

        #expect(try document.remove(atPointer: "/k1").jsonString() == value(1))
        #expect(try document.remove(atPointer: "/k120").jsonString() == value(120))
        #expect(try document.replace(atPointer: "/k150", with: "new").jsonString() == value(150))
        try document.add(true, atPointer: "/extra")
        try document.set(false, atPointer: "/k0")
        for i in 0 ..< count {
            let found = document.value(atPointer: "/k\(i)")
            #expect(root["k\(i)"] == found)
            switch i {
            case 0: #expect(try found?.jsonString() == "false")
            case 1, 120: #expect(found == nil)
            case 150: #expect(found?.string == "new")
            default: #expect(try found?.jsonString() == value(i))
            }
        }
        #expect(document.value(atPointer: "/extra")?.bool == true)
        #expect(try document.remove(atPointer: "/k\(count - 1)").jsonString() == value(count - 1))
        #expect(document.value(atPointer: "/k\(count - 1)") == nil)
        #expect(document.value(atPointer: "/extra")?.bool == true)
    }

    @Test(arguments: 0 ..< 4)
    func longArrays(shape: Int) throws {
        let value = { Self.longObjectValue(shape, $0) }
        let count = 200
        let text = "[" + (0 ..< count).map(value).joined(separator: ",") + "]"
        let document = MutableJSONDocument(copying: try JSONDocument(reading: text))
        for i in 0 ..< count {
            #expect(try document.resolve(pointer: "/\(i)").jsonString() == value(i))
        }
        #expect(document.value(atPointer: "/\(count)") == nil)

        #expect(try document.remove(atPointer: "/3").jsonString() == value(3))
        #expect(try document.remove(atPointer: "/120").jsonString() == value(121))
        try document.add("in", atPointer: "/50")
        #expect(try document.replace(atPointer: "/150", with: "new").jsonString() == value(151))
        try document.add(true, atPointer: "/-")
        var expected = (0 ..< count).map(value)
        expected.remove(at: 3)
        expected.remove(at: 120)
        expected.insert(#""in""#, at: 50)
        expected[150] = #""new""#
        expected.append("true")
        for i in 0 ..< expected.count {
            #expect(try document.resolve(pointer: "/\(i)").jsonString() == expected[i])
        }
        #expect(document.value(atPointer: "/\(expected.count)") == nil)
        #expect(try document.jsonString() == "[" + expected.joined(separator: ",") + "]")
    }

    @Test
    func mutation() throws {
        let document = MutableJSONDocument(["a": [1, 2, 3], "b": ["c": true]])
        try document.add(9, atPointer: "/a/1")
        try document.add(4, atPointer: "/a/-")
        try document.add("new", atPointer: "/b/d")
        try document.add(nil, atPointer: "/x/y/z")
        #expect(try document.jsonString() == #"{"a":[1,9,2,3,4],"b":{"c":true,"d":"new"},"x":{"y":{"z":null}}}"#)

        #expect {
            try document.add(1, atPointer: "/q/r", createParents: false)
        } throws: { error in
            (error as? JSONPointerError)?.code == .resolve
        }
        #expect {
            try document.add(1, atPointer: "/a/9")
        } throws: { error in
            (error as? JSONPointerError)?.code == .resolve
        }

        try document.set("replaced", atPointer: "/a/0")
        try document.set(["k": 1], atPointer: "/b/c")
        try document.set(nil, atPointer: "/x")
        #expect(try document.jsonString() == #"{"a":["replaced",9,2,3,4],"b":{"c":{"k":1},"d":"new"}}"#)

        #expect(try document.replace(atPointer: "/a/1", with: false).int == 9)
        #expect(try document.remove(atPointer: "/a/4").int == 4)
        #expect(try document.remove(atPointer: "/b/d").string == "new")
        #expect {
            try document.remove(atPointer: "/b/d")
        } throws: { error in
            (error as? JSONPointerError)?.code == .resolve
        }
        #expect {
            try document.replace(atPointer: "/nope", with: 1)
        } throws: { error in
            (error as? JSONPointerError)?.code == .resolve
        }
        #expect(try document.jsonString() == #"{"a":["replaced",false,2,3],"b":{"c":{"k":1}}}"#)

        let b = try #require(document.root?["b"])
        try b.add([1], atPointer: "/list")
        try b.set(2, atPointer: "/c/k")
        #expect(try b.replace(atPointer: "/list/0", with: "one").int == 1)
        #expect(try b.remove(atPointer: "/c/k").int == 2)
        #expect(try b.jsonString() == #"{"c":{},"list":["one"]}"#)
        #expect {
            try b.set(1, atPointer: "")
        } throws: { error in
            (error as? JSONPointerError)?.code == .setRoot
        }

        try document.set([1, 2], atPointer: "")
        #expect(try document.jsonString() == "[1,2]")
        #expect(try document.remove(atPointer: "").isArray)
        #expect(document.root == nil)
        try document.add("root", atPointer: "")
        #expect(try document.jsonString() == #""root""#)
    }

    @Test(arguments: [
        (#"{"foo":"bar"}"#, #"[{"op":"add","path":"/baz","value":"qux"}]"#, #"{"foo":"bar","baz":"qux"}"#),
        (#"{"foo":["bar","baz"]}"#, #"[{"op":"add","path":"/foo/1","value":"qux"}]"#, #"{"foo":["bar","qux","baz"]}"#),
        (#"{"baz":"qux","foo":"bar"}"#, #"[{"op":"remove","path":"/baz"}]"#, #"{"foo":"bar"}"#),
        (#"{"foo":["bar","qux","baz"]}"#, #"[{"op":"remove","path":"/foo/1"}]"#, #"{"foo":["bar","baz"]}"#),
        (#"{"baz":"qux","foo":"bar"}"#, #"[{"op":"replace","path":"/baz","value":"boo"}]"#, #"{"baz":"boo","foo":"bar"}"#),
        (
            #"{"foo":{"bar":"baz","waldo":"fred"},"qux":{"corge":"grault"}}"#,
            #"[{"op":"move","from":"/foo/waldo","path":"/qux/thud"}]"#,
            #"{"foo":{"bar":"baz"},"qux":{"corge":"grault","thud":"fred"}}"#
        ),
        (#"{"foo":["all","grass","cows","eat"]}"#, #"[{"op":"move","from":"/foo/1","path":"/foo/3"}]"#, #"{"foo":["all","cows","eat","grass"]}"#),
        (#"{"baz":"qux","foo":["a",2,"c"]}"#, #"[{"op":"test","path":"/baz","value":"qux"},{"op":"test","path":"/foo/1","value":2}]"#, #"{"baz":"qux","foo":["a",2,"c"]}"#),
        (#"{"foo":"bar"}"#, #"[{"op":"add","path":"/child","value":{"grandchild":{}}}]"#, #"{"foo":"bar","child":{"grandchild":{}}}"#),
        (#"{"foo":"bar"}"#, #"[{"op":"add","path":"/baz","value":"qux","xyz":123}]"#, #"{"foo":"bar","baz":"qux"}"#),
        (#"{"/":9,"~1":10}"#, #"[{"op":"test","path":"/~01","value":10}]"#, #"{"/":9,"~1":10}"#),
        (#"{"foo":["bar"]}"#, #"[{"op":"add","path":"/foo/-","value":["abc","def"]}]"#, #"{"foo":["bar",["abc","def"]]}"#),
        (#"{"a":{"b":1}}"#, #"[{"op":"copy","from":"/a","path":"/c"},{"op":"replace","path":"/c/b","value":2}]"#, #"{"a":{"b":1},"c":{"b":2}}"#),
        (#"[1,2]"#, #"[{"op":"replace","path":"","value":{"whole":true}}]"#, #"{"whole":true}"#),
        (#"{"a":1}"#, "[]", #"{"a":1}"#),
    ])
    func patches(original: String, patch: String, expected: String) throws {
        let originalDocument = try JSONDocument(reading: original)
        let patchDocument = try JSONDocument(reading: patch)
        #expect(try originalDocument.applyingPatch(patchDocument.root).jsonString() == expected)
        #expect(try originalDocument.jsonString() == original)

        let mutable = MutableJSONDocument(copying: originalDocument)
        #expect(try mutable.applyingPatch(.value(patchDocument.root)).jsonString() == expected)
        #expect(try unwrap(mutable.root).applyingPatch(.value(patchDocument.root)).jsonString() == expected)
        #expect(try mutable.jsonString() == original)
    }

    @Test(arguments: [
        (#"{"baz":"qux"}"#, #"[{"op":"test","path":"/baz","value":"bar"}]"#, JSONPatchError.Code.equal, 0),
        (#"{"foo":"bar"}"#, #"[{"op":"add","path":"/baz/bat","value":"qux"}]"#, .pointer, 0),
        (#"{"/":9,"~1":10}"#, #"[{"op":"test","path":"/~01","value":"10"}]"#, .equal, 0),
        (#"{"a":1}"#, #"[{"op":"add","path":"/b","value":1},{"op":"remove","path":"/missing"}]"#, .pointer, 1),
        (#"{"a":1}"#, #"[{"op":"add","path":"/b","value":1},{"op":"add","path":"/c"}]"#, .missingKey, 1),
        (#"{"a":1}"#, #"[{"path":"/b","value":1}]"#, .missingKey, 0),
        (#"{"a":1}"#, #"[{"op":"frobnicate","path":"/b","value":1}]"#, .invalidMember, 0),
        (#"{"a":1}"#, #"[{"op":"add","path":7,"value":1}]"#, .invalidMember, 0),
        (#"{"a":1}"#, #"[1]"#, .invalidOperation, 0),
        (#"{"a":1}"#, #"{"op":"add","path":"/b","value":1}"#, .invalidParameter, 0),
    ])
    func patchFailures(original: String, patch: String, code: JSONPatchError.Code, index: Int) throws {
        let originalDocument = try JSONDocument(reading: original)
        let patchDocument = try JSONDocument(reading: patch)
        #expect {
            try originalDocument.applyingPatch(patchDocument.root)
        } throws: { error in
            guard let error = error as? JSONPatchError else { return false }
            return error.code == code && error.operationIndex == index && (error.pointerError != nil) == (code == .pointer)
        }
        let mutable = MutableJSONDocument(copying: originalDocument)
        #expect {
            try mutable.applyingPatch(.value(patchDocument.root))
        } throws: { error in
            guard let error = error as? JSONPatchError else { return false }
            return error.code == code && error.operationIndex == index && (error.pointerError != nil) == (code == .pointer)
        }
        #expect(try mutable.jsonString() == original)
    }

    @Test
    func literalPatch() throws {
        let document = MutableJSONDocument(["a": 1])
        let patched = try document.applyingPatch([
            ["op": "add", "path": "/b", "value": [1, 2]],
            ["op": "copy", "from": "/b/0", "path": "/c"],
            ["op": "remove", "path": "/a"],
        ])
        #expect(try patched.jsonString() == #"{"b":[1,2],"c":1}"#)
        #expect(try document.jsonString() == #"{"a":1}"#)
        #expect {
            try MutableJSONDocument().applyingPatch([])
        } throws: { error in
            (error as? JSONPatchError)?.code == .invalidParameter
        }
    }

    @Test(arguments: [
        (#"{"a":"b","c":{"d":"e","f":"g"}}"#, #"{"a":"z","c":{"f":null}}"#, #"{"a":"z","c":{"d":"e"}}"#),
        (#"{"a":"b"}"#, #"{"a":"c"}"#, #"{"a":"c"}"#),
        (#"{"a":"b"}"#, #"{"b":"c"}"#, #"{"a":"b","b":"c"}"#),
        (#"{"a":"b"}"#, #"{"a":null}"#, #"{}"#),
        (#"{"a":"b","b":"c"}"#, #"{"a":null}"#, #"{"b":"c"}"#),
        (#"{"a":["b"]}"#, #"{"a":"c"}"#, #"{"a":"c"}"#),
        (#"{"a":"c"}"#, #"{"a":["b"]}"#, #"{"a":["b"]}"#),
        (#"{"a":{"b":"c"}}"#, #"{"a":{"b":"d","c":null}}"#, #"{"a":{"b":"d"}}"#),
        (#"{"a":[{"b":"c"}]}"#, #"{"a":[1]}"#, #"{"a":[1]}"#),
        (#"["a","b"]"#, #"["c","d"]"#, #"["c","d"]"#),
        (#"{"a":"b"}"#, #"["c"]"#, #"["c"]"#),
        (#"{"a":"foo"}"#, "null", "null"),
        (#"{"a":"foo"}"#, #""bar""#, #""bar""#),
        (#"{"e":null}"#, #"{"a":1}"#, #"{"e":null,"a":1}"#),
        (#"[1,2]"#, #"{"a":"b","c":null}"#, #"{"a":"b"}"#),
        (#"{}"#, #"{"a":{"bb":{"ccc":null}}}"#, #"{"a":{"bb":{}}}"#),
    ])
    func mergePatches(original: String, patch: String, expected: String) throws {
        let originalDocument = try JSONDocument(reading: original)
        let patchDocument = try JSONDocument(reading: patch)
        let expectedDocument = try JSONDocument(reading: expected)
        let merged = try #require(originalDocument.applyingMergePatch(patchDocument.root).immutableCopy())
        #expect(merged.root == expectedDocument.root)
        #expect(try originalDocument.jsonString() == original)

        let mutable = MutableJSONDocument(copying: originalDocument)
        let mutableMerged = try #require(mutable.applyingMergePatch(.value(patchDocument.root)).immutableCopy())
        #expect(mutableMerged.root == expectedDocument.root)
        let valueMerged = try #require(try unwrap(mutable.root).applyingMergePatch(.value(patchDocument.root)).immutableCopy())
        #expect(valueMerged.root == expectedDocument.root)
        #expect(try mutable.jsonString() == original)
    }

    @Test
    func unmanagedPointersAndPatches() throws {
        let source = try readUnmanaged(#"{"a":[1,2],"b":{"c":3}}"#)
        defer { source.free() }
        let patch = try readUnmanaged(#"[{"op":"move","from":"/b/c","path":"/a/0"}]"#)
        defer { patch.free() }
        let document = try #require(UnsafeMutableJSONDocument.make())
        defer { document.free() }

        let patched = try document.applyingPatch(patch.root, to: source.root)
        #expect(try patched.jsonString() == #"{"a":[3,1,2],"b":{}}"#)
        document.root = patched
        try document.add(try #require(document.makeBool(true)), atPointer: "/b/flag")
        try document.set(try unwrap(document.makeNull()), atPointer: "/a/1")
        #expect(try document.replace(atPointer: "/a/2", with: try unwrap(document.makeString("two"))).int == 2)
        #expect(try document.remove(atPointer: "/a/0").int == 3)
        #expect(try document.jsonString() == #"{"a":[null,"two"],"b":{"flag":true}}"#)
        #expect(document.value(atPointer: "/b/flag")?.isTrue == true)
        #expect(try document.resolve(pointer: "/a").count == 2)

        let mutablePatch = try #require(document.make([["op": "test", "path": "/b/flag", "value": true], ["op": "remove", "path": "/a"]]))
        let again = try document.applyingPatch(mutablePatch, to: try #require(document.root))
        #expect(try again.jsonString() == #"{"b":{"flag":true}}"#)

        let merge = try readUnmanaged(#"{"b":null,"z":1}"#)
        defer { merge.free() }
        let merged = try #require(document.applyingMergePatch(merge.root, to: source.root))
        #expect(try merged.jsonString() == #"{"a":[1,2],"z":1}"#)
        let mutableMerged = try #require(document.applyingMergePatch(try unwrap(document.copy(merge.root)), to: again))
        #expect(try mutableMerged.jsonString() == #"{"z":1}"#)

        let root = try #require(document.root)
        try root.add(try #require(document.makeUnsignedInteger(1)), atPointer: "/n/m", in: document)
        try root.set(try unwrap(document.makeUnsignedInteger(2)), atPointer: "/n/m", in: document)
        #expect(try root.replace(atPointer: "/n/m", with: try unwrap(document.makeUnsignedInteger(3))).int == 2)
        #expect(try root.remove(atPointer: "/n/m").int == 3)
        #expect(try root.resolve(pointer: "/n").count == 0)
        #expect(root.value(atPointer: "/n/m") == nil)
    }
}

extension PointerPatchTests {

    @Test
    func pointerContexts() throws {
        let document = try unwrap(UnsafeMutableJSONDocument.make())
        defer { document.free() }
        document.root = try unwrap(document.make(["list": [1, 2, 3], "map": ["a": 1, "b": 2]]))

        var context = UnsafeJSONPointerContext()
        #expect(context.container == nil)
        #expect(document.value(atPointer: "/list/1", context: &context)?.int == 2)
        #expect(context.container?.isArray == true)
        let result1 = context.append(value: try unwrap(document.makeString("after")))
        #expect(result1)
        #expect(try document.jsonString() == #"{"list":[1,2,"after",3],"map":{"a":1,"b":2}}"#)

        context = UnsafeJSONPointerContext()
        #expect(document.value(atPointer: "/list/0", context: &context)?.int == 1)
        let result2 = context.replace(with: try unwrap(document.makeNull()))
        #expect(result2)
        #expect(context.removed?.int == 1)
        let result3 = context.remove()
        #expect(result3)
        #expect(context.removed?.isNull == true)
        let result4 = context.remove()
        #expect(!result4)
        #expect(try document.jsonString() == #"{"list":[2,"after",3],"map":{"a":1,"b":2}}"#)

        context = UnsafeJSONPointerContext()
        let root = try unwrap(document.root)
        #expect(root.value(atPointer: "/map/a", context: &context)?.int == 1)
        #expect(context.container?.isObject == true)
        let result5 = context.append(value: try unwrap(document.makeNull()))
        #expect(!result5)
        let result6 = context.append(key: try unwrap(document.makeString("inserted")), value: try unwrap(document.makeBool(true)))
        #expect(result6)
        #expect(try document.jsonString() == #"{"list":[2,"after",3],"map":{"a":1,"inserted":true,"b":2}}"#)

        context = UnsafeJSONPointerContext()
        #expect(root.value(atPointer: "/map/missing", context: &context) == nil)
        #expect(context.container?.isObject == true)
        let result7 = context.replace(with: try unwrap(document.makeNull()))
        #expect(!result7)
        let result8 = context.append(key: try unwrap(document.makeString("missing")), value: try unwrap(document.makeUnsignedInteger(9)))
        #expect(result8)
        #expect(try document.jsonString() == #"{"list":[2,"after",3],"map":{"a":1,"inserted":true,"b":2,"missing":9}}"#)

        let map = try unwrap(try unwrap(root["map"]).immutableCopy())
        defer { map.free() }
        #expect(try map.jsonString() == #"{"a":1,"inserted":true,"b":2,"missing":9}"#)
    }
}
