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

func runExtraBenchmarks(_ datasets: [(String, [UInt8])], budget: Double) {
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
