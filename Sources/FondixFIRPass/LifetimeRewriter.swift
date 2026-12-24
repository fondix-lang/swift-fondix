import SwiftBetterDiagnostic
import FondixCore

final class LifetimeRewriter: FIR.Rewriter {
    private let registry: FIR.Registry
    private let presplitDischarges: [ObjectIdentifier: [PresplitDischarge]]
    private var plan: LifetimePlan?
    private var currentFunction: FIR.Function?
    init(registry: FIR.Registry, presplitDischarges: [ObjectIdentifier: [PresplitDischarge]]) {
        self.registry = registry
        self.presplitDischarges = presplitDischarges
        super.init()
    }

    override func rewriteFunctionSignature(_ function: FIR.Function) -> Id.FIRTypeId {
        currentFunction = function
        plan = LifetimePlan(
            function: function, registry: registry,
            presplitDischarges: presplitDischarges[ObjectIdentifier(function)] ?? []
        )
        return function.ty
    }

    override func rewrite(instructions: [FIR.Instruction]) -> [FIR.Instruction] {
        let rewritten = super.rewrite(instructions: instructions)
        guard let plan else {
            return rewritten
        }
        var output: [FIR.Instruction] = []
        for (index, instruction) in rewritten.enumerated() {
            let original = index < instructions.count ? instructions[index] : instruction
            output.append(contentsOf: materialize(plan.insertions(before: original), anchor: instruction))
            output.append(instruction)
            output.append(contentsOf: materialize(plan.insertions(after: original), anchor: instruction))
        }
        return output
    }

    private func materialize(_ actions: [LifetimeAction], anchor: FIR.Instruction) -> [FIR.Instruction] {
        actions.flatMap { action -> [FIR.Instruction] in
            switch action {
            case let .Retain(value):
                [located(FIR.Retain(value: remap(value: value)), anchor: anchor)]
            case let .Release(value):
                [located(FIR.Release(value: remap(value: value)), anchor: anchor)]
            case let .Destroy(value):
                [located(FIR.Destroy(value: remap(value: value)), anchor: anchor)]
            case let .DeallocStack(value):
                [located(FIR.DeallocStack(value: remap(value: value)), anchor: anchor)]
            case let .SlotDischarge(slot, destroying):
                slotDischarge(slot: remap(value: slot), destroying: destroying, anchor: anchor)
            case let .FieldDischarge(base, structTypeId, startIndex):
                fieldDischarge(
                    base: remap(value: base), typeId: structTypeId, startIndex: startIndex,
                    visited: [], anchor: anchor
                )
            }
        }
    }

    private func slotDischarge(
        slot: FIR.Value, destroying: Bool, anchor: FIR.Instruction
    ) -> [FIR.Instruction] {
        let pointee: Id.FIRTypeId? = switch registry.types[slot.ty] {
        case let address as FIRType.AddressType:
            address.pointee
        case let pointer as FIRType.PointerType:
            pointer.pointee
        default:
            nil
        }
        guard let pointee else {
            return []
        }
        let load = FIR.Load(ptr: slot, ty: pointee, name: freshName())
        return [
            located(load, anchor: anchor),
            located(consume(destroying: destroying, value: load.result), anchor: anchor),
        ]
    }

    private func fieldDischarge(
        base: FIR.Value, typeId: Id.FIRTypeId, startIndex: Int,
        visited: Set<Id.FIRTypeId>, anchor: FIR.Instruction
    ) -> [FIR.Instruction] {
        guard !visited.contains(typeId), let type = registry.types[typeId] else {
            return []
        }
        var nested = visited
        nested.insert(typeId)
        var output: [FIR.Instruction] = []
        for (index, field) in fields(of: type).enumerated()
            where index >= startIndex && FIRFacts.isReferenceValue(field.type, registry: registry)
        {
            let element: FIR.Value
            if type is FIRType.ClassType {
                let address = FIR.ClassElementAddr(
                    registry: registry, base: base, index: index, name: freshName()
                )
                output.append(located(address, anchor: anchor))
                element = address.result
            } else {
                let address = FIR.StructElementAddr(
                    registry: registry, base: base, index: index, name: freshName()
                )
                output.append(located(address, anchor: anchor))
                element = address.result
            }
            if FIRFacts.structType(of: field.type, registry: registry) != nil,
               FIRFacts.hasReferenceFields(field.type, registry: registry)
            {
                output.append(
                    contentsOf: fieldDischarge(
                        base: element, typeId: field.type, startIndex: 0, visited: nested,
                        anchor: anchor
                    )
                )
                continue
            }
            let load = FIR.Load(ptr: element, ty: field.type, name: freshName())
            output.append(located(load, anchor: anchor))
            output.append(
                located(
                    consume(
                        destroying: FIRFacts.needsTeardown(field.type, registry: registry),
                        value: load.result
                    ),
                    anchor: anchor
                )
            )
        }
        return output
    }

    private func consume(destroying: Bool, value: FIR.Value) -> FIR.Instruction {
        destroying ? FIR.Destroy(value: value) : FIR.Release(value: value)
    }

    private func fields(of type: FIRType.FIRType) -> [(name: String, type: Id.FIRTypeId)] {
        if let structType = type as? FIRType.StructType {
            return structType.fields
        }
        if let classType = type as? FIRType.ClassType {
            return classType.fields
        }
        return []
    }

    private func located<T: FIR.Instruction>(_ instruction: T, anchor: FIR.Instruction) -> T {
        instruction.sourceRange = anchor.sourceRange
        return instruction
    }

    private func freshName() -> String {
        guard let function = currentFunction else {
            return ""
        }
        let index = function.nextValueIndex
        function.nextValueIndex += 1
        return String(index)
    }
}
