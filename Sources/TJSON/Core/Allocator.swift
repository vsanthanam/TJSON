#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Android)
import Android
#elseif canImport(WASILibc)
import WASILibc
#elseif os(Windows)
import ucrt
#endif

/// A memory allocator used by JSON readers, writers and mutable documents.
///
/// An allocator is a set of C function pointers and an optional context pointer, mirroring
/// `malloc`, `realloc` and `free`. Typically the default allocator is all you need; use a custom
/// allocator to control where a document's memory comes from.
public struct JSONAllocator {

    /// Create an allocator from a set of allocation functions.
    /// - Parameters:
    ///   - malloc: Allocates `size` bytes. Returns `nil` on failure.
    ///   - realloc: Resizes the allocation at `pointer` from `oldSize` to `size` bytes. Returns `nil` on failure.
    ///   - free: Releases the allocation at `pointer`.
    ///   - context: A pointer passed as the first argument of every function.
    @inlinable
    public init(
        malloc: @escaping Malloc,
        realloc: @escaping Realloc,
        free: @escaping Free,
        context: UnsafeMutableRawPointer?
    ) {
        self.malloc = malloc
        self.realloc = realloc
        self.free = free
        self.context = context
    }

    /// A function that allocates `size` bytes.
    public typealias Malloc = @convention(c) (_ context: UnsafeMutableRawPointer?, _ size: Int) -> UnsafeMutableRawPointer?

    /// A function that resizes an allocation from `oldSize` to `size` bytes.
    public typealias Realloc = @convention(c) (_ context: UnsafeMutableRawPointer?, _ pointer: UnsafeMutableRawPointer?, _ oldSize: Int, _ size: Int) -> UnsafeMutableRawPointer?

    /// A function that releases an allocation.
    public typealias Free = @convention(c) (_ context: UnsafeMutableRawPointer?, _ pointer: UnsafeMutableRawPointer?) -> Void

    /// The allocation function.
    public var malloc: Malloc

    /// The reallocation function.
    public var realloc: Realloc

    /// The deallocation function.
    public var free: Free

    /// The context pointer passed to every function.
    public var context: UnsafeMutableRawPointer?

    /// The default allocator, backed by the C library's `malloc`, `realloc` and `free`.
    @inlinable
    public static var `default`: JSONAllocator {
        JSONAllocator(malloc: _defaultMalloc, realloc: _defaultRealloc, free: _defaultFree, context: nil)
    }

    /// Create a pool allocator that serves every allocation from a fixed, caller-owned buffer.
    ///
    /// The pool allocator avoids calls into the system allocator. It is designed to hold a single JSON
    /// document at a time, and it is not thread-safe. The buffer must outlive every allocation made
    /// from the allocator. Use
    /// ``UnsafeJSONDocument/maximumMemoryUsage(forInputLength:options:inPlace:)`` to size a buffer
    /// for reading.
    /// - Parameter buffer: The memory to allocate from. It must be at least eight machine words long.
    /// - Returns: The allocator, or `nil` if the buffer is too small.
    public static func pool(buffer: UnsafeMutableRawBufferPointer) -> JSONAllocator? {
        var alc = JSONAllocator.null
        guard poolAllocatorInit(&alc, buffer.baseAddress, buffer.count) else { return nil }
        return alc
    }

    /// Create a dynamic allocator.
    ///
    /// A dynamic allocator requests memory from the system on demand and keeps released blocks for
    /// reuse instead of returning them immediately. All of its memory is returned at once when the
    /// allocator is destroyed with ``destroyDynamic(_:)``. It is not thread-safe.
    /// - Returns: The allocator, or `nil` if memory allocation failed.
    public static func makeDynamic() -> JSONAllocator? {
        guard let alc = dynAllocatorNew() else { return nil }
        return alc.pointee
    }

    /// Destroy an allocator created by ``makeDynamic()``, releasing all of its memory.
    ///
    /// Every document and string allocated from the allocator becomes invalid.
    /// - Parameter allocator: The dynamic allocator to destroy.
    public static func destroyDynamic(_ allocator: JSONAllocator) {
        guard let ctx = allocator.context else { return }
        let alc = (ctx - MemoryLayout<JSONAllocator>.stride).assumingMemoryBound(to: JSONAllocator.self)
        dynAllocatorFree(alc)
    }

    static var null: JSONAllocator {
        JSONAllocator(malloc: nullMalloc, realloc: nullRealloc, free: nullFree, context: nil)
    }
}

@usableFromInline
let _defaultMalloc: JSONAllocator.Malloc = { _, size in
    malloc(size)
}

@usableFromInline
let _defaultRealloc: JSONAllocator.Realloc = { _, ptr, _, size in
    realloc(ptr, size)
}

@usableFromInline
let _defaultFree: JSONAllocator.Free = { _, ptr in
    free(ptr)
}

private let nullMalloc: JSONAllocator.Malloc = { _, _ in
    nil
}

private let nullRealloc: JSONAllocator.Realloc = { _, _, _, _ in
    nil
}

private let nullFree: JSONAllocator.Free = { _, _ in
}

private struct PoolChunk {
    var size: Int
    var next: UnsafeMutablePointer<PoolChunk>?
}

private struct PoolContext {
    var size: Int
    var freeList: UnsafeMutablePointer<PoolChunk>?
}

private let poolChunkSize = MemoryLayout<PoolChunk>.stride
private let poolContextSize = MemoryLayout<PoolContext>.stride

@inline(__always)
private func poolSizeAlign(_ size: Int) -> Int {
    sizeAlignUp(size, poolChunkSize) &+ poolChunkSize
}

@inline(__always)
private func chunkEnd(_ chunk: UnsafeMutablePointer<PoolChunk>) -> UnsafeMutableRawPointer {
    UnsafeMutableRawPointer(chunk) + chunk.pointee.size
}

private func poolMallocImpl(_ ctxPtr: UnsafeMutableRawPointer?, _ requested: Int) -> UnsafeMutableRawPointer? {
    let ctx = ctxPtr.unsafelyUnwrapped.assumingMemoryBound(to: PoolContext.self)
    var prev: UnsafeMutablePointer<PoolChunk>? = nil
    var cur = ctx.pointee.freeList

    if _slowPath(UInt(bitPattern: requested) >= UInt(bitPattern: ctx.pointee.size)) { return nil }
    let size = poolSizeAlign(requested)

    while let chunk = cur {
        if chunk.pointee.size < size {
            prev = chunk
            cur = chunk.pointee.next
            continue
        }
        let next: UnsafeMutablePointer<PoolChunk>?
        if chunk.pointee.size >= size &+ poolChunkSize &* 2 {
            let split = (UnsafeMutableRawPointer(chunk) + size).assumingMemoryBound(to: PoolChunk.self)
            split.pointee.size = chunk.pointee.size &- size
            split.pointee.next = chunk.pointee.next
            chunk.pointee.size = size
            next = split
        } else {
            next = chunk.pointee.next
        }
        if let prev {
            prev.pointee.next = next
        } else {
            ctx.pointee.freeList = next
        }
        return UnsafeMutableRawPointer(chunk + 1)
    }
    return nil
}

private func poolFreeImpl(_ ctxPtr: UnsafeMutableRawPointer?, _ ptr: UnsafeMutableRawPointer?) {
    let ctx = ctxPtr.unsafelyUnwrapped.assumingMemoryBound(to: PoolContext.self)
    let cur = ptr.unsafelyUnwrapped.assumingMemoryBound(to: PoolChunk.self) - 1
    var prev: UnsafeMutablePointer<PoolChunk>? = nil
    var next = ctx.pointee.freeList

    while let n = next, n < cur {
        prev = n
        next = n.pointee.next
    }
    if let prev {
        prev.pointee.next = cur
    } else {
        ctx.pointee.freeList = cur
    }
    cur.pointee.next = next

    if let next, chunkEnd(cur) == UnsafeMutableRawPointer(next) {
        cur.pointee.size &+= next.pointee.size
        cur.pointee.next = next.pointee.next
    }
    if let prev, chunkEnd(prev) == UnsafeMutableRawPointer(cur) {
        prev.pointee.size &+= cur.pointee.size
        prev.pointee.next = cur.pointee.next
    }
}

private func poolReallocImpl(
    _ ctxPtr: UnsafeMutableRawPointer?,
    _ ptr: UnsafeMutableRawPointer?,
    _ oldSize: Int,
    _ requested: Int
) -> UnsafeMutableRawPointer? {
    let ctx = ctxPtr.unsafelyUnwrapped.assumingMemoryBound(to: PoolContext.self)
    let cur = ptr.unsafelyUnwrapped.assumingMemoryBound(to: PoolChunk.self) - 1

    if _slowPath(UInt(bitPattern: requested) >= UInt(bitPattern: ctx.pointee.size)) { return nil }
    let size = poolSizeAlign(requested)
    if _slowPath(cur.pointee.size >= size) { return ptr }

    var prev: UnsafeMutablePointer<PoolChunk>? = nil
    var next = ctx.pointee.freeList
    while let n = next, n < cur {
        prev = n
        next = n.pointee.next
    }

    if let next, chunkEnd(cur) == UnsafeMutableRawPointer(next), cur.pointee.size &+ next.pointee.size >= size {
        let freeSize = cur.pointee.size &+ next.pointee.size &- size
        if freeSize > poolChunkSize &* 2 {
            let tmp = (UnsafeMutableRawPointer(cur) + size).assumingMemoryBound(to: PoolChunk.self)
            let after = next.pointee.next
            if let prev {
                prev.pointee.next = tmp
            } else {
                ctx.pointee.freeList = tmp
            }
            tmp.pointee.next = after
            tmp.pointee.size = freeSize
            cur.pointee.size = size
        } else {
            if let prev {
                prev.pointee.next = next.pointee.next
            } else {
                ctx.pointee.freeList = next.pointee.next
            }
            cur.pointee.size &+= next.pointee.size
        }
        return ptr
    } else {
        let newPtr = poolMallocImpl(ctxPtr, size &- poolChunkSize)
        if let newPtr {
            memcpy(newPtr, ptr.unsafelyUnwrapped, cur.pointee.size &- poolChunkSize)
            poolFreeImpl(ctxPtr, ptr)
        }
        return newPtr
    }
}

private let poolMalloc: JSONAllocator.Malloc = { ctx, size in
    poolMallocImpl(ctx, size)
}

private let poolRealloc: JSONAllocator.Realloc = { ctx, ptr, oldSize, size in
    poolReallocImpl(ctx, ptr, oldSize, size)
}

private let poolFree: JSONAllocator.Free = { ctx, ptr in
    poolFreeImpl(ctx, ptr)
}

func poolAllocatorInit(_ alc: inout JSONAllocator, _ buf: UnsafeMutableRawPointer?, _ bufSize: Int) -> Bool {
    alc = .null
    var size = bufSize
    if size < poolContextSize &* 4 { return false }
    guard let buf else { return false }
    let aligned = UInt(bitPattern: sizeAlignUp(Int(bitPattern: UInt(bitPattern: buf)), poolContextSize))
    guard let ctxRaw = UnsafeMutableRawPointer(bitPattern: aligned) else { return false }
    let ctx = ctxRaw.assumingMemoryBound(to: PoolContext.self)
    size &-= ctxRaw - buf
    size = sizeAlignDown(size, poolContextSize)

    let chunk = UnsafeMutableRawPointer(ctx + 1).assumingMemoryBound(to: PoolChunk.self)
    chunk.pointee.size = size &- poolContextSize
    chunk.pointee.next = nil
    ctx.pointee.size = size
    ctx.pointee.freeList = chunk

    alc.malloc = poolMalloc
    alc.realloc = poolRealloc
    alc.free = poolFree
    alc.context = ctxRaw
    return true
}

private struct DynChunk {
    var size: Int
    var next: UnsafeMutablePointer<DynChunk>?
}

private struct DynContext {
    var freeList: DynChunk
    var usedList: DynChunk
}

private let dynMinSize = 0x1000

@inline(__always)
private func dynSizeAlign(_ size: inout Int) -> Bool {
    let alcSize = sizeAlignUp(size &+ MemoryLayout<DynChunk>.stride, dynMinSize)
    if _slowPath(UInt(bitPattern: alcSize) < UInt(bitPattern: size)) { return false }
    size = alcSize
    return true
}

@inline(__always)
private func dynChunkListRemove(_ list: UnsafeMutablePointer<DynChunk>, _ chunk: UnsafeMutablePointer<DynChunk>) {
    var prev = list
    var cur = prev.pointee.next
    while let c = cur {
        if c == chunk {
            prev.pointee.next = c.pointee.next
            c.pointee.next = nil
            return
        }
        prev = c
        cur = c.pointee.next
    }
}

@inline(__always)
private func dynChunkListAdd(_ list: UnsafeMutablePointer<DynChunk>, _ chunk: UnsafeMutablePointer<DynChunk>) {
    chunk.pointee.next = list.pointee.next
    list.pointee.next = chunk
}

@inline(__always)
private func dynLists(_ ctxPtr: UnsafeMutableRawPointer?) -> (free: UnsafeMutablePointer<DynChunk>, used: UnsafeMutablePointer<DynChunk>) {
    let base = ctxPtr.unsafelyUnwrapped.assumingMemoryBound(to: DynChunk.self)
    return (base, base + 1)
}

private func dynMallocImpl(_ ctxPtr: UnsafeMutableRawPointer?, _ requested: Int) -> UnsafeMutableRawPointer? {
    let lists = dynLists(ctxPtr)
    var size = requested
    if _slowPath(!dynSizeAlign(&size)) { return nil }

    if lists.free.pointee.next == nil {
        guard let raw = malloc(size) else { return nil }
        let chunk = raw.assumingMemoryBound(to: DynChunk.self)
        chunk.pointee.size = size
        chunk.pointee.next = nil
        dynChunkListAdd(lists.used, chunk)
        return UnsafeMutableRawPointer(chunk + 1)
    }

    var prev = lists.free
    while true {
        let chunk = prev.pointee.next.unsafelyUnwrapped
        if chunk.pointee.size >= size {
            prev.pointee.next = chunk.pointee.next
            dynChunkListAdd(lists.used, chunk)
            return UnsafeMutableRawPointer(chunk + 1)
        }
        if chunk.pointee.next == nil {
            guard let raw = realloc(chunk, size) else { return nil }
            let grown = raw.assumingMemoryBound(to: DynChunk.self)
            prev.pointee.next = nil
            grown.pointee.size = size
            dynChunkListAdd(lists.used, grown)
            return UnsafeMutableRawPointer(grown + 1)
        }
        prev = chunk
    }
}

private func dynReallocImpl(
    _ ctxPtr: UnsafeMutableRawPointer?,
    _ ptr: UnsafeMutableRawPointer?,
    _ oldSize: Int,
    _ requested: Int
) -> UnsafeMutableRawPointer? {
    let lists = dynLists(ctxPtr)
    var chunk = ptr.unsafelyUnwrapped.assumingMemoryBound(to: DynChunk.self) - 1
    var size = requested
    if _slowPath(!dynSizeAlign(&size)) { return nil }
    if chunk.pointee.size >= size { return ptr }

    dynChunkListRemove(lists.used, chunk)
    let newChunk = realloc(chunk, size)?.assumingMemoryBound(to: DynChunk.self)
    if let newChunk {
        newChunk.pointee.size = size
        chunk = newChunk
    }
    dynChunkListAdd(lists.used, chunk)
    if let newChunk {
        return UnsafeMutableRawPointer(newChunk + 1)
    }
    return nil
}

private func dynFreeImpl(_ ctxPtr: UnsafeMutableRawPointer?, _ ptr: UnsafeMutableRawPointer?) {
    let lists = dynLists(ctxPtr)
    let chunk = ptr.unsafelyUnwrapped.assumingMemoryBound(to: DynChunk.self) - 1

    dynChunkListRemove(lists.used, chunk)
    var prev: UnsafeMutablePointer<DynChunk>? = lists.free
    while let p = prev {
        if p.pointee.next == nil || p.pointee.next.unsafelyUnwrapped.pointee.size >= chunk.pointee.size {
            chunk.pointee.next = p.pointee.next
            p.pointee.next = chunk
            break
        }
        prev = p.pointee.next
    }
}

private let dynMalloc: JSONAllocator.Malloc = { ctx, size in
    dynMallocImpl(ctx, size)
}

private let dynRealloc: JSONAllocator.Realloc = { ctx, ptr, oldSize, size in
    dynReallocImpl(ctx, ptr, oldSize, size)
}

private let dynFree: JSONAllocator.Free = { ctx, ptr in
    dynFreeImpl(ctx, ptr)
}

func dynAllocatorNew() -> UnsafeMutablePointer<JSONAllocator>? {
    let hdrLen = MemoryLayout<JSONAllocator>.stride + MemoryLayout<DynContext>.stride
    guard let raw = malloc(hdrLen) else { return nil }
    let alc = raw.assumingMemoryBound(to: JSONAllocator.self)
    let ctxRaw = UnsafeMutableRawPointer(alc + 1)
    alc.initialize(to: JSONAllocator(malloc: dynMalloc, realloc: dynRealloc, free: dynFree, context: ctxRaw))
    memset(ctxRaw, 0, MemoryLayout<DynContext>.stride)
    return alc
}

func dynAllocatorFree(_ alc: UnsafeMutablePointer<JSONAllocator>) {
    let lists = dynLists(UnsafeMutableRawPointer(alc + 1))
    var chunk = lists.free.pointee.next
    while let c = chunk {
        chunk = c.pointee.next
        free(c)
    }
    chunk = lists.used.pointee.next
    while let c = chunk {
        chunk = c.pointee.next
        free(c)
    }
    free(alc)
}
