#ifdef _MSC_VER
#pragma warning(push)
#pragma warning(disable : 4624 4244)

#endif

// Used to create a fatal error in this file. Must preceed all other #includes

#ifdef NDEBUG
#define SWIFTY_LLVM_NDEBUG_BACKUP
#undef NDEBUG
#endif
#include <cassert> // Must be the first include, otherwise it may get included transitively.
// Restore NDEBUG if it was defined before this file.
#ifdef SWIFTY_LLVM_NDEBUG_BACKUP
#define NDEBUG
#undef SWIFTY_LLVM_NDEBUG_BACKUP
#endif

// Used to create a fatal error in this file. Must preceed all other #includes

#include "shim.h"
#include "llvm-c/Core.h"
#include "llvm-c/TargetMachine.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/IR/DataLayout.h"
#include "llvm/IR/DerivedTypes.h"
#include "llvm/IR/GlobalValue.h"
#include "llvm/MC/MCSubtargetInfo.h"
#include "llvm/MC/TargetRegistry.h"
#include "llvm/Passes/PassBuilder.h"
#include "llvm/Support/Allocator.h"
#include "llvm/Support/CommandLine.h"
#include "llvm/Support/Error.h"
#include "llvm/TargetParser/SubtargetFeature.h"
#include "llvm/TargetParser/Triple.h"
#include <utility>

#ifdef _MSC_VER
#pragma warning(pop)
#endif

using namespace llvm;

auto as_llvm(SwiftyLLVMPassOptimizationLevel x) -> llvm::OptimizationLevel {
  switch (x) {
  case SwiftyLLVMPassOptimizationLevelO0:
    return llvm::OptimizationLevel::O0;
  case SwiftyLLVMPassOptimizationLevelO1:
    return llvm::OptimizationLevel::O1;
  case SwiftyLLVMPassOptimizationLevelO2:
    return llvm::OptimizationLevel::O2;
  case SwiftyLLVMPassOptimizationLevelO3:
    return llvm::OptimizationLevel::O3;
  default:
    assert(!"fatal error: unhandled optimization level");
    return llvm::OptimizationLevel::O0;
  }
}

extern "C" {

auto SwiftyLLVMRunDefaultModulePasses(
  LLVMModuleRef self, LLVMTargetMachineRef t, SwiftyLLVMPassOptimizationLevel optimization
) -> void {
  // Create the analysis managers.
  LoopAnalysisManager lam;
  FunctionAnalysisManager fam;
  CGSCCAnalysisManager cgam;
  ModuleAnalysisManager mam;

  // Create a new pass manager builder.
  PassBuilder p(reinterpret_cast<llvm::TargetMachine *>(t)); // Un-erase opaque pointer.

  // Register all the basic analyses with the managers.
  p.registerModuleAnalyses(mam);
  p.registerCGSCCAnalyses(cgam);
  p.registerFunctionAnalyses(fam);
  p.registerLoopAnalyses(lam);
  p.crossRegisterProxies(lam, fam, cgam, mam);

  ModulePassManager mpm;
  if (optimization == SwiftyLLVMPassOptimizationLevelO0) {
    mpm = p.buildO0DefaultPipeline(OptimizationLevel::O0);
  } else {
    mpm = p.buildPerModuleDefaultPipeline(as_llvm(optimization));
  }

  // Run the passes.
  mpm.run(*unwrap(self), mam);
}

auto SwiftyLLVMGetArgumentIndex(LLVMValueRef argument) -> long {
  llvm::Value *v = llvm::unwrap(argument);

  if (llvm::Argument *Arg = llvm::dyn_cast<llvm::Argument>(v)) {
    return Arg->getArgNo();
  }

  return -1;
}

auto SwiftyLLVMGetProgramAddressSpace(LLVMTargetDataRef dataLayout) -> unsigned int {
  llvm::DataLayout *td = llvm::unwrap(dataLayout);
  return td->getProgramAddressSpace();
}

auto SwiftyLLVMGetGlobalValueAddressSpace(LLVMValueRef global) -> unsigned int {
  assert(global && "`global` must not be null");
  return llvm::cast<llvm::GlobalValue>(llvm::unwrap(global))->getAddressSpace();
}

auto SwiftyLLVMIsCPUValid(LLVMTargetRef target, const char *triple, const char *cpu) -> bool {
  assert(target && "`target` must not be null");
  assert(triple && "`triple` must not be null");
  assert(cpu && "`cpu` must not be null");

  if (cpu[0] == '\0')
    return 1;

  auto *llvmTarget = reinterpret_cast<const llvm::Target *>(target); // Un-erase opaque pointer.
  std::unique_ptr<llvm::MCSubtargetInfo> i(
    llvmTarget->createMCSubtargetInfo(llvm::Triple(triple), "", "")
  );
  assert(i && "invalid triple: failed to create MCSubtargetInfo for validated triple");

  return i->isCPUStringValid(cpu) ? 1 : 0;
}

auto SwiftyLLVMGetFirstInvalidFeature(
  LLVMTargetRef target, const char *triple, const char *features
) -> char * {
  assert(target && "target must not be null");
  assert(triple && "triple must not be null");
  assert(features && "features must not be null");

  if (features[0] == '\0')
    return nullptr;

  const auto *llvmTarget = reinterpret_cast<llvm::Target *>(target); // Un-erase opaque pointer.
  const auto subtarget = std::unique_ptr<llvm::MCSubtargetInfo>(
    llvmTarget->createMCSubtargetInfo(llvm::Triple(triple), "", "")
  );
  assert(subtarget && "failed to create MCSubtargetInfo for validated triple");

  auto knownFeatures = subtarget->getAllProcessorFeatures();

  std::vector<std::string> parts;
  llvm::SubtargetFeatures::Split(parts, features);

  auto it = llvm::find_if_not(parts, [&](const std::string &entry) {
    const auto name = llvm::SubtargetFeatures::StripFlag(entry);
    return llvm::any_of(knownFeatures, [&](const llvm::SubtargetFeatureKV &kv) {
      return llvm::StringRef(kv.key()) == name;
    });
  });

  if (it == parts.end())
    return nullptr;

  return LLVMCreateMessage(llvm::SubtargetFeatures::StripFlag(*it).str().c_str());
}

auto SwiftyLLVMGetParamType(LLVMTypeRef functionType, unsigned int index) -> LLVMTypeRef {
  assert(functionType && "`functionType` must not be null");
  auto *t = llvm::cast<llvm::FunctionType>(llvm::unwrap(functionType));
  assert(index < t->getNumParams() && "`index` is out of bounds");
  return llvm::wrap(t->getParamType(index));
}

long SwiftyLLVMGetStackAlignment(LLVMTargetDataRef dataLayout) {
  llvm::DataLayout *td = llvm::unwrap(dataLayout);
  auto n = td->getStackAlignment();
  if (n.has_value()) {
    return n.value().value();
  } else {
    return -1;
  }
}

auto SwiftyLLVMExpandResponseFile(
  const char *command_line_argument, void *context,
  void (*receive_expansions)(void *context, const char *const *expanded_arguments, size_t count)
) -> char * {
#ifdef _WIN32
  auto tokenize = cl::TokenizeWindowsCommandLine;
#else
  auto tokenize = cl::TokenizeGNUCommandLine;
#endif
  BumpPtrAllocator storage;
  cl::ExpansionContext expansion(storage, tokenize);
  SmallVector<const char *, 16> arguments{command_line_argument};
  if (auto error = expansion.expandResponseFiles(arguments); !error) {
    receive_expansions(context, arguments.data(), arguments.size());
    return nullptr;
  } else {
    return LLVMCreateMessage(toString(std::move(error)).c_str());
  }
}

} // extern "C"
