import JunStudioCore
import SwiftUI

/// The always-on live screen (spec 5.6.2): fixed 1440×900 layout scaled to the window.
struct LiveView: View {
    @Bindable var state: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
                    } else if state.panel == .browser {
                        PatchBrowser(state: state, close: { state.openPanel(nil) }, edit: { name in
                            state.designerStart = name
                            state.openPanel(.designer)
                        })
                        .frame(width: min(geo.size.width, max(576, geo.size.width * 0.4)))
                        .padding(Theme.gap)
                        .transition(reduceMotion ? .identity : .move(edge: .trailing))
                    }
                }
        }
        .background(Theme.bg)
        .sheet(isPresented: Binding(get: { state.panel == .settings }, set: { if !$0 { state.openPanel(nil) } })) {
            SettingsSheet(state: state)
        }
        .sheet(isPresented: Binding(get: { state.panel == .designer }, set: { if !$0 { state.openPanel(nil) } })) {
            PatchDesigner(state: state, start: state.designerStart, close: { state.openPanel(nil) })
        }
    }

    private var content: some View {
        ZStack {
            // Same four rows as the reference template: knobs, strips, concert + drone tools, keyboard.
            VStack(spacing: Theme.gap) {
                MacroRow(state: state).frame(height: 126)
                HStack(spacing: Theme.gap) {
                    LayerStrips(state: state)
                    DroneMasterStrip(state: state).frame(width: 340)
                }
                .frame(height: 370)
                HStack(spacing: Theme.gap) {
                    ConcertPanel(state: state).frame(width: 690)
                    DroneTools(state: state)
                }
                .frame(height: 220)
                KeyboardStrip(state: state).frame(height: 132)
            }
            .padding(Theme.gap)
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

extension View {
    /// Dark region panel with a black hairline border, like a hardware front panel.
    func stagePanel(padding: CGFloat = 10) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: Theme.radius).fill(Theme.panel))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius).stroke(.black, lineWidth: 1))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius).inset(by: 1).stroke(.white.opacity(0.04), lineWidth: 1))
    }
}
