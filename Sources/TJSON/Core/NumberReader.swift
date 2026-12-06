private enum NumState {
    case intg
    case sepr1
    case sepr2
    case sepr3
    case sepr4
    case sepr5
    case sepr6
    case sepr7
    case sepr8
    case sepr9
    case sepr10
    case sepr11
    case sepr12
    case sepr13
    case sepr14
    case sepr15
    case sepr16
    case sepr17
    case sepr18
    case frac1
    case frac2
    case frac3
    case frac4
    case frac5
    case frac6
    case frac7
    case frac8
    case frac9
    case frac10
    case frac11
    case frac12
    case frac13
    case frac14
    case frac15
    case frac16
    case frac17
    case frac18
    case intgMore
    case fracMore
    case fracEnd
    case expMore
    case expFinish
}

@inline(__always)
private func numSetInt(_ val: ValPtr, _ sign: Bool, _ v: UInt64) {
    val.pointee.tag = UInt64(typeNum) | (sign ? UInt64(subtypeSInt) : 0)
    val.pointee.uni = sign ? ~v &+ 1 : v
}

@inline(__always)
private func numSetF64(_ val: ValPtr, _ sign: Bool, _ v: Double) {
    val.pointee.tag = UInt64(typeNum | subtypeReal)
    val.pointee.uni = (sign ? -v : v).bitPattern
}

@inline(__always)
private func numSetF64Bin(_ val: ValPtr, _ sign: Bool, _ v: UInt64) {
    val.pointee.tag = UInt64(typeNum | subtypeReal)
    val.pointee.uni = (sign ? 1 << 63 : 0) | v
}

@inline(__always)
private func numSetRaw(_ val: ValPtr, _ hdr: BytePtr, _ cur: BytePtr, _ pre: inout BytePtr) {
    pre.pointee = 0
    val.pointee.tag = (UInt64(truncatingIfNeeded: cur - hdr) << tagBit) | UInt64(typeRaw)
    val.str = UnsafePointer(hdr)
    pre = cur
}

@inline(__always)
private func numSetInf(
    _ val: ValPtr,
    _ sign: Bool,
    _ hdr: BytePtr,
    _ cur: BytePtr,
    _ flg: UInt32,
    _ ptr: inout BytePtr,
    _ pre: inout BytePtr,
    _ msg: inout Msg
) -> Bool {
    if _slowPath(flg & rfBignumAsRaw != 0) {
        numSetRaw(val, hdr, cur, &pre)
        ptr = cur
        return true
    }
    if _slowPath(flg & rfAllowInfAndNan != 0) {
        numSetF64Bin(val, sign, f64BitsInf)
        ptr = cur
        return true
    }
    msg = .numberIsInfinity
    ptr = hdr
    return false
}

@_transparent
func readNum(
    _ t: Tables,
    _ ptr: inout BytePtr,
    _ pre: inout BytePtr,
    _ flg: UInt32,
    _ val: ValPtr,
    _ msg: inout Msg
) -> Bool {
    if _slowPath(flg & rfNumberAsRaw != 0) {
        let r = readNumRaw(t, ptr, pre, flg, val)
        ptr = r.cur
        pre = r.pre
        if r.ok { return true }
        msg = r.msg
        return false
    }

    let hdr = ptr
    var cur = ptr
    let sign = hdr.pointee == 0x2D
    cur += sign ? 1 : 0

    var sigCut: UInt = 0
    var sigEnd: UInt = 0
    var dotPos: UInt = 0
    var sig: UInt64 = 0
    var exp = 0
    var expSig: Int64 = 0
    var num: UInt64
    var st = NumState.intg

    while !charIsNonZero(t, cur.pointee) {
        if _slowPath(cur.pointee != 0x30) {
            var leadingDot = false
            if _slowPath(flg & rfAllowExtNumber != 0) {
                if cur.pointee == 0x2B && cur == hdr {
                    cur += 1
                    continue
                }
                if cur.pointee == 0x2E && charIsDigit(t, cur[1]) {
                    leadingDot = true
                }
            }
            if !leadingDot {
                if _slowPath(flg & rfAllowInfAndNan != 0) {
                    let r = readInfOrNan(t, ptr, pre, flg, val)
                    if r.ok {
                        ptr = r.cur
                        pre = r.pre
                        return true
                    }
                }
                msg = .noDigitAfterSign
                ptr = cur
                return false
            }
        } else {
            cur += 1
            if !charIsDigitOrFP(t, cur.pointee) {
                if _slowPath(flg & rfAllowExtNumber != 0) && charToLower(cur.pointee) == 0x78 {
                    let r = readNumHex(t, ptr, pre, flg, val)
                    ptr = r.cur
                    pre = r.pre
                    if r.ok { return true }
                    msg = r.msg
                    return false
                }
                val.pointee.tag = UInt64(typeNum) | (sign ? UInt64(subtypeSInt) : 0)
                val.pointee.uni = 0
                ptr = cur
                return true
            }
        }
        if cur.pointee == 0x2E {
            dotPos = UInt(bitPattern: cur)
            cur += 1
            if _slowPath(!charIsDigit(t, cur.pointee)) {
                if flg & rfAllowExtNumber == 0 {
                    msg = .noDigitAfterDecimalPoint
                    ptr = cur
                    return false
                }
            }
            #if TJSON_NO_N1
            while cur.pointee == 0x30 { cur += 1 }
            #else
            while _slowPath(cur.pointee == 0x30) { cur += 1 }
            #endif
            if _fastPath(charIsDigit(t, cur.pointee)) {
                sig = (UInt64(cur.pointee) &- 0x30)
                cur -= 1
                st = .frac1
                break
            }
        }
        if _slowPath(charIsDigit(t, cur.pointee)) {
            msg = .leadingZero
            ptr = cur - 1
            return false
        }
        if _slowPath(charIsExp(t, cur.pointee)) {
            cur += 1 + signLen(t, cur[1])
            if _slowPath(!charIsDigit(t, cur.pointee)) {
                msg = .noDigitAfterExponentSign
                ptr = cur
                return false
            }
            repeat { cur += 1 } while charIsDigit(t, cur.pointee)
        }
        numSetF64Bin(val, sign, 0)
        ptr = cur
        return true
    }

    fsm: while true {
        switch st {
        case .intg:
            sig = (UInt64(cur.pointee) &- 0x30)
            num = (UInt64(cur[1]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { st = .sepr1; continue }
            num = (UInt64(cur[2]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { st = .sepr2; continue }
            num = (UInt64(cur[3]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { st = .sepr3; continue }
            num = (UInt64(cur[4]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { st = .sepr4; continue }
            num = (UInt64(cur[5]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { st = .sepr5; continue }
            num = (UInt64(cur[6]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { st = .sepr6; continue }
            num = (UInt64(cur[7]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { st = .sepr7; continue }
            num = (UInt64(cur[8]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { st = .sepr8; continue }
            num = (UInt64(cur[9]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { st = .sepr9; continue }
            num = (UInt64(cur[10]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { st = .sepr10; continue }
            num = (UInt64(cur[11]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { st = .sepr11; continue }
            num = (UInt64(cur[12]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { st = .sepr12; continue }
            num = (UInt64(cur[13]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { st = .sepr13; continue }
            num = (UInt64(cur[14]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { st = .sepr14; continue }
            num = (UInt64(cur[15]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { st = .sepr15; continue }
            num = (UInt64(cur[16]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { st = .sepr16; continue }
            num = (UInt64(cur[17]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { st = .sepr17; continue }
            num = (UInt64(cur[18]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { st = .sepr18; continue }
            cur += 19
            if !charIsDigitOrFP(t, cur.pointee) {
                if sign && sig > (1 << 63) {
                    if _slowPath(flg & rfBignumAsRaw != 0) {
                        numSetRaw(val, hdr, cur, &pre)
                        ptr = cur
                        return true
                    }
                    numSetF64(val, sign, Double(sig))
                    ptr = cur
                    return true
                }
                numSetInt(val, sign, sig)
                ptr = cur
                return true
            }
            st = .intgMore
            continue
        case .sepr1:
            if _fastPath(!charIsFP(t, cur[1])) {
                cur += 1
                numSetInt(val, sign, sig)
                ptr = cur
                return true
            }
            dotPos = UInt(bitPattern: cur + 1)
            if _fastPath(cur[1] == 0x2E) { st = .frac1; continue }
            cur += 1
            sigEnd = UInt(bitPattern: cur)
            st = .expMore
            continue
        case .sepr2:
            if _fastPath(!charIsFP(t, cur[2])) {
                cur += 2
                numSetInt(val, sign, sig)
                ptr = cur
                return true
            }
            dotPos = UInt(bitPattern: cur + 2)
            if _fastPath(cur[2] == 0x2E) { st = .frac2; continue }
            cur += 2
            sigEnd = UInt(bitPattern: cur)
            st = .expMore
            continue
        case .sepr3:
            if _fastPath(!charIsFP(t, cur[3])) {
                cur += 3
                numSetInt(val, sign, sig)
                ptr = cur
                return true
            }
            dotPos = UInt(bitPattern: cur + 3)
            if _fastPath(cur[3] == 0x2E) { st = .frac3; continue }
            cur += 3
            sigEnd = UInt(bitPattern: cur)
            st = .expMore
            continue
        case .sepr4:
            if _fastPath(!charIsFP(t, cur[4])) {
                cur += 4
                numSetInt(val, sign, sig)
                ptr = cur
                return true
            }
            dotPos = UInt(bitPattern: cur + 4)
            if _fastPath(cur[4] == 0x2E) { st = .frac4; continue }
            cur += 4
            sigEnd = UInt(bitPattern: cur)
            st = .expMore
            continue
        case .sepr5:
            if _fastPath(!charIsFP(t, cur[5])) {
                cur += 5
                numSetInt(val, sign, sig)
                ptr = cur
                return true
            }
            dotPos = UInt(bitPattern: cur + 5)
            if _fastPath(cur[5] == 0x2E) { st = .frac5; continue }
            cur += 5
            sigEnd = UInt(bitPattern: cur)
            st = .expMore
            continue
        case .sepr6:
            if _fastPath(!charIsFP(t, cur[6])) {
                cur += 6
                numSetInt(val, sign, sig)
                ptr = cur
                return true
            }
            dotPos = UInt(bitPattern: cur + 6)
            if _fastPath(cur[6] == 0x2E) { st = .frac6; continue }
            cur += 6
            sigEnd = UInt(bitPattern: cur)
            st = .expMore
            continue
        case .sepr7:
            if _fastPath(!charIsFP(t, cur[7])) {
                cur += 7
                numSetInt(val, sign, sig)
                ptr = cur
                return true
            }
            dotPos = UInt(bitPattern: cur + 7)
            if _fastPath(cur[7] == 0x2E) { st = .frac7; continue }
            cur += 7
            sigEnd = UInt(bitPattern: cur)
            st = .expMore
            continue
        case .sepr8:
            if _fastPath(!charIsFP(t, cur[8])) {
                cur += 8
                numSetInt(val, sign, sig)
                ptr = cur
                return true
            }
            dotPos = UInt(bitPattern: cur + 8)
            if _fastPath(cur[8] == 0x2E) { st = .frac8; continue }
            cur += 8
            sigEnd = UInt(bitPattern: cur)
            st = .expMore
            continue
        case .sepr9:
            if _fastPath(!charIsFP(t, cur[9])) {
                cur += 9
                numSetInt(val, sign, sig)
                ptr = cur
                return true
            }
            dotPos = UInt(bitPattern: cur + 9)
            if _fastPath(cur[9] == 0x2E) { st = .frac9; continue }
            cur += 9
            sigEnd = UInt(bitPattern: cur)
            st = .expMore
            continue
        case .sepr10:
            if _fastPath(!charIsFP(t, cur[10])) {
                cur += 10
                numSetInt(val, sign, sig)
                ptr = cur
                return true
            }
            dotPos = UInt(bitPattern: cur + 10)
            if _fastPath(cur[10] == 0x2E) { st = .frac10; continue }
            cur += 10
            sigEnd = UInt(bitPattern: cur)
            st = .expMore
            continue
        case .sepr11:
            if _fastPath(!charIsFP(t, cur[11])) {
                cur += 11
                numSetInt(val, sign, sig)
                ptr = cur
                return true
            }
            dotPos = UInt(bitPattern: cur + 11)
            if _fastPath(cur[11] == 0x2E) { st = .frac11; continue }
            cur += 11
            sigEnd = UInt(bitPattern: cur)
            st = .expMore
            continue
        case .sepr12:
            if _fastPath(!charIsFP(t, cur[12])) {
                cur += 12
                numSetInt(val, sign, sig)
                ptr = cur
                return true
            }
            dotPos = UInt(bitPattern: cur + 12)
            if _fastPath(cur[12] == 0x2E) { st = .frac12; continue }
            cur += 12
            sigEnd = UInt(bitPattern: cur)
            st = .expMore
            continue
        case .sepr13:
            if _fastPath(!charIsFP(t, cur[13])) {
                cur += 13
                numSetInt(val, sign, sig)
                ptr = cur
                return true
            }
            dotPos = UInt(bitPattern: cur + 13)
            if _fastPath(cur[13] == 0x2E) { st = .frac13; continue }
            cur += 13
            sigEnd = UInt(bitPattern: cur)
            st = .expMore
            continue
        case .sepr14:
            if _fastPath(!charIsFP(t, cur[14])) {
                cur += 14
                numSetInt(val, sign, sig)
                ptr = cur
                return true
            }
            dotPos = UInt(bitPattern: cur + 14)
            if _fastPath(cur[14] == 0x2E) { st = .frac14; continue }
            cur += 14
            sigEnd = UInt(bitPattern: cur)
            st = .expMore
            continue
        case .sepr15:
            if _fastPath(!charIsFP(t, cur[15])) {
                cur += 15
                numSetInt(val, sign, sig)
                ptr = cur
                return true
            }
            dotPos = UInt(bitPattern: cur + 15)
            if _fastPath(cur[15] == 0x2E) { st = .frac15; continue }
            cur += 15
            sigEnd = UInt(bitPattern: cur)
            st = .expMore
            continue
        case .sepr16:
            if _fastPath(!charIsFP(t, cur[16])) {
                cur += 16
                numSetInt(val, sign, sig)
                ptr = cur
                return true
            }
            dotPos = UInt(bitPattern: cur + 16)
            if _fastPath(cur[16] == 0x2E) { st = .frac16; continue }
            cur += 16
            sigEnd = UInt(bitPattern: cur)
            st = .expMore
            continue
        case .sepr17:
            if _fastPath(!charIsFP(t, cur[17])) {
                cur += 17
                numSetInt(val, sign, sig)
                ptr = cur
                return true
            }
            dotPos = UInt(bitPattern: cur + 17)
            if _fastPath(cur[17] == 0x2E) { st = .frac17; continue }
            cur += 17
            sigEnd = UInt(bitPattern: cur)
            st = .expMore
            continue
        case .sepr18:
            if _fastPath(!charIsFP(t, cur[18])) {
                cur += 18
                numSetInt(val, sign, sig)
                ptr = cur
                return true
            }
            dotPos = UInt(bitPattern: cur + 18)
            if _fastPath(cur[18] == 0x2E) { st = .frac18; continue }
            cur += 18
            sigEnd = UInt(bitPattern: cur)
            st = .expMore
            continue
        case .frac1:
            num = (UInt64(cur[2]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { cur += 2; st = .fracEnd; continue }
            fallthrough
        case .frac2:
            num = (UInt64(cur[3]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { cur += 3; st = .fracEnd; continue }
            fallthrough
        case .frac3:
            num = (UInt64(cur[4]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { cur += 4; st = .fracEnd; continue }
            fallthrough
        case .frac4:
            num = (UInt64(cur[5]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { cur += 5; st = .fracEnd; continue }
            fallthrough
        case .frac5:
            num = (UInt64(cur[6]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { cur += 6; st = .fracEnd; continue }
            fallthrough
        case .frac6:
            num = (UInt64(cur[7]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { cur += 7; st = .fracEnd; continue }
            fallthrough
        case .frac7:
            num = (UInt64(cur[8]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { cur += 8; st = .fracEnd; continue }
            fallthrough
        case .frac8:
            num = (UInt64(cur[9]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { cur += 9; st = .fracEnd; continue }
            fallthrough
        case .frac9:
            num = (UInt64(cur[10]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { cur += 10; st = .fracEnd; continue }
            fallthrough
        case .frac10:
            num = (UInt64(cur[11]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { cur += 11; st = .fracEnd; continue }
            fallthrough
        case .frac11:
            num = (UInt64(cur[12]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { cur += 12; st = .fracEnd; continue }
            fallthrough
        case .frac12:
            num = (UInt64(cur[13]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { cur += 13; st = .fracEnd; continue }
            fallthrough
        case .frac13:
            num = (UInt64(cur[14]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { cur += 14; st = .fracEnd; continue }
            fallthrough
        case .frac14:
            num = (UInt64(cur[15]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { cur += 15; st = .fracEnd; continue }
            fallthrough
        case .frac15:
            num = (UInt64(cur[16]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { cur += 16; st = .fracEnd; continue }
            fallthrough
        case .frac16:
            num = (UInt64(cur[17]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { cur += 17; st = .fracEnd; continue }
            fallthrough
        case .frac17:
            num = (UInt64(cur[18]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { cur += 18; st = .fracEnd; continue }
            fallthrough
        case .frac18:
            num = (UInt64(cur[19]) &- 0x30)
            if _fastPath(num <= 9) { sig = num &+ sig &* 10 } else { cur += 19; st = .fracEnd; continue }
            cur += 20
            if !charIsDigit(t, cur.pointee) { st = .fracEnd; continue }
            st = .fracMore
            continue
        case .intgMore:
            if charIsDigit(t, cur.pointee) {
                if !charIsDigitOrFP(t, cur[1]) {
                    num = (UInt64(cur.pointee) &- 0x30)
                    if sig < UInt64.max / 10 || (sig == UInt64.max / 10 && num <= UInt64.max % 10) {
                        sig = num &+ sig &* 10
                        cur += 1
                        if sign {
                            if _slowPath(flg & rfBignumAsRaw != 0) {
                                numSetRaw(val, hdr, cur, &pre)
                                ptr = cur
                                return true
                            }
                            numSetF64(val, sign, Double(sig))
                            ptr = cur
                            return true
                        }
                        numSetInt(val, sign, sig)
                        ptr = cur
                        return true
                    }
                }
            }
            if charIsExp(t, cur.pointee) {
                dotPos = UInt(bitPattern: cur)
                st = .expMore
                continue
            }
            if cur.pointee == 0x2E {
                dotPos = UInt(bitPattern: cur)
                cur += 1
                if _slowPath(!charIsDigit(t, cur.pointee)) {
                    if _slowPath(flg & rfAllowExtNumber != 0) {
                        st = .fracEnd
                        continue
                    }
                    msg = .noDigitAfterDecimalPoint
                    ptr = cur
                    return false
                }
            }
            fallthrough
        case .fracMore:
            sigCut = UInt(bitPattern: cur)
            sig &+= cur.pointee >= 0x35 ? 1 : 0
            repeat { cur += 1 } while charIsDigit(t, cur.pointee)
            if dotPos == 0 {
                if !charIsFP(t, cur.pointee) && _slowPath(flg & rfBignumAsRaw != 0) {
                    numSetRaw(val, hdr, cur, &pre)
                    ptr = cur
                    return true
                }
                dotPos = UInt(bitPattern: cur)
                if cur.pointee == 0x2E {
                    cur += 1
                    if _slowPath(!charIsDigit(t, cur.pointee)) {
                        if flg & rfAllowExtNumber == 0 {
                            msg = .noDigitAfterDecimalPoint
                            ptr = cur
                            return false
                        }
                    }
                    while charIsDigit(t, cur.pointee) { cur += 1 }
                }
            }
            expSig = Int64(Int(bitPattern: dotPos &- sigCut))
            expSig &+= dotPos < sigCut ? 1 : 0
            var tmp = cur - 1
            while (tmp.pointee == 0x30 || tmp.pointee == 0x2E) && hdr < tmp { tmp -= 1 }
            if UInt(bitPattern: tmp) < sigCut {
                sigCut = 0
            } else {
                sigEnd = UInt(bitPattern: tmp + 1)
            }
            if charIsExp(t, cur.pointee) { st = .expMore; continue }
            st = .expFinish
            continue
        case .fracEnd:
            if _slowPath(dotPos &+ 1 == UInt(bitPattern: cur)) {
                if flg & rfAllowExtNumber == 0 {
                    msg = .noDigitAfterDecimalPoint
                    ptr = cur
                    return false
                }
            }
            sigEnd = UInt(bitPattern: cur)
            expSig = 0 &- Int64(Int(bitPattern: (UInt(bitPattern: cur) &- dotPos) &- 1))
            if _fastPath(!charIsExp(t, cur.pointee)) {
                if _slowPath(expSig < Int64(f64MinDecExp - 19)) {
                    numSetF64Bin(val, sign, 0)
                    ptr = cur
                    return true
                }
                exp = Int(truncatingIfNeeded: expSig)
                break fsm
            }
            fallthrough
        case .expMore:
            cur += 1
            let expSign = cur.pointee == 0x2D
            cur += signLen(t, cur.pointee)
            if _slowPath(!charIsDigit(t, cur.pointee)) {
                msg = .noDigitAfterExponentSign
                ptr = cur
                return false
            }
            while cur.pointee == 0x30 { cur += 1 }
            let tmp = cur
            var expLit: UInt64 = 0
            while charIsDigit(t, cur.pointee) {
                expLit = (UInt64(cur.pointee) &- 0x30) &+ expLit &* 10
                cur += 1
            }
            if _slowPath(cur - tmp >= u64SafeDig) {
                if expSign {
                    numSetF64Bin(val, sign, 0)
                    ptr = cur
                    return true
                } else {
                    return numSetInf(val, sign, hdr, cur, flg, &ptr, &pre, &msg)
                }
            }
            expSig &+= expSign ? 0 &- Int64(bitPattern: expLit) : Int64(bitPattern: expLit)
            fallthrough
        case .expFinish:
            if _slowPath(expSig < Int64(f64MinDecExp - 19)) {
                numSetF64Bin(val, sign, 0)
                ptr = cur
                return true
            }
            if _slowPath(expSig > Int64(f64MaxDecExp)) {
                return numSetInf(val, sign, hdr, cur, flg, &ptr, &pre, &msg)
            }
            exp = Int(truncatingIfNeeded: expSig)
            break fsm
        }
    }

    if sig < (1 << 53) && exp >= -f64Pow10MaxExactExp && exp <= f64Pow10MaxExactExp {
        var dbl = Double(sig)
        if exp < 0 {
            dbl /= t.f64Pow10[0 &- exp]
        } else {
            dbl *= t.f64Pow10[exp]
        }
        numSetF64(val, sign, dbl)
        ptr = cur
        return true
    }

    if _slowPath(sig == 0) {
        numSetF64Bin(val, sign, 0)
        ptr = cur
        return true
    }

    if _fastPath(sigCut == 0 && exp > -f64MaxDecExp + 1 && exp < f64MaxDecExp - 20) {
        var sig2: UInt64 = 0
        var sig2Ext: UInt64 = 0
        pow10TableGetSig(t, exp, &sig2, &sig2Ext)
        var exp2 = pow10TableGetExp(exp)

        var lz = sig.leadingZeroBitCount
        let sig1 = sig &<< UInt64(truncatingIfNeeded: lz)
        exp2 &-= lz
        let product = u128Mul(sig1, sig2)
        var hi = product.hi
        let lo = product.lo

        var exact = false
        let bits = hi & ((1 << (64 - 54 - 1)) - 1)
        if bits &- 1 < ((1 << (64 - 54 - 1)) - 2) {
            exact = true
        } else {
            let hi2 = u128Mul(sig1, sig2Ext).hi
            let add = lo &+ hi2
            if add &+ 1 > 1 {
                let carry = add < lo || add < hi2
                hi &+= carry ? 1 : 0
                exact = true
            }
        }

        if exact {
            lz = hi < (1 << 63) ? 1 : 0
            hi = hi &<< UInt64(truncatingIfNeeded: lz)
            exp2 &-= lz
            exp2 &+= 64

            hi &+= hi & (1 << (64 - 54))

            let carried = hi < (1 << (64 - 54)) ? 1 : 0
            hi |= UInt64(truncatingIfNeeded: carried) &<< 63
            exp2 &+= carried

            hi >>= UInt64(f64Bits - f64SigFullBits)
            exp2 &+= f64Bits - f64SigFullBits + f64SigBits
            exp2 &+= f64ExpBias
            let raw = (UInt64(truncatingIfNeeded: exp2) &<< UInt64(f64SigBits)) | (hi & f64SigMask)
            numSetF64Bin(val, sign, raw)
            ptr = cur
            return true
        }
    }

    let raw = readNumSlow(t, sig, exp, sigCut, sigEnd, dotPos)
    if _slowPath(raw == f64BitsInf) {
        return numSetInf(val, sign, hdr, cur, flg, &ptr, &pre, &msg)
    }
    numSetF64Bin(val, sign, raw)
    ptr = cur
    return true
}

private struct BigInt {
    var used: Int
    let bits: UnsafeMutablePointer<UInt64>
}

@inline(__always)
private func bigintAddU64(_ big: inout BigInt, _ val: UInt64) {
    let num = big.bits[0]
    let add = num &+ val
    big.bits[0] = add
    if _fastPath(add >= num || add >= val) { return }
    var idx = 1
    let max = big.used
    while idx < max {
        if _fastPath(big.bits[idx] != UInt64.max) {
            big.bits[idx] &+= 1
            return
        }
        big.bits[idx] = 0
        idx += 1
    }
    big.bits[big.used] = 1
    big.used += 1
}

@inline(__always)
private func bigintMulU64(_ big: inout BigInt, _ val: UInt64) {
    var idx = 0
    let max = big.used
    var carry: UInt64 = 0
    while idx < max {
        if big.bits[idx] != 0 { break }
        idx += 1
    }
    while idx < max {
        let r = u128MulAdd(big.bits[idx], val, carry)
        big.bits[idx] = r.lo
        carry = r.hi
        idx += 1
    }
    if carry != 0 {
        big.bits[big.used] = carry
        big.used += 1
    }
}

@inline(__always)
private func bigintMulPow2(_ big: inout BigInt, _ exp: Int) {
    let shft = UInt64(truncatingIfNeeded: exp % 64)
    var move = exp / 64
    var idx = big.used
    if _slowPath(shft == 0) {
        while idx > 0 {
            big.bits[idx + move - 1] = big.bits[idx - 1]
            idx -= 1
        }
        big.used += move
        while move != 0 {
            move -= 1
            big.bits[move] = 0
        }
    } else {
        big.bits[idx] = 0
        while idx > 0 {
            var num = big.bits[idx] &<< shft
            num |= big.bits[idx - 1] &>> (64 &- shft)
            big.bits[idx + move] = num
            idx -= 1
        }
        big.bits[move] = big.bits[0] &<< shft
        big.used += move + (big.bits[big.used + move] > 0 ? 1 : 0)
        while move != 0 {
            move -= 1
            big.bits[move] = 0
        }
    }
}

@inline(__always)
private func bigintMulPow10(_ t: Tables, _ big: inout BigInt, _ exp10: Int) {
    var exp = exp10
    while exp >= u64Pow10MaxExactExp {
        bigintMulU64(&big, t.u64Pow10[u64Pow10MaxExactExp])
        exp -= u64Pow10MaxExactExp
    }
    if exp != 0 {
        bigintMulU64(&big, t.u64Pow10[exp])
    }
}

@inline(__always)
private func bigintCmp(_ a: BigInt, _ b: BigInt) -> Int {
    var idx = a.used
    if a.used < b.used { return -1 }
    if a.used > b.used { return 1 }
    while idx > 0 {
        idx -= 1
        let av = a.bits[idx]
        let bv = b.bits[idx]
        if av < bv { return -1 }
        if av > bv { return 1 }
    }
    return 0
}

private func bigintSetBuf(
    _ t: Tables,
    _ big: inout BigInt,
    _ sigIn: UInt64,
    _ exp: inout Int,
    _ sigCut: BytePtr?,
    _ sigEndIn: UInt,
    _ dotPos: UInt
) {
    guard let sigCut else {
        big.used = 1
        big.bits[0] = sigIn
        return
    }
    var sig = sigIn
    var sigEnd = sigEndIn
    let hdr = UInt(bitPattern: sigCut)
    var cur = sigCut
    var len = 0
    var val: UInt64 = 0
    var digBigCut = false
    let hasDot = hdr < dotPos && dotPos < sigEnd
    var digLenTotal = u64SafeDig &+ Int(bitPattern: sigEnd &- hdr) &- (hasDot ? 1 : 0)

    sig &-= sigCut.pointee >= 0x35 ? 1 : 0
    if digLenTotal > f64MaxDecDig {
        digBigCut = true
        sigEnd &-= UInt(bitPattern: digLenTotal &- (f64MaxDecDig + 1))
        sigEnd &-= (dotPos &+ 1 == sigEnd) || (hasDot && dotPos >= sigEnd) ? 1 : 0
        digLenTotal = f64MaxDecDig + 1
    }
    exp &-= digLenTotal &- u64SafeDig

    big.used = 1
    big.bits[0] = sig
    while UInt(bitPattern: cur) < sigEnd {
        if _fastPath(UInt(bitPattern: cur) != dotPos) {
            val = val &* 10 &+ (UInt64(cur.pointee) &- 0x30)
            cur += 1
            len += 1
            if _slowPath(UInt(bitPattern: cur) == sigEnd && digBigCut) {
                val = val &- (val % 10) &+ 1
            }
            if len == u64SafeDig || UInt(bitPattern: cur) == sigEnd {
                bigintMulPow10(t, &big, len)
                bigintAddU64(&big, val)
                val = 0
                len = 0
            }
        } else {
            cur += 1
        }
    }
}

private struct DiyFP {
    var sig: UInt64
    var exp: Int
}

@inline(__always)
private func diyFPGetCachedPow10(_ t: Tables, _ exp10: Int) -> DiyFP {
    var sig: UInt64 = 0
    var sigExt: UInt64 = 0
    pow10TableGetSig(t, exp10, &sig, &sigExt)
    return DiyFP(sig: sig &+ (sigExt >> 63), exp: pow10TableGetExp(exp10))
}

@inline(__always)
private func diyFPMul(_ fp: DiyFP, _ fp2: DiyFP) -> DiyFP {
    let r = u128Mul(fp.sig, fp2.sig)
    return DiyFP(sig: r.hi &+ (r.lo >> 63), exp: fp.exp &+ fp2.exp &+ 64)
}

@inline(__always)
private func diyFPToIEEERaw(_ fp: DiyFP) -> UInt64 {
    var sig = fp.sig
    var exp = fp.exp
    if _slowPath(fp.sig == 0) { return 0 }

    let lzBits = sig.leadingZeroBitCount
    sig = sig &<< UInt64(truncatingIfNeeded: lzBits)
    sig >>= UInt64(f64Bits - f64SigFullBits)
    exp &-= lzBits
    exp &+= f64Bits - f64SigFullBits
    exp &+= f64SigBits

    if _slowPath(exp >= f64MaxBinExp) {
        return f64BitsInf
    } else if _fastPath(exp >= f64MinBinExp - 1) {
        exp &+= f64ExpBias
        return (UInt64(truncatingIfNeeded: exp) &<< UInt64(f64SigBits)) | (sig & f64SigMask)
    } else if _fastPath(exp >= f64MinBinExp - f64SigFullBits) {
        return sig &>> UInt64(truncatingIfNeeded: f64MinBinExp &- exp &- 1)
    } else {
        return 0
    }
}

@inline(never)
func readNumSlow(_ t: Tables, _ sig: UInt64, _ exp10: Int, _ sigCut: UInt, _ sigEnd: UInt, _ dotPos: UInt) -> UInt64 {
    let errUlpLog = 3
    let errUlp = 1 << errUlpLog
    let errCachedPow = errUlp / 2
    let errMulFixed = errUlp / 2
    let diySigBits = 64
    let expBias = f64ExpBias + f64SigBits
    let expSubnormal = -expBias + 1

    var exp = exp10
    var fp = DiyFP(sig: sig, exp: 0)
    var fpErr: UInt64 = sigCut != 0 ? UInt64(errUlp / 2) : 0

    var bits = fp.sig.leadingZeroBitCount
    fp.sig = fp.sig &<< UInt64(truncatingIfNeeded: bits)
    fp.exp &-= bits
    fpErr = fpErr &<< UInt64(truncatingIfNeeded: bits)

    fp = diyFPMul(fp, diyFPGetCachedPow10(t, exp))
    fpErr &+= UInt64(errCachedPow) &+ (fpErr != 0 ? 1 : 0) &+ UInt64(errMulFixed)

    bits = fp.sig.leadingZeroBitCount
    fp.sig = fp.sig &<< UInt64(truncatingIfNeeded: bits)
    fp.exp &-= bits
    fpErr = fpErr &<< UInt64(truncatingIfNeeded: bits)

    let orderOfMagnitude = diySigBits &+ fp.exp
    let effectiveSignificandSize: Int
    if _fastPath(orderOfMagnitude >= expSubnormal + f64SigFullBits) {
        effectiveSignificandSize = f64SigFullBits
    } else if orderOfMagnitude <= expSubnormal {
        effectiveSignificandSize = 0
    } else {
        effectiveSignificandSize = orderOfMagnitude &- expSubnormal
    }

    var precisionDigitsCount = diySigBits &- effectiveSignificandSize
    if _slowPath(precisionDigitsCount &+ errUlpLog >= diySigBits) {
        let shr = (precisionDigitsCount &+ errUlpLog) &- diySigBits &+ 1
        fp.sig = fp.sig &>> UInt64(truncatingIfNeeded: shr)
        fp.exp &+= shr
        fpErr = (fpErr &>> UInt64(truncatingIfNeeded: shr)) &+ 1 &+ UInt64(errUlp)
        precisionDigitsCount &-= shr
    }

    var precisionBits = fp.sig & ((1 &<< UInt64(truncatingIfNeeded: precisionDigitsCount)) &- 1)
    precisionBits = precisionBits &* UInt64(errUlp)
    var halfWay: UInt64 = 1 &<< UInt64(truncatingIfNeeded: precisionDigitsCount &- 1)
    halfWay = halfWay &* UInt64(errUlp)

    fp.sig = fp.sig &>> UInt64(truncatingIfNeeded: precisionDigitsCount)
    fp.sig &+= precisionBits >= halfWay &+ fpErr ? 1 : 0
    fp.exp &+= precisionDigitsCount

    var raw = diyFPToIEEERaw(fp)
    if _slowPath(raw == f64BitsInf) { return raw }
    if _fastPath(precisionBits <= halfWay &- fpErr || precisionBits >= halfWay &+ fpErr) {
        return raw
    }

    var fpUpper: DiyFP
    if raw & f64ExpMask != 0 {
        fpUpper = DiyFP(
            sig: (raw & f64SigMask) &+ (1 << UInt64(f64SigBits)),
            exp: Int(truncatingIfNeeded: (raw & f64ExpMask) >> UInt64(f64SigBits))
        )
    } else {
        fpUpper = DiyFP(sig: raw & f64SigMask, exp: 1)
    }
    fpUpper.exp &-= f64ExpBias + f64SigBits
    fpUpper.sig = fpUpper.sig &<< 1
    fpUpper.exp &-= 1
    fpUpper.sig &+= 1

    return withUnsafeTemporaryAllocation(of: UInt64.self, capacity: 160) { buf in
        let base = buf.baseAddress.unsafelyUnwrapped
        var bigFull = BigInt(used: 0, bits: base)
        var bigComp = BigInt(used: 1, bits: base + 80)
        bigintSetBuf(t, &bigFull, sig, &exp, BytePtr(bitPattern: sigCut), sigEnd, dotPos)
        bigComp.bits[0] = fpUpper.sig
        if exp >= 0 {
            bigintMulPow10(t, &bigFull, exp)
        } else {
            bigintMulPow10(t, &bigComp, 0 &- exp)
        }
        if fpUpper.exp > 0 {
            bigintMulPow2(&bigComp, fpUpper.exp)
        } else {
            bigintMulPow2(&bigFull, 0 &- fpUpper.exp)
        }
        let cmp = bigintCmp(bigFull, bigComp)
        if _fastPath(cmp != 0) {
            raw &+= cmp > 0 ? 1 : 0
        } else {
            raw &+= raw & 1
        }
        return raw
    }
}
