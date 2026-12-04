import Foundation

/// A collection's looks, each at its own stage, from first idea to final garment.
public struct LooksBoard: Codable, Equatable, Sendable {

    public enum Stage: String, Codable, CaseIterable, Sendable, Identifiable {
        case idea, sketch, pattern, toile, sample, final

        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .idea: return "Idea"
            case .sketch: return "Sketch"
            case .pattern: return "Pattern"
            case .toile: return "Toile"
            case .sample: return "Sample"
            case .final: return "Final"
            }
        }
        public var symbol: String {
            switch self {
            case .idea: return "lightbulb"
            case .sketch: return "pencil.and.scribble"
            case .pattern: return "ruler"
            case .toile: return "scissors"
            case .sample: return "tshirt"
            case .final: return "checkmark.seal"
            }
        }
        /// RGB, so the core stays free of any UI framework.
        public var rgb: (Double, Double, Double) {
            switch self {
            case .idea: return (0.60, 0.60, 0.62)
            case .sketch: return (0.30, 0.55, 0.92)
            case .pattern: return (0.55, 0.40, 0.85)
            case .toile: return (0.90, 0.60, 0.15)
            case .sample: return (0.90, 0.40, 0.55)
            case .final: return (0.20, 0.65, 0.40)
            }
        }
    }

    public struct Look: Codable, Equatable, Sendable, Identifiable {
        public var id: UUID = UUID()
        public var name: String
        public var pictureAssetID: UUID?
        public var stage: Stage = .idea
        public var notes: String = ""

        public init(name: String, pictureAssetID: UUID? = nil, stage: Stage = .idea, notes: String = "") {
            self.name = name
            self.pictureAssetID = pictureAssetID
            self.stage = stage
            self.notes = notes
        }
    }

    public var looks: [Look]

    public init(looks: [Look] = []) { self.looks = looks }

    /// `count` empty looks, named Look 1, Look 2…
    public init(emptyLooks count: Int) {
        looks = (1...max(count, 1)).map { Look(name: "Look \($0)") }
    }

    /// The next look, named after the highest "Look n" so far.
    public mutating func addLook() {
        let numbers = looks.compactMap { look -> Int? in
            guard look.name.hasPrefix("Look ") else { return nil }
            return Int(look.name.dropFirst(5))
        }
        let next = max(numbers.max() ?? 0, looks.count) + 1
        looks.append(Look(name: "Look \(next)"))
    }

    public mutating func move(_ id: UUID, by offset: Int) {
        guard let i = looks.firstIndex(where: { $0.id == id }) else { return }
        let j = i + offset
        guard looks.indices.contains(j) else { return }
        looks.swapAt(i, j)
    }

    public mutating func duplicate(_ id: UUID) {
        guard let i = looks.firstIndex(where: { $0.id == id }) else { return }
        var copy = looks[i]
        copy.id = UUID()
        copy.name += " copy"
        looks.insert(copy, at: i + 1)
    }

    public mutating func delete(_ id: UUID) { looks.removeAll { $0.id == id } }

    /// "2 sketch · 3 toile · 1 final", in stage order, leaving out empty stages.
    public var summary: String {
        let parts = Stage.allCases.compactMap { stage -> String? in
            let n = looks.filter { $0.stage == stage }.count
            return n == 0 ? nil : "\(n) \(stage.title.lowercased())"
        }
        return parts.isEmpty ? "No looks yet" : parts.joined(separator: " \u{00B7} ")
    }

    /// One line per look, for copying into other apps and for search.
    public var plainText: String {
        looks.map { look in
            let base = "\(look.name) \u{2013} \(look.stage.title)"
            return look.notes.isEmpty ? base : "\(base): \(look.notes)"
        }.joined(separator: "\n")
    }

    public func encoded() -> Data? { try? JSONEncoder().encode(self) }
    public static func decode(_ data: Data) -> LooksBoard? { try? JSONDecoder().decode(LooksBoard.self, from: data) }
}
