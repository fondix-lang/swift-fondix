public extension FIR {
    final class BuildExistential: Instruction {
        public let value: Value
        public let witnesses: [Id.FIRWitnessId]
        public var result: Value
        public init(value: Value, witnesses: [Id.FIRWitnessId], ty: Id.FIRTypeId, name: String) {
            self.value = value
            self.witnesses = witnesses
            result = InstructionResult(ty: ty, name: name)
        }

        public override func accept(_ visitor: Visitor, additional: Any? = nil) -> Any? {
            visitor.visitBuildExistential(self, additional: additional)
        }
    }

    final class OpenExistential: Instruction {
        public let container: Value
        public var result: Value
        public init(container: Value, ty: Id.FIRTypeId, name: String) {
            self.container = container
            result = InstructionResult(ty: ty, name: name)
        }

        public override func accept(_ visitor: Visitor, additional: Any? = nil) -> Any? {
            visitor.visitOpenExistential(self, additional: additional)
        }
    }

    final class WitnessMethod: Instruction {
        public let witness: Id.FIRWitnessId
        public let index: Int
        public var result: Value
        public init(witness: Id.FIRWitnessId, index: Int, ty: Id.FIRTypeId, name: String) {
            self.witness = witness
            self.index = index
            result = InstructionResult(ty: ty, name: name)
        }

        public override func accept(_ visitor: Visitor, additional: Any? = nil) -> Any? {
            visitor.visitWitnessMethod(self, additional: additional)
        }
    }

    final class OpaqueWitnessMethod: Instruction {
        public let container: Value
        public let protocolId: Id.FIRProtocolId
        public let index: Int
        public var result: Value
        public init(
            container: Value, protocolId: Id.FIRProtocolId, index: Int, ty: Id.FIRTypeId, name: String
        ) {
            self.container = container
            self.protocolId = protocolId
            self.index = index
            result = InstructionResult(ty: ty, name: name)
        }

        public override func accept(_ visitor: Visitor, additional: Any? = nil) -> Any? {
            visitor.visitOpaqueWitnessMethod(self, additional: additional)
        }
    }

    final class ExistentialCopy: Instruction {
        public let container: Value
        public var result: Value
        public init(container: Value, ty: Id.FIRTypeId, name: String) {
            self.container = container
            result = InstructionResult(ty: ty, name: name)
        }

        public override func accept(_ visitor: Visitor, additional: Any? = nil) -> Any? {
            visitor.visitExistentialCopy(self, additional: additional)
        }
    }

    final class ExistentialDestroy: Instruction {
        public let container: Value
        public init(container: Value) {
            self.container = container
        }

        public override func accept(_ visitor: Visitor, additional: Any? = nil) -> Any? {
            visitor.visitExistentialDestroy(self, additional: additional)
        }
    }
}
