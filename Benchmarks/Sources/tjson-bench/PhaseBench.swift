import CYYJSON
import Foundation
@_spi(Testing) import TJSON

private struct KeptBlock {
    var pointer: UnsafeMutableRawPointer?
    var size = 0
    var live = false
}

private let keptBlocks = 32

private func makeKeptBlocks() -> UnsafeMutableRawPointer {
    let blocks = UnsafeMutablePointer<KeptBlock>.allocate(capacity: keptBlocks)
    blocks.initialize(repeating: KeptBlock(), count: keptBlocks)
    return UnsafeMutableRawPointer(blocks)
}

private let keepingMalloc: JSONAllocator.Malloc = { context, size in
    let blocks = context.unsafelyUnwrapped.assumingMemoryBound(to: KeptBlock.self)
    for i in 0 ..< keptBlocks where !blocks[i].live && blocks[i].size == size {
        blocks[i].live = true
        return blocks[i].pointer
    }
    guard let pointer = malloc(size) else { return nil }
    for i in 0 ..< keptBlocks where blocks[i].pointer == nil {
        blocks[i] = KeptBlock(pointer: pointer, size: size, live: true)
        return pointer
    }
    fatalError("more blocks than the phase benchmark keeps")
}

private let keepingFree: JSONAllocator.Free = { context, pointer in
    let blocks = context.unsafelyUnwrapped.assumingMemoryBound(to: KeptBlock.self)
    for i in 0 ..< keptBlocks where blocks[i].pointer == pointer {
        blocks[i].live = false
        return
    }
}

private let keepingRealloc: JSONAllocator.Realloc = { _, _, _, _ in
    fatalError("the phase benchmark does not reallocate")
}

@inline(never)
private func phasesOfC(_ count: Int, _ out: UnsafeMutablePointer<Measurement>, _ alc: UnsafePointer<yyjson_alc>?) {
    let t0 = now()
    let doc = yyjson_mut_doc_new(alc)
    let arr = yyjson_mut_arr(doc)
    let t1 = now()
    var i: UInt64 = 0
    while i < UInt64(count) {
        yyjson_mut_arr_append(arr, yyjson_mut_uint(doc, i))
        i &+= 1
    }
    let t2 = now()
    precondition(yyjson_mut_arr_size(arr) == count)
    yyjson_mut_doc_free(doc)
    let t3 = now()
    out[0].add(t1 - t0)
    out[1].add(t2 - t1)
    out[2].add(t3 - t2)
    out[3].add(t3 - t0)
}

@inline(never)
private func phasesOfSwift(_ count: Int, _ out: UnsafeMutablePointer<Measurement>, _ alc: JSONAllocator?) {
    let t0 = now()
    let doc = spiMutDocNew(alc)
    let arr = spiMutArr(doc)
    let t1 = now()
    var i: UInt64 = 0
    while i < UInt64(count) {
        _ = spiMutArrAppend(arr, spiMutUInt(doc, i))
        i &+= 1
    }
    let t2 = now()
    precondition(spiMutArrSize(arr) == count)
    spiMutDocFree(doc)
    let t3 = now()
    out[0].add(t1 - t0)
    out[1].add(t2 - t1)
    out[2].add(t3 - t2)
    out[3].add(t3 - t0)
}

private func racePhases(_ prefix: String, _ count: Int, budget: Double, _ calc: UnsafePointer<yyjson_alc>?, _ salc: JSONAllocator?) {
    let c = UnsafeMutablePointer<Measurement>.allocate(capacity: 4)
    let s = UnsafeMutablePointer<Measurement>.allocate(capacity: 4)
    let scratch = UnsafeMutablePointer<Measurement>.allocate(capacity: 4)
    c.initialize(repeating: Measurement(), count: 4)
    s.initialize(repeating: Measurement(), count: 4)
    scratch.initialize(repeating: Measurement(), count: 4)
    defer {
        c.deallocate()
        s.deallocate()
        scratch.deallocate()
    }
    phasesOfC(count, scratch, calc)
    phasesOfSwift(count, scratch, salc)
    let deadline = now() + UInt64(budget * 1e9)
    var flip = filter == "phases-swift-first"
    repeat {
        if flip {
            phasesOfSwift(count, s, salc)
            phasesOfC(count, c, calc)
        } else {
            phasesOfC(count, c, calc)
            phasesOfSwift(count, s, salc)
        }
        if filter == "phases" { flip.toggle() }
    } while now() < deadline || c[0].runs < 5
    operationLine(filter, prefix + "create", 1, c[0], s[0])
    operationLine(filter, prefix + "append 1M uint", count, c[1], s[1])
    operationLine(filter, prefix + "free", 1, c[2], s[2])
    operationLine(filter, prefix + "whole", count, c[3], s[3])
}

#if TJSON_BENCH_EXTRA
    @inline(never)
    private func phasesOfCAgain(_ count: Int, _ out: UnsafeMutablePointer<Measurement>, _ alc: UnsafePointer<yyjson_alc>?) {
        let t0 = now()
        let doc = yyjson_mut_doc_new(alc)
        let arr = yyjson_mut_arr(doc)
        let t1 = now()
        var i: UInt64 = 0
        while i < UInt64(count) {
            yyjson_mut_arr_append(arr, yyjson_mut_uint(doc, i))
            i &+= 1
        }
        let t2 = now()
        precondition(yyjson_mut_arr_size(arr) == count)
        yyjson_mut_doc_free(doc)
        let t3 = now()
        out[3].add(t3 - t0)
        out[2].add(t3 - t2)
        out[1].add(t2 - t1)
        out[0].add(t1 - t0)
    }

    private func raceControlPhases(_ prefix: String, _ count: Int, budget: Double, _ first: UnsafePointer<yyjson_alc>?, _ second: UnsafePointer<yyjson_alc>?) {
        let c = UnsafeMutablePointer<Measurement>.allocate(capacity: 4)
        let s = UnsafeMutablePointer<Measurement>.allocate(capacity: 4)
        let scratch = UnsafeMutablePointer<Measurement>.allocate(capacity: 4)
        c.initialize(repeating: Measurement(), count: 4)
        s.initialize(repeating: Measurement(), count: 4)
        scratch.initialize(repeating: Measurement(), count: 4)
        defer {
            c.deallocate()
            s.deallocate()
            scratch.deallocate()
        }
        phasesOfC(count, scratch, first)
        phasesOfCAgain(count, scratch, second)
        let deadline = now() + UInt64(budget * 1e9)
        var flip = false
        repeat {
            if flip {
                phasesOfCAgain(count, s, second)
                phasesOfC(count, c, first)
            } else {
                phasesOfC(count, c, first)
                phasesOfCAgain(count, s, second)
            }
            flip.toggle()
        } while now() < deadline || c[0].runs < 5
        operationLine(filter, prefix + "append 1M uint", count, c[1], s[1])
    }
#endif

func runPhaseBenchmarks(budget: Double) {
    guard filter == "phases" || filter == "phases-swift-first" else { return }
    let count = runtimeValue(1_000_000)
    racePhases("", count, budget: budget, nil, nil)
    var kept = yyjson_alc(malloc: keepingMalloc, realloc: keepingRealloc, free: keepingFree, ctx: makeKeptBlocks())
    let keeping = JSONAllocator(malloc: keepingMalloc, realloc: keepingRealloc, free: keepingFree, context: makeKeptBlocks())
    withUnsafePointer(to: &kept) { racePhases("kept ", count, budget: budget, $0, keeping) }
    #if TJSON_BENCH_EXTRA
        let both = makeKeptBlocks()
        var shared = yyjson_alc(malloc: keepingMalloc, realloc: keepingRealloc, free: keepingFree, ctx: both)
        let sharing = JSONAllocator(malloc: keepingMalloc, realloc: keepingRealloc, free: keepingFree, context: both)
        withUnsafePointer(to: &shared) { racePhases("shared ", count, budget: budget, $0, sharing) }
        let blocks = both.assumingMemoryBound(to: KeptBlock.self)
        var held = 0
        var bytes = 0
        for i in 0 ..< keptBlocks where blocks[i].pointer != nil {
            held += 1
            bytes += blocks[i].size
        }
        print("probe-phases shared blocks \(held) bytes \(bytes)")
        var firstKept = yyjson_alc(malloc: keepingMalloc, realloc: keepingRealloc, free: keepingFree, ctx: makeKeptBlocks())
        var secondKept = yyjson_alc(malloc: keepingMalloc, realloc: keepingRealloc, free: keepingFree, ctx: makeKeptBlocks())
        withUnsafePointer(to: &firstKept) { first in
            withUnsafePointer(to: &secondKept) { second in
                raceControlPhases("control kept ", count, budget: budget, first, second)
                raceControlPhases("control shared ", count, budget: budget, first, first)
            }
        }
    #endif
}
