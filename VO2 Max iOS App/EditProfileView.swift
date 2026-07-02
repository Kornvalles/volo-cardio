import SwiftUI

/// Lets the user override the age/sex used for the fitness-level calculation,
/// in case the Health app's demographics are missing or they want to compare.
struct EditProfileView: View {
    @EnvironmentObject var health: HealthKitManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(isOn: $health.useManualProfile.animation(.easeInOut)) {
                        Label("Use a custom profile", systemImage: "slider.horizontal.3")
                    }
                } footer: {
                    Text("By default your age and sex come from the Health app. Turn this on to set them manually for the level calculation.")
                }

                if health.useManualProfile {
                    Section("Custom Profile") {
                        Stepper(value: $health.manualAge, in: 10...100) {
                            HStack {
                                Label("Age", systemImage: "calendar")
                                Spacer()
                                Text("\(health.manualAge)")
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                        }

                        Picker(selection: $health.manualSexIsMale) {
                            Text("Male").tag(true)
                            Text("Female").tag(false)
                        } label: {
                            Label("Biological sex", systemImage: "person.fill")
                        }
                        .pickerStyle(.segmented)
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                Section("Currently Using") {
                    LabeledContent("Age", value: "\(health.effectiveAge)")
                    LabeledContent("Biological sex", value: health.effectiveSex == .male ? "Male" : "Female")
                    if let date = health.latestSampleDate {
                        LabeledContent("Last reading", value: date.formatted(date: .abbreviated, time: .omitted))
                    }
                    LabeledContent("Source", value: health.useManualProfile ? "Custom" : "Health app")
                }
            }
            .navigationTitle("Edit Info")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }
}
