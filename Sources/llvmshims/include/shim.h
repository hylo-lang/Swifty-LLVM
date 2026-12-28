#ifndef SWIFTYLLVM_LLVMSHIMS_H
#define SWIFTYLLVM_LLVMSHIMS_H

#include "llvm-c/ExternC.h"
#include "llvm-c/Target.h"
#include "llvm-c/TargetMachine.h"
#include "llvm-c/Types.h"
#include <stdbool.h>
#include <stddef.h>

LLVM_C_EXTERN_C_BEGIN

/// Optimization level of a pass.
///
/// - See: llvm::OptimizationLevel
typedef enum {
  SwiftyLLVMPassOptimizationLevelO0,
  SwiftyLLVMPassOptimizationLevelO1,
  SwiftyLLVMPassOptimizationLevelO2,
  SwiftyLLVMPassOptimizationLevelO3,
} SwiftyLLVMPassOptimizationLevel;

/// Runs the default module passes on module `m`, using target machine `t` and `optimization`.
void SwiftyLLVMRunDefaultModulePasses(
  LLVMModuleRef m, LLVMTargetMachineRef t, SwiftyLLVMPassOptimizationLevel optimization
);

/// Returns the index of `argument`, or -1 if the value is not an argument.
long SwiftyLLVMGetArgumentIndex(LLVMValueRef argument);

/// Returns the address space of function pointers in `dataLayout`.
unsigned int SwiftyLLVMGetProgramAddressSpace(LLVMTargetDataRef dataLayout);

/// Returns the address space of `global`.
///
/// - Requires:
///  - `global` must be non-null.
///  - `global` must be a global value.
unsigned int SwiftyLLVMGetGlobalValueAddressSpace(LLVMValueRef global);

/// Returns true iff `cpu` is a recognised CPU name for `target` and
/// `triple` or `cpu` is empty (meaning generic).
///
/// - Requires:
///   - `target` must be non-null.
///   - `triple` must be non-null and form a valid triple corresponding to
///     `target`.
///   - `cpu` must be non-null.
bool SwiftyLLVMIsCPUValid(LLVMTargetRef target, const char *triple, const char *cpu);

/// Returns the first unrecognised feature name (without the +/- prefix) in `features` for `target`
/// and `triple`, or NULL if all features are valid.
///
/// `features` is a comma-separated list of "+feature" or "-feature" entries.
/// The returned string must be freed with `LLVMDisposeMessage`.
///
/// - Requires:
///   - `target` must be non-null.
///   - `triple` must be non-null and form a valid triple corresponding to `target`.
///   - `features` must be non-null.
char *SwiftyLLVMGetFirstInvalidFeature(
  LLVMTargetRef target, const char *triple, const char *features
);

/// Returns the type of the parameter at `index` in the function type `functionType`.
///
/// - Requires: `index` must be less than the number of parameters of `functionType`.
LLVMTypeRef SwiftyLLVMGetParamType(LLVMTypeRef functionType, unsigned int index);

/// Returns the natural stack alignment, or `-1` if one wasn't specified.
long SwiftyLLVMGetStackAlignment(LLVMTargetDataRef dataLayout);

/// Calls `receive_expansions` exactly once, passing `context`, an array of pointers to
/// null-terminated command-line arguments formed by expanding any `@file` references in
/// `command_line_argument`, and the array's length. Returns `NULL` on success.
///
/// On error, `receive_expansions` is not called and a null-terminated error message is returned,
/// which must be disposed of via `LLVMDisposeMessage`.
///
/// The array and the strings it points to are invalid after `receive_expansions` returns.
///
/// - Relative paths are resolved from the current working directory.
/// - Arguments in files are tokenized according to the host platform's quoting rules.
/// - Any `@file` references in the result are expanded recursively.
/// - An error is reported if a reference cycle is found.
/// - References to missing files appear verbatim in the resulting argument list and
///   do not cause errors to be reported.
///
/// - Requires: `command_line_argument` points to a null-terminated string and `receive_expansions`
///   is non-null.
char *SwiftyLLVMExpandResponseFile(
  const char *command_line_argument, void *context,
  void (*receive_expansions)(void *context, const char *const *expanded_arguments, size_t count)
);

LLVM_C_EXTERN_C_END

#endif
