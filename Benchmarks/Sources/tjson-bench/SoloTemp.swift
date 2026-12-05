import CYYJSON
import Foundation
@_spi(Testing) import TJSON

func soloWrite(_ path: String, _ flags: UInt32, _ impl: String, _ iterations: Int) {
    let bytes = [UInt8](FileManager.default.contents(atPath: path)!)
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let cdoc = yyjson_read_opts(cptr, raw.count, 0, nil, nil)!
        let sdoc = try! UnsafeJSONDocument.read(raw)
        if impl == "c" {
            for _ in 0 ..< iterations {
                var len = 0
                let out = yyjson_write_opts(cdoc, flags, nil, &len, nil)
                free(out)
            }
        } else if impl == "s" {
            for _ in 0 ..< iterations {
                let out = try! sdoc.write(options: JSONWriteOptions(rawValue: flags))
                free(out.baseAddress)
            }
        }
    }
}

func crossCopy(_ path: String, _ iterations: Int) {
    let bytes = [UInt8](FileManager.default.contents(atPath: path)!)
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let cdoc = yyjson_read_opts(cptr, raw.count, 0, nil, nil)!
        let sdoc = try! UnsafeJSONDocument.read(raw)
        let cm = yyjson_doc_mut_copy(cdoc, nil)!
        let sm = spiDocMutCopy(sdoc.spiPointer, nil)!
        let croot = UnsafeMutableRawPointer(yyjson_mut_doc_get_root(cm)!)
        let sroot = spiMutDocGetRoot(sm)!
        func time(_ label: String, _ body: () -> Void) {
            for _ in 0 ..< 20 { body() }
            let start = now()
            for _ in 0 ..< iterations { body() }
            let ns = Double(now() - start) / Double(iterations)
            print("\(label): \(String(format: "%.1f", ns / 1000)) us/iter")
        }
        for _ in 0 ..< 2 {
            time("C code, C-made doc    ") { yyjson_doc_free(yyjson_mut_val_imut_copy(croot.assumingMemoryBound(to: yyjson_mut_val.self), nil)) }
            time("C code, Swift-made doc") { yyjson_doc_free(yyjson_mut_val_imut_copy(sroot.assumingMemoryBound(to: yyjson_mut_val.self), nil)) }
            time("Swift code, C-made doc") { spiFreeDocument(spiMutValImutCopy(croot, nil)) }
            time("Swift code, Swift doc ") { spiFreeDocument(spiMutValImutCopy(sroot, nil)) }
        }
    }
}

func soloCopy(_ path: String, _ impl: String, _ iterations: Int) {
    let bytes = [UInt8](FileManager.default.contents(atPath: path)!)
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let cdoc = yyjson_read_opts(cptr, raw.count, 0, nil, nil)!
        let cm = yyjson_doc_mut_copy(cdoc, nil)!
        let croot = UnsafeMutableRawPointer(yyjson_mut_doc_get_root(cm)!)
        let start = now()
        if impl == "c" {
            for _ in 0 ..< iterations { yyjson_doc_free(yyjson_mut_val_imut_copy(croot.assumingMemoryBound(to: yyjson_mut_val.self), nil)) }
        } else {
            for _ in 0 ..< iterations { spiFreeDocument(spiMutValImutCopy(croot, nil)) }
        }
        print("\(impl): \(String(format: "%.1f", Double(now() - start) / Double(iterations) / 1000)) us/iter")
    }
}

func soloGet(_ impl: String, _ size: Int, _ iterations: Int) {
    let keyLength = CommandLine.arguments.count > 5 ? Int(CommandLine.arguments[5])! : 9
    let keys = UnsafeMutablePointer<UInt8>.allocate(capacity: size * (keyLength + 1))
    for i in 0 ..< size {
        let text = Array(String(format: "key%06d", i).utf8)
        for j in 0 ..< keyLength { keys[i * (keyLength + 1) + j] = text[j] }
        keys[i * (keyLength + 1) + keyLength] = 0
    }
    let ckeys = UnsafeRawPointer(keys).assumingMemoryBound(to: CChar.self)
    let cdoc = yyjson_mut_doc_new(nil)
    let sdoc = spiMutDocNew(nil)
    let cobj = yyjson_mut_obj(cdoc)
    let sobj = spiMutObj(sdoc)
    for i in 0 ..< size {
        yyjson_mut_obj_add(cobj, yyjson_mut_strn(cdoc, ckeys + i * (keyLength + 1), keyLength), yyjson_mut_uint(cdoc, UInt64(i)))
        _ = spiMutObjAdd(sobj, spiMutStrn(sdoc, keys + i * (keyLength + 1), keyLength), spiMutUInt(sdoc, UInt64(i)))
    }
    var found = 0
    let start = now()
    if impl == "c" {
        for _ in 0 ..< iterations {
            for i in 0 ..< size {
                if yyjson_mut_obj_getn(cobj, ckeys + i * (keyLength + 1), keyLength) != nil { found &+= 1 }
            }
        }
    } else {
        for _ in 0 ..< iterations {
            for i in 0 ..< size {
                if spiMutObjGetn(sobj, keys + i * (keyLength + 1), keyLength) != nil { found &+= 1 }
            }
        }
    }
    print("\(impl): \(String(format: "%.2f", Double(now() - start) / Double(iterations * size))) ns/op found \(found)")
}

@inline(never)
func opaque(_ value: Int) -> Int {
    CommandLine.arguments.count > 100 ? value &+ 1 : value
}

func soloBuild(_ impl: String, _ iterations: Int) {
    let kind = CommandLine.arguments.count > 4 ? CommandLine.arguments[4] : "strncpy"
    let keyLength = opaque(9)
    let keyCount = opaque(200_000)
    let arrayCount = opaque(1_000_000)
    let keys = UnsafeMutablePointer<UInt8>.allocate(capacity: keyCount * (keyLength + 1))
    for i in 0 ..< keyCount {
        let text = Array(String(format: "key%06d", i).utf8)
        for j in 0 ..< keyLength { keys[i * (keyLength + 1) + j] = text[j] }
        keys[i * (keyLength + 1) + keyLength] = 0
    }
    let ckeys = UnsafeRawPointer(keys).assumingMemoryBound(to: CChar.self)
    var best = UInt64.max
    var ops = 0
    for _ in 0 ..< iterations {
        let start = now()
        switch (kind, impl) {
        case ("strncpy", "c"):
            let doc = yyjson_mut_doc_new(nil)
            let arr = yyjson_mut_arr(doc)
            for _ in 0 ..< 5 {
                for i in 0 ..< keyCount {
                    yyjson_mut_arr_append(arr, yyjson_mut_strncpy(doc, ckeys + i * (keyLength + 1), keyLength))
                }
            }
            yyjson_mut_doc_free(doc)
            ops = keyCount * 5
        case ("strncpy", _):
            let doc = spiMutDocNew(nil)
            let arr = spiMutArr(doc)
            for _ in 0 ..< 5 {
                for i in 0 ..< keyCount {
                    _ = spiMutArrAppend(arr, spiMutStrncpy(doc, keys + i * (keyLength + 1), keyLength))
                }
            }
            spiMutDocFree(doc)
            ops = keyCount * 5
        case ("uint", "c"):
            let doc = yyjson_mut_doc_new(nil)
            let arr = yyjson_mut_arr(doc)
            for i in 0 ..< arrayCount {
                yyjson_mut_arr_append(arr, yyjson_mut_uint(doc, UInt64(i)))
            }
            yyjson_mut_doc_free(doc)
            ops = arrayCount
        case ("uint", _):
            let doc = spiMutDocNew(nil)
            let arr = spiMutArr(doc)
            for i in 0 ..< arrayCount {
                _ = spiMutArrAppend(arr, spiMutUInt(doc, UInt64(i)))
            }
            spiMutDocFree(doc)
            ops = arrayCount
        case ("prepend", "c"):
            let doc = yyjson_mut_doc_new(nil)
            let arr = yyjson_mut_arr(doc)
            for i in 0 ..< keyCount {
                yyjson_mut_arr_prepend(arr, yyjson_mut_real(doc, Double(i)))
            }
            var removed = 0
            while yyjson_mut_arr_remove_first(arr) != nil { removed &+= 1 }
            yyjson_mut_doc_free(doc)
            ops = keyCount * 2
        default:
            let doc = spiMutDocNew(nil)
            let arr = spiMutArr(doc)
            for i in 0 ..< keyCount {
                _ = spiMutArrPrepend(arr, spiMutReal(doc, Double(i)))
            }
            var removed = 0
            while spiMutArrRemoveFirst(arr) != nil { removed &+= 1 }
            spiMutDocFree(doc)
            ops = keyCount * 2
        }
        best = min(best, now() - start)
    }
    print("\(kind) \(impl): best \(String(format: "%.3f", Double(best) / Double(ops))) ns/op")
}

func soloRace(_ kind: String, _ iterations: Int, _ constant: Bool) {
    let keyLength = constant ? 9 : opaque(9)
    let keyCount = constant ? 200_000 : opaque(200_000)
    let arrayCount = constant ? 1_000_000 : opaque(1_000_000)
    let keys = UnsafeMutablePointer<UInt8>.allocate(capacity: keyCount * (keyLength + 1))
    for i in 0 ..< keyCount {
        let text = Array(String(format: "key%06d", i).utf8)
        for j in 0 ..< keyLength { keys[i * (keyLength + 1) + j] = text[j] }
        keys[i * (keyLength + 1) + keyLength] = 0
    }
    let ckeys = UnsafeRawPointer(keys).assumingMemoryBound(to: CChar.self)
    var ops = 0
    @inline(never) func runC() {
        switch kind {
        case "strncpy":
            let doc = yyjson_mut_doc_new(nil)
            let arr = yyjson_mut_arr(doc)
            for _ in 0 ..< 5 {
                for i in 0 ..< keyCount {
                    yyjson_mut_arr_append(arr, yyjson_mut_strncpy(doc, ckeys + i * (keyLength + 1), keyLength))
                }
            }
            yyjson_mut_doc_free(doc)
            ops = keyCount * 5
        case "uint":
            let doc = yyjson_mut_doc_new(nil)
            let arr = yyjson_mut_arr(doc)
            for i in 0 ..< arrayCount {
                yyjson_mut_arr_append(arr, yyjson_mut_uint(doc, UInt64(i)))
            }
            yyjson_mut_doc_free(doc)
            ops = arrayCount
        default:
            let doc = yyjson_mut_doc_new(nil)
            let arr = yyjson_mut_arr(doc)
            for i in 0 ..< keyCount {
                yyjson_mut_arr_prepend(arr, yyjson_mut_real(doc, Double(i)))
            }
            var removed = 0
            while yyjson_mut_arr_remove_first(arr) != nil { removed &+= 1 }
            precondition(removed == keyCount)
            yyjson_mut_doc_free(doc)
            ops = keyCount * 2
        }
    }
    @inline(never) func runS() {
        switch kind {
        case "strncpy":
            let doc = spiMutDocNew(nil)
            let arr = spiMutArr(doc)
            for _ in 0 ..< 5 {
                for i in 0 ..< keyCount {
                    _ = spiMutArrAppend(arr, spiMutStrncpy(doc, keys + i * (keyLength + 1), keyLength))
                }
            }
            spiMutDocFree(doc)
            ops = keyCount * 5
        case "uint":
            let doc = spiMutDocNew(nil)
            let arr = spiMutArr(doc)
            for i in 0 ..< arrayCount {
                _ = spiMutArrAppend(arr, spiMutUInt(doc, UInt64(i)))
            }
            spiMutDocFree(doc)
            ops = arrayCount
        default:
            let doc = spiMutDocNew(nil)
            let arr = spiMutArr(doc)
            for i in 0 ..< keyCount {
                _ = spiMutArrPrepend(arr, spiMutReal(doc, Double(i)))
            }
            var removed = 0
            while spiMutArrRemoveFirst(arr) != nil { removed &+= 1 }
            precondition(removed == keyCount)
            spiMutDocFree(doc)
            ops = keyCount * 2
        }
    }
    var cTotal: UInt64 = 0, sTotal: UInt64 = 0, cBest = UInt64.max, sBest = UInt64.max
    runC()
    runS()
    for iteration in 0 ..< iterations {
        if iteration & 1 == 0 {
            var t = now(); runC(); var d = now() - t; cTotal += d; cBest = min(cBest, d)
            t = now(); runS(); d = now() - t; sTotal += d; sBest = min(sBest, d)
        } else {
            var t = now(); runS(); var d = now() - t; sTotal += d; sBest = min(sBest, d)
            t = now(); runC(); d = now() - t; cTotal += d; cBest = min(cBest, d)
        }
    }
    let n = Double(iterations * ops)
    print(String(format: "%@ %@: mean C %.3f Swift %.3f (%.1f%%)  best C %.3f Swift %.3f (%.1f%%)", kind, constant ? "const" : "opaque",
                 Double(cTotal) / n, Double(sTotal) / n, 100 * Double(cTotal) / Double(sTotal),
                 Double(cBest) / Double(ops), Double(sBest) / Double(ops), 100 * Double(cBest) / Double(sBest)))
}

func slotCheck(budget: Double) {
    let keyCount = 200_000
    func line(_ name: String, _ a: Measurement, _ b: Measurement) {
        let ops = Double(keyCount * 2)
        let am = Double(a.total) / Double(a.runs) / ops
        let bm = Double(b.total) / Double(b.runs) / ops
        let ab = Double(a.best) / ops
        let bb = Double(b.best) / ops
        print(String(format: "%@  mean A %.3f B %.3f (%.1f%%)  best A %.3f B %.3f (%.1f%%)", name, am, bm, am / bm * 100, ab, bb, ab / bb * 100))
    }
    var (a, b) = race(
        budget: budget,
        {
            let doc = yyjson_mut_doc_new(nil)
            let arr = yyjson_mut_arr(doc)
            for i in 0 ..< keyCount {
                yyjson_mut_arr_prepend(arr, yyjson_mut_real(doc, Double(i)))
            }
            var removed = 0
            while yyjson_mut_arr_remove_first(arr) != nil { removed &+= 1 }
            precondition(removed == keyCount)
            yyjson_mut_doc_free(doc)
        },
        {
            let doc = yyjson_mut_doc_new(nil)
            let arr = yyjson_mut_arr(doc)
            for i in 0 ..< keyCount {
                yyjson_mut_arr_prepend(arr, yyjson_mut_real(doc, Double(i)))
            }
            var removed = 0
            while yyjson_mut_arr_remove_first(arr) != nil { removed &+= 1 }
            precondition(removed == keyCount)
            yyjson_mut_doc_free(doc)
        }
    )
    line("A=C     B=C    ", a, b)
    (a, b) = race(
        budget: budget,
        {
            let doc = spiMutDocNew(nil)
            let arr = spiMutArr(doc)
            for i in 0 ..< keyCount {
                _ = spiMutArrPrepend(arr, spiMutReal(doc, Double(i)))
            }
            var removed = 0
            while spiMutArrRemoveFirst(arr) != nil { removed &+= 1 }
            precondition(removed == keyCount)
            spiMutDocFree(doc)
        },
        {
            let doc = spiMutDocNew(nil)
            let arr = spiMutArr(doc)
            for i in 0 ..< keyCount {
                _ = spiMutArrPrepend(arr, spiMutReal(doc, Double(i)))
            }
            var removed = 0
            while spiMutArrRemoveFirst(arr) != nil { removed &+= 1 }
            precondition(removed == keyCount)
            spiMutDocFree(doc)
        }
    )
    line("A=Swift B=Swift", a, b)
    (a, b) = race(
        budget: budget,
        {
            let doc = spiMutDocNew(nil)
            let arr = spiMutArr(doc)
            for i in 0 ..< keyCount {
                _ = spiMutArrPrepend(arr, spiMutReal(doc, Double(i)))
            }
            var removed = 0
            while spiMutArrRemoveFirst(arr) != nil { removed &+= 1 }
            precondition(removed == keyCount)
            spiMutDocFree(doc)
        },
        {
            let doc = yyjson_mut_doc_new(nil)
            let arr = yyjson_mut_arr(doc)
            for i in 0 ..< keyCount {
                yyjson_mut_arr_prepend(arr, yyjson_mut_real(doc, Double(i)))
            }
            var removed = 0
            while yyjson_mut_arr_remove_first(arr) != nil { removed &+= 1 }
            precondition(removed == keyCount)
            yyjson_mut_doc_free(doc)
        }
    )
    line("A=Swift B=C    ", a, b)
    (a, b) = race(
        budget: budget,
        {
            let doc = yyjson_mut_doc_new(nil)
            let arr = yyjson_mut_arr(doc)
            for i in 0 ..< keyCount {
                yyjson_mut_arr_prepend(arr, yyjson_mut_real(doc, Double(i)))
            }
            var removed = 0
            while yyjson_mut_arr_remove_first(arr) != nil { removed &+= 1 }
            precondition(removed == keyCount)
            yyjson_mut_doc_free(doc)
        },
        {
            let doc = spiMutDocNew(nil)
            let arr = spiMutArr(doc)
            for i in 0 ..< keyCount {
                _ = spiMutArrPrepend(arr, spiMutReal(doc, Double(i)))
            }
            var removed = 0
            while spiMutArrRemoveFirst(arr) != nil { removed &+= 1 }
            precondition(removed == keyCount)
            spiMutDocFree(doc)
        }
    )
    line("A=C     B=Swift", a, b)
}

func iterSlot(mode: String, size: Int, budget: Double) {
    let keyLength = 9
    let keys = UnsafeMutablePointer<UInt8>.allocate(capacity: size * (keyLength + 1))
    for i in 0 ..< size {
        let text = String(format: "key%06d", i)
        var bytes = Array(text.utf8)
        bytes.append(0)
        for j in 0 ... keyLength { keys[i * (keyLength + 1) + j] = bytes[j] }
    }
    let ckeys = UnsafeRawPointer(keys).assumingMemoryBound(to: CChar.self)
    let c1 = yyjson_mut_doc_new(nil)
    let s1 = spiMutDocNew(nil)
    let c2 = yyjson_mut_doc_new(nil)
    let s2 = spiMutDocNew(nil)
    let co1 = yyjson_mut_obj(c1)
    let so1 = spiMutObj(s1)
    let co2 = yyjson_mut_obj(c2)
    let so2 = spiMutObj(s2)
    for i in 0 ..< size {
        yyjson_mut_obj_add(co1, yyjson_mut_strn(c1, ckeys + i * (keyLength + 1), keyLength), yyjson_mut_uint(c1, UInt64(i)))
        _ = spiMutObjAdd(so1, spiMutStrn(s1, keys + i * (keyLength + 1), keyLength), spiMutUInt(s1, UInt64(i)))
        if mode != "orig" {
            yyjson_mut_obj_add(co2, yyjson_mut_strn(c2, ckeys + i * (keyLength + 1), keyLength), yyjson_mut_uint(c2, UInt64(i)))
            _ = spiMutObjAdd(so2, spiMutStrn(s2, keys + i * (keyLength + 1), keyLength), spiMutUInt(s2, UInt64(i)))
        }
    }
    let rounds = max(1, 65536 / (size * size / 8 + size))
    let expected = UInt64(size * (size - 1) / 2 * rounds * 8)
    @inline(never) func runC(_ obj: UnsafeMutablePointer<yyjson_mut_val>?) {
        var sum: UInt64 = 0
        for _ in 0 ..< rounds * 8 {
            var iter = yyjson_mut_obj_iter()
            yyjson_mut_obj_iter_init(obj, &iter)
            while let key = yyjson_mut_obj_iter_next(&iter) {
                sum &+= yyjson_mut_obj_iter_get_val(key).pointee.uni.u64
            }
        }
        precondition(sum == expected)
    }
    @inline(never) func runS(_ obj: UnsafeMutableRawPointer?) {
        var sum: UInt64 = 0
        for _ in 0 ..< rounds * 8 {
            var iter = yyjson_mut_obj_iter()
            _ = spiMutObjIterInit(obj, &iter)
            while let key = spiMutObjIterNext(&iter) {
                sum &+= spiMutObjIterGetVal(key)!.assumingMemoryBound(to: yyjson_mut_val.self).pointee.uni.u64
            }
        }
        precondition(sum == expected)
    }
    let sc1 = UnsafeMutableRawPointer(so1)?.assumingMemoryBound(to: yyjson_mut_val.self)
    let cs1 = UnsafeMutableRawPointer(co1)
    let a: Measurement
    let b: Measurement
    switch mode {
    case "orig", "cs": (a, b) = race(budget: budget, { runC(co1) }, { runS(so1) })
    case "cc": (a, b) = race(budget: budget, { runC(co1) }, { runC(co2) })
    case "ss": (a, b) = race(budget: budget, { runS(so1) }, { runS(so2) })
    case "same-c": (a, b) = race(budget: budget, { runC(co1) }, { runS(cs1) })
    case "same-s": (a, b) = race(budget: budget, { runC(sc1) }, { runS(so1) })
    case "swap": (a, b) = race(budget: budget, { runC(sc1) }, { runS(cs1) })
    default: fatalError()
    }
    let ops = Double(size * rounds * 8)
    print(String(format: "%@ %d  A %.3f B %.3f  %.1f", mode, size, Double(a.best) / ops, Double(b.best) / ops, Double(a.best) / Double(b.best) * 100))
}

func crossMutCopy(_ path: String, _ iterations: Int) {
    let bytes = [UInt8](FileManager.default.contents(atPath: path)!)
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let cdoc = yyjson_read_opts(cptr, raw.count, 0, nil, nil)!
        let sdoc = try! UnsafeJSONDocument.read(raw)
        let cm = yyjson_doc_mut_copy(cdoc, nil)!
        let sm = spiDocMutCopy(sdoc.spiPointer, nil)!
        let croot = UnsafeMutableRawPointer(yyjson_mut_doc_get_root(cm)!)
        let sroot = spiMutDocGetRoot(sm)!
        print("C-made root \(croot), Swift-made root \(sroot)")
        func time(_ label: String, _ body: () -> Void) {
            for _ in 0 ..< 20 { body() }
            var best = UInt64.max
            for _ in 0 ..< iterations {
                let start = now()
                body()
                best = min(best, now() - start)
            }
            print("\(label): \(String(format: "%.1f", Double(best) / 1000)) us")
        }
        func withC(_ root: UnsafeMutableRawPointer) {
            let d = yyjson_mut_doc_new(nil)
            let v = yyjson_mut_val_mut_copy(d, root.assumingMemoryBound(to: yyjson_mut_val.self))
            precondition(v != nil)
            yyjson_mut_doc_free(d)
        }
        func withSwift(_ root: UnsafeMutableRawPointer) {
            let d = spiMutDocNew(nil)
            let v = spiMutValMutCopy(d, root)
            precondition(v != nil)
            spiMutDocFree(d)
        }
        func firstChild(_ root: UnsafeMutableRawPointer) -> UInt {
            let last = root.assumingMemoryBound(to: yyjson_mut_val.self).pointee.uni.ptr!
            return UInt(bitPattern: last.assumingMemoryBound(to: yyjson_mut_val.self).pointee.next)
        }
        func placement(_ label: String, _ root: UnsafeMutableRawPointer, swift: Bool) {
            let dst: UInt
            if swift {
                let d = spiMutDocNew(nil)
                dst = firstChild(spiMutValMutCopy(d, root)!)
                spiMutDocFree(d)
            } else {
                let d = yyjson_mut_doc_new(nil)
                dst = firstChild(UnsafeMutableRawPointer(yyjson_mut_val_mut_copy(d, root.assumingMemoryBound(to: yyjson_mut_val.self))!))
                yyjson_mut_doc_free(d)
            }
            let src = firstChild(root)
            print("\(label): first source element at ...\(String(src & 0xFFF, radix: 16)), first copy at ...\(String(dst & 0xFFF, radix: 16)), (source - copy) mod 4096 = \((src &- dst) & 0xFFF)")
        }
        for _ in 0 ..< 25 { withC(croot); withSwift(croot) }
        placement("C code, C-made doc    ", croot, swift: false)
        placement("C code, Swift-made doc", sroot, swift: false)
        placement("Swift code, C-made doc", croot, swift: true)
        placement("Swift code, Swift doc ", sroot, swift: true)
        let only = getenv("TJSON_ONLY").map { Int(String(cString: $0))! }
        for _ in 0 ..< 3 {
            if only == nil || only == 0 { time("C code, C-made doc    ") { withC(croot) } }
            if only == nil || only == 1 { time("C code, Swift-made doc") { withC(sroot) } }
            if only == nil || only == 2 { time("Swift code, C-made doc") { withSwift(croot) } }
            if only == nil || only == 3 { time("Swift code, Swift doc ") { withSwift(sroot) } }
        }
    }
}

func soloRead(_ path: String, _ impl: String, _ iterations: Int) {
    let bytes = [UInt8](FileManager.default.contents(atPath: path)!)
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        if impl == "c" {
            for _ in 0 ..< iterations { yyjson_doc_free(yyjson_read_opts(cptr, raw.count, 0, nil, nil)) }
        } else {
            for _ in 0 ..< iterations { try! UnsafeJSONDocument.read(raw).free() }
        }
    }
}

func soloImut(_ path: String, _ impl: String, _ iterations: Int) {
    let bytes = [UInt8](FileManager.default.contents(atPath: path)!)
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let cdoc = yyjson_read_opts(cptr, raw.count, 0, nil, nil)
        let sdoc = try! UnsafeJSONDocument.read(raw)
        let sptr = sdoc.spiPointer
        let source = CommandLine.arguments.count > 5 ? CommandLine.arguments[5] : impl
        let start = now()
        if impl == "c" {
            let from = source == "c" ? cdoc : sptr.assumingMemoryBound(to: yyjson_doc.self)
            for _ in 0 ..< iterations { yyjson_mut_doc_free(yyjson_doc_mut_copy(from, nil)) }
        } else {
            let from = source == "c" ? UnsafeMutableRawPointer(cdoc) : sptr
            for _ in 0 ..< iterations { spiMutDocFree(spiDocMutCopy(from, nil)) }
        }
        print("\(impl) on \(source)-made: \(String(format: "%.2f", Double(now() - start) / Double(iterations) / 1000)) us/iter")
    }
}
