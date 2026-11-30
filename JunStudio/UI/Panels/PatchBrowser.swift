import SwiftUI
import JunStudioCore

/// Patch browser (⌘B, spec 5.6.7): category tabs + search. Clicking a patch plays it on the current part
/// right away; `이 파트에 적용` keeps it; `수정` opens the designer on it. Closing without applying puts the original sound back.
struct PatchBrowser: View {
    @Bindable var state: AppState
    var close: () -> Void
    /// Opens the patch designer starting from the named patch.
    var edit: (String) -> Void

    @State private var category: SoundCategory?
    @State private var query = ""
    @State private var origin: AppState.PreviewOrigin?
    @State private var previewing: String?
    @State private var applied = false

    private var results: [Patch] { PatchCatalog.filter(state.library.all, category: category, query: query) }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            HStack {
                Text("패치 브라우저").font(Theme.label).foregroundStyle(Theme.text)
                Spacer()
                Text("\(results.count)개").font(Theme.value).foregroundStyle(Theme.textMuted)
                Button { close() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain).foregroundStyle(Theme.textMuted).keyboardShortcut(.cancelAction)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    tab("전체", nil)
                    ForEach(SoundCategory.allCases, id: \.self) { c in tab(c.koName, c) }
                }
            }
            TextField("검색 (이름, 종류)", text: $query)
                .textFieldStyle(.roundedBorder)
            List(results) { p in row(p) }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            HStack {
                Text(applied ? "적용했어요" : "누르면 바로 들어볼 수 있어요. 닫으면 원래 소리로 돌아가요.")
                    .font(Theme.koLabel).foregroundStyle(Theme.textMuted)
                Spacer()
                Button("수정") {
                    guard let name = previewing ?? state.currentPart?.patch else { return }
                    edit(name)
                }
                .disabled(previewing == nil && state.currentPart == nil)
                Button("이 파트에 적용") {
                    state.keepPreview()
                    applied = true
                    origin = state.previewOrigin()
                    previewing = nil
                }
                .disabled(previewing == nil)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.panelRaised))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.border))
        .onAppear { origin = state.previewOrigin() }
        // However the browser closes (×, Esc, icon, 수정), put the original part back unless it was applied.
        .onDisappear { if let origin { Task { await state.endPreview(origin) } } }
    }

    private func tab(_ title: String, _ c: SoundCategory?) -> some View {
        let on = category == c
        return Button(title) { category = c }
            .buttonStyle(.plain)
            .font(Theme.koLabel)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Capsule().fill(on ? (c.map(Theme.color) ?? Theme.text).opacity(0.25) : Theme.panel))
            .overlay(Capsule().stroke(on ? (c.map(Theme.color) ?? Theme.text) : Theme.border))
            .foregroundStyle(on ? Theme.text : Theme.textMuted)
    }

    private func row(_ p: Patch) -> some View {
        let current = (previewing ?? state.currentPart?.patch) == p.name
        return Button {
            guard let origin else { return }
            previewing = p.name
            applied = false
            Task { await state.previewPatch(p.name, from: origin) }
        } label: {
            HStack(spacing: 8) {
                Circle().fill(Theme.color(p.category)).frame(width: 8, height: 8)
                Text(p.name).foregroundStyle(Theme.text)
                Spacer()
                if p.layers.count > 1 {
                    Text("레이어 \(p.layers.count)").font(Theme.koLabel).foregroundStyle(Theme.textMuted)
                }
                Text(p.category.koName).font(Theme.koLabel).foregroundStyle(Theme.textMuted)
            }
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(current ? Theme.color(p.category).opacity(0.18) : Color.clear)
    }
}
