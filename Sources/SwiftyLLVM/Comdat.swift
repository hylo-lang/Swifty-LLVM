internal import llvmc

/// A named group of global objects that the linker keeps or discards as a unit.
///
/// Comdats are identified by their key, which is unique within a module. When several object files
/// define a comdat with the same key, the linker resolves the duplicates according to its
/// `selectionKind`.
///
/// Create instances using `Module.demandComdat` and add members using `Module.setComdat`.
/// A comdat may have any number of members but a global is a member of at most one comdat.
///
/// - Note: On COFF, at least one member must be named after the comdat's key by the time code is
///   generated.
/// - See: https://llvm.org/docs/LangRef.html#comdats
public struct Comdat: LLVMEntity {

  public typealias Handle = ComdatRef

  /// The native handle wrapped by this instance.
  internal var llvm: ComdatRef

  /// Creates an instance wrapping `handle`.
  public init(temporarilyWrapping handle: ComdatRef) {
    self.llvm = handle
  }

  /// The instruction for the linker about what to do when two sections with the same comdat key are
  /// found.
  ///
  /// Set using `Module.setComdatSelection`.
  public var selectionKind: ComdatSelection {
    .init(llvm: LLVMGetComdatSelectionKind(llvm.raw))
  }

}
