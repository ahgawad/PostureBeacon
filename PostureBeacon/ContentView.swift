import SwiftUI

struct ContentView:View{
    @EnvironmentObject var m:AppViewModel
    var body:some View{TabView{
        DashboardView().tabItem{Label("Dashboard",systemImage:"safari")}
        DeviceView().tabItem{Label("Device",systemImage:"sensor.tag.radiowaves.forward")}
        ControlsView().tabItem{Label("Controls",systemImage:"slider.horizontal.3")}
        GoalsView().tabItem{Label("Goals",systemImage:"target")}
        HistoryView().tabItem{Label("History",systemImage:"chart.xyaxis.line")}
        SetupView().tabItem{Label("Setup",systemImage:"list.bullet.clipboard")}
        ProfileView().tabItem{Label("Profile",systemImage:"person.crop.circle")}
    }.safeAreaInset(edge:.top){if let notice=m.notice{HStack{Image(systemName:"info.circle.fill");Text(notice).font(.caption);Spacer();Button{m.notice=nil}label:{Image(systemName:"xmark")}.buttonStyle(.borderless)}.padding(10).background(.thinMaterial).clipShape(RoundedRectangle(cornerRadius:12)).padding(.horizontal,12)}}
    .alert("PostureBeacon",isPresented:Binding(get:{m.error != nil},set:{if !$0{m.error=nil}})){Button("OK"){} }message:{Text(m.error ?? "")}}
}
