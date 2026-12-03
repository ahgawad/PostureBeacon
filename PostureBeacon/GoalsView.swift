import SwiftUI
struct GoalsView:View{
    @EnvironmentObject var m:AppViewModel
    @State private var stepGoal=10_000;@State private var postureGoal=240;@State private var forwardAngle=85;@State private var backAngle=95;@State private var loaded=false
    var body:some View{NavigationStack{ScrollView{LazyVStack(spacing:12){
        AppUI.card{AppUI.title("Daily Goals",icon:"target");Text("Stored on this Apple device only; not written to the sensor.").font(.caption).foregroundStyle(.secondary);Stepper(value:$stepGoal,in:100...50_000,step:100){valueLabel("Step goal","\(stepGoal.formatted()) steps")};Divider();Stepper(value:$postureGoal,in:15...720,step:15){valueLabel("Good-posture goal","\(postureGoal) min")}}
        AppUI.card{AppUI.title("Display Thresholds",icon:"angle");Text("Used locally to interpret live angles; these do not recalibrate the sensor.").font(.caption).foregroundStyle(.secondary);Stepper(value:$forwardAngle,in:0...179){valueLabel("Forward threshold","\(forwardAngle)°")};Divider();Stepper(value:$backAngle,in:1...180){valueLabel("Back threshold","\(backAngle)°")};if forwardAngle>=backAngle{Label("Forward must be lower than back.",systemImage:"exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)}else{Text("Good posture: \(forwardAngle)°–\(backAngle)°").font(.caption).foregroundStyle(.secondary)}}
        AppActionButton(title:"Save",icon:"checkmark",primary:true,disabled:forwardAngle>=backAngle){save()}
    }.padding(16)}.background(Color.primary.opacity(0.025)).navigationTitle("Goals").onAppear{loadOnce()}}}
    private func loadOnce(){guard !loaded else{return};stepGoal=m.stores.settings.stepGoal;postureGoal=m.stores.settings.goodPostureGoalMinutes;forwardAngle=Int(m.stores.settings.forward.rounded());backAngle=Int(m.stores.settings.back.rounded());loaded=true}
    private func save(){guard forwardAngle<backAngle else{return};m.stores.settings.stepGoal=stepGoal;m.stores.settings.goodPostureGoalMinutes=postureGoal;m.stores.settings.forward=Double(forwardAngle);m.stores.settings.back=Double(backAngle);m.stores.saveSettings();m.notice="Local goals and display thresholds saved."}
    private func valueLabel(_ t:String,_ v:String)->some View{HStack{Text(t);Spacer();Text(v).monospacedDigit().foregroundStyle(AppUI.teal)}}
}
