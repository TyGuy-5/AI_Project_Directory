import Foundation
import SwiftUI

extension ScriptWorkbenchPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.scriptWorkbench",
            title: "Script Workbench (Python / C / R)",
            subtitle: "Run, edit, save & debug scripts on SensorLogs",
            symbol: "chevron.left.forwardslash.chevron.right",
            accentHex: 0x1F3B85,
            category: .dataTools,
            tags: [.tools, .data],
            resources: [],
            permissions: [],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "On-device sandboxed script IDE supporting Python, C, and vectorized R subsets with real line-by-line debugging (breakpoints, Step Into/Over/Out, locals, watch expressions, call stack), inline line/histogram plotting, and full read/edit/save access to Documents/Scripts and Documents/SensorLogs.",
            hardwareSource: "Pure-Swift AST Interpreters (Python / C / R) | Dedicated Debug Thread | Sandbox File I/O",
            usageTips: "iOS blocks spawning external python3/clang/Rscript binaries on-device, so this workbench runs built-in pure-Swift interpreters covering core syntax, math, JSON/CSV I/O, statistics, and OLS lm(). Use Breakpoints mode to tap line numbers and step through code."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(ScriptWorkbenchCardView(plugin: self, compact: compact))
    }
}
