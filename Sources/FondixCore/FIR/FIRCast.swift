public extension FIR {
    enum NumericCastOp: String {
        case Trunc = "trunc"
        case SExt = "sext"
        case ZExt = "zext"
        case FPToSI = "fptosi"
        case FPToUI = "fptoui"
        case SIToFP = "sitofp"
        case UIToFP = "uitofp"
        case FPExt = "fpext"
        case FPTrunc = "fptrunc"
    }

    final class Upcast: Instruction {
        public let value: Value
        public let targetType: Id.FIRTypeId
        public var result: Value
        public init(value: Value, targetType: Id.FIRTypeId, name: String) {
            self.value = value
            self.targetType = targetType
            result = InstructionResult(ty: targetType, name: name)
        }

        public override func accept(_ visitor: Visitor, additional: Any? = nil) -> Any? {
            visitor.visitUpcast(self, additional: additional)
        }
    }

    final class UncheckedRefCast: Instruction {
        public let value: Value
        public let targetType: Id.FIRTypeId
        public var result: Value
        public init(value: Value, targetType: Id.FIRTypeId, name: String) {
            self.value = value
            self.targetType = targetType
            result = InstructionResult(ty: targetType, name: name)
        }

        public override func accept(_ visitor: Visitor, additional: Any? = nil) -> Any? {
            visitor.visitUncheckedRefCast(self, additional: additional)
        }
    }

    final class NumericCast: Instruction {
        public let value: Value
        public let op: NumericCastOp
        public let targetType: Id.FIRTypeId
        public var result: Value
        public init(value: Value, op: NumericCastOp, targetType: Id.FIRTypeId, name: String) {
            self.value = value
            self.op = op
            self.targetType = targetType
            result = InstructionResult(ty: targetType, name: name)
        }

        public override func accept(_ visitor: Visitor, additional: Any? = nil) -> Any? {
            visitor.visitNumericCast(self, additional: additional)
        }
    }

    final class BitCast: Instruction {
        public let value: Value
        public let targetType: Id.FIRTypeId
        public var result: Value
        public init(value: Value, targetType: Id.FIRTypeId, name: String) {
            self.value = value
            self.targetType = targetType
            result = InstructionResult(ty: targetType, name: name)
        }

        public override func accept(_ visitor: Visitor, additional: Any? = nil) -> Any? {
            visitor.visitBitCast(self, additional: additional)
        }
    }

    final class SizeOf: Instruction {
        public let sizedType: Id.FIRTypeId
        public var result: Value
        public init(registry: Registry, sizedType: Id.FIRTypeId, name: String) {
            self.sizedType = sizedType
            let ty = registry.integerType(isSigned: true, bitWidth: 64).id
            result = InstructionResult(ty: ty, name: name)
        }

        public override func accept(_ visitor: Visitor, additional: Any? = nil) -> Any? {
            visitor.visitSizeOf(self, additional: additional)
        }
    }

    final class TypeMetadata: Instruction {
        public let value: Value
        public var result: Value
        public init(registry: Registry, value: Value, name: String) {
            self.value = value
            result = InstructionResult(ty: registry.metadataType().id, name: name)
        }

        public override func accept(_ visitor: Visitor, additional: Any? = nil) -> Any? {
            visitor.visitTypeMetadata(self, additional: additional)
        }
    }

    final class TypeMetadataConstant: Instruction {
        public let type: Id.FIRTypeId
        public let metadata: Id.FIRMetadataId
        public var result: Value
        public init(registry: Registry, type: Id.FIRTypeId, metadata: Id.FIRMetadataId, name: String) {
            self.type = type
            self.metadata = metadata
            result = InstructionResult(ty: registry.metadataType().id, name: name)
        }

        public override func accept(_ visitor: Visitor, additional: Any? = nil) -> Any? {
            visitor.visitTypeMetadataConstant(self, additional: additional)
        }
    }

    final class IsInstance: Instruction {
        public let metadata: Value
        public let target: Value
        public var result: Value
        public init(registry: Registry, metadata: Value, target: Value, name: String) {
            self.metadata = metadata
            self.target = target
            result = InstructionResult(
                ty: registry.primitiveType(kind: .Bool, bitWidth: 1).id, name: name
            )
        }

        public override func accept(_ visitor: Visitor, additional: Any? = nil) -> Any? {
            visitor.visitIsInstance(self, additional: additional)
        }
    }

    final class Superclass: Instruction {
        public let metadata: Value
        public var result: Value
        public init(registry: Registry, metadata: Value, name: String) {
            self.metadata = metadata
            result = InstructionResult(ty: registry.metadataType().id, name: name)
        }

        public override func accept(_ visitor: Visitor, additional: Any? = nil) -> Any? {
            visitor.visitSuperclass(self, additional: additional)
        }
    }

    final class Trap: Instruction {
        public let message: String?
        public init(message: String?) {
            self.message = message
        }

        public override func accept(_ visitor: Visitor, additional: Any? = nil) -> Any? {
            visitor.visitTrap(self, additional: additional)
        }
    }
}
