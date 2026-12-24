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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if model.connected { connectedDisplay }
            else { setup }
        }
        .task { model.start() }
        .confirmationDialog("Create a new pairing code?", isPresented: $model.confirmKeyRotation, titleVisibility: .visible) {
            Button("Create New Code", role: .destructive) { model.rotateKey() }
        } message: {
            Text("Receiving will stop. Enter the new code on your computer to connect again.")
        }
    }

    private var setup: some View {
        GeometryReader { geometry in
            let compact = geometry.size.width < 850 || dynamicTypeSize.isAccessibilitySize
            ZStack {
                Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 0) {
                        HStack {
                            Text("SideLink").font(.headline)
                            Spacer()
                            if model.listening {
                                Label("Ready to Connect", systemImage: "circle.fill")
                                    .font(.subheadline).foregroundColor(.secondary)
                            }
                        }.padding(.bottom, compact ? 28 : 36)

                        if compact {
                            VStack(spacing: 30) {
                                introduction
                                pairingCard
                            }.frame(maxWidth: 540)
                        } else {
                            HStack(alignment: .center, spacing: 56) {
                                introduction.frame(maxWidth: .infinity)
                                pairingCard.frame(width: 356)
                            }
                        }

                        Label("Your connection is encrypted.", systemImage: "lock.fill")
                            .font(.footnote).foregroundColor(.secondary)
                            .padding(.top, 28)
                    }
                    .padding(compact ? 28 : 44)
                    .frame(maxWidth: 1060)
                    .frame(minHeight: geometry.size.height)
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private var introduction: some View {
        VStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 25, style: .continuous)
                    .fill(Color.accentColor.opacity(0.09))
                    .frame(width: 112, height: 112)
                Image(systemName: "ipad.landscape")
                    .font(.system(size: 58, weight: .light))
                    .foregroundColor(.accentColor)
            }.padding(.bottom, 6).accessibilityHidden(true)
            Text("Use as a Second Display")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text("Extend your Mac or Windows desktop to this iPad over Wi-Fi. USB-C is available with a Mac.")
                .font(.body).foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 6) {
                Text(model.status).font(.subheadline.weight(.semibold))
                Text(model.detail).font(.footnote).foregroundColor(.secondary)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 12)
        }
    }

    private var pairingCard: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 7) {
                Text("Connect Your Mac").font(.title2.bold())
                Text("Enter this pairing code in SideLink on your computer.")
                    .font(.subheadline).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 14) {
                Text(model.pairingKey)
                    .font(.system(.largeTitle, design: .monospaced).weight(.semibold))
                    .tracking(5)
                    .textSelection(.enabled)
                    .accessibilityLabel("Six-character pairing code")
                    .accessibilityValue(model.pairingKey)
                Text("Refreshes in \(model.codeSecondsRemaining / 60):\(String(format: "%02d", model.codeSecondsRemaining % 60))")
                    .font(.caption).foregroundColor(.secondary)
                Button {
                    model.copyPairingCode()
                } label: {
                    Label {
                        Text("Copy Code")
                    } icon: {
                        ZStack {
                            Image(systemName: "doc.on.doc").opacity(model.copiedKey ? 0 : 1)
                            Image(systemName: "checkmark").opacity(model.copiedKey ? 1 : 0)
                        }.accessibilityHidden(true)
                    }
                }
                .font(.subheadline).buttonStyle(.borderless)
                .disabled(model.pairingKey.isEmpty)
            }
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity)
            .background(Color(uiColor: .tertiarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            if model.listening {
                HStack(alignment: .firstTextBaseline) {
                    Text("Wi-Fi Address").foregroundColor(.secondary)
                    Spacer()
                    Text(model.address).textSelection(.enabled).multilineTextAlignment(.trailing)
                }.font(.footnote)
            }
            Button {
                if model.listening { model.stop() } else { model.start() }
            } label: {
                Text(model.listening ? "Stop Receiving" : "Start Receiving")
                    .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 7)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(model.pairingKey.isEmpty)

            VStack(spacing: 14) {
                Text("Keep SideLink open while connected. For USB-C, use a data cable and trust your Mac when prompted.")
                    .font(.footnote).foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button("New Pairing Code…") { model.confirmKeyRotation = true }
                    .font(.footnote)
            }.frame(maxWidth: .infinity)
        }
        .padding(26)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var connectedDisplay: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            VideoSurface(renderer: model.renderer)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { model.showControls.toggle() }
                }
                .accessibilityLabel("Extended Mac display")
                .accessibilityHint("Double-tap to show or hide connection controls.")
                .accessibilityAddTraits(.isButton)
            if model.showControls {
                HStack(spacing: 18) {
                    Label("SideLink", systemImage: "lock.fill").font(.subheadline.weight(.semibold))
                    if !model.resolution.isEmpty { Text(model.resolution).font(.caption).foregroundColor(.secondary) }
                    Divider().frame(height: 18)
                    Button("Disconnect") { model.endPeer("You disconnected from the computer.") }
                        .font(.subheadline).buttonStyle(.borderless)
                    Button {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { model.showControls = false }
                    } label: {
                        Image(systemName: "chevron.up").font(.subheadline.weight(.medium)).frame(width: 28, height: 28)
                    }.buttonStyle(.borderless).accessibilityLabel("Hide connection controls")
                }
                .padding(.horizontal, 18).padding(.vertical, 10)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(.top, 16)
                .transition(.opacity)
            }
        }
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
