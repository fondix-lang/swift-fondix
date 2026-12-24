public extension FIR {
    final class MetadataRecord {
        public let id: Id.FIRMetadataId
        public let name: String
        public var superclass: Id.FIRMetadataId?
        public var conformedProtocols: [Id.FIRProtocolId] = []
        public var vtable: [VTableEntry] = []
        public var typeId: Id.FIRTypeId?
        public var hasRealDeinitializer: Bool = false
        public init(
            id: Id.FIRMetadataId, name: String, typeId: Id.FIRTypeId? = nil,
            hasRealDeinitializer: Bool = false
        ) {
            self.id = id
            self.name = name
            self.typeId = typeId
            self.hasRealDeinitializer = hasRealDeinitializer
        }
    }

    final class ProtocolRecord {
        public let id: Id.FIRProtocolId
        public let name: String
        public var requirements: [String] = []
        public init(id: Id.FIRProtocolId, name: String) {
            self.id = id
            self.name = name
        }
    }

    final class WitnessEntry {
        public let name: String
        public let function: Id.FIRFunctionId
        public init(name: String, function: Id.FIRFunctionId) {
            self.name = name
            self.function = function
        }
    }

    struct VTableEntry {
        public let name: String
        public let signature: Id.FIRTypeId
        public var function: Id.FIRFunctionId
        public init(name: String, signature: Id.FIRTypeId, function: Id.FIRFunctionId) {
            self.name = name
            self.signature = signature
            self.function = function
        }
    }

    final class ValueWitnessRecord {
        public var initFunction: Id.FIRFunctionId?
        public var copy: Id.FIRFunctionId?
        public var destroy: Id.FIRFunctionId?
        public init() {}
    }

    final class WitnessRecord {
        public let id: Id.FIRWitnessId
        public let protocolId: Id.FIRProtocolId
        public let concreteType: Id.FIRTypeId
        public var entries: [WitnessEntry] = []
        public var valueWitness: ValueWitnessRecord = .init()
        public init(id: Id.FIRWitnessId, protocolId: Id.FIRProtocolId, concreteType: Id.FIRTypeId) {
            self.id = id
            self.protocolId = protocolId
            self.concreteType = concreteType
        }
    }

    final class Registry {
        public var functions: [Id.FIRFunctionId: Function] = [:]
        public var globals: [Id.FIRGlobalId: GlobalVariable] = [:]
        public var types: [Id.FIRTypeId: FIRType.FIRType] = [:]
        public var metadatas: [Id.FIRMetadataId: MetadataRecord] = [:]
        public var protocols: [Id.FIRProtocolId: ProtocolRecord] = [:]
        public var witnesses: [Id.FIRWitnessId: WitnessRecord] = [:]
        public var typeCache: [AnyHashable: FIRType.FIRType] = [:]
        private var witnessByConformance: [WitnessKey: Id.FIRWitnessId] = [:]
        private var existentialCache: [AnyHashable: FIRType.ExistentialType] = [:]
        private var voidTy: FIRType.VoidType?
        private var metadataTy: FIRType.MetadataType?
        public var nextFunctionId: Id.FIRFunctionId {
            .init(UInt64(functions.count))
        }

        public var nextGlobalId: Id.FIRGlobalId {
            .init(UInt64(globals.count))
        }

        public var nextTypeId: Id.FIRTypeId {
            .init(UInt64(types.count))
        }

        public var nextMetadataId: Id.FIRMetadataId {
            .init(UInt64(metadatas.count))
        }

        public var nextProtocolId: Id.FIRProtocolId {
            .init(UInt64(protocols.count))
        }

        public var nextWitnessId: Id.FIRWitnessId {
            .init(UInt64(witnesses.count))
        }

        public init() {}

        public func type(_ id: Id.FIRTypeId) -> FIRType.FIRType? {
            types[id]
        }

        public func metadata(_ id: Id.FIRMetadataId) -> MetadataRecord? {
            metadatas[id]
        }

        public func metadataType() -> FIRType.MetadataType {
            if let ty = metadataTy {
                return ty
            } else {
                let ty = FIRType.MetadataType(id: nextTypeId)
                metadataTy = ty
                types[ty.id] = ty
                return ty
            }
        }

        @discardableResult
        public func addMetadata(name: String, typeId: Id.FIRTypeId? = nil) -> MetadataRecord {
            let record = MetadataRecord(id: nextMetadataId, name: name, typeId: typeId)
            metadatas[record.id] = record
            return record
        }

        @discardableResult
        public func addProtocol(name: String) -> ProtocolRecord {
            let record = ProtocolRecord(id: nextProtocolId, name: name)
            protocols[record.id] = record
            return record
        }

        public func witness(for conformance: (protocolId: Id.FIRProtocolId, concreteType: Id.FIRTypeId))
            -> WitnessRecord?
        {
            guard let id = witnessByConformance[WitnessKey(conformance)] else {
                return nil
            }
            return witnesses[id]
        }

        @discardableResult
        public func addWitness(
            protocolId: Id.FIRProtocolId, concreteType: Id.FIRTypeId
        ) -> WitnessRecord {
            let key = WitnessKey((protocolId: protocolId, concreteType: concreteType))
            if let existing = witnessByConformance[key] {
                return witnesses[existing]!
            }
            let record = WitnessRecord(
                id: nextWitnessId, protocolId: protocolId, concreteType: concreteType
            )
            witnesses[record.id] = record
            witnessByConformance[key] = record.id
            return record
        }

        public func existentialType(
            protocols: [Id.FIRProtocolId], name: String
        ) -> FIRType.ExistentialType {
            let key = ExistentialKey(protocols: protocols)
            if let cached = existentialCache[key] {
                return cached
            }
            let ty = FIRType.ExistentialType(
                id: nextTypeId, protocols: protocols, name: name
            )
            types[ty.id] = ty
            existentialCache[key] = ty
            return ty
        }

        public func voidType() -> FIRType.VoidType {
            if let ty = voidTy {
                return ty
            } else {
                let ty = FIRType.VoidType(id: nextTypeId)
                voidTy = ty
                types[ty.id] = ty
                return ty
            }
        }

        public func primitiveType(kind: FIRType.PrimitiveKind, bitWidth: Int) -> FIRType.PrimitiveType {
            let key = PrimitiveKey(kind: kind, bitWidth: bitWidth)
            if let cached = typeCache[key] {
                return cached as! FIRType.PrimitiveType
            } else {
                let ty = FIRType.PrimitiveType(
                    id: nextTypeId,
                    kind: kind,
                    bitWidth: bitWidth
                )
                types[ty.id] = ty
                typeCache[key] = ty
                return ty
            }
        }

        public func integerType(isSigned: Bool, bitWidth: Int) -> FIRType.PrimitiveType {
            let kind: FIRType.PrimitiveKind = if isSigned {
                .Signed
            } else {
                .Unsigned
            }
            return primitiveType(kind: kind, bitWidth: bitWidth)
        }

        public func pointerType(pointee: Id.FIRTypeId) -> FIRType.PointerType {
            let key = PointerKey(pointee: pointee)
            if let cached = typeCache[key] {
                return cached as! FIRType.PointerType
            } else {
                let ty = FIRType.PointerType(
                    id: nextTypeId,
                    pointee: pointee
                )
                types[ty.id] = ty
                typeCache[key] = ty
                return ty
            }
        }

        public func addressType(pointee: Id.FIRTypeId) -> FIRType.AddressType {
            let key = AddressKey(pointee: pointee)
            if let cached = typeCache[key] {
                return cached as! FIRType.AddressType
            } else {
                let ty = FIRType.AddressType(
                    id: nextTypeId,
                    pointee: pointee
                )
                types[ty.id] = ty
                typeCache[key] = ty
                return ty
            }
        }

        public func functionType(
            parameters: [Id.FIRTypeId],
            returnType: Id.FIRTypeId,
            isVariadic: Bool,
            parameterOwnership: [Ownership]? = nil,
            resultOwnership: Ownership = .Owned
        ) -> FIRType.FunctionType {
            let ownership = normalizedParameterOwnership(parameterOwnership, count: parameters.count)
            let key = FunctionTypeKey(
                parameters: parameters,
                returnType: returnType,
                isVariadic: isVariadic,
                parameterOwnership: ownership,
                resultOwnership: resultOwnership
            )
            if let cached = typeCache[key] {
                return cached as! FIRType.FunctionType
            } else {
                let ty = FIRType.FunctionType(
                    id: nextTypeId,
                    parameters: parameters,
                    returnType: returnType,
                    isVariadic: isVariadic,
                    parameterOwnership: ownership,
                    resultOwnership: resultOwnership
                )
                types[ty.id] = ty
                typeCache[key] = ty
                return ty
            }
        }

        public func closureType(
            parameters: [Id.FIRTypeId],
            returnType: Id.FIRTypeId,
            isVariadic: Bool,
            parameterOwnership: [Ownership]? = nil,
            resultOwnership: Ownership = .Owned
        ) -> FIRType.ClosureType {
            let ownership = normalizedParameterOwnership(parameterOwnership, count: parameters.count)
            let key = ClosureTypeKey(
                parameters: parameters,
                returnType: returnType,
                isVariadic: isVariadic,
                parameterOwnership: ownership,
                resultOwnership: resultOwnership
            )
            if let cached = typeCache[key] {
                return cached as! FIRType.ClosureType
            } else {
                let ty = FIRType.ClosureType(
                    id: nextTypeId,
                    parameters: parameters,
                    returnType: returnType,
                    isVariadic: isVariadic,
                    parameterOwnership: ownership,
                    resultOwnership: resultOwnership
                )
                types[ty.id] = ty
                typeCache[key] = ty
                return ty
            }
        }

        public func structType(name: String, displayName: String? = nil) -> FIRType.StructType {
            if let cached = typeCache[name] {
                return cached as! FIRType.StructType
            } else {
                let ty = FIRType.StructType(
                    id: nextTypeId,
                    name: name,
                    displayName: displayName
                )
                types[ty.id] = ty
                typeCache[name] = ty
                return ty
            }
        }

        public func enumType(name: String, displayName: String? = nil) -> FIRType.EnumType {
            if let cached = typeCache[name] {
                return cached as! FIRType.EnumType
            } else {
                let ty = FIRType.EnumType(
                    id: nextTypeId,
                    name: name,
                    displayName: displayName
                )
                types[ty.id] = ty
                typeCache[name] = ty
                return ty
            }
        }

        public func classType(name: String, displayName: String? = nil) -> FIRType.ClassType {
            if let cached = typeCache[name] {
                return cached as! FIRType.ClassType
            } else {
                let ty = FIRType.ClassType(
                    id: nextTypeId,
                    name: name,
                    displayName: displayName
                )
                types[ty.id] = ty
                typeCache[name] = ty
                return ty
            }
        }

        public func tupleType(elements: [FIRType.TupleType.Element]) -> FIRType.TupleType {
            let key = TupleKey(elements: elements)
            if let cached = typeCache[key] {
                return cached as! FIRType.TupleType
            } else {
                let ty = FIRType.TupleType(
                    id: nextTypeId,
                    elements: elements
                )
                types[ty.id] = ty
                typeCache[key] = ty
                return ty
            }
        }

        public func elementAddressType(base: Id.FIRTypeId, at index: Int) -> Id.FIRTypeId {
            guard let baseTy = types[base] else {
                return base
            }
            let aggregate: FIRType.FIRType = switch baseTy {
            case let pointerType as FIRType.PointerType:
                types[pointerType.pointee] ?? baseTy
            case let addressType as FIRType.AddressType:
                types[addressType.pointee] ?? baseTy
            default:
                baseTy
            }
            let elementType: Id.FIRTypeId =
                switch aggregate {
                case let structType as FIRType.StructType:
                    structType.fields[index].type
                case let classType as FIRType.ClassType:
                    classType.fields[index].type
                case let tupleType as FIRType.TupleType:
                    tupleType.elements[index].type
                default:
                    base
                }
            return addressType(pointee: elementType).id
        }

        public func isReferenceType(_ id: Id.FIRTypeId, visited: Set<Id.FIRTypeId> = []) -> Bool {
            guard !visited.contains(id), let ty = types[id] else {
                return false
            }
            switch ty {
            case is FIRType.ClassType:
                return true
            case let pointer as FIRType.PointerType:
                return types[pointer.pointee] is FIRType.ClassType
            case let structType as FIRType.StructType:
                let nested = visited.union([id])
                return structType.fields.contains { isReferenceType($0.type, visited: nested) }
            default:
                return false
            }
        }

        private func normalizedParameterOwnership(
            _ ownership: [Ownership]?, count: Int
        ) -> [Ownership] {
            let supplied = ownership ?? []
            return (0 ..< count).map { index in
                supplied.indices.contains(index) ? supplied[index] : .Owned
            }
        }

        private struct PrimitiveKey: Hashable, Equatable {
            let kind: FIRType.PrimitiveKind
            let bitWidth: Int
        }

        private struct PointerKey: Hashable, Equatable {
            let pointee: Id.FIRTypeId
        }

        private struct AddressKey: Hashable, Equatable {
            let pointee: Id.FIRTypeId
        }

        private struct FunctionTypeKey: Hashable, Equatable {
            let parameters: [Id.FIRTypeId]
            let returnType: Id.FIRTypeId
            let isVariadic: Bool
            let parameterOwnership: [Ownership]
            let resultOwnership: Ownership
        }

        private struct ClosureTypeKey: Hashable, Equatable {
            let parameters: [Id.FIRTypeId]
            let returnType: Id.FIRTypeId
            let isVariadic: Bool
            let parameterOwnership: [Ownership]
            let resultOwnership: Ownership
        }

        private struct TupleKey: Hashable, Equatable {
            let elements: [FIRType.TupleType.Element]
        }

        private struct WitnessKey: Hashable, Equatable {
            let protocolId: Id.FIRProtocolId
            let concreteType: Id.FIRTypeId
            init(_ conformance: (protocolId: Id.FIRProtocolId, concreteType: Id.FIRTypeId)) {
                protocolId = conformance.protocolId
                concreteType = conformance.concreteType
            }
        }

        private struct ExistentialKey: Hashable, Equatable {
            let protocols: [Id.FIRProtocolId]
        }
    }
}
