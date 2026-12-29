internal import llvmc

/// A global value in LLVM IR.
public protocol Global: IRValue {}

extension Global {

  /// The LLVM IR "value type" of this global.
  ///
  /// This "value type" of a global differs from its formal type, which is always a pointer type.
  public var valueType: AnyType.UnsafeReference {
    .init(LLVMGlobalGetValueType(llvm.raw))
  }

  /// The linkage of this global.
  ///
  /// Set using `Module.setLinkage`.
  public var linkage: Linkage {
    .init(llvm: LLVMGetLinkage(llvm.raw))
  }

  /// The comdat of this global, if any.
  ///
  /// Set using `Module.setComdat`.
  public var comdat: Comdat.UnsafeReference? {
    LLVMGetComdat(llvm.raw).map(Comdat.UnsafeReference.init)
  }

}
