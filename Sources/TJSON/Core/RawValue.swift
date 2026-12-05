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

@usableFromInline
struct RawValue {
    @usableFromInline var tag: UInt64
    @usableFromInline var uni: UInt64
}

@usableFromInline
struct RawMutableValue {
    @usableFromInline var tag: UInt64
    @usableFromInline var uni: UInt64
    @usableFromInline var next: UnsafeMutablePointer<RawMutableValue>?
}

@usableFromInline typealias ValPtr = UnsafeMutablePointer<RawValue>
@usableFromInline typealias MutValPtr = UnsafeMutablePointer<RawMutableValue>

@usableFromInline
struct RawDocument {
    @usableFromInline var root: ValPtr?
    @usableFromInline var alc: JSONAllocator
    @usableFromInline var datRead: Int
    @usableFromInline var valRead: Int
    @usableFromInline var strPool: UnsafeMutablePointer<UInt8>?
}

@usableFromInline typealias DocPtr = UnsafeMutablePointer<RawDocument>

let typeNone: UInt8 = 0
let typeRaw: UInt8 = 1
let typeNull: UInt8 = 2
let typeBool: UInt8 = 3
let typeNum: UInt8 = 4
let typeStr: UInt8 = 5
let typeArr: UInt8 = 6
let typeObj: UInt8 = 7

let subtypeNone: UInt8 = 0 << 3
let subtypeFalse: UInt8 = 0 << 3
let subtypeTrue: UInt8 = 1 << 3
let subtypeUInt: UInt8 = 0 << 3
let subtypeSInt: UInt8 = 1 << 3
let subtypeReal: UInt8 = 2 << 3
let subtypeNoEsc: UInt8 = 1 << 3

let typeMask: UInt8 = 0x07
let typeBit: UInt8 = 3
let subtypeMask: UInt8 = 0x18
let subtypeBit: UInt8 = 2
let reservedMask: UInt8 = 0xE0
let tagMask: UInt8 = 0xFF
let tagBit: UInt64 = 8

let valSize = MemoryLayout<RawValue>.stride
let mutValSize = MemoryLayout<RawMutableValue>.stride
let docHeaderLen = (MemoryLayout<RawDocument>.stride + MemoryLayout<RawValue>.stride - 1) / MemoryLayout<RawValue>.stride

extension UnsafeMutablePointer where Pointee == RawValue {
    @inlinable @inline(__always)
    var tag: UInt64 {
        get { pointee.tag }
        nonmutating set { pointee.tag = newValue }
    }

    @inlinable @inline(__always)
    var u64: UInt64 {
        get { pointee.uni }
        nonmutating set { pointee.uni = newValue }
    }

    @inlinable @inline(__always)
    var i64: Int64 {
        get { Int64(bitPattern: pointee.uni) }
        nonmutating set { pointee.uni = UInt64(bitPattern: newValue) }
    }

    @inlinable @inline(__always)
    var f64: Double {
        get { Double(bitPattern: pointee.uni) }
        nonmutating set { pointee.uni = newValue.bitPattern }
    }

    @inlinable @inline(__always)
    var ofs: Int {
        get { Int(truncatingIfNeeded: pointee.uni) }
        nonmutating set { pointee.uni = UInt64(truncatingIfNeeded: newValue) }
    }

    @inlinable @inline(__always)
    var str: UnsafePointer<UInt8>? {
        get { UnsafePointer<UInt8>(bitPattern: UInt(truncatingIfNeeded: pointee.uni)) }
        nonmutating set { pointee.uni = UInt64(truncatingIfNeeded: UInt(bitPattern: newValue)) }
    }

    @inlinable @inline(__always)
    var typeBits: UInt8 {
        UInt8(truncatingIfNeeded: pointee.tag) & 0x07
    }

    @inlinable @inline(__always)
    var subtypeBits: UInt8 {
        UInt8(truncatingIfNeeded: pointee.tag) & 0x18
    }

    @inlinable @inline(__always)
    var tagBits: UInt8 {
        UInt8(truncatingIfNeeded: pointee.tag)
    }

    @inlinable @inline(__always)
    var len: Int {
        Int(truncatingIfNeeded: pointee.tag >> 8)
    }

    @inlinable @inline(__always)
    var isContainer: Bool {
        UInt8(truncatingIfNeeded: pointee.tag) & 0x06 == 0x06
    }

    @inlinable @inline(__always)
    var first: ValPtr {
        self + 1
    }

    @inlinable @inline(__always)
    var isFlatArray: Bool {
        let len = Int(truncatingIfNeeded: pointee.tag >> 8)
        return len &* MemoryLayout<RawValue>.stride &+ MemoryLayout<RawValue>.stride == Int(truncatingIfNeeded: pointee.uni)
    }

    @inlinable @inline(__always)
    func equalsBytes(_ bytes: UnsafePointer<UInt8>?, _ count: Int) -> Bool {
        guard Int(truncatingIfNeeded: pointee.tag >> 8) == count else { return false }
        guard count != 0, let bytes, let str = UnsafePointer<UInt8>(bitPattern: UInt(truncatingIfNeeded: pointee.uni)) else {
            return count == 0
        }
        return bytesEqual(UnsafeRawPointer(str), UnsafeRawPointer(bytes), count)
    }

    @inlinable @inline(__always)
    var nextSibling: ValPtr {
        let ofs = isContainer ? Int(truncatingIfNeeded: pointee.uni) : MemoryLayout<RawValue>.stride
        return UnsafeMutableRawPointer(self).advanced(by: ofs).assumingMemoryBound(to: RawValue.self)
    }

    @inlinable @inline(__always)
    func setTag(_ type: UInt8, _ subtype: UInt8, _ len: Int) {
        pointee.tag = (UInt64(truncatingIfNeeded: len) << 8) | UInt64(type | subtype)
    }
}

extension UnsafeMutablePointer where Pointee == RawMutableValue {
    @inlinable @inline(__always)
    var asVal: ValPtr {
        UnsafeMutableRawPointer(self).assumingMemoryBound(to: RawValue.self)
    }

    @inlinable @inline(__always)
    var tag: UInt64 {
        get { pointee.tag }
        nonmutating set { pointee.tag = newValue }
    }

    @inlinable @inline(__always)
    var u64: UInt64 {
        get { pointee.uni }
        nonmutating set { pointee.uni = newValue }
    }

    @inlinable @inline(__always)
    var i64: Int64 {
        get { Int64(bitPattern: pointee.uni) }
        nonmutating set { pointee.uni = UInt64(bitPattern: newValue) }
    }

    @inlinable @inline(__always)
    var f64: Double {
        get { Double(bitPattern: pointee.uni) }
        nonmutating set { pointee.uni = newValue.bitPattern }
    }

    @inlinable @inline(__always)
    var str: UnsafePointer<UInt8>? {
        get { UnsafePointer<UInt8>(bitPattern: UInt(truncatingIfNeeded: pointee.uni)) }
        nonmutating set { pointee.uni = UInt64(truncatingIfNeeded: UInt(bitPattern: newValue)) }
    }

    @inlinable @inline(__always)
    var child: MutValPtr? {
        get { MutValPtr(bitPattern: UInt(truncatingIfNeeded: pointee.uni)) }
        nonmutating set { pointee.uni = UInt64(truncatingIfNeeded: UInt(bitPattern: newValue)) }
    }

    @inlinable @inline(__always)
    var next: MutValPtr {
        get {
            // The link is read as a non-optional pointer so that the optimizer can treat it as
            // non-null once it has been dereferenced, as a C compiler does. Read as an optional and
            // unwrapped, it keeps a nil check in every caller that hands it back as an optional.
            UnsafeRawPointer(self).load(fromByteOffset: 2 &* MemoryLayout<UInt64>.size, as: MutValPtr.self)
        }
        nonmutating set { pointee.next = newValue }
    }

    @inlinable @inline(__always)
    var typeBits: UInt8 {
        UInt8(truncatingIfNeeded: pointee.tag) & 0x07
    }

    @inlinable @inline(__always)
    var subtypeBits: UInt8 {
        UInt8(truncatingIfNeeded: pointee.tag) & 0x18
    }

    @inlinable @inline(__always)
    var tagBits: UInt8 {
        UInt8(truncatingIfNeeded: pointee.tag)
    }

    @inlinable @inline(__always)
    var len: Int {
        Int(truncatingIfNeeded: pointee.tag >> 8)
    }

    @inlinable @inline(__always)
    var isContainer: Bool {
        UInt8(truncatingIfNeeded: pointee.tag) & 0x06 == 0x06
    }

    @inlinable @inline(__always)
    func setTag(_ type: UInt8, _ subtype: UInt8, _ len: Int) {
        pointee.tag = (UInt64(truncatingIfNeeded: len) << 8) | UInt64(type | subtype)
    }

    @inlinable @inline(__always)
    func setLen(_ len: Int) {
        pointee.tag = (pointee.tag & 0xFF) | (UInt64(truncatingIfNeeded: len) << 8)
    }
}
