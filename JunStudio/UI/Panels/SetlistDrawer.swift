import JunStudioCore
import SwiftUI

/// ⌘L setlist drawer (spec 5.6.7): reorder songs, edit key/tempo/drone key, parts and their patches,
/// and save the current sound as a new part. Sound keeps playing while open.
struct SetlistDrawer: View {
    @Bindable var state: AppState
    @State private var expanded: Int?
    @State private var newPartName = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                DualLabel(en: "Setlist", ko: "셋리스트")
                Spacer()
                Button("+ 새 곡") { state.addSong(title: "새 곡 \(state.setList.songs.count + 1)") }
                Button { state.openPanel(nil) } label: { Image(systemName: "xmark") }
                    .keyboardShortcut(.cancelAction)
                    .accessibilityLabel("닫기")
            }
            List {
                ForEach(Array(state.setList.songs.enumerated()), id: \.offset) { i, song in
                    SongRow(state: state, index: i, song: song, expanded: expanded == i) {
                        expanded = expanded == i ? nil : i
                    }
                }
                .onMove { state.moveSongs(from: $0, to: $1) }
            }
            .scrollContentBackground(.hidden)
            .listStyle(.plain)
            Divider().overlay(Theme.border)
            HStack {
                TextField("새 파트 이름 (예: Bridge)", text: $newPartName)
                    .textFieldStyle(.roundedBorder)
                Button("+ 지금 상태를 파트로 저장") {
                    state.saveCurrentAsPart(name: newPartName.isEmpty ? "Part \((state.currentSong?.parts.count ?? 0) + 1)" : newPartName)
                    newPartName = ""
                }
                .disabled(state.currentPart == nil)
            }
            Text("현재 레이어, 노브 값, 레이어 볼륨과 버튼을 현재 곡의 새 파트로 저장해요.")
                .font(Theme.koLabel).foregroundStyle(Theme.textMuted)
        }
        .padding(16)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.panel)
        .overlay(alignment: .leading) { Rectangle().fill(Theme.border).frame(width: 1) }
    }
}

private struct SongRow: View {
    @Bindable var state: AppState
    let index: Int
    let song: Song
    let expanded: Bool
    let toggle: () -> Void
    @State private var title = ""

    private func commitTitle() {
        guard title != song.title, !title.isEmpty else { return }
        state.updateSong(index) { $0.title = title }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button(action: toggle) { Image(systemName: expanded ? "chevron.down" : "chevron.right") }.buttonStyle(.plain)
                Text("\(index + 1)").font(Theme.value).foregroundStyle(Theme.textMuted)
                // Saved on Return / focus loss, not per keystroke (each save makes a backup).
                TextField("곡 제목", text: $title, onEditingChanged: { editing in if !editing { commitTitle() } })
                    .onSubmit(commitTitle)
                    .onAppear { title = song.title }
                    .onChange(of: song.title) { _, t in title = t }
                    .textFieldStyle(.plain).font(.system(size: 15, weight: index == state.cursor.song ? .bold : .regular))
                Spacer()
                Text("Key \(song.key.name) · \(Int(song.tempo))").font(Theme.value).foregroundStyle(Theme.textMuted)
                Button { Task { await state.deleteSong(at: index) } } label: { Image(systemName: "trash") }
                    .buttonStyle(.plain).foregroundStyle(Theme.textMuted).accessibilityLabel("곡 삭제")
            }
            if expanded {
                HStack(spacing: 12) {
                    Picker("키", selection: Binding(get: { song.key }, set: { v in state.updateSong(index) { $0.key = v } })) {
                        ForEach(PitchClass.allCases, id: \.self) { Text($0.name).tag($0) }
                    }.frame(width: 110)
                    Picker("드론 키", selection: Binding(get: { song.droneKey }, set: { v in state.updateSong(index) { $0.droneKey = v } })) {
                        Text("곡 키").tag(PitchClass?.none)
                        ForEach(PitchClass.allCases, id: \.self) { Text($0.name).tag(PitchClass?.some($0)) }
                    }.frame(width: 140)
                    Stepper("템포 \(Int(song.tempo))", value: Binding(get: { song.tempo }, set: { v in state.updateSong(index) { $0.tempo = v } }),
                            in: 30...240)
                }
                ForEach(Array(song.parts.enumerated()), id: \.offset) { p, part in
                    HStack {
                        Circle().fill(state.library[part.patch].map { Theme.color($0.category) } ?? Theme.danger).frame(width: 8, height: 8)
                        PartNameField(name: part.name) { state.renamePart(song: index, part: p, to: $0) }
                            .frame(width: 120)
                        Picker("", selection: Binding(get: { part.patch }, set: { v in Task { await state.setPartPatch(song: index, part: p, patch: v) } })) {
                            if state.library[part.patch] == nil { Text("패치 없음: \(part.patch)").tag(part.patch) }
                            ForEach(state.library.all) { Text($0.name).tag($0.name) }
                        }
                        Button { Task { await state.deletePart(song: index, part: p) } } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.plain).disabled(song.parts.count <= 1).accessibilityLabel("파트 삭제")
                    }
                }
                Button("+ 파트 추가") { state.addPart(song: index, name: "Part \(song.parts.count + 1)") }
            }
        }
        .padding(.vertical, 4)
    }
}

/// Part name saved on Return / focus loss.
private struct PartNameField: View {
    let name: String
    let commit: (String) -> Void
    @State private var text = ""

    var body: some View {
        TextField("파트", text: $text, onEditingChanged: { if !$0, text != name, !text.isEmpty { commit(text) } })
            .onSubmit { if text != name, !text.isEmpty { commit(text) } }
            .onAppear { text = name }
            .onChange(of: name) { _, n in text = n }
    }
}
