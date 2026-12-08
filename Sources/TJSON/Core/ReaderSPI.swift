#if DifferentialTesting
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

@_spi(Testing)
public nonisolated(unsafe) var spiReadsWithLongStringReaders = false

@_spi(Testing)
public nonisolated(unsafe) var spiWritesWithLongStringWriters = false

@_spi(Testing)
public struct SPIReadError {
    var raw = RawReadError()

    public init() {}

    public var code: UInt32 {
        raw.code
    }

    public var position: Int {
        raw.pos
    }

    public var message: String {
        raw.msg.text
    }
}

@_spi(Testing)
public struct SPINumber {
    public var consumed: Int?
    public var tag: UInt64
    public var bits: UInt64
}

@_spi(Testing)
public func spiIncrNew(_ buf: UnsafeMutableRawPointer?, _ len: Int, _ flags: UInt32, _ alc: JSONAllocator? = nil) -> OpaquePointer? {
    OpaquePointer(incrNew(buf, len, flags, alc ?? .default))
}

@_spi(Testing)
public func spiIncrRead(_ state: OpaquePointer?, _ len: Int, _ err: inout SPIReadError) -> UnsafeJSONDocument? {
    guard let doc = incrReadDocument(UnsafeMutablePointer<RawIncrState>(state), len, &err.raw) else { return nil }
    return UnsafeJSONDocument(doc)
}

@_spi(Testing)
public func spiIncrFree(_ state: OpaquePointer?) {
    incrFree(UnsafeMutablePointer<RawIncrState>(state))
}

@_spi(Testing)
public func spiReadFile(_ path: UnsafePointer<CChar>?, _ flags: UInt32, _ err: inout SPIReadError, _ alc: JSONAllocator? = nil) -> UnsafeJSONDocument? {
    guard let doc = readFile(path, flags, alc ?? .default, &err.raw) else { return nil }
    return UnsafeJSONDocument(doc)
}

@_spi(Testing)
public func spiReadFP(_ fp: JSONFileStream?, _ flags: UInt32, _ err: inout SPIReadError, _ alc: JSONAllocator? = nil) -> UnsafeJSONDocument? {
    guard let doc = readFP(fp, flags, alc ?? .default, &err.raw) else { return nil }
    return UnsafeJSONDocument(doc)
}

@_spi(Testing)
public func spiLocatePos(_ str: UnsafePointer<UInt8>?, _ len: Int, _ pos: Int, _ line: inout Int, _ col: inout Int, _ chr: inout Int) -> Bool {
    locatePos(str, len, pos, &line, &col, &chr)
}

@_spi(Testing)
public func spiReadNumber(_ dat: UnsafePointer<UInt8>?, _ flags: UInt32, mutable: Bool, nullValue: Bool, _ err: inout SPIReadError) -> SPINumber {
    var val = RawMutableValue(tag: 0, uni: 0, next: nil)
    let end = withUnsafeMutablePointer(to: &val) { ptr -> UnsafePointer<UInt8>? in
        if mutable {
            return readNumber(dat, nullValue ? nil : MutValPtr?.some(ptr), flags, &err.raw)
        }
        return readNumber(dat, nullValue ? nil : ValPtr?.some(ptr.asVal), flags, &err.raw)
    }
    var consumed: Int?
    if let end, let dat { consumed = end - dat }
    return SPINumber(consumed: consumed, tag: val.tag, bits: val.uni)
}

@_spi(Testing)
public func spiReadMaxMemoryUsage(_ len: Int, _ flags: UInt32) -> Int {
    readMaxMemoryUsage(len, flags)
}

@_spi(Testing)
public func spiValEquals(_ lhs: UnsafeJSONValue, _ rhs: UnsafeJSONValue) -> Bool {
    valEquals(lhs.ptr, rhs.ptr)
}
#endif
