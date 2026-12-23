import SwiftUI
import UniformTypeIdentifiers

struct LightingView: View {
    @ObservedObject var model: LightingModel
    @State private var isNamingLayout = false
    @State private var layoutName = ""
    @State private var isConfirmingDelete = false

    private func importLayout() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        model.importLayout(from: url)
    }

    private func exportLayout() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "\(model.selectedLayout ?? "User lighting").json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        model.exportLayout(to: url)
    }

    private var brightnessLevel: Binding<Double> {
        Binding(
            get: { Double(brightnessLevels.lastIndex { Double($0.value) <= model.brightness } ?? 0) },
            set: { model.brightness = Double(brightnessLevels[Int($0)].value) }
        )
    }

    private var brightnessRow: some View {
        LabeledContent("Brightness") {
            HStack {
                Slider(value: brightnessLevel, in: 0...Double(brightnessLevels.count - 1), step: 1)
                Text(brightnessLevels[Int(brightnessLevel.wrappedValue)].title)
                    .monospacedDigit()
                    .frame(width: 40, alignment: .trailing)
            }
        }
    }

    private var statusText: String {
        if model.status.isEmpty && model.effect == nil && model.userColors.isEmpty {
            return "Click Read from Keyboard to load the layout your keys show now"
        }
        if model.hasUnappliedEdits {
            return "Showing your edits. Click Apply to write them to the keyboard."
        }
        if let effect = model.effect, model.choice != model.appliedChoice {
            return "Click Apply to switch the keyboard to \(effect.name)."
        }
        if model.choice == .artwork, model.appliedChoice != .artwork {
            return "Click Apply to follow the artwork of what's playing."
        }
        return model.status
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            KeyboardView(colors: model.previewColors, onTap: model.choice == .user ? model.paint : nil)

            GroupBox {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("Mode", selection: $model.choice) {
                        Text("User lighting (per key)").tag(LightingChoice.user)
                        Text("Album Artwork (follows what's playing)").tag(LightingChoice.artwork)
                        Divider()
                        ForEach(effects, id: \.mode) { Text($0.name).tag(LightingChoice.effect($0.mode)) }
                    }

                    if let effect = model.effect {
                        if effect.hasColor {
                            ColorRow(title: "Color", color: $model.color)
                            Toggle("Colorful", isOn: $model.colorful)
                        }
                        if effect.hasBrightness {
                            brightnessRow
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
                    } else if model.choice == .artwork {
                        Text("The whole keyboard takes the main color of the song's cover, from any player. It pauses while Music Sync runs.")
                            .foregroundStyle(.secondary)
                        brightnessRow
                    } else {
                        LabeledContent("Saved layout") {
                            HStack {
                                Picker("Saved layout", selection: $model.selectedLayout) {
                                    Text("Unsaved").tag(String?.none)
                                    ForEach(model.savedLayouts.keys.sorted(), id: \.self) { Text($0).tag(Optional($0)) }
                                }
                                .labelsHidden()
                                Button("Save…") {
                                    layoutName = model.selectedLayout ?? ""
                                    isNamingLayout = true
                                }
                                Button("Delete…") { isConfirmingDelete = true }
                                    .disabled(model.selectedLayout == nil)
                                Button("Import…", action: importLayout)
                                Button("Export…", action: exportLayout)
                            }
                        }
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
        .alert("Save Layout", isPresented: $isNamingLayout) {
            TextField("Name", text: $layoutName)
            Button("Save") { model.saveLayout(named: layoutName.trimmingCharacters(in: .whitespaces)) }
                .disabled(layoutName.trimmingCharacters(in: .whitespaces).isEmpty)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Saving under an existing name replaces that layout.")
        }
        .confirmationDialog("Delete \"\(model.selectedLayout ?? "")\"?", isPresented: $isConfirmingDelete) {
            Button("Delete", role: .destructive, action: model.deleteSelectedLayout)
        } message: {
            Text("This removes it from the app only. Your keyboard keeps its colors.")
        }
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
