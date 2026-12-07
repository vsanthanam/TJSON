#if TJSON_BENCH_EXTRA
import CYYJSON
import CYYJSONControl
import Foundation
@_spi(Testing) import TJSON

private struct ReuseSlot {
    var pointer: UnsafeMutableRawPointer?
    var size = 0
    var live = false
}

private let reuseSlots = 8
private let reuseThreshold = 64 * 1024

private func makeReuseContext() -> UnsafeMutableRawPointer {
    let slots = UnsafeMutablePointer<ReuseSlot>.allocate(capacity: reuseSlots)
    slots.initialize(repeating: ReuseSlot(), count: reuseSlots)
    return UnsafeMutableRawPointer(slots)
}

private let reuseMalloc: JSONAllocator.Malloc = { context, size in
    guard size >= reuseThreshold, let context else { return malloc(size) }
    let slots = context.assumingMemoryBound(to: ReuseSlot.self)
    for i in 0 ..< reuseSlots where !slots[i].live && slots[i].size == size {
        slots[i].live = true
        return slots[i].pointer
    }
    guard let pointer = malloc(size) else { return nil }
    for i in 0 ..< reuseSlots where !slots[i].live {
        free(slots[i].pointer)
        slots[i] = ReuseSlot(pointer: pointer, size: size, live: true)
        break
    }
    return pointer
}

private let reuseFree: JSONAllocator.Free = { context, pointer in
    guard let pointer else { return }
    if let context {
        let slots = context.assumingMemoryBound(to: ReuseSlot.self)
        for i in 0 ..< reuseSlots where slots[i].pointer == pointer {
            slots[i].live = false
            return
        }
    }
    free(pointer)
}

private let reuseRealloc: JSONAllocator.Realloc = { context, pointer, _, size in
    guard let pointer else { return reuseMalloc(context, size) }
    if let context {
        let slots = context.assumingMemoryBound(to: ReuseSlot.self)
        for i in 0 ..< reuseSlots where slots[i].pointer == pointer {
            slots[i] = ReuseSlot()
        }
    }
    return realloc(pointer, size)
}

private let reuseYYJSON: UnsafeMutablePointer<yyjson_alc> = {
    let alc = UnsafeMutablePointer<yyjson_alc>.allocate(capacity: 1)
    alc.initialize(to: yyjson_alc(malloc: reuseMalloc, realloc: reuseRealloc, free: reuseFree, ctx: makeReuseContext()))
    return alc
}()

private let reuseTJSON = JSONAllocator(malloc: reuseMalloc, realloc: reuseRealloc, free: reuseFree, context: makeReuseContext())

private func selected(_ group: String) -> Bool {
    !filter.isEmpty && enabled(group)
}

private func reuseRead(_ name: String, _ bytes: [UInt8], budget: Double, group: String) {
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let (c, s) = race(
            budget: budget,
            {
                let doc = yyjson_read_opts(cptr, raw.count, 0, reuseYYJSON, nil)
                precondition(doc != nil)
                yyjson_doc_free(doc)
            },
            {
                let doc = try! UnsafeJSONDocument.read(raw, allocator: reuseTJSON)
                doc.free()
            }
        )
        line(group, name, raw.count, c, s)
    }
}

private func reuseIncremental(_ name: String, _ bytes: [UInt8], chunk: Int, budget: Double, group: String) {
    bytes.withUnsafeBytes { raw in
        let len = raw.count
        let sptr = UnsafeMutableRawPointer(mutating: raw.baseAddress!)
        let cptr = sptr.assumingMemoryBound(to: CChar.self)
        let (c, s) = race(
            budget: budget,
            {
                let state = yyjson_incr_new(cptr, len, 0, reuseYYJSON)
                var err = yyjson_read_err()
                var readLen = 0
                var doc: UnsafeMutablePointer<yyjson_doc>?
                repeat {
                    readLen = chunk >= len - readLen ? len : readLen + chunk
                    doc = yyjson_incr_read(state, readLen, &err)
                } while doc == nil && err.code == YYJSON_READ_ERROR_MORE
                precondition(doc != nil)
                yyjson_doc_free(doc)
                yyjson_incr_free(state)
            },
            {
                let state = spiIncrNew(sptr, len, 0, reuseTJSON)
                var err = SPIReadError()
                var readLen = 0
                var doc: UnsafeJSONDocument?
                repeat {
                    readLen = chunk >= len - readLen ? len : readLen + chunk
                    doc = spiIncrRead(state, readLen, &err)
                } while doc == nil && err.code == 14
                precondition(doc != nil)
                doc!.free()
                spiIncrFree(state)
            }
        )
        line(group, name, len, c, s)
    }
}

private func yyjsonIncremental(_ cptr: UnsafeMutablePointer<CChar>, _ len: Int, _ chunk: Int) {
    let state = yyjson_incr_new(cptr, len, 0, nil)
    var err = yyjson_read_err()
    var readLen = 0
    var doc: UnsafeMutablePointer<yyjson_doc>?
    repeat {
        readLen = chunk >= len - readLen ? len : readLen + chunk
        doc = yyjson_incr_read(state, readLen, &err)
    } while doc == nil && err.code == YYJSON_READ_ERROR_MORE
    precondition(doc != nil)
    yyjson_doc_free(doc)
    yyjson_incr_free(state)
}

private func swappedRead(_ name: String, _ bytes: [UInt8], budget: Double, group: String) {
    bytes.withUnsafeBytes { raw in
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let (s, c) = race(
            budget: budget,
            {
                let doc = try! UnsafeJSONDocument.read(raw)
                doc.free()
            },
            {
                let doc = yyjson_read_opts(cptr, raw.count, 0, nil, nil)
                precondition(doc != nil)
                yyjson_doc_free(doc)
            }
        )
        line(group, name, raw.count, c, s)
    }
}

private func swappedIncremental(_ name: String, _ bytes: [UInt8], chunk: Int, budget: Double, group: String) {
    bytes.withUnsafeBytes { raw in
        let len = raw.count
        let sptr = UnsafeMutableRawPointer(mutating: raw.baseAddress!)
        let cptr = sptr.assumingMemoryBound(to: CChar.self)
        let (s, c) = race(
            budget: budget,
            {
                let state = spiIncrNew(sptr, len, 0)
                var err = SPIReadError()
                var readLen = 0
                var doc: UnsafeJSONDocument?
                repeat {
                    readLen = chunk >= len - readLen ? len : readLen + chunk
                    doc = spiIncrRead(state, readLen, &err)
                } while doc == nil && err.code == 14
                precondition(doc != nil)
                doc!.free()
                spiIncrFree(state)
            },
            { yyjsonIncremental(cptr, len, chunk) }
        )
        line(group, name, len, c, s)
    }
}

private func controlIncremental(_ name: String, _ bytes: [UInt8], chunk: Int, budget: Double, group: String) {
    bytes.withUnsafeBytes { raw in
        let len = raw.count
        let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
        let (first, second) = race(
            budget: budget,
            { yyjsonIncremental(cptr, len, chunk) },
            {
                let state = control_yyjson_incr_new(cptr, len, 0, nil)
                var err = yyjson_read_err()
                var readLen = 0
                var doc: UnsafeMutableRawPointer?
                repeat {
                    readLen = chunk >= len - readLen ? len : readLen + chunk
                    doc = control_yyjson_incr_read(state, readLen, &err)
                } while doc == nil && err.code == YYJSON_READ_ERROR_MORE
                precondition(doc != nil)
                yyjson_doc_free(doc?.assumingMemoryBound(to: yyjson_doc.self))
                control_yyjson_incr_free(state)
            }
        )
        line(group, name, len, first, second)
    }
}

#if !os(Windows)
private func minorFaults() -> Int {
    var usage = rusage()
    getrusage(RUSAGE_SELF.rawValue, &usage)
    return usage.ru_minflt
}

private func faultProbe(_ name: String, _ bytes: [UInt8]) {
    bytes.withUnsafeBytes { raw in
        let len = raw.count
        let sptr = UnsafeMutableRawPointer(mutating: raw.baseAddress!)
        let cptr = sptr.assumingMemoryBound(to: CChar.self)
        let rounds = 20
        var before = minorFaults()
        for _ in 0 ..< rounds { yyjsonIncremental(cptr, len, Int.max) }
        let c = minorFaults() - before
        before = minorFaults()
        for _ in 0 ..< rounds {
            let state = spiIncrNew(sptr, len, 0)
            var err = SPIReadError()
            let doc = spiIncrRead(state, len, &err)
            doc!.free()
            spiIncrFree(state)
        }
        let s = minorFaults() - before
        before = minorFaults()
        for _ in 0 ..< rounds {
            let doc = yyjson_read_opts(cptr, len, 0, nil, nil)
            yyjson_doc_free(doc)
        }
        let cr = minorFaults() - before
        before = minorFaults()
        for _ in 0 ..< rounds {
            let doc = try! UnsafeJSONDocument.read(raw)
            doc.free()
        }
        let sr = minorFaults() - before
        print("faults-read \(name) bytes \(len) per read: incr yyjson \(c / rounds) TJSON \(s / rounds); read yyjson \(cr / rounds) TJSON \(sr / rounds)")
    }
}

#endif

private func phasedIncremental(_ name: String, _ bytes: [UInt8], budget: Double) {
    bytes.withUnsafeBytes { raw in
        let len = raw.count
        let sptr = UnsafeMutableRawPointer(mutating: raw.baseAddress!)
        let cptr = sptr.assumingMemoryBound(to: CChar.self)
        var c = [Measurement(), Measurement(), Measurement()]
        var s = [Measurement(), Measurement(), Measurement()]
        let deadline = now() + UInt64(budget * 1e9)
        repeat {
            var t0 = now()
            let cstate = yyjson_incr_new(cptr, len, 0, nil)
            var t1 = now()
            var cerr = yyjson_read_err()
            let cdoc = yyjson_incr_read(cstate, len, &cerr)
            var t2 = now()
            precondition(cdoc != nil)
            yyjson_doc_free(cdoc)
            yyjson_incr_free(cstate)
            var t3 = now()
            c[0].add(t1 - t0)
            c[1].add(t2 - t1)
            c[2].add(t3 - t2)
            t0 = now()
            let sstate = spiIncrNew(sptr, len, 0)
            t1 = now()
            var serr = SPIReadError()
            let sdoc = spiIncrRead(sstate, len, &serr)
            t2 = now()
            sdoc!.free()
            spiIncrFree(sstate)
            t3 = now()
            s[0].add(t1 - t0)
            s[1].add(t2 - t1)
            s[2].add(t3 - t2)
        } while now() < deadline || c[0].runs < 5
        line("phase-incr-new", name, len, c[0], s[0])
        line("phase-incr-read", name, len, c[1], s[1])
        line("phase-incr-free", name, len, c[2], s[2])
    }
}

private struct ProbeArena {
    var base: UnsafeMutableRawPointer
    var capacity: Int
    var offset: Int
}

private let probeArena: UnsafeMutablePointer<ProbeArena> = {
    let arena = UnsafeMutablePointer<ProbeArena>.allocate(capacity: 1)
    let capacity = 64 << 20
    let base = malloc(capacity)!
    memset(base, 0, capacity)
    arena.initialize(to: ProbeArena(base: base, capacity: capacity, offset: 0))
    return arena
}()

private let probeMalloc: JSONAllocator.Malloc = { context, size in
    guard size >= reuseThreshold, let context else { return malloc(size) }
    let arena = context.assumingMemoryBound(to: ProbeArena.self)
    precondition(size + arena.pointee.offset <= arena.pointee.capacity)
    return arena.pointee.base + arena.pointee.offset
}

private let probeFree: JSONAllocator.Free = { context, pointer in
    guard let pointer else { return }
    if let context {
        let arena = context.assumingMemoryBound(to: ProbeArena.self)
        if pointer == arena.pointee.base + arena.pointee.offset { return }
    }
    free(pointer)
}

private let probeRealloc: JSONAllocator.Realloc = { context, pointer, _, size in
    guard let pointer else { return probeMalloc(context, size) }
    if let context {
        let arena = context.assumingMemoryBound(to: ProbeArena.self)
        if pointer == arena.pointee.base + arena.pointee.offset {
            precondition(size + arena.pointee.offset <= arena.pointee.capacity)
            return pointer
        }
    }
    return realloc(pointer, size)
}

private let probeYYJSON: UnsafeMutablePointer<yyjson_alc> = {
    let alc = UnsafeMutablePointer<yyjson_alc>.allocate(capacity: 1)
    alc.initialize(to: yyjson_alc(malloc: probeMalloc, realloc: probeRealloc, free: probeFree, ctx: UnsafeMutableRawPointer(probeArena)))
    return alc
}()

private let probeTJSON = JSONAllocator(malloc: probeMalloc, realloc: probeRealloc, free: probeFree, context: UnsafeMutableRawPointer(probeArena))

@inline(never)
private func probePass(
    _ raw: UnsafeRawBufferPointer,
    _ work: UnsafeMutableRawPointer,
    swift: Bool
) -> UInt64 {
    let len = raw.count
    memcpy(work, raw.baseAddress!, len)
    if swift {
        let state = spiIncrNew(work, len, 1, probeTJSON)
        var err = SPIReadError()
        let t0 = now()
        let doc = spiIncrRead(state, len, &err)
        let t1 = now()
        doc!.free()
        spiIncrFree(state)
        return t1 - t0
    }
    let state = yyjson_incr_new(work.assumingMemoryBound(to: CChar.self), len, 1, probeYYJSON)
    var err = yyjson_read_err()
    let t0 = now()
    let doc = yyjson_incr_read(state, len, &err)
    let t1 = now()
    precondition(doc != nil)
    yyjson_doc_free(doc)
    yyjson_incr_free(state)
    return t1 - t0
}

@inline(never)
private func probeLoop(
    _ raw: UnsafeRawBufferPointer,
    _ work: UnsafeMutableRawPointer,
    budget: Double,
    swiftFirst: Bool,
    times: UnsafeMutablePointer<([UInt64], [UInt64])>? = nil
) -> (Measurement, Measurement) {
    var c = Measurement()
    var s = Measurement()
    let deadline = now() + UInt64(budget * 1e9)
    repeat {
        let first = probePass(raw, work, swift: swiftFirst)
        let second = probePass(raw, work, swift: !swiftFirst)
        let ct = swiftFirst ? second : first
        let st = swiftFirst ? first : second
        c.add(ct)
        s.add(st)
        if let times {
            times.pointee.0.append(ct)
            times.pointee.1.append(st)
        }
    } while now() < deadline || c.runs < 5
    return (c, s)
}

private func probeQuantiles(_ label: String, _ values: [UInt64]) {
    let sorted = values.sorted()
    let picks = [0, 10, 25, 50, 75, 90, 100].map { sorted[min(sorted.count - 1, sorted.count * $0 / 100)] }
    print("probe-dist \(label) passes \(sorted.count) us at 0/10/25/50/75/90/100%: " + picks.map { String($0 / 1000) }.joined(separator: " "))
}

private func probeIncremental(_ datasets: [(String, [UInt8])], budget: Double) {
    let group = "probe-incr"
    let slack = 8192
    func run(_ label: String, _ bytes: [UInt8], stack: Int = 0, buffer: Int = 0, values: Int = 0, swiftFirst: Bool = false) {
        let block = malloc(bytes.count + slack)!
        memset(block, 0, bytes.count + slack)
        probeArena.pointee.offset = values
        bytes.withUnsafeBytes { raw in
            let work = block + buffer
            var result = (Measurement(), Measurement())
            if stack == 0 {
                result = probeLoop(raw, work, budget: budget, swiftFirst: swiftFirst)
            } else {
                withUnsafeTemporaryAllocation(byteCount: stack, alignment: 16) { shift in
                    shift.baseAddress!.storeBytes(of: 0, as: UInt8.self)
                    result = probeLoop(raw, work, budget: budget, swiftFirst: swiftFirst)
                }
            }
            line(group, label, raw.count, result.0, result.1)
        }
        probeArena.pointee.offset = 0
        free(block)
    }
    for (name, bytes) in datasets where name == "gsoc-2018.json" || name == "twitter.json" || name == "update-center.json" {
        run("doc " + name.dropLast(5), bytes)
    }
    guard let gsoc = datasets.first(where: { $0.0 == "gsoc-2018.json" })?.1 else { return }
    var plain = gsoc
    var index = 0
    while index < plain.count - 1 {
        if plain[index] == 0x5C {
            plain[index] = 0x20
            plain[index + 1] = 0x20
            index += 2
        } else {
            index += 1
        }
    }
    let ascii = gsoc.map { $0 >= 0x80 ? UInt8(0x78) : $0 }
    let both = plain.map { $0 >= 0x80 ? UInt8(0x78) : $0 }
    run("doc gsoc no escapes", plain)
    run("doc gsoc ascii", ascii)
    run("doc gsoc neither", both)
    run("order swapped", gsoc, swiftFirst: true)
    for shift in [16, 32, 48, 64, 128, 256, 512, 1008] {
        run("stack +\(shift)", gsoc, stack: shift)
    }
    for shift in [1, 8, 16, 32, 48, 64, 1024, 2048, 4080] {
        run("buffer +\(shift)", gsoc, buffer: shift)
    }
    for shift in [16, 32, 48, 64, 1024, 2048, 4080] {
        run("values +\(shift)", gsoc, values: shift)
    }
    run("doc gsoc-2018 again", gsoc)

    let block = malloc(gsoc.count + slack)!
    memset(block, 0, gsoc.count + slack)
    var times: ([UInt64], [UInt64]) = ([], [])
    var local = 0
    gsoc.withUnsafeBytes { raw in
        _ = probeLoop(raw, block, budget: budget, swiftFirst: false, times: &times)
        withUnsafeMutablePointer(to: &local) { stack in
            let code = unsafeBitCast(yyjson_incr_read as @convention(c) (OpaquePointer?, Int, UnsafeMutablePointer<yyjson_read_err>?) -> UnsafeMutablePointer<yyjson_doc>?, to: UInt.self)
            print("probe-addr stack \(String(UInt(bitPattern: stack), radix: 16)) buffer \(String(UInt(bitPattern: block), radix: 16)) values \(String(UInt(bitPattern: probeArena.pointee.base), radix: 16)) input \(String(UInt(bitPattern: raw.baseAddress!), radix: 16)) yyjson_incr_read \(String(code, radix: 16))")
        }
    }
    probeQuantiles("yyjson", times.0)
    probeQuantiles("TJSON", times.1)
    free(block)
}

func runExtraBenchmarks(_ datasets: [(String, [UInt8])], budget: Double) {
    if selected("probe-incr") { probeIncremental(datasets, budget: budget) }
    #if !os(Windows)
    if selected("faults-read") {
        for (name, bytes) in datasets { faultProbe(name, bytes) }
    }
    #endif
    if selected("phase-incr") {
        for (name, bytes) in datasets { phasedIncremental(name, bytes, budget: budget) }
    }
    if selected("reuse-read") {
        for (name, bytes) in datasets {
            reuseRead(name, bytes, budget: budget, group: "reuse-read")
        }
    }
    if selected("reuse-incr-64k") {
        for (name, bytes) in datasets {
            reuseIncremental(name, bytes, chunk: 64 * 1024, budget: budget, group: "reuse-incr-64k")
        }
    }
    if selected("reuse-incr-whole") {
        for (name, bytes) in datasets {
            reuseIncremental(name, bytes, chunk: Int.max, budget: budget, group: "reuse-incr-whole")
        }
    }
    if selected("swap-read") {
        for (name, bytes) in datasets {
            swappedRead(name, bytes, budget: budget, group: "swap-read")
        }
    }
    if selected("swap-incr-whole") {
        for (name, bytes) in datasets {
            swappedIncremental(name, bytes, chunk: Int.max, budget: budget, group: "swap-incr-whole")
        }
    }
    if selected("control-incr-whole") {
        for (name, bytes) in datasets {
            controlIncremental(name, bytes, chunk: Int.max, budget: budget, group: "control-incr-whole")
        }
    }
}
#endif
