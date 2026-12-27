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

  /// XOR a value and return the old one.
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

  /// Increments the value with wraparound to zero when the result is above the operand.
  case uinc_wrap

  /// Decements the value with wraparound to the operand when the result is below 0.
  case udec_wrap

  /// Subtracts the operand from the value iff the operation does not cause unsigned overflow.
  case usub_cond

  /// Subtracts the operand from the value with unsigned clamping to zero.
  case usub_sat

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
    case LLVMAtomicRMWBinOpUIncWrap:
      self = .uinc_wrap
    case LLVMAtomicRMWBinOpUDecWrap:
      self = .udec_wrap
    case LLVMAtomicRMWBinOpUSubCond:
      self = .usub_cond
    case LLVMAtomicRMWBinOpUSubSat:
      self = .usub_sat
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
    case .uinc_wrap:
      return LLVMAtomicRMWBinOpUIncWrap
    case .udec_wrap:
      return LLVMAtomicRMWBinOpUDecWrap
    case .usub_cond:
      return LLVMAtomicRMWBinOpUSubCond
    case .usub_sat:
      return LLVMAtomicRMWBinOpUSubSat
    }
  }

  /// All read-modify-write operations applying to integers.
  public static let integerOperations: [AtomicRMWBinOp] = [
    .xchg, .add, .sub, .and, .nand, .or, .xor, .max, .min, .umax, .umin,
    .uinc_wrap, .udec_wrap, .usub_cond, .usub_sat,
  ]

  /// All read-modify-write operations applying to floating-point numbers.
  public static let floatingPointOperations: [AtomicRMWBinOp] = [
    .xchg, .fadd, .fsub, .fmax, .fmin,
  ]


}
