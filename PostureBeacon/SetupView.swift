import SwiftUI

struct SetupView: View {
    @EnvironmentObject var m: AppViewModel
    @State private var confirmReset = false
    private var liveVerified: Bool { m.setupCompleted("livePosture") }
    private var delayVerified: Bool { m.setupCompleted("delayTest") || m.delayTestCompleted }
    private var coachingConfigured: Bool { m.bluetooth.connected && m.live.coaching != nil && m.live.feedbackDelay != nil }
    private var allVerified: Bool { liveVerified && delayVerified }
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing:12) {
                    manualStep(1,"Place the sensor","Attach the compatible sensor below the collarbone on snug clothing, with the rounded face toward the body.",item:"placement",icon:"figure.stand")
                    automaticStep(2,"Connect the sensor",complete:m.bluetooth.connected,status:m.bluetooth.connected ? "Connected" : "Not connected",detail:m.bluetooth.connected ? "The sensor is connected. No manual check is needed." : "If it is not discoverable, press its physical button once to wake it.",icon:"antenna.radiowaves.left.and.right")
                    manualStep(3,"Align your posture","Sit or stand upright, then double-press the physical sensor. Three short vibrations confirm alignment.",item:"aligned",icon:"scope")
                    automaticStep(4,"Configure coaching",complete:coachingConfigured,status:coachingConfigured ? "Configured" : "Waiting",detail:coachingConfigured ? "Coaching \(m.live.coaching == true ? "On" : "Off") · Delay \(m.live.feedbackDelay ?? 0) s" : "Connect the sensor and choose coaching and delay in Controls.",icon:"waveform")
                    AppUI.card {
                        HStack(alignment:.top,spacing:12) {
                            stepCircle(5,complete:allVerified)
                            VStack(alignment:.leading,spacing:8) {
                                Label("Verify operation",systemImage:"checkmark.seal").font(.headline)
                                verification("Live posture verified",complete:liveVerified,detail:liveVerified ? "A worn posture angle was received successfully." : "Wear the sensor and open Dashboard until a posture angle is received.")
                                verification("Guided delay test completed",complete:delayVerified,detail:delayVerified ? "Test vibration completed." : "Run Guided Delay Test from Controls.")
                            }
                            Spacer()
                        }
                    }
                    AppUI.card {
                        AppUI.title("Setup Guide",icon:"arrow.counterclockwise")
                        Text("Setup progress is stored separately for this sensor and owner. Resetting this guide does not reset or change the physical sensor.").font(.caption).foregroundStyle(.secondary)
                        Button("Reset Setup Guide",role:.destructive){confirmReset=true}.disabled(m.setupScopeKey == nil)
                    }
                    Text("PostureBeacon is an independent interoperability app and is not affiliated with or endorsed by the sensor's original manufacturer.").font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }.padding(16)
            }.navigationTitle("Setup")
        }.confirmationDialog("Reset Setup Guide?",isPresented:$confirmReset,titleVisibility:.visible){
            Button("Reset Setup",role:.destructive){m.resetSetupGuide()}
            Button("Cancel",role:.cancel){}
        } message:{Text("This clears setup progress for the connected sensor and owner. It does not reset the sensor.")}
    }
    private func manualStep(_ number:Int,_ title:String,_ detail:String,item:String,icon:String)->some View {
        let complete=m.setupCompleted(item)
        return AppUI.card { HStack(alignment:.top,spacing:12){stepCircle(number,complete:complete);VStack(alignment:.leading,spacing:4){Label(title,systemImage:icon).font(.headline);Text(detail).font(.caption).foregroundStyle(.secondary)};Spacer();Button{m.setSetupCompleted(item,!complete)}label:{Image(systemName:complete ? "checkmark.square.fill":"square").foregroundStyle(complete ? .blue:.secondary)}.buttonStyle(.plain)} }
    }
    private func automaticStep(_ number:Int,_ title:String,complete:Bool,status:String,detail:String,icon:String)->some View {
        AppUI.card { HStack(alignment:.top,spacing:12){stepCircle(number,complete:complete);VStack(alignment:.leading,spacing:4){Label(title,systemImage:icon).font(.headline);Text(status).font(.caption.bold()).foregroundStyle(complete ? .green:.secondary);Text(detail).font(.caption).foregroundStyle(.secondary)};Spacer();Image(systemName:complete ? "checkmark.circle.fill":"circle").foregroundStyle(complete ? .green:.secondary)} }
    }
    private func stepCircle(_ number:Int,complete:Bool)->some View { Text("\(number)").font(.headline).foregroundStyle(.white).frame(width:40,height:40).background(complete ? Color.green:Color.cyan.opacity(0.75)).clipShape(Circle()) }
    private func verification(_ title:String,complete:Bool,detail:String)->some View { VStack(alignment:.leading,spacing:2){Label(title,systemImage:complete ? "checkmark.circle.fill":"circle").foregroundStyle(complete ? .green:.primary);Text(detail).font(.caption).foregroundStyle(.secondary).padding(.leading,24)} }
}
