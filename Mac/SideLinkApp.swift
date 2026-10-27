import SwiftUI
import AppKit

@MainActor final class SideLinkAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Read this running build's icon directly rather than a cached LaunchServices icon.
        guard let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
              let icon = NSImage(contentsOf: url), icon.isValid else { return }
        NSApplication.shared.applicationIconImage = icon
    }
}

@main struct SideLinkApp: App {
    @NSApplicationDelegateAdaptor(SideLinkAppDelegate.self) private var appDelegate
    @StateObject private var model = HostModel()
    var body: some Scene {
        WindowGroup("SideLink") {
            HostView(model: model)
                .frame(minWidth: 760, idealWidth: 1120, minHeight: 640, idealHeight: 780)
                .task { model.discover() }
        }
        .windowStyle(.hiddenTitleBar)
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}

@MainActor private final class HostViewOptions: ObservableObject {
    @Published var showAddress = false
    @Published var showOptions = false
}

struct HostView: View {
    @ObservedObject var model: HostModel
    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var options = HostViewOptions()
    @FocusState private var codeFocused: Bool

    private var background: Color { colorScheme == .dark ? .black : Color(nsColor: .windowBackgroundColor) }
    private var cardBackground: Color { colorScheme == .dark ? Color(white: 0.115) : Color(nsColor: .controlBackgroundColor) }
    private var fieldBackground: Color { colorScheme == .dark ? Color(white: 0.17) : Color(nsColor: .quaternaryLabelColor).opacity(0.35) }
    private let blue = Color(red: 0.04, green: 0.49, blue: 1)
    private var codeValid: Bool { (try? PairingCode.normalized(model.pairingKey)) != nil }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                HStack {
                    Text("SideLink").font(.system(size: 16, weight: .semibold))
                    Spacer()
                }
                .padding(.leading, 84).padding(.trailing, 24).frame(height: 44)
                ScrollView {
                    Group {
                        if geometry.size.width >= 940 {
                            HStack(alignment: .center, spacing: 52) {
                                introduction.frame(maxWidth: .infinity)
                                connectionCard.frame(width: 430)
                            }
                        } else {
                            VStack(spacing: 32) {
                                introduction
                                connectionCard.frame(maxWidth: 460)
                            }
                        }
                    }
                    .padding(.horizontal, geometry.size.width >= 940 ? 52 : 32)
                    .padding(.vertical, 32)
                    .frame(maxWidth: 1280)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: max(0, geometry.size.height - 100))
                }
                Label(model.streaming ? "Your connection is encrypted." : "End-to-end encrypted connection", systemImage: "lock.fill")
                    .font(.system(size: 12)).foregroundColor(.secondary)
                    .frame(height: 44)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(background)
            .accentColor(blue)
        }
    }

    private var introduction: some View {
        VStack(spacing: 24) {
            Image(systemName: "display")
                .font(.system(size: 54, weight: .medium))
                .foregroundColor(blue)
                .frame(width: 108, height: 108)
                .background(blue.opacity(colorScheme == .dark ? 0.15 : 0.08))
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .accessibilityHidden(true)
            Text("Extend Your Display")
                .font(.system(size: 34, weight: .bold))
                .tracking(-0.9)
                .fixedSize(horizontal: false, vertical: true)
            Text("Use your iPad or Android tablet as a second display for your Mac.")
                .font(.system(size: 18)).foregroundColor(.secondary)
                .lineSpacing(4)
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    if model.active && !model.streaming {
                        ProgressView().controlSize(.small)
                    } else if model.streaming {
                        Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                    }
                    Text(model.status == "Ready to extend your desktop" ? "Waiting for your tablet" : model.status)
                        .font(.system(size: 16, weight: .semibold))
                }
                Text(model.detail)
                    .font(.system(size: 14)).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }.padding(.top, 8)
            if model.streaming {
                Button("Arrange Displays") { model.openDisplaySettings() }
                    .buttonStyle(.borderless)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    private var connectionCard: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 8) {
                Text(model.streaming ? "Your Tablet is Connected" : "Connect Your Tablet")
                    .font(.system(size: 25, weight: .bold)).tracking(-0.5)
                Text("Enter the six-character pairing code shown on your tablet.")
                    .font(.system(size: 14)).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            pairingCode
                .padding(.vertical, 2)
            if model.pairingKey.count == 6 && !codeValid {
                Text("Check the code on your tablet. Codes don’t use 0, 1, I or O.")
                    .font(.caption).foregroundColor(.secondary)
            }
            connectionMode
            VStack(spacing: 14) {
                if model.mode != .wifi { usbRow }
                if model.mode != .usb { nearbyRow }
                if model.mode == .auto {
                    Toggle("Use Wi-Fi if USB disconnects", isOn: $model.allowWiFiFallback)
                        .toggleStyle(.switch).controlSize(.small)
                        .font(.system(size: 13))
                }
            }
            .disabled(model.stopping)
            actions
            if model.mode != .usb {
                Button(options.showAddress ? "Hide IP Address" : "Connect using an IP address…") {
                    options.showAddress.toggle()
                }
                .buttonStyle(.plain).foregroundColor(blue)
                .frame(maxWidth: .infinity)
                if options.showAddress {
                    TextField("Tablet IP address", text: $model.manualAddress)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("Tablet IP address")
                        .disabled(model.active || model.stopping)
                }
            }
            DisclosureGroup("Display & connection options", isExpanded: $options.showOptions) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Quality")
                        Spacer()
                        Picker("Display quality", selection: $model.quality) {
                            ForEach(Quality.allCases) { Text($0.rawValue).tag($0) }
                        }.labelsHidden().frame(width: 160).disabled(model.active || model.stopping)
                    }
                    Text(qualityDescription).foregroundColor(.secondary)
                    if model.mode != .wifi { Text(model.usbMessage).foregroundColor(.secondary) }
                    if model.mode != .usb, let error = model.discoveryError {
                        Text(error).foregroundColor(.secondary)
                    }
                    if model.streaming {
                        detailRow("Connection", model.activeTransport)
                        detailRow("Resolution", model.dimensions)
                        detailRow("Received frame rate", "\(model.framesPerSecond) fps")
                        detailRow("Encoder", model.encoderMode)
                    }
                }.font(.caption).padding(.top, 12)
            }
            .font(.caption).foregroundColor(.secondary)
        }
        .padding(28)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    // One native field preserves paste, selection, deletion and VoiceOver behavior;
    // the six boxes are a visual representation of its value, not six separate inputs.
    private var pairingCode: some View {
        ZStack {
            HStack(spacing: 8) {
                ForEach(0..<6, id: \.self) { index in
                    let characters = Array(model.pairingKey)
                    let selected = codeFocused && index == min(characters.count, 5)
                    Text(index < characters.count ? String(characters[index]) : " ")
                        .font(.system(size: 27, weight: .semibold, design: .monospaced))
                        .frame(maxWidth: .infinity).frame(height: 62)
                        .background(fieldBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(selected ? blue : .clear, lineWidth: 2))
                }
            }.accessibilityHidden(true).allowsHitTesting(false)
            TextField("", text: $model.pairingKey)
                .textFieldStyle(.plain)
                .font(.system(size: 27, design: .monospaced))
                .foregroundColor(.clear).accentColor(.clear)
                .opacity(0.025)
                .frame(height: 62)
                .focused($codeFocused)
                .accessibilityLabel("Six-character pairing code from your tablet")
                .onChange(of: model.pairingKey) { text in
                    let value = String(text.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(6))
                    if model.pairingKey != value { model.pairingKey = value }
                }
                .onSubmit { if codeValid && !model.active && !model.stopping { model.connect() } }
        }
        .disabled(model.active || model.stopping)
        .onAppear { codeFocused = true }
    }

    private var connectionMode: some View {
        HStack(spacing: 3) {
            ForEach(ConnectionMode.allCases) { mode in
                Button { model.mode = mode } label: {
                    Text(mode.rawValue)
                        .font(.system(size: 14, weight: model.mode == mode ? .semibold : .regular))
                        .frame(maxWidth: .infinity).frame(height: 34)
                        .foregroundColor(model.mode == mode ? .white : .primary)
                        .background(model.mode == mode ? blue : .clear)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(model.mode == mode ? .isSelected : [])
            }
        }
        .padding(3).background(fieldBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .disabled(model.stopping)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Connection method")
    }

    private var usbRow: some View {
        HStack {
            Text("USB device").foregroundColor(.secondary)
            Spacer(minLength: 8)
            if model.usbDevices.isEmpty {
                Text("No iPad connected")
            } else {
                Picker("USB device", selection: $model.selectedUSB) {
                    Text("Choose a device").tag(-1)
                    ForEach(model.usbDevices) { Text($0.label).tag($0.id) }
                }.labelsHidden().frame(maxWidth: 210)
            }
            Button { model.refreshUSB() } label: { Image(systemName: "arrow.clockwise") }
                .buttonStyle(.borderless).foregroundColor(.secondary)
                .accessibilityLabel("Refresh USB devices")
        }.font(.system(size: 13))
    }

    private var nearbyRow: some View {
        HStack {
            Text("Nearby tablet").foregroundColor(.secondary)
            Spacer(minLength: 8)
            if model.nearby.isEmpty {
                Text("None found")
            } else {
                Picker("Nearby tablet", selection: $model.selectedReceiver) {
                    Text("Choose a tablet").tag("")
                    ForEach(model.nearby) { Text($0.name).tag($0.id) }
                }.labelsHidden().frame(maxWidth: 210)
            }
        }.font(.system(size: 13))
    }

    private var actions: some View {
        VStack(spacing: 12) {
            Button {
                if model.active { model.switchTransport() } else { model.connect() }
            } label: {
                Text(model.stopping ? "Disconnecting…" : model.active ? "Switch Connection" : "Connect")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity).frame(height: 56)
                    .background(blue.opacity(model.stopping || (!model.active && !codeValid) ? 0.45 : 1))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain).keyboardShortcut(.defaultAction)
            .disabled(model.stopping || (!model.active && !codeValid))
            if model.active {
                Button("Disconnect") { model.disconnect() }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.borderless).frame(maxWidth: .infinity)
                    .disabled(model.stopping)
            }
        }.padding(.top, 4)
    }

    private var qualityDescription: String {
        switch model.quality {
        case .compatibility: return "Low quality (best for older devices and slow networks)"
        case .balanced: return "Best quality for most devices"
        case .smooth: return "Best quality"
        }
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        HStack { Text(title).foregroundColor(.secondary); Spacer(); Text(value).textSelection(.enabled) }
    }
}
