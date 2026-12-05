extension UnsafeMutableJSONDocument {

    /// Apply a JSON Patch (RFC 6902) to a value from an immutable document.
    ///
    /// Neither the original value nor the patch is modified.
    /// - Parameters:
    ///   - patch: The patch, which must be an array of operations.
    ///   - original: The value to patch.
    /// - Returns: The patched value, which belongs to this document.
    /// - Throws: ``JSONPatchError`` if the patch is invalid or an operation fails.
    public func applyingPatch(_ patch: UnsafeJSONValue, to original: UnsafeJSONValue) throws(JSONPatchError) -> UnsafeMutableJSONValue {
        var err = RawPatchErr()
        guard let value = TJSON.patch(ptr, original.ptr, patch.ptr, &err) else {
            throw JSONPatchError(err)
        }
        return UnsafeMutableJSONValue(value)
    }

    /// Apply a JSON Patch (RFC 6902) to a value from a mutable document.
    ///
    /// Neither the original value nor the patch is modified.
    /// - Parameters:
    ///   - patch: The patch, which must be an array of operations.
    ///   - original: The value to patch.
    /// - Returns: The patched value, which belongs to this document.
    /// - Throws: ``JSONPatchError`` if the patch is invalid or an operation fails.
    public func applyingPatch(_ patch: UnsafeMutableJSONValue, to original: UnsafeMutableJSONValue) throws(JSONPatchError) -> UnsafeMutableJSONValue {
        var err = RawPatchErr()
        guard let value = mutPatch(ptr, original.ptr, patch.ptr, &err) else {
            throw JSONPatchError(err)
        }
        return UnsafeMutableJSONValue(value)
    }

    /// Apply a JSON Merge Patch (RFC 7396) to a value from an immutable document.
    ///
    /// Neither the original value nor the patch is modified.
    /// - Parameters:
    ///   - patch: The merge patch.
    ///   - original: The value to patch.
    /// - Returns: The patched value, which belongs to this document, or `nil` if memory allocation failed.
    public func applyingMergePatch(_ patch: UnsafeJSONValue, to original: UnsafeJSONValue) -> UnsafeMutableJSONValue? {
        mergePatch(ptr, original.ptr, patch.ptr).map(UnsafeMutableJSONValue.init)
    }

    /// Apply a JSON Merge Patch (RFC 7396) to a value from a mutable document.
    ///
    /// Neither the original value nor the patch is modified.
    /// - Parameters:
    ///   - patch: The merge patch.
    ///   - original: The value to patch.
    /// - Returns: The patched value, which belongs to this document, or `nil` if memory allocation failed.
    public func applyingMergePatch(_ patch: UnsafeMutableJSONValue, to original: UnsafeMutableJSONValue) -> UnsafeMutableJSONValue? {
        mutMergePatch(ptr, original.ptr, patch.ptr).map(UnsafeMutableJSONValue.init)
    }
}
