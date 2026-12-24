import Foundation
import FondixCore

public enum FondixPackageDumper {
    public static func dump(_ interface: ModuleInterface) -> String {
        ModuleInterfaceDumper().dump(interface)
    }
}
