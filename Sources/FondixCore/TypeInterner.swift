import Foundation

enum NominalKind: Hashable {
    case StructType
    case ClassType
    case EnumType
    case ProtocolType
    case ActorType
}

indirect enum LevelKey: Hashable {
    case Zero
    case Succ(LevelKey)
    case Max(LevelKey, LevelKey)
    case IMax(LevelKey, LevelKey)
    case Param(Id.SymbolId?, String?)
    case Meta(Id.TypeVariableId)
}

struct CallableShape: Hashable {
    let selfType: ObjectIdentifier?
    let labels: [String?]
    let parameterTypes: [ObjectIdentifier]
    let isVariadic: Bool
    let isAsync: Bool
    let isThrowing: Bool
    let throwsTypes: [ObjectIdentifier]
    let returnType: ObjectIdentifier
}

enum TypeKey: Hashable {
    case Nominal(NominalKind, Id.ASTTypeId, String)
    case Pointer(ObjectIdentifier, Bool)
    case Tuple([String?], [ObjectIdentifier])
    case Function(CallableShape)
    case Closure(CallableShape)
    case Composition([ObjectIdentifier])
    case Variadic(ObjectIdentifier)
    case Application(ObjectIdentifier, [ObjectIdentifier])
    case TypeVariable(Id.TypeVariableId, String?)
    case GenericParam(String, Id.SymbolId?)
    case Builtin(String)
    case Sort(LevelKey)
    case Pi(ObjectIdentifier, ObjectIdentifier)
    case Sigma(ObjectIdentifier, ObjectIdentifier)
    case BoundVariable(Int)
    case Lambda(ObjectIdentifier)
    case Literal(FondixType.LiteralType.Value)
    case Constant(Id.SymbolId?)
}

extension FondixType.Level {
    var internKey: LevelKey {
        switch self {
        case .Zero:
            .Zero
        case let .Succ(inner):
            .Succ(inner.internKey)
        case let .Max(lhs, rhs):
            .Max(lhs.internKey, rhs.internKey)
        case let .IMax(lhs, rhs):
            .IMax(lhs.internKey, rhs.internKey)
        case let .Param(symbol):
            .Param(symbol?.id, symbol?.name)
        case let .Meta(id):
            .Meta(id)
        }
    }
}

public extension Context {
    func structType(id: Id.ASTTypeId, name: String) -> FondixType.StructType {
        intern(.Nominal(.StructType, id, name)) {
            FondixType.StructType(id: id, name: name)
        }
    }

    func classType(id: Id.ASTTypeId, name: String) -> FondixType.ClassType {
        intern(.Nominal(.ClassType, id, name)) {
            FondixType.ClassType(id: id, name: name)
        }
    }

    func enumType(id: Id.ASTTypeId, name: String) -> FondixType.EnumType {
        intern(.Nominal(.EnumType, id, name)) {
            FondixType.EnumType(id: id, name: name)
        }
    }

    func protocolType(id: Id.ASTTypeId, name: String) -> FondixType.ProtocolType {
        intern(.Nominal(.ProtocolType, id, name)) {
            FondixType.ProtocolType(id: id, name: name)
        }
    }

    func actorType(id: Id.ASTTypeId, name: String) -> FondixType.ActorType {
        intern(.Nominal(.ActorType, id, name)) {
            FondixType.ActorType(id: id, name: name)
        }
    }

    func pointerType(_ pointee: FondixType.FondixType, isNonnull: Bool = false) -> FondixType.PointerType {
        intern(.Pointer(ObjectIdentifier(pointee), isNonnull)) {
            FondixType.PointerType(pointee, isNonnull: isNonnull)
        }
    }

    func tupleType(_ elements: [FondixType.TupleType.Element]) -> FondixType.TupleType {
        intern(.Tuple(elements.map(\.label), elements.map { ObjectIdentifier($0.type) })) {
            FondixType.TupleType(elements)
        }
    }

    func functionType(
        selfType: FondixType.FondixType? = nil,
        parameters: [FondixType.FunctionType.Parameter],
        isVariadic: Bool = false,
        isAsync: Bool = false,
        isThrowing: Bool = false,
        throwsTypes: [FondixType.FondixType] = [],
        returnType: FondixType.FondixType = FondixType.VoidType.INSTANCE,
    ) -> FondixType.FunctionType {
        let shape = callableShape(
            selfType: selfType, parameters: parameters.map { ($0.label, $0.type) },
            isVariadic: isVariadic, isAsync: isAsync, isThrowing: isThrowing,
            throwsTypes: throwsTypes, returnType: returnType,
        )
        return intern(.Function(shape)) {
            FondixType.FunctionType(
                selfType: selfType, parameters: parameters, isVariadic: isVariadic, isAsync: isAsync,
                isThrowing: isThrowing, throwsTypes: throwsTypes, returnType: returnType,
            )
        }
    }

    func closureType(
        selfType: FondixType.FondixType? = nil,
        parameters: [FondixType.ClosureType.Parameter],
        isVariadic: Bool = false,
        isAsync: Bool = false,
        isThrowing: Bool = false,
        throwsTypes: [FondixType.FondixType] = [],
        returnType: FondixType.FondixType = FondixType.VoidType.INSTANCE,
    ) -> FondixType.ClosureType {
        let shape = callableShape(
            selfType: selfType, parameters: parameters.map { ($0.label, $0.type) },
            isVariadic: isVariadic, isAsync: isAsync, isThrowing: isThrowing,
            throwsTypes: throwsTypes, returnType: returnType,
        )
        return intern(.Closure(shape)) {
            FondixType.ClosureType(
                selfType: selfType, parameters: parameters, isVariadic: isVariadic, isAsync: isAsync,
                isThrowing: isThrowing, throwsTypes: throwsTypes, returnType: returnType,
            )
        }
    }

    func compositionType(_ members: [FondixType.FondixType]) -> FondixType.CompositionType {
        intern(.Composition(members.map { ObjectIdentifier($0) })) {
            FondixType.CompositionType(members)
        }
    }

    func variadicType(_ base: FondixType.FondixType) -> FondixType.VariadicType {
        intern(.Variadic(ObjectIdentifier(base))) {
            FondixType.VariadicType(base)
        }
    }

    func applicationType(
        base: FondixType.FondixType, arguments: [FondixType.FondixType],
    ) -> FondixType.ApplicationType {
        intern(.Application(ObjectIdentifier(base), arguments.map { ObjectIdentifier($0) })) {
            FondixType.ApplicationType(base: base, arguments: arguments)
        }
    }

    func typeVariableType(_ id: Id.TypeVariableId, _ name: String? = nil) -> FondixType.TypeVariableType {
        intern(.TypeVariable(id, name)) {
            FondixType.TypeVariableType(id, name)
        }
    }

    func genericParamType(
        _ name: String, _ symbol: Symbol.GenericParamSymbol? = nil,
    ) -> FondixType.GenericParamType {
        intern(.GenericParam(name, symbol?.id)) {
            FondixType.GenericParamType(name, symbol)
        }
    }

    func builtinType(_ name: String) -> FondixType.BuiltinType {
        intern(.Builtin(name)) {
            FondixType.BuiltinType(name)
        }
    }

    func sortType(_ level: FondixType.Level) -> FondixType.SortType {
        intern(.Sort(level.internKey)) {
            FondixType.SortType(level)
        }
    }

    func piType(
        binderName: String? = nil, domain: FondixType.FondixType, codomain: FondixType.FondixType,
    ) -> FondixType.PiType {
        intern(.Pi(ObjectIdentifier(domain), ObjectIdentifier(codomain))) {
            FondixType.PiType(binderName: binderName, domain: domain, codomain: codomain)
        }
    }

    func sigmaType(
        binderName: String? = nil, domain: FondixType.FondixType, codomain: FondixType.FondixType,
    ) -> FondixType.SigmaType {
        intern(.Sigma(ObjectIdentifier(domain), ObjectIdentifier(codomain))) {
            FondixType.SigmaType(binderName: binderName, domain: domain, codomain: codomain)
        }
    }

    func boundVariableType(_ index: Int) -> FondixType.BoundVariableType {
        intern(.BoundVariable(index)) {
            FondixType.BoundVariableType(index)
        }
    }

    func lambdaType(binderName: String? = nil, body: FondixType.FondixType) -> FondixType.LambdaType {
        intern(.Lambda(ObjectIdentifier(body))) {
            FondixType.LambdaType(binderName: binderName, body: body)
        }
    }

    func literalType(_ value: FondixType.LiteralType.Value) -> FondixType.LiteralType {
        intern(.Literal(value)) {
            FondixType.LiteralType(value)
        }
    }

    func constantType(_ symbol: Id.SymbolId?) -> FondixType.ConstantType {
        intern(.Constant(symbol)) {
            FondixType.ConstantType(symbol)
        }
    }
}

private extension Context {
    func callableShape(
        selfType: FondixType.FondixType?,
        parameters: [(String?, FondixType.FondixType)],
        isVariadic: Bool,
        isAsync: Bool,
        isThrowing: Bool,
        throwsTypes: [FondixType.FondixType],
        returnType: FondixType.FondixType,
    ) -> CallableShape {
        CallableShape(
            selfType: selfType.map { ObjectIdentifier($0) },
            labels: parameters.map(\.0),
            parameterTypes: parameters.map { ObjectIdentifier($0.1) },
            isVariadic: isVariadic,
            isAsync: isAsync,
            isThrowing: isThrowing,
            throwsTypes: throwsTypes.map { ObjectIdentifier($0) },
            returnType: ObjectIdentifier(returnType),
        )
    }
}
