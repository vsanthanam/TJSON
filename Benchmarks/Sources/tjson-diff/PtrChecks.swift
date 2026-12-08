import CYYJSON
import Foundation
@_spi(Testing) import TJSON

func appendToken(_ out: inout [UInt8], _ token: [UInt8]) {
    out.append(0x2F)
    for b in token {
        if b == 0x7E {
            out.append(0x7E)
            out.append(0x30)
        } else if b == 0x2F {
            out.append(0x7E)
            out.append(0x31)
        } else {
            out.append(b)
        }
    }
}

struct PathWalk {
    var bytes: [UInt8] = []
    var node: CMutVal?
    var parent: CMutVal?
}

func walkMutPath(_ root: CMutVal?, _ rng: inout SplitMix64, stopChance: Int = 25) -> PathWalk {
    var w = PathWalk(bytes: [], node: root, parent: nil)
    var depth = 0
    while let c = w.node, depth < 16 {
        let type = UInt8(truncatingIfNeeded: c.pointee.tag) & 7
        let len = Int(truncatingIfNeeded: c.pointee.tag >> 8)
        if len == 0 || (type != 6 && type != 7) || rng.chance(stopChance) { break }
        let idx = rng.below(len)
        if type == 6 {
            appendToken(&w.bytes, Array(String(idx).utf8))
            w.parent = c
            w.node = yyjson_mut_arr_get(c, idx)
        } else {
            var iter = yyjson_mut_obj_iter_with(c)
            var key: CMutVal?
            for _ in 0 ... idx { key = yyjson_mut_obj_iter_next(&iter) }
            guard let key else { break }
            let klen = Int(truncatingIfNeeded: key.pointee.tag >> 8)
            appendToken(&w.bytes, Array(UnsafeRawBufferPointer(start: key.pointee.uni.str, count: klen)))
            w.parent = c
            w.node = yyjson_mut_obj_iter_get_val(key)
        }
        depth += 1
    }
    return w
}

func walkImmutablePath(_ root: CVal?, _ rng: inout SplitMix64, stopChance: Int = 25) -> [UInt8] {
    var bytes: [UInt8] = []
    var node = root
    var depth = 0
    while let c = node, depth < 16 {
        let type = UInt8(truncatingIfNeeded: c.pointee.tag) & 7
        let len = Int(truncatingIfNeeded: c.pointee.tag >> 8)
        if len == 0 || (type != 6 && type != 7) || rng.chance(stopChance) { break }
        let idx = rng.below(len)
        if type == 6 {
            appendToken(&bytes, Array(String(idx).utf8))
            node = yyjson_arr_get(c, idx)
        } else {
            var iter = yyjson_obj_iter_with(c)
            var key: CVal?
            for _ in 0 ... idx { key = yyjson_obj_iter_next(&iter) }
            guard let key else { break }
            let klen = Int(truncatingIfNeeded: key.pointee.tag >> 8)
            appendToken(&bytes, Array(UnsafeRawBufferPointer(start: key.pointee.uni.str, count: klen)))
            node = yyjson_obj_iter_get_val(key)
        }
        depth += 1
    }
    if rng.chance(8), let c = node, UInt8(truncatingIfNeeded: c.pointee.tag) & 7 == 6 {
        appendToken(&bytes, Array(String(Int(truncatingIfNeeded: c.pointee.tag >> 8)).utf8))
    }
    return bytes
}

let badTokens: [String] = [
    "-", "01", "00", "1e0", "+1", " 1", "-1", "99999999999999999999", "18446744073709551615",
    "18446744073709551616", "9223372036854775808", "1000000000000000000", "9999999999999999999",
    "10000000000000000000", "~", "~2", "a~", "~01", "~10", "~0", "~1", "", "nokey", "0", "1", "2", "a", "é", "0x1", "1 "
]

func mutatePath(_ bytes: inout [UInt8], _ rng: inout SplitMix64) {
    switch rng.below(14) {
    case 0, 1, 2:
        bytes.append(0x2F)
        bytes += Array(rng.pick(badTokens).utf8)
    case 3:
        bytes.append(0x2F)
        bytes += Array(String(rng.below(4)).utf8)
    case 4:
        if bytes.isEmpty {
            bytes = Array("x".utf8)
        } else {
            bytes.removeFirst()
        }
    case 5:
        bytes.append(0x2F)
    case 6:
        bytes += randomBytes(&rng, 5, allowNUL: false)
    case 7:
        if !bytes.isEmpty { bytes[rng.below(bytes.count)] = stringAlphabet[rng.below(stringAlphabet.count)] }
    case 8:
        bytes.append(0x7E)
    case 9:
        for _ in 0 ..< 2 {
            bytes.append(0x2F)
            bytes += Array(rng.pick(badTokens).utf8)
        }
    case 10:
        bytes.append(0x2F)
        bytes += Array(rng.pick(smallKeys).utf8)
    default:
        break
    }
}

func extendPathForAdd(_ w: PathWalk, _ rng: inout SplitMix64) -> [UInt8] {
    var bytes = w.bytes
    guard let node = w.node else { return bytes }
    let type = UInt8(truncatingIfNeeded: node.pointee.tag) & 7
    let len = Int(truncatingIfNeeded: node.pointee.tag >> 8)
    if type == 6 {
        switch rng.below(5) {
        case 0, 1: appendToken(&bytes, [0x2D])
        case 2: appendToken(&bytes, Array(String(len).utf8))
        case 3: appendToken(&bytes, Array(String(rng.below(len + 1)).utf8))
        default: appendToken(&bytes, Array(String(len + 1 + rng.below(2)).utf8))
        }
    } else if type == 7 {
        appendToken(&bytes, Array(rng.pick(smallKeys).utf8))
    } else if rng.chance(30) {
        appendToken(&bytes, Array(rng.pick(smallKeys).utf8))
    }
    if rng.chance(25) {
        for _ in 0 ..< 1 + rng.below(3) {
            appendToken(&bytes, Array(rng.pick(rng.chance(50) ? smallKeys : badTokens).utf8))
        }
    }
    return bytes
}

extension MutSession {
    func comparePtrErr(_ c: yyjson_ptr_err, _ s: SPIPtrErr, _ what: String = "error") {
        let a = snapshot(c)
        let b = snapshot(s)
        if a != b { fail("\(what): c \(a) != swift \(b)") }
    }

    func compareImmutableNode(_ c: CVal?, _ s: Raw?, _ what: String = "result") {
        guard let source, let croot = source.croot else { return }
        if (c == nil) != (s == nil) {
            fail("\(what): nil mismatch (c \(c != nil), swift \(s != nil))")
            return
        }
        guard let c, let s else { return }
        let ci = c - croot
        let si = (Int(bitPattern: s) - Int(bitPattern: source.sroot)) / MemoryLayout<yyjson_val>.stride
        if ci != si { fail("\(what): value index \(ci) != \(si)") }
    }

    func immutablePath() -> [UInt8] {
        var bytes = walkImmutablePath(source?.croot, &rng)
        if rng.chance(55) { mutatePath(&bytes, &rng) }
        return bytes
    }

    func immutablePtrOp() {
        guard let source, let croot = source.croot else { return }
        let start = rng.chance(75) ? 0 : rng.below(source.count)
        let cv: CVal = croot + start
        let sv: Raw = source.sroot + start * MemoryLayout<yyjson_val>.stride
        var bytes = walkImmutablePath(cv, &rng)
        if rng.chance(55) { mutatePath(&bytes, &rng) }
        let p = arena.keep(bytes)
        let n = bytes.count
        begin("ptr_get \(String(decoding: bytes, as: UTF8.self).debugDescription) from #\(start)")

        var cerr = sentinelCPtrErr()
        var serr = sentinelSPtrErr()
        compareImmutableNode(yyjson_ptr_getx(cv, cc(p), n, &cerr), spiPtrGetx(sv, p, n, &serr), "getx")
        comparePtrErr(cerr, serr, "getx error")
        compareImmutableNode(yyjson_ptr_getx(cv, cc(p), n, nil), spiPtrGetx(sv, p, n, nil), "getx nil err")
        compareImmutableNode(yyjson_ptr_getn(cv, cc(p), n), spiPtrGetn(sv, p, n), "getn")
        compareImmutableNode(yyjson_ptr_get(cv, cc(p)), spiPtrGet(sv, p), "get")

        cerr = sentinelCPtrErr()
        serr = sentinelSPtrErr()
        compareImmutableNode(yyjson_ptr_getx(nil, cc(p), n, &cerr), spiPtrGetx(nil, p, n, &serr), "getx nil val")
        comparePtrErr(cerr, serr, "getx nil val error")
        cerr = sentinelCPtrErr()
        serr = sentinelSPtrErr()
        compareImmutableNode(yyjson_ptr_getx(cv, nil, n, &cerr), spiPtrGetx(sv, nil, n, &serr), "getx nil ptr")
        comparePtrErr(cerr, serr, "getx nil ptr error")
        compareImmutableNode(yyjson_ptr_get(cv, nil), spiPtrGet(sv, nil), "get nil ptr")
        compareImmutableNode(yyjson_ptr_getn(nil, cc(p), n), spiPtrGetn(nil, p, n), "getn nil val")

        if start == 0 {
            cerr = sentinelCPtrErr()
            serr = sentinelSPtrErr()
            compareImmutableNode(
                yyjson_doc_ptr_getx(source.c, cc(p), n, &cerr),
                spiDocPtrGetx(source.sdoc, p, n, &serr),
                "doc getx"
            )
            comparePtrErr(cerr, serr, "doc getx error")
            compareImmutableNode(yyjson_doc_ptr_getn(source.c, cc(p), n), spiDocPtrGetn(source.sdoc, p, n), "doc getn")
            compareImmutableNode(yyjson_doc_ptr_get(source.c, cc(p)), spiDocPtrGet(source.sdoc, p), "doc get")
            cerr = sentinelCPtrErr()
            serr = sentinelSPtrErr()
            compareImmutableNode(yyjson_doc_ptr_getx(nil, cc(p), n, &cerr), spiDocPtrGetx(nil, p, n, &serr), "nil doc getx")
            comparePtrErr(cerr, serr, "nil doc getx error")
            cerr = sentinelCPtrErr()
            serr = sentinelSPtrErr()
            compareImmutableNode(
                yyjson_doc_ptr_getx(source.c, nil, n, &cerr),
                spiDocPtrGetx(source.sdoc, nil, n, &serr),
                "doc getx nil ptr"
            )
            comparePtrErr(cerr, serr, "doc getx nil ptr error")
            compareImmutableNode(yyjson_doc_ptr_get(source.c, nil), spiDocPtrGet(source.sdoc, nil), "doc get nil ptr")
        }

        var cb = false
        var sb = false
        same(yyjson_ptr_get_bool(cv, cc(p), &cb), spiPtrGetBool(sv, p, &sb), "get_bool")
        same(cb, sb, "get_bool value")
        same(yyjson_ptr_get_bool(cv, cc(p), nil), spiPtrGetBool(sv, p, nil), "get_bool nil out")
        var cu: UInt64 = 7
        var su: UInt64 = 7
        same(yyjson_ptr_get_uint(cv, cc(p), &cu), spiPtrGetUInt(sv, p, &su), "get_uint")
        if cu != su { fail("get_uint value \(cu) != \(su)") }
        same(yyjson_ptr_get_uint(cv, cc(p), nil), spiPtrGetUInt(sv, p, nil), "get_uint nil out")
        var ci: Int64 = 7
        var si: Int64 = 7
        same(yyjson_ptr_get_sint(cv, cc(p), &ci), spiPtrGetSInt(sv, p, &si), "get_sint")
        if ci != si { fail("get_sint value \(ci) != \(si)") }
        same(yyjson_ptr_get_sint(cv, cc(p), nil), spiPtrGetSInt(sv, p, nil), "get_sint nil out")
        var cr = 7.0
        var sr = 7.0
        same(yyjson_ptr_get_real(cv, cc(p), &cr), spiPtrGetReal(sv, p, &sr), "get_real")
        if cr.bitPattern != sr.bitPattern { fail("get_real value \(cr) != \(sr)") }
        same(yyjson_ptr_get_real(cv, cc(p), nil), spiPtrGetReal(sv, p, nil), "get_real nil out")
        cr = 7.0
        sr = 7.0
        same(yyjson_ptr_get_num(cv, cc(p), &cr), spiPtrGetNum(sv, p, &sr), "get_num")
        if cr.bitPattern != sr.bitPattern { fail("get_num value \(cr) != \(sr)") }
        same(yyjson_ptr_get_num(cv, cc(p), nil), spiPtrGetNum(sv, p, nil), "get_num nil out")
        var cs: UnsafePointer<CChar>?
        var ss: UnsafePointer<UInt8>?
        same(yyjson_ptr_get_str(cv, cc(p), &cs), spiPtrGetStr(sv, p, &ss), "get_str")
        if (cs == nil) != (ss == nil) {
            fail("get_str value nil mismatch")
        } else if let cs, let ss, strcmp(cs, cc(ss)!) != 0 {
            fail("get_str value differs")
        }
        same(yyjson_ptr_get_str(cv, cc(p), nil), spiPtrGetStr(sv, p, nil), "get_str nil out")
    }

    func prefilledCtx() -> (yyjson_ptr_ctx, yyjson_ptr_ctx) {
        let croot: CMutVal? = cdoc.flatMap { yyjson_mut_doc_get_root($0) }
        let sroot = asC(spiMutDocGetRoot(sdoc))
        return (yyjson_ptr_ctx(ctn: croot, pre: croot, old: croot), yyjson_ptr_ctx(ctn: sroot, pre: sroot, old: sroot))
    }

    func sameNode(_ c: CMutVal?, _ s: Raw?) -> Bool {
        if registry.matches(c, s) { return true }
        guard let c, let s else { return false }
        if registry.c2s[Raw(c)] != nil || registry.s2c[s] != nil { return false }
        var w = TreeWalk()
        w.registry = registry
        return w.compare(c, s) == nil
    }

    func compareCtx(_ c: yyjson_ptr_ctx, _ s: yyjson_ptr_ctx, _ what: String = "ctx") {
        if !sameNode(c.ctn, Raw(s.ctn)) { fail("\(what).ctn mismatch (c \(c.ctn != nil), swift \(s.ctn != nil))") }
        if !sameNode(c.pre, Raw(s.pre)) { fail("\(what).pre mismatch (c \(c.pre != nil), swift \(s.pre != nil))") }
        if !sameNode(c.old, Raw(s.old)) { fail("\(what).old mismatch (c \(c.old != nil), swift \(s.old != nil))") }
    }

    func pathStart() -> VP {
        let r = rng.below(100)
        if r < 3 { return .none }
        if r < 70 { return existing(cdoc.flatMap { yyjson_mut_doc_get_root($0) }, spiMutDocGetRoot(sdoc), "root") }
        return anyValue()
    }

    func ctxChain(_ cctx: inout yyjson_ptr_ctx, _ sctx: inout yyjson_ptr_ctx) {
        let steps = rng.below(4)
        for _ in 0 ..< steps where !broken {
            switch rng.below(3) {
            case 0:
                let ctnVP = VP(c: cctx.ctn, s: Raw(sctx.ctn))
                let key = rng.chance(5) ? VP.none : makeKey(ctnVP, stringOnly: true)
                let val = insertable()
                if broken { return }
                begin("\(op) > ctx_append")
                let ok = same(yyjson_ptr_ctx_append(&cctx, key.c, val.c), spiPtrCtxAppend(&sctx, key.s, val.s), "ctx_append")
                if !ok { giveBack(val) }
            case 1:
                let val = insertable()
                if broken { return }
                begin("\(op) > ctx_replace")
                let ok = same(yyjson_ptr_ctx_replace(&cctx, val.c), spiPtrCtxReplace(&sctx, val.s), "ctx_replace")
                if ok {
                    giveBack(VP(c: cctx.old, s: Raw(sctx.old)))
                } else {
                    giveBack(val)
                }
            default:
                begin("\(op) > ctx_remove")
                let ok = same(yyjson_ptr_ctx_remove(&cctx), spiPtrCtxRemove(&sctx), "ctx_remove")
                if ok { giveBack(VP(c: cctx.old, s: Raw(sctx.old))) }
            }
            if broken { return }
            verify()
            if broken { return }
            compareCtx(cctx, sctx, "ctx after chain step")
        }
        same(yyjson_ptr_ctx_append(nil, nil, nil), spiPtrCtxAppend(nil, nil, nil), "ctx_append nil")
        same(yyjson_ptr_ctx_replace(nil, nil), spiPtrCtxReplace(nil, nil), "ctx_replace nil")
        same(yyjson_ptr_ctx_remove(nil), spiPtrCtxRemove(nil), "ctx_remove nil")
    }

    func mutablePtrOp() {
        let start = pathStart()
        if broken { return }
        let croot: CMutVal? = cdoc.flatMap { yyjson_mut_doc_get_root($0) }
        let fromRoot = !start.isNil && start.c == croot
        let useDoc = (fromRoot || croot == nil) && rng.chance(50)
        let w = walkMutPath(start.c, &rng)
        let kind = rng.pick([0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 4, 4, 4])
        var bytes = (kind == 1 || kind == 2) && rng.chance(70) ? extendPathForAdd(w, &rng) : w.bytes
        if rng.chance(kind == 0 ? 45 : 25) { mutatePath(&bytes, &rng) }
        let p: UnsafeMutablePointer<UInt8>? = rng.chance(2) ? nil : arena.keep(bytes)
        let n = bytes.count
        let shown = String(decoding: bytes, as: UTF8.self).debugDescription
        let variant = rng.below(10)
        let withCtx = rng.chance(75)
        let withErr = rng.chance(75)
        let nilDoc = rng.chance(3)
        let cd: CMutDoc? = nilDoc ? nil : cdoc
        let sd: Raw? = nilDoc ? nil : sdoc

        let cctxCell = UnsafeMutablePointer<yyjson_ptr_ctx>.allocate(capacity: 1)
        let sctxCell = UnsafeMutablePointer<yyjson_ptr_ctx>.allocate(capacity: 1)
        let cerrCell = UnsafeMutablePointer<yyjson_ptr_err>.allocate(capacity: 1)
        let serrCell = UnsafeMutablePointer<SPIPtrErr>.allocate(capacity: 1)
        let (cpre, spre) = prefilledCtx()
        cctxCell.initialize(to: cpre)
        sctxCell.initialize(to: spre)
        cerrCell.initialize(to: sentinelCPtrErr())
        serrCell.initialize(to: sentinelSPtrErr())
        defer {
            cctxCell.deallocate()
            sctxCell.deallocate()
            cerrCell.deallocate()
            serrCell.deinitialize(count: 1)
            serrCell.deallocate()
        }
        let cctx: UnsafeMutablePointer<yyjson_ptr_ctx>? = withCtx ? cctxCell : nil
        let sctx: Raw? = withCtx ? Raw(sctxCell) : nil
        let cerr: UnsafeMutablePointer<yyjson_ptr_err>? = withErr ? cerrCell : nil
        let serr: UnsafeMutablePointer<SPIPtrErr>? = withErr ? serrCell : nil

        func finishX(_ what: String, chain: Bool) {
            if broken { return }
            verify()
            if broken { return }
            comparePtrErr(cerrCell.pointee, serrCell.pointee, "\(what) error")
            compareCtx(cctxCell.pointee, sctxCell.pointee, "\(what) ctx")
            if withCtx, chain, !broken { ctxChain(&cctxCell.pointee, &sctxCell.pointee) }
        }

        switch kind {
        case 0:
            begin("ptr get \(shown) doc=\(useDoc) v=\(variant)")
            if variant < 6 {
                if useDoc {
                    _ = existing(yyjson_mut_doc_ptr_getx(cd, cc(p), n, cctx, cerr), spiMutDocPtrGetx(sd, p, n, sctx, serr))
                } else {
                    _ = existing(
                        yyjson_mut_ptr_getx(start.c, cc(p), n, cctx, cerr),
                        spiMutPtrGetx(start.s, p, n, sctx, serr)
                    )
                }
                finishX("getx", chain: true)
            } else if variant < 8 {
                if useDoc {
                    _ = existing(yyjson_mut_doc_ptr_getn(cd, cc(p), n), spiMutDocPtrGetn(sd, p, n))
                } else {
                    _ = existing(yyjson_mut_ptr_getn(start.c, cc(p), n), spiMutPtrGetn(start.s, p, n))
                }
            } else {
                if useDoc {
                    _ = existing(yyjson_mut_doc_ptr_get(cd, cc(p)), spiMutDocPtrGet(sd, p))
                } else {
                    _ = existing(yyjson_mut_ptr_get(start.c, cc(p)), spiMutPtrGet(start.s, p))
                }
            }
        case 1, 2:
            let isSet = kind == 2
            let createParent = rng.chance(50)
            begin("ptr \(isSet ? "set" : "add") \(shown) doc=\(useDoc) v=\(variant) parent=\(createParent)")
            let v = isSet && rng.chance(12) ? VP.none : insertable()
            if broken { return }
            let ok: Bool
            if variant < 6 {
                if useDoc {
                    ok = isSet
                        ? same(
                            yyjson_mut_doc_ptr_setx(cd, cc(p), n, v.c, createParent, cctx, cerr),
                            spiMutDocPtrSetx(sd, p, n, v.s, createParent, sctx, serr)
                        )
                        : same(
                            yyjson_mut_doc_ptr_addx(cd, cc(p), n, v.c, createParent, cctx, cerr),
                            spiMutDocPtrAddx(sd, p, n, v.s, createParent, sctx, serr)
                        )
                } else {
                    ok = isSet
                        ? same(
                            yyjson_mut_ptr_setx(start.c, cc(p), n, v.c, cd, createParent, cctx, cerr),
                            spiMutPtrSetx(start.s, p, n, v.s, sd, createParent, sctx, serr)
                        )
                        : same(
                            yyjson_mut_ptr_addx(start.c, cc(p), n, v.c, cd, createParent, cctx, cerr),
                            spiMutPtrAddx(start.s, p, n, v.s, sd, createParent, sctx, serr)
                        )
                }
                if !ok { giveBack(v) }
                if ok, isSet, withCtx, !broken {
                    giveBack(VP(c: cctxCell.pointee.old, s: Raw(sctxCell.pointee.old)))
                }
                finishX(isSet ? "setx" : "addx", chain: ok)
            } else if variant < 8 {
                if useDoc {
                    ok = isSet
                        ? same(yyjson_mut_doc_ptr_setn(cd, cc(p), n, v.c), spiMutDocPtrSetn(sd, p, n, v.s))
                        : same(yyjson_mut_doc_ptr_addn(cd, cc(p), n, v.c), spiMutDocPtrAddn(sd, p, n, v.s))
                } else {
                    ok = isSet
                        ? same(yyjson_mut_ptr_setn(start.c, cc(p), n, v.c, cd), spiMutPtrSetn(start.s, p, n, v.s, sd))
                        : same(yyjson_mut_ptr_addn(start.c, cc(p), n, v.c, cd), spiMutPtrAddn(start.s, p, n, v.s, sd))
                }
                if !ok { giveBack(v) }
            } else {
                if useDoc {
                    ok = isSet
                        ? same(yyjson_mut_doc_ptr_set(cd, cc(p), v.c), spiMutDocPtrSet(sd, p, v.s))
                        : same(yyjson_mut_doc_ptr_add(cd, cc(p), v.c), spiMutDocPtrAdd(sd, p, v.s))
                } else {
                    ok = isSet
                        ? same(yyjson_mut_ptr_set(start.c, cc(p), v.c, cd), spiMutPtrSet(start.s, p, v.s, sd))
                        : same(yyjson_mut_ptr_add(start.c, cc(p), v.c, cd), spiMutPtrAdd(start.s, p, v.s, sd))
                }
                if !ok { giveBack(v) }
            }
        case 3:
            begin("ptr replace \(shown) doc=\(useDoc) v=\(variant)")
            let v = insertable()
            if broken { return }
            let old: VP
            if variant < 6 {
                old = useDoc
                    ? existing(
                        yyjson_mut_doc_ptr_replacex(cd, cc(p), n, v.c, cctx, cerr),
                        spiMutDocPtrReplacex(sd, p, n, v.s, sctx, serr)
                    )
                    : existing(
                        yyjson_mut_ptr_replacex(start.c, cc(p), n, v.c, cctx, cerr),
                        spiMutPtrReplacex(start.s, p, n, v.s, sctx, serr)
                    )
                if old.isNil { giveBack(v) } else { giveBack(old) }
                finishX("replacex", chain: !old.isNil)
            } else if variant < 8 {
                old = useDoc
                    ? existing(yyjson_mut_doc_ptr_replacen(cd, cc(p), n, v.c), spiMutDocPtrReplacen(sd, p, n, v.s))
                    : existing(yyjson_mut_ptr_replacen(start.c, cc(p), n, v.c), spiMutPtrReplacen(start.s, p, n, v.s))
                if old.isNil { giveBack(v) } else { giveBack(old) }
            } else {
                old = useDoc
                    ? existing(yyjson_mut_doc_ptr_replace(cd, cc(p), v.c), spiMutDocPtrReplace(sd, p, v.s))
                    : existing(yyjson_mut_ptr_replace(start.c, cc(p), v.c), spiMutPtrReplace(start.s, p, v.s))
                if old.isNil { giveBack(v) } else { giveBack(old) }
            }
        default:
            begin("ptr remove \(shown) doc=\(useDoc) v=\(variant)")
            if variant < 6 {
                let old = useDoc
                    ? existing(yyjson_mut_doc_ptr_removex(cd, cc(p), n, cctx, cerr), spiMutDocPtrRemovex(sd, p, n, sctx, serr))
                    : existing(
                        yyjson_mut_ptr_removex(start.c, cc(p), n, cctx, cerr),
                        spiMutPtrRemovex(start.s, p, n, sctx, serr)
                    )
                giveBack(old)
                finishX("removex", chain: !old.isNil)
            } else if variant < 8 {
                giveBack(
                    useDoc
                        ? existing(yyjson_mut_doc_ptr_removen(cd, cc(p), n), spiMutDocPtrRemoven(sd, p, n))
                        : existing(yyjson_mut_ptr_removen(start.c, cc(p), n), spiMutPtrRemoven(start.s, p, n))
                )
            } else {
                giveBack(
                    useDoc
                        ? existing(yyjson_mut_doc_ptr_remove(cd, cc(p)), spiMutDocPtrRemove(sd, p))
                        : existing(yyjson_mut_ptr_remove(start.c, cc(p)), spiMutPtrRemove(start.s, p))
                )
            }
        }
    }

    func ptrStep() {
        let r = rng.below(100)
        if walk.nodes > 3000 || (walk.values.count < 60 && rng.chance(45)) {
            step()
        } else if r < 22 {
            immutablePtrOp()
        } else if r < 82 {
            mutablePtrOp()
        } else if r < 87 {
            let after = rng.below(3)
            let count = 1 + rng.below(2)
            begin("arm allocation failure +\(after) x\(count)")
            calc.arm(after: after, count: count)
            salc.arm(after: after, count: count)
        } else {
            step()
        }
    }
}

func runPtrVectors() {
    let doc = "{\"foo\":[\"bar\",\"baz\"],\"\":0,\"a/b\":1,\"c%d\":2,\"e^f\":3,\"g|h\":4,\"i\\\\j\":5,\"k\\\"l\":6,\" \":7,\"m~n\":8,"
        + "\"obj\":{\"\":{\"\":[1,2,{\"x\":null}]},\"0\":\"zero\",\"01\":\"one\",\"-\":\"dash\"},\"arr\":[[[]],[{}],[1,[2,[3,[4]]]]]}"
    let paths = [
        "", "/foo", "/foo/0", "/foo/1", "/foo/2", "/foo/-", "/", "/a~1b", "/c%d", "/e^f", "/g|h", "/i\\j", "/k\"l", "/ ", "/m~0n",
        "/m~n", "/m~", "/m~2n", "/a/b", "foo", "/foo/00", "/foo/01", "/foo/1/", "/foo/1/x", "/obj", "/obj/", "/obj//", "/obj///0",
        "/obj///2/x", "/obj///2/x/y", "/obj/0", "/obj/01", "/obj/-", "/arr/0/0", "/arr/0/0/0", "/arr/1/0", "/arr/2/1/1/1/0",
        "/arr/2/1/1/1/1", "/arr/18446744073709551615", "/arr/18446744073709551616", "/arr/99999999999999999999",
        "/arr/9999999999999999999", "/arr/1000000000000000000", "/arr/ 0", "/arr/0 ", "/arr/+0", "/arr/-0", "/arr/0x0", "/~", "/~0",
        "/~1", "/~01", "/~10", "~", "//", "///", "/foo~", "/foo/~0", "/nokey", "/nokey/x"
    ]
    guard let source = parseBoth(Array(doc.utf8)) else {
        report("ptr-vectors", 0, "document did not parse")
        return
    }
    let session = MutSession(name: "ptr-vectors", seed: 7, source: source)
    var ca = session.calc.c
    session.cdoc = yyjson_doc_mut_copy(source.c, &ca)
    session.sdoc = spiDocMutCopy(source.sdoc, session.salc.s)
    session.verify(terminators: true)
    for path in paths {
        let bytes = Array(path.utf8)
        let p = session.arena.keep(bytes)
        let n = bytes.count
        session.begin("vector \(path.debugDescription)")
        var cerr = sentinelCPtrErr()
        var serr = sentinelSPtrErr()
        session.compareImmutableNode(
            yyjson_ptr_getx(source.croot, cc(p), n, &cerr),
            spiPtrGetx(source.sroot, p, n, &serr)
        )
        session.comparePtrErr(cerr, serr)
        cerr = sentinelCPtrErr()
        serr = sentinelSPtrErr()
        var (cctx, sctx) = session.prefilledCtx()
        _ = session.existing(
            yyjson_mut_doc_ptr_getx(session.cdoc, cc(p), n, &cctx, &cerr),
            spiMutDocPtrGetx(session.sdoc, p, n, &sctx, &serr)
        )
        session.comparePtrErr(cerr, serr)
        session.compareCtx(cctx, sctx)
        checks += 2
    }
    for mode in 0 ..< 5 {
        for createParent in [false, true] {
            for path in paths {
                var ca2 = session.calc.c
                let cd = yyjson_doc_mut_copy(source.c, &ca2)
                let sd = spiDocMutCopy(source.sdoc, session.salc.s)
                let registry = Registry()
                var w = TreeWalk()
                w.registry = registry
                _ = w.compare(yyjson_mut_doc_get_root(cd), spiMutDocGetRoot(sd))
                let bytes = Array(path.utf8)
                let p = session.arena.keep(bytes)
                let n = bytes.count
                session.begin("vector mode \(mode) parent \(createParent) \(path.debugDescription)")
                var cerr = sentinelCPtrErr()
                var serr = sentinelSPtrErr()
                var cctx = yyjson_ptr_ctx()
                var sctx = yyjson_ptr_ctx()
                let fresh = session.arena.keep("NEW")
                let cv = yyjson_mut_strcpy(cd, cc(fresh))
                let sv = spiMutStrcpy(sd, fresh)
                var cres: CMutVal?
                var sres: Raw?
                var cok = false
                var sok = false
                switch mode {
                case 0:
                    cok = yyjson_mut_doc_ptr_addx(cd, cc(p), n, cv, createParent, &cctx, &cerr)
                    sok = spiMutDocPtrAddx(sd, p, n, sv, createParent, &sctx, &serr)
                case 1:
                    cok = yyjson_mut_doc_ptr_setx(cd, cc(p), n, cv, createParent, &cctx, &cerr)
                    sok = spiMutDocPtrSetx(sd, p, n, sv, createParent, &sctx, &serr)
                case 2:
                    cok = yyjson_mut_doc_ptr_setx(cd, cc(p), n, nil, createParent, &cctx, &cerr)
                    sok = spiMutDocPtrSetx(sd, p, n, nil, createParent, &sctx, &serr)
                case 3:
                    cres = yyjson_mut_doc_ptr_replacex(cd, cc(p), n, cv, &cctx, &cerr)
                    sres = spiMutDocPtrReplacex(sd, p, n, sv, &sctx, &serr)
                default:
                    cres = yyjson_mut_doc_ptr_removex(cd, cc(p), n, &cctx, &cerr)
                    sres = spiMutDocPtrRemovex(sd, p, n, &sctx, &serr)
                }
                session.same(cok, sok)
                if !registry.matches(cres, sres) { session.fail("returned node identity") }
                session.comparePtrErr(cerr, serr)
                var after = TreeWalk()
                after.registry = registry
                if let d = after.compare(yyjson_mut_doc_get_root(cd), spiMutDocGetRoot(sd)) { session.fail("tree: \(d)") }
                if !registry.matches(cctx.ctn, Raw(sctx.ctn)) || !registry.matches(cctx.pre, Raw(sctx.pre))
                    || !registry.matches(cctx.old, Raw(sctx.old))
                {
                    session.fail("ctx mismatch")
                }
                if let cd, let sd, let d = comparePools(cd, sd) { session.fail(d) }
                yyjson_mut_doc_free(cd)
                spiMutDocFree(sd)
                checks += 1
            }
        }
    }
    yyjson_mut_doc_free(session.cdoc)
    spiMutDocFree(session.sdoc)
    if let d = compareAllocators(session.calc, session.salc) { session.fail(d) }
    if session.calc.live != 0 || session.salc.live != 0 { session.fail("leak") }
    session.arena.release()
    source.free()
}

func runPtrKeyVectors() {
    var keys: [[UInt8]] = []
    var absent: [[UInt8]] = []
    for length in 0 ... 40 {
        let base = (0 ..< length).map { UInt8(0x61 + $0 % 26) }
        for position in 0 ..< length {
            var near = base
            near[position] = 0x5A
            keys.append(near)
            var missing = base
            missing[position] = 0x59
            absent.append(missing)
        }
        keys.append(base)
    }
    var text: [UInt8] = [0x7B]
    for (i, key) in keys.enumerated() {
        if i > 0 { text.append(0x2C) }
        text.append(0x22)
        text += key
        text.append(0x22)
        text.append(0x3A)
        text += Array(String(i).utf8)
    }
    text.append(0x7D)
    guard let source = parseBoth(text) else {
        report("ptr-key-vectors", 0, "document did not parse")
        return
    }
    let session = MutSession(name: "ptr-key-vectors", seed: 11, source: source)
    var ca = session.calc.c
    session.cdoc = yyjson_doc_mut_copy(source.c, &ca)
    session.sdoc = spiDocMutCopy(source.sdoc, session.salc.s)
    session.verify(terminators: true)
    for (i, key) in (keys + absent).enumerated() {
        let expected: UInt64? = i < keys.count ? UInt64(i) : nil
        let bytes = [0x2F] + key
        let p = session.arena.keep(bytes)
        let n = bytes.count
        session.begin("key vector \(String(decoding: key, as: UTF8.self).debugDescription)")
        var cerr = sentinelCPtrErr()
        var serr = sentinelSPtrErr()
        let cval = yyjson_ptr_getx(source.croot, cc(p), n, &cerr)
        session.compareImmutableNode(cval, spiPtrGetx(source.sroot, p, n, &serr))
        session.comparePtrErr(cerr, serr)
        if (cval == nil) != (expected == nil) || (cval != nil && yyjson_get_uint(cval) != expected) {
            session.fail("immutable lookup returned the wrong member")
        }
        cerr = sentinelCPtrErr()
        serr = sentinelSPtrErr()
        var (cctx, sctx) = session.prefilledCtx()
        let found = session.existing(
            yyjson_mut_doc_ptr_getx(session.cdoc, cc(p), n, &cctx, &cerr),
            spiMutDocPtrGetx(session.sdoc, p, n, &sctx, &serr)
        )
        session.comparePtrErr(cerr, serr)
        session.compareCtx(cctx, sctx)
        if (found.c == nil) != (expected == nil) || (found.c != nil && yyjson_mut_get_uint(found.c) != expected) {
            session.fail("mutable lookup returned the wrong member")
        }
        checks += 4
    }
    yyjson_mut_doc_free(session.cdoc)
    spiMutDocFree(session.sdoc)
    if let d = compareAllocators(session.calc, session.salc) { session.fail(d) }
    if session.calc.live != 0 || session.salc.live != 0 { session.fail("leak") }
    session.arena.release()
    source.free()
}

func runPtrChecks(_ args: [String]) {
    guard args.count >= 1 else {
        print("usage: tjson-diff ptr <json-dir> [iterations]")
        exit(2)
    }
    let iterations = args.count >= 2 ? Int(args[1]) ?? 300 : 300
    let files = collectFiles(args[0])
    print("files: \(files.count)")

    runPtrVectors()
    runPtrKeyVectors()

    let permissive: UInt32 = 0x7FFE & ~(1 << 5) & ~(1 << 7)
    var seeds = SplitMix64(state: 0x5EED_0000_0BAD_CAFE)
    var parsed = 0
    for path in files {
        guard let data = FileManager.default.contents(atPath: path) else { continue }
        let name = String(path.dropFirst(args[0].count + 1))
        let bytes = [UInt8](data)
        var flagSets: [UInt32] = []
        if let p = parseBoth(bytes, 0) {
            p.free()
            flagSets = [0]
        } else if let p = parseBoth(bytes, permissive) {
            p.free()
            flagSets = [permissive]
        }
        for flags in flagSets {
            guard let source = parseBoth(bytes, flags) else { continue }
            parsed += 1
            totalBytes += Int64(bytes.count)
            let session = MutSession(name: "\(name) flags=\(hex(UInt64(flags)))", seed: seeds.next(), source: source)
            session.run(iterations) { $0.ptrStep() }
            source.free()
        }
    }
    print("sessions from files: \(parsed)")

    for i in 0 ..< 100 {
        let session = MutSession(name: "empty#\(i)", seed: seeds.next(), source: nil)
        session.run(iterations * 4) { $0.ptrStep() }
    }
}
