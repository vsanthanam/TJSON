import CYYJSON
import Foundation
@_spi(Testing) import TJSON

private typealias Bytes = UnsafeBufferPointer<UInt8>

private protocol ValueFacts {
    var type: JSONType { get }
    var subtype: JSONSubtype { get }
    var tag: UInt8 { get }
    var typeDescription: String { get }
    var isRaw: Bool { get }
    var isNull: Bool { get }
    var isTrue: Bool { get }
    var isFalse: Bool { get }
    var isBool: Bool { get }
    var isUnsignedInteger: Bool { get }
    var isSignedInteger: Bool { get }
    var isInteger: Bool { get }
    var isReal: Bool { get }
    var isNumber: Bool { get }
    var isString: Bool { get }
    var isArray: Bool { get }
    var isObject: Bool { get }
    var isContainer: Bool { get }
    var bool: Bool? { get }
    var uint64: UInt64? { get }
    var int64: Int64? { get }
    var int: Int? { get }
    var real: Double? { get }
    var double: Double? { get }
    var count: Int { get }
    var utf8: UnsafeBufferPointer<UInt8>? { get }
    var string: String? { get }
    var rawUTF8: UnsafeBufferPointer<UInt8>? { get }
    var rawString: String? { get }
    var uncheckedUInt64: UInt64 { get }
    var uncheckedInt64: Int64 { get }
    var uncheckedReal: Double { get }
    func equals(utf8: UnsafeBufferPointer<UInt8>) -> Bool
    func equals(_ string: String) -> Bool
}

extension UnsafeJSONValue: ValueFacts {}
extension UnsafeMutableJSONValue: ValueFacts {}

private struct Facts: Equatable {
    var type: UInt8 = 0
    var subtype: UInt8 = 0
    var tag: UInt8 = 0
    var desc = ""
    var preds: [Bool] = []
    var bool: Bool?
    var uint: UInt64?
    var sint: Int64?
    var int: Int?
    var real: UInt64?
    var num: UInt64?
    var len = 0
    var str: [UInt8]?
    var text: String?
    var raw: [UInt8]?
    var rawText: String?
    var bits: UInt64 = 0
    var equalsOwn = false
    var equalsOther = false
    var equalsText = false

    func difference(from other: Facts) -> String {
        let mine = Mirror(reflecting: self).children.map { ($0.label ?? "?", "\($0.value)") }
        let theirs = Mirror(reflecting: other).children.map { "\($0.value)" }
        for (index, field) in mine.enumerated() where field.1 != theirs[index] {
            return "\(field.0): c \(field.1.prefix(80)) != swift \(theirs[index].prefix(80))"
        }
        return "facts differ"
    }
}

private func probe(_ str: UnsafePointer<CChar>?, _ len: Int) -> [UInt8] {
    guard let str else { return [0x78] }
    return Array(UnsafeRawBufferPointer(start: str, count: len))
}

private func applyRanges(_ facts: inout Facts, isUInt: Bool, isSInt: Bool, bits: UInt64) {
    if isUInt {
        facts.uint = bits
        facts.sint = bits <= UInt64(Int64.max) ? Int64(bits) : nil
    } else if isSInt {
        let value = Int64(bitPattern: bits)
        facts.sint = value
        facts.uint = value >= 0 ? UInt64(value) : nil
    }
    facts.int = facts.sint.flatMap { Int(exactly: $0) }
}

private func cFacts(_ c: CVal) -> Facts {
    var f = Facts()
    f.type = yyjson_get_type(c)
    f.subtype = yyjson_get_subtype(c)
    f.tag = yyjson_get_tag(c)
    f.desc = String(cString: yyjson_get_type_desc(c))
    f.preds = [
        yyjson_is_raw(c), yyjson_is_null(c), yyjson_is_true(c), yyjson_is_false(c), yyjson_is_bool(c), yyjson_is_uint(c),
        yyjson_is_sint(c), yyjson_is_int(c), yyjson_is_real(c), yyjson_is_num(c), yyjson_is_str(c), yyjson_is_arr(c),
        yyjson_is_obj(c), yyjson_is_ctn(c),
    ]
    f.bool = yyjson_is_bool(c) ? yyjson_get_bool(c) : nil
    applyRanges(&f, isUInt: yyjson_is_uint(c), isSInt: yyjson_is_sint(c), bits: yyjson_get_uint(c))
    f.real = yyjson_is_real(c) ? yyjson_get_real(c).bitPattern : nil
    f.num = yyjson_is_num(c) ? yyjson_get_num(c).bitPattern : nil
    f.len = yyjson_get_len(c)
    if let str = yyjson_get_str(c) {
        let bytes = Array(UnsafeRawBufferPointer(start: str, count: f.len))
        f.str = bytes
        f.text = String(decoding: bytes, as: UTF8.self)
    }
    if let raw = yyjson_get_raw(c) {
        let bytes = Array(UnsafeRawBufferPointer(start: raw, count: f.len))
        f.raw = bytes
        f.rawText = String(decoding: bytes, as: UTF8.self)
    }
    f.bits = yyjson_is_num(c) ? unsafe_yyjson_get_uint(c) : 0
    let own = probe(yyjson_get_str(c), f.len)
    let other = own + [0x21]
    f.equalsOwn = own.withUnsafeBufferPointer { yyjson_equals_strn(c, cc($0.baseAddress), $0.count) }
    f.equalsOther = other.withUnsafeBufferPointer { yyjson_equals_strn(c, cc($0.baseAddress), $0.count) }
    let text = Array(String(decoding: own, as: UTF8.self).utf8)
    f.equalsText = text.withUnsafeBufferPointer { yyjson_equals_strn(c, cc($0.baseAddress), $0.count) }
    return f
}

private func cFacts(_ c: CMutVal) -> Facts {
    var f = Facts()
    f.type = yyjson_mut_get_type(c)
    f.subtype = yyjson_mut_get_subtype(c)
    f.tag = yyjson_mut_get_tag(c)
    f.desc = String(cString: yyjson_mut_get_type_desc(c))
    f.preds = [
        yyjson_mut_is_raw(c), yyjson_mut_is_null(c), yyjson_mut_is_true(c), yyjson_mut_is_false(c), yyjson_mut_is_bool(c),
        yyjson_mut_is_uint(c), yyjson_mut_is_sint(c), yyjson_mut_is_int(c), yyjson_mut_is_real(c), yyjson_mut_is_num(c),
        yyjson_mut_is_str(c), yyjson_mut_is_arr(c), yyjson_mut_is_obj(c), yyjson_mut_is_ctn(c),
    ]
    f.bool = yyjson_mut_is_bool(c) ? yyjson_mut_get_bool(c) : nil
    applyRanges(&f, isUInt: yyjson_mut_is_uint(c), isSInt: yyjson_mut_is_sint(c), bits: yyjson_mut_get_uint(c))
    f.real = yyjson_mut_is_real(c) ? yyjson_mut_get_real(c).bitPattern : nil
    f.num = yyjson_mut_is_num(c) ? yyjson_mut_get_num(c).bitPattern : nil
    f.len = yyjson_mut_get_len(c)
    if let str = yyjson_mut_get_str(c) {
        let bytes = Array(UnsafeRawBufferPointer(start: str, count: f.len))
        f.str = bytes
        f.text = String(decoding: bytes, as: UTF8.self)
    }
    if let raw = yyjson_mut_get_raw(c) {
        let bytes = Array(UnsafeRawBufferPointer(start: raw, count: f.len))
        f.raw = bytes
        f.rawText = String(decoding: bytes, as: UTF8.self)
    }
    f.bits = yyjson_mut_is_num(c) ? unsafe_yyjson_get_uint(c) : 0
    let own = probe(yyjson_mut_get_str(c), f.len)
    let other = own + [0x21]
    f.equalsOwn = own.withUnsafeBufferPointer { yyjson_mut_equals_strn(c, cc($0.baseAddress), $0.count) }
    f.equalsOther = other.withUnsafeBufferPointer { yyjson_mut_equals_strn(c, cc($0.baseAddress), $0.count) }
    let text = Array(String(decoding: own, as: UTF8.self).utf8)
    f.equalsText = text.withUnsafeBufferPointer { yyjson_mut_equals_strn(c, cc($0.baseAddress), $0.count) }
    return f
}

private func sFacts(_ s: some ValueFacts) -> Facts {
    var f = Facts()
    f.type = s.type.rawValue
    f.subtype = s.subtype.rawValue
    f.tag = s.tag
    f.desc = s.typeDescription
    f.preds = [
        s.isRaw, s.isNull, s.isTrue, s.isFalse, s.isBool, s.isUnsignedInteger, s.isSignedInteger, s.isInteger, s.isReal, s.isNumber,
        s.isString, s.isArray, s.isObject, s.isContainer,
    ]
    f.bool = s.bool
    f.uint = s.uint64
    f.sint = s.int64
    f.int = s.int
    f.real = s.real?.bitPattern
    f.num = s.double?.bitPattern
    f.len = s.count
    f.str = s.utf8.map { Array($0) }
    f.text = s.string
    f.raw = s.rawUTF8.map { Array($0) }
    f.rawText = s.rawString
    f.bits = s.isNumber ? s.uncheckedUInt64 : 0
    if s.isNumber, s.uncheckedInt64 != Int64(bitPattern: f.bits) || s.uncheckedReal.bitPattern != f.bits { f.bits = ~f.bits }
    let own = f.str ?? [0x78]
    let other = own + [0x21]
    f.equalsOwn = own.withUnsafeBufferPointer { s.equals(utf8: $0) }
    f.equalsOther = other.withUnsafeBufferPointer { s.equals(utf8: $0) }
    f.equalsText = s.equals(String(decoding: own, as: UTF8.self))
    return f
}

private struct Sweep {
    let name: String
    var budget: Int
    var croot: CVal?
    var sroot: UnsafeJSONValue?
    var registry: Registry?
    var scalars: [(CVal, UnsafeJSONValue)] = []
    var mutScalars: [(CMutVal, UnsafeMutableJSONValue)] = []
    var failed = false

    mutating func fail(_ what: String) {
        if !failed { report(name, 0, what) }
        failed = true
    }

    func same(_ c: CVal?, _ s: UnsafeJSONValue?) -> Bool {
        guard let c else { return s == nil }
        guard let s, let croot, let sroot else { return false }
        return c - croot == (Int(bitPattern: s.spiPointer) - Int(bitPattern: sroot.spiPointer)) / MemoryLayout<yyjson_val>.stride
    }

    func same(_ c: CMutVal?, _ s: UnsafeMutableJSONValue?) -> Bool {
        registry?.matches(c, s?.spiPointer) ?? false
    }

    mutating func visit(_ c: CVal, _ s: UnsafeJSONValue) {
        if failed || budget <= 0 { return }
        budget -= 1
        checks += 1
        let cf = cFacts(c)
        let sf = sFacts(s)
        if cf != sf { fail("immutable value: \(cf.difference(from: sf))"); return }
        if yyjson_is_arr(c) {
            guard let sarr = s.array else { fail("array accessor is nil"); return }
            let len = yyjson_arr_size(c)
            if len != sarr.count || !same(yyjson_arr_get_first(c), sarr.first) || !same(yyjson_arr_get_last(c), sarr.last) {
                fail("array count, first or last differs")
                return
            }
            for index in [0, len / 2, len - 1, len, len + 1, -1] where !same(yyjson_arr_get(c, index), sarr[index]) {
                fail("array subscript \(index) differs")
                return
            }
            var ci = yyjson_arr_iter_with(c)
            var si = sarr.makeIterator()
            while true {
                if yyjson_arr_iter_has_next(&ci) != si.hasNext { fail("array iterator hasNext differs"); return }
                let cv = yyjson_arr_iter_next(&ci)
                let sv = si.next()
                if !same(cv, sv) { fail("array iterator element differs"); return }
                guard let cv, let sv else { break }
                visit(cv, sv)
            }
        } else if yyjson_is_obj(c) {
            guard let sobj = s.object else { fail("object accessor is nil"); return }
            if yyjson_obj_size(c) != sobj.count { fail("object count differs"); return }
            var ci = yyjson_obj_iter_with(c)
            var si = sobj.makeIterator()
            while true {
                if yyjson_obj_iter_has_next(&ci) != si.hasNext { fail("object iterator hasNext differs"); return }
                let ck = yyjson_obj_iter_next(&ci)
                let pair = si.next()
                if !same(ck, pair?.0) { fail("object iterator key differs"); return }
                guard let ck, let pair else { break }
                let cv = yyjson_obj_iter_get_val(ck)
                if !same(cv, pair.1) { fail("object iterator value differs"); return }
                let klen = yyjson_get_len(ck)
                let kp = UnsafeRawPointer(yyjson_get_str(ck))?.assumingMemoryBound(to: UInt8.self)
                if !same(yyjson_obj_getn(c, yyjson_get_str(ck), klen), sobj[utf8: Bytes(start: kp, count: klen)]) {
                    fail("object subscript(utf8:) differs")
                    return
                }
                visit(ck, pair.0)
                if let cv { visit(cv, pair.1) }
            }
        } else if scalars.count < 4096 {
            scalars.append((c, s))
        }
    }

    mutating func visit(_ c: CMutVal, _ s: UnsafeMutableJSONValue, isKey: Bool = false) {
        if failed || budget <= 0 { return }
        budget -= 1
        checks += 1
        let cf = cFacts(c)
        let sf = sFacts(s)
        if cf != sf { fail("mutable value: \(cf.difference(from: sf))"); return }
        if yyjson_mut_is_arr(c) {
            guard let sarr = s.array else { fail("mutable array accessor is nil"); return }
            let len = yyjson_mut_arr_size(c)
            if len != sarr.count || !same(yyjson_mut_arr_get_first(c), sarr.first) || !same(yyjson_mut_arr_get_last(c), sarr.last) {
                fail("mutable array count, first or last differs")
                return
            }
            for index in [0, len / 2, len - 1, len, len + 1] where !same(yyjson_mut_arr_get(c, index), sarr[index]) {
                fail("mutable array subscript \(index) differs")
                return
            }
            var ci = yyjson_mut_arr_iter_with(c)
            var si = sarr.makeIterator()
            while true {
                if yyjson_mut_arr_iter_has_next(&ci) != si.hasNext { fail("mutable array iterator hasNext differs"); return }
                let cv = yyjson_mut_arr_iter_next(&ci)
                let sv = si.next()
                if !same(cv, sv) { fail("mutable array iterator element differs"); return }
                guard let cv, let sv else { break }
                visit(cv, sv)
            }
        } else if yyjson_mut_is_obj(c) {
            guard let sobj = s.object else { fail("mutable object accessor is nil"); return }
            if yyjson_mut_obj_size(c) != sobj.count { fail("mutable object count differs"); return }
            var ci = yyjson_mut_obj_iter_with(c)
            var si = sobj.makeIterator()
            while true {
                if yyjson_mut_obj_iter_has_next(&ci) != si.hasNext { fail("mutable object iterator hasNext differs"); return }
                let ck = yyjson_mut_obj_iter_next(&ci)
                let pair = si.next()
                if !same(ck, pair?.0) { fail("mutable object iterator key differs"); return }
                guard let ck, let pair else { break }
                let cv = yyjson_mut_obj_iter_get_val(ck)
                if !same(cv, pair.1) { fail("mutable object iterator value differs"); return }
                visit(ck, pair.0, isKey: true)
                if let cv { visit(cv, pair.1) }
            }
        } else if !isKey, mutScalars.count < 4096 {
            mutScalars.append((c, s))
        }
    }
}

private func applySetter(_ c: CVal, _ s: UnsafeJSONValue, _ rng: inout SplitMix64, _ arena: Arena) -> String? {
    let kind = rng.below(14)
    var cok = false
    var sok = false
    switch kind {
    case 0:
        cok = yyjson_set_null(c)
        sok = s.setNull()
    case 1:
        let v = rng.chance(50)
        cok = yyjson_set_bool(c, v)
        sok = s.set(v)
    case 2:
        let v = rng.next()
        cok = yyjson_set_uint(c, v)
        sok = s.set(v)
    case 3:
        let v = Int64(bitPattern: rng.next())
        cok = yyjson_set_sint(c, v)
        sok = s.set(v)
    case 4:
        let v = rng.below(2000) - 1000
        cok = yyjson_set_int(c, Int64(v))
        sok = s.set(v)
    case 5:
        let v = Float(bitPattern: UInt32(truncatingIfNeeded: rng.next()))
        cok = yyjson_set_float(c, v)
        sok = s.set(v)
    case 6, 7:
        let v = Double(bitPattern: rng.next())
        cok = kind == 6 ? yyjson_set_double(c, v) : yyjson_set_real(c, v)
        sok = s.set(v)
    case 8, 9:
        let bytes = randomBytes(&rng, 12, allowNUL: kind == 9)
        let p = arena.keep(bytes)
        cok = kind == 8 ? yyjson_set_str(c, cc(p)) : yyjson_set_strn(c, cc(p), bytes.count)
        sok = s.set(utf8NoCopy: Bytes(start: p, count: bytes.count))
    case 10:
        let bytes = randomBytes(&rng, 12, allowNUL: true)
        let p = arena.keep(bytes)
        cok = yyjson_set_raw(c, cc(p), bytes.count)
        sok = s.set(rawUTF8NoCopy: Bytes(start: p, count: bytes.count))
    case 11:
        let v = rng.chance(50)
        cok = yyjson_set_str_noesc(c, v)
        sok = s.setStringNeedsNoEscaping(v)
    case 12:
        let v = rng.below(40) - 4
        cok = yyjson_set_fp_to_fixed(c, Int32(v))
        sok = s.setFixedPrecision(v)
    default:
        let v = rng.chance(50)
        cok = yyjson_set_fp_to_float(c, v)
        sok = s.setSinglePrecision(v)
    }
    if cok != sok { return "setter \(kind): c \(cok) swift \(sok)" }
    if let d = compareFlatValue(c, s.spiPointer.assumingMemoryBound(to: yyjson_val.self)) { return "setter \(kind): \(d)" }
    return nil
}

private func applySetter(
    _ c: CMutVal,
    _ s: UnsafeMutableJSONValue,
    _ cdoc: CMutDoc,
    _ sdoc: UnsafeMutableJSONDocument,
    _ rng: inout SplitMix64,
    _ arena: Arena
) -> String? {
    let kind = rng.below(18)
    var cok = true
    var sok = true
    switch kind {
    case 0:
        cok = yyjson_mut_set_null(c)
        s.setNull()
    case 1:
        let v = rng.chance(50)
        cok = yyjson_mut_set_bool(c, v)
        s.set(v)
    case 2:
        let v = rng.next()
        cok = yyjson_mut_set_uint(c, v)
        s.set(v)
    case 3:
        let v = Int64(bitPattern: rng.next())
        cok = yyjson_mut_set_sint(c, v)
        s.set(v)
    case 4:
        let v = rng.below(2000) - 1000
        cok = yyjson_mut_set_int(c, Int64(v))
        s.set(v)
    case 5:
        let v = Float(bitPattern: UInt32(truncatingIfNeeded: rng.next()))
        cok = yyjson_mut_set_float(c, v)
        s.set(v)
    case 6, 7:
        let v = Double(bitPattern: rng.next())
        cok = kind == 6 ? yyjson_mut_set_double(c, v) : yyjson_mut_set_real(c, v)
        s.set(v)
    case 8, 9:
        let bytes = randomBytes(&rng, 12, allowNUL: kind == 9)
        let p = arena.keep(bytes)
        cok = kind == 8 ? yyjson_mut_set_str(c, cc(p)) : yyjson_mut_set_strn(c, cc(p), bytes.count)
        s.set(utf8NoCopy: Bytes(start: p, count: bytes.count))
    case 10:
        let bytes = randomBytes(&rng, 12, allowNUL: true)
        let p = arena.keep(bytes)
        cok = yyjson_mut_set_raw(c, cc(p), bytes.count)
        s.set(rawUTF8NoCopy: Bytes(start: p, count: bytes.count))
    case 11:
        let v = rng.chance(50)
        cok = yyjson_mut_set_str_noesc(c, v)
        sok = s.setStringNeedsNoEscaping(v)
    case 12:
        let v = rng.below(40) - 4
        cok = yyjson_mut_set_fp_to_fixed(c, Int32(v))
        sok = s.setFixedPrecision(v)
    case 13:
        let v = rng.chance(50)
        cok = yyjson_mut_set_fp_to_float(c, v)
        sok = s.setSinglePrecision(v)
    case 14:
        cok = yyjson_mut_set_arr(c)
        s.setEmptyArray()
    case 15:
        cok = yyjson_mut_set_obj(c)
        s.setEmptyObject()
    case 16:
        let bytes = randomBytes(&rng, 12, allowNUL: false)
        let p = arena.keep(bytes)
        cok = yyjson_mut_set_strcpy(c, cc(p), cdoc)
        sok = s.set(utf8: Bytes(start: p, count: bytes.count), in: sdoc)
    default:
        let bytes = randomBytes(&rng, 12, allowNUL: true)
        let p = arena.keep(bytes)
        cok = yyjson_mut_set_strncpy(c, cc(p), bytes.count, cdoc)
        sok = s.set(utf8: Bytes(start: p, count: bytes.count), in: sdoc)
    }
    if cok != sok { return "mutable setter \(kind): c \(cok) swift \(sok)" }
    var walk = TreeWalk()
    if let d = walk.compare(c, s.spiPointer) { return "mutable setter \(kind): \(d)" }
    return nil
}

private func cWritten(_ doc: CDoc, _ flags: UInt32) -> (bytes: [UInt8]?, code: UInt32) {
    var len = 0
    var err = yyjson_write_err()
    guard let out = yyjson_write_opts(doc, flags, nil, &len, &err) else { return (nil, err.code) }
    defer { free(out) }
    return (Array(UnsafeRawBufferPointer(start: out, count: len)), 0)
}

private func cWritten(_ doc: CMutDoc, _ flags: UInt32) -> (bytes: [UInt8]?, code: UInt32) {
    var len = 0
    var err = yyjson_write_err()
    guard let out = yyjson_mut_write_opts(doc, flags, nil, &len, &err) else { return (nil, err.code) }
    defer { free(out) }
    return (Array(UnsafeRawBufferPointer(start: out, count: len)), 0)
}

private func sameOutput(_ c: (bytes: [UInt8]?, code: UInt32), _ s: Result<[UInt8], JSONWriteError>) -> String? {
    switch s {
    case .success(let bytes):
        guard let cbytes = c.bytes else { return "swift wrote \(bytes.count) bytes, c failed with code \(c.code)" }
        return cbytes == bytes ? nil : "written bytes differ (c \(cbytes.count), swift \(bytes.count))"
    case .failure(let error):
        if c.bytes != nil { return "c wrote, swift failed with \(error.code)" }
        return c.code == error.code.rawValue ? nil : "write error code c \(c.code) != swift \(error.code.rawValue)"
    }
}

func runAccessorChecks(_ inputs: [(String, [UInt8])]) {
    var rng = SplitMix64(state: 0xACCE_5500)
    let flagSets: [UInt32] = [0, YYJSON_READ_NUMBER_AS_RAW | YYJSON_READ_ALLOW_INF_AND_NAN, YYJSON_READ_BIGNUM_AS_RAW]
    let writeFlags = YYJSON_WRITE_ALLOW_INF_AND_NAN | YYJSON_WRITE_ALLOW_INVALID_UNICODE
    for (name, bytes) in inputs {
        for flags in flagSets {
            guard let pair = parseBoth(bytes, flags) else { continue }
            defer { pair.free() }
            let arena = Arena()
            defer { arena.release() }
            guard let croot = pair.croot else { continue }
            var sweep = Sweep(name: "accessors \(name) flags \(flags)", budget: 6000, croot: croot, sroot: pair.s.root)
            sweep.visit(croot, pair.s.root)
            if sweep.failed { continue }

            guard let cm = yyjson_doc_mut_copy(pair.c, nil), let sm = UnsafeMutableJSONDocument.make(copying: pair.s) else {
                report(sweep.name, 0, "mutable copy failed")
                continue
            }
            defer {
                yyjson_mut_doc_free(cm)
                sm.free()
            }
            if let cmroot = yyjson_mut_doc_get_root(cm), let smroot = sm.root {
                var walk = TreeWalk()
                walk.registry = Registry()
                if let d = walk.compare(cmroot, smroot.spiPointer) { report(sweep.name, 0, "mutable copy: \(d)"); continue }
                sweep.registry = walk.registry
                sweep.budget = 6000
                sweep.visit(cmroot, smroot)
                if sweep.failed { continue }
            }

            for _ in 0 ..< min(48, sweep.mutScalars.count) {
                checks += 1
                let (c, s) = sweep.mutScalars[rng.below(sweep.mutScalars.count)]
                if let d = applySetter(c, s, cm, sm, &rng, arena) { report(sweep.name, 0, d); break }
            }
            checks += 2
            var walk = TreeWalk()
            if let d = walk.compare(yyjson_mut_doc_get_root(cm), sm.root?.spiPointer) { report(sweep.name, 0, "tree after mutable setters: \(d)") }
            let mutResult = Result { () throws(JSONWriteError) in try sm.jsonBytes(options: JSONWriteOptions(rawValue: writeFlags)) }
            if let d = sameOutput(cWritten(cm, writeFlags), mutResult) { report(sweep.name, 0, "after mutable setters: \(d)") }

            for _ in 0 ..< min(48, sweep.scalars.count) {
                checks += 1
                let (c, s) = sweep.scalars[rng.below(sweep.scalars.count)]
                if let d = applySetter(c, s, &rng, arena) { report(sweep.name, 0, d); break }
            }
            if rng.chance(25) {
                checks += 1
                let before = croot.pointee.tag
                if yyjson_set_null(croot) != pair.s.root.setNull() || (yyjson_is_ctn(croot) && croot.pointee.tag != before) {
                    report(sweep.name, 0, "setNull on the root differs")
                }
            }
            checks += 1
            let result = Result { () throws(JSONWriteError) in try pair.s.jsonBytes(options: JSONWriteOptions(rawValue: writeFlags)) }
            if let d = sameOutput(cWritten(pair.c, writeFlags), result) { report(sweep.name, 0, "after setters: \(d)") }
        }
    }
}

private func fileBytes(_ path: String) -> [UInt8]? {
    FileManager.default.contents(atPath: path).map { [UInt8]($0) }
}

private func writeErrorMatches(_ cok: Bool, _ cerr: yyjson_write_err, _ serr: JSONWriteError?) -> String? {
    if cok != (serr == nil) { return "success differs (c \(cok), swift \(serr == nil)), c code \(cerr.code)" }
    guard let serr else { return nil }
    let cmsg = cerr.msg.map { String(cString: $0) } ?? ""
    if cerr.code != serr.code.rawValue || cmsg != serr.message {
        return "error c (\(cerr.code), \"\(cmsg)\") != swift (\(serr.code.rawValue), \"\(serr.message)\")"
    }
    return nil
}

func runStreamWriteChecks(_ inputs: [(String, [UInt8])], _ tmpDir: String?) {
    guard let tmpDir else {
        print("stream writing: skipped, no temporary directory given")
        return
    }
    var rng = SplitMix64(state: 0xF11E_0002)
    let cpath = tmpDir + "/tjson-diff-c.json"
    let spath = tmpDir + "/tjson-diff-s.json"
    let flagSets: [UInt32] = [
        0, YYJSON_WRITE_PRETTY, YYJSON_WRITE_PRETTY_TWO_SPACES, YYJSON_WRITE_ESCAPE_UNICODE | YYJSON_WRITE_ESCAPE_SLASHES,
        YYJSON_WRITE_NEWLINE_AT_END, YYJSON_WRITE_ALLOW_INF_AND_NAN, YYJSON_WRITE_INF_AND_NAN_AS_NULL | YYJSON_WRITE_PRETTY,
    ]
    for (index, (name, bytes)) in inputs.enumerated() {
        if bytes.count > 400_000 && index % 4 != 0 { continue }
        let readFlags = rng.chance(30) ? YYJSON_READ_ALLOW_INF_AND_NAN : 0
        guard let pair = parseBoth(bytes, readFlags) else { continue }
        defer { pair.free() }
        guard let cm = yyjson_doc_mut_copy(pair.c, nil), let sm = UnsafeMutableJSONDocument.make(copying: pair.s) else { continue }
        defer {
            yyjson_mut_doc_free(cm)
            sm.free()
        }
        let flags = rng.pick(flagSets)
        let options = JSONWriteOptions(rawValue: flags)
        let label = "stream write \(name) flags \(flags)"
        for variant in 0 ..< 5 {
            let readOnly = variant == 4
            if readOnly {
                _ = FileManager.default.createFile(atPath: cpath, contents: Data())
                _ = FileManager.default.createFile(atPath: spath, contents: Data())
            }
            guard let cfp = fopen(cpath, readOnly ? "rb" : "wb"), let sfp = fopen(spath, readOnly ? "rb" : "wb") else {
                report(label, 0, "cannot open temporary files")
                return
            }
            var cerr = yyjson_write_err()
            var cok = false
            var serr: JSONWriteError?
            do {
                switch variant {
                case 0, 4:
                    cok = yyjson_write_fp(cfp, pair.c, flags, nil, &cerr)
                    try pair.s.write(to: sfp, options: options)
                case 1:
                    cok = yyjson_val_write_fp(cfp, pair.croot, flags, nil, &cerr)
                    try pair.s.root.write(to: sfp, options: options)
                case 2:
                    cok = yyjson_mut_write_fp(cfp, cm, flags, nil, &cerr)
                    try sm.write(to: sfp, options: options)
                default:
                    cok = yyjson_mut_val_write_fp(cfp, yyjson_mut_doc_get_root(cm), flags, nil, &cerr)
                    if let root = sm.root {
                        try root.write(to: sfp, options: options)
                    } else {
                        try sm.write(to: sfp, options: options)
                    }
                }
            } catch {
                serr = error
            }
            fclose(cfp)
            fclose(sfp)
            checks += 2
            if let d = writeErrorMatches(cok, cerr, serr) { report(label, 0, "variant \(variant): \(d)") }
            if fileBytes(cpath) != fileBytes(spath) { report(label, 0, "variant \(variant): file contents differ") }
        }

        guard let managed = try? JSONDocument(reading: bytes, options: JSONReadOptions(rawValue: readFlags)) else { continue }
        let mutable = MutableJSONDocument(copying: managed)
        for variant in 0 ..< 3 {
            let missing = variant == 2
            let cp = missing ? tmpDir + "/no-such-directory/c.json" : cpath
            let sp = missing ? tmpDir + "/no-such-directory/s.json" : spath
            var cerr = yyjson_write_err()
            var cok = false
            var serr: JSONWriteError?
            do {
                if variant == 1 {
                    cok = yyjson_mut_write_file(cp, cm, flags, nil, &cerr)
                    try mutable.write(toFile: sp, options: options)
                } else {
                    cok = yyjson_write_file(cp, pair.c, flags, nil, &cerr)
                    try managed.write(toFile: sp, options: options)
                }
            } catch {
                serr = error
            }
            checks += 2
            if let d = writeErrorMatches(cok, cerr, serr) { report(label, 0, "file variant \(variant): \(d)") }
            if !missing, fileBytes(cpath) != fileBytes(spath) { report(label, 0, "file variant \(variant): file contents differ") }
        }
    }
    try? FileManager.default.removeItem(atPath: cpath)
    try? FileManager.default.removeItem(atPath: spath)
}
