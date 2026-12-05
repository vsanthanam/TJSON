import CYYJSON
import Foundation
@_spi(Testing) import TJSON

private typealias Bytes = UnsafeBufferPointer<UInt8>

private let literalKeys: [StaticString] = [
    "", "a", "id", "name", "with space", "quote\"d", "back\\slash", "caf\u{E9}", "ctl\u{1}x", "a/b~c", "0",
    "exactly-thirty-two-bytes-long-ab", "this-key-is-thirty-three-bytes-ab", "\u{1F642}"
]

private let textCharacters: [Character] = [
    "a", "b", "z", "0", "9", "/", "~", " ", "\"", "\\", "\u{E9}", "\u{1}", "\u{7F}", "\u{1F642}", "{", ":"
]

private func literalNeedsNoEscape(_ text: StaticString) -> Bool {
    if text.utf8CodeUnitCount > 32 { return false }
    for i in 0 ..< text.utf8CodeUnitCount {
        let c = text.utf8Start[i]
        if c < 0x20 || c > 0x7E || c == 0x22 || c == 0x5C { return false }
    }
    return true
}

private func cstr(_ text: StaticString) -> UnsafePointer<CChar> {
    UnsafeRawPointer(text.utf8Start).assumingMemoryBound(to: CChar.self)
}

private func randomText(_ rng: inout SplitMix64, _ maxLen: Int) -> String {
    var out = ""
    for _ in 0 ..< rng.below(maxLen + 1) { out.append(rng.pick(textCharacters)) }
    return out
}

private func randomDouble(_ rng: inout SplitMix64) -> Double {
    switch rng.below(4) {
    case 0: return Double(bitPattern: rng.next())
    case 1: return Double(Int64(bitPattern: rng.next()) >> 40) / 64
    case 2: return rng.pick([0.0, -0.0, 1.5, .infinity, -.infinity, .nan, .greatestFiniteMagnitude, .leastNonzeroMagnitude])
    default: return Double(rng.below(1000))
    }
}

private func randomFloat(_ rng: inout SplitMix64) -> Float {
    rng.chance(50) ? Float(bitPattern: UInt32(truncatingIfNeeded: rng.next())) : Float(rng.below(4096)) / 16
}

private func randomUInt(_ rng: inout SplitMix64) -> UInt64 {
    rng.chance(50) ? rng.next() : UInt64(rng.below(100))
}

private func sameTree(_ c: CMutVal?, _ s: UnsafeMutableJSONValue?) -> String? {
    var walk = TreeWalk()
    return walk.compare(c, s?.spiPointer)
}

private enum HelperKey {
    case utf8(Bytes)
    case copied(String)
    case literal(StaticString)
}

private struct HelperCtn {
    var c: CMutVal
    var s: UnsafeMutableJSONValue
}

private struct HelperRound {
    var rng: SplitMix64
    let name: String
    let strict: Bool
    let arena = Arena()
    let calc = TrackedAllocator()
    let salc = TrackedAllocator()
    let cdoc: CMutDoc
    let sdoc: UnsafeMutableJSONDocument
    var objects: [HelperCtn] = []
    var arrays: [HelperCtn] = []
    var failed = false

    init?(seed: UInt64, strict: Bool) {
        rng = SplitMix64(state: seed)
        name = "helpers seed \(seed)\(strict ? " strict" : "")"
        self.strict = strict
        var ca = calc.c
        guard let cdoc = yyjson_mut_doc_new(&ca) else { return nil }
        guard let sdoc = UnsafeMutableJSONDocument.make(allocator: salc.s) else {
            yyjson_mut_doc_free(cdoc)
            return nil
        }
        self.cdoc = cdoc
        self.sdoc = sdoc
    }

    func finish() {
        yyjson_mut_doc_free(cdoc)
        sdoc.free()
        arena.release()
    }

    mutating func fail(_ what: String) {
        if !failed { report(name, 0, what) }
        failed = true
    }

    mutating func keep(_ maxLen: Int, allowNUL: Bool) -> (UnsafeMutablePointer<UInt8>, Int) {
        let bytes = randomBytes(&rng, maxLen, allowNUL: allowNUL)
        return (arena.keep(bytes), bytes.count)
    }

    mutating func makeRoot() {
        if rng.chance(50) {
            guard let c = yyjson_mut_obj(cdoc), let s = sdoc.makeObject() else { fail("root object"); return }
            yyjson_mut_doc_set_root(cdoc, c)
            sdoc.root = s.value
            objects.append(HelperCtn(c: c, s: s.value))
        } else {
            guard let c = yyjson_mut_arr(cdoc), let s = sdoc.makeArray() else { fail("root array"); return }
            yyjson_mut_doc_set_root(cdoc, c)
            sdoc.root = s.value
            arrays.append(HelperCtn(c: c, s: s.value))
        }
    }

    mutating func makeKey() -> (HelperKey, UnsafePointer<CChar>) {
        switch strict ? rng.below(2) : rng.below(3) {
        case 0:
            let (p, n) = keep(12, allowNUL: false)
            if n == 0 && rng.chance(50) { return (.utf8(Bytes(start: nil, count: 0)), cc(p)!) }
            return (.utf8(Bytes(start: p, count: n)), cc(p)!)
        case 1:
            let lit = rng.pick(literalKeys)
            return (.literal(lit), cstr(lit))
        default:
            let text = randomText(&rng, 10)
            return (.copied(text), cc(arena.keep(text))!)
        }
    }

    func patchLiteralKey(_ cobj: CMutVal, _ key: HelperKey) {
        guard case .literal(let lit) = key, literalNeedsNoEscape(lit), let last = asC(cobj.pointee.uni.ptr) else { return }
        last.pointee.tag |= 8
    }

    mutating func arm() {
        guard strict, rng.chance(6) else { return }
        let after = rng.below(3)
        let count = 1 + rng.below(2)
        calc.arm(after: after, count: count)
        salc.arm(after: after, count: count)
    }

    mutating func objectOp() {
        let ctn = objects[rng.below(objects.count)]
        guard let sobj = ctn.s.object else { fail("swift value is not an object"); return }
        let cobj = ctn.c
        let (key, ckey) = makeKey()
        let d = sdoc
        func with<R>(_ utf8: (Bytes) -> R, _ copied: (String) -> R, _ literal: (StaticString) -> R) -> R {
            switch key {
            case .utf8(let b): return utf8(b)
            case .copied(let s): return copied(s)
            case .literal(let l): return literal(l)
            }
        }
        let kind = rng.below(19)
        var cok = false
        var sok = false
        switch kind {
        case 0:
            cok = yyjson_mut_obj_add_null(cdoc, cobj, ckey)
            sok = with({ sobj.addNull(forUTF8KeyNoCopy: $0, in: d) }, { sobj.addNull(forKey: $0, in: d) }, { sobj.addNull(forKey: $0, in: d) })
        case 1:
            cok = yyjson_mut_obj_add_true(cdoc, cobj, ckey)
            sok = with({ sobj.addBool(true, forUTF8KeyNoCopy: $0, in: d) }, { sobj.addBool(true, forKey: $0, in: d) }, { sobj.addBool(true, forKey: $0, in: d) })
        case 2:
            cok = yyjson_mut_obj_add_false(cdoc, cobj, ckey)
            sok = with({ sobj.addBool(false, forUTF8KeyNoCopy: $0, in: d) }, { sobj.addBool(false, forKey: $0, in: d) }, { sobj.addBool(false, forKey: $0, in: d) })
        case 3:
            let v = rng.chance(50)
            cok = yyjson_mut_obj_add_bool(cdoc, cobj, ckey, v)
            sok = with({ sobj.addBool(v, forUTF8KeyNoCopy: $0, in: d) }, { sobj.addBool(v, forKey: $0, in: d) }, { sobj.addBool(v, forKey: $0, in: d) })
        case 4:
            let v = randomUInt(&rng)
            cok = yyjson_mut_obj_add_uint(cdoc, cobj, ckey, v)
            sok = with({ sobj.addUnsignedInteger(v, forUTF8KeyNoCopy: $0, in: d) }, { sobj.addUnsignedInteger(v, forKey: $0, in: d) }, { sobj.addUnsignedInteger(v, forKey: $0, in: d) })
        case 5, 6:
            let v = Int64(bitPattern: randomUInt(&rng))
            cok = kind == 5 ? yyjson_mut_obj_add_sint(cdoc, cobj, ckey, v) : yyjson_mut_obj_add_int(cdoc, cobj, ckey, v)
            sok = with({ sobj.addInteger(v, forUTF8KeyNoCopy: $0, in: d) }, { sobj.addInteger(v, forKey: $0, in: d) }, { sobj.addInteger(v, forKey: $0, in: d) })
        case 7:
            let v = randomFloat(&rng)
            cok = yyjson_mut_obj_add_float(cdoc, cobj, ckey, v)
            sok = with({ sobj.addReal(v, forUTF8KeyNoCopy: $0, in: d) }, { sobj.addReal(v, forKey: $0, in: d) }, { sobj.addReal(v, forKey: $0, in: d) })
        case 8, 9:
            let v = randomDouble(&rng)
            cok = kind == 8 ? yyjson_mut_obj_add_double(cdoc, cobj, ckey, v) : yyjson_mut_obj_add_real(cdoc, cobj, ckey, v)
            sok = with({ sobj.addReal(v, forUTF8KeyNoCopy: $0, in: d) }, { sobj.addReal(v, forKey: $0, in: d) }, { sobj.addReal(v, forKey: $0, in: d) })
        case 10, 11:
            let (p, n) = keep(24, allowNUL: kind == 11)
            let b = Bytes(start: p, count: n)
            cok = kind == 10 ? yyjson_mut_obj_add_str(cdoc, cobj, ckey, cc(p)) : yyjson_mut_obj_add_strn(cdoc, cobj, ckey, cc(p), n)
            sok = with(
                { sobj.addString(utf8NoCopy: b, forUTF8KeyNoCopy: $0, in: d) },
                { sobj.addString(utf8NoCopy: b, forKey: $0, in: d) },
                { sobj.addString(utf8NoCopy: b, forKey: $0, in: d) }
            )
        case 12, 13:
            let (p, n) = keep(24, allowNUL: kind == 13)
            let b = Bytes(start: p, count: n)
            cok = kind == 12 ? yyjson_mut_obj_add_strcpy(cdoc, cobj, ckey, cc(p)) : yyjson_mut_obj_add_strncpy(cdoc, cobj, ckey, cc(p), n)
            sok = with(
                { sobj.addString(utf8: b, forUTF8KeyNoCopy: $0, in: d) },
                { sobj.addString(utf8: b, forKey: $0, in: d) },
                { sobj.addString(utf8: b, forKey: $0, in: d) }
            )
        case 14:
            let text = randomText(&rng, 24)
            cok = yyjson_mut_obj_add_strncpy(cdoc, cobj, ckey, cc(arena.keep(text)), text.utf8.count)
            sok = with(
                { sobj.addString(text, forUTF8KeyNoCopy: $0, in: d) },
                { sobj.addString(text, forKey: $0, in: d) },
                { sobj.addString(text, forKey: $0, in: d) }
            )
        case 15:
            let lit = rng.pick(literalKeys)
            cok = yyjson_mut_obj_add_str(cdoc, cobj, ckey, cstr(lit))
            sok = with(
                { sobj.addString(lit, forUTF8KeyNoCopy: $0, in: d) },
                { sobj.addString(lit, forKey: $0, in: d) },
                { sobj.addString(lit, forKey: $0, in: d) }
            )
            if cok, literalNeedsNoEscape(lit), let last = asC(cobj.pointee.uni.ptr), let val = last.pointee.next {
                val.pointee.tag |= 8
            }
        case 16:
            let c = yyjson_mut_obj_add_arr(cdoc, cobj, ckey)
            let s = with({ sobj.addArray(forUTF8KeyNoCopy: $0, in: d) }, { sobj.addArray(forKey: $0, in: d) }, { sobj.addArray(forKey: $0, in: d) })
            cok = c != nil
            sok = s != nil
            if let c, let s { arrays.append(HelperCtn(c: c, s: s.value)) }
        case 17:
            let c = yyjson_mut_obj_add_obj(cdoc, cobj, ckey)
            let s = with({ sobj.addObject(forUTF8KeyNoCopy: $0, in: d) }, { sobj.addObject(forKey: $0, in: d) }, { sobj.addObject(forKey: $0, in: d) })
            cok = c != nil
            sok = s != nil
            if let c, let s { objects.append(HelperCtn(c: c, s: s.value)) }
        default:
            let (p, n) = keep(8, allowNUL: true)
            let cv = yyjson_mut_strn(cdoc, cc(p), n)
            let sv = sdoc.makeString(utf8NoCopy: Bytes(start: p, count: n))
            if (cv == nil) != (sv == nil) { fail("object op value creation: c \(cv != nil) swift \(sv != nil)"); return }
            guard let cv, let sv else { return }
            cok = yyjson_mut_obj_add_val(cdoc, cobj, ckey, cv)
            sok = with({ sobj.add(sv, forUTF8KeyNoCopy: $0, in: d) }, { sobj.add(sv, forKey: $0, in: d) }, { sobj.add(sv, forKey: $0, in: d) })
        }
        checks += 1
        if cok != sok { fail("object op \(kind): c \(cok) swift \(sok)"); return }
        if cok { patchLiteralKey(cobj, key) }
    }

    mutating func arrayOp() {
        let ctn = arrays[rng.below(arrays.count)]
        guard let sarr = ctn.s.array else { fail("swift value is not an array"); return }
        let carr = ctn.c
        let d = sdoc
        let kind = rng.below(19)
        var cok = false
        var sok = false
        switch kind {
        case 0:
            cok = yyjson_mut_arr_add_null(cdoc, carr)
            sok = sarr.appendNull(in: d)
        case 1:
            cok = yyjson_mut_arr_add_true(cdoc, carr)
            sok = sarr.appendBool(true, in: d)
        case 2:
            cok = yyjson_mut_arr_add_false(cdoc, carr)
            sok = sarr.appendBool(false, in: d)
        case 3:
            let v = rng.chance(50)
            cok = yyjson_mut_arr_add_bool(cdoc, carr, v)
            sok = sarr.appendBool(v, in: d)
        case 4:
            let v = randomUInt(&rng)
            cok = yyjson_mut_arr_add_uint(cdoc, carr, v)
            sok = sarr.appendUnsignedInteger(v, in: d)
        case 5, 6:
            let v = Int64(bitPattern: randomUInt(&rng))
            cok = kind == 5 ? yyjson_mut_arr_add_sint(cdoc, carr, v) : yyjson_mut_arr_add_int(cdoc, carr, v)
            sok = sarr.appendInteger(v, in: d)
        case 7:
            let v = randomFloat(&rng)
            cok = yyjson_mut_arr_add_float(cdoc, carr, v)
            sok = sarr.appendReal(v, in: d)
        case 8, 9:
            let v = randomDouble(&rng)
            cok = kind == 8 ? yyjson_mut_arr_add_double(cdoc, carr, v) : yyjson_mut_arr_add_real(cdoc, carr, v)
            sok = sarr.appendReal(v, in: d)
        case 10, 11:
            let (p, n) = keep(24, allowNUL: kind == 11)
            cok = kind == 10 ? yyjson_mut_arr_add_str(cdoc, carr, cc(p)) : yyjson_mut_arr_add_strn(cdoc, carr, cc(p), n)
            sok = sarr.appendString(utf8NoCopy: Bytes(start: p, count: n), in: d)
        case 12, 13:
            let (p, n) = keep(24, allowNUL: kind == 13)
            cok = kind == 12 ? yyjson_mut_arr_add_strcpy(cdoc, carr, cc(p)) : yyjson_mut_arr_add_strncpy(cdoc, carr, cc(p), n)
            sok = sarr.appendString(utf8: Bytes(start: p, count: n), in: d)
        case 14:
            let text = randomText(&rng, 24)
            cok = yyjson_mut_arr_add_strncpy(cdoc, carr, cc(arena.keep(text)), text.utf8.count)
            sok = sarr.appendString(text, in: d)
        case 15:
            let lit = rng.pick(literalKeys)
            cok = yyjson_mut_arr_add_str(cdoc, carr, cstr(lit))
            sok = sarr.appendString(lit, in: d)
            if cok, literalNeedsNoEscape(lit), let last = asC(carr.pointee.uni.ptr) { last.pointee.tag |= 8 }
        case 16:
            let c = yyjson_mut_arr_add_arr(cdoc, carr)
            let s = sarr.appendArray(in: d)
            cok = c != nil
            sok = s != nil
            if let c, let s { arrays.append(HelperCtn(c: c, s: s.value)) }
        case 17:
            let c = yyjson_mut_arr_add_obj(cdoc, carr)
            let s = sarr.appendObject(in: d)
            cok = c != nil
            sok = s != nil
            if let c, let s { objects.append(HelperCtn(c: c, s: s.value)) }
        default:
            let (p, n) = keep(8, allowNUL: true)
            let cv = yyjson_mut_strn(cdoc, cc(p), n)
            let sv = sdoc.makeString(utf8NoCopy: Bytes(start: p, count: n))
            if (cv == nil) != (sv == nil) { fail("array op value creation: c \(cv != nil) swift \(sv != nil)"); return }
            guard let cv, let sv else { return }
            cok = yyjson_mut_arr_add_val(carr, cv)
            sarr.append(sv)
            sok = cok
        }
        checks += 1
        if cok != sok { fail("array op \(kind): c \(cok) swift \(sok)") }
    }

    mutating func keyOps() {
        for ctn in objects {
            if failed { return }
            guard let sobj = ctn.s.object else { continue }
            let cobj = ctn.c
            var keys: [(UnsafeMutablePointer<UInt8>, Int)] = []
            var iter = yyjson_mut_obj_iter_with(cobj)
            while let k = yyjson_mut_obj_iter_next(&iter) {
                guard let str = k.pointee.uni.str else { continue }
                keys.append((UnsafeMutableRawPointer(mutating: str).assumingMemoryBound(to: UInt8.self), Int(truncatingIfNeeded: k.pointee.tag >> 8)))
            }
            for _ in 0 ..< 1 + rng.below(5) {
                arm()
                let (p, n) = !keys.isEmpty && rng.chance(70) ? rng.pick(keys) : keep(6, allowNUL: true)
                let b = Bytes(start: p, count: n)
                checks += 1
                switch rng.below(6) {
                case 0:
                    if let d = sameTree(yyjson_mut_obj_getn(cobj, cc(p), n), sobj[utf8: b]) { fail("subscript(utf8:): \(d)") }
                case 1:
                    var ci = yyjson_mut_obj_iter_with(cobj)
                    var si = sobj.makeIterator()
                    for _ in 0 ..< 1 + rng.below(4) {
                        if rng.chance(40) {
                            let cn = yyjson_mut_obj_iter_next(&ci)
                            let sn = si.next()
                            if (cn == nil) != (sn == nil) { fail("iterator next nil mismatch"); break }
                        }
                        let (q, m) = !keys.isEmpty && rng.chance(80) ? rng.pick(keys) : keep(6, allowNUL: true)
                        if let d = sameTree(yyjson_mut_obj_iter_getn(&ci, cc(q), m), si.value(forUTF8Key: Bytes(start: q, count: m))) {
                            fail("Iterator.value(forUTF8Key:): \(d)")
                            break
                        }
                    }
                case 2:
                    let (q, m) = keep(10, allowNUL: true)
                    let cok = yyjson_mut_obj_rename_keyn(cdoc, cobj, cc(p), n, cc(q), m)
                    let sok = sobj.renameKey(utf8: b, to: Bytes(start: q, count: m), in: sdoc)
                    if cok != sok { fail("renameKey(utf8:to:in:): c \(cok) swift \(sok)") }
                case 3:
                    if let d = sameTree(yyjson_mut_obj_remove_keyn(cobj, cc(p), n), sobj.removeValue(forUTF8Key: b)) {
                        fail("removeValue(forUTF8Key:): \(d)")
                    }
                case 4:
                    let ck = yyjson_mut_strn(cdoc, cc(p), n)
                    let sk = sdoc.makeString(utf8NoCopy: b)
                    if (ck == nil) != (sk == nil) { fail("key creation: c \(ck != nil) swift \(sk != nil)"); break }
                    guard let ck, let sk else { break }
                    if let d = sameTree(yyjson_mut_obj_remove(cobj, ck), sobj.removeValue(forKey: sk)) {
                        fail("removeValue(forKey:): \(d)")
                    }
                default:
                    let text = randomText(&rng, 8)
                    let tp = arena.keep(text)
                    if let d = sameTree(yyjson_mut_obj_getn(cobj, cc(tp), text.utf8.count), sobj[text]) { fail("subscript(_:): \(d)") }
                }
                if failed { return }
            }
        }
    }

    mutating func run() {
        makeRoot()
        let ops = 1 + rng.below(strict ? 120 : 200)
        for _ in 0 ..< ops {
            if failed { return }
            arm()
            if !objects.isEmpty && (arrays.isEmpty || rng.chance(60)) {
                objectOp()
            } else {
                arrayOp()
            }
            if strict, !failed, let d = compareAllocators(calc, salc) { fail("after op: \(d)") }
        }
        if failed { return }
        checks += 1
        if let d = sameTree(yyjson_mut_doc_get_root(cdoc), sdoc.root) { fail("tree after adds: \(d)"); return }
        keyOps()
        if failed { return }
        checks += 1
        if let d = sameTree(yyjson_mut_doc_get_root(cdoc), sdoc.root) { fail("tree after key operations: \(d)"); return }
        if strict {
            checks += 2
            if let d = compareAllocators(calc, salc) { fail(d) }
            if let d = comparePools(cdoc, sdoc.spiPointer) { fail(d) }
        }
    }
}

func runAddHelperChecks(_ rounds: Int) {
    for i in 0 ..< rounds {
        guard var round = HelperRound(seed: 0xADD0_0000 &+ UInt64(i), strict: i % 2 == 0) else {
            report("helpers", 0, "document creation failed")
            continue
        }
        round.run()
        round.finish()
    }
}

private func buildStrings(_ rng: inout SplitMix64, _ arena: Arena, _ count: Int, allowNUL: Bool) -> [Bytes] {
    var out: [Bytes] = []
    for _ in 0 ..< count {
        let bytes = randomBytes(&rng, 16, allowNUL: allowNUL)
        out.append(Bytes(start: arena.keep(bytes), count: bytes.count))
    }
    return out
}

private func cPointers(_ strings: [Bytes]) -> [UnsafePointer<CChar>?] {
    strings.map { cc($0.baseAddress) }
}

func runBuilderChecks(_ rounds: Int) {
    for i in 0 ..< rounds {
        var rng = SplitMix64(state: 0xB111_0000 &+ UInt64(i))
        let name = "builders seed \(i)"
        let arena = Arena()
        let calc = TrackedAllocator()
        let salc = TrackedAllocator()
        var ca = calc.c
        guard let cdoc = yyjson_mut_doc_new(&ca), let sdoc = UnsafeMutableJSONDocument.make(allocator: salc.s) else {
            report(name, 0, "document creation failed")
            continue
        }
        for _ in 0 ..< 1 + rng.below(12) {
            if rng.chance(15) {
                let after = rng.below(3)
                let count = 1 + rng.below(2)
                calc.arm(after: after, count: count)
                salc.arm(after: after, count: count)
            }
            let mode = rng.below(8)
            let count = rng.chance(10) ? 0 : rng.below(40)
            var c: CMutVal?
            var s: UnsafeMutableJSONValue?
            checks += 1
            switch mode {
            case 0, 1:
                let strings = buildStrings(&rng, arena, count, allowNUL: true)
                var ptrs = cPointers(strings)
                var lens = strings.map(\.count)
                c = mode == 0 ? yyjson_mut_arr_with_strn(cdoc, &ptrs, &lens, count) : yyjson_mut_arr_with_strncpy(cdoc, &ptrs, &lens, count)
                s = strings.withUnsafeBufferPointer { mode == 0 ? sdoc.makeArray(utf8NoCopy: $0) : sdoc.makeArray(utf8: $0) }?.value
            case 2:
                let keys = buildStrings(&rng, arena, count, allowNUL: false)
                let vals = buildStrings(&rng, arena, count, allowNUL: false)
                var ckeys = cPointers(keys)
                var cvals = cPointers(vals)
                c = yyjson_mut_obj_with_str(cdoc, &ckeys, &cvals, count)
                var pairs: [(key: Bytes, value: Bytes)] = []
                for j in 0 ..< count { pairs.append((key: keys[j], value: vals[j])) }
                s = pairs.withUnsafeBufferPointer { sdoc.makeObject(utf8NoCopy: $0) }?.value
            case 3:
                let bytes = randomBytes(&rng, 24, allowNUL: true)
                let p = arena.keep(bytes)
                c = yyjson_mut_rawncpy(cdoc, cc(p), bytes.count)
                s = sdoc.makeRaw(utf8: Bytes(start: p, count: bytes.count))
            case 4, 5:
                let cv = yyjson_mut_uint(cdoc, 7)
                let sv = sdoc.makeUnsignedInteger(7)
                if (cv == nil) != (sv == nil) { report(name, 0, "value creation: c \(cv != nil) swift \(sv != nil)") }
                guard let cv, let sv else { break }
                var cok = false
                var sok = false
                if mode == 4 {
                    let bytes = randomBytes(&rng, 24, allowNUL: true)
                    let p = arena.keep(bytes)
                    cok = yyjson_mut_set_strncpy(cv, cc(p), bytes.count, cdoc)
                    sok = sv.set(utf8: Bytes(start: p, count: bytes.count), in: sdoc)
                } else {
                    let text = randomText(&rng, 24)
                    cok = yyjson_mut_set_strncpy(cv, cc(arena.keep(text)), text.utf8.count, cdoc)
                    sok = sv.set(text, in: sdoc)
                }
                if cok != sok { report(name, 0, "copying setter: c \(cok) swift \(sok)") }
                c = cv
                s = sv
            case 6:
                let u = randomUInt(&rng)
                let d = randomDouble(&rng)
                let cu = yyjson_mut_uint(cdoc, u)
                let ci = yyjson_mut_sint(cdoc, Int64(bitPattern: u))
                let cr = yyjson_mut_real(cdoc, d)
                let su = sdoc.makeUnsignedInteger(u)
                let si = sdoc.makeInteger(Int64(bitPattern: u))
                let sr = sdoc.makeReal(d)
                if (cu == nil) != (su == nil) || (ci == nil) != (si == nil) || (cr == nil) != (sr == nil) {
                    report(name, 0, "number creation nil mismatch")
                }
                if let cu, let su, unsafe_yyjson_get_uint(cu) != su.uncheckedUInt64 { report(name, 0, "uncheckedUInt64") }
                if let ci, let si, unsafe_yyjson_get_sint(ci) != si.uncheckedInt64 { report(name, 0, "uncheckedInt64") }
                if let cr, let sr, unsafe_yyjson_get_real(cr).bitPattern != sr.uncheckedReal.bitPattern { report(name, 0, "uncheckedReal") }
                if let cu, let su, unsafe_yyjson_get_sint(cu) != su.uncheckedInt64 { report(name, 0, "uncheckedInt64 of an unsigned value") }
                if let ci, let si, unsafe_yyjson_get_uint(ci) != si.uncheckedUInt64 { report(name, 0, "uncheckedUInt64 of a signed value") }
                c = cr
                s = sr
            default:
                let lit = rng.pick(literalKeys)
                c = yyjson_mut_str(cdoc, cstr(lit))
                s = sdoc.makeString(lit)
                if let c, literalNeedsNoEscape(lit) { c.pointee.tag |= 8 }
            }
            if let d = sameTree(c, s) { report(name, 0, "mode \(mode) count \(count): \(d)") }
            if let d = compareAllocators(calc, salc) { report(name, 0, "mode \(mode) count \(count): \(d)") }
        }
        checks += 1
        if let d = comparePools(cdoc, sdoc.spiPointer) { report(name, 0, d) }
        yyjson_mut_doc_free(cdoc)
        sdoc.free()
        arena.release()
    }
}

private func valueOffset(_ root: CVal?, _ val: CVal?) -> Int? {
    guard let root, let val else { return nil }
    return val - root
}

private func valueOffset(_ root: UnsafeJSONValue, _ val: UnsafeJSONValue?) -> Int? {
    guard let val else { return nil }
    return (Int(bitPattern: val.spiPointer) - Int(bitPattern: root.spiPointer)) / MemoryLayout<yyjson_val>.stride
}

private func errorMatches(_ c: yyjson_ptr_err, _ s: JSONPointerError?) -> String? {
    guard let s else { return "swift did not throw, c error \(snapshot(c))" }
    let cs = snapshot(c)
    if cs.code != s.code.rawValue || cs.pos != s.position || cs.msg != s.message {
        return "error c \(cs) != swift (code \(s.code.rawValue), pos \(s.position), \"\(s.message)\")"
    }
    return nil
}

func runTypedPointerChecks(_ inputs: [(String, [UInt8])]) {
    var rng = SplitMix64(state: 0x7E57_0001)
    for (name, bytes) in inputs {
        guard let pair = parseBoth(bytes) else { continue }
        defer { pair.free() }
        let arena = Arena()
        defer { arena.release() }
        let croot = pair.croot
        let sroot = pair.s.root
        let label = "typed pointer \(name)"
        for round in 0 ..< 24 {
            var path = round == 0 ? [] : walkImmutablePath(croot, &rng, stopChance: 15)
            if rng.chance(30) { mutatePath(&path, &rng) }
            let p = arena.keep(path)
            let n = path.count
            let buf = Bytes(start: n == 0 && rng.chance(50) ? nil : p, count: n)
            checks += 4

            let cv = yyjson_ptr_getn(croot, cc(p), n)
            if valueOffset(croot, cv) != valueOffset(sroot, sroot.value(atUTF8Pointer: buf)) {
                report(label, 0, "value(atUTF8Pointer:) differs for \(path)")
            }
            if valueOffset(croot, yyjson_doc_ptr_getn(pair.c, cc(p), n)) != valueOffset(sroot, pair.s.value(atUTF8Pointer: buf)) {
                report(label, 0, "document value(atUTF8Pointer:) differs for \(path)")
            }

            var cerr = sentinelCPtrErr()
            let cx = yyjson_ptr_getx(croot, cc(p), n, &cerr)
            do {
                let sx = try sroot.resolve(utf8Pointer: buf)
                if valueOffset(croot, cx) != valueOffset(sroot, sx) { report(label, 0, "resolve(utf8Pointer:) differs for \(path)") }
            } catch {
                if cx != nil {
                    report(label, 0, "resolve(utf8Pointer:) threw but c found a value for \(path)")
                } else if let d = errorMatches(cerr, error) {
                    report(label, 0, "resolve(utf8Pointer:) \(path): \(d)")
                }
            }
            cerr = sentinelCPtrErr()
            let cdx = yyjson_doc_ptr_getx(pair.c, cc(p), n, &cerr)
            do {
                let sx = try pair.s.resolve(utf8Pointer: buf)
                if valueOffset(croot, cdx) != valueOffset(sroot, sx) { report(label, 0, "document resolve(utf8Pointer:) differs for \(path)") }
            } catch {
                if cdx != nil {
                    report(label, 0, "document resolve(utf8Pointer:) threw but c found a value for \(path)")
                } else if let d = errorMatches(cerr, error) {
                    report(label, 0, "document resolve(utf8Pointer:) \(path): \(d)")
                }
            }

            guard !path.contains(0), let text = String(bytes: path, encoding: .utf8) else { continue }
            checks += 7
            let cp = cc(p)
            var b = false
            let bok = yyjson_ptr_get_bool(croot, cp, &b)
            if sroot.bool(atPointer: text) != (bok ? b : nil) { report(label, 0, "bool(atPointer:) differs for \(text)") }
            var u: UInt64 = 0
            let uok = yyjson_ptr_get_uint(croot, cp, &u)
            if sroot.uint64(atPointer: text) != (uok ? u : nil) { report(label, 0, "uint64(atPointer:) differs for \(text)") }
            var i: Int64 = 0
            let iok = yyjson_ptr_get_sint(croot, cp, &i)
            if sroot.int64(atPointer: text) != (iok ? i : nil) { report(label, 0, "int64(atPointer:) differs for \(text)") }
            var r = 0.0
            let rok = yyjson_ptr_get_real(croot, cp, &r)
            if sroot.real(atPointer: text)?.bitPattern != (rok ? r.bitPattern : nil) { report(label, 0, "real(atPointer:) differs for \(text)") }
            var num = 0.0
            let nok = yyjson_ptr_get_num(croot, cp, &num)
            if sroot.double(atPointer: text)?.bitPattern != (nok ? num.bitPattern : nil) {
                report(label, 0, "double(atPointer:) differs for \(text)")
            }
            var str: UnsafePointer<CChar>?
            let sok = yyjson_ptr_get_str(croot, cp, &str)
            let sutf8 = sroot.utf8(atPointer: text)
            let sstring = sroot.string(atPointer: text)
            if sok, let str {
                let len = yyjson_get_len(yyjson_ptr_get(croot, cp))
                let expected = UnsafeRawBufferPointer(start: str, count: len)
                if let sutf8 {
                    if sutf8.count != len || (len > 0 && memcmp(sutf8.baseAddress!, str, len) != 0) {
                        report(label, 0, "utf8(atPointer:) bytes differ for \(text)")
                    }
                } else {
                    report(label, 0, "utf8(atPointer:) is nil but c found a string for \(text)")
                }
                if sstring != String(decoding: expected, as: UTF8.self) { report(label, 0, "string(atPointer:) differs for \(text)") }
            } else if sutf8 != nil || sstring != nil {
                report(label, 0, "string getters found a value but c did not for \(text)")
            }
            if valueOffset(croot, yyjson_ptr_get(croot, cp)) != valueOffset(sroot, sroot.value(atPointer: text)) {
                report(label, 0, "value(atPointer:) differs for \(text)")
            }
        }
    }
}

private func contextMatches(_ c: yyjson_ptr_ctx, _ s: UnsafeJSONPointerContext) -> String? {
    if let d = sameTree(c.ctn, s.container) { return "context container: \(d)" }
    if let d = sameTree(c.pre, s.previous) { return "context previous: \(d)" }
    if let d = sameTree(c.old, s.removed) { return "context removed: \(d)" }
    return nil
}

func runPointerWrapperChecks(_ inputs: [(String, [UInt8])]) {
    var rng = SplitMix64(state: 0x7E57_0002)
    for (name, bytes) in inputs {
        guard let pair = parseBoth(bytes) else { continue }
        defer { pair.free() }
        if pair.count > 4000 { continue }
        guard let cm = yyjson_doc_mut_copy(pair.c, nil), let sm = UnsafeMutableJSONDocument.make(copying: pair.s) else {
            report(name, 0, "mutable copy failed")
            continue
        }
        let arena = Arena()
        defer {
            yyjson_mut_doc_free(cm)
            sm.free()
            arena.release()
        }
        let label = "pointer wrappers \(name)"
        for _ in 0 ..< 16 {
            let croot = yyjson_mut_doc_get_root(cm)
            let sroot = sm.root
            if (croot == nil) != (sroot == nil) { report(label, 0, "root nil mismatch"); break }
            let op = rng.below(5)
            let walk = walkMutPath(croot, &rng)
            var path = op == 1 || (op == 2 && rng.chance(50)) ? extendPathForAdd(walk, &rng) : walk.bytes
            if rng.chance(20) { mutatePath(&path, &rng) }
            let p = arena.keep(path)
            let n = path.count
            let buf = Bytes(start: p, count: n)
            let docLevel = croot == nil || rng.chance(50)
            let useContext = rng.chance(60)
            let createParents = rng.chance(60)
            let vraw = randomBytes(&rng, 6, allowNUL: true)
            let vp = arena.keep(vraw)
            let vbytes = Bytes(start: vp, count: vraw.count)
            let cnew = op == 2 && rng.chance(20) ? nil : yyjson_mut_strn(cm, cc(vp), vbytes.count)
            let snew = cnew == nil ? nil : sm.makeString(utf8NoCopy: vbytes)
            var cctx = yyjson_ptr_ctx(ctn: nil, pre: nil, old: nil)
            var sctx = UnsafeJSONPointerContext()
            var cerr = sentinelCPtrErr()
            var cres: CMutVal?
            var sres: UnsafeMutableJSONValue?
            var cok = false
            var sok = false
            var serr: JSONPointerError?
            var checkError = true
            withUnsafeMutablePointer(to: &cctx) { cctxAll in
                withUnsafeMutablePointer(to: &sctx) { sctxAll in
                    let cc0 = useContext ? cctxAll : nil
                    let sc0 = useContext ? sctxAll : nil
                    do {
                        switch op {
                        case 0:
                            cres = docLevel ? yyjson_mut_doc_ptr_getx(cm, cc(p), n, cc0, &cerr) : yyjson_mut_ptr_getx(croot, cc(p), n, cc0, &cerr)
                            cok = cres != nil
                            if rng.chance(50) {
                                sres = try (docLevel ? sm.resolve(utf8Pointer: buf, context: sc0) : sroot!.resolve(utf8Pointer: buf, context: sc0))
                                sok = true
                            } else {
                                sres = docLevel ? sm.value(atUTF8Pointer: buf, context: sc0) : sroot!.value(atUTF8Pointer: buf, context: sc0)
                                sok = sres != nil
                                checkError = false
                            }
                        case 1:
                            guard let cnew, let snew else { break }
                            cok = docLevel
                                ? yyjson_mut_doc_ptr_addx(cm, cc(p), n, cnew, createParents, cc0, &cerr)
                                : yyjson_mut_ptr_addx(croot, cc(p), n, cnew, cm, createParents, cc0, &cerr)
                            if docLevel {
                                try sm.add(snew, atUTF8Pointer: buf, createParents: createParents, context: sc0)
                            } else {
                                try sroot!.add(snew, atUTF8Pointer: buf, in: sm, createParents: createParents, context: sc0)
                            }
                            sok = true
                        case 2:
                            cok = docLevel
                                ? yyjson_mut_doc_ptr_setx(cm, cc(p), n, cnew, createParents, cc0, &cerr)
                                : yyjson_mut_ptr_setx(croot, cc(p), n, cnew, cm, createParents, cc0, &cerr)
                            if docLevel {
                                try sm.set(snew, atUTF8Pointer: buf, createParents: createParents, context: sc0)
                            } else {
                                try sroot!.set(snew, atUTF8Pointer: buf, in: sm, createParents: createParents, context: sc0)
                            }
                            sok = true
                        case 3:
                            guard let cnew, let snew else { break }
                            cres = docLevel ? yyjson_mut_doc_ptr_replacex(cm, cc(p), n, cnew, cc0, &cerr) : yyjson_mut_ptr_replacex(croot, cc(p), n, cnew, cc0, &cerr)
                            cok = cres != nil
                            sres = try (docLevel
                                ? sm.replace(atUTF8Pointer: buf, with: snew, context: sc0)
                                : sroot!.replace(atUTF8Pointer: buf, with: snew, context: sc0))
                            sok = true
                        default:
                            cres = docLevel ? yyjson_mut_doc_ptr_removex(cm, cc(p), n, cc0, &cerr) : yyjson_mut_ptr_removex(croot, cc(p), n, cc0, &cerr)
                            cok = cres != nil
                            sres = try (docLevel ? sm.remove(atUTF8Pointer: buf, context: sc0) : sroot!.remove(atUTF8Pointer: buf, context: sc0))
                            sok = true
                        }
                    } catch {
                        serr = error as? JSONPointerError
                    }
                }
            }
            checks += 4
            let what = "op \(op) doc \(docLevel) ctx \(useContext) path \(path)"
            if cok != sok { report(label, 0, "\(what): c \(cok) swift \(sok) c error \(snapshot(cerr))"); break }
            if !cok, checkError, let d = errorMatches(cerr, serr) { report(label, 0, "\(what): \(d)") }
            if let d = sameTree(cres, sres) { report(label, 0, "\(what): result \(d)"); break }
            if useContext, let d = contextMatches(cctx, sctx) { report(label, 0, "\(what): \(d)"); break }
            if let d = sameTree(yyjson_mut_doc_get_root(cm), sm.root) { report(label, 0, "\(what): tree \(d)"); break }

            guard useContext, op == 0, cok, rng.chance(60) else { continue }
            checks += 2
            let kbytes = randomBytes(&rng, 5, allowNUL: false)
            let kp = arena.keep(kbytes)
            var ctxOK = (c: false, s: false)
            let ctxOp = rng.below(3)
            switch ctxOp {
            case 0:
                let withKey = rng.chance(70)
                let ck = withKey ? yyjson_mut_strn(cm, cc(kp), kbytes.count) : nil
                let sk = withKey ? sm.makeString(utf8NoCopy: Bytes(start: kp, count: kbytes.count)) : nil
                guard let cv = yyjson_mut_uint(cm, 42), let sv = sm.makeUnsignedInteger(42) else { continue }
                ctxOK = (yyjson_ptr_ctx_append(&cctx, ck, cv), sctx.append(key: sk, value: sv))
            case 1:
                guard let cv = yyjson_mut_uint(cm, 43), let sv = sm.makeUnsignedInteger(43) else { continue }
                ctxOK = (yyjson_ptr_ctx_replace(&cctx, cv), sctx.replace(with: sv))
            default:
                ctxOK = (yyjson_ptr_ctx_remove(&cctx), sctx.remove())
            }
            if ctxOK.c != ctxOK.s { report(label, 0, "\(what): context op \(ctxOp): c \(ctxOK.c) swift \(ctxOK.s)"); break }
            if let d = contextMatches(cctx, sctx) { report(label, 0, "\(what): after context op \(ctxOp): \(d)"); break }
            if let d = sameTree(yyjson_mut_doc_get_root(cm), sm.root) { report(label, 0, "\(what): tree after context op \(ctxOp): \(d)"); break }
        }
    }
}

func runWriteNumberChecks(_ rounds: Int) {
    var rng = SplitMix64(state: 0x7E57_0003)
    guard let cdoc = yyjson_mut_doc_new(nil), let sdoc = UnsafeMutableJSONDocument.make() else {
        report("writeNumber", 0, "document creation failed")
        return
    }
    defer {
        yyjson_mut_doc_free(cdoc)
        sdoc.free()
    }
    let cbuf = UnsafeMutablePointer<CChar>.allocate(capacity: 64)
    let sbuf = UnsafeMutableRawBufferPointer.allocate(byteCount: 64, alignment: 8)
    defer {
        cbuf.deallocate()
        sbuf.deallocate()
    }
    let edges: [UInt64] = [0, 1, 9, 10, 99, 1 << 31, 1 << 32, 1 << 53, UInt64(Int64.max), UInt64(Int64.max) + 1, .max, 9_999_999_999_999_999_999, 10_000_000_000_000_000_000]
    for i in 0 ..< rounds {
        let kind = i % 4
        var cv: CMutVal?
        var sv: UnsafeMutableJSONValue?
        var needed = 21
        switch kind {
        case 0:
            let u = i / 4 < edges.count ? edges[i / 4] : randomUInt(&rng)
            cv = yyjson_mut_uint(cdoc, u)
            sv = sdoc.makeUnsignedInteger(u)
        case 1:
            let v = i / 4 < edges.count ? Int64(bitPattern: edges[i / 4]) : Int64(bitPattern: rng.next())
            cv = yyjson_mut_sint(cdoc, v)
            sv = sdoc.makeInteger(v)
        case 2:
            let d = randomDouble(&rng)
            cv = yyjson_mut_real(cdoc, d)
            sv = sdoc.makeReal(d)
            needed = 40
        default:
            let f = randomFloat(&rng)
            cv = yyjson_mut_float(cdoc, f)
            sv = sdoc.makeReal(f)
            needed = 40
        }
        guard let cv, let sv else {
            report("writeNumber", 0, "value creation failed")
            return
        }
        checks += 3
        memset(cbuf, 0x55, 64)
        memset(sbuf.baseAddress!, 0x55, 64)
        let cend = yyjson_mut_write_number(cv, cbuf)
        let exact = UnsafeMutableRawBufferPointer(rebasing: sbuf[0 ..< needed])
        let slen = sv.writeNumber(into: exact)
        let short = UnsafeMutableRawBufferPointer(rebasing: sbuf[0 ..< needed - 1])
        guard let cend, let slen else {
            if (cend == nil) != (slen == nil) { report("writeNumber", 0, "kind \(kind): nil mismatch (c \(cend != nil), swift \(slen != nil))") }
            continue
        }
        let clen = cend - cbuf
        if clen != slen || memcmp(cbuf, sbuf.baseAddress!, clen + 1) != 0 {
            report("writeNumber", 0, "kind \(kind): text differs, c length \(clen) swift length \(slen)")
        }
        for j in needed ..< 64 where sbuf[j] != 0x55 {
            report("writeNumber", 0, "kind \(kind): wrote past the first \(needed) bytes")
            break
        }
        if sv.writeNumber(into: short) != nil { report("writeNumber", 0, "kind \(kind): accepted a buffer of \(needed - 1) bytes") }
    }
}

func runTagConstantChecks() {
    guard let doc = yyjson_mut_doc_new(nil), let val = yyjson_mut_null(doc) else {
        report("tag constants", 0, "document creation failed")
        return
    }
    defer { yyjson_mut_doc_free(doc) }
    for tag in 0 ... 255 {
        checks += 1
        let byte = UInt8(tag)
        val.pointee.tag = (0x1234_5600 as UInt64) | UInt64(byte)
        if UInt8(truncatingIfNeeded: yyjson_mut_get_type(val)) != byte & JSONTag.typeMask
            || UInt8(truncatingIfNeeded: yyjson_mut_get_subtype(val)) != byte & JSONTag.subtypeMask
            || yyjson_mut_get_tag(val) != byte & JSONTag.mask
            || yyjson_mut_get_len(val) != Int((0x1234_5600 as UInt64) >> UInt64(JSONTag.bitCount)) {
            report("tag constants", 0, "tag \(tag) is split differently")
        }
    }
    checks += 5
    if JSONTag.typeMask.nonzeroBitCount != JSONTag.typeBitCount || JSONTag.subtypeMask.nonzeroBitCount != JSONTag.subtypeBitCount
        || JSONTag.reservedMask.nonzeroBitCount != JSONTag.reservedBitCount || JSONTag.mask.nonzeroBitCount != JSONTag.bitCount {
        report("tag constants", 0, "bit counts do not match the masks")
    }
    if JSONTag.typeMask | JSONTag.subtypeMask | JSONTag.reservedMask != JSONTag.mask || JSONTag.typeMask & JSONTag.subtypeMask != 0
        || JSONTag.reservedMask & (JSONTag.typeMask | JSONTag.subtypeMask) != 0 {
        report("tag constants", 0, "masks do not partition the tag")
    }
    if JSONTag.typeBitCount + JSONTag.subtypeBitCount + JSONTag.reservedBitCount != JSONTag.bitCount {
        report("tag constants", 0, "bit counts do not add up")
    }
    if Int(YYJSON_WRITE_FP_FLAG_BITS) != JSONWriteOptions.realNumberFormatBitCount {
        report("tag constants", 0, "YYJSON_WRITE_FP_FLAG_BITS \(YYJSON_WRITE_FP_FLAG_BITS) != \(JSONWriteOptions.realNumberFormatBitCount)")
    }
    if Int(YYJSON_WRITE_FP_PREC_BITS) != JSONWriteOptions.fixedPrecisionBitCount {
        report("tag constants", 0, "YYJSON_WRITE_FP_PREC_BITS \(YYJSON_WRITE_FP_PREC_BITS) != \(JSONWriteOptions.fixedPrecisionBitCount)")
    }
}
