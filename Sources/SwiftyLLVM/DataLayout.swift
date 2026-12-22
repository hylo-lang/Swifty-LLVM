internal import llvmc
internal import llvmshims

/// How data are represented in memory for a particular target machine.
///
/// - See https://llvm.org/docs/LangRef.html#data-layout.
public struct DataLayout: ~Copyable {

  /// A handle to the LLVM object wrapped by this instance.
  internal let llvm: LLVMTargetDataRef

  /// Creates an instance wrapping `llvm`.
  internal init(_ llvm: LLVMTargetDataRef) {
    self.llvm = llvm
  }

  deinit {
    LLVMDisposeTargetData(llvm)
  }

  /// Returns the number of bits in the representation of `type`'s instances.
  public func bitWidth<T: IRType>(of type: UnsafeReference<T>) -> Int {
    Int(LLVMSizeOfTypeInBits(llvm, type.llvm.raw))
  }

  /// Returns the storage size of the representation of `type`'s instances in bytes.
  public func storageSize<T: IRType>(of type: UnsafeReference<T>) -> Int {
    Int(LLVMStoreSizeOfType(llvm, type.llvm.raw))
  }

  /// Returns the number of bytes from one instance of `type` to the next when stored in contiguous
  /// memory.
  public func storageStride<T: IRType>(of type: UnsafeReference<T>) -> Int {
    let align = abiAlignment(of: type)
    assert(align > 0)
    return (storageSize(of: type) + align - 1) / align * align
  }

  /// The alignment of `type`'s instances in bytes as specified by the target ABI.
  ///
  /// - Guarantees:
  ///   - Less than or equal to the preferred alignment.
  ///   - A power of 2.
  /// - Requires: `type` is sized (i.e. not void or a function type).
  public func abiAlignment<T: IRType>(of type: UnsafeReference<T>) -> Int {
    precondition(type.unsafe[].isSized, "Cannot get alignment of unsized type.")
    return Int(LLVMABIAlignmentOfType(llvm, type.raw))
  }

  /// The alignment of `type`'s instances in bytes when it's most efficient to access values.
  ///
  /// - Guarantees:
  ///   - Greater than or equal to the ABI alignment.
  ///   - A power of 2.
  /// - Requires: `type` is sized (i.e. not void or a function type).
  public func preferredAlignment<T: IRType>(of type: UnsafeReference<T>) -> Int {
    precondition(type.unsafe[].isSized, "Cannot get alignment of unsized type.")
    return Int(LLVMPreferredAlignmentOfType(llvm, type.raw))
  }

  /// Returns the offset in bytes of the element at `index`.
  ///
  /// - Requires: `index` is a valid element index in `type`.
  public func offset(of index: Int, in type: StructType.UnsafeReference) -> Int {
    Int(LLVMOffsetOfElement(llvm, type.llvm.raw, UInt32(index)))
  }

  /// Returns the index of the element containing the byte at `offset`.
  ///
  /// - Requires: `offset` is a valid byte offset in `type`.
  public func index(at offset: Int, in type: StructType.UnsafeReference) -> Int {
    Int(LLVMElementAtOffset(llvm, type.llvm.raw, UInt64(offset)))
  }

  /// The natural stack alignment of the target, or `nil` if it isn't specified.
  public var stackAlignment: Int? {
    let a = SwiftyLLVMGetStackAlignment(llvm)
    return (a >= 0) ? Int(a) : nil
  }

  /// The size of pointers in bytes in the default address space.
  public var pointerSize: Int {
    Int(LLVMPointerSize(llvm))
  }

  /// The address space in which function pointers are represented.
  public var programAddressSpace: AddressSpace {
    .init(SwiftyLLVMGetProgramAddressSpace(llvm))
  }

  /// Returns an integer type with equal size to pointers in the default address space.
  internal func pointerSizedIntegerType(in context: ContextRef) -> IntegerType.UnsafeReference {
    .init(LLVMIntPtrTypeInContext(context.raw, llvm))
  }

}

extension DataLayout {

  /// The canonical LLVM data layout string.
  public var description: String {
    guard let s = LLVMCopyStringRepOfTargetData(llvm) else { return "" }
    defer { LLVMDisposeMessage(s) }
    return .init(cString: s)
  }

}
