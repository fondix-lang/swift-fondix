import SwiftAbstract

public enum FondixType {
    @abstractClass
    public class FondixType {
        @abstractInit
        public init() {}
        public var text: String {
            "unknown"
        }

        public func shifted(by delta: Int, cutoff: Int = 0, context: Context) -> FondixType {
            self
        }

        public func substituted(
            index: Int, with replacement: FondixType, cutoff: Int = 0, context: Context,
        ) -> FondixType {
            self
        }
    }

    public indirect enum Level {
        case Zero
        case Succ(Level)
        case Max(Level, Level)
        case IMax(Level, Level)
        case Param(Symbol.GenericParamSymbol?)
        case Meta(Id.TypeVariableId)

        public var text: String {
            switch self {
            case .Zero:
                "0"
            case let .Succ(inner):
                "succ(\(inner.text))"
            case let .Max(lhs, rhs):
                "max(\(lhs.text), \(rhs.text))"
            case let .IMax(lhs, rhs):
                "imax(\(lhs.text), \(rhs.text))"
            case let .Param(symbol):
                symbol?.name ?? "_"
            case let .Meta(id):
                "?\(id.id)"
            }
        }

    }

    public final class VoidType: FondixType, @unchecked Sendable {
        public static let INSTANCE = VoidType()
        private override init() {}
        public override var text: String {
            "Void"
        }
    }

    public final class NeverType: FondixType, @unchecked Sendable {
        public static let INSTANCE = NeverType()
        private override init() {}
        public override var text: String {
            "Never"
        }
    }

    public final class ErrorType: FondixType, @unchecked Sendable {
        public static let INSTANCE = ErrorType()
        private override init() {}
        public override var text: String {
            "ErrorType"
        }
    }

    @abstractClass
    public class NominalType: FondixType {
        public let id: Id.ASTTypeId
        public let name: String
        public var symbol: Symbol.NominalTypeSymbol?
        @abstractInit
        public init(_ id: Id.ASTTypeId, _ name: String) {
            self.id = id
            self.name = name
        }

        public override var text: String {
            name
        }
    }

    public final class StructType: NominalType {
        public var conformances: [ProtocolType] = []
        init(id: Id.ASTTypeId, name: String) {
            super.init(id, name)
        }
    }

    public final class ClassType: NominalType {
        public var superclass: ClassType?
        public var conformances: [ProtocolType] = []
        init(id: Id.ASTTypeId, name: String) {
            super.init(id, name)
        }
    }

    public final class EnumType: NominalType {
        public var conformances: [ProtocolType] = []
        init(id: Id.ASTTypeId, name: String) {
            super.init(id, name)
        }
    }

    public final class ProtocolType: NominalType {
        public var conformances: [ProtocolType] = []
        init(id: Id.ASTTypeId, name: String) {
            super.init(id, name)
        }
    }

    public final class ActorType: NominalType {
        public var conformances: [ProtocolType] = []
        init(id: Id.ASTTypeId, name: String) {
            super.init(id, name)
        }
    }

    public final class PointerType: FondixType {
        public let pointee: FondixType
        public let isNonnull: Bool
        init(_ pointee: FondixType, isNonnull: Bool = false) {
            self.pointee = pointee
            self.isNonnull = isNonnull
        }

        public override var text: String {
            pointee.text + (isNonnull ? "*!" : "*")
        }

        public override func shifted(by delta: Int, cutoff: Int = 0, context: Context) -> FondixType {
            let pointee = pointee.shifted(by: delta, cutoff: cutoff, context: context)
            return context.pointerType(pointee, isNonnull: isNonnull)
        }

        public override func substituted(
            index: Int, with replacement: FondixType, cutoff: Int = 0, context: Context,
        ) -> FondixType {
            let pointee = pointee.substituted(
                index: index, with: replacement, cutoff: cutoff, context: context,
            )
            return context.pointerType(pointee, isNonnull: isNonnull)
        }
    }

    public final class TupleType: FondixType {
        public struct Element {
            public let label: String?
            public let type: FondixType
            public init(label: String?, type: FondixType) {
                self.label = label
                self.type = type
            }
        }

        public let elements: [Element]
        init(_ elements: [Element]) {
            self.elements = elements
        }

        public override var text: String {
            "(" + elements.map { element in
                if let label = element.label {
                    return "\(label): \(element.type.text)"
                }
                return element.type.text
            }.joined(separator: ", ") + ")"
        }

        public override func shifted(by delta: Int, cutoff: Int = 0, context: Context) -> FondixType {
            context.tupleType(elements.map {
                Element(
                    label: $0.label,
                    type: $0.type.shifted(by: delta, cutoff: cutoff, context: context),
                )
            })
        }

        public override func substituted(
            index: Int, with replacement: FondixType, cutoff: Int = 0, context: Context,
        ) -> FondixType {
            context.tupleType(elements.map {
                Element(
                    label: $0.label,
                    type: $0.type.substituted(
                        index: index, with: replacement, cutoff: cutoff, context: context,
                    ),
                )
            })
        }
    }

    public final class FunctionType: FondixType {
        public struct Parameter {
            public let label: String?
            public let type: FondixType
            public init(label: String?, type: FondixType) {
                self.label = label
                self.type = type
            }
        }

        public let selfType: FondixType?
        public let parameters: [Parameter]
        public let isVariadic: Bool
        public let isAsync: Bool
        public let isThrowing: Bool
        public let throwsTypes: [FondixType]
        public let returnType: FondixType
        init(
            selfType: FondixType? = nil, parameters: [Parameter], isVariadic: Bool = false, isAsync: Bool = false,
            isThrowing: Bool = false, throwsTypes: [FondixType] = [], returnType: FondixType = VoidType.INSTANCE,
        ) {
            self.selfType = selfType
            self.parameters = parameters
            self.isVariadic = isVariadic
            self.isAsync = isAsync
            self.isThrowing = isThrowing
            self.throwsTypes = throwsTypes
            self.returnType = returnType
        }

        public override var text: String {
            typeCallableText(
                parameters: parameters.map { (label: $0.label, type: $0.type.text) },
                selfType: selfType?.text, isFunction: true, isVariadic: isVariadic,
                isAsync: isAsync, isThrowing: isThrowing,
                throwsTypes: throwsTypes.map(\.text), returnType: returnType.text,
            )
        }

        public override func shifted(by delta: Int, cutoff: Int = 0, context: Context) -> FondixType {
            context.functionType(
                selfType: selfType?.shifted(by: delta, cutoff: cutoff, context: context),
                parameters: parameters.map {
                    Parameter(
                        label: $0.label,
                        type: $0.type.shifted(by: delta, cutoff: cutoff, context: context),
                    )
                },
                isVariadic: isVariadic,
                isAsync: isAsync,
                isThrowing: isThrowing,
                throwsTypes: throwsTypes.map { $0.shifted(by: delta, cutoff: cutoff, context: context) },
                returnType: returnType.shifted(by: delta, cutoff: cutoff, context: context),
            )
        }

        public override func substituted(
            index: Int, with replacement: FondixType, cutoff: Int = 0, context: Context,
        ) -> FondixType {
            context.functionType(
                selfType: selfType?.substituted(
                    index: index, with: replacement, cutoff: cutoff, context: context,
                ),
                parameters: parameters.map {
                    Parameter(
                        label: $0.label,
                        type: $0.type.substituted(
                            index: index, with: replacement, cutoff: cutoff, context: context,
                        ),
                    )
                },
                isVariadic: isVariadic,
                isAsync: isAsync,
                isThrowing: isThrowing,
                throwsTypes: throwsTypes.map {
                    $0.substituted(index: index, with: replacement, cutoff: cutoff, context: context)
                },
                returnType: returnType.substituted(
                    index: index, with: replacement, cutoff: cutoff, context: context,
                ),
            )
        }
    }

    public final class ClosureType: FondixType {
        public struct Parameter {
            public let label: String?
            public let type: FondixType
            public init(label: String?, type: FondixType) {
                self.label = label
                self.type = type
            }
        }

        public let selfType: FondixType?
        public let parameters: [Parameter]
        public let isVariadic: Bool
        public let isAsync: Bool
        public let isThrowing: Bool
        public let throwsTypes: [FondixType]
        public let returnType: FondixType
        init(
            selfType: FondixType? = nil, parameters: [Parameter], isVariadic: Bool = false, isAsync: Bool = false,
            isThrowing: Bool = false, throwsTypes: [FondixType] = [], returnType: FondixType = VoidType.INSTANCE,
        ) {
            self.selfType = selfType
            self.parameters = parameters
            self.isVariadic = isVariadic
            self.isAsync = isAsync
            self.isThrowing = isThrowing
            self.throwsTypes = throwsTypes
            self.returnType = returnType
        }

        public override var text: String {
            typeCallableText(
                parameters: parameters.map { (label: $0.label, type: $0.type.text) },
                selfType: selfType?.text, isFunction: false, isVariadic: isVariadic,
                isAsync: isAsync, isThrowing: isThrowing,
                throwsTypes: throwsTypes.map(\.text), returnType: returnType.text,
            )
        }

        public override func shifted(by delta: Int, cutoff: Int = 0, context: Context) -> FondixType {
            context.closureType(
                selfType: selfType?.shifted(by: delta, cutoff: cutoff, context: context),
                parameters: parameters.map {
                    Parameter(
                        label: $0.label,
                        type: $0.type.shifted(by: delta, cutoff: cutoff, context: context),
                    )
                },
                isVariadic: isVariadic,
                isAsync: isAsync,
                isThrowing: isThrowing,
                throwsTypes: throwsTypes.map { $0.shifted(by: delta, cutoff: cutoff, context: context) },
                returnType: returnType.shifted(by: delta, cutoff: cutoff, context: context),
            )
        }

        public override func substituted(
            index: Int, with replacement: FondixType, cutoff: Int = 0, context: Context,
        ) -> FondixType {
            context.closureType(
                selfType: selfType?.substituted(
                    index: index, with: replacement, cutoff: cutoff, context: context,
                ),
                parameters: parameters.map {
                    Parameter(
                        label: $0.label,
                        type: $0.type.substituted(
                            index: index, with: replacement, cutoff: cutoff, context: context,
                        ),
                    )
                },
                isVariadic: isVariadic,
                isAsync: isAsync,
                isThrowing: isThrowing,
                throwsTypes: throwsTypes.map {
                    $0.substituted(index: index, with: replacement, cutoff: cutoff, context: context)
                },
                returnType: returnType.substituted(
                    index: index, with: replacement, cutoff: cutoff, context: context,
                ),
            )
        }
    }

    public final class CompositionType: FondixType {
        public let members: [FondixType]
        init(_ members: [FondixType]) {
            self.members = members
        }

        public override var text: String {
            members.map(\.text).joined(separator: " & ")
        }

        public override func shifted(by delta: Int, cutoff: Int = 0, context: Context) -> FondixType {
            context.compositionType(members.map { $0.shifted(by: delta, cutoff: cutoff, context: context) })
        }

        public override func substituted(
            index: Int, with replacement: FondixType, cutoff: Int = 0, context: Context,
        ) -> FondixType {
            context.compositionType(members.map {
                $0.substituted(index: index, with: replacement, cutoff: cutoff, context: context)
            })
        }
    }

    public final class VariadicType: FondixType {
        public let base: FondixType
        init(_ base: FondixType) {
            self.base = base
        }

        public override var text: String {
            base.text + "..."
        }

        public override func shifted(by delta: Int, cutoff: Int = 0, context: Context) -> FondixType {
            context.variadicType(base.shifted(by: delta, cutoff: cutoff, context: context))
        }

        public override func substituted(
            index: Int, with replacement: FondixType, cutoff: Int = 0, context: Context,
        ) -> FondixType {
            context.variadicType(base.substituted(index: index, with: replacement, cutoff: cutoff, context: context))
        }
    }

    public final class ApplicationType: FondixType {
        public let base: FondixType
        public let arguments: [FondixType]
        init(base: FondixType, arguments: [FondixType]) {
            self.base = base
            self.arguments = arguments
        }

        public override var text: String {
            base.text + "<" + arguments.map(\.text).joined(separator: ", ") + ">"
        }

        public override func shifted(by delta: Int, cutoff: Int = 0, context: Context) -> FondixType {
            context.applicationType(
                base: base.shifted(by: delta, cutoff: cutoff, context: context),
                arguments: arguments.map { $0.shifted(by: delta, cutoff: cutoff, context: context) },
            )
        }

        public override func substituted(
            index: Int, with replacement: FondixType, cutoff: Int = 0, context: Context,
        ) -> FondixType {
            context.applicationType(
                base: base.substituted(index: index, with: replacement, cutoff: cutoff, context: context),
                arguments: arguments.map {
                    $0.substituted(index: index, with: replacement, cutoff: cutoff, context: context)
                },
            )
        }
    }

    public final class TypeVariableType: FondixType {
        public let id: Id.TypeVariableId
        public let name: String?
        public var binding: FondixType?
        init(_ id: Id.TypeVariableId, _ name: String? = nil) {
            self.id = id
            self.name = name
        }

        public override var text: String {
            name ?? "T\(id.id)"
        }
    }

    public final class GenericParamType: FondixType {
        public let name: String
        public let symbol: Symbol.GenericParamSymbol?
        init(_ name: String, _ symbol: Symbol.GenericParamSymbol? = nil) {
            self.name = name
            self.symbol = symbol
        }

        public override var text: String {
            name
        }
    }

    public final class BuiltinType: FondixType {
        public let name: String
        init(_ name: String) {
            self.name = name
        }

        public override var text: String {
            name
        }
    }

    public final class SortType: FondixType {
        public let level: Level
        init(_ level: Level) {
            self.level = level
        }

        public override var text: String {
            "Sort(\(level.text))"
        }
    }

    public final class PiType: FondixType {
        public let binderName: String?
        public let domain: FondixType
        public let codomain: FondixType
        init(binderName: String? = nil, domain: FondixType, codomain: FondixType) {
            self.binderName = binderName
            self.domain = domain
            self.codomain = codomain
        }

        public override var text: String {
            "(\(binderName ?? "_"): \(domain.text)) -> \(codomain.text)"
        }

        public override func shifted(by delta: Int, cutoff: Int = 0, context: Context) -> FondixType {
            context.piType(
                binderName: binderName,
                domain: domain.shifted(by: delta, cutoff: cutoff, context: context),
                codomain: codomain.shifted(by: delta, cutoff: cutoff + 1, context: context),
            )
        }

        public override func substituted(
            index: Int, with replacement: FondixType, cutoff: Int = 0, context: Context,
        ) -> FondixType {
            context.piType(
                binderName: binderName,
                domain: domain.substituted(index: index, with: replacement, cutoff: cutoff, context: context),
                codomain: codomain.substituted(
                    index: index, with: replacement, cutoff: cutoff + 1, context: context,
                ),
            )
        }
    }

    public final class SigmaType: FondixType {
        public let binderName: String?
        public let domain: FondixType
        public let codomain: FondixType
        init(binderName: String? = nil, domain: FondixType, codomain: FondixType) {
            self.binderName = binderName
            self.domain = domain
            self.codomain = codomain
        }

        public override var text: String {
            "(\(binderName ?? "_"): \(domain.text)) * \(codomain.text)"
        }

        public override func shifted(by delta: Int, cutoff: Int = 0, context: Context) -> FondixType {
            context.sigmaType(
                binderName: binderName,
                domain: domain.shifted(by: delta, cutoff: cutoff, context: context),
                codomain: codomain.shifted(by: delta, cutoff: cutoff + 1, context: context),
            )
        }

        public override func substituted(
            index: Int, with replacement: FondixType, cutoff: Int = 0, context: Context,
        ) -> FondixType {
            context.sigmaType(
                binderName: binderName,
                domain: domain.substituted(index: index, with: replacement, cutoff: cutoff, context: context),
                codomain: codomain.substituted(
                    index: index, with: replacement, cutoff: cutoff + 1, context: context,
                ),
            )
        }
    }

    public final class BoundVariableType: FondixType {
        public let index: Int
        init(_ index: Int) {
            self.index = index
        }

        public override var text: String {
            "_\(index)"
        }

        public override func shifted(by delta: Int, cutoff: Int = 0, context: Context) -> FondixType {
            index >= cutoff ? context.boundVariableType(index + delta) : self
        }

        public override func substituted(
            index: Int, with replacement: FondixType, cutoff: Int = 0, context: Context,
        ) -> FondixType {
            if self.index == index + cutoff {
                return replacement.shifted(by: cutoff, context: context)
            }
            if self.index > index + cutoff {
                return context.boundVariableType(self.index - 1)
            }
            return self
        }
    }

    public final class LambdaType: FondixType {
        public let binderName: String?
        public let body: FondixType
        init(binderName: String? = nil, body: FondixType) {
            self.binderName = binderName
            self.body = body
        }

        public override var text: String {
            "fun \(binderName ?? "_") => \(body.text)"
        }

        public override func shifted(by delta: Int, cutoff: Int = 0, context: Context) -> FondixType {
            context.lambdaType(
                binderName: binderName,
                body: body.shifted(by: delta, cutoff: cutoff + 1, context: context),
            )
        }

        public override func substituted(
            index: Int, with replacement: FondixType, cutoff: Int = 0, context: Context,
        ) -> FondixType {
            context.lambdaType(
                binderName: binderName,
                body: body.substituted(index: index, with: replacement, cutoff: cutoff + 1, context: context),
            )
        }
    }

    public final class LiteralType: FondixType {
        public enum Value: Hashable {
            case Int(Int64)
            case Bool(Bool)
            case Char(Character)
            case Float(Double)
            case String(String)

            public var text: String {
                switch self {
                case let .Int(value):
                    "\(value)"
                case let .Bool(value):
                    value ? "true" : "false"
                case let .Char(value):
                    "'\(value)'"
                case let .Float(value):
                    "\(value)"
                case let .String(value):
                    "\"\(value)\""
                }
            }
        }

        public let value: Value
        init(_ value: Value) {
            self.value = value
        }

        public override var text: String {
            value.text
        }
    }

    public final class ConstantType: FondixType {
        public let symbol: Id.SymbolId?
        init(_ symbol: Id.SymbolId?) {
            self.symbol = symbol
        }

        public override var text: String {
            symbol.map { "#\($0.id)" } ?? "#_"
        }
    }
}

func typeCallableText(
    parameters: [(label: String?, type: String)],
    selfType: String?, isFunction: Bool, isVariadic: Bool,
    isAsync: Bool, isThrowing: Bool, throwsTypes: [String],
    returnType: String,
) -> String {
    var text = (selfType.map { $0 + "." } ?? "") + (isFunction ? "func(" : "(")
    text += parameters.enumerated().map { index, parameter in
        var type = parameter.type
        if isVariadic, index == parameters.count - 1 {
            type += "..."
        }
        if let label = parameter.label {
            return "\(label): \(type)"
        }
        return type
    }.joined(separator: ", ")
    text += ")"
    if isAsync {
        text += " async"
    }
    if isThrowing {
        text += " throws"
        if !throwsTypes.isEmpty {
            text += "(" + throwsTypes.joined(separator: ", ") + ")"
        }
    }
    text += " -> " + returnType
    return text
}
