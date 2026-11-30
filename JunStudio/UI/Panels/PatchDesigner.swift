import SwiftUI
import JunStudioCore

/// Patch designer (⌘D, spec 5.6.7): up to 6 layers, each a sound taken from an existing patch with its own
/// key range, transpose, volume and sends. `다른 이름으로 저장` writes a user patch; it then shows in the browser.
/// Simplification: sounds come from the library (no plug-in picker or plug-in window yet).
struct PatchDesigner: View {
    @Bindable var state: AppState
    /// Patch to start from (browser `수정`); nil = the current part's patch.
    var start: String?
    var close: () -> Void

    struct SoundChoice: Hashable {
        let patch: String
        let layer: Int
        var label: String
    }

    @State private var name = ""
    @State private var rows: [PatchCatalog.DraftLayer] = []
    @State private var message: String?
    @State private var saved: String?

    private var choices: [SoundChoice] {
        state.library.all.flatMap { p in
            p.layers.indices.map { i in
                SoundChoice(patch: p.name, layer: i,
                            label: p.layers.count == 1 ? p.name : "\(p.name) › \(i + 1). \(p.layers[i].name ?? p.category(ofLayer: i).koName)")
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("패치 디자이너").font(Theme.label).foregroundStyle(Theme.text)
                Spacer()
                Button("지금 패치에서 시작") { startFromCurrent() }.disabled(state.currentPatch == nil)
                Button("닫기") { close() }.keyboardShortcut(.cancelAction)
            }
            TextField("새 패치 이름", text: $name).textFieldStyle(.roundedBorder).frame(maxWidth: 360)
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(rows.indices, id: \.self) { i in layerRow(i) }
                }
            }
            HStack {
                Button { addRow() } label: { Label("레이어 추가", systemImage: "plus") }
                    .disabled(rows.count >= 6 || choices.isEmpty)
                Text("최대 6개").font(Theme.koLabel).foregroundStyle(Theme.textMuted)
                Spacer()
                if let message { Text(message).font(Theme.koLabel).foregroundStyle(Theme.textMuted) }
                if let saved {
                    Button("이 파트에 적용") { Task { await state.applyPatch(saved); close() } }
                        .disabled(state.currentPart == nil)
                }
                Button("다른 이름으로 저장") { save() }
                    .keyboardShortcut("s", modifiers: .command)
                    .disabled(rows.isEmpty || name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(minWidth: 820, minHeight: 560)
        .background(Theme.bg)
        .onAppear { if rows.isEmpty { startFrom(start.flatMap { state.library[$0] } ?? state.currentPatch) } }
    }

    private func layerRow(_ i: Int) -> some View {
        let row = rows[i]
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Circle().fill(Theme.color(row.source.category(ofLayer: row.sourceLayer))).frame(width: 8, height: 8)
                Text("레이어 \(i + 1)").font(Theme.label).foregroundStyle(Theme.text)
                Picker("소리", selection: Binding(
                    get: { SoundChoice(patch: row.source.name, layer: row.sourceLayer, label: "") },
                    set: { c in if let p = state.library[c.patch] { rows[i] = PatchCatalog.DraftLayer(source: p, sourceLayer: c.layer) } }
                )) {
                    ForEach(choices, id: \.self) { c in Text(c.label).tag(SoundChoice(patch: c.patch, layer: c.layer, label: "")) }
                }
                .frame(maxWidth: 380)
                Spacer()
                Button(role: .destructive) { rows.remove(at: i) } label: { Image(systemName: "trash") }.buttonStyle(.plain)
            }
            HStack(spacing: 16) {
                Stepper("낮은 음 \(Self.noteName(row.keyRange.lowerBound))", value: Binding(
                    get: { Int(row.keyRange.lowerBound) },
                    set: { rows[i].keyRange = UInt8($0)...max(UInt8($0), rows[i].keyRange.upperBound) }), in: 0...127)
                Stepper("높은 음 \(Self.noteName(row.keyRange.upperBound))", value: Binding(
                    get: { Int(row.keyRange.upperBound) },
                    set: { rows[i].keyRange = min(UInt8($0), rows[i].keyRange.lowerBound)...UInt8($0) }), in: 0...127)
                Stepper("트랜스포즈 \(row.transpose > 0 ? "+" : "")\(row.transpose)", value: $rows[i].transpose, in: -24...24)
            }
            .font(Theme.koLabel)
            HStack(spacing: 16) {
                slider("볼륨 \(String(format: "%.1f", row.volumeDb)) dB", $rows[i].volumeDb, -30...6)
                slider("리버브 \(Int(row.reverbSend * 100))%", $rows[i].reverbSend, 0...1)
                slider("딜레이 \(Int(row.delaySend * 100))%", $rows[i].delaySend, 0...1)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.border))
    }

    private func slider(_ title: String, _ v: Binding<Double>, _ r: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(Theme.koLabel).foregroundStyle(Theme.textMuted)
            Slider(value: v, in: r).frame(width: 180)
        }
    }

    private func startFromCurrent() { startFrom(state.currentPatch) }

    private func startFrom(_ p: Patch?) {
        guard let p else { return }
        rows = p.layers.indices.map { PatchCatalog.DraftLayer(source: p, sourceLayer: $0) }
        name = p.name + " 내 버전"
        saved = nil
    }

    private func addRow() {
        let base = rows.last?.source ?? state.library.all.first
        guard let base else { return }
        rows.append(PatchCatalog.DraftLayer(source: base, sourceLayer: rows.last?.sourceLayer ?? 0))
    }

    private func save() {
        do {
            let p = try PatchCatalog.build(name: name, layers: rows)
            if let error = state.saveDesignedPatch(p) {
                message = error
                saved = nil
            } else {
                message = "'\(p.name)' 저장했어요. 패치 브라우저(⌘B)에서도 고를 수 있어요."
                saved = p.name
            }
        } catch {
            message = "레이어를 1~6개 넣고 이름을 적어 주세요"
        }
    }

    /// MainStage naming: C3 = MIDI 60 (spec 5.5).
    static func noteName(_ n: UInt8) -> String {
        let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        return names[Int(n) % 12] + String(Int(n) / 12 - 2)
    }
}
