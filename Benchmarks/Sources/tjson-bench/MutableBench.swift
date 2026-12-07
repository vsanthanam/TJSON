import CYYJSON
import Foundation
@_spi(Testing) import TJSON

struct PathSet {
    var storage: UnsafeMutablePointer<UInt8>
    var offsets: [Int] = []
    var lengths: [Int] = []
}

private func selected(_ group: String) -> Bool {
    enabled(group) || "mutable".hasPrefix(filter)
}

private func race(_ group: String, budget: Double, _ a: () -> Void, _ b: () -> Void) -> (Measurement, Measurement) {
    guard selected(group) else { return (Measurement(), Measurement()) }
    return race(budget: budget, a, b)
}

@inline(never) @_optimize(none)
func runtimeValue(_ value: Int) -> Int {
    value
}

private func byteLine(_ group: String, _ name: String, _ bytes: Int, _ c: Measurement, _ s: Measurement) {
    guard selected(group) else { return }
    line(group, name, bytes, c, s)
}

private func opLine(_ group: String, _ name: String, _ ops: Int, _ c: Measurement, _ s: Measurement) {
    guard selected(group) else { return }
    operationLine(group, name, ops, c, s)
}

private func appendPathToken(_ out: inout [UInt8], _ token: UnsafeRawBufferPointer) {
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

func makePaths(_ root: UnsafeMutablePointer<yyjson_val>, count: Int) -> PathSet {
    var all: [UInt8] = []
    var offsets: [Int] = []
    var lengths: [Int] = []
    var state: UInt64 = 0x1234_5678_9ABC_DEF1
    func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    for _ in 0 ..< count {
        var path: [UInt8] = []
        var node: UnsafeMutablePointer<yyjson_val>? = root
        var depth = 0
        while let cur = node, depth < 24 {
            if yyjson_is_arr(cur) {
                let len = yyjson_arr_size(cur)
                if len == 0 { break }
                let idx = Int(next() % UInt64(len))
                Array(String(idx).utf8).withUnsafeBytes { appendPathToken(&path, $0) }
                node = yyjson_arr_get(cur, idx)
            } else if yyjson_is_obj(cur) {
                let len = yyjson_obj_size(cur)
                if len == 0 { break }
                let idx = Int(next() % UInt64(len))
                var iter = yyjson_obj_iter_with(cur)
                var key: UnsafeMutablePointer<yyjson_val>?
                for _ in 0 ... idx { key = yyjson_obj_iter_next(&iter) }
                guard let key else { break }
                appendPathToken(&path, UnsafeRawBufferPointer(start: yyjson_get_str(key), count: yyjson_get_len(key)))
                node = yyjson_obj_iter_get_val(key)
            } else {
                break
            }
            depth += 1
        }
        offsets.append(all.count)
        lengths.append(path.count)
        all += path
        all.append(0)
    }
    let storage = UnsafeMutablePointer<UInt8>.allocate(capacity: all.count + 1)
    storage.initialize(from: all, count: all.count)
    return PathSet(storage: storage, offsets: offsets, lengths: lengths)
}

private func benchCopies(_ name: String, _ bytes: [UInt8], budget: Double) {
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let cdoc = yyjson_read_opts(cptr, raw.count, 0, setupAllocatorC, nil)!
        let sdoc = try! UnsafeJSONDocument.read(raw, allocator: setupAllocator)
        defer {
            yyjson_doc_free(cdoc)
            sdoc.free()
        }
        let sptr = sdoc.spiPointer

        var (c, s) = race(
            "imut-mut-copy",
            budget: budget,
            {
                let m = yyjson_doc_mut_copy(cdoc, nil)
                precondition(m != nil)
                yyjson_mut_doc_free(m)
            },
            {
                let m = spiDocMutCopy(sptr, nil)
                precondition(m != nil)
                spiMutDocFree(m)
            }
        )
        byteLine("imut-mut-copy", name, raw.count, c, s)

        let cm = yyjson_doc_mut_copy(cdoc, setupAllocatorC)
        let sm = spiDocMutCopy(sptr, setupAllocator)
        defer {
            yyjson_mut_doc_free(cm)
            spiMutDocFree(sm)
        }
        let same = ProcessInfo.processInfo.environment["TJSON_BENCH_SOURCE"]
        let csrc = same == "swift" ? sm!.assumingMemoryBound(to: yyjson_mut_doc.self) : cm
        let ssrc = same == "c" ? UnsafeMutableRawPointer(cm) : sm
        (c, s) = race(
            "mut-mut-copy",
            budget: budget,
            {
                let m = yyjson_mut_doc_mut_copy(csrc, nil)
                precondition(m != nil)
                yyjson_mut_doc_free(m)
            },
            {
                let m = spiMutDocMutCopy(ssrc, nil)
                precondition(m != nil)
                spiMutDocFree(m)
            }
        )
        byteLine("mut-mut-copy", name, raw.count, c, s)

        (c, s) = race(
            "mut-imut-copy",
            budget: budget,
            {
                let d = yyjson_mut_doc_imut_copy(cm, nil)
                precondition(d != nil)
                yyjson_doc_free(d)
            },
            {
                let d = spiMutDocImutCopy(sm, nil)
                precondition(d != nil)
                spiFreeDocument(d)
            }
        )
        byteLine("mut-imut-copy", name, raw.count, c, s)
    }
}

private func benchPointers(_ name: String, _ bytes: [UInt8], budget: Double) {
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let cdoc = yyjson_read_opts(cptr, raw.count, 0, setupAllocatorC, nil)!
        let sdoc = try! UnsafeJSONDocument.read(raw, allocator: setupAllocator)
        let cm = yyjson_doc_mut_copy(cdoc, setupAllocatorC)
        let sm = spiDocMutCopy(sdoc.spiPointer, setupAllocator)
        defer {
            yyjson_doc_free(cdoc)
            sdoc.free()
            yyjson_mut_doc_free(cm)
            spiMutDocFree(sm)
        }
        let croot = yyjson_doc_get_root(cdoc)!
        let sroot = sdoc.root.spiPointer
        let cmroot = yyjson_mut_doc_get_root(cm)
        let smroot = spiMutDocGetRoot(sm)
        let paths = makePaths(croot, count: 256)
        defer { paths.storage.deallocate() }
        let count = paths.offsets.count
        let rounds = 8
        let cstorage = UnsafeRawPointer(paths.storage).assumingMemoryBound(to: CChar.self)

        var (c, s) = race(
            "ptr-get",
            budget: budget,
            {
                var found = 0
                for _ in 0 ..< rounds {
                    for i in 0 ..< count {
                        if yyjson_ptr_getn(croot, cstorage + paths.offsets[i], paths.lengths[i]) != nil { found &+= 1 }
                    }
                }
                precondition(found == count * rounds)
            },
            {
                var found = 0
                for _ in 0 ..< rounds {
                    for i in 0 ..< count {
                        if spiPtrGetn(sroot, paths.storage + paths.offsets[i], paths.lengths[i]) != nil { found &+= 1 }
                    }
                }
                precondition(found == count * rounds)
            }
        )
        opLine("ptr-get", name, count * rounds, c, s)

        (c, s) = race(
            "mut-ptr-get",
            budget: budget,
            {
                var found = 0
                for _ in 0 ..< rounds {
                    for i in 0 ..< count {
                        if yyjson_mut_ptr_getn(cmroot, cstorage + paths.offsets[i], paths.lengths[i]) != nil { found &+= 1 }
                    }
                }
                precondition(found == count * rounds)
            },
            {
                var found = 0
                for _ in 0 ..< rounds {
                    for i in 0 ..< count {
                        if spiMutPtrGetn(smroot, paths.storage + paths.offsets[i], paths.lengths[i]) != nil { found &+= 1 }
                    }
                }
                precondition(found == count * rounds)
            }
        )
        opLine("mut-ptr-get", name, count * rounds, c, s)
    }
}

private func benchMerge(_ name: String, _ bytes: [UInt8], budget: Double) {
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let cdoc = yyjson_read_opts(cptr, raw.count, 0, setupAllocatorC, nil)!
        let sdoc = try! UnsafeJSONDocument.read(raw, allocator: setupAllocator)
        let cm = yyjson_doc_mut_copy(cdoc, setupAllocatorC)
        let sm = spiDocMutCopy(sdoc.spiPointer, setupAllocator)
        defer {
            yyjson_doc_free(cdoc)
            sdoc.free()
            yyjson_mut_doc_free(cm)
            spiMutDocFree(sm)
        }
        let croot = yyjson_doc_get_root(cdoc)
        let sroot = sdoc.root.spiPointer
        let cmroot = yyjson_mut_doc_get_root(cm)
        let smroot = spiMutDocGetRoot(sm)
        printPlacement("yyjson", croot)
        printPlacement("TJSON ", sroot)

        var (c, s) = race(
            "merge-patch",
            budget: budget,
            {
                let doc = yyjson_mut_doc_new(nil)
                precondition(yyjson_merge_patch(doc, croot, croot) != nil)
                yyjson_mut_doc_free(doc)
            },
            {
                let doc = spiMutDocNew(nil)
                precondition(spiMergePatch(doc, sroot, sroot) != nil)
                spiMutDocFree(doc)
            }
        )
        byteLine("merge-patch", name, raw.count, c, s)

        (c, s) = race(
            "mut-merge",
            budget: budget,
            {
                let doc = yyjson_mut_doc_new(nil)
                precondition(yyjson_mut_merge_patch(doc, cmroot, cmroot) != nil)
                yyjson_mut_doc_free(doc)
            },
            {
                let doc = spiMutDocNew(nil)
                precondition(spiMutMergePatch(doc, smroot, smroot) != nil)
                spiMutDocFree(doc)
            }
        )
        byteLine("mut-merge", name, raw.count, c, s)
    }
}

private func benchBuild(budget: Double) {
    guard selected("build") || selected("obj-get") || selected("obj-iter") else { return }
    let arrayCount = 1_000_000
    var (c, s) = race(
        "build",
        budget: budget,
        {
            let doc = yyjson_mut_doc_new(nil)
            let arr = yyjson_mut_arr(doc)
            var i: UInt64 = 0
            while i < UInt64(arrayCount) {
                yyjson_mut_arr_append(arr, yyjson_mut_uint(doc, i))
                i &+= 1
            }
            precondition(yyjson_mut_arr_size(arr) == arrayCount)
            yyjson_mut_doc_free(doc)
        },
        {
            let doc = spiMutDocNew(nil)
            let arr = spiMutArr(doc)
            var i: UInt64 = 0
            while i < UInt64(arrayCount) {
                _ = spiMutArrAppend(arr, spiMutUInt(doc, i))
                i &+= 1
            }
            precondition(spiMutArrSize(arr) == arrayCount)
            spiMutDocFree(doc)
        }
    )
    opLine("build", "array append 1M uint", arrayCount, c, s)

    let keyLength = runtimeValue(9)
    let keyCount = 200_000
    let keys = UnsafeMutablePointer<UInt8>.allocate(capacity: keyCount * (keyLength + 1))
    defer { keys.deallocate() }
    for i in 0 ..< keyCount {
        let text = Array(String(format: "key%06d", i).utf8)
        for j in 0 ..< keyLength { keys[i * (keyLength + 1) + j] = text[j] }
        keys[i * (keyLength + 1) + keyLength] = 0
    }
    let ckeys = UnsafeRawPointer(keys).assumingMemoryBound(to: CChar.self)

    (c, s) = race(
        "build",
        budget: budget,
        {
            let doc = yyjson_mut_doc_new(nil)
            let arr = yyjson_mut_arr(doc)
            for round in 0 ..< 5 {
                for i in 0 ..< keyCount {
                    yyjson_mut_arr_append(arr, yyjson_mut_strncpy(doc, ckeys + i * (keyLength + 1), keyLength))
                }
                precondition(yyjson_mut_arr_size(arr) == keyCount * (round + 1))
            }
            yyjson_mut_doc_free(doc)
        },
        {
            let doc = spiMutDocNew(nil)
            let arr = spiMutArr(doc)
            for round in 0 ..< 5 {
                for i in 0 ..< keyCount {
                    _ = spiMutArrAppend(arr, spiMutStrncpy(doc, keys + i * (keyLength + 1), keyLength))
                }
                precondition(spiMutArrSize(arr) == keyCount * (round + 1))
            }
            spiMutDocFree(doc)
        }
    )
    opLine("build", "array append 1M strncpy", keyCount * 5, c, s)

    (c, s) = race(
        "build",
        budget: budget,
        {
            let doc = yyjson_mut_doc_new(nil)
            let obj = yyjson_mut_obj(doc)
            for i in 0 ..< keyCount {
                yyjson_mut_obj_add(obj, yyjson_mut_strn(doc, ckeys + i * (keyLength + 1), keyLength), yyjson_mut_uint(doc, UInt64(i)))
            }
            precondition(yyjson_mut_obj_size(obj) == keyCount)
            yyjson_mut_doc_free(doc)
        },
        {
            let doc = spiMutDocNew(nil)
            let obj = spiMutObj(doc)
            for i in 0 ..< keyCount {
                _ = spiMutObjAdd(obj, spiMutStrn(doc, keys + i * (keyLength + 1), keyLength), spiMutUInt(doc, UInt64(i)))
            }
            precondition(spiMutObjSize(obj) == keyCount)
            spiMutDocFree(doc)
        }
    )
    opLine("build", "object add 200k strn/uint", keyCount, c, s)

    (c, s) = race(
        "build",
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
    opLine("build", "prepend+remove_first 200k", keyCount * 2, c, s)

    for size in [8, 64, 1024] {
        let cdoc = yyjson_mut_doc_new(nil)
        let sdoc = spiMutDocNew(nil)
        let cobj = yyjson_mut_obj(cdoc)
        let sobj = spiMutObj(sdoc)
        for i in 0 ..< size {
            yyjson_mut_obj_add(cobj, yyjson_mut_strn(cdoc, ckeys + i * (keyLength + 1), keyLength), yyjson_mut_uint(cdoc, UInt64(i)))
            _ = spiMutObjAdd(sobj, spiMutStrn(sdoc, keys + i * (keyLength + 1), keyLength), spiMutUInt(sdoc, UInt64(i)))
        }
        let rounds = max(1, 65536 / (size * size / 8 + size))
        (c, s) = race(
            "obj-get",
            budget: budget,
            {
                var found = 0
                for _ in 0 ..< rounds {
                    for i in 0 ..< size {
                        if yyjson_mut_obj_getn(cobj, ckeys + i * (keyLength + 1), keyLength) != nil { found &+= 1 }
                    }
                }
                precondition(found == size * rounds)
            },
            {
                var found = 0
                for _ in 0 ..< rounds {
                    for i in 0 ..< size {
                        if spiMutObjGetn(sobj, keys + i * (keyLength + 1), keyLength) != nil { found &+= 1 }
                    }
                }
                precondition(found == size * rounds)
            }
        )
        opLine("obj-get", "mut_obj_getn \(size) keys", size * rounds, c, s)

        #if TJSON_BENCH_EXTRA
        let (iterC, iterS) = arrangedObjects(cobj, sobj, size)
        #else
        let iterC = cobj
        let iterS = sobj
        #endif
        (c, s) = race(
            "obj-iter",
            budget: budget,
            {
                var sum: UInt64 = 0
                for _ in 0 ..< rounds * 8 {
                    var iter = yyjson_mut_obj_iter()
                    yyjson_mut_obj_iter_init(iterC, &iter)
                    while let key = yyjson_mut_obj_iter_next(&iter) {
                        sum &+= yyjson_mut_obj_iter_get_val(key).pointee.uni.u64
                    }
                }
                precondition(sum == UInt64(size * (size - 1) / 2 * rounds * 8))
            },
            {
                var sum: UInt64 = 0
                for _ in 0 ..< rounds * 8 {
                    var iter = yyjson_mut_obj_iter()
                    _ = spiMutObjIterInit(iterS, &iter)
                    while let key = spiMutObjIterNext(&iter) {
                        sum &+= spiMutObjIterGetVal(key)!.assumingMemoryBound(to: yyjson_mut_val.self).pointee.uni.u64
                    }
                }
                precondition(sum == UInt64(size * (size - 1) / 2 * rounds * 8))
            }
        )
        opLine("obj-iter", "mut_obj_iter \(size) keys", size * rounds * 8, c, s)
        yyjson_mut_doc_free(cdoc)
        spiMutDocFree(sdoc)
    }
}

private func benchPatch(budget: Double) {
    var src = "{"
    for i in 0 ..< 100 {
        src += "\"k\(i)\":[" + (0 ..< 20).map(String.init).joined(separator: ",") + "],"
    }
    src += "\"meta\":{\"a\":{\"b\":{\"c\":[1,2,3],\"d\":\"text\"}}}}"
    var ops: [String] = []
    for i in 0 ..< 60 {
        ops.append("{\"op\":\"add\",\"path\":\"/k\(i)/-\",\"value\":\(i)}")
        ops.append("{\"op\":\"replace\",\"path\":\"/k\(i)/0\",\"value\":\"x\"}")
        ops.append("{\"op\":\"remove\",\"path\":\"/k\(i)/1\"}")
        ops.append("{\"op\":\"copy\",\"from\":\"/k\(i)\",\"path\":\"/c\(i)\"}")
        ops.append("{\"op\":\"move\",\"from\":\"/c\(i)\",\"path\":\"/m\(i)\"}")
        ops.append("{\"op\":\"test\",\"path\":\"/m\(i)/0\",\"value\":\"x\"}")
        ops.append("{\"op\":\"add\",\"path\":\"/meta/a/b/n\(i)\",\"value\":{\"i\":\(i),\"list\":[true,false,null]}}")
        ops.append("{\"op\":\"test\",\"path\":\"/meta/a/b/c\",\"value\":[1.0,2.0,3.0]}")
    }
    let patch = "[" + ops.joined(separator: ",") + "]"
    let srcBytes = Array(src.utf8)
    let patchBytes = Array(patch.utf8)
    srcBytes.withUnsafeBytes { srcRaw in
        patchBytes.withUnsafeBytes { patchRaw in
            let csrc = yyjson_read_opts(
                UnsafeMutablePointer(mutating: srcRaw.baseAddress!.assumingMemoryBound(to: CChar.self)), srcRaw.count, 0, setupAllocatorC, nil
            )!
            let cpat = yyjson_read_opts(
                UnsafeMutablePointer(mutating: patchRaw.baseAddress!.assumingMemoryBound(to: CChar.self)), patchRaw.count, 0, setupAllocatorC, nil
            )!
            let ssrc = try! UnsafeJSONDocument.read(srcRaw, allocator: setupAllocator)
            let spat = try! UnsafeJSONDocument.read(patchRaw, allocator: setupAllocator)
            let cmsrc = yyjson_doc_mut_copy(csrc, setupAllocatorC)
            let cmpat = yyjson_doc_mut_copy(cpat, setupAllocatorC)
            let smsrc = spiDocMutCopy(ssrc.spiPointer, setupAllocator)
            let smpat = spiDocMutCopy(spat.spiPointer, setupAllocator)
            defer {
                yyjson_doc_free(csrc)
                yyjson_doc_free(cpat)
                ssrc.free()
                spat.free()
                yyjson_mut_doc_free(cmsrc)
                yyjson_mut_doc_free(cmpat)
                spiMutDocFree(smsrc)
                spiMutDocFree(smpat)
            }
            let csrcRoot = yyjson_doc_get_root(csrc)
            let cpatRoot = yyjson_doc_get_root(cpat)
            let ssrcRoot = ssrc.root.spiPointer
            let spatRoot = spat.root.spiPointer
            var (c, s) = race(
                "patch",
                budget: budget,
                {
                    let doc = yyjson_mut_doc_new(nil)
                    precondition(yyjson_patch(doc, csrcRoot, cpatRoot, nil) != nil)
                    yyjson_mut_doc_free(doc)
                },
                {
                    let doc = spiMutDocNew(nil)
                    precondition(spiPatch(doc, ssrcRoot, spatRoot, nil) != nil)
                    spiMutDocFree(doc)
                }
            )
            opLine("patch", "patch 480 ops", ops.count, c, s)

            let cmsrcRoot = yyjson_mut_doc_get_root(cmsrc)
            let cmpatRoot = yyjson_mut_doc_get_root(cmpat)
            let smsrcRoot = spiMutDocGetRoot(smsrc)
            let smpatRoot = spiMutDocGetRoot(smpat)
            (c, s) = race(
                "patch",
                budget: budget,
                {
                    let doc = yyjson_mut_doc_new(nil)
                    precondition(yyjson_mut_patch(doc, cmsrcRoot, cmpatRoot, nil) != nil)
                    yyjson_mut_doc_free(doc)
                },
                {
                    let doc = spiMutDocNew(nil)
                    precondition(spiMutPatch(doc, smsrcRoot, smpatRoot, nil) != nil)
                    spiMutDocFree(doc)
                }
            )
            opLine("patch", "mut_patch 480 ops", ops.count, c, s)
        }
    }
}

private func benchDeepPointer(budget: Double) {
    let depth = 48
    var text = ""
    var path = ""
    for level in 0 ..< depth {
        if level % 3 == 2 {
            text += "[0,[1],{\"x\":2},"
            path += "/3"
        } else {
            text += "{\"alpha\":\(level),\"beta\":[\(level)],\"gamma~\(level)/\":\"s\",\"node\":"
            path += "/node"
        }
    }
    text += "\"leaf\""
    for level in stride(from: depth - 1, through: 0, by: -1) {
        text += level % 3 == 2 ? "]" : ",\"tail\":null}"
    }
    let bytes = Array(text.utf8)
    let pathBytes = Array(path.utf8) + [0]
    bytes.withUnsafeBytes { raw in
        pathBytes.withUnsafeBufferPointer { pb in
            let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
            let cdoc = yyjson_read_opts(cptr, raw.count, 0, setupAllocatorC, nil)!
            let sdoc = try! UnsafeJSONDocument.read(raw, allocator: setupAllocator)
            let cm = yyjson_doc_mut_copy(cdoc, setupAllocatorC)
            let sm = spiDocMutCopy(sdoc.spiPointer, setupAllocator)
            defer {
                yyjson_doc_free(cdoc)
                sdoc.free()
                yyjson_mut_doc_free(cm)
                spiMutDocFree(sm)
            }
            let croot = yyjson_doc_get_root(cdoc)
            let sroot = sdoc.root.spiPointer
            let cmroot = yyjson_mut_doc_get_root(cm)
            let smroot = spiMutDocGetRoot(sm)
            let sp = pb.baseAddress!
            let cp = UnsafeRawPointer(sp).assumingMemoryBound(to: CChar.self)
            let len = pb.count - 1
            let rounds = 2000
            var (c, s) = race(
                "ptr-get",
                budget: budget,
                {
                    var found = 0
                    for _ in 0 ..< rounds {
                        if yyjson_ptr_getn(croot, cp, len) != nil { found &+= 1 }
                    }
                    precondition(found == rounds)
                },
                {
                    var found = 0
                    for _ in 0 ..< rounds {
                        if spiPtrGetn(sroot, sp, len) != nil { found &+= 1 }
                    }
                    precondition(found == rounds)
                }
            )
            opLine("ptr-get", "nested depth \(depth)", rounds, c, s)
            (c, s) = race(
                "mut-ptr-get",
                budget: budget,
                {
                    var found = 0
                    for _ in 0 ..< rounds {
                        if yyjson_mut_ptr_getn(cmroot, cp, len) != nil { found &+= 1 }
                    }
                    precondition(found == rounds)
                },
                {
                    var found = 0
                    for _ in 0 ..< rounds {
                        if spiMutPtrGetn(smroot, sp, len) != nil { found &+= 1 }
                    }
                    precondition(found == rounds)
                }
            )
            opLine("mut-ptr-get", "nested depth \(depth)", rounds, c, s)
        }
    }
}

func runMutableBenchmarks(dataDir: String, budget: Double) {
    let names = ((try? FileManager.default.contentsOfDirectory(atPath: dataDir)) ?? []).filter { $0.hasSuffix(".json") }.sorted()
    var datasets: [(String, [UInt8])] = []
    for name in names {
        guard let data = FileManager.default.contents(atPath: dataDir + "/" + name) else { continue }
        datasets.append((name, [UInt8](data)))
    }
    for (name, bytes) in datasets {
        benchCopies(name, bytes, budget: budget)
    }
    benchBuild(budget: budget)
    for (name, bytes) in datasets {
        benchPointers(name, bytes, budget: budget)
    }
    benchDeepPointer(budget: budget)
    benchPatch(budget: budget)
    for (name, bytes) in datasets {
        benchMerge(name, bytes, budget: budget)
    }
}
