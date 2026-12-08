#if TJSON_BENCH_EXTRA
import CYYJSON
import CYYJSONControl
import Foundation
@_spi(Testing) import TJSON
#if os(Windows)
import WinSDK
#endif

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

private nonisolated(unsafe) var allocationLog: [String] = []
private nonisolated(unsafe) var allocationBlocks: [UnsafeMutableRawPointer] = []

private func allocationName(_ pointer: UnsafeMutableRawPointer?) -> String {
    guard let pointer, let index = allocationBlocks.firstIndex(of: pointer) else { return "small" }
    return "#\(index + 1)"
}

private let loggedMalloc: JSONAllocator.Malloc = { _, size in
    let pointer = malloc(size)
    if size >= reuseThreshold, let pointer {
        allocationBlocks.append(pointer)
        allocationLog.append("malloc \(size) -> #\(allocationBlocks.count)")
    }
    return pointer
}

private let loggedRealloc: JSONAllocator.Realloc = { _, pointer, _, size in
    let old = allocationName(pointer)
    let result = realloc(pointer, size)
    if size >= reuseThreshold || old != "small", let result {
        allocationBlocks.append(result)
        allocationLog.append("realloc \(old) to \(size) -> #\(allocationBlocks.count)")
    }
    return result
}

private let loggedFree: JSONAllocator.Free = { _, pointer in
    let name = allocationName(pointer)
    if name != "small" { allocationLog.append("free \(name)") }
    free(pointer)
}

private func probeAllocations(_ datasets: [(String, [UInt8])]) {
    var calls = yyjson_alc(malloc: loggedMalloc, realloc: loggedRealloc, free: loggedFree, ctx: nil)
    let allocator = JSONAllocator(malloc: loggedMalloc, realloc: loggedRealloc, free: loggedFree, context: nil)
    func report(_ label: String) {
        print("probe-alloc \(label): \(allocationLog.joined(separator: ", "))")
        allocationLog = []
        allocationBlocks = []
    }
    for (name, original) in datasets where name.hasPrefix("canada") || name.hasPrefix("gsoc") {
        for (form, bytes) in [("", original), (" indented", prettyWithC(original))] {
            bytes.withUnsafeBytes { raw in
                let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
                let doc = yyjson_read_opts(cptr, raw.count, 0, &calls, nil)
                precondition(doc != nil)
                yyjson_doc_free(doc)
                report("\(name)\(form), \(raw.count) bytes, yyjson")
                let sdoc = try! UnsafeJSONDocument.read(raw, allocator: allocator)
                sdoc.free()
                report("\(name)\(form), \(raw.count) bytes, TJSON")
            }
        }
    }
}

private let reuseControl: UnsafeMutablePointer<yyjson_alc> = {
    let alc = UnsafeMutablePointer<yyjson_alc>.allocate(capacity: 1)
    alc.initialize(to: yyjson_alc(malloc: reuseMalloc, realloc: reuseRealloc, free: reuseFree, ctx: makeReuseContext()))
    return alc
}()

private func numberRuns(_ bytes: [UInt8]) -> [Range<Int>] {
    var runs: [Range<Int>] = []
    var i = 0
    var inString = false
    while i < bytes.count {
        let c = bytes[i]
        if inString {
            if c == 0x5C { i += 1 } else if c == 0x22 { inString = false }
            i += 1
        } else if c == 0x22 {
            inString = true
            i += 1
        } else if c == 0x2D || (c >= 0x30 && c <= 0x39) {
            var j = i + 1
            while j < bytes.count, bytes[j] == 0x2B || bytes[j] == 0x2D || bytes[j] == 0x2E || bytes[j] == 0x45 || bytes[j] == 0x65 || (bytes[j] >= 0x30 && bytes[j] <= 0x39) { j += 1 }
            runs.append(i ..< j)
            i = j
        } else {
            i += 1
        }
    }
    return runs
}

private func probePretty(_ datasets: [(String, [UInt8])], budget: Double) {
    guard let canada = datasets.first(where: { $0.0 == "canada.json" })?.1 else { return }
    let runs = numberRuns(canada)
    var structure: [UInt8] = []
    var last = 0
    for run in runs {
        structure += canada[last ..< run.lowerBound]
        structure.append(0x31)
        last = run.upperBound
    }
    structure += canada[last...]
    var flat: [UInt8] = [0x5B]
    for (n, run) in runs.enumerated() {
        if n > 0 { flat.append(0x2C) }
        flat += canada[run]
    }
    flat.append(0x5D)
    var deep = [UInt8](repeating: 0x5B, count: 5)
    for n in 0 ..< runs.count {
        if n > 0 { deep.append(0x2C) }
        deep.append(0x31)
    }
    deep += [UInt8](repeating: 0x5D, count: 5)
    let documents = [("canada", canada), ("canada, every number 1", structure), ("canada's numbers in one array", flat), ("ones at depth 5", deep)]
    let names = ["yyjson", "copy", "TJSON"]
    for (label, plain) in documents {
        let bytes = prettyWithC(plain)
        let scratch = UnsafeMutableRawBufferPointer.allocate(byteCount: bytes.count + 4, alignment: 16)
        defer { scratch.deallocate() }
        let cptr = scratch.baseAddress!.assumingMemoryBound(to: CChar.self)
        bytes.withUnsafeBytes { raw in
            for mode in ["fresh copy", "buffer read first"] {
                var times = [[UInt64]](repeating: [], count: names.count)
                let deadline = now() + UInt64(budget * 1.5e9)
                var first = 0
                repeat {
                    for step in 0 ..< names.count {
                        let side = (first + step) % names.count
                        memcpy(scratch.baseAddress!, raw.baseAddress!, raw.count)
                        memset(scratch.baseAddress! + raw.count, 0, 4)
                        if mode == "buffer read first" {
                            let work = scratch.baseAddress!.assumingMemoryBound(to: UInt8.self)
                            var sum = 0
                            var i = 0
                            while i < raw.count {
                                sum &+= Int(work[i])
                                i += 64
                            }
                            probeSink &+= sum
                        }
                        let t0 = now()
                        switch side {
                        case 0:
                            let doc = yyjson_read_opts(cptr, raw.count, YYJSON_READ_INSITU, reuseYYJSON, nil)
                            precondition(doc != nil)
                            yyjson_doc_free(doc)
                        case 1:
                            let doc = control_yyjson_read_opts(cptr, raw.count, YYJSON_READ_INSITU, reuseControl, nil)
                            precondition(doc != nil)
                            yyjson_doc_free(doc?.assumingMemoryBound(to: yyjson_doc.self))
                        default:
                            let doc = try! UnsafeJSONDocument.read(inPlace: scratch, count: raw.count, allocator: reuseTJSON)
                            doc.free()
                        }
                        times[side].append(now() - t0)
                    }
                    first += 1
                } while now() < deadline || times[0].count < 5
                var text = "probe-pretty \(label), \(raw.count) bytes, \(mode):"
                for side in 0 ..< names.count {
                    let sorted = times[side].sorted()
                    text += " \(names[side]) \(sorted[sorted.count / 2] / 1000) us (best \(sorted[0] / 1000)),"
                }
                let y = times[0].sorted(), t = times[2].sorted()
                text += " TJSON speed \(fmt(Double(y[y.count / 2]) / Double(t[t.count / 2]) * 100, 1))%"
                print(text)
            }
        }
    }
}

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

private func swappedReadInPlace(_ name: String, _ bytes: [UInt8], budget: Double, group: String) {
    let scratch = UnsafeMutableRawBufferPointer.allocate(byteCount: bytes.count + 4, alignment: 16)
    defer { scratch.deallocate() }
    bytes.withUnsafeBytes { raw in
        let cptr = scratch.baseAddress!.assumingMemoryBound(to: CChar.self)
        let (s, c) = race(
            budget: budget,
            {
                memcpy(scratch.baseAddress!, raw.baseAddress!, raw.count)
                let doc = try! UnsafeJSONDocument.read(inPlace: scratch, count: raw.count)
                doc.free()
            },
            {
                memcpy(scratch.baseAddress!, raw.baseAddress!, raw.count)
                memset(scratch.baseAddress! + raw.count, 0, 4)
                let doc = yyjson_read_opts(cptr, raw.count, YYJSON_READ_INSITU, nil, nil)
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
    #if canImport(Glibc)
    getrusage(RUSAGE_SELF.rawValue, &usage)
    #else
    getrusage(RUSAGE_SELF, &usage)
    #endif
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
    var small: UnsafeMutableRawPointer
    var smallFixed = false
    var smallLive = false
}

private let probeArena: UnsafeMutablePointer<ProbeArena> = {
    let arena = UnsafeMutablePointer<ProbeArena>.allocate(capacity: 1)
    let capacity = 64 << 20
    let base = malloc(capacity)!
    memset(base, 0, capacity)
    let small = malloc(4096)!
    memset(small, 0, 4096)
    arena.initialize(to: ProbeArena(base: base, capacity: capacity, offset: 0, small: small))
    return arena
}()

private let probeMalloc: JSONAllocator.Malloc = { context, size in
    guard let context else { return malloc(size) }
    let arena = context.assumingMemoryBound(to: ProbeArena.self)
    if size < reuseThreshold {
        if arena.pointee.smallFixed, !arena.pointee.smallLive, size <= 2048 {
            arena.pointee.smallLive = true
            return arena.pointee.small
        }
        return malloc(size)
    }
    precondition(size + arena.pointee.offset <= arena.pointee.capacity)
    return arena.pointee.base + arena.pointee.offset
}

private let probeFree: JSONAllocator.Free = { context, pointer in
    guard let pointer else { return }
    if let context {
        let arena = context.assumingMemoryBound(to: ProbeArena.self)
        if pointer == arena.pointee.base + arena.pointee.offset { return }
        if pointer == arena.pointee.small {
            arena.pointee.smallLive = false
            return
        }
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

private nonisolated(unsafe) var probeFeed = Int.max
private nonisolated(unsafe) var probeReread = false
private nonisolated(unsafe) var probeSink = 0

@inline(never)
private func probePass(
    _ raw: UnsafeRawBufferPointer,
    _ work: UnsafeMutableRawPointer,
    swift: Bool
) -> UInt64 {
    let len = raw.count
    let feed = min(len, probeFeed)
    memcpy(work, raw.baseAddress!, len)
    if probeReread {
        let bytes = work.assumingMemoryBound(to: UInt8.self)
        var sum = 0
        var i = 0
        while i < len {
            sum &+= Int(bytes[i])
            i += 64
        }
        probeSink &+= sum
    }
    if swift {
        let state = spiIncrNew(work, len, 1, probeTJSON)
        var err = SPIReadError()
        let t0 = now()
        let doc = spiIncrRead(state, feed, &err)
        let t1 = now()
        precondition(doc != nil || feed < len)
        doc?.free()
        spiIncrFree(state)
        return t1 - t0
    }
    let state = yyjson_incr_new(work.assumingMemoryBound(to: CChar.self), len, 1, probeYYJSON)
    var err = yyjson_read_err()
    let t0 = now()
    let doc = yyjson_incr_read(state, feed, &err)
    let t1 = now()
    precondition(doc != nil || feed < len)
    yyjson_doc_free(doc)
    yyjson_incr_free(state)
    return t1 - t0
}

@inline(never)
private func probeChunkPass(
    _ raw: UnsafeRawBufferPointer,
    _ work: UnsafeMutableRawPointer,
    chunk: Int,
    swift: Bool,
    into times: inout [[UInt64]]
) {
    let len = raw.count
    memcpy(work, raw.baseAddress!, len)
    var readLen = 0
    var index = 0
    if swift {
        let state = spiIncrNew(work, len, 1, probeTJSON)
        var err = SPIReadError()
        var doc: UnsafeJSONDocument?
        repeat {
            readLen = chunk >= len - readLen ? len : readLen + chunk
            let t0 = now()
            doc = spiIncrRead(state, readLen, &err)
            times[index].append(now() - t0)
            index += 1
        } while doc == nil && err.code == 14
        doc!.free()
        spiIncrFree(state)
        return
    }
    let state = yyjson_incr_new(work.assumingMemoryBound(to: CChar.self), len, 1, probeYYJSON)
    var err = yyjson_read_err()
    var doc: UnsafeMutablePointer<yyjson_doc>?
    repeat {
        readLen = chunk >= len - readLen ? len : readLen + chunk
        let t0 = now()
        doc = yyjson_incr_read(state, readLen, &err)
        times[index].append(now() - t0)
        index += 1
    } while doc == nil && err.code == YYJSON_READ_ERROR_MORE
    precondition(doc != nil)
    yyjson_doc_free(doc)
    yyjson_incr_free(state)
}

private func probeSizes(_ datasets: [(String, [UInt8])], budget: Double) {
    let group = "probe-size"
    guard let gsoc = datasets.first(where: { $0.0 == "gsoc-2018.json" })?.1,
          let twitter = datasets.first(where: { $0.0 == "twitter.json" })?.1,
          let center = datasets.first(where: { $0.0 == "update-center.json" })?.1
    else { return }
    func repeated(_ bytes: [UInt8], _ count: Int) -> [UInt8] {
        var out: [UInt8] = [0x5B]
        for i in 0 ..< count {
            if i > 0 { out.append(0x2C) }
            out.append(contentsOf: bytes)
        }
        out.append(0x5D)
        return out
    }
    func run(_ label: String, _ bytes: [UInt8], feed: Int = Int.max, reread: Bool = false, fixed: Bool = false) {
        let block = malloc(bytes.count + 8192)!
        memset(block, 0, bytes.count + 8192)
        probeFeed = feed
        probeReread = reread
        probeArena.pointee.smallFixed = fixed
        var times: ([UInt64], [UInt64]) = ([], [])
        bytes.withUnsafeBytes { raw in
            let (c, s) = probeLoop(raw, block, budget: budget, swiftFirst: false, times: &times)
            line(group, label, min(raw.count, feed), c, s)
        }
        let cm = times.0.sorted()[times.0.count / 2]
        let sm = times.1.sorted()[times.1.count / 2]
        print("probe-size-median \(label): yyjson \(cm / 1000) us, TJSON \(sm / 1000) us, \(fmt(Double(cm) / Double(sm) * 100, 1))%")
        probeFeed = Int.max
        probeReread = false
        probeArena.pointee.smallFixed = false
        free(block)
    }
    run("gsoc", gsoc)
    run("gsoc state fixed", gsoc, fixed: true)
    run("gsoc buffer reread", gsoc, reread: true)
    for kilobytes in [128, 256, 512, 1024, 1536, 2048, 2560] {
        run("gsoc first \(kilobytes)K", gsoc, feed: kilobytes << 10)
    }
    run("twitter", twitter)
    run("twitter x5", repeated(twitter, 5))
    run("update-center", center)
    run("update-center x6", repeated(center, 6))
    run("gsoc x2", repeated(gsoc, 2))
    run("gsoc again", gsoc)

    let chunk = 64 << 10
    let count = (gsoc.count + chunk - 1) / chunk
    var c = [[UInt64]](repeating: [], count: count)
    var w = [[UInt64]](repeating: [], count: count)
    let block = malloc(gsoc.count + 8192)!
    memset(block, 0, gsoc.count + 8192)
    gsoc.withUnsafeBytes { raw in
        let deadline = now() + UInt64(budget * 1e9)
        repeat {
            probeChunkPass(raw, block, chunk: chunk, swift: false, into: &c)
            probeChunkPass(raw, block, chunk: chunk, swift: true, into: &w)
        } while now() < deadline || c[0].count < 5
    }
    free(block)
    func medians(_ times: [[UInt64]]) -> [UInt64] {
        times.map { $0.sorted()[$0.count / 2] }
    }
    let cm = medians(c)
    let wm = medians(w)
    var text = "probe-chunks gsoc passes \(c[0].count), median us per 64K chunk, yyjson/TJSON:"
    for i in 0 ..< count {
        text += " \(cm[i] / 1000)/\(wm[i] / 1000)"
    }
    print(text)
    print("probe-chunks gsoc sum of medians: yyjson \(cm.reduce(0, +) / 1000) us, TJSON \(wm.reduce(0, +) / 1000) us")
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

#if os(Linux)
@_silgen_name("sched_setaffinity")
private func schedSetAffinity(_ pid: Int32, _ size: Int, _ mask: UnsafeRawPointer) -> Int32
#endif

#if os(Linux) || os(Windows)
private func pinCurrentThread(_ cpu: Int) {
    #if os(Windows)
    SetThreadAffinityMask(GetCurrentThread(), DWORD_PTR(1) << DWORD_PTR(cpu))
    #else
    var set = [UInt8](repeating: 0, count: 128)
    set[cpu / 8] |= UInt8(1) << UInt8(cpu % 8)
    _ = set.withUnsafeBytes { schedSetAffinity(0, $0.count, $0.baseAddress!) }
    #endif
}

private func siblingOfFirstProcessor() -> Int {
    #if os(Linux)
    if let text = try? String(contentsOfFile: "/sys/devices/system/cpu/cpu0/topology/thread_siblings_list", encoding: .utf8) {
        let ids = text.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        if let other = ids.first(where: { $0 != 0 }) { return other }
    }
    #endif
    return 1
}

@inline(never)
@_optimize(none)
private func probeStopped(_ flag: UnsafeMutablePointer<Int>) -> Bool {
    flag.pointee != 0
}

private enum ProbeNeighbour: String {
    case spin
    case memory
    case parse
}

private func startNeighbour(_ kind: ProbeNeighbour, cpu: Int, document: [UInt8], flags: UnsafeMutablePointer<Int>) -> Thread {
    let address = UInt(bitPattern: flags)
    let thread = Thread {
        let flags = UnsafeMutablePointer<Int>(bitPattern: address)!
        pinCurrentThread(cpu)
        flags[1] = 1
        switch kind {
        case .spin:
            var x: UInt64 = 88172645463325252
            while !probeStopped(flags) {
                for _ in 0 ..< 100_000 {
                    x ^= x << 13
                    x ^= x >> 7
                    x ^= x << 17
                }
                flags[2] = Int(truncatingIfNeeded: x)
            }
            flags[2] = Int(truncatingIfNeeded: x)
        case .memory:
            let size = 32 << 20
            let block = malloc(size)!.assumingMemoryBound(to: UInt8.self)
            memset(block, 1, size)
            var sum = 0
            while !probeStopped(flags) {
                var i = 0
                while i < size {
                    block[i] &+= 1
                    sum &+= Int(block[i])
                    i += 64
                }
            }
            flags[2] = sum
            free(block)
        case .parse:
            document.withUnsafeBytes { raw in
                let cptr = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
                while !probeStopped(flags) {
                    yyjson_doc_free(yyjson_read_opts(cptr, raw.count, 0, nil, nil))
                }
            }
        }
        flags[1] = 2
    }
    thread.start()
    while flags[1] == 0 { Thread.sleep(forTimeInterval: 0.001) }
    return thread
}

private func probeNeighbours(_ datasets: [(String, [UInt8])], budget: Double) {
    let group = "probe-smt"
    guard let gsoc = datasets.first(where: { $0.0 == "gsoc-2018.json" })?.1,
          let twitter = datasets.first(where: { $0.0 == "twitter.json" })?.1,
          let citm = datasets.first(where: { $0.0 == "citm_catalog.json" })?.1
    else { return }
    let sibling = siblingOfFirstProcessor()
    let other = sibling == 1 ? 2 : 1
    print("probe-smt main thread on processor 0, sibling \(sibling), other core \(other), processors \(ProcessInfo.processInfo.activeProcessorCount)")
    pinCurrentThread(0)
    func run(_ label: String, _ bytes: [UInt8], _ kind: ProbeNeighbour?, _ cpu: Int) {
        let flags = UnsafeMutablePointer<Int>.allocate(capacity: 3)
        flags.initialize(repeating: 0, count: 3)
        if let kind { _ = startNeighbour(kind, cpu: cpu, document: citm, flags: flags) }
        let block = malloc(bytes.count + 8192)!
        memset(block, 0, bytes.count + 8192)
        var times: ([UInt64], [UInt64]) = ([], [])
        bytes.withUnsafeBytes { raw in
            let (c, s) = probeLoop(raw, block, budget: budget, swiftFirst: false, times: &times)
            line(group, label, raw.count, c, s)
        }
        let cm = times.0.sorted()[times.0.count / 2]
        let sm = times.1.sorted()[times.1.count / 2]
        print("probe-smt-median \(label): yyjson \(cm / 1000) us, TJSON \(sm / 1000) us, \(fmt(Double(cm) / Double(sm) * 100, 1))%")
        free(block)
        flags[0] = 1
        if kind != nil { while flags[1] != 2 { Thread.sleep(forTimeInterval: 0.001) } }
        flags.deallocate()
    }
    for (name, bytes) in [("gsoc", gsoc), ("twitter", twitter)] {
        run("\(name) quiet", bytes, nil, 0)
        for kind in [ProbeNeighbour.spin, .memory, .parse] {
            run("\(name) sibling \(kind.rawValue)", bytes, kind, sibling)
            run("\(name) other \(kind.rawValue)", bytes, kind, other)
        }
        run("\(name) quiet again", bytes, nil, 0)
    }
}
#endif

@inline(never)
private func probeControlPass(_ raw: UnsafeRawBufferPointer, _ work: UnsafeMutableRawPointer) -> UInt64 {
    let len = raw.count
    memcpy(work, raw.baseAddress!, len)
    if probeReread {
        let bytes = work.assumingMemoryBound(to: UInt8.self)
        var sum = 0
        var i = 0
        while i < len {
            sum &+= Int(bytes[i])
            i += 64
        }
        probeSink &+= sum
    }
    let state = control_yyjson_incr_new(work.assumingMemoryBound(to: CChar.self), len, 1, probeYYJSON)
    var err = yyjson_read_err()
    let t0 = now()
    let doc = control_yyjson_incr_read(state, len, &err)
    let t1 = now()
    precondition(doc != nil)
    yyjson_doc_free(doc?.assumingMemoryBound(to: yyjson_doc.self))
    control_yyjson_incr_free(state)
    return t1 - t0
}

@inline(never)
private func probeControlLoop(
    _ raw: UnsafeRawBufferPointer,
    _ work: UnsafeMutableRawPointer,
    budget: Double,
    times: UnsafeMutablePointer<([UInt64], [UInt64])>
) -> (Measurement, Measurement) {
    var c = Measurement()
    var s = Measurement()
    let deadline = now() + UInt64(budget * 1e9)
    repeat {
        let first = probePass(raw, work, swift: false)
        let second = probeControlPass(raw, work)
        c.add(first)
        s.add(second)
        times.pointee.0.append(first)
        times.pointee.1.append(second)
    } while now() < deadline || c.runs < 5
    return (c, s)
}

private func probeStrings(_ length: Int, total: Int) -> [UInt8] {
    var out: [UInt8] = [0x5B]
    var letter: UInt8 = 0
    while out.count < total {
        if out.count > 1 { out.append(0x2C) }
        out.append(0x22)
        for _ in 0 ..< length {
            out.append(0x61 + letter % 26)
            letter &+= 1
        }
        out.append(0x22)
    }
    out.append(0x5D)
    return out
}

#if TJSON_BENCH_REPLICA && arch(x86_64)
private func probeReplica(budget: Double) {
    let total = 3 << 20
    let names = ["rbp 14", "rbp 16", "rbx 14", "rbx 16"]
    let capacity = 1 << 20
    let vals = UnsafeMutablePointer<UInt64>.allocate(capacity: capacity)
    vals.initialize(repeating: 0, count: capacity)
    for reread in [false, true] {
        for length in [total, 4000, 1000, 250] {
            let bytes = probeStrings(length, total: total)
            let work = malloc(bytes.count + 8192)!
            memset(work, 0, bytes.count + 8192)
            var times = [[UInt64]](repeating: [], count: names.count)
            bytes.withUnsafeBytes { raw in
                let deadline = now() + UInt64(budget * 4e9)
                repeat {
                    for variant in 0 ..< names.count {
                        memcpy(work, raw.baseAddress!, raw.count)
                        if reread {
                            let bytes = work.assumingMemoryBound(to: UInt8.self)
                            var sum = 0
                            var i = 0
                            while i < raw.count {
                                sum &+= Int(bytes[i])
                                i += 64
                            }
                            probeSink &+= sum
                        }
                        let t0 = now()
                        let count = tjson_replica_parse(Int32(variant), work.assumingMemoryBound(to: UInt8.self), vals)
                        let t1 = now()
                        probeSink &+= count
                        times[variant].append(t1 - t0)
                    }
                } while now() < deadline || times[0].count < 5
            }
            var text = "probe-replica " + (length == total ? "one string" : "strings of \(length)") + (reread ? " reread" : "") + ":"
            for variant in 0 ..< names.count {
                let sorted = times[variant].sorted()
                text += " \(names[variant]) \(sorted[sorted.count / 2] / 1000) us (best \(sorted[0] / 1000)),"
            }
            text.removeLast()
            print(text)
            free(work)
        }
    }
    vals.deallocate()
}
#endif

private func printObjectPlaces(_ label: String, _ object: UnsafeMutablePointer<yyjson_mut_val>?) {
    var places = "\(label) object at \(String(UInt(bitPattern: object), radix: 16)), keys and values at"
    var iter = yyjson_mut_obj_iter()
    yyjson_mut_obj_iter_init(object, &iter)
    while let key = yyjson_mut_obj_iter_next(&iter) {
        places += " " + String(UInt(bitPattern: key), radix: 16) + " " + String(UInt(bitPattern: yyjson_mut_obj_iter_get_val(key)), radix: 16)
    }
    print(places)
}

func arrangedObjects(
    _ cobj: UnsafeMutablePointer<yyjson_mut_val>?,
    _ sobj: UnsafeMutableRawPointer?,
    _ size: Int
) -> (UnsafeMutablePointer<yyjson_mut_val>?, UnsafeMutableRawPointer?) {
    guard let arrangement = ProcessInfo.processInfo.environment["TJSON_BENCH_OBJECTS"] else { return (cobj, sobj) }
    let cdata = UnsafeMutableRawPointer(cobj)
    let sdata = sobj?.assumingMemoryBound(to: yyjson_mut_val.self)
    if size == 8 {
        printObjectPlaces("probe-objects \(arrangement), yyjson", cobj)
        printObjectPlaces("probe-objects \(arrangement), TJSON", sdata)
    }
    switch arrangement {
    case "swap": return (sdata, cdata)
    case "c": return (cobj, cdata)
    case "swift": return (sdata, sobj)
    default: return (cobj, sobj)
    }
}

@inline(never)
private func probeIterateC(_ obj: UnsafeMutablePointer<yyjson_mut_val>?, _ passes: Int) -> UInt64 {
    var sum: UInt64 = 0
    for _ in 0 ..< passes {
        var iter = yyjson_mut_obj_iter()
        yyjson_mut_obj_iter_init(obj, &iter)
        while let key = yyjson_mut_obj_iter_next(&iter) {
            sum &+= yyjson_mut_obj_iter_get_val(key).pointee.uni.u64
        }
    }
    return sum
}

@inline(never)
private func probeIterateSwift(_ obj: UnsafeMutableRawPointer?, _ passes: Int) -> UInt64 {
    var sum: UInt64 = 0
    for _ in 0 ..< passes {
        var iter = yyjson_mut_obj_iter()
        _ = spiMutObjIterInit(obj, &iter)
        while let key = spiMutObjIterNext(&iter) {
            sum &+= spiMutObjIterGetVal(key)!.assumingMemoryBound(to: yyjson_mut_val.self).pointee.uni.u64
        }
    }
    return sum
}

private func probeObjectIteration(budget: Double) {
    let keyLength = 9
    let names = ["yyjson loop, yyjson object", "yyjson loop, TJSON object", "TJSON loop, yyjson object", "TJSON loop, TJSON object"]
    for size in [8, 64] {
        let keys = UnsafeMutablePointer<UInt8>.allocate(capacity: size * (keyLength + 1))
        defer { keys.deallocate() }
        for i in 0 ..< size {
            let text = Array(String(format: "k%08d", i).utf8)
            for j in 0 ..< keyLength { keys[i * (keyLength + 1) + j] = text[j] }
            keys[i * (keyLength + 1) + keyLength] = 0
        }
        let ckeys = UnsafeMutableRawPointer(keys).assumingMemoryBound(to: CChar.self)
        let passes = max(1, 65536 / (size * size / 8 + size)) * 8
        let expected = UInt64(size * (size - 1) / 2 * passes)
        for trial in 0 ..< 4 {
            let shift = malloc(trial * 40 + 1)
            let cdoc = yyjson_mut_doc_new(nil)
            let sdoc = spiMutDocNew(nil)
            let cobj = yyjson_mut_obj(cdoc)
            let sobj = spiMutObj(sdoc)
            for i in 0 ..< size {
                yyjson_mut_obj_add(cobj, yyjson_mut_strn(cdoc, ckeys + i * (keyLength + 1), keyLength), yyjson_mut_uint(cdoc, UInt64(i)))
                _ = spiMutObjAdd(sobj, spiMutStrn(sdoc, keys + i * (keyLength + 1), keyLength), spiMutUInt(sdoc, UInt64(i)))
            }
            let cdata = UnsafeMutableRawPointer(cobj)
            let sdata = sobj!.assumingMemoryBound(to: yyjson_mut_val.self)
            var times = [[UInt64]](repeating: [], count: names.count)
            let deadline = now() + UInt64(budget * 2e9)
            var first = 0
            repeat {
                for step in 0 ..< names.count {
                    let variant = (first + step) % names.count
                    let t0 = now()
                    let sum: UInt64
                    switch variant {
                    case 0: sum = probeIterateC(cobj, passes)
                    case 1: sum = probeIterateC(sdata, passes)
                    case 2: sum = probeIterateSwift(cdata, passes)
                    default: sum = probeIterateSwift(sobj, passes)
                    }
                    let t1 = now()
                    precondition(sum == expected)
                    times[variant].append(t1 - t0)
                }
                first += 1
            } while now() < deadline || times[0].count < 5
            var text = "probe-objiter \(size) keys, objects \(trial):"
            for variant in 0 ..< names.count {
                let sorted = times[variant].sorted()
                text += " \(names[variant]) \(sorted[sorted.count / 2]) ns (best \(sorted[0])),"
            }
            text.removeLast()
            print(text)
            if size == 8 {
                printObjectPlaces("probe-objiter \(size) keys, objects \(trial), yyjson", cobj)
                printObjectPlaces("probe-objiter \(size) keys, objects \(trial), TJSON", sdata)
            }
            yyjson_mut_doc_free(cdoc)
            spiMutDocFree(sdoc)
            free(shift)
        }
    }
}

private func probeOrder(budget: Double) {
    let keyLength = 9
    let size = 8
    let keys = UnsafeMutablePointer<UInt8>.allocate(capacity: size * (keyLength + 1))
    defer { keys.deallocate() }
    for i in 0 ..< size {
        let text = Array(String(format: "k%08d", i).utf8)
        for j in 0 ..< keyLength { keys[i * (keyLength + 1) + j] = text[j] }
        keys[i * (keyLength + 1) + keyLength] = 0
    }
    let ckeys = UnsafeMutableRawPointer(keys).assumingMemoryBound(to: CChar.self)
    let cdoc = yyjson_mut_doc_new(nil)
    let sdoc = spiMutDocNew(nil)
    let cobj = yyjson_mut_obj(cdoc)
    let sobj = spiMutObj(sdoc)
    for i in 0 ..< size {
        yyjson_mut_obj_add(cobj, yyjson_mut_strn(cdoc, ckeys + i * (keyLength + 1), keyLength), yyjson_mut_uint(cdoc, UInt64(i)))
        _ = spiMutObjAdd(sobj, spiMutStrn(sdoc, keys + i * (keyLength + 1), keyLength), spiMutUInt(sdoc, UInt64(i)))
    }
    let rounds = runtimeValue(max(1, 65536 / (size * size / 8 + size)))
    let expected = UInt64(size * (size - 1) / 2 * rounds * 8)
    func report(_ label: String, _ first: Measurement, _ second: Measurement) {
        let visits = Double(size * rounds * 8)
        let best = Double(first.best) / Double(second.best) * 100
        let mean = first.mean / second.mean * 100
        print("probe-order \(label): first \(fmt(Double(first.best) / visits, 4)) ns, second \(fmt(Double(second.best) / visits, 4)) ns, first/second \(fmt(best, 1))% best \(fmt(mean, 1))% mean")
    }
    var (first, second) = race(
        budget: budget,
        {
            var sum: UInt64 = 0
            for _ in 0 ..< rounds * 8 {
                var iter = yyjson_mut_obj_iter()
                yyjson_mut_obj_iter_init(cobj, &iter)
                while let key = yyjson_mut_obj_iter_next(&iter) {
                    sum &+= yyjson_mut_obj_iter_get_val(key).pointee.uni.u64
                }
            }
            precondition(sum == expected)
        },
        {
            var sum: UInt64 = 0
            for _ in 0 ..< rounds * 8 {
                var iter = yyjson_mut_obj_iter()
                _ = spiMutObjIterInit(sobj, &iter)
                while let key = spiMutObjIterNext(&iter) {
                    sum &+= spiMutObjIterGetVal(key)!.assumingMemoryBound(to: yyjson_mut_val.self).pointee.uni.u64
                }
            }
            precondition(sum == expected)
        }
    )
    report("yyjson then TJSON", first, second)
    (first, second) = race(
        budget: budget,
        {
            var sum: UInt64 = 0
            for _ in 0 ..< rounds * 8 {
                var iter = yyjson_mut_obj_iter()
                _ = spiMutObjIterInit(sobj, &iter)
                while let key = spiMutObjIterNext(&iter) {
                    sum &+= spiMutObjIterGetVal(key)!.assumingMemoryBound(to: yyjson_mut_val.self).pointee.uni.u64
                }
            }
            precondition(sum == expected)
        },
        {
            var sum: UInt64 = 0
            for _ in 0 ..< rounds * 8 {
                var iter = yyjson_mut_obj_iter()
                yyjson_mut_obj_iter_init(cobj, &iter)
                while let key = yyjson_mut_obj_iter_next(&iter) {
                    sum &+= yyjson_mut_obj_iter_get_val(key).pointee.uni.u64
                }
            }
            precondition(sum == expected)
        }
    )
    report("TJSON then yyjson", first, second)
    (first, second) = race(
        budget: budget,
        {
            var sum: UInt64 = 0
            for _ in 0 ..< rounds * 8 {
                var iter = yyjson_mut_obj_iter()
                _ = spiMutObjIterInit(sobj, &iter)
                while let key = spiMutObjIterNext(&iter) {
                    sum &+= spiMutObjIterGetVal(key)!.assumingMemoryBound(to: yyjson_mut_val.self).pointee.uni.u64
                }
            }
            precondition(sum == expected)
        },
        {
            var sum: UInt64 = 0
            for _ in 0 ..< rounds * 8 {
                var iter = yyjson_mut_obj_iter()
                _ = spiMutObjIterInit(sobj, &iter)
                while let key = spiMutObjIterNext(&iter) {
                    sum &+= spiMutObjIterGetVal(key)!.assumingMemoryBound(to: yyjson_mut_val.self).pointee.uni.u64
                }
            }
            precondition(sum == expected)
        }
    )
    report("TJSON then TJSON", first, second)
    (first, second) = race(
        budget: budget,
        {
            var sum: UInt64 = 0
            for _ in 0 ..< rounds * 8 {
                var iter = yyjson_mut_obj_iter()
                yyjson_mut_obj_iter_init(cobj, &iter)
                while let key = yyjson_mut_obj_iter_next(&iter) {
                    sum &+= yyjson_mut_obj_iter_get_val(key).pointee.uni.u64
                }
            }
            precondition(sum == expected)
        },
        {
            var sum: UInt64 = 0
            for _ in 0 ..< rounds * 8 {
                var iter = yyjson_mut_obj_iter()
                yyjson_mut_obj_iter_init(cobj, &iter)
                while let key = yyjson_mut_obj_iter_next(&iter) {
                    sum &+= yyjson_mut_obj_iter_get_val(key).pointee.uni.u64
                }
            }
            precondition(sum == expected)
        }
    )
    report("yyjson then yyjson", first, second)
    yyjson_mut_doc_free(cdoc)
    spiMutDocFree(sdoc)
}

private func probeRead(_ datasets: [(String, [UInt8])], budget: Double) {
    let names = ["yyjson", "copy", "TJSON"]
    for (name, original) in datasets where name.hasPrefix("canada") || name.hasPrefix("gsoc") {
        for (form, bytes) in [("", original), (" indented", prettyWithC(original))] {
            let scratch = UnsafeMutableRawBufferPointer.allocate(byteCount: bytes.count + 4, alignment: 16)
            defer { scratch.deallocate() }
            let cptr = scratch.baseAddress!.assumingMemoryBound(to: CChar.self)
            bytes.withUnsafeBytes { raw in
                let source = UnsafeMutablePointer(mutating: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
                for mode in ["fresh copy", "buffer read first", "whole read"] {
                    var times = [[UInt64]](repeating: [], count: names.count)
                    let deadline = now() + UInt64(budget * 1.5e9)
                    var first = 0
                    repeat {
                        for step in 0 ..< names.count {
                            let side = (first + step) % names.count
                            if mode != "whole read" {
                                memcpy(scratch.baseAddress!, raw.baseAddress!, raw.count)
                                memset(scratch.baseAddress! + raw.count, 0, 4)
                            }
                            if mode == "buffer read first" {
                                let work = scratch.baseAddress!.assumingMemoryBound(to: UInt8.self)
                                var sum = 0
                                var i = 0
                                while i < raw.count {
                                    sum &+= Int(work[i])
                                    i += 64
                                }
                                probeSink &+= sum
                            }
                            let inPlace = mode != "whole read"
                            let t0 = now()
                            switch side {
                            case 0:
                                let doc = inPlace ? yyjson_read_opts(cptr, raw.count, YYJSON_READ_INSITU, nil, nil) : yyjson_read_opts(source, raw.count, 0, nil, nil)
                                precondition(doc != nil)
                                yyjson_doc_free(doc)
                            case 1:
                                let doc = inPlace ? control_yyjson_read_opts(cptr, raw.count, YYJSON_READ_INSITU, nil, nil) : control_yyjson_read_opts(source, raw.count, 0, nil, nil)
                                precondition(doc != nil)
                                yyjson_doc_free(doc?.assumingMemoryBound(to: yyjson_doc.self))
                            default:
                                let doc = inPlace ? try! UnsafeJSONDocument.read(inPlace: scratch, count: raw.count) : try! UnsafeJSONDocument.read(raw)
                                doc.free()
                            }
                            times[side].append(now() - t0)
                        }
                        first += 1
                    } while now() < deadline || times[0].count < 5
                    var text = "probe-read \(name)\(form), \(mode):"
                    for side in 0 ..< names.count {
                        let sorted = times[side].sorted()
                        text += " \(names[side]) \(sorted[sorted.count / 2] / 1000) us (best \(sorted[0] / 1000)),"
                    }
                    text.removeLast()
                    print(text)
                }
            }
        }
    }
}

private func probeSynthetic(_ datasets: [(String, [UInt8])], budget: Double) {
    let group = "probe-synth"
    guard let gsoc = datasets.first(where: { $0.0 == "gsoc-2018.json" })?.1 else { return }
    let total = 3 << 20
    func strings(_ length: Int) -> [UInt8] { probeStrings(length, total: total) }
    func run(_ label: String, _ bytes: [UInt8], reread: Bool = false) {
        let block = malloc(bytes.count + 8192)!
        memset(block, 0, bytes.count + 8192)
        probeReread = reread
        var times: ([UInt64], [UInt64]) = ([], [])
        bytes.withUnsafeBytes { raw in
            let (c, s) = probeLoop(raw, block, budget: budget, swiftFirst: false, times: &times)
            line(group, label, raw.count, c, s)
        }
        let cm = times.0.sorted()[times.0.count / 2]
        let sm = times.1.sorted()[times.1.count / 2]
        print("probe-synth-median \(label): yyjson \(cm / 1000) us, TJSON \(sm / 1000) us, \(fmt(Double(cm) / Double(sm) * 100, 1))%")
        probeReread = false
        free(block)
    }
    func control(_ label: String, _ bytes: [UInt8], reread: Bool = false) {
        let block = malloc(bytes.count + 8192)!
        memset(block, 0, bytes.count + 8192)
        probeReread = reread
        var times: ([UInt64], [UInt64]) = ([], [])
        bytes.withUnsafeBytes { raw in
            let (c, s) = probeControlLoop(raw, block, budget: budget, times: &times)
            line("probe-control", label, raw.count, c, s)
        }
        let cm = times.0.sorted()[times.0.count / 2]
        let sm = times.1.sorted()[times.1.count / 2]
        print("probe-control-median \(label): yyjson \(cm / 1000) us, its copy \(sm / 1000) us, \(fmt(Double(cm) / Double(sm) * 100, 1))%")
        probeReread = false
        free(block)
    }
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
    for reread in [false, true] {
        let suffix = reread ? " reread" : ""
        run("one string" + suffix, strings(total), reread: reread)
        control("one string" + suffix, strings(total), reread: reread)
        for length in [4000, 1000, 250, 60, 16] {
            run("strings of \(length)" + suffix, strings(length), reread: reread)
            control("strings of \(length)" + suffix, strings(length), reread: reread)
        }
        run("gsoc no escapes" + suffix, plain, reread: reread)
        control("gsoc no escapes" + suffix, plain, reread: reread)
        run("gsoc" + suffix, gsoc, reread: reread)
        control("gsoc" + suffix, gsoc, reread: reread)
    }
}

func runExtraBenchmarks(_ datasets: [(String, [UInt8])], budget: Double) {
    if selected("probe-synth") { probeSynthetic(datasets, budget: budget) }
    if selected("probe-objiter") { probeObjectIteration(budget: budget) }
    if selected("probe-order") { probeOrder(budget: budget) }
    if selected("probe-read") { probeRead(datasets, budget: budget) }
    #if TJSON_BENCH_REPLICA && arch(x86_64)
    if selected("probe-replica") { probeReplica(budget: budget) }
    #endif
    #if os(Linux) || os(Windows)
    if selected("probe-smt") { probeNeighbours(datasets, budget: budget) }
    #endif
    if selected("probe-incr") { probeIncremental(datasets, budget: budget) }
    if selected("probe-size") { probeSizes(datasets, budget: budget) }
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
    if selected("reuse-read-pretty") {
        for (name, bytes) in datasets {
            reuseRead(name, prettyWithC(bytes), budget: budget, group: "reuse-read-pretty")
        }
    }
    if selected("probe-alloc") { probeAllocations(datasets) }
    if selected("probe-pretty") { probePretty(datasets, budget: budget) }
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
    if selected("swap-read-minified") {
        for (name, bytes) in datasets {
            swappedRead(name, minifyWithC(bytes), budget: budget, group: "swap-read-minified")
        }
    }
    if selected("swap-read-pretty") {
        for (name, bytes) in datasets {
            swappedRead(name, prettyWithC(bytes), budget: budget, group: "swap-read-pretty")
        }
    }
    if selected("swap-read-in-place") {
        for (name, bytes) in datasets {
            swappedReadInPlace(name, bytes, budget: budget, group: "swap-read-in-place")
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
