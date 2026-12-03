import SwiftUI

struct ProfileView: View {
    @EnvironmentObject var m: AppViewModel

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 14) {
                    AppUI.card {
                        AppUI.title("Owner & Profile", icon: "person.crop.circle")
                        TextField("Owner email", text: $m.owner).textFieldStyle(.roundedBorder)
                        ViewThatFits(in: .horizontal) {
                            HStack { loadProfileButton; applyOwnerButton }
                            VStack { loadProfileButton; applyOwnerButton }
                        }
                    }

                    AppUI.card {
                        AppUI.title("Profile Details", icon: "person.text.rectangle")
                        Text("These values are stored locally for the owner and can be written to the sensor.")
                            .font(.caption).foregroundStyle(.secondary)

                        Stepper(value: heightValue, in: 100...250, step: 1) {
                            valueLabel("Height", "\(heightValue.wrappedValue) cm")
                        }
                        Divider()
                        Stepper(value: weightValue, in: 30...300, step: 1) {
                            valueLabel("Weight", "\(weightValue.wrappedValue) kg")
                        }
                        Divider()
                        Picker("Gender", selection: $m.gender) {
                            Text("Choose…").tag("")
                            Text("Female").tag("f")
                            Text("Male").tag("m")
                        }.pickerStyle(.menu)
                        Divider()
                        Stepper(value: ageValue, in: 13...120, step: 1) {
                            valueLabel("Age", "\(ageValue.wrappedValue) years")
                        }
if m.gender.isEmpty { Text("Choose Female or Male to send the profile.").font(.caption).foregroundStyle(.secondary) }
AppActionButton(title: "Send Profile", icon: "arrow.up.circle", primary: true, disabled: !m.bluetooth.connected || m.gender.isEmpty) { m.sendProfile() }
                    }
                }
                .padding(16)
            }
            .background(Color.primary.opacity(0.025))
            .navigationTitle("Profile")
        }
    }

    private var loadProfileButton: some View {
        AppActionButton(title: "Load Profile", icon: "arrow.down.circle", primary: false, disabled: !m.bluetooth.connected || m.gender.isEmpty) { m.readOwner() }
    }
    private var applyOwnerButton: some View {
        AppActionButton(
            title: "Apply Owner & Verify",
            icon: "checkmark.shield",
            primary: true,
            disabled: !m.bluetooth.connected || m.owner.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        ) { m.applyOwner() }
    }

    private var heightValue: Binding<Int> {
        Binding(get: { min(250, max(100, Int(Double(m.height) ?? 170))) }, set: { m.height = String($0) })
    }
    private var weightValue: Binding<Int> {
        Binding(get: { min(300, max(30, Int(Double(m.weight) ?? 70))) }, set: { m.weight = String($0) })
    }
    private var ageValue: Binding<Int> {
        Binding(get: { min(120, max(13, Int(m.age) ?? 30)) }, set: { m.age = String($0) })
    }
    private func valueLabel(_ title: String, _ value: String) -> some View {
        HStack { Text(title); Spacer(); Text(value).monospacedDigit().foregroundStyle(AppUI.teal) }
    }
}
