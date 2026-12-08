import CYYJSON
import Foundation
@_spi(Testing) import TJSON

@inline(never)
private func phasesOfC(_ count: Int, _ out: UnsafeMutablePointer<Measurement>) {
    let t0 = now()
    let doc = yyjson_mut_doc_new(nil)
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
private func phasesOfSwift(_ count: Int, _ out: UnsafeMutablePointer<Measurement>) {
    let t0 = now()
    let doc = spiMutDocNew(nil)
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

func runPhaseBenchmarks(budget: Double) {
    guard filter == "phases" || filter == "phases-swift-first" else { return }
    let count = runtimeValue(1_000_000)
    let c = UnsafeMutablePointer<Measurement>.allocate(capacity: 4)
    let s = UnsafeMutablePointer<Measurement>.allocate(capacity: 4)
    c.initialize(repeating: Measurement(), count: 4)
    s.initialize(repeating: Measurement(), count: 4)
    defer {
        c.deallocate()
        s.deallocate()
    }
    let scratch = UnsafeMutablePointer<Measurement>.allocate(capacity: 4)
    scratch.initialize(repeating: Measurement(), count: 4)
    defer { scratch.deallocate() }
    phasesOfC(count, scratch)
    phasesOfSwift(count, scratch)
    let deadline = now() + UInt64(budget * 1e9)
    var flip = filter == "phases-swift-first"
    repeat {
        if flip {
            phasesOfSwift(count, s)
            phasesOfC(count, c)
        } else {
            phasesOfC(count, c)
            phasesOfSwift(count, s)
        }
        if filter == "phases" { flip.toggle() }
    } while now() < deadline || c[0].runs < 5
    operationLine(filter, "create", 1, c[0], s[0])
    operationLine(filter, "append 1M uint", count, c[1], s[1])
    operationLine(filter, "free", 1, c[2], s[2])
    operationLine(filter, "whole", count, c[3], s[3])
}
