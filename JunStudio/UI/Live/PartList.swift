import JunStudioCore
import SwiftUI

/// ⑤ Part list of the current song with PANIC / TEMPO / TRANSPOSE and PREV / NEXT (spec 5.6.3 ⑤).
struct PartList: View {
    @Bindable var state: AppState
    @State private var editingTempo = false
    @State private var tempoText = ""

    var body: some View {
        RegionPanel {
            HStack(spacing: 6) {
                ToggleKey(title: "PANIC", on: false, color: Theme.danger, width: 80) { state.panic() }
                Button { tempoText = "\(Int(state.currentSong?.tempo ?? 72))"; editingTempo = true } label: {
                    Text("TEMPO \(Int(state.currentSong?.tempo ?? 72))").font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.text).frame(width: 96, height: 36)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Theme.panelRaised))
                }
                .buttonStyle(.plain)
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in
                    state.tapTempo(now: ProcessInfo.processInfo.systemUptime)
                })
                .popover(isPresented: $editingTempo) {
                    TextField("BPM", text: $tempoText).frame(width: 80).padding()
                        .onSubmit { if let v = Double(tempoText) { state.setTempo(v) }; editingTempo = false }
                }
                .accessibilityLabel("템포 \(Int(state.currentSong?.tempo ?? 72))")
                HStack(spacing: 2) {
                    StepButton(symbol: "minus", label: "조옮김 내리기") { state.setTranspose(state.transpose - 1) }
                    Text(state.transpose == 0 ? "±0" : String(format: "%+d", state.transpose))
                        .font(Theme.value).foregroundStyle(Theme.text).frame(width: 30)
                    StepButton(symbol: "plus", label: "조옮김 올리기") { state.setTranspose(state.transpose + 1) }
                }
            }
            VStack(spacing: 2) {
                ForEach(visibleParts, id: \.offset) { i, part in
                    PartRow(name: part.name, current: i == state.cursor.part, category: state.library[part.patch]?.category)
                }
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity)
            HStack(spacing: 6) {
                ToggleKey(title: "▲ PREV", on: false, color: Theme.text, width: 155) { Task { await state.navigate(.prevPart) } }
                ToggleKey(title: "▼ NEXT", on: false, color: Theme.text, width: 155) { Task { await state.navigate(.nextPart) } }
            }
        }
    }
}

extension PartList {
    /// Up to 4 rows, keeping the current part visible (one row of context above it).
    var visibleParts: [(offset: Int, element: Part)] {
        let parts = Array((state.currentSong?.parts ?? []).enumerated())
        guard parts.count > 4 else { return parts }
        let start = min(max(state.cursor.part - 1, 0), parts.count - 4)
        return Array(parts[start..<start + 4])
    }
}

struct PartRow: View {
    let name: String
    let current: Bool
    let category: SoundCategory?

    var body: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2).fill(current ? Theme.text : .clear).frame(width: 4, height: 18)
            Text(current ? "▶" : " ").font(Theme.value).foregroundStyle(Theme.text)
            Text(name).font(.system(size: 14, weight: current ? .bold : .regular)).foregroundStyle(current ? Theme.text : Theme.textMuted)
            Spacer()
            if let category { Circle().fill(Theme.color(category)).frame(width: 8, height: 8) }
        }
        .padding(.horizontal, 6).padding(.vertical, 3)
        .background(RoundedRectangle(cornerRadius: 4).fill(current ? Theme.panelRaised : .clear))
        .accessibilityElement(children: .combine)
        .accessibilityValue(current ? "현재 파트" : "")
    }
}

struct StepButton: View {
    let symbol: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.text)
                .frame(width: 32, height: 36).background(RoundedRectangle(cornerRadius: 6).fill(Theme.panelRaised))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
