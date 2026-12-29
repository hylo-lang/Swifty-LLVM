internal import llvmc
internal import llvmshims

/// The top-level structure in an LLVM program.
///
/// - See https://llvm.org/docs/LangRef.html#module-structure.
public struct Module: ~Copyable {

  /// The context owning the contents of the LLVM module.
  internal let context: LLVMContextRef

  /// The LLVM module.
  private let module: LLVMModuleRef

  /// The target machine for which code is being generated in this LLVM module.
  public let targetMachine: TargetMachine

  /// The data layout of the module.
  public var layout: DataLayout { _read { yield targetMachine.layout } }

  /// The `void` type.
  public let void: VoidType.UnsafeReference

  /// The `ptr` type in the default address space.
  public let ptr: PointerType.UnsafeReference

  /// The pointer type with program address space according to the module's data layout.
  public let functionPointer: PointerType.UnsafeReference

  /// The 16-bit floating-point type `half`.
  ///
  /// Represented as IEEE 754 binary16.
  public let half: FloatingPointType.UnsafeReference

  /// The 16-bit "brain" floating-point type `bfloat`.
  ///
  /// Represented as truncated IEEE 754 binary32, with 1 sign bit, 8 exponent bits and
  /// 7 fraction bits.
  public let bfloat: FloatingPointType.UnsafeReference

  /// The 32-bit floating-point type `float`.
  ///
  /// Represented as IEEE 754 binary32.
  public let float: FloatingPointType.UnsafeReference

  /// The 64-bit floating-point type `double`.
  ///
  /// Represented as IEEE 754 binary64.
  public let double: FloatingPointType.UnsafeReference

  /// The 80-bit floating-point type `x86_fp80`.
  ///
  /// Represented as in X87.
  public let x86_fp80: FloatingPointType.UnsafeReference

  /// The 128-bit floating-point type `fp128`.
  ///
  /// Represented as IEEE 754 binary128.
  public let fp128: FloatingPointType.UnsafeReference

  /// The 128-bit floating-point type `ppc_fp128`.
  ///
  /// Represented as the PowerPC double-double format, with two 64-bit IEEE 754 binary64 parts.
  public let ppc_fp128: FloatingPointType.UnsafeReference

  /// The 1-bit integer type.
  public let i1: IntegerType.UnsafeReference

  /// The 8-bit integer type.
  public let i8: IntegerType.UnsafeReference

  /// The 16-bit integer type.
  public let i16: IntegerType.UnsafeReference

  /// The 32-bit integer type.
  public let i32: IntegerType.UnsafeReference

  /// The 64-bit integer type.
  public let i64: IntegerType.UnsafeReference

  /// The 128-bit integer type.
  public let i128: IntegerType.UnsafeReference

  /// An integer type with equal size to pointers in the default address space.
  public let iptr: IntegerType.UnsafeReference

  /// Creates an instance by taking ownership of `context` and `module`.
  private init(
    targetMachine: consuming TargetMachine, context: LLVMContextRef, module: LLVMModuleRef
  ) {
    let contextRef = ContextRef(context)

    // Configure the module's target and data layout.
    LLVMSetTarget(module, targetMachine.triple)
    LLVMSetModuleDataLayout(module, targetMachine.layout.llvm)

    self.context = context
    self.module = module
    self.targetMachine = targetMachine
    self.void = VoidType.create(in: contextRef)
    self.ptr = PointerType.create(inAddressSpace: .default, in: contextRef)
    self.half = FloatingPointType.half(in: contextRef)
    self.bfloat = FloatingPointType.bfloat(in: contextRef)
    self.float = FloatingPointType.float(in: contextRef)
    self.double = FloatingPointType.double(in: contextRef)
    self.x86_fp80 = FloatingPointType.x86_fp80(in: contextRef)
    self.fp128 = FloatingPointType.fp128(in: contextRef)
    self.ppc_fp128 = FloatingPointType.ppc_fp128(in: contextRef)
    self.i1 = IntegerType.create(1, in: contextRef)
    self.i8 = IntegerType.create(8, in: contextRef)
    self.i16 = IntegerType.create(16, in: contextRef)
    self.i32 = IntegerType.create(32, in: contextRef)
    self.i64 = IntegerType.create(64, in: contextRef)
    self.i128 = IntegerType.create(128, in: contextRef)
    self.iptr = self.targetMachine.layout.pointerSizedIntegerType(in: contextRef)
    self.functionPointer = PointerType.create(
      inAddressSpace: .init(SwiftyLLVMGetProgramAddressSpace(LLVMGetModuleDataLayout(module))),
      in: contextRef)
  }

  /// Dispose of the managed resources.
  deinit {
    LLVMDisposeModule(module)
    LLVMContextDispose(context)
  }

  /// Creates an instance with `name`.
  public init(_ name: String, targetMachine: consuming TargetMachine) {
    let c = LLVMContextCreate()!
    let m = LLVMModuleCreateWithNameInContext(name, c)!
    self.init(targetMachine: targetMachine, context: c, module: m)
  }

  /// A handle to the LLVM object wrapped by this instance.
  public var llvmModule: ModuleRef { .init(module) }

  /// The name of the module.
  public var name: String {
    get {
      String(from: llvmModule.raw, readingWith: LLVMGetModuleIdentifier(_:_:)) ?? ""
    }
    set {
      LLVMSetModuleIdentifier(llvmModule.raw, newValue, newValue.utf8.count)
    }
  }

  /// The target of the module.
  public var target: Backend { targetMachine.backend }

  /// Verifies if the IR in `self` is well formed and throws an error if it isn't.
  public func verify() throws {
    var message: UnsafeMutablePointer<CChar>? = nil
    defer { LLVMDisposeMessage(message) }
    let status = withUnsafeMutablePointer(to: &message, { (m) in
      LLVMVerifyModule(llvmModule.raw, LLVMReturnStatusAction, m)
    })

    if status != 0 {
      throw LLVMError(.init(cString: message!))
    }
  }

  /// Runs the default LLVM module pass pipeline tuned for `optimization`.
  public mutating func runDefaultModulePasses(optimization: OptimizationLevel = .none) {
    SwiftyLLVMRunDefaultModulePasses(
      llvmModule.raw, targetMachine.llvm, optimization.swiftyLLVMRepresentation)
  }

  /// Writes the LLVM bitcode of this module to `filepath`.
  ///
  /// - See https://llvm.org/docs/BitCodeFormat.html.
  public func writeBitcode(to filepath: String) throws {
    guard LLVMWriteBitcodeToFile(llvmModule.raw, filepath) == 0 else {
      throw LLVMError("write failure")
    }
  }

  /// Returns the LLVM bitcode of this module.
  ///
  /// - See https://llvm.org/docs/BitCodeFormat.html.
  public func bitcode() -> MemoryBuffer {
    .init(LLVMWriteBitcodeToMemoryBuffer(llvmModule.raw), owned: true)
  }

  /// Returns the string representation of this module in LL code.
  public func llCode() -> String {
    let s = LLVMPrintModuleToString(llvmModule.raw)
    defer { LLVMDisposeMessage(s) }
    return String(cString: s!)
  }

  /// Compiles this module and writes a result of kind `type` to `filepath`.
  public func write(
    _ type: CodeGenerationKind,
    to filepath: String
  ) throws {
    var error: UnsafeMutablePointer<CChar>? = nil
    LLVMTargetMachineEmitToFile(targetMachine.llvm, llvmModule.raw, filepath, type.llvm, &error)

    if let e = error {
      defer { LLVMDisposeMessage(e) }
      throw LLVMError(.init(cString: e))
    }
  }

  /// Compiles this module to machine code and returns the result of kind `type`.
  public func compile(
    _ type: CodeGenerationKind
  ) throws -> MemoryBuffer {
    var output: LLVMMemoryBufferRef? = nil
    var error: UnsafeMutablePointer<CChar>? = nil
    LLVMTargetMachineEmitToMemoryBuffer(
      targetMachine.llvm, llvmModule.raw, type.llvm, &error, &output)

    if let e = error {
      defer { LLVMDisposeMessage(e) }
      throw LLVMError(.init(cString: e))
    }

    return .init(output!, owned: true)
  }

  /// Returns the type named `name`, or `nil` if no such type exists.
  public func type(named name: String) -> AnyType.UnsafeReference? {
    LLVMGetTypeByName2(context, name).map { AnyType.UnsafeReference($0) }
  }

  /// Returns the function named `name`, or `nil` if no such function exists.
  public func function(named name: String) -> Function.UnsafeReference? {
    LLVMGetNamedFunction(llvmModule.raw, name).map { Function.UnsafeReference($0) }
  }

  /// Returns the global named `name`, or `nil` if no such global exists.
  public func global(named name: String) -> GlobalVariable.UnsafeReference? {
    LLVMGetNamedGlobal(llvmModule.raw, name).map { GlobalVariable.UnsafeReference($0) }
  }

  /// Returns the intrinsic named `name` specialized for `parameters`, or `nil` if no such
  /// intrinsic exists.
  public mutating func intrinsic(
    named name: IntrinsicFunction.Name, for parameters: [AnyType.UnsafeReference] = []
  ) -> IntrinsicFunction.UnsafeReference? {
    let llvmId = LLVMLookupIntrinsicID(name.value, name.value.utf8.count)
    guard llvmId != 0 else { return nil }

    var p = parameters.map({ Optional.some($0.raw) })
    return p.withUnsafeMutableBufferPointer { buffer in
      LLVMGetIntrinsicDeclaration(self.llvmModule.raw, llvmId, buffer.baseAddress, parameters.count)
        .map { IntrinsicFunction.UnsafeReference($0) }
    }
  }

  /// Creates and returns a global variable with `name` and `type`.
  ///
  /// A unique name is generated if `name` is empty or if `self` already contains a global with
  /// the same name.
  ///
  /// - See https://llvm.org/docs/LangRef.html#global-variables.
  public mutating func addGlobalVariable<T: IRType>(
    _ name: String? = nil,
    _ type: T.UnsafeReference,
    inAddressSpace s: AddressSpace = .default
  ) -> GlobalVariable.UnsafeReference {
    if let handle = LLVMAddGlobalInAddressSpace(llvmModule.raw, type.raw, name ?? "", s.llvm) {
      return GlobalVariable.UnsafeReference(handle)
    } else {
      unreachable("Failed to add global variable '\(name ?? "")' in address space '\(s)'.")
    }
  }

  /// Returns a global variable with `name` and `type`, declaring it if it doesn't exist.
  ///
  /// - Requires: `type` and address space `s` are consistent with existing variable, if present.
  ///
  /// - See https://llvm.org/docs/LangRef.html#global-variables.
  public mutating func declareGlobalVariable<T: IRType>(
    _ name: String,
    _ type: T.UnsafeReference,
    inAddressSpace s: AddressSpace = .default
  ) -> GlobalVariable.UnsafeReference {
    if let g = global(named: name) {
      precondition(g.unsafe[].valueType == type.t)
      precondition(g.unsafe[].addressSpace == s)
      return g
    } else {
      return addGlobalVariable(name, type, inAddressSpace: s)
    }
  }

  /// Returns a function with `name` and `type`, declaring it if it doesn't exist.
  ///
  /// - Requires: If function with `name` already exists, it is of type `type`.
  ///
  /// - See https://llvm.org/docs/LangRef.html#functions.
  public mutating func declareFunction(
    _ name: String, _ type: FunctionType.UnsafeReference
  ) -> Function.UnsafeReference {
    if let existing = function(named: name) {
      let existingType = existing.unsafe[].valueType
      precondition(existingType == type.t)
      return existing
    } else {
      return Function.UnsafeReference(LLVMAddFunction(llvmModule.raw, name, type.raw)!)
    }
  }

  /// Creates a target-independent function attribute with `name` and optional `value`.
  public mutating func functionAttribute(
    _ name: Function.AttributeName, _ value: UInt64 = 0
  ) -> Function.Attribute.UnsafeReference {
    .init(LLVMCreateEnumAttribute(context, name.id, value))
  }

  /// Creates a target-independent parameter attribute with `name` and optional `value`.
  public mutating func parameterAttribute(
    _ name: Parameter.AttributeName, _ value: UInt64 = 0
  ) -> Parameter.Attribute.UnsafeReference {
    .init(LLVMCreateEnumAttribute(context, name.id, value))
  }

  /// Creates a target-independent return attribute with `name` and optional `value`.
  public mutating func returnAttribute(
    _ name: Function.Return.AttributeName, _ value: UInt64 = 0
  ) -> Function.Return.Attribute.UnsafeReference {
    .init(LLVMCreateEnumAttribute(context, name.id, value))
  }

  /// Adds attribute `a` to `f`.
  public mutating func addFunctionAttribute(
    _ a: Function.Attribute.UnsafeReference, to f: Function.UnsafeReference
  ) {
    let i = UInt32(bitPattern: Int32(LLVMAttributeFunctionIndex))
    LLVMAddAttributeAtIndex(f.raw, i, a.raw)
  }

  /// Adds attribute `a` to the return value of `f`.
  public mutating func addReturnAttribute(
    _ a: Function.Return.Attribute.UnsafeReference, to f: Function.UnsafeReference
  ) {
    let i = UInt32(LLVMAttributeReturnIndex)
    LLVMAddAttributeAtIndex(f.raw, i, a.raw)
  }

  /// Adds attribute `a` to parameter `p`.
  public mutating func addParameterAttribute(
    _ a: Parameter.Attribute.UnsafeReference, to p: Parameter.UnsafeReference
  ) {
    let parameter = p.unsafe[]
    let i = UInt32(parameter.index + 1)
    LLVMAddAttributeAtIndex(parameter.parent.llvm.raw, i, a.raw)
  }

  /// Adds the attribute named `name` to function `f`, and returns it.
  @discardableResult
  public mutating func addFunctionAttribute(
    named name: Function.AttributeName, to f: Function.UnsafeReference
  ) -> Function.Attribute.UnsafeReference {
    let a = functionAttribute(name)
    addFunctionAttribute(a, to: f)
    return a
  }

  /// Adds the attribute named `name` to the return value of function `f`, and returns it.
  @discardableResult
  public mutating func addReturnAttribute(
    named name: Function.Return.AttributeName, to f: Function.UnsafeReference
  ) -> Function.Return.Attribute.UnsafeReference {
    let a = returnAttribute(name)
    addReturnAttribute(a, to: f)
    return a
  }

  /// Adds the attribute named `name` to `p`, and returns it.
  @discardableResult
  public mutating func addParameterAttribute(
    named name: Parameter.AttributeName, to p: Parameter.UnsafeReference
  ) -> Parameter.Attribute.UnsafeReference {
    let a = parameterAttribute(name)
    addParameterAttribute(a, to: p)
    return a
  }

  /// Removes `a` from `f` without destroying the attribute.
  public mutating func removeFunctionAttribute(
    _ a: Function.Attribute.UnsafeReference, from f: Function.UnsafeReference
  ) {
    let k = LLVMGetEnumAttributeKind(a.raw)
    let i = UInt32(bitPattern: Int32(LLVMAttributeFunctionIndex))
    LLVMRemoveEnumAttributeAtIndex(f.raw, i, k)
  }

  /// Removes `attribute` from `parameter`, without destroying the attribute.
  public mutating func removeParameterAttribute(
    _ attribute: Parameter.Attribute.UnsafeReference, from parameter: Parameter.UnsafeReference
  ) {
    let k = LLVMGetEnumAttributeKind(attribute.raw)
    let p = parameter.unsafe[]
    let i = UInt32(p.index + 1)
    LLVMRemoveEnumAttributeAtIndex(p.parent.llvm.raw, i, k)
  }

  /// Removes `attribute` from `r` without destroying the attribute.
  public mutating func removeReturnAttribute(
    _ attribute: Function.Return.Attribute.UnsafeReference, from r: Function.Return
  ) {
    let k = LLVMGetEnumAttributeKind(attribute.raw)
    LLVMRemoveEnumAttributeAtIndex(r.parent.llvm.raw, 0, k)
  }

  /// Appends a basic block named `name` to `f` and returns it.
  ///
  /// A unique name is generated if `n` is empty or if `f` already contains a block named `name`.
  @discardableResult
  public mutating func appendBlock(
    named name: String? = nil, to f: Function.UnsafeReference
  ) -> BasicBlock.UnsafeReference {
    .init(LLVMAppendBasicBlockInContext(context, f.raw, name ?? ""))
  }

  /// Returns an insertion pointing before `i`.
  public mutating func before<I: IRInstruction>(_ i: UnsafeReference<I>) -> InsertionPoint {
    let h = LLVMCreateBuilderInContext(context)!
    LLVMPositionBuilderBefore(h, i.raw)
    return InsertionPoint(sinking: h)
  }

  /// Returns the entry block of `f`, if any.
  public mutating func entryOf(
    _ f: Function.UnsafeReference
  ) -> BasicBlock.UnsafeReference? {
    LLVMGetFirstBasicBlock(f.raw).map { BasicBlock.UnsafeReference($0) }
  }

  /// Returns an insertion point at the start of `b`.
  public mutating func startOf(_ b: BasicBlock.UnsafeReference) -> InsertionPoint {
    if let h = LLVMGetFirstInstruction(b.raw) {
      before(AnyInstruction.UnsafeReference(h))
    } else {
      endOf(b)
    }
  }

  /// Returns an insertion point at the end of `b`.
  public mutating func endOf(_ b: BasicBlock.UnsafeReference) -> InsertionPoint {
    let h = LLVMCreateBuilderInContext(context)!
    LLVMPositionBuilderAtEnd(h, b.raw)
    return InsertionPoint(sinking: h)
  }

  /// Sets the name of `v` to `name`.
  public mutating func setName<V: IRValue>(_ name: String, for v: V.UnsafeReference) {
    LLVMSetValueName2(v.raw, name, name.utf8.count)
  }

  /// Sets the linkage of `global` to `l`.
  public mutating func setLinkage<G: Global>(_ l: Linkage, for global: G.UnsafeReference) {
    LLVMSetLinkage(global.raw, l.llvm)
  }

  /// Gets or creates the comdat with `key`, which is a unique instance stored in the module.
  ///
  /// By default, a comdat has selection kind `.any`.
  public mutating func demandComdat(key: String) -> Comdat.UnsafeReference {
    .init(LLVMGetOrInsertComdat(llvmModule.raw, key))
  }

  /// Makes `global` a member of `c`, removing it from its previous comdat, if any.
  ///
  /// - Requires:
  ///   - `global` and `c` belong to this module.
  ///   - The target of this module supports comdats.
  /// - Note: In well-formed IR, members of a comdat must be definitions.
  /// - See: https://llvm.org/docs/LangRef.html#comdats
  public mutating func setComdat<G: Global>(
    _ c: Comdat.UnsafeReference, for global: G.UnsafeReference
  ) {
    LLVMSetComdat(global.raw, c.llvm.raw)
  }

  /// Sets the selection kind of comdat `c`.
  ///
  /// - Requires: The target of this module supports `s`.
  /// - See: https://llvm.org/docs/LangRef.html#comdats
  public mutating func setComdatSelection(_ s: ComdatSelection, for c: Comdat.UnsafeReference) {
    LLVMSetComdatSelectionKind(c.llvm.raw, s.llvm)
  }

  /// Configures whether `g` is a global constant.
  public mutating func setGlobalConstant(_ newValue: Bool, for g: GlobalVariable.UnsafeReference) {
    LLVMSetGlobalConstant(g.raw, newValue ? 1 : 0)
  }

  /// Configures whether `g` is externally initialized.
  public mutating func setExternallyInitialized(
    _ newValue: Bool, for g: GlobalVariable.UnsafeReference
  ) {
    LLVMSetExternallyInitialized(g.raw, newValue ? 1 : 0)
  }

  /// Sets the initializer of `g` to `newValue`.
  ///
  /// - Requires: if `g` has type pointer-to-`T`, `newValue` must have type `T`.
  public mutating func setInitializer<V: IRValue>(
    _ newValue: V.UnsafeReference, for g: GlobalVariable.UnsafeReference
  ) {
    LLVMSetInitializer(g.raw, newValue.raw)
  }

  /// Sets the preferred alignment of `v` to `a`.
  ///
  /// - Requires: `a` is a power of two.
  public mutating func setAlignment(_ a: Int, for v: Alloca.UnsafeReference) {
    LLVMSetAlignment(v.raw, UInt32(a))
  }

  /// Sets the alignment of `v` to `a`.
  ///
  /// - Requires: `a` is a power of two.
  public mutating func setAlignment(_ a: Int, for v: Load.UnsafeReference) {
    LLVMSetAlignment(v.raw, UInt32(a))
  }

  /// Sets the alignment of `v` to `a`.
  ///
  /// - Requires: `a` is a power of two.
  public mutating func setAlignment(_ a: Int, for v: Store.UnsafeReference) {
    LLVMSetAlignment(v.raw, UInt32(a))
  }

  /// Sets the alignment of `v` to `a`.
  ///
  /// - Requires: `a` is a power of two.
  public mutating func setAlignment(_ a: Int, for v: GlobalVariable.UnsafeReference) {
    LLVMSetAlignment(v.raw, UInt32(a))
  }

  /// Sets the fast floating point flags for `i` to allow additional optimizations.
  ///
  /// Requires floating-point operations (fneg, fadd, fsub, fmul, fdiv, frem, fcmp, fptrunc, fpext),
  /// uitofp, sitofp, and phi, select, or call instructions that return floating-point types.
  /// - Note: calling this has no effect if `i` is a compile-time constant.
  /// - See: https://llvm.org/docs/LangRef.html#fast-math-flags
  public mutating func setFastMathFlags<I: IRInstruction>(
    _ flags: FastMathFlags, for i: I.UnsafeReference
  ) {
    if !i.unsafe[].isConstant {
      LLVMSetFastMathFlags(i.llvm.raw, flags.rawValue)
    }
  }

  /// The LLVM context of this module wrapped as a SwiftyLLVM reference.
  private var contextRef: ContextRef { .init(context) }

  /// The address space in which function pointers are represented in the current data layout.
  public var programAddressSpace: AddressSpace {
    .init(SwiftyLLVMGetProgramAddressSpace(LLVMGetModuleDataLayout(llvmModule.raw)))
  }

  // MARK: Arithmetics

  /// Inserts an integer addition instruction.
  ///
  /// - See https://llvm.org/docs/LangRef.html#add-instruction.
  public mutating func insertAdd<U: IRValue, V: IRValue>(
    overflow: OverflowBehavior = .ignore,
    _ l: U.UnsafeReference, _ r: V.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    switch overflow {
    case .ignore:
      .init(LLVMBuildAdd(p.llvm, l.raw, r.raw, "")!)
    case .nuw:
      .init(LLVMBuildNUWAdd(p.llvm, l.raw, r.raw, "")!)
    case .nsw:
      .init(LLVMBuildNSWAdd(p.llvm, l.raw, r.raw, "")!)
    }
  }

  /// Inserts a floating-point addition instruction.
  ///
  /// - See https://llvm.org/docs/LangRef.html#fadd-instruction.
  public mutating func insertFAdd<U: IRValue, V: IRValue>(
    _ l: U.UnsafeReference, _ r: V.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildFAdd(p.llvm, l.raw, r.raw, "")!)
  }

  /// Inserts an integer subtraction instruction.
  ///
  /// - See https://llvm.org/docs/LangRef.html#sub-instruction.
  public mutating func insertSub<U: IRValue, V: IRValue>(
    overflow: OverflowBehavior = .ignore,
    _ l: U.UnsafeReference, _ r: V.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    switch overflow {
    case .ignore:
      .init(LLVMBuildSub(p.llvm, l.raw, r.raw, "")!)
    case .nuw:
      .init(LLVMBuildNUWSub(p.llvm, l.raw, r.raw, "")!)
    case .nsw:
      .init(LLVMBuildNSWSub(p.llvm, l.raw, r.raw, "")!)
    }
  }

  /// Inserts a floating-point subtraction instruction.
  ///
  /// - See https://llvm.org/docs/LangRef.html#fsub-instruction.
  public mutating func insertFSub<U: IRValue, V: IRValue>(
    _ l: U.UnsafeReference, _ r: V.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildFSub(p.llvm, l.raw, r.raw, "")!)
  }

  /// Inserts an integer multiplication instruction.
  ///
  /// - See https://llvm.org/docs/LangRef.html#mul-instruction.
  public mutating func insertMul<U: IRValue, V: IRValue>(
    overflow: OverflowBehavior = .ignore,
    _ l: U.UnsafeReference, _ r: V.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    switch overflow {
    case .ignore:
      .init(LLVMBuildMul(p.llvm, l.raw, r.raw, "")!)
    case .nuw:
      .init(LLVMBuildNUWMul(p.llvm, l.raw, r.raw, "")!)
    case .nsw:
      .init(LLVMBuildNSWMul(p.llvm, l.raw, r.raw, "")!)
    }
  }

  /// Inserts a floating-point multiplication instruction.
  ///
  /// - See https://llvm.org/docs/LangRef.html#fmul-instruction.
  public mutating func insertFMul<U: IRValue, V: IRValue>(
    _ l: U.UnsafeReference, _ r: V.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildFMul(p.llvm, l.raw, r.raw, "")!)
  }

  /// Inserts an unsigned integer division instruction.
  ///
  /// - Requires: if `exact` is true, the dividend must be a perfect multiple of divisor
  ///   (remainder is 0).
  /// - See https://llvm.org/docs/LangRef.html#udiv-instruction.
  public mutating func insertUnsignedDiv<U: IRValue, V: IRValue>(
    exact: Bool = false,
    _ l: U.UnsafeReference, _ r: V.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    if exact {
      .init(LLVMBuildExactUDiv(p.llvm, l.raw, r.raw, "")!)
    } else {
      .init(LLVMBuildUDiv(p.llvm, l.raw, r.raw, "")!)
    }
  }

  /// Inserts a signed integer division instruction.
  ///
  /// - Requires: if `exact` is true, the dividend must be a perfect multiple of divisor
  ///   (remainder is 0).
  /// - See https://llvm.org/docs/LangRef.html#sdiv-instruction.
  public mutating func insertSignedDiv<U: IRValue, V: IRValue>(
    exact: Bool = false,
    _ l: U.UnsafeReference, _ r: V.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    if exact {
      .init(LLVMBuildExactSDiv(p.llvm, l.raw, r.raw, "")!)
    } else {
      .init(LLVMBuildSDiv(p.llvm, l.raw, r.raw, "")!)
    }
  }

  /// Inserts a floating-point division instruction.
  ///
  /// - See https://llvm.org/docs/LangRef.html#fdiv-instruction.
  public mutating func insertFDiv<U: IRValue, V: IRValue>(
    _ l: U.UnsafeReference, _ r: V.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildFDiv(p.llvm, l.raw, r.raw, "")!)
  }

  /// Inserts an unsigned integer remainder instruction.
  ///
  /// - See https://llvm.org/docs/LangRef.html#urem-instruction.
  public mutating func insertUnsignedRem<U: IRValue, V: IRValue>(
    _ l: U.UnsafeReference, _ r: V.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildURem(p.llvm, l.raw, r.raw, "")!)
  }

  /// Inserts a signed integer remainder instruction.
  ///
  /// - See https://llvm.org/docs/LangRef.html#srem-instruction.
  public mutating func insertSignedRem<U: IRValue, V: IRValue>(
    _ l: U.UnsafeReference, _ r: V.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildSRem(p.llvm, l.raw, r.raw, "")!)
  }

  /// Inserts a floating-point remainder instruction.
  ///
  /// - See https://llvm.org/docs/LangRef.html#frem-instruction.
  public mutating func insertFRem<U: IRValue, V: IRValue>(
    _ l: U.UnsafeReference, _ r: V.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildFRem(p.llvm, l.raw, r.raw, "")!)
  }

  /// Inserts a left-shift instruction.
  ///
  /// - See https://llvm.org/docs/LangRef.html#shl-instruction.
  public mutating func insertShl<U: IRValue, V: IRValue>(
    _ l: U.UnsafeReference, _ r: V.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildShl(p.llvm, l.raw, r.raw, "")!)
  }

  /// Inserts a logical right-shift instruction.
  ///
  /// - See https://llvm.org/docs/LangRef.html#lshr-instruction.
  public mutating func insertLShr<U: IRValue, V: IRValue>(
    _ l: U.UnsafeReference, _ r: V.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildLShr(p.llvm, l.raw, r.raw, "")!)
  }

  /// Inserts an arithmetic right-shift instruction.
  ///
  /// - See https://llvm.org/docs/LangRef.html#ashr-instruction.
  public mutating func insertAShr<U: IRValue, V: IRValue>(
    _ l: U.UnsafeReference, _ r: V.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildAShr(p.llvm, l.raw, r.raw, "")!)
  }

  /// Inserts a bitwise AND instruction.
  ///
  /// - See https://llvm.org/docs/LangRef.html#and-instruction.
  public mutating func insertBitwiseAnd<V: IRValue, W: IRValue>(
    _ l: UnsafeReference<V>, _ r: UnsafeReference<W>,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildAnd(p.llvm, l.raw, r.raw, "")!)
  }

  /// Inserts a bitwise OR instruction.
  ///
  /// - See https://llvm.org/docs/LangRef.html#or-instruction.
  public mutating func insertBitwiseOr<V: IRValue, W: IRValue>(
    _ l: UnsafeReference<V>, _ r: UnsafeReference<W>,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildOr(p.llvm, l.raw, r.raw, "")!)
  }

  /// Inserts a bitwise XOR instruction.
  ///
  /// - See https://llvm.org/docs/LangRef.html#xor-instruction.
  public mutating func insertBitwiseXor<V: IRValue, W: IRValue>(
    _ l: UnsafeReference<V>, _ r: UnsafeReference<W>,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildXor(p.llvm, l.raw, r.raw, "")!)
  }

  // MARK: Memory

  /// Inserts a stack allocation instruction at insertion point `p`.
  ///
  /// - See https://llvm.org/docs/LangRef.html#alloca-instruction.
  public mutating func insertAlloca<T: IRType>(
    _ type: T.UnsafeReference, at p: borrowing InsertionPoint
  ) -> Alloca.UnsafeReference {
    Alloca.insert(type, at: p, in: &self)
  }

  /// Inserts an `alloca` that allocates stack memory for a value of `type`, at the entry of `f`.
  ///
  /// - Requires: `f` has an entry block.
  /// - See https://llvm.org/docs/LangRef.html#alloca-instruction.
  public mutating func insertAlloca<T: IRType>(
    _ type: T.UnsafeReference, atEntryOf f: Function.UnsafeReference
  ) -> Alloca.UnsafeReference {
    insertAlloca(type, at: startOf(entryOf(f)!))
  }

  /// Inserts a stack allocation instruction at insertion point `p`.
  ///
  /// - See https://llvm.org/docs/LangRef.html#alloca-instruction.
  public mutating func insertAlloca<V: IRValue, T: IRType>(
    arrayOf count: V.UnsafeReference, _ type: T.UnsafeReference, at p: borrowing InsertionPoint
  ) -> Alloca.UnsafeReference {
    Alloca.insert(arrayOf: count, type, at: p, in: &self)
  }

  /// Inserts an instruction computing the address of successive indexing into `base`.
  ///
  /// - See https://llvm.org/docs/LangRef.html#getelementptr-instruction.
  /// - See https://llvm.org/docs/GetElementPtr.html.
  public mutating func insertGetElementPointer<V: IRValue, T: IRType>(
    of base: V.UnsafeReference,
    typed baseType: T.UnsafeReference,
    indices: [AnyValue.UnsafeReference],
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    var i = indices.map({ Optional.some($0.raw) })
    return .init(LLVMBuildGEP2(p.llvm, baseType.raw, base.raw, &i, UInt32(i.count), "")!)
  }

  /// Inserts an instruction computing the address of successive indexing into `base` with
  /// additional in-bounds requirements.
  ///
  /// - See https://llvm.org/docs/LangRef.html#getelementptr-instruction.
  /// - See https://llvm.org/docs/GetElementPtr.html.
  public mutating func insertGetElementPointerInBounds<V: IRValue, T: IRType>(
    of base: V.UnsafeReference,
    typed baseType: T.UnsafeReference,
    indices: [AnyValue.UnsafeReference],
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    var i = indices.map({ Optional.some($0.raw) })
    return .init(LLVMBuildInBoundsGEP2(p.llvm, baseType.raw, base.raw, &i, UInt32(i.count), "")!)
  }

  /// Inserts an instruction computing the address of successive indexing into `base` with
  /// additional in-bounds requirements.
  ///
  /// - See https://llvm.org/docs/LangRef.html#getelementptr-instruction.
  /// - See https://llvm.org/docs/GetElementPtr.html.
  public mutating func insertGetElementPointerInBounds<V: IRValue, T: IRType>(
    of base: V.UnsafeReference, typed baseType: T.UnsafeReference, indices: [Int],
    indexType: IntegerType.UnsafeReference, at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    var i = indices.map({ (x) in Optional.some(indexType.unsafe[].constant(x).raw) })
    return .init(LLVMBuildInBoundsGEP2(p.llvm, baseType.raw, base.raw, &i, UInt32(i.count), "")!)
  }

  /// Inserts a struct element address computation for field `index`.
  ///
  /// - See https://llvm.org/docs/LangRef.html#getelementptr-instruction.
  public mutating func insertGetStructElementPointer<V: IRValue>(
    of base: V.UnsafeReference,
    typed baseType: StructType.UnsafeReference,
    index: Int,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildStructGEP2(p.llvm, baseType.raw, base.raw, UInt32(index), "")!)
  }

  /// Inserts a typed load instruction from `source`.
  ///
  /// - See https://llvm.org/docs/LangRef.html#load-instruction.
  public mutating func insertLoad<T: IRType, V: IRValue>(
    _ type: T.UnsafeReference, from source: V.UnsafeReference, at p: borrowing InsertionPoint
  ) -> Load.UnsafeReference {
    Load.insert(type, from: source, at: p, in: &self)
  }

  /// Inserts a store instruction with alignment based on the `value`'s type.
  ///
  /// - See https://llvm.org/docs/LangRef.html#store-instruction.
  @discardableResult
  public mutating func insertStore<V1: IRValue, V2: IRValue>(
    _ value: V1.UnsafeReference, to location: V2.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> Store.UnsafeReference {
    let a = layout.preferredAlignment(of: value.unsafe[].type)
    return insertStore(value, to: location, alignedAt: a, at: p)
  }

  /// Inserts a store instruction with the given alignment.
  ///
  /// Overestimating the alignment results in undefined behavior. Underestimating the alignment may
  /// produce less efficient code. An alignment of 1 is always safe.
  ///
  /// - See https://llvm.org/docs/LangRef.html#store-instruction.
  @discardableResult
  public mutating func insertStore<V1: IRValue, V2: IRValue>(
    _ value: V1.UnsafeReference, to location: V2.UnsafeReference, alignedAt alignment: Int,
    at p: borrowing InsertionPoint
  ) -> Store.UnsafeReference {
    Store.insert(value, to: location, alignedAt: alignment, at: p, in: &self)
  }

  // MARK: Atomics

  /// Sets the memory ordering of atomic instruction `i`.
  public mutating func setOrdering<I: IRInstruction>(
    _ ordering: AtomicOrdering, for i: UnsafeReference<I>
  ) {
    LLVMSetOrdering(i.raw, ordering.llvm)
  }

  /// Sets the success ordering on compare-exchange instruction `i`.
  public mutating func setCmpXchgSuccessOrdering<I: IRInstruction>(
    _ ordering: AtomicOrdering, for i: UnsafeReference<I>
  ) {
    LLVMSetCmpXchgSuccessOrdering(i.raw, ordering.llvm)
  }

  /// Sets the failure ordering on compare-exchange instruction `i`.
  public mutating func setCmpXchgFailureOrdering<I: IRInstruction>(
    _ ordering: AtomicOrdering, for i: UnsafeReference<I>
  ) {
    LLVMSetCmpXchgFailureOrdering(i.raw, ordering.llvm)
  }

  /// Sets the atomic read-modify-write operation kind of instruction `i`.
  public mutating func setAtomicRMWBinOp<I: IRInstruction>(
    _ binOp: AtomicRMWBinOp, for i: UnsafeReference<I>
  ) {
    LLVMSetAtomicRMWBinOp(i.raw, binOp.llvm)
  }

  /// Marks atomic instruction `i` as single-thread scoped.
  ///
  /// Effectively, `i` will only need to synchronize with
  /// signal handlers/interrupts executing on the same thread.
  public mutating func setAtomicSingleThread<I: IRInstruction>(for i: UnsafeReference<I>) {
    LLVMSetAtomicSingleThread(i.raw, 1)
  }

  /// Inserts an atomic compare-exchange instruction.
  ///
  /// - See https://llvm.org/docs/LangRef.html#cmpxchg-instruction.
  public mutating func insertAtomicCmpXchg<V1: IRValue, V2: IRValue, V3: IRValue>(
    _ address: V1.UnsafeReference,
    old: V2.UnsafeReference,
    new: V3.UnsafeReference,
    successOrdering: AtomicOrdering,
    failureOrdering: AtomicOrdering,
    weak: Bool,
    singleThread: Bool,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    let handle = LLVMBuildAtomicCmpXchg(p.llvm, address.raw, old.raw, new.raw, successOrdering.llvm,
      failureOrdering.llvm, singleThread ? 1 : 0)!
    let i = AnyInstruction.UnsafeReference(handle)
    if weak {
      LLVMSetWeak(i.raw, 1)
    }
    return i
  }

  /// Inserts an atomic read-modify-write instruction.
  ///
  /// - See https://llvm.org/docs/LangRef.html#atomicrmw-instruction.
  public mutating func insertAtomicRMW<V1: IRValue, V2: IRValue>(
    _ address: V1.UnsafeReference,
    operation: AtomicRMWBinOp,
    value: V2.UnsafeReference,
    ordering: AtomicOrdering,
    singleThread: Bool,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(
      LLVMBuildAtomicRMW(
        p.llvm, operation.llvm, address.raw, value.raw, ordering.llvm,
        singleThread ? 1 : 0
      )!)
  }

  /// Inserts a fence instruction with the `ordering` and thread scope.
  ///
  /// - See https://llvm.org/docs/LangRef.html#fence-instruction.
  @discardableResult
  public mutating func insertFence(
    _ ordering: AtomicOrdering, singleThread: Bool, at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildFence(p.llvm, ordering.llvm, singleThread ? 1 : 0, "")!)
  }

  // MARK: Terminators

  /// Inserts an unconditional branch to `destination`.
  ///
  /// - See https://llvm.org/docs/LangRef.html#br-instruction.
  @discardableResult
  public mutating func insertBr(
    to destination: BasicBlock.UnsafeReference, at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildBr(p.llvm, destination.raw)!)
  }

  /// Inserts a conditional branch on `condition`.
  ///
  /// - See https://llvm.org/docs/LangRef.html#br-instruction.
  @discardableResult
  public mutating func insertCondBr<V: IRValue>(
    if condition: V.UnsafeReference,
    then t: BasicBlock.UnsafeReference,
    else e: BasicBlock.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(
      LLVMBuildCondBr(
        p.llvm, condition.raw, t.raw, e.raw)!)
  }

  /// A case in a `switch` terminator.
  public typealias SwitchCase = (AnyValue.UnsafeReference, BasicBlock.UnsafeReference)

  /// Inserts a `switch` terminator with `cases` and `defaultCase`.
  ///
  /// - See https://llvm.org/docs/LangRef.html#switch-instruction.
  @discardableResult
  public mutating func insertSwitch<V: IRValue, C: Collection<SwitchCase>>(
    on value: V.UnsafeReference, cases: C, default defaultCase: BasicBlock.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    let s = LLVMBuildSwitch(
      p.llvm, value.raw, defaultCase.raw, UInt32(cases.count))!
    for (caseValue, destination) in cases {
      LLVMAddCase(s, caseValue.raw, destination.raw)
    }
    return .init(s)
  }

  /// Inserts a `ret void` terminator.
  ///
  /// - See https://llvm.org/docs/LangRef.html#ret-instruction.
  @discardableResult
  public mutating func insertReturn(
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildRetVoid(p.llvm)!)
  }

  /// Inserts a `ret` terminator returning `value`.
  ///
  /// - See https://llvm.org/docs/LangRef.html#ret-instruction.
  @discardableResult
  public mutating func insertReturn<V: IRValue>(
    _ value: V.UnsafeReference, at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildRet(p.llvm, value.raw)!)
  }

  /// Inserts an `unreachable` terminator.
  ///
  /// - See https://llvm.org/docs/LangRef.html#unreachable-instruction.
  @discardableResult
  public mutating func insertUnreachable(
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildUnreachable(p.llvm)!)
  }

  // MARK: Aggregate operations

  /// Inserts an `extractvalue` instruction that extracts the value of a member field from an
  /// `aggregate` value.
  ///
  /// - See https://llvm.org/docs/LangRef.html#extractvalue-instruction.
  public mutating func insertExtractValue<V: IRValue>(
    from aggregate: V.UnsafeReference,
    at index: Int,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildExtractValue(p.llvm, aggregate.raw, UInt32(index), "")!)
  }

  /// Inserts an `insertvalue` instruction that inserts a value into a member field in an
  /// `aggregate` value.
  ///
  /// - See https://llvm.org/docs/LangRef.html#insertvalue-instruction.
  public mutating func insertInsertValue<V1: IRValue, V2: IRValue>(
    _ part: V1.UnsafeReference,
    at index: Int,
    into aggregate: V2.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildInsertValue(p.llvm, aggregate.raw, part.raw, UInt32(index), "")!)
  }

  // MARK: Conversions

  /// Inserts an integer truncation conversion.
  ///
  /// - See https://llvm.org/docs/LangRef.html#trunc-to-instruction.
  public mutating func insertTrunc<V: IRValue, T: IRType>(
    _ source: V.UnsafeReference, to target: T.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildTrunc(p.llvm, source.raw, target.raw, "")!)
  }

  /// Inserts a sign-extension integer conversion.
  ///
  /// - See https://llvm.org/docs/LangRef.html#sext-to-instruction.
  public mutating func insertSignExtend<V: IRValue, T: IRType>(
    _ source: V.UnsafeReference, to target: T.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildSExt(p.llvm, source.raw, target.raw, "")!)
  }

  /// Inserts a zero-extension integer conversion.
  ///
  /// - See https://llvm.org/docs/LangRef.html#zext-to-instruction.
  public mutating func insertZeroExtend<V: IRValue, T: IRType>(
    _ source: V.UnsafeReference, to target: T.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildZExt(p.llvm, source.raw, target.raw, "")!)
  }

  /// Inserts an integer-to-pointer conversion with `target` pointer type.
  ///
  /// - See https://llvm.org/docs/LangRef.html#inttoptr-to-instruction.
  public mutating func insertIntToPtr<V: IRValue, T: IRType>(
    _ source: V.UnsafeReference, to target: T.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildIntToPtr(p.llvm, source.raw, target.raw, "")!)
  }

  /// Inserts an integer-to-pointer conversion targeting the module's default pointer type.
  ///
  /// - See https://llvm.org/docs/LangRef.html#inttoptr-to-instruction.
  public mutating func insertIntToPtr<V: IRValue>(
    _ source: V.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    insertIntToPtr(source, to: ptr, at: p)
  }

  /// Inserts a pointer-to-integer conversion to `target` integer type.
  ///
  /// - See https://llvm.org/docs/LangRef.html#ptrtoint-to-instruction.
  public mutating func insertPtrToInt<V: IRValue, T: IRType>(
    _ source: V.UnsafeReference, to target: T.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildPtrToInt(p.llvm, source.raw, target.raw, "")!)
  }

  /// Inserts a floating-point truncation conversion.
  ///
  /// - See https://llvm.org/docs/LangRef.html#fptrunc-to-instruction.
  public mutating func insertFPTrunc<V: IRValue, T: IRType>(
    _ source: V.UnsafeReference, to target: T.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildFPTrunc(p.llvm, source.raw, target.raw, "")!)
  }

  /// Inserts a floating-point extension conversion.
  ///
  /// - See https://llvm.org/docs/LangRef.html#fpext-to-instruction.
  public mutating func insertFPExtend<V: IRValue, T: IRType>(
    _ source: V.UnsafeReference, to target: T.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildFPExt(p.llvm, source.raw, target.raw, "")!)
  }

  /// Inserts a floating-point to unsigned integer conversion.
  ///
  /// - See https://llvm.org/docs/LangRef.html#fptoui-to-instruction.
  public mutating func insertFPToUI<V: IRValue, T: IRType>(
    _ source: V.UnsafeReference, to target: T.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildFPToUI(p.llvm, source.raw, target.raw, "")!)
  }

  /// Inserts a floating-point to signed integer conversion.
  ///
  /// - See https://llvm.org/docs/LangRef.html#fptosi-to-instruction.
  public mutating func insertFPToSI<V: IRValue, T: IRType>(
    _ source: V.UnsafeReference, to target: T.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildFPToSI(p.llvm, source.raw, target.raw, "")!)
  }

  /// Inserts an unsigned integer to floating-point conversion.
  ///
  /// - See https://llvm.org/docs/LangRef.html#uitofp-to-instruction.
  public mutating func insertUIToFP<V: IRValue, T: IRType>(
    _ source: V.UnsafeReference, to target: T.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildUIToFP(p.llvm, source.raw, target.raw, "")!)
  }

  /// Inserts a signed integer to floating-point conversion.
  ///
  /// - See https://llvm.org/docs/LangRef.html#sitofp-to-instruction.
  public mutating func insertSIToFP<V: IRValue, T: IRType>(
    _ source: V.UnsafeReference, to target: T.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildSIToFP(p.llvm, source.raw, target.raw, "")!)
  }

  /// Inserts a bitcast.
  ///
  /// - See https://llvm.org/docs/LangRef.html#bitcast-to-instruction.
  public mutating func insertBitCast<V: IRValue, T: IRType>(
    _ source: V.UnsafeReference, to target: T.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    .init(LLVMBuildBitCast(p.llvm, source.raw, target.raw, "")!)
  }

  // MARK: Others

  /// Inserts a call to `callee`, passing `arguments`.
  ///
  /// - See https://llvm.org/docs/LangRef.html#call-instruction.
  public mutating func insertCall<C: Callable>(
    _ callee: C.UnsafeReference,
    on arguments: [AnyValue.UnsafeReference],
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    let t = callee.unsafe[].valueType
    return insertCall(callee.v, typed: t, on: arguments, at: p)
  }

  /// Inserts a call to `callee` with explicit `calleeType`, passing `arguments`.
  ///
  /// - Requires:
  ///   - argument count matches the function type, or is at least that number if `calleeType is
  ///     variadic.
  ///   - `callee` is of a callable type.
  ///
  /// - See https://llvm.org/docs/LangRef.html#call-instruction.
  public mutating func insertCall(
    _ callee: AnyValue.UnsafeReference,
    typed calleeType: AnyType.UnsafeReference,
    on arguments: [AnyValue.UnsafeReference],
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    var a = arguments.map({ $0.raw as Optional })

    let f = FunctionType.UnsafeReference(calleeType)!.unsafe[]
    precondition(f.isVarArg ?
      (arguments.count >= f.parameters.count) : (arguments.count == f.parameters.count),
      withExtendedLifetime(self) { (_) in
        Self.argumentMismatch(providedCount: arguments.count, for: callee, ofType: f)
      })

    return .init(LLVMBuildCall2(p.llvm, calleeType.raw, callee.raw, &a, UInt32(a.count), "")!)
  }

  /// Returns a diagnosis for an argument number mismatch between `providedCount` and `callee`.
  private static func argumentMismatch(
    providedCount: Int, for callee: AnyValue.UnsafeReference, ofType f: FunctionType
  ) -> String {

    let functionName = Function.UnsafeReference(callee)?.unsafe[].name ?? "<indirect>"

    return """
      Parameter count mismatch on function call: \(functionName) \
      expected: \(f.parameters.count), \
      found: \(providedCount)
      """
  }

  /// Inserts a call to `llvm.memcpy` copying `count` bytes from `source` to `target`, both
  /// assumed to be aligned at `alignment` bytes.
  ///
  /// - See https://llvm.org/docs/LangRef.html#llvm-memcpy-intrinsic.
  public mutating func insertMemcpy<T: IRValue, U: IRValue, V: IRValue>(
    to target: T.UnsafeReference, from source: U.UnsafeReference, count: V.UnsafeReference,
    alignedAt alignment: Int, at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    precondition(alignment > 0)
    return .init(
      LLVMBuildMemCpy(
        p.llvm, target.raw, UInt32(alignment), source.raw, UInt32(alignment), count.raw)!)
  }

  /// Inserts an integer comparison instruction.
  ///
  /// - Requires: `l` and `r` have the same type.
  /// - See https://llvm.org/docs/LangRef.html#icmp-instruction.
  public mutating func insertIntegerComparison<U: IRValue, V: IRValue>(
    _ predicate: IntegerPredicate,
    _ l: U.UnsafeReference, _ r: V.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    precondition(l.unsafe[].type == r.unsafe[].type)
    return .init(LLVMBuildICmp(p.llvm, predicate.llvm, l.raw, r.raw, "")!)
  }

  /// Inserts a floating-point comparison instruction.
  ///
  /// - Requires: `l` and `r` have the same type.
  /// - See https://llvm.org/docs/LangRef.html#fcmp-instruction.
  public mutating func insertFloatingPointComparison<U: IRValue, V: IRValue>(
    _ predicate: FloatingPointPredicate,
    _ l: U.UnsafeReference, _ r: V.UnsafeReference,
    at p: borrowing InsertionPoint
  ) -> AnyInstruction.UnsafeReference {
    precondition(l.unsafe[].type == r.unsafe[].type)
    return .init(LLVMBuildFCmp(p.llvm, predicate.llvm, l.raw, r.raw, "")!)
  }

  /// Inserts a phi instruction.
  ///
  /// - See https://llvm.org/docs/LangRef.html#phi-instruction.
  public mutating func insertPhi<T: IRType, S: Sequence>(
    _ t: T.UnsafeReference, merging incoming: S,
    at p: borrowing InsertionPoint
  ) -> Phi.UnsafeReference where
    S.Element == (AnyValue.UnsafeReference, BasicBlock.UnsafeReference)
  {
    let phi = LLVMBuildPhi(p.llvm, t.raw, "")

    var values: [LLVMValueRef?] = []
    var blocks: [LLVMBasicBlockRef?] = []
    for (v, b) in incoming {
      values.append(v.raw)
      blocks.append(b.raw)
    }
    LLVMAddIncoming(phi, &values, &blocks, UInt32(values.count))

    return .init(phi!)
  }

  // MARK: Type constructors

  /// Returns the integer type spanning `bitWidth` number of bits.
  ///
  /// - See https://llvm.org/docs/LangRef.html#integer-type.
  public mutating func integerType(_ bitWidth: Int) -> IntegerType.UnsafeReference {
    IntegerType.create(bitWidth, in: &self)
  }

  /// Creates an opaque pointer type in address space `s`.
  ///
  /// - See https://llvm.org/docs/LangRef.html#pointer-type.
  public mutating func pointerType(
    inAddressSpace s: AddressSpace = .default
  ) -> PointerType.UnsafeReference {
    PointerType.create(inAddressSpace: s, in: &self)
  }

  /// Creates a function type taking `inputs` and returning `output`.
  ///
  /// - Example: `functionType(from: [i64.t, i8.t], to: i8.t)` creates the
  ///   function type `(i64, i8) -> i8`.
  /// - See https://llvm.org/docs/LangRef.html#function-type.
  public mutating func functionType(
    from inputs: [AnyType.UnsafeReference], to output: AnyType.UnsafeReference? = nil
  ) -> FunctionType.UnsafeReference {
    FunctionType.create(from: inputs, to: output?.t, in: &self)
  }

  /// Creates an array type of `count` elements of `element`.
  ///
  /// - See https://llvm.org/docs/LangRef.html#array-type.
  public mutating func arrayType<T: IRType>(
    _ count: Int, _ element: T.UnsafeReference
  ) -> ArrayType.UnsafeReference {
    ArrayType.create(count, element, in: &self)
  }

  /// Creates or retrieves a struct type with `fields`, optionally `packed`.
  ///
  /// - See https://llvm.org/docs/LangRef.html#structure-type.
  public mutating func structType(
    _ fields: [AnyType.UnsafeReference], packed: Bool = false
  ) -> StructType.UnsafeReference {
    StructType.create(fields, packed: packed, in: &self)
  }

  /// Creates or retrieves a named struct type with `fields`, optionally `packed`.
  ///
  /// - Requires: If a type with `name` already exists in the context,
  ///   it must be an equivalent struct type as defined by the arguments.
  ///
  /// Repeated calls with same arguments return the same struct type.
  ///
  /// - See https://llvm.org/docs/LangRef.html#structure-type.
  public mutating func structType(
    named name: String, _ fields: [AnyType.UnsafeReference], packed: Bool = false
  ) -> StructType.UnsafeReference {
    if let s = type(named: name) {
      precondition(
        LLVMGetTypeKind(s.raw) == LLVMStructTypeKind,
        "type named \(name) already exists but is not a struct type")
      let existing = StructType.UnsafeReference(s.raw)
      precondition(
        existing.unsafe[].isPacked == packed,
        "struct type named \(name) already exists but has different packing")
      precondition(
        existing.unsafe[].fields.count == fields.count,
        "struct type named \(name) already exists but has different number of fields")
      for (f1, f2) in zip(existing.unsafe[].fields, fields) {
        precondition(
          f1 == f2,
          "Struct type named \(name) already exists but has different field types")
      }

      return existing
    } else {
      return createStructType(named: name, fields, packed: packed)
    }
  }

  /// Creates or retrieves an opaque struct.
  public mutating func opaqueStructType(named name: String) -> StructType.UnsafeReference {
    if let s = type(named: name) {
      precondition(
        LLVMGetTypeKind(s.raw) == LLVMStructTypeKind,
        "type named \(name) already exists but is not a struct type")

      let existing = StructType.UnsafeReference(s.raw)
      precondition(
        existing.unsafe[].isOpaque,
        "struct type named \(name) already exists but is not opaque")

      return existing
    } else {
      return StructType.createOpaque(named: name, in: &self)
    }
  }

  /// Creates a named struct type with `fields`, optionally `packed`.
  ///
  /// Repeated calls with same arguments return new struct types.
  /// Use `structType` to resolve to an existing struct if present.
  internal mutating func createStructType(
    named name: String, _ fields: [AnyType.UnsafeReference], packed: Bool = false
  ) -> StructType.UnsafeReference {
    StructType.create(named: name, fields, packed: packed, in: &self)
  }

  /// Creates an undefined value of type `type`.
  ///
  /// - See https://llvm.org/docs/LangRef.html#undefined-values.
  public mutating func undefinedValue<T: IRType>(
    of type: T.UnsafeReference
  ) -> Undefined.UnsafeReference {
    Undefined.create(of: type, in: &self)
  }

  /// Creates a poison value of type `type`.
  ///
  /// - See https://llvm.org/docs/LangRef.html#poison-values.
  public mutating func poisonValue<T: IRType>(
    of type: T.UnsafeReference
  ) -> Poison.UnsafeReference {
    Poison.create(of: type, in: &self)
  }

  /// Creates a constant struct of `type`, aggregating `elements`.
  ///
  /// - Requires: The type of `elements[i]` is the same as the `i`-th field type of `type`.
  public mutating func structConstant<S: Sequence>(
    of type: StructType.UnsafeReference, aggregating elements: S
  ) -> StructConstant.UnsafeReference where S.Element == AnyValue.UnsafeReference {
    StructConstant.create(of: type, aggregating: elements, in: &self)
  }

  /// Creates a constant struct aggregating `elements`, optionally `packed`.
  public mutating func structConstant<S: Sequence>(
    aggregating elements: S, packed: Bool = false
  ) -> StructConstant.UnsafeReference where S.Element == AnyValue.UnsafeReference {
    StructConstant.create(aggregating: elements, packed: packed, in: &self)
  }

  /// Creates a constant array of `type`, filled with the contents of `elements`.
  ///
  /// - Requires: The type of each value in `elements` is `type`.
  public mutating func arrayConstant<T: IRType, S: Sequence>(
    of type: T.UnsafeReference, containing elements: S
  ) -> ArrayConstant.UnsafeReference where S.Element == AnyValue.UnsafeReference {
    ArrayConstant.create(of: type, containing: elements, in: &self)
  }

  /// Creates a constant array of `i8`, filled with the contents of `bytes`.
  public mutating func arrayConstant<S: Sequence>(bytes: S) -> ArrayConstant.UnsafeReference
  where S.Element == UInt8 {
    ArrayConstant.create(bytes: bytes, in: &self)
  }

  /// Creates a string constant from `text`, optionally `nullTerminated` (default).
  public mutating func stringConstant(
    _ text: String, nullTerminated: Bool = true
  ) -> StringConstant.UnsafeReference {
    StringConstant.create(text, nullTerminated: nullTerminated, in: &self)
  }

  /// Creates a constant integer with the same bit pattern as the constant pointer `address`.
  ///
  /// The value of `address` is determined at compile-time. The result is an instance of `iptr`,
  /// which is an integer whose size is equal to that of a pointer in the default address space.
  public mutating func constantPointerToInteger<T: IRValue>(
    bitPattern address: T.UnsafeReference
  ) -> AnyValue.UnsafeReference {
    .init(LLVMConstPtrToInt(address.raw, iptr.raw))
  }

  /// Creates a constant pointer with the same bit pattern as the constant integer `address`.
  public mutating func constantIntegerToPointer<T: IRValue>(
    bitPattern address: T.UnsafeReference
  ) -> AnyValue.UnsafeReference {
    .init(LLVMConstIntToPtr(address.raw, ptr.raw))
  }

  /// Creates a constant integer equal to the sum of `lhs` and `rhs`.
  public mutating func constantAdd<T: IRValue, U: IRValue>(
    _ lhs: T.UnsafeReference, _ rhs: U.UnsafeReference
  ) -> AnyValue.UnsafeReference {
    .init(LLVMConstAdd(lhs.raw, rhs.raw))
  }

  /// Creates a constant integer equal to `rhs` subtracted from `lhs`.
  public mutating func constantSub<T: IRValue, U: IRValue>(
    _ lhs: T.UnsafeReference, _ rhs: U.UnsafeReference
  ) -> AnyValue.UnsafeReference {
    .init(LLVMConstSub(lhs.raw, rhs.raw))
  }

  /// Creates a constant instruction computing the address of successive indexing into `base`.
  public mutating func constantGetElementPointer<V: IRValue, T: IRType>(
    of base: V.UnsafeReference,
    typed baseType: T.UnsafeReference,
    indices: [AnyValue.UnsafeReference],
  ) -> AnyValue.UnsafeReference {
    var i = indices.map({ Optional.some($0.raw) })
    return .init(LLVMConstGEP2(baseType.raw, base.raw, &i, UInt32(i.count)))
  }

  /// The LLVM IR string representation of this module.
  public var description: String { llCode() }

}
