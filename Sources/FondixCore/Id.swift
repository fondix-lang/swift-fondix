public enum Id {
    public struct SourceId: Hashable, Sendable, Equatable {
        public let id: UInt64
        public init(_ id: UInt64) {
            self.id = id
        }
    }

    public struct SymbolId: Hashable, Sendable, Equatable {
        public let id: UInt64
        public init(_ id: UInt64) {
            self.id = id
        }
    }

    public struct ASTTypeId: Hashable, Sendable, Equatable {
        public let id: UInt64
        public init(_ id: UInt64) {
            self.id = id
        }
    }

    public struct TypeVariableId: Hashable, Sendable, Equatable {
        public let id: UInt64
        public init(_ id: UInt64) {
            self.id = id
        }
    }

    public struct FIRFunctionId: Hashable, Sendable, Equatable {
        public let id: UInt64
        public init(_ id: UInt64) {
            self.id = id
        }
    }

    public struct FIRGlobalId: Hashable, Sendable, Equatable {
        public let id: UInt64
        public init(_ id: UInt64) {
            self.id = id
        }
    }

    public struct FIRTypeId: Hashable, Sendable, Equatable {
        public let id: UInt64
        public init(_ id: UInt64) {
            self.id = id
        }
    }

    public struct FIRMetadataId: Hashable, Sendable, Equatable {
        public let id: UInt64
        public init(_ id: UInt64) {
            self.id = id
        }
    }

    public struct FIRProtocolId: Hashable, Sendable, Equatable {
        public let id: UInt64
        public init(_ id: UInt64) {
            self.id = id
        }
    }

    public struct FIRWitnessId: Hashable, Sendable, Equatable {
        public let id: UInt64
        public init(_ id: UInt64) {
            self.id = id
        }
    }
}
