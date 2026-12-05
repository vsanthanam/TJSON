@usableFromInline
struct RawStrChunk {
    @usableFromInline var next: UnsafeMutablePointer<RawStrChunk>?
    @usableFromInline var chunkSize: Int
}

@usableFromInline
struct RawStrPool {
    @usableFromInline var cur: UnsafeMutablePointer<UInt8>?
    @usableFromInline var end: UnsafeMutablePointer<UInt8>?
    @usableFromInline var chunkSize: Int
    @usableFromInline var chunkSizeMax: Int
    @usableFromInline var chunks: UnsafeMutablePointer<RawStrChunk>?
}

@usableFromInline
struct RawValChunk {
    @usableFromInline var next: UnsafeMutablePointer<RawValChunk>?
    @usableFromInline var chunkSize: Int
}

@usableFromInline
struct RawValPool {
    @usableFromInline var cur: MutValPtr?
    @usableFromInline var end: MutValPtr?
    @usableFromInline var chunkSize: Int
    @usableFromInline var chunkSizeMax: Int
    @usableFromInline var chunks: UnsafeMutablePointer<RawValChunk>?
}

@usableFromInline
struct RawMutableDocument {
    @usableFromInline var root: MutValPtr?
    @usableFromInline var alc: JSONAllocator
    @usableFromInline var strPool: RawStrPool
    @usableFromInline var valPool: RawValPool
}

@usableFromInline typealias MutDocPtr = UnsafeMutablePointer<RawMutableDocument>
