import FondixCore

public final class FIRGen {
    private let gen: GenerationContext
    private let collector: TypeCollector
    private let functionCollector: FunctionCollector
    private let witnessCollector: WitnessCollector
    private let vtableCollector: VTableCollector
    private let emitter: FIREmitter

    public init(context: Context) {
        gen = .init(context: context)
        collector = .init(context: context)
        functionCollector = .init(context: context, gen: gen)
        witnessCollector = .init(context: context, gen: gen)
        vtableCollector = .init(context: context, gen: gen)
        emitter = .init(context: context, gen: gen)
    }

    public func generate(_ program: AST.Program) -> FIR.Module {
        generateAll([program])[0]
    }

    public func generateAll(_ programs: [AST.Program]) -> [FIR.Module] {
        for program in programs {
            collector.collect(program)
        }
        gen.typeLower.setStoredProperties(collector.storedProperties)
        gen.storedProperties = collector.storedProperties
        gen.typeLower.setEnumCases(collector.enumCases)
        let modules: [FIR.Module] = programs.map {
            let module = gen.makeModule()
            functionCollector.collect(in: $0)
            return module
        }
        witnessCollector.collect()
        vtableCollector.collect()
        for (index, program) in programs.enumerated() {
            gen.currentModule = modules[index]
            gen.env = [:]
            gen.modulePathStack = []
            gen.externContextStack = []
            gen.collectTypeStack = []
            gen.typeLower.setModulePath([])
            emitter.visitProgram(program)
        }
        return modules
    }
}
