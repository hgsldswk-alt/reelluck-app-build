import CoreImage.CIFilterBuiltins
import SwiftUI

enum Viral {
    static let storeURL = "https://apps.apple.com/app/id6850933555"
    static let hashtag = "#PondQuest"

    static let qr: UIImage? = {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(storeURL.utf8)
        filter.correctionLevel = "M"
        guard let out = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 6, y: 6)),
              let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
    }()

    static func codes(in text: String) -> [String] {
        text.split { !$0.isLetter && !$0.isNumber }.map(String.init)
            .filter { $0.count == 6 && $0 == $0.uppercased() }
    }

    static func shouldAskReview(wins: Int, store: UserDefaults = .standard) -> Bool {
        let testing = ProcessInfo.processInfo.arguments.contains { $0 == "-reset" || $0 == "-unlockall" }
        guard wins >= 2, !testing, !store.bool(forKey: "meta.askedReview") else { return false }
        store.set(true, forKey: "meta.askedReview")
        return true
    }
}

struct StoreQR: View {
    var body: some View {
        if let qr = Viral.qr {
            Image(uiImage: qr).interpolation(.none).resizable().frame(width: 72, height: 72)
                .padding(6).background(.white).accessibilityHidden(true)
        }
    }
}

struct MilestoneCard: View {
    let trophy: Trophy

    var body: some View {
        VStack(spacing: 12) {
            Text(loc("Trophy unlocked!")).font(Art.pixel(20)).foregroundStyle(.yellow)
            SymbolIcon(kind: trophy.icon, size: 120)
            Text(trophy.title).font(.system(size: 20, weight: .bold)).foregroundStyle(Art.paper)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            StoreQR()
            Text(verbatim: "PondQuest " + Viral.hashtag).font(Art.pixel(14)).foregroundStyle(Art.paper)
        }
        .padding(24).frame(width: 320)
        .background(Art.dusk)
    }
}

struct MilestoneSheet: View {
    let trophy: Trophy
    @Environment(\.dismiss) private var dismiss
    @State var picture: Image?

    var body: some View {
        ZStack {
            Art.wood.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    MilestoneCard(trophy: trophy)
                    if let picture {
                        ShareLink(item: picture,
                                  message: Text(verbatim: trophy.title + " " + Viral.hashtag + "\n" + Viral.storeURL),
                                  preview: SharePreview(trophy.title, image: picture)) {
                            Text(loc("SHARE CARD")).font(Art.pixel(18)).foregroundStyle(Art.paper)
                                .frame(maxWidth: .infinity, minHeight: 56).background(Art.plank)
                        }
                        .accessibilityIdentifier("milestone.share")
                    }
                    WoodButton(title: loc("Close")) { dismiss() }.accessibilityIdentifier("milestone.close")
                }
                .padding(24)
            }
        }
        .onAppear {
            let renderer = ImageRenderer(content: MilestoneCard(trophy: trophy))
            renderer.scale = 3
            picture = renderer.uiImage.map { Image(uiImage: $0) }
        }
    }
}
