import JunStudioCore
import SwiftUI

/// `새 버전` pill in the song band (spec 5.7.2). Hidden while locked: SongBand only shows it unlocked.
struct UpdateButton: View {
    @Bindable var updater: Updater
    @State private var showing = false

    var body: some View {
        switch updater.status {
        case .idle:
            EmptyView()
        case let .available(info):
            pill("새 버전", system: "arrow.down.circle.fill", color: Theme.ok) { showing = true }
                .popover(isPresented: $showing) { confirm(info, error: nil) }
        case .downloading, .installing:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(updater.status == .downloading ? "받는 중…" : "설치 중…").font(Theme.value).foregroundStyle(Theme.textMuted)
            }
            .frame(height: 36)
        case let .failed(message, info):
            pill("업데이트 실패", system: "exclamationmark.circle.fill", color: Theme.warn) { showing = true }
                .popover(isPresented: $showing) { confirm(info, error: message) }
        }
    }

    private func pill(_ title: String, system: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: system)
                Text(title).font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle(color)
            .padding(.horizontal, 10).frame(height: 36)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.panelRaised))
        }
        .buttonStyle(.plain)
        .help(title)
    }

    private func confirm(_ info: ReleaseInfo, error: String?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("JunStudio \(info.version) (build \(info.build))").font(.headline)
            Text("지금 버전: build \(updater.localBuild)").font(.caption).foregroundStyle(.secondary)
            if !info.notes.isEmpty {
                ScrollView { Text(info.notes).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled) }
                    .frame(maxHeight: 180)
            }
            if let error { Text(error).foregroundStyle(Theme.warn).fixedSize(horizontal: false, vertical: true) }
            Text("업데이트하면 앱이 몇 초 꺼졌다가 다시 켜져요. 그동안 소리가 멈춥니다. 셋리스트와 설정은 그대로예요.")
                .font(.callout).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("나중에") { showing = false }
                Button(error == nil ? "지금 업데이트" : "다시 시도") {
                    showing = false
                    Task { await updater.install(info) }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 360)
    }
}
