import AppKit

@main struct Tests {
    @MainActor static func main() async {
        UserDefaults.standard.register(defaults: ["sounds": false]) // quiet, and nothing is saved
        await ambiguousTargets()
        await staleChoices()
        await answers()
        await pointer()
        await callouts()
        await corrections()
        await watching()
        await inputs()
        await displays()
        await streaming()
        await speech()
        await approvals()
        await editing()
        await recovery()
        await overlays()
        await sight()
        await aware()
        await whileSpeaking()
        await terminals()
        await shortcuts()
        await systemSettings()
        await everyday()
        await instantly()
        print(Kit.failed.isEmpty ? "\nPassed: \(Kit.checks) checks" : "\nFAILED: \(Kit.failed.count) of \(Kit.checks) checks")
        exit(Kit.failed.isEmpty ? 0 : 1)
    }
}
