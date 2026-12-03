import SwiftUI

enum AppUI {
    static let teal = Color(red: 0.0, green: 0.42, blue: 0.42)
    static let mint = Color(red: 0.61, green: 0.94, blue: 0.94)
    static func card<Content:View>(@ViewBuilder _ content:()->Content)->some View {
        VStack(alignment:.leading,spacing:14,content:content)
            .padding(16).frame(maxWidth:.infinity,alignment:.leading)
            .background(.background)
            .clipShape(RoundedRectangle(cornerRadius:18,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:18,style:.continuous).stroke(Color.primary.opacity(0.07)))
    }
    static func title(_ text:String, icon:String)->some View { Label(text,systemImage:icon).font(.headline) }
}

enum AppActionRole { case primary, secondary, destructive }

struct AppActionButton: View {
    var title: String
    var icon: String
    var primary = false
    var destructive = false
    var disabled = false
    var action: () -> Void

    var body: some View {
        Group {
            if primary {
                Button(action: action) { label }
                    .buttonStyle(.borderedProminent)
                    .tint(AppUI.teal)
            } else {
                Button(action: action) { label }
                    .buttonStyle(.bordered)
                    .tint(destructive ? .red : AppUI.teal)
            }
        }
        .disabled(disabled)
        .opacity(disabled ? 0.42 : 1.0)
    }

    private var label: some View {
        Label(title, systemImage: icon)
            .font(.body.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .frame(maxWidth: .infinity, minHeight: 28)
    }
}
