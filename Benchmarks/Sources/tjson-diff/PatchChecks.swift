import CYYJSON
import Foundation
@_spi(Testing) import TJSON

enum PatchKind: String {
    case patch
    case mutPatch
    case mergePatch
    case mutMergePatch
}

struct PatchOutcome {
    var calls = 0
    var written: String?
    var code: UInt32 = 0
    var idx = 0
    var ptrCode: UInt32 = 0
    var succeeded = false
}

final class PatchRunner {
    var rng: SplitMix64
    var name = ""

    init(seed: UInt64) {
        rng = SplitMix64(state: seed)
    }

    func fail(_ what: String) {
        report(name, 0, what)
    }

    @discardableResult
    func runOnce(
        _ kind: PatchKind,
        _ src: ParsedPair?,
        _ patch: ParsedPair?,
        failAt: Int? = nil,
        tinyPools: Bool = false,
        nilDoc: Bool = false,
        withErr: Bool = true
    ) -> PatchOutcome {
        checks += 1
        var outcome = PatchOutcome()
        let ca = TrackedAllocator()
        let sa = TrackedAllocator()
        var calc = ca.c
        let label = "\(kind.rawValue) failAt=\(failAt.map(String.init) ?? "-") tiny=\(tinyPools) nilDoc=\(nilDoc) err=\(withErr)"
        if let failAt {
            ca.arm(after: failAt, count: Int.max / 2)
            sa.arm(after: failAt, count: Int.max / 2)
        }
        let cdoc = yyjson_mut_doc_new(&calc)
        let sdoc = spiMutDocNew(sa.s)
        if (cdoc == nil) != (sdoc == nil) {
            fail("\(label): doc nil mismatch")
            return outcome
        }
        if tinyPools {
            if yyjson_mut_doc_set_str_pool_size(cdoc, 1) != spiMutDocSetStrPoolSize(sdoc, 1) { fail("\(label): pool size") }
            if yyjson_mut_doc_set_val_pool_size(cdoc, 1) != spiMutDocSetValPoolSize(sdoc, 1) { fail("\(label): pool size") }
        }
        let cd: CMutDoc? = nilDoc ? nil : cdoc
        let sd: Raw? = nilDoc ? nil : sdoc

        var cerr = sentinelCPatchErr()
        var serr = sentinelSPatchErr()
        var cres: CMutVal?
        var sres: Raw?
        var cmsrc: CMutVal?
        var smsrc: Raw?
        var cmpat: CMutVal?
        var smpat: Raw?
        let registry = Registry()

        switch kind {
        case .patch:
            if withErr {
                cres = yyjson_patch(cd, src?.croot, patch?.croot, &cerr)
                sres = spiPatch(sd, src?.sroot, patch?.sroot, &serr)
            } else {
                cres = yyjson_patch(cd, src?.croot, patch?.croot, nil)
                sres = spiPatch(sd, src?.sroot, patch?.sroot, nil)
            }
        case .mergePatch:
            cres = yyjson_merge_patch(cd, src?.croot, patch?.croot)
            sres = spiMergePatch(sd, src?.sroot, patch?.sroot)
        case .mutPatch, .mutMergePatch:
            cmsrc = yyjson_val_mut_copy(cdoc, src?.croot)
            smsrc = spiValMutCopy(sdoc, src?.sroot)
            cmpat = yyjson_val_mut_copy(cdoc, patch?.croot)
            smpat = spiValMutCopy(sdoc, patch?.sroot)
            var w = TreeWalk()
            w.registry = registry
            if let d = w.compare(cmsrc, smsrc) { fail("\(label): mutable source copy: \(d)") }
            if let d = w.compare(cmpat, smpat) { fail("\(label): mutable patch copy: \(d)") }
            if kind == .mutPatch {
                if withErr {
                    cres = yyjson_mut_patch(cd, cmsrc, cmpat, &cerr)
                    sres = spiMutPatch(sd, smsrc, smpat, &serr)
                } else {
                    cres = yyjson_mut_patch(cd, cmsrc, cmpat, nil)
                    sres = spiMutPatch(sd, smsrc, smpat, nil)
                }
            } else {
                cres = yyjson_mut_merge_patch(cd, cmsrc, cmpat)
                sres = spiMutMergePatch(sd, smsrc, smpat)
            }
        }

        var w = TreeWalk()
        w.registry = registry
        w.terminators = true
        if let d = w.compare(cres, sres) {
            fail("\(label): result: \(d)")
        }
        var after = TreeWalk()
        after.registry = registry
        if let d = after.compare(cmsrc, smsrc) { fail("\(label): source after: \(d)") }
        if let d = after.compare(cmpat, smpat) { fail("\(label): patch after: \(d)") }
        if kind == .patch || kind == .mutPatch {
            let a = snapshot(cerr)
            let b = snapshot(serr)
            if a != b { fail("\(label): error c \(a) != swift \(b)") }
            outcome.code = a.code
            outcome.idx = a.idx
            outcome.ptrCode = a.ptr.code
        }
        if let cdoc, let sdoc, let d = comparePools(cdoc, sdoc) { fail("\(label): \(d)") }
        if let d = compareAllocators(ca, sa) { fail("\(label): \(d)") }
        outcome.calls = ca.calls
        outcome.succeeded = cres != nil
        if statsEnabled {
            let msg = (kind == .patch || kind == .mutPatch) ? snapshot(cerr).msg + " / " + snapshot(cerr).ptr.msg : ""
            let key = "\(kind.rawValue) \(failAt == nil ? "" : "armed ")\(cres != nil ? "ok" : "nil") \(msg)"
            opStats.total[key, default: 0] += 1
        }
        if failAt == nil, let sres {
            outcome.written = writeJSON(asC(sres))
            let cw = writeJSON(cres)
            if outcome.written != cw { fail("\(label): serialized results differ") }
        }
        yyjson_mut_doc_free(cdoc)
        spiMutDocFree(sdoc)
        if ca.live != 0 || sa.live != 0 { fail("\(label): leak (c \(ca.live), swift \(sa.live))") }
        return outcome
    }

    func sweep(_ kind: PatchKind, _ src: ParsedPair?, _ patch: ParsedPair?, limit: Int = 10) -> PatchOutcome {
        let base = runOnce(kind, src, patch)
        runOnce(kind, src, patch, withErr: false)
        runOnce(kind, src, patch, nilDoc: true)
        let tiny = runOnce(kind, src, patch, tinyPools: true)
        if base.calls <= limit {
            for k in 0 ..< base.calls { runOnce(kind, src, patch, failAt: k) }
        } else {
            for _ in 0 ..< limit { runOnce(kind, src, patch, failAt: rng.below(base.calls)) }
        }
        if tiny.calls <= limit {
            for k in 0 ..< tiny.calls { runOnce(kind, src, patch, failAt: k, tinyPools: true) }
        } else {
            for _ in 0 ..< limit { runOnce(kind, src, patch, failAt: rng.below(tiny.calls), tinyPools: true) }
        }
        return base
    }

    func all(_ src: ParsedPair?, _ patch: ParsedPair?, limit: Int = 10) {
        _ = sweep(.patch, src, patch, limit: limit)
        _ = sweep(.mutPatch, src, patch, limit: limit)
        _ = sweep(.mergePatch, src, patch, limit: limit)
        _ = sweep(.mutMergePatch, src, patch, limit: limit)
        for kind in [PatchKind.patch, .mutPatch, .mergePatch, .mutMergePatch] {
            runOnce(kind, nil, patch)
            runOnce(kind, src, nil)
            runOnce(kind, nil, nil)
        }
    }

    func runUpstreamVectors() {
        for (i, v) in upstreamPatchVectors.enumerated() {
            name = "upstream-patch#\(i)"
            let src = v.src.flatMap { parseBoth(Array($0.utf8)) }
            let patch = v.patch.flatMap { parseBoth(Array($0.utf8)) }
            for kind in [PatchKind.patch, .mutPatch] {
                let outcome = sweep(kind, src, patch, limit: 64)
                if outcome.code != v.code { fail("\(kind.rawValue): code \(outcome.code), upstream expects \(v.code)") }
                if outcome.idx != v.idx { fail("\(kind.rawValue): idx \(outcome.idx), upstream expects \(v.idx)") }
                if v.ptrCode != 0, outcome.ptrCode != v.ptrCode {
                    fail("\(kind.rawValue): ptr code \(outcome.ptrCode), upstream expects \(v.ptrCode)")
                }
                if v.code == 0 {
                    if outcome.written != v.dst {
                        fail("\(kind.rawValue): result \(outcome.written ?? "nil"), upstream expects \(v.dst ?? "nil")")
                    }
                } else if outcome.succeeded {
                    fail("\(kind.rawValue): succeeded, upstream expects failure")
                }
            }
            _ = sweep(.mergePatch, src, patch)
            _ = sweep(.mutMergePatch, src, patch)
            src?.free()
            patch?.free()
        }
        for (i, v) in upstreamMergeVectors.enumerated() {
            name = "upstream-merge#\(i)"
            let src = parseBoth(Array(v.orig.utf8))
            let patch = parseBoth(Array(v.patch.utf8))
            for kind in [PatchKind.mergePatch, .mutMergePatch] {
                let outcome = sweep(kind, src, patch, limit: 64)
                if outcome.written != v.expected {
                    fail("\(kind.rawValue): result \(outcome.written ?? "nil"), upstream expects \(v.expected)")
                }
                let without = runOnce(kind, nil, patch)
                if !without.succeeded { fail("\(kind.rawValue): nil orig should succeed") }
                let withoutPatch = runOnce(kind, src, nil)
                if withoutPatch.succeeded { fail("\(kind.rawValue): nil patch should fail") }
            }
            _ = sweep(.patch, src, patch)
            _ = sweep(.mutPatch, src, patch)
            src?.free()
            patch?.free()
        }
    }

    func runNumericTextVectors() {
        var cases: [(String, String, Bool)] = [
            ("1", "1.0", true),
            ("-5", "-5.0", true),
            ("1", "1.5", false),
            ("1", "-1.0", false),
            ("-5", "-5.5", false),
            ("9007199254740992", "9007199254740992.0", true),
            ("9007199254740993", "9007199254740992.0", false),
            ("9007199254740994", "9007199254740994.0", true),
            ("-9223372036854775808", "-9223372036854775808.0", true),
            ("-9223372036854775808", "-9223372036854777856.0", false),
            ("9223372036854775807", "9223372036854775808.0", false),
            ("9223372036854775808", "9223372036854775808.0", true),
            ("18446744073709549568", "18446744073709549568.0", true),
            ("18446744073709551615", "18446744073709551616.0", false),
            ("{\"a\":[1,{\"b\":-5}],\"c\":0.0}", "{\"c\":-0.0,\"a\":[1.0,{\"b\":-5.0}]}", true),
            ("[1,{\"a\":2}]", "[1.0,{\"a\":2.5}]", false),
            ("{\"1\":1}", "{\"1.0\":1.0}", false),
            ("1", "\"1\"", false),
            ("\"1\"", "\"1.0\"", false),
            ("1", "true", false)
        ]
        let zeros = ["0", "-0", "0.0", "-0.0"]
        for a in zeros {
            for b in zeros {
                cases.append((a, b, true))
            }
        }
        for (i, c) in cases.enumerated() {
            for (lhs, rhs) in [(c.0, c.1), (c.1, c.0)] {
                name = "numeric-text#\(i) \(lhs) vs \(rhs)"
                let src = parseBoth(Array(lhs.utf8))
                let patch = parseBoth(Array("[{\"op\":\"test\",\"path\":\"\",\"value\":\(rhs)}]".utf8))
                for kind in [PatchKind.patch, .mutPatch] {
                    let outcome = sweep(kind, src, patch)
                    if outcome.succeeded != c.2 { fail("\(kind.rawValue): equal \(outcome.succeeded), upstream expects \(c.2)") }
                    let expectedCode: UInt32 = c.2 ? 0 : 6
                    if outcome.code != expectedCode { fail("\(kind.rawValue): code \(outcome.code), expected \(expectedCode)") }
                }
                src?.free()
                patch?.free()
            }
        }
    }

    func runNumericBuilderVectors() {
        typealias Maker = (CMutDoc?, Raw?) -> VP
        let arena = Arena()
        defer { arena.release() }
        let one = arena.keep("1")
        let onePointZero = arena.keep("1.0")
        var makers: [(String, Maker)] = []
        for n in [0, 1, -1, 5, -5, Int64.max, Int64.min, 9_007_199_254_740_992, 9_007_199_254_740_993, 9_007_199_254_740_994] as [Int64] {
            makers.append(("sint \(n)", { VP(c: yyjson_mut_sint($0, n), s: spiMutSInt($1, n)) }))
        }
        for n in [0, 1, 5, UInt64(Int64.max), 1 << 63, UInt64.max, 18_446_744_073_709_549_568, 9_007_199_254_740_993] as [UInt64] {
            makers.append(("uint \(n)", { VP(c: yyjson_mut_uint($0, n), s: spiMutUInt($1, n)) }))
        }
        let reals: [Double] = [
            0.0, -0.0, 1.0, -1.0, 1.5, 5.0, -5.0, 0.5, 9_007_199_254_740_992.0, 9_007_199_254_740_994.0,
            -9_223_372_036_854_775_808.0, 9_223_372_036_854_775_808.0, 18_446_744_073_709_551_616.0,
            18_446_744_073_709_549_568.0, -9_223_372_036_854_777_856.0, .infinity, -.infinity,
            Double(bitPattern: 0x7FF8_0000_0000_0000), Double(bitPattern: 0x7FF8_0000_0000_0001),
            Double(bitPattern: 0xFFF8_0000_0000_0000), Double(bitPattern: 1), Double(bitPattern: 0x8000_0000_0000_0001),
            Double(bitPattern: 0x000F_FFFF_FFFF_FFFF), 1e300, -1e300, 4_294_967_296.0
        ]
        for d in reals {
            makers.append(("real \(hex(d.bitPattern))", { VP(c: yyjson_mut_real($0, d), s: spiMutReal($1, d)) }))
        }
        for f in [0.0, 1.0, 1.5, -5.0] as [Float] {
            makers.append(("float \(f)", { VP(c: yyjson_mut_float($0, f), s: spiMutFloat($1, f)) }))
        }
        makers.append(("raw 1", { VP(c: yyjson_mut_raw($0, cc(one)), s: spiMutRaw($1, one)) }))
        makers.append(("raw 1.0", { VP(c: yyjson_mut_raw($0, cc(onePointZero)), s: spiMutRaw($1, onePointZero)) }))
        makers.append(("str 1", { VP(c: yyjson_mut_str($0, cc(one)), s: spiMutStr($1, one)) }))
        makers.append(("true", { VP(c: yyjson_mut_true($0), s: spiMutTrue($1)) }))
        makers.append(("null", { VP(c: yyjson_mut_null($0), s: spiMutNull($1)) }))

        let opKey = arena.keep("op")
        let pathKey = arena.keep("path")
        let valueKey = arena.keep("value")
        let testStr = arena.keep("test")
        let emptyStr = arena.keep("")

        for (ln, lm) in makers {
            for (rn, rm) in makers {
                name = "numeric-builder \(ln) vs \(rn)"
                checks += 1
                let ca = TrackedAllocator()
                let sa = TrackedAllocator()
                var calc = ca.c
                let cdoc = yyjson_mut_doc_new(&calc)
                let sdoc = spiMutDocNew(sa.s)
                let lhs = lm(cdoc, sdoc)
                let rhs = rm(cdoc, sdoc)
                let cpatch = yyjson_mut_arr(cdoc)
                let spatch = spiMutArr(sdoc)
                let cop = yyjson_mut_obj(cdoc)
                let sop = spiMutObj(sdoc)
                var built = true
                built = built && yyjson_mut_obj_add(cop, yyjson_mut_str(cdoc, cc(opKey)), yyjson_mut_str(cdoc, cc(testStr)))
                built = built && spiMutObjAdd(sop, spiMutStr(sdoc, opKey), spiMutStr(sdoc, testStr))
                built = built && yyjson_mut_obj_add(cop, yyjson_mut_str(cdoc, cc(pathKey)), yyjson_mut_str(cdoc, cc(emptyStr)))
                built = built && spiMutObjAdd(sop, spiMutStr(sdoc, pathKey), spiMutStr(sdoc, emptyStr))
                built = built && yyjson_mut_obj_add(cop, yyjson_mut_str(cdoc, cc(valueKey)), rhs.c)
                built = built && spiMutObjAdd(sop, spiMutStr(sdoc, valueKey), rhs.s)
                built = built && yyjson_mut_arr_append(cpatch, cop)
                built = built && spiMutArrAppend(spatch, sop)
                if !built {
                    fail("could not build patch")
                    continue
                }
                var cerr = sentinelCPatchErr()
                var serr = sentinelSPatchErr()
                let cres = yyjson_mut_patch(cdoc, lhs.c, cpatch, &cerr)
                let sres = spiMutPatch(sdoc, lhs.s, spatch, &serr)
                var w = TreeWalk()
                if let d = w.compare(cres, sres) { fail("mut_patch result: \(d)") }
                if snapshot(cerr) != snapshot(serr) { fail("mut_patch error c \(snapshot(cerr)) != swift \(snapshot(serr))") }
                if yyjson_mut_equals(lhs.c, rhs.c) != spiMutEquals(lhs.s, rhs.s) { fail("mut_equals differs") }

                var calc2 = ca.c
                let cisrc = yyjson_mut_val_imut_copy(lhs.c, &calc2)
                let cipat = yyjson_mut_val_imut_copy(cpatch, &calc2)
                let sisrc = spiMutValImutCopy(lhs.s, sa.s)
                let sipat = spiMutValImutCopy(spatch, sa.s)
                if let d = compareImmutableDocs(cisrc, sisrc) { fail("imut source: \(d)") }
                if let d = compareImmutableDocs(cipat, sipat) { fail("imut patch: \(d)") }
                if let cisrc, let cipat, let sisrc, let sipat {
                    cerr = sentinelCPatchErr()
                    serr = sentinelSPatchErr()
                    let sisrcDoc = sisrc.assumingMemoryBound(to: yyjson_doc.self)
                    let sipatDoc = sipat.assumingMemoryBound(to: yyjson_doc.self)
                    let cres2 = yyjson_patch(cdoc, cisrc.pointee.root, cipat.pointee.root, &cerr)
                    let sres2 = spiPatch(sdoc, Raw(sisrcDoc.pointee.root), Raw(sipatDoc.pointee.root), &serr)
                    var w2 = TreeWalk()
                    if let d = w2.compare(cres2, sres2) { fail("patch result: \(d)") }
                    if snapshot(cerr) != snapshot(serr) { fail("patch error c \(snapshot(cerr)) != swift \(snapshot(serr))") }
                    if (cres == nil) != (cres2 == nil) { fail("immutable and mutable patch disagree in C") }
                }
                yyjson_doc_free(cisrc)
                yyjson_doc_free(cipat)
                spiFreeDocument(sisrc)
                spiFreeDocument(sipat)
                if let cdoc, let sdoc, let d = comparePools(cdoc, sdoc) { fail(d) }
                yyjson_mut_doc_free(cdoc)
                spiMutDocFree(sdoc)
                if let d = compareAllocators(ca, sa) { fail(d) }
                if ca.live != 0 || sa.live != 0 { fail("leak") }
            }
        }
    }

    func scalar(_ doc: CMutDoc?) -> CMutVal? {
        switch rng.below(10) {
        case 0: return yyjson_mut_null(doc)
        case 1: return yyjson_mut_bool(doc, rng.chance(50))
        case 2: return yyjson_mut_uint(doc, UInt64(rng.below(10)))
        case 3: return yyjson_mut_sint(doc, -Int64(rng.below(10)))
        case 4: return yyjson_mut_real(doc, Double(rng.below(10)) + (rng.chance(50) ? 0.5 : 0.0))
        case 5: return yyjson_mut_strcpy(doc, rng.pick(smallKeys))
        case 6: return yyjson_mut_arr(doc)
        case 7: return yyjson_mut_obj(doc)
        case 8:
            let arr = yyjson_mut_arr(doc)
            for _ in 0 ..< rng.below(4) { yyjson_mut_arr_append(arr, yyjson_mut_uint(doc, UInt64(rng.below(5)))) }
            return arr
        default:
            let obj = yyjson_mut_obj(doc)
            for _ in 0 ..< rng.below(4) {
                yyjson_mut_obj_add(obj, yyjson_mut_strcpy(doc, rng.pick(smallKeys)), yyjson_mut_uint(doc, UInt64(rng.below(5))))
            }
            return obj
        }
    }

    func pathValue(_ doc: CMutDoc?, _ bytes: [UInt8]) -> CMutVal? {
        var copy = bytes
        copy.append(0)
        return copy.withUnsafeBufferPointer { yyjson_mut_strncpy(doc, cc($0.baseAddress), bytes.count) }
    }

    func numericVariant(_ doc: CMutDoc?, _ node: CMutVal) -> CMutVal? {
        let tag = UInt8(truncatingIfNeeded: node.pointee.tag)
        if tag == 4, node.pointee.uni.u64 < 1 << 53 {
            return yyjson_mut_real(doc, Double(node.pointee.uni.u64))
        }
        if tag == 12, node.pointee.uni.i64 > -(1 << 53) {
            return yyjson_mut_real(doc, Double(node.pointee.uni.i64))
        }
        if tag == 20, let exact = Int64(exactly: node.pointee.uni.f64) {
            return yyjson_mut_sint(doc, exact)
        }
        return yyjson_mut_val_mut_copy(doc, node)
    }

    func generatePatch(_ src: ParsedPair) -> [UInt8]? {
        guard let work = yyjson_doc_mut_copy(src.c, nil), let pd = yyjson_mut_doc_new(nil) else { return nil }
        defer {
            yyjson_mut_doc_free(work)
            yyjson_mut_doc_free(pd)
        }
        var root: CMutVal? = yyjson_mut_doc_get_root(work)
        guard let patch = yyjson_mut_arr(pd) else { return nil }
        if rng.chance(2) {
            guard let text = yyjson_mut_val_write(scalar(pd), 0, nil) else { return nil }
            defer { free(text) }
            return Array(String(cString: text).utf8)
        }
        let clean = rng.chance(50)
        let opCount = rng.chance(5) ? 0 : 1 + rng.below(clean ? 12 : 6)
        for _ in 0 ..< opCount {
            if !clean, rng.chance(3) {
                yyjson_mut_arr_append(patch, scalar(pd))
                continue
            }
            guard let op = yyjson_mut_obj(pd) else { return nil }
            let w = walkMutPath(root, &rng, stopChance: clean ? 12 : 25)
            let kindRoll = rng.below(clean ? 94 : 100)
            var opName: String
            var path = w.bytes
            var value: CMutVal?
            var from: [UInt8]?
            if kindRoll < 20 {
                opName = "add"
                path = extendPathForAdd(w, &rng)
                value = rng.chance(60) ? scalar(pd) : yyjson_mut_val_mut_copy(pd, walkMutPath(root, &rng).node)
            } else if kindRoll < 34 {
                opName = "remove"
            } else if kindRoll < 48 {
                opName = "replace"
                value = rng.chance(60) ? scalar(pd) : yyjson_mut_val_mut_copy(pd, walkMutPath(root, &rng).node)
            } else if kindRoll < 62 {
                opName = "move"
                let source = walkMutPath(root, &rng, stopChance: 10)
                from = source.bytes
                path = rng.chance(50) ? extendPathForAdd(w, &rng) : w.bytes
                if rng.chance(8) {
                    path = source.bytes
                    appendToken(&path, Array(rng.pick(smallKeys).utf8))
                }
            } else if kindRoll < 76 {
                opName = "copy"
                from = walkMutPath(root, &rng).bytes
                path = rng.chance(50) ? extendPathForAdd(w, &rng) : w.bytes
            } else if kindRoll < 94 {
                opName = "test"
                if let node = w.node, clean || rng.chance(80) {
                    value = rng.chance(30) ? numericVariant(pd, node) : yyjson_mut_val_mut_copy(pd, node)
                    if rng.chance(15), let v = value, yyjson_mut_is_obj(v) {
                        yyjson_mut_obj_rotate(v, rng.below(yyjson_mut_obj_size(v) + 1))
                    }
                } else {
                    value = scalar(pd)
                }
            } else {
                opName = rng.pick(["", "ad", "adds", "ADD", "REMOVE", "mov", "tests", "copz", "removf", "replacd", "abc", "xxxx", "remov", "replaces"])
                value = scalar(pd)
                from = walkMutPath(root, &rng).bytes
            }
            if !clean, rng.chance(12) { mutatePath(&path, &rng) }
            if !clean, from != nil, rng.chance(12) { mutatePath(&from!, &rng) }

            var members: [(String, CMutVal?)] = []
            if clean || !rng.chance(2) {
                members.append(("op", !clean && rng.chance(2) ? scalar(pd) : yyjson_mut_strcpy(pd, opName)))
            }
            if clean || !rng.chance(2) {
                members.append(("path", !clean && rng.chance(2) ? yyjson_mut_uint(pd, 1) : pathValue(pd, path)))
            }
            if let value, clean || !rng.chance(3) {
                members.append(("value", value))
            }
            if let from, clean || !rng.chance(3) {
                members.append(("from", !clean && rng.chance(2) ? yyjson_mut_null(pd) : pathValue(pd, from)))
            }
            if rng.chance(10) { members.append((rng.pick(["extra", "valu", "values", "pat", "paths", "fro", "froms", "o", "opp"]), scalar(pd))) }
            if !clean, rng.chance(5) { members.append(("op", yyjson_mut_strcpy(pd, "test"))) }
            for i in stride(from: members.count - 1, to: 0, by: -1) {
                members.swapAt(i, rng.below(i + 1))
            }
            for (k, v) in members {
                yyjson_mut_obj_add(op, yyjson_mut_strcpy(pd, k), v)
            }

            var applied = false
            if let single = yyjson_mut_arr(pd), let copy = yyjson_mut_val_mut_copy(pd, op) {
                yyjson_mut_arr_append(single, copy)
                if let next = yyjson_mut_patch(work, root, single, nil) {
                    root = next
                    applied = true
                }
            }
            if applied || !clean { yyjson_mut_arr_append(patch, op) }
            if !applied, !clean, rng.chance(70) { break }
        }
        guard let text = yyjson_mut_val_write(patch, 0, nil) else { return nil }
        defer { free(text) }
        return Array(String(cString: text).utf8)
    }

    func documentNode(_ pd: CMutDoc?, _ depth: Int) -> CMutVal? {
        let r = depth == 0 ? rng.below(70) : rng.below(100)
        if depth < 5, r < 35 {
            let obj = yyjson_mut_obj(pd)
            for i in 0 ..< rng.below(7) {
                let key = rng.chance(60) ? rng.pick(smallKeys) : "k\(i)"
                yyjson_mut_obj_add(obj, yyjson_mut_strcpy(pd, key), documentNode(pd, depth + 1))
            }
            return obj
        }
        if depth < 5, r < 70 {
            let arr = yyjson_mut_arr(pd)
            for _ in 0 ..< rng.below(7) { yyjson_mut_arr_append(arr, documentNode(pd, depth + 1)) }
            return arr
        }
        return scalar(pd)
    }

    func generateDocument() -> [UInt8]? {
        guard let pd = yyjson_mut_doc_new(nil) else { return nil }
        defer { yyjson_mut_doc_free(pd) }
        guard let node = documentNode(pd, 0), let text = yyjson_mut_val_write(node, 0, nil) else { return nil }
        defer { free(text) }
        return Array(String(cString: text).utf8)
    }

    func mergeNode(_ pd: CMutDoc?, _ node: CVal?, _ depth: Int) -> CMutVal? {
        if let node, yyjson_is_obj(node), rng.chance(85), depth < 8 {
            let obj = yyjson_mut_obj(pd)
            var iter = yyjson_obj_iter_with(node)
            while let key = yyjson_obj_iter_next(&iter) {
                let val = yyjson_obj_iter_get_val(key)
                let r = rng.below(100)
                var member: CMutVal?
                if r < 25 {
                    member = yyjson_mut_null(pd)
                } else if r < 50 {
                    member = mergeNode(pd, val, depth + 1)
                } else if r < 62 {
                    member = scalar(pd)
                } else if r < 70 {
                    member = yyjson_val_mut_copy(pd, val)
                } else {
                    continue
                }
                yyjson_mut_obj_add(obj, yyjson_mut_strncpy(pd, yyjson_get_str(key), yyjson_get_len(key)), member)
            }
            for _ in 0 ..< rng.below(3) {
                let member = rng.chance(30) ? mergeNode(pd, nil, depth + 1) : scalar(pd)
                yyjson_mut_obj_add(obj, yyjson_mut_strcpy(pd, rng.pick(smallKeys)), member)
            }
            return obj
        }
        if rng.chance(50), depth < 6 {
            let obj = yyjson_mut_obj(pd)
            for _ in 0 ..< rng.below(4) {
                let member = rng.chance(40) ? yyjson_mut_null(pd) : (rng.chance(30) ? mergeNode(pd, nil, depth + 1) : scalar(pd))
                yyjson_mut_obj_add(obj, yyjson_mut_strcpy(pd, rng.pick(smallKeys)), member)
            }
            return obj
        }
        if let node, rng.chance(30) { return yyjson_val_mut_copy(pd, node) }
        return scalar(pd)
    }

    func generateMergePatch(_ src: ParsedPair) -> [UInt8]? {
        guard let pd = yyjson_mut_doc_new(nil) else { return nil }
        defer { yyjson_mut_doc_free(pd) }
        guard let node = mergeNode(pd, src.croot, 0), let text = yyjson_mut_val_write(node, 0, nil) else { return nil }
        defer { free(text) }
        return Array(String(cString: text).utf8)
    }
}

func runPatchChecks(_ args: [String]) {
    guard args.count >= 1 else {
        print("usage: tjson-diff patch <json-dir> [iterations]")
        exit(2)
    }
    let iterations = args.count >= 2 ? Int(args[1]) ?? 40 : 40
    let files = collectFiles(args[0])
    print("files: \(files.count)")

    let runner = PatchRunner(seed: 0xBEEF_F00D_1234_0001)
    runner.runUpstreamVectors()
    print("upstream vectors done, checks: \(checks), failures: \(failures)")
    runner.runNumericTextVectors()
    runner.runNumericBuilderVectors()
    print("numeric vectors done, checks: \(checks), failures: \(failures)")

    var corpus: [(String, [UInt8])] = []
    for path in files {
        guard let data = FileManager.default.contents(atPath: path) else { continue }
        let bytes = [UInt8](data)
        guard let p = parseBoth(bytes, 0) else { continue }
        p.free()
        corpus.append((String(path.dropFirst(args[0].count + 1)), bytes))
    }
    print("parseable files: \(corpus.count)")

    let synthetic = corpus.count * 2
    for i in 0 ..< synthetic {
        if let text = runner.generateDocument() {
            corpus.append(("synthetic#\(i)", text))
        }
    }
    print("synthetic documents: \(synthetic)")

    for (fileName, bytes) in corpus {
        guard let src = parseBoth(bytes, 0) else {
            runner.name = fileName
            runner.fail("document did not parse")
            continue
        }
        totalBytes += Int64(bytes.count)
        for i in 0 ..< iterations {
            if let text = runner.generatePatch(src) {
                runner.name = "\(fileName) patch#\(i) \(String(decoding: text.prefix(300), as: UTF8.self))"
                if let patch = parseBoth(text) {
                    _ = runner.sweep(.patch, src, patch, limit: 6)
                    _ = runner.sweep(.mutPatch, src, patch, limit: 6)
                    patch.free()
                } else {
                    runner.fail("generated patch did not parse")
                }
            }
            if let text = runner.generateMergePatch(src) {
                runner.name = "\(fileName) merge#\(i) \(String(decoding: text.prefix(300), as: UTF8.self))"
                if let patch = parseBoth(text) {
                    _ = runner.sweep(.mergePatch, src, patch, limit: 6)
                    _ = runner.sweep(.mutMergePatch, src, patch, limit: 6)
                    patch.free()
                } else {
                    runner.fail("generated merge patch did not parse")
                }
            }
        }
        for _ in 0 ..< max(1, iterations / 8) {
            let (otherName, otherBytes) = corpus[runner.rng.below(corpus.count)]
            guard let other = parseBoth(otherBytes, 0) else { continue }
            runner.name = "\(fileName) x \(otherName)"
            runner.all(src, other, limit: 4)
            other.free()
        }
        src.free()
    }
}
