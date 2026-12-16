import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: SyncModel

    var body: some View {
        Form {
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Music Sync").font(.headline)
                        Text(model.status).font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("Music Sync", isOn: Binding(get: { model.isRunning }, set: { _ in model.toggle() }))
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
            }

            Section("Lighting") {
                Picker("Colors", selection: $model.rhythm) {
                    ForEach(Rhythm.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Background", selection: $model.background) {
                    ForEach(SyncModel.backgrounds, id: \.self) { Text($0.capitalized).tag($0) }
                }
                LabeledContent("Background brightness") {
                    Slider(value: $model.backgroundBrightness, in: 0...100)
                }
                .disabled(model.background == "off")
                LabeledContent("Sensitivity") {
                    Slider(value: $model.gain, in: 0.4...2.5)
                }
            }

            Section("Keyboard") {
                Picker("Connection", selection: $model.connection) {
                    ForEach(Connection.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize()
    }
}
