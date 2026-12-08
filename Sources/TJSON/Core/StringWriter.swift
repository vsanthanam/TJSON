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

private let charEncCpy1: UInt8 = 0
private let charEncErr1: UInt8 = 1
private let charEncEscA: UInt8 = 2
private let charEncEsc1: UInt8 = 3
private let charEncCpy2: UInt8 = 4
private let charEncEsc2: UInt8 = 5
private let charEncCpy3: UInt8 = 6
private let charEncEsc3: UInt8 = 7
private let charEncCpy4: UInt8 = 8
private let charEncEsc4: UInt8 = 9

@inline(__always)
func hexTableWithFlag(_ t: Tables, _ flg: UInt32) -> UnsafePointer<UInt8> {
    _slowPath(flg & wfLowercaseHex != 0) ? t.escHexCharLower : t.escHexChar
}

@inline(__always)
func encTableWithFlag(_ t: Tables, _ flg: UInt32) -> UnsafePointer<UInt8> {
    if _slowPath(flg & wfEscapeUnicode != 0) {
        if _slowPath(flg & wfEscapeSlashes != 0) {
            return t.encEscSlash
        } else {
            return t.encEsc
        }
    } else {
        if _slowPath(flg & wfEscapeSlashes != 0) {
            return t.encCpySlash
        } else {
            return t.encCpy
        }
    }
}

@inline(__always)
func writeRaw(_ cur: BytePtr, _ raw: UnsafePointer<UInt8>, _ rawLen: Int) -> BytePtr {
    memcpy(cur, raw, rawLen)
    return cur + rawLen
}

@inline(__always)
func writeStrNoEsc(_ cur: BytePtr, _ str: UnsafePointer<UInt8>, _ strLen: Int) -> BytePtr {
    var cur = cur
    var str = str
    var strLen = strLen
    cur.pointee = 0x22
    cur += 1
    while strLen >= 16 {
        copy16(cur, str)
        cur += 16
        str += 16
        strLen &-= 16
    }
    if strLen >= 8 {
        copy8(cur, str)
        copy8(cur + (strLen &- 8), str + (strLen &- 8))
    } else if strLen >= 4 {
        copy4(cur, str)
        copy4(cur + (strLen &- 4), str + (strLen &- 4))
    } else if strLen >= 2 {
        copy2(cur, str)
        copy2(cur + (strLen &- 2), str + (strLen &- 2))
    } else if strLen != 0 {
        cur.pointee = str.pointee
    }
    cur += strLen
    cur.pointee = 0x22
    return cur + 1
}

private enum WriteStrState {
    case copyAscii
    case copyUTF8
    case errOne
    case errCpy
    case errEsc
}

@_transparent
func writeStr(
    _ cur: BytePtr,
    _ esc: Bool,
    _ inv: Bool,
    _ str: UnsafePointer<UInt8>,
    _ strLen: Int,
    _ enc: UnsafePointer<UInt8>,
    _ hex: UnsafePointer<UInt8>,
    _ single: UnsafePointer<UInt8>
) -> BytePtr? {
    let pre = pat32(0x5C, 0x75, 0x30, 0x30)
    let pre2 = pat16(0x5C, 0x75)
    var cur = cur
    var src = str
    let end = str + strLen
    var st = WriteStrState.copyAscii
    cur.pointee = 0x22
    cur += 1

    fsm: while true {
        switch st {
        case .copyAscii:
            // yyjson advances `src` and `cur` by a different constant at each early exit. Written
            // that way here, every `src + k` stays live on the hot path and AArch64 turns the
            // sixteen byte loads into write-back loads. The exits record the offset instead and
            // the pointers advance once after the scan.
            #if WRITE_STR_BOTTOM_TEST
            if end - src >= 16 { repeat {
                var stop = 0
                scan: do {
                    if _slowPath(enc[Int(src[0])] != 0) { break scan }
                    if _slowPath(enc[Int(src[1])] != 0) { cur.pointee = src.pointee; stop = 1; break scan }
                    if _slowPath(enc[Int(src[2])] != 0) { copy2(cur, src); stop = 2; break scan }
                    if _slowPath(enc[Int(src[3])] != 0) { copy2(cur, src); cur[2] = src[2]; stop = 3; break scan }
                    if _slowPath(enc[Int(src[4])] != 0) { copy4(cur, src); stop = 4; break scan }
                    if _slowPath(enc[Int(src[5])] != 0) { copy4(cur, src); cur[4] = src[4]; stop = 5; break scan }
                    if _slowPath(enc[Int(src[6])] != 0) { copy4(cur, src); copy2(cur + 4, src + 4); stop = 6; break scan }
                    if _slowPath(enc[Int(src[7])] != 0) { copy4(cur, src); copy4(cur + 3, src + 3); stop = 7; break scan }
                    if _slowPath(enc[Int(src[8])] != 0) { copy8(cur, src); stop = 8; break scan }
                    if _slowPath(enc[Int(src[9])] != 0) { copy8(cur, src); cur[8] = src[8]; stop = 9; break scan }
                    if _slowPath(enc[Int(src[10])] != 0) { copy8(cur, src); copy2(cur + 8, src + 8); stop = 10; break scan }
                    if _slowPath(enc[Int(src[11])] != 0) { copy8(cur, src); copy4(cur + 7, src + 7); stop = 11; break scan }
                    if _slowPath(enc[Int(src[12])] != 0) { copy8(cur, src); copy4(cur + 8, src + 8); stop = 12; break scan }
                    if _slowPath(enc[Int(src[13])] != 0) { copy8(cur, src); copy8(cur + 5, src + 5); stop = 13; break scan }
                    if _slowPath(enc[Int(src[14])] != 0) { copy8(cur, src); copy8(cur + 6, src + 6); stop = 14; break scan }
                    if _slowPath(enc[Int(src[15])] != 0) { copy8(cur, src); copy8(cur + 7, src + 7); stop = 15; break scan }
                    copy16(cur, src)
                    cur += 16
                    src += 16
                    continue
                }
                cur += stop
                src += stop
                st = .copyUTF8
                continue fsm
            } while end - src >= 16 }
            #else
            while end - src >= 16 {
                var stop = 0
                scan: do {
                    if _slowPath(enc[Int(src[0])] != 0) { break scan }
                    if _slowPath(enc[Int(src[1])] != 0) { cur.pointee = src.pointee; stop = 1; break scan }
                    if _slowPath(enc[Int(src[2])] != 0) { copy2(cur, src); stop = 2; break scan }
                    if _slowPath(enc[Int(src[3])] != 0) { copy2(cur, src); cur[2] = src[2]; stop = 3; break scan }
                    if _slowPath(enc[Int(src[4])] != 0) { copy4(cur, src); stop = 4; break scan }
                    if _slowPath(enc[Int(src[5])] != 0) { copy4(cur, src); cur[4] = src[4]; stop = 5; break scan }
                    if _slowPath(enc[Int(src[6])] != 0) { copy4(cur, src); copy2(cur + 4, src + 4); stop = 6; break scan }
                    if _slowPath(enc[Int(src[7])] != 0) { copy4(cur, src); copy4(cur + 3, src + 3); stop = 7; break scan }
                    if _slowPath(enc[Int(src[8])] != 0) { copy8(cur, src); stop = 8; break scan }
                    if _slowPath(enc[Int(src[9])] != 0) { copy8(cur, src); cur[8] = src[8]; stop = 9; break scan }
                    if _slowPath(enc[Int(src[10])] != 0) { copy8(cur, src); copy2(cur + 8, src + 8); stop = 10; break scan }
                    if _slowPath(enc[Int(src[11])] != 0) { copy8(cur, src); copy4(cur + 7, src + 7); stop = 11; break scan }
                    if _slowPath(enc[Int(src[12])] != 0) { copy8(cur, src); copy4(cur + 8, src + 8); stop = 12; break scan }
                    if _slowPath(enc[Int(src[13])] != 0) { copy8(cur, src); copy8(cur + 5, src + 5); stop = 13; break scan }
                    if _slowPath(enc[Int(src[14])] != 0) { copy8(cur, src); copy8(cur + 6, src + 6); stop = 14; break scan }
                    if _slowPath(enc[Int(src[15])] != 0) { copy8(cur, src); copy8(cur + 7, src + 7); stop = 15; break scan }
                    copy16(cur, src)
                    cur += 16
                    src += 16
                    continue
                }
                cur += stop
                src += stop
                st = .copyUTF8
                continue fsm
            }
            #endif
            // Two forms of yyjson's four-byte scan. AArch64 gets one 32-bit load with the bytes
            // taken from the register, because with four byte loads the compiler indexes the loop
            // and spends two extra adds per pass there. On x86-64 the byte loads are what
            // measured faster on Zen 4 and Zen 5, so that form stays as yyjson has it.
            #if !(arch(arm64) || arch(arm64_32))
            while end - src >= 4 {
                var stop = 0
                scan: do {
                    if _slowPath(enc[Int(src[0])] != 0) { break scan }
                    if _slowPath(enc[Int(src[1])] != 0) { cur.pointee = src.pointee; stop = 1; break scan }
                    if _slowPath(enc[Int(src[2])] != 0) { copy2(cur, src); stop = 2; break scan }
                    if _slowPath(enc[Int(src[3])] != 0) { copy2(cur, src); cur[2] = src[2]; stop = 3; break scan }
                    copy4(cur, src)
                    cur += 4
                    src += 4
                    continue
                }
                cur += stop
                src += stop
                st = .copyUTF8
                continue fsm
            }
            #else
            while end - src >= 4 {
                let raw = load32(src)
                let word = UInt32(littleEndian: raw)
                var stop = 0
                scan: do {
                    if _slowPath(enc[Int(word & 0xFF)] != 0) { break scan }
                    if _slowPath(enc[Int((word >> 8) & 0xFF)] != 0) { cur.pointee = src.pointee; stop = 1; break scan }
                    if _slowPath(enc[Int((word >> 16) & 0xFF)] != 0) { copy2(cur, src); stop = 2; break scan }
                    if _slowPath(enc[Int(word >> 24)] != 0) { copy2(cur, src); cur[2] = src[2]; stop = 3; break scan }
                    store32(cur, raw)
                    cur += 4
                    src += 4
                    continue
                }
                cur += stop
                src += stop
                st = .copyUTF8
                continue fsm
            }
            #endif
            while src < end {
                if _slowPath(enc[Int(src[0])] != 0) { st = .copyUTF8; continue fsm }
                cur.pointee = src.pointee
                cur += 1
                src += 1
            }
            cur.pointee = 0x22
            return cur + 1

        case .copyUTF8:
            if _slowPath(end - src < 4) {
                if end == src {
                    cur.pointee = 0x22
                    return cur + 1
                }
                if end - src < Int(enc[Int(src.pointee)] / 2) {
                    st = .errOne
                    continue fsm
                }
            }
            switch enc[Int(src.pointee)] {
            case charEncCpy1:
                cur.pointee = src.pointee
                cur += 1
                src += 1
                st = .copyAscii
                continue fsm
            case charEncCpy2:
                let uni = UInt32(load16(src))
                if _slowPath(!isUTF8Seq2(uni)) { st = .errCpy; continue fsm }
                // In this case and the ones below the pointers advance before the output is
                // stored. When each case ends with its own `cur += n; src += m`, the optimizer
                // merges those additions into the block they all jump to and feeds them the
                // constants through registers, which costs every multi-byte character.
                let out = cur
                cur += 2
                src += 2
                store16(out, UInt16(truncatingIfNeeded: uni))
                continue fsm
            case charEncCpy3:
                let out = cur
                if _fastPath(end - src >= 4) {
                    let uni = load32(src)
                    if _slowPath(!isUTF8Seq3(uni)) { st = .errCpy; continue fsm }
                    cur += 3
                    src += 3
                    store32(out, uni)
                } else {
                    let uni = load24(src)
                    if _slowPath(!isUTF8Seq3(uni)) { st = .errCpy; continue fsm }
                    cur += 3
                    src += 3
                    store32(out, uni)
                }
                continue fsm
            case charEncCpy4:
                let uni = load32(src)
                if _slowPath(!isUTF8Seq4(uni)) { st = .errCpy; continue fsm }
                let out = cur
                cur += 4
                src += 4
                store32(out, uni)
                continue fsm
            case charEncEscA:
                copy2(cur, single + Int(src.pointee) &* 2)
                cur += 2
                src += 1
                st = .copyAscii
                continue fsm
            case charEncEsc1:
                let out = cur
                let byte = Int(src.pointee)
                cur += 6
                src += 1
                store32(out, pre)
                copy2(out + 4, hex + byte &* 2)
                continue fsm
            case charEncEsc2:
                let v4 = UInt32(load16(src))
                if _slowPath(!isUTF8Seq2(v4)) { st = .errEsc; continue fsm }
                let u = (UInt16(src[0] & 0x1F) << 6) | UInt16(src[1] & 0x3F)
                let out = cur
                cur += 6
                src += 2
                store16(out, pre2)
                copy2(out + 2, hex + Int(u >> 8) &* 2)
                copy2(out + 4, hex + Int(u & 0xFF) &* 2)
                continue fsm
            case charEncEsc3:
                let v = load24(src)
                if _slowPath(!isUTF8Seq3(v)) { st = .errEsc; continue fsm }
                let u = (UInt16(src[0] & 0x0F) << 12) | (UInt16(src[1] & 0x3F) << 6) | UInt16(src[2] & 0x3F)
                let out = cur
                cur += 6
                src += 3
                store16(out, pre2)
                copy2(out + 2, hex + Int(u >> 8) &* 2)
                copy2(out + 4, hex + Int(u & 0xFF) &* 2)
                continue fsm
            case charEncEsc4:
                let v = load32(src)
                if _slowPath(!isUTF8Seq4(v)) { st = .errEsc; continue fsm }
                var u = (UInt32(src[0] & 0x07) << 18) | (UInt32(src[1] & 0x3F) << 12) | (UInt32(src[2] & 0x3F) << 6) | UInt32(src[3] & 0x3F)
                u &-= 0x10000
                let hi = (u >> 10) &+ 0xD800
                let lo = (u & 0x3FF) &+ 0xDC00
                let out = cur
                cur += 12
                src += 4
                store16(out, pre2)
                copy2(out + 2, hex + Int((hi >> 8) & 0xFF) &* 2)
                copy2(out + 4, hex + Int(hi & 0xFF) &* 2)
                store16(out + 6, pre2)
                copy2(out + 8, hex + Int((lo >> 8) & 0xFF) &* 2)
                copy2(out + 10, hex + Int(lo & 0xFF) &* 2)
                continue fsm
            case charEncErr1:
                st = .errOne
                continue fsm
            default:
                cur.pointee = 0x22
                return cur + 1
            }

        case .errOne:
            st = esc ? .errEsc : .errCpy
            continue fsm

        case .errCpy:
            if !inv { return nil }
            cur.pointee = src.pointee
            cur += 1
            src += 1
            st = .copyUTF8
            continue fsm

        case .errEsc:
            if !inv { return nil }
            store16(cur, pre2)
            copy2(cur + 2, hex + 0xFF &* 2)
            copy2(cur + 4, hex + 0xFD &* 2)
            cur += 6
            src += 1
            st = .copyUTF8
            continue fsm
        }
    }
}

@inline(__always)
func writeNull(_ cur: BytePtr) -> BytePtr {
    store64(cur, pat64(0x6E, 0x75, 0x6C, 0x6C, 0x2C, 0x0A, 0, 0))
    return cur + 4
}

@inline(__always)
func writeBool(_ cur: BytePtr, _ val: Bool) -> BytePtr {
    let v0 = pat64(0x66, 0x61, 0x6C, 0x73, 0x65, 0x2C, 0x0A, 0)
    let v1 = pat64(0x74, 0x72, 0x75, 0x65, 0x2C, 0x0A, 0, 0)
    store64(cur, val ? v1 : v0)
    return cur + (val ? 4 : 5)
}

@inline(__always)
func writeIndent(_ cur: BytePtr, _ level: Int, _ spaces: Int, _ tabs: Bool) -> BytePtr {
    var cur = cur
    var level = level
    if _fastPath(!tabs) {
        while level > 0 {
            level &-= 1
            store32(cur, 0x2020_2020)
            cur += spaces
        }
    } else if level != 0 {
        while level > 4 {
            store32(cur, 0x0909_0909)
            cur += 4
            level &-= 4
        }
        store32(cur, 0x0909_0909)
        cur += level
    }
    return cur
}

@inline(__always)
func writeIndentExact(_ cur: BytePtr, _ len: Int) -> BytePtr {
    let end = cur + len
    var p = cur
    repeat {
        store64(p, 0x2020_2020_2020_2020)
        store64(p + 8, 0x2020_2020_2020_2020)
        p += 16
    } while p + 16 <= end
    store64(end - 16, 0x2020_2020_2020_2020)
    store64(end - 8, 0x2020_2020_2020_2020)
    return end
}
