import Testing
@testable import FondixCore

private struct Harness {
    let context: Context
    let registry: FIR.Registry
    let module: FIR.Module
    let builder: FIR.Builder

    init() {
        let context = Context()
        let registry = FIR.Registry()
        self.context = context
        self.registry = registry
        module = FIR.Module(registry: registry)
        builder = FIR.Builder(registry: registry)
    }

    var i32: Id.FIRTypeId {
        registry.integerType(isSigned: true, bitWidth: 32).id
    }

    var i64: Id.FIRTypeId {
        registry.integerType(isSigned: true, bitWidth: 64).id
    }

    var void: Id.FIRTypeId {
        registry.voidType().id
    }

    @discardableResult
    func addFunction(
        _ name: String, parameters: [FIR.Parameter], returnType: Id.FIRTypeId,
        parameterOwnership: [FIR.Ownership]? = nil, resultOwnership: FIR.Ownership = .Owned
    ) -> FIR.Function {
        module.addFunction(
            name: name, parameters: parameters, returnType: returnType, isVariadic: false,
            isExtern: false, callingConvention: nil, parameterOwnership: parameterOwnership,
            resultOwnership: resultOwnership
        )
    }

    @discardableResult
    func addEntry(_ function: FIR.Function) -> FIR.BasicBlock {
        let block = function.addBasicBlock(name: "entry")
        builder.insertPoint = block
        return block
    }

    func verify() -> [FIR.Verifier.Failure] {
        FIR.Verifier(context: context).verify(module)
    }
}

private final class Guaranteeing: FIR.Rewriter {
    private let registry: FIR.Registry

    init(registry: FIR.Registry) {
        self.registry = registry
    }

    override func rewriteFunctionSignature(_ function: FIR.Function) -> Id.FIRTypeId {
        registry.functionType(
            parameters: function.parameters.map(\.ty), returnType: function.returnType,
            isVariadic: function.isVariadic,
            parameterOwnership: function.parameters.map { _ in .Guaranteed },
            resultOwnership: .Guaranteed
        ).id
    }
}

private final class ArithmeticReplacement: FIR.Rewriter {
    private let target: FIR.BinaryArith
    private let signed: Bool
    private let bitWidth: Int
    private let registry: FIR.Registry
    private(set) var replacement: FIR.BinaryArith?

    init(target: FIR.BinaryArith, signed: Bool, bitWidth: Int, registry: FIR.Registry) {
        self.target = target
        self.signed = signed
        self.bitWidth = bitWidth
        self.registry = registry
    }

    override func replacement(for instruction: FIR.Instruction) -> FIR.Instruction? {
        guard let arith = instruction as? FIR.BinaryArith, arith === target else {
            return nil
        }
        let ty = registry.integerType(isSigned: signed, bitWidth: bitWidth).id
        let one = FIR.IntegerLiteral(value: 1, ty: ty, name: "one")
        let replacement = FIR.BinaryArith(
            op: arith.op, lhs: arith.lhs, rhs: one, ty: ty, name: arith.result.name
        )
        self.replacement = replacement
        return replacement
    }
}

private func describe(_ failures: [FIR.Verifier.Failure]) -> String {
    failures.map { "\($0.kind.label): \($0.message)" }.joined(separator: " | ")
}

private func functionType(of function: FIR.Function) -> FIRType.FunctionType? {
    function.module?.registry.types[function.ty] as? FIRType.FunctionType
}

private func references(_ value: FIR.Value, in module: FIR.Module) -> Bool {
    for function in module.functions {
        for block in function.basicBlocks {
            if block.parameters.contains(where: { $0 === value }) {
                return true
            }
            for instruction in block.instructions {
                if FIR.Operands.operands(of: instruction).contains(where: { $0 === value }) {
                    return true
                }
            }
        }
    }
    return false
}

private func makeIntegerFunction(_ harness: Harness) -> (FIR.Function, FIR.BinaryArith) {
    let parameters = [
        FIR.Parameter(ty: harness.i32, name: "a"),
        FIR.Parameter(ty: harness.i32, name: "b"),
    ]
    let function = harness.addFunction("add", parameters: parameters, returnType: harness.i32)
    harness.addEntry(function)
    let arith = harness.builder.buildBinaryArith(op: .Add, lhs: parameters[0], rhs: parameters[1])
    harness.builder.buildReturn(arith.result)
    return (function, arith)
}

@Test
func unchangedRewriteReturnsTheSameInstances() {
    let harness = Harness()
    let global = harness.module.addGlobal(
        name: "g", type: harness.i32, isExtern: false, hasInitializer: false
    )
    let (function, arith) = makeIntegerFunction(harness)
    let entry = function.basicBlocks[0]
    let identity = FIR.Rewriter()

    #expect(identity.rewrite(module: harness.module) === harness.module)
    #expect(identity.rewrite(function: function) === function)
    #expect(identity.rewrite(block: entry) === entry)
    #expect(identity.rewrite(instruction: arith) === arith)
    #expect(identity.rewrite(value: arith.result) === arith.result)
    #expect(identity.rewrite(global: global) === global)
    #expect(harness.module.functions[0] === function)
    #expect(harness.module.globals[0] === global)
    #expect(function.basicBlocks[0] === entry)
    #expect(entry.instructions[0] === arith)
    #expect(function.nextValueIndex == 1)
}

@Test
func unchangedRewritePreservesSharedObjects() {
    let harness = Harness()
    let (function, _) = makeIntegerFunction(harness)
    let registry = harness.registry
    let types = registry.types
    let functions = registry.functions
    let metadata = registry.addMetadata(name: "Box")
    let typesBefore = types.count

    FIR.Rewriter().rewrite(module: harness.module)

    #expect(registry.types.count == typesBefore)
    #expect(registry.functions.count == functions.count)
    #expect(registry.functions[function.id] === function)
    #expect(registry.metadatas[metadata.id] === metadata)
    for (id, ty) in types {
        #expect(registry.types[id] === ty)
    }
}

@Test
func replacedProducerIsRemappedAtEveryUseSite() {
    let harness = Harness()
    let (function, arith) = makeIntegerFunction(harness)
    let old = arith.result
    let rewriter = ArithmeticReplacement(
        target: arith, signed: true, bitWidth: 64, registry: harness.registry
    )
    rewriter.rewrite(module: harness.module)

    let new = rewriter.replacement?.result
    #expect(new != nil)
    #expect(new !== old)
    #expect(rewriter.value(for: old) === new)
    let rewritten = harness.module.functions[0]
    #expect(rewritten !== function)
    let entry = rewritten.basicBlocks[0]
    #expect(entry.instructions.count == 2)
    #expect(entry.instructions[0] as? FIR.BinaryArith === rewriter.replacement)
    #expect((entry.instructions[1] as? FIR.Return)?.value === new)
    #expect(!references(old, in: harness.module))
}

@Test
func branchAndSwitchArgumentsAreRemapped() {
    let harness = Harness()
    let parameters = [
        FIR.Parameter(ty: harness.i32, name: "a"),
        FIR.Parameter(ty: harness.i32, name: "b"),
    ]
    let function = harness.addFunction("branchy", parameters: parameters, returnType: harness.i32)
    let entry = harness.addEntry(function)
    let arith = harness.builder.buildBinaryArith(op: .Add, lhs: parameters[0], rhs: parameters[1])
    let condition = harness.builder.buildBinaryArith(op: .Lt, lhs: parameters[0], rhs: parameters[1])
    harness.builder.buildBranch(to: entry, arguments: [arith.result])
    let rewriter = ArithmeticReplacement(
        target: arith, signed: true, bitWidth: 64, registry: harness.registry
    )
    rewriter.rewrite(module: harness.module)

    let new = rewriter.replacement?.result
    #expect(new != nil)
    let branch = harness.module.functions[0].basicBlocks[0].instructions[2] as? FIR.Branch
    #expect(branch?.arguments.first === new)
    #expect(condition.result.ty != harness.i32)
    #expect(!references(arith.result, in: harness.module))
}

@Test
func conditionalBranchArgumentsAreRemapped() {
    let harness = Harness()
    let parameters = [
        FIR.Parameter(ty: harness.i32, name: "a"),
        FIR.Parameter(ty: harness.i32, name: "b"),
    ]
    let function = harness.addFunction("cond", parameters: parameters, returnType: harness.i32)
    let entry = harness.addEntry(function)
    let arith = harness.builder.buildBinaryArith(op: .Add, lhs: parameters[0], rhs: parameters[1])
    let condition = harness.builder.buildBinaryArith(op: .Lt, lhs: parameters[0], rhs: parameters[1])
    let taken = function.addBasicBlock(name: "taken", parameters: [(name: "merge", ty: harness.i32)])
    let alternative = function.addBasicBlock(
        name: "alternative", parameters: [(name: "merge", ty: harness.i32)]
    )
    harness.builder.insertPoint = taken
    harness.builder.buildReturn(taken.parameters[0])
    harness.builder.insertPoint = alternative
    harness.builder.buildReturn(alternative.parameters[0])
    harness.builder.insertPoint = entry
    harness.builder.buildConditionalBranch(
        condition: condition.result, trueBranch: taken, falseBranch: alternative,
        trueArguments: [arith.result], falseArguments: [parameters[0]]
    )
    let rewriter = ArithmeticReplacement(
        target: arith, signed: true, bitWidth: 64, registry: harness.registry
    )
    rewriter.rewrite(module: harness.module)

    let new = rewriter.replacement?.result
    #expect(new != nil)
    let branch = harness.module.functions[0].basicBlocks[0].instructions[2] as? FIR.ConditionalBranch
    #expect(branch?.trueArguments.first === new)
    #expect(branch?.falseArguments.first === parameters[0])
    #expect(!references(arith.result, in: harness.module))
}

@Test
func storeAndCallOperandsAreRemapped() {
    let harness = Harness()
    let parameters = [
        FIR.Parameter(ty: harness.i32, name: "a"),
        FIR.Parameter(ty: harness.i32, name: "b"),
    ]
    let function = harness.addFunction("consumers", parameters: parameters, returnType: harness.i32)
    harness.addEntry(function)
    let arith = harness.builder.buildBinaryArith(op: .Add, lhs: parameters[0], rhs: parameters[1])
    let cell = harness.builder.buildAllocStack(allocatedType: harness.i32)
    harness.builder.buildStore(value: arith.result, to: cell.result)
    let loaded = harness.builder.buildLoad(ptr: cell.result)
    let callee = FIR.FunctionRef(functionId: function.id, ty: function.ty, name: function.name)
    harness.builder.buildCall(callee: callee, arguments: [loaded.result])
    harness.builder.buildReturn(loaded.result)
    let rewriter = ArithmeticReplacement(
        target: arith, signed: true, bitWidth: 64, registry: harness.registry
    )
    rewriter.rewrite(module: harness.module)

    let new = rewriter.replacement?.result
    #expect(new != nil)
    let instructions = harness.module.functions[0].basicBlocks[0].instructions
    #expect(instructions.count == 6)
    #expect((instructions[2] as? FIR.Store)?.value === new)
    #expect((instructions[3] as? FIR.Load)?.ptr === cell.result)
    #expect((instructions[3] as? FIR.Load) === loaded)
    #expect((instructions[4] as? FIR.Call)?.arguments.first === loaded.result)
    #expect((instructions[5] as? FIR.Return)?.value === loaded.result)
    #expect(!references(arith.result, in: harness.module))
}

@Test
func switchCasesAndPhiIncomingsAreRemapped() {
    let harness = Harness()
    let kindType = harness.registry.enumType(name: "$t8_kind")
    kindType.cases = [("first", []), ("second", [])]
    let parameters = [
        FIR.Parameter(ty: harness.i32, name: "a"),
        FIR.Parameter(ty: harness.i32, name: "b"),
    ]
    let function = harness.addFunction("switchy", parameters: parameters, returnType: harness.i32)
    let entry = harness.addEntry(function)
    let arith = harness.builder.buildBinaryArith(op: .Add, lhs: parameters[0], rhs: parameters[1])
    let kind = harness.builder.buildEnumValue(caseIndex: 0, payload: nil, ty: kindType.id)
    let taken = function.addBasicBlock(name: "taken", parameters: [(name: "x", ty: harness.i32)])
    let alternative = function.addBasicBlock(name: "alternative", parameters: [])
    harness.builder.insertPoint = taken
    let phi = harness.builder.buildPhi(
        incomings: [FIR.Phi.Incoming(value: arith.result, block: entry)]
    )
    harness.builder.buildReturn(phi.result)
    harness.builder.insertPoint = alternative
    harness.builder.buildReturn(parameters[0])
    harness.builder.insertPoint = entry
    harness.builder.buildSwitchEnum(
        value: kind.result, cases: [FIR.SwitchEnum.Case(tag: 0, block: taken, arguments: [arith.result])],
        defaultBlock: alternative
    )
    let rewriter = ArithmeticReplacement(
        target: arith, signed: true, bitWidth: 64, registry: harness.registry
    )
    rewriter.rewrite(module: harness.module)

    let new = rewriter.replacement?.result
    #expect(new != nil)
    let rewrittenBlocks = harness.module.functions[0].basicBlocks
    let switchEnum = rewrittenBlocks[0].instructions[2] as? FIR.SwitchEnum
    #expect(switchEnum?.cases.first?.arguments.first === new)
    #expect(switchEnum?.defaultBlock === alternative)
    let rewrittenPhi = rewrittenBlocks[1].instructions[0] as? FIR.Phi
    #expect(rewrittenPhi?.incomings.first?.value === new)
    #expect(rewrittenPhi?.incomings.first?.block === entry)
    #expect(!references(arith.result, in: harness.module))
}

@Test
func tryCallOperandsAreRemapped() {
    let harness = Harness()
    let calleeParameters = [FIR.Parameter(ty: harness.i32, name: "value")]
    let callee = harness.addFunction("callee", parameters: calleeParameters, returnType: harness.i32)
    let parameters = [
        FIR.Parameter(ty: harness.i32, name: "a"),
        FIR.Parameter(ty: harness.i32, name: "b"),
    ]
    let caller = harness.addFunction("caller", parameters: parameters, returnType: harness.i32)
    harness.addEntry(caller)
    let arith = harness.builder.buildBinaryArith(op: .Add, lhs: parameters[0], rhs: parameters[1])
    let cell = harness.builder.buildAllocStack(allocatedType: harness.i32)
    let success = caller.addBasicBlock(name: "success", parameters: [])
    let failure = caller.addBasicBlock(name: "failure", parameters: [])
    let reference = FIR.FunctionRef(functionId: callee.id, ty: callee.ty, name: callee.name)
    let tryCall = harness.builder.buildTryCall(
        callee: reference, arguments: [arith.result], successBlock: success, errorBlock: failure,
        errorCell: cell.result
    )
    harness.builder.insertPoint = success
    harness.builder.buildReturn(tryCall.result)
    harness.builder.insertPoint = failure
    harness.builder.buildReturn(parameters[0])
    let rewriter = ArithmeticReplacement(
        target: arith, signed: true, bitWidth: 64, registry: harness.registry
    )
    rewriter.rewrite(module: harness.module)

    let new = rewriter.replacement?.result
    #expect(new != nil)
    let rewrittenCaller = harness.module.functions[1]
    #expect(rewrittenCaller !== caller)
    #expect(harness.module.functions[0] === callee)
    let rewritten = rewrittenCaller.basicBlocks[0].instructions[2] as? FIR.TryCall
    #expect(rewritten?.arguments.first === new)
    #expect(rewritten?.errorCell === cell.result)
    #expect(rewritten?.callee === reference)
    #expect(!references(arith.result, in: harness.module))
}

@Test
func blockArgumentsAreRebuiltAndRemapped() {
    let harness = Harness()
    let parameters = [FIR.Parameter(ty: harness.i32, name: "a")]
    let function = harness.addFunction("joins", parameters: parameters, returnType: harness.i32)
    let entry = harness.addEntry(function)
    let join = function.addBasicBlock(name: "join", parameters: [(name: "x", ty: harness.i32)])
    harness.builder.buildBranch(to: join, arguments: [parameters[0]])
    harness.builder.insertPoint = join
    harness.builder.buildReturn(join.parameters[0])
    let replacement = FIR.BlockArgument(ty: harness.i32, name: "x", index: 0)
    let rewriter = FIR.Rewriter()
    rewriter.map(value: join.parameters[0], to: replacement)
    rewriter.rewrite(module: harness.module)

    let rewrittenFunction = harness.module.functions[0]
    #expect(rewrittenFunction !== function)
    #expect(harness.registry.functions[rewrittenFunction.id] === rewrittenFunction)
    let rewrittenBlocks = rewrittenFunction.basicBlocks
    #expect(rewrittenBlocks[0] === entry)
    #expect(rewrittenBlocks[1] !== join)
    #expect(rewrittenBlocks[1].parameters.first === replacement)
    #expect(rewrittenBlocks[1].function === rewrittenFunction)
    #expect((rewrittenBlocks[1].instructions[0] as? FIR.Return)?.value === replacement)
    let branch = rewrittenBlocks[0].instructions[0] as? FIR.Branch
    #expect(branch?.target === rewrittenBlocks[1])
    #expect(branch?.arguments.first === parameters[0])
    let failures = FIR.Verifier(context: harness.context).verify(harness.module)
    #expect(failures.isEmpty, "expected no failures, got: \(describe(failures))")
}

@Test
func blockArgumentRewriteRebuildsTheFunctionWithoutInstructionChanges() {
    let harness = Harness()
    let parameters = [FIR.Parameter(ty: harness.i32, name: "a")]
    let function = harness.addFunction("params", parameters: parameters, returnType: harness.i32)
    let entry = harness.addEntry(function)
    let join = function.addBasicBlock(name: "join", parameters: [(name: "x", ty: harness.i32)])
    harness.builder.buildBranch(to: join, arguments: [parameters[0]])
    harness.builder.insertPoint = join
    harness.builder.buildReturn(parameters[0])
    let replacement = FIR.BlockArgument(ty: harness.i32, name: "x", index: 0)
    let rewriter = FIR.Rewriter()
    rewriter.map(value: join.parameters[0], to: replacement)
    rewriter.rewrite(module: harness.module)

    let rewritten = harness.module.functions[0]
    #expect(rewritten !== function)
    #expect(rewritten.ty == function.ty)
    #expect(harness.registry.functions[rewritten.id] === rewritten)
    let blocks = rewritten.basicBlocks
    #expect(blocks[0] === entry)
    #expect(blocks[1] !== join)
    #expect(blocks[1].parameters.first === replacement)
    #expect(blocks[1].function === rewritten)
    #expect((blocks[1].instructions[0] as? FIR.Return)?.value === parameters[0])
    #expect((blocks[0].instructions[0] as? FIR.Branch)?.target === blocks[1])
    let failures = FIR.Verifier(context: harness.context).verify(harness.module)
    #expect(failures.isEmpty, "expected no failures, got: \(describe(failures))")
}

@Test
func ownershipConventionsSurviveARewrite() {
    let harness = Harness()
    let parameters = [FIR.Parameter(ty: harness.i64, name: "self")]
    let function = harness.addFunction(
        "takes", parameters: parameters, returnType: harness.i32,
        parameterOwnership: [.Guaranteed], resultOwnership: .Guaranteed
    )
    harness.addEntry(function)
    let lhs = harness.builder.buildIntegerLiteral(value: 1, ty: harness.i32)
    let rhs = harness.builder.buildIntegerLiteral(value: 2, ty: harness.i32)
    let arith = harness.builder.buildBinaryArith(op: .Add, lhs: lhs, rhs: rhs)
    harness.builder.buildReturn(arith.result)
    let rewriter = ArithmeticReplacement(
        target: arith, signed: true, bitWidth: 32, registry: harness.registry
    )
    rewriter.rewrite(module: harness.module)

    let rewritten = harness.module.functions[0]
    #expect(rewritten !== function)
    let rewrittenFunctionType = functionType(of: rewritten)
    #expect(rewrittenFunctionType?.parameterOwnership == [.Guaranteed])
    #expect(rewrittenFunctionType?.resultOwnership == .Guaranteed)
    #expect(
        rewritten.ty == harness.registry.functionType(
            parameters: [harness.i64], returnType: harness.i32, isVariadic: false,
            parameterOwnership: [.Guaranteed], resultOwnership: .Guaranteed
        ).id
    )
}

@Test
func signatureRebuildCarriesOwnershipConventions() {
    let harness = Harness()
    let parameters = [
        FIR.Parameter(ty: harness.i64, name: "self"),
        FIR.Parameter(ty: harness.i32, name: "value"),
    ]
    let function = harness.addFunction("owned", parameters: parameters, returnType: harness.i32)
    harness.addEntry(function)
    harness.builder.buildReturn(parameters[1])
    let rewriter = Guaranteeing(registry: harness.registry)
    rewriter.rewrite(module: harness.module)

    let rewritten = harness.module.functions[0]
    #expect(rewritten !== function)
    #expect(rewritten.ty != function.ty)
    let rewrittenFunctionType = functionType(of: rewritten)
    #expect(rewrittenFunctionType?.parameterOwnership == [.Guaranteed, .Guaranteed])
    #expect(rewrittenFunctionType?.resultOwnership == .Guaranteed)
    #expect(
        rewritten.ty == harness.registry.functionType(
            parameters: [harness.i64, harness.i32], returnType: harness.i32, isVariadic: false,
            parameterOwnership: [.Guaranteed, .Guaranteed], resultOwnership: .Guaranteed
        ).id
    )
    let failures = FIR.Verifier(context: harness.context).verify(harness.module)
    #expect(failures.isEmpty, "expected no failures, got: \(describe(failures))")
}

@Test
func typeSubstitutionRewritesInstructionTypes() {
    let harness = Harness()
    let structA = harness.registry.structType(name: "$t8_a")
    let structB = harness.registry.structType(name: "$t8_b")
    let pointerA = harness.registry.pointerType(pointee: structA.id).id
    let parameters = [FIR.Parameter(ty: pointerA, name: "ptr")]
    let function = harness.addFunction("sized", parameters: parameters, returnType: harness.i64)
    harness.addEntry(function)
    let size = harness.builder.buildSizeOf(sizedType: structA.id)
    harness.builder.buildReturn(size.result)
    let rewriter = FIR.Rewriter()
    rewriter.map(type: structA.id, to: structB.id)
    rewriter.rewrite(module: harness.module)

    let rewritten = harness.module.functions[0]
    #expect(rewritten !== function)
    #expect(rewritten.ty == function.ty)
    let instructions = rewritten.basicBlocks[0].instructions
    #expect((instructions[0] as? FIR.SizeOf)?.sizedType == structB.id)
    #expect((instructions[1] as? FIR.Return)?.value === (instructions[0] as? FIR.SizeOf)?.result)
    let failures = FIR.Verifier(context: harness.context).verify(harness.module)
    #expect(failures.isEmpty, "expected no failures, got: \(describe(failures))")
}

@Test
func rewrittenModulesKeepTheirVerifierFailureCount() {
    let harness = Harness()
    let (_, arith) = makeIntegerFunction(harness)
    let original = FIR.Verifier(context: harness.context).verify(harness.module).count
    FIR.Rewriter().rewrite(module: harness.module)
    let identity = FIR.Verifier(context: harness.context).verify(harness.module).count
    #expect(identity == original)
    let rewriter = ArithmeticReplacement(
        target: arith, signed: true, bitWidth: 32, registry: harness.registry
    )
    rewriter.rewrite(module: harness.module)
    let modified = FIR.Verifier(context: harness.context).verify(harness.module)
    #expect(modified.count == original, "expected no new failures, got: \(describe(modified))")
}

@Test
func rewrittenModuleWithoutChangesStaysValid() {
    let harness = Harness()
    let (_, arith) = makeIntegerFunction(harness)
    let rewriter = ArithmeticReplacement(
        target: arith, signed: true, bitWidth: 32, registry: harness.registry
    )
    rewriter.rewrite(module: harness.module)
    let failures = FIR.Verifier(context: harness.context).verify(harness.module)
    #expect(failures.isEmpty, "expected no failures, got: \(describe(failures))")
}
