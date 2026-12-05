import CYYJSON
import Foundation
@_spi(Testing) import TJSON

typealias CMutVal = UnsafeMutablePointer<yyjson_mut_val>
typealias CMutDoc = UnsafeMutablePointer<yyjson_mut_doc>
typealias CVal = UnsafeMutablePointer<yyjson_val>
typealias CDoc = UnsafeMutablePointer<yyjson_doc>
typealias Raw = UnsafeMutableRawPointer

struct AlcState {
    var calls = 0
    var live = 0
    var hash: UInt64 = 0
    var failAt = -1
    var failCount = 0
}

private func trackedShouldFail(_ state: UnsafeMutablePointer<AlcState>, _ size: Int) -> Bool {
    let index = state.pointee.calls
    state.pointee.calls = index + 1
    state.pointee.hash = (state.pointee.hash ^ UInt64(truncatingIfNeeded: size)) &* 0x0000_0100_0000_01B3
    let failAt = state.pointee.failAt
    return failAt >= 0 && index >= failAt && index - failAt < state.pointee.failCount
}

private func trackedMalloc(_ ctx: UnsafeMutableRawPointer?, _ size: Int) -> UnsafeMutableRawPointer? {
    let state = ctx!.assumingMemoryBound(to: AlcState.self)
    if trackedShouldFail(state, size) || exceedsAllocationLimit(size) { return nil }
    guard let p = malloc(size) else { return nil }
    state.pointee.live += 1
    return p
}

private func trackedRealloc(
    _ ctx: UnsafeMutableRawPointer?,
    _ ptr: UnsafeMutableRawPointer?,
    _ oldSize: Int,
    _ size: Int
) -> UnsafeMutableRawPointer? {
    let state = ctx!.assumingMemoryBound(to: AlcState.self)
    if trackedShouldFail(state, size) || exceedsAllocationLimit(size) { return nil }
    guard let p = realloc(ptr, size) else { return nil }
    if ptr == nil { state.pointee.live += 1 }
    return p
}

private func trackedFree(_ ctx: UnsafeMutableRawPointer?, _ ptr: UnsafeMutableRawPointer?) {
    let state = ctx!.assumingMemoryBound(to: AlcState.self)
    state.pointee.live -= 1
    free(ptr)
}

final class TrackedAllocator {
    let state: UnsafeMutablePointer<AlcState>

    init() {
        state = .allocate(capacity: 1)
        state.initialize(to: AlcState())
    }

    deinit {
        state.deallocate()
    }

    var c: yyjson_alc {
        yyjson_alc(malloc: trackedMalloc, realloc: trackedRealloc, free: trackedFree, ctx: state)
    }

    var s: JSONAllocator {
        JSONAllocator(malloc: trackedMalloc, realloc: trackedRealloc, free: trackedFree, context: state)
    }

    var calls: Int { state.pointee.calls }
    var live: Int { state.pointee.live }
    var hash: UInt64 { state.pointee.hash }

    func arm(after: Int, count: Int) {
        state.pointee.failAt = state.pointee.calls + after
        state.pointee.failCount = count
    }

    func disarm() {
        state.pointee.failAt = -1
        state.pointee.failCount = 0
    }

    func reset() {
        state.pointee = AlcState()
    }
}

func compareAllocators(_ c: TrackedAllocator, _ s: TrackedAllocator) -> String? {
    if c.calls != s.calls { return "allocation calls \(c.calls) != \(s.calls)" }
    if c.hash != s.hash { return "allocation size sequence differs" }
    if c.live != s.live { return "live allocations \(c.live) != \(s.live)" }
    return nil
}

struct VP {
    var c: CMutVal?
    var s: Raw?

    static let none = VP(c: nil, s: nil)

    var isNil: Bool { c == nil && s == nil }
}

final class Registry {
    var c2s: [Raw: Raw] = [:]
    var s2c: [Raw: Raw] = [:]

    func matches(_ c: CMutVal?, _ s: Raw?) -> Bool {
        guard let c else { return s == nil }
        guard let s else { return false }
        return c2s[Raw(c)] == s
    }
}

func asC(_ s: Raw?) -> CMutVal? {
    s?.assumingMemoryBound(to: yyjson_mut_val.self)
}

func cc(_ p: UnsafePointer<UInt8>?) -> UnsafePointer<CChar>? {
    guard let p else { return nil }
    return UnsafeRawPointer(p).assumingMemoryBound(to: CChar.self)
}

func cc(_ p: UnsafeMutablePointer<UInt8>?) -> UnsafePointer<CChar>? {
    guard let p else { return nil }
    return UnsafeRawPointer(p).assumingMemoryBound(to: CChar.self)
}

func hex(_ v: UInt64) -> String {
    "0x" + String(v, radix: 16)
}

struct TreeWalk {
    var registry: Registry?
    var terminators = false
    var collect = false
    var arrays: [VP] = []
    var objects: [VP] = []
    var values: [VP] = []
    var nodes = 0

    mutating func compare(_ c: CMutVal?, _ s: Raw?) -> String? {
        if (c == nil) != (s == nil) { return "nil mismatch (c \(c != nil), swift \(s != nil))" }
        guard let c, let s = asC(s) else { return nil }
        return node(c, s, false, 0)
    }

    private mutating func node(_ c: CMutVal, _ s: CMutVal, _ isKey: Bool, _ depth: Int) -> String? {
        nodes += 1
        if depth > 100_000 { return "tree too deep" }
        if let registry {
            let ck = Raw(c)
            let sk = Raw(s)
            if let known = registry.c2s[ck] {
                if known != sk { return "node identity mismatch" }
            } else {
                if registry.s2c[sk] != nil { return "node identity mismatch (swift node already paired)" }
                registry.c2s[ck] = sk
                registry.s2c[sk] = ck
            }
        }
        let tag = c.pointee.tag
        if tag != s.pointee.tag { return "tag \(hex(tag)) != \(hex(s.pointee.tag))" }
        let type = UInt8(truncatingIfNeeded: tag) & 7
        let len = Int(truncatingIfNeeded: tag >> 8)
        if collect && !isKey { values.append(VP(c: c, s: Raw(s))) }
        switch type {
        case 1, 5:
            let cp = c.pointee.uni.str
            let sp = s.pointee.uni.str
            if len > 0 {
                guard let cp, let sp else { return "nil string pointer" }
                if memcmp(cp, sp, len) != 0 { return "string bytes differ" }
            }
            if terminators {
                guard let cp, let sp else { return "nil string pointer" }
                if cp[len] != 0 || sp[len] != 0 { return "missing terminator" }
            }
        case 4:
            if c.pointee.uni.u64 != s.pointee.uni.u64 {
                return "number bits \(hex(c.pointee.uni.u64)) != \(hex(s.pointee.uni.u64))"
            }
        case 6:
            if collect { arrays.append(VP(c: c, s: Raw(s))) }
            if len == 0 { return nil }
            guard let cl = asC(c.pointee.uni.ptr), let sl = asC(s.pointee.uni.ptr) else { return "nil array child" }
            guard let cf = cl.pointee.next, let sf = sl.pointee.next else { return "nil array next" }
            var ce = cf
            var se = sf
            for i in 0 ..< len {
                if let d = node(ce, se, false, depth + 1) { return d }
                if i == len - 1, ce != cl || se != sl {
                    return "array last pointer mismatch (c \(ce == cl), swift \(se == sl))"
                }
                guard let cn = ce.pointee.next, let sn = se.pointee.next else { return "nil array next" }
                if (cn == ce + 1) != (sn == se + 1) {
                    return "array element \(i) layout differs (next is adjacent: c \(cn == ce + 1), swift \(sn == se + 1))"
                }
                ce = cn
                se = sn
            }
            if ce != cf || se != sf { return "array not circular (c \(ce == cf), swift \(se == sf))" }
        case 7:
            if collect { objects.append(VP(c: c, s: Raw(s))) }
            if len == 0 { return nil }
            guard let clk = asC(c.pointee.uni.ptr), let slk = asC(s.pointee.uni.ptr) else { return "nil object child" }
            guard let clv = clk.pointee.next, let slv = slk.pointee.next,
                  let cf = clv.pointee.next, let sf = slv.pointee.next
            else { return "nil object next" }
            var ck = cf
            var sk = sf
            for i in 0 ..< len {
                if let d = node(ck, sk, true, depth + 1) { return d }
                guard let cv = ck.pointee.next, let sv = sk.pointee.next else { return "nil object value" }
                if let d = node(cv, sv, false, depth + 1) { return d }
                if i == len - 1, ck != clk || sk != slk {
                    return "object last key mismatch (c \(ck == clk), swift \(sk == slk))"
                }
                guard let cn = cv.pointee.next, let sn = sv.pointee.next else { return "nil object next" }
                if (cv == ck + 1) != (sv == sk + 1) {
                    return "object pair \(i) layout differs (value follows key: c \(cv == ck + 1), swift \(sv == sk + 1))"
                }
                if (cn == cv + 1) != (sn == sv + 1) {
                    return "object pair \(i) layout differs (next key follows value: c \(cn == cv + 1), swift \(sn == sv + 1))"
                }
                ck = cn
                sk = sn
            }
            if ck != cf || sk != sf { return "object not circular (c \(ck == cf), swift \(sk == sf))" }
        default:
            break
        }
        return nil
    }
}

private func span(_ lo: UnsafeRawPointer?, _ hi: UnsafeRawPointer?) -> Int {
    Int(bitPattern: hi) - Int(bitPattern: lo)
}

func comparePools(_ c: CMutDoc, _ s: Raw) -> String? {
    let sd = s.assumingMemoryBound(to: yyjson_mut_doc.self)
    let cs = c.pointee.str_pool
    let ss = sd.pointee.str_pool
    if (cs.cur == nil) != (ss.cur == nil) { return "str pool cur nil mismatch" }
    if span(cs.cur, cs.end) != span(ss.cur, ss.end) {
        return "str pool free \(span(cs.cur, cs.end)) != \(span(ss.cur, ss.end))"
    }
    if cs.chunk_size != ss.chunk_size { return "str pool chunk_size \(cs.chunk_size) != \(ss.chunk_size)" }
    if cs.chunk_size_max != ss.chunk_size_max { return "str pool chunk_size_max differs" }
    var csc = cs.chunks
    var ssc = ss.chunks
    if span(csc, cs.cur) != span(ssc, ss.cur) { return "str pool cur offset differs" }
    while let a = csc, let b = ssc {
        if a.pointee.chunk_size != b.pointee.chunk_size {
            return "str chunk size \(a.pointee.chunk_size) != \(b.pointee.chunk_size)"
        }
        csc = a.pointee.next
        ssc = b.pointee.next
    }
    if csc != nil || ssc != nil { return "str chunk count differs" }

    let cv = c.pointee.val_pool
    let sv = sd.pointee.val_pool
    if (cv.cur == nil) != (sv.cur == nil) { return "val pool cur nil mismatch" }
    if span(cv.cur, cv.end) != span(sv.cur, sv.end) {
        return "val pool free \(span(cv.cur, cv.end)) != \(span(sv.cur, sv.end))"
    }
    if cv.chunk_size != sv.chunk_size { return "val pool chunk_size \(cv.chunk_size) != \(sv.chunk_size)" }
    if cv.chunk_size_max != sv.chunk_size_max { return "val pool chunk_size_max differs" }
    var cvc = cv.chunks
    var svc = sv.chunks
    if span(cvc, cv.cur) != span(svc, sv.cur) { return "val pool cur offset differs" }
    while let a = cvc, let b = svc {
        if a.pointee.chunk_size != b.pointee.chunk_size {
            return "val chunk size \(a.pointee.chunk_size) != \(b.pointee.chunk_size)"
        }
        cvc = a.pointee.next
        svc = b.pointee.next
    }
    if cvc != nil || svc != nil { return "val chunk count differs" }
    return nil
}

func estimatedValNum(_ c: CMutDoc) -> Int {
    var sum = 0
    var chunk = c.pointee.val_pool.chunks
    while let ch = chunk {
        sum += ch.pointee.chunk_size / MemoryLayout<yyjson_mut_val>.stride - 1
        if ch == c.pointee.val_pool.chunks {
            sum -= span(c.pointee.val_pool.cur, c.pointee.val_pool.end) / MemoryLayout<yyjson_mut_val>.stride
        }
        chunk = ch.pointee.next
    }
    return sum
}

func compareFlatValue(_ c: CVal, _ s: CVal) -> String? {
    let tag = c.pointee.tag
    if tag != s.pointee.tag { return "tag \(hex(tag)) != \(hex(s.pointee.tag))" }
    let type = UInt8(truncatingIfNeeded: tag) & 7
    let len = Int(truncatingIfNeeded: tag >> 8)
    switch type {
    case 1, 5:
        guard let cp = c.pointee.uni.str, let sp = s.pointee.uni.str else { return "nil string pointer" }
        if len > 0, memcmp(cp, sp, len) != 0 { return "string bytes differ" }
        if cp[len] != 0 || sp[len] != 0 { return "missing terminator" }
    case 4:
        if c.pointee.uni.u64 != s.pointee.uni.u64 { return "number bits differ" }
    case 6, 7:
        if c.pointee.uni.ofs != s.pointee.uni.ofs { return "container ofs \(c.pointee.uni.ofs) != \(s.pointee.uni.ofs)" }
    default:
        break
    }
    return nil
}

func compareImmutableDocs(_ c: CDoc?, _ s: Raw?) -> String? {
    if (c == nil) != (s == nil) { return "immutable doc nil mismatch (c \(c != nil), swift \(s != nil))" }
    guard let c, let s else { return nil }
    let sd = s.assumingMemoryBound(to: yyjson_doc.self)
    if c.pointee.dat_read != sd.pointee.dat_read { return "dat_read \(c.pointee.dat_read) != \(sd.pointee.dat_read)" }
    if c.pointee.val_read != sd.pointee.val_read { return "val_read \(c.pointee.val_read) != \(sd.pointee.val_read)" }
    if (c.pointee.str_pool == nil) != (sd.pointee.str_pool == nil) { return "str_pool nil mismatch" }
    if (c.pointee.root == nil) != (sd.pointee.root == nil) { return "root nil mismatch" }
    guard let cr = c.pointee.root, let sr = sd.pointee.root else { return nil }
    if span(c, cr) != span(sd, sr) { return "root offset differs" }
    for i in 0 ..< c.pointee.val_read {
        if let d = compareFlatValue(cr + i, sr + i) { return "value \(i): \(d)" }
    }
    return nil
}

struct ErrSnapshot: Equatable, CustomStringConvertible {
    var code: UInt32
    var msg: String
    var pos: Int

    var description: String { "(code \(code), pos \(pos), \"\(msg)\")" }
}

let sentinelMsg: UnsafePointer<CChar> = UnsafePointer(strdup("<untouched>"))
let sentinelCode: UInt32 = 0xDEAD
let sentinelPos = -77

func sentinelCPtrErr() -> yyjson_ptr_err {
    yyjson_ptr_err(code: sentinelCode, msg: sentinelMsg, pos: sentinelPos)
}

func sentinelSPtrErr() -> SPIPtrErr {
    SPIPtrErr(code: sentinelCode, msg: "<untouched>", pos: sentinelPos)
}

func snapshot(_ e: yyjson_ptr_err) -> ErrSnapshot {
    ErrSnapshot(code: e.code, msg: e.msg.map { String(cString: $0) } ?? "", pos: e.pos)
}

func snapshot(_ e: SPIPtrErr) -> ErrSnapshot {
    ErrSnapshot(code: e.code, msg: e.msg, pos: e.pos)
}

struct PatchErrSnapshot: Equatable, CustomStringConvertible {
    var code: UInt32
    var idx: Int
    var msg: String
    var ptr: ErrSnapshot

    var description: String { "(code \(code), idx \(idx), \"\(msg)\", ptr \(ptr))" }
}

func sentinelCPatchErr() -> yyjson_patch_err {
    yyjson_patch_err(code: sentinelCode, idx: sentinelPos, msg: sentinelMsg, ptr: sentinelCPtrErr())
}

func sentinelSPatchErr() -> SPIPatchErr {
    SPIPatchErr(code: sentinelCode, idx: sentinelPos, msg: "<untouched>", ptr: sentinelSPtrErr())
}

func snapshot(_ e: yyjson_patch_err) -> PatchErrSnapshot {
    PatchErrSnapshot(code: e.code, idx: e.idx, msg: e.msg.map { String(cString: $0) } ?? "", ptr: snapshot(e.ptr))
}

func snapshot(_ e: SPIPatchErr) -> PatchErrSnapshot {
    PatchErrSnapshot(code: e.code, idx: e.idx, msg: e.msg, ptr: snapshot(e.ptr))
}

extension SplitMix64 {
    mutating func chance(_ percent: Int) -> Bool {
        below(100) < percent
    }

    mutating func pick<T>(_ items: [T]) -> T {
        items[below(items.count)]
    }
}

let stringAlphabet: [UInt8] = Array("abcxyz0123456789/~-_ \"\\{}[]:,.eE+".utf8) + [0xC3, 0xA9, 0x01, 0x7F]

func randomBytes(_ rng: inout SplitMix64, _ maxLen: Int, allowNUL: Bool) -> [UInt8] {
    var count = rng.below(maxLen + 1)
    if rng.chance(3) { count = 200 + rng.below(1800) }
    var out = [UInt8]()
    out.reserveCapacity(count)
    for _ in 0 ..< count {
        if allowNUL && rng.chance(3) {
            out.append(0)
        } else {
            out.append(stringAlphabet[rng.below(stringAlphabet.count)])
        }
    }
    return out
}

final class Arena {
    private var buffers: [UnsafeMutablePointer<UInt8>] = []

    func keep(_ bytes: [UInt8]) -> UnsafeMutablePointer<UInt8> {
        let p = UnsafeMutablePointer<UInt8>.allocate(capacity: bytes.count + 1)
        if !bytes.isEmpty {
            p.initialize(from: bytes, count: bytes.count)
        }
        p[bytes.count] = 0
        buffers.append(p)
        return p
    }

    func keep(_ string: String) -> UnsafeMutablePointer<UInt8> {
        keep(Array(string.utf8))
    }

    func release() {
        for b in buffers { b.deallocate() }
        buffers.removeAll()
    }
}

struct ParsedPair {
    var c: CDoc
    var s: UnsafeJSONDocument

    var croot: CVal? { yyjson_doc_get_root(c) }
    var sdoc: Raw { s.spiPointer }
    var sroot: Raw { s.root.spiPointer }
    var count: Int { yyjson_doc_get_val_count(c) }

    func free() {
        yyjson_doc_free(c)
        s.free()
    }
}

func parseBoth(_ bytes: UnsafeRawBufferPointer, _ flags: UInt32) -> ParsedPair? {
    var dummy: CChar = 0
    let cdoc = bytes.count == 0
        ? yyjson_read_opts(&dummy, 0, flags, nil, nil)
        : yyjson_read_opts(
            UnsafeMutablePointer(mutating: bytes.baseAddress!.assumingMemoryBound(to: CChar.self)),
            bytes.count,
            flags,
            nil,
            nil
        )
    let sdoc = try? UnsafeJSONDocument.read(bytes, options: JSONReadOptions(rawValue: flags))
    guard let cdoc, let sdoc else {
        if let cdoc { yyjson_doc_free(cdoc) }
        if let sdoc { sdoc.free() }
        return nil
    }
    return ParsedPair(c: cdoc, s: sdoc)
}

func parseBoth(_ text: [UInt8], _ flags: UInt32 = 0) -> ParsedPair? {
    text.withUnsafeBytes { parseBoth($0, flags) }
}

func writeJSON(_ val: CMutVal?) -> String? {
    guard let val, let str = yyjson_mut_val_write(val, 0, nil) else { return nil }
    defer { free(str) }
    return String(cString: str)
}
