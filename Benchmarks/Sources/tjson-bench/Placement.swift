import CYYJSON
import Foundation
import TJSON

private let placement: (align: Int, shift: Int)? = {
    let text = ProcessInfo.processInfo.environment["TJSON_BENCH_PLACE"] ?? "4096"
    if text == "malloc" { return nil }
    let parts = text.split(separator: "+")
    guard let first = parts.first, let align = Int(first), align >= 16, align & (align - 1) == 0 else {
        fatalError("TJSON_BENCH_PLACE must be malloc or <power of two>[+<shift>], such as 4096+16")
    }
    return (align, parts.count > 1 ? Int(parts[1]) ?? 0 : 0)
}()

private let placedMalloc: JSONAllocator.Malloc = { _, size in
    let (align, shift) = placement.unsafelyUnwrapped
    let word = MemoryLayout<UnsafeMutableRawPointer>.size
    guard let raw = malloc(size + align + shift + word) else { return nil }
    let mask = UInt(align) - 1
    let base = (UInt(bitPattern: raw) + UInt(word) + mask) & ~mask
    guard let placed = UnsafeMutableRawPointer(bitPattern: base + UInt(shift)) else { return nil }
    placed.storeBytes(of: raw, toByteOffset: -word, as: UnsafeMutableRawPointer.self)
    return placed
}

private let placedFree: JSONAllocator.Free = { _, pointer in
    guard let pointer else { return }
    free(pointer.load(fromByteOffset: -MemoryLayout<UnsafeMutableRawPointer>.size, as: UnsafeMutableRawPointer.self))
}

private let placedRealloc: JSONAllocator.Realloc = { context, pointer, oldSize, size in
    guard let pointer else { return placedMalloc(context, size) }
    if size <= oldSize { return pointer }
    guard let moved = placedMalloc(context, size) else { return nil }
    moved.copyMemory(from: pointer, byteCount: oldSize)
    placedFree(context, pointer)
    return moved
}

private let placedYYJSON: UnsafeMutablePointer<yyjson_alc> = {
    let alc = UnsafeMutablePointer<yyjson_alc>.allocate(capacity: 1)
    alc.initialize(to: yyjson_alc(malloc: placedMalloc, realloc: placedRealloc, free: placedFree, ctx: nil))
    return alc
}()

var setupAllocatorC: UnsafePointer<yyjson_alc>? {
    placement == nil ? nil : UnsafePointer(placedYYJSON)
}

var setupAllocator: JSONAllocator? {
    placement == nil ? nil : JSONAllocator(malloc: placedMalloc, realloc: placedRealloc, free: placedFree, context: nil)
}

func printPlacement(_ label: String, _ values: UnsafeRawPointer?) {
    guard ProcessInfo.processInfo.environment["TJSON_BENCH_ADDR"] != nil, let values else { return }
    let address = UInt(bitPattern: values)
    print("    addr \(label): values \(String(address, radix: 16)), \(address % 64) into a cache line, \(address % 4096) into a page")
}
