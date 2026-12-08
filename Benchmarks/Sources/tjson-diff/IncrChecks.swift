import CYYJSON
import Foundation
@_spi(Testing) import TJSON

struct IncrSchedule {
    enum Kind {
        case fixed(Int)
        case random(Int)
        case whole
        case wobble(Int)
    }

    var kind: Kind
    var rng: SplitMix64
    var high = 0

    init(_ kind: Kind, seed: UInt64 = 1) {
        self.kind = kind
        rng = SplitMix64(state: seed)
    }

    var label: String {
        switch kind {
        case .fixed(let n): return "fixed(\(n))"
        case .random(let n): return "random(\(n))"
        case .whole: return "whole"
        case .wobble(let n): return "wobble(\(n))"
        }
    }

    mutating func next(_ total: Int) -> Int {
        let value: Int
        switch kind {
        case .fixed(let n):
            value = min(total, high + n)
        case .random(let n):
            value = min(total, high + 1 + rng.below(n))
        case .whole:
            value = total
        case .wobble(let n):
            if high > 1, rng.below(4) == 0 {
                return 1 + rng.below(high)
            }
            value = min(total, high + 1 + rng.below(n))
        }
        high = max(high, value)
        return value
    }
}

@inline(__always)
func sameMessage(_ c: UnsafePointer<CChar>?, _ s: String) -> Bool {
    guard let c else { return s.isEmpty }
    return s.withCString { strcmp($0, c) == 0 }
}

func describe(_ err: yyjson_read_err) -> String {
    "(\(err.code), \(err.pos), \(err.msg.map { String(cString: $0) } ?? "<null>"))"
}

func describe(_ err: SPIReadError) -> String {
    "(\(err.code), \(err.position), \(err.message))"
}

func compareValuesLoose(_ c: UnsafeMutablePointer<yyjson_val>, _ s: UnsafeJSONValue) -> String? {
    let ctag = UInt8(truncatingIfNeeded: c.pointee.tag)
    if ctag != s.tag { return "tag \(ctag) != \(s.tag)" }
    let clen = Int(truncatingIfNeeded: c.pointee.tag >> 8)
    if clen != s.count { return "len \(clen) != \(s.count)" }
    switch s.type {
    case .raw, .string:
        let sp = s.type == .raw ? s.rawUTF8! : s.utf8!
        if clen > 0, memcmp(c.pointee.uni.str, sp.baseAddress!, clen) != 0 { return "bytes differ" }
        if UInt8(bitPattern: c.pointee.uni.str[clen]) != sp.baseAddress![clen] { return "terminator byte differs" }
    case .number:
        if c.pointee.uni.u64 != s.uncheckedUInt64 {
            return "number bits \(c.pointee.uni.u64) != \(s.uncheckedUInt64)"
        }
    case .array:
        var ci = yyjson_arr_iter_with(c)
        var si = s.array!.makeIterator()
        while let cv = yyjson_arr_iter_next(&ci) {
            guard let sv = si.next() else { return "array shorter" }
            if let d = compareValuesLoose(cv, sv) { return d }
        }
        if si.next() != nil { return "array longer" }
    case .object:
        var ci = yyjson_obj_iter_with(c)
        var si = s.object!.makeIterator()
        while let ck = yyjson_obj_iter_next(&ci) {
            guard let (sk, sv) = si.next() else { return "object shorter" }
            if let d = compareValuesLoose(ck, sk) { return d }
            if let d = compareValuesLoose(yyjson_obj_iter_get_val(ck), sv) { return d }
        }
        if si.next() != nil { return "object longer" }
    default:
        break
    }
    return nil
}

struct TestAlloc {
    var count = 0
    var failAt = -1
    var live = 0
    var sizes: [Int] = []
}

let testMalloc: @convention(c) (UnsafeMutableRawPointer?, Int) -> UnsafeMutableRawPointer? = { ctx, size in
    let st = ctx!.assumingMemoryBound(to: TestAlloc.self)
    let index = st.pointee.count
    st.pointee.count += 1
    st.pointee.sizes.append(size)
    if index == st.pointee.failAt || exceedsAllocationLimit(size) { return nil }
    st.pointee.live += 1
    return malloc(size)
}

let testRealloc: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int, Int) -> UnsafeMutableRawPointer? = { ctx, ptr, old, size in
    let st = ctx!.assumingMemoryBound(to: TestAlloc.self)
    let index = st.pointee.count
    st.pointee.count += 1
    st.pointee.sizes.append(old)
    st.pointee.sizes.append(size)
    if index == st.pointee.failAt || exceedsAllocationLimit(size) { return nil }
    return realloc(ptr, size)
}

let testFree: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> Void = { ctx, ptr in
    let st = ctx!.assumingMemoryBound(to: TestAlloc.self)
    if ptr != nil { st.pointee.live -= 1 }
    free(ptr)
}

func materialize(_ schedule: IncrSchedule, _ total: Int) -> [Int] {
    var schedule = schedule
    var result: [Int] = []
    while true {
        let value = schedule.next(total)
        result.append(value)
        if value >= total { break }
    }
    return result
}

func checkIncrAlloc(_ name: String, _ bytes: UnsafeRawBufferPointer, _ flags: UInt32, _ lens: [Int], _ failAt: Int) -> Int {
    let count = checkIncrAllocOnce(name, bytes, flags, lens, failAt)
    spiReadsWithLongStringReaders = true
    let countLong = checkIncrAllocOnce(name + " (long-string reader)", bytes, flags, lens, failAt)
    spiReadsWithLongStringReaders = false
    if count != countLong {
        report(name, flags, "allocations \(count) and \(countLong) with the long-string reader")
    }
    return count
}

func checkIncrAllocOnce(_ name: String, _ bytes: UnsafeRawBufferPointer, _ flags: UInt32, _ lens: [Int], _ failAt: Int) -> Int {
    checks += 1
    let len = bytes.count
    totalBytes += Int64(len)
    let cap = len + 4 + incrGuard
    let cbuf = UnsafeMutablePointer<UInt8>.allocate(capacity: cap)
    let sbuf = UnsafeMutablePointer<UInt8>.allocate(capacity: cap)
    let rbuf = UnsafeMutablePointer<UInt8>.allocate(capacity: cap)
    let cst = UnsafeMutablePointer<TestAlloc>.allocate(capacity: 1)
    let sst = UnsafeMutablePointer<TestAlloc>.allocate(capacity: 1)
    cst.initialize(to: TestAlloc(failAt: failAt))
    sst.initialize(to: TestAlloc(failAt: failAt))
    defer {
        cbuf.deallocate()
        sbuf.deallocate()
        rbuf.deallocate()
        cst.deinitialize(count: 1)
        sst.deinitialize(count: 1)
        cst.deallocate()
        sst.deallocate()
    }
    for buf in [cbuf, sbuf, rbuf] {
        memcpy(buf, bytes.baseAddress!, len)
        memset(buf + len, Int32(incrFill), 4 + incrGuard)
    }
    let insitu = flags & 1 != 0
    let tag = "\(name) {alloc fail \(failAt), \(lens.count) steps\(insitu ? ",insitu" : "")}"

    var calc = yyjson_alc(malloc: testMalloc, realloc: testRealloc, free: testFree, ctx: cst)
    let salc = JSONAllocator(malloc: testMalloc, realloc: testRealloc, free: testFree, context: sst)
    let cstate = yyjson_incr_new(UnsafeMutableRawPointer(cbuf).assumingMemoryBound(to: CChar.self), len, flags, &calc)
    let sstate = spiIncrNew(sbuf, len, flags, salc)
    var cdoc: UnsafeMutablePointer<yyjson_doc>?
    var sdoc: UnsafeJSONDocument?
    var failedStep = -1
    var ok = true

    if (cstate == nil) != (sstate == nil) {
        report(tag, flags, "state presence differs: C \(cstate != nil) Swift \(sstate != nil)")
        ok = false
    } else if cstate != nil {
        for (index, readLen) in lens.enumerated() {
            var cerr = yyjson_read_err()
            var serr = SPIReadError()
            cdoc = yyjson_incr_read(cstate, readLen, &cerr)
            sdoc = spiIncrRead(sstate, readLen, &serr)
            let at = "step \(index + 1) len \(readLen)/\(len)"
            if (cdoc == nil) != (sdoc == nil) {
                report(tag, flags, "\(at): doc presence differs: C \(cdoc != nil) \(describe(cerr)) Swift \(sdoc != nil) \(describe(serr))")
                ok = false
                break
            }
            if cerr.code != serr.code || cerr.pos != serr.position || !sameMessage(cerr.msg, serr.message) {
                report(tag, flags, "\(at): error differs: C\(describe(cerr)) Swift\(describe(serr))")
                ok = false
                break
            }
            if insitu, memcmp(cbuf, sbuf, cap) != 0 {
                report(tag, flags, "\(at): in-situ buffers differ")
                ok = false
                break
            }
            if let cdoc, let sdoc {
                if yyjson_doc_get_read_size(cdoc) != sdoc.readSize || yyjson_doc_get_val_count(cdoc) != sdoc.valueCount {
                    report(tag, flags, "\(at): read size or value count differs")
                    ok = false
                } else if let d = compareValues(yyjson_doc_get_root(cdoc), sdoc.root) {
                    report(tag, flags, "\(at): \(d)")
                    ok = false
                }
                break
            }
            incrSteps += 1
            if cerr.code != YYJSON_READ_ERROR_MORE {
                outcomeCodes[cerr.code, default: 0] += 1
                if cerr.code == YYJSON_READ_ERROR_MEMORY_ALLOCATION { failedStep = index }
                break
            }
        }
    }

    if ok {
        let cs = cst.pointee.sizes
        let ss = sst.pointee.sizes
        if cs.count != ss.count || cs.dropFirst() != ss.dropFirst() {
            report(tag, flags, "allocation sequence differs: C \(cs) Swift \(ss)")
            ok = false
        }
    }

    if ok, failedStep >= 0 {
        var serr = SPIReadError()
        let resumed = spiIncrRead(sstate, len, &serr)
        let rstate = yyjson_incr_new(UnsafeMutableRawPointer(rbuf).assumingMemoryBound(to: CChar.self), len, flags, nil)
        var rerr = yyjson_read_err()
        var rdoc: UnsafeMutablePointer<yyjson_doc>?
        for index in 0 ..< failedStep where rdoc == nil {
            rdoc = yyjson_incr_read(rstate, lens[index], &rerr)
        }
        if rdoc == nil { rdoc = yyjson_incr_read(rstate, len, &rerr) }
        if (rdoc == nil) != (resumed == nil) {
            report(tag, flags, "resume after allocation failure: doc presence differs: C \(rdoc != nil) \(describe(rerr)) Swift \(resumed != nil) \(describe(serr))")
        } else if rerr.code != serr.code || rerr.pos != serr.position || !sameMessage(rerr.msg, serr.message) {
            report(tag, flags, "resume after allocation failure: error differs: C\(describe(rerr)) Swift\(describe(serr))")
        } else if let rdoc, let resumed {
            incrResumes += 1
            if yyjson_doc_get_read_size(rdoc) != resumed.readSize || yyjson_doc_get_val_count(rdoc) != resumed.valueCount {
                report(tag, flags, "resume after allocation failure: read size or value count differs")
            } else if let d = compareValues(yyjson_doc_get_root(rdoc), resumed.root) {
                report(tag, flags, "resume after allocation failure: \(d)")
            }
        }
        yyjson_doc_free(rdoc)
        resumed?.free()
        yyjson_incr_free(rstate)
    }

    yyjson_doc_free(cdoc)
    sdoc?.free()
    yyjson_incr_free(cstate)
    spiIncrFree(sstate)
    if cst.pointee.live != 0 || sst.pointee.live != 0 {
        report(tag, flags, "leak: C live \(cst.pointee.live) Swift live \(sst.pointee.live)")
    }
    return cst.pointee.count
}

let incrGuard = 16
let incrFill: UInt8 = 0xA5

var incrSteps = 0
var incrDocuments = 0
var incrResumes = 0
var outcomeCodes: [UInt32: Int] = [:]

func outcomeSummary() -> String {
    outcomeCodes.keys.sorted().map { "\($0): \(outcomeCodes[$0]!)" }.joined(separator: ", ")
}

func checkIncr(
    _ name: String,
    _ bytes: UnsafeRawBufferPointer,
    _ flags: UInt32,
    _ schedule: IncrSchedule,
    garbage: Bool,
    validation: Bool = false
) {
    checkIncrOnce(name, bytes, flags, schedule, garbage: garbage, validation: validation)
    spiReadsWithLongStringReaders = true
    checkIncrOnce(name + " (long-string reader)", bytes, flags, schedule, garbage: garbage, validation: validation)
    spiReadsWithLongStringReaders = false
}

func checkIncrOnce(
    _ name: String,
    _ bytes: UnsafeRawBufferPointer,
    _ flags: UInt32,
    _ schedule: IncrSchedule,
    garbage: Bool,
    validation: Bool
) {
    checks += 1
    let len = bytes.count
    totalBytes += Int64(len)
    let cap = len + 4 + incrGuard
    let cbuf = UnsafeMutablePointer<UInt8>.allocate(capacity: cap)
    let sbuf = UnsafeMutablePointer<UInt8>.allocate(capacity: cap)
    defer {
        cbuf.deallocate()
        sbuf.deallocate()
    }
    if len > 0 {
        memcpy(cbuf, bytes.baseAddress!, len)
        memcpy(sbuf, bytes.baseAddress!, len)
    }
    memset(cbuf + len, Int32(incrFill), 4 + incrGuard)
    memset(sbuf + len, Int32(incrFill), 4 + incrGuard)

    let insitu = flags & 1 != 0
    var schedule = schedule
    var loose = false
    if case .wobble = schedule.kind { loose = true }
    let tag = "\(name) {\(schedule.label)\(insitu ? ",insitu" : "")\(garbage ? ",garbage" : "")}"

    let cstate = yyjson_incr_new(UnsafeMutableRawPointer(cbuf).assumingMemoryBound(to: CChar.self), len, flags, nil)
    let sstate = spiIncrNew(sbuf, len, flags)
    defer {
        yyjson_incr_free(cstate)
        spiIncrFree(sstate)
    }
    if (cstate == nil) != (sstate == nil) {
        report(tag, flags, "state presence differs: C \(cstate != nil) Swift \(sstate != nil)")
        return
    }
    if memcmp(cbuf, sbuf, cap) != 0 {
        report(tag, flags, "buffers differ after incr_new")
        return
    }
    guard cstate != nil else { return }

    if validation || len == 0 {
        let probes: [(Bool, Int)] = [(false, 1), (true, 0), (true, len + 1), (true, -1), (false, 0)]
        for (useState, probeLen) in probes {
            var cerr = yyjson_read_err()
            var serr = SPIReadError()
            let cdoc = yyjson_incr_read(useState ? cstate : nil, probeLen, &cerr)
            let sdoc = spiIncrRead(useState ? sstate : nil, probeLen, &serr)
            if cdoc != nil || sdoc != nil {
                report(tag, flags, "validation probe (\(useState), \(probeLen)) returned a document")
                yyjson_doc_free(cdoc)
                sdoc?.free()
                return
            }
            if cerr.code != serr.code || cerr.pos != serr.position || !sameMessage(cerr.msg, serr.message) {
                report(tag, flags, "validation probe (\(useState), \(probeLen)) differs: C\(describe(cerr)) Swift\(describe(serr))")
                return
            }
        }
        if memcmp(cbuf, sbuf, cap) != 0 {
            report(tag, flags, "buffers differ after validation probes")
            return
        }
    }
    if len == 0 { return }

    let compareEvery = len <= 4096 ? 1 : 257
    let stepLimit = 8 * len + 64
    var steps = 0
    while true {
        let readLen = schedule.next(len)
        steps += 1
        var saved: UInt8 = 0
        if garbage, insitu {
            saved = cbuf[readLen]
            cbuf[readLen] = 0x58
            sbuf[readLen] = 0x58
        }
        var cerr = yyjson_read_err()
        var serr = SPIReadError()
        let cdoc = yyjson_incr_read(cstate, readLen, &cerr)
        let sdoc = spiIncrRead(sstate, readLen, &serr)
        defer {
            yyjson_doc_free(cdoc)
            sdoc?.free()
        }
        let at = "step \(steps) len \(readLen)/\(len)"

        if (cdoc == nil) != (sdoc == nil) {
            report(tag, flags, "\(at): doc presence differs: C \(cdoc != nil) \(describe(cerr)) Swift \(sdoc != nil) \(describe(serr))")
            return
        }
        if cerr.code != serr.code || cerr.pos != serr.position || !sameMessage(cerr.msg, serr.message) {
            report(tag, flags, "\(at): error differs: C\(describe(cerr)) Swift\(describe(serr))")
            return
        }
        let terminal = cdoc != nil || cerr.code != YYJSON_READ_ERROR_MORE
        incrSteps += 1
        if terminal {
            outcomeCodes[cerr.code, default: 0] += 1
            if cdoc != nil { incrDocuments += 1 }
        }
        if insitu, terminal || steps % compareEvery == 0 {
            if memcmp(cbuf, sbuf, cap) != 0 {
                var i = 0
                while cbuf[i] == sbuf[i] { i += 1 }
                report(tag, flags, "\(at): in-situ buffers differ at \(i): C \(cbuf[i]) Swift \(sbuf[i])")
                return
            }
        }
        if let cdoc, let sdoc {
            if yyjson_doc_get_read_size(cdoc) != sdoc.readSize {
                report(tag, flags, "\(at): read size \(yyjson_doc_get_read_size(cdoc)) != \(sdoc.readSize)")
                return
            }
            if yyjson_doc_get_val_count(cdoc) != sdoc.valueCount {
                report(tag, flags, "\(at): value count \(yyjson_doc_get_val_count(cdoc)) != \(sdoc.valueCount)")
                return
            }
            if let d = loose ? compareValuesLoose(yyjson_doc_get_root(cdoc), sdoc.root) : compareValues(yyjson_doc_get_root(cdoc), sdoc.root) {
                report(tag, flags, "\(at): \(d)")
                return
            }
            var again = SPIReadError()
            if let extra = spiIncrRead(sstate, readLen, &again) {
                extra.free()
                report(tag, flags, "\(at): read after completion returned a document")
                return
            }
            if again.code != 1 {
                report(tag, flags, "\(at): read after completion gave \(describe(again))")
                return
            }
            break
        }
        if garbage, insitu {
            cbuf[readLen] = saved
            sbuf[readLen] = saved
        }
        if terminal {
            var again = SPIReadError()
            if let extra = spiIncrRead(sstate, readLen, &again) {
                extra.free()
                report(tag, flags, "\(at): retry after error returned a document")
                return
            }
            if again.code != serr.code || again.position != serr.position || again.message != serr.message {
                report(tag, flags, "\(at): retry after error gave \(describe(again)), first \(describe(serr))")
                return
            }
            break
        }
        if steps > stepLimit {
            report(tag, flags, "\(at): step limit exceeded")
            return
        }
    }
    if !insitu, memcmp(cbuf, sbuf, cap) != 0 || memcmp(cbuf, bytes.baseAddress!, len) != 0 {
        report(tag, flags, "input buffer was modified in copy mode")
    }
}

func incrSyntheticInputs() -> [(String, [UInt8])] {
    var result: [(String, [UInt8])] = []
    func add(_ name: String, _ text: String) {
        result.append(("synthetic/" + name, Array(text.utf8)))
    }
    func addBytes(_ name: String, _ bytes: [UInt8]) {
        result.append(("synthetic/" + name, bytes))
    }
    add("root-number", "743")
    add("root-negative", "-743.25e-3")
    add("root-string", "\"hello \\u066Dhey\\\"\\/ world\"")
    add("root-true", "true")
    add("root-false", " false ")
    add("root-null", "\n\tnull\n")
    add("raw-terminators", "[11111111111111111111111,22222222222222222222222,33333333333333333333333,44444444444444444444444]")
    add("raw-mixed", "{\"a\":123456789012345678901234567890,\"b\":[1,2.5,-3e400,18446744073709551616],\"c\":-9223372036854775809}")
    add("trailing-1", "1 2")
    add("trailing-2", "[1] x")
    add("trailing-3", "{} x")
    add("trailing-4", "true false")
    add("trailing-5", "\"a\" b")
    add("trailing-space", "[1,2,3]  \n")
    add("insitu-end-1", "[1]x")
    add("insitu-end-2", "[1,x]")
    add("insitu-end-3", "[1,")
    add("insitu-end-4", "[1,2]")
    add("insitu-end-5", "[\"a\\n\",12]x")
    add("insitu-end-6", "123")
    add("spaces", "   \n\t  ")
    add("space-then-doc", "   \n\t  {\"k\" : [ 1 , 2 ] }   ")
    add("trailing-comma-arr", "[1,2,]")
    add("trailing-comma-obj", "{\"a\":1,}")
    add("nan", "[NaN, Infinity, -Infinity, nan]")
    add("comment", "[1, /* c */ 2] // x")
    add("single-quote", "{'a': 'b'}")
    add("literals", "[true,false,null,tru,fals,nul]")
    add("truncated-literals", "[true,false,nul")
    add("escapes", "[\"\\\"\\\\\\/\\b\\f\\n\\r\\t\\u0041\\u00e9\\u4e2d\\ud83d\\ude00\",\"\\ud83d\",\"\\ud83d\\u0041\",\"\\x41\"]")
    add("surrogate-split", "[\"\\ud83d\\ude00\\ud83d\\ude00\\ud83d\\ude00\"]")
    add("utf8", "[\"é中😀\",\"ÿ\",\"日本語のテキスト\",\"𝄞𝄞𝄞\"]")
    add("bad-escape", "[\"abc\\q\"]")
    add("control", "[\"a\u{01}b\"]")
    add("big-numbers", "[1e400,-1e400,123456789012345678901234567890,0.000000000000000000000000000000000000000001e-300]")
    addBytes("bom-utf8", [0xEF, 0xBB, 0xBF] + Array("[1]".utf8))
    addBytes("bom-utf16le", [0xFF, 0xFE, 0x5B, 0x00, 0x5D, 0x00])
    addBytes("bom-utf16be", [0xFE, 0xFF, 0x00, 0x5B, 0x00, 0x5D])
    addBytes("bom-utf32le", [0xFF, 0xFE, 0x00, 0x00, 0x5B, 0x00, 0x00, 0x00])
    addBytes("bom-utf32be", [0x00, 0x00, 0xFE, 0xFF, 0x00, 0x00, 0x00, 0x5B])
    addBytes("bad-utf8", Array("[\"a".utf8) + [0xC0, 0x80, 0xE2, 0x82] + Array("\"]".utf8))
    addBytes("truncated-utf8", Array("[\"a".utf8) + [0xF0, 0x9F, 0x98])
    addBytes("nul-inside", Array("[1,".utf8) + [0x00] + Array("2]".utf8))
    add("long-number", "[" + String(repeating: "7", count: 1500) + "," + String(repeating: "1", count: 1023) + ",0." + String(repeating: "3", count: 1100) + "e10]")
    add("long-root-number", String(repeating: "9", count: 2100))
    add("long-string", "[\"" + String(repeating: "abcdefghij", count: 300) + "\\n" + String(repeating: "é😀x", count: 200) + "\"]")
    add("many-values", "[" + String(repeating: "1,", count: 9999) + "1]")
    add("many-pairs", "{" + (0 ..< 3000).map { "\"k\($0)\":\($0)" }.joined(separator: ",") + "}")
    add("deep-arrays", String(repeating: "[", count: 3000) + String(repeating: "]", count: 3000))
    add("deep-objects", String(repeating: "{\"a\":", count: 2000) + "null" + String(repeating: "}", count: 2000))
    add("deep-mixed", String(repeating: "[{\"k\":[1,\"s\",", count: 500) + "0" + String(repeating: "]}]", count: 500))
    add("unclosed-deep", String(repeating: "[{\"\":", count: 400))
    var mixed = "{"
    let samples = ["12.5", "45", "\"hello\"", "false", "null", "{}", "[]", "\"\\u066Dhey\\\"\\/\""]
    for i in 0 ..< 200 {
        if i > 0 { mixed += "," }
        mixed += "\"key\(i)\":["
        for j in 0 ..< 12 {
            if j > 0 { mixed += "," }
            mixed += samples[(i + j) % samples.count]
        }
        mixed += "]"
    }
    mixed += "}"
    add("upstream-create-json", mixed)
    return result
}

func runIncrChecks(_ args: [String]) {
    guard args.count >= 1 else {
        print("usage: tjson-diff incr <json-dir> [mutations-per-file]")
        exit(2)
    }
    let mutationsPerFile = args.count >= 2 ? Int(args[1]) ?? 60 : 60
    let files = collectFiles(args[0])
    print("files: \(files.count)")

    let accepted: [UInt32] = [0, 0x02, 0x20, 0x80, 0x22, 0x82, 0xA0, 0xA2]
    let stripped: [UInt32] = [
        0x7FFE, 0x7FFE & ~0x20, 0x7E1C, 0x7E1C | 0x80, 0x04, 0x08, 0x10, 0x40, 0x100, 0x200, 0x400, 0x800, 0x1000, 0x2000,
        0x4000, 0x30, 0x90, 0x142, 0x8000, 0x8000_0020, 0xFFFF_FFFE
    ]
    let allFlagSets = accepted + stripped

    var rng = SplitMix64(state: 0x0BAD_C0FF_EE12_3457)

    func schedules(_ len: Int, _ flags: UInt32) -> [IncrSchedule] {
        var list: [IncrSchedule] = [
            IncrSchedule(.whole),
            IncrSchedule(.fixed(7)),
            IncrSchedule(.fixed(16)),
            IncrSchedule(.fixed(100)),
            IncrSchedule(.fixed(4096)),
            IncrSchedule(.fixed(65536)),
            IncrSchedule(.random(8), seed: rng.next()),
            IncrSchedule(.random(64), seed: rng.next()),
            IncrSchedule(.random(4096), seed: rng.next()),
            IncrSchedule(.wobble(24), seed: rng.next())
        ]
        if len <= 65536 || flags == 0 || flags == 0xA2 {
            list.append(IncrSchedule(.fixed(1)))
            list.append(IncrSchedule(.fixed(2)))
            list.append(IncrSchedule(.fixed(3)))
        }
        return list
    }

    func runAll(_ name: String, _ bytes: [UInt8], _ flagSets: [UInt32]) {
        for base in flagSets {
            for insitu in [false, true] {
                let flags = insitu ? base | 1 : base & ~1
                var first = true
                for schedule in schedules(bytes.count, base) {
                    bytes.withUnsafeBytes {
                        checkIncr(name, $0, flags, schedule, garbage: false, validation: first)
                    }
                    first = false
                    if insitu {
                        bytes.withUnsafeBytes {
                            checkIncr(name, $0, flags, schedule, garbage: true)
                        }
                    }
                }
            }
        }
    }

    var inputs = incrSyntheticInputs()
    for path in files {
        guard let data = FileManager.default.contents(atPath: path) else { continue }
        inputs.append((String(path.dropFirst(args[0].count + 1)), [UInt8](data)))
    }

    let interesting: [UInt8] = [
        0x22, 0x5C, 0x7B, 0x7D, 0x5B, 0x5D, 0x2C, 0x3A, 0x20, 0x0A, 0x30, 0x31, 0x39, 0x2E, 0x65, 0x45, 0x2D, 0x2B,
        0x74, 0x66, 0x6E, 0x75, 0x00, 0x80, 0xC2, 0xE2, 0xF0, 0xFF, 0x27, 0x2F, 0x2A, 0x78, 0x49, 0x4E, 0x61
    ]

    var nilErr = SPIReadError()
    checks += 1
    if yyjson_incr_new(nil, 16, 0, nil) != nil || spiIncrNew(nil, 16, 0) != nil {
        report("incr_new", 0, "NULL buffer accepted")
    }
    var probe: [UInt8] = [0x5B, 0x5D, 0, 0, 0, 0]
    for hugeLen in [-1, -2, -4, -5] {
        for flags in [0, 1] as [UInt32] {
            checks += 1
            let cs = probe.withUnsafeMutableBytes { yyjson_incr_new($0.baseAddress!.assumingMemoryBound(to: CChar.self), hugeLen, flags, nil) }
            let ss = probe.withUnsafeMutableBytes { spiIncrNew($0.baseAddress, hugeLen, flags) }
            if cs != nil || ss != nil {
                report("incr_new", flags, "huge length \(hugeLen) accepted: C \(cs != nil) Swift \(ss != nil)")
            }
            yyjson_incr_free(cs)
            spiIncrFree(ss)
        }
    }
    checks += 1
    if spiIncrRead(nil, 4, &nilErr) != nil || nilErr.code != 1 || nilErr.message != "input state is NULL" {
        report("incr_read", 0, "NULL state gave \(describe(nilErr))")
    }
    yyjson_incr_free(nil)
    spiIncrFree(nil)

    for (name, original) in inputs {
        var bytes = original
        runAll(name, bytes, bytes.count > 1 << 20 ? accepted : allFlagSets)

        if bytes.count > 0, bytes.count <= 1 << 16 {
            for base in [0, 0x02, 0xA2] as [UInt32] {
                for insitu in [false, true] {
                    let flags = insitu ? base | 1 : base
                    let plans = [
                        IncrSchedule(.whole),
                        IncrSchedule(.fixed(5)),
                        IncrSchedule(.fixed(64)),
                        IncrSchedule(.random(16), seed: rng.next())
                    ]
                    for plan in plans {
                        let lens = materialize(plan, bytes.count)
                        let total = bytes.withUnsafeBytes { checkIncrAlloc(name, $0, flags, lens, -1) }
                        for failAt in 0 ..< min(total, 24) {
                            _ = bytes.withUnsafeBytes { checkIncrAlloc(name, $0, flags, lens, failAt) }
                        }
                    }
                }
            }
        }

        if bytes.count <= 1024 {
            for end in 0 ..< bytes.count {
                let prefix = Array(bytes[0 ..< end])
                for base in [0, 0xA2, 0x7FFE] as [UInt32] {
                    for insitu in [false, true] {
                        let flags = insitu ? base | 1 : base & ~1
                        var list = [IncrSchedule(.whole), IncrSchedule(.random(6), seed: rng.next())]
                        if bytes.count <= 160 { list.append(IncrSchedule(.fixed(1))) }
                        for schedule in list {
                            prefix.withUnsafeBytes {
                                checkIncr(name + "[..<\(end)]", $0, flags, schedule, garbage: insitu && end & 1 == 0)
                            }
                        }
                    }
                }
            }
        }

        if !bytes.isEmpty {
            let count = bytes.count > 1 << 20 ? min(mutationsPerFile, 8) : mutationsPerFile
            for _ in 0 ..< count {
                let saved = bytes
                let edits = 1 + rng.below(3)
                for _ in 0 ..< edits {
                    let pos = rng.below(bytes.count)
                    switch rng.below(4) {
                    case 0: bytes[pos] = interesting[rng.below(interesting.count)]
                    case 1: bytes[pos] = UInt8(truncatingIfNeeded: rng.next())
                    case 2: bytes.remove(at: pos)
                    default: bytes.insert(interesting[rng.below(interesting.count)], at: pos)
                    }
                    if bytes.isEmpty { break }
                }
                var flags = allFlagSets[rng.below(allFlagSets.count)]
                let insitu = rng.below(2) == 0
                flags = insitu ? flags | 1 : flags & ~1
                let options = schedules(bytes.count, 0)
                let schedule = options[rng.below(options.count)]
                bytes.withUnsafeBytes {
                    checkIncr(name + "[mutated]", $0, flags, schedule, garbage: insitu && rng.below(2) == 0)
                }
                bytes = saved
            }
        }
    }
    print("steps: \(incrSteps), documents: \(incrDocuments), resumed after allocation failure: \(incrResumes)")
    print("terminal outcomes by code: \(outcomeSummary())")
}
