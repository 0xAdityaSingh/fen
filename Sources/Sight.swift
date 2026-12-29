import AppKit

/// When a model gets to see a picture of the window. Words come first: they're quicker, cheaper and easier to check.
/// A picture is only ever something to look at. Nothing Fen checks or asks before acting goes by one.
enum Sight: String, CaseIterable {
    case never, asked, auto
    var name: String { switch self { case .never: "Never"; case .asked: "When it asks"; case .auto: "When needed" } }
    /// Unless the user picks something else, it's as it always was: only when the model asks, and only with macOS's own permission.
    static var mode: Sight {
        get { UserDefaults.standard.string(forKey: "sight").flatMap(Sight.init) ?? .asked }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "sight") }
    }
    /// How many Fen may send by itself for one task, corrections included.
    static let budgets = [3, 6, 12]
    static var budget: Int {
        get { let n = UserDefaults.standard.integer(forKey: "sightBudget"); return budgets.contains(n) ? n : 6 }
        set { UserDefaults.standard.set(newValue, forKey: "sightBudget") }
    }
    /// And how many a model may ask for. Enough for any task, and an end for one that has lost its way.
    static let most = 40, gap = 3.0, size: CGFloat = 800, heaviest = 400_000

    /// The only moments Fen sends one by itself.
    enum Why: String { case unclear = "the step changed nothing in the window’s words", drawn = "what the window shows changed, though its words didn’t", wordless = "this app describes little of its window in words" }

    /// Whether one may go now. `since`: seconds since the last one.
    static func may(_ mode: Sight, allowed: Bool, sees: Bool, used: Int, budget: Int, since: Double) -> Bool { mode == .auto && allowed && sees && used < budget && since >= gap }
    /// What a picture costs Claude: a token for every 28 by 28 square. Other models count in their own way.
    static func tokens(_ width: Int, _ height: Int) -> Int { (width + 27) / 28 * ((height + 27) / 28) }
}
