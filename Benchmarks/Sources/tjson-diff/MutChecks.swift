import CYYJSON
import Foundation
@_spi(Testing) import TJSON

struct StringTable {
    let ptrs: UnsafeMutablePointer<UnsafePointer<UInt8>?>
    let lens: UnsafeMutablePointer<Int>
    let count: Int

    var cptrs: UnsafeMutablePointer<UnsafePointer<CChar>?> {
        UnsafeMutableRawPointer(ptrs).assumingMemoryBound(to: UnsafePointer<CChar>?.self)
    }

    func free() {
        ptrs.deallocate()
        lens.deallocate()
    }
}

let smallKeys: [String] = [
    "", "a", "b", "c", "key", "a/b", "m~n", "0", "1", "-", "foo", "bar", "é", "op", "path", "value", "from",
    "a-rather-long-key-that-does-not-fit-in-sixteen-bytes"
]

struct OpStats {
    var total: [String: Int] = [:]
    var hits: [String: Int] = [:]
    var current = ""
    var walks = 0
    var arrays = 0
    var objects = 0
    var values = 0
    var noArrays = 0
    var noObjects = 0

    mutating func begin(_ description: String) {
        if description.hasSuffix(">") { return }
        var key = ""
        for ch in description {
            if ch == " " || ch == "<" || ch.isNumber || ch == "\"" { break }
            key.append(ch)
        }
        if let range = description.range(of: " > ", options: .backwards) {
            key = String(description[range.upperBound...])
        } else if description.hasPrefix("ptr ") {
            key = description.split(separator: " ").prefix(2).joined(separator: " ")
        }
        current = key
        total[key, default: 0] += 1
    }

    mutating func positive() {
        hits[current, default: 0] += 1
    }

    func dump() {
        print("  walks \(walks): avg arrays \(Double(arrays) / Double(max(walks, 1))), avg objects \(Double(objects) / Double(max(walks, 1))), avg values \(Double(values) / Double(max(walks, 1))), no arrays \(noArrays), no objects \(noObjects)")
        for key in total.keys.sorted() {
            print("  \(key): \(total[key] ?? 0) ops, \(hits[key] ?? 0) positive results")
        }
    }
}

let statsEnabled = ProcessInfo.processInfo.environment["TJSON_DIFF_STATS"] != nil
var opStats = OpStats()

final class MutSession {
    let name: String
    var rng: SplitMix64
    let calc = TrackedAllocator()
    let salc = TrackedAllocator()
    var cdoc: CMutDoc?
    var sdoc: Raw?
    let registry = Registry()
    var walk = TreeWalk()
    var detached: [VP] = []
    var pending: [VP] = []
    let arena = Arena()
    var op = "init"
    var history: [String] = []
    var broken = false
    var source: ParsedPair?
    var growBias = 0

    init(name: String, seed: UInt64, source: ParsedPair?) {
        self.name = name
        self.rng = SplitMix64(state: seed)
        self.source = source
        self.growBias = self.rng.pick([0, 50, 80, 80])
    }

    func fail(_ what: String) {
        broken = true
        report(name, 0, "\(op): \(what) [recent: \(history.suffix(8).joined(separator: " | "))]")
    }

    func begin(_ description: String) {
        op = description
        if statsEnabled { opStats.begin(description) }
        history.append(description)
        if history.count > 64 { history.removeFirst(32) }
    }

    @discardableResult
    func same(_ c: Bool, _ s: Bool, _ what: String = "result") -> Bool {
        if c != s { fail("\(what): c \(c) != swift \(s)") }
        if statsEnabled, c { opStats.positive() }
        return c
    }

    @discardableResult
    func same(_ c: Int, _ s: Int, _ what: String = "result") -> Int {
        if c != s { fail("\(what): c \(c) != swift \(s)") }
        return c
    }

    func existing(_ c: CMutVal?, _ s: Raw?, _ what: String = "returned node") -> VP {
        if !registry.matches(c, s) {
            fail("\(what): identity mismatch (c \(c != nil), swift \(s != nil))")
            return .none
        }
        if statsEnabled, c != nil { opStats.positive() }
        return VP(c: c, s: s)
    }

    func created(_ c: CMutVal?, _ s: Raw?, terminators: Bool = false) -> VP {
        if (c == nil) != (s == nil) {
            fail("created value nil mismatch (c \(c != nil), swift \(s != nil))")
            return .none
        }
        guard let c, let s else { return .none }
        var w = TreeWalk()
        w.registry = registry
        w.terminators = terminators
        if let d = w.compare(c, s) {
            fail("created value: \(d)")
            return .none
        }
        return VP(c: c, s: s)
    }

    func verify(terminators: Bool = false) {
        checks += 1
        if (cdoc == nil) != (sdoc == nil) {
            fail("doc nil mismatch (c \(cdoc != nil), swift \(sdoc != nil))")
            return
        }
        var w = TreeWalk()
        w.registry = registry
        w.collect = true
        w.terminators = terminators
        let croot: CMutVal? = cdoc.flatMap { yyjson_mut_doc_get_root($0) }
        let sroot = spiMutDocGetRoot(sdoc)
        if let d = w.compare(croot, sroot) {
            fail("tree: \(d)")
            return
        }
        walk = w
        if statsEnabled {
            opStats.walks += 1
            opStats.arrays += w.arrays.count
            opStats.objects += w.objects.count
            opStats.values += w.values.count
            if w.arrays.isEmpty { opStats.noArrays += 1 }
            if w.objects.isEmpty { opStats.noObjects += 1 }
        }
        if let cdoc, let sdoc {
            if let d = comparePools(cdoc, sdoc) {
                fail(d)
                return
            }
            let est = spiMutDocEstimatedValNum(sdoc)
            if estimatedValNum(cdoc) != est {
                fail("estimated val num \(estimatedValNum(cdoc)) != \(est)")
                return
            }
        }
        if let d = compareAllocators(calc, salc) { fail(d) }
        settlePending()
    }

    func cstr(_ maxLen: Int = 12) -> UnsafeMutablePointer<UInt8> {
        arena.keep(randomBytes(&rng, maxLen, allowNUL: false))
    }

    func optionalCStr() -> UnsafeMutablePointer<UInt8>? {
        rng.chance(2) ? nil : cstr()
    }

    func nstr(_ maxLen: Int = 12) -> (UnsafeMutablePointer<UInt8>, Int) {
        let bytes = randomBytes(&rng, maxLen, allowNUL: true)
        let p = arena.keep(bytes)
        let len = rng.chance(20) ? rng.below(bytes.count + 1) : bytes.count
        return (p, len)
    }

    func optionalNStr() -> (UnsafeMutablePointer<UInt8>?, Int) {
        if rng.chance(2) { return (nil, rng.below(4)) }
        let (p, n) = nstr()
        return (p, n)
    }

    func randomU64() -> UInt64 {
        switch rng.below(8) {
        case 0: return 0
        case 1: return UInt64(rng.below(100))
        case 2: return .max
        case 3: return 1 << 63
        case 4: return UInt64(Int64.max)
        case 5: return 9_007_199_254_740_992 &+ UInt64(rng.below(4))
        default: return rng.next()
        }
    }

    func randomI64() -> Int64 {
        switch rng.below(8) {
        case 0: return 0
        case 1: return Int64(rng.below(100))
        case 2: return -Int64(rng.below(100))
        case 3: return .min
        case 4: return .max
        case 5: return 9_007_199_254_740_992 &+ Int64(rng.below(4))
        default: return Int64(bitPattern: rng.next())
        }
    }

    func randomDouble() -> Double {
        switch rng.below(12) {
        case 0: return 0
        case 1: return -0.0
        case 2: return Double(rng.below(100))
        case 3: return -Double(rng.below(100))
        case 4: return 1.5
        case 5: return .infinity
        case 6: return -.infinity
        case 7: return .nan
        case 8: return 9_223_372_036_854_775_808.0
        case 9: return 18_446_744_073_709_551_616.0
        case 10: return Double(Int64(bitPattern: rng.next()) >> Int64(rng.below(60)))
        default: return Double(bitPattern: rng.next())
        }
    }

    func randomFloat() -> Float {
        switch rng.below(6) {
        case 0: return 0
        case 1: return Float(rng.below(100))
        case 2: return .infinity
        case 3: return .nan
        case 4: return -1.25
        default: return Float(bitPattern: UInt32(truncatingIfNeeded: rng.next()))
        }
    }

    func randomCount() -> Int {
        switch rng.below(10) {
        case 0: return 0
        case 1: return 1
        case 2: return 20 + rng.below(60)
        default: return rng.below(6)
        }
    }

    func numericArray<T>(
        _ make: (inout SplitMix64) -> T,
        _ c: (UnsafePointer<T>?, Int) -> CMutVal?,
        _ s: (UnsafePointer<T>?, Int) -> Raw?
    ) -> VP {
        let count = randomCount()
        var vals: [T] = []
        for _ in 0 ..< count { vals.append(make(&rng)) }
        if rng.chance(4) { return created(c(nil, count), s(nil, count)) }
        return vals.withUnsafeBufferPointer { created(c($0.baseAddress, count), s($0.baseAddress, count)) }
    }

    func stringTable(_ count: Int, cstrings: Bool) -> StringTable {
        let ptrs = UnsafeMutablePointer<UnsafePointer<UInt8>?>.allocate(capacity: max(count, 1))
        let lens = UnsafeMutablePointer<Int>.allocate(capacity: max(count, 1))
        ptrs.initialize(repeating: nil, count: max(count, 1))
        lens.initialize(repeating: 0, count: max(count, 1))
        for i in 0 ..< count {
            if cstrings {
                let p = rng.chance(40) ? arena.keep(rng.pick(smallKeys)) : cstr()
                ptrs[i] = UnsafePointer(p)
                lens[i] = strlen(cc(p)!)
            } else {
                let (p, n) = nstr()
                ptrs[i] = UnsafePointer(p)
                lens[i] = n
            }
        }
        if count > 0, rng.chance(4) { ptrs[rng.below(count)] = nil }
        return StringTable(ptrs: ptrs, lens: lens, count: count)
    }

    func anyValue() -> VP {
        if walk.values.isEmpty { return .none }
        return walk.values[rng.below(walk.values.count)]
    }

    func pickArray() -> VP {
        let r = rng.below(100)
        if r < 2 { return .none }
        if r < 6 || walk.arrays.isEmpty { return anyValue() }
        return walk.arrays[rng.below(walk.arrays.count)]
    }

    func pickObject() -> VP {
        let r = rng.below(100)
        if r < 2 { return .none }
        if r < 6 || walk.objects.isEmpty { return anyValue() }
        return walk.objects[rng.below(walk.objects.count)]
    }

    func sourceValue() -> (CVal?, Raw?) {
        guard let source, let croot = source.croot, source.count > 0 else { return (nil, nil) }
        let index = rng.below(source.count)
        return (croot + index, source.sroot + index * MemoryLayout<yyjson_val>.stride)
    }

    func makeValue(container: Bool = false) -> VP {
        let useNilDoc = rng.chance(2)
        let cd: CMutDoc? = useNilDoc ? nil : cdoc
        let sd: Raw? = useNilDoc ? nil : sdoc
        let kind = container ? 18 + rng.below(24) : rng.below(46)
        begin("\(op) <make \(kind)>")
        switch kind {
        case 0: return created(yyjson_mut_null(cd), spiMutNull(sd))
        case 1: return created(yyjson_mut_true(cd), spiMutTrue(sd))
        case 2: return created(yyjson_mut_false(cd), spiMutFalse(sd))
        case 3:
            let b = rng.chance(50)
            return created(yyjson_mut_bool(cd, b), spiMutBool(sd, b))
        case 4:
            let n = randomU64()
            return created(yyjson_mut_uint(cd, n), spiMutUInt(sd, n))
        case 5:
            let n = randomI64()
            return created(yyjson_mut_sint(cd, n), spiMutSInt(sd, n))
        case 6:
            let n = randomI64()
            return created(yyjson_mut_int(cd, n), spiMutInt(sd, n))
        case 7:
            let n = randomFloat()
            return created(yyjson_mut_float(cd, n), spiMutFloat(sd, n))
        case 8:
            let n = randomDouble()
            return created(yyjson_mut_double(cd, n), spiMutDouble(sd, n))
        case 9:
            let n = randomDouble()
            return created(yyjson_mut_real(cd, n), spiMutReal(sd, n))
        case 10:
            let p = optionalCStr()
            return created(yyjson_mut_str(cd, cc(p)), spiMutStr(sd, p))
        case 11:
            let (p, n) = optionalNStr()
            return created(yyjson_mut_strn(cd, cc(p), n), spiMutStrn(sd, p, n))
        case 12:
            let p = optionalCStr()
            return created(yyjson_mut_strcpy(cd, cc(p)), spiMutStrcpy(sd, p), terminators: true)
        case 13:
            let (p, n) = optionalNStr()
            return created(yyjson_mut_strncpy(cd, cc(p), n), spiMutStrncpy(sd, p, n), terminators: true)
        case 14:
            let p = optionalCStr()
            return created(yyjson_mut_raw(cd, cc(p)), spiMutRaw(sd, p))
        case 15:
            let (p, n) = optionalNStr()
            return created(yyjson_mut_rawn(cd, cc(p), n), spiMutRawn(sd, p, n))
        case 16:
            let p = optionalCStr()
            return created(yyjson_mut_rawcpy(cd, cc(p)), spiMutRawcpy(sd, p), terminators: true)
        case 17:
            let (p, n) = optionalNStr()
            return created(yyjson_mut_rawncpy(cd, cc(p), n), spiMutRawncpy(sd, p, n), terminators: true)
        case 18, 19: return created(yyjson_mut_arr(cd), spiMutArr(sd))
        case 20, 21: return created(yyjson_mut_obj(cd), spiMutObj(sd))
        case 22:
            return numericArray({ $0.chance(50) }, { yyjson_mut_arr_with_bool(cd, $0, $1) }, { spiMutArrWithBool(sd, $0, $1) })
        case 23:
            return numericArray(
                { Int64(bitPattern: $0.next()) >> Int64($0.below(64)) },
                { yyjson_mut_arr_with_sint(cd, $0, $1) },
                { spiMutArrWithSInt64(sd, $0, $1) }
            )
        case 24:
            return numericArray(
                { $0.next() >> UInt64($0.below(64)) },
                { yyjson_mut_arr_with_uint(cd, $0, $1) },
                { spiMutArrWithUInt64(sd, $0, $1) }
            )
        case 25:
            return numericArray(
                { Double(bitPattern: $0.next()) },
                { yyjson_mut_arr_with_real(cd, $0, $1) },
                { spiMutArrWithReal(sd, $0, $1) }
            )
        case 26:
            return numericArray(
                { Int8(truncatingIfNeeded: $0.next()) },
                { yyjson_mut_arr_with_sint8(cd, $0, $1) },
                { spiMutArrWithSInt8(sd, $0, $1) }
            )
        case 27:
            return numericArray(
                { Int16(truncatingIfNeeded: $0.next()) },
                { yyjson_mut_arr_with_sint16(cd, $0, $1) },
                { spiMutArrWithSInt16(sd, $0, $1) }
            )
        case 28:
            return numericArray(
                { Int32(truncatingIfNeeded: $0.next()) },
                { yyjson_mut_arr_with_sint32(cd, $0, $1) },
                { spiMutArrWithSInt32(sd, $0, $1) }
            )
        case 29:
            return numericArray(
                { Int64(bitPattern: $0.next()) },
                { yyjson_mut_arr_with_sint64(cd, $0, $1) },
                { spiMutArrWithSInt64(sd, $0, $1) }
            )
        case 30:
            return numericArray(
                { UInt8(truncatingIfNeeded: $0.next()) },
                { yyjson_mut_arr_with_uint8(cd, $0, $1) },
                { spiMutArrWithUInt8(sd, $0, $1) }
            )
        case 31:
            return numericArray(
                { UInt16(truncatingIfNeeded: $0.next()) },
                { yyjson_mut_arr_with_uint16(cd, $0, $1) },
                { spiMutArrWithUInt16(sd, $0, $1) }
            )
        case 32:
            return numericArray(
                { UInt32(truncatingIfNeeded: $0.next()) },
                { yyjson_mut_arr_with_uint32(cd, $0, $1) },
                { spiMutArrWithUInt32(sd, $0, $1) }
            )
        case 33:
            return numericArray(
                { $0.next() },
                { yyjson_mut_arr_with_uint64(cd, $0, $1) },
                { spiMutArrWithUInt64(sd, $0, $1) }
            )
        case 34:
            return numericArray(
                { Float(bitPattern: UInt32(truncatingIfNeeded: $0.next())) },
                { yyjson_mut_arr_with_float(cd, $0, $1) },
                { spiMutArrWithFloat(sd, $0, $1) }
            )
        case 35:
            return numericArray(
                { Double(bitPattern: $0.next()) },
                { yyjson_mut_arr_with_double(cd, $0, $1) },
                { spiMutArrWithDouble(sd, $0, $1) }
            )
        case 36:
            let t = stringTable(randomCount(), cstrings: true)
            defer { t.free() }
            return created(yyjson_mut_arr_with_str(cd, t.cptrs, t.count), spiMutArrWithStr(sd, t.ptrs, t.count))
        case 37:
            let t = stringTable(randomCount(), cstrings: false)
            defer { t.free() }
            if rng.chance(4) {
                return created(
                    yyjson_mut_arr_with_strn(cd, t.cptrs, nil, t.count),
                    spiMutArrWithStrn(sd, t.ptrs, nil, t.count)
                )
            }
            return created(
                yyjson_mut_arr_with_strn(cd, t.cptrs, t.lens, t.count),
                spiMutArrWithStrn(sd, t.ptrs, t.lens, t.count)
            )
        case 38:
            let t = stringTable(randomCount(), cstrings: true)
            defer { t.free() }
            return created(
                yyjson_mut_arr_with_strcpy(cd, t.cptrs, t.count),
                spiMutArrWithStrcpy(sd, t.ptrs, t.count),
                terminators: true
            )
        case 39:
            let t = stringTable(randomCount(), cstrings: false)
            defer { t.free() }
            if rng.chance(4) {
                return created(
                    yyjson_mut_arr_with_strncpy(cd, t.cptrs, nil, t.count),
                    spiMutArrWithStrncpy(sd, t.ptrs, nil, t.count)
                )
            }
            return created(
                yyjson_mut_arr_with_strncpy(cd, t.cptrs, t.lens, t.count),
                spiMutArrWithStrncpy(sd, t.ptrs, t.lens, t.count),
                terminators: true
            )
        case 40:
            let count = randomCount()
            let keys = stringTable(count, cstrings: true)
            let vals = stringTable(count, cstrings: true)
            defer {
                keys.free()
                vals.free()
            }
            if rng.chance(4) {
                return created(
                    yyjson_mut_obj_with_str(cd, nil, vals.cptrs, count),
                    spiMutObjWithStr(sd, nil, vals.ptrs, count)
                )
            }
            return created(
                yyjson_mut_obj_with_str(cd, keys.cptrs, vals.cptrs, count),
                spiMutObjWithStr(sd, keys.ptrs, vals.ptrs, count)
            )
        case 41:
            let count = randomCount()
            let pairs = stringTable(count * 2, cstrings: true)
            defer { pairs.free() }
            if rng.chance(4) {
                return created(yyjson_mut_obj_with_kv(cd, nil, count), spiMutObjWithKV(sd, nil, count))
            }
            return created(yyjson_mut_obj_with_kv(cd, pairs.cptrs, count), spiMutObjWithKV(sd, pairs.ptrs, count))
        case 42, 43:
            let v = rng.chance(30) && !detached.isEmpty ? detached[rng.below(detached.count)] : anyValue()
            return created(yyjson_mut_val_mut_copy(cd, v.c), spiMutValMutCopy(sd, v.s), terminators: true)
        default:
            let (cv, sv) = sourceValue()
            return created(yyjson_val_mut_copy(cd, cv), spiValMutCopy(sd, sv), terminators: true)
        }
    }

    func insertable() -> VP {
        let r = rng.below(100)
        if r < 2 { return .none }
        if r < 25, !detached.isEmpty {
            let i = rng.below(detached.count)
            let v = detached[i]
            detached.swapAt(i, detached.count - 1)
            detached.removeLast()
            return v
        }
        return makeValue(container: walk.arrays.count + walk.objects.count < 6 && rng.chance(60))
    }

    func giveBack(_ v: VP) {
        if !v.isNil { pending.append(v) }
    }

    func settlePending() {
        if pending.isEmpty { return }
        var attached = Set<Raw>()
        for v in walk.values {
            if let c = v.c { attached.insert(Raw(c)) }
        }
        for v in detached {
            if let c = v.c { attached.insert(Raw(c)) }
        }
        for v in pending {
            guard let c = v.c, v.s != nil else { continue }
            if !registry.matches(v.c, v.s) {
                fail("detached node identity mismatch")
                continue
            }
            if attached.insert(Raw(c)).inserted { detached.append(v) }
        }
        pending.removeAll()
        if detached.count > 400 { detached.removeFirst(detached.count - 200) }
    }

    func keyBytes(_ obj: VP) -> [UInt8] {
        if let c = obj.c, yyjson_mut_is_obj(c), yyjson_mut_obj_size(c) > 0, rng.chance(70) {
            let n = yyjson_mut_obj_size(c)
            var iter = yyjson_mut_obj_iter_with(c)
            var key: CMutVal?
            for _ in 0 ... rng.below(n) { key = yyjson_mut_obj_iter_next(&iter) }
            if let key, let str = key.pointee.uni.str {
                let len = Int(truncatingIfNeeded: key.pointee.tag >> 8)
                return Array(UnsafeRawBufferPointer(start: str, count: len))
            }
        }
        if rng.chance(70) { return Array(rng.pick(smallKeys).utf8) }
        return randomBytes(&rng, 6, allowNUL: rng.chance(10))
    }

    func makeKey(_ obj: VP, stringOnly: Bool = false) -> VP {
        let r = rng.below(100)
        if r < 2 { return .none }
        if r < 5, !stringOnly { return makeValue() }
        let bytes = keyBytes(obj)
        let p = arena.keep(bytes)
        switch rng.below(4) {
        case 0:
            return created(yyjson_mut_strn(cdoc, cc(p), bytes.count), spiMutStrn(sdoc, p, bytes.count))
        case 1:
            return created(yyjson_mut_strncpy(cdoc, cc(p), bytes.count), spiMutStrncpy(sdoc, p, bytes.count), terminators: true)
        case 2:
            return created(yyjson_mut_str(cdoc, cc(p)), spiMutStr(sdoc, p))
        default:
            return created(yyjson_mut_strcpy(cdoc, cc(p)), spiMutStrcpy(sdoc, p), terminators: true)
        }
    }

    func compareArrIter(_ c: yyjson_mut_arr_iter, _ s: yyjson_mut_arr_iter) {
        if c.idx != s.idx || c.max != s.max { fail("array iterator idx/max (\(c.idx),\(c.max)) != (\(s.idx),\(s.max))") }
        if !registry.matches(c.cur, Raw(s.cur)) { fail("array iterator cur") }
        if !registry.matches(c.pre, Raw(s.pre)) { fail("array iterator pre") }
        if !registry.matches(c.arr, Raw(s.arr)) { fail("array iterator arr") }
    }

    func compareObjIter(_ c: yyjson_mut_obj_iter, _ s: yyjson_mut_obj_iter) {
        if c.idx != s.idx || c.max != s.max { fail("object iterator idx/max (\(c.idx),\(c.max)) != (\(s.idx),\(s.max))") }
        if !registry.matches(c.cur, Raw(s.cur)) { fail("object iterator cur") }
        if !registry.matches(c.pre, Raw(s.pre)) { fail("object iterator pre") }
        if !registry.matches(c.obj, Raw(s.obj)) { fail("object iterator obj") }
    }

    func arrayOp() {
        let a = pickArray()
        let len = a.c.map { yyjson_mut_arr_size($0) } ?? 0
        var selector = rng.below(19)
        if (11 ... 15).contains(selector), rng.chance(growBias) { selector = 3 + rng.below(7) }
        switch selector {
        case 0:
            begin("arr_size")
            same(yyjson_mut_arr_size(a.c), spiMutArrSize(a.s))
        case 1:
            let idx = rng.below(len + 2)
            begin("arr_get \(idx)/\(len)")
            _ = existing(yyjson_mut_arr_get(a.c, idx), spiMutArrGet(a.s, idx))
        case 2:
            begin("arr_get_first/last")
            _ = existing(yyjson_mut_arr_get_first(a.c), spiMutArrGetFirst(a.s))
            _ = existing(yyjson_mut_arr_get_last(a.c), spiMutArrGetLast(a.s))
        case 3, 4:
            let idx = rng.below(len + 2)
            begin("arr_insert \(idx)/\(len)")
            let v = insertable()
            if broken { return }
            if !same(yyjson_mut_arr_insert(a.c, v.c, idx), spiMutArrInsert(a.s, v.s, idx)) { giveBack(v) }
        case 5, 6, 7:
            begin("arr_append len \(len)")
            let v = insertable()
            if broken { return }
            if !same(yyjson_mut_arr_append(a.c, v.c), spiMutArrAppend(a.s, v.s)) { giveBack(v) }
        case 8, 9:
            begin("arr_prepend len \(len)")
            let v = insertable()
            if broken { return }
            if !same(yyjson_mut_arr_prepend(a.c, v.c), spiMutArrPrepend(a.s, v.s)) { giveBack(v) }
        case 10:
            let idx = rng.below(len + 2)
            begin("arr_replace \(idx)/\(len)")
            let v = insertable()
            if broken { return }
            let old = existing(yyjson_mut_arr_replace(a.c, idx, v.c), spiMutArrReplace(a.s, idx, v.s))
            if old.isNil { giveBack(v) } else { giveBack(old) }
        case 11:
            let idx = rng.below(len + 2)
            begin("arr_remove \(idx)/\(len)")
            giveBack(existing(yyjson_mut_arr_remove(a.c, idx), spiMutArrRemove(a.s, idx)))
        case 12:
            begin("arr_remove_first len \(len)")
            giveBack(existing(yyjson_mut_arr_remove_first(a.c), spiMutArrRemoveFirst(a.s)))
        case 13:
            begin("arr_remove_last len \(len)")
            giveBack(existing(yyjson_mut_arr_remove_last(a.c), spiMutArrRemoveLast(a.s)))
        case 14:
            let idx = rng.below(len + 2)
            let count = rng.chance(5) ? Int.max : (rng.chance(15) ? rng.below(len + 2) : rng.below(3))
            begin("arr_remove_range \(idx)+\(count)/\(len)")
            same(yyjson_mut_arr_remove_range(a.c, idx, count), spiMutArrRemoveRange(a.s, idx, count))
        case 15:
            if !rng.chance(10) { return arrayIter(a) }
            begin("arr_clear len \(len)")
            same(yyjson_mut_arr_clear(a.c), spiMutArrClear(a.s))
        case 16:
            let idx = rng.below(len + 2)
            begin("arr_rotate \(idx)/\(len)")
            same(yyjson_mut_arr_rotate(a.c, idx), spiMutArrRotate(a.s, idx))
        default:
            arrayIter(a)
        }
    }

    func arrayIter(_ a: VP) {
        begin("arr_iter")
        var ci = yyjson_mut_arr_iter()
        var si = yyjson_mut_arr_iter()
        same(yyjson_mut_arr_iter_has_next(nil), spiMutArrIterHasNext(nil), "has_next(nil)")
        _ = existing(yyjson_mut_arr_iter_next(nil), spiMutArrIterNext(nil), "next(nil)")
        _ = existing(yyjson_mut_arr_iter_remove(nil), spiMutArrIterRemove(nil), "remove(nil)")
        same(yyjson_mut_arr_iter_init(a.c, nil), spiMutArrIterInit(a.s, nil), "init(nil iter)")
        same(yyjson_mut_arr_iter_init(a.c, &ci), spiMutArrIterInit(a.s, &si), "init")
        compareArrIter(ci, si)
        _ = existing(yyjson_mut_arr_iter_remove(&ci), spiMutArrIterRemove(&si), "remove before next")
        compareArrIter(ci, si)
        let removeRate = rng.chance(growBias) ? 0 : rng.pick([0, 0, 0, 10, 30, 100])
        var guardCount = 0
        while !broken, guardCount < 100_000 {
            guardCount += 1
            let more = same(yyjson_mut_arr_iter_has_next(&ci), spiMutArrIterHasNext(&si), "has_next")
            let v = existing(yyjson_mut_arr_iter_next(&ci), spiMutArrIterNext(&si), "next")
            compareArrIter(ci, si)
            if !more || v.isNil { break }
            if rng.chance(removeRate) {
                giveBack(existing(yyjson_mut_arr_iter_remove(&ci), spiMutArrIterRemove(&si), "iter_remove"))
                compareArrIter(ci, si)
                if rng.chance(30) {
                    giveBack(existing(yyjson_mut_arr_iter_remove(&ci), spiMutArrIterRemove(&si), "iter_remove twice"))
                    compareArrIter(ci, si)
                }
            }
        }
    }

    func objectIter(_ o: VP) {
        begin("obj_iter")
        var ci = yyjson_mut_obj_iter()
        var si = yyjson_mut_obj_iter()
        same(yyjson_mut_obj_iter_has_next(nil), spiMutObjIterHasNext(nil), "has_next(nil)")
        _ = existing(yyjson_mut_obj_iter_next(nil), spiMutObjIterNext(nil), "next(nil)")
        _ = existing(yyjson_mut_obj_iter_remove(nil), spiMutObjIterRemove(nil), "remove(nil)")
        _ = existing(yyjson_mut_obj_iter_get_val(nil), spiMutObjIterGetVal(nil), "get_val(nil)")
        same(yyjson_mut_obj_iter_init(o.c, nil), spiMutObjIterInit(o.s, nil), "init(nil iter)")
        same(yyjson_mut_obj_iter_init(o.c, &ci), spiMutObjIterInit(o.s, &si), "init")
        compareObjIter(ci, si)
        _ = existing(yyjson_mut_obj_iter_remove(&ci), spiMutObjIterRemove(&si), "remove before next")
        compareObjIter(ci, si)
        let mode = rng.below(4)
        let removeRate = rng.chance(growBias) ? 0 : rng.pick([0, 0, 0, 10, 30, 100])
        var guardCount = 0
        var canRemove = false
        while !broken, guardCount < 100_000 {
            guardCount += 1
            if mode == 1 || (mode == 2 && rng.chance(40)) {
                let bytes = keyBytes(o)
                let p = arena.keep(bytes)
                let found: VP
                if rng.chance(50) {
                    found = existing(
                        yyjson_mut_obj_iter_getn(&ci, cc(p), bytes.count),
                        spiMutObjIterGetn(&si, p, bytes.count),
                        "iter_getn"
                    )
                } else {
                    found = existing(yyjson_mut_obj_iter_get(&ci, cc(p)), spiMutObjIterGet(&si, p), "iter_get")
                }
                compareObjIter(ci, si)
                if !found.isNil { canRemove = true }
                if canRemove, rng.chance(removeRate / 2) {
                    giveBack(existing(yyjson_mut_obj_iter_remove(&ci), spiMutObjIterRemove(&si), "iter_remove after get"))
                    compareObjIter(ci, si)
                    canRemove = false
                }
                if mode == 1, guardCount > 12 { break }
                continue
            }
            let more = same(yyjson_mut_obj_iter_has_next(&ci), spiMutObjIterHasNext(&si), "has_next")
            let key = existing(yyjson_mut_obj_iter_next(&ci), spiMutObjIterNext(&si), "next")
            compareObjIter(ci, si)
            if !more || key.isNil { break }
            canRemove = true
            _ = existing(yyjson_mut_obj_iter_get_val(key.c), spiMutObjIterGetVal(key.s), "get_val")
            if rng.chance(removeRate) {
                giveBack(existing(yyjson_mut_obj_iter_remove(&ci), spiMutObjIterRemove(&si), "iter_remove"))
                compareObjIter(ci, si)
                canRemove = false
                if rng.chance(30) {
                    giveBack(existing(yyjson_mut_obj_iter_remove(&ci), spiMutObjIterRemove(&si), "iter_remove twice"))
                    compareObjIter(ci, si)
                }
            }
        }
        _ = existing(yyjson_mut_obj_iter_get(&ci, nil), spiMutObjIterGet(&si, nil), "iter_get(nil key)")
        _ = existing(yyjson_mut_obj_iter_getn(nil, "a", 1), spiMutObjIterGetn(nil, "a", 1), "iter_getn(nil iter)")
    }

    func objectOp() {
        let o = pickObject()
        let len = o.c.map { yyjson_mut_obj_size($0) } ?? 0
        var selector = rng.below(24)
        if (9 ... 14).contains(selector), rng.chance(growBias) { selector = 2 + rng.below(7) }
        switch selector {
        case 0:
            begin("obj_size")
            same(yyjson_mut_obj_size(o.c), spiMutObjSize(o.s))
        case 1:
            let bytes = keyBytes(o)
            let p = arena.keep(bytes)
            begin("obj_get")
            _ = existing(yyjson_mut_obj_get(o.c, cc(p)), spiMutObjGet(o.s, p))
            _ = existing(yyjson_mut_obj_getn(o.c, cc(p), bytes.count), spiMutObjGetn(o.s, p, bytes.count), "getn")
            _ = existing(yyjson_mut_obj_get(o.c, nil), spiMutObjGet(o.s, nil), "get(nil)")
            _ = existing(yyjson_mut_obj_getn(o.c, nil, 0), spiMutObjGetn(o.s, nil, 0), "getn(nil)")
        case 2, 3, 4:
            begin("obj_add len \(len)")
            let k = makeKey(o)
            let v = insertable()
            if broken { return }
            if !same(yyjson_mut_obj_add(o.c, k.c, v.c), spiMutObjAdd(o.s, k.s, v.s)) { giveBack(v) }
        case 5, 6:
            begin("obj_put len \(len)")
            let k = makeKey(o)
            let v = rng.chance(15) ? VP.none : insertable()
            if broken { return }
            if !same(yyjson_mut_obj_put(o.c, k.c, v.c), spiMutObjPut(o.s, k.s, v.s)) { giveBack(v) }
        case 7, 8:
            let idx = rng.below(len + 2)
            begin("obj_insert \(idx)/\(len)")
            let k = makeKey(o)
            let v = insertable()
            if broken { return }
            if !same(yyjson_mut_obj_insert(o.c, k.c, v.c, idx), spiMutObjInsert(o.s, k.s, v.s, idx)) { giveBack(v) }
        case 9:
            begin("obj_remove len \(len)")
            let k = makeKey(o)
            if broken { return }
            giveBack(existing(yyjson_mut_obj_remove(o.c, k.c), spiMutObjRemove(o.s, k.s)))
        case 10:
            let bytes = keyBytes(o)
            let p: UnsafeMutablePointer<UInt8>? = rng.chance(3) ? nil : arena.keep(bytes)
            begin("obj_remove_key len \(len)")
            giveBack(existing(yyjson_mut_obj_remove_key(o.c, cc(p)), spiMutObjRemoveKey(o.s, p)))
        case 11:
            let bytes = keyBytes(o)
            let p: UnsafeMutablePointer<UInt8>? = rng.chance(3) ? nil : arena.keep(bytes)
            begin("obj_remove_keyn len \(len)")
            giveBack(existing(
                yyjson_mut_obj_remove_keyn(o.c, cc(p), bytes.count),
                spiMutObjRemoveKeyn(o.s, p, bytes.count)
            ))
        case 12:
            let bytes = keyBytes(o)
            let p: UnsafeMutablePointer<UInt8>? = rng.chance(3) ? nil : arena.keep(bytes)
            begin("obj_remove_str len \(len)")
            giveBack(existing(yyjson_mut_obj_remove_str(o.c, cc(p)), spiMutObjRemoveStr(o.s, p)))
        case 13:
            let bytes = keyBytes(o)
            let p: UnsafeMutablePointer<UInt8>? = rng.chance(3) ? nil : arena.keep(bytes)
            begin("obj_remove_strn len \(len)")
            giveBack(existing(
                yyjson_mut_obj_remove_strn(o.c, cc(p), bytes.count),
                spiMutObjRemoveStrn(o.s, p, bytes.count)
            ))
        case 14:
            if !rng.chance(10) { return objectIter(o) }
            begin("obj_clear len \(len)")
            same(yyjson_mut_obj_clear(o.c), spiMutObjClear(o.s))
        case 15:
            begin("obj_replace len \(len)")
            let k = makeKey(o)
            let v = makeValue()
            if broken { return }
            same(yyjson_mut_obj_replace(o.c, k.c, v.c), spiMutObjReplace(o.s, k.s, v.s))
        case 16:
            let idx = rng.below(len + 2)
            begin("obj_rotate \(idx)/\(len)")
            same(yyjson_mut_obj_rotate(o.c, idx), spiMutObjRotate(o.s, idx))
        case 17:
            let from = arena.keep(keyBytes(o))
            let to = arena.keep(keyBytes(o))
            let nilDoc = rng.chance(3)
            begin("obj_rename_key len \(len)")
            same(
                yyjson_mut_obj_rename_key(nilDoc ? nil : cdoc, o.c, cc(from), cc(to)),
                spiMutObjRenameKey(nilDoc ? nil : sdoc, o.s, from, to)
            )
        case 18:
            let fromBytes = keyBytes(o)
            let toBytes = keyBytes(o)
            let from: UnsafeMutablePointer<UInt8>? = rng.chance(3) ? nil : arena.keep(fromBytes)
            let to: UnsafeMutablePointer<UInt8>? = rng.chance(3) ? nil : arena.keep(toBytes)
            begin("obj_rename_keyn len \(len)")
            same(
                yyjson_mut_obj_rename_keyn(cdoc, o.c, cc(from), fromBytes.count, cc(to), toBytes.count),
                spiMutObjRenameKeyn(sdoc, o.s, from, fromBytes.count, to, toBytes.count)
            )
        default:
            objectIter(o)
        }
    }

    func setterOp() {
        var v = anyValue()
        if rng.chance(2) { v = .none }
        if let c = v.c, yyjson_mut_is_ctn(c), !rng.chance(growBias > 0 ? 2 : 6) {
            v = rng.chance(50) && !detached.isEmpty ? detached[rng.below(detached.count)] : .none
            if let c = v.c, yyjson_mut_is_ctn(c) { v = .none }
        }
        let kind = rng.below(18)
        begin("setter \(kind)")
        switch kind {
        case 0: same(yyjson_mut_set_null(v.c), spiMutSetNull(v.s))
        case 1:
            let b = rng.chance(50)
            same(yyjson_mut_set_bool(v.c, b), spiMutSetBool(v.s, b))
        case 2:
            let n = randomU64()
            same(yyjson_mut_set_uint(v.c, n), spiMutSetUInt(v.s, n))
        case 3:
            let n = randomI64()
            same(yyjson_mut_set_sint(v.c, n), spiMutSetSInt(v.s, n))
        case 4:
            let n = randomI64()
            same(yyjson_mut_set_int(v.c, n), spiMutSetInt(v.s, n))
        case 5:
            let n = randomFloat()
            same(yyjson_mut_set_float(v.c, n), spiMutSetFloat(v.s, n))
        case 6:
            let n = randomDouble()
            same(yyjson_mut_set_double(v.c, n), spiMutSetDouble(v.s, n))
        case 7:
            let n = randomDouble()
            same(yyjson_mut_set_real(v.c, n), spiMutSetReal(v.s, n))
        case 8:
            let prec = Int32(rng.below(20)) - 2
            same(yyjson_mut_set_fp_to_fixed(v.c, prec), spiMutSetFpToFixed(v.s, prec))
        case 9:
            let flt = rng.chance(50)
            same(yyjson_mut_set_fp_to_float(v.c, flt), spiMutSetFpToFloat(v.s, flt))
        case 10:
            let p = optionalCStr()
            same(yyjson_mut_set_str(v.c, cc(p)), spiMutSetStr(v.s, p))
        case 11:
            let (p, n) = optionalNStr()
            same(yyjson_mut_set_strn(v.c, cc(p), n), spiMutSetStrn(v.s, p, n))
        case 12:
            let p = optionalCStr()
            let nilDoc = rng.chance(3)
            same(
                yyjson_mut_set_strcpy(v.c, cc(p), nilDoc ? nil : cdoc),
                spiMutSetStrcpy(v.s, p, nilDoc ? nil : sdoc)
            )
        case 13:
            let (p, n) = optionalNStr()
            let nilDoc = rng.chance(3)
            same(
                yyjson_mut_set_strncpy(v.c, cc(p), n, nilDoc ? nil : cdoc),
                spiMutSetStrncpy(v.s, p, n, nilDoc ? nil : sdoc)
            )
        case 14:
            let (p, n) = optionalNStr()
            same(yyjson_mut_set_raw(v.c, cc(p), n), spiMutSetRaw(v.s, p, n))
        case 15:
            let noesc = rng.chance(50)
            same(yyjson_mut_set_str_noesc(v.c, noesc), spiMutSetStrNoEsc(v.s, noesc))
        case 16: same(yyjson_mut_set_arr(v.c), spiMutSetArr(v.s))
        default: same(yyjson_mut_set_obj(v.c), spiMutSetObj(v.s))
        }
    }

    func equalsOp() {
        let pool = walk.values + detached
        func pickAny() -> VP {
            if pool.isEmpty || rng.chance(3) { return .none }
            return pool[rng.below(pool.count)]
        }
        switch rng.below(4) {
        case 0:
            let a = pickAny()
            let b = pickAny()
            begin("equals random")
            same(yyjson_mut_equals(a.c, b.c), spiMutEquals(a.s, b.s))
            if let ac = a.c, let bc = b.c {
                same(unsafe_yyjson_mut_equals(ac, bc), spiUnsafeMutEquals(a.s, b.s), "unsafe equals")
            }
        case 1:
            let a = pickAny()
            begin("equals self/copy")
            same(yyjson_mut_equals(a.c, a.c), spiMutEquals(a.s, a.s), "self")
            let copy = created(yyjson_mut_val_mut_copy(cdoc, a.c), spiMutValMutCopy(sdoc, a.s), terminators: true)
            if broken { return }
            same(yyjson_mut_equals(a.c, copy.c), spiMutEquals(a.s, copy.s), "copy")
            same(yyjson_mut_equals(copy.c, a.c), spiMutEquals(copy.s, a.s), "copy reversed")
            if let copied = copy.c, yyjson_mut_is_obj(copied) {
                let idx = rng.below(yyjson_mut_obj_size(copied) + 1)
                same(yyjson_mut_obj_rotate(copy.c, idx), spiMutObjRotate(copy.s, idx), "rotate copy")
                same(yyjson_mut_equals(a.c, copy.c), spiMutEquals(a.s, copy.s), "rotated copy")
            }
            perturb(copy)
            if broken { return }
            same(yyjson_mut_equals(a.c, copy.c), spiMutEquals(a.s, copy.s), "perturbed copy")
            same(yyjson_mut_equals(copy.c, a.c), spiMutEquals(copy.s, a.s), "perturbed copy reversed")
            giveBack(copy)
        case 2:
            begin("equals numbers")
            let a = numberValue()
            let b = numberValue()
            if broken { return }
            same(yyjson_mut_equals(a.c, b.c), spiMutEquals(a.s, b.s))
            same(yyjson_mut_equals(b.c, a.c), spiMutEquals(b.s, a.s), "reversed")
        default:
            begin("equals strings")
            let bytes = randomBytes(&rng, 4, allowNUL: true)
            let other = rng.chance(50) ? bytes : randomBytes(&rng, 4, allowNUL: true)
            let p = arena.keep(bytes)
            let q = arena.keep(other)
            let a = rng.chance(50)
                ? created(yyjson_mut_strn(cdoc, cc(p), bytes.count), spiMutStrn(sdoc, p, bytes.count))
                : created(yyjson_mut_rawn(cdoc, cc(p), bytes.count), spiMutRawn(sdoc, p, bytes.count))
            let b = rng.chance(50)
                ? created(yyjson_mut_strn(cdoc, cc(q), other.count), spiMutStrn(sdoc, q, other.count))
                : created(yyjson_mut_rawn(cdoc, cc(q), other.count), spiMutRawn(sdoc, q, other.count))
            if broken { return }
            same(yyjson_mut_equals(a.c, b.c), spiMutEquals(a.s, b.s))
            if let ac = a.c, yyjson_mut_is_str(ac) {
                same(yyjson_mut_set_str_noesc(a.c, true), spiMutSetStrNoEsc(a.s, true))
                same(yyjson_mut_equals(a.c, b.c), spiMutEquals(a.s, b.s), "noesc flagged")
            }
        }
    }

    func numberValue() -> VP {
        let base = rng.pick([0, 1, 5, 100, 9_007_199_254_740_992, 9_007_199_254_740_993, Int64.max, Int64.min, -1, -5])
        switch rng.below(6) {
        case 0: return created(yyjson_mut_sint(cdoc, base), spiMutSInt(sdoc, base))
        case 1:
            let u = UInt64(bitPattern: base)
            return created(yyjson_mut_uint(cdoc, u), spiMutUInt(sdoc, u))
        case 2:
            let d = Double(base)
            return created(yyjson_mut_real(cdoc, d), spiMutReal(sdoc, d))
        case 3:
            let d = Double(UInt64(bitPattern: base))
            return created(yyjson_mut_real(cdoc, d), spiMutReal(sdoc, d))
        case 4:
            let d = randomDouble()
            return created(yyjson_mut_real(cdoc, d), spiMutReal(sdoc, d))
        default:
            let f = Float(base)
            return created(yyjson_mut_float(cdoc, f), spiMutFloat(sdoc, f))
        }
    }

    func perturb(_ root: VP) {
        guard !root.isNil else { return }
        var w = TreeWalk()
        w.registry = registry
        w.collect = true
        if let d = w.compare(root.c, root.s) {
            fail("perturb walk: \(d)")
            return
        }
        let target = w.values[rng.below(w.values.count)]
        switch rng.below(5) {
        case 0: same(yyjson_mut_set_null(target.c), spiMutSetNull(target.s))
        case 1:
            let n = randomU64()
            same(yyjson_mut_set_uint(target.c, n), spiMutSetUInt(target.s, n))
        case 2:
            let n = randomDouble()
            same(yyjson_mut_set_real(target.c, n), spiMutSetReal(target.s, n))
        case 3:
            let (p, n) = nstr()
            same(yyjson_mut_set_strn(target.c, cc(p), n), spiMutSetStrn(target.s, p, n))
        default:
            if let c = target.c, yyjson_mut_is_arr(c) {
                let v = makeValue()
                if broken { return }
                same(yyjson_mut_arr_append(target.c, v.c), spiMutArrAppend(target.s, v.s))
            } else if let c = target.c, yyjson_mut_is_obj(c) {
                let k = makeKey(target)
                let v = makeValue()
                if broken { return }
                same(yyjson_mut_obj_add(target.c, k.c, v.c), spiMutObjAdd(target.s, k.s, v.s))
            } else {
                same(yyjson_mut_set_bool(target.c, true), spiMutSetBool(target.s, true))
            }
        }
    }

    func compareCopies(_ what: String, _ cc: CMutDoc?, _ sc: Raw?, _ ca: TrackedAllocator, _ sa: TrackedAllocator) {
        if (cc == nil) != (sc == nil) {
            fail("\(what): nil mismatch (c \(cc != nil), swift \(sc != nil))")
        } else if let cc, let sc {
            var w = TreeWalk()
            w.registry = Registry()
            w.terminators = true
            if let d = w.compare(yyjson_mut_doc_get_root(cc), spiMutDocGetRoot(sc)) {
                fail("\(what): \(d)")
            } else if let d = comparePools(cc, sc) {
                fail("\(what): \(d)")
            }
        }
        if let d = compareAllocators(ca, sa) { fail("\(what): \(d)") }
        yyjson_mut_doc_free(cc)
        spiMutDocFree(sc)
        if ca.live != 0 || sa.live != 0 { fail("\(what): leak (c \(ca.live), swift \(sa.live))") }
    }

    func copyOp() {
        let ca = TrackedAllocator()
        let sa = TrackedAllocator()
        var calc2 = ca.c
        switch rng.below(5) {
        case 0:
            begin("mut_doc_mut_copy")
            compareCopies(op, yyjson_mut_doc_mut_copy(cdoc, &calc2), spiMutDocMutCopy(sdoc, sa.s), ca, sa)
            let total = ca.calls
            for _ in 0 ..< min(total, 4) {
                let k = rng.below(total)
                ca.reset()
                sa.reset()
                ca.arm(after: k, count: 1 + rng.below(2))
                sa.state.pointee = ca.state.pointee
                begin("mut_doc_mut_copy fail@\(k)")
                compareCopies(op, yyjson_mut_doc_mut_copy(cdoc, &calc2), spiMutDocMutCopy(sdoc, sa.s), ca, sa)
            }
            begin("mut_doc_mut_copy nil")
            compareCopies(op, yyjson_mut_doc_mut_copy(nil, &calc2), spiMutDocMutCopy(nil, sa.s), ca, sa)
        case 1:
            begin("mut_doc_imut_copy")
            compareImmutable(op, yyjson_mut_doc_imut_copy(cdoc, &calc2), spiMutDocImutCopy(sdoc, sa.s), ca, sa)
            let total = ca.calls
            for k in 0 ..< min(total, 4) {
                ca.reset()
                sa.reset()
                ca.arm(after: k, count: 1)
                sa.state.pointee = ca.state.pointee
                begin("mut_doc_imut_copy fail@\(k)")
                compareImmutable(op, yyjson_mut_doc_imut_copy(cdoc, &calc2), spiMutDocImutCopy(sdoc, sa.s), ca, sa)
            }
            begin("mut_doc_imut_copy nil")
            compareImmutable(op, yyjson_mut_doc_imut_copy(nil, &calc2), spiMutDocImutCopy(nil, sa.s), ca, sa)
        case 2:
            var v = anyValue()
            if rng.chance(20), !detached.isEmpty { v = detached[rng.below(detached.count)] }
            if rng.chance(3) { v = .none }
            begin("mut_val_imut_copy")
            compareImmutable(op, yyjson_mut_val_imut_copy(v.c, &calc2), spiMutValImutCopy(v.s, sa.s), ca, sa)
            let total = ca.calls
            for k in 0 ..< min(total, 4) {
                ca.reset()
                sa.reset()
                ca.arm(after: k, count: 1)
                sa.state.pointee = ca.state.pointee
                begin("mut_val_imut_copy fail@\(k)")
                compareImmutable(op, yyjson_mut_val_imut_copy(v.c, &calc2), spiMutValImutCopy(v.s, sa.s), ca, sa)
            }
        case 3:
            guard let source else { return }
            begin("doc_mut_copy")
            compareCopies(op, yyjson_doc_mut_copy(source.c, &calc2), spiDocMutCopy(source.sdoc, sa.s), ca, sa)
            let total = ca.calls
            for k in 0 ..< min(total, 4) {
                ca.reset()
                sa.reset()
                ca.arm(after: k, count: 1)
                sa.state.pointee = ca.state.pointee
                begin("doc_mut_copy fail@\(k)")
                compareCopies(op, yyjson_doc_mut_copy(source.c, &calc2), spiDocMutCopy(source.sdoc, sa.s), ca, sa)
            }
            begin("doc_mut_copy nil")
            compareCopies(op, yyjson_doc_mut_copy(nil, &calc2), spiDocMutCopy(nil, sa.s), ca, sa)
        default:
            begin("val_mut_copy")
            let v = makeValue()
            if broken { return }
            giveBack(v)
        }
    }

    func compareImmutable(_ what: String, _ ci: CDoc?, _ si: Raw?, _ ca: TrackedAllocator, _ sa: TrackedAllocator) {
        if let d = compareImmutableDocs(ci, si) { fail("\(what): \(d)") }
        if let d = compareAllocators(ca, sa) { fail("\(what): \(d)") }
        yyjson_doc_free(ci)
        spiFreeDocument(si)
        if ca.live != 0 || sa.live != 0 { fail("\(what): leak (c \(ca.live), swift \(sa.live))") }
    }

    func docOp() {
        switch rng.below(10) {
        case 0:
            if rng.chance(growBias) { return copyOp() }
            begin("doc_set_root")
            let v = rng.chance(5) ? VP.none : insertable()
            if broken { return }
            let old = existing(cdoc.flatMap { yyjson_mut_doc_get_root($0) }, spiMutDocGetRoot(sdoc), "old root")
            yyjson_mut_doc_set_root(cdoc, v.c)
            spiMutDocSetRoot(sdoc, v.s)
            giveBack(old)
        case 2:
            let n = rng.pick([0, 1, 2, 7, 64, 1000, 5000, Int.max, -1, -16, -17])
            begin("set_str_pool_size \(n)")
            let nilDoc = rng.chance(5)
            same(
                yyjson_mut_doc_set_str_pool_size(nilDoc ? nil : cdoc, n),
                spiMutDocSetStrPoolSize(nilDoc ? nil : sdoc, n)
            )
        case 3:
            let n = rng.pick([0, 1, 2, 7, 64, 1000, Int.max, -1, Int.max / 24, Int(bitPattern: UInt.max / 24), Int(bitPattern: UInt.max / 24 - 1)])
            begin("set_val_pool_size \(n)")
            let nilDoc = rng.chance(5)
            same(
                yyjson_mut_doc_set_val_pool_size(nilDoc ? nil : cdoc, n),
                spiMutDocSetValPoolSize(nilDoc ? nil : sdoc, n)
            )
        case 4:
            let n = rng.pick([0, 1, 2, 3, 15, 16, 17, 100, 1000])
            begin("unsafe_mut_val \(n)")
            guard let cdoc, let sdoc else { return }
            let c = unsafe_yyjson_mut_val(cdoc, n)
            let s = spiMutVal(sdoc, n)
            if (c == nil) != (s == nil) { fail("nil mismatch") }
        case 5:
            let (p, n) = nstr(rng.pick([4, 40, 300, 3000]))
            begin("unsafe_mut_strncpy \(n)")
            guard let cdoc, let sdoc else { return }
            let c = unsafe_yyjson_mut_strncpy(cdoc, cc(p), n)
            let s = spiUnsafeMutStrncpy(sdoc, p, n)
            if (c == nil) != (s == nil) {
                fail("nil mismatch")
            } else if let c, let s {
                if memcmp(c, s, n + 1) != 0 { fail("copied bytes differ") }
            }
        case 6:
            let n = rng.pick([0, 1, 15, 255, 256, 257, 4000, 70000])
            begin("unsafe_mut_str_alc \(n)")
            guard let cdoc, let sdoc else { return }
            let c = unsafe_yyjson_mut_str_alc(cdoc, n)
            let s = spiMutStrAlc(sdoc, n)
            if (c == nil) != (s == nil) { fail("nil mismatch") }
        case 1, 7:
            let after = rng.below(4)
            let count = 1 + rng.below(3)
            begin("arm allocation failure +\(after) x\(count)")
            calc.arm(after: after, count: count)
            salc.arm(after: after, count: count)
        default:
            copyOp()
        }
    }

    func step() {
        if walk.nodes > 3000 {
            begin("shrink")
            let v = created(yyjson_mut_arr(cdoc), spiMutArr(sdoc))
            if broken { return }
            if !v.isNil {
                yyjson_mut_doc_set_root(cdoc, v.c)
                spiMutDocSetRoot(sdoc, v.s)
            }
            return
        }
        if walk.arrays.isEmpty || walk.objects.isEmpty, rng.chance(35) {
            begin("seed container")
            let needArr = walk.arrays.isEmpty && (!walk.objects.isEmpty || rng.chance(50))
            let v = needArr
                ? created(yyjson_mut_arr(cdoc), spiMutArr(sdoc))
                : created(yyjson_mut_obj(cdoc), spiMutObj(sdoc))
            if broken || v.isNil { return }
            if !walk.arrays.isEmpty {
                let host = walk.arrays[rng.below(walk.arrays.count)]
                same(yyjson_mut_arr_append(host.c, v.c), spiMutArrAppend(host.s, v.s))
            } else if !walk.objects.isEmpty {
                let host = walk.objects[rng.below(walk.objects.count)]
                let key = arena.keep(rng.pick(smallKeys))
                let k = created(yyjson_mut_str(cdoc, cc(key)), spiMutStr(sdoc, key))
                if broken { return }
                if !same(yyjson_mut_obj_add(host.c, k.c, v.c), spiMutObjAdd(host.s, k.s, v.s)) { giveBack(v) }
            } else {
                let old = existing(cdoc.flatMap { yyjson_mut_doc_get_root($0) }, spiMutDocGetRoot(sdoc), "old root")
                yyjson_mut_doc_set_root(cdoc, v.c)
                spiMutDocSetRoot(sdoc, v.s)
                giveBack(old)
            }
            return
        }
        let r = rng.below(100)
        if r < 36 {
            arrayOp()
        } else if r < 74 {
            objectOp()
        } else if r < 84 {
            setterOp()
        } else if r < 91 {
            equalsOp()
        } else {
            docOp()
        }
    }

    func run(_ iterations: Int, _ stepper: (MutSession) -> Void = { $0.step() }) {
        if source != nil {
            begin("doc_mut_copy")
            var ca = calc.c
            cdoc = yyjson_doc_mut_copy(source!.c, &ca)
            sdoc = spiDocMutCopy(source!.sdoc, salc.s)
            verify(terminators: true)
        } else {
            begin("mut_doc_new")
            var ca = calc.c
            cdoc = yyjson_mut_doc_new(&ca)
            sdoc = spiMutDocNew(salc.s)
            verify()
        }
        if !broken, cdoc != nil {
            for _ in 0 ..< iterations {
                stepper(self)
                if broken { break }
                verify()
                if broken { break }
            }
        }
        if !broken {
            begin("final copies")
            for _ in 0 ..< 3 where !broken { copyOp() }
        }
        begin("free")
        yyjson_mut_doc_free(cdoc)
        spiMutDocFree(sdoc)
        cdoc = nil
        sdoc = nil
        if !broken {
            checks += 1
            if calc.live != 0 || salc.live != 0 { fail("leak after free (c \(calc.live), swift \(salc.live))") }
            if let d = compareAllocators(calc, salc) { fail(d) }
        }
        arena.release()
    }
}

func runMutEdgeChecks() {
    let session = MutSession(name: "edge", seed: 1, source: nil)
    session.begin("nil document")
    yyjson_mut_doc_free(nil)
    spiMutDocFree(nil)
    session.same(yyjson_mut_doc_set_str_pool_size(nil, 16), spiMutDocSetStrPoolSize(nil, 16))
    session.same(yyjson_mut_doc_set_val_pool_size(nil, 16), spiMutDocSetValPoolSize(nil, 16))
    _ = session.created(yyjson_mut_doc_get_root(nil), spiMutDocGetRoot(nil))
    yyjson_mut_doc_set_root(nil, nil)
    spiMutDocSetRoot(nil, nil)
    checks += 1

    session.begin("default allocator")
    let cdef = yyjson_mut_doc_new(nil)
    let sdef = spiMutDocNew(nil)
    if cdef == nil || sdef == nil {
        session.fail("default allocator document is nil")
    } else {
        let cv = yyjson_mut_arr(cdef)
        let sv = spiMutArr(sdef)
        for i in 0 ..< 2000 {
            session.same(
                yyjson_mut_arr_append(cv, yyjson_mut_uint(cdef, UInt64(i))),
                spiMutArrAppend(sv, spiMutUInt(sdef, UInt64(i)))
            )
        }
        var w = TreeWalk()
        if let d = w.compare(cv, sv) { session.fail(d) }
        if let d = comparePools(cdef!, sdef!) { session.fail(d) }
        checks += 1
    }
    yyjson_mut_doc_free(cdef)
    spiMutDocFree(sdef)

    session.begin("chunk size cap")
    for cap in [0x40, 0x100, 0x400, 0x1000] {
        let ca = TrackedAllocator()
        let sa = TrackedAllocator()
        var calc = ca.c
        guard let cd = yyjson_mut_doc_new(&calc), let sd = spiMutDocNew(sa.s) else {
            session.fail("document is nil")
            continue
        }
        let sdAsC = sd.assumingMemoryBound(to: yyjson_mut_doc.self)
        cd.pointee.str_pool.chunk_size_max = cap
        sdAsC.pointee.str_pool.chunk_size_max = cap
        cd.pointee.val_pool.chunk_size_max = cap * 3
        sdAsC.pointee.val_pool.chunk_size_max = cap * 3
        let carr = yyjson_mut_arr(cd)
        let sarr = spiMutArr(sd)
        var bytes = [UInt8](repeating: 0x61, count: 700)
        bytes.append(0)
        for i in 0 ..< 600 {
            let len = (i * 7) % 700
            let cv = bytes.withUnsafeBufferPointer { yyjson_mut_strncpy(cd, cc($0.baseAddress), len) }
            let sv = bytes.withUnsafeBufferPointer { spiMutStrncpy(sd, $0.baseAddress, len) }
            session.same(yyjson_mut_arr_append(carr, cv), spiMutArrAppend(sarr, sv))
            if let d = comparePools(cd, sd) {
                session.fail("cap \(cap) step \(i): \(d)")
                break
            }
        }
        var w = TreeWalk()
        w.terminators = true
        if let d = w.compare(carr, sarr) { session.fail(d) }
        if let d = compareAllocators(ca, sa) { session.fail(d) }
        yyjson_mut_doc_free(cd)
        spiMutDocFree(sd)
        if ca.live != 0 || sa.live != 0 { session.fail("leak") }
        checks += 1
    }

    session.begin("pool growth overflow")
    do {
        let ca = TrackedAllocator()
        let sa = TrackedAllocator()
        var calc = ca.c
        if let cd = yyjson_mut_doc_new(&calc), let sd = spiMutDocNew(sa.s) {
            for len in [Int.max, -1, -16, -17, -8] {
                let c = unsafe_yyjson_mut_str_alc(cd, len)
                let s = spiMutStrAlc(sd, len)
                if (c == nil) != (s == nil) { session.fail("str alc \(len) nil mismatch") }
                if let d = comparePools(cd, sd) { session.fail("str alc \(len): \(d)") }
                if let d = compareAllocators(ca, sa) { session.fail("str alc \(len): \(d)") }
                checks += 1
            }
            for count in [Int.max, -1, Int(bitPattern: UInt.max / 24), Int(bitPattern: UInt.max / 24 - 1), Int.max / 24] {
                let c = unsafe_yyjson_mut_val(cd, count)
                let s = spiMutVal(sd, count)
                if (c == nil) != (s == nil) { session.fail("val \(count) nil mismatch") }
                if let d = comparePools(cd, sd) { session.fail("val \(count): \(d)") }
                if let d = compareAllocators(ca, sa) { session.fail("val \(count): \(d)") }
                checks += 1
            }
            for count in [Int.max, -1, Int(bitPattern: UInt.max / 24), Int(bitPattern: UInt.max / 24 - 1), Int(bitPattern: UInt.max / 48)] {
                var one: UInt64 = 1
                let c = yyjson_mut_arr_with_uint64(cd, &one, count)
                let s = spiMutArrWithUInt64(sd, &one, count)
                if (c == nil) != (s == nil) { session.fail("arr_with \(count) nil mismatch") }
                var key: UnsafePointer<UInt8>? = UnsafePointer(session.arena.keep("k"))
                let ck = withUnsafeMutablePointer(to: &key) {
                    UnsafeMutableRawPointer($0).assumingMemoryBound(to: UnsafePointer<CChar>?.self)
                }
                let co = yyjson_mut_obj_with_kv(cd, ck, count)
                let so = spiMutObjWithKV(sd, &key, count)
                if (co == nil) != (so == nil) { session.fail("obj_with_kv \(count) nil mismatch") }
                let co2 = yyjson_mut_obj_with_str(cd, ck, ck, count)
                let so2 = spiMutObjWithStr(sd, &key, &key, count)
                if (co2 == nil) != (so2 == nil) { session.fail("obj_with_str \(count) nil mismatch") }
                if let d = comparePools(cd, sd) { session.fail("with \(count): \(d)") }
                if let d = compareAllocators(ca, sa) { session.fail("with \(count): \(d)") }
                checks += 1
            }
            yyjson_mut_doc_free(cd)
            spiMutDocFree(sd)
        } else {
            session.fail("document is nil")
        }
    }

    session.begin("noesc detection")
    var rng = SplitMix64(state: 99)
    for _ in 0 ..< 20000 {
        let bytes = randomBytes(&rng, 40, allowNUL: true)
        let expected = bytes.count <= 32 && bytes.allSatisfy { $0 >= 0x20 && $0 < 0x7F && $0 != 0x22 && $0 != 0x5C }
        let got = bytes.withUnsafeBufferPointer { buf -> Bool in
            var z: UInt8 = 0
            return buf.baseAddress.map { spiIsStrNoEsc($0, bytes.count) } ?? spiIsStrNoEsc(&z, 0)
        }
        if expected != got { session.fail("isStrNoEsc(\(bytes)) = \(got), expected \(expected)") }
        checks += 1
    }
    session.arena.release()
}

func runMutChecks(_ args: [String]) {
    guard args.count >= 1 else {
        print("usage: tjson-diff mut <json-dir> [iterations]")
        exit(2)
    }
    let iterations = args.count >= 2 ? Int(args[1]) ?? 300 : 300
    let files = collectFiles(args[0])
    print("files: \(files.count)")

    runMutEdgeChecks()

    let permissive: UInt32 = 0x7FFE & ~(1 << 5) & ~(1 << 7)
    var seeds = SplitMix64(state: 0xA5A5_0000_1234_5678)
    var parsed = 0
    for path in files {
        guard let data = FileManager.default.contents(atPath: path) else { continue }
        let name = String(path.dropFirst(args[0].count + 1))
        let bytes = [UInt8](data)
        var flagSets: [UInt32] = []
        if let p = parseBoth(bytes, 0) {
            p.free()
            flagSets = [0, 1 << 5, 1 << 7]
        } else if let p = parseBoth(bytes, permissive) {
            p.free()
            flagSets = [permissive, permissive | (1 << 5)]
        }
        for flags in flagSets {
            guard let source = parseBoth(bytes, flags) else { continue }
            parsed += 1
            totalBytes += Int64(bytes.count)
            let session = MutSession(name: "\(name) flags=\(hex(UInt64(flags)))", seed: seeds.next(), source: source)
            session.run(iterations)
            source.free()
        }
    }
    print("sessions from files: \(parsed)")

    for i in 0 ..< 200 {
        let session = MutSession(name: "empty#\(i)", seed: seeds.next(), source: nil)
        session.run(iterations * 4)
    }
}
