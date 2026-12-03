import Foundation
import SwiftUI
import Combine

@MainActor final class AppViewModel: ObservableObject {
    @Published var live=LiveState(); @Published var battery:BatteryState?; @Published var owner=""; @Published var error:String?; @Published var monitoring=false
    @Published var height=""; @Published var weight=""; @Published var gender=""; @Published var age=""
    @Published var deviceInfo:DeviceInfo?; @Published var feedbackSession:FeedbackSessionState?; @Published var notice:String?
    @Published var delayTestCompleted = false
    @Published var sessionDurationMinutes=15; @Published var sessionEndsAt:Date?; @Published var delayTestRemaining:Int?; @Published var delayTestInstruction=""
    let bluetooth=LumoBluetooth(); let stores=LocalStores()
    private var monitorTask:Task<Void,Never>?; private var batteryTask:Task<Void,Never>?; private var sessionTimerTask:Task<Void,Never>?; private var delayTestTask:Task<Void,Never>?; private var cancellables=Set<AnyCancellable>()

    init(){
        bluetooth.objectWillChange.receive(on:RunLoop.main).sink{[weak self] _ in self?.objectWillChange.send()}.store(in:&cancellables)
        bluetooth.$connected.dropFirst().receive(on:RunLoop.main).sink{[weak self] connected in if !connected { self?.clearDeviceState() }}.store(in:&cancellables)
        bluetooth.ownerLookup={[weak stores] id in stores?.ownerEmail(for:id)}
        bluetooth.knownIdentifierProvider={[weak stores] in stores?.lastUsedPeripheralID}
        bluetooth.knownAssociationProvider={[weak stores] id in stores?.association(for:id)}
        bluetooth.connectionReadyHandler={[weak self] id in Task{@MainActor in await self?.bootstrapConnectedDevice(peripheralID:id)}}
        bluetooth.eventHandler={[weak self] type,payload in
            guard type==0x8000,!payload.isEmpty else{return};let data=payload.last==0 ? Data(payload.dropLast()):payload
            guard let message=try? JSONSerialization.jsonObject(with:data) as? [String:Any] else{return}
            Task{@MainActor in self?.handleLiveMessage(message)}
        }
    }

    var setupScopeKey: String? {
        guard let id = bluetooth.connectedPeripheralID else { return nil }
        let normalizedOwner = owner.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalizedOwner.isEmpty else { return nil }
        return id.uuidString + "." + normalizedOwner
    }
    private func setupDefaultsKey(_ item: String) -> String? {
        setupScopeKey.map { "postureBeacon.setup." + $0 + "." + item }
    }
    func setupCompleted(_ item: String) -> Bool {
        guard let key = setupDefaultsKey(item) else { return false }
        return UserDefaults.standard.bool(forKey: key)
    }
    func setSetupCompleted(_ item: String, _ completed: Bool) {
        guard let key = setupDefaultsKey(item) else { return }
        UserDefaults.standard.set(completed, forKey: key)
        objectWillChange.send()
    }
    func resetSetupGuide() {
        for item in ["placement", "aligned", "livePosture", "delayTest"] {
            guard let key = setupDefaultsKey(item) else { continue }
            UserDefaults.standard.removeObject(forKey: key)
        }
        delayTestCompleted = false
        notice = "Setup Guide progress was reset for this sensor and owner. The sensor itself was not changed."
        objectWillChange.send()
    }
    private func bootstrapConnectedDevice(peripheralID:UUID) async {
        do {
            let response=try await bluetooth.query("OWNER_GET");let reported=(response["str"] as? String ?? "").trimmingCharacters(in:.whitespacesAndNewlines)
            let cached=stores.ownerEmail(for:peripheralID)
            if let cached,!reported.isEmpty,cached.caseInsensitiveCompare(reported) != .orderedSame { notice="Owner changed from \(cached) to \(reported). The known-device association was updated." }
            owner=reported;delayTestCompleted = setupCompleted("delayTest")
            if !reported.isEmpty { let d=bluetooth.devices.first{$0.id==peripheralID};stores.remember(peripheralID:peripheralID,ownerEmail:reported,advertisedName:d?.name,rssi:d?.rssi);if let i=bluetooth.devices.firstIndex(where:{$0.id==peripheralID}){bluetooth.devices[i].knownOwnerEmail=reported.lowercased()};loadLocalProfile() }
            deviceInfo=try? LumoProtocol.decodeDeviceInfo(await bluetooth.queryProperty(1))
            battery=try LumoProtocol.decodeBattery(await bluetooth.queryProperty(23))
            await refreshCoachingState();await refreshDelayState();await refreshSessionState();try? await bluetooth.set("GET_LIVE")
        } catch { self.error="Connected, but automatic device refresh failed: \(error.localizedDescription)" }
    }

    private func intValue(_ value:Any?)->Int? { if let n=value as? NSNumber{return n.intValue};if let i=value as? Int{return i};if let s=value as? String{return Int(s)};return nil }
    private func doubleValue(_ value:Any?)->Double? { if let n=value as? NSNumber{return n.doubleValue};if let d=value as? Double{return d};if let s=value as? String{return Double(s)};return nil }
    private func handleLiveMessage(_ m:[String:Any]){
        switch String(describing:m["type"] ?? "") {
        case "REC": let a=String(describing:m["act1"] ?? "—");live.activity=a;let angle=doubleValue(m["angle"]);live.angle=angle;if a=="inactive"||a=="not_worn"||angle==nil{live.posture="not worn"}else if angle!<stores.settings.forward{live.posture="forward"}else if angle!>stores.settings.back{live.posture="back"}else{live.posture="good"}
            if let angle=live.angle, live.posture.lowercased() != "not worn" { setSetupCompleted("livePosture", true); _ = angle }
        case "STEPS": if let v=intValue(m["val"]){live.steps=stores.stepsSinceLocalBaseline(total:stores.continuousSteps(raw:max(0,v)))};live.distance=doubleValue(m["dist"] ?? m["distance"])
        case "STEPSH": if let v=intValue(m["val"]){live.hourBaseline=stores.continuousHourBaseline(raw:max(0,v))}
        case "CALS": if let v=doubleValue(m["val"]){live.calories=stores.caloriesSinceLocalBaseline(total:v)}
        case "TGOOD": if let v=intValue(m["val"] ?? m["sec"]){live.goodSeconds=stores.goodSecondsSinceLocalBaseline(total:max(0,v))}
        case "STARTUP": Task{try? await bluetooth.set("STARTUP_RSP")}
        default: break
        }
        stores.record(live:live)
    }

    func deviceLabel(_ d:DiscoveredLumo)->String{let o=stores.ownerEmail(for:d.id) ?? d.knownOwnerEmail;if let o,!o.isEmpty{return "\(o) · \(d.signalLabel)"};return "Compatible sensor · \(d.shortID) · \(d.signalLabel)"}
    func scan(){bluetooth.scan()};func connect(_ d:DiscoveredLumo){bluetooth.connect(d)};func reconnectLastKnownDevice()->Bool{bluetooth.reconnectKnown(identifier:stores.lastUsedPeripheralID)}
    func disconnect(){clearDeviceState();Task{await bluetooth.restore();bluetooth.disconnect()}}
    private func clearDeviceState(){monitoring=false;monitorTask?.cancel();batteryTask?.cancel();monitorTask=nil;batteryTask=nil;sessionTimerTask?.cancel();delayTestTask?.cancel();sessionTimerTask=nil;delayTestTask=nil;sessionEndsAt=nil;delayTestRemaining=nil;delayTestInstruction="";live=LiveState();battery=nil;deviceInfo=nil;feedbackSession=nil;owner="";height="170";weight="70";gender="";age="30"}
    func refreshBattery(){guard bluetooth.connected else{return};Task{do{battery=try LumoProtocol.decodeBattery(await bluetooth.queryProperty(23))}catch{self.error=error.localizedDescription}}}
    func start(){guard bluetooth.connected,!monitoring else{return};monitoring=true;monitorTask=Task{while !Task.isCancelled{do{try await bluetooth.set("GET_LIVE")}catch{self.error="Monitoring stopped: \(error.localizedDescription)";self.monitoring=false;break};try? await Task.sleep(for:.seconds(4))}}}
    func stop(){guard bluetooth.connected else{clearDeviceState();return};monitoring=false;monitorTask?.cancel();batteryTask?.cancel();Task{await bluetooth.restore()}}
    func readOwner(){guard bluetooth.connected else{return};Task{do{let r=try await bluetooth.query("OWNER_GET");owner=r["str"] as? String ?? "";if let id=bluetooth.connectedPeripheralID,!owner.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty{let d=bluetooth.devices.first{$0.id==id};stores.remember(peripheralID:id,ownerEmail:owner,advertisedName:d?.name,rssi:d?.rssi)};let hadProfile=stores.profile(owner:owner) != nil;loadLocalProfile();notice=hadProfile ? "Profile loaded for \(owner)." : "Owner loaded. No saved local profile was found for \(owner)."}catch{self.error=error.localizedDescription}}}
    func applyOwner() {
        guard bluetooth.connected else { return }
        let requested=owner.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !requested.isEmpty else { error="Enter an owner email before applying it."; return }
        Task {
            do {
                try await bluetooth.set("OWN",[requested,""])
                let r=try await bluetooth.query("OWNER_GET")
                let verified=(r["str"] as? String ?? "").trimmingCharacters(in:.whitespacesAndNewlines)
                guard verified.caseInsensitiveCompare(requested) == .orderedSame else {
                    throw LumoProtocolError.invalidPayload("The sensor reported a different owner after the update")
                }
                owner=verified
                if let id=bluetooth.connectedPeripheralID {
                    let d=bluetooth.devices.first{$0.id==id}
                    stores.remember(peripheralID:id,ownerEmail:verified,advertisedName:d?.name,rssi:d?.rssi)
                }
                let hadProfile = stores.profile(owner:verified) != nil
                loadLocalProfile()
                notice = hadProfile
                    ? "Owner updated and verified as \(verified). The saved local profile was loaded."
                    : "Owner updated and verified as \(verified). No saved local profile exists for this Owner. Choose the profile details below and press Send Profile."
            } catch { self.error="Could not update owner: \(error.localizedDescription)" }
        }
    }
    func loadLocalProfile(){if let p=stores.profile(owner:owner){height="\(p.heightCM)";weight="\(p.weightKG)";gender=p.gender;age="\(p.age)"}else{height="170";weight="70";gender="";age="30"}}
    func sendProfile() {
        guard bluetooth.connected else { return }
        let normalizedOwner = owner.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedOwner.isEmpty else { error = "Load or enter an owner email before sending the profile."; return }
        guard let h=Double(height), (1...300).contains(h) else { error = "Height must be between 1 and 300 cm."; return }
        guard let w=Double(weight), (1...500).contains(w) else { error = "Weight must be between 1 and 500 kg."; return }
        guard let a=Int(age), (0...130).contains(a) else { error = "Age must be between 0 and 130 years."; return }
        guard gender == "m" || gender == "f" else { error = "Choose Female or Male before sending the profile."; return }
        Task {
            do {
                for (name,value) in [("USER_HEIGHT_CM",height),("USER_WEIGHT_KG",weight),("USER_GENDER",gender),("USER_AGE",age)] {
                    try await bluetooth.set(name,[value])
                }
                stores.saveProfile(LocalProfile(heightCM:h,weightKG:w,gender:gender,age:a,savedAt:Date()),owner:normalizedOwner)
                notice = "Profile sent to the sensor and saved locally for \(normalizedOwner)."
            } catch { self.error = "Could not send profile: \(error.localizedDescription)" }
        }
    }

    private func refreshCoachingState() async { do{let r=try await bluetooth.query("CHTOG");if let v=intValue(r["val"]){live.coaching=v != 0}}catch{} }
    func readCoaching(){Task{await refreshCoachingState()}}
    func setCoaching(_ on:Bool){guard bluetooth.connected else{return};Task{do{try await bluetooth.set("CHTOG",[on ? "1":"0"]);let r=try await bluetooth.query("CHTOG");guard let v=intValue(r["val"])else{throw LumoProtocolError.invalidPayload("Could not verify coaching state")};live.coaching=v != 0}catch{self.error="Could not update coaching: \(error.localizedDescription)"}}}
    private func refreshDelayState() async { do{let r=try await bluetooth.query("AL_LEN_GET");live.feedbackDelay=intValue(r["val"])}catch{} }
    func readDelay(){Task{await refreshDelayState()}}
    func setDelay(_ seconds:Int){guard bluetooth.connected else{return};guard [3,5,10,15,30,45,60,120].contains(seconds)else{error="Unsupported feedback delay.";return};Task{do{try await bluetooth.set("ALERTLEN",[String(seconds)]);let r=try await bluetooth.query("AL_LEN_GET");guard let v=intValue(r["val"])else{throw LumoProtocolError.invalidPayload("Could not verify feedback delay")};live.feedbackDelay=v}catch{self.error="Could not update feedback delay: \(error.localizedDescription)"}}}
    private func refreshSessionState() async { do{let r=try await bluetooth.query("BSE_GET");guard let len=intValue(r["len"]),let left=intValue(r["left"]),let good=intValue(r["tgood"])else{return};feedbackSession=FeedbackSessionState(length:len,remaining:left,goodSeconds:good);live.session=left>0 ? "on":"off"}catch{} }
    func readSession(){Task{await refreshSessionState()}}
    func setSession(_ on:Bool){guard bluetooth.connected else{return};Task{do{try await bluetooth.set(on ? "BSE_START":"BSE_END");await refreshSessionState()}catch{self.error="Could not update feedback session: \(error.localizedDescription)"}}}
    func buzz(){guard bluetooth.connected else{return};Task{do{try await bluetooth.set("BUZZ")}catch{self.error="Could not test vibration: \(error.localizedDescription)"}}}
    func startTimedSession(minutes:Int){
        guard bluetooth.connected,[5,15,30,60,240].contains(minutes) else{return}
        sessionDurationMinutes=minutes;sessionTimerTask?.cancel()
        Task{do{
            try await bluetooth.set("BSE_START");await refreshSessionState()
            sessionEndsAt=Date().addingTimeInterval(Double(minutes*60))
            sessionTimerTask=Task{try? await Task.sleep(for:.seconds(minutes*60));guard !Task.isCancelled else{return};try? await bluetooth.set("BSE_END");await refreshSessionState();sessionEndsAt=nil}
        }catch{self.error="Could not start feedback session: \(error.localizedDescription)"}}
    }
    func stopTimedSession(){sessionTimerTask?.cancel();sessionTimerTask=nil;sessionEndsAt=nil;setSession(false)}
    func startDelayTest(seconds:Int){
        guard bluetooth.connected,seconds>0 else{return};delayTestTask?.cancel();delayTestRemaining=seconds;delayTestInstruction="Sit upright, then slouch. The countdown advances only while posture is outside the good range."
        delayTestTask=Task{
            var remaining=seconds
            while remaining>0,!Task.isCancelled{
                try? await Task.sleep(for:.seconds(1));guard !Task.isCancelled else{return}
                let bad=["forward","back"].contains(live.posture.lowercased())
                if bad{remaining-=1;delayTestRemaining=remaining;delayTestInstruction=remaining>0 ? "Hold the slouch for \(remaining) more second\(remaining == 1 ? "" : "s")." : "Delay reached. Sending a test vibration."}
                else{remaining=seconds;delayTestRemaining=seconds;delayTestInstruction="Move outside the good-posture range to begin the countdown."}
            }
            if !Task.isCancelled {
                try? await bluetooth.set("BUZZ")

                delayTestInstruction =
                    "Test complete. A test vibration was sent."

                delayTestCompleted = true
                setSetupCompleted("delayTest", true)

                try? await Task.sleep(for: .seconds(2))

                delayTestRemaining = nil
                delayTestInstruction = ""
            }

            delayTestTask = nil
        }
    }
    func cancelDelayTest(){delayTestTask?.cancel();delayTestTask=nil;delayTestRemaining=nil;delayTestInstruction=""}

}
