struct PatchVector {
    let src: String?
    let patch: String?
    let dst: String?
    let code: UInt32
    let idx: Int
    let ptrCode: UInt32
}

struct MergeVector {
    let orig: String
    let patch: String
    let expected: String
}

let upstreamPatchVectors: [PatchVector] = [
    PatchVector(
        src: "{\"foo\":\"bar\"}",
        patch: "[{\"op\":\"add\",\"path\":\"/baz\",\"value\":\"qux\"}]",
        dst: "{\"foo\":\"bar\",\"baz\":\"qux\"}",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"foo\":[\"bar\",\"baz\"]}",
        patch: "[{\"op\":\"add\",\"path\":\"/foo/1\",\"value\":\"qux\"}]",
        dst: "{\"foo\":[\"bar\",\"qux\",\"baz\"]}",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"foo\":\"bar\",\"baz\":\"qux\"}",
        patch: "[{\"op\":\"remove\",\"path\":\"/baz\"}]",
        dst: "{\"foo\":\"bar\"}",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"foo\":[\"bar\",\"qux\",\"baz\"]}",
        patch: "[{\"op\":\"remove\",\"path\":\"/foo/1\"}]",
        dst: "{\"foo\":[\"bar\",\"baz\"]}",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"foo\":\"bar\",\"baz\":\"qux\"}",
        patch: "[{\"op\":\"replace\",\"path\":\"/baz\",\"value\":\"boo\"}]",
        dst: "{\"foo\":\"bar\",\"baz\":\"boo\"}",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"foo\":{\"bar\":\"baz\",\"waldo\":\"fred\"},\"qux\":{\"corge\":\"grault\"}}",
        patch: "[{\"op\":\"move\",\"from\":\"/foo/waldo\",\"path\":\"/qux/thud\"}]",
        dst: "{\"foo\":{\"bar\":\"baz\"},\"qux\":{\"corge\":\"grault\",\"thud\":\"fred\"}}",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"foo\":[\"all\",\"grass\",\"cows\",\"eat\"]}",
        patch: "[{\"op\":\"move\",\"from\":\"/foo/1\",\"path\":\"/foo/3\"}]",
        dst: "{\"foo\":[\"all\",\"cows\",\"eat\",\"grass\"]}",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"baz\":\"qux\",\"foo\":[\"a\",2,\"c\"]}",
        patch: "[{\"op\":\"test\",\"path\":\"/baz\",\"value\":\"qux\"},{\"op\":\"test\",\"path\":\"/foo/1\",\"value\":2}]",
        dst: "{\"baz\":\"qux\",\"foo\":[\"a\",2,\"c\"]}",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"baz\":\"qux\"}",
        patch: "[{\"op\":\"test\",\"path\":\"/baz\",\"value\":\"bar\"}]",
        dst: nil,
        code: 6,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"foo\":\"bar\"}",
        patch: "[{\"op\":\"add\",\"path\":\"/child\",\"value\":{\"grandchild\":{}}}]",
        dst: "{\"foo\":\"bar\",\"child\":{\"grandchild\":{}}}",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"foo\":\"bar\"}",
        patch: "[{\"op\":\"add\",\"path\":\"/baz\",\"value\":\"qux\",\"xyz\":123}]",
        dst: "{\"foo\":\"bar\",\"baz\":\"qux\"}",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"foo\":\"bar\"}",
        patch: "[{\"op\":\"add\",\"path\":\"/baz/bat\",\"value\":\"qux\"}]",
        dst: nil,
        code: 7,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"foo\":\"bar\"}",
        patch: "[{\"op\":\"add\",\"path\":\"/baz\",\"value\":\"qux\",\"op\":\"remove\"}]",
        dst: "{\"foo\":\"bar\",\"baz\":\"qux\"}",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"/\":9,\"~1\":10}",
        patch: "[{\"op\":\"test\",\"path\":\"/~01\",\"value\":10}]",
        dst: "{\"/\":9,\"~1\":10}",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"/\":9,\"~1\":10}",
        patch: "[{\"op\":\"test\",\"path\":\"/~01\",\"value\":\"10\"}]",
        dst: nil,
        code: 6,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"foo\":[\"bar\"]}",
        patch: "[{\"op\":\"add\",\"path\":\"/foo/-\",\"value\":[\"abc\",\"def\"]}]",
        dst: "{\"foo\":[\"bar\",[\"abc\",\"def\"]]}",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "",
        patch: "[]",
        dst: nil,
        code: 1,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[]",
        patch: "",
        dst: nil,
        code: 1,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "",
        patch: "",
        dst: nil,
        code: 1,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[]",
        patch: "{}",
        dst: nil,
        code: 1,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[]",
        patch: "[{\"op\":\"add\",\"path\":\"/-\",\"value\":0},{\"op\":\"add\",\"path\":\"/-\",\"value\":1},123]",
        dst: nil,
        code: 3,
        idx: 2,
        ptrCode: 0
    ),
    PatchVector(
        src: "[]",
        patch: "[{\"op\":\"add\",\"path\":\"/-\",\"value\":0},{\"op\":\"add\",\"path\":\"/-\",\"value\":1},{\"op\":\"err\",\"path\":\"/-\",\"value\":1}]",
        dst: nil,
        code: 5,
        idx: 2,
        ptrCode: 0
    ),
    PatchVector(
        src: "[]",
        patch: "[{\"op\":\"add\",\"path\":\"/-\",\"value\":0},{\"op\":\"add\",\"path\":\"/-\",\"value\":1},{\"path\":\"/-\",\"value\":1}]",
        dst: nil,
        code: 4,
        idx: 2,
        ptrCode: 0
    ),
    PatchVector(
        src: "[]",
        patch: "[{\"op\":\"add\",\"path\":\"/-\",\"value\":0},{\"op\":\"add\",\"path\":\"/-\",\"value\":1},{\"op\":\"add\",\"value\":2}]",
        dst: nil,
        code: 4,
        idx: 2,
        ptrCode: 0
    ),
    PatchVector(
        src: "[]",
        patch: "[{\"op\":\"add\",\"path\":\"/-\",\"value\":0},{\"op\":\"add\",\"path\":\"/-\",\"value\":1},{\"op\":\"add\",\"path\":null,\"value\":2}]",
        dst: nil,
        code: 5,
        idx: 2,
        ptrCode: 0
    ),
    PatchVector(
        src: "[1]",
        patch: "[{\"op\":0,\"path\":\"/0\",\"value\":0}]",
        dst: nil,
        code: 5,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[1]",
        patch: "[{\"op\":\"\",\"path\":\"/0\",\"value\":0}]",
        dst: nil,
        code: 5,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[1]",
        patch: "[{\"op\":\"at\",\"path\":\"/0\",\"value\":0}]",
        dst: nil,
        code: 5,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[1]",
        patch: "[{\"op\":\"set\",\"path\":\"/0\",\"value\":0}]",
        dst: nil,
        code: 5,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[1]",
        patch: "[{\"op\":\"puts\",\"path\":\"/0\",\"value\":0}]",
        dst: nil,
        code: 5,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[1]",
        patch: "[{\"op\":\"delete\",\"path\":\"/0\",\"value\":0}]",
        dst: nil,
        code: 5,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[1]",
        patch: "[{\"op\":\"unknown\",\"path\":\"/0\",\"value\":0}]",
        dst: nil,
        code: 5,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[1]",
        patch: "[{\"op\":\"add\",\"value\":0}]",
        dst: nil,
        code: 4,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[0]",
        patch: "[{\"op\":\"add\",\"path\":\"/1\"}]",
        dst: nil,
        code: 4,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[0]",
        patch: "[{\"op\":\"add\",\"path\":\"/1\",\"value\":1}]",
        dst: "[0,1]",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[0]",
        patch: "[{\"op\":\"add\",\"path\":\"/2\",\"value\":1}]",
        dst: nil,
        code: 7,
        idx: 0,
        ptrCode: 3
    ),
    PatchVector(
        src: "[0]",
        patch: "[{\"op\":\"add\",\"path\":\"/~2\",\"value\":1}]",
        dst: nil,
        code: 7,
        idx: 0,
        ptrCode: 2
    ),
    PatchVector(
        src: "[0]",
        patch: "[{\"op\":\"add\",\"path\":\"\",\"value\":1}]",
        dst: "1",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[1]",
        patch: "[{\"op\":\"remove\"}]",
        dst: nil,
        code: 4,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[1]",
        patch: "[{\"op\":\"remove\",\"path\":0}]",
        dst: nil,
        code: 5,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[1]",
        patch: "[{\"op\":\"remove\",\"path\":\"\"}]",
        dst: nil,
        code: 7,
        idx: 0,
        ptrCode: 5
    ),
    PatchVector(
        src: "[1]",
        patch: "[{\"op\":\"remove\",\"path\":\"/-\"}]",
        dst: nil,
        code: 7,
        idx: 0,
        ptrCode: 3
    ),
    PatchVector(
        src: "[1]",
        patch: "[{\"op\":\"remove\",\"path\":\"/0\"}]",
        dst: "[]",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[1]",
        patch: "[{\"op\":\"replace\",\"value\":0}]",
        dst: nil,
        code: 4,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[0]",
        patch: "[{\"op\":\"replace\",\"path\":\"/1\"}]",
        dst: nil,
        code: 4,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[0]",
        patch: "[{\"op\":\"replace\",\"path\":\"/0\",\"value\":1}]",
        dst: "[1]",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[0]",
        patch: "[{\"op\":\"replace\",\"path\":\"/1\",\"value\":1}]",
        dst: nil,
        code: 7,
        idx: 0,
        ptrCode: 3
    ),
    PatchVector(
        src: "[0]",
        patch: "[{\"op\":\"replace\",\"path\":\"/~2\",\"value\":1}]",
        dst: nil,
        code: 7,
        idx: 0,
        ptrCode: 2
    ),
    PatchVector(
        src: "[0]",
        patch: "[{\"op\":\"replace\",\"path\":\"\",\"value\":1}]",
        dst: "1",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[[1,2],[3,4]]",
        patch: "[{\"op\":\"move\",\"from\":\"/0/0\"}]",
        dst: nil,
        code: 4,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[[1,2],[3,4]]",
        patch: "[{\"op\":\"move\",\"path\":\"/1/0\"}]",
        dst: nil,
        code: 4,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[[1,2],[3,4]]",
        patch: "[{\"op\":\"move\",\"from\":\"/0/0\",\"path\":\"/1/0\"}]",
        dst: "[[2],[1,3,4]]",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[[1,2],[3,4]]",
        patch: "[{\"op\":\"move\",\"from\":0,\"path\":\"/1/0\"}]",
        dst: nil,
        code: 5,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[[1,2],[3,4]]",
        patch: "[{\"op\":\"move\",\"from\":\"/0/a\",\"path\":\"/1/0\"}]",
        dst: nil,
        code: 7,
        idx: 0,
        ptrCode: 3
    ),
    PatchVector(
        src: "[[1,2],[3,4]]",
        patch: "[{\"op\":\"move\",\"from\":\"/0/0\",\"path\":\"/1/a\"}]",
        dst: nil,
        code: 7,
        idx: 0,
        ptrCode: 3
    ),
    PatchVector(
        src: "[[1,2],[3,4]]",
        patch: "[{\"op\":\"move\",\"from\":\"/0/~\",\"path\":\"/1/0\"}]",
        dst: nil,
        code: 7,
        idx: 0,
        ptrCode: 2
    ),
    PatchVector(
        src: "[[1,2],[3,4]]",
        patch: "[{\"op\":\"move\",\"from\":\"\",\"path\":\"\"}]",
        dst: "[[1,2],[3,4]]",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[[1,2],[3,4]]",
        patch: "[{\"op\":\"move\",\"from\":\"/0/0\",\"path\":\"\"}]",
        dst: "1",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[[1,2],{\"a\":3}]",
        patch: "[{\"op\":\"move\",\"from\":\"/0\",\"path\":\"/0/b\"}]",
        dst: nil,
        code: 5,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"a\":{\"b\":1}}",
        patch: "[{\"op\":\"move\",\"from\":\"/a\",\"path\":\"/a/c\"}]",
        dst: nil,
        code: 5,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"a\":1,\"ab\":2}",
        patch: "[{\"op\":\"move\",\"from\":\"/a\",\"path\":\"/ab\"}]",
        dst: "{\"ab\":1}",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[[1,2],[3,4]]",
        patch: "[{\"op\":\"copy\",\"from\":\"/0/0\"}]",
        dst: nil,
        code: 4,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[[1,2],[3,4]]",
        patch: "[{\"op\":\"copy\",\"path\":\"/1/0\"}]",
        dst: nil,
        code: 4,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[[1,2],[3,4]]",
        patch: "[{\"op\":\"copy\",\"from\":\"/0/0\",\"path\":\"/1/0\"}]",
        dst: "[[1,2],[1,3,4]]",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[[1,2],[3,4]]",
        patch: "[{\"op\":\"copy\",\"from\":0,\"path\":\"/1/0\"}]",
        dst: nil,
        code: 5,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[[1,2],[3,4]]",
        patch: "[{\"op\":\"copy\",\"from\":\"/0/a\",\"path\":\"/1/0\"}]",
        dst: nil,
        code: 7,
        idx: 0,
        ptrCode: 3
    ),
    PatchVector(
        src: "[[1,2],[3,4]]",
        patch: "[{\"op\":\"copy\",\"from\":\"/0/0\",\"path\":\"/1/a\"}]",
        dst: nil,
        code: 7,
        idx: 0,
        ptrCode: 3
    ),
    PatchVector(
        src: "[[1,2],[3,4]]",
        patch: "[{\"op\":\"copy\",\"from\":\"/0/~\",\"path\":\"/1/0\"}]",
        dst: nil,
        code: 7,
        idx: 0,
        ptrCode: 2
    ),
    PatchVector(
        src: "[[1,2],[3,4]]",
        patch: "[{\"op\":\"copy\",\"from\":\"\",\"path\":\"\"}]",
        dst: "[[1,2],[3,4]]",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[[1,2],[3,4]]",
        patch: "[{\"op\":\"copy\",\"from\":\"/0/0\",\"path\":\"\"}]",
        dst: "1",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[1]",
        patch: "[{\"op\":\"test\",\"value\":1}]",
        dst: nil,
        code: 4,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[1]",
        patch: "[{\"op\":\"test\",\"path\":\"/0\"}]",
        dst: nil,
        code: 4,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[1]",
        patch: "[{\"op\":\"test\",\"path\":\"/0\",\"value\":1}]",
        dst: "[1]",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[1]",
        patch: "[{\"op\":\"test\",\"path\":\"/1\",\"value\":1}]",
        dst: nil,
        code: 7,
        idx: 0,
        ptrCode: 3
    ),
    PatchVector(
        src: "[1]",
        patch: "[{\"op\":\"test\",\"path\":\"/~2\",\"value\":1}]",
        dst: nil,
        code: 7,
        idx: 0,
        ptrCode: 2
    ),
    PatchVector(
        src: "[1]",
        patch: "[{\"op\":\"test\",\"path\":\"\",\"value\":2}]",
        dst: nil,
        code: 6,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[1,2,3]",
        patch: "[{\"op\":\"add\",\"path\":\"/3\",\"value\":4},{\"op\":\"remove\",\"path\":\"/1\"},{\"op\":\"replace\",\"path\":\"/0\",\"value\":{\"a\":0}},{\"op\":\"move\",\"from\":\"/0/a\",\"path\":\"/1\"},{\"op\":\"copy\",\"from\":\"/3\",\"path\":\"/0/b\"},{\"op\":\"test\",\"path\":\"/0\",\"value\":{\"b\":4}}]",
        dst: "[{\"b\":4},0,3,4]",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"foo\":null}",
        patch: "[{\"op\":\"add\",\"path\":\"/foo\",\"value\":1}]",
        dst: "{\"foo\":1}",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"a\":{\"foo\":\"bar\",\"baz\":2}}",
        patch: "[{\"op\":\"add\",\"path\":\"/a/foo\",\"value\":[1]}]",
        dst: "{\"a\":{\"foo\":[1],\"baz\":2}}",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"foo\":1,\"bar\":2}",
        patch: "[{\"op\":\"move\",\"from\":\"/bar\",\"path\":\"/foo\"}]",
        dst: "{\"foo\":2}",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"foo\":1,\"bar\":2}",
        patch: "[{\"op\":\"copy\",\"from\":\"/bar\",\"path\":\"/foo\"}]",
        dst: "{\"foo\":2,\"bar\":2}",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "[1,2]",
        patch: "[{\"op\":\"add\",\"path\":\"/0\",\"value\":0}]",
        dst: "[0,1,2]",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"n\":1}",
        patch: "[{\"op\":\"test\",\"path\":\"/n\",\"value\":1.0},{\"op\":\"replace\",\"path\":\"/n\",\"value\":2}]",
        dst: "{\"n\":2}",
        code: 0,
        idx: 0,
        ptrCode: 0
    ),
    PatchVector(
        src: "{\"n\":1}",
        patch: "[{\"op\":\"test\",\"path\":\"/n\",\"value\":1.0},{\"op\":\"test\",\"path\":\"/n\",\"value\":1.5},{\"op\":\"remove\",\"path\":\"/missing\"}]",
        dst: nil,
        code: 6,
        idx: 1,
        ptrCode: 0
    ),
]

let upstreamMergeVectors: [MergeVector] = [
    MergeVector(orig: "{\"a\":\"b\"}", patch: "{\"a\":\"c\"}", expected: "{\"a\":\"c\"}"),
    MergeVector(orig: "{\"a\":\"b\"}", patch: "{\"b\":\"c\"}", expected: "{\"a\":\"b\",\"b\":\"c\"}"),
    MergeVector(orig: "{\"a\":\"b\"}", patch: "{\"a\":null }", expected: "{}"),
    MergeVector(orig: "{\"a\":\"b\"}", patch: "{\"a\":null }", expected: "{}"),
    MergeVector(orig: "{\"a\":\"b\", \"b\":\"c\"}", patch: "{\"a\":null }", expected: "{\"b\":\"c\"}"),
    MergeVector(orig: "{\"a\":[\"b\"] }", patch: "{\"a\":\"c\"}", expected: "{\"a\":\"c\"}"),
    MergeVector(orig: "{\"a\":\"c\"}", patch: "{\"a\":[\"b\"]}", expected: "{\"a\":[\"b\"]}"),
    MergeVector(orig: "{\"a\":{\"b\":\"c\"}}", patch: "{\"a\":{\"b\":\"d\",\"c\":null}}", expected: "{\"a\":{\"b\":\"d\"}}"),
    MergeVector(orig: "{\"a\":{\"b\":\"c\"}}", patch: "{\"a\":[1]}", expected: "{\"a\":[1]}"),
    MergeVector(orig: "[\"a\",\"b\"]", patch: "[\"c\",\"d\"]", expected: "[\"c\",\"d\"]"),
    MergeVector(orig: "{\"a\":\"b\"}", patch: "[\"c\"]", expected: "[\"c\"]"),
    MergeVector(orig: "{\"a\":\"foo\"}", patch: "null", expected: "null"),
    MergeVector(orig: "{\"a\":\"foo\"}", patch: "\"bar\"", expected: "\"bar\""),
    MergeVector(orig: "{\"e\":null}", patch: "{\"a\":1}", expected: "{\"e\":null,\"a\":1}"),
    MergeVector(orig: "[1,2]", patch: "{\"a\":\"b\",\"c\":null}", expected: "{\"a\":\"b\"}"),
    MergeVector(orig: "{}", patch: "{\"a\":{\"bb\":{\"ccc\":null}}}", expected: "{\"a\":{\"bb\":{}}}"),
]
