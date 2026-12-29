internal import llvmc

/// The instruction for the linker on what to do when multiple sections with the same COMDAT key are
/// found.
///
/// - See:
///   https://learn.microsoft.com/en-us/windows/win32/debug/pe-format#comdat-sections-object-only
///
/// Target support:
/// - XCOFF and Mach-O don't support COMDATs.
/// - COFF supports all selection kinds. Non-nodeduplicate selection kinds need a non-local linkage
///   COMDAT symbol.
/// - ELF supports `any` and `nodeduplicate`.
/// - WebAssembly only supports `any`.
public enum ComdatSelection: Sendable {

  /// Any section that defines the same COMDAT symbol can be linked; the rest are removed.
  ///
  /// Supported on all targets where COMDATs are supported. See `Target.supportsComdats`.
  case any

  /// Upon duplicate definitions, no deduplication is performed. On COFF, if a symbol is already
  /// defined, the linker issues a "multiply defined symbol" error.
  ///
  /// Only supported on COFF and ELF.
  case nodeduplicate

  /// The linker chooses an arbitrary section among the definitions for this symbol. Unless all
  /// definitions match exactly (sans relocatable function calls), a "multiply defined symbol" error
  /// is issued.
  ///
  /// Only supported on COFF.
  case exactmatch

  /// The linker chooses the largest definition from among all of the definitions for this symbol.
  /// If multiple definitions have this size, the choice between them is arbitrary.
  ///
  /// Only supported on COFF.
  case largest

  /// The linker chooses an arbitrary section among the definitions for this symbol. If all
  /// definitions are not the same size, a "multiply defined symbol" error is issued.
  ///
  /// Only supported on COFF.
  case samesize

  /// Creates an instance from its LLVM representation.
  internal init(llvm: LLVMComdatSelectionKind) {
    self =
      switch llvm {
      case LLVMAnyComdatSelectionKind: .any
      case LLVMNoDeduplicateComdatSelectionKind: .nodeduplicate
      case LLVMExactMatchComdatSelectionKind: .exactmatch
      case LLVMLargestComdatSelectionKind: .largest
      case LLVMSameSizeComdatSelectionKind: .samesize
      default: unimplemented("LLVM comdat selection kind \(llvm)")
      }
  }

  /// The LLVM representation of `self`.
  internal var llvm: LLVMComdatSelectionKind {
    switch self {
    case .any: LLVMAnyComdatSelectionKind
    case .nodeduplicate: LLVMNoDeduplicateComdatSelectionKind
    case .exactmatch: LLVMExactMatchComdatSelectionKind
    case .largest: LLVMLargestComdatSelectionKind
    case .samesize: LLVMSameSizeComdatSelectionKind
    }
  }

  /// The selection kinds supported in ELF objects.
  public static let supportedInELF: [ComdatSelection] = [.any, .nodeduplicate]

  /// The selection kinds supported in COFF objects.
  public static let supportedInCOFF: [ComdatSelection] = [
    .any, .nodeduplicate, .exactmatch, .largest, .samesize,
  ]

  /// The selection kinds supported in WASM objects.
  public static let supportedInWASM: [ComdatSelection] = [.any]

}
