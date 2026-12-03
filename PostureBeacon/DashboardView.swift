import SwiftUI
struct DashboardView: View {
    @EnvironmentObject var m:AppViewModel
    var body:some View { NavigationStack { ScrollView { LazyVStack(spacing:12){postureCard;progressCard}.padding(16) }.background(Color.primary.opacity(0.025)).navigationTitle("PostureBeacon") } }
    private var postureCard:some View { AppUI.card {
        HStack{AppUI.title("Posture Compass",icon:"safari");Spacer();Text(monitoringStatus).font(.caption.bold()).foregroundStyle(m.monitoring ? .green:.secondary)}
        ViewThatFits(in:.horizontal){HStack(spacing:24){compass;postureSummary};VStack(spacing:18){compass;postureSummary}}
        ViewThatFits(in:.horizontal){HStack{startButton;stopButton};VStack{startButton;stopButton}}
    }}
    private var compass:some View { ZStack {
        Circle().stroke(Color.primary.opacity(0.08),lineWidth:14)
        Circle().trim(from:0.18,to:0.82).stroke(AngularGradient(colors:[.orange,AppUI.teal,.green,AppUI.teal,.orange],center:.center),style:StrokeStyle(lineWidth:14,lineCap:.round)).rotationEffect(.degrees(90))
        Rectangle().fill(compassColor).frame(width:3,height:54).offset(y:-27).rotationEffect(.degrees(needleAngle)).animation(.easeInOut,value:needleAngle)
        Circle().fill(compassColor).frame(width:12,height:12)
        VStack{Text(m.live.angle.map{String(format:"%.0f°",$0)} ?? "—").font(.title.bold().monospacedDigit());Text(postureTitle).font(.caption.bold()).foregroundStyle(compassColor)}.offset(y:42)
    }.frame(width:170,height:170).accessibilityElement(children:.combine).accessibilityLabel("Posture compass, \(postureTitle)") }
    private var postureSummary:some View { VStack(alignment:.leading,spacing:8){Label(postureTitle,systemImage:m.live.posture.lowercased()=="good" ? "checkmark.circle.fill":"figure.stand").font(.title3.bold()).foregroundStyle(compassColor);Text("Activity: \(activityTitle)").foregroundStyle(.secondary);if let a=m.live.angle{Text("Measured angle \(Int(a))°").font(.caption.monospacedDigit()).foregroundStyle(.secondary)} }.frame(maxWidth:.infinity,alignment:.leading) }
    private var progressCard:some View { AppUI.card { AppUI.title("Daily Progress",icon:"chart.bar.fill");ViewThatFits(in:.horizontal){HStack(spacing:24){ring(title:"Steps",value:stepProgress,detail:"\(m.live.steps.formatted()) / \(m.stores.settings.stepGoal.formatted())");ring(title:"Good posture",value:postureProgress,detail:"\(m.live.goodSeconds/60) / \(m.stores.settings.goodPostureGoalMinutes) min")};VStack{ring(title:"Steps",value:stepProgress,detail:"\(m.live.steps.formatted()) / \(m.stores.settings.stepGoal.formatted())");ring(title:"Good posture",value:postureProgress,detail:"\(m.live.goodSeconds/60) / \(m.stores.settings.goodPostureGoalMinutes) min")}};HStack{metric("This hour",max(0,m.live.steps-m.live.hourBaseline).formatted());metric("Distance",m.live.distance.map{String(format:"%.2f km",$0)} ?? "—");metric("Calories",m.live.calories.map{String(format:"%.0f kcal",$0)} ?? "—")} } }
    private func ring(title:String,value:Double,detail:String)->some View{HStack{ZStack{Circle().stroke(AppUI.mint.opacity(0.5),lineWidth:9);Circle().trim(from:0,to:value).stroke(AppUI.teal,style:StrokeStyle(lineWidth:9,lineCap:.round)).rotationEffect(.degrees(-90));Text("\(Int(value*100))%").font(.headline.monospacedDigit())}.frame(width:74,height:74);VStack(alignment:.leading){Text(title).font(.caption).foregroundStyle(.secondary);Text(detail).font(.headline.monospacedDigit())}}.frame(maxWidth:.infinity,alignment:.leading)}
    private var startButton:some View{AppActionButton(title:"Start Monitoring",icon:"play.fill",primary:true,disabled:m.monitoring || !m.bluetooth.connected){m.start()}}
    private var stopButton:some View{AppActionButton(title:"Stop",icon:"stop.fill",destructive:true,disabled:!m.monitoring || !m.bluetooth.connected){m.stop()}}
    private func metric(_ t:String,_ v:String)->some View{VStack(alignment:.leading){Text(t).font(.caption).foregroundStyle(.secondary);Text(v).monospacedDigit()}.frame(maxWidth:.infinity,alignment:.leading)}
    private var needleAngle:Double{guard let a=m.live.angle else{return 0};return min(70,max(-70,(a-90)*3))}
    private var compassColor:Color{switch m.live.posture.lowercased(){case "good":return .green;case "forward","back":return .orange;default:return .secondary}}
    private var stepProgress:Double{min(1,max(0,Double(m.live.steps)/Double(max(1,m.stores.settings.stepGoal))))}
    private var postureProgress:Double{min(1,max(0,Double(m.live.goodSeconds)/Double(max(60,m.stores.settings.goodPostureGoalMinutes*60))))}
    private var postureTitle:String{switch m.live.posture.lowercased(){case "good":return "Good Posture";case "forward":return "Leaning Forward";case "back":return "Leaning Back";case "not worn":return "Not Worn";default:return "Standby"}}
    private var activityTitle:String{m.live.activity.replacingOccurrences(of:"_",with:" ").capitalized}
    private var monitoringStatus:String{if !m.bluetooth.connected{return "DISCONNECTED"};if m.monitoring{return "LIVE"};return m.live.angle != nil ? "SNAPSHOT":"OFF"}
}
