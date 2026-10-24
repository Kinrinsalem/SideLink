import SwiftUI

@main struct SideLinkApp: App {
    @StateObject private var model = HostModel()
    var body: some Scene {
        WindowGroup("SideLink") {
            HostView(model: model).frame(minWidth: 760, minHeight: 620).task { model.discover() }
        }
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}

struct HostView: View {
    @ObservedObject var model: HostModel
    private let accent = Color(red: 0.36, green: 0.89, blue: 0.73)
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 24) {
                Label("SideLink", systemImage: "rectangle.connected.to.line.below").font(.title2.bold())
                VStack(alignment: .leading, spacing: 8) {
                    Text("A little more\nroom to think.").font(.system(size: 31, weight: .semibold, design: .rounded))
                    Text("Your iPad. Your second screen.").foregroundColor(.white.opacity(0.55))
                }
                ZStack {
                    RoundedRectangle(cornerRadius: 12).stroke(accent.opacity(0.7), lineWidth: 2).frame(width: 153, height: 105).offset(x: -26, y: -15)
                    RoundedRectangle(cornerRadius: 10).fill(Color(red: 0.10, green: 0.22, blue: 0.23)).frame(width: 98, height: 128).overlay(RoundedRectangle(cornerRadius: 10).stroke(accent, lineWidth: 2)).offset(x: 66, y: 25)
                    Image(systemName: "arrow.right").font(.title).foregroundColor(accent).offset(x: 8, y: 5)
                }.frame(height: 185).frame(maxWidth: .infinity)
                Spacer()
                Label("No shared Apple ID", systemImage: "person.crop.circle.badge.checkmark")
                Label("Encrypted device connection", systemImage: "lock.shield")
                Text("DEVELOPER PREVIEW · 0.1").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundColor(.white.opacity(0.4))
            }.padding(30).frame(width: 280).foregroundColor(.white).background(Color(red: 0.055, green: 0.12, blue: 0.14))

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack {
                        Text("Extend your desktop").font(.title2.bold())
                        Spacer()
                        Circle().fill(model.streaming ? accent : Color.secondary.opacity(0.4)).frame(width: 8, height: 8)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text(model.status).font(.headline)
                        Text(model.detail).font(.callout).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                    }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.primary.opacity(0.035)).cornerRadius(12)

                    VStack(alignment: .leading, spacing: 12) {
                        Text("CONNECTION").font(.caption.weight(.semibold)).foregroundColor(.secondary)
                        Picker("Connection", selection: $model.mode) { ForEach(ConnectionMode.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).labelsHidden()
                        if model.mode != .wifi {
                            HStack {
                                Picker("USB device", selection: $model.selectedUSB) {
                                    Text("Select USB device").tag(-1)
                                    ForEach(model.usbDevices) { Text($0.label).tag($0.id) }
                                }.labelsHidden()
                                Button { model.refreshUSB() } label: { Image(systemName: "arrow.clockwise") }.help("Refresh USB devices")
                            }
                            Text(model.usbMessage).font(.caption).foregroundColor(.secondary)
                        }
                        if model.mode != .usb {
                            Picker("Nearby iPad", selection: $model.selectedReceiver) {
                                Text("Select nearby iPad").tag("")
                                ForEach(model.nearby) { Text($0.name).tag($0.id) }
                            }.labelsHidden()
                            TextField("Or enter iPad IP address", text: $model.manualAddress).textFieldStyle(.roundedBorder)
                            if let error = model.discoveryError { Text(error).font(.caption).foregroundColor(.secondary) }
                        }
                        if model.mode == .auto {
                            Toggle("Allow Wi-Fi fallback if USB disconnects", isOn: $model.allowWiFiFallback).font(.caption)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("PAIRING KEY").font(.caption.weight(.semibold)).foregroundColor(.secondary)
                        SecureField("Key shown on your iPad", text: $model.pairingKey).textFieldStyle(.roundedBorder).disabled(model.active)
                        Text("Open the receiver on your iPad and enter its 32-character key. The key stays in memory on this Mac.").font(.caption).foregroundColor(.secondary)
                    }
                    Picker("Quality", selection: $model.quality) { ForEach(Quality.allCases) { Text($0.rawValue).tag($0) } }.disabled(model.active)
                    if model.streaming {
                        Text(model.encoderMode).font(.caption).foregroundColor(.secondary)
                        HStack(spacing: 18) {
                            metric("CONNECTION", model.activeTransport)
                            metric("RESOLUTION", model.dimensions)
                            metric("RECEIVED FPS", "\(model.framesPerSecond)")
                        }
                        Text("A static desktop may send fewer frames. Frame rate is not an end-to-end latency measurement.").font(.caption2).foregroundColor(.secondary)
                    }
                    HStack {
                        if model.active {
                            Button("Disconnect") { model.disconnect() }
                            Button("Switch connection") { model.switchTransport() }.buttonStyle(.borderedProminent)
                        } else {
                            Button(model.stopping ? "Stopping…" : "Connect iPad") { model.connect() }.buttonStyle(.borderedProminent).disabled(model.stopping)
                        }
                        Spacer()
                        Button("Display settings") { model.openDisplaySettings() }.buttonStyle(.link)
                    }
                    Text("USB-C requires a data cable and a trusted, unlocked iPad. Transport switching reconnects the display in this preview.").font(.caption2).foregroundColor(.secondary)
                }.padding(30)
            }.frame(maxWidth: .infinity)
        }
    }
    private func metric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) { Text(label).font(.system(size: 9, weight: .semibold)).foregroundColor(.secondary); Text(value).font(.system(.callout, design: .monospaced)) }
    }
}
