import CYYJSON
import Foundation
@_spi(Testing) import TJSON

func section(_ name: String, _ before: Int) {
    print("\(name): \(checks - before) checks")
}

func checkLocate(_ name: String, _ str: UnsafePointer<UInt8>?, _ len: Int, _ pos: Int) {
    checks += 1
    var cl = 111, cc = 222, ch = 333
    var sl = 111, sc = 222, sh = 333
    let cok = yyjson_locate_pos(UnsafeRawPointer(str)?.assumingMemoryBound(to: CChar.self), len, pos, &cl, &cc, &ch)
    let sok = spiLocatePos(str, len, pos, &sl, &sc, &sh)
    if cok != sok || cl != sl || cc != sc || ch != sh {
        report(name, 0, "locate pos \(pos)/\(len): C(\(cok), \(cl), \(cc), \(ch)) Swift(\(sok), \(sl), \(sc), \(sh))")
    }
}

func runLocateChecks(_ inputs: [(String, [UInt8])]) {
    var rng = SplitMix64(state: 0x10CA_7E00_1234_5678)
    var extra = inputs
    func add(_ name: String, _ bytes: [UInt8]) {
        extra.append(("locate/" + name, bytes))
    }
    add("newlines", Array("a\nbb\n\nccc\r\nd\n".utf8))
    add("bom-lines", [0xEF, 0xBB, 0xBF] + Array("x\ny é\n中文\n😀😀\nz".utf8))
    add("bom-only", [0xEF, 0xBB, 0xBF])
    add("bom-short", [0xEF, 0xBB])
    add("invalid", [0x80, 0xBF, 0xC0, 0x0A, 0xE0, 0x0A, 0x0A, 0xF0, 0x0A, 0x0A, 0x0A, 0xF8, 0xFF, 0x0A, 0xFE])
    add("truncated-4", Array("ab\n".utf8) + [0xF0, 0x9F])
    add("truncated-3", Array("ab\n".utf8) + [0xE4])
    add("truncated-2", Array("ab\n".utf8) + [0xC3])
    add("only-newlines", [UInt8](repeating: 0x0A, count: 300))
    var random: [UInt8] = []
    for _ in 0 ..< 5000 {
        let r = rng.below(10)
        random.append(r < 2 ? 0x0A : r < 6 ? UInt8(0x20 + rng.below(0x5F)) : UInt8(truncatingIfNeeded: rng.next()))
    }
    add("random", random)

    for (name, bytes) in extra {
        var padded = bytes
        padded.append(contentsOf: [0, 0, 0, 0])
        padded.withUnsafeBufferPointer { buf in
            let str = buf.baseAddress!
            let len = bytes.count
            if len <= 3000 {
                for pos in 0 ... len { checkLocate(name, str, len, pos) }
            } else {
                for pos in 0 ... 64 { checkLocate(name, str, len, pos) }
                for pos in (len - 64) ... len { checkLocate(name, str, len, pos) }
                for _ in 0 ..< 1500 { checkLocate(name, str, len, rng.below(len + 1)) }
            }
            for pos in [len + 1, len + 2, len + 1000, Int.max, -1, Int.min] {
                checkLocate(name, str, len, pos)
            }
            checkLocate(name, str, 0, 0)
            checkLocate(name, str, 0, 1)
            checkLocate(name, nil, len, 0)
            checkLocate(name, nil, 0, 0)
            if len >= 3 {
                for shorter in 0 ..< 3 {
                    for pos in 0 ... shorter + 1 { checkLocate(name, str, shorter, pos) }
                }
            }
        }
    }
}

var numberSuccesses = 0
var numberFailures = 0

func checkNumber(_ name: String, _ text: UnsafePointer<UInt8>?, _ flags: UInt32, mutable: Bool, nullValue: Bool = false) {
    checks += 1
    var cerr = yyjson_read_err(code: 77, msg: nil, pos: 99)
    var serr = SPIReadError()
    let ctext = UnsafeRawPointer(text)?.assumingMemoryBound(to: CChar.self)
    var ctag: UInt64 = 0
    var cbits: UInt64 = 0
    var cend: UnsafePointer<CChar>?
    if mutable {
        var cval = yyjson_mut_val()
        cend = withUnsafeMutablePointer(to: &cval) { yyjson_mut_read_number(ctext, nullValue ? nil : $0, flags, nil, &cerr) }
        ctag = cval.tag
        cbits = cval.uni.u64
    } else {
        var cval = yyjson_val()
        cend = withUnsafeMutablePointer(to: &cval) { yyjson_read_number(ctext, nullValue ? nil : $0, flags, nil, &cerr) }
        ctag = cval.tag
        cbits = cval.uni.u64
    }
    let s = spiReadNumber(text, flags, mutable: mutable, nullValue: nullValue, &serr)
    let what = "number \(mutable ? "mut " : "")"
    if (cend == nil) != (s.consumed == nil) {
        report(name, flags, "\(what)success differs: C \(cend != nil) \(describe(cerr)) Swift \(s.consumed != nil) \(describe(serr))")
        return
    }
    if let cend, let ctext, let consumed = s.consumed, cend - ctext != consumed {
        report(name, flags, "\(what)consumed \(cend - ctext) != \(consumed)")
        return
    }
    if ctag != s.tag || cbits != s.bits {
        report(name, flags, "\(what)value differs: C(tag \(ctag), bits \(cbits)) Swift(tag \(s.tag), bits \(s.bits))")
        return
    }
    if cerr.code != serr.code || cerr.pos != serr.position || !sameMessage(cerr.msg, serr.message) {
        report(name, flags, "\(what)error differs: C\(describe(cerr)) Swift\(describe(serr))")
    }
    if cend != nil { numberSuccesses += 1 } else { numberFailures += 1 }
}

func runReadNumberChecks(_ dir: String, _ mutationsPerLine: Int) {
    let flagSets: [UInt32] = [
        0, 0x200, 0x10, 0x210, 0x20, 0x80, 0x30, 0x90, 0x220, 0x280, 0x230, 0x290, 0xA0, 0x2B0, 0x7FFE, 0xFFFF_FFFF
    ]
    var rng = SplitMix64(state: 0x5EED_0123_4567_89AB)
    let files = collectFiles(dir).filter { $0.hasSuffix(".txt") }
    print("number files: \(files.count)")
    let alphabet: [UInt8] = Array("0123456789+-.eExXabcdefABCDEFnNaAiIfFtTyY \u{0}".utf8)
    var lines = 0

    func run(_ name: String, _ line: [UInt8]) {
        var padded = line
        padded.append(contentsOf: [UInt8](repeating: 0, count: 16))
        padded.withUnsafeBufferPointer { buf in
            for flags in flagSets {
                checkNumber(name, buf.baseAddress, flags, mutable: false)
                checkNumber(name, buf.baseAddress, flags, mutable: true)
            }
        }
    }

    for path in files {
        guard let data = FileManager.default.contents(atPath: path) else { continue }
        let name = String(path.dropFirst(dir.count + 1))
        var index = 0
        for raw in data.split(separator: 0x0A, omittingEmptySubsequences: false) {
            index += 1
            var line = [UInt8](raw)
            if line.last == 0x0D { line.removeLast() }
            lines += 1
            run("\(name):\(index)", line)
            if line.isEmpty || line[0] == 0x23 { continue }
            for _ in 0 ..< mutationsPerLine {
                var mutated = line
                let edits = 1 + rng.below(2)
                for _ in 0 ..< edits where !mutated.isEmpty {
                    let pos = rng.below(mutated.count)
                    switch rng.below(4) {
                    case 0: mutated[pos] = alphabet[rng.below(alphabet.count)]
                    case 1: mutated.remove(at: pos)
                    case 2: mutated.insert(alphabet[rng.below(alphabet.count)], at: pos)
                    default: mutated.removeSubrange(pos...)
                    }
                }
                run("\(name):\(index)[mutated]", mutated)
            }
        }
    }
    print("number lines: \(lines), outcomes: \(numberSuccesses) read, \(numberFailures) rejected")

    var sample: [UInt8] = Array("123".utf8) + [0, 0, 0, 0]
    sample.withUnsafeBufferPointer { buf in
        for flags in flagSets {
            for mutable in [false, true] {
                checkNumber("null-dat", nil, flags, mutable: mutable)
                checkNumber("null-val", buf.baseAddress, flags, mutable: mutable, nullValue: true)
                checkNumber("null-both", nil, flags, mutable: mutable, nullValue: true)
            }
        }
    }
    sample = []
}

struct StreamCookie {
    var data: UnsafePointer<UInt8>
    var count: Int
    var pos = 0
    var failAt = -1
    var fakeSize = -1
    var maxChunk = Int.max
}

func streamTake(_ ctx: UnsafeMutableRawPointer, _ buf: UnsafeMutablePointer<CChar>, _ n: Int) -> Int {
    let cookie = ctx.assumingMemoryBound(to: StreamCookie.self)
    if cookie.pointee.failAt >= 0, cookie.pointee.pos >= cookie.pointee.failAt {
        errno = EIO
        return -1
    }
    var take = min(n, cookie.pointee.count - cookie.pointee.pos, cookie.pointee.maxChunk)
    if cookie.pointee.failAt >= 0 { take = min(take, cookie.pointee.failAt - cookie.pointee.pos) }
    if take > 0 { memcpy(buf, cookie.pointee.data + cookie.pointee.pos, take) }
    cookie.pointee.pos += take
    return take
}

func streamMove(_ ctx: UnsafeMutableRawPointer, _ offset: Int, _ whence: Int32) -> Int {
    let cookie = ctx.assumingMemoryBound(to: StreamCookie.self)
    let size = cookie.pointee.fakeSize
    var target: Int
    switch whence {
    case SEEK_SET: target = offset
    case SEEK_CUR: target = cookie.pointee.pos + offset
    default: target = size + offset
    }
    if target < 0 { target = 0 }
    cookie.pointee.pos = min(target, cookie.pointee.count)
    return target
}

#if canImport(Darwin)
let streamRead: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutablePointer<CChar>?, Int32) -> Int32 = { ctx, buf, n in
    Int32(streamTake(ctx!, buf!, Int(n)))
}

let streamSeek: @convention(c) (UnsafeMutableRawPointer?, fpos_t, Int32) -> fpos_t = { ctx, offset, whence in
    fpos_t(streamMove(ctx!, Int(offset), whence))
}

func openStream(_ cookie: UnsafeMutablePointer<StreamCookie>, seekable: Bool) -> JSONFileStream? {
    funopen(cookie, streamRead, nil, seekable ? streamSeek : nil, nil)
}
#elseif canImport(Glibc)
let streamRead: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutablePointer<CChar>?, Int) -> Int = { ctx, buf, n in
    streamTake(ctx!, buf!, n)
}

let streamSeek: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutablePointer<__off64_t>?, Int32) -> Int32 = { ctx, offset, whence in
    offset!.pointee = __off64_t(streamMove(ctx!, Int(offset!.pointee), whence))
    return 0
}

func openStream(_ cookie: UnsafeMutablePointer<StreamCookie>, seekable: Bool) -> JSONFileStream? {
    fopencookie(cookie, "r", cookie_io_functions_t(read: streamRead, write: nil, seek: seekable ? streamSeek : nil, close: nil))
}
#else
func openStream(_ cookie: UnsafeMutablePointer<StreamCookie>, seekable: Bool) -> JSONFileStream? {
    nil
}
#endif

func checkDocs(_ name: String, _ flags: UInt32, _ what: String, _ cdoc: UnsafeMutablePointer<yyjson_doc>?, _ cerr: yyjson_read_err, _ sdoc: UnsafeJSONDocument?, _ serr: SPIReadError) {
    if (cdoc == nil) != (sdoc == nil) {
        report(name, flags, "\(what): doc presence differs: C \(cdoc != nil) \(describe(cerr)) Swift \(sdoc != nil) \(describe(serr))")
        return
    }
    if cerr.code != serr.code || cerr.pos != serr.position || !sameMessage(cerr.msg, serr.message) {
        report(name, flags, "\(what): error differs: C\(describe(cerr)) Swift\(describe(serr))")
        return
    }
    outcomeCodes[cerr.code, default: 0] += 1
    if let cdoc, let sdoc {
        if yyjson_doc_get_read_size(cdoc) != sdoc.readSize {
            report(name, flags, "\(what): read size \(yyjson_doc_get_read_size(cdoc)) != \(sdoc.readSize)")
            return
        }
        if yyjson_doc_get_val_count(cdoc) != sdoc.valueCount {
            report(name, flags, "\(what): value count \(yyjson_doc_get_val_count(cdoc)) != \(sdoc.valueCount)")
            return
        }
        if let d = compareValues(yyjson_doc_get_root(cdoc), sdoc.root) {
            report(name, flags, "\(what): \(d)")
        }
    }
}

func checkReadFile(_ name: String, _ path: String?, _ flags: UInt32, failAt: Int = -2) -> Int {
    checks += 1
    var cerr = yyjson_read_err(code: 77, msg: nil, pos: 99)
    var serr = SPIReadError()
    let cst = UnsafeMutablePointer<TestAlloc>.allocate(capacity: 1)
    let sst = UnsafeMutablePointer<TestAlloc>.allocate(capacity: 1)
    cst.initialize(to: TestAlloc(failAt: failAt))
    sst.initialize(to: TestAlloc(failAt: failAt))
    defer {
        cst.deinitialize(count: 1)
        sst.deinitialize(count: 1)
        cst.deallocate()
        sst.deallocate()
    }
    let salc = JSONAllocator(malloc: testMalloc, realloc: testRealloc, free: testFree, context: sst)
    let custom = failAt >= -1
    let calcStorage = UnsafeMutablePointer<yyjson_alc>.allocate(capacity: 1)
    calcStorage.initialize(to: yyjson_alc(malloc: testMalloc, realloc: testRealloc, free: testFree, ctx: cst))
    defer { calcStorage.deallocate() }
    let calcPtr: UnsafePointer<yyjson_alc>? = custom ? UnsafePointer(calcStorage) : nil
    let cdoc: UnsafeMutablePointer<yyjson_doc>?
    let sdoc: UnsafeJSONDocument?
    if let path {
        cdoc = path.withCString { yyjson_read_file($0, flags, calcPtr, &cerr) }
        sdoc = path.withCString { spiReadFile($0, flags, &serr, custom ? salc : nil) }
    } else {
        cdoc = yyjson_read_file(nil, flags, calcPtr, &cerr)
        sdoc = spiReadFile(nil, flags, &serr, custom ? salc : nil)
    }
    checkDocs(name, flags, "read_file\(custom ? " alloc fail \(failAt)" : "")", cdoc, cerr, sdoc, serr)
    yyjson_doc_free(cdoc)
    sdoc?.free()
    if custom {
        if cst.pointee.sizes != sst.pointee.sizes {
            report(name, flags, "read_file allocation sequence differs: C \(cst.pointee.sizes) Swift \(sst.pointee.sizes)")
        }
        if cst.pointee.live != 0 || sst.pointee.live != 0 {
            report(name, flags, "read_file leak: C live \(cst.pointee.live) Swift live \(sst.pointee.live)")
        }
    }
    return cst.pointee.count
}

enum FPMode {
    case file(offset: Int)
    case stream(maxChunk: Int, failAt: Int)
    case fakeSize(Int)
    case null
}

func checkReadFP(_ name: String, _ path: String, _ bytes: [UInt8], _ flags: UInt32, _ mode: FPMode, failAt: Int = -2) -> Int {
    checks += 1
    var cerr = yyjson_read_err(code: 77, msg: nil, pos: 99)
    var serr = SPIReadError()
    let cst = UnsafeMutablePointer<TestAlloc>.allocate(capacity: 1)
    let sst = UnsafeMutablePointer<TestAlloc>.allocate(capacity: 1)
    let ccookie = UnsafeMutablePointer<StreamCookie>.allocate(capacity: 1)
    let scookie = UnsafeMutablePointer<StreamCookie>.allocate(capacity: 1)
    cst.initialize(to: TestAlloc(failAt: failAt))
    sst.initialize(to: TestAlloc(failAt: failAt))
    defer {
        cst.deinitialize(count: 1)
        sst.deinitialize(count: 1)
        cst.deallocate()
        sst.deallocate()
        ccookie.deallocate()
        scookie.deallocate()
    }
    let salc = JSONAllocator(malloc: testMalloc, realloc: testRealloc, free: testFree, context: sst)
    let custom = failAt >= -1
    let calcStorage = UnsafeMutablePointer<yyjson_alc>.allocate(capacity: 1)
    calcStorage.initialize(to: yyjson_alc(malloc: testMalloc, realloc: testRealloc, free: testFree, ctx: cst))
    defer { calcStorage.deallocate() }
    let calcPtr: UnsafePointer<yyjson_alc>? = custom ? UnsafePointer(calcStorage) : nil
    var what = "read_fp"

    return bytes.withUnsafeBufferPointer { buf -> Int in
        var cfp: JSONFileStream?
        var sfp: JSONFileStream?
        switch mode {
        case .file(let offset):
            what += " offset \(offset)"
            cfp = fopen(path, "rb")
            sfp = fopen(path, "rb")
            if offset > 0 {
                if let cfp { fseek(cfp, numericCast(offset), SEEK_SET) }
                if let sfp { fseek(sfp, numericCast(offset), SEEK_SET) }
            }
        case .stream(let maxChunk, let streamFail):
            what += " stream chunk \(maxChunk) fail \(streamFail)"
            let base = buf.baseAddress ?? UnsafePointer(bitPattern: 16)!
            ccookie.initialize(to: StreamCookie(data: base, count: buf.count, failAt: streamFail, maxChunk: maxChunk))
            scookie.initialize(to: StreamCookie(data: base, count: buf.count, failAt: streamFail, maxChunk: maxChunk))
            cfp = openStream(ccookie, seekable: false)
            sfp = openStream(scookie, seekable: false)
        case .fakeSize(let size):
            what += " fake size \(size)"
            let base = buf.baseAddress ?? UnsafePointer(bitPattern: 16)!
            ccookie.initialize(to: StreamCookie(data: base, count: buf.count, fakeSize: size))
            scookie.initialize(to: StreamCookie(data: base, count: buf.count, fakeSize: size))
            cfp = openStream(ccookie, seekable: true)
            sfp = openStream(scookie, seekable: true)
        case .null:
            what += " null"
        }
        if custom { what += " alloc fail \(failAt)" }
        let cdoc = yyjson_read_fp(cfp, flags, calcPtr, &cerr)
        let sdoc = spiReadFP(sfp, flags, &serr, custom ? salc : nil)
        checkDocs(name, flags, what, cdoc, cerr, sdoc, serr)
        if let cfp, let sfp {
            let cpos = ftell(cfp)
            let spos = ftell(sfp)
            if cpos != spos || feof(cfp) != feof(sfp) || ferror(cfp) != ferror(sfp) {
                report(name, flags, "\(what): stream state differs: C(pos \(cpos), eof \(feof(cfp)), err \(ferror(cfp))) Swift(pos \(spos), eof \(feof(sfp)), err \(ferror(sfp)))")
            }
        }
        yyjson_doc_free(cdoc)
        sdoc?.free()
        if let cfp { fclose(cfp) }
        if let sfp { fclose(sfp) }
        if custom {
            if cst.pointee.sizes != sst.pointee.sizes {
                report(name, flags, "\(what): allocation sequence differs: C \(cst.pointee.sizes) Swift \(sst.pointee.sizes)")
            }
            if cst.pointee.live != 0 || sst.pointee.live != 0 {
                report(name, flags, "\(what): leak: C live \(cst.pointee.live) Swift live \(sst.pointee.live)")
            }
        }
        return cst.pointee.count
    }
}

func runFileChecks(_ root: String, _ files: [String], _ tmpDir: String?) {
    var rng = SplitMix64(state: 0xF11E_F11E_0BAD_5EED)
    let flagSets: [UInt32] = [0, 0x01, 0x7FFE, 0x20, 0x02, 0x142]
    var targets: [(String, String)] = files.map { (String($0.dropFirst(root.count + 1)), $0) }
    targets.append(("missing", root + "/this-file-does-not-exist.json"))
    targets.append(("directory", root))
    targets.append(("dev-null", "/dev/null"))
    targets.append(("empty-path", ""))
    if let tmpDir {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: tmpDir, withIntermediateDirectories: true)
        let cases: [(String, [UInt8])] = [
            ("empty.json", []),
            ("spaces.json", Array("  \n\t ".utf8)),
            ("one.json", Array("1".utf8)),
            ("exact-64.json", Array(("[\"" + String(repeating: "a", count: 60) + "\"]").utf8)),
            ("exact-63.json", Array(("[\"" + String(repeating: "a", count: 59) + "\"]").utf8)),
            ("exact-65.json", Array(("[\"" + String(repeating: "a", count: 61) + "\"]").utf8)),
            ("exact-192.json", Array(("[\"" + String(repeating: "b", count: 188) + "\"]").utf8)),
            ("bom.json", [0xEF, 0xBB, 0xBF] + Array("{\"a\":[1,2,3]}".utf8)),
            ("large.json", Array(("[" + (0 ..< 40000).map { "{\"id\":\($0),\"name\":\"item \($0)\",\"v\":[\($0).5,true,null]}" }.joined(separator: ",") + "]").utf8))
        ]
        for (file, bytes) in cases {
            let path = tmpDir + "/" + file
            if fm.createFile(atPath: path, contents: Data(bytes)) {
                targets.append(("tmp/" + file, path))
            }
        }
    }

    for flags in flagSets {
        _ = checkReadFile("null-path", nil, flags)
        _ = checkReadFP("null-file", "", [], flags, .null)
    }

    for (name, path) in targets {
        let bytes = FileManager.default.contents(atPath: path).map { [UInt8]($0) } ?? []
        for flags in flagSets {
            _ = checkReadFile(name, path, flags)
            _ = checkReadFP(name, path, bytes, flags, .file(offset: 0))
            _ = checkReadFP(name, path, bytes, flags, .stream(maxChunk: Int.max, failAt: -1))
        }
        for flags in [0, 0x7FFE] as [UInt32] {
            let offsets = [1, 2, bytes.count / 2, max(bytes.count - 1, 0), bytes.count, bytes.count + 10, rng.below(bytes.count + 1)]
            for offset in offsets {
                _ = checkReadFP(name, path, bytes, flags, .file(offset: offset))
            }
            _ = checkReadFP(name, path, bytes, flags, .stream(maxChunk: 1 + rng.below(100), failAt: -1))
            _ = checkReadFP(name, path, bytes, flags, .stream(maxChunk: 7, failAt: -1))
            for failPos in [0, 1, 63, 64, 65, bytes.count / 2, max(bytes.count - 1, 0), bytes.count] {
                _ = checkReadFP(name, path, bytes, flags, .stream(maxChunk: Int.max, failAt: failPos))
            }
            for size in [bytes.count, bytes.count + 1, bytes.count + 100, max(bytes.count - 1, 1), bytes.count / 2 + 1] {
                _ = checkReadFP(name, path, bytes, flags, .fakeSize(size))
            }
        }
        for flags in [0, 0x20] as [UInt32] {
            var total = checkReadFile(name, path, flags, failAt: -1)
            for failAt in 0 ..< min(total, 12) {
                _ = checkReadFile(name, path, flags, failAt: failAt)
            }
            total = checkReadFP(name, path, bytes, flags, .file(offset: 0), failAt: -1)
            for failAt in 0 ..< min(total, 12) {
                _ = checkReadFP(name, path, bytes, flags, .file(offset: 0), failAt: failAt)
            }
            total = checkReadFP(name, path, bytes, flags, .stream(maxChunk: Int.max, failAt: -1), failAt: -1)
            for failAt in 0 ..< min(total, 24) {
                _ = checkReadFP(name, path, bytes, flags, .stream(maxChunk: Int.max, failAt: -1), failAt: failAt)
            }
        }
    }
}

struct DocPair {
    var c: UnsafeMutablePointer<yyjson_doc>
    var s: UnsafeJSONDocument

    static func read(_ bytes: [UInt8], _ flags: UInt32) -> DocPair? {
        if bytes.isEmpty { return nil }
        return bytes.withUnsafeBytes { raw -> DocPair? in
            let cdoc = yyjson_read_opts(UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self)), raw.count, flags & ~1, nil, nil)
            let sdoc = try? UnsafeJSONDocument.read(raw, options: JSONReadOptions(rawValue: flags))
            guard let cdoc, let sdoc else {
                yyjson_doc_free(cdoc)
                sdoc?.free()
                return nil
            }
            return DocPair(c: cdoc, s: sdoc)
        }
    }

    func free() {
        yyjson_doc_free(c)
        s.free()
    }
}

var equalTrue = 0
var equalFalse = 0

func checkEquals(_ name: String, _ flags: UInt32, _ cl: UnsafeMutablePointer<yyjson_val>?, _ cr: UnsafeMutablePointer<yyjson_val>?, _ sl: UnsafeJSONValue, _ sr: UnsafeJSONValue) {
    checks += 1
    let c = yyjson_equals(cl, cr)
    let s = spiValEquals(sl, sr)
    if c { equalTrue += 1 } else { equalFalse += 1 }
    if c != s {
        report(name, flags, "equals differs: C \(c) Swift \(s)")
    }
}

func checkEqualsDeep(_ name: String, _ flags: UInt32, _ a: DocPair, _ b: DocPair) {
    let ca = yyjson_doc_get_root(a.c)
    let cb = yyjson_doc_get_root(b.c)
    checkEquals(name, flags, ca, cb, a.s.root, b.s.root)
    checkEquals(name, flags, cb, ca, b.s.root, a.s.root)

    if yyjson_is_arr(ca), yyjson_is_arr(cb), let sa = a.s.root.array, let sb = b.s.root.array {
        var cia = yyjson_arr_iter_with(ca)
        var cib = yyjson_arr_iter_with(cb)
        var sia = sa.makeIterator()
        var sib = sb.makeIterator()
        var n = 0
        while n < 64, let x = yyjson_arr_iter_next(&cia), let y = yyjson_arr_iter_next(&cib), let sx = sia.next(), let sy = sib.next() {
            checkEquals(name + "[\(n)]", flags, x, y, sx, sy)
            n += 1
        }
    }
    if yyjson_is_obj(ca), yyjson_is_obj(cb), let sa = a.s.root.object, let sb = b.s.root.object {
        var cia = yyjson_obj_iter_with(ca)
        var cib = yyjson_obj_iter_with(cb)
        var sia = sa.makeIterator()
        var sib = sb.makeIterator()
        var n = 0
        while n < 64, let x = yyjson_obj_iter_next(&cia), let y = yyjson_obj_iter_next(&cib), let sx = sia.next(), let sy = sib.next() {
            checkEquals(name + "{\(n)}", flags, yyjson_obj_iter_get_val(x), yyjson_obj_iter_get_val(y), sx.value, sy.value)
            checkEquals(name + "{\(n)}k", flags, x, yyjson_obj_iter_get_val(y), sx.key, sy.value)
            n += 1
        }
    }
}

func rotateKeys(_ val: UnsafeMutablePointer<yyjson_mut_val>?, _ rng: inout SplitMix64, _ depth: Int) {
    guard let val, depth < 512 else { return }
    if yyjson_mut_is_obj(val) {
        let n = yyjson_mut_obj_size(val)
        if n > 1 { yyjson_mut_obj_rotate(val, rng.below(n)) }
        var iter = yyjson_mut_obj_iter_with(val)
        while let key = yyjson_mut_obj_iter_next(&iter) {
            rotateKeys(yyjson_mut_obj_iter_get_val(key), &rng, depth + 1)
        }
    } else if yyjson_mut_is_arr(val) {
        var iter = yyjson_mut_arr_iter_with(val)
        while let item = yyjson_mut_arr_iter_next(&iter) {
            rotateKeys(item, &rng, depth + 1)
        }
    }
}

func rotatedCopy(_ doc: UnsafeMutablePointer<yyjson_doc>, _ rng: inout SplitMix64) -> [UInt8]? {
    guard let mdoc = yyjson_doc_mut_copy(doc, nil) else { return nil }
    defer { yyjson_mut_doc_free(mdoc) }
    rotateKeys(yyjson_mut_doc_get_root(mdoc), &rng, 0)
    var len = 0
    guard let out = yyjson_mut_write(mdoc, 0, &len) else { return nil }
    defer { free(out) }
    return [UInt8](UnsafeRawBufferPointer(start: out, count: len))
}

func runEqualsChecks(_ inputs: [(String, [UInt8])]) {
    var rng = SplitMix64(state: 0xE0A1_5E0A_1500_0001)
    let flagSets: [UInt32] = [0, 0x20, 0x80, 0x7FFE & ~0x20, 0x7FFE]
    let usable = inputs.filter { $0.1.count <= 1 << 20 }

    let pairs: [(String, String)] = [
        ("0", "-0"), ("1", "1.0"), ("1", "1"), ("-1", "18446744073709551615"), ("9223372036854775808", "-9223372036854775808"),
        ("9223372036854775807", "9223372036854775807"), ("0.0", "-0.0"), ("1e2", "100"), ("1e2", "100.0"), ("NaN", "nan"),
        ("Infinity", "inf"), ("Infinity", "-Infinity"), ("\"a\"", "\"a\""), ("\"a\"", "\"b\""), ("\"a\"", "\"\\u0061\""), ("\"\"", "\"\""),
        ("\"a\\u0000b\"", "\"a\\u0000c\""), ("null", "null"), ("true", "true"), ("true", "false"), ("null", "false"),
        ("[]", "[]"), ("{}", "{}"), ("[]", "{}"), ("[1,2,3]", "[1,2,3]"), ("[1,2,3]", "[1,2,4]"), ("[1,2,3]", "[1,2]"),
        ("[[],[[]]]", "[[],[[]]]"), ("[[],[[]]]", "[[],[{}]]"),
        ("{\"a\":1,\"b\":2,\"c\":3}", "{\"c\":3,\"a\":1,\"b\":2}"), ("{\"a\":1,\"b\":2,\"c\":3}", "{\"c\":3,\"b\":2,\"a\":1}"),
        ("{\"a\":1,\"b\":2,\"c\":3}", "{\"a\":1,\"b\":2,\"d\":3}"), ("{\"a\":1,\"b\":2}", "{\"a\":1,\"b\":2,\"c\":3}"),
        ("{\"a\":1,\"a\":2}", "{\"a\":2,\"a\":1}"), ("{\"a\":1,\"a\":1}", "{\"a\":1,\"b\":1}"), ("{\"a\":1,\"b\":1}", "{\"a\":1,\"a\":1}"),
        ("{\"a\":1,\"a\":2,\"a\":3}", "{\"a\":3,\"a\":1,\"a\":2}"), ("{\"a\":{\"x\":[1,{\"y\":null}]}}", "{\"a\":{\"x\":[1,{\"y\":null}]}}"),
        ("{\"a\":{\"x\":[1,{\"y\":null}]}}", "{\"a\":{\"x\":[1,{\"y\":false}]}}"), ("{\"\":1}", "{\"\":1}"), ("{\"ab\":1}", "{\"a\":1}"),
        ("{\"k\":1,\"l\":2,\"m\":3,\"n\":4}", "{\"n\":4,\"m\":3,\"l\":2,\"k\":1}"), ("{\"k\":1,\"l\":2,\"m\":3,\"n\":4}", "{\"l\":2,\"k\":1,\"n\":4,\"m\":3}"),
        ("123456789012345678901234567890", "123456789012345678901234567890"), ("123456789012345678901234567890", "123456789012345678901234567891"),
        ("1.5", "1.5"), ("1.5", "1.50"), ("[1.5]", "[\"1.5\"]"), ("0x10", "16"), ("'a'", "\"a\""), ("{a:1}", "{\"a\":1}"),
        (String(repeating: "[", count: 5000) + String(repeating: "]", count: 5000), String(repeating: "[", count: 5000) + String(repeating: "]", count: 5000)),
        (String(repeating: "{\"a\":", count: 3000) + "1" + String(repeating: "}", count: 3000), String(repeating: "{\"a\":", count: 3000) + "2" + String(repeating: "}", count: 3000))
    ]
    for (index, pair) in pairs.enumerated() {
        for flags in flagSets {
            guard let a = DocPair.read(Array(pair.0.utf8), flags) else { continue }
            defer { a.free() }
            guard let b = DocPair.read(Array(pair.1.utf8), flags) else { continue }
            defer { b.free() }
            checkEqualsDeep("pair \(index)", flags, a, b)
        }
    }

    for (index, input) in usable.enumerated() {
        let (name, bytes) = input
        for flags in flagSets {
            guard let a = DocPair.read(bytes, flags) else { continue }
            defer { a.free() }

            if let same = DocPair.read(bytes, flags) {
                checkEqualsDeep(name + " vs itself", flags, a, same)
                same.free()
            }
            checkEquals(name + " identity", flags, yyjson_doc_get_root(a.c), yyjson_doc_get_root(a.c), a.s.root, a.s.root)

            for other in [index + 1, rng.below(usable.count), rng.below(usable.count)] where other < usable.count {
                if let b = DocPair.read(usable[other].1, flags) {
                    checkEqualsDeep(name + " vs " + usable[other].0, flags, a, b)
                    b.free()
                }
            }

            for alt in flagSets where alt != flags {
                if let b = DocPair.read(bytes, alt) {
                    checkEqualsDeep(name + " vs flags \(alt)", flags, a, b)
                    b.free()
                }
            }

            if flags == 0, let rotated = rotatedCopy(a.c, &rng) {
                for alt in [0, 0x20] as [UInt32] {
                    if let b = DocPair.read(rotated, alt) {
                        checkEqualsDeep(name + " vs rotated", alt, a, b)
                        b.free()
                    }
                }
            }

            var mutated = bytes
            for round in 0 ..< 24 {
                mutated = bytes
                let edits = 1 + rng.below(2)
                for _ in 0 ..< edits {
                    let pos = rng.below(mutated.count)
                    let c = mutated[pos]
                    if c >= 0x30, c <= 0x39 {
                        mutated[pos] = UInt8(0x30 + rng.below(10))
                    } else if c >= 0x61, c <= 0x7A {
                        mutated[pos] = UInt8(0x61 + rng.below(26))
                    } else if c >= 0x41, c <= 0x5A {
                        mutated[pos] = UInt8(0x41 + rng.below(26))
                    } else if round & 1 == 0 {
                        mutated[pos] = UInt8(truncatingIfNeeded: rng.next())
                    }
                }
                if let b = DocPair.read(mutated, flags) {
                    checkEqualsDeep(name + " vs mutated", flags, a, b)
                    b.free()
                }
            }
        }
    }
    print("equals outcomes: \(equalTrue) true, \(equalFalse) false")
}

func runMaxMemoryChecks() {
    var rng = SplitMix64(state: 0x4D45_4D4F_5259_0001)
    let flagSets: [UInt32] = [0, 1, 2, 3, 0x20, 0x7FFE, 0x7FFF, 0xFFFF_FFFF, 0xFFFF_FFFC]
    var lens: [Int] = Array(0 ... 600)
    for shift in 0 ..< 64 {
        let base = Int(bitPattern: UInt(1) << UInt(shift))
        for delta in -3 ... 3 { lens.append(base &+ delta) }
    }
    for mul in [12, 13] as [UInt] {
        let limit = (UInt.max - 256 - mul) / mul
        for delta in -300 ... 300 {
            lens.append(Int(bitPattern: limit &+ UInt(bitPattern: delta)))
        }
    }
    for delta in 0 ... 300 {
        lens.append(Int(bitPattern: UInt.max - UInt(delta)))
        lens.append(Int.max - delta)
        lens.append(Int.min + delta)
    }
    for _ in 0 ..< 20000 {
        let value = rng.next() >> UInt64(rng.below(64))
        lens.append(Int(truncatingIfNeeded: value))
    }
    for len in lens {
        for flags in flagSets {
            checks += 1
            let c = yyjson_read_max_memory_usage(len, flags)
            let s = spiReadMaxMemoryUsage(len, flags)
            if c != s {
                report("max_memory_usage(\(len))", flags, "C \(c) != Swift \(s)")
            }
        }
    }
}

func runMiscChecks(_ args: [String]) {
    guard args.count >= 2 else {
        print("usage: tjson-diff misc <json-dir> <num-dir> [tmp-dir] [number-mutations-per-line]")
        exit(2)
    }
    let tmpDir = args.count >= 3 ? args[2] : nil
    let numberMutations = args.count >= 4 ? Int(args[3]) ?? 3 : 3
    let files = collectFiles(args[0])
    print("files: \(files.count)")
    var inputs = incrSyntheticInputs()
    for path in files {
        guard let data = FileManager.default.contents(atPath: path) else { continue }
        inputs.append((String(path.dropFirst(args[0].count + 1)), [UInt8](data)))
    }

    var before = checks
    runLocateChecks(inputs)
    section("locate_pos", before)

    before = checks
    runReadNumberChecks(args[1], numberMutations)
    section("read_number", before)

    before = checks
    runFileChecks(args[0], files, tmpDir)
    print("file outcomes by code: \(outcomeSummary())")
    section("read_file/read_fp", before)

    before = checks
    runEqualsChecks(inputs)
    section("equals", before)

    before = checks
    runMaxMemoryChecks()
    section("read_max_memory_usage", before)

    before = checks
    runVersionChecks()
    section("version", before)

    before = checks
    runLegacyPointerChecks(inputs)
    section("deprecated get_pointer aliases", before)

    before = checks
    runAddHelperChecks(4000)
    section("add helpers and key operations", before)

    before = checks
    runBuilderChecks(3000)
    section("builders, copying setters and unchecked accessors", before)

    before = checks
    runTypedPointerChecks(inputs)
    section("typed and byte-buffer pointer getters", before)

    before = checks
    runPointerWrapperChecks(inputs)
    section("pointer wrappers with context and errors", before)

    before = checks
    runWriteNumberChecks(200_000)
    section("writeNumber", before)

    before = checks
    runTagConstantChecks()
    section("tag constants", before)

    before = checks
    runAccessorChecks(inputs)
    section("accessors, predicates and setters", before)

    before = checks
    runStreamWriteChecks(inputs, tmpDir)
    section("file and stream writing", before)
}
