import JunStudioCore
import SwiftUI

/// ① Song band (spec 5.6.3 ①): lock, position, title, part/key/tempo, next preview, status lights, panel icons.
struct SongBand: View {
    @Bindable var state: AppState
    let flash: Bool

    var body: some View {
        HStack(spacing: 14) {
            LockButton(state: state)
            if let song = state.currentSong {
                Text("\(state.cursor.song + 1)/\(state.setList.songs.count)").font(Theme.value).foregroundStyle(Theme.textMuted)
                Text(song.title).font(Theme.songTitle).foregroundStyle(Theme.text).lineLimit(1)
                Text(detail(song)).font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.textMuted).lineLimit(1)
            } else {
                Text("셋리스트가 비어 있어요").font(Theme.songTitle).foregroundStyle(Theme.textDim)
            }
            Spacer(minLength: 8)
            if let up = state.upcoming {
                Text(up.label).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Capsule().fill(Theme.panelRaised))
            }
            Spacer(minLength: 8)
            StatusLights(state: state)
            if !state.problems.isEmpty { ProblemBadge(state: state) }
            if !state.locked {
                UpdateButton(updater: state.updater)
                IconButton(system: "list.bullet.rectangle", label: "셋리스트 (⌘L)") { state.openPanel(.setlist) }
                IconButton(system: "gearshape", label: "설정 (⌘,)") { state.openPanel(.settings) }
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 10).fill(flash ? Theme.panelRaised.opacity(1) : Theme.panel))
        .brightness(flash ? 0.08 : 0)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(state.outputMissing ? Theme.danger : Theme.border,
                                                           lineWidth: state.outputMissing ? 3 : 1))
    }

    private func detail(_ song: Song) -> String {
        let key = state.transpose == 0 ? "Key \(song.key.name)" : "Key \(song.key.name) → \(song.key.transposed(state.transpose).name)"
        return "\(state.currentPart?.name ?? "-") · \(key) · \(Int(song.tempo)) BPM"
    }
}

extension Upcoming {
    var label: String {
        switch self {
        case let .part(n): "다음 ▶ \(n)"
        case let .song(t): "다음 곡 ▶ \(t)"
        }
    }
}

struct IconButton: View {
    let system: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: system).font(.system(size: 17)).foregroundStyle(Theme.text)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.panelRaised))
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
            Circle().fill(state.locked ? Theme.warn : Theme.panelRaised).frame(width: 40, height: 40)
            Circle().trim(from: 0, to: progress).stroke(Theme.text, lineWidth: 3).rotationEffect(.degrees(-90)).frame(width: 44, height: 44)
            Image(systemName: state.locked ? "lock.fill" : "lock.open").font(.system(size: 16, weight: .semibold))
                .foregroundStyle(state.locked ? Theme.bg : Theme.text)
        }
        .frame(width: 46, height: 46)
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
                .frame(height: 34)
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
            .padding(.horizontal, 8).frame(height: 32)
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
