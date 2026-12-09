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
struct RawMutArrIter {
    @usableFromInline var idx: Int
    @usableFromInline var max: Int
    @usableFromInline var cur: MutValPtr?
    @usableFromInline var pre: MutValPtr?
    @usableFromInline var arr: MutValPtr?

    @inlinable @inline(__always)
    init() {
        idx = 0
        max = 0
        cur = nil
        pre = nil
        arr = nil
    }
}

@inlinable @inline(__always)
func mutArrSize(_ arr: MutValPtr?) -> Int {
    guard let arr, arr.isArr else { return 0 }
    return arr.len
}

@inlinable @inline(__always)
func mutArrGet(_ arr: MutValPtr?, _ idx: Int) -> MutValPtr? {
    if _fastPath(UInt(bitPattern: idx) < UInt(bitPattern: mutArrSize(arr))) {
        var val = arr.unsafelyUnwrapped.child.unsafelyUnwrapped
        var idx = idx
        while idx > 0 {
            idx &-= 1
            val = val.next
        }
        return val.next
    }
    return nil
}

@inlinable @inline(__always)
func mutArrGetFirst(_ arr: MutValPtr?) -> MutValPtr? {
    if _fastPath(mutArrSize(arr) != 0) {
        return arr.unsafelyUnwrapped.child.unsafelyUnwrapped.next
    }
    return nil
}

@inlinable @inline(__always)
func mutArrGetLast(_ arr: MutValPtr?) -> MutValPtr? {
    if _fastPath(mutArrSize(arr) != 0) {
        return arr.unsafelyUnwrapped.child
    }
    return nil
}

@inlinable @inline(__always)
@discardableResult
func mutArrIterInit(_ arr: MutValPtr?, _ iter: UnsafeMutablePointer<RawMutArrIter>?) -> Bool {
    if let arr, arr.isArr, let iter {
        let max = arr.len
        iter.pointee.idx = 0
        iter.pointee.max = max
        iter.pointee.cur = max != 0 ? arr.child : nil
        iter.pointee.pre = nil
        iter.pointee.arr = arr
        return true
    }
    if let iter { iter.pointee = RawMutArrIter() }
    return false
}

@inlinable @inline(__always)
func mutArrIterWith(_ arr: MutValPtr?) -> RawMutArrIter {
    var iter = RawMutArrIter()
    mutArrIterInit(arr, &iter)
    return iter
}

@inlinable @inline(__always)
func mutArrIterHasNext(_ iter: UnsafeMutablePointer<RawMutArrIter>?) -> Bool {
    guard let iter else { return false }
    return UInt(bitPattern: iter.pointee.idx) < UInt(bitPattern: iter.pointee.max)
}

@inlinable @inline(__always)
func mutArrIterNext(_ iter: UnsafeMutablePointer<RawMutArrIter>?) -> MutValPtr? {
    if let iter, UInt(bitPattern: iter.pointee.idx) < UInt(bitPattern: iter.pointee.max) {
        let val = iter.pointee.cur.unsafelyUnwrapped
        let next = val.pointee.next
        iter.pointee.pre = val
        iter.pointee.cur = next
        iter.pointee.idx &+= 1
        return next
    }
    return nil
}

@inlinable @inline(__always)
@discardableResult
func mutArrIterRemove(_ iter: UnsafeMutablePointer<RawMutArrIter>?) -> MutValPtr? {
    if let iter, let prev = iter.pointee.pre,
       0 < UInt(bitPattern: iter.pointee.idx), UInt(bitPattern: iter.pointee.idx) <= UInt(bitPattern: iter.pointee.max) {
        let arr = iter.pointee.arr.unsafelyUnwrapped
        let cur = iter.pointee.cur.unsafelyUnwrapped
        let next = cur.pointee.next
        if _slowPath(iter.pointee.idx == iter.pointee.max) { arr.child = prev }
        iter.pointee.idx &-= 1
        iter.pointee.max &-= 1
        arr.setLen(iter.pointee.max)
        prev.pointee.next = next
        iter.pointee.cur = prev
        iter.pointee.pre = nil
        return cur
    }
    return nil
}

@inlinable @inline(__always)
func mutArr(_ doc: MutDocPtr?) -> MutValPtr? {
    mutValOne(doc) { $0.pointee.tag = 6 }
}

@inlinable @inline(__always)
func mutArrWithAlloc(_ doc: MutDocPtr?, _ hasVals: Bool, _ count: Int) -> MutValPtr? {
    let n = UInt(bitPattern: count)
    if let doc, (0 < n && n < UInt.max / UInt(MemoryLayout<RawMutableValue>.stride) && hasVals) || n == 0 {
        if let arr = mutVal(doc, 1 &+ count) {
            arr.pointee.tag = (UInt64(truncatingIfNeeded: n) << 8) | 6
            return arr
        }
    }
    return nil
}

@inlinable @inline(__always)
func mutArrWithFinish(_ arr: MutValPtr, _ count: Int) {
    (arr + count).pointee.next = arr + 1
    arr.child = arr + count
}

@inlinable @inline(__always)
func mutArrWithBool(_ doc: MutDocPtr?, _ vals: UnsafePointer<Bool>?, _ count: Int) -> MutValPtr? {
    guard let arr = mutArrWithAlloc(doc, vals != nil, count) else { return nil }
    if count != 0 {
        let vals = vals.unsafelyUnwrapped
        var i = 0
        while i < count {
            let val = arr + (i &+ 1)
            val.setBool(vals[i])
            val.pointee.next = val + 1
            i &+= 1
        }
        mutArrWithFinish(arr, count)
    }
    return arr
}

@inlinable @inline(__always)
func mutArrWithSInt<T: FixedWidthInteger & SignedInteger>(_ doc: MutDocPtr?, _ vals: UnsafePointer<T>?, _ count: Int) -> MutValPtr? {
    guard let arr = mutArrWithAlloc(doc, vals != nil, count) else { return nil }
    if count != 0 {
        let vals = vals.unsafelyUnwrapped
        var i = 0
        while i < count {
            let val = arr + (i &+ 1)
            val.setSInt(Int64(truncatingIfNeeded: vals[i]))
            val.pointee.next = val + 1
            i &+= 1
        }
        mutArrWithFinish(arr, count)
    }
    return arr
}

@inlinable @inline(__always)
func mutArrWithUInt<T: FixedWidthInteger & UnsignedInteger>(_ doc: MutDocPtr?, _ vals: UnsafePointer<T>?, _ count: Int) -> MutValPtr? {
    guard let arr = mutArrWithAlloc(doc, vals != nil, count) else { return nil }
    if count != 0 {
        let vals = vals.unsafelyUnwrapped
        var i = 0
        while i < count {
            let val = arr + (i &+ 1)
            val.setUInt(UInt64(truncatingIfNeeded: vals[i]))
            val.pointee.next = val + 1
            i &+= 1
        }
        mutArrWithFinish(arr, count)
    }
    return arr
}

@inlinable @inline(__always)
func mutArrWithReal(_ doc: MutDocPtr?, _ vals: UnsafePointer<Double>?, _ count: Int) -> MutValPtr? {
    guard let arr = mutArrWithAlloc(doc, vals != nil, count) else { return nil }
    if count != 0 {
        let vals = vals.unsafelyUnwrapped
        var i = 0
        while i < count {
            let val = arr + (i &+ 1)
            val.setReal(vals[i])
            val.pointee.next = val + 1
            i &+= 1
        }
        mutArrWithFinish(arr, count)
    }
    return arr
}

@inlinable @inline(__always)
func mutArrWithFloat(_ doc: MutDocPtr?, _ vals: UnsafePointer<Float>?, _ count: Int) -> MutValPtr? {
    guard let arr = mutArrWithAlloc(doc, vals != nil, count) else { return nil }
    if count != 0 {
        let vals = vals.unsafelyUnwrapped
        var i = 0
        while i < count {
            let val = arr + (i &+ 1)
            val.setFloat(vals[i])
            val.pointee.next = val + 1
            i &+= 1
        }
        mutArrWithFinish(arr, count)
    }
    return arr
}

@inlinable @inline(__always)
func mutArrWithDouble(_ doc: MutDocPtr?, _ vals: UnsafePointer<Double>?, _ count: Int) -> MutValPtr? {
    guard let arr = mutArrWithAlloc(doc, vals != nil, count) else { return nil }
    if count != 0 {
        let vals = vals.unsafelyUnwrapped
        var i = 0
        while i < count {
            let val = arr + (i &+ 1)
            val.setDouble(vals[i])
            val.pointee.next = val + 1
            i &+= 1
        }
        mutArrWithFinish(arr, count)
    }
    return arr
}

@inlinable @inline(__always)
func mutArrWithStr(_ doc: MutDocPtr?, _ vals: UnsafePointer<UnsafePointer<UInt8>?>?, _ count: Int) -> MutValPtr? {
    guard let arr = mutArrWithAlloc(doc, vals != nil, count) else { return nil }
    if count != 0 {
        let vals = vals.unsafelyUnwrapped
        var i = 0
        while i < count {
            let val = arr + (i &+ 1)
            guard let str = vals[i] else { return nil }
            val.setStr(str)
            val.pointee.next = val + 1
            i &+= 1
        }
        mutArrWithFinish(arr, count)
    }
    return arr
}

@inlinable @inline(__always)
func mutArrWithStrn(
    _ doc: MutDocPtr?,
    _ vals: UnsafePointer<UnsafePointer<UInt8>?>?,
    _ lens: UnsafePointer<Int>?,
    _ count: Int
) -> MutValPtr? {
    if _slowPath(count != 0 && lens == nil) { return nil }
    guard let arr = mutArrWithAlloc(doc, vals != nil, count) else { return nil }
    if count != 0 {
        let vals = vals.unsafelyUnwrapped
        let lens = lens.unsafelyUnwrapped
        var i = 0
        while i < count {
            let val = arr + (i &+ 1)
            guard let str = vals[i] else { return nil }
            val.setStrn(str, lens[i])
            val.pointee.next = val + 1
            i &+= 1
        }
        mutArrWithFinish(arr, count)
    }
    return arr
}

@inlinable @inline(__always)
func mutArrWithStrcpy(_ doc: MutDocPtr?, _ vals: UnsafePointer<UnsafePointer<UInt8>?>?, _ count: Int) -> MutValPtr? {
    guard let arr = mutArrWithAlloc(doc, vals != nil, count) else { return nil }
    if count != 0 {
        let doc = doc.unsafelyUnwrapped
        let vals = vals.unsafelyUnwrapped
        var i = 0
        while i < count {
            let val = arr + (i &+ 1)
            guard let str = vals[i] else { return nil }
            let len = cStringLength(str)
            guard let newStr = unsafeMutStrncpy(doc, str, len) else { return nil }
            val.setStrn(newStr, len)
            val.pointee.next = val + 1
            i &+= 1
        }
        mutArrWithFinish(arr, count)
    }
    return arr
}

@inlinable @inline(__always)
func mutArrWithStrncpy(
    _ doc: MutDocPtr?,
    _ vals: UnsafePointer<UnsafePointer<UInt8>?>?,
    _ lens: UnsafePointer<Int>?,
    _ count: Int
) -> MutValPtr? {
    if _slowPath(count != 0 && lens == nil) { return nil }
    guard let arr = mutArrWithAlloc(doc, vals != nil, count) else { return nil }
    if count != 0 {
        let doc = doc.unsafelyUnwrapped
        let vals = vals.unsafelyUnwrapped
        let lens = lens.unsafelyUnwrapped
        var i = 0
        while i < count {
            let val = arr + (i &+ 1)
            guard let str = vals[i] else { return nil }
            let len = lens[i]
            guard let newStr = unsafeMutStrncpy(doc, str, len) else { return nil }
            val.setStrn(newStr, len)
            val.pointee.next = val + 1
            i &+= 1
        }
        mutArrWithFinish(arr, count)
    }
    return arr
}

@inlinable @inline(__always)
func mutArrInsert(_ arr: MutValPtr?, _ val: MutValPtr?, _ idx: Int) -> Bool {
    if mutIsLikelyArr(arr), _fastPath(isSome(val)) {
        let arr = arr.unsafelyUnwrapped
        let val = val.unsafelyUnwrapped
        let len = arr.len
        if _fastPath(UInt(bitPattern: idx) <= UInt(bitPattern: len)) {
            arr.setLen(len &+ 1)
            if len == 0 {
                val.pointee.next = val
                arr.child = val
            } else {
                var prev = arr.child.unsafelyUnwrapped
                var next = prev.next
                if idx == len {
                    prev.pointee.next = val
                    val.pointee.next = next
                    arr.child = val
                } else {
                    var idx = idx
                    while idx > 0 {
                        idx &-= 1
                        prev = next
                        next = next.next
                    }
                    prev.pointee.next = val
                    val.pointee.next = next
                }
            }
            return true
        }
    }
    return false
}

@inlinable @inline(__always)
func unsafeMutArrAppend(_ arr: MutValPtr, _ val: MutValPtr) {
    let len = arr.len
    arr.setLen(len &+ 1)
    if len == 0 {
        val.pointee.next = val
    } else {
        let prev = arr.child.unsafelyUnwrapped
        let next = prev.pointee.next
        prev.pointee.next = val
        val.pointee.next = next
    }
    arr.child = val
}

@inlinable @inline(__always)
@discardableResult
func mutArrAppend(_ arr: MutValPtr?, _ val: MutValPtr?) -> Bool {
    #if arch(x86_64) && os(Linux) && !TJSON_HINTED_NIL_CHECKS
        if _fastPath(mutIsArr(arr) && val != nil), let arr, let val {
            unsafeMutArrAppend(arr, val)
            return true
        }
    #else
        if mutIsLikelyArr(arr), _fastPath(isSome(val)) {
            unsafeMutArrAppend(arr.unsafelyUnwrapped, val.unsafelyUnwrapped)
            return true
        }
    #endif
    return false
}

@inlinable @inline(__always)
func unsafeMutArrPrepend(_ arr: MutValPtr, _ val: MutValPtr) {
    let len = arr.len
    arr.setLen(len &+ 1)
    if len == 0 {
        val.pointee.next = val
        arr.child = val
    } else {
        let prev = arr.child.unsafelyUnwrapped
        let next = prev.pointee.next
        prev.pointee.next = val
        val.pointee.next = next
    }
}

@inlinable @inline(__always)
func mutArrPrepend(_ arr: MutValPtr?, _ val: MutValPtr?) -> Bool {
    #if arch(x86_64) && os(Linux) && !TJSON_HINTED_NIL_CHECKS
        if _fastPath(mutIsArr(arr) && val != nil), let arr, let val {
            unsafeMutArrPrepend(arr, val)
            return true
        }
    #else
        if mutIsLikelyArr(arr), _fastPath(isSome(val)) {
            unsafeMutArrPrepend(arr.unsafelyUnwrapped, val.unsafelyUnwrapped)
            return true
        }
    #endif
    return false
}

@inlinable @inline(__always)
func mutArrReplace(_ arr: MutValPtr?, _ idx: Int, _ val: MutValPtr?) -> MutValPtr? {
    if mutIsLikelyArr(arr), _fastPath(isSome(val)) {
        let arr = arr.unsafelyUnwrapped
        let val = val.unsafelyUnwrapped
        let len = arr.len
        if _fastPath(UInt(bitPattern: idx) < UInt(bitPattern: len)) {
            if _fastPath(UInt(bitPattern: len) > 1) {
                var prev = arr.child.unsafelyUnwrapped
                var next = prev.next
                var idx = idx
                while idx > 0 {
                    idx &-= 1
                    prev = next
                    next = next.next
                }
                prev.pointee.next = val
                val.pointee.next = next.pointee.next
                if arr.child == next { arr.child = val }
                return next
            } else {
                let prev = arr.child
                val.pointee.next = val
                arr.child = val
                return prev
            }
        }
    }
    return nil
}

@inlinable @inline(__always)
func mutArrRemove(_ arr: MutValPtr?, _ idx: Int) -> MutValPtr? {
    if mutIsLikelyArr(arr) {
        let arr = arr.unsafelyUnwrapped
        let len = arr.len
        if _fastPath(UInt(bitPattern: idx) < UInt(bitPattern: len)) {
            arr.setLen(len &- 1)
            if _fastPath(UInt(bitPattern: len) > 1) {
                var prev = arr.child.unsafelyUnwrapped
                var next = prev.next
                var idx = idx
                while idx > 0 {
                    idx &-= 1
                    prev = next
                    next = next.next
                }
                prev.pointee.next = next.pointee.next
                if arr.child == next { arr.child = prev }
                return next
            } else {
                return arr.child
            }
        }
    }
    return nil
}

@inlinable @inline(__always)
func unsafeMutArrRemoveFirst(_ arr: MutValPtr) -> MutValPtr? {
    let len = arr.len
    if UInt(bitPattern: len) > 1 {
        let prev = arr.child.unsafelyUnwrapped
        let next = prev.next
        prev.pointee.next = next.pointee.next
        #if arch(arm64) && !canImport(Darwin)
        // The low byte of the tag is read back from memory here, after the store above,
        // although nothing can have changed it. yyjson's loop does the same wherever its
        // compiler does not assume strict aliasing, which is clang's default for Windows,
        // and a loop of prepends and removals measured 1.5% faster with the load than
        // without it on a Neoverse-N2, under Windows and under Linux. The same load made
        // that loop 9 to 39% slower on five kinds of x86-64 processor and 1% slower on an
        // Apple M1, so it is compiled for neither.
        let kept = UnsafeRawPointer(arr).load(as: UInt64.self) & 0xFF
        arr.pointee.tag = kept | (UInt64(truncatingIfNeeded: len &- 1) << 8)
        #else
        arr.setLen(len &- 1)
        #endif
        return next
    } else if len == 1 {
        let prev = arr.child
        arr.setLen(0)
        return prev
    }
    return nil
}

@inlinable @inline(__always)
func mutArrRemoveFirst(_ arr: MutValPtr?) -> MutValPtr? {
    #if arch(x86_64) && os(Linux) && !TJSON_HINTED_NIL_CHECKS
        if _fastPath(mutIsArr(arr)), let arr {
            return unsafeMutArrRemoveFirst(arr)
        }
    #else
        if mutIsLikelyArr(arr) {
            return unsafeMutArrRemoveFirst(arr.unsafelyUnwrapped)
        }
    #endif
    return nil
}

@inlinable @inline(__always)
func mutArrRemoveLast(_ arr: MutValPtr?) -> MutValPtr? {
    if mutIsLikelyArr(arr) {
        let arr = arr.unsafelyUnwrapped
        var len = arr.len
        if _fastPath(UInt(bitPattern: len) > 1) {
            var prev = arr.child.unsafelyUnwrapped
            let next = prev.pointee.next
            arr.setLen(len &- 1)
            len &-= 1
            while len > 0 {
                prev = prev.next
                len &-= 1
            }
            prev.pointee.next = next
            let last = arr.child
            arr.child = prev
            return last
        } else if len == 1 {
            let prev = arr.child
            arr.setLen(0)
            return prev
        }
    }
    return nil
}

@inlinable @inline(__always)
func mutArrRemoveRange(_ arr: MutValPtr?, _ idx: Int, _ len: Int) -> Bool {
    if mutIsLikelyArr(arr) {
        let arr = arr.unsafelyUnwrapped
        let arrLen = UInt(bitPattern: arr.len)
        var rangeIdx = UInt(bitPattern: idx)
        var rangeLen = UInt(bitPattern: len)
        if _slowPath(rangeLen > arrLen || rangeIdx > arrLen &- rangeLen) { return false }
        if _slowPath(rangeLen == 0) { return true }
        arr.setLen(Int(bitPattern: arrLen &- rangeLen))
        if _slowPath(arrLen == rangeLen) { return true }
        let tailRemoved = rangeIdx &+ rangeLen == arrLen
        var prev = arr.child.unsafelyUnwrapped
        while rangeIdx > 0 {
            rangeIdx &-= 1
            prev = prev.next
        }
        var next = prev.next
        while rangeLen > 0 {
            rangeLen &-= 1
            next = next.next
        }
        prev.pointee.next = next
        if _slowPath(tailRemoved) { arr.child = prev }
        return true
    }
    return false
}

@inlinable @inline(__always)
func mutArrClear(_ arr: MutValPtr?) -> Bool {
    if mutIsLikelyArr(arr) {
        let arr = arr.unsafelyUnwrapped
        arr.setLen(0)
        return true
    }
    return false
}

@inlinable @inline(__always)
func mutArrRotate(_ arr: MutValPtr?, _ idx: Int) -> Bool {
    if let arr, arr.isArr, UInt(bitPattern: arr.len) > UInt(bitPattern: idx) {
        var val = arr.child.unsafelyUnwrapped
        var idx = idx
        while idx > 0 {
            idx &-= 1
            val = val.next
        }
        arr.child = val
        return true
    }
    return false
}

@inlinable @inline(__always)
func mutArrWithUTF8(
    _ doc: MutDocPtr?,
    _ strings: UnsafePointer<UnsafeBufferPointer<UInt8>>?,
    _ count: Int,
    _ copy: Bool
) -> MutValPtr? {
    guard let arr = mutArrWithAlloc(doc, strings != nil, count) else { return nil }
    if count != 0 {
        let doc = doc.unsafelyUnwrapped
        let strings = strings.unsafelyUnwrapped
        var i = 0
        while i < count {
            let val = arr + (i &+ 1)
            let string = strings[i]
            var str = string.baseAddress ?? emptyUTF8
            if copy {
                guard let newStr = unsafeMutStrncpy(doc, str, string.count) else { return nil }
                str = UnsafePointer(newStr)
            }
            val.setStrn(str, string.count)
            val.pointee.next = val + 1
            i &+= 1
        }
        mutArrWithFinish(arr, count)
    }
    return arr
}
