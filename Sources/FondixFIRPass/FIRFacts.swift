import SwiftBetterDiagnostic
import FondixCore

enum FIRFacts {
    static func isTerminator(_ instruction: FIR.Instruction) -> Bool {
        instruction is FIR.Return || instruction is FIR.Branch || instruction is FIR.ConditionalBranch
            || instruction is FIR.SwitchEnum || instruction is FIR.Unreachable
            || instruction is FIR.Trap || instruction is FIR.TryCall
    }

    static func uses(of instruction: FIR.Instruction) -> [FIR.Value] {
        switch instruction {
        case let i as FIR.Return:
            i.value.map { [$0] } ?? []
        case let i as FIR.Branch:
            i.arguments
        case let i as FIR.ConditionalBranch:
            [i.condition] + i.trueArguments + i.falseArguments
        case let i as FIR.SwitchEnum:
            [i.value] + i.cases.flatMap(\.arguments)
        case let i as FIR.Phi:
            i.incomings.map(\.value)
        case let i as FIR.ExtractPayload:
            [i.value]
        case let i as FIR.UnaryArith:
            [i.operand]
        case let i as FIR.BinaryArith:
            [i.lhs, i.rhs]
        case let i as FIR.DeallocStack:
            [i.value]
        case let i as FIR.DeallocHeap:
            [i.value]
        case let i as FIR.DeallocCell:
            [i.value]
        case let i as FIR.Load:
            [i.ptr]
        case let i as FIR.Store:
            [i.value, i.ptr]
        case let i as FIR.StructElementAddr:
            [i.base]
        case let i as FIR.TupleElementAddr:
            [i.base]
        case let i as FIR.ClassElementAddr:
            [i.base]
        case let i as FIR.ProjectCell:
            [i.cell]
        case let i as FIR.StructValue:
            i.fields
        case let i as FIR.TupleValue:
            i.elements
        case let i as FIR.EnumValue:
            i.payload.map { [$0] } ?? []
        case let i as FIR.Call:
            [i.callee] + i.arguments
        case let i as FIR.TryCall:
            [i.callee] + i.arguments + (i.errorCell.map { [$0] } ?? [])
        case let i as FIR.Closure:
            [i.function] + i.captures
        case let i as FIR.VirtualMethod:
            [i.selfValue]
        case let i as FIR.Upcast:
            [i.value]
        case let i as FIR.UncheckedRefCast:
            [i.value]
        case let i as FIR.NumericCast:
            [i.value]
        case let i as FIR.BitCast:
            [i.value]
        case let i as FIR.TypeMetadata:
            [i.value]
        case let i as FIR.IsInstance:
            [i.metadata, i.target]
        case let i as FIR.Superclass:
            [i.metadata]
        case let i as FIR.Retain:
            [i.value]
        case let i as FIR.Release:
            [i.value]
        case let i as FIR.Copy:
            [i.value]
        case let i as FIR.Destroy:
            [i.value]
        case let i as FIR.InlineAsm:
            i.operands
        case let i as FIR.BuildExistential:
            [i.value]
        case let i as FIR.OpenExistential:
            [i.container]
        case let i as FIR.OpaqueWitnessMethod:
            [i.container]
        case let i as FIR.ExistentialCopy:
            [i.container]
        case let i as FIR.ExistentialDestroy:
            [i.container]
        default:
            []
        }
    }

    static func defs(of instruction: FIR.Instruction) -> [FIR.Value] {
        switch instruction {
        case let i as FIR.Phi:
            [i.result]
        case let i as FIR.ExtractPayload:
            [i.result]
        case let i as FIR.UnaryArith:
            [i.result]
        case let i as FIR.BinaryArith:
            [i.result]
        case let i as FIR.AllocStack:
            [i.result]
        case let i as FIR.AllocHeap:
            [i.result]
        case let i as FIR.AllocCell:
            [i.result]
        case let i as FIR.Load:
            [i.result]
        case let i as FIR.StructElementAddr:
            [i.result]
        case let i as FIR.TupleElementAddr:
            [i.result]
        case let i as FIR.ClassElementAddr:
            [i.result]
        case let i as FIR.ProjectCell:
            [i.result]
        case let i as FIR.AddressToPointer:
            [i.result]
        case let i as FIR.PointerToAddress:
            [i.result]
        case let i as FIR.StructValue:
            [i.result]
        case let i as FIR.TupleValue:
            [i.result]
        case let i as FIR.EnumValue:
            [i.result]
        case let i as FIR.Call:
            i.result.map { [$0] } ?? []
        case let i as FIR.TryCall:
            i.result.map { [$0] } ?? []
        case let i as FIR.Closure:
            [i.result]
        case let i as FIR.VirtualMethod:
            [i.result]
        case let i as FIR.Upcast:
            [i.result]
        case let i as FIR.UncheckedRefCast:
            [i.result]
        case let i as FIR.NumericCast:
            [i.result]
        case let i as FIR.BitCast:
            [i.result]
        case let i as FIR.SizeOf:
            [i.result]
        case let i as FIR.TypeMetadata:
            [i.result]
        case let i as FIR.TypeMetadataConstant:
            [i.result]
        case let i as FIR.IsInstance:
            [i.result]
        case let i as FIR.Superclass:
            [i.result]
        case let i as FIR.Copy:
            [i.result]
        case let i as FIR.BuildExistential:
            [i.result]
        case let i as FIR.OpenExistential:
            [i.result]
        case let i as FIR.WitnessMethod:
            [i.result]
        case let i as FIR.OpaqueWitnessMethod:
            [i.result]
        case let i as FIR.ExistentialCopy:
            [i.result]
        default:
            []
        }
    }

    static func isReferenceValue(_ id: Id.FIRTypeId, registry: FIR.Registry) -> Bool {
        registry.isReferenceType(id)
    }

    static func classType(of id: Id.FIRTypeId, registry: FIR.Registry) -> FIRType.ClassType? {
        guard let ty = registry.types[id] else {
            return nil
        }
        if let classType = ty as? FIRType.ClassType {
            return classType
        }
        if let pointee = pointee(of: id, registry: registry) {
            return registry.types[pointee] as? FIRType.ClassType
        }
        return nil
    }

    static func structType(of id: Id.FIRTypeId, registry: FIR.Registry) -> FIRType.StructType? {
        guard let ty = registry.types[id] else {
            return nil
        }
        if let structType = ty as? FIRType.StructType {
            return structType
        }
        if let pointee = pointee(of: id, registry: registry) {
            return registry.types[pointee] as? FIRType.StructType
        }
        return nil
    }

    private static func pointee(of id: Id.FIRTypeId, registry: FIR.Registry) -> Id.FIRTypeId? {
        switch registry.types[id] {
        case let address as FIRType.AddressType:
            address.pointee
        case let pointer as FIRType.PointerType:
            pointer.pointee
        default:
            nil
        }
    }

    static func needsTeardown(_ id: Id.FIRTypeId, registry: FIR.Registry) -> Bool {
        if let classType = classType(of: id, registry: registry) {
            return classNeedsTeardown(classType, registry: registry, visited: [])
        }
        if let structType = structType(of: id, registry: registry) {
            return structNeedsTeardown(structType, registry: registry)
        }
        return false
    }

    static func structNeedsTeardown(
        _ structType: FIRType.StructType, registry: FIR.Registry
    ) -> Bool {
        structType.fields.contains { isReferenceValue($0.type, registry: registry) }
    }

    private static func classNeedsTeardown(
        _ classType: FIRType.ClassType, registry: FIR.Registry, visited: Set<Id.FIRTypeId>
    ) -> Bool {
        guard !visited.contains(classType.id) else {
            return false
        }
        var nested = visited
        nested.insert(classType.id)
        if classType.fields.contains(where: {
            registry.isReferenceType($0.type, visited: nested)
        }) {
            return true
        }
        guard let record = metadata(of: classType, registry: registry) else {
            return false
        }
        if !isNoOpDeinitializer(record, registry: registry) {
            return true
        }
        guard let superclassId = record.superclass,
              let superclassRecord = registry.metadatas[superclassId],
              let superclassType = superclassRecord.flatMapClassType(registry: registry)
        else {
            return false
        }
        return classNeedsTeardown(superclassType, registry: registry, visited: nested)
    }

    static func metadata(
        of classType: FIRType.ClassType, registry: FIR.Registry
    ) -> FIR.MetadataRecord? {
        registry.metadatas.values.first { $0.name == classType.displayText }
    }

    static func isNoOpDeinitializer(_ record: FIR.MetadataRecord, registry: FIR.Registry) -> Bool {
        guard let entry = record.vtable.first else {
            return true
        }
        return registry.functions[entry.function]?.name == FIR.noOpDeinitializerName
    }

    static func inheritedFieldCount(
        of classType: FIRType.ClassType, registry: FIR.Registry
    ) -> Int {
        guard let record = metadata(of: classType, registry: registry),
              let superclassId = record.superclass,
              let superclassRecord = registry.metadatas[superclassId],
              let superclassType = superclassRecord.flatMapClassType(registry: registry)
        else {
            return 0
        }
        return superclassType.fields.count
    }

    static func referenceFieldIndices(
        _ structType: FIRType.StructType, registry: FIR.Registry
    ) -> [Int] {
        structType.fields.enumerated().compactMap { index, field in
            isReferenceValue(field.type, registry: registry) ? index : nil
        }
    }

    static func hasReferenceFields(_ id: Id.FIRTypeId, registry: FIR.Registry) -> Bool {
        guard let type = registry.types[id] else {
            return false
        }
        if let structType = type as? FIRType.StructType {
            return !referenceFieldIndices(structType, registry: registry).isEmpty
        }
        if let classType = type as? FIRType.ClassType {
            return classType.fields.contains { isReferenceValue($0.type, registry: registry) }
        }
        return false
    }
}

private extension FIR.MetadataRecord {
    func flatMapClassType(registry: FIR.Registry) -> FIRType.ClassType? {
        registry.types.values.compactMap { $0 as? FIRType.ClassType }.first { $0.displayText == name }
    }
}
