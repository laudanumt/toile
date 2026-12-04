import Foundation
import SwiftData

/// One step of a sewing order: "Sew the darts", with an optional tip, ticked off
/// when it is done.
public struct SewingStep: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var id: UUID = UUID()
    public var title: String
    public var note: String?
    public var done: Bool = false

    public init(_ title: String, note: String? = nil, done: Bool = false) {
        self.title = title
        self.note = note
        self.done = done
    }
}

/// A garment being sewn, step by step in construction order, or, when
/// `isTemplate` is set, an order of your own kept to start garments from.
///
/// The steps are one encoded list rather than records of their own, so a whole
/// garment syncs through iCloud as a single change and its order can never come
/// apart between devices.
@Model
public final class SewingOrder {
    public var id: UUID = UUID()
    public var name: String = ""
    /// What kind of garment: "Pants", "Shirt". Shown under the name.
    public var garment: String = ""
    /// An SF Symbol for the garment.
    public var symbol: String = "scissors"
    public var stepsData: Data?
    /// An order of your own to start from, not a garment in progress.
    public var isTemplate: Bool = false
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    public var finishedAt: Date?
    public var deletedAt: Date?

    public init(name: String, garment: String, symbol: String, steps: [SewingStep],
                isTemplate: Bool = false) {
        self.id = UUID()
        self.name = name
        self.garment = garment
        self.symbol = symbol
        self.isTemplate = isTemplate
        self.createdAt = Date()
        self.updatedAt = Date()
        self.stepsData = SewingOrder.encode(steps)
    }

    /// The steps in order. Setting them stores them straight back and keeps
    /// `finishedAt` true to whether every step is ticked.
    public var steps: [SewingStep] {
        get { stepsData.flatMap { try? JSONDecoder().decode([SewingStep].self, from: $0) } ?? [] }
        set {
            stepsData = SewingOrder.encode(newValue)
            updatedAt = Date()
            guard !isTemplate else { return }
            let complete = !newValue.isEmpty && newValue.allSatisfy(\.done)
            if complete, finishedAt == nil { finishedAt = Date() }
            if !complete { finishedAt = nil }
        }
    }

    public var doneCount: Int { steps.filter(\.done).count }
    public var isFinished: Bool { finishedAt != nil }
    /// The first step not yet done: where to pick up.
    public var nextStep: SewingStep? { steps.first { !$0.done } }

    /// "4 of 12 done", or "Done" once every step is ticked.
    public var progressText: String {
        let all = steps
        if !all.isEmpty && all.allSatisfy(\.done) { return "Done" }
        return "\(all.filter(\.done).count) of \(all.count) done"
    }

    /// Words a search should find: the name, the garment, every step.
    public var searchText: String {
        ([name, garment] + steps.flatMap { [$0.title, $0.note ?? ""] }).joined(separator: " ")
    }

    /// A fresh garment from this order: same steps, none ticked.
    public func startGarment(named name: String? = nil) -> SewingOrder {
        SewingOrder(name: name ?? self.name, garment: garment, symbol: symbol,
                    steps: steps.map { SewingStep($0.title, note: $0.note) })
    }

    /// This garment's steps kept as an order of your own to start others from.
    public func savedAsOrder(named name: String) -> SewingOrder {
        SewingOrder(name: name, garment: garment, symbol: symbol,
                    steps: steps.map { SewingStep($0.title, note: $0.note) }, isTemplate: true)
    }

    static func encode(_ steps: [SewingStep]) -> Data? { try? JSONEncoder().encode(steps) }
}

extension SewingOrder: Trashable {}

/// A construction order that comes with the app. Starting one makes a garment of
/// your own, which you can then reorder and change freely; these stay as they are.
public struct BuiltInSewingOrder: Identifiable, Hashable, Sendable {
    public var id: String { garment }
    public let garment: String
    public let symbol: String
    public let steps: [SewingStep]

    public func start(named name: String? = nil) -> SewingOrder {
        SewingOrder(name: name ?? garment, garment: garment, symbol: symbol,
                    steps: steps.map { SewingStep($0.title, note: $0.note) })
    }

    /// The usual order for each garment: everything that is easier flat is done
    /// before the garment is closed into a tube, and the hem comes last.
    public static let all: [BuiltInSewingOrder] = [pants, skirt, shirt, dress, jacket, tee]

    static func s(_ title: String, _ note: String? = nil) -> SewingStep { SewingStep(title, note: note) }

    public static let pants = BuiltInSewingOrder(garment: "Pants", symbol: "figure.walk", steps: [
        s("Cut and mark all pieces", "Notches, darts, pocket and fly placement"),
        s("Fuse interfacing", "Waistband and fly facing"),
        s("Finish raw edges", "Serge or zigzag side seams, inseams and crotch"),
        s("Sew back darts", "Press toward the centre back"),
        s("Make back pockets"),
        s("Make front pockets", "Attach facing and pocket bag, understitch, baste at side and waist"),
        s("Sew the fly zip", "Front crotch to the fly mark, then zip and fly shield"),
        s("Sew the back crotch seam"),
        s("Sew the side seams", "Press open"),
        s("Sew the inseam", "In one go, crotch to crotch"),
        s("Make and attach belt loops", "Baste at the waist"),
        s("Attach the waistband"),
        s("Buttonhole and button on the waistband"),
        s("Hem the legs"),
        s("Final press"),
    ])

    public static let skirt = BuiltInSewingOrder(garment: "Skirt", symbol: "triangle", steps: [
        s("Cut and mark all pieces"),
        s("Fuse interfacing", "Waistband or facing"),
        s("Finish raw edges"),
        s("Sew darts"),
        s("Make pockets", "If the pattern has them"),
        s("Sew the centre back seam", "Up to the zip mark"),
        s("Insert the zip", "Invisible or lapped"),
        s("Sew the side seams", "Press open"),
        s("Attach the waistband or facing"),
        s("Hook and eye or button"),
        s("Hem"),
        s("Final press"),
    ])

    public static let shirt = BuiltInSewingOrder(garment: "Shirt", symbol: "tshirt", steps: [
        s("Cut and mark all pieces"),
        s("Fuse interfacing", "Collar, stand, cuffs, button band"),
        s("Make the front button band or placket"),
        s("Make the chest pocket"),
        s("Attach the yoke", "Burrito method to enclose the seams"),
        s("Sew the shoulder seams"),
        s("Make the collar and stand"),
        s("Attach the collar"),
        s("Make the sleeve plackets"),
        s("Set in the sleeves", "Flat, before the side seams"),
        s("Sew side and underarm seams", "In one go, flat-felled or French"),
        s("Make and attach the cuffs"),
        s("Hem"),
        s("Buttonholes and buttons"),
        s("Final press"),
    ])

    public static let dress = BuiltInSewingOrder(garment: "Dress", symbol: "figure.stand.dress", steps: [
        s("Cut and mark all pieces"),
        s("Fuse interfacing", "Facings, zip seam allowance"),
        s("Finish raw edges"),
        s("Sew bodice darts"),
        s("Sew bodice shoulder seams"),
        s("Sew skirt darts or pleats"),
        s("Make pockets", "In the skirt side seams"),
        s("Join bodice to skirt at the waist"),
        s("Insert the invisible zip", "Match the waist seam across the zip"),
        s("Sew the centre back seam below the zip"),
        s("Sew the side seams"),
        s("Finish the neckline", "Facing, binding or lining"),
        s("Set in sleeves or finish armholes"),
        s("Hem the sleeves"),
        s("Hem the dress", "Let it hang a day first if cut on the bias"),
        s("Final press"),
    ])

    public static let jacket = BuiltInSewingOrder(garment: "Jacket", symbol: "person.crop.rectangle", steps: [
        s("Cut and mark shell, lining and interfacing"),
        s("Fuse interfacing", "Fronts, facings, collar, hems"),
        s("Sew front darts and panels"),
        s("Make the pockets", "Welt or patch"),
        s("Sew the back seam and back darts"),
        s("Sew the shoulder seams"),
        s("Sew the side seams"),
        s("Tape the roll line and add shoulder pads"),
        s("Make the undercollar and attach"),
        s("Make the sleeves and set them in", "Ease the cap, check the pitch"),
        s("Make up the lining", "Facings, back pleat, sleeves"),
        s("Attach facings and upper collar to the lining"),
        s("Bag the lining", "Sew to the shell, leave a gap in a sleeve lining"),
        s("Turn and press the edges"),
        s("Close the gap and finish hems"),
        s("Buttonholes and buttons"),
        s("Final press"),
    ])

    public static let tee = BuiltInSewingOrder(garment: "T-shirt", symbol: "tshirt.fill", steps: [
        s("Cut and mark all pieces", "Mind the stretch direction"),
        s("Stabilise the shoulders", "Clear elastic or stay tape"),
        s("Sew the shoulder seams"),
        s("Attach the neckband", "Stretch the band, not the neckline"),
        s("Set in the sleeves flat"),
        s("Sew side and underarm seams", "In one go"),
        s("Hem the sleeves", "Twin needle or coverstitch"),
        s("Hem the body"),
        s("Final press"),
    ])
}
