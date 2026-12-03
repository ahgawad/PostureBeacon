import SwiftUI

struct DeviceView: View {
    @EnvironmentObject var m: AppViewModel
    @State private var selectedID: UUID?

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                connectionCard
                batteryCard
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .background(Color.primary.opacity(0.025))
            .navigationTitle("Device")
            .onReceive(m.bluetooth.$connectedPeripheralID) { id in
                selectedID = id
            }
        }
    }

    private var connectionCard: some View {
        AppUI.card {
            HStack(spacing: 10) {
                Image(systemName: m.bluetooth.connected ? "checkmark.circle.fill" : "sensor.tag.radiowaves.forward")
                    .font(.title2).foregroundStyle(m.bluetooth.connected ? .green : AppUI.teal)
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.bluetooth.connected ? "Connected" : "Not Connected").font(.headline)
                    Text(m.bluetooth.status).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Button { m.bluetooth.connected ? m.disconnect() : m.scan() } label: {
                    Image(systemName: m.bluetooth.connected ? "xmark" : "arrow.clockwise")
                        .font(.headline).frame(width: 32, height: 32)
                }
                .buttonStyle(.bordered)
                .tint(m.bluetooth.connected ? .red : AppUI.teal)
                .accessibilityLabel(m.bluetooth.connected ? "Disconnect" : "Scan")
            }
            if let info = m.deviceInfo {
                Divider()
                HStack { metric("Firmware", info.versionText); metric("Revision", "\(info.revision)") }
            }
            if !m.bluetooth.devices.isEmpty {
                Divider()
                Picker("Device", selection: $selectedID) {
                    Text("Select device")
                        .tag(Optional<UUID>.none)

                    ForEach(m.bluetooth.devices) { device in
                        Text(m.deviceLabel(device))
                            .tag(Optional(device.id))
                    }
                }
                .labelsHidden()
                .frame(maxWidth: .infinity)
                .onChange(of: selectedID) { _, id in
                    guard
                        let id,
                        id != m.bluetooth.connectedPeripheralID,
                        let device = m.bluetooth.devices.first(where: {
                            $0.id == id
                        })
                    else {
                        return
                    }

                    m.connect(device)
                }
            }
        }
    }

    private var batteryCard: some View {
        AppUI.card {
            HStack {
                AppUI.title("Battery", icon: batteryIcon)
                Spacer()
                Button { m.refreshBattery() } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.borderless).disabled(!m.bluetooth.connected).accessibilityLabel("Refresh Battery")
            }
            if let battery = m.battery {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(batteryPercent)%").font(.largeTitle.bold().monospacedDigit())
                    Spacer()
                    Text(battery.isCharging ? "Charging" : (battery.hasUSBPower ? "USB connected" : "On battery"))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                ProgressView(value: Double(batteryPercent), total: 100.0).tint(batteryColor)
                Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 8) {
                    GridRow { metric("Voltage", String(format: "%.2f V", battery.voltage)); metric("Temperature", String(format: "%.1f °C", battery.temperature)) }
                    GridRow { metric("USB power", battery.hasUSBPower ? "Yes" : "No"); metric("Source", battery.percentageSource) }
                }
            } else {
                Text("Connect a compatible posture sensor to view battery information.").foregroundStyle(.secondary)
            }
        }
    }
    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.body.monospacedDigit())
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private var batteryPercent: Int { m.battery?.percentage ?? 0 }
    private var batteryIcon: String { m.battery?.isCharging == true ? "battery.100percent.bolt" : "battery.75percent" }
    private var batteryColor: Color { batteryPercent < 20 ? .red : (batteryPercent < 50 ? .orange : .green) }
}
