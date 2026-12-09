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

extension UnsafeMutablePointer where Pointee == RawValue {
    @inlinable @inline(__always)
    var isNull: Bool {
        UInt8(truncatingIfNeeded: pointee.tag) & 0x07 == 2
    }

    @inlinable @inline(__always)
    var isStr: Bool {
        UInt8(truncatingIfNeeded: pointee.tag) & 0x07 == 5
    }

    @inlinable @inline(__always)
    var isArr: Bool {
        UInt8(truncatingIfNeeded: pointee.tag) & 0x07 == 6
    }

    @inlinable @inline(__always)
    var isObj: Bool {
        UInt8(truncatingIfNeeded: pointee.tag) & 0x07 == 7
    }
}

extension UnsafeMutablePointer where Pointee == RawMutableValue {
    @inlinable @inline(__always)
    var isRaw: Bool {
        UInt8(truncatingIfNeeded: pointee.tag) & 0x07 == 1
    }

    @inlinable @inline(__always)
    var isNull: Bool {
        UInt8(truncatingIfNeeded: pointee.tag) & 0x07 == 2
    }

    @inlinable @inline(__always)
    var isBool: Bool {
        UInt8(truncatingIfNeeded: pointee.tag) & 0x07 == 3
    }

    @inlinable @inline(__always)
    var isNum: Bool {
        UInt8(truncatingIfNeeded: pointee.tag) & 0x07 == 4
    }

    @inlinable @inline(__always)
    var isStr: Bool {
        UInt8(truncatingIfNeeded: pointee.tag) & 0x07 == 5
    }

    @inlinable @inline(__always)
    var isArr: Bool {
        UInt8(truncatingIfNeeded: pointee.tag) & 0x07 == 6
    }

    @inlinable @inline(__always)
    var isObj: Bool {
        UInt8(truncatingIfNeeded: pointee.tag) & 0x07 == 7
    }

    @inlinable @inline(__always)
    var isUInt: Bool {
        UInt8(truncatingIfNeeded: pointee.tag) == 4
    }

    @inlinable @inline(__always)
    var isSInt: Bool {
        UInt8(truncatingIfNeeded: pointee.tag) == 4 | 8
    }

    @inlinable @inline(__always)
    var isInt: Bool {
        UInt8(truncatingIfNeeded: pointee.tag) & ~8 == 4
    }

    @inlinable @inline(__always)
    var isReal: Bool {
        UInt8(truncatingIfNeeded: pointee.tag) == 4 | 16
    }

    @inlinable @inline(__always)
    var isTrue: Bool {
        UInt8(truncatingIfNeeded: pointee.tag) == 3 | 8
    }

    @inlinable @inline(__always)
    var isFalse: Bool {
        UInt8(truncatingIfNeeded: pointee.tag) == 3
    }

    @inlinable @inline(__always)
    func equalsStrn(_ str: UnsafePointer<UInt8>?, _ count: Int) -> Bool {
        guard Int(truncatingIfNeeded: pointee.tag >> 8) == count else { return false }
        guard count != 0 else { return true }
        return bytesEqual(
            UnsafeRawPointer(bitPattern: UInt(truncatingIfNeeded: pointee.uni)).unsafelyUnwrapped,
            UnsafeRawPointer(str.unsafelyUnwrapped),
            count
        )
    }

    @inlinable @inline(__always)
    func setType(_ type: UInt8, _ subtype: UInt8) {
        pointee.tag = (pointee.tag & ~0xFF) | UInt64(type | subtype)
    }

    @inlinable @inline(__always)
    func incLen() {
        pointee.tag &+= 1 << 8
    }

    @inlinable @inline(__always)
    func setRaw(_ raw: UnsafePointer<UInt8>?, _ len: Int) {
        pointee.tag = (UInt64(truncatingIfNeeded: len) << 8) | 1
        pointee.uni = UInt64(truncatingIfNeeded: UInt(bitPattern: raw))
    }

    @inlinable @inline(__always)
    func setNull() {
        pointee.tag = 2
    }

    @inlinable @inline(__always)
    func setBool(_ value: Bool) {
        pointee.tag = value ? 3 | 8 : 3
    }

    @inlinable @inline(__always)
    func setUInt(_ value: UInt64) {
        pointee.tag = 4
        pointee.uni = value
    }

    @inlinable @inline(__always)
    func setSInt(_ value: Int64) {
        pointee.tag = 4 | 8
        pointee.uni = UInt64(bitPattern: value)
    }

    @inlinable @inline(__always)
    func setFpToFixed(_ prec: Int32) {
        pointee.tag &= ~(UInt64(15 as UInt32 &<< 28) << 32)
        pointee.tag |= UInt64(UInt32(bitPattern: prec) &<< 28) << 32
    }

    @inlinable @inline(__always)
    func setFpToFloat(_ flt: Bool) {
        let flag = UInt64(1 as UInt32 &<< 27) << 32
        if flt {
            pointee.tag |= flag
        } else {
            pointee.tag &= ~flag
        }
    }

    @inlinable @inline(__always)
    func setFloat(_ value: Float) {
        pointee.tag = (4 | 16) | (UInt64(1 as UInt32 &<< 27) << 32)
        pointee.uni = Double(value).bitPattern
    }

    @inlinable @inline(__always)
    func setDouble(_ value: Double) {
        pointee.tag = 4 | 16
        pointee.uni = value.bitPattern
    }

    @inlinable @inline(__always)
    func setReal(_ value: Double) {
        pointee.tag = 4 | 16
        pointee.uni = value.bitPattern
    }

    @inlinable @inline(__always)
    func setStrNoEsc(_ noesc: Bool) {
        pointee.tag &= ~0x18
        if noesc { pointee.tag |= 8 }
    }

    @inlinable @inline(__always)
    func setStrn(_ str: UnsafePointer<UInt8>?, _ len: Int) {
        pointee.tag = (UInt64(truncatingIfNeeded: len) << 8) | 5
        pointee.uni = UInt64(truncatingIfNeeded: UInt(bitPattern: str))
    }

    @inlinable @inline(__always)
    func setStr(_ str: UnsafePointer<UInt8>) {
        let len = cStringLength(str)
        pointee.tag = (UInt64(truncatingIfNeeded: len) << 8) | 5
        pointee.uni = UInt64(truncatingIfNeeded: UInt(bitPattern: str))
    }

    @inlinable @inline(__always)
    func setArr(_ size: Int) {
        pointee.tag = (UInt64(truncatingIfNeeded: size) << 8) | 6
    }

    @inlinable @inline(__always)
    func setObj(_ size: Int) {
        pointee.tag = (UInt64(truncatingIfNeeded: size) << 8) | 7
    }
}

@inlinable @inline(__always)
func cStringLength(_ str: UnsafePointer<UInt8>) -> Int {
    Int(strlen(UnsafeRawPointer(str).assumingMemoryBound(to: CChar.self)))
}

@inlinable @inline(__always)
func isStrNoEsc(_ str: UnsafePointer<UInt8>, _ len: Int) -> Bool {
    if UInt(bitPattern: len) > 32 { return false }
    var i = 0
    while i < len {
        let c = str[i]
        if c < 0x20 || c > 0x7E || c == 0x22 || c == 0x5C { return false }
        i &+= 1
    }
    return true
}

@inlinable @inline(__always)
func mutStrAlc(_ doc: MutDocPtr, _ len: Int) -> UnsafeMutablePointer<UInt8>? {
    if _slowPath(len == -1) { return nil }
    let free = UInt(bitPattern: doc.pointee.strPool.end) &- UInt(bitPattern: doc.pointee.strPool.cur)
    if _slowPath(free <= UInt(bitPattern: len)) {
        if _slowPath(!strPoolGrow(doc, len &+ 1)) { return nil }
    }
    let mem = doc.pointee.strPool.cur.unsafelyUnwrapped
    doc.pointee.strPool.cur = mem + (len &+ 1)
    return mem
}

@inlinable @inline(__always)
func unsafeMutStrncpy(_ doc: MutDocPtr, _ str: UnsafePointer<UInt8>?, _ len: Int) -> UnsafeMutablePointer<UInt8>? {
    guard let mem = mutStrAlc(doc, len) else { return nil }
    if len != 0 { copyBytes(mem, str.unsafelyUnwrapped, len) }
    mem[len] = 0
    return mem
}

@inlinable @inline(__always)
func mutVal(_ doc: MutDocPtr, _ count: Int) -> MutValPtr? {
    let free = UInt(bitPattern: doc.pointee.valPool.end) &- UInt(bitPattern: doc.pointee.valPool.cur)
    let full = count == 1 ? free == 0 : free / UInt(MemoryLayout<RawMutableValue>.stride) < UInt(bitPattern: count)
    if _slowPath(full) {
        if _slowPath(!valPoolGrow(doc, count)) { return nil }
    }
    let val = doc.pointee.valPool.cur.unsafelyUnwrapped
    doc.pointee.valPool.cur = val + count
    return val
}

@inlinable @inline(__always)
func isSome<Pointee>(_ pointer: UnsafeMutablePointer<Pointee>?) -> Bool {
    // `pointer != nil` is a switch over the optional, and a `_fastPath` or `_slowPath` around it
    // does not reach the branch: the optimizer merges that switch with the unwrapping that
    // follows, and the merged branch has no weight or even weights, so the path for `nil` is
    // laid out inside the caller's loop. Comparing the bits is a branch that keeps its hint,
    // provided the pointer is then unwrapped with `unsafelyUnwrapped` and not with `let`.
    unsafeBitCast(pointer, to: UInt.self) != 0
}

@inlinable @inline(__always)
func isSome<Pointee>(_ pointer: UnsafePointer<Pointee>?) -> Bool {
    unsafeBitCast(pointer, to: UInt.self) != 0
}

@inlinable @inline(__always)
func mutIsLikelyStr(_ val: MutValPtr?) -> Bool {
    _fastPath(isSome(val)) && _fastPath(val.unsafelyUnwrapped.isStr)
}

@inlinable @inline(__always)
func mutIsLikelyArr(_ val: MutValPtr?) -> Bool {
    _fastPath(isSome(val)) && _fastPath(val.unsafelyUnwrapped.isArr)
}

@inlinable @inline(__always)
func mutIsLikelyObj(_ val: MutValPtr?) -> Bool {
    _fastPath(isSome(val)) && _fastPath(val.unsafelyUnwrapped.isObj)
}

@inlinable @inline(__always)
func mutValOne(_ doc: MutDocPtr?, _ set: (MutValPtr) -> Void) -> MutValPtr? {
    // Two forms of one check. The second keeps its hints down to the branches (see `isSome`),
    // and a loop that creates values then has the paths for `nil` outside it, as yyjson's has.
    // Under Linux on x86-64 the loops that build an array or an object measured slower with
    // that order of blocks than with the first form's: by 2 to 4% on every Zen 5 machine
    // tried, by about 5% on every Zen 3 one and by more on Ice Lake. Elsewhere the second form
    // measured level with yyjson or faster, so only Linux on x86-64 gets the first.
    // `mutValOneStr` and the functions that add to an array or an object, or remove an
    // array's first value, are split the same way.
    #if arch(x86_64) && os(Linux) && !TJSON_HINTED_NIL_CHECKS
        guard _fastPath(doc != nil), let doc, let val = mutVal(doc, 1) else { return nil }
        set(val)
        return val
    #else
        guard _fastPath(isSome(doc)) else { return nil }
        let val = mutVal(doc.unsafelyUnwrapped, 1)
        guard _fastPath(isSome(val)) else { return nil }
        set(val.unsafelyUnwrapped)
        return val
    #endif
}

@inlinable @inline(__always)
func mutValOneStr(
    _ doc: MutDocPtr?,
    _ str: UnsafePointer<UInt8>?,
    _ set: (MutDocPtr, MutValPtr, UnsafePointer<UInt8>) -> Bool
) -> MutValPtr? {
    #if arch(x86_64) && os(Linux) && !TJSON_HINTED_NIL_CHECKS
        guard _fastPath(doc != nil && str != nil), let doc, let str, let val = mutVal(doc, 1) else { return nil }
        guard set(doc, val, str) else { return nil }
        return val
    #else
        // `str != nil` and not `isSome(str)`: a caller that passes a pointer that is not optional
        // then has no check of it left, where the comparison of bits stays in the caller's loop.
        guard _fastPath(isSome(doc)), _fastPath(str != nil) else { return nil }
        let val = mutVal(doc.unsafelyUnwrapped, 1)
        guard _fastPath(isSome(val)) else { return nil }
        guard set(doc.unsafelyUnwrapped, val.unsafelyUnwrapped, str.unsafelyUnwrapped) else { return nil }
        return val
    #endif
}

@inlinable @inline(__always)
func mutDocGetRoot(_ doc: MutDocPtr?) -> MutValPtr? {
    guard let doc else { return nil }
    return doc.pointee.root
}

@inlinable @inline(__always)
func mutDocSetRoot(_ doc: MutDocPtr?, _ root: MutValPtr?) {
    guard let doc else { return }
    doc.pointee.root = root
}

@inlinable @inline(__always)
func mutIsStr(_ val: MutValPtr?) -> Bool {
    guard let val else { return false }
    return val.isStr
}

@inlinable @inline(__always)
func mutIsArr(_ val: MutValPtr?) -> Bool {
    guard let val else { return false }
    return val.isArr
}

@inlinable @inline(__always)
func mutIsObj(_ val: MutValPtr?) -> Bool {
    guard let val else { return false }
    return val.isObj
}

@inlinable @inline(__always)
func mutIsReal(_ val: MutValPtr?) -> Bool {
    guard let val else { return false }
    return val.isReal
}

@inlinable @inline(__always)
func mutEquals(_ lhs: MutValPtr?, _ rhs: MutValPtr?) -> Bool {
    guard let lhs, let rhs else { return false }
    return unsafeMutEquals(lhs, rhs)
}

@inlinable @inline(__always)
func mutSetRaw(_ val: MutValPtr?, _ raw: UnsafePointer<UInt8>?, _ len: Int) -> Bool {
    guard let val, let raw else { return false }
    val.setRaw(raw, len)
    return true
}

@inlinable @inline(__always)
func mutSetNull(_ val: MutValPtr?) -> Bool {
    guard let val else { return false }
    val.setNull()
    return true
}

@inlinable @inline(__always)
func mutSetBool(_ val: MutValPtr?, _ num: Bool) -> Bool {
    guard let val else { return false }
    val.setBool(num)
    return true
}

@inlinable @inline(__always)
func mutSetUInt(_ val: MutValPtr?, _ num: UInt64) -> Bool {
    guard let val else { return false }
    val.setUInt(num)
    return true
}

@inlinable @inline(__always)
func mutSetSInt(_ val: MutValPtr?, _ num: Int64) -> Bool {
    guard let val else { return false }
    val.setSInt(num)
    return true
}

@inlinable @inline(__always)
func mutSetInt(_ val: MutValPtr?, _ num: Int64) -> Bool {
    guard let val else { return false }
    val.setSInt(num)
    return true
}

@inlinable @inline(__always)
func mutSetFloat(_ val: MutValPtr?, _ num: Float) -> Bool {
    guard let val else { return false }
    val.setFloat(num)
    return true
}

@inlinable @inline(__always)
func mutSetDouble(_ val: MutValPtr?, _ num: Double) -> Bool {
    guard let val else { return false }
    val.setDouble(num)
    return true
}

@inlinable @inline(__always)
func mutSetReal(_ val: MutValPtr?, _ num: Double) -> Bool {
    guard let val else { return false }
    val.setReal(num)
    return true
}

@inlinable @inline(__always)
func mutSetFpToFixed(_ val: MutValPtr?, _ prec: Int32) -> Bool {
    guard let val, val.isReal else { return false }
    val.setFpToFixed(prec)
    return true
}

@inlinable @inline(__always)
func mutSetFpToFloat(_ val: MutValPtr?, _ flt: Bool) -> Bool {
    guard let val, val.isReal else { return false }
    val.setFpToFloat(flt)
    return true
}

@inlinable @inline(__always)
func mutSetStr(_ val: MutValPtr?, _ str: UnsafePointer<UInt8>?) -> Bool {
    guard let val, let str else { return false }
    val.setStr(str)
    return true
}

@inlinable @inline(__always)
func mutSetStrn(_ val: MutValPtr?, _ str: UnsafePointer<UInt8>?, _ len: Int) -> Bool {
    guard let val, let str else { return false }
    val.setStrn(str, len)
    return true
}

@inlinable @inline(__always)
func mutSetStrncpy(_ val: MutValPtr?, _ str: UnsafePointer<UInt8>?, _ len: Int, _ doc: MutDocPtr?) -> Bool {
    guard let val, let str, let doc else { return false }
    guard let newStr = unsafeMutStrncpy(doc, str, len) else { return false }
    val.setStrn(newStr, len)
    return true
}

@inlinable @inline(__always)
func mutSetStrcpy(_ val: MutValPtr?, _ str: UnsafePointer<UInt8>?, _ doc: MutDocPtr?) -> Bool {
    guard let str else { return false }
    return mutSetStrncpy(val, str, cStringLength(str), doc)
}

@inlinable @inline(__always)
func mutSetStrNoEsc(_ val: MutValPtr?, _ noesc: Bool) -> Bool {
    guard let val, val.isStr else { return false }
    val.setStrNoEsc(noesc)
    return true
}

@inlinable @inline(__always)
func mutSetArr(_ val: MutValPtr?) -> Bool {
    guard let val else { return false }
    val.setArr(0)
    return true
}

@inlinable @inline(__always)
func mutSetObj(_ val: MutValPtr?) -> Bool {
    guard let val else { return false }
    val.setObj(0)
    return true
}

@inlinable @inline(__always)
func mutRaw(_ doc: MutDocPtr?, _ str: UnsafePointer<UInt8>?) -> MutValPtr? {
    mutValOneStr(doc, str) { _, val, str in
        val.setRaw(str, cStringLength(str))
        return true
    }
}

@inlinable @inline(__always)
func mutRawn(_ doc: MutDocPtr?, _ str: UnsafePointer<UInt8>?, _ len: Int) -> MutValPtr? {
    mutValOneStr(doc, str) { _, val, str in
        val.setRaw(str, len)
        return true
    }
}

@inlinable @inline(__always)
func mutRawcpy(_ doc: MutDocPtr?, _ str: UnsafePointer<UInt8>?) -> MutValPtr? {
    mutValOneStr(doc, str) { doc, val, str in
        let len = cStringLength(str)
        guard let newStr = unsafeMutStrncpy(doc, str, len) else { return false }
        val.setRaw(newStr, len)
        return true
    }
}

@inlinable @inline(__always)
func mutRawncpy(_ doc: MutDocPtr?, _ str: UnsafePointer<UInt8>?, _ len: Int) -> MutValPtr? {
    mutValOneStr(doc, str) { doc, val, str in
        guard let newStr = unsafeMutStrncpy(doc, str, len) else { return false }
        val.setRaw(newStr, len)
        return true
    }
}

@inlinable @inline(__always)
func mutNull(_ doc: MutDocPtr?) -> MutValPtr? {
    mutValOne(doc) { $0.setNull() }
}

@inlinable @inline(__always)
func mutTrue(_ doc: MutDocPtr?) -> MutValPtr? {
    mutValOne(doc) { $0.setBool(true) }
}

@inlinable @inline(__always)
func mutFalse(_ doc: MutDocPtr?) -> MutValPtr? {
    mutValOne(doc) { $0.setBool(false) }
}

@inlinable @inline(__always)
func mutBool(_ doc: MutDocPtr?, _ value: Bool) -> MutValPtr? {
    mutValOne(doc) { $0.setBool(value) }
}

@inlinable @inline(__always)
func mutUInt(_ doc: MutDocPtr?, _ num: UInt64) -> MutValPtr? {
    mutValOne(doc) { $0.setUInt(num) }
}

@inlinable @inline(__always)
func mutSInt(_ doc: MutDocPtr?, _ num: Int64) -> MutValPtr? {
    mutValOne(doc) { $0.setSInt(num) }
}

@inlinable @inline(__always)
func mutInt(_ doc: MutDocPtr?, _ num: Int64) -> MutValPtr? {
    mutValOne(doc) { $0.setSInt(num) }
}

@inlinable @inline(__always)
func mutFloat(_ doc: MutDocPtr?, _ num: Float) -> MutValPtr? {
    mutValOne(doc) { $0.setFloat(num) }
}

@inlinable @inline(__always)
func mutDouble(_ doc: MutDocPtr?, _ num: Double) -> MutValPtr? {
    mutValOne(doc) { $0.setDouble(num) }
}

@inlinable @inline(__always)
func mutReal(_ doc: MutDocPtr?, _ num: Double) -> MutValPtr? {
    mutValOne(doc) { $0.setReal(num) }
}

@inlinable @inline(__always)
func mutStr(_ doc: MutDocPtr?, _ str: UnsafePointer<UInt8>?) -> MutValPtr? {
    mutValOneStr(doc, str) { _, val, str in
        val.setStr(str)
        return true
    }
}

@inlinable @inline(__always)
func mutStrn(_ doc: MutDocPtr?, _ str: UnsafePointer<UInt8>?, _ len: Int) -> MutValPtr? {
    mutValOneStr(doc, str) { _, val, str in
        val.setStrn(str, len)
        return true
    }
}

@inlinable @inline(__always)
func mutStrcpy(_ doc: MutDocPtr?, _ str: UnsafePointer<UInt8>?) -> MutValPtr? {
    mutValOneStr(doc, str) { doc, val, str in
        let len = cStringLength(str)
        guard let newStr = unsafeMutStrncpy(doc, str, len) else { return false }
        val.setStrn(newStr, len)
        return true
    }
}

@inlinable @inline(__always)
func mutStrncpy(_ doc: MutDocPtr?, _ str: UnsafePointer<UInt8>?, _ len: Int) -> MutValPtr? {
    mutValOneStr(doc, str) { doc, val, str in
        guard let newStr = unsafeMutStrncpy(doc, str, len) else { return false }
        val.setStrn(newStr, len)
        return true
    }
}
