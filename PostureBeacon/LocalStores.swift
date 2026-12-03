import Foundation
import Combine

struct Settings: Codable {
    var stepGoal: Int = 10_000
    var goodPostureGoalMinutes: Int = 240
    var forward: Double = 85
    var back: Double = 95
    private enum CodingKeys: String, CodingKey { case stepGoal, goodPostureGoalMinutes, forward, back }
    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        stepGoal = try c.decodeIfPresent(Int.self, forKey: .stepGoal) ?? 10_000
        goodPostureGoalMinutes = try c.decodeIfPresent(Int.self, forKey: .goodPostureGoalMinutes) ?? 240
        forward = try c.decodeIfPresent(Double.self, forKey: .forward) ?? 85
        back = try c.decodeIfPresent(Double.self, forKey: .back) ?? 95
    }
}

@MainActor final class LocalStores: ObservableObject {
    @Published var settings = Settings()
    @Published var profiles: [String:LocalProfile] = [:]
    @Published private(set) var history: [DailyPostureRecord] = []
    @Published private(set) var knownLumoAssociations: [String:KnownLumoAssociation] = [:]
    @Published private(set) var lastUsedPeripheralID: UUID?
    private let defaults=UserDefaults.standard
    init(){
        if let d=defaults.data(forKey:"settings"),let v=try? JSONDecoder().decode(Settings.self,from:d){settings=v}
        if let d=defaults.data(forKey:"profiles"),let v=try? JSONDecoder().decode([String:LocalProfile].self,from:d){profiles=v}
        if let d=defaults.data(forKey:"postureHistory"),let v=try? JSONDecoder().decode([DailyPostureRecord].self,from:d){history=v}
        if let d=defaults.data(forKey:"knownLumoAssociations"),let v=try? JSONDecoder().decode([String:KnownLumoAssociation].self,from:d){knownLumoAssociations=v}
        if let raw=defaults.string(forKey:"lastUsedPeripheralID"){lastUsedPeripheralID=UUID(uuidString:raw)}
    }
    func saveSettings(){defaults.set(try? JSONEncoder().encode(settings),forKey:"settings")}
    func profile(owner:String)->LocalProfile?{profiles[owner.trimmingCharacters(in:.whitespacesAndNewlines)]}
    func saveProfile(_ p:LocalProfile,owner:String){let key=owner.trimmingCharacters(in:.whitespacesAndNewlines);guard !key.isEmpty else{return};profiles[key]=p;defaults.set(try? JSONEncoder().encode(profiles),forKey:"profiles")}
    func forget(owner:String){profiles.removeValue(forKey:owner);defaults.set(try? JSONEncoder().encode(profiles),forKey:"profiles")}
    private func normalizedEmail(_ email:String)->String { email.trimmingCharacters(in:.whitespacesAndNewlines).lowercased() }
    func ownerEmail(for peripheralID:UUID)->String? { knownLumoAssociations[peripheralID.uuidString]?.ownerEmail }
    func association(for peripheralID:UUID)->KnownLumoAssociation? { knownLumoAssociations[peripheralID.uuidString] }
    func knownPeripheralIDs()->[UUID] { knownLumoAssociations.values.map(\.peripheralID) }
    func remember(peripheralID:UUID, ownerEmail:String, advertisedName:String?, rssi:Int?) {
        let owner=normalizedEmail(ownerEmail);guard !owner.isEmpty else{return};let key=peripheralID.uuidString
        var item=knownLumoAssociations[key] ?? KnownLumoAssociation(peripheralID:peripheralID,ownerEmail:owner,advertisedName:advertisedName,lastRSSI:rssi,lastSeenAt:Date(),lastConnectedAt:nil)
        item.ownerEmail=owner;item.advertisedName=advertisedName ?? item.advertisedName;item.lastRSSI=rssi ?? item.lastRSSI;item.lastSeenAt=Date();item.lastConnectedAt=Date()
        knownLumoAssociations[key]=item;lastUsedPeripheralID=peripheralID
        defaults.set(try? JSONEncoder().encode(knownLumoAssociations),forKey:"knownLumoAssociations");defaults.set(peripheralID.uuidString,forKey:"lastUsedPeripheralID")
    }
    func forget(peripheralID:UUID) { knownLumoAssociations.removeValue(forKey:peripheralID.uuidString);if lastUsedPeripheralID==peripheralID{lastUsedPeripheralID=nil;defaults.removeObject(forKey:"lastUsedPeripheralID")};defaults.set(try? JSONEncoder().encode(knownLumoAssociations),forKey:"knownLumoAssociations") }
    func continuousSteps(raw:Int, now:Date=Date())->Int { continuous(raw:raw,prefix:"steps",now:now) }
    func continuousHourBaseline(raw:Int, now:Date=Date())->Int { continuous(raw:raw,prefix:"stepsHour",now:now) }
    private func continuous(raw:Int,prefix:String,now:Date)->Int {
        let day=Calendar.current.startOfDay(for:now).timeIntervalSince1970
        let savedDay=defaults.double(forKey:"\(prefix).day");var last=defaults.integer(forKey:"\(prefix).raw");var total=defaults.integer(forKey:"\(prefix).total")
        if savedDay != day { last=0;total=0;defaults.set(day,forKey:"\(prefix).day") }
        total += raw >= last ? raw-last : raw;last=raw
        defaults.set(last,forKey:"\(prefix).raw");defaults.set(total,forKey:"\(prefix).total");return total
    }
    func record(live: LiveState, at date: Date = Date()) {
        let day = Calendar.current.startOfDay(for: date)
        var r = history.first(where: { Calendar.current.isDate($0.day, inSameDayAs: day) }) ?? DailyPostureRecord(day:day,steps:0,distance:0,calories:0,goodSeconds:0,samples:0,goodSamples:0)
        r.steps=max(r.steps,live.steps);r.distance=max(r.distance,live.distance ?? 0);r.calories=max(r.calories,live.calories ?? 0);r.goodSeconds=max(r.goodSeconds,live.goodSeconds)
        if live.angle != nil { r.samples += 1; if live.posture.lowercased() == "good" { r.goodSamples += 1 } }
        history.removeAll { Calendar.current.isDate($0.day, inSameDayAs: day) };history.append(r);history.sort{$0.day<$1.day}
        if history.count > 365 { history.removeFirst(history.count-365) }
        defaults.set(try? JSONEncoder().encode(history),forKey:"postureHistory")
    }
    func clearHistory(){history=[];defaults.removeObject(forKey:"postureHistory")}

    private var localBaselineDay: Double { Calendar.current.startOfDay(for: Date()).timeIntervalSince1970 }
    private func ensureLocalBaselineDay() {
        if defaults.double(forKey: "postureBeacon.localBaseline.day") != localBaselineDay {
            defaults.set(localBaselineDay, forKey: "postureBeacon.localBaseline.day")
            defaults.set(0, forKey: "postureBeacon.localBaseline.steps")
            defaults.set(0.0, forKey: "postureBeacon.localBaseline.calories")
            defaults.set(0, forKey: "postureBeacon.localBaseline.goodSeconds")
        }
    }
    func stepsSinceLocalBaseline(total: Int) -> Int { ensureLocalBaselineDay(); return max(0,total-defaults.integer(forKey:"postureBeacon.localBaseline.steps")) }
    func caloriesSinceLocalBaseline(total: Double) -> Double { ensureLocalBaselineDay(); return max(0,total-defaults.double(forKey:"postureBeacon.localBaseline.calories")) }
    func goodSecondsSinceLocalBaseline(total: Int) -> Int { ensureLocalBaselineDay(); return max(0,total-defaults.integer(forKey:"postureBeacon.localBaseline.goodSeconds")) }
    func resetTodayLocalBaseline(steps:Int, calories:Double, goodSeconds:Int) {
        defaults.set(localBaselineDay,forKey:"postureBeacon.localBaseline.day")
        defaults.set(defaults.integer(forKey:"postureBeacon.localBaseline.steps") + steps,forKey:"postureBeacon.localBaseline.steps")
        defaults.set(defaults.double(forKey:"postureBeacon.localBaseline.calories") + calories,forKey:"postureBeacon.localBaseline.calories")
        defaults.set(defaults.integer(forKey:"postureBeacon.localBaseline.goodSeconds") + goodSeconds,forKey:"postureBeacon.localBaseline.goodSeconds")
    }
}


extension LocalStores {
    func historyExportRows() -> [[String:Any]] {
        history.map { record in
            var row:[String:Any]=[:]
            for field in Mirror(reflecting:record).children {
                guard let name=field.label else{continue}
                if let date=field.value as? Date { row[name]=ISO8601DateFormatter().string(from:date) }
                else if let value=field.value as? String { row[name]=value }
                else if let value=field.value as? Int { row[name]=value }
                else if let value=field.value as? Double { row[name]=value }
                else if let value=field.value as? Bool { row[name]=value }
                else { row[name]=String(describing:field.value) }
            }
            return row
        }
    }
    func clearPreviousHistoryIfSupported() {
        let today=Calendar.current.startOfDay(for:Date())
        history.removeAll { Calendar.current.startOfDay(for:$0.day) < today }
        
    }
}
