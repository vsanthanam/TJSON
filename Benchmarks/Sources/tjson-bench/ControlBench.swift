import CYYJSON
import CYYJSONControl
import Foundation

private func selected(_ group: String) -> Bool {
    !filter.isEmpty && enabled(group)
}

private func controlRead(_ name: String, _ bytes: [UInt8], budget: Double, group: String) {
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let (c, s) = race(
            budget: budget,
            {
                let doc = yyjson_read_opts(cptr, raw.count, 0, nil, nil)
                precondition(doc != nil)
                yyjson_doc_free(doc)
            },
            {
                let doc = control_yyjson_read_opts(cptr, raw.count, 0, nil, nil)
                precondition(doc != nil)
                yyjson_doc_free(doc?.assumingMemoryBound(to: yyjson_doc.self))
            }
        )
        line(group, name, raw.count, c, s)
    }
}

private func controlWrite(_ name: String, _ bytes: [UInt8], _ flags: UInt32, budget: Double, group: String) {
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let first = yyjson_read_opts(cptr, raw.count, 0, setupAllocatorC, nil)!
        let second = control_yyjson_read_opts(cptr, raw.count, 0, setupAllocatorC, nil)!
        defer {
            yyjson_doc_free(first)
            yyjson_doc_free(second.assumingMemoryBound(to: yyjson_doc.self))
        }
        var outLen = 0
        let (c, s) = race(
            budget: budget,
            {
                var len = 0
                let out = yyjson_write_opts(first, flags, nil, &len, nil)
                precondition(out != nil)
                outLen = len
                free(out)
            },
            {
                var len = 0
                let out = control_yyjson_write_opts(second, flags, nil, &len, nil)
                precondition(out != nil)
                free(out)
            }
        )
        line(group, name, outLen, c, s)
    }
}

private func controlMutableWrite(_ name: String, _ bytes: [UInt8], _ flags: UInt32, budget: Double, group: String) {
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let first = yyjson_read_opts(cptr, raw.count, 0, setupAllocatorC, nil)!
        let second = control_yyjson_read_opts(cptr, raw.count, 0, setupAllocatorC, nil)!
        let firstMut = yyjson_doc_mut_copy(first, setupAllocatorC)!
        let secondMut = control_yyjson_doc_mut_copy(second, setupAllocatorC)!
        defer {
            yyjson_doc_free(first)
            yyjson_doc_free(second.assumingMemoryBound(to: yyjson_doc.self))
            yyjson_mut_doc_free(firstMut)
            control_yyjson_mut_doc_free(secondMut)
        }
        var outLen = 0
        let (c, s) = race(
            budget: budget,
            {
                var len = 0
                let out = yyjson_mut_write_opts(firstMut, flags, nil, &len, nil)
                precondition(out != nil)
                outLen = len
                free(out)
            },
            {
                var len = 0
                let out = control_yyjson_mut_write_opts(secondMut, flags, nil, &len, nil)
                precondition(out != nil)
                free(out)
            }
        )
        line(group, name, outLen, c, s)
    }
}

private func controlCopy(_ name: String, _ bytes: [UInt8], budget: Double, group: String) {
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let first = yyjson_read_opts(cptr, raw.count, 0, setupAllocatorC, nil)!
        let second = control_yyjson_read_opts(cptr, raw.count, 0, setupAllocatorC, nil)!
        defer {
            yyjson_doc_free(first)
            yyjson_doc_free(second.assumingMemoryBound(to: yyjson_doc.self))
        }
        let (c, s) = race(
            budget: budget,
            {
                let copy = yyjson_doc_mut_copy(first, nil)
                precondition(copy != nil)
                yyjson_mut_doc_free(copy)
            },
            {
                let copy = control_yyjson_doc_mut_copy(second, nil)
                precondition(copy != nil)
                control_yyjson_mut_doc_free(copy)
            }
        )
        line(group, name, raw.count, c, s)
    }
}

private func controlMutable(_ name: String, _ bytes: [UInt8], budget: Double) {
    guard selected("control-mut-mut-copy") || selected("control-merge-patch") || selected("control-mut-merge") else { return }
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let first = yyjson_read_opts(cptr, raw.count, 0, setupAllocatorC, nil)!
        let second = control_yyjson_read_opts(cptr, raw.count, 0, setupAllocatorC, nil)!
        let firstMut = yyjson_doc_mut_copy(first, setupAllocatorC)!
        let secondMut = control_yyjson_doc_mut_copy(second, setupAllocatorC)!
        defer {
            yyjson_doc_free(first)
            yyjson_doc_free(second.assumingMemoryBound(to: yyjson_doc.self))
            yyjson_mut_doc_free(firstMut)
            control_yyjson_mut_doc_free(secondMut)
        }
        let firstRoot = yyjson_doc_get_root(first)
        let secondRoot = UnsafeMutableRawPointer(yyjson_doc_get_root(second.assumingMemoryBound(to: yyjson_doc.self)))
        printPlacement("yyjson ", firstRoot)
        printPlacement("control", secondRoot)
        let firstMutRoot = yyjson_mut_doc_get_root(firstMut)
        let secondMutRoot = UnsafeMutableRawPointer(yyjson_mut_doc_get_root(secondMut.assumingMemoryBound(to: yyjson_mut_doc.self)))

        if selected("control-mut-mut-copy") {
            let (c, s) = race(
                budget: budget,
                {
                    let copy = yyjson_mut_doc_mut_copy(firstMut, nil)
                    precondition(copy != nil)
                    yyjson_mut_doc_free(copy)
                },
                {
                    let copy = control_yyjson_mut_doc_mut_copy(secondMut, nil)
                    precondition(copy != nil)
                    control_yyjson_mut_doc_free(copy)
                }
            )
            line("control-mut-mut-copy", name, raw.count, c, s)
        }
        if selected("control-merge-patch") {
            let (c, s) = race(
                budget: budget,
                {
                    let doc = yyjson_mut_doc_new(nil)
                    precondition(yyjson_merge_patch(doc, firstRoot, firstRoot) != nil)
                    yyjson_mut_doc_free(doc)
                },
                {
                    let doc = control_yyjson_mut_doc_new(nil)
                    precondition(control_yyjson_merge_patch(doc, secondRoot, secondRoot) != nil)
                    control_yyjson_mut_doc_free(doc)
                }
            )
            line("control-merge-patch", name, raw.count, c, s)
        }
        if selected("control-mut-merge") {
            let (c, s) = race(
                budget: budget,
                {
                    let doc = yyjson_mut_doc_new(nil)
                    precondition(yyjson_mut_merge_patch(doc, firstMutRoot, firstMutRoot) != nil)
                    yyjson_mut_doc_free(doc)
                },
                {
                    let doc = control_yyjson_mut_doc_new(nil)
                    precondition(control_yyjson_mut_merge_patch(doc, secondMutRoot, secondMutRoot) != nil)
                    control_yyjson_mut_doc_free(doc)
                }
            )
            line("control-mut-merge", name, raw.count, c, s)
        }
    }
}

private func controlPointers(_ name: String, _ bytes: [UInt8], budget: Double) {
    guard selected("control-ptr-get") || selected("control-mut-ptr-get") else { return }
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let first = yyjson_read_opts(cptr, raw.count, 0, setupAllocatorC, nil)!
        let second = control_yyjson_read_opts(cptr, raw.count, 0, setupAllocatorC, nil)!
        let firstMut = yyjson_doc_mut_copy(first, setupAllocatorC)!
        let secondMut = control_yyjson_doc_mut_copy(second, setupAllocatorC)!
        defer {
            yyjson_doc_free(first)
            yyjson_doc_free(second.assumingMemoryBound(to: yyjson_doc.self))
            yyjson_mut_doc_free(firstMut)
            control_yyjson_mut_doc_free(secondMut)
        }
        let firstRoot = yyjson_doc_get_root(first)!
        let secondRoot = UnsafeMutableRawPointer(yyjson_doc_get_root(second.assumingMemoryBound(to: yyjson_doc.self)))
        let firstMutRoot = yyjson_mut_doc_get_root(firstMut)
        let secondMutRoot = UnsafeMutableRawPointer(yyjson_mut_doc_get_root(secondMut.assumingMemoryBound(to: yyjson_mut_doc.self)))
        let paths = makePaths(firstRoot, count: 256)
        defer { paths.storage.deallocate() }
        let count = paths.offsets.count
        let rounds = 8
        let storage = UnsafeRawPointer(paths.storage).assumingMemoryBound(to: CChar.self)

        if selected("control-ptr-get") {
            let (c, s) = race(
                budget: budget,
                {
                    var found = 0
                    for _ in 0 ..< rounds {
                        for i in 0 ..< count {
                            if yyjson_ptr_getn(firstRoot, storage + paths.offsets[i], paths.lengths[i]) != nil { found &+= 1 }
                        }
                    }
                    precondition(found == count * rounds)
                },
                {
                    var found = 0
                    for _ in 0 ..< rounds {
                        for i in 0 ..< count {
                            if control_yyjson_ptr_getn(secondRoot, storage + paths.offsets[i], paths.lengths[i]) != nil { found &+= 1 }
                        }
                    }
                    precondition(found == count * rounds)
                }
            )
            operationLine("control-ptr-get", name, count * rounds, c, s)
        }
        if selected("control-mut-ptr-get") {
            let (c, s) = race(
                budget: budget,
                {
                    var found = 0
                    for _ in 0 ..< rounds {
                        for i in 0 ..< count {
                            if yyjson_mut_ptr_getn(firstMutRoot, storage + paths.offsets[i], paths.lengths[i]) != nil { found &+= 1 }
                        }
                    }
                    precondition(found == count * rounds)
                },
                {
                    var found = 0
                    for _ in 0 ..< rounds {
                        for i in 0 ..< count {
                            if control_yyjson_mut_ptr_getn(secondMutRoot, storage + paths.offsets[i], paths.lengths[i]) != nil { found &+= 1 }
                        }
                    }
                    precondition(found == count * rounds)
                }
            )
            operationLine("control-mut-ptr-get", name, count * rounds, c, s)
        }
    }
}

private func controlBuild(budget: Double) {
    guard selected("control-build") || selected("control-obj-iter") else { return }
    let keyLength = runtimeValue(9)
    let keyCount = 200_000
    let keys = UnsafeMutablePointer<CChar>.allocate(capacity: keyCount * (keyLength + 1))
    defer { keys.deallocate() }
    for i in 0 ..< keyCount {
        let text = Array(String(format: "key%06d", i).utf8)
        for j in 0 ..< keyLength { keys[i * (keyLength + 1) + j] = CChar(bitPattern: text[j]) }
        keys[i * (keyLength + 1) + keyLength] = 0
    }
    if selected("control-build") {
        let arrayCount = 1_000_000
        var (c, s) = race(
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
                let doc = yyjson_mut_doc_new(nil)
                let arr = yyjson_mut_arr(doc)
                var i: UInt64 = 0
                while i < UInt64(arrayCount) {
                    yyjson_mut_arr_append(arr, yyjson_mut_uint(doc, i))
                    i &+= 1
                }
                precondition(yyjson_mut_arr_size(arr) == arrayCount)
                yyjson_mut_doc_free(doc)
            }
        )
        operationLine("control-build", "array append 1M uint", arrayCount, c, s)

        (c, s) = race(
            budget: budget,
            {
                let doc = yyjson_mut_doc_new(nil)
                let arr = yyjson_mut_arr(doc)
                for round in 0 ..< 5 {
                    for i in 0 ..< keyCount {
                        yyjson_mut_arr_append(arr, yyjson_mut_strncpy(doc, keys + i * (keyLength + 1), keyLength))
                    }
                    precondition(yyjson_mut_arr_size(arr) == keyCount * (round + 1))
                }
                yyjson_mut_doc_free(doc)
            },
            {
                let doc = yyjson_mut_doc_new(nil)
                let arr = yyjson_mut_arr(doc)
                for round in 0 ..< 5 {
                    for i in 0 ..< keyCount {
                        yyjson_mut_arr_append(arr, yyjson_mut_strncpy(doc, keys + i * (keyLength + 1), keyLength))
                    }
                    precondition(yyjson_mut_arr_size(arr) == keyCount * (round + 1))
                }
                yyjson_mut_doc_free(doc)
            }
        )
        operationLine("control-build", "array append 1M strncpy", keyCount * 5, c, s)

        (c, s) = race(
            budget: budget,
            {
                let doc = yyjson_mut_doc_new(nil)
                let obj = yyjson_mut_obj(doc)
                for i in 0 ..< keyCount {
                    yyjson_mut_obj_add(obj, yyjson_mut_strn(doc, keys + i * (keyLength + 1), keyLength), yyjson_mut_uint(doc, UInt64(i)))
                }
                precondition(yyjson_mut_obj_size(obj) == keyCount)
                yyjson_mut_doc_free(doc)
            },
            {
                let doc = yyjson_mut_doc_new(nil)
                let obj = yyjson_mut_obj(doc)
                for i in 0 ..< keyCount {
                    yyjson_mut_obj_add(obj, yyjson_mut_strn(doc, keys + i * (keyLength + 1), keyLength), yyjson_mut_uint(doc, UInt64(i)))
                }
                precondition(yyjson_mut_obj_size(obj) == keyCount)
                yyjson_mut_doc_free(doc)
            }
        )
        operationLine("control-build", "object add 200k strn/uint", keyCount, c, s)

        let count = keyCount
        (c, s) = race(
            budget: budget,
            {
                let doc = yyjson_mut_doc_new(nil)
                let arr = yyjson_mut_arr(doc)
                for i in 0 ..< count {
                    yyjson_mut_arr_prepend(arr, yyjson_mut_real(doc, Double(i)))
                }
                var removed = 0
                while yyjson_mut_arr_remove_first(arr) != nil { removed &+= 1 }
                precondition(removed == count)
                yyjson_mut_doc_free(doc)
            },
            {
                let doc = yyjson_mut_doc_new(nil)
                let arr = yyjson_mut_arr(doc)
                for i in 0 ..< count {
                    yyjson_mut_arr_prepend(arr, yyjson_mut_real(doc, Double(i)))
                }
                var removed = 0
                while yyjson_mut_arr_remove_first(arr) != nil { removed &+= 1 }
                precondition(removed == count)
                yyjson_mut_doc_free(doc)
            }
        )
        operationLine("control-build", "prepend+remove_first 200k", count * 2, c, s)
    }
    if selected("control-obj-iter") {
        for size in [8, 64, 1024] {
            let firstDoc = yyjson_mut_doc_new(nil)
            let secondDoc = yyjson_mut_doc_new(nil)
            let first = yyjson_mut_obj(firstDoc)
            let second = yyjson_mut_obj(secondDoc)
            for i in 0 ..< size {
                yyjson_mut_obj_add(first, yyjson_mut_strn(firstDoc, keys + i * (keyLength + 1), keyLength), yyjson_mut_uint(firstDoc, UInt64(i)))
                yyjson_mut_obj_add(second, yyjson_mut_strn(secondDoc, keys + i * (keyLength + 1), keyLength), yyjson_mut_uint(secondDoc, UInt64(i)))
            }
            let rounds = max(1, 65536 / (size * size / 8 + size))
            let (c, s) = race(
                budget: budget,
                {
                    var sum: UInt64 = 0
                    for _ in 0 ..< rounds * 8 {
                        var iter = yyjson_mut_obj_iter()
                        yyjson_mut_obj_iter_init(first, &iter)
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
                        yyjson_mut_obj_iter_init(second, &iter)
                        while let key = yyjson_mut_obj_iter_next(&iter) {
                            sum &+= yyjson_mut_obj_iter_get_val(key).pointee.uni.u64
                        }
                    }
                    precondition(sum == UInt64(size * (size - 1) / 2 * rounds * 8))
                }
            )
            operationLine("control-obj-iter", "mut_obj_iter \(size) keys", size * rounds * 8, c, s)
            yyjson_mut_doc_free(firstDoc)
            yyjson_mut_doc_free(secondDoc)
        }
    }
}

func runControlBenchmarks(_ datasets: [(String, [UInt8])], budget: Double) {
    let numeric = ["canada.json", "mesh.json", "numbers.json", "marine_ik.json"]
    if selected("control-read") {
        for (name, bytes) in datasets {
            controlRead(name, bytes, budget: budget, group: "control-read")
        }
    }
    if selected("control-read-minified") {
        for (name, bytes) in datasets {
            controlRead(name, minifyWithC(bytes), budget: budget, group: "control-read-minified")
        }
    }
    if selected("control-read-pretty") {
        for (name, bytes) in datasets {
            controlRead(name, prettyWithC(bytes), budget: budget, group: "control-read-pretty")
        }
    }
    if selected("control-write-minify") {
        for (name, bytes) in datasets {
            controlWrite(name, bytes, 0, budget: budget, group: "control-write-minify")
        }
    }
    if selected("control-write-pretty") {
        for (name, bytes) in datasets {
            controlWrite(name, bytes, YYJSON_WRITE_PRETTY, budget: budget, group: "control-write-pretty")
        }
    }
    if selected("control-write-float") {
        for (name, bytes) in datasets where numeric.contains(name) {
            controlWrite(name, bytes, 1 << 27, budget: budget, group: "control-write-float")
        }
    }
    if selected("control-write-escape") {
        for (name, bytes) in datasets {
            controlWrite(name, bytes, YYJSON_WRITE_ESCAPE_UNICODE | YYJSON_WRITE_ESCAPE_SLASHES, budget: budget, group: "control-write-escape")
        }
    }
    if selected("control-mut-write-minify") {
        for (name, bytes) in datasets {
            controlMutableWrite(name, bytes, 0, budget: budget, group: "control-mut-write-minify")
        }
    }
    if selected("control-mut-write-pretty") {
        for (name, bytes) in datasets {
            controlMutableWrite(name, bytes, YYJSON_WRITE_PRETTY, budget: budget, group: "control-mut-write-pretty")
        }
    }
    if selected("control-imut-mut-copy") {
        for (name, bytes) in datasets {
            controlCopy(name, bytes, budget: budget, group: "control-imut-mut-copy")
        }
    }
    for (name, bytes) in datasets {
        controlMutable(name, bytes, budget: budget)
    }
    for (name, bytes) in datasets {
        controlPointers(name, bytes, budget: budget)
    }
    controlBuild(budget: budget)
}
