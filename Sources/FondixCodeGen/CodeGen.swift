import LLVMSwiftBinding
import SwiftBetterDiagnostic
import FondixCore

public final class CodeGen: FIR.Visitor {
    private static let ReferenceHeaderSize = 2
    private static let ReferenceCountIndex = 1
    private let context: FondixCore.Context
    private let llvmContext: LLVMSwiftBinding.Context
    private let targetTriple: String?
    private let builder: LLVMSwiftBinding.Builder
    private var module: LLVMSwiftBinding.Module?
    private var registry: FIR.Registry?
    private var dataLayout: LLVMSwiftBinding.DataLayout?
    private var currentFunction: LLVMSwiftBinding.Function?
    private var currentLLVMBlock: LLVMSwiftBinding.BasicBlock?
    private var typeMap: [Id.FIRTypeId: LLVMSwiftBinding.LLVMType] = [:]
    private var storageTypeMap: [Id.FIRTypeId: LLVMSwiftBinding.LLVMType] = [:]
    private var signatureTypeMap: [Id.FIRTypeId: LLVMSwiftBinding.FunctionType] = [:]
    private var functionMap: [Id.FIRFunctionId: LLVMSwiftBinding.Function] = [:]
    private var globalMap: [Id.FIRGlobalId: LLVMSwiftBinding.GlobalVariable] = [:]
    private var valueMap: [ObjectIdentifier: LLVMSwiftBinding.Value] = [:]
    private var blockMap: [ObjectIdentifier: LLVMSwiftBinding.BasicBlock] = [:]
    private var blockEndingMap: [ObjectIdentifier: LLVMSwiftBinding.BasicBlock] = [:]

    public init(
        context: FondixCore.Context, llvmContext: LLVMSwiftBinding.Context,
        target: String? = nil,
    ) {
        self.context = context
        self.llvmContext = llvmContext
        targetTriple = target
        builder = LLVMSwiftBinding.Builder(in: llvmContext)
    }

    public func generate(_ mod: FIR.Module) -> LLVMSwiftBinding.Module {
        let llvmModule: LLVMSwiftBinding.Module = .init(name: "module", in: llvmContext)
        let triple = targetTriple.map(LLVMSwiftBinding.TargetMachine.normalizedTriple)
            ?? LLVMSwiftBinding.TargetMachine.defaultTriple
        llvmModule.target = triple
        LLVMSwiftBinding.TargetMachine.initializeAllTargets()
        if let target = try? LLVMSwiftBinding.Target.fromTriple(triple) {
            let targetMachine = LLVMSwiftBinding.TargetMachine(target: target, triple: triple)
            llvmModule.setDataLayout(targetMachine.dataLayout.string)
        }
        module = llvmModule
        registry = mod.registry
        dataLayout = LLVMSwiftBinding.DataLayout(string: llvmModule.dataLayout.string)
        typeMap = [:]
        storageTypeMap = [:]
        signatureTypeMap = [:]
        valueMap = [:]
        globalMap = mod.globals.reduce(into: [:]) {
            $0[$1.id] = lowerGlobal($1)
        }
        functionMap = mod.functions.reduce(into: [:]) {
            $0[$1.id] = createFunctionDecl($1)
        }
        for firFunction in mod.functions where !firFunction.isExtern {
            emitFunctionBody(firFunction)
        }
        do {
            try llvmModule.verify()
        } catch {
            if case let .parseFailed(message) = error as? LLVMSwiftBinding.LLVMError {
                context.emitError(message, at: FIR.unknownSourceRange)
            } else {
                context.emitError("\(error)", at: FIR.unknownSourceRange)
            }
        }
        module = nil
        registry = nil
        dataLayout = nil
        currentFunction = nil
        currentLLVMBlock = nil
        return llvmModule
    }

    private func lowerGlobal(_ global: FIR.GlobalVariable) -> LLVMSwiftBinding.GlobalVariable {
        guard let module else {
            fatalError("unreachable")
        }
        let ty = lowerToLLVMStorageType(global.type)
        let llvmGlobal = module.addGlobal(global.name, type: ty)
        if !global.isExtern {
            llvmGlobal.initializer = llvmContext.constantNull(ty)
        }
        return llvmGlobal
    }

    private func createFunctionDecl(_ function: FIR.Function) -> LLVMSwiftBinding.Function {
        guard let module else {
            fatalError("unreachable")
        }
        let returnType = lowerToLLVMStorageType(function.returnType)
        let parameterTypes = function.parameters.map { lowerToLLVMStorageType($0.ty) }
        let functionType = llvmContext.functionType(
            returnType: returnType,
            parameterTypes: parameterTypes,
            isVariadic: function.isVariadic,
        )
        let f = module.addFunction(function.name, type: functionType)
        for (argument, firParameter) in zip(f.parameters, function.parameters) {
            argument.name = firParameter.name
        }
        return f
    }

    private func emitFunctionBody(_ function: FIR.Function) {
        let blocks = reachableBlocks(function)
        let llvmFunction = functionMap[function.id]!
        guard !blocks.isEmpty else {
            fatalError()
        }
        currentFunction = llvmFunction
        currentLLVMBlock = nil
        valueMap = [:]
        blockMap = [:]

        for (firParameter, llvmArgument) in zip(
            function.parameters, llvmFunction.parameters,
        ) {
            valueMap[ObjectIdentifier(firParameter)] = llvmArgument
        }
        for block in blocks {
            blockMap[ObjectIdentifier(block)] = llvmFunction.appendBasicBlock(block.name)
        }
        for block in blocks {
            guard let llvmBlock = blockMap[ObjectIdentifier(block)] else {
                continue
            }
            builder.positionAtEnd(of: llvmBlock)
            currentLLVMBlock = llvmBlock
            for instruction in block.instructions {
                visit(instruction)
            }
            blockEndingMap[ObjectIdentifier(block)] = currentLLVMBlock
        }

        currentFunction = nil
        currentLLVMBlock = nil
    }

    private func lowerToLLVMStorageType(_ ty: Id.FIRTypeId) -> LLVMSwiftBinding.LLVMType {
        if let existing = storageTypeMap[ty] {
            return existing
        }
        guard let registry, let type = registry.type(ty) else {
            let fallback: LLVMSwiftBinding.LLVMType = llvmContext.int8
            typeMap[ty] = fallback
            return fallback
        }
        let lowered = lowerToLLVMType(ty)
        switch type {
        case is FIRType.ClassType:
            let storageType = llvmContext.pointerType()
            storageTypeMap[ty] = storageType
            return storageType
        default:
            storageTypeMap[ty] = lowered
            return lowered
        }
    }

    private func lowerToLLVMType(_ ty: Id.FIRTypeId) -> LLVMSwiftBinding.LLVMType {
        if let existing = typeMap[ty] {
            return existing
        }
        guard let registry, let type = registry.type(ty) else {
            let fallback: LLVMSwiftBinding.LLVMType = llvmContext.int8
            typeMap[ty] = fallback
            return fallback
        }
        switch type {
        case is FIRType.VoidType:
            let lowered: LLVMSwiftBinding.LLVMType = llvmContext.void
            typeMap[ty] = lowered
            return lowered
        case let primitive as FIRType.PrimitiveType:
            let lowered: LLVMSwiftBinding.LLVMType = switch primitive.kind {
            case .Bool:
                llvmContext.int1
            case .Char:
                llvmContext.int32
            case .Signed, .Unsigned:
                llvmContext.intType(width: UInt32(primitive.bitWidth))
            case .Float:
                switch primitive.bitWidth {
                case 32:
                    llvmContext.float
                default:
                    llvmContext.double
                }
            }
            typeMap[ty] = lowered
            return lowered
        case is FIRType.PointerType, is FIRType.AddressType:
            let lowered: LLVMSwiftBinding.LLVMType = llvmContext.pointerType()
            typeMap[ty] = lowered
            return lowered
        case is FIRType.FunctionType, is FIRType.ClosureType:
            let lowered: LLVMSwiftBinding.LLVMType = llvmContext.pointerType()
            typeMap[ty] = lowered
            return lowered
        case let structType as FIRType.StructType:
            let named = llvmContext.namedStructType(name: structType.name)
            typeMap[ty] = named
            let elementTypes: [LLVMType] = if structType.fields.isEmpty {
                [llvmContext.int8]
            } else {
                structType.fields.map { lowerToLLVMStorageType($0.type) }
            }
            named.setElementTypes(elementTypes, isPacked: false)
            return named
        case let classType as FIRType.ClassType:
            let named = llvmContext.namedStructType(name: classType.name)
            typeMap[ty] = named
            let elementTypes = [llvmContext.pointerType(), llvmContext.int64] + classType.fields.map {
                lowerToLLVMStorageType($0.type)
            }
            named.setElementTypes(elementTypes, isPacked: false)
            return named
        /*
         case let enumType as FIRType.EnumType:
             let lowered = enumLLVMType(enumType)
             typeMap[key] = lowered
             return lowered
         */
        case let tupleType as FIRType.TupleType:
            let elementTypes = tupleType.elements.map { lowerToLLVMStorageType($0.type) }
            let lowered = llvmContext.structType(elementTypes: elementTypes, isPacked: false)
            typeMap[ty] = lowered
            return lowered
        default:
            let lowered: LLVMSwiftBinding.LLVMType = llvmContext.int8
            typeMap[ty] = lowered
            return lowered
        }
    }

    private func callSignatureLLVMType(_ ty: Id.FIRTypeId) -> LLVMSwiftBinding.FunctionType {
        if let existing = signatureTypeMap[ty] {
            return existing
        }
        guard let registry, let type = registry.type(ty) else {
            fatalError("call signature requested for an unregistered callee type")
        }
        let parameters: [Id.FIRTypeId]
        let returnType: Id.FIRTypeId
        let isVariadic: Bool
        switch type {
        case let functionType as FIRType.FunctionType:
            parameters = functionType.parameters
            returnType = functionType.returnType
            isVariadic = functionType.isVariadic
        case let closureType as FIRType.ClosureType:
            parameters = closureType.parameters
            returnType = closureType.returnType
            isVariadic = closureType.isVariadic
        default:
            fatalError("call signature requested for non-callable callee type")
        }
        let lowered = llvmContext.functionType(
            returnType: lowerToLLVMStorageType(returnType),
            parameterTypes: parameters.map { lowerToLLVMStorageType($0) },
            isVariadic: isVariadic,
        )
        signatureTypeMap[ty] = lowered
        return lowered
    }

    private func sizeOf(_ ty: LLVMType) -> LLVMSwiftBinding.ConstantInt {
        guard let dataLayout else {
            fatalError("unreachable")
        }
        return llvmContext.constantInt(
            dataLayout.abiSizeOfType(ty),
            type: llvmContext.int64,
        )
    }

    private func reachableBlocks(_ function: FIR.Function) -> [FIR.BasicBlock] {
        guard let entry = function.basicBlocks.first else {
            return []
        }
        var visited: Set<ObjectIdentifier> = []
        var queue: [FIR.BasicBlock] = [entry]
        var result: [FIR.BasicBlock] = []
        while let block = queue.first {
            queue.removeFirst()
            let id = ObjectIdentifier(block)
            if visited.contains(id) {
                continue
            }
            visited.insert(id)
            result.append(block)
            for instruction in block.instructions {
                switch instruction {
                case let branch as FIR.Branch:
                    queue.append(branch.target)
                case let conditional as FIR.ConditionalBranch:
                    queue.append(conditional.trueBranch)
                    queue.append(conditional.falseBranch)
                case let switchEnum as FIR.SwitchEnum:
                    for caseInfo in switchEnum.cases {
                        queue.append(caseInfo.block)
                    }
                    if let defaultBlock = switchEnum.defaultBlock {
                        queue.append(defaultBlock)
                    }
                default:
                    break
                }
            }
        }
        return result
    }

    @discardableResult
    public override func visitAllocStack(_ instruction: FIR.AllocStack, additional: Any? = nil) -> Any? {
        let built = builder.buildAlloca(
            lowerToLLVMStorageType(instruction.allocatedType),
            name: instruction.result.name,
        )
        valueMap[ObjectIdentifier(instruction.result)] = built
        return nil
    }

    @discardableResult
    public override func visitDeallocStack(_ instruction: FIR.DeallocStack, additional: Any? = nil) -> Any? {
        // Do nothing
        nil
    }

    @discardableResult
    public override func visitAllocHeap(_ instruction: FIR.AllocHeap, additional: Any? = nil) -> Any? {
        let ty = lowerToLLVMType(instruction.allocatedType)
        let built = builder.buildCall(
            mallocFunction,
            [sizeOf(ty)],
            name: instruction.result.name,
        )
        let rcPtr = builder.buildStructGEP(
            ty,
            built,
            index: UInt32(Self.ReferenceCountIndex),
        )
        builder.buildStore(llvmContext.constantInt(1, type: llvmContext.int64), to: rcPtr)
        valueMap[ObjectIdentifier(instruction.result)] = built
        return nil
    }

    @discardableResult
    public override func visitDeallocHeap(_ instruction: FIR.DeallocHeap, additional: Any? = nil) -> Any? {
        let ptr = llvmValue(instruction.value)!
        builder.buildCall(freeFunction, [ptr])
        return nil
    }

    @discardableResult
    public override func visitRetain(_ instruction: FIR.Retain, additional: Any? = nil) -> Any? {
        let ty = lowerToLLVMType(instruction.value.ty)
        let value = llvmValue(instruction.value)!
        let rcPtr = builder.buildGEP(
            ty,
            value,
            indices: [llvmContext.constantInt(UInt64(Self.ReferenceCountIndex), type: llvmContext.int64)],
        )
        let v = builder.buildLoad(llvmContext.int64, rcPtr)
        let newV = builder.buildAdd(v, llvmContext.constantInt(1, type: llvmContext.int64))
        builder.buildStore(newV, to: rcPtr)
        return nil
    }

    @discardableResult
    public override func visitRelease(_ instruction: FIR.Release, additional: Any? = nil) -> Any? {
        guard let currentFunction else {
            fatalError("unreachable")
        }
        let ty = lowerToLLVMType(instruction.value.ty)
        let value = llvmValue(instruction.value)!
        let rcPtr = builder.buildGEP(
            ty,
            value,
            indices: [llvmContext.constantInt(UInt64(Self.ReferenceCountIndex), type: llvmContext.int64)],
        )
        let v = builder.buildLoad(llvmContext.int64, rcPtr)
        let newV = builder.buildSub(v, llvmContext.constantInt(1, type: llvmContext.int64))
        builder.buildStore(newV, to: rcPtr)

        let releasingBlock = currentFunction.appendBasicBlock("")
        let nextBlock = currentFunction.appendBasicBlock("")
        let cond = builder.buildICmp(.ULE, newV, llvmContext.constantInt(0, type: llvmContext.int64))
        builder.buildCondBr(cond, then: releasingBlock, else: nextBlock)

        builder.positionAtEnd(of: releasingBlock)
        // TODO: call deinitializer
        builder.buildCall(freeFunction, [value])
        builder.buildBr(nextBlock)

        builder.positionAtEnd(of: nextBlock)
        currentLLVMBlock = nextBlock

        return nil
    }

    @discardableResult
    public override func visitLoad(_ instruction: FIR.Load, additional: Any? = nil) -> Any? {
        let ptr = llvmValue(instruction.ptr)!
        let built = builder.buildLoad(
            lowerToLLVMStorageType(instruction.result.ty),
            ptr,
            name: instruction.result.name,
        )
        valueMap[ObjectIdentifier(instruction.result)] = built
        return nil
    }

    @discardableResult
    public override func visitStore(_ instruction: FIR.Store, additional: Any? = nil) -> Any? {
        let value = llvmValue(instruction.value)!
        let ptr = llvmValue(instruction.ptr)!
        builder.buildStore(value, to: ptr)
        return nil
    }

    @discardableResult
    public override func visitReturn(_ instruction: FIR.Return, additional: Any? = nil) -> Any? {
        if let returned = instruction.value {
            builder.buildRet(llvmValue(returned)!)
        } else {
            builder.buildRetVoid()
        }
        return nil
    }

    @discardableResult
    public override func visitBranch(_ branch: FIR.Branch, additional: Any? = nil) -> Any? {
        builder.buildBr(blockMap[ObjectIdentifier(branch.target)]!)
        return nil
    }

    @discardableResult
    public override func visitConditionalBranch(
        _ conditionalBranch: FIR.ConditionalBranch,
        additional: Any? = nil,
    ) -> Any? {
        let cond = llvmValue(conditionalBranch.condition)!
        builder.buildCondBr(
            cond,
            then: blockMap[ObjectIdentifier(conditionalBranch.trueBranch)]!,
            else: blockMap[ObjectIdentifier(conditionalBranch.falseBranch)]!,
        )
        return nil
    }

    @discardableResult
    public override func visitPhi(_ phi: FIR.Phi, additional: Any? = nil) -> Any? {
        let built = builder.buildPhi(lowerToLLVMStorageType(phi.result.ty))
        valueMap[ObjectIdentifier(phi.result)] = built
        // TODO: fill incomings
        return nil
    }

    @discardableResult
    public override func visitBinaryArith(_ instruction: FIR.BinaryArith, additional: Any? = nil) -> Any? {
        let lhs = llvmValue(instruction.lhs)!
        let rhs = llvmValue(instruction.rhs)!
        let kind = (registry?.type(instruction.lhs.ty) as? FIRType.PrimitiveType)?.kind
        let built: LLVMSwiftBinding.Value = switch instruction.op {
        case .Add:
            kind == .Float ? builder.buildFAdd(lhs, rhs) : builder.buildAdd(lhs, rhs)
        case .Sub:
            kind == .Float ? builder.buildFSub(lhs, rhs) : builder.buildSub(lhs, rhs)
        case .Mul:
            kind == .Float ? builder.buildFMul(lhs, rhs) : builder.buildMul(lhs, rhs)
        case .SDiv:
            kind == .Float ? builder.buildFDiv(lhs, rhs) : builder.buildSDiv(lhs, rhs)
        case .UDiv:
            kind == .Float ? builder.buildFDiv(lhs, rhs) : builder.buildUDiv(lhs, rhs)
        case .SRem:
            kind == .Float ? builder.buildFRem(lhs, rhs) : builder.buildSRem(lhs, rhs)
        case .URem:
            kind == .Float ? builder.buildFRem(lhs, rhs) : builder.buildURem(lhs, rhs)
        case .FDiv:
            builder.buildFDiv(lhs, rhs)
        case .FRem:
            builder.buildFRem(lhs, rhs)
        case .And:
            builder.buildAnd(lhs, rhs)
        case .Or:
            builder.buildOr(lhs, rhs)
        case .Xor:
            builder.buildXor(lhs, rhs)
        case .Shl:
            builder.buildShl(lhs, rhs)
        case .Shr:
            kind == .Unsigned ? builder.buildLShr(lhs, rhs) : builder.buildAShr(lhs, rhs)
        case .Eq:
            compare(instruction, lhs: lhs, rhs: rhs, kind: kind, predicate: .EQ)
        case .Ne:
            compare(instruction, lhs: lhs, rhs: rhs, kind: kind, predicate: .NE)
        case .Lt:
            compare(instruction, lhs: lhs, rhs: rhs, kind: kind, predicate: nil)
        case .Le:
            compare(instruction, lhs: lhs, rhs: rhs, kind: kind, predicate: nil)
        case .Gt:
            compare(instruction, lhs: lhs, rhs: rhs, kind: kind, predicate: nil)
        case .Ge:
            compare(instruction, lhs: lhs, rhs: rhs, kind: kind, predicate: nil)
        case .Neg, .Not, .Bitnot:
            fatalError("unreachable")
        }
        built.name = instruction.result.name
        valueMap[ObjectIdentifier(instruction.result)] = built
        return nil
    }

    @discardableResult
    public override func visitUnaryArith(
        _ instruction: FIR.UnaryArith, additional: Any? = nil,
    ) -> Any? {
        guard let registry else {
            fatalError("unreachable")
        }
        let operand = llvmValue(instruction.operand)!
        let kind = (registry.type(instruction.operand.ty) as! FIRType.PrimitiveType).kind
        let built: LLVMSwiftBinding.Value = switch instruction.op {
        case .Neg:
            kind == .Float ? builder.buildFNeg(operand) : builder.buildNeg(operand)
        case .Not:
            builder.buildNot(operand)
        case .Bitnot:
            builder.buildNot(operand)
        default:
            fatalError("unreachable")
        }
        built.name = instruction.result.name
        valueMap[ObjectIdentifier(instruction.result)] = built
        return nil
    }

    @discardableResult
    public override func visitCall(_ instruction: FIR.Call, additional: Any? = nil) -> Any? {
        let callee = llvmValue(instruction.callee)!
        let functionType = callSignatureLLVMType(instruction.callee.ty)
        let arguments = instruction.arguments.compactMap { llvmValue($0) }
        let built = builder.buildCall(callee, type: functionType, arguments)
        if let result = instruction.result {
            built.name = result.name
            valueMap[ObjectIdentifier(result)] = built
        }
        return nil
    }

    @discardableResult
    public override func visitSizeOf(_ instruction: FIR.SizeOf, additional: Any? = nil) -> Any? {
        guard let dataLayout else {
            fatalError("unreachable")
        }
        let type = lowerToLLVMType(instruction.sizedType)
        valueMap[ObjectIdentifier(instruction.result)] = llvmContext.constantInt(
            dataLayout.abiSizeOfType(type),
            type: llvmContext.int64,
        )
        return nil
    }

    @discardableResult
    public override func visitStructElementAddr(_ instruction: FIR.StructElementAddr, additional: Any? = nil) -> Any? {
        let base = llvmValue(instruction.base)!
        let structType = lowerToLLVMType(pointeeType(instruction.base.ty))
        let address = builder.buildStructGEP(structType, base, index: UInt32(instruction.index))
        valueMap[ObjectIdentifier(instruction.result)] = address
        return nil
    }

    @discardableResult
    public override func visitClassElementAddr(_ instruction: FIR.ClassElementAddr, additional: Any? = nil) -> Any? {
        let base = llvmValue(instruction.base)!
        let obj = builder.buildLoad(llvmContext.pointerType(), base)
        let structType = lowerToLLVMType(pointeeType(instruction.base.ty))
        let address = builder.buildStructGEP(structType, obj, index: UInt32(instruction.index + 2))
        valueMap[ObjectIdentifier(instruction.result)] = address
        return nil
    }

    private func compare(
        _ instruction: FIR.BinaryArith, lhs: LLVMSwiftBinding.Value,
        rhs: LLVMSwiftBinding.Value, kind: FIRType.PrimitiveKind?,
        predicate: LLVMSwiftBinding.IntPredicate?,
    ) -> LLVMSwiftBinding.Value {
        switch kind {
        case .Float:
            return builder.buildFCmp(realPredicate(for: instruction.op), lhs, rhs)
        case .Signed, .Unsigned:
            let isUnsigned = kind == .Unsigned
            return builder.buildICmp(intPredicate(for: instruction.op, unsigned: isUnsigned), lhs, rhs)
        default:
            if let predicate {
                return builder.buildICmp(predicate, lhs, rhs)
            }
            return builder.buildICmp(intPredicate(for: instruction.op, unsigned: false), lhs, rhs)
        }
    }

    private func intPredicate(
        for op: FIR.ArithOp, unsigned: Bool,
    ) -> LLVMSwiftBinding.IntPredicate {
        switch op {
        case .Eq:
            .EQ
        case .Ne:
            .NE
        case .Lt:
            unsigned ? .ULT : .SLT
        case .Le:
            unsigned ? .ULE : .SLE
        case .Gt:
            unsigned ? .UGT : .SGT
        case .Ge:
            unsigned ? .UGE : .SGE
        default:
            .EQ
        }
    }

    private func realPredicate(for op: FIR.ArithOp) -> LLVMSwiftBinding.RealPredicate {
        switch op {
        case .Eq:
            .OEQ
        case .Ne:
            .ONE
        case .Lt:
            .OLT
        case .Le:
            .OLE
        case .Gt:
            .OGT
        case .Ge:
            .OGE
        default:
            .OEQ
        }
    }

    private func llvmValue(_ value: FIR.Value) -> LLVMSwiftBinding.Value? {
        let key = ObjectIdentifier(value)
        if let existing = valueMap[key] {
            return existing
        }
        switch value {
        case let literal as FIR.IntegerLiteral:
            let type = lowerToLLVMStorageType(literal.ty) as! LLVMSwiftBinding.IntegerType
            return llvmContext.constantInt(literal.value, type: type)
        case let literal as FIR.FloatLiteral:
            let type = lowerToLLVMStorageType(literal.ty) as! LLVMSwiftBinding.FloatType
            return llvmContext.constantFP(literal.value, type: type)
        case let literal as FIR.CharLiteral:
            let packed = String(literal.value).utf8.reduce(UInt32(0)) {
                ($0 << 8) | UInt32($1)
            }
            return llvmContext.constantInt(
                signed: Int64(packed),
                type: llvmContext.int32,
            )
        case let literal as FIR.BoolLiteral:
            return llvmContext.constantInt(literal.value ? 1 : 0, type: llvmContext.int1)
        case let literal as FIR.NullptrLiteral:
            let type = lowerToLLVMStorageType(literal.ty)
            return llvmContext.constantNull(type)
        /*
         case let literal as FIR.StringLiteral:
             unsupported("string literal", at: literal.sourceRange)
             return nil
         case let globalAddress as FIR.GlobalAddr:
             return globalValue(for: globalAddress.globalId, at: globalAddress.sourceRange)
             */
        case let functionReference as FIR.FunctionRef:
            return functionValue(for: functionReference.functionId)
        case is FIR.InstructionResult:
            fatalError("unreachable")
        default:
            fatalError("unsupported value of kind \(type(of: value))")
        }
    }

    private func functionValue(for functionId: Id.FIRFunctionId) -> LLVMSwiftBinding.Function? {
        if let existing = functionMap[functionId] {
            return existing
        }

        guard let registry else {
            fatalError("unreachable")
        }
        guard let function = registry.functions[functionId] else {
            fatalError()
        }
        let declared = createFunctionDecl(function)
        functionMap[functionId] = declared
        return declared
    }

    private func pointeeType(_ ty: Id.FIRTypeId) -> Id.FIRTypeId {
        guard let registry else {
            fatalError("unreachable")
        }
        switch registry.type(ty) {
        case let pointer as FIRType.PointerType:
            return pointer.pointee
        case let address as FIRType.AddressType:
            return address.pointee
        default:
            return ty
        }
    }

    @discardableResult
    public override func visitAddressToPointer(
        _ instruction: FIR.AddressToPointer, additional: Any? = nil,
    ) -> Any? {
        valueMap[ObjectIdentifier(instruction.result)] = llvmValue(instruction.address)
        return nil
    }

    @discardableResult
    public override func visitPointerToAddress(
        _ instruction: FIR.PointerToAddress, additional: Any? = nil,
    ) -> Any? {
        valueMap[ObjectIdentifier(instruction.result)] = llvmValue(instruction.pointer)
        return nil
    }

    private var mallocFunction: LLVMSwiftBinding.Function {
        guard let module else {
            fatalError("unreachable")
        }
        if let f = module.function(named: "malloc") {
            return f
        }
        let functionType = llvmContext.functionType(
            returnType: llvmContext.pointerType(),
            parameterTypes: [llvmContext.int64],
        )
        return module.addFunction("malloc", type: functionType)
    }

    private var freeFunction: LLVMSwiftBinding.Function {
        guard let module else {
            fatalError("unreachable")
        }
        if let f = module.function(named: "free") {
            return f
        }
        let functionType = llvmContext.functionType(
            returnType: llvmContext.void,
            parameterTypes: [llvmContext.pointerType()],
        )
        return module.addFunction("free", type: functionType)
    }
}
