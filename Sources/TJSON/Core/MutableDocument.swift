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

let mutDocStrPoolInitSize = 0x100
let mutDocStrPoolMaxSize = 0x1000_0000
let mutDocValPoolInitSize = 0x10 &* MemoryLayout<RawMutableValue>.stride
let mutDocValPoolMaxSize = 0x100_0000 &* MemoryLayout<RawMutableValue>.stride

@inline(__always)
private func strPoolRelease(_ pool: RawStrPool, _ alc: JSONAllocator) {
    var chunk = pool.chunks
    while let c = chunk {
        chunk = c.pointee.next
        alc.free(alc.context, c)
    }
}

@inline(__always)
private func valPoolRelease(_ pool: RawValPool, _ alc: JSONAllocator) {
    var chunk = pool.chunks
    while let c = chunk {
        chunk = c.pointee.next
        alc.free(alc.context, c)
    }
}

@usableFromInline
func strPoolGrow(_ doc: MutDocPtr, _ len: Int) -> Bool {
    let hdrSize = UInt(MemoryLayout<RawStrChunk>.stride)
    let maxLen = UInt.max &- hdrSize
    if _slowPath(UInt(bitPattern: len) > maxLen) { return false }
    var size = UInt(bitPattern: len) &+ hdrSize
    let chunkSize = UInt(bitPattern: doc.pointee.strPool.chunkSize)
    let chunkSizeMax = UInt(bitPattern: doc.pointee.strPool.chunkSizeMax)
    size = max(chunkSize, size)
    guard let raw = doc.pointee.alc.malloc(doc.pointee.alc.context, Int(bitPattern: size)) else { return false }
    let chunk = raw.assumingMemoryBound(to: RawStrChunk.self)

    chunk.pointee.next = doc.pointee.strPool.chunks
    chunk.pointee.chunkSize = Int(bitPattern: size)
    doc.pointee.strPool.chunks = chunk
    doc.pointee.strPool.cur = (raw + Int(bitPattern: hdrSize)).assumingMemoryBound(to: UInt8.self)
    doc.pointee.strPool.end = (raw + Int(bitPattern: size)).assumingMemoryBound(to: UInt8.self)

    size = min(chunkSize &* 2, chunkSizeMax)
    if size < chunkSize { size = chunkSizeMax }
    doc.pointee.strPool.chunkSize = Int(bitPattern: size)
    return true
}

@inlinable @inline(__always)
func valPoolPtr(_ doc: MutDocPtr) -> UnsafeMutablePointer<RawValPool> {
    (UnsafeMutableRawPointer(doc) + MemoryLayout<RawMutableDocument>.offset(of: \.valPool).unsafelyUnwrapped)
        .assumingMemoryBound(to: RawValPool.self)
}

@inlinable @inline(__always)
func alcPtr(_ doc: MutDocPtr) -> UnsafePointer<JSONAllocator> {
    UnsafePointer(
        (UnsafeMutableRawPointer(doc) + MemoryLayout<RawMutableDocument>.offset(of: \.alc).unsafelyUnwrapped)
            .assumingMemoryBound(to: JSONAllocator.self)
    )
}

@usableFromInline
func valPoolGrow(_ pool: UnsafeMutablePointer<RawValPool>, _ alc: UnsafePointer<JSONAllocator>, _ count: Int) -> Bool {
    let stride = UInt(MemoryLayout<RawMutableValue>.stride)
    let maxCount = UInt.max / stride &- 1
    if _slowPath(UInt(bitPattern: count) > maxCount) { return false }
    var size = (UInt(bitPattern: count) &+ 1) &* stride
    let chunkSize = UInt(bitPattern: pool.pointee.chunkSize)
    let chunkSizeMax = UInt(bitPattern: pool.pointee.chunkSizeMax)
    size = max(chunkSize, size)
    guard let raw = alc.pointee.malloc(alc.pointee.context, Int(bitPattern: size)) else { return false }
    let chunk = raw.assumingMemoryBound(to: RawValChunk.self)

    chunk.pointee.next = pool.pointee.chunks
    chunk.pointee.chunkSize = Int(bitPattern: size)
    pool.pointee.chunks = chunk
    pool.pointee.cur = raw.assumingMemoryBound(to: RawMutableValue.self) + 1
    pool.pointee.end = (raw + Int(bitPattern: size)).assumingMemoryBound(to: RawMutableValue.self)

    size = min(chunkSize &* 2, chunkSizeMax)
    if size < chunkSize { size = chunkSizeMax }
    pool.pointee.chunkSize = Int(bitPattern: size)
    return true
}

#if TJSON_POOL_VIA_DOC
@usableFromInline
func valPoolGrowDoc(_ doc: MutDocPtr, _ count: Int) -> Bool {
    let stride = UInt(MemoryLayout<RawMutableValue>.stride)
    let maxCount = UInt.max / stride &- 1
    if _slowPath(UInt(bitPattern: count) > maxCount) { return false }
    var size = (UInt(bitPattern: count) &+ 1) &* stride
    let chunkSize = UInt(bitPattern: doc.pointee.valPool.chunkSize)
    let chunkSizeMax = UInt(bitPattern: doc.pointee.valPool.chunkSizeMax)
    size = max(chunkSize, size)
    guard let raw = doc.pointee.alc.malloc(doc.pointee.alc.context, Int(bitPattern: size)) else { return false }
    let chunk = raw.assumingMemoryBound(to: RawValChunk.self)

    chunk.pointee.next = doc.pointee.valPool.chunks
    chunk.pointee.chunkSize = Int(bitPattern: size)
    doc.pointee.valPool.chunks = chunk
    doc.pointee.valPool.cur = raw.assumingMemoryBound(to: RawMutableValue.self) + 1
    doc.pointee.valPool.end = (raw + Int(bitPattern: size)).assumingMemoryBound(to: RawMutableValue.self)

    size = min(chunkSize &* 2, chunkSizeMax)
    if size < chunkSize { size = chunkSizeMax }
    doc.pointee.valPool.chunkSize = Int(bitPattern: size)
    return true
}
#endif

func mutDocSetStrPoolSize(_ doc: MutDocPtr?, _ len: Int) -> Bool {
    let hdrSize = UInt(MemoryLayout<RawStrChunk>.stride)
    let maxSize = UInt.max &- hdrSize
    guard let doc, len != 0, UInt(bitPattern: len) <= maxSize else { return false }
    doc.pointee.strPool.chunkSize = Int(bitPattern: UInt(bitPattern: len) &+ hdrSize)
    return true
}

func mutDocSetValPoolSize(_ doc: MutDocPtr?, _ count: Int) -> Bool {
    let stride = UInt(MemoryLayout<RawMutableValue>.stride)
    let maxCount = UInt.max / stride &- 1
    guard let doc, count != 0, UInt(bitPattern: count) <= maxCount else { return false }
    doc.pointee.valPool.chunkSize = Int(bitPattern: (UInt(bitPattern: count) &+ 1) &* stride)
    return true
}

func mutDocFree(_ doc: MutDocPtr?) {
    guard let doc else { return }
    let alc = doc.pointee.alc
    strPoolRelease(doc.pointee.strPool, alc)
    valPoolRelease(doc.pointee.valPool, alc)
    alc.free(alc.context, doc)
}

func mutDocNew(_ alc: JSONAllocator?) -> MutDocPtr? {
    let alc = alc ?? .default
    guard let raw = alc.malloc(alc.context, MemoryLayout<RawMutableDocument>.stride) else { return nil }
    let doc = raw.assumingMemoryBound(to: RawMutableDocument.self)
    doc.initialize(to: RawMutableDocument(
        root: nil,
        alc: alc,
        strPool: RawStrPool(
            cur: nil,
            end: nil,
            chunkSize: mutDocStrPoolInitSize,
            chunkSizeMax: mutDocStrPoolMaxSize,
            chunks: nil
        ),
        valPool: RawValPool(
            cur: nil,
            end: nil,
            chunkSize: mutDocValPoolInitSize,
            chunkSizeMax: mutDocValPoolMaxSize,
            chunks: nil
        )
    ))
    return doc
}

func docMutCopy(_ doc: DocPtr?, _ alc: JSONAllocator?) -> MutDocPtr? {
    guard let doc, let root = doc.pointee.root else { return nil }
    guard let mDoc = mutDocNew(alc) else { return nil }
    guard let mVal = valMutCopy(mDoc, root) else {
        mutDocFree(mDoc)
        return nil
    }
    mDoc.pointee.root = mVal
    return mDoc
}

func mutDocMutCopy(_ doc: MutDocPtr?, _ alc: JSONAllocator?) -> MutDocPtr? {
    guard let doc else { return nil }
    guard let root = doc.pointee.root else { return mutDocNew(alc) }

    guard let mDoc = mutDocNew(alc) else { return nil }
    guard let mVal = mutValMutCopy(mDoc, root) else {
        mutDocFree(mDoc)
        return nil
    }
    mDoc.pointee.root = mVal
    return mDoc
}

private let pairTag = UInt64(2) << tagBit | UInt64(typeArr)
private let pairOfs = UInt64(3 * MemoryLayout<RawValue>.stride)
private let flatCopyThreshold = 2

@inline(never)
private func valMutCopyFlat(_ mDoc: MutDocPtr, _ iArr: ValPtr, _ mArr: MutValPtr, _ count: Int) -> Bool {
    // yyjson links the elements of an array in one pass and copies them in a second, when its
    // loop reaches them. An array without nested values (most arrays of numbers) needs nothing
    // from the first pass that the second does not have at hand, so its elements are copied and
    // linked together here.
    var len = count
    var iElem = iArr + 1
    var mElem = mArr + 1
    let mFirst = mElem
    repeat {
        let tag = iElem.pointee.tag
        mElem.pointee.tag = tag
        mElem.pointee.uni = iElem.pointee.uni
        mElem.pointee.next = mElem + 1
        if UInt8(truncatingIfNeeded: tag) & 0x03 == typeRaw {
            guard let str = unsafeMutStrncpy(mDoc, iElem.str, Int(truncatingIfNeeded: tag >> tagBit)) else {
                mElem.pointee.uni = 0
                return false
            }
            mElem.pointee.uni = UInt64(truncatingIfNeeded: UInt(bitPattern: str))
        }
        iElem += 1
        mElem += 1
        len &-= 1
    } while len > 0
    (mElem - 1).pointee.next = mFirst
    mArr.pointee.uni = UInt64(truncatingIfNeeded: UInt(bitPattern: mElem - 1))
    return true
}

func valMutCopy(_ mDoc: MutDocPtr?, _ iVals: ValPtr?) -> MutValPtr? {
    guard let mDoc, let iVals else { return nil }
    let iEnd = iVals.nextSibling
    let iValsLen = Int(bitPattern: (UInt(bitPattern: iEnd) &- UInt(bitPattern: iVals)) / UInt(MemoryLayout<RawValue>.stride))
    guard let mVals = mutVal(mDoc, iValsLen) else { return nil }
    var iVal = iVals
    var mVal = mVals

    while iVal < iEnd {
        let tag = iVal.pointee.tag
        let type = UInt8(truncatingIfNeeded: tag) & typeMask
        mVal.pointee.tag = tag
        mVal.pointee.uni = iVal.pointee.uni
        // Comparing `type` against each of raw, string, array and object makes the optimizer build
        // a jump table, and that indirect jump is taken once per value. Where containers and
        // scalars alternate it has several live targets, which is slow to predict on AMD Zen.
        // Raw (1) and string (5) are the only types whose low two bits are 01, and testing those
        // bits keeps this a chain of ordinary conditional branches. Arrays (6) and objects (7) are
        // likewise the only types with bits 1 and 2 both set, so a second test sends every scalar
        // on to the next value; this loop is short enough that one instruction per value shows.
        if type & 0x03 == typeRaw {
            let strLen = Int(truncatingIfNeeded: tag >> tagBit)
            guard let str = unsafeMutStrncpy(mDoc, iVal.str, strLen) else {
                mVal.pointee.uni = 0
                return nil
            }
            mVal.pointee.uni = UInt64(truncatingIfNeeded: UInt(bitPattern: str))
        } else if type & (typeArr & typeObj) == typeArr & typeObj {
            if type == typeArr {
                var len = Int(truncatingIfNeeded: tag >> tagBit)
                // An array of two scalars that are not strings, and a longer array without nested
                // values, are copied whole here and in `valMutCopyFlat`. Both branches then fall
                // into the end of the loop's body like every other value: a second way back to
                // the top of this loop made the optimizer add a taken jump to every value.
                let flat = _slowPath(len > flatCopyThreshold) && iVal.isFlatArray
                let pair = tag == pairTag && iVal.pointee.uni == pairOfs
                    && UInt8(truncatingIfNeeded: (iVal + 1).pointee.tag) & 0x03 != typeRaw
                    && UInt8(truncatingIfNeeded: (iVal + 2).pointee.tag) & 0x03 != typeRaw
                if pair {
                    let mFirst = mVal + 1
                    let mSecond = mVal + 2
                    mFirst.pointee.tag = (iVal + 1).pointee.tag
                    mFirst.pointee.uni = (iVal + 1).pointee.uni
                    mFirst.pointee.next = mSecond
                    mSecond.pointee.tag = (iVal + 2).pointee.tag
                    mSecond.pointee.uni = (iVal + 2).pointee.uni
                    mSecond.pointee.next = mFirst
                    mVal.pointee.uni = UInt64(truncatingIfNeeded: UInt(bitPattern: mSecond))
                    iVal += 2
                    mVal += 2
                } else if _slowPath(flat) {
                    guard valMutCopyFlat(mDoc, iVal, mVal, len) else { return nil }
                    iVal += len
                    mVal += len
                } else if len > 0 {
                    var iiVal = iVal + 1
                    var mmVal = mVal + 1
                    while len > 1 {
                        len &-= 1
                        let ofs = iiVal.isContainer ? UInt(truncatingIfNeeded: iiVal.pointee.uni) : UInt(MemoryLayout<RawValue>.stride)
                        let mmNext = mmVal + Int(bitPattern: ofs / UInt(MemoryLayout<RawValue>.stride))
                        mmVal.pointee.next = mmNext
                        iiVal = UnsafeMutableRawPointer(iiVal).advanced(by: Int(bitPattern: ofs)).assumingMemoryBound(to: RawValue.self)
                        mmVal = mmNext
                    }
                    mmVal.pointee.next = mVal + 1
                    mVal.pointee.uni = UInt64(truncatingIfNeeded: UInt(bitPattern: mmVal))
                }
            } else {
                var len = Int(truncatingIfNeeded: tag >> tagBit)
                if len > 0 {
                    var iiKey = iVal + 1
                    var mmKey = mVal + 1
                    while len > 1 {
                        len &-= 1
                        let iiVal = iiKey + 1
                        let ofs = (iiVal.isContainer ? UInt(truncatingIfNeeded: iiVal.pointee.uni) : UInt(MemoryLayout<RawValue>.stride))
                            &+ UInt(MemoryLayout<RawValue>.stride)
                        let mmNextKey = mmKey + Int(bitPattern: ofs / UInt(MemoryLayout<RawValue>.stride))
                        mmKey.pointee.next = mmKey + 1
                        (mmKey + 1).pointee.next = mmNextKey
                        iiKey = UnsafeMutableRawPointer(iiKey).advanced(by: Int(bitPattern: ofs)).assumingMemoryBound(to: RawValue.self)
                        mmKey = mmNextKey
                    }
                    mmKey.pointee.next = mmKey + 1
                    (mmKey + 1).pointee.next = mVal + 1
                    mVal.pointee.uni = UInt64(truncatingIfNeeded: UInt(bitPattern: mmKey))
                }
            }
        }
        iVal += 1
        mVal += 1
    }
    return mVals
}

@inline(__always)
private func unsafeMutValMutCopy(_ mDoc: MutDocPtr, _ mVals: MutValPtr) -> MutValPtr? {
    guard let mVal = mutVal(mDoc, 1) else { return nil }
    let tag = mVals.pointee.tag
    mVal.pointee.tag = tag

    switch UInt8(truncatingIfNeeded: tag) & typeMask {
    case typeObj, typeArr:
        if tag >> tagBit > 0 {
            if !unsafeMutValMutCopyChildren(mDoc, mVals, mVal) { return nil }
        }
    case typeRaw, typeStr:
        let strLen = Int(truncatingIfNeeded: tag >> tagBit)
        let str = unsafeMutStrncpy(mDoc, mVals.str, strLen)
        mVal.pointee.uni = UInt64(truncatingIfNeeded: UInt(bitPattern: str))
        if str == nil { return nil }
    default:
        mVal.pointee.uni = mVals.pointee.uni
    }
    return mVal
}

@inline(never)
private func unsafeMutValMutCopyChildren(_ mDoc: MutDocPtr, _ mVals: MutValPtr, _ mVal: MutValPtr) -> Bool {
    // yyjson calls its copy function once for every value and takes every value from the pool
    // through the document, so each allocation loads the cursor that the one before it has just
    // stored. Here only a container with children makes a call, and the cursor stays in a local
    // for the length of the loop; it is written back around every call that reads it. `link` is
    // where the next copy's address goes: the parent's child slot first, then each copy's `next`.
    // Values and strings are still allocated in yyjson's order.
    let last = mVals.child.unsafelyUnwrapped
    var src = last
    var link = UnsafeMutableRawPointer(mVal) + MemoryLayout<UInt64>.size
    var cur = mDoc.pointee.valPool.cur
    var end = mDoc.pointee.valPool.end
    repeat {
        if _slowPath(cur == end) {
            mDoc.pointee.valPool.cur = cur
            if _slowPath(!valPoolGrow(valPoolPtr(mDoc), alcPtr(mDoc), 1)) {
                link.storeBytes(of: 0, as: UInt.self)
                return false
            }
            cur = mDoc.pointee.valPool.cur
            end = mDoc.pointee.valPool.end
        }
        let copy = cur.unsafelyUnwrapped
        cur = copy + 1
        let tag = src.pointee.tag
        copy.pointee.tag = tag
        link.storeBytes(of: copy, as: MutValPtr.self)
        link = UnsafeMutableRawPointer(copy) + 2 &* MemoryLayout<UInt64>.size

        switch UInt8(truncatingIfNeeded: tag) & typeMask {
        case typeObj, typeArr:
            if tag >> tagBit > 0 {
                mDoc.pointee.valPool.cur = cur
                if !unsafeMutValMutCopyChildren(mDoc, src, copy) {
                    link.storeBytes(of: 0, as: UInt.self)
                    return false
                }
                cur = mDoc.pointee.valPool.cur
                end = mDoc.pointee.valPool.end
            }
        case typeRaw, typeStr:
            let strLen = Int(truncatingIfNeeded: tag >> tagBit)
            let str = unsafeMutStrncpy(mDoc, src.str, strLen)
            copy.pointee.uni = UInt64(truncatingIfNeeded: UInt(bitPattern: str))
            if _slowPath(str == nil) {
                mDoc.pointee.valPool.cur = cur
                link.storeBytes(of: 0, as: UInt.self)
                return false
            }
        default:
            copy.pointee.uni = src.pointee.uni
        }
        src = src.next
    } while src != last
    link.storeBytes(of: mVal.pointee.uni, as: UInt64.self)
    mDoc.pointee.valPool.cur = cur
    return true
}

func mutValMutCopy(_ doc: MutDocPtr?, _ val: MutValPtr?) -> MutValPtr? {
    guard let doc, let val else { return nil }
    return unsafeMutValMutCopy(doc, val)
}

private func mutStat(_ val: MutValPtr, _ valSum: inout UInt, _ strSum: inout UInt) -> Bool {
    let type = val.typeBits
    valSum &+= 1
    if type == typeArr || type == typeObj {
        var child = val.child
        var len = UInt(truncatingIfNeeded: val.pointee.tag >> tagBit)
        len = len &<< (type == typeObj ? 1 : 0)
        valSum &+= len
        var i: UInt = 0
        while i < len {
            let c = child.unsafelyUnwrapped
            let stype = c.typeBits
            if stype == typeStr || stype == typeRaw {
                let strLen = UInt(truncatingIfNeeded: c.pointee.tag >> tagBit)
                if _slowPath(strLen >= UInt.max &- strSum) { return false }
                strSum &+= strLen &+ 1
            } else if stype == typeArr || stype == typeObj {
                if !mutStat(c, &valSum, &strSum) { return false }
                valSum &-= 1
            }
            child = c.pointee.next
            i &+= 1
        }
    } else if type == typeStr || type == typeRaw {
        let strLen = UInt(truncatingIfNeeded: val.pointee.tag >> tagBit)
        if _slowPath(strLen >= UInt.max &- strSum) { return false }
        strSum &+= strLen &+ 1
    }
    return true
}

@inline(__always)
private func imutCopy(
    _ val: ValPtr,
    _ buf: UnsafeMutablePointer<UInt8>?,
    _ mval: MutValPtr
) -> (val: ValPtr, buf: UnsafeMutablePointer<UInt8>?) {
    let type = mval.typeBits
    if type == typeArr || type == typeObj {
        return imutCopyContainer(val, buf, mval)
    } else if type == typeStr || type == typeRaw {
        let dst = buf.unsafelyUnwrapped
        let len = Int(truncatingIfNeeded: mval.pointee.tag >> tagBit)
        if len != 0 { copyBytes(dst, mval.str.unsafelyUnwrapped, len) }
        dst[len] = 0
        val.pointee.tag = mval.pointee.tag
        val.pointee.uni = UInt64(truncatingIfNeeded: UInt(bitPattern: dst))
        return (val + 1, dst + (len &+ 1))
    } else {
        val.pointee.tag = mval.pointee.tag
        val.pointee.uni = mval.pointee.uni
        return (val + 1, buf)
    }
}

@inline(never)
private func imutCopyContainer(
    _ val: ValPtr,
    _ buf: UnsafeMutablePointer<UInt8>?,
    _ mval: MutValPtr
) -> (val: ValPtr, buf: UnsafeMutablePointer<UInt8>?) {
    // yyjson threads the output cursors through memory (`yyjson_val **`, `char **`), which makes
    // every recursive call wait on a store-to-load forward. Passing and returning them by value
    // keeps them in registers; the value count is recovered from how far the cursor advanced.
    // yyjson also calls its copy function once for every value; here only a container makes a
    // call, and scalars and strings are copied inside this loop.
    var child = mval.child
    var len = UInt(truncatingIfNeeded: mval.pointee.tag >> tagBit)
    if mval.typeBits == typeObj {
        if len != 0 { child = child.unsafelyUnwrapped.next.pointee.next }
        len = len &<< 1
    } else {
        if len != 0 { child = child.unsafelyUnwrapped.pointee.next }
    }
    var next = val + 1
    var buf = buf
    var i: UInt = 0
    while i < len {
        let c = child.unsafelyUnwrapped
        (next, buf) = imutCopy(next, buf, c)
        child = c.pointee.next
        i &+= 1
    }
    val.pointee.tag = mval.pointee.tag
    val.pointee.uni = UInt64(truncatingIfNeeded: UInt(bitPattern: next) &- UInt(bitPattern: val))
    return (next, buf)
}

func mutDocImutCopy(_ mdoc: MutDocPtr?, _ alc: JSONAllocator?) -> DocPtr? {
    guard let mdoc else { return nil }
    return mutValImutCopy(mdoc.pointee.root, alc)
}

func mutValImutCopy(_ mval: MutValPtr?, _ alc: JSONAllocator?) -> DocPtr? {
    var valNum: UInt = 0
    var strSum: UInt = 0
    var strHdr: UnsafeMutablePointer<UInt8>? = nil
    guard let mval else { return nil }
    let alc = alc ?? .default

    if !mutStat(mval, &valNum, &strSum) { return nil }
    if _slowPath(strSum == UInt.max) { return nil }

    let hdrSize = sizeAlignUp(MemoryLayout<RawDocument>.stride, MemoryLayout<RawValue>.stride)
    let bufSize = UInt(bitPattern: hdrSize) &+ valNum &* UInt(MemoryLayout<RawValue>.stride)
    guard let raw = alc.malloc(alc.context, Int(bitPattern: bufSize)) else { return nil }
    let doc = raw.assumingMemoryBound(to: RawDocument.self)
    let valHdr = (raw + hdrSize).assumingMemoryBound(to: RawValue.self)
    doc.initialize(to: RawDocument(root: valHdr, alc: alc, datRead: 0, valRead: 0, strPool: nil))

    if strSum > 0 {
        strHdr = alc.malloc(alc.context, Int(bitPattern: strSum))?.assumingMemoryBound(to: UInt8.self)
        doc.pointee.strPool = strHdr
        if strHdr == nil {
            alc.free(alc.context, raw)
            return nil
        }
    }

    doc.pointee.valRead = imutCopy(valHdr, strHdr, mval).val - valHdr
    doc.pointee.datRead = Int(bitPattern: strSum &+ 1)
    return doc
}

@inline(__always)
private func numEquals(_ lhs: MutValPtr, _ rhs: MutValPtr) -> Bool {
    let lt = lhs.subtypeBits
    let rt = rhs.subtypeBits
    if lt == rt { return lhs.pointee.uni == rhs.pointee.uni }
    if lt == subtypeSInt && rt == subtypeUInt {
        return lhs.i64 >= 0 && lhs.pointee.uni == rhs.pointee.uni
    }
    if lt == subtypeUInt && rt == subtypeSInt {
        return rhs.i64 >= 0 && lhs.pointee.uni == rhs.pointee.uni
    }
    return false
}

@inline(__always)
private func numEqualsNumeric(_ lhs: MutValPtr, _ rhs: MutValPtr) -> Bool {
    var luni = lhs.pointee.uni
    var runi = rhs.pointee.uni
    let lt = lhs.subtypeBits
    var rt = rhs.subtypeBits
    if lt != subtypeReal && rt != subtypeReal {
        return numEquals(lhs, rhs)
    }
    if lt == rt {
        return luni == runi || (luni << 1 == 0 && runi << 1 == 0)
    }
    if lt != subtypeReal {
        swap(&luni, &runi)
        rt = lt
    }
    if luni & f64ExpMask == f64ExpMask { return false }
    if runi == 0 { return luni << 1 == 0 }
    let real = Double(bitPattern: luni)
    if rt == subtypeSInt {
        let integer = Int64(bitPattern: runi)
        return real >= -9223372036854775808.0 &&
            real < 9223372036854775808.0 &&
            Int64(real) == integer &&
            real <= Double(integer) && real >= Double(integer)
    } else {
        let integer = Double(runi)
        return real >= 0.0 && real < 18446744073709551616.0 &&
            UInt64(real) == runi &&
            real <= integer && real >= integer
    }
}

@inline(__always)
private func strEquals(_ lhs: MutValPtr, _ rhs: MutValPtr) -> Bool {
    let len = lhs.pointee.tag >> tagBit
    if len != rhs.pointee.tag >> tagBit { return false }
    return memcmp(lhs.str.unsafelyUnwrapped, rhs.str.unsafelyUnwrapped, Int(truncatingIfNeeded: len)) == 0
}

func mutEqualsImpl(_ lhs: MutValPtr, _ rhs: MutValPtr, _ numeric: Bool) -> Bool {
    let type = lhs.typeBits
    if type != rhs.typeBits { return false }

    switch type {
    case typeObj:
        var len = lhs.len
        if len != rhs.len { return false }
        if len > 0 {
            var iter = RawMutObjIter()
            _ = mutObjIterInit(rhs, &iter)
            var key = lhs.child.unsafelyUnwrapped
            while len > 0 {
                len &-= 1
                guard let val = mutObjIterGetn(&iter, key.str, key.len) else { return false }
                if !mutEqualsImpl(key.next, val, numeric) { return false }
                key = key.next.next
            }
        }
        return true

    case typeArr:
        var len = lhs.len
        if len != rhs.len { return false }
        if len > 0 {
            var l = lhs.child.unsafelyUnwrapped
            var r = rhs.child.unsafelyUnwrapped
            while len > 0 {
                len &-= 1
                if !mutEqualsImpl(l, r, numeric) { return false }
                l = l.next
                r = r.next
            }
        }
        return true

    case typeNum:
        return numeric ? numEqualsNumeric(lhs, rhs) : numEquals(lhs, rhs)

    case typeRaw, typeStr:
        return strEquals(lhs, rhs)

    case typeNull, typeBool:
        return lhs.pointee.tag == rhs.pointee.tag

    default:
        return false
    }
}

@usableFromInline
func unsafeMutEquals(_ lhs: MutValPtr, _ rhs: MutValPtr) -> Bool {
    mutEqualsImpl(lhs, rhs, false)
}
