import FondixCore

final class Mangler {
    private let context: Context

    init(context: Context) {
        self.context = context
    }

    func nominalPath(_ type: FondixType.NominalType, modulePath: [Symbol.ModuleSymbol]) -> String {
        var result = "$t"
        let packageName = type.symbol.flatMap(\.packageId).flatMap { context.id2Symbol[$0]?.name }
            ?? "main"
        result += mangleIdentifier(packageName)
        for moduleSymbol in modulePath {
            result += mangleIdentifier(moduleSymbol.name)
        }
        var chain: [String] = []
        var current: Id.SymbolId? = type.symbol?.memberOf
        while let member = current, let owner = context.id2Symbol[member] {
            chain.append(owner.name)
            current = owner.memberOf
        }
        for name in chain.reversed() {
            result += "_"
            result += mangleIdentifier(name)
        }
        result += "_"
        result += mangleIdentifier(type.name)
        return result
    }

    func typeName(_ type: FondixType.FondixType, modulePath: [Symbol.ModuleSymbol]) -> String {
        switch type {
        case is FondixType.VoidType:
            return "Void"
        case is FondixType.NeverType:
            return "Never"
        case is FondixType.ErrorType:
            return "E"
        case let builtin as FondixType.BuiltinType:
            return "B" + builtin.name
        case let nominal as FondixType.NominalType:
            return nominalPath(nominal, modulePath: modulePath)
        case let pointer as FondixType.PointerType:
            return "P" + (pointer.isNonnull ? "n" : "u") + typeName(pointer.pointee, modulePath: modulePath)
        case let tuple as FondixType.TupleType:
            var result = "T"
            for element in tuple.elements {
                result += typeName(element.type, modulePath: modulePath)
            }
            return result
        case let function as FondixType.FunctionType:
            var result = "F"
            for parameter in function.parameters {
                result += typeName(parameter.type, modulePath: modulePath)
            }
            if function.isVariadic {
                result += "V"
            }
            result += "R"
            result += typeName(function.returnType, modulePath: modulePath)
            if function.isAsync {
                result += "A"
            }
            if function.isThrowing {
                result += "T"
            }
            if !function.throwsTypes.isEmpty {
                result += "E"
                for throwsType in function.throwsTypes {
                    result += typeName(throwsType, modulePath: modulePath)
                }
            }
            return result
        case let closure as FondixType.ClosureType:
            var result = "K"
            for parameter in closure.parameters {
                result += typeName(parameter.type, modulePath: modulePath)
            }
            if closure.isVariadic {
                result += "V"
            }
            result += "R"
            result += typeName(closure.returnType, modulePath: modulePath)
            if closure.isAsync {
                result += "A"
            }
            if closure.isThrowing {
                result += "T"
            }
            if !closure.throwsTypes.isEmpty {
                result += "E"
                for throwsType in closure.throwsTypes {
                    result += typeName(throwsType, modulePath: modulePath)
                }
            }
            return result
        case let composition as FondixType.CompositionType:
            var result = "C"
            for member in composition.members {
                result += typeName(member, modulePath: modulePath)
            }
            return result
        case let variadic as FondixType.VariadicType:
            return "V" + typeName(variadic.base, modulePath: modulePath)
        case let instantiation as FondixType.ApplicationType:
            var result = "G"
            result += typeName(instantiation.base, modulePath: modulePath)
            for argument in instantiation.arguments {
                result += typeName(argument, modulePath: modulePath)
            }
            return result
        case let sort as FondixType.SortType:
            return "S" + levelName(sort.level)
        case let pi as FondixType.PiType:
            return "Q"
                + typeName(pi.domain, modulePath: modulePath)
                + typeName(pi.codomain, modulePath: modulePath)
        case let sigma as FondixType.SigmaType:
            return "X"
                + typeName(sigma.domain, modulePath: modulePath)
                + typeName(sigma.codomain, modulePath: modulePath)
        case let boundVariable as FondixType.BoundVariableType:
            return "b\(boundVariable.index)"
        case let lambda as FondixType.LambdaType:
            return "L" + typeName(lambda.body, modulePath: modulePath)
        case let literal as FondixType.LiteralType:
            return literalName(literal.value)
        case let constant as FondixType.ConstantType:
            return constant.symbol.map { "D\($0.id)" } ?? "D0"
        case let genericParam as FondixType.GenericParamType:
            return "p" + genericParam.name
        case let variable as FondixType.TypeVariableType:
            if let binding = variable.binding {
                return typeName(binding, modulePath: modulePath)
            } else {
                return "v\(variable.id.id)"
            }
        default:
            return "x"
        }
    }

    private func levelName(_ level: FondixType.Level) -> String {
        switch level {
        case .Zero:
            return "0"
        case let .Succ(inner):
            return "S" + levelName(inner)
        case let .Max(lhs, rhs):
            return "M" + levelName(lhs) + levelName(rhs)
        case let .IMax(lhs, rhs):
            return "I" + levelName(lhs) + levelName(rhs)
        case let .Param(symbol):
            return "p" + mangleIdentifier(symbol?.name ?? "_")
        case let .Meta(id):
            return "m\(id.id)"
        }
    }

    private func literalName(_ value: FondixType.LiteralType.Value) -> String {
        switch value {
        case let .Int(intValue):
            return "Ci\(intValue)"
        case let .Bool(boolValue):
            return boolValue ? "Cbt" : "Cbf"
        case let .Char(charValue):
            return "Cc\(charValue.unicodeScalars.first?.value ?? 0)"
        case let .Float(floatValue):
            return "Cf\(floatValue.bitPattern)"
        case let .String(stringValue):
            return "Cs" + mangleIdentifier(stringValue)
        }
    }

    func mangleFunctionName(
        _ symbol: Symbol.FunctionSymbol, baseName: String, returnType: FondixType.FondixType,
        modulePath: [Symbol.ModuleSymbol]
    ) -> String {
        var result = "$t"
        let packageName = symbol.packageId.flatMap { context.id2Symbol[$0]?.name } ?? "main"
        result += mangleIdentifier(packageName)
        for moduleSymbol in modulePath {
            result += mangleIdentifier(moduleSymbol.name)
        }
        if let memberOf = symbol.memberOf, let owner = context.id2Symbol[memberOf] {
            result += "_"
            result += mangleIdentifier(owner.name)
        }
        result += "_"
        result += mangleIdentifier(baseName)
        if let functionType = symbol.functionType {
            let labels = symbol.signature.labels
            for (index, parameter) in functionType.parameters.enumerated() {
                let label = index < labels.count ? labels[index] : nil
                result += "_"
                result += mangleIdentifier(label ?? "_")
                result += mangleIdentifier(typeName(parameter.type, modulePath: modulePath))
            }
        }
        result += "_"
        result += mangleIdentifier(typeName(returnType, modulePath: modulePath))
        return result
    }

    func mangleGlobalName(_ symbol: Symbol.VariableSymbol, modulePath: [Symbol.ModuleSymbol]) -> String {
        let packageName = symbol.packageId.flatMap { context.id2Symbol[$0]?.name } ?? "main"
        var result = "$t" + mangleIdentifier(packageName)
        for moduleSymbol in modulePath {
            result += mangleIdentifier(moduleSymbol.name)
        }
        if let memberOf = symbol.memberOf, let owner = context.id2Symbol[memberOf] {
            result += "_"
            result += mangleIdentifier(owner.name)
        }
        result += "_"
        result += mangleIdentifier(symbol.name)
        return result
    }

    func mangleAccessorName(
        _ symbol: Symbol.VariableSymbol, suffix: String, returnType: FondixType.FondixType,
        modulePath: [Symbol.ModuleSymbol]
    ) -> String {
        var result = "$t"
        let packageName = symbol.packageId.flatMap { context.id2Symbol[$0]?.name } ?? "main"
        result += mangleIdentifier(packageName)
        for moduleSymbol in modulePath {
            result += mangleIdentifier(moduleSymbol.name)
        }
        if let memberOf = symbol.memberOf, let owner = context.id2Symbol[memberOf] {
            result += "_"
            result += mangleIdentifier(owner.name)
        }
        result += "_"
        result += mangleIdentifier(symbol.name)
        result += suffix
        result += "_"
        result += mangleIdentifier(typeName(returnType, modulePath: modulePath))
        return result
    }

    func mangleDeinitName(_ owner: Symbol.NominalTypeSymbol, modulePath: [Symbol.ModuleSymbol]) -> String {
        var result = "$t"
        let packageName = owner.packageId.flatMap { context.id2Symbol[$0]?.name } ?? "main"
        result += mangleIdentifier(packageName)
        for moduleSymbol in modulePath {
            result += mangleIdentifier(moduleSymbol.name)
        }
        result += "_"
        result += mangleIdentifier(owner.name)
        result += "_"
        result += mangleIdentifier("deinit")
        result += "_"
        result += mangleIdentifier("Void")
        return result
    }

    func mangleDefaultInitializerName(
        _ type: FondixType.NominalType, modulePath: [Symbol.ModuleSymbol]
    ) -> String {
        var result = "$t"
        let packageName = type.symbol.flatMap(\.packageId).flatMap { context.id2Symbol[$0]?.name }
            ?? "main"
        result += mangleIdentifier(packageName)
        for moduleSymbol in modulePath {
            result += mangleIdentifier(moduleSymbol.name)
        }
        result += "_"
        result += mangleIdentifier(type.name)
        result += "_"
        result += mangleIdentifier("init")
        result += "_"
        result += mangleIdentifier(nominalPath(type, modulePath: modulePath))
        return result
    }

    func mangleIdentifier(_ name: String) -> String {
        "\(name.count)\(name)"
    }
}
