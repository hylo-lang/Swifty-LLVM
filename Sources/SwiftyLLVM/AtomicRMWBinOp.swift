internal import llvmc

/// The type of an atomic read-modify-write binary operation.
///
/// - See https://llvm.org/docs/LangRef.html#atomicrmw-instruction.
public enum AtomicRMWBinOp: Sendable, CaseIterable {

  /// Set the new value and return the old one.
  case xchg

  /// Add a value and return the old one.
  case add

  /// Subtract a value and return the old one.
  case sub

  /// And a value and return the old one.
  case and

  /// Not-And a value and return the old one.
  case nand

  /// OR a value and return the old one.
  case or

  /// Xor a value and return the old one.
  case xor

  /// Sets the value if it's greater than the original using a signed comparison and return the old
  /// one.
  case max

  /// Sets the value if it's smaller than the original using a signed comparison and return the old
  /// one.
  case min

  /// Sets the value if it's greater than the original using an unsigned comparison and return the
  /// old one.
  case umax

  /// Sets the value if it's smaller than the original using an unsigned comparison and return the
  /// old one.
  case umin

  /// Adds a floating-point value and returns the old one.
  case fadd

  /// Subtracts a floating-point value and returns the old one.
  case fsub

  /// Sets the value if it's greater than the original using a floating-point comparison and returns
  /// the old one.
  case fmax

  /// Sets the value if it's smaller than the original using a floating-point comparison and return
  /// the old one.
  case fmin

  /// Creates an instance from its LLVM representation.
  internal init(llvm: LLVMAtomicRMWBinOp) {
    switch llvm {
    case LLVMAtomicRMWBinOpXchg:
      self = .xchg
    case LLVMAtomicRMWBinOpAdd:
      self = .add
    case LLVMAtomicRMWBinOpSub:
      self = .sub
    case LLVMAtomicRMWBinOpAnd:
      self = .and
    case LLVMAtomicRMWBinOpNand:
      self = .nand
    case LLVMAtomicRMWBinOpOr:
      self = .or
    case LLVMAtomicRMWBinOpXor:
      self = .xor
    case LLVMAtomicRMWBinOpMax:
      self = .max
    case LLVMAtomicRMWBinOpMin:
      self = .min
    case LLVMAtomicRMWBinOpUMax:
      self = .umax
    case LLVMAtomicRMWBinOpUMin:
      self = .umin
    case LLVMAtomicRMWBinOpFAdd:
      self = .fadd
    case LLVMAtomicRMWBinOpFSub:
      self = .fsub
    case LLVMAtomicRMWBinOpFMax:
      self = .fmax
    case LLVMAtomicRMWBinOpFMin:
      self = .fmin
    default:
      unimplemented("atomic RMW binary operation \(llvm)")
    }
  }

  /// The LLVM representation of this instance.
  internal var llvm: LLVMAtomicRMWBinOp {
    switch self {
    case .xchg:
      return LLVMAtomicRMWBinOpXchg
    case .add:
      return LLVMAtomicRMWBinOpAdd
    case .sub:
      return LLVMAtomicRMWBinOpSub
    case .and:
      return LLVMAtomicRMWBinOpAnd
    case .nand:
      return LLVMAtomicRMWBinOpNand
    case .or:
      return LLVMAtomicRMWBinOpOr
    case .xor:
      return LLVMAtomicRMWBinOpXor
    case .max:
      return LLVMAtomicRMWBinOpMax
    case .min:
      return LLVMAtomicRMWBinOpMin
    case .umax:
      return LLVMAtomicRMWBinOpUMax
    case .umin:
      return LLVMAtomicRMWBinOpUMin
    case .fadd:
      return LLVMAtomicRMWBinOpFAdd
    case .fsub:
      return LLVMAtomicRMWBinOpFSub
    case .fmax:
      return LLVMAtomicRMWBinOpFMax
    case .fmin:
      return LLVMAtomicRMWBinOpFMin
    }
  }

}
