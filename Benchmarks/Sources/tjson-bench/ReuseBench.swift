import CYYJSON
import Foundation
import TJSON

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

func runReuseBenchmarks(_ datasets: [(String, [UInt8])], budget: Double) {
    if selected("reuse-read") {
        for (name, bytes) in datasets {
            reuseRead(name, bytes, budget: budget, group: "reuse-read")
        }
    }
    if selected("reuse-incr-64k") {
        for (name, bytes) in datasets {
            benchIncremental(name, bytes, chunk: 64 * 1024, budget: budget, group: "reuse-incr-64k", allocatorC: reuseYYJSON, allocator: reuseTJSON)
        }
    }
    if selected("reuse-incr-whole") {
        for (name, bytes) in datasets {
            benchIncremental(name, bytes, chunk: Int.max, budget: budget, group: "reuse-incr-whole", allocatorC: reuseYYJSON, allocator: reuseTJSON)
        }
    }
}
