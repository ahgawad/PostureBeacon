import SwiftUI
struct ControlsView: View {
    @EnvironmentObject var m:AppViewModel
    @State private var delay=15
    @State private var sessionMinutes=15
    @State private var confirmSession:Bool?
    var body:some View {
        NavigationStack {
            ScrollView { LazyVStack(spacing:12) {
                AppUI.card {
                    HStack { AppUI.title("Coaching",icon:"figure.mind.and.body");Spacer();coachingBadge }
                    HStack(spacing:10) {
                        AppActionButton(title:"Turn On",icon:"checkmark.circle",primary:m.live.coaching != true,disabled:!m.bluetooth.connected || m.live.coaching == true){m.setCoaching(true)}
                        AppActionButton(title:"Turn Off",icon:"xmark.circle",destructive:true,disabled:!m.bluetooth.connected || m.live.coaching == false){m.setCoaching(false)}
                    }
                }
                AppUI.card {
                    HStack { AppUI.title("Feedback Delay",icon:"waveform");Spacer();if m.bluetooth.connected,let v=m.live.feedbackDelay{Text("Device: \(v) s").font(.caption.bold()).foregroundStyle(AppUI.teal)} }
                    Picker("Delay before vibration",selection:$delay){ForEach([3,5,10,15,30,45,60,120],id:\.self){Text("\($0) s")}}
                    AppActionButton(title:"Apply Delay",icon:"timer",primary:true,disabled:!m.bluetooth.connected){m.setDelay(delay)}
                    AppActionButton(title:"Test Vibration",icon:"wave.3.right",disabled:!m.bluetooth.connected){m.buzz()}
                }
                AppUI.card {
                    AppUI.title("Timed Coaching Session",icon:"clock")
                    Picker("Session duration",selection:$sessionMinutes){ForEach([5,15,30,60,240],id:\.self){Text($0<60 ? "\($0) min" : "\($0/60) hr")}}
                    if let s=m.feedbackSession { HStack{metric("Remaining","\(s.remaining) s");metric("Good posture","\(s.goodSeconds) s")} }
                    if let end=m.sessionEndsAt { Text("App timer ends \(end.formatted(date:.omitted,time:.shortened)). Keep the app connected for automatic stop.").font(.caption).foregroundStyle(.secondary) }
                    HStack(spacing:10) {
                        AppActionButton(title:"Start Session",icon:"play.fill",primary:m.feedbackSession?.isRunning != true,disabled:!m.bluetooth.connected || m.feedbackSession == nil || m.feedbackSession?.isRunning == true){confirmSession=true}
                        AppActionButton(title:"Stop Session",icon:"stop.fill",destructive:true,disabled:!m.bluetooth.connected || m.feedbackSession == nil || m.feedbackSession?.isRunning != true){confirmSession=false}
                    }
                }
                AppUI.card {
                    AppUI.title("Guided Delay Test",icon:"hourglass")
                    Text(m.delayTestInstruction.isEmpty ? "Sit upright, start the test, then slouch. The app counts only while posture is outside your local good range." : m.delayTestInstruction).font(.caption).foregroundStyle(.secondary)
                    if let r=m.delayTestRemaining { Text("\(r)").font(.system(size:44,weight:.bold,design:.rounded)).monospacedDigit().frame(maxWidth:.infinity) }
                    HStack {
                        AppActionButton(
                            title: "Start Test",
                            icon: "play.circle",
                            primary: true,
                            disabled: !m.bluetooth.connected ||
                                      m.delayTestRemaining != nil
                        ) {
                            m.startDelayTest(seconds: delay)
                        }

                        if let remaining = m.delayTestRemaining, remaining > 0 {
                            AppActionButton(
                                title: "Cancel",
                                icon: "xmark"
                            ) {
                                m.cancelDelayTest()
                            }
                        }
                    }
                }
            }.padding(16) }.background(Color.primary.opacity(0.025)).navigationTitle("Controls")
            .onAppear{if let v=m.live.feedbackDelay{delay=v};sessionMinutes=m.sessionDurationMinutes}
            .onChange(of:m.live.feedbackDelay){_,v in if let v{delay=v}}
            .confirmationDialog(confirmSession == true ? "Start timed coaching session?":"Stop coaching session?",isPresented:Binding(get:{confirmSession != nil},set:{if !$0{confirmSession=nil}}),titleVisibility:.visible){
                Button(confirmSession == true ? "Start \(sessionMinutes)-minute Session":"Stop Session",role:confirmSession == true ? nil:.destructive){if confirmSession == true{m.startTimedSession(minutes:sessionMinutes)}else{m.stopTimedSession()};confirmSession=nil}
                Button("Cancel",role:.cancel){confirmSession=nil}
            }
        }
    }
    @ViewBuilder private var coachingBadge:some View { if !m.bluetooth.connected{Label("Not connected",systemImage:"antenna.radiowaves.left.and.right.slash").font(.caption.bold()).foregroundStyle(.secondary)}else if let c=m.live.coaching{Label(c ? "On":"Off",systemImage:c ? "checkmark.circle.fill":"minus.circle.fill").font(.caption.bold()).foregroundStyle(c ? .green:.secondary)}else{ProgressView().controlSize(.small)} }
    private func metric(_ title:String,_ value:String)->some View{VStack(alignment:.leading,spacing:2){Text(title).font(.caption).foregroundStyle(.secondary);Text(value).monospacedDigit()}.frame(maxWidth:.infinity,alignment:.leading)}
}
