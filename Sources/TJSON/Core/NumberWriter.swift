let wfPretty: UInt32 = 1 << 0
let wfEscapeUnicode: UInt32 = 1 << 1
let wfEscapeSlashes: UInt32 = 1 << 2
let wfAllowInfAndNan: UInt32 = 1 << 3
let wfInfAndNanAsNull: UInt32 = 1 << 4
let wfAllowInvalidUnicode: UInt32 = 1 << 5
let wfPrettyTwoSpaces: UInt32 = 1 << 6
let wfNewlineAtEnd: UInt32 = 1 << 7
let wfLowercaseHex: UInt32 = 1 << 8
let wfPrettyTabs: UInt32 = 1 << 9
let wfTrailingCommas: UInt32 = 1 << 10
let wfFPToFloat: UInt32 = 1 << 27
let writeFPFlagBits: UInt32 = 8
let writeFPPrecBits: UInt32 = 4

@inline(__always)
func writeU32Len8(_ d: UnsafePointer<UInt8>, _ val: UInt32, _ buf: BytePtr) -> BytePtr {
    let aabb = UInt32(truncatingIfNeeded: (UInt64(val) &* 109_951_163) >> 40)
    let ccdd = val &- aabb &* 10000
    let aa = (aabb &* 5243) >> 19
    let cc = (ccdd &* 5243) >> 19
    let bb = aabb &- aa &* 100
    let dd = ccdd &- cc &* 100
    copy2(buf, d + Int(aa &* 2))
    copy2(buf + 2, d + Int(bb &* 2))
    copy2(buf + 4, d + Int(cc &* 2))
    copy2(buf + 6, d + Int(dd &* 2))
    return buf + 8
}

@inline(__always)
func writeU32Len4(_ d: UnsafePointer<UInt8>, _ val: UInt32, _ buf: BytePtr) -> BytePtr {
    let aa = (val &* 5243) >> 19
    let bb = val &- aa &* 100
    copy2(buf, d + Int(aa &* 2))
    copy2(buf + 2, d + Int(bb &* 2))
    return buf + 4
}

@inline(__always)
func writeU32Len1To8(_ d: UnsafePointer<UInt8>, _ val: UInt32, _ buf: BytePtr) -> BytePtr {
    var buf = buf
    if val < 100 {
        let lz: UInt32 = val < 10 ? 1 : 0
        copy2(buf, d + Int(val &* 2 &+ lz))
        buf -= Int(lz)
        return buf + 2
    } else if val < 10000 {
        let aa = (val &* 5243) >> 19
        let bb = val &- aa &* 100
        let lz: UInt32 = aa < 10 ? 1 : 0
        copy2(buf, d + Int(aa &* 2 &+ lz))
        buf -= Int(lz)
        copy2(buf + 2, d + Int(bb &* 2))
        return buf + 4
    } else if val < 1_000_000 {
        let aa = UInt32(truncatingIfNeeded: (UInt64(val) &* 429_497) >> 32)
        let bbcc = val &- aa &* 10000
        let bb = (bbcc &* 5243) >> 19
        let cc = bbcc &- bb &* 100
        let lz: UInt32 = aa < 10 ? 1 : 0
        copy2(buf, d + Int(aa &* 2 &+ lz))
        buf -= Int(lz)
        copy2(buf + 2, d + Int(bb &* 2))
        copy2(buf + 4, d + Int(cc &* 2))
        return buf + 6
    } else {
        let aabb = UInt32(truncatingIfNeeded: (UInt64(val) &* 109_951_163) >> 40)
        let ccdd = val &- aabb &* 10000
        let aa = (aabb &* 5243) >> 19
        let cc = (ccdd &* 5243) >> 19
        let bb = aabb &- aa &* 100
        let dd = ccdd &- cc &* 100
        let lz: UInt32 = aa < 10 ? 1 : 0
        copy2(buf, d + Int(aa &* 2 &+ lz))
        buf -= Int(lz)
        copy2(buf + 2, d + Int(bb &* 2))
        copy2(buf + 4, d + Int(cc &* 2))
        copy2(buf + 6, d + Int(dd &* 2))
        return buf + 8
    }
}

@inline(__always)
func writeU32Len5To8(_ d: UnsafePointer<UInt8>, _ val: UInt32, _ buf: BytePtr) -> BytePtr {
    var buf = buf
    if val < 1_000_000 {
        let aa = UInt32(truncatingIfNeeded: (UInt64(val) &* 429_497) >> 32)
        let bbcc = val &- aa &* 10000
        let bb = (bbcc &* 5243) >> 19
        let cc = bbcc &- bb &* 100
        let lz: UInt32 = aa < 10 ? 1 : 0
        copy2(buf, d + Int(aa &* 2 &+ lz))
        buf -= Int(lz)
        copy2(buf + 2, d + Int(bb &* 2))
        copy2(buf + 4, d + Int(cc &* 2))
        return buf + 6
    } else {
        let aabb = UInt32(truncatingIfNeeded: (UInt64(val) &* 109_951_163) >> 40)
        let ccdd = val &- aabb &* 10000
        let aa = (aabb &* 5243) >> 19
        let cc = (ccdd &* 5243) >> 19
        let bb = aabb &- aa &* 100
        let dd = ccdd &- cc &* 100
        let lz: UInt32 = aa < 10 ? 1 : 0
        copy2(buf, d + Int(aa &* 2 &+ lz))
        buf -= Int(lz)
        copy2(buf + 2, d + Int(bb &* 2))
        copy2(buf + 4, d + Int(cc &* 2))
        copy2(buf + 6, d + Int(dd &* 2))
        return buf + 8
    }
}

@inline(__always)
func writeU64(_ d: UnsafePointer<UInt8>, _ val: UInt64, _ buf: BytePtr) -> BytePtr {
    if val < 100_000_000 {
        return writeU32Len1To8(d, UInt32(truncatingIfNeeded: val), buf)
    } else if val < 100_000_000 &* 100_000_000 {
        let hgh = val / 100_000_000
        let low = UInt32(truncatingIfNeeded: val &- hgh &* 100_000_000)
        let mid = writeU32Len1To8(d, UInt32(truncatingIfNeeded: hgh), buf)
        return writeU32Len8(d, low, mid)
    } else {
        let tmp = val / 100_000_000
        let low = UInt32(truncatingIfNeeded: val &- tmp &* 100_000_000)
        let hgh = UInt32(truncatingIfNeeded: tmp / 10000)
        let mid = UInt32(truncatingIfNeeded: tmp &- UInt64(hgh) &* 10000)
        var buf = writeU32Len5To8(d, hgh, buf)
        buf = writeU32Len4(d, mid, buf)
        return writeU32Len8(d, low, buf)
    }
}

@inline(__always)
private func writeU64Len1To16(_ d: UnsafePointer<UInt8>, _ val: UInt64, _ buf: BytePtr) -> BytePtr {
    if val < 100_000_000 {
        return writeU32Len1To8(d, UInt32(truncatingIfNeeded: val), buf)
    } else {
        let hgh = val / 100_000_000
        let low = UInt32(truncatingIfNeeded: val &- hgh &* 100_000_000)
        let mid = writeU32Len1To8(d, UInt32(truncatingIfNeeded: hgh), buf)
        return writeU32Len8(d, low, mid)
    }
}

@inline(__always)
private func writeU64Len1To17(_ d: UnsafePointer<UInt8>, _ val: UInt64, _ buf: BytePtr) -> BytePtr {
    var buf = buf
    if val >= 100_000_000 &* 10_000_000 {
        let hgh = val / 100_000_000
        let low = UInt32(truncatingIfNeeded: val &- hgh &* 100_000_000)
        let one = UInt32(truncatingIfNeeded: hgh / 100_000_000)
        let mid = UInt32(truncatingIfNeeded: hgh &- UInt64(one) &* 100_000_000)
        buf.pointee = UInt8(truncatingIfNeeded: one) &+ 0x30
        buf += one > 0 ? 1 : 0
        buf = writeU32Len8(d, mid, buf)
        return writeU32Len8(d, low, buf)
    } else if val >= 100_000_000 {
        let hgh = val / 100_000_000
        let low = UInt32(truncatingIfNeeded: val &- hgh &* 100_000_000)
        buf = writeU32Len1To8(d, UInt32(truncatingIfNeeded: hgh), buf)
        return writeU32Len8(d, low, buf)
    } else {
        return writeU32Len1To8(d, UInt32(truncatingIfNeeded: val), buf)
    }
}

@inline(__always)
private func writeU32Len7To9Trim(_ t: Tables, _ val: UInt32, _ buf: BytePtr) -> BytePtr {
    let d = t.digit
    let z = t.decTrailingZero
    var buf = buf
    let abbcc = val / 10000
    let ddee = val &- abbcc &* 10000
    let abb = UInt32(truncatingIfNeeded: (UInt64(abbcc) &* 167_773) >> 24)
    let a = (abb &* 41) >> 12
    let bb = abb &- a &* 100
    let cc = abbcc &- abb &* 100

    buf[0] = UInt8(truncatingIfNeeded: a &+ 0x30)
    buf += a > 0 ? 1 : 0
    let lz: UInt32 = (bb < 10 && a == 0) ? 1 : 0
    copy2(buf, d + Int(bb &* 2 &+ lz))
    buf -= Int(lz)
    copy2(buf + 2, d + Int(cc &* 2))

    if ddee != 0 {
        let dd = (ddee &* 5243) >> 19
        let ee = ddee &- dd &* 100
        copy2(buf + 4, d + Int(dd &* 2))
        copy2(buf + 6, d + Int(ee &* 2))
        let tz1 = Int(z[Int(dd)])
        let tz2 = Int(z[Int(ee)])
        let tz = select(ee != 0, tz2, tz1 &+ 2)
        return buf + (8 &- tz)
    } else {
        let tz1 = Int(z[Int(bb)])
        let tz2 = Int(z[Int(cc)])
        let tz = select(cc != 0, tz2, tz1 &+ tz2)
        return buf + (4 &- tz)
    }
}

@inline(__always)
private func writeU64Len16To17Trim(_ t: Tables, _ val: UInt64, _ buf: BytePtr) -> BytePtr {
    let d = t.digit
    let z = t.decTrailingZero
    var buf = buf
    let abbccddee = UInt32(truncatingIfNeeded: val / 100_000_000)
    let ffgghhii = UInt32(truncatingIfNeeded: val &- UInt64(abbccddee) &* 100_000_000)
    let abbcc = abbccddee / 10000
    let ddee = abbccddee &- abbcc &* 10000
    let abb = UInt32(truncatingIfNeeded: (UInt64(abbcc) &* 167_773) >> 24)
    let a = (abb &* 41) >> 12
    let bb = abb &- a &* 100
    let cc = abbcc &- abb &* 100
    buf[0] = UInt8(truncatingIfNeeded: a &+ 0x30)
    buf += a > 0 ? 1 : 0
    copy2(buf, d + Int(bb &* 2))
    copy2(buf + 2, d + Int(cc &* 2))

    if ffgghhii != 0 {
        let dd = (ddee &* 5243) >> 19
        let ee = ddee &- dd &* 100
        let ffgg = UInt32(truncatingIfNeeded: (UInt64(ffgghhii) &* 109_951_163) >> 40)
        let hhii = ffgghhii &- ffgg &* 10000
        let ff = (ffgg &* 5243) >> 19
        let gg = ffgg &- ff &* 100
        copy2(buf + 4, d + Int(dd &* 2))
        copy2(buf + 6, d + Int(ee &* 2))
        copy2(buf + 8, d + Int(ff &* 2))
        copy2(buf + 10, d + Int(gg &* 2))
        if hhii != 0 {
            let hh = (hhii &* 5243) >> 19
            let ii = hhii &- hh &* 100
            copy2(buf + 12, d + Int(hh &* 2))
            copy2(buf + 14, d + Int(ii &* 2))
            let tz1 = Int(z[Int(hh)])
            let tz2 = Int(z[Int(ii)])
            let tz = select(ii != 0, tz2, tz1 &+ 2)
            return buf + (16 &- tz)
        } else {
            let tz1 = Int(z[Int(ff)])
            let tz2 = Int(z[Int(gg)])
            let tz = select(gg != 0, tz2, tz1 &+ 2)
            return buf + (12 &- tz)
        }
    } else {
        if ddee != 0 {
            let dd = (ddee &* 5243) >> 19
            let ee = ddee &- dd &* 100
            copy2(buf + 4, d + Int(dd &* 2))
            copy2(buf + 6, d + Int(ee &* 2))
            let tz1 = Int(z[Int(dd)])
            let tz2 = Int(z[Int(ee)])
            let tz = select(ee != 0, tz2, tz1 &+ 2)
            return buf + (8 &- tz)
        } else {
            let tz1 = Int(z[Int(bb)])
            let tz2 = Int(z[Int(cc)])
            let tz = select(cc != 0, tz2, tz1 &+ tz2)
            return buf + (4 &- tz)
        }
    }
}

@inline(__always)
private func writeF32Exp(_ d: UnsafePointer<UInt8>, _ exp: Int, _ buf: BytePtr) -> BytePtr {
    var buf = buf
    var exp = exp
    store16(buf, pat16(0x65, 0x2D))
    buf += 2 &- (exp >= 0 ? 1 : 0)
    exp = exp < 0 ? 0 &- exp : exp
    let lz = exp < 10 ? 1 : 0
    copy2(buf, d + (exp &* 2 &+ lz))
    return buf + (2 &- lz)
}

@inline(__always)
private func writeF64Exp(_ d: UnsafePointer<UInt8>, _ exp: Int, _ buf: BytePtr) -> BytePtr {
    var buf = buf
    var exp = exp
    store16(buf, pat16(0x65, 0x2D))
    buf += 2 &- (exp >= 0 ? 1 : 0)
    exp = exp < 0 ? 0 &- exp : exp
    if exp < 100 {
        let lz = exp < 10 ? 1 : 0
        copy2(buf, d + (exp &* 2 &+ lz))
        return buf + (2 &- lz)
    } else {
        let hi = (UInt32(truncatingIfNeeded: exp) &* 656) >> 16
        let lo = UInt32(truncatingIfNeeded: exp) &- hi &* 100
        buf[0] = UInt8(truncatingIfNeeded: hi) &+ 0x30
        copy2(buf + 1, d + Int(lo &* 2))
        return buf + 3
    }
}

@inline(__always)
private func divPow10(_ t: Tables, _ num: UInt64, _ exp: Int) -> (div: UInt64, mod: UInt64, p10: UInt64) {
    let m = t.divPow10 + exp &* 4
    let p10 = m[0]
    let hi = u128Mul(num >> m[2], m[1]).hi
    let div = hi >> m[3]
    return (div, num &- div &* p10, p10)
}

@inline(__always)
private func u64RoundToOdd(_ u: UInt64, _ cp: UInt32) -> UInt32 {
    let r = u128Mul(UInt64(cp), u)
    let yHi = UInt32(truncatingIfNeeded: r.hi)
    let yLo = UInt32(truncatingIfNeeded: r.lo >> 32)
    return yHi | UInt32(truncatingIfNeeded: bit(yLo > 1))
}

@inline(__always)
private func u128RoundToOdd(_ hi: UInt64, _ lo: UInt64, _ cp: UInt64) -> UInt64 {
    let x = u128Mul(cp, lo)
    let y = u128MulAdd(cp, hi, x.hi)
    return y.hi | bit(y.lo > 1)
}

@_transparent
private func f32BinToDec(_ t: Tables, _ sigRaw: UInt32, _ expRaw: UInt32, _ sigBin: UInt32, _ expBin: Int) -> (sig: UInt32, exp: Int) {
    var p10Hi: UInt64 = 0
    var p10Lo: UInt64 = 0

    fast: if _fastPath(sigRaw != 0) {
        let k = (expBin &* 315_653) >> 20
        let h = expBin &+ (((0 &- k) &* 217_707) >> 16)
        pow10TableGetSig(t, 0 &- k, &p10Hi, &p10Lo)

        let cb = sigBin &<< UInt32(truncatingIfNeeded: h &+ 1)
        let r = u128Mul(UInt64(cb), p10Hi)
        let sHi = UInt32(truncatingIfNeeded: r.hi)
        let sLo = UInt32(truncatingIfNeeded: r.lo >> 32)
        // yyjson has `mod = s_hi % 10; dec = s_hi - mod`, and its compiler takes `dec` from the
        // quotient it already holds. Written that way here it does not, and `dec` costs a copy
        // and a subtraction more on the way to every number's digits.
        let dec = (sHi / 10) &* 10
        let mod = sHi &- dec

        let c = (mod &<< (32 - 4)) | (sLo >> 4)
        let halfUlp = UInt32(truncatingIfNeeded: p10Hi &>> UInt64(truncatingIfNeeded: 32 &+ 4 &- h))

        let w1Inside = sLo >= (1 << 31)
        if _slowPath(sLo == (1 << 31)) { break fast }
        let u0Inside = halfUlp >= c
        if _slowPath(halfUlp == c) { break fast }
        let t0: UInt32 = 10 << (32 - 4)
        let t1 = c &+ halfUlp
        let w0Inside = t1 >= t0
        if _slowPath(t0 &- t1 <= 1) { break fast }

        let trim = bit(u0Inside) | bit(w0Inside)
        let add10 = UInt32(truncatingIfNeeded: bit(w0Inside)) &* 10
        let add1 = mod &+ UInt32(truncatingIfNeeded: bit(w1Inside))
        return (dec &+ select(trim != 0, add10, add1), k)
    }

    let irregular = sigRaw == 0 && expRaw > 1
    let cbl = 4 &* sigBin &- 2 &+ (irregular ? 1 : 0)
    let cb = 4 &* sigBin
    let cbr = 4 &* sigBin &+ 2

    let k = (expBin &* 315_653 &- (irregular ? 131_237 : 0)) >> 20
    let h = expBin &+ (((0 &- k) &* 217_707) >> 16) &+ 1
    pow10TableGetSig(t, 0 &- k, &p10Hi, &p10Lo)
    p10Hi &+= 1

    let sh = UInt32(truncatingIfNeeded: h)
    let vbl = u64RoundToOdd(p10Hi, cbl &<< sh)
    let vb = u64RoundToOdd(p10Hi, cb &<< sh)
    let vbr = u64RoundToOdd(p10Hi, cbr &<< sh)
    let lower = vbl &+ (sigBin & 1)
    let upper = vbr &- (sigBin & 1)

    let s = vb / 4
    if s >= 10 {
        let sp = s / 10
        let u0Inside = lower <= 40 &* sp
        let w0Inside = upper >= 40 &* sp &+ 40
        if u0Inside != w0Inside {
            return (sp &* 10 &+ select(w0Inside, 10, 0), k)
        }
    }
    let u1Inside = lower <= 4 &* s
    let w1Inside = upper >= 4 &* s &+ 4
    let mid = 4 &* s &+ 2
    let roundUp = bit(vb > mid) | (bit(vb == mid) & UInt64(s & 1))
    return (s &+ UInt32(truncatingIfNeeded: select(u1Inside != w1Inside, bit(w1Inside), roundUp)), k)
}

@_transparent
private func f64BinToDec(_ t: Tables, _ sigRaw: UInt64, _ expRaw: UInt32, _ sigBin: UInt64, _ expBin: Int) -> (sig: UInt64, exp: Int) {
    var p10Hi: UInt64 = 0
    var p10Lo: UInt64 = 0

    fast: if _fastPath(sigRaw != 0) {
        let k = (expBin &* 315_653) >> 20
        let h = expBin &+ (((0 &- k) &* 217_707) >> 16)
        pow10TableGetSig(t, 0 &- k, &p10Hi, &p10Lo)

        let cb = sigBin &<< UInt64(truncatingIfNeeded: h &+ 1)
        let r0 = u128Mul(cb, p10Lo)
        let r = u128MulAdd(cb, p10Hi, r0.hi)
        let sHi = r.hi
        let sLo = r.lo
        let dec = (sHi / 10) &* 10
        let mod = sHi &- dec

        let c = (mod &<< (64 - 4)) | (sLo >> 4)
        let halfUlp = p10Hi &>> UInt64(truncatingIfNeeded: 4 &- h)

        let w1Inside = sLo >= (1 << 63)
        let u0Inside = halfUlp >= c
        // yyjson leaves on `sLo == 1 << 63` before it looks at `c`. With that exit on its own, the
        // optimizer moves the high half of the product below it, the carry out of the low half
        // has to be saved in a register across the branch, and the add-with-carry that C gets
        // becomes three instructions on the path every later step waits for. One exit that
        // needs `c` keeps both halves together.
        if _slowPath(bit(sLo == (1 << 63)) | bit(halfUlp == c) != 0) { break fast }
        let t0: UInt64 = 10 << (64 - 4)
        let t1 = c &+ halfUlp
        let w0Inside = t1 >= t0
        if _slowPath(t0 &- t1 <= 1) { break fast }

        let trim = bit(u0Inside) | bit(w0Inside)
        let add10 = bit(w0Inside) &* 10
        let add1 = mod &+ bit(w1Inside)
        return (dec &+ select(trim != 0, add10, add1), k)
    }

    let irregular = sigRaw == 0 && expRaw > 1
    let cbl = 4 &* sigBin &- 2 &+ (irregular ? 1 : 0)
    let cb = 4 &* sigBin
    let cbr = 4 &* sigBin &+ 2

    let k = (expBin &* 315_653 &- (irregular ? 131_237 : 0)) >> 20
    let h = expBin &+ (((0 &- k) &* 217_707) >> 16) &+ 1
    pow10TableGetSig(t, 0 &- k, &p10Hi, &p10Lo)
    p10Lo &+= 1

    let sh = UInt64(truncatingIfNeeded: h)
    let vbl = u128RoundToOdd(p10Hi, p10Lo, cbl &<< sh)
    let vb = u128RoundToOdd(p10Hi, p10Lo, cb &<< sh)
    let vbr = u128RoundToOdd(p10Hi, p10Lo, cbr &<< sh)
    let lower = vbl &+ (sigBin & 1)
    let upper = vbr &- (sigBin & 1)

    let s = vb / 4
    if s >= 10 {
        let sp = s / 10
        let u0Inside = lower <= 40 &* sp
        let w0Inside = upper >= 40 &* sp &+ 40
        if u0Inside != w0Inside {
            return (sp &* 10 &+ select(w0Inside, 10, 0), k)
        }
    }
    let u1Inside = lower <= 4 &* s
    let w1Inside = upper >= 4 &* s &+ 4
    let mid = 4 &* s &+ 2
    let roundUp = bit(vb > mid) | (bit(vb == mid) & s & 1)
    return (s &+ select(u1Inside != w1Inside, bit(w1Inside), roundUp), k)
}

@inline(__always)
private func f64BinToDecFast(_ t: Tables, _ sigRaw: UInt64, _ expRaw: UInt32, _ sigBin: UInt64, _ expBin: Int) -> (sig: UInt64, exp: Int, roundUp: UInt64) {
    var p10Hi: UInt64 = 0
    var p10Lo: UInt64 = 0
    let irregular = sigRaw == 0 && expRaw > 1

    let k = (expBin &* 315_653 &- (irregular ? 131_237 : 0)) >> 20
    let h = expBin &+ (((0 &- k) &* 217_707) >> 16)
    pow10TableGetSig(t, 0 &- k, &p10Hi, &p10Lo)

    let cb = sigBin &<< UInt64(truncatingIfNeeded: h &+ 1)
    let r0 = u128Mul(cb, p10Lo)
    let r = u128MulAdd(cb, p10Hi, r0.hi)

    let u = bit(r.lo >= (irregular ? 0x5555_5555_5555_5555 : (1 << 63)))
    return (r.hi &+ u, k, u)
}

@inline(__always)
private func writeInfOrNan(_ buf: BytePtr, _ flg: UInt32, _ sigRaw: UInt64, _ sign: Bool) -> BytePtr? {
    var buf = buf
    if _slowPath(flg & wfInfAndNanAsNull != 0) {
        store32(buf, pat32(0x6E, 0x75, 0x6C, 0x6C))
        return buf + 4
    }
    if _slowPath(flg & wfAllowInfAndNan != 0) {
        if sigRaw == 0 {
            buf[0] = 0x2D
            buf += sign ? 1 : 0
            store64(buf, pat64(0x49, 0x6E, 0x66, 0x69, 0x6E, 0x69, 0x74, 0x79))
            return buf + 8
        } else {
            store32(buf, pat32(0x4E, 0x61, 0x4E, 0x00))
            return buf + 3
        }
    }
    return nil
}

@inline(__always)
private func fillZeros32(_ buf: BytePtr) {
    let zeros: UInt64 = 0x3030_3030_3030_3030
    store64(buf, zeros)
    store64(buf + 8, zeros)
    store64(buf + 16, zeros)
    store64(buf + 24, zeros)
}

@inline(__always)
private func move8(_ dst: BytePtr, _ src: BytePtr) {
    let v = load64(src)
    store64(dst, v)
}

@inline(__always)
private func move16(_ dst: BytePtr, _ src: BytePtr) {
    let a = load64(src)
    let b = load64(src + 8)
    store64(dst, a)
    store64(dst + 8, b)
}

@inline(__always)
private func maxPtr(_ a: BytePtr, _ b: BytePtr) -> BytePtr {
    ptrAddr(a) < ptrAddr(b) ? b : a
}

@inline(never)
func writeF32Raw(_ t: Tables, _ buf: BytePtr, _ rawF64: UInt64, _ flg: UInt32) -> BytePtr? {
    var buf = buf
    let raw = Float(Double(bitPattern: rawF64)).bitPattern

    let sign = (raw >> UInt32(f32Bits - 1)) != 0
    let sigRaw = raw & f32SigMask
    let expRaw = (raw & f32ExpMask) >> UInt32(f32SigBits)

    if _slowPath(expRaw == (1 << UInt32(f32ExpBits)) - 1) {
        return writeInfOrNan(buf, flg, UInt64(sigRaw), sign)
    }

    buf[0] = 0x2D
    buf += sign ? 1 : 0

    if (raw &<< 1) == 0 {
        store32(buf, pat32(0x30, 0x2E, 0x30, 0x00))
        return buf + 3
    }

    if _fastPath(expRaw != 0) {
        let sigBin = sigRaw | (1 << UInt32(f32SigBits))
        let expBin = Int(expRaw) &- f32ExpBias &- f32SigBits

        if (0 &- f32SigBits <= expBin && expBin <= 0) && (sigBin.trailingZeroBitCount >= 0 &- expBin) {
            let sigDec = sigBin &>> UInt32(truncatingIfNeeded: 0 &- expBin)
            buf = writeU32Len1To8(t.digit, sigDec, buf)
            store16(buf, pat16(0x2E, 0x30))
            return buf + 2
        }

        let dec = f32BinToDec(t, sigRaw, expRaw, sigBin, expBin)
        let sigDec = dec.sig
        var expDec = dec.exp
        let sigLen = 7 &+ (sigDec >= 10_000_000 ? 1 : 0) &+ (sigDec >= 100_000_000 ? 1 : 0)
        let dotOfs = sigLen &+ expDec

        if -6 < dotOfs && dotOfs <= 21 {
            fillZeros32(buf)
            let noPreZero = dotOfs > 0
            let preOfs = noPreZero ? 0 : (2 &- dotOfs)
            let numHdr = buf + preOfs
            var numEnd = writeU32Len7To9Trim(t, sigDec, numHdr)
            let numSepPos = noPreZero ? dotOfs : 0
            let numSep = numHdr + numSepPos
            move8(numSep + (noPreZero ? 1 : 0), numSep)
            numEnd += noPreZero ? 1 : 0
            let dotSetPos = dotOfs > 1 ? dotOfs : 1
            buf[dotSetPos] = 0x2E
            let dotEnd = buf + (dotOfs &+ 2)
            return maxPtr(dotEnd, numEnd)
        } else {
            var end = writeU32Len7To9Trim(t, sigDec, buf + 1)
            end -= (end == buf + 2) ? 1 : 0
            expDec &+= sigLen &- 1
            buf[0] = buf[1]
            buf[1] = 0x2E
            return writeF32Exp(t.digit, expDec, end)
        }
    } else {
        let sigBin = sigRaw
        let expBin = 1 &- f32ExpBias &- f32SigBits
        let dec = f32BinToDec(t, sigRaw, expRaw, sigBin, expBin)
        let sigDec = dec.sig
        var expDec = dec.exp
        var end = writeU32Len1To8(t.digit, sigDec, buf + 1)
        buf[0] = buf[1]
        buf[1] = 0x2E
        expDec &+= (end - buf) &- 2
        end -= (end - 1).pointee == 0x30 ? 1 : 0
        end -= (end - 1).pointee == 0x30 ? 1 : 0
        while (end - 1).pointee == 0x30 { end -= 1 }
        end -= (end - 1).pointee == 0x2E ? 1 : 0
        return writeF32Exp(t.digit, expDec, end)
    }
}

@inline(never)
func writeF64Raw(_ t: Tables, _ buf: BytePtr, _ raw: UInt64, _ flg: UInt32) -> BytePtr? {
    writeF64RawInline(t, buf, raw, flg)
}

#if arch(x86_64) && (os(Linux) || canImport(Darwin))
@inline(never)
func writeF64RawCarrying(_ t: Tables, _ buf: BytePtr, _ raw: UInt64, _ flg: UInt32, _ val: ValPtr) -> (cur: BytePtr?, val: ValPtr) {
    (writeF64RawInline(t, buf, raw, flg), val)
}

@_transparent
func writeNumCarrying(_ t: Tables, _ cur: BytePtr, _ val: inout ValPtr, _ flg: UInt32) -> BytePtr? {
    let tag = val.pointee.tag
    if tag & UInt64(subtypeReal) == 0 {
        let pos = val.pointee.uni
        let neg = ~pos &+ 1
        let sign = (tag >> UInt64(subtypeSInt.trailingZeroBitCount)) & (pos >> 63)
        cur.pointee = 0x2D
        return writeU64(t.digit, sign != 0 ? neg : pos, cur + Int(truncatingIfNeeded: sign))
    } else {
        let raw = val.pointee.uni
        let valFmt = UInt32(truncatingIfNeeded: tag >> 32)
        let allFmt = flg
        let fmt = valFmt | allFmt
        if _fastPath((fmt >> (32 - writeFPFlagBits)) == 0) {
            let written = writeF64RawCarrying(t, cur, raw, flg, val)
            val = written.val
            return written.cur
        } else if (fmt >> (32 - writeFPPrecBits)) != 0 {
            let valPrec = valFmt >> (32 - writeFPPrecBits)
            let allPrec = allFmt >> (32 - writeFPPrecBits)
            let prec = valPrec != 0 ? valPrec : allPrec
            return writeF64RawFixed(t, cur, raw, flg, prec)
        } else {
            if fmt & wfFPToFloat != 0 {
                return writeF32Raw(t, cur, raw, flg)
            } else {
                return writeF64Raw(t, cur, raw, flg)
            }
        }
    }
}
#endif

@_transparent
func writeF64RawInline(_ t: Tables, _ buf: BytePtr, _ raw: UInt64, _ flg: UInt32) -> BytePtr? {
    var buf = buf
    let sign = (raw >> UInt64(f64Bits - 1)) != 0
    let sigRaw = raw & f64SigMask
    // The exponent is tested and computed with as one 64-bit field. With the tests on a
    // `UInt32` and the arithmetic on `Int(expRaw)` the field was masked twice.
    let expField = (raw & f64ExpMask) >> UInt64(f64SigBits)
    let expRaw = UInt32(truncatingIfNeeded: expField)

    if _slowPath(expField == (1 << UInt64(f64ExpBits)) - 1) {
        return writeInfOrNan(buf, flg, sigRaw, sign)
    }

    buf[0] = 0x2D
    buf += sign ? 1 : 0

    if (raw &<< 1) == 0 {
        store32(buf, pat32(0x30, 0x2E, 0x30, 0x00))
        return buf + 3
    }

    if _fastPath(expField != 0) {
        let sigBin = sigRaw | (1 << UInt64(f64SigBits))
        let expBin = Int(truncatingIfNeeded: expField) &- f64ExpBias &- f64SigBits

        if (0 &- f64SigBits <= expBin && expBin <= 0) && (sigBin.trailingZeroBitCount >= 0 &- expBin) {
            let sigDec = sigBin &>> UInt64(truncatingIfNeeded: 0 &- expBin)
            buf = writeU64Len1To16(t.digit, sigDec, buf)
            store16(buf, pat16(0x2E, 0x30))
            return buf + 2
        }

        let dec = f64BinToDec(t, sigRaw, expRaw, sigBin, expBin)
        let sigDec = dec.sig
        var expDec = dec.exp
        let sigLen = 16 &+ (sigDec >= 100_000_000 &* 100_000_000 ? 1 : 0)
        let dotOfs = sigLen &+ expDec

        if -6 < dotOfs && dotOfs <= 21 {
            fillZeros32(buf)
            let noPreZero = dotOfs > 0
            let preOfs = noPreZero ? 0 : (2 &- dotOfs)
            let numHdr = buf + preOfs
            var numEnd = writeU64Len16To17Trim(t, sigDec, numHdr)
            let numSepPos = noPreZero ? dotOfs : 0
            let numSep = numHdr + numSepPos
            move16(numSep + (noPreZero ? 1 : 0), numSep)
            numEnd += noPreZero ? 1 : 0
            let dotSetPos = dotOfs > 1 ? dotOfs : 1
            buf[dotSetPos] = 0x2E
            let dotEnd = buf + (dotOfs &+ 2)
            return maxPtr(dotEnd, numEnd)
        } else {
            var end = writeU64Len16To17Trim(t, sigDec, buf + 1)
            end -= (end == buf + 2) ? 1 : 0
            expDec &+= sigLen &- 1
            buf[0] = buf[1]
            buf[1] = 0x2E
            return writeF64Exp(t.digit, expDec, end)
        }
    } else {
        let sigBin = sigRaw
        let expBin = 1 &- f64ExpBias &- f64SigBits
        let dec = f64BinToDec(t, sigRaw, expRaw, sigBin, expBin)
        let sigDec = dec.sig
        var expDec = dec.exp
        var end = writeU64Len1To17(t.digit, sigDec, buf + 1)
        buf[0] = buf[1]
        buf[1] = 0x2E
        expDec &+= (end - buf) &- 2
        end -= (end - 1).pointee == 0x30 ? 1 : 0
        end -= (end - 1).pointee == 0x30 ? 1 : 0
        while (end - 1).pointee == 0x30 { end -= 1 }
        end -= (end - 1).pointee == 0x2E ? 1 : 0
        return writeF64Exp(t.digit, expDec, end)
    }
}

@inline(never)
func writeF64RawFixed(_ t: Tables, _ buf: BytePtr, _ raw: UInt64, _ flg: UInt32, _ prec: UInt32) -> BytePtr? {
    var buf = buf
    let d = t.digit

    let sign = (raw >> UInt64(f64Bits - 1)) != 0
    let sigRaw = raw & f64SigMask
    let expField = (raw & f64ExpMask) >> UInt64(f64SigBits)
    let expRaw = UInt32(truncatingIfNeeded: expField)

    if _slowPath(expField == (1 << UInt64(f64ExpBits)) - 1) {
        return writeInfOrNan(buf, flg, sigRaw, sign)
    }

    buf[0] = 0x2D
    buf += sign ? 1 : 0

    if (raw &<< 1) == 0 {
        store32(buf, pat32(0x30, 0x2E, 0x30, 0x00))
        return buf + 3
    }

    if _fastPath(expField != 0) {
        let sigBin = sigRaw | (1 << UInt64(f64SigBits))
        let expBin = Int(truncatingIfNeeded: expField) &- f64ExpBias &- f64SigBits

        if (0 &- f64SigBits <= expBin && expBin <= 0) && (sigBin.trailingZeroBitCount >= 0 &- expBin) {
            let sigDec = sigBin &>> UInt64(truncatingIfNeeded: 0 &- expBin)
            buf = writeU64Len1To16(d, sigDec, buf)
            store16(buf, pat16(0x2E, 0x30))
            return buf + 2
        }

        if (raw &<< 1) < (0x444B_1AE4_D6E2_EF50 &<< 1) {
            let fast = f64BinToDecFast(t, sigRaw, expRaw, sigBin, expBin)
            var sigDec = fast.sig
            var expDec = fast.exp
            var sigLen = 16 &+ Int(bit(sigDec >= 100_000_000 &* 100_000_000))

            if expDec < -1 {
                let sigLenCut = 0 &- expDec &- Int(prec)
                if sigLenCut > sigLen {
                    store32(buf, pat32(0x30, 0x2E, 0x30, 0x00))
                    return buf + 3
                }
                if sigLenCut > 0 {
                    sigDec &-= fast.roundUp
                    sigLen = 16 &+ Int(bit(sigDec >= 100_000_000 &* 100_000_000))
                    let r = divPow10(t, sigDec, sigLenCut)
                    sigDec = r.div &+ bit(r.mod >= r.p10 / 2)
                    expDec &+= sigLenCut
                    sigLen &-= sigLenCut
                    if sigLen >= 0 && sigDec >= t.divPow10[sigLen &* 4] {
                        sigLen &+= 1
                    }
                }
                if sigLen <= 0 {
                    store32(buf, pat32(0x30, 0x2E, 0x30, 0x00))
                    return buf + 3
                }
            }

            fillZeros32(buf)
            let dotOfs = sigLen &+ expDec
            let noPreZero = dotOfs > 0
            let preOfs = noPreZero ? 0 : (1 &- dotOfs)
            let numHdr = buf + preOfs
            var numEnd = writeU64Len1To17(d, sigDec, numHdr)
            let numSepPos = noPreZero ? dotOfs : (0 &- dotOfs)
            let numSep = buf + numSepPos
            move16(numSep + 1, numSep)
            numEnd += expDec < 0 ? 1 : 0
            let dotSetPos = dotOfs > 1 ? dotOfs : 1
            buf[dotSetPos] = 0x2E

            buf += dotSetPos &+ 2
            buf = maxPtr(buf, numEnd)
            buf -= (buf - 1).pointee == 0x30 ? 1 : 0
            buf -= (buf - 1).pointee == 0x30 ? 1 : 0
            while (buf - 1).pointee == 0x30 { buf -= 1 }
            buf += (buf - 1).pointee == 0x2E ? 1 : 0
            return buf
        } else {
            let dec = f64BinToDec(t, sigRaw, expRaw, sigBin, expBin)
            let sigDec = dec.sig
            var expDec = dec.exp
            let sigLen = 16 &+ (sigDec >= 100_000_000 &* 100_000_000 ? 1 : 0)
            var end = writeU64Len16To17Trim(t, sigDec, buf + 1)
            end -= (end == buf + 2) ? 1 : 0
            expDec &+= sigLen &- 1
            buf[0] = buf[1]
            buf[1] = 0x2E
            return writeF64Exp(d, expDec, end)
        }
    } else {
        store32(buf, pat32(0x30, 0x2E, 0x30, 0x00))
        return buf + 3
    }
}

@_transparent
func writeNum(_ t: Tables, _ cur: BytePtr, _ val: ValPtr, _ flg: UInt32) -> BytePtr? {
    writeNum(inline: false, t, cur, val, flg)
}

@_transparent
func writeNum(inline: Bool, _ t: Tables, _ cur: BytePtr, _ val: ValPtr, _ flg: UInt32) -> BytePtr? {
    let tag = val.pointee.tag
    if tag & UInt64(subtypeReal) == 0 {
        let pos = val.pointee.uni
        let neg = ~pos &+ 1
        let sign = (tag >> UInt64(subtypeSInt.trailingZeroBitCount)) & (pos >> 63)
        cur.pointee = 0x2D
        return writeU64(t.digit, sign != 0 ? neg : pos, cur + Int(truncatingIfNeeded: sign))
    } else {
        let raw = val.pointee.uni
        let valFmt = UInt32(truncatingIfNeeded: tag >> 32)
        let allFmt = flg
        let fmt = valFmt | allFmt
        if _fastPath((fmt >> (32 - writeFPFlagBits)) == 0) {
            return inline ? writeF64RawInline(t, cur, raw, flg) : writeF64Raw(t, cur, raw, flg)
        } else if (fmt >> (32 - writeFPPrecBits)) != 0 {
            let valPrec = valFmt >> (32 - writeFPPrecBits)
            let allPrec = allFmt >> (32 - writeFPPrecBits)
            let prec = valPrec != 0 ? valPrec : allPrec
            return writeF64RawFixed(t, cur, raw, flg, prec)
        } else {
            if fmt & wfFPToFloat != 0 {
                return writeF32Raw(t, cur, raw, flg)
            } else {
                return writeF64Raw(t, cur, raw, flg)
            }
        }
    }
}

func writeNumber(_ val: ValPtr?, _ buf: BytePtr?) -> BytePtr? {
    guard let val, var buf else { return nil }
    let t = tables
    let tag = val.pointee.tag
    switch UInt8(truncatingIfNeeded: tag) {
    case typeNum | subtypeUInt:
        buf = writeU64(t.digit, val.pointee.uni, buf)
        buf.pointee = 0
        return buf
    case typeNum | subtypeSInt:
        let pos = val.pointee.uni
        let neg = ~pos &+ 1
        let sign = Int64(bitPattern: pos) < 0
        buf.pointee = 0x2D
        buf = writeU64(t.digit, sign ? neg : pos, buf + (sign ? 1 : 0))
        buf.pointee = 0
        return buf
    case typeNum | subtypeReal:
        let raw = val.pointee.uni
        let fmt = UInt32(truncatingIfNeeded: tag >> 32)
        let flg = wfAllowInfAndNan
        let end: BytePtr?
        if _fastPath((fmt >> (32 - writeFPFlagBits)) == 0) {
            end = writeF64Raw(t, buf, raw, flg)
        } else if (fmt >> (32 - writeFPPrecBits)) != 0 {
            let prec = fmt >> (32 - writeFPPrecBits)
            end = writeF64RawFixed(t, buf, raw, flg, prec)
        } else {
            if fmt & wfFPToFloat != 0 {
                end = writeF32Raw(t, buf, raw, flg)
            } else {
                end = writeF64Raw(t, buf, raw, flg)
            }
        }
        if let end { end.pointee = 0 }
        return end
    default:
        return nil
    }
}
