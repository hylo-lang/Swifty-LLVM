internal import llvmc

/// The type of an atomic read-modify-write binary operation.
///
/// Each operation takes two arguments, hereafter referred to as `lhs` and `rhs`. The first refers
/// to the value being read from and written to memory. The second is an immediate operand. The
/// instruction's result is the original value of `lhs`, before any update.
///
/// - See https://llvm.org/docs/LangRef.html#atomicrmw-instruction.
public enum AtomicRMWBinOp: Sendable, CaseIterable {

  /// Replaces `lhs` with `rhs`.
  case xchg

  /// Increments `lhs` by `rhs`.
  case add

  /// Decrements `lhs` by `rhs`.
  case sub

  /// Writes to `lhs` the result of a bitwise AND between `lhs` and `rhs`.
  case and

  /// Writes to `lhs` the inverted result of a bitwise AND between `lhs` and `rhs`.
  case nand

  /// Writes to `lhs` the result of a bitwise OR between `lhs` and `rhs`.
  case or

  /// Writes to `lhs` the result of a bitwise XOR between `lhs` and `rhs`.
  case xor

  /// Writes to `lhs` the maximum of `lhs` and `rhs`, using signed comparison.
  case max

  /// Writes to `lhs` the minimum of `lhs` and `rhs`, using signed comparison
  case min

  /// Writes to `lhs` the maximum of `lhs` and `rhs`, using unsigned comparison.
  case umax

  /// Writes to `lhs` the minimum of `lhs` and `rhs`, using unsigned comparison.
  case umin

  /// Increments `lhs` by `rhs`, using floating-point arithmetic.
  case fadd

  /// Decrements `lhs` by `rhs`, using floating-point arithmetic.
  case fsub

  /// Writes to `lhs` the maximum of `lhs` and `rhs`, using floating-point arithmetic.
  case fmax

  /// Writes to `lhs` the minimum of `lhs` and `rhs`, using floating-point arithmetic.
  case fmin

  /// Increments `lhs` by one if the result is not above `rhs` or writes 0 to `lhs` otherwise,
  /// using unsigned comparison.
  case uinc_wrap

  /// Decrements `lhs` by one if the result is between 0 and `rhs` (excluded) or writes `rhs` to
  /// `lhs` otherwise, using unsigned comparison.
  case udec_wrap

  /// Decrements `lhs` by `rhs` iff the operation does not cause unsigned overflow.
  case usub_cond

  /// Decrements `lhs` by `rhs` if the result is greater than 0 or writes 0 to `lhs` otherwise,
  /// using unsigned comparison.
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
