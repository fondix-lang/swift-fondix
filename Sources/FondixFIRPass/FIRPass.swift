import SwiftBetterDiagnostic
import FondixCore

public struct FIRPassFailure {
    public let functionName: String
    public let slotName: String
    public let fromBlockName: String
    public let toBlockName: String
    public let sourceRange: SourceRange

    public var message: String {
        "cannot discharge live slot '\(slotName)' of function '\(functionName)'"
            + " on the edge from '\(fromBlockName)' to '\(toBlockName)'"
    }

    public init(
        functionName: String, slotName: String, fromBlockName: String, toBlockName: String,
        sourceRange: SourceRange
    ) {
        self.functionName = functionName
        self.slotName = slotName
        self.fromBlockName = fromBlockName
        self.toBlockName = toBlockName
        self.sourceRange = sourceRange
    }
}

public struct FIRPassResult {
    public let module: FIR.Module
    public let failures: [FIRPassFailure]

    public init(module: FIR.Module, failures: [FIRPassFailure]) {
        self.module = module
        self.failures = failures
    }
}

public final class FIRPass {
    public init() {}

    @discardableResult
    public func run(on module: FIR.Module) -> FIRPassResult {
        let splitter = EdgeDischargeSplitter(registry: module.registry)
        let discharges = splitter.split(module: module)
        let lowered = LifetimeRewriter(
            registry: module.registry, presplitDischarges: discharges
        ).rewrite(module: module)
        return FIRPassResult(module: lowered, failures: splitter.failures)
    }
}
