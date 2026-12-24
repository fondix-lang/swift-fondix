import SwiftAbstract
import SwiftBetterDiagnostic

public enum FIR {
    public static let noOpDeinitializerName = "$t_noop_deinit"

    public static var unknownSourceRange: SourceRange {
        SourceRange(
            location: SourceLocation(
                buffer: StringSourceBuffer(filePath: "<unknown>", content: ""),
                offset: 0, line: 0, column: 0
            )
        )
    }

    public final class Module {
        public let registry: Registry
        public var globals: [GlobalVariable] = []
        public var functions: [Function] = []
        public init(registry: Registry) {
            self.registry = registry
        }

        public func addFunction(
            name: String,
            parameters: [Parameter],
            returnType: Id.FIRTypeId,
            isVariadic: Bool,
            isExtern: Bool,
            callingConvention: String?,
            parameterOwnership: [Ownership]? = nil,
            resultOwnership: Ownership = .Owned
        ) -> Function {
            let ty = registry.functionType(
                parameters: parameters.map(\.ty),
                returnType: returnType,
                isVariadic: isVariadic,
                parameterOwnership: parameterOwnership,
                resultOwnership: resultOwnership
            )
            let f = Function(
                module: self,
                id: registry.nextFunctionId,
                name: name,
                ty: ty.id,
                parameters: parameters,
                returnType: returnType,
                isVariadic: isVariadic,
                isExtern: isExtern,
                callingConvention: callingConvention
            )
            registry.functions[f.id] = f
            functions.append(f)
            return f
        }

        public func addGlobal(
            name: String, type: Id.FIRTypeId, isExtern: Bool, hasInitializer: Bool
        ) -> GlobalVariable {
            let initializer: Function? = if hasInitializer {
                addFunction(
                    name: "$t_global_init_\(name.count)\(name)",
                    parameters: [],
                    returnType: registry.voidType().id,
                    isVariadic: false,
                    isExtern: false,
                    callingConvention: nil
                )
            } else {
                nil
            }
            let g = GlobalVariable(
                id: registry.nextGlobalId,
                name: name,
                type: type,
                isExtern: isExtern,
                initializer: initializer.map(\.id)
            )
            registry.globals[g.id] = g
            globals.append(g)
            return g
        }
    }

    public final class GlobalVariable {
        public let id: Id.FIRGlobalId
        public let name: String
        public let type: Id.FIRTypeId
        public let isExtern: Bool
        public var initializer: Id.FIRFunctionId?
        public var sourceRange: SourceRange = FIR.unknownSourceRange
        public init(
            id: Id.FIRGlobalId,
            name: String,
            type: Id.FIRTypeId,
            isExtern: Bool,
            initializer: Id.FIRFunctionId?
        ) {
            self.id = id
            self.name = name
            self.type = type
            self.isExtern = isExtern
            self.initializer = initializer
        }
    }

    @abstractClass
    open class Value {
        public let ty: Id.FIRTypeId
        public let name: String
        public var sourceRange: SourceRange = FIR.unknownSourceRange
        @abstractInit
        public init(ty: Id.FIRTypeId, name: String) {
            self.ty = ty
            self.name = name
        }

        @abstract
        public func accept(_ visitor: Visitor, additional: Any? = nil) -> Any?
    }

    public final class InstructionResult: Value {
        public override init(ty: Id.FIRTypeId, name: String) {
            super.init(ty: ty, name: name)
        }

        public override func accept(_ visitor: Visitor, additional: Any? = nil) -> Any? {
            nil
        }
    }

    public final class Function {
        public weak var module: Module?
        public let id: Id.FIRFunctionId
        public let name: String
        public let ty: Id.FIRTypeId
        public let parameters: [Parameter]
        public let returnType: Id.FIRTypeId
        public let isVariadic: Bool
        public let isExtern: Bool
        public let callingConvention: String?
        public var basicBlocks: [BasicBlock] = []
        public var sourceRange: SourceRange = FIR.unknownSourceRange
        public var nextValueIndex: Int = 0
        public init(
            module: Module,
            id: Id.FIRFunctionId,
            name: String,
            ty: Id.FIRTypeId,
            parameters: [Parameter],
            returnType: Id.FIRTypeId,
            isVariadic: Bool,
            isExtern: Bool,
            callingConvention: String?
        ) {
            self.module = module
            self.id = id
            self.name = name
            self.ty = ty
            self.parameters = parameters
            self.returnType = returnType
            self.isVariadic = isVariadic
            self.isExtern = isExtern
            self.callingConvention = callingConvention
        }

        public func addBasicBlock(
            name: String? = nil,
            parameters: [(name: String, ty: Id.FIRTypeId)] = []
        ) -> BasicBlock {
            let blockName = name ?? String(basicBlocks.count)
            let blockArguments = parameters.enumerated().map { index, parameter in
                BlockArgument(
                    ty: parameter.ty,
                    name: parameter.name.isEmpty ? String(index) : parameter.name
                )
            }
            let bb = BasicBlock(function: self, name: blockName, parameters: blockArguments)
            basicBlocks.append(bb)
            return bb
        }
    }

    public final class Parameter: Value {
        public override init(ty: Id.FIRTypeId, name: String) {
            super.init(ty: ty, name: name)
        }

        public override func accept(_ visitor: Visitor, additional: Any? = nil) -> Any? {
            visitor.visitParameter(self, additional: additional)
        }
    }

    public final class BlockArgument: Value {
        public let index: Int
        public init(ty: Id.FIRTypeId, name: String, index: Int = 0) {
            self.index = index
            super.init(ty: ty, name: name)
        }

        public override func accept(_ visitor: Visitor, additional: Any? = nil) -> Any? {
            visitor.visitBlockArgument(self, additional: additional)
        }
    }

    public final class BasicBlock {
        public weak var function: Function?
        public let name: String
        public let parameters: [BlockArgument]
        public var instructions: [Instruction] = []
        public var sourceRange: SourceRange = FIR.unknownSourceRange
        public init(function: Function, name: String, parameters: [BlockArgument] = []) {
            self.function = function
            self.name = name
            self.parameters = parameters
        }

        public var isTerminated: Bool {
            guard let last = instructions.last else {
                return false
            }
            return last is Return || last is Branch || last is ConditionalBranch
                || last is SwitchEnum || last is Unreachable || last is Trap
        }
    }

    @abstractClass
    public class Instruction {
        public var sourceRange: SourceRange = FIR.unknownSourceRange
        @abstractInit
        public init() {}

        @abstract
        public func accept(_ visitor: Visitor, additional: Any? = nil) -> Any?
    }
}
