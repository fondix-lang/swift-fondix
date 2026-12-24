import SwiftAbstract

public enum FIRType {
    @abstractClass
    public class FIRType: Hashable {
        public let id: Id.FIRTypeId
        @abstractInit
        public init(id: Id.FIRTypeId) {
            self.id = id
        }

        @abstract
        public func isEqual(to other: FIRType) -> Bool
        @abstract
        public func hash(into hasher: inout Hasher)
    }

    public final class VoidType: FIRType {
        public override init(id: Id.FIRTypeId) {
            super.init(id: id)
        }

        public override func isEqual(to other: FIRType) -> Bool {
            other is VoidType
        }

        public override func hash(into hasher: inout Hasher) {}
    }

    public enum PrimitiveKind: Sendable {
        case Signed
        case Unsigned
        case Float
        case Bool
        case Char
    }

    public final class PrimitiveType: FIRType {
        public let kind: PrimitiveKind
        public let bitWidth: Int
        public init(id: Id.FIRTypeId, kind: PrimitiveKind, bitWidth: Int) {
            self.kind = kind
            self.bitWidth = bitWidth
            super.init(id: id)
        }

        public override func isEqual(to other: FIRType) -> Bool {
            if let other = other as? PrimitiveType {
                kind == other.kind && bitWidth == other.bitWidth
            } else {
                false
            }
        }

        public override func hash(into hasher: inout Hasher) {
            hasher.combine(kind)
            hasher.combine(bitWidth)
        }
    }

    public final class PointerType: FIRType {
        public let pointee: Id.FIRTypeId
        public init(id: Id.FIRTypeId, pointee: Id.FIRTypeId) {
            self.pointee = pointee
            super.init(id: id)
        }
    }

    public final class AddressType: FIRType {
        public let pointee: Id.FIRTypeId
        public init(id: Id.FIRTypeId, pointee: Id.FIRTypeId) {
            self.pointee = pointee
            super.init(id: id)
        }

        public override func isEqual(to other: FIRType) -> Bool {
            guard let other = other as? AddressType else {
                return false
            }
            return pointee == other.pointee
        }

        public override func hash(into hasher: inout Hasher) {
            hasher.combine(pointee)
        }
    }

    public final class MetadataType: FIRType {
        public override init(id: Id.FIRTypeId) {
            super.init(id: id)
        }

        public override func isEqual(to other: FIRType) -> Bool {
            other is MetadataType
        }

        public override func hash(into hasher: inout Hasher) {}
    }

    @abstractClass
    public class NominalType: FIRType {
        public let name: String
        public let displayName: String?
        @abstractInit
        public init(id: Id.FIRTypeId, name: String, displayName: String? = nil) {
            self.name = name
            self.displayName = displayName
            super.init(id: id)
        }

        public var displayText: String {
            displayName ?? name
        }
    }

    public final class StructType: NominalType {
        public var fields: [(name: String, type: Id.FIRTypeId)] = []
        public override init(id: Id.FIRTypeId, name: String, displayName: String? = nil) {
            super.init(id: id, name: name, displayName: displayName)
        }
    }

    public final class EnumType: NominalType {
        public var cases: [(name: String, associatedTypes: [Id.FIRTypeId])] = []
        public override init(id: Id.FIRTypeId, name: String, displayName: String? = nil) {
            super.init(id: id, name: name, displayName: displayName)
        }
    }

    public final class ClassType: NominalType {
        public var fields: [(name: String, type: Id.FIRTypeId)] = []
        public override init(id: Id.FIRTypeId, name: String, displayName: String? = nil) {
            super.init(id: id, name: name, displayName: displayName)
        }
    }

    public final class TupleType: FIRType {
        public struct Element: Hashable, Equatable {
            public let label: String?
            public let type: Id.FIRTypeId
            public init(label: String?, type: Id.FIRTypeId) {
                self.label = label
                self.type = type
            }
        }

        public var elements: [Element]
        public init(id: Id.FIRTypeId, elements: [Element]) {
            self.elements = elements
            super.init(id: id)
        }
    }

    public final class FunctionType: FIRType {
        public let parameters: [Id.FIRTypeId]
        public let returnType: Id.FIRTypeId
        public let isVariadic: Bool
        public let parameterOwnership: [FIR.Ownership]
        public let resultOwnership: FIR.Ownership
        public init(
            id: Id.FIRTypeId,
            parameters: [Id.FIRTypeId],
            returnType: Id.FIRTypeId,
            isVariadic: Bool,
            parameterOwnership: [FIR.Ownership],
            resultOwnership: FIR.Ownership
        ) {
            self.parameters = parameters
            self.returnType = returnType
            self.isVariadic = isVariadic
            self.parameterOwnership = parameterOwnership
            self.resultOwnership = resultOwnership
            super.init(id: id)
        }
    }

    public final class ClosureType: FIRType {
        public let parameters: [Id.FIRTypeId]
        public let returnType: Id.FIRTypeId
        public let isVariadic: Bool
        public let parameterOwnership: [FIR.Ownership]
        public let resultOwnership: FIR.Ownership
        public init(
            id: Id.FIRTypeId,
            parameters: [Id.FIRTypeId],
            returnType: Id.FIRTypeId,
            isVariadic: Bool,
            parameterOwnership: [FIR.Ownership],
            resultOwnership: FIR.Ownership
        ) {
            self.parameters = parameters
            self.returnType = returnType
            self.isVariadic = isVariadic
            self.parameterOwnership = parameterOwnership
            self.resultOwnership = resultOwnership
            super.init(id: id)
        }
    }

    public final class ExistentialType: FIRType {
        public let protocols: [Id.FIRProtocolId]
        public let name: String
        public init(id: Id.FIRTypeId, protocols: [Id.FIRProtocolId], name: String) {
            self.protocols = protocols
            self.name = name
            super.init(id: id)
        }
    }
}

extension FIRType.FIRType: Equatable {
    public static func == (lhs: FIRType.FIRType, rhs: FIRType.FIRType) -> Bool {
        if type(of: lhs) == type(of: rhs) {
            lhs.isEqual(to: rhs)
        } else {
            false
        }
    }
}
