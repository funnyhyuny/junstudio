import JunStudioCore
import SwiftUI

/// ⌘, settings (spec 5.6.7): output, buffer, sample rate, MIDI inputs, MIDI Learn list,
/// drone trigger octave, keyboard size, band low-cut, touch calibration.
struct SettingsSheet: View {
    @Bindable var state: AppState
    @State private var draft = AppSettings()
    @State private var calibrating = false

    private let droneOctaves: [(String, ClosedRange<UInt8>?)] = [("끔", nil), ("C0~B0 (24~35)", 24...35), ("C1~B1 (36~47)", 36...47), ("C2~B2 (48~59)", 48...59)]
    private let learnTargets: [(String, ControlTarget)] = [("다음 파트", .nextPart), ("이전 파트", .prevPart), ("다음 곡", .nextSong),
                                                            ("이전 곡", .prevSong), ("패드 페이더", .firstPadFader),
                                                            ("드론 볼륨", .droneVolume), ("마스터 볼륨", .masterVolume)]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                DualLabel(en: "Settings", ko: "설정")
                Spacer()
                Button("닫기") { state.openPanel(nil) }.keyboardShortcut(.cancelAction)
                Button("적용") { Task { await state.applySettings(draft); state.openPanel(nil) } }.keyboardShortcut(.defaultAction)
            }
            .padding(16)
            Form {
                Section("오디오") {
                    Picker("출력 장치", selection: $draft.outputDeviceUID) {
                        Text("시스템 기본 출력").tag(String?.none)
                        ForEach(DeviceInfo.outputs(), id: \.uid) { Text($0.name).tag(String?.some($0.uid)) }
                    }
                    Picker("버퍼", selection: $draft.bufferFrames) {
                        ForEach([64, 128, 256], id: \.self) { Text("\($0) 샘플").tag($0) }
                    }
                    Picker("샘플레이트", selection: $draft.sampleRate) {
                        Text("44.1 kHz").tag(44100.0)
                        Text("48 kHz").tag(48000.0)
                    }
                    LabeledContent("밴드 저역 정리", value: "\(Int(draft.bandLowCutHz)) Hz")
                    Slider(value: $draft.bandLowCutHz, in: 80...200, step: 10)
                }
                Section("건반") {
                    LabeledContent("MIDI 입력", value: state.midiSourceNames.isEmpty ? "연결된 장치 없음" : state.midiSourceNames.joined(separator: ", "))
                    Picker("건반 수", selection: $draft.keyboardKeys) {
                        ForEach([49, 61, 88], id: \.self) { Text("\($0)건반").tag($0) }
                    }
                    Picker("드론 트리거 옥타브", selection: Binding(get: { draft.droneTrigger?.lowerBound ?? 0 }, set: { lo in
                        draft.droneTrigger = droneOctaves.first { ($0.1?.lowerBound ?? 0) == lo }?.1
                    })) {
                        ForEach(droneOctaves, id: \.0) { Text($0.0).tag($0.1?.lowerBound ?? 0) }
                    }
                    HStack {
                        Text("터치 감도: \(state.settings.velocity.lo)~\(state.settings.velocity.hi)")
                        Spacer()
                        Button("터치 감도 맞추기") { calibrating = true }
                    }
                }
                Section("MIDI Learn") {
                    ForEach(Array(state.settings.bindings.enumerated()), id: \.offset) { i, b in
                        HStack {
                            Text(name(b.target)).frame(width: 120, alignment: .leading)
                            Text(source(b.source)).font(Theme.value).foregroundStyle(Theme.textMuted)
                            Spacer()
                            Picker("", selection: Binding(get: { b.mode }, set: { state.setBindingMode(at: i, $0) })) {
                                Text("절대값").tag(KnobMode.absolute)
                                Text("상대값 (64)").tag(KnobMode.relativeOffset)
                                Text("상대값 (1/127)").tag(KnobMode.relativeTwos)
                            }.frame(width: 150)
                            Button { state.deleteBinding(at: i) } label: { Image(systemName: "trash") }.buttonStyle(.plain)
                        }
                    }
                    Text("노브는 화면 노브를 우클릭해서 연결해요. 아래 항목은 누른 뒤 건반의 버튼·페달·페이더를 움직이세요.")
                        .font(Theme.koLabel).foregroundStyle(Theme.textMuted)
                    HStack {
                        ForEach(learnTargets, id: \.0) { t in
                            Button(state.learningTarget == t.1 ? "기다리는 중…" : t.0) { state.startLearning(t.1) }
                        }
                    }
                }
                Section("소리 출처") {
                    Text("Grand Piano: YDP Grand Piano — Zenph Studios 샘플, FreePats (CC BY 3.0)")
                    Text("Upright Piano: Upright Piano KW — FreePats (CC0)")
                    Text("그 밖의 소리는 JunStudio 내장 신스로 만들었어요.")
                }
                .font(Theme.koLabel).foregroundStyle(Theme.textMuted)
            }
            .formStyle(.grouped)
        }
        .frame(width: 640, height: 640)
        .onAppear { draft = state.settings }
        .sheet(isPresented: $calibrating) { CalibrationView(state: state, done: { calibrating = false }) }
    }

    private func name(_ t: ControlTarget) -> String {
        if case let .macro(k) = t { return "노브 \(k) · \(MacroRow.knobs[k - 1].en)" }
        return learnTargets.first { $0.1 == t }?.0 ?? "?"
    }

    private func source(_ s: ControlSource) -> String {
        switch s {
        case let .cc(ch, n): "CC \(n) · ch \(ch + 1)"
        case let .note(ch, n): "건반 \(n) · ch \(ch + 1)"
        }
    }
}
