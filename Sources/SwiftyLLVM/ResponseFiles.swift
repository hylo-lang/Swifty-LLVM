internal import llvmc
internal import llvmshims

extension Sequence where Element == String {

  /// Returns the elements of this sequence with each response file reference (`@file`) recursively
  /// replaced with its contents, tokenized according to the host platform's quoting rules.
  ///
  /// Relative file paths are resolved from the working directory. References to missing files
  /// remain unexpanded.
  ///
  /// - Throws: An `LLVMError` if expansion fails, for example due to recursive inclusion.
  public func expandingResponseFiles() throws(LLVMError) -> [String] {
    var result: [String] = []
    for argument in self {
      guard argument.hasPrefix("@") else {
        result.append(argument)
        continue
      }

      let error = withUnsafeMutablePointer(to: &result) { result in
        SwiftyLLVMExpandResponseFile(argument, result) {
          result, expandedArgumentsStart, expandedArgumentsCount in
          let expandedArguments = UnsafeBufferPointer(
            start: expandedArgumentsStart, count: expandedArgumentsCount
          ).lazy.map { String(cString: $0!) }
          result!.assumingMemoryBound(to: [String].self).pointee
            .append(contentsOf: expandedArguments)
        }
      }
      if let e = error {
        defer { LLVMDisposeMessage(e) }
        throw LLVMError(.init(cString: e))
      }
    }
    return result
  }

}
