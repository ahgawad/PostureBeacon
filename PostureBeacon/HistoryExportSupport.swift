import SwiftUI
import Foundation

struct HistoryExportActions: View {
    @EnvironmentObject var m: AppViewModel
    @State private var csvURL: URL?
    @State private var jsonURL: URL?
    @State private var confirmClear = false
    @State private var confirmBaseline = false
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            ViewThatFits(in:.horizontal) {
                HStack { exportButtons }
                VStack { exportButtons }
            }
            Button("Clear Previous History",role:.destructive){confirmClear=true}
            Button("Reset Today's Local Baseline",role:.destructive){confirmBaseline=true}
            Text("These are local app operations. They do not reset or erase the physical sensor.").font(.caption2).foregroundStyle(.secondary)
        }
        .confirmationDialog("Clear previous history?",isPresented:$confirmClear){
            Button("Clear Previous History",role:.destructive){m.stores.clearPreviousHistoryIfSupported()}
            Button("Cancel",role:.cancel){}
        }
        .confirmationDialog("Reset today's local baseline?",isPresented:$confirmBaseline){
            Button("Reset Today's Baseline",role:.destructive){m.stores.resetTodayLocalBaseline(steps:m.live.steps,calories:m.live.calories ?? 0,goodSeconds:m.live.goodSeconds);m.notice="Today's local baseline was reset. The sensor was not changed."}
            Button("Cancel",role:.cancel){}
        }
    }
    @ViewBuilder private var exportButtons: some View {
        if let csvURL { ShareLink(item:csvURL){Label("Export CSV",systemImage:"tablecells")} }
        else { Button{csvURL=HistoryFileExporter.csv(from:m.stores)}label:{Label("Prepare CSV",systemImage:"tablecells")} }
        if let jsonURL { ShareLink(item:jsonURL){Label("Export JSON",systemImage:"curlybraces")} }
        else { Button{jsonURL=HistoryFileExporter.json(from:m.stores)}label:{Label("Prepare JSON",systemImage:"curlybraces")} }
    }
}

enum HistoryFileExporter {
    static func json(from stores:LocalStores)->URL? { write(Array(stores.historyExportRows()),ext:"json",data:{ try JSONSerialization.data(withJSONObject:$0,options:[.prettyPrinted,.sortedKeys]) }) }
    static func csv(from stores:LocalStores)->URL? {
        let rows=stores.historyExportRows();guard let first=rows.first else{return nil};let keys=first.keys.sorted();var lines=[keys.joined(separator:",")]
        for row in rows { lines.append(keys.map{csvCell(String(describing:row[$0] ?? ""))}.joined(separator:",")) }
        return writeText(lines.joined(separator:"\n"),ext:"csv")
    }
    private static func csvCell(_ s:String)->String { let q=s.replacingOccurrences(of:"\"",with:"\"\"");return (s.contains(",")||s.contains("\"")||s.contains("\n")) ? "\"\(q)\"":q }
    private static func write(_ value:Any,ext:String,data:(Any)throws->Data)->URL? { do{return try writeData(data(value),ext:ext)}catch{return nil} }
    private static func writeText(_ text:String,ext:String)->URL? { try? writeData(Data(text.utf8),ext:ext) }
    private static func writeData(_ data:Data,ext:String)throws->URL { let url=FileManager.default.temporaryDirectory.appendingPathComponent("PostureBeacon-History-\(ISO8601DateFormatter().string(from:Date()).replacingOccurrences(of:":",with:"-")).\(ext)");try data.write(to:url,options:.atomic);return url }
}
