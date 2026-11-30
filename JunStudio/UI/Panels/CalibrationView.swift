import JunStudioCore
import SwiftUI

/// Touch calibration (spec 5.2): 4 softest hits, then 4 hardest hits.
struct CalibrationView: View {
    @Bindable var state: AppState
    let done: () -> Void
    @State private var failed = false

    private var hits: [UInt8] { state.calibrationHits }

    var body: some View {
        VStack(spacing: 18) {
            Text(hits.count < 4 ? "가장 약하게 4번 치세요" : "가장 세게 4번 치세요")
                .font(.system(size: 22, weight: .semibold)).foregroundStyle(Theme.text)
            HStack(spacing: 10) {
                ForEach(0..<8, id: \.self) { i in
                    Circle().fill(i < hits.count ? (i < 4 ? Theme.color(.pad) : Theme.color(.piano)) : Theme.border)
                        .frame(width: 16, height: 16)
                }
            }
            .accessibilityLabel("\(hits.count)번 입력됨")
            if failed {
                Text("세기 차이가 너무 작아요. 다시 해 주세요.").foregroundStyle(Theme.warn)
            }
            HStack {
                Button("취소") { state.endCalibration(); done() }
                Button("다시") { failed = false; state.beginCalibration() }
            }
        }
        .padding(32)
        .frame(width: 420)
        .onAppear { state.beginCalibration() }
        .onDisappear { state.endCalibration() }
        .onChange(of: hits.count) { _, n in
            guard n >= 8 else { return }
            if state.finishCalibration(soft: Array(hits.prefix(4)), hard: Array(hits[4..<8])) {
                done()
            } else {
                failed = true
                state.beginCalibration()
            }
        }
    }
}
