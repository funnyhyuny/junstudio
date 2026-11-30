import JunStudioCore
import SwiftUI

/// The always-on live screen (spec 5.6.2): fixed 1440×900 layout scaled to the window.
struct LiveView: View {
    @Bindable var state: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bandFlash = false

    static let base = CGSize(width: 1440, height: 900)

    var body: some View {
        GeometryReader { geo in
            let scale = scaleToFit(width: geo.size.width, height: geo.size.height)
            content
                .frame(width: Self.base.width, height: Self.base.height)
                .scaleEffect(scale)
                .frame(width: geo.size.width, height: geo.size.height)
                // Keep AppKit-backed List/TextField controls in window coordinates.
                // Scaling the drawer with the live rig can offset their mouse hit regions.
                .overlay(alignment: .trailing) {
                    if state.panel == .setlist {
                        SetlistDrawer(state: state)
                            .frame(width: min(geo.size.width, max(576, geo.size.width * 0.4)))
                            .transition(reduceMotion ? .identity : .move(edge: .trailing))
                    }
                }
        }
        .background(Theme.bg)
        .sheet(isPresented: Binding(get: { state.panel == .settings }, set: { if !$0 { state.openPanel(nil) } })) {
            SettingsSheet(state: state)
        }
        .onChange(of: state.cursor) {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 0.15)) { bandFlash = true }
            withAnimation(.easeInOut(duration: 0.4).delay(0.15)) { bandFlash = false }
        }
    }

    private var content: some View {
        ZStack {
            VStack(spacing: Theme.gap) {
                SongBand(state: state, flash: bandFlash).frame(height: 64)
                MacroRow(state: state).frame(height: 120)
                HStack(spacing: Theme.gap) {
                    LayerStrips(state: state)
                    DroneMasterStrip(state: state).frame(width: 260)
                }
                .frame(height: 420)
                HStack(spacing: Theme.gap) {
                    PartList(state: state).frame(width: 340)
                    DroneTools(state: state)
                }
                .frame(height: 200)
                KeyboardStrip(state: state).frame(height: 56)
            }
            .padding(.horizontal, Theme.gap)
            .frame(width: Self.base.width, height: Self.base.height, alignment: .top)

            if let hud = state.hud {
                Text(hud)
                    .font(Theme.hud)
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 32).padding(.vertical, 16)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Theme.panelRaised.opacity(0.95)))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.border))
                    .transition(reduceMotion ? .identity : .opacity)
                    .allowsHitTesting(false)
            }
        }
    }
}

/// A dark region panel with the standard border.
struct RegionPanel<Content: View>: View {
    var title: String?
    var koTitle: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                HStack(spacing: 6) {
                    Text(title).font(Theme.label).tracking(0.5).foregroundStyle(Theme.textMuted)
                    if let koTitle { Text(koTitle).font(Theme.koLabel).foregroundStyle(Theme.textDim) }
                }
            }
            content
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
    }
}
