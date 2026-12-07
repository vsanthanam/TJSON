private enum StrState {
    case skipAscii
    case skipAsciiEnd
    case skipUTF8
    case copyEscape
    case copyAscii
    case copyUTF8
    case copyAsciiStop1
}

@inline(__always)
private func storeLead2(_ dst: BytePtr, _ uni: UInt32) {
    #if _endian(little)
    store16(dst, UInt16(truncatingIfNeeded: uni))
    #else
    store16(dst, UInt16(truncatingIfNeeded: uni >> 16))
    #endif
}

@_transparent
func readUniEsc(_ t: Tables, _ srcPtr: inout BytePtr, _ dstPtr: inout BytePtr, _ msg: inout Msg) -> Bool {
    var src = srcPtr
    var dst = dstPtr
    var hi: UInt16 = 0
    var lo: UInt16 = 0

    src += 2
    if _slowPath(!hexLoad4(t, src, &hi)) {
        msg = .invalidEscapedSequence
        srcPtr = src - 2
        return false
    }
    src += 4
    if _fastPath((hi & 0xF800) != 0xD800) {
        if hi >= 0x800 {
            dst[0] = UInt8(truncatingIfNeeded: 0xE0 | (hi >> 12))
            dst[1] = UInt8(truncatingIfNeeded: 0x80 | ((hi >> 6) & 0x3F))
            dst[2] = UInt8(truncatingIfNeeded: 0x80 | (hi & 0x3F))
            dst += 3
        } else if hi >= 0x80 {
            dst[0] = UInt8(truncatingIfNeeded: 0xC0 | (hi >> 6))
            dst[1] = UInt8(truncatingIfNeeded: 0x80 | (hi & 0x3F))
            dst += 2
        } else {
            dst[0] = UInt8(truncatingIfNeeded: hi)
            dst += 1
        }
    } else {
        if _slowPath((hi & 0xFC00) != 0xD800) {
            msg = .invalidHighSurrogate
            srcPtr = src - 6
            return false
        }
        if _slowPath(load16(src) != pat16(0x5C, 0x75)) {
            msg = .noLowSurrogate
            srcPtr = src - 6
            return false
        }
        if _slowPath(!hexLoad4(t, src + 2, &lo)) {
            msg = .invalidEscape
            srcPtr = src - 6
            return false
        }
        if _slowPath((lo & 0xFC00) != 0xDC00) {
            msg = .invalidLowSurrogate
            srcPtr = src - 6
            return false
        }
        let uni = (((UInt32(hi) &- 0xD800) << 10) | (UInt32(lo) &- 0xDC00)) &+ 0x10000
        dst[0] = UInt8(truncatingIfNeeded: 0xF0 | (uni >> 18))
        dst[1] = UInt8(truncatingIfNeeded: 0x80 | ((uni >> 12) & 0x3F))
        dst[2] = UInt8(truncatingIfNeeded: 0x80 | ((uni >> 6) & 0x3F))
        dst[3] = UInt8(truncatingIfNeeded: 0x80 | (uni & 0x3F))
        dst += 4
        src += 6
    }
    srcPtr = src
    dstPtr = dst
    return true
}

@inline(never)
func skipPlainWords(_ ptr: BytePtr, _ eof: BytePtr) -> BytePtr {
    var src = ptr
    while src + 8 <= eof {
        let stops = wordAsciiStops(load64(src))
        if stops != 0 { return src + firstStop(stops) }
        src += 8
    }
    return src
}

@inline(never)
func copyPlainWords(_ dst: BytePtr, _ src: BytePtr, _ eof: BytePtr) -> Int {
    var count = 0
    while src + count + 8 <= eof {
        let word = load64(src + count)
        let stops = wordAsciiStops(word)
        if stops != 0 {
            let end = count + firstStop(stops)
            // yyjson moves the bytes before a stop two at a time, so after an odd
            // number of them the stop itself is moved too. An in-place read leaves
            // that byte in the caller's buffer, and it is left there here as well.
            let moved = end + (end & 1)
            while count < moved {
                dst[count] = src[count]
                count += 1
            }
            return end
        }
        store64(dst + count, word)
        count += 8
    }
    return count
}

@_transparent
func readStrOpt(
    _ t: some CharacterTables,
    _ quo: UInt8,
    _ ptr: inout BytePtr,
    _ eof: BytePtr,
    _ flg: UInt32,
    _ val: ValPtr,
    _ msg: inout Msg,
    _ con: UnsafeMutablePointer<BytePtr?>?
) -> Bool {
    let hdr = ptr + 1
    var src = hdr
    var dst = hdr
    var hasDst = false
    var st = StrState.skipAscii

    if let con, let resume = con[0] {
        src = resume
        if let resumeDst = con[1] {
            dst = resumeDst
            hasDst = true
            st = .copyAscii
        }
    }

    while true {
        switch st {
        case .skipAscii:
            if quo == 0x22 {
                if _slowPath(!charIsAsciiSkip(t, src[0])) { st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkip(t, src[1])) { src += 1; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkip(t, src[2])) { src += 2; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkip(t, src[3])) { src += 3; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkip(t, src[4])) { src += 4; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkip(t, src[5])) { src += 5; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkip(t, src[6])) { src += 6; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkip(t, src[7])) { src += 7; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkip(t, src[8])) { src += 8; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkip(t, src[9])) { src += 9; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkip(t, src[10])) { src += 10; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkip(t, src[11])) { src += 11; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkip(t, src[12])) { src += 12; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkip(t, src[13])) { src += 13; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkip(t, src[14])) { src += 14; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkip(t, src[15])) { src += 15; st = .skipAsciiEnd; continue }
                if con == nil, src - hdr >= 32 {
                    // yyjson goes on sixteen bytes at a time, one test a byte. After
                    // forty-eight plain bytes the readers of a whole document test eight
                    // at once, out of line, up to the first byte that is not plain or to
                    // the end of the input, and the tests above take over from there.
                    src = skipPlainWords(src + 16, eof)
                    st = .skipAscii
                    continue
                }
                src += 16
                st = .skipAscii
                continue
            } else {
                if _slowPath(!charIsAsciiSkipSQ(t, src[0])) { st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[1])) { src += 1; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[2])) { src += 2; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[3])) { src += 3; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[4])) { src += 4; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[5])) { src += 5; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[6])) { src += 6; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[7])) { src += 7; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[8])) { src += 8; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[9])) { src += 9; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[10])) { src += 10; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[11])) { src += 11; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[12])) { src += 12; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[13])) { src += 13; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[14])) { src += 14; st = .skipAsciiEnd; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[15])) { src += 15; st = .skipAsciiEnd; continue }
                src += 16
                st = .skipAscii
                continue
            }
        case .skipAsciiEnd:
            if _fastPath(src.pointee == quo) {
                val.pointee.tag = (UInt64(truncatingIfNeeded: src - hdr) << tagBit) | UInt64(typeStr) |
                    (quo == 0x22 ? UInt64(subtypeNoEsc) : 0)
                val.str = UnsafePointer(hdr)
                src.pointee = 0
                ptr = src + 1
                if let con {
                    con[0] = nil
                    con[1] = nil
                }
                return true
            }
            fallthrough
        case .skipUTF8:
            if src.pointee & 0x80 != 0 {
                let pos = src
                var uni = load32(src)
                while isUTF8Seq3(uni) {
                    src += 3
                    uni = load32(src)
                }
                if isUTF8Seq1(uni) { st = .skipAscii; continue }
                while isUTF8Seq2(uni) {
                    src += 2
                    uni = load32(src)
                }
                while isUTF8Seq4(uni) {
                    src += 4
                    uni = load32(src)
                }
                if _slowPath(pos == src) {
                    if flg & rfAllowInvalidUnicode == 0 {
                        msg = .invalidUTF8
                        ptr = src
                        if let con {
                            con[0] = src
                            con[1] = hasDst ? dst : nil
                        }
                        return false
                    }
                    dst = src
                    hasDst = true
                    st = .copyUTF8
                    continue
                }
                st = .skipAscii
                continue
            }
            dst = src
            hasDst = true
            fallthrough
        case .copyEscape:
            if _fastPath(src.pointee == 0x5C) {
                src += 1
                var err = Msg.none
                var errPos = src
                switch src.pointee {
                case 0x22: dst.pointee = 0x22; dst += 1; src += 1
                case 0x5C: dst.pointee = 0x5C; dst += 1; src += 1
                case 0x2F: dst.pointee = 0x2F; dst += 1; src += 1
                case 0x62: dst.pointee = 0x08; dst += 1; src += 1
                case 0x66: dst.pointee = 0x0C; dst += 1; src += 1
                case 0x6E: dst.pointee = 0x0A; dst += 1; src += 1
                case 0x72: dst.pointee = 0x0D; dst += 1; src += 1
                case 0x74: dst.pointee = 0x09; dst += 1; src += 1
                case 0x75:
                    src -= 1
                    if !readUniEsc(t.tables, &src, &dst, &err) {
                        errPos = src
                    }
                default:
                    if _slowPath(flg & rfAllowExtEscape != 0) {
                        switch src.pointee {
                        case 0x27: dst.pointee = 0x27; dst += 1; src += 1
                        case 0x61: dst.pointee = 0x07; dst += 1; src += 1
                        case 0x76: dst.pointee = 0x0B; dst += 1; src += 1
                        case 0x3F: dst.pointee = 0x3F; dst += 1; src += 1
                        case 0x65: dst.pointee = 0x1B; dst += 1; src += 1
                        case 0x30:
                            if !charIsDigit(t.tables, src[1]) {
                                dst.pointee = 0
                                dst += 1
                                src += 1
                            } else {
                                err = .octalEscape
                                errPos = src - 1
                            }
                        case 0x31 ... 0x39:
                            err = .invalidNumberEscape
                            errPos = src - 1
                        case 0x78:
                            var c: UInt8 = 0
                            if hexLoad2(t.tables, src + 1, &c) {
                                src += 3
                                if c <= 0x7F {
                                    dst.pointee = c
                                    dst += 1
                                } else {
                                    dst[0] = 0xC0 | (c >> 6)
                                    dst[1] = 0x80 | (c & 0x3F)
                                    dst += 2
                                }
                            } else {
                                err = .invalidHexEscape
                                errPos = src - 1
                            }
                        case 0x0A:
                            src += 1
                        case 0x0D:
                            src += 1
                            src += src.pointee == 0x0A ? 1 : 0
                        case 0xE2:
                            if (src[1] == 0x80 && src[2] == 0xA8) || (src[1] == 0x80 && src[2] == 0xA9) {
                                src += 3
                            }
                        default:
                            break
                        }
                    } else if quo == 0x27 && src.pointee == 0x27 {
                        dst.pointee = 0x27
                        dst += 1
                        src += 1
                    } else {
                        err = .invalidEscapedSequence
                        errPos = src - 1
                    }
                }
                if _slowPath(err != .none) {
                    msg = err
                    ptr = errPos
                    if let con {
                        con[0] = errPos
                        con[1] = dst
                    }
                    return false
                }
            } else if _fastPath(src.pointee == quo) {
                val.pointee.tag = (UInt64(truncatingIfNeeded: dst - hdr) << tagBit) | UInt64(typeStr)
                val.str = UnsafePointer(hdr)
                dst.pointee = 0
                ptr = src + 1
                if let con {
                    con[0] = nil
                    con[1] = nil
                }
                return true
            } else {
                if flg & rfAllowInvalidUnicode == 0 && (flg & rfAllowUnescapedCtrl == 0 || charIsEOL(t.tables, src.pointee)) {
                    msg = .unexpectedControl
                    ptr = src
                    if let con {
                        con[0] = src
                        con[1] = dst
                    }
                    return false
                }
                if !(src < eof) {
                    msg = .unclosedString
                    ptr = src
                    if let con {
                        con[0] = src
                        con[1] = dst
                    }
                    return false
                }
                dst.pointee = src.pointee
                dst += 1
                src += 1
            }
            fallthrough
        case .copyAscii:
            if quo == 0x22 {
                if _slowPath(!charIsAsciiSkip(t, src[0])) { st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkip(t, src[1])) { moveForward(dst, src, 1); dst += 1; src += 1; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkip(t, src[2])) { moveForward(dst, src, 2); dst += 2; src += 2; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkip(t, src[3])) { moveForward(dst, src, 3); dst += 3; src += 3; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkip(t, src[4])) { moveForward(dst, src, 4); dst += 4; src += 4; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkip(t, src[5])) { moveForward(dst, src, 5); dst += 5; src += 5; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkip(t, src[6])) { moveForward(dst, src, 6); dst += 6; src += 6; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkip(t, src[7])) { moveForward(dst, src, 7); dst += 7; src += 7; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkip(t, src[8])) { moveForward(dst, src, 8); dst += 8; src += 8; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkip(t, src[9])) { moveForward(dst, src, 9); dst += 9; src += 9; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkip(t, src[10])) { moveForward(dst, src, 10); dst += 10; src += 10; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkip(t, src[11])) { moveForward(dst, src, 11); dst += 11; src += 11; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkip(t, src[12])) { moveForward(dst, src, 12); dst += 12; src += 12; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkip(t, src[13])) { moveForward(dst, src, 13); dst += 13; src += 13; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkip(t, src[14])) { moveForward(dst, src, 14); dst += 14; src += 14; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkip(t, src[15])) { moveForward(dst, src, 15); dst += 15; src += 15; st = .copyUTF8; continue }
                copy16(dst, src)
                dst += 16
                src += 16
                if con == nil {
                    let plain = copyPlainWords(dst, src, eof)
                    dst += plain
                    src += plain
                }
                st = .copyAscii
                continue
            } else {
                if _slowPath(!charIsAsciiSkipSQ(t, src[0])) { st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[1])) { moveForward(dst, src, 1); dst += 1; src += 1; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[2])) { moveForward(dst, src, 2); dst += 2; src += 2; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[3])) { moveForward(dst, src, 3); dst += 3; src += 3; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[4])) { moveForward(dst, src, 4); dst += 4; src += 4; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[5])) { moveForward(dst, src, 5); dst += 5; src += 5; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[6])) { moveForward(dst, src, 6); dst += 6; src += 6; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[7])) { moveForward(dst, src, 7); dst += 7; src += 7; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[8])) { moveForward(dst, src, 8); dst += 8; src += 8; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[9])) { moveForward(dst, src, 9); dst += 9; src += 9; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[10])) { moveForward(dst, src, 10); dst += 10; src += 10; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[11])) { moveForward(dst, src, 11); dst += 11; src += 11; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[12])) { moveForward(dst, src, 12); dst += 12; src += 12; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[13])) { moveForward(dst, src, 13); dst += 13; src += 13; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[14])) { moveForward(dst, src, 14); dst += 14; src += 14; st = .copyUTF8; continue }
                if _slowPath(!charIsAsciiSkipSQ(t, src[15])) { moveForward(dst, src, 15); dst += 15; src += 15; st = .copyUTF8; continue }
                copy16(dst, src)
                dst += 16
                src += 16
                st = .copyAscii
                continue
            }
        case .copyUTF8:
            if src.pointee & 0x80 != 0 {
                let pos = src
                var uni = load32(src)
                while isUTF8Seq3(uni) {
                    store32(dst, uni)
                    dst += 3
                    src += 3
                    uni = load32(src)
                }
                if isUTF8Seq1(uni) { st = .copyAscii; continue }
                while isUTF8Seq2(uni) {
                    storeLead2(dst, uni)
                    dst += 2
                    src += 2
                    uni = load32(src)
                }
                while isUTF8Seq4(uni) {
                    store32(dst, uni)
                    dst += 4
                    src += 4
                    uni = load32(src)
                }
                if _slowPath(pos == src) {
                    if flg & rfAllowInvalidUnicode == 0 {
                        msg = .errUTF8
                        ptr = src
                        if let con {
                            con[0] = src
                            con[1] = dst
                        }
                        return false
                    }
                    st = .copyAsciiStop1
                    continue
                }
                st = .copyAscii
                continue
            }
            st = .copyEscape
            continue
        case .copyAsciiStop1:
            moveForward(dst, src, 1)
            dst += 1
            src += 1
            st = .copyUTF8
            continue
        }
    }
}

@_transparent
func readStr(_ t: Tables, _ ptr: inout BytePtr, _ eof: BytePtr, _ flg: UInt32, _ val: ValPtr, _ msg: inout Msg) -> Bool {
    readStrOpt(t, 0x22, &ptr, eof, flg, val, &msg, nil)
}

struct StrResult {
    var cur: BytePtr
    var msg: Msg

    @inline(__always)
    var ok: Bool {
        msg == .none
    }
}

@inline(never)
func readStrSQ(_ t: Tables, _ ptr: BytePtr, _ eof: BytePtr, _ flg: UInt32, _ val: ValPtr) -> StrResult {
    var cur = ptr
    var msg = Msg.none
    if readStrOpt(t, 0x27, &cur, eof, flg, val, &msg, nil) {
        return StrResult(cur: cur, msg: .none)
    }
    return StrResult(cur: cur, msg: msg)
}

@inline(never)
func readStrID(_ t: Tables, _ ptr: BytePtr, _ eof: BytePtr, _ flg: UInt32, _ pre: BytePtr, _ val: ValPtr) -> ScanResult {
    let hdr = ptr
    var src = hdr
    var dst = hdr
    var st = StrState.skipAscii

    @inline(__always)
    func success(_ strEnd: BytePtr, _ curEnd: BytePtr) -> ScanResult {
        val.pointee.tag = (UInt64(truncatingIfNeeded: strEnd - hdr) << tagBit) | UInt64(typeStr)
        val.str = UnsafePointer(hdr)
        return ScanResult(cur: curEnd, pre: strEnd, msg: .none)
    }

    pre.pointee = 0

    while true {
        switch st {
        case .skipAscii:
            if _slowPath(!charIsIDAscii(t, src[0])) { st = .skipAsciiEnd; continue }
            if _slowPath(!charIsIDAscii(t, src[1])) { src += 1; st = .skipAsciiEnd; continue }
            if _slowPath(!charIsIDAscii(t, src[2])) { src += 2; st = .skipAsciiEnd; continue }
            if _slowPath(!charIsIDAscii(t, src[3])) { src += 3; st = .skipAsciiEnd; continue }
            if _slowPath(!charIsIDAscii(t, src[4])) { src += 4; st = .skipAsciiEnd; continue }
            if _slowPath(!charIsIDAscii(t, src[5])) { src += 5; st = .skipAsciiEnd; continue }
            if _slowPath(!charIsIDAscii(t, src[6])) { src += 6; st = .skipAsciiEnd; continue }
            if _slowPath(!charIsIDAscii(t, src[7])) { src += 7; st = .skipAsciiEnd; continue }
            if _slowPath(!charIsIDAscii(t, src[8])) { src += 8; st = .skipAsciiEnd; continue }
            if _slowPath(!charIsIDAscii(t, src[9])) { src += 9; st = .skipAsciiEnd; continue }
            if _slowPath(!charIsIDAscii(t, src[10])) { src += 10; st = .skipAsciiEnd; continue }
            if _slowPath(!charIsIDAscii(t, src[11])) { src += 11; st = .skipAsciiEnd; continue }
            if _slowPath(!charIsIDAscii(t, src[12])) { src += 12; st = .skipAsciiEnd; continue }
            if _slowPath(!charIsIDAscii(t, src[13])) { src += 13; st = .skipAsciiEnd; continue }
            if _slowPath(!charIsIDAscii(t, src[14])) { src += 14; st = .skipAsciiEnd; continue }
            if _slowPath(!charIsIDAscii(t, src[15])) { src += 15; st = .skipAsciiEnd; continue }
            src += 16
            st = .skipAscii
            continue
        case .skipAsciiEnd:
            if _fastPath(!charIsIDNext(t, src.pointee)) {
                return success(src, src)
            }
            fallthrough
        case .skipUTF8:
            while src.pointee >= 0x80 {
                if flg & rfAllowExtWhitespace != 0 {
                    if charIsSpaceExt(t, src.pointee) && extSpaceLen(src) != 0 {
                        return success(src, src)
                    }
                }
                let uni = load32(src)
                if isUTF8Seq2(uni) {
                    src += 2
                } else if isUTF8Seq3(uni) {
                    src += 3
                } else if isUTF8Seq4(uni) {
                    src += 4
                } else {
                    if flg & rfAllowInvalidUnicode == 0 {
                        return ScanResult(cur: src, pre: pre, msg: .errUTF8)
                    }
                    src += 1
                }
            }
            if charIsIDAscii(t, src.pointee) { st = .skipAscii; continue }
            dst = src
            fallthrough
        case .copyEscape:
            if load16(src) == pat16(0x5C, 0x75) {
                var msg = Msg.none
                if !readUniEsc(t, &src, &dst, &msg) {
                    return ScanResult(cur: src, pre: pre, msg: msg)
                }
            } else {
                if !charIsIDNext(t, src.pointee) { return success(dst, src) }
                return ScanResult(cur: src, pre: pre, msg: .unexpectedCharacterInKey)
            }
            fallthrough
        case .copyAscii:
            if _slowPath(!charIsIDAscii(t, src[0])) { st = .copyUTF8; continue }
            if _slowPath(!charIsIDAscii(t, src[1])) { moveForward(dst, src, 1); dst += 1; src += 1; st = .copyUTF8; continue }
            if _slowPath(!charIsIDAscii(t, src[2])) { moveForward(dst, src, 2); dst += 2; src += 2; st = .copyUTF8; continue }
            if _slowPath(!charIsIDAscii(t, src[3])) { moveForward(dst, src, 3); dst += 3; src += 3; st = .copyUTF8; continue }
            if _slowPath(!charIsIDAscii(t, src[4])) { moveForward(dst, src, 4); dst += 4; src += 4; st = .copyUTF8; continue }
            if _slowPath(!charIsIDAscii(t, src[5])) { moveForward(dst, src, 5); dst += 5; src += 5; st = .copyUTF8; continue }
            if _slowPath(!charIsIDAscii(t, src[6])) { moveForward(dst, src, 6); dst += 6; src += 6; st = .copyUTF8; continue }
            if _slowPath(!charIsIDAscii(t, src[7])) { moveForward(dst, src, 7); dst += 7; src += 7; st = .copyUTF8; continue }
            if _slowPath(!charIsIDAscii(t, src[8])) { moveForward(dst, src, 8); dst += 8; src += 8; st = .copyUTF8; continue }
            if _slowPath(!charIsIDAscii(t, src[9])) { moveForward(dst, src, 9); dst += 9; src += 9; st = .copyUTF8; continue }
            if _slowPath(!charIsIDAscii(t, src[10])) { moveForward(dst, src, 10); dst += 10; src += 10; st = .copyUTF8; continue }
            if _slowPath(!charIsIDAscii(t, src[11])) { moveForward(dst, src, 11); dst += 11; src += 11; st = .copyUTF8; continue }
            if _slowPath(!charIsIDAscii(t, src[12])) { moveForward(dst, src, 12); dst += 12; src += 12; st = .copyUTF8; continue }
            if _slowPath(!charIsIDAscii(t, src[13])) { moveForward(dst, src, 13); dst += 13; src += 13; st = .copyUTF8; continue }
            if _slowPath(!charIsIDAscii(t, src[14])) { moveForward(dst, src, 14); dst += 14; src += 14; st = .copyUTF8; continue }
            if _slowPath(!charIsIDAscii(t, src[15])) { moveForward(dst, src, 15); dst += 15; src += 15; st = .copyUTF8; continue }
            copy16(dst, src)
            dst += 16
            src += 16
            st = .copyAscii
            continue
        case .copyUTF8:
            while src.pointee >= 0x80 {
                if flg & rfAllowExtWhitespace != 0 {
                    if charIsSpaceExt(t, src.pointee) && extSpaceLen(src) != 0 {
                        return success(dst, src)
                    }
                }
                let uni = load32(src)
                if isUTF8Seq2(uni) {
                    storeLead2(dst, uni)
                    dst += 2
                    src += 2
                } else if isUTF8Seq3(uni) {
                    store32(dst, uni)
                    dst += 3
                    src += 3
                } else if isUTF8Seq4(uni) {
                    store32(dst, uni)
                    dst += 4
                    src += 4
                } else {
                    if flg & rfAllowInvalidUnicode == 0 {
                        return ScanResult(cur: src, pre: pre, msg: .errUTF8)
                    }
                    dst.pointee = src.pointee
                    dst += 1
                    src += 1
                }
            }
            if charIsIDAscii(t, src.pointee) { st = .copyAscii; continue }
            st = .copyEscape
            continue
        case .copyAsciiStop1:
            st = .copyUTF8
            continue
        }
    }
}
