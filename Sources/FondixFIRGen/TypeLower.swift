import FondixCore

final class TypeLower {
    private let context: Context
    private var nominalInProgress: [Id.ASTTypeId: FIRType.NominalType] = [:]
    private var storedProperties: [Id.ASTTypeId: [StoredProperty]] = [:]
    private var enumCases: [Id.ASTTypeId: [(name: String, types: [FondixType.FondixType])]] = [:]
    private var fieldIndexBySymbol: [ObjectIdentifier: Int] = [:]
    private var optionalEnums: [Id.FIRTypeId: FIRType.EnumType] = [:]
    private var metadataByType: [Id.FIRTypeId: Id.FIRMetadataId] = [:]
    private var protocolBySymbol: [Id.SymbolId: Id.FIRProtocolId] = [:]
    private var protocolSymbols: [Id.FIRProtocolId: Symbol.NominalTypeSymbol] = [:]
    private let mangler: Mangler
    private var modulePath: [Symbol.ModuleSymbol] = []
    private unowned let registry: FIR.Registry

    init(context: Context, mangler: Mangler, registry: FIR.Registry) {
        self.context = context
        self.mangler = mangler
        self.registry = registry
    }

    func setStoredProperties(_ stored: [Id.ASTTypeId: [StoredProperty]]) {
        storedProperties = stored
    }

    func setEnumCases(_ cases: [Id.ASTTypeId: [(name: String, types: [FondixType.FondixType])]]) {
        enumCases = cases
    }

    func setModulePath(_ path: [Symbol.ModuleSymbol]) {
        modulePath = path
    }

    func protocolId(for type: FondixType.ProtocolType) -> Id.FIRProtocolId {
        if let symbol = type.symbol, let existing = protocolBySymbol[symbol.id] {
            return existing
        }
        let name = mangler.nominalPath(type, modulePath: modulePath)
        let record = registry.addProtocol(name: name)
        protocolSymbols[record.id] = type.symbol
        if let symbol = type.symbol {
            protocolBySymbol[symbol.id] = record.id
        }
        fillProtocolRequirements(record, type: type)
        return record.id
    }

    func protocolSymbol(_ id: Id.FIRProtocolId) -> Symbol.ProtocolSymbol? {
        protocolSymbols[id] as? Symbol.ProtocolSymbol
    }

    private func fillProtocolRequirements(
        _ record: FIR.ProtocolRecord, type: FondixType.ProtocolType
    ) {
        guard let symbol = type.symbol as? Symbol.ProtocolSymbol else {
            return
        }
        var names: [String] = []
        var visited: Set<Id.SymbolId> = []
        collectRequirementNames(of: symbol, into: &names, visited: &visited)
        record.requirements = names
    }

    private func collectRequirementNames(
        of symbol: Symbol.ProtocolSymbol, into names: inout [String], visited: inout Set<Id.SymbolId>
    ) {
        guard visited.insert(symbol.id).inserted else {
            return
        }
        for (name, entries) in symbol.scope.values.sorted(by: { $0.key < $1.key }) {
            for entry in entries {
                if entry is Symbol.FunctionSymbol || entry is Symbol.VariableSymbol {
                    if !names.contains(name) {
                        names.append(name)
                    }
                }
            }
        }
        for inherited in symbol.conformances {
            collectRequirementNames(of: inherited, into: &names, visited: &visited)
        }
    }

    func existentialType(protocolIds: [Id.FIRProtocolId]) -> FIRType.ExistentialType {
        let distinct = Array(Set(protocolIds)).sorted { $0.id < $1.id }
        let name = distinct.isEmpty
            ? "$tany"
            : "$tany" + distinct.map { String($0.id) }.joined()
        return registry.existentialType(protocols: distinct, name: name)
    }

    private func collectProtocolIds(
        of type: FondixType.FondixType, into ids: inout [Id.FIRProtocolId], seen: inout Set<Id.ASTTypeId>
    ) {
        if let protocolType = type as? FondixType.ProtocolType {
            if seen.insert(protocolType.id).inserted {
                ids.append(protocolId(for: protocolType))
            }
            return
        }
        if let composition = type as? FondixType.CompositionType {
            for member in composition.members {
                collectProtocolIds(of: member, into: &ids, seen: &seen)
            }
        }
    }

    func conformancePairs() -> [(concrete: FondixType.NominalType, protocol: Symbol.ProtocolSymbol)] {
        var result: [(concrete: FondixType.NominalType, protocol: Symbol.ProtocolSymbol)] = []
        var seen: Set<String> = []
        let nominalTypes = context.typeTable.values.compactMap { $0 as? FondixType.NominalType }
            .sorted { $0.name < $1.name }
        for nominalType in nominalTypes {
            guard let symbol = nominalType.symbol,
                  !(symbol is Symbol.ProtocolSymbol)
            else {
                continue
            }
            let conformances = symbol.conformances.filter { protocolSymbol in
                guard let typeId = protocolSymbol.typeId else {
                    return false
                }
                return context.typeTable[typeId] is FondixType.ProtocolType
            }.sorted { $0.name < $1.name }
            for protocolSymbol in conformances {
                let key = "(nominalType.id.id):(protocolType.id.id)"
                if seen.insert(key).inserted {
                    result.append((concrete: nominalType, protocol: protocolSymbol))
                }
            }
        }
        return result
    }

    func fieldIndex(of symbol: Symbol.VariableSymbol) -> Int? {
        guard let memberOf = symbol.memberOf,
              let owner = context.id2Symbol[memberOf] as? Symbol.NominalTypeSymbol,
              let typeId = owner.typeId,
              let type = context.typeTable[typeId]
        else {
            fatalError("unreachable: a stored property must belong to a declared nominal type")
        }
        _ = lower(type)
        return fieldIndexBySymbol[ObjectIdentifier(symbol)]
    }

    func metadataId(for type: FondixType.NominalType) -> Id.FIRMetadataId? {
        let lowered = lower(type)
        if let existing = metadataByType[lowered.id] {
            return existing
        }
        guard let classType = lowered as? FIRType.ClassType else {
            return nil
        }
        let record = registry.addMetadata(name: classType.displayText, typeId: classType.id)
        metadataByType[lowered.id] = record.id
        if let superclass = superclassType(of: type), let superId = metadataId(for: superclass) {
            record.superclass = superId
        }
        return record.id
    }

    private func registerClassMetadata(
        _ type: FondixType.NominalType, classType: FIRType.ClassType
    ) {
        if metadataByType[classType.id] != nil {
            return
        }
        let record = registry.addMetadata(name: classType.displayText, typeId: classType.id)
        metadataByType[classType.id] = record.id
        if let superclass = superclassType(of: type),
           let superLowered = lower(superclass) as? FIRType.ClassType,
           let superId = metadataByType[superLowered.id]
        {
            record.superclass = superId
        }
    }

    func lower(_ type: FondixType.FondixType) -> FIRType.FIRType {
        let lowered = lowerUnregistered(type)
        return lowered
    }

    func lowerUnregistered(_ type: FondixType.FondixType) -> FIRType.FIRType {
        switch type {
        case is FondixType.VoidType, is FondixType.NeverType, is FondixType.ErrorType:
            return registry.voidType()
        case let builtin as FondixType.BuiltinType:
            if let info = Builtin.typeInfos.first(where: { $0.name == builtin.name }) {
                return registry.primitiveType(kind: info.kind, bitWidth: info.bitWidth)
            }
            return registry.voidType()
        case let protocolType as FondixType.ProtocolType:
            return existentialType(protocolIds: [protocolId(for: protocolType)])
        case let nominal as FondixType.NominalType:
            return nominalType(nominal)
        case let optional as FondixType.ApplicationType
            where (optional.base as? FondixType.NominalType)?.name == "Optional":
            if let wrapped = optional.arguments.first {
                return optionalEnumType(wrapped)
            }
            return registry.voidType()
        case let pointer as FondixType.PointerType:
            return registry.pointerType(pointee: lower(pointer.pointee).id)
        case let tuple as FondixType.TupleType:
            return registry.tupleType(elements: tuple.elements.map {
                FIRType.TupleType.Element(label: $0.label, type: lower($0.type).id)
            })
        case let function as FondixType.FunctionType:
            return registry.functionType(
                parameters: function.parameters.map { lower($0.type).id },
                returnType: lower(function.returnType).id,
                isVariadic: function.isVariadic
            )
        case let closure as FondixType.ClosureType:
            return registry.closureType(
                parameters: closure.parameters.map { lower($0.type).id },
                returnType: lower(closure.returnType).id,
                isVariadic: closure.isVariadic
            )
        case let composition as FondixType.CompositionType:
            var protocolIds: [Id.FIRProtocolId] = []
            var seen = Set<Id.ASTTypeId>()
            collectProtocolIds(of: composition, into: &protocolIds, seen: &seen)
            return existentialType(protocolIds: protocolIds)
        case let instantiation as FondixType.ApplicationType:
            return lower(instantiation.base)
        case let variable as FondixType.TypeVariableType:
            if let binding = variable.binding {
                return lower(binding)
            }
            return registry.voidType()
        case _ as FondixType.GenericParamType:
            return registry.voidType()
        default:
            return registry.voidType()
        }
    }

    private func optionalEnumType(_ wrapped: FondixType.FondixType) -> FIRType.EnumType {
        let wrappedId = lower(wrapped).id
        if let existing = optionalEnums[wrappedId] {
            return existing
        }
        let name = "Optional<" + mangler.typeName(wrapped, modulePath: modulePath) + ">"
        let enumType = registry.enumType(
            name: name, displayName: "Optional<" + sourceTypeName(wrapped) + ">"
        )
        optionalEnums[wrappedId] = enumType
        enumType.cases = [("None", []), ("Some", [wrappedId])]
        return enumType
    }

    private func sourceTypeName(_ type: FondixType.FondixType) -> String {
        if let nominal = type as? FondixType.NominalType {
            return sourceNominalName(nominal)
        }
        if let builtin = type as? FondixType.BuiltinType {
            return builtin.name
        }
        return mangler.typeName(type, modulePath: modulePath)
    }

    private func sourceNominalName(_ type: FondixType.NominalType) -> String {
        var chain = [type.name]
        var current = type.symbol?.memberOf
        while let member = current, let owner = context.id2Symbol[member] {
            chain.append(owner.name)
            current = owner.memberOf
        }
        return chain.reversed().joined(separator: ".")
    }

    private func nominalType(_ type: FondixType.NominalType) -> FIRType.NominalType {
        if let existing = nominalInProgress[type.id] {
            return existing
        }
        let mangledName = mangler.nominalPath(type, modulePath: modulePath)
        let displayName = sourceNominalName(type)
        let lowered: FIRType.NominalType = switch type {
        case is FondixType.StructType:
            registry.structType(name: mangledName, displayName: displayName)
        case is FondixType.ClassType:
            registry.classType(name: mangledName, displayName: displayName)
        case is FondixType.EnumType:
            registry.enumType(name: mangledName, displayName: displayName)
        default:
            registry.structType(name: mangledName, displayName: displayName)
        }
        nominalInProgress[type.id] = lowered
        fillMembers(lowered, type: type)
        if let classType = lowered as? FIRType.ClassType {
            registerClassMetadata(type, classType: classType)
        }
        return lowered
    }

    private func fillMembers(_ lowered: FIRType.NominalType, type: FondixType.NominalType) {
        if let structType = lowered as? FIRType.StructType {
            var fields: [(name: String, type: Id.FIRTypeId)] = []
            for property in storedProperties[type.id] ?? [] {
                fieldIndexBySymbol[ObjectIdentifier(property.symbol)] = fields.count
                fields.append((name: property.name, type: lower(property.type).id))
            }
            structType.fields = fields
        } else if let classType = lowered as? FIRType.ClassType {
            var fields: [(name: String, type: Id.FIRTypeId)] = []
            if let superclassType = superclassType(of: type),
               let superLowered = nominalType(superclassType) as? FIRType.ClassType
            {
                fields = superLowered.fields
            }
            for property in storedProperties[type.id] ?? [] {
                fieldIndexBySymbol[ObjectIdentifier(property.symbol)] = fields.count
                fields.append((name: property.name, type: lower(property.type).id))
            }
            classType.fields = fields
        } else if let enumType = lowered as? FIRType.EnumType {
            enumType.cases = (enumCases[type.id] ?? []).map {
                (name: $0.name, associatedTypes: $0.types.map { lower($0).id })
            }
        }
    }

    private func superclassType(of type: FondixType.NominalType) -> FondixType.ClassType? {
        guard let symbol = type.symbol as? Symbol.ClassSymbol,
              let superclassSymbol = symbol.superclass,
              let typeId = superclassSymbol.typeId
        else {
            return nil
        }
        return context.typeTable[typeId] as? FondixType.ClassType
    }
}
