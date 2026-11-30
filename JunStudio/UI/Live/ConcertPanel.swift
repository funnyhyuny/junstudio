import AppKit
import JunStudioCore
import SwiftUI

/// ⑤ Bottom-left concert panel (spec 5.6.3 ⑤), laid out like the reference template:
/// app mark + song info + status on the left with PANIC / TEMPO / TRANSPOSE under it,
/// the preset list (song – part, LCD style) on the right with PREV / NEXT under it.
struct ConcertPanel: View {
    @Bindable var state: AppState
    @State private var editingTempo = false
    @State private var tempoText = ""

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                header
                songInfo
                StatusLights(state: state)
                Spacer(minLength: 0)
                HStack(alignment: .top, spacing: 14) {
                    ToggleKey(title: "Panic", on: false, color: Theme.danger, width: 52) { state.panic() }
                    tempoKey
                    Knob(label: "Transpose", koLabel: "조옮김", value: Double(state.transpose + 12) / 24, defaultValue: 0.5,
                         color: Theme.lime, size: 38,
                         valueText: state.transpose == 0 ? "±0" : String(format: "%+d", state.transpose),
                         onChange: { state.setTranspose(Int(($0 * 24 - 12).rounded())) })
                }
            }
            .frame(width: 370, alignment: .leading)
            VStack(spacing: 8) {
                PresetLCD(state: state)
                HStack(spacing: 8) {
                    navKey("▲ Prev", "이전 파트", .prevPart, labelFirst: true)
                    Spacer()
                    navKey("Next ▼", "다음 파트", .nextPart, labelFirst: false)
                }
            }
        }
        .stagePanel()
        .overlay(RoundedRectangle(cornerRadius: Theme.radius).stroke(Theme.danger, lineWidth: state.outputMissing ? 3 : 0))
    }

    private var header: some View {
        HStack(spacing: 6) {
            LockButton(state: state)
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 30, height: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text("JUNSTUDIO").font(.system(size: 21, weight: .heavy).width(.condensed)).foregroundStyle(Theme.text)
                Text("WORSHIP KEYS \(Self.version)").font(.system(size: 8, weight: .medium)).tracking(1).foregroundStyle(Theme.textMuted)
            }
            .fixedSize()
            Spacer(minLength: 4)
            if !state.problems.isEmpty { ProblemBadge(state: state) }
            if !state.locked {
                UpdateButton(updater: state.updater)
                IconButton(system: "list.bullet.rectangle", label: "셋리스트 (⌘L)") { state.openPanel(.setlist) }
                IconButton(system: "square.grid.2x2", label: "패치 브라우저 (⌘B)") { state.openPanel(.browser) }
                IconButton(system: "slider.horizontal.3", label: "패치 디자이너 (⌘D)") { state.designerStart = nil; state.openPanel(.designer) }
                IconButton(system: "gearshape", label: "설정 (⌘,)") { state.openPanel(.settings) }
            }
        }
    }

    /// Key / tempo of the current song; its title is already in the preset list.
    private var songInfo: some View {
        Group {
            if let song = state.currentSong {
                Text("\(state.cursor.song + 1)/\(state.setList.songs.count) · \(detail(song))")
            } else {
                Text("셋리스트가 비어 있어요")
            }
        }
        .font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.textMuted).lineLimit(1)
    }

    private var tempoKey: some View {
        let bpm = Int(state.currentSong?.tempo ?? 72)
        return Button { tempoText = "\(bpm)"; editingTempo = true } label: {
            VStack(spacing: 4) {
                ButtonFace(on: false, color: Theme.text, width: 52)
                Text("TEMPO").font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.text.opacity(0.85))
                Text("\(bpm)").font(Theme.value).foregroundStyle(Theme.textMuted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in
            state.tapTempo(now: ProcessInfo.processInfo.systemUptime)
        })
        .popover(isPresented: $editingTempo) {
            TextField("BPM", text: $tempoText).frame(width: 80).padding()
                .onSubmit { if let v = Double(tempoText) { state.setTempo(v) }; editingTempo = false }
        }
        .accessibilityLabel("템포 \(bpm)")
    }

    private func navKey(_ title: String, _ label: String, _ cmd: NavCommand, labelFirst: Bool) -> some View {
        Button { Task { await state.navigate(cmd) } } label: {
            HStack(spacing: 6) {
                if labelFirst { Text(title.uppercased()).font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.text.opacity(0.85)) }
                ButtonFace(on: false, color: Theme.text, width: 56, height: 22)
                if !labelFirst { Text(title.uppercased()).font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.text.opacity(0.85)) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func detail(_ song: Song) -> String {
        let key = state.transpose == 0 ? "Key \(song.key.name)" : "Key \(song.key.name) → \(song.key.transposed(state.transpose).name)"
        return "\(state.currentPart?.name ?? "-") · \(key) · \(Int(song.tempo)) BPM"
    }

    static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
}

/// Preset list: every song – part of the set in one LCD list, current row highlighted green.
/// Parts named after their preset show just the preset name.
/// Clicking a row jumps there (not while locked).
struct PresetLCD: View {
    @Bindable var state: AppState
    static let rows = 7

    var body: some View {
        let all = entries
        let current = all.firstIndex { $0.cursor == state.cursor } ?? 0
        let start = min(max(current - 1, 0), max(all.count - Self.rows, 0))
        VStack(spacing: 1) {
            ForEach(all[start..<min(start + Self.rows, all.count)], id: \.cursor) { e in
                let on = e.cursor == state.cursor
                Button { Task { await state.go(to: e.cursor) } } label: {
                    Text(e.title).font(.system(size: 13, weight: on ? .semibold : .regular))
                        .foregroundStyle(Theme.text.opacity(on ? 1 : 0.85)).lineLimit(1)
                        .frame(maxWidth: .infinity).frame(height: 20)
                        .background(RoundedRectangle(cornerRadius: 2).fill(on ? AnyShapeStyle(LinearGradient(
                            colors: [Theme.lcdHighlight.opacity(1), Theme.lcdHighlight.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                            : AnyShapeStyle(Color.clear)))
                        .overlay(RoundedRectangle(cornerRadius: 2).stroke(on ? Theme.lcdHighlight.opacity(0.9) : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(state.locked)
                .accessibilityValue(on ? "현재" : "")
            }
            if all.isEmpty { Text("셋리스트가 비어 있어요").font(.system(size: 13)).foregroundStyle(Theme.textDim).padding(.top, 8) }
            Spacer(minLength: 0)
        }
        .padding(4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 3).fill(Color(hex: 0x070707)))
        .overlay(RoundedRectangle(cornerRadius: 3).stroke(.black))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("곡과 파트 목록")
    }

    private var entries: [(cursor: SetCursor, title: String)] {
        state.setList.songs.enumerated().flatMap { s, song in
            // A part named after its preset is a preset row: show the preset name alone, like a patch list.
            song.parts.enumerated().map { p, part in
                (SetCursor(song: s, part: p), part.name == part.patch ? part.name : "\(song.title) – \(part.name)")
            }
        }
    }
}

struct IconButton: View {
    let system: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: system).font(.system(size: 14)).foregroundStyle(Theme.text)
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 4).fill(Theme.panelRaised))
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Lock: tap to lock; hold 1 s to unlock with a filling ring (spec 5.6.6).
struct LockButton: View {
    @Bindable var state: AppState
    @State private var progress = 0.0
    @State private var holdTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            Circle().fill(state.locked ? Theme.warn : Theme.panelRaised).frame(width: 30, height: 30)
            Circle().trim(from: 0, to: progress).stroke(Theme.text, lineWidth: 3).rotationEffect(.degrees(-90)).frame(width: 34, height: 34)
            Image(systemName: state.locked ? "lock.fill" : "lock.open").font(.system(size: 13, weight: .semibold))
                .foregroundStyle(state.locked ? Theme.bg : Theme.text)
        }
        .frame(width: 36, height: 36)
        .contentShape(Circle())
        .onLongPressGesture(minimumDuration: 1.0, pressing: { pressing in
            guard state.locked else { return }
            holdTask?.cancel()
            if pressing {
                holdTask = Task { @MainActor in
                    let start = Date()
                    while !Task.isCancelled {
                        progress = min(1, Date().timeIntervalSince(start))
                        try? await Task.sleep(for: .milliseconds(16))
                    }
                }
            } else {
                progress = 0
            }
        }, perform: {
            holdTask?.cancel()
            progress = 0
            if state.locked { state.setLocked(false) }
        })
        .simultaneousGesture(TapGesture().onEnded { if !state.locked { state.setLocked(true) } })
        .accessibilityLabel(state.locked ? "잠금 해제 (1초 길게 누르기)" : "예배 잠금")
        .accessibilityAddTraits(.isButton)
    }
}

/// MIDI light, CPU + heat, output meter, device name.
struct StatusLights: View {
    @Bindable var state: AppState

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 4) {
                Circle().fill(state.midiActive ? Theme.ok : Theme.border).frame(width: 9, height: 9)
                Text("MIDI").font(Theme.value).foregroundStyle(Theme.textMuted)
            }
            HStack(spacing: 4) {
                Text("CPU \(Int((state.dspLoad * 100).rounded()))%").font(Theme.value)
                    .foregroundStyle(Theme.status(cpuColor(state.dspLoad)))
                if state.thermalSerious {
                    Image(systemName: "thermometer.high").foregroundStyle(Theme.danger).accessibilityLabel("발열 높음")
                }
            }
            TimelineView(.periodic(from: .now, by: 1.0 / 30)) { _ in
                let m = state.engine.meters.master
                HStack(spacing: 2) {
                    LedMeter(levelDb: m.l, clipped: m.clipped, segments: 10, width: 5)
                    LedMeter(levelDb: m.r, clipped: m.clipped, segments: 10, width: 5)
                }
                .frame(height: 18)
            }
            Text(state.outputMissing ? "출력 장치 없음" : state.outputName)
                .font(.system(size: 12, weight: state.outputMissing ? .bold : .regular))
                .foregroundStyle(state.outputMissing ? Theme.danger : Theme.textMuted)
                .lineLimit(1).frame(maxWidth: 150, alignment: .leading)
        }
    }
}

/// Problems (recovered files, missing patches, audio/MIDI failures). Icon only while locked (spec 5.7).
struct ProblemBadge: View {
    @Bindable var state: AppState
    @State private var showing = false

    var body: some View {
        Button { showing.toggle() } label: {
            HStack(spacing: 4) {
                Image(systemName: "exclamationmark.triangle.fill")
                if !state.locked { Text("\(state.problems.count)").font(Theme.value) }
            }
            .foregroundStyle(Theme.warn)
            .padding(.horizontal, 6).frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.panelRaised))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("알림 \(state.problems.count)개")
        .popover(isPresented: $showing) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(state.problems, id: \.self) { Text("• " + $0).fixedSize(horizontal: false, vertical: true) }
                if !state.locked { Button("모두 지우기") { state.dismissProblems(); showing = false } }
            }
            .padding(14)
            .frame(width: 340)
        }
    }
}
