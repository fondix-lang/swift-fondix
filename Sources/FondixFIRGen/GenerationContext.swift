import SwiftBetterDiagnostic
import FondixCore

struct VirtualMethodSlot {
    let metadata: Id.FIRMetadataId
    let index: Int
}

final class GenerationContext {
    let context: Context
    let registry: FIR.Registry
    let mangler: Mangler
    let typeLower: TypeLower
    var modules: [FIR.Module] = []
    var currentModule: FIR.Module?
    var builder: FIR.Builder?
    var functionsBySymbol: [Id.SymbolId: FIR.Function] = [:]
    var globalsBySymbol: [Id.SymbolId: FIR.GlobalVariable] = [:]
    var env: [Id.SymbolId: FIR.Value] = [:]
    var modulePathStack: [Symbol.ModuleSymbol] = []
    var externContextStack: [String] = []
    var collectTypeStack: [Symbol.NominalTypeSymbol] = []
    var staticVariableSymbols: Set<Id.SymbolId> = []
    var deinitFunctions: [ObjectIdentifier: FIR.Function] = [:]
    var deinitOwners: [ObjectIdentifier: Symbol.NominalTypeSymbol] = [:]
    var sharedNoOpDeinitializers: [ObjectIdentifier: FIR.Function] = [:]
    var sharedNoOpDeinitializerByClass: [ObjectIdentifier: FIR.Function] = [:]
    var sharedNoOpDeinitializerIds: Set<Id.FIRFunctionId> = []
    var fieldDeinitializers: [ObjectIdentifier: FIR.Function] = [:]
    var classModules: [ObjectIdentifier: FIR.Module] = [:]
    var storedProperties: [Id.ASTTypeId: [StoredProperty]] = [:]
    var defaultInitializers: [ObjectIdentifier: FIR.Function] = [:]
    var existentialBoxes: [Id.SymbolId: ExistentialBox] = [:]
    var virtualMethodSlots: [Id.SymbolId: VirtualMethodSlot] = [:]

    struct ExistentialBox {
        let witnesses: [Id.FIRProtocolId: Id.FIRWitnessId]
        let concreteType: Id.FIRTypeId
        let containerType: Id.FIRTypeId
    }

    init(context: Context) {
        self.context = context
        registry = .init()
        mangler = .init(context: context)
        typeLower = .init(context: context, mangler: mangler, registry: registry)
        builder = .init(registry: registry)
    }

    func makeModule() -> FIR.Module {
        let module = FIR.Module(registry: registry)
        modules.append(module)
        currentModule = module
        return module
    }

    func sharedNoOpDeinitializer(sourceRange: SourceRange) -> FIR.Function? {
        guard let module = currentModule else {
            return nil
        }
        let key = ObjectIdentifier(module)
        if let existing = sharedNoOpDeinitializers[key] {
            return existing
        }
        let function = module.addFunction(
            name: FIR.noOpDeinitializerName, parameters: [], returnType: registry.voidType().id,
            isVariadic: false, isExtern: false, callingConvention: nil
        )
        function.sourceRange = sourceRange
        let entry = function.addBasicBlock(name: "entry")
        entry.sourceRange = sourceRange
        let returnInstruction = FIR.Return(value: nil)
        returnInstruction.sourceRange = sourceRange
        entry.instructions.append(returnInstruction)
        sharedNoOpDeinitializers[key] = function
        sharedNoOpDeinitializerIds.insert(function.id)
        return function
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

let fieldDeinitializerName = "$t_field_deinit_"

func ownedConventions(count: Int) -> [FIR.Ownership] {
    Array(repeating: FIR.Ownership.Owned, count: count)
}

func parameterConventions(selfKind: Symbol.FunctionSymbol.Kind?, count: Int) -> [FIR.Ownership] {
    (0 ..< count).map { index in
        if index == 0, let selfKind, selfKind != .Initializer {
            return FIR.Ownership.Guaranteed
        }
        return FIR.Ownership.Owned
    }
}

let deinitializerSlotName = "deinit"
