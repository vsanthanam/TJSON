#if DifferentialTesting
@_spi(Testing)
public struct SPIPtrErr {
    public var code: UInt32
    public var msg: String
    public var pos: Int

    public init(code: UInt32, msg: String, pos: Int) {
        self.code = code
        self.msg = msg
        self.pos = pos
    }
}

@_spi(Testing)
public struct SPIPatchErr {
    public var code: UInt32
    public var idx: Int
    public var msg: String
    public var ptr: SPIPtrErr

    public init(code: UInt32, idx: Int, msg: String, ptr: SPIPtrErr) {
        self.code = code
        self.idx = idx
        self.msg = msg
        self.ptr = ptr
    }
}

@inlinable @inline(__always)
func spiDoc(_ pointer: UnsafeMutableRawPointer?) -> MutDocPtr? {
    pointer?.assumingMemoryBound(to: RawMutableDocument.self)
}

@inlinable @inline(__always)
func spiVal(_ pointer: UnsafeMutableRawPointer?) -> MutValPtr? {
    pointer?.assumingMemoryBound(to: RawMutableValue.self)
}

@inlinable @inline(__always)
func spiImmutableDoc(_ pointer: UnsafeMutableRawPointer?) -> DocPtr? {
    pointer?.assumingMemoryBound(to: RawDocument.self)
}

@inlinable @inline(__always)
func spiImmutableVal(_ pointer: UnsafeMutableRawPointer?) -> ValPtr? {
    pointer?.assumingMemoryBound(to: RawValue.self)
}

func spiSentinelPtrErr() -> RawPtrErr {
    RawPtrErr(code: .max, msg: .none, pos: .min)
}

func spiStore(_ err: UnsafeMutablePointer<SPIPtrErr>, _ raw: RawPtrErr) {
    if raw.code == .max && raw.msg == .none && raw.pos == .min { return }
    err.pointee = SPIPtrErr(code: raw.code, msg: raw.msg.text, pos: raw.pos)
}

func spiSentinelPatchErr() -> RawPatchErr {
    RawPatchErr(code: .max, idx: .min, msg: .none, ptr: spiSentinelPtrErr())
}

func spiStore(_ err: UnsafeMutablePointer<SPIPatchErr>, _ raw: RawPatchErr) {
    if raw.code == .max && raw.msg == .none && raw.idx == .min { return }
    err.pointee = SPIPatchErr(
        code: raw.code,
        idx: raw.idx,
        msg: raw.msg.text,
        ptr: SPIPtrErr(code: raw.ptr.code, msg: raw.ptr.msg.text, pos: raw.ptr.pos)
    )
}

@_spi(Testing)
extension UnsafeJSONDocument {
    public var spiPointer: UnsafeMutableRawPointer {
        UnsafeMutableRawPointer(ptr)
    }
}

@_spi(Testing)
extension UnsafeJSONValue {
    public var spiPointer: UnsafeMutableRawPointer {
        UnsafeMutableRawPointer(ptr)
    }
}

@_spi(Testing)
extension UnsafeMutableJSONDocument {
    public var spiPointer: UnsafeMutableRawPointer {
        UnsafeMutableRawPointer(ptr)
    }
}

@_spi(Testing)
extension UnsafeMutableJSONValue {
    public var spiPointer: UnsafeMutableRawPointer {
        UnsafeMutableRawPointer(ptr)
    }
}

@_spi(Testing)
public func spiFreeDocument(_ doc: UnsafeMutableRawPointer?) {
    guard let doc = spiImmutableDoc(doc) else { return }
    freeDocument(doc)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiIsStrNoEsc(_ str: UnsafePointer<UInt8>, _ len: Int) -> Bool {
    isStrNoEsc(str, len)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutStrAlc(_ doc: UnsafeMutableRawPointer?, _ len: Int) -> UnsafeMutablePointer<UInt8>? {
    mutStrAlc(spiDoc(doc).unsafelyUnwrapped, len)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiUnsafeMutStrncpy(
    _ doc: UnsafeMutableRawPointer?,
    _ str: UnsafePointer<UInt8>?,
    _ len: Int
) -> UnsafeMutablePointer<UInt8>? {
    unsafeMutStrncpy(spiDoc(doc).unsafelyUnwrapped, str, len)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutVal(_ doc: UnsafeMutableRawPointer?, _ count: Int) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutVal(spiDoc(doc).unsafelyUnwrapped, count))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutDocGetRoot(_ doc: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutDocGetRoot(spiDoc(doc)))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutDocSetRoot(_ doc: UnsafeMutableRawPointer?, _ root: UnsafeMutableRawPointer?) {
    mutDocSetRoot(spiDoc(doc), spiVal(root))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutEquals(_ lhs: UnsafeMutableRawPointer?, _ rhs: UnsafeMutableRawPointer?) -> Bool {
    mutEquals(spiVal(lhs), spiVal(rhs))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutSetRaw(
    _ val: UnsafeMutableRawPointer?,
    _ raw: UnsafePointer<UInt8>?,
    _ len: Int
) -> Bool {
    mutSetRaw(spiVal(val), raw, len)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutSetNull(_ val: UnsafeMutableRawPointer?) -> Bool {
    mutSetNull(spiVal(val))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutSetBool(_ val: UnsafeMutableRawPointer?, _ num: Bool) -> Bool {
    mutSetBool(spiVal(val), num)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutSetUInt(_ val: UnsafeMutableRawPointer?, _ num: UInt64) -> Bool {
    mutSetUInt(spiVal(val), num)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutSetSInt(_ val: UnsafeMutableRawPointer?, _ num: Int64) -> Bool {
    mutSetSInt(spiVal(val), num)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutSetInt(_ val: UnsafeMutableRawPointer?, _ num: Int64) -> Bool {
    mutSetInt(spiVal(val), num)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutSetFloat(_ val: UnsafeMutableRawPointer?, _ num: Float) -> Bool {
    mutSetFloat(spiVal(val), num)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutSetDouble(_ val: UnsafeMutableRawPointer?, _ num: Double) -> Bool {
    mutSetDouble(spiVal(val), num)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutSetReal(_ val: UnsafeMutableRawPointer?, _ num: Double) -> Bool {
    mutSetReal(spiVal(val), num)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutSetFpToFixed(_ val: UnsafeMutableRawPointer?, _ prec: Int32) -> Bool {
    mutSetFpToFixed(spiVal(val), prec)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutSetFpToFloat(_ val: UnsafeMutableRawPointer?, _ flt: Bool) -> Bool {
    mutSetFpToFloat(spiVal(val), flt)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutSetStr(_ val: UnsafeMutableRawPointer?, _ str: UnsafePointer<UInt8>?) -> Bool {
    mutSetStr(spiVal(val), str)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutSetStrn(
    _ val: UnsafeMutableRawPointer?,
    _ str: UnsafePointer<UInt8>?,
    _ len: Int
) -> Bool {
    mutSetStrn(spiVal(val), str, len)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutSetStrncpy(
    _ val: UnsafeMutableRawPointer?,
    _ str: UnsafePointer<UInt8>?,
    _ len: Int,
    _ doc: UnsafeMutableRawPointer?
) -> Bool {
    mutSetStrncpy(spiVal(val), str, len, spiDoc(doc))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutSetStrcpy(
    _ val: UnsafeMutableRawPointer?,
    _ str: UnsafePointer<UInt8>?,
    _ doc: UnsafeMutableRawPointer?
) -> Bool {
    mutSetStrcpy(spiVal(val), str, spiDoc(doc))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutSetStrNoEsc(_ val: UnsafeMutableRawPointer?, _ noesc: Bool) -> Bool {
    mutSetStrNoEsc(spiVal(val), noesc)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutSetArr(_ val: UnsafeMutableRawPointer?) -> Bool {
    mutSetArr(spiVal(val))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutSetObj(_ val: UnsafeMutableRawPointer?) -> Bool {
    mutSetObj(spiVal(val))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutRaw(_ doc: UnsafeMutableRawPointer?, _ str: UnsafePointer<UInt8>?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutRaw(spiDoc(doc), str))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutRawn(
    _ doc: UnsafeMutableRawPointer?,
    _ str: UnsafePointer<UInt8>?,
    _ len: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutRawn(spiDoc(doc), str, len))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutRawcpy(_ doc: UnsafeMutableRawPointer?, _ str: UnsafePointer<UInt8>?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutRawcpy(spiDoc(doc), str))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutRawncpy(
    _ doc: UnsafeMutableRawPointer?,
    _ str: UnsafePointer<UInt8>?,
    _ len: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutRawncpy(spiDoc(doc), str, len))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutNull(_ doc: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutNull(spiDoc(doc)))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutTrue(_ doc: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutTrue(spiDoc(doc)))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutFalse(_ doc: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutFalse(spiDoc(doc)))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutBool(_ doc: UnsafeMutableRawPointer?, _ value: Bool) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutBool(spiDoc(doc), value))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutUInt(_ doc: UnsafeMutableRawPointer?, _ num: UInt64) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutUInt(spiDoc(doc), num))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutSInt(_ doc: UnsafeMutableRawPointer?, _ num: Int64) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutSInt(spiDoc(doc), num))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutInt(_ doc: UnsafeMutableRawPointer?, _ num: Int64) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutInt(spiDoc(doc), num))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutFloat(_ doc: UnsafeMutableRawPointer?, _ num: Float) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutFloat(spiDoc(doc), num))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutDouble(_ doc: UnsafeMutableRawPointer?, _ num: Double) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutDouble(spiDoc(doc), num))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutReal(_ doc: UnsafeMutableRawPointer?, _ num: Double) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutReal(spiDoc(doc), num))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutStr(_ doc: UnsafeMutableRawPointer?, _ str: UnsafePointer<UInt8>?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutStr(spiDoc(doc), str))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutStrn(
    _ doc: UnsafeMutableRawPointer?,
    _ str: UnsafePointer<UInt8>?,
    _ len: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutStrn(spiDoc(doc), str, len))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutStrcpy(_ doc: UnsafeMutableRawPointer?, _ str: UnsafePointer<UInt8>?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutStrcpy(spiDoc(doc), str))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutStrncpy(
    _ doc: UnsafeMutableRawPointer?,
    _ str: UnsafePointer<UInt8>?,
    _ len: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutStrncpy(spiDoc(doc), str, len))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiStrPoolGrow(_ doc: UnsafeMutableRawPointer?, _ len: Int) -> Bool {
    strPoolGrow(spiDoc(doc).unsafelyUnwrapped, len)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiValPoolGrow(_ doc: UnsafeMutableRawPointer?, _ count: Int) -> Bool {
    let doc = spiDoc(doc).unsafelyUnwrapped
    return valPoolGrow(valPoolPtr(doc), alcPtr(doc), count)
}

@_spi(Testing)
public func spiMutDocSetStrPoolSize(_ doc: UnsafeMutableRawPointer?, _ len: Int) -> Bool {
    mutDocSetStrPoolSize(spiDoc(doc), len)
}

@_spi(Testing)
public func spiMutDocSetValPoolSize(_ doc: UnsafeMutableRawPointer?, _ count: Int) -> Bool {
    mutDocSetValPoolSize(spiDoc(doc), count)
}

@_spi(Testing)
public func spiMutDocFree(_ doc: UnsafeMutableRawPointer?) {
    mutDocFree(spiDoc(doc))
}

@_spi(Testing)
public func spiMutDocNew(_ alc: JSONAllocator?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutDocNew(alc))
}

@_spi(Testing)
public func spiDocMutCopy(_ doc: UnsafeMutableRawPointer?, _ alc: JSONAllocator?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(docMutCopy(spiImmutableDoc(doc), alc))
}

@_spi(Testing)
public func spiMutDocMutCopy(_ doc: UnsafeMutableRawPointer?, _ alc: JSONAllocator?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutDocMutCopy(spiDoc(doc), alc))
}

@_spi(Testing)
public func spiValMutCopy(_ mDoc: UnsafeMutableRawPointer?, _ iVals: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(valMutCopy(spiDoc(mDoc), spiImmutableVal(iVals)))
}

@_spi(Testing)
public func spiMutValMutCopy(_ doc: UnsafeMutableRawPointer?, _ val: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutValMutCopy(spiDoc(doc), spiVal(val)))
}

@_spi(Testing)
public func spiMutDocImutCopy(_ mdoc: UnsafeMutableRawPointer?, _ alc: JSONAllocator?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutDocImutCopy(spiDoc(mdoc), alc))
}

@_spi(Testing)
public func spiMutValImutCopy(_ mval: UnsafeMutableRawPointer?, _ alc: JSONAllocator?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutValImutCopy(spiVal(mval), alc))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiUnsafeMutEquals(_ lhs: UnsafeMutableRawPointer?, _ rhs: UnsafeMutableRawPointer?) -> Bool {
    unsafeMutEquals(spiVal(lhs).unsafelyUnwrapped, spiVal(rhs).unsafelyUnwrapped)
}

@_spi(Testing)
public func spiMutDocEstimatedValNum(_ doc: UnsafeMutableRawPointer?) -> Int {
    mutDocEstimatedValNum(spiDoc(doc).unsafelyUnwrapped)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrSize(_ arr: UnsafeMutableRawPointer?) -> Int {
    mutArrSize(spiVal(arr))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrGet(_ arr: UnsafeMutableRawPointer?, _ idx: Int) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrGet(spiVal(arr), idx))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrGetFirst(_ arr: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrGetFirst(spiVal(arr)))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrGetLast(_ arr: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrGetLast(spiVal(arr)))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrIterInit(_ arr: UnsafeMutableRawPointer?, _ iter: UnsafeMutableRawPointer?) -> Bool {
    mutArrIterInit(spiVal(arr), iter?.assumingMemoryBound(to: RawMutArrIter.self))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrIterHasNext(_ iter: UnsafeMutableRawPointer?) -> Bool {
    mutArrIterHasNext(iter?.assumingMemoryBound(to: RawMutArrIter.self))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrIterNext(_ iter: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrIterNext(iter?.assumingMemoryBound(to: RawMutArrIter.self)))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrIterRemove(_ iter: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrIterRemove(iter?.assumingMemoryBound(to: RawMutArrIter.self)))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArr(_ doc: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArr(spiDoc(doc)))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrWithBool(
    _ doc: UnsafeMutableRawPointer?,
    _ vals: UnsafePointer<Bool>?,
    _ count: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrWithBool(spiDoc(doc), vals, count))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrWithSInt8(
    _ doc: UnsafeMutableRawPointer?,
    _ vals: UnsafePointer<Int8>?,
    _ count: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrWithSInt(spiDoc(doc), vals, count))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrWithSInt16(
    _ doc: UnsafeMutableRawPointer?,
    _ vals: UnsafePointer<Int16>?,
    _ count: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrWithSInt(spiDoc(doc), vals, count))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrWithSInt32(
    _ doc: UnsafeMutableRawPointer?,
    _ vals: UnsafePointer<Int32>?,
    _ count: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrWithSInt(spiDoc(doc), vals, count))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrWithSInt64(
    _ doc: UnsafeMutableRawPointer?,
    _ vals: UnsafePointer<Int64>?,
    _ count: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrWithSInt(spiDoc(doc), vals, count))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrWithUInt8(
    _ doc: UnsafeMutableRawPointer?,
    _ vals: UnsafePointer<UInt8>?,
    _ count: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrWithUInt(spiDoc(doc), vals, count))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrWithUInt16(
    _ doc: UnsafeMutableRawPointer?,
    _ vals: UnsafePointer<UInt16>?,
    _ count: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrWithUInt(spiDoc(doc), vals, count))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrWithUInt32(
    _ doc: UnsafeMutableRawPointer?,
    _ vals: UnsafePointer<UInt32>?,
    _ count: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrWithUInt(spiDoc(doc), vals, count))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrWithUInt64(
    _ doc: UnsafeMutableRawPointer?,
    _ vals: UnsafePointer<UInt64>?,
    _ count: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrWithUInt(spiDoc(doc), vals, count))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrWithReal(
    _ doc: UnsafeMutableRawPointer?,
    _ vals: UnsafePointer<Double>?,
    _ count: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrWithReal(spiDoc(doc), vals, count))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrWithFloat(
    _ doc: UnsafeMutableRawPointer?,
    _ vals: UnsafePointer<Float>?,
    _ count: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrWithFloat(spiDoc(doc), vals, count))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrWithDouble(
    _ doc: UnsafeMutableRawPointer?,
    _ vals: UnsafePointer<Double>?,
    _ count: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrWithDouble(spiDoc(doc), vals, count))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrWithStr(
    _ doc: UnsafeMutableRawPointer?,
    _ vals: UnsafePointer<UnsafePointer<UInt8>?>?,
    _ count: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrWithStr(spiDoc(doc), vals, count))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrWithStrn(
    _ doc: UnsafeMutableRawPointer?,
    _ vals: UnsafePointer<UnsafePointer<UInt8>?>?,
    _ lens: UnsafePointer<Int>?,
    _ count: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrWithStrn(spiDoc(doc), vals, lens, count))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrWithStrcpy(
    _ doc: UnsafeMutableRawPointer?,
    _ vals: UnsafePointer<UnsafePointer<UInt8>?>?,
    _ count: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrWithStrcpy(spiDoc(doc), vals, count))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrWithStrncpy(
    _ doc: UnsafeMutableRawPointer?,
    _ vals: UnsafePointer<UnsafePointer<UInt8>?>?,
    _ lens: UnsafePointer<Int>?,
    _ count: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrWithStrncpy(spiDoc(doc), vals, lens, count))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrInsert(
    _ arr: UnsafeMutableRawPointer?,
    _ val: UnsafeMutableRawPointer?,
    _ idx: Int
) -> Bool {
    mutArrInsert(spiVal(arr), spiVal(val), idx)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrAppend(_ arr: UnsafeMutableRawPointer?, _ val: UnsafeMutableRawPointer?) -> Bool {
    mutArrAppend(spiVal(arr), spiVal(val))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrPrepend(_ arr: UnsafeMutableRawPointer?, _ val: UnsafeMutableRawPointer?) -> Bool {
    mutArrPrepend(spiVal(arr), spiVal(val))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrReplace(
    _ arr: UnsafeMutableRawPointer?,
    _ idx: Int,
    _ val: UnsafeMutableRawPointer?
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrReplace(spiVal(arr), idx, spiVal(val)))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrRemove(_ arr: UnsafeMutableRawPointer?, _ idx: Int) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrRemove(spiVal(arr), idx))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrRemoveFirst(_ arr: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrRemoveFirst(spiVal(arr)))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrRemoveLast(_ arr: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutArrRemoveLast(spiVal(arr)))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrRemoveRange(
    _ arr: UnsafeMutableRawPointer?,
    _ idx: Int,
    _ len: Int
) -> Bool {
    mutArrRemoveRange(spiVal(arr), idx, len)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrClear(_ arr: UnsafeMutableRawPointer?) -> Bool {
    mutArrClear(spiVal(arr))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutArrRotate(_ arr: UnsafeMutableRawPointer?, _ idx: Int) -> Bool {
    mutArrRotate(spiVal(arr), idx)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjSize(_ obj: UnsafeMutableRawPointer?) -> Int {
    mutObjSize(spiVal(obj))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjGet(_ obj: UnsafeMutableRawPointer?, _ key: UnsafePointer<UInt8>?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutObjGet(spiVal(obj), key))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjGetn(
    _ obj: UnsafeMutableRawPointer?,
    _ key: UnsafePointer<UInt8>?,
    _ keyLen: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutObjGetn(spiVal(obj), key, keyLen))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjIterInit(_ obj: UnsafeMutableRawPointer?, _ iter: UnsafeMutableRawPointer?) -> Bool {
    mutObjIterInit(spiVal(obj), iter?.assumingMemoryBound(to: RawMutObjIter.self))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjIterHasNext(_ iter: UnsafeMutableRawPointer?) -> Bool {
    mutObjIterHasNext(iter?.assumingMemoryBound(to: RawMutObjIter.self))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjIterNext(_ iter: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutObjIterNext(iter?.assumingMemoryBound(to: RawMutObjIter.self)))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjIterGetVal(_ key: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutObjIterGetVal(spiVal(key)))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjIterRemove(_ iter: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutObjIterRemove(iter?.assumingMemoryBound(to: RawMutObjIter.self)))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjIterGet(_ iter: UnsafeMutableRawPointer?, _ key: UnsafePointer<UInt8>?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutObjIterGet(iter?.assumingMemoryBound(to: RawMutObjIter.self), key))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjIterGetn(
    _ iter: UnsafeMutableRawPointer?,
    _ key: UnsafePointer<UInt8>?,
    _ keyLen: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutObjIterGetn(iter?.assumingMemoryBound(to: RawMutObjIter.self), key, keyLen))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObj(_ doc: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutObj(spiDoc(doc)))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjWithStr(
    _ doc: UnsafeMutableRawPointer?,
    _ keys: UnsafePointer<UnsafePointer<UInt8>?>?,
    _ vals: UnsafePointer<UnsafePointer<UInt8>?>?,
    _ count: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutObjWithStr(spiDoc(doc), keys, vals, count))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjWithKV(
    _ doc: UnsafeMutableRawPointer?,
    _ pairs: UnsafePointer<UnsafePointer<UInt8>?>?,
    _ count: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutObjWithKV(spiDoc(doc), pairs, count))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiUnsafeMutObjAdd(
    _ obj: UnsafeMutableRawPointer?,
    _ key: UnsafeMutableRawPointer?,
    _ val: UnsafeMutableRawPointer?,
    _ len: Int
) {
    unsafeMutObjAdd(spiVal(obj).unsafelyUnwrapped, spiVal(key).unsafelyUnwrapped, spiVal(val).unsafelyUnwrapped, len)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiUnsafeMutObjRemove(
    _ obj: UnsafeMutableRawPointer?,
    _ key: UnsafePointer<UInt8>?,
    _ keyLen: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(unsafeMutObjRemove(spiVal(obj).unsafelyUnwrapped, key, keyLen))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiUnsafeMutObjReplace(
    _ obj: UnsafeMutableRawPointer?,
    _ key: UnsafeMutableRawPointer?,
    _ val: UnsafeMutableRawPointer?
) -> Bool {
    unsafeMutObjReplace(spiVal(obj).unsafelyUnwrapped, spiVal(key).unsafelyUnwrapped, spiVal(val).unsafelyUnwrapped)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiUnsafeMutObjRotate(_ obj: UnsafeMutableRawPointer?, _ idx: Int) {
    unsafeMutObjRotate(spiVal(obj).unsafelyUnwrapped, idx)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjAdd(
    _ obj: UnsafeMutableRawPointer?,
    _ key: UnsafeMutableRawPointer?,
    _ val: UnsafeMutableRawPointer?
) -> Bool {
    mutObjAdd(spiVal(obj), spiVal(key), spiVal(val))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjPut(
    _ obj: UnsafeMutableRawPointer?,
    _ key: UnsafeMutableRawPointer?,
    _ val: UnsafeMutableRawPointer?
) -> Bool {
    mutObjPut(spiVal(obj), spiVal(key), spiVal(val))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjInsert(
    _ obj: UnsafeMutableRawPointer?,
    _ key: UnsafeMutableRawPointer?,
    _ val: UnsafeMutableRawPointer?,
    _ idx: Int
) -> Bool {
    mutObjInsert(spiVal(obj), spiVal(key), spiVal(val), idx)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjRemove(_ obj: UnsafeMutableRawPointer?, _ key: UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutObjRemove(spiVal(obj), spiVal(key)))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjRemoveKey(_ obj: UnsafeMutableRawPointer?, _ key: UnsafePointer<UInt8>?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutObjRemoveKey(spiVal(obj), key))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjRemoveKeyn(
    _ obj: UnsafeMutableRawPointer?,
    _ key: UnsafePointer<UInt8>?,
    _ keyLen: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutObjRemoveKeyn(spiVal(obj), key, keyLen))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjClear(_ obj: UnsafeMutableRawPointer?) -> Bool {
    mutObjClear(spiVal(obj))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjReplace(
    _ obj: UnsafeMutableRawPointer?,
    _ key: UnsafeMutableRawPointer?,
    _ val: UnsafeMutableRawPointer?
) -> Bool {
    mutObjReplace(spiVal(obj), spiVal(key), spiVal(val))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjRotate(_ obj: UnsafeMutableRawPointer?, _ idx: Int) -> Bool {
    mutObjRotate(spiVal(obj), idx)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjRemoveStr(_ obj: UnsafeMutableRawPointer?, _ key: UnsafePointer<UInt8>?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutObjRemoveStr(spiVal(obj), key))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjRemoveStrn(
    _ obj: UnsafeMutableRawPointer?,
    _ key: UnsafePointer<UInt8>?,
    _ len: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutObjRemoveStrn(spiVal(obj), key, len))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjRenameKey(
    _ doc: UnsafeMutableRawPointer?,
    _ obj: UnsafeMutableRawPointer?,
    _ key: UnsafePointer<UInt8>?,
    _ newKey: UnsafePointer<UInt8>?
) -> Bool {
    mutObjRenameKey(spiDoc(doc), spiVal(obj), key, newKey)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutObjRenameKeyn(
    _ doc: UnsafeMutableRawPointer?,
    _ obj: UnsafeMutableRawPointer?,
    _ key: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newKey: UnsafePointer<UInt8>?,
    _ newLen: Int
) -> Bool {
    mutObjRenameKeyn(spiDoc(doc), spiVal(obj), key, len, newKey, newLen)
}

@_spi(Testing)
public func spiUnsafePtrGetx(
    _ val: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>,
    _ ptrLen: Int,
    _ err: UnsafeMutablePointer<SPIPtrErr>?
) -> UnsafeMutableRawPointer? {
    guard let err else { return UnsafeMutableRawPointer(unsafePtrGetx(spiImmutableVal(val).unsafelyUnwrapped, ptr, ptrLen, nil)) }
    var raw = spiSentinelPtrErr()
    let result = unsafePtrGetx(spiImmutableVal(val).unsafelyUnwrapped, ptr, ptrLen, &raw)
    spiStore(err, raw)
    return UnsafeMutableRawPointer(result)
}

@_spi(Testing)
public func spiUnsafeMutPtrGetx(
    _ val: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>,
    _ ptrLen: Int,
    _ ctx: UnsafeMutableRawPointer?,
    _ err: UnsafeMutablePointer<SPIPtrErr>?
) -> UnsafeMutableRawPointer? {
    guard let err else { return UnsafeMutableRawPointer(unsafeMutPtrGetx(spiVal(val).unsafelyUnwrapped, ptr, ptrLen, ctx?.assumingMemoryBound(to: RawPtrCtx.self), nil)) }
    var raw = spiSentinelPtrErr()
    let result = unsafeMutPtrGetx(spiVal(val).unsafelyUnwrapped, ptr, ptrLen, ctx?.assumingMemoryBound(to: RawPtrCtx.self), &raw)
    spiStore(err, raw)
    return UnsafeMutableRawPointer(result)
}

@_spi(Testing)
public func spiMutPtrPutx(
    _ val: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>,
    _ ptrLen: Int,
    _ newVal: UnsafeMutableRawPointer?,
    _ doc: UnsafeMutableRawPointer?,
    _ createParent: Bool,
    _ insertNew: Bool,
    _ ctx: UnsafeMutableRawPointer?,
    _ err: UnsafeMutablePointer<SPIPtrErr>?
) -> Bool {
    guard let err else { return mutPtrPutx(spiVal(val).unsafelyUnwrapped, ptr, ptrLen, spiVal(newVal).unsafelyUnwrapped, spiDoc(doc).unsafelyUnwrapped, createParent, insertNew, ctx?.assumingMemoryBound(to: RawPtrCtx.self), nil) }
    var raw = spiSentinelPtrErr()
    let result = mutPtrPutx(spiVal(val).unsafelyUnwrapped, ptr, ptrLen, spiVal(newVal).unsafelyUnwrapped, spiDoc(doc).unsafelyUnwrapped, createParent, insertNew, ctx?.assumingMemoryBound(to: RawPtrCtx.self), &raw)
    spiStore(err, raw)
    return result
}

@_spi(Testing)
public func spiUnsafeMutPtrReplacex(
    _ val: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>,
    _ len: Int,
    _ newVal: UnsafeMutableRawPointer?,
    _ ctx: UnsafeMutableRawPointer?,
    _ err: UnsafeMutablePointer<SPIPtrErr>?
) -> UnsafeMutableRawPointer? {
    guard let err else { return UnsafeMutableRawPointer(unsafeMutPtrReplacex(spiVal(val).unsafelyUnwrapped, ptr, len, spiVal(newVal).unsafelyUnwrapped, ctx?.assumingMemoryBound(to: RawPtrCtx.self), nil)) }
    var raw = spiSentinelPtrErr()
    let result = unsafeMutPtrReplacex(spiVal(val).unsafelyUnwrapped, ptr, len, spiVal(newVal).unsafelyUnwrapped, ctx?.assumingMemoryBound(to: RawPtrCtx.self), &raw)
    spiStore(err, raw)
    return UnsafeMutableRawPointer(result)
}

@_spi(Testing)
public func spiUnsafeMutPtrRemovex(
    _ val: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>,
    _ len: Int,
    _ ctx: UnsafeMutableRawPointer?,
    _ err: UnsafeMutablePointer<SPIPtrErr>?
) -> UnsafeMutableRawPointer? {
    guard let err else { return UnsafeMutableRawPointer(unsafeMutPtrRemovex(spiVal(val).unsafelyUnwrapped, ptr, len, ctx?.assumingMemoryBound(to: RawPtrCtx.self), nil)) }
    var raw = spiSentinelPtrErr()
    let result = unsafeMutPtrRemovex(spiVal(val).unsafelyUnwrapped, ptr, len, ctx?.assumingMemoryBound(to: RawPtrCtx.self), &raw)
    spiStore(err, raw)
    return UnsafeMutableRawPointer(result)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiDocPtrGet(_ doc: UnsafeMutableRawPointer?, _ ptr: UnsafePointer<UInt8>?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(docPtrGet(spiImmutableDoc(doc), ptr))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiDocPtrGetn(
    _ doc: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(docPtrGetn(spiImmutableDoc(doc), ptr, len))
}

@_spi(Testing)
public func spiDocPtrGetx(
    _ doc: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ err: UnsafeMutablePointer<SPIPtrErr>?
) -> UnsafeMutableRawPointer? {
    guard let err else { return UnsafeMutableRawPointer(docPtrGetx(spiImmutableDoc(doc), ptr, len, nil)) }
    var raw = spiSentinelPtrErr()
    let result = docPtrGetx(spiImmutableDoc(doc), ptr, len, &raw)
    spiStore(err, raw)
    return UnsafeMutableRawPointer(result)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiPtrGet(_ val: UnsafeMutableRawPointer?, _ ptr: UnsafePointer<UInt8>?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(ptrGet(spiImmutableVal(val), ptr))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiPtrGetn(
    _ val: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(ptrGetn(spiImmutableVal(val), ptr, len))
}

@_spi(Testing)
public func spiPtrGetx(
    _ val: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ err: UnsafeMutablePointer<SPIPtrErr>?
) -> UnsafeMutableRawPointer? {
    guard let err else { return UnsafeMutableRawPointer(ptrGetx(spiImmutableVal(val), ptr, len, nil)) }
    var raw = spiSentinelPtrErr()
    let result = ptrGetx(spiImmutableVal(val), ptr, len, &raw)
    spiStore(err, raw)
    return UnsafeMutableRawPointer(result)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutDocPtrGet(_ doc: UnsafeMutableRawPointer?, _ ptr: UnsafePointer<UInt8>?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutDocPtrGet(spiDoc(doc), ptr))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutDocPtrGetn(
    _ doc: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutDocPtrGetn(spiDoc(doc), ptr, len))
}

@_spi(Testing)
public func spiMutDocPtrGetx(
    _ doc: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ ctx: UnsafeMutableRawPointer?,
    _ err: UnsafeMutablePointer<SPIPtrErr>?
) -> UnsafeMutableRawPointer? {
    guard let err else { return UnsafeMutableRawPointer(mutDocPtrGetx(spiDoc(doc), ptr, len, ctx?.assumingMemoryBound(to: RawPtrCtx.self), nil)) }
    var raw = spiSentinelPtrErr()
    let result = mutDocPtrGetx(spiDoc(doc), ptr, len, ctx?.assumingMemoryBound(to: RawPtrCtx.self), &raw)
    spiStore(err, raw)
    return UnsafeMutableRawPointer(result)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutPtrGet(_ val: UnsafeMutableRawPointer?, _ ptr: UnsafePointer<UInt8>?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutPtrGet(spiVal(val), ptr))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutPtrGetn(
    _ val: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutPtrGetn(spiVal(val), ptr, len))
}

@_spi(Testing)
public func spiMutPtrGetx(
    _ val: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ ctx: UnsafeMutableRawPointer?,
    _ err: UnsafeMutablePointer<SPIPtrErr>?
) -> UnsafeMutableRawPointer? {
    guard let err else { return UnsafeMutableRawPointer(mutPtrGetx(spiVal(val), ptr, len, ctx?.assumingMemoryBound(to: RawPtrCtx.self), nil)) }
    var raw = spiSentinelPtrErr()
    let result = mutPtrGetx(spiVal(val), ptr, len, ctx?.assumingMemoryBound(to: RawPtrCtx.self), &raw)
    spiStore(err, raw)
    return UnsafeMutableRawPointer(result)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutDocPtrAdd(
    _ doc: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ newVal: UnsafeMutableRawPointer?
) -> Bool {
    mutDocPtrAdd(spiDoc(doc), ptr, spiVal(newVal))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutDocPtrAddn(
    _ doc: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newVal: UnsafeMutableRawPointer?
) -> Bool {
    mutDocPtrAddn(spiDoc(doc), ptr, len, spiVal(newVal))
}

@_spi(Testing)
public func spiMutDocPtrAddx(
    _ doc: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newVal: UnsafeMutableRawPointer?,
    _ createParent: Bool,
    _ ctx: UnsafeMutableRawPointer?,
    _ err: UnsafeMutablePointer<SPIPtrErr>?
) -> Bool {
    guard let err else { return mutDocPtrAddx(spiDoc(doc), ptr, len, spiVal(newVal), createParent, ctx?.assumingMemoryBound(to: RawPtrCtx.self), nil) }
    var raw = spiSentinelPtrErr()
    let result = mutDocPtrAddx(spiDoc(doc), ptr, len, spiVal(newVal), createParent, ctx?.assumingMemoryBound(to: RawPtrCtx.self), &raw)
    spiStore(err, raw)
    return result
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutPtrAdd(
    _ val: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ newVal: UnsafeMutableRawPointer?,
    _ doc: UnsafeMutableRawPointer?
) -> Bool {
    mutPtrAdd(spiVal(val), ptr, spiVal(newVal), spiDoc(doc))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutPtrAddn(
    _ val: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newVal: UnsafeMutableRawPointer?,
    _ doc: UnsafeMutableRawPointer?
) -> Bool {
    mutPtrAddn(spiVal(val), ptr, len, spiVal(newVal), spiDoc(doc))
}

@_spi(Testing)
public func spiMutPtrAddx(
    _ val: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newVal: UnsafeMutableRawPointer?,
    _ doc: UnsafeMutableRawPointer?,
    _ createParent: Bool,
    _ ctx: UnsafeMutableRawPointer?,
    _ err: UnsafeMutablePointer<SPIPtrErr>?
) -> Bool {
    guard let err else { return mutPtrAddx(spiVal(val), ptr, len, spiVal(newVal), spiDoc(doc), createParent, ctx?.assumingMemoryBound(to: RawPtrCtx.self), nil) }
    var raw = spiSentinelPtrErr()
    let result = mutPtrAddx(spiVal(val), ptr, len, spiVal(newVal), spiDoc(doc), createParent, ctx?.assumingMemoryBound(to: RawPtrCtx.self), &raw)
    spiStore(err, raw)
    return result
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutDocPtrSet(
    _ doc: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ newVal: UnsafeMutableRawPointer?
) -> Bool {
    mutDocPtrSet(spiDoc(doc), ptr, spiVal(newVal))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutDocPtrSetn(
    _ doc: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newVal: UnsafeMutableRawPointer?
) -> Bool {
    mutDocPtrSetn(spiDoc(doc), ptr, len, spiVal(newVal))
}

@_spi(Testing)
public func spiMutDocPtrSetx(
    _ doc: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newVal: UnsafeMutableRawPointer?,
    _ createParent: Bool,
    _ ctx: UnsafeMutableRawPointer?,
    _ err: UnsafeMutablePointer<SPIPtrErr>?
) -> Bool {
    guard let err else { return mutDocPtrSetx(spiDoc(doc), ptr, len, spiVal(newVal), createParent, ctx?.assumingMemoryBound(to: RawPtrCtx.self), nil) }
    var raw = spiSentinelPtrErr()
    let result = mutDocPtrSetx(spiDoc(doc), ptr, len, spiVal(newVal), createParent, ctx?.assumingMemoryBound(to: RawPtrCtx.self), &raw)
    spiStore(err, raw)
    return result
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutPtrSet(
    _ val: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ newVal: UnsafeMutableRawPointer?,
    _ doc: UnsafeMutableRawPointer?
) -> Bool {
    mutPtrSet(spiVal(val), ptr, spiVal(newVal), spiDoc(doc))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutPtrSetn(
    _ val: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newVal: UnsafeMutableRawPointer?,
    _ doc: UnsafeMutableRawPointer?
) -> Bool {
    mutPtrSetn(spiVal(val), ptr, len, spiVal(newVal), spiDoc(doc))
}

@_spi(Testing)
public func spiMutPtrSetx(
    _ val: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newVal: UnsafeMutableRawPointer?,
    _ doc: UnsafeMutableRawPointer?,
    _ createParent: Bool,
    _ ctx: UnsafeMutableRawPointer?,
    _ err: UnsafeMutablePointer<SPIPtrErr>?
) -> Bool {
    guard let err else { return mutPtrSetx(spiVal(val), ptr, len, spiVal(newVal), spiDoc(doc), createParent, ctx?.assumingMemoryBound(to: RawPtrCtx.self), nil) }
    var raw = spiSentinelPtrErr()
    let result = mutPtrSetx(spiVal(val), ptr, len, spiVal(newVal), spiDoc(doc), createParent, ctx?.assumingMemoryBound(to: RawPtrCtx.self), &raw)
    spiStore(err, raw)
    return result
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutDocPtrReplace(
    _ doc: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ newVal: UnsafeMutableRawPointer?
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutDocPtrReplace(spiDoc(doc), ptr, spiVal(newVal)))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutDocPtrReplacen(
    _ doc: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newVal: UnsafeMutableRawPointer?
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutDocPtrReplacen(spiDoc(doc), ptr, len, spiVal(newVal)))
}

@_spi(Testing)
public func spiMutDocPtrReplacex(
    _ doc: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newVal: UnsafeMutableRawPointer?,
    _ ctx: UnsafeMutableRawPointer?,
    _ err: UnsafeMutablePointer<SPIPtrErr>?
) -> UnsafeMutableRawPointer? {
    guard let err else { return UnsafeMutableRawPointer(mutDocPtrReplacex(spiDoc(doc), ptr, len, spiVal(newVal), ctx?.assumingMemoryBound(to: RawPtrCtx.self), nil)) }
    var raw = spiSentinelPtrErr()
    let result = mutDocPtrReplacex(spiDoc(doc), ptr, len, spiVal(newVal), ctx?.assumingMemoryBound(to: RawPtrCtx.self), &raw)
    spiStore(err, raw)
    return UnsafeMutableRawPointer(result)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutPtrReplace(
    _ val: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ newVal: UnsafeMutableRawPointer?
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutPtrReplace(spiVal(val), ptr, spiVal(newVal)))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutPtrReplacen(
    _ val: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newVal: UnsafeMutableRawPointer?
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutPtrReplacen(spiVal(val), ptr, len, spiVal(newVal)))
}

@_spi(Testing)
public func spiMutPtrReplacex(
    _ val: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newVal: UnsafeMutableRawPointer?,
    _ ctx: UnsafeMutableRawPointer?,
    _ err: UnsafeMutablePointer<SPIPtrErr>?
) -> UnsafeMutableRawPointer? {
    guard let err else { return UnsafeMutableRawPointer(mutPtrReplacex(spiVal(val), ptr, len, spiVal(newVal), ctx?.assumingMemoryBound(to: RawPtrCtx.self), nil)) }
    var raw = spiSentinelPtrErr()
    let result = mutPtrReplacex(spiVal(val), ptr, len, spiVal(newVal), ctx?.assumingMemoryBound(to: RawPtrCtx.self), &raw)
    spiStore(err, raw)
    return UnsafeMutableRawPointer(result)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutDocPtrRemove(_ doc: UnsafeMutableRawPointer?, _ ptr: UnsafePointer<UInt8>?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutDocPtrRemove(spiDoc(doc), ptr))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutDocPtrRemoven(
    _ doc: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutDocPtrRemoven(spiDoc(doc), ptr, len))
}

@_spi(Testing)
public func spiMutDocPtrRemovex(
    _ doc: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ ctx: UnsafeMutableRawPointer?,
    _ err: UnsafeMutablePointer<SPIPtrErr>?
) -> UnsafeMutableRawPointer? {
    guard let err else { return UnsafeMutableRawPointer(mutDocPtrRemovex(spiDoc(doc), ptr, len, ctx?.assumingMemoryBound(to: RawPtrCtx.self), nil)) }
    var raw = spiSentinelPtrErr()
    let result = mutDocPtrRemovex(spiDoc(doc), ptr, len, ctx?.assumingMemoryBound(to: RawPtrCtx.self), &raw)
    spiStore(err, raw)
    return UnsafeMutableRawPointer(result)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutPtrRemove(_ val: UnsafeMutableRawPointer?, _ ptr: UnsafePointer<UInt8>?) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutPtrRemove(spiVal(val), ptr))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiMutPtrRemoven(
    _ val: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutPtrRemoven(spiVal(val), ptr, len))
}

@_spi(Testing)
public func spiMutPtrRemovex(
    _ val: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ len: Int,
    _ ctx: UnsafeMutableRawPointer?,
    _ err: UnsafeMutablePointer<SPIPtrErr>?
) -> UnsafeMutableRawPointer? {
    guard let err else { return UnsafeMutableRawPointer(mutPtrRemovex(spiVal(val), ptr, len, ctx?.assumingMemoryBound(to: RawPtrCtx.self), nil)) }
    var raw = spiSentinelPtrErr()
    let result = mutPtrRemovex(spiVal(val), ptr, len, ctx?.assumingMemoryBound(to: RawPtrCtx.self), &raw)
    spiStore(err, raw)
    return UnsafeMutableRawPointer(result)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiPtrCtxAppend(
    _ ctx: UnsafeMutableRawPointer?,
    _ key: UnsafeMutableRawPointer?,
    _ val: UnsafeMutableRawPointer?
) -> Bool {
    ptrCtxAppend(ctx?.assumingMemoryBound(to: RawPtrCtx.self), spiVal(key), spiVal(val))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiPtrCtxReplace(_ ctx: UnsafeMutableRawPointer?, _ val: UnsafeMutableRawPointer?) -> Bool {
    ptrCtxReplace(ctx?.assumingMemoryBound(to: RawPtrCtx.self), spiVal(val))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiPtrCtxRemove(_ ctx: UnsafeMutableRawPointer?) -> Bool {
    ptrCtxRemove(ctx?.assumingMemoryBound(to: RawPtrCtx.self))
}

@_spi(Testing) @inlinable @inline(__always)
public func spiPtrGetBool(
    _ root: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ value: UnsafeMutablePointer<Bool>?
) -> Bool {
    ptrGetBool(spiImmutableVal(root), ptr, value)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiPtrGetUInt(
    _ root: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ value: UnsafeMutablePointer<UInt64>?
) -> Bool {
    ptrGetUInt(spiImmutableVal(root), ptr, value)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiPtrGetSInt(
    _ root: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ value: UnsafeMutablePointer<Int64>?
) -> Bool {
    ptrGetSInt(spiImmutableVal(root), ptr, value)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiPtrGetReal(
    _ root: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ value: UnsafeMutablePointer<Double>?
) -> Bool {
    ptrGetReal(spiImmutableVal(root), ptr, value)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiPtrGetNum(
    _ root: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ value: UnsafeMutablePointer<Double>?
) -> Bool {
    ptrGetNum(spiImmutableVal(root), ptr, value)
}

@_spi(Testing) @inlinable @inline(__always)
public func spiPtrGetStr(
    _ root: UnsafeMutableRawPointer?,
    _ ptr: UnsafePointer<UInt8>?,
    _ value: UnsafeMutablePointer<UnsafePointer<UInt8>?>?
) -> Bool {
    ptrGetStr(spiImmutableVal(root), ptr, value)
}

@_spi(Testing)
public func spiPatch(
    _ doc: UnsafeMutableRawPointer?,
    _ orig: UnsafeMutableRawPointer?,
    _ patchValue: UnsafeMutableRawPointer?,
    _ err: UnsafeMutablePointer<SPIPatchErr>?
) -> UnsafeMutableRawPointer? {
    guard let err else { return UnsafeMutableRawPointer(patch(spiDoc(doc), spiImmutableVal(orig), spiImmutableVal(patchValue), nil)) }
    var raw = spiSentinelPatchErr()
    let result = patch(spiDoc(doc), spiImmutableVal(orig), spiImmutableVal(patchValue), &raw)
    spiStore(err, raw)
    return UnsafeMutableRawPointer(result)
}

@_spi(Testing)
public func spiMutPatch(
    _ doc: UnsafeMutableRawPointer?,
    _ orig: UnsafeMutableRawPointer?,
    _ patch: UnsafeMutableRawPointer?,
    _ err: UnsafeMutablePointer<SPIPatchErr>?
) -> UnsafeMutableRawPointer? {
    guard let err else { return UnsafeMutableRawPointer(mutPatch(spiDoc(doc), spiVal(orig), spiVal(patch), nil)) }
    var raw = spiSentinelPatchErr()
    let result = mutPatch(spiDoc(doc), spiVal(orig), spiVal(patch), &raw)
    spiStore(err, raw)
    return UnsafeMutableRawPointer(result)
}

@_spi(Testing)
public func spiMergePatch(
    _ doc: UnsafeMutableRawPointer?,
    _ orig: UnsafeMutableRawPointer?,
    _ patch: UnsafeMutableRawPointer?
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mergePatch(spiDoc(doc), spiImmutableVal(orig), spiImmutableVal(patch)))
}

@_spi(Testing)
public func spiMutMergePatch(
    _ doc: UnsafeMutableRawPointer?,
    _ orig: UnsafeMutableRawPointer?,
    _ patch: UnsafeMutableRawPointer?
) -> UnsafeMutableRawPointer? {
    UnsafeMutableRawPointer(mutMergePatch(spiDoc(doc), spiVal(orig), spiVal(patch)))
}
#endif
