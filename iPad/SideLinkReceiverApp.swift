import SwiftUI
import AVFoundation

@main struct SideLinkReceiverApp: App {
    @StateObject private var model = ReceiverModel()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            ReceiverView(model: model)
                .onChange(of: phase) { if $0 == .background { model.stop() } }
        }
    }
}

struct ReceiverView: View {
    @ObservedObject var model: ReceiverModel
    private let mint = Color(red: 0.36, green: 0.89, blue: 0.73)
    var body: some View {
        ZStack {
            Color(red: 0.035, green: 0.085, blue: 0.10).ignoresSafeArea()
            if model.connected {
                VideoSurface(renderer: model.renderer).ignoresSafeArea()
                    .contentShape(Rectangle()).onTapGesture { withAnimation { model.showControls.toggle() } }
                if model.showControls {
                    VStack {
                        HStack {
                            Label("SideLink · \(model.resolution)", systemImage: "lock.fill").font(.caption)
                            Spacer()
                            Text("Tap to hide controls").font(.caption).foregroundColor(.white.opacity(0.6))
                            Button("Disconnect") { model.endPeer("You disconnected from the Mac.") }.buttonStyle(.bordered)
                        }.padding(14).background(.ultraThinMaterial).cornerRadius(14)
                        Spacer()
                    }.padding()
                }
            } else {
                HStack(spacing: 56) {
                    VStack(alignment: .leading, spacing: 22) {
                        Label("SideLink", systemImage: "rectangle.connected.to.line.below").font(.title2.bold()).foregroundColor(mint)
                        Text("A second screen.\nA fresh perspective.").font(.system(size: 42, weight: .semibold, design: .rounded))
                        Text(model.status).font(.title3.weight(.medium))
                        Text(model.detail).foregroundColor(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
                        Label("No shared Apple ID required", systemImage: "checkmark.shield").font(.callout).foregroundColor(mint)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .leading, spacing: 20) {
                        Text("PAIR WITH YOUR MAC").font(.caption.weight(.semibold)).foregroundColor(mint)
                        Text("Enter this key in the Mac app").font(.headline)
                        Text(model.groupedKey).font(.system(size: 22, weight: .medium, design: .monospaced)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        HStack {
                            Button("Copy key") { UIPasteboard.general.string = model.pairingKey }.buttonStyle(.bordered)
                            Button("New key") { model.rotateKey() }.foregroundColor(.white.opacity(0.6))
                        }
                        Divider().overlay(Color.white.opacity(0.1))
                        Label("USB-C or local Wi-Fi", systemImage: "cable.connector").font(.callout)
                        if model.listening {
                            Text("Wi-Fi address: \(model.address)").font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                            Button("Stop receiving") { model.stop() }.buttonStyle(.bordered)
                        } else {
                            Button("Start receiving") { model.start() }.buttonStyle(.borderedProminent).tint(mint).foregroundColor(.black)
                        }
                        Text("Keep this app open. A USB cable must support data; accept Trust This Computer on your iPad when prompted.").font(.caption).foregroundColor(.white.opacity(0.5))
                    }.padding(28).frame(width: 345).background(Color.white.opacity(0.055)).cornerRadius(24)
                }.padding(44)
            }
        }.foregroundColor(.white).preferredColorScheme(.dark)
    }
}

private final class VideoContainer: UIView {
    let renderer: VideoRenderer
    init(renderer: VideoRenderer) {
        self.renderer = renderer; super.init(frame: .zero)
        backgroundColor = .black; layer.addSublayer(renderer.layer)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }
    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        renderer.layer.frame = bounds
        CATransaction.commit()
    }
}
private struct VideoSurface: UIViewRepresentable {
    let renderer: VideoRenderer
    func makeUIView(context: Context) -> VideoContainer { VideoContainer(renderer: renderer) }
    func updateUIView(_ view: VideoContainer, context: Context) {}
}
