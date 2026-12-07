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

typealias BytePtr = UnsafeMutablePointer<UInt8>
typealias ConstBytePtr = UnsafePointer<UInt8>

let paddingSize = 4

let u64SafeDig = 19
let f64BitsInf: UInt64 = 0x7FF0_0000_0000_0000
let f64BitsNaN: UInt64 = 0x7FF8_0000_0000_0000
let f64MaxDecDig = 768
let f64MaxDecExp = 308
let f64MinDecExp = -324
let f64MaxBinExp = 1024
let f64MinBinExp = -1021
let f64Bits = 64
let f64ExpBits = 11
let f64SigBits = 52
let f64SigFullBits = 53
let f64SigMask: UInt64 = 0x000F_FFFF_FFFF_FFFF
let f64ExpMask: UInt64 = 0x7FF0_0000_0000_0000
let f64ExpBias = 1023
let f32Bits = 32
let f32ExpBits = 8
let f32SigBits = 23
let f32SigFullBits = 24
let f32SigMask: UInt32 = 0x007F_FFFF
let f32ExpMask: UInt32 = 0x7F80_0000
let f32ExpBias = 127
let fpBufLen = 40
let incrNumMaxLen = 1024

let f64Pow10MaxExactExp = 22
let u64Pow10MaxExactExp = 19
let pow10SigTableMinExp = -343
let pow10SigTableMaxExp = 324

let charTypeAscii: UInt8 = 1 << 0
let charTypeAsciiSQ: UInt8 = 1 << 1
let charTypeSpace: UInt8 = 1 << 2
let charTypeSpaceExt: UInt8 = 1 << 3
let charTypeNum: UInt8 = 1 << 4
let charTypeComment: UInt8 = 1 << 5

let charTypeEOL: UInt8 = 1 << 0
let charTypeEOLExt: UInt8 = 1 << 1
let charTypeIDStart: UInt8 = 1 << 2
let charTypeIDNext: UInt8 = 1 << 3
let charTypeIDAscii: UInt8 = 1 << 4

let charTypeSign: UInt8 = 1 << 0
let charTypeDigit: UInt8 = 1 << 1
let charTypeNonZero: UInt8 = 1 << 2
let charTypeExp: UInt8 = 1 << 3
let charTypeDot: UInt8 = 1 << 4

@inline(__always)
func load16(_ p: UnsafeRawPointer) -> UInt16 {
    p.loadUnaligned(as: UInt16.self)
}

@inline(__always)
func load32(_ p: UnsafeRawPointer) -> UInt32 {
    p.loadUnaligned(as: UInt32.self)
}

@inline(__always)
func load64(_ p: UnsafeRawPointer) -> UInt64 {
    p.loadUnaligned(as: UInt64.self)
}

@inline(__always)
func load24(_ p: UnsafeRawPointer) -> UInt32 {
    let lo = UInt32(p.loadUnaligned(as: UInt16.self))
    let hi = UInt32(p.load(fromByteOffset: 2, as: UInt8.self))
    #if _endian(little)
    return lo | (hi << 16)
    #else
    return (lo << 16) | (hi << 8)
    #endif
}

@inline(__always)
func store16(_ p: UnsafeMutableRawPointer, _ v: UInt16) {
    p.storeBytes(of: v, as: UInt16.self)
}

@inline(__always)
func store32(_ p: UnsafeMutableRawPointer, _ v: UInt32) {
    p.storeBytes(of: v, as: UInt32.self)
}

@inline(__always)
func store64(_ p: UnsafeMutableRawPointer, _ v: UInt64) {
    p.storeBytes(of: v, as: UInt64.self)
}

@inline(__always)
func copy2(_ dst: UnsafeMutableRawPointer, _ src: UnsafeRawPointer) {
    store16(dst, load16(src))
}

@inline(__always)
func copy4(_ dst: UnsafeMutableRawPointer, _ src: UnsafeRawPointer) {
    store32(dst, load32(src))
}

@inline(__always)
func copy8(_ dst: UnsafeMutableRawPointer, _ src: UnsafeRawPointer) {
    store64(dst, load64(src))
}

@inline(__always)
func copy16(_ dst: UnsafeMutableRawPointer, _ src: UnsafeRawPointer) {
    let a = load64(src)
    let b = load64(src + 8)
    store64(dst, a)
    store64(dst + 8, b)
}

@inline(__always)
func moveForward(_ dst: BytePtr, _ src: BytePtr, _ count: Int) {
    var n = count &+ (count & 1)
    var d = dst
    var s = src
    if n == 16 {
        copy16(d, s)
        return
    }
    if n >= 8 {
        copy8(d, s)
        n &-= 8
        d += 8
        s += 8
    }
    if n >= 4 {
        copy4(d, s)
        n &-= 4
        d += 4
        s += 4
    }
    if n >= 2 {
        copy2(d, s)
    }
}

@inline(__always)
func pat16(_ a: UInt8, _ b: UInt8) -> UInt16 {
    UInt16(littleEndian: UInt16(a) | (UInt16(b) << 8))
}

@inline(__always)
func pat32(_ a: UInt8, _ b: UInt8, _ c: UInt8, _ d: UInt8) -> UInt32 {
    UInt32(littleEndian: UInt32(a) | (UInt32(b) << 8) | (UInt32(c) << 16) | (UInt32(d) << 24))
}

@inline(__always)
func pat64(_ a: UInt8, _ b: UInt8, _ c: UInt8, _ d: UInt8, _ e: UInt8, _ f: UInt8, _ g: UInt8, _ h: UInt8) -> UInt64 {
    let lo = UInt64(a) | (UInt64(b) << 8) | (UInt64(c) << 16) | (UInt64(d) << 24)
    let hi = UInt64(e) | (UInt64(f) << 8) | (UInt64(g) << 16) | (UInt64(h) << 24)
    return UInt64(littleEndian: lo | (hi << 32))
}

protocol CharacterTables {
    var tables: Tables { get }
    func type1(_ c: UInt8) -> UInt8
}

extension Tables: CharacterTables {
    @inline(__always)
    var tables: Tables { self }

    @inline(__always)
    func type1(_ c: UInt8) -> UInt8 {
        char1[Int(c)]
    }
}

struct CharacterBaseTables: CharacterTables {
    let tables: Tables

    @inline(__always)
    func type1(_ c: UInt8) -> UInt8 {
        // The address is the character plus the table, in that order and as integers, so that the
        // character's register becomes the base of the address and the table's register the
        // index. In the incremental reader the table's register is r13 on x86-64 Linux and macOS,
        // which as a base forces a displacement byte into the instruction, and an AMD processor
        // does not fuse a test that has both a displacement and an immediate with the jump that
        // follows it. That cost 4 to 7% on Zen 3. The other readers keep the pointer subscript:
        // their table is in another register, and there this form measured slower on AMD.
        UnsafePointer<UInt8>(bitPattern: UInt(c) &+ UInt(bitPattern: tables.base)).unsafelyUnwrapped.pointee
    }
}

@inline(__always)
func charIsSpace(_ t: some CharacterTables, _ c: UInt8) -> Bool {
    t.type1(c) & charTypeSpace != 0
}

@inline(__always)
func charIsSpaceExt(_ t: some CharacterTables, _ c: UInt8) -> Bool {
    t.type1(c) & charTypeSpaceExt != 0
}

@inline(__always)
func charIsNum(_ t: some CharacterTables, _ c: UInt8) -> Bool {
    t.type1(c) & charTypeNum != 0
}

@inline(__always)
func charIsAsciiSkip(_ t: some CharacterTables, _ c: UInt8) -> Bool {
    t.type1(c) & charTypeAscii != 0
}

@inline(__always)
func wordAsciiStops(_ word: UInt64) -> UInt64 {
    let ones: UInt64 = 0x0101_0101_0101_0101
    #if _endian(little)
    let bytes = word
    #else
    let bytes = word.byteSwapped
    #endif
    let quoteOrControl = (bytes ^ (ones &* 0x02)) &- (ones &* 0x21)
    let backslash = (bytes ^ (ones &* 0x5C)) &- ones
    return (bytes | quoteOrControl | backslash) & (ones &* 0x80)
}

@inline(__always)
func firstStop(_ stops: UInt64) -> Int {
    stops.trailingZeroBitCount >> 3
}

@inline(__always)
func wordQuotesAndBackslashes(_ word: UInt64) -> UInt64 {
    let ones: UInt64 = 0x0101_0101_0101_0101
    #if _endian(little)
    let bytes = word
    #else
    let bytes = word.byteSwapped
    #endif
    let quote = bytes ^ (ones &* 0x22)
    let backslash = bytes ^ (ones &* 0x5C)
    return (((quote &- ones) & ~quote) | ((backslash &- ones) & ~backslash)) & (ones &* 0x80)
}

@inline(__always)
func charIsAsciiSkipSQ(_ t: some CharacterTables, _ c: UInt8) -> Bool {
    t.type1(c) & charTypeAsciiSQ != 0
}

@inline(__always)
func charIsTrivia(_ t: some CharacterTables, _ c: UInt8) -> Bool {
    t.type1(c) & (charTypeSpaceExt | charTypeComment) != 0
}

@inline(__always)
func charIsEOL(_ t: Tables, _ c: UInt8) -> Bool {
    t.char2[Int(c)] & charTypeEOL != 0
}

@inline(__always)
func charIsEOLExt(_ t: Tables, _ c: UInt8) -> Bool {
    t.char2[Int(c)] & charTypeEOLExt != 0
}

@inline(__always)
func charIsIDStart(_ t: Tables, _ c: UInt8) -> Bool {
    t.char2[Int(c)] & charTypeIDStart != 0
}

@inline(__always)
func charIsIDNext(_ t: Tables, _ c: UInt8) -> Bool {
    t.char2[Int(c)] & charTypeIDNext != 0
}

@inline(__always)
func charIsIDAscii(_ t: Tables, _ c: UInt8) -> Bool {
    t.char2[Int(c)] & charTypeIDAscii != 0
}

@inline(__always)
func charIsNonZero(_ t: Tables, _ c: UInt8) -> Bool {
    t.char3[Int(c)] & charTypeNonZero != 0
}

@inline(__always)
func charIsDigit(_ t: Tables, _ c: UInt8) -> Bool {
    t.char3[Int(c)] & charTypeDigit != 0
}

@inline(__always)
func charIsExp(_ t: Tables, _ c: UInt8) -> Bool {
    t.char3[Int(c)] & charTypeExp != 0
}

@inline(__always)
func charIsFP(_ t: Tables, _ c: UInt8) -> Bool {
    t.char3[Int(c)] & (charTypeDot | charTypeExp) != 0
}

@inline(__always)
func charIsDigitOrFP(_ t: Tables, _ c: UInt8) -> Bool {
    t.char3[Int(c)] & (charTypeDigit | charTypeDot | charTypeExp) != 0
}

@inline(__always)
func charIsCtn(_ c: UInt8) -> Bool {
    (c & 0xDF) == 0x5B
}

@inline(__always)
func charToLower(_ c: UInt8) -> UInt8 {
    c | 0x20
}

@inline(__always)
func charIsHex(_ t: Tables, _ c: UInt8) -> Bool {
    t.hexConv[Int(c)] != 0xF0
}

@inline(__always)
func signLen(_ t: Tables, _ c: UInt8) -> Int {
    Int(t.char3[Int(c)] & charTypeSign)
}

@inline(__always)
func isUTF8BOM(_ cur: UnsafeRawPointer) -> Bool {
    load24(cur) == pat32(0xEF, 0xBB, 0xBF, 0)
}

@inline(__always)
func isUTF16BOM(_ cur: UnsafeRawPointer) -> Bool {
    let v = load16(cur)
    return v == pat16(0xFE, 0xFF) || v == pat16(0xFF, 0xFE)
}

@inline(__always)
func isUTF32BOM(_ cur: UnsafeRawPointer) -> Bool {
    let v = load32(cur)
    return v == pat32(0x00, 0x00, 0xFE, 0xFF) || v == pat32(0xFF, 0xFE, 0x00, 0x00)
}

@inline(__always)
func extEOLLen(_ cur: BytePtr) -> Int {
    if cur[0] < 0x80 { return 1 }
    if cur[1] == 0x80 && (cur[2] == 0xA8 || cur[2] == 0xA9) { return 3 }
    return 0
}

@inline(__always)
func extSpaceLen(_ cur: BytePtr) -> Int {
    if cur[0] < 0x80 {
        return 1
    } else if load16(cur) == pat16(0xC2, 0xA0) {
        return 2
    } else if load16(cur) == pat16(0xE2, 0x80) {
        if cur[2] >= 0x80 && cur[2] <= 0x8A { return 3 }
        if cur[2] == 0xA8 || cur[2] == 0xA9 || cur[2] == 0xAF { return 3 }
    } else {
        let uni = load24(cur)
        if uni == pat32(0xE1, 0x9A, 0x80, 0) ||
            uni == pat32(0xE2, 0x81, 0x9F, 0) ||
            uni == pat32(0xE3, 0x80, 0x80, 0) ||
            uni == pat32(0xEF, 0xBB, 0xBF, 0) { return 3 }
    }
    return 0
}

@inline(__always)
func hexLoad4(_ t: Tables, _ src: UnsafePointer<UInt8>, _ dst: inout UInt16) -> Bool {
    let table = t.hexConv
    let c0 = UInt16(table[Int(src[0])])
    let c1 = UInt16(table[Int(src[1])])
    let c2 = UInt16(table[Int(src[2])])
    let c3 = UInt16(table[Int(src[3])])
    let t0 = (c0 << 8) | c2
    let t1 = (c1 << 8) | c3
    dst = (t0 << 4) | t1
    return ((t0 | t1) & 0xF0F0) == 0
}

@inline(__always)
func hexLoad2(_ t: Tables, _ src: UnsafePointer<UInt8>, _ dst: inout UInt8) -> Bool {
    let table = t.hexConv
    let c0 = table[Int(src[0])]
    let c1 = table[Int(src[1])]
    dst = (c0 << 4) | c1
    return ((c0 | c1) & 0xF0) == 0
}

@inline(__always)
func isUTF8Seq1(_ uni: UInt32) -> Bool {
    uni & pat32(0x80, 0x00, 0x00, 0x00) == 0
}

@inline(__always)
func isUTF8Seq2(_ uni: UInt32) -> Bool {
    (uni & pat32(0xE0, 0xC0, 0x00, 0x00)) == pat32(0xC0, 0x80, 0x00, 0x00) &&
        (uni & pat32(0x1E, 0x00, 0x00, 0x00)) != 0
}

@inline(__always)
func isUTF8Seq3(_ uni: UInt32) -> Bool {
    if (uni & pat32(0xF0, 0xC0, 0xC0, 0x00)) != pat32(0xE0, 0x80, 0x80, 0x00) { return false }
    let tmp = uni & pat32(0x0F, 0x20, 0x00, 0x00)
    return tmp != 0 && tmp != pat32(0x0D, 0x20, 0x00, 0x00)
}

@inline(__always)
func isUTF8Seq4(_ uni: UInt32) -> Bool {
    if (uni & pat32(0xF8, 0xC0, 0xC0, 0xC0)) != pat32(0xF0, 0x80, 0x80, 0x80) { return false }
    let tmp = uni & pat32(0x07, 0x30, 0x00, 0x00)
    return tmp != 0 &&
        ((tmp & pat32(0x04, 0x00, 0x00, 0x00)) == 0 || (tmp & pat32(0x03, 0x30, 0x00, 0x00)) == 0)
}

@inline(__always)
func pow10TableGetSig(_ t: Tables, _ exp10: Int, _ hi: inout UInt64, _ lo: inout UInt64) {
    let zero = UnsafeRawPointer(t.pow10Sig) - pow10SigTableMinExp &* 16
    let entry = zero + exp10 &* 16
    hi = entry.load(as: UInt64.self)
    lo = entry.load(fromByteOffset: 8, as: UInt64.self)
}

@inline(__always)
func pow10TableGetExp(_ exp10: Int) -> Int {
    (exp10 &* 217706 &- 4128768) >> 16
}

@inline(__always)
func u128Mul(_ a: UInt64, _ b: UInt64) -> (hi: UInt64, lo: UInt64) {
    let r = a.multipliedFullWidth(by: b)
    return (r.high, r.low)
}

@inline(__always)
func u128MulAdd(_ a: UInt64, _ b: UInt64, _ c: UInt64) -> (hi: UInt64, lo: UInt64) {
    let r = a.multipliedFullWidth(by: b)
    let s = r.low.addingReportingOverflow(c)
    return (r.high &+ bit(s.overflow), s.partialValue)
}

@inline(__always)
func bit(_ flag: Bool) -> UInt64 {
    // `flag ? 1 : 0` is control flow, and LLVM sometimes keeps it as a branch that mispredicts on
    // random data such as rounding bits. Reinterpreting the Bool's byte is always branch-free.
    UInt64(unsafeBitCast(flag, to: UInt8.self))
}

@inline(__always)
func select<T: FixedWidthInteger>(_ flag: Bool, _ a: T, _ b: T) -> T {
    // `flag ? a : b` is control flow, and the optimizer sinks the operands into its arms, which
    // leaves a branch where a C compiler emits a conditional move. On x86-64 that branch
    // mispredicts on data such as trailing zeros and rounding bits. Using both operands in one
    // expression keeps them unconditional, and LLVM folds the mask back into a select.
    let mask = 0 &- T(truncatingIfNeeded: bit(flag))
    return b ^ ((a ^ b) & mask)
}

@inline(__always)
func ptrAddr(_ p: BytePtr) -> UInt {
    UInt(bitPattern: p)
}

@inline(__always)
func sizeAlignUp(_ size: Int, _ align: Int) -> Int {
    if align & (align &- 1) == 0 {
        return (size &+ (align &- 1)) & ~(align &- 1)
    } else {
        return size &+ align &- Int(bitPattern: UInt(bitPattern: size &+ align &- 1) % UInt(bitPattern: align)) &- 1
    }
}

@inline(__always)
func sizeAlignDown(_ size: Int, _ align: Int) -> Int {
    if align & (align &- 1) == 0 {
        return size & ~(align &- 1)
    } else {
        return size &- Int(bitPattern: UInt(bitPattern: size) % UInt(bitPattern: align))
    }
}

@inlinable @inline(__always)
func bytesEqual(_ lhs: UnsafeRawPointer, _ rhs: UnsafeRawPointer, _ count: Int) -> Bool {
    // yyjson always calls memcmp here. Object keys are short, so comparing up to 16 bytes with two
    // overlapping loads avoids the library call on the key lookup paths.
    if count > 16 { return memcmp(lhs, rhs, count) == 0 }
    if count >= 8 {
        let tail = count &- 8
        let head = lhs.loadUnaligned(as: UInt64.self) ^ rhs.loadUnaligned(as: UInt64.self)
        return head | (lhs.loadUnaligned(fromByteOffset: tail, as: UInt64.self) ^ rhs.loadUnaligned(fromByteOffset: tail, as: UInt64.self)) == 0
    }
    if count >= 4 {
        let tail = count &- 4
        let head = lhs.loadUnaligned(as: UInt32.self) ^ rhs.loadUnaligned(as: UInt32.self)
        return head | (lhs.loadUnaligned(fromByteOffset: tail, as: UInt32.self) ^ rhs.loadUnaligned(fromByteOffset: tail, as: UInt32.self)) == 0
    }
    if count >= 2 {
        let tail = count &- 2
        let head = lhs.loadUnaligned(as: UInt16.self) ^ rhs.loadUnaligned(as: UInt16.self)
        return head | (lhs.loadUnaligned(fromByteOffset: tail, as: UInt16.self) ^ rhs.loadUnaligned(fromByteOffset: tail, as: UInt16.self)) == 0
    }
    return count == 0 || lhs.load(as: UInt8.self) == rhs.load(as: UInt8.self)
}

@inlinable @inline(__always)
func copyBytes(_ dst: UnsafeMutableRawPointer, _ src: UnsafeRawPointer, _ count: Int) {
    // yyjson always calls memcpy here. Copied strings are often short keys, so up to 16 bytes are
    // moved with two overlapping loads and stores instead of a library call.
    if count > 16 {
        memcpy(dst, src, count)
    } else if count >= 8 {
        let tail = count &- 8
        let head = src.loadUnaligned(as: UInt64.self)
        dst.storeBytes(of: src.loadUnaligned(fromByteOffset: tail, as: UInt64.self), toByteOffset: tail, as: UInt64.self)
        dst.storeBytes(of: head, as: UInt64.self)
    } else if count >= 4 {
        let tail = count &- 4
        let head = src.loadUnaligned(as: UInt32.self)
        dst.storeBytes(of: src.loadUnaligned(fromByteOffset: tail, as: UInt32.self), toByteOffset: tail, as: UInt32.self)
        dst.storeBytes(of: head, as: UInt32.self)
    } else if count >= 2 {
        let tail = count &- 2
        let head = src.loadUnaligned(as: UInt16.self)
        dst.storeBytes(of: src.loadUnaligned(fromByteOffset: tail, as: UInt16.self), toByteOffset: tail, as: UInt16.self)
        dst.storeBytes(of: head, as: UInt16.self)
    } else if count == 1 {
        dst.storeBytes(of: src.load(as: UInt8.self), as: UInt8.self)
    }
}
