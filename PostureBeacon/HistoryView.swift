import SwiftUI
import Charts

struct HistoryView:View{
    @EnvironmentObject var m:AppViewModel
    @State private var metric="Steps"
    private var recent:[DailyPostureRecord]{Array(m.stores.history.suffix(30))}
    var body:some View{NavigationStack{ScrollView{LazyVStack(spacing:12){AppUI.card{
        Picker("Metric",selection:$metric){ForEach(["Steps","Good posture","Calories"],id:\.self){Text($0)}}.pickerStyle(.segmented)
        if recent.isEmpty{ContentUnavailableView("No history yet",systemImage:"chart.bar",description:Text("Connect and monitor to build local daily history."))}else{Chart(recent){r in if metric=="Steps"{BarMark(x:.value("Day",r.day,unit:.day),y:.value("Steps",r.steps)).foregroundStyle(AppUI.teal)}else if metric=="Good posture"{LineMark(x:.value("Day",r.day,unit:.day),y:.value("Minutes",r.goodSeconds/60)).foregroundStyle(.green);PointMark(x:.value("Day",r.day,unit:.day),y:.value("Minutes",r.goodSeconds/60)).foregroundStyle(.green)}else{BarMark(x:.value("Day",r.day,unit:.day),y:.value("Calories",r.calories)).foregroundStyle(.orange)}}.frame(height:260).chartXAxis{AxisMarks(values:.stride(by:.day,count:max(1,recent.count/6))){_ in AxisGridLine();AxisValueLabel(format:.dateTime.month(.abbreviated).day())}}}
    };AppUI.card{AppUI.title("Local History",icon:"externaldrive");Text("Up to 365 daily summaries are stored only in this app. No cloud account is used.").font(.caption).foregroundStyle(.secondary);HistoryExportActions().environmentObject(m)}}.padding(16)}.navigationTitle("History").background(Color.primary.opacity(0.025))}}
}
