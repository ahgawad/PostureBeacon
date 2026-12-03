import Foundation

struct DiscoveredLumo: Identifiable, Hashable {
    let id: UUID
    let name: String
    let rssi: Int
    var knownOwnerEmail: String? = nil

    static func == (
        lhs: DiscoveredLumo,
        rhs: DiscoveredLumo
    ) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    var shortID: String {
        String(id.uuidString.prefix(4))
    }

    var signalLabel: String {
        if rssi >= -55 {
            return "Strong"
        }

        if rssi >= -70 {
            return "Good"
        }

        if rssi >= -85 {
            return "Fair"
        }

        return "Weak"
    }

    var displayName: String {
        if let owner = knownOwnerEmail,
           !owner.isEmpty {
            return owner
        }

        return "Compatible posture sensor · \(shortID)"
    }
}

struct BatteryState: Equatable {
    var voltage: Double
    var hasUSBPower: Bool
    var isCharging: Bool
    var chargeCurrent: Double
    var systemCurrent: Double
    var reportedCharge: Double
    var temperature: Double
    var updatedAt = Date()
    var stale = false
    var voltageEstimate: Double { min(1, max(0, (voltage - 3.6) / 0.5)) }
    var chargeFraction: Double {
        if reportedCharge.isFinite, reportedCharge > 0, reportedCharge <= 1 { return reportedCharge }
        if reportedCharge.isFinite, reportedCharge > 1, reportedCharge <= 100 { return reportedCharge / 100 }
        return voltageEstimate
    }
    var percentage: Int { Int((min(1, max(0, chargeFraction)) * 100).rounded()) }
    var percentageSource: String {
        if reportedCharge.isFinite, reportedCharge > 0, reportedCharge <= 100 { return "Device-reported" }
        return "Voltage estimate"
    }
}

struct DeviceInfo: Equatable {
    var major: Int
    var minor: Int
    var revision: UInt32
    var capabilities: UInt32
    var versionText: String { "\(major).\(minor)" }
    var capabilitiesText: String { String(format: "0x%08X", capabilities) }
}

struct FeedbackSessionState: Equatable {
    var length: Int
    var remaining: Int
    var goodSeconds: Int
    var isRunning: Bool { remaining > 0 }
}

struct LiveState {
    var posture = "—"
    var activity = "—"
    var angle: Double?
    var leftRight: Double?
    var steps = 0
    var hourBaseline = 0
    var distance: Double?
    var calories: Double?
    var goodSeconds = 0
    var coaching: Bool?
    var feedbackDelay: Int?
    var session = "—"
}

struct DailyPostureRecord: Codable, Identifiable, Equatable {
    var day: Date
    var steps: Int
    var distance: Double
    var calories: Double
    var goodSeconds: Int
    var samples: Int
    var goodSamples: Int
    var id: Date { day }
    var goodPercent: Double { samples == 0 ? 0 : Double(goodSamples) / Double(samples) }
}

struct LocalProfile: Codable {
    var heightCM: Double
    var weightKG: Double
    var gender: String
    var age: Int
    var savedAt: Date
}

struct KnownLumoAssociation: Codable, Hashable, Identifiable {
    var id: UUID { peripheralID }
    var peripheralID: UUID
    var ownerEmail: String
    var advertisedName: String?
    var lastRSSI: Int?
    var lastSeenAt: Date
    var lastConnectedAt: Date?
}
