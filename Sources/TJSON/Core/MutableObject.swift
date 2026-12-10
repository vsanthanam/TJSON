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
struct RawMutObjIter {
    @usableFromInline var idx: Int
    @usableFromInline var max: Int
    @usableFromInline var cur: MutValPtr?
    @usableFromInline var pre: MutValPtr?
    @usableFromInline var obj: MutValPtr?

    @inlinable @inline(__always)
    init() {
        idx = 0
        max = 0
        cur = nil
        pre = nil
        obj = nil
    }
}

@inlinable @inline(__always)
func mutObjSize(_ obj: MutValPtr?) -> Int {
    guard let obj, obj.isObj else { return 0 }
    return obj.len
}

@inlinable @inline(__always)
func mutObjGet(_ obj: MutValPtr?, _ key: UnsafePointer<UInt8>?) -> MutValPtr? {
    guard let key else { return mutObjGetn(obj, nil, 0) }
    return mutObjGetn(obj, key, cStringLength(key))
}

@inlinable @inline(__always)
func mutObjGetn(_ obj: MutValPtr?, _ key: UnsafePointer<UInt8>?, _ keyLen: Int) -> MutValPtr? {
    var len = mutObjSize(obj)
    if len != 0, let key {
        var cur = obj.unsafelyUnwrapped.child.unsafelyUnwrapped.next.next
        // A key's value and the next key usually sit right after it in memory, so their addresses
        // are guessed and only checked against the links, which takes the two dependent loads per
        // key out of the walk. A few misses are expected where the document's value pool starts a
        // new chunk; after more than that the walk goes on in `mutObjGetnFollowing`.
        var misses = 0
        while len > 0 {
            len &-= 1
            if cur.equalsStrn(key, keyLen) { return cur.next }
            if _fastPath(cur.next == cur + 1 && (cur + 1).next == cur + 2) {
                cur += 2
            } else {
                cur = cur.next.next
                misses &+= 1
                if misses == 16 { break }
            }
        }
        if len > 0 { return mutObjGetnFollowing(cur, len, key, keyLen) }
    }
    return nil
}

@usableFromInline @inline(never)
func mutObjGetnFollowing(_ first: MutValPtr, _ count: Int, _ key: UnsafePointer<UInt8>, _ keyLen: Int) -> MutValPtr? {
    // The rest of a walk whose keys are not two values apart, as in an object of objects. A long
    // one is first tried with the distance between its next two keys as the guess for all the
    // others, which is right for an object of equally shaped values and lets the loads overlap.
    // After that only a key's value is guessed to sit right after it, which leaves one dependent
    // load per key, and after a wrong guess there the walk follows the links as yyjson does.
    var cur = first
    var len = count
    if len >= 64 {
        if cur.equalsStrn(key, keyLen) { return cur.next }
        let second = cur.next.next
        let step = Int(bitPattern: second) &- Int(bitPattern: cur)
        len &-= 1
        cur = second
        while len > 0 {
            len &-= 1
            if cur.equalsStrn(key, keyLen) { return cur.next }
            let guess = UnsafeMutableRawPointer(cur).advanced(by: step).assumingMemoryBound(to: RawMutableValue.self)
            if _slowPath(cur.next.next != guess) {
                cur = cur.next.next
                break
            }
            cur = guess
        }
    }
    while len > 0 {
        len &-= 1
        if cur.equalsStrn(key, keyLen) { return cur.next }
        if _slowPath(cur.next != cur + 1) {
            cur = cur.next.next
            break
        }
        cur = (cur + 1).next
    }
    while len > 0 {
        len &-= 1
        if cur.equalsStrn(key, keyLen) { return cur.next }
        cur = cur.next.next
    }
    return nil
}

@inlinable @inline(__always)
@discardableResult
func mutObjIterInit(_ obj: MutValPtr?, _ iter: UnsafeMutablePointer<RawMutObjIter>?) -> Bool {
    if mutIsLikelyObj(obj), _fastPath(isSome(iter)) {
        let obj = obj.unsafelyUnwrapped
        let iter = iter.unsafelyUnwrapped
        let max = obj.len
        iter.pointee.idx = 0
        iter.pointee.max = max
        iter.pointee.cur = max != 0 ? obj.child : nil
        iter.pointee.pre = nil
        iter.pointee.obj = obj
        return true
    }
    if let iter { iter.pointee = RawMutObjIter() }
    return false
}

@inlinable @inline(__always)
func mutObjIterWith(_ obj: MutValPtr?) -> RawMutObjIter {
    var iter = RawMutObjIter()
    mutObjIterInit(obj, &iter)
    return iter
}

@inlinable @inline(__always)
func mutObjIterHasNext(_ iter: UnsafeMutablePointer<RawMutObjIter>?) -> Bool {
    guard let iter else { return false }
    return UInt(bitPattern: iter.pointee.idx) < UInt(bitPattern: iter.pointee.max)
}

@inlinable @inline(__always)
func mutObjIterNext(_ iter: UnsafeMutablePointer<RawMutObjIter>?) -> MutValPtr? {
    if let iter, UInt(bitPattern: iter.pointee.idx) < UInt(bitPattern: iter.pointee.max) {
        let key = iter.pointee.cur.unsafelyUnwrapped
        let next = key.next.pointee.next
        iter.pointee.pre = key
        iter.pointee.cur = next
        iter.pointee.idx &+= 1
        return next
    }
    return nil
}

@inlinable @inline(__always)
func mutObjIterGetVal(_ key: MutValPtr?) -> MutValPtr? {
    guard let key else { return nil }
    return key.pointee.next
}

@inlinable @inline(__always)
@discardableResult
func mutObjIterRemove(_ iter: UnsafeMutablePointer<RawMutObjIter>?) -> MutValPtr? {
    if let iter, let prev = iter.pointee.pre,
       0 < UInt(bitPattern: iter.pointee.idx), UInt(bitPattern: iter.pointee.idx) <= UInt(bitPattern: iter.pointee.max) {
        let obj = iter.pointee.obj.unsafelyUnwrapped
        let cur = iter.pointee.cur.unsafelyUnwrapped
        let next = cur.next.pointee.next
        if _slowPath(iter.pointee.idx == iter.pointee.max) { obj.child = prev }
        iter.pointee.idx &-= 1
        iter.pointee.max &-= 1
        obj.setLen(iter.pointee.max)
        prev.next.pointee.next = next
        iter.pointee.cur = prev
        iter.pointee.pre = nil
        return cur.pointee.next
    }
    return nil
}

@inlinable @inline(__always)
func mutObjIterGet(_ iter: UnsafeMutablePointer<RawMutObjIter>?, _ key: UnsafePointer<UInt8>?) -> MutValPtr? {
    guard let key else { return mutObjIterGetn(iter, nil, 0) }
    return mutObjIterGetn(iter, key, cStringLength(key))
}

@inlinable @inline(__always)
func mutObjIterGetn(_ iter: UnsafeMutablePointer<RawMutObjIter>?, _ key: UnsafePointer<UInt8>?, _ keyLen: Int) -> MutValPtr? {
    if let iter, let key {
        var idx: UInt = 0
        let max = UInt(bitPattern: iter.pointee.max)
        var cur = iter.pointee.cur
        while idx < max {
            idx &+= 1
            let pre = cur.unsafelyUnwrapped
            let next = pre.next.next
            cur = next
            if next.equalsStrn(key, keyLen) {
                var newIdx = UInt(bitPattern: iter.pointee.idx) &+ idx
                if newIdx > max { newIdx &-= max }
                iter.pointee.idx = Int(bitPattern: newIdx)
                iter.pointee.pre = pre
                iter.pointee.cur = next
                return next.pointee.next
            }
        }
    }
    return nil
}

@inlinable @inline(__always)
func mutObj(_ doc: MutDocPtr?) -> MutValPtr? {
    mutValOne(doc) { $0.pointee.tag = 7 }
}

@inlinable @inline(__always)
func mutObjWithStr(
    _ doc: MutDocPtr?,
    _ keys: UnsafePointer<UnsafePointer<UInt8>?>?,
    _ vals: UnsafePointer<UnsafePointer<UInt8>?>?,
    _ count: Int
) -> MutValPtr? {
    let n = UInt(bitPattern: count)
    if let doc,
       (n > 0 && n < UInt.max / UInt(MemoryLayout<RawMutableValue>.stride) / 2 && keys != nil && vals != nil) || n == 0 {
        if let obj = mutVal(doc, 1 &+ count &* 2) {
            obj.pointee.tag = (UInt64(truncatingIfNeeded: n) << 8) | 7
            if count != 0 {
                let keys = keys.unsafelyUnwrapped
                let vals = vals.unsafelyUnwrapped
                var i = 0
                while i < count {
                    let key = obj + (i &* 2 &+ 1)
                    let val = obj + (i &* 2 &+ 2)
                    guard let keyStr = keys[i], let valStr = vals[i] else { return nil }
                    let keyLen = UInt64(truncatingIfNeeded: cStringLength(keyStr))
                    let valLen = UInt64(truncatingIfNeeded: cStringLength(valStr))
                    key.pointee.tag = (keyLen << 8) | 5
                    val.pointee.tag = (valLen << 8) | 5
                    key.str = keyStr
                    val.str = valStr
                    key.pointee.next = val
                    val.pointee.next = val + 1
                    i &+= 1
                }
                (obj + (count &* 2)).pointee.next = obj + 1
                obj.child = obj + (count &* 2 &- 1)
            }
            return obj
        }
    }
    return nil
}

@inlinable @inline(__always)
func mutObjWithKV(_ doc: MutDocPtr?, _ pairs: UnsafePointer<UnsafePointer<UInt8>?>?, _ count: Int) -> MutValPtr? {
    let n = UInt(bitPattern: count)
    if let doc,
       (n > 0 && n < UInt.max / UInt(MemoryLayout<RawMutableValue>.stride) / 2 && pairs != nil) || n == 0 {
        if let obj = mutVal(doc, 1 &+ count &* 2) {
            obj.pointee.tag = (UInt64(truncatingIfNeeded: n) << 8) | 7
            if count != 0 {
                let pairs = pairs.unsafelyUnwrapped
                var i = 0
                while i < count {
                    let key = obj + (i &* 2 &+ 1)
                    let val = obj + (i &* 2 &+ 2)
                    guard let keyStr = pairs[i &* 2], let valStr = pairs[i &* 2 &+ 1] else { return nil }
                    let keyLen = UInt64(truncatingIfNeeded: cStringLength(keyStr))
                    let valLen = UInt64(truncatingIfNeeded: cStringLength(valStr))
                    key.pointee.tag = (keyLen << 8) | 5
                    val.pointee.tag = (valLen << 8) | 5
                    key.str = keyStr
                    val.str = valStr
                    key.pointee.next = val
                    val.pointee.next = val + 1
                    i &+= 1
                }
                (obj + (count &* 2)).pointee.next = obj + 1
                obj.child = obj + (count &* 2 &- 1)
            }
            return obj
        }
    }
    return nil
}

@inlinable @inline(__always)
func unsafeMutObjAdd(_ obj: MutValPtr, _ key: MutValPtr, _ val: MutValPtr, _ len: Int) {
    if _fastPath(len != 0) {
        let prevVal = obj.child.unsafelyUnwrapped.next
        let nextKey = prevVal.pointee.next
        prevVal.pointee.next = key
        val.pointee.next = nextKey
    } else {
        val.pointee.next = key
    }
    key.pointee.next = val
    obj.child = key
    obj.setLen(len &+ 1)
}

@inlinable @inline(__always)
func unsafeMutObjRemove(_ obj: MutValPtr, _ key: UnsafePointer<UInt8>?, _ keyLen: Int) -> MutValPtr? {
    var objLen = obj.len
    if objLen != 0 {
        var preKey = obj.child.unsafelyUnwrapped
        var curKey = preKey.next.next
        var removedItem: MutValPtr? = nil
        var i = 0
        while i < objLen {
            if curKey.equalsStrn(key, keyLen) {
                if removedItem == nil { removedItem = curKey.pointee.next }
                curKey = curKey.next.next
                preKey.next.pointee.next = curKey
                if i &+ 1 == objLen { obj.child = preKey }
                i &-= 1
                objLen &-= 1
            } else {
                preKey = curKey
                curKey = curKey.next.next
            }
            i &+= 1
        }
        obj.setLen(objLen)
        return removedItem
    } else {
        return nil
    }
}

@inlinable @inline(__always)
func unsafeMutObjReplace(_ obj: MutValPtr, _ key: MutValPtr, _ val: MutValPtr) -> Bool {
    let keyLen = key.len
    let objLen = obj.len
    if objLen != 0 {
        let preKey = obj.child.unsafelyUnwrapped
        var curKey = preKey.next.next
        var i = 0
        while i < objLen {
            if curKey.equalsStrn(key.str, keyLen) {
                val.pointee.next = curKey.next.pointee.next
                curKey.pointee.next = val
                return true
            } else {
                curKey = curKey.next.next
            }
            i &+= 1
        }
    }
    return false
}

@inlinable @inline(__always)
func unsafeMutObjRotate(_ obj: MutValPtr, _ idx: Int) {
    var key = obj.child.unsafelyUnwrapped
    var idx = idx
    while idx > 0 {
        idx &-= 1
        key = key.next.next
    }
    obj.child = key
}

#if arch(x86_64) && !canImport(Darwin)
@inlinable @inline(__always)
@discardableResult
func mutObjAdd(_ obj: MutValPtr?, _ key: MutValPtr?, _ val: MutValPtr?) -> Bool {
    // The two forms of this function differ only in which checks carry a hint, on purpose. The
    // hints decide the order the compiler gives the blocks of a caller's loop, and processors
    // answer to that order: here the hints are on the first, fourth and fifth checks, the
    // branches that carry a weight in yyjson's compiled `yyjson_mut_obj_add`, which is worth up
    // to 6% and 20% on two processors under Linux; on Darwin and on arm64 a hint on every check
    // is worth 6% to 7%.
    if _fastPath(isSome(obj)), obj.unsafelyUnwrapped.isObj, isSome(key), _fastPath(key.unsafelyUnwrapped.isStr), _fastPath(isSome(val)) {
        let obj = obj.unsafelyUnwrapped
        let key = key.unsafelyUnwrapped
        let val = val.unsafelyUnwrapped
        unsafeMutObjAdd(obj, key, val, obj.len)
        return true
    }
    return false
}
#else
@inlinable @inline(__always)
@discardableResult
func mutObjAdd(_ obj: MutValPtr?, _ key: MutValPtr?, _ val: MutValPtr?) -> Bool {
    if mutIsLikelyObj(obj), mutIsLikelyStr(key), _fastPath(isSome(val)) {
        let obj = obj.unsafelyUnwrapped
        let key = key.unsafelyUnwrapped
        let val = val.unsafelyUnwrapped
        unsafeMutObjAdd(obj, key, val, obj.len)
        return true
    }
    return false
}
#endif

@inlinable @inline(__always)
@discardableResult
func mutObjPut(_ obj: MutValPtr?, _ key: MutValPtr?, _ val: MutValPtr?) -> Bool {
    var replaced = false
    guard let obj, obj.isObj, let key, key.isStr else { return false }
    let keyLen = key.len
    var iter = RawMutObjIter()
    mutObjIterInit(obj, &iter)
    while let curKey = mutObjIterNext(&iter) {
        if curKey.equalsStrn(key.str, keyLen) {
            if !replaced, let val {
                replaced = true
                val.pointee.next = curKey.next.pointee.next
                curKey.pointee.next = val
            } else {
                mutObjIterRemove(&iter)
            }
        }
    }
    if !replaced, let val { unsafeMutObjAdd(obj, key, val, iter.max) }
    return true
}

@inlinable @inline(__always)
func mutObjInsert(_ obj: MutValPtr?, _ key: MutValPtr?, _ val: MutValPtr?, _ idx: Int) -> Bool {
    if mutIsLikelyObj(obj), mutIsLikelyStr(key), _fastPath(isSome(val)) {
        let obj = obj.unsafelyUnwrapped
        let key = key.unsafelyUnwrapped
        let val = val.unsafelyUnwrapped
        let len = obj.len
        if _fastPath(UInt(bitPattern: len) >= UInt(bitPattern: idx)) {
            if UInt(bitPattern: len) > UInt(bitPattern: idx) {
                let ptr = obj.pointee.uni
                unsafeMutObjRotate(obj, idx)
                unsafeMutObjAdd(obj, key, val, len)
                obj.pointee.uni = ptr
            } else {
                unsafeMutObjAdd(obj, key, val, len)
            }
            return true
        }
    }
    return false
}

@inlinable @inline(__always)
func mutObjRemove(_ obj: MutValPtr?, _ key: MutValPtr?) -> MutValPtr? {
    if mutIsLikelyObj(obj), mutIsLikelyStr(key) {
        let obj = obj.unsafelyUnwrapped
        let key = key.unsafelyUnwrapped
        return unsafeMutObjRemove(obj, key.str, key.len)
    }
    return nil
}

@inlinable @inline(__always)
func mutObjRemoveKey(_ obj: MutValPtr?, _ key: UnsafePointer<UInt8>?) -> MutValPtr? {
    if mutIsLikelyObj(obj), _fastPath(isSome(key)) {
        let obj = obj.unsafelyUnwrapped
        let key = key.unsafelyUnwrapped
        return unsafeMutObjRemove(obj, key, cStringLength(key))
    }
    return nil
}

@inlinable @inline(__always)
func mutObjRemoveKeyn(_ obj: MutValPtr?, _ key: UnsafePointer<UInt8>?, _ keyLen: Int) -> MutValPtr? {
    if mutIsLikelyObj(obj), _fastPath(isSome(key)) {
        let obj = obj.unsafelyUnwrapped
        let key = key.unsafelyUnwrapped
        return unsafeMutObjRemove(obj, key, keyLen)
    }
    return nil
}

@inlinable @inline(__always)
func mutObjClear(_ obj: MutValPtr?) -> Bool {
    if mutIsLikelyObj(obj) {
        let obj = obj.unsafelyUnwrapped
        obj.setLen(0)
        return true
    }
    return false
}

@inlinable @inline(__always)
func mutObjReplace(_ obj: MutValPtr?, _ key: MutValPtr?, _ val: MutValPtr?) -> Bool {
    if mutIsLikelyObj(obj), mutIsLikelyStr(key), _fastPath(isSome(val)) {
        let obj = obj.unsafelyUnwrapped
        let key = key.unsafelyUnwrapped
        let val = val.unsafelyUnwrapped
        return unsafeMutObjReplace(obj, key, val)
    }
    return false
}

@inlinable @inline(__always)
func mutObjRotate(_ obj: MutValPtr?, _ idx: Int) -> Bool {
    if let obj, obj.isObj, UInt(bitPattern: obj.len) > UInt(bitPattern: idx) {
        unsafeMutObjRotate(obj, idx)
        return true
    }
    return false
}

@inlinable @inline(__always)
func mutObjRemoveStr(_ obj: MutValPtr?, _ key: UnsafePointer<UInt8>?) -> MutValPtr? {
    guard let key else { return mutObjRemoveStrn(obj, nil, 0) }
    return mutObjRemoveStrn(obj, key, cStringLength(key))
}

@inlinable @inline(__always)
func mutObjRemoveStrn(_ obj: MutValPtr?, _ key: UnsafePointer<UInt8>?, _ len: Int) -> MutValPtr? {
    if mutIsLikelyObj(obj), _fastPath(isSome(key)) {
        let obj = obj.unsafelyUnwrapped
        let key = key.unsafelyUnwrapped
        var valRemoved: MutValPtr? = nil
        var iter = RawMutObjIter()
        mutObjIterInit(obj, &iter)
        while let cur = mutObjIterNext(&iter) {
            if cur.equalsStrn(key, len) {
                if valRemoved == nil { valRemoved = cur.pointee.next }
                mutObjIterRemove(&iter)
            }
        }
        return valRemoved
    }
    return nil
}

@inlinable @inline(__always)
func mutObjRenameKey(
    _ doc: MutDocPtr?,
    _ obj: MutValPtr?,
    _ key: UnsafePointer<UInt8>?,
    _ newKey: UnsafePointer<UInt8>?
) -> Bool {
    guard let key, let newKey else { return false }
    return mutObjRenameKeyn(doc, obj, key, cStringLength(key), newKey, cStringLength(newKey))
}

@inlinable @inline(__always)
func mutObjRenameKeyn(
    _ doc: MutDocPtr?,
    _ obj: MutValPtr?,
    _ key: UnsafePointer<UInt8>?,
    _ len: Int,
    _ newKey: UnsafePointer<UInt8>?,
    _ newLen: Int
) -> Bool {
    var cpyKey: UnsafeMutablePointer<UInt8>? = nil
    guard let doc, let obj, let key, let newKey else { return false }
    var iter = RawMutObjIter()
    mutObjIterInit(obj, &iter)
    while let oldKey = mutObjIterNext(&iter) {
        if oldKey.equalsStrn(key, len) {
            if cpyKey == nil {
                cpyKey = unsafeMutStrncpy(doc, newKey, newLen)
                if cpyKey == nil { return false }
            }
            oldKey.setStrn(cpyKey, newLen)
        }
    }
    return cpyKey != nil
}

@inlinable @inline(__always)
func mutObjAddWith(
    _ doc: MutDocPtr?,
    _ obj: MutValPtr?,
    _ key: UnsafePointer<UInt8>?,
    _ keyLen: Int,
    _ copyKey: Bool,
    _ literalKey: Bool,
    _ fill: (MutDocPtr, MutValPtr) -> MutValPtr?
) -> Bool {
    if let doc, let obj, obj.isObj, var keyStr = key {
        if let key = mutVal(doc, 2) {
            let len = obj.len
            if copyKey {
                guard let copied = unsafeMutStrncpy(doc, keyStr, keyLen) else { return false }
                keyStr = UnsafePointer(copied)
            }
            let noesc = literalKey && isStrNoEsc(keyStr, keyLen)
            key.pointee.tag = (UInt64(truncatingIfNeeded: keyLen) << 8) | (noesc ? 13 : 5)
            key.str = keyStr
            guard let val = fill(doc, key + 1) else { return false }
            unsafeMutObjAdd(obj, key, val, len)
            return true
        }
    }
    return false
}

@inlinable @inline(__always)
func mutObjAddContainer(
    _ doc: MutDocPtr?,
    _ obj: MutValPtr?,
    _ key: UnsafePointer<UInt8>?,
    _ keyLen: Int,
    _ copyKey: Bool,
    _ literalKey: Bool,
    _ makeObject: Bool
) -> MutValPtr? {
    guard let key else { return nil }
    let keyVal = copyKey ? mutStrncpy(doc, key, keyLen) : mutStrn(doc, key, keyLen)
    if literalKey, let keyVal, isStrNoEsc(key, keyLen) { keyVal.setStrNoEsc(true) }
    let val = makeObject ? mutObj(doc) : mutArr(doc)
    return mutObjAdd(obj, keyVal, val) ? val : nil
}

@inlinable @inline(__always)
func mutObjWithUTF8(
    _ doc: MutDocPtr?,
    _ pairs: UnsafePointer<(key: UnsafeBufferPointer<UInt8>, value: UnsafeBufferPointer<UInt8>)>?,
    _ count: Int
) -> MutValPtr? {
    let n = UInt(bitPattern: count)
    if let doc,
       (n > 0 && n < UInt.max / UInt(MemoryLayout<RawMutableValue>.stride) / 2 && pairs != nil) || n == 0 {
        if let obj = mutVal(doc, 1 &+ count &* 2) {
            obj.pointee.tag = (UInt64(truncatingIfNeeded: n) << 8) | 7
            if count != 0 {
                let pairs = pairs.unsafelyUnwrapped
                var i = 0
                while i < count {
                    let key = obj + (i &* 2 &+ 1)
                    let val = obj + (i &* 2 &+ 2)
                    let pair = pairs[i]
                    key.setStrn(pair.key.baseAddress ?? emptyUTF8, pair.key.count)
                    val.setStrn(pair.value.baseAddress ?? emptyUTF8, pair.value.count)
                    key.pointee.next = val
                    val.pointee.next = val + 1
                    i &+= 1
                }
                (obj + (count &* 2)).pointee.next = obj + 1
                obj.child = obj + (count &* 2 &- 1)
            }
            return obj
        }
    }
    return nil
}
