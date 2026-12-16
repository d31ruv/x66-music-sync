import SwiftUI

struct LightingView: View {
    @ObservedObject var model: LightingModel

    private var brightnessLevel: Binding<Double> {
        Binding(
            get: { Double(brightnessLevels.lastIndex { Double($0.value) <= model.brightness } ?? 0) },
            set: { model.brightness = Double(brightnessLevels[Int($0)].value) }
        )
    }

    private var statusText: String {
        if model.status.isEmpty && model.effect == nil && model.userColors.isEmpty {
            return "Click Read from Keyboard to load the layout your keys show now"
        }
        if model.hasUnappliedEdits {
            return "Showing your edits. Click Apply to write them to the keyboard."
        }
        if let effect = model.effect, model.choice != model.appliedChoice {
            return "Showing your keyboard live. Click Apply to switch it to \(effect.name)."
        }
        return model.status
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            KeyboardView(colors: model.previewColors, onTap: model.effect == nil ? model.paint : nil)

            GroupBox {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("Mode", selection: $model.choice) {
                        Text("User lighting (per key)").tag(LightingChoice.user)
                        Divider()
                        ForEach(effects, id: \.mode) { Text($0.name).tag(LightingChoice.effect($0.mode)) }
                    }

                    if let effect = model.effect {
                        if effect.hasColor {
                            ColorRow(title: "Color", color: $model.color)
                            Toggle("Colorful", isOn: $model.colorful)
                        }
                        if effect.hasBrightness {
                            LabeledContent("Brightness") {
                            HStack {
                                Slider(value: brightnessLevel, in: 0...Double(brightnessLevels.count - 1), step: 1)
                                Text(brightnessLevels[Int(brightnessLevel.wrappedValue)].title)
                                    .monospacedDigit()
                                    .frame(width: 40, alignment: .trailing)
                            }
                        }
                        }
                        if effect.hasSpeed {
                            LabeledContent("Speed") { Slider(value: $model.speed, in: 0...5, step: 1) }
                        }
                        if !effect.directions.isEmpty {
                            Picker("Direction", selection: $model.direction) {
                                ForEach(effect.directions, id: \.self) { Text($0.title).tag($0) }
                            }
                            .pickerStyle(.segmented)
                        }
                    } else {
                        ColorRow(title: "Brush", color: $model.brush)
                        LabeledContent("Click keys to paint them with the brush") {
                            HStack {
                                Button("Fill All Keys", action: model.fillAll)
                                Button("Read from Keyboard") { model.readFromKeyboard() }
                            }
                        }
                    }
                }
                .padding(8)
            }
            .disabled(model.isBusy)

            HStack {
                Text(statusText).font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("Apply to Keyboard", action: model.apply)
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.isBusy)
            }
        }
        .padding(20)
        .frame(maxHeight: .infinity, alignment: .top)
        .onAppear(perform: model.startLiveView)
        .onDisappear(perform: model.stopLiveView)
        .onChange(of: model.choice) {
            if let effect = model.effect, !effect.directions.contains(model.direction), let first = effect.directions.first {
                model.direction = first
            }
        }
    }
}

struct ColorRow: View {
    let title: String
    @Binding var color: RGB
    @State private var hex = ""

    var body: some View {
        LabeledContent(title) {
            HStack {
                TextField("#RRGGBB", text: $hex)
                    .frame(width: 90)
                    .onSubmit { if let rgb = RGB(hex: hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))) { color = rgb } }
                Text("\(color.r), \(color.g), \(color.b)").monospacedDigit().foregroundStyle(.secondary)
                ColorPicker(title, selection: Binding(get: { color.swiftUI }, set: { color = RGB($0) }), supportsOpacity: false)
                    .labelsHidden()
            }
        }
        .onAppear { hex = "#" + color.hex }
        .onChange(of: color) { hex = "#" + color.hex }
    }
}

struct MainView: View {
    @ObservedObject var sync: SyncModel
    @ObservedObject var lighting: LightingModel

    var body: some View {
        TabView {
            LightingView(model: lighting).tabItem { Text("Lighting") }
            SettingsView(model: sync).tabItem { Text("Music Sync") }
        }
        .padding(.top, 8)
        .frame(minWidth: 720, idealWidth: 860, minHeight: 560)
    }
}
