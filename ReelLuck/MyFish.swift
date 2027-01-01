import ReelLuckEngine
import SwiftUI

struct FishArt: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var target: String
    var pixels: [UInt8]
    var on = true

    static let side = 16
    static let blank = [UInt8](repeating: 0, count: side * side)
    static let palette: [(CGFloat, CGFloat, CGFloat)] = [
        (0, 0, 0), (0.10, 0.09, 0.18), (0.98, 0.97, 0.92), (0.86, 0.22, 0.24), (0.95, 0.55, 0.62), (0.98, 0.58, 0.16),
        (0.78, 0.36, 0.10), (0.99, 0.84, 0.25), (0.36, 0.68, 0.30), (0.13, 0.60, 0.62), (0.42, 0.74, 0.95),
        (0.20, 0.38, 0.80), (0.55, 0.34, 0.74), (0.50, 0.33, 0.20), (0.55, 0.58, 0.62), (0.02, 0.02, 0.05)
    ]
    static let shape: [UInt8] = {
        let rows: [String] = [
            "................",
            "................",
            "................",
            "......oooo......",
            ".....offffo...o.",
            "....oooooooo.ofo",
            "...obbbbbbbboffo",
            "..obwebbbbbbbfo.",
            "..obbbbbbbbbbfo.",
            "...obbbbbbbboffo",
            "....oooooooo.ofo",
            "......offo....o.",
            ".......oo.......",
            "................",
            "................",
            "................"
        ]
        let ink: [Character: UInt8] = ["o": 1, "w": 2, "e": 1, "b": 5, "f": 6]
        var out: [UInt8] = []
        for row in rows {
            for letter in row { out.append(ink[letter] ?? 0) }
        }
        return out
    }()

    static func color(_ index: UInt8) -> Color {
        let c = palette[Int(index)]
        return Color(red: c.0, green: c.1, blue: c.2)
    }

    static func targets() -> [String] {
        let all = Book.pieces.flatMap { $0 }.filter { Catalog.rules?.symbol($0)?.effect == .fish }
        let caught = Meta().caught
        var listed = Set<String>()
        return Array((all.filter { caught.contains($0) } + all).filter { listed.insert($0).inserted }.prefix(40))
    }

    func image() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let cell: CGFloat = 12
        let size = CGSize(width: cell * CGFloat(Self.side), height: cell * CGFloat(Self.side))
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            for (i, p) in pixels.enumerated() where p > 0 && Int(p) < Self.palette.count {
                let c = Self.palette[Int(p)]
                context.cgContext.setFillColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
                context.cgContext.fill(CGRect(x: CGFloat(i % Self.side) * cell, y: CGFloat(i / Self.side) * cell,
                                              width: cell, height: cell))
            }
        }
    }


    static let prefix = "RLFISH:"
    var shareCode: String {
        let hex: String = pixels.map { String($0, radix: 16) }.joined()
        return Self.prefix + Data("\(target)|\(name)|\(hex)".utf8).base64EncodedString()
    }
    var message: String {
        "\(loc("I painted a fish for PondQuest! Copy this message, then tap Paste in the game.")) \(Viral.hashtag)\n\(shareCode)\n\(Viral.storeURL)"
    }
}

extension FishArt {
    init?(shareText: String) {
        guard let start = shareText.range(of: Self.prefix) else { return nil }
        let code = shareText[start.upperBound...].prefix { $0.isLetter || $0.isNumber || "+/=".contains($0) }
        guard let data = Data(base64Encoded: String(code)), let payload = String(data: data, encoding: .utf8) else { return nil }
        let parts = payload.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3, parts[2].count == Self.side * Self.side,
              Catalog.rules?.symbol(parts[0])?.effect == .fish else { return nil }
        let pixels = parts[2].compactMap { UInt8(String($0), radix: 16) }
        guard pixels.count == Self.side * Self.side else { return nil }
        self.init(name: String(parts[1].prefix(12)), target: parts[0], pixels: pixels)
    }
}

enum Skins {
    private static var images: [String: UIImage]?

    static func image(for kind: String) -> UIImage? {
        if images == nil { reload(Meta().art) }
        return images?[kind]
    }

    static func reload(_ art: [FishArt]) {
        images = Dictionary(art.filter(\.on).map { ($0.target, $0.image()) }, uniquingKeysWith: { first, _ in first })
    }
}

struct FishCard: View {
    let art: FishArt

    var body: some View {
        VStack(spacing: 12) {
            Text(art.name).font(Art.pixel(22)).foregroundStyle(.yellow)
            Image(uiImage: art.image()).interpolation(.none).resizable().frame(width: 192, height: 192)
                .background(Art.paper)
            Text(loc("I painted this fish.")).font(Art.pixel(14)).foregroundStyle(Art.paper)
            StoreQR()
            Text(verbatim: "PondQuest " + Viral.hashtag).font(Art.pixel(14)).foregroundStyle(Art.paper)
        }
        .padding(24).frame(width: 300)
        .background(Art.dusk)
    }
}

struct MyFishList: View {
    @Environment(\.dismiss) var dismiss
    @State var list = Meta().art
    @State var editing: FishArt?

    var body: some View {
        ZStack {
            Art.wood.ignoresSafeArea()
            VStack(spacing: 10) {
                Text(loc("MY FISH")).font(Art.pixel(22)).foregroundStyle(Art.paper)
                WoodButton(title: loc("Draw a fish"), big: true, gold: true) {
                    editing = FishArt(name: "", target: FishArt.targets().first ?? "carp", pixels: FishArt.blank)
                }
                .accessibilityIdentifier("art.new")
                ScrollView {
                    LazyVStack(spacing: 8) { ForEach(list) { row($0) } }
                }
                WoodButton(title: loc("Close")) { dismiss() }.accessibilityIdentifier("art.close")
            }
            .padding(18)
        }
        .sheet(item: $editing, onDismiss: { list = Meta().art }) { FishPainter(art: $0) }
    }

    private func row(_ art: FishArt) -> some View {
        HStack(spacing: 6) {
            Button { editing = art } label: {
                HStack(spacing: 10) {
                    Image(uiImage: art.image()).interpolation(.none).resizable().frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(art.name).font(Art.pixel(15)).lineLimit(1)
                        Text(locf("Looks like: %@", Catalog.name(art.target))).font(.system(size: 12, weight: .semibold))
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("art.row")
            Button {
                var changed = art
                changed.on.toggle()
                Meta().keepArt(changed)
                list = Meta().art
            } label: { icon(art.on ? "checkmark.circle.fill" : "circle") }
                .accessibilityLabel(loc("Use this look"))
            share(art)
            Button {
                Meta().art = Meta().art.filter { $0.id != art.id }
                list = Meta().art
            } label: { icon("xmark") }
                .accessibilityLabel(loc("Delete")).accessibilityIdentifier("art.delete")
        }
        .foregroundStyle(.black).padding(10).background(Art.paper)
    }

    @MainActor private func render(_ art: FishArt) -> Image? {
        let renderer = ImageRenderer(content: FishCard(art: art))
        renderer.scale = 3
        return renderer.uiImage.map { Image(uiImage: $0) }
    }

    @MainActor @ViewBuilder private func share(_ art: FishArt) -> some View {
        if let picture = render(art) {
            ShareLink(item: picture, message: Text(art.message), preview: SharePreview(art.name, image: picture)) {
                icon("square.and.arrow.up")
            }
            .accessibilityLabel(loc("Share"))
        }
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 19, weight: .bold)).frame(width: 38, height: 44)
    }
}

struct FishPainter: View {
    @Environment(\.dismiss) var dismiss
    @State var art: FishArt
    @State var color: UInt8 = 5

    var body: some View {
        ZStack {
            Art.wood.ignoresSafeArea()
            VStack(spacing: 10) {
                Text(loc("Paint your fish")).font(Art.pixel(19)).foregroundStyle(Art.paper)
                canvas
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 8), spacing: 6) {
                    ForEach(0..<FishArt.palette.count, id: \.self) { n in swatch(UInt8(n)) }
                }
                HStack(spacing: 10) {
                    WoodButton(title: loc("Fish shape")) { art.pixels = FishArt.shape }.accessibilityIdentifier("art.template")
                    WoodButton(title: loc("Clear")) { art.pixels = FishArt.blank }
                }
                TextField(loc("Name it"), text: $art.name).font(Art.pixel(16))
                    .padding(9).background(Art.paper).foregroundStyle(.black)
                    .accessibilityIdentifier("art.name")
                Text(loc("Which fish should look like this?")).font(Art.pixel(12)).foregroundStyle(Art.paper)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 6) {
                        ForEach(FishArt.targets(), id: \.self) { id in
                            Button { art.target = id } label: {
                                SymbolIcon(kind: id, size: 40).padding(4)
                                    .background(art.target == id ? Color.yellow : Art.paper)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(height: 50)
                HStack(spacing: 10) {
                    WoodButton(title: loc("Close")) { dismiss() }.accessibilityIdentifier("art.cancel")
                    WoodButton(title: loc("Save"), gold: true) { save() }
                        .disabled(art.pixels == FishArt.blank)
                        .accessibilityIdentifier("art.save")
                }
            }
            .padding(16)
        }
    }

    private var canvas: some View {
        GeometryReader { geometry in
            let cell = geometry.size.width / CGFloat(FishArt.side)
            Canvas { context, _ in
                for (i, p) in art.pixels.enumerated() {
                    let x = i % FishArt.side, y = i / FishArt.side
                    let checker = (x + y) % 2 == 0 ? Color.white : Color(white: 0.9)
                    context.fill(Path(CGRect(x: CGFloat(x) * cell, y: CGFloat(y) * cell, width: cell, height: cell)),
                                 with: .color(p > 0 ? FishArt.color(p) : checker))
                }
            }
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                let x = Int(value.location.x / cell), y = Int(value.location.y / cell)
                guard value.location.x >= 0, value.location.y >= 0, x < FishArt.side, y < FishArt.side else { return }
                art.pixels[y * FishArt.side + x] = color
            })
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 300, maxHeight: 300)
        .accessibilityElement()
        .accessibilityLabel(loc("Paint your fish"))
        .accessibilityIdentifier("art.canvas")
    }

    private func swatch(_ n: UInt8) -> some View {
        Button { color = n } label: {
            ZStack {
                Rectangle().fill(n == 0 ? Art.paper : FishArt.color(n))
                if n == 0 { Image(systemName: "eraser.fill").foregroundStyle(.black) }
            }
            .frame(height: 32)
            .overlay(Rectangle().strokeBorder(color == n ? Color.yellow : .black.opacity(0.5), lineWidth: color == n ? 4 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(n == 0 ? loc("Eraser") : "\(n)")
    }

    private func save() {
        var done = art
        let name = done.name.replacingOccurrences(of: "|", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        done.name = name.isEmpty ? loc("My fish") : String(name.prefix(12))
        done.on = true
        Meta().keepArt(done)
        dismiss()
    }
}
