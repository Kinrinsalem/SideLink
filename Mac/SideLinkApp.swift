import SwiftUI

@main struct SideLinkApp: App {
    @StateObject private var model = HostModel()
    var body: some Scene {
        WindowGroup("SideLink") {
            HostView(model: model)
                .frame(minWidth: 620, idealWidth: 680, minHeight: 680, idealHeight: 760)
                .task { model.discover() }
        }
        .windowToolbarStyle(.unified)
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}

struct HostView: View {
    @ObservedObject var model: HostModel

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 24) {
                    header
                    connectionSettings
                    pairingSettings
                    displaySettings
                    if model.streaming { connectionDetails }
                }
                .frame(maxWidth: 560)
                .padding(.horizontal, 32)
                .padding(.top, 24)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity)
            }
            Divider()
            actions
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .toolbar {
            ToolbarItem {
                Button { model.openDisplaySettings() } label: {
                    Label("Display Settings", systemImage: "display")
                }.help("Arrange your displays in System Settings")
            }
        }
    }

    private var header: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "laptopcomputer")
                    .font(.system(size: 67, weight: .ultraLight))
                Image(systemName: model.streaming ? "link" : "ellipsis")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(model.streaming ? .accentColor : .secondary)
                    .frame(width: 28)
                Image(systemName: "ipad.landscape")
                    .font(.system(size: 52, weight: .ultraLight))
            }
            .foregroundStyle(.secondary)
            .frame(height: 92)
            .accessibilityHidden(true)

            Text("Extend Your Display")
                .font(.system(size: 25, weight: .bold))
            Text("Use your iPad as a second display for your Mac.")
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    if model.active && !model.streaming {
                        ProgressView().controlSize(.small).scaleEffect(0.7).frame(width: 12, height: 12)
                    } else {
                        Image(systemName: model.streaming ? "checkmark.circle.fill" : "circle.fill")
                            .font(.system(size: model.streaming ? 12 : 6))
                            .foregroundColor(model.streaming ? .green : .secondary)
                    }
                    Text(model.status).font(.callout.weight(.medium))
                }
                Text(model.detail)
                    .font(.callout).foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }.padding(.top, 4)
        }
    }

    private var connectionSettings: some View {
        settingsSection("Connection") {
            settingsRow("Connect using") {
                Picker("Connect using", selection: $model.mode) {
                    ForEach(ConnectionMode.allCases) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden().pickerStyle(.segmented).frame(width: 258)
                .disabled(model.stopping)
            }
            if model.mode != .wifi {
                Divider()
                settingsRow("USB device") {
                    Picker("USB device", selection: $model.selectedUSB) {
                        Text(model.usbDevices.isEmpty ? "No iPad Connected" : "Choose a Device").tag(-1)
                        ForEach(model.usbDevices) { Text($0.label).tag($0.id) }
                    }.labelsHidden().frame(maxWidth: 240)
                    Button { model.refreshUSB() } label: { Image(systemName: "arrow.clockwise") }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Refresh USB devices")
                        .help("Refresh USB devices")
                }
                Text(model.usbMessage)
                    .font(.caption).foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if model.mode != .usb {
                Divider()
                settingsRow("Nearby iPad") {
                    Picker("Nearby iPad", selection: $model.selectedReceiver) {
                        Text(model.nearby.isEmpty ? "No iPad Found" : "Choose an iPad").tag("")
                        ForEach(model.nearby) { Text($0.name).tag($0.id) }
                    }.labelsHidden().frame(maxWidth: 270)
                }
                DisclosureGroup("Connect using an IP address") {
                    TextField("iPad IP address", text: $model.manualAddress)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("iPad IP address")
                        .padding(.top, 6)
                }.font(.callout).foregroundColor(.secondary)
                if let error = model.discoveryError {
                    Text(error).font(.caption).foregroundColor(.secondary)
                }
            }
            if model.mode == .auto {
                Divider()
                Toggle("Use Wi-Fi if USB disconnects", isOn: $model.allowWiFiFallback)
                    .toggleStyle(.switch).controlSize(.small)
            }
        }
    }

    private var pairingSettings: some View {
        settingsSection("Pairing") {
            settingsRow("Pairing code") {
                TextField("K7M4QX", text: $model.pairingKey)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 270)
                    .disabled(model.active)
                    .font(.system(.body, design: .monospaced))
                    .onChange(of: model.pairingKey) { text in
                        let normalized = text.filter { !$0.isWhitespace && $0 != "-" }.uppercased()
                        if model.pairingKey != normalized { model.pairingKey = normalized }
                    }
                    .accessibilityLabel("Six-character pairing code from your iPad")
            }
            Text("Enter the six-character code shown in SideLink on your iPad. Codes refresh every five minutes while waiting to connect.")
                .font(.caption).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var displaySettings: some View {
        settingsSection("Display") {
            settingsRow("Quality") {
                Picker("Display quality", selection: $model.quality) {
                    ForEach(Quality.allCases) { Text($0.rawValue).tag($0) }
                }.labelsHidden().frame(width: 180).disabled(model.active)
            }
            Text(qualityDescription)
                .font(.caption).foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var qualityDescription: String {
        switch model.quality {
        case .compatibility: return "A lower resolution for older devices and slower connections."
        case .balanced: return "A balance of clarity and responsiveness for everyday use."
        case .smooth: return "A higher frame rate for smoother movement. Uses more power and bandwidth."
        }
    }

    private var connectionDetails: some View {
        DisclosureGroup("Connection Details") {
            VStack(spacing: 9) {
                detailRow("Connection", model.activeTransport)
                detailRow("Resolution", model.dimensions)
                detailRow("Received frame rate", "\(model.framesPerSecond) fps")
                detailRow("Encoder", model.encoderMode)
                Text("A static desktop may send fewer frames. This is not an end-to-end latency measurement.")
                    .font(.caption).foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }.padding(.top, 12)
        }.font(.callout)
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Label("Encrypted connection", systemImage: "lock.fill")
                .font(.caption).foregroundColor(.secondary)
            Spacer()
            if model.active {
                Button("Disconnect") { model.disconnect() }.keyboardShortcut(.cancelAction)
                Button("Switch Connection") { model.switchTransport() }
                    .buttonStyle(.borderedProminent).disabled(model.stopping)
            } else {
                Button(model.stopping ? "Disconnecting…" : "Connect") { model.connect() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.stopping || model.pairingKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }.padding(.horizontal, 24).padding(.vertical, 16)
    }

    private func settingsSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline).padding(.leading, 2)
            GroupBox {
                VStack(alignment: .leading, spacing: 12, content: content)
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
    private func settingsRow<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 12) {
            Text(title).fixedSize()
            Spacer(minLength: 12)
            content()
        }.frame(minHeight: 24)
    }
    private func detailRow(_ title: String, _ value: String) -> some View {
        HStack { Text(title).foregroundColor(.secondary); Spacer(); Text(value).textSelection(.enabled) }
    }
}
