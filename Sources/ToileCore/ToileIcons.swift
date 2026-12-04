import Foundation

/// Toile's own drawn icons: garments, accessories and sewing tools, in the same flat,
/// coloured style as the section icons. Each one is an image set named here, in the
/// app's asset catalogue.
public struct ToileIcon: Identifiable, Hashable, Sendable {
    public enum Group: String, CaseIterable, Sendable {
        case garments = "Garments"
        case accessories = "Accessories"
        case tools = "Tools"
    }

    /// The image set's name, such as "icon.garment.pants".
    public let name: String
    public let title: String
    public let group: Group
    /// Other words a person might search for: "pants" also answers to trousers.
    public let keywords: [String]

    public var id: String { name }

    public init(_ name: String, _ title: String, _ group: Group, _ keywords: [String]) {
        self.name = name
        self.title = title
        self.group = group
        self.keywords = keywords
    }

    /// Whether a search term finds it, by title, keyword or name.
    public func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return true }
        return title.lowercased().contains(q)
            || keywords.contains { $0.lowercased().contains(q) }
            || name.lowercased().contains(q)
    }
}

public enum ToileIcons {
    /// Names of drawn icons start with this; anything else is an SF Symbol.
    public static let prefix = "icon."

    /// Whether an icon name is one of these drawings rather than an SF Symbol.
    public static func isDrawn(_ name: String) -> Bool { name.hasPrefix(prefix) }

    public static func icon(named name: String) -> ToileIcon? { all.first { $0.name == name } }

    public static func search(_ query: String) -> [ToileIcon] { all.filter { $0.matches(query) } }

    public static let all: [ToileIcon] = [
        ToileIcon("icon.garment.pants", "Pants", .garments, ["trousers", "slacks", "chinos", "bottoms"]),
        ToileIcon("icon.garment.jeans", "Jeans", .garments, ["denim", "five pocket", "trousers"]),
        ToileIcon("icon.garment.shorts", "Shorts", .garments, ["bermuda", "hot pants", "bottoms"]),
        ToileIcon("icon.garment.skirt", "Skirt", .garments, ["a-line", "midi", "mini", "maxi"]),
        ToileIcon("icon.garment.pencil-skirt", "Pencil Skirt", .garments, ["straight skirt", "fitted skirt", "tube skirt"]),
        ToileIcon("icon.garment.pleated-skirt", "Pleated Skirt", .garments, ["kilt", "tennis skirt", "pleats"]),
        ToileIcon("icon.garment.dress", "Dress", .garments, ["frock", "sundress", "shift"]),
        ToileIcon("icon.garment.gown", "Evening Gown", .garments, ["ball gown", "formal", "prom", "wedding dress", "bridal"]),
        ToileIcon("icon.garment.shirt", "Shirt", .garments, ["button down", "dress shirt", "oxford", "collar"]),
        ToileIcon("icon.garment.tshirt", "T-Shirt", .garments, ["tee", "top", "jersey"]),
        ToileIcon("icon.garment.blouse", "Blouse", .garments, ["top", "ruffle", "peasant top"]),
        ToileIcon("icon.garment.tank-top", "Tank Top", .garments, ["vest top", "sleeveless", "camisole", "singlet"]),
        ToileIcon("icon.garment.polo", "Polo Shirt", .garments, ["polo", "golf shirt", "pique"]),
        ToileIcon("icon.garment.jacket", "Jacket", .garments, ["bomber", "outerwear", "zip jacket"]),
        ToileIcon("icon.garment.denim-jacket", "Denim Jacket", .garments, ["jean jacket", "trucker jacket"]),
        ToileIcon("icon.garment.coat", "Coat", .garments, ["trench", "overcoat", "outerwear", "peacoat"]),
        ToileIcon("icon.garment.blazer", "Blazer", .garments, ["sport coat", "suit jacket", "tailored jacket"]),
        ToileIcon("icon.garment.vest", "Vest", .garments, ["waistcoat", "gilet", "sleeveless jacket"]),
        ToileIcon("icon.garment.hoodie", "Hoodie", .garments, ["sweatshirt", "hooded", "pullover"]),
        ToileIcon("icon.garment.sweater", "Sweater", .garments, ["jumper", "knit", "pullover", "knitwear"]),
        ToileIcon("icon.garment.cardigan", "Cardigan", .garments, ["knit jacket", "button sweater"]),
        ToileIcon("icon.garment.jumpsuit", "Jumpsuit", .garments, ["romper", "playsuit", "boiler suit", "coveralls"]),
        ToileIcon("icon.garment.overalls", "Overalls", .garments, ["dungarees", "bib overalls", "salopettes"]),
        ToileIcon("icon.garment.suit", "Suit", .garments, ["tuxedo", "two piece", "formal", "menswear"]),
        ToileIcon("icon.garment.lingerie", "Lingerie", .garments, ["bra", "underwear", "bralette", "intimates", "corsetry"]),
        ToileIcon("icon.garment.swimsuit", "Swimsuit", .garments, ["swimwear", "bathing suit", "one piece", "maillot", "beachwear"]),
        ToileIcon("icon.garment.bikini", "Bikini", .garments, ["two piece", "swimwear", "beachwear"]),
        ToileIcon("icon.garment.kimono", "Kimono", .garments, ["robe", "wrap", "dressing gown", "yukata"]),
        ToileIcon("icon.garment.cape", "Cape", .garments, ["cloak", "poncho", "capelet", "shawl"]),
        ToileIcon("icon.garment.leggings", "Leggings", .garments, ["tights", "yoga pants", "joggers"]),
        ToileIcon("icon.garment.onesie", "Baby Onesie", .garments, ["babygrow", "bodysuit", "baby", "childrenswear"]),
        ToileIcon("icon.accessory.handbag", "Handbag", .accessories, ["bag", "purse", "satchel", "tote"]),
        ToileIcon("icon.accessory.tote", "Tote Bag", .accessories, ["shopper", "canvas bag", "bag"]),
        ToileIcon("icon.accessory.clutch", "Clutch", .accessories, ["evening bag", "envelope bag", "purse"]),
        ToileIcon("icon.accessory.backpack", "Backpack", .accessories, ["rucksack", "bag", "school bag"]),
        ToileIcon("icon.accessory.hat", "Hat", .accessories, ["fedora", "trilby", "panama", "brim"]),
        ToileIcon("icon.accessory.sun-hat", "Sun Hat", .accessories, ["straw hat", "wide brim", "beach hat"]),
        ToileIcon("icon.accessory.cap", "Cap", .accessories, ["baseball cap", "snapback", "hat"]),
        ToileIcon("icon.accessory.beanie", "Beanie", .accessories, ["knit hat", "toque", "winter hat"]),
        ToileIcon("icon.accessory.belt", "Belt", .accessories, ["waist belt", "buckle", "leather belt"]),
        ToileIcon("icon.accessory.scarf", "Scarf", .accessories, ["shawl", "muffler", "wrap", "stole"]),
        ToileIcon("icon.accessory.tie", "Tie", .accessories, ["necktie", "cravat"]),
        ToileIcon("icon.accessory.bow-tie", "Bow Tie", .accessories, ["bowtie", "dicky bow", "black tie"]),
        ToileIcon("icon.accessory.gloves", "Gloves", .accessories, ["mittens", "leather gloves"]),
        ToileIcon("icon.accessory.heels", "Heels", .accessories, ["shoes", "pumps", "stilettos", "court shoes"]),
        ToileIcon("icon.accessory.boots", "Boots", .accessories, ["ankle boots", "chelsea", "knee boots"]),
        ToileIcon("icon.accessory.sneakers", "Sneakers", .accessories, ["trainers", "running shoes", "kicks"]),
        ToileIcon("icon.accessory.loafers", "Loafers", .accessories, ["moccasins", "flats", "slip-on", "shoes"]),
        ToileIcon("icon.accessory.socks", "Socks", .accessories, ["stockings", "hosiery"]),
        ToileIcon("icon.accessory.necklace", "Necklace", .accessories, ["jewellery", "jewelry", "pendant", "chain"]),
        ToileIcon("icon.accessory.ring", "Ring", .accessories, ["jewellery", "jewelry", "engagement", "wedding band"]),
        ToileIcon("icon.accessory.earrings", "Earrings", .accessories, ["jewellery", "jewelry", "studs", "hoops"]),
        ToileIcon("icon.accessory.watch", "Watch", .accessories, ["wristwatch", "timepiece"]),
        ToileIcon("icon.accessory.sunglasses", "Sunglasses", .accessories, ["glasses", "shades", "eyewear", "spectacles"]),
        ToileIcon("icon.accessory.umbrella", "Umbrella", .accessories, ["parasol", "rain"]),
        ToileIcon("icon.accessory.brooch", "Brooch", .accessories, ["pin", "badge", "jewellery", "jewelry"]),
        ToileIcon("icon.tool.scissors", "Scissors", .tools, ["shears", "fabric scissors", "cut", "cutting"]),
        ToileIcon("icon.tool.pinking-shears", "Pinking Shears", .tools, ["zigzag scissors", "pinking", "shears"]),
        ToileIcon("icon.tool.rotary-cutter", "Rotary Cutter", .tools, ["cutter", "rotary blade", "quilting"]),
        ToileIcon("icon.tool.pins", "Pins", .tools, ["straight pins", "dressmaker pins", "pinning"]),
        ToileIcon("icon.tool.pincushion", "Pincushion", .tools, ["tomato", "pin cushion"]),
        ToileIcon("icon.tool.needle-thread", "Needle and Thread", .tools, ["needle", "hand sewing", "thread", "stitch"]),
        ToileIcon("icon.tool.safety-pin", "Safety Pin", .tools, ["pin", "nappy pin"]),
        ToileIcon("icon.tool.sewing-machine", "Sewing Machine", .tools, ["machine", "stitching", "domestic machine"]),
        ToileIcon("icon.tool.serger", "Serger", .tools, ["overlocker", "overlock", "coverstitch"]),
        ToileIcon("icon.tool.tape-measure", "Tape Measure", .tools, ["measuring tape", "tape", "measurements", "measure"]),
        ToileIcon("icon.tool.ruler", "Ruler", .tools, ["straight edge", "pattern ruler", "measuring"]),
        ToileIcon("icon.tool.french-curve", "French Curve", .tools, ["curve ruler", "hip curve", "armhole curve", "drafting"]),
        ToileIcon("icon.tool.set-square", "Set Square", .tools, ["triangle ruler", "L square", "tailors square", "drafting"]),
        ToileIcon("icon.tool.chalk", "Tailor's Chalk", .tools, ["chalk", "marking", "marker", "fabric marker"]),
        ToileIcon("icon.tool.seam-ripper", "Seam Ripper", .tools, ["unpicker", "stitch ripper", "quick unpick"]),
        ToileIcon("icon.tool.thimble", "Thimble", .tools, ["finger guard"]),
        ToileIcon("icon.tool.iron", "Iron", .tools, ["pressing", "steam iron", "press"]),
        ToileIcon("icon.tool.dress-form", "Dress Form", .tools, ["mannequin", "dummy", "tailor's dummy", "bust form", "croquis"]),
        ToileIcon("icon.tool.pattern-paper", "Pattern Paper", .tools, ["pattern", "sloper", "block", "tissue paper", "drafting"]),
        ToileIcon("icon.tool.buttons", "Buttons", .tools, ["button", "fastener", "notions"]),
        ToileIcon("icon.tool.zipper", "Zipper", .tools, ["zip", "fastener", "closure", "notions"]),
        ToileIcon("icon.tool.spool", "Spool of Thread", .tools, ["thread", "cotton reel", "spool", "bobbin"]),
        ToileIcon("icon.tool.bobbin", "Bobbin", .tools, ["bobbin case", "lower thread"]),
        ToileIcon("icon.tool.fabric-bolt", "Fabric Bolt", .tools, ["bolt", "fabric", "yardage", "roll", "textile"]),
        ToileIcon("icon.tool.fabric-swatch", "Fabric Swatch", .tools, ["swatch", "fabric sample", "textile", "cloth"]),
        ToileIcon("icon.tool.hanger", "Hanger", .tools, ["clothes hanger", "coat hanger"]),
        ToileIcon("icon.tool.hook-eye", "Hook and Eye", .tools, ["hooks", "fasteners", "notions"]),
        ToileIcon("icon.tool.snaps", "Snap Fasteners", .tools, ["press studs", "poppers", "snaps", "notions"]),
        ToileIcon("icon.tool.embroidery-hoop", "Embroidery Hoop", .tools, ["hoop", "embroidery", "needlework", "cross stitch"]),
        ToileIcon("icon.tool.yarn", "Yarn", .tools, ["wool", "knitting", "ball of yarn", "crochet"]),
        ToileIcon("icon.tool.knitting-needles", "Knitting Needles", .tools, ["knitting", "needles", "knit"]),
        ToileIcon("icon.tool.awl", "Awl", .tools, ["stiletto", "punch", "leather tool"]),
        ToileIcon("icon.tool.pressing-ham", "Pressing Ham", .tools, ["tailor's ham", "ham", "pressing"]),
        ToileIcon("icon.tool.pattern-weight", "Pattern Weights", .tools, ["weights", "pattern weight", "holding"]),
        ToileIcon("icon.tool.measuring-gauge", "Seam Gauge", .tools, ["sewing gauge", "hem gauge", "measure"]),
    ]
}
