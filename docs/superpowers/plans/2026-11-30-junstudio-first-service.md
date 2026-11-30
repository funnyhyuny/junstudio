# JunStudio 1차 첫 예배판 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 준서가 실제 주일 예배에서 쓸 수 있는 JunStudio 1차판(설계서 8장 P0~P3 + P5a)을 만든다: 엔진, MIDI, 라이브 화면, 셋리스트, 드론, 이어 하기, 자동 연주 테스트.

**Architecture:** 화면·오디오와 무관한 로직(모델, MIDI 라우터, 컨트롤러 입력, 셋리스트 이동, 드론·오디오 계산, 저장)은 `JunStudioCore` Swift 패키지에 순수 타입으로 두고 `swift test`로 검사한다. 앱(`JunStudio`)은 XcodeGen `project.yml`로 만들고, `@MainActor @Observable AppState` 하나가 화면 상태를 갖는다. 엔진에는 명령만 보내고, 오디오 스레드는 레벨·부하 값을 `Atomic`에 쓰기만 한다. MIDI 스레드는 `Mutex<MIDIRouter>`를 거쳐 AU의 `scheduleMIDIEventBlock`으로 바로 보낸다.

**Tech Stack:** Swift 6.4 (엄격 동시성), SwiftUI, AVFoundation `AVAudioEngine`, CoreMIDI, CoreAudio, Synchronization(`Mutex`, `Atomic`), Swift Testing, XcodeGen. 외부 의존성 없음.

**Spec:** `설계서.md` v4 (이 계획은 1차 범위만 구현한다. 2차: 아르페지에이터, 패치 브라우저·디자이너·들어보기, `.junset`, 업데이트 알림, 사운드 제작 도구는 별도 계획)

## Global Constraints

- 최소 macOS **15.0**, Apple Silicon. (설계서 7장은 macOS 14+. M4 MacBook Air는 macOS 15 이상으로만 출시되므로 15로 올려 `Synchronization`의 `Mutex`/`Atomic`을 쓴다)
- 외부 Swift 패키지를 쓰지 않는다. Swift 6 언어 모드, 엄격 동시성 오류 0.
- 기본 오디오: 48000 Hz, 버퍼 128 프레임. 목표 지연 10 ms 이하.
- App Sandbox 끔, Hardened Runtime 켬, `com.apple.security.cs.disable-library-validation` = true, ad-hoc 서명(`CODE_SIGN_IDENTITY = "-"`).
- 데이터 위치: `~/Library/Application Support/JunStudio/` (`setlist.json`, `session.json`, `settings.json`, `Patches/`, `Backups/`, `Logs/`).
- 음 이름은 MainStage·Logic 방식(**C3 = MIDI 60**)이다. 그래서 설계서의 드론 트리거 "C1~B1" = MIDI **36...47** = 61건반의 가장 낮은 옥타브.
- 색은 설계서 5.6.4 토큰만 쓴다. 라벨은 영어 13pt Semibold 대문자 + 한국어 11pt `textMuted`.
- 원본 제품의 이름, 샘플, 패치, 그래픽을 쓰지 않는다 (설계서 2장).
- 레이어 슬롯은 최대 6개, 매크로 노브는 1...8번.

## Review Focus

1. **음을 누른 채 파트를 넘기거나 조옮김을 바꿈** → Note Off는 처음 받은 레이어와 처음 보낸(조옮김된) 음으로 가야 한다. 걸린 음(stuck note)이 없어야 한다. (Task 3 테스트)
2. **감도 맞추기 곡선이 Note On을 벨로시티 0으로 만듦** → MIDI에서 벨로시티 0은 Note Off라 음이 안 난다. 곡선 결과는 항상 1...127이어야 한다. (Task 3 테스트)
3. **페달이 튀어 두 번 눌림, 마지막 곡 마지막 파트에서 NEXT** → 300 ms 안의 두 번째 입력은 무시하고, 끝에서는 제자리에 있어야 한다. (Task 5 테스트)
4. **예배 중 출력 장치를 뽑음(이어폰·인터페이스)** → 엔진이 기본 출력으로 다시 시작하고, 곡·파트·드론을 유지하며, 띠에 빨간 테두리와 "출력 장치 없음"을 띄운다. (Task 12 수동 검증)
5. **저장 중 전원이 꺼져 JSON이 깨짐** → 앱이 죽지 않고 가장 최근 백업으로 복구하며, 깨진 파일은 지우지 않고 옆에 남긴다. (Task 7 테스트)

---

## 파일 구조

```
for준서/
├─ project.yml                     XcodeGen 정의 (앱 + 앱 테스트 타깃)
├─ JunStudioCore/                    순수 로직 Swift 패키지
│  ├─ Package.swift
│  ├─ Sources/JunStudioCore/
│  │  ├─ Model/        PitchClass, SoundCategory, Patch, Song, Session, Settings
│  │  ├─ MIDI/         MIDIEvent, MIDIRouter, HeldNoteTracker, ControllerInput
│  │  ├─ Setlist/      Navigation
│  │  ├─ Audio/        MusicMath, SleepPolicy, StressScript
│  │  ├─ Storage/      DataStore, PatchLibrary
│  │  └─ UI/           UIMath
│  └─ Tests/JunStudioCoreTests/      위 폴더별 테스트
├─ JunStudio/                        앱
│  ├─ App/        JunStudioApp, AppState, PowerAssertion
│  ├─ Engine/     PluginHost, DeviceInfo, AudioEngine, LayerSlot, FallbackSound, DronePlayer
│  ├─ MIDI/       MIDIInput, MIDIProcessor
│  ├─ UI/         Theme, Components/, Live/, Panels/
│  ├─ Support/    DevMenu, StressTest
│  ├─ Resources/  Patches/dev-*.json, Drones/, example-setlist.json
│  └─ JunStudio.entitlements
├─ JunStudioTests/                   오프라인 렌더링 통합 테스트
├─ scripts/       make-dev-drones.swift, package.sh
└─ docs/          p0-results.md, install-checklist-ko.md
```

설계서 7장과 다른 점: 순수 로직을 `JunStudioCore`로 뺐다 (빠른 `swift test`). `Tests/`는 `JunStudioCore/Tests`와 `JunStudioTests`로 나뉜다.

## 공용 명령

- Core 테스트: `cd JunStudioCore && swift test --filter <TestSuite>`
- 앱 빌드: `xcodegen generate && xcodebuild -project JunStudio.xcodeproj -scheme JunStudio -destination 'platform=macOS' build -quiet`
- 앱 테스트: `xcodebuild -project JunStudio.xcodeproj -scheme JunStudio -destination 'platform=macOS' test -only-testing:JunStudioTests/<Suite> -quiet`

---

### Task 1: 저장소와 빌드 뼈대

**Files:**
- Create: `.gitignore`, `project.yml`, `JunStudioCore/Package.swift`, `JunStudioCore/Sources/JunStudioCore/JunStudioCore.swift`, `JunStudioCore/Tests/JunStudioCoreTests/SmokeTests.swift`, `JunStudio/App/JunStudioApp.swift`, `JunStudio/JunStudio.entitlements`, `JunStudioTests/SmokeTests.swift`

**Interfaces:**
- Produces: `public enum JunStudioCore { public static let version = "0.1.0" }`

- [ ] **Step 1: `git init`** (원격 저장소는 만들지 않는다). `.gitignore`: `*.xcodeproj/`, `.build/`, `build/`, `dist/`, `DerivedData/`, `.DS_Store`.

- [ ] **Step 2: 실패하는 테스트 작성**

```swift
import Testing
@testable import JunStudioCore
@Test func coreVersion() { #expect(JunStudioCore.version == "0.1.0") }
```

- [ ] **Step 3: `cd JunStudioCore && swift test` → FAIL (패키지 없음)**

- [ ] **Step 4: 패키지와 앱 뼈대 작성**
  - `Package.swift`: `swift-tools-version: 6.0`, `platforms: [.macOS(.v15)]`, library `JunStudioCore`, testTarget `JunStudioCoreTests`.
  - `project.yml`: 앱 타깃 `JunStudio`(sources `JunStudio`, package 의존 `JunStudioCore` path `JunStudioCore`), 단위 테스트 타깃 `JunStudioTests`(host `JunStudio`). 설정: `MACOSX_DEPLOYMENT_TARGET: 15.0`, `SWIFT_VERSION: 6.0`, `SWIFT_STRICT_CONCURRENCY: complete`, `CODE_SIGN_IDENTITY: "-"`, `ENABLE_HARDENED_RUNTIME: YES`, `CODE_SIGN_ENTITLEMENTS: JunStudio/JunStudio.entitlements`, `PRODUCT_BUNDLE_IDENTIFIER: app.junstudio.JunStudio`.
  - entitlements: `com.apple.security.app-sandbox` false, `com.apple.security.cs.disable-library-validation` true.
  - `JunStudioApp`: 빈 `WindowGroup`, 최소 창 크기 1280×800.

- [ ] **Step 5: 검증**
  - `cd JunStudioCore && swift test` → PASS
  - 앱 빌드 → `** BUILD SUCCEEDED **`
  - `codesign -d --entitlements - <빌드된 JunStudio.app>` 출력에 `disable-library-validation` 이 보임

- [ ] **Step 6: Commit** — `chore: scaffold JunStudio app and JunStudioCore package`

---

### Task 2: 데이터 모델

**Files:**
- Create: `JunStudioCore/Sources/JunStudioCore/Model/{PitchClass,SoundCategory,Patch,Song,Session,Settings}.swift`
- Test: `JunStudioCore/Tests/JunStudioCoreTests/ModelTests.swift`

**Interfaces:**
- Produces (모두 `public`, `Codable`, `Sendable`, `Equatable`):
  - `enum PitchClass: Int, CaseIterable` — `c ... b` (0...11). `var name: String` (`"C"`, `"C#"`, … 샵만). `func transposed(_ semitones: Int) -> PitchClass` (음수 가능). JSON에는 `name` 문자열로 저장한다 (`"G"`).
  - `enum SoundCategory: String, CaseIterable` — `piano, ep, organ, strings, pad, arp, synthLead = "synth-lead", synthBass = "synth-bass", drone`. `var defaultButtons: [String]` (설계서 5.6.3 ③ 표 그대로). `var bus: BusGroup`.
  - `enum BusGroup { case keys, pads, synth }` — keys = piano/ep/organ, pads = pad/strings/arp/drone, synth = synthLead/synthBass.
  - `struct AUComponentID { type, subtype, manufacturer: String }` + `func fourCC(_ s: String) -> UInt32` (4글자가 아니면 `nil` 대신 throw `ModelError.badFourCC`).
  - `struct ButtonParam { parameter: UInt64; off: Float; on: Float }`
  - `struct LayerSpec { component: AUComponentID; state: Data?; keyRange: ClosedRange<UInt8>; transpose: Int = 0; volumeDb: Double = 0; reverbSend: Double = 0; delaySend: Double = 0; buttons: [String]; buttonParams: [Int: ButtonParam] = [:]; category: SoundCategory? }` — JSON `keyRange`는 `[lo, hi]` 배열. `category`가 없으면 패치 `category`를 쓴다.
  - `struct MacroBinding { knob: Int; layer: Int; parameter: UInt64; min: Float; max: Float }`
  - `struct Patch { name: String; category: SoundCategory; layers: [LayerSpec]; macros: [MacroBinding] = []; knobDefaults: [Int: Double] = [:]; lowCutHz: Double? }` + `func validate() throws` + `func knobDefault(_ knob: Int) -> Double` (없으면 0.5).
  - `struct PartOverrides { knobs: [Int: Double] = [:]; layerVolumeDb: [Int: Double] = [:]; buttons: [Int: [Bool]] = [:] }` (Int 키는 JSON에서 `"3"` 같은 문자열 키가 된다)
  - `struct Part { name: String; patch: String; overrides: PartOverrides }`
  - `struct Song { title: String; key: PitchClass; tempo: Double; droneKey: PitchClass?; parts: [Part] }`
  - `struct SetList { name: String; songs: [Song] }`
  - `struct SetCursor: Hashable { song: Int; part: Int }`
  - `enum DroneSet: String { case a, b }`
  - `struct DroneState { key: PitchClass?; set: DroneSet = .a; layer2 = 0.0; cutoff = 1.0; shimmer = 0.0; intervals = 0.0; volume = 0.8; lowCut = false }`
  - `struct Session { cursor: SetCursor; knobs: [Double]; transpose: Int; drone: DroneState; locked: Bool }`
  - `enum KnobMode: String { case absolute, relativeOffset, relativeTwos }`
  - `enum ControlSource: Hashable { case cc(channel: UInt8, number: UInt8), note(channel: UInt8, number: UInt8) }`
  - `enum ControlTarget: Hashable { case macro(Int), firstPadFader, droneVolume, masterVolume, nextPart, prevPart, nextSong, prevSong }`
  - `struct ControlBinding: Hashable { source: ControlSource; target: ControlTarget; mode: KnobMode }`
  - `struct VelocityMap { lo: UInt8 = 1; hi: UInt8 = 127 }`
  - `struct AppSettings { keyboardKeys = 61; droneTrigger: ClosedRange<UInt8>? = 36...47; bandLowCutHz = 120.0; bufferFrames = 128; sampleRate = 48000.0; outputDeviceUID: String?; bindings: [ControlBinding] = []; velocity = VelocityMap() }`

`Patch.validate()` 규칙 (`ModelError.invalidPatch(String)`): 레이어 1...6개, 각 레이어 `buttons.count == 3`, 매크로 `knob` 1...8, 매크로 `layer < layers.count`, `knobDefaults` 키 1...8, 값 0...1.

- [ ] **Step 1: 실패하는 테스트 작성** (`ModelTests`)
  - `decodesSpecPatchExample`: 설계서 5.3 JSON(단 `state`는 `"AAAA"`, `parameter`는 숫자 `1234`)을 디코드 → `layers[0].keyRange == 0...127`, `layers[0].buttons == ["MOD","AIR","LOW CUT"]`, `macros[0].knob == 3`, `lowCutHz == 120`, `try patch.validate()` 통과.
  - `rejectsSevenLayers`: 레이어 7개 → `#expect(throws: ModelError.self) { try p.validate() }`.
  - `partOverridesUseStringKeys`: 설계서 5.4 파트 JSON 디코드 → `overrides.knobs[3] == 0.55`, `overrides.buttons[0] == [true,false,false]`; 다시 인코드한 JSON 문자열에 `"3"` 포함.
  - `pitchClassTransposeWraps`: `.g.transposed(2) == .a`, `.c.transposed(-1) == .b`, `.b.transposed(13) == .c`; `PitchClass.cSharp` 인코드 → `"\"C#\""`.
  - `defaultsMatchSpec`: `AppSettings().droneTrigger == 36...47`, `.bandLowCutHz == 120`, `.bufferFrames == 128`; `SoundCategory.organ.defaultButtons == ["LESLIE FAST","DRIVE","PERC"]`; `SoundCategory.ep.bus == .keys`.
  - `fourCCRejectsWrongLength`: `fourCC("Vita") == 0x56697461`, `fourCC("abc")` throws.

- [ ] **Step 2: `swift test --filter ModelTests` → FAIL (타입 없음)**
- [ ] **Step 3: 위 Interfaces대로 타입 구현**
- [ ] **Step 4: `swift test --filter ModelTests` → PASS**
- [ ] **Step 5: Commit** — `feat(core): add patch, song, session and settings models`

---

### Task 3: MIDI 이벤트와 라우터

**Files:**
- Create: `JunStudioCore/Sources/JunStudioCore/MIDI/{MIDIEvent,HeldNoteTracker,MIDIRouter}.swift`
- Test: `JunStudioCore/Tests/JunStudioCoreTests/RouterTests.swift`

**Interfaces:**
- Consumes: `VelocityMap`, `ControlSource`, `PitchClass` (Task 2)
- Produces:
  - `extension VelocityMap { func apply(_ v: UInt8) -> UInt8 }` — `v <= lo` → 1, `v >= hi` → 127, 사이는 선형. 결과는 항상 1...127 (Review Focus 2).
  - `enum MIDIEvent: Equatable, Sendable { case noteOn(channel: UInt8, note: UInt8, velocity: UInt8), noteOff(channel: UInt8, note: UInt8), cc(channel: UInt8, number: UInt8, value: UInt8), pitchBend(channel: UInt8, value: UInt16), other }`
  - `init(bytes: [UInt8])` — 벨로시티 0 Note On은 `.noteOff`. `init(ump: UInt32)` — UMP 타입 2(MIDI 1.0 채널 보이스)만 해석, 나머지 `.other`. `var bytes: [UInt8]` (AU로 보낼 때).
  - `struct RouteLayer: Equatable, Sendable { slot: Int; keyRange: ClosedRange<UInt8>; transpose: Int }` — `transpose`는 호출 측이 (레이어 transpose + OCTAVE 버튼 12 + 전역 TRANSPOSE)를 합쳐 넣는다.
  - `enum RouteTarget: Equatable, Sendable { case layer(slot: Int, event: MIDIEvent), drone(PitchClass), control(ControlSource, value: UInt8) }`
  - `struct HeldNoteTracker: Sendable` — `mutating func record(input: UInt8, outputs: [(slot: Int, note: UInt8)])`, `mutating func release(input: UInt8) -> [(slot: Int, note: UInt8)]`, `var busySlots: Set<Int>` (눌린 음이 있거나 서스테인을 받은 슬롯).
  - `struct MIDIRouter: Sendable` — `var layers: [RouteLayer]`, `var droneTrigger: ClosedRange<UInt8>?`, `var velocity: VelocityMap`, `var boundSources: Set<ControlSource>`, `mutating func process(_ e: MIDIEvent) -> [RouteTarget]`, `mutating func panic() -> [RouteTarget]`, `var busySlots: Set<Int>`.

라우팅 규칙 (설계서 5.1.2, 5.2):
1. `boundSources`에 있는 CC·음은 `.control`로만 보낸다 (레이어로 안 감).
2. `droneTrigger` 안의 Note On → `.drone(note의 PitchClass)` (조옮김 적용 안 함). 그 음의 Note Off → 아무것도 안 보냄.
3. Note On: 입력 음이 `keyRange`에 드는 레이어마다 `out = note + transpose`; 0...127 밖이면 그 레이어는 건너뛴다. 보낸 (slot, out)을 기록한다. 벨로시티는 `velocity.apply`.
4. Note Off: 기록된 (slot, out)으로만 보낸다. 현재 `layers`와 무관하다.
5. CC 64: 값 ≥ 64면 현재 레이어 전부에 보내고 그 슬롯들을 "서스테인 받음"에 넣는다. 값 < 64면 현재 레이어 ∪ 서스테인 받은 슬롯 전부에 보내고 집합을 비운다.
6. 그 밖의 CC·피치벤드: 현재 레이어 전부에 보낸다.
7. `panic()`: 지금까지 본 모든 슬롯에 CC 123(All Notes Off)와 CC 64=0을 보내고 기록을 비운다.

- [ ] **Step 1: 실패하는 테스트 작성** (`RouterTests`)
  - `splitsByKeyRange`: layers `[slot0 0...59, slot1 60...127]`, noteOn 64 → `[.layer(slot: 1, .noteOn(0,64,100))]`.
  - `appliesTranspose`: slot0 transpose +2, noteOn 60 → note 62.
  - `noteOffReachesOriginalSlotAfterPartChange` (Review Focus 1): noteOn 60 on `[slot0]` → `layers = [slot1 +12]` → noteOff 60 → `[.layer(slot: 0, .noteOff(0,60))]` 만.
  - `noteOffUsesOriginalTransposedNote` (Review Focus 1): transpose +2로 noteOn 60 → transpose +5로 바꿈 → noteOff 60 → `.noteOff(0,62)`.
  - `sustainReleaseReachesOldSlots`: CC64=127 (layers `[slot0]`) → layers `[slot1]` → CC64=0 → 결과 슬롯 집합 `{0,1}`; 이후 `busySlots.isEmpty`.
  - `droneOctaveTriggersDrone`: noteOn 43 → `[.drone(.g)]`; noteOff 43 → `[]`.
  - `outOfRangeTransposeDropped`: noteOn 120, transpose +12 → `[]`; noteOff 120 → `[]`.
  - `velocityZeroIsNoteOff`: `MIDIEvent(bytes: [0x90, 60, 0]) == .noteOff(channel: 0, note: 60)`.
  - `applyNeverReturnsZero` (Review Focus 2): `VelocityMap(lo: 30, hi: 100)`로 0...127 전부 → 모두 1...127; `apply(30) == 1`, `apply(100) == 127`.
  - `parsesUMP`: `MIDIEvent(ump: 0x2090_3C64) == .noteOn(channel: 0, note: 60, velocity: 100)`.
  - `boundCCIsControlOnly`: `boundSources = [.cc(channel: 0, number: 21)]`, CC21=10 → `[.control(.cc(channel:0, number:21), value: 10)]`.
  - `panicSilencesEverySeenSlot`: slot0·slot1에 음을 보낸 뒤 `panic()` → 두 슬롯 모두 CC123 포함; `busySlots.isEmpty`.

- [ ] **Step 2: `swift test --filter RouterTests` → FAIL**
- [ ] **Step 3: 위 규칙대로 구현** — 기록은 `[UInt8: [(slot, note)]]` (입력 음 → 출력 목록)과 `sustainedSlots: Set<Int>`, `seenSlots: Set<Int>`.
- [ ] **Step 4: `swift test --filter RouterTests` → PASS**
- [ ] **Step 5: Commit** — `feat(core): add MIDI router with held-note tracking`

---

### Task 4: 컨트롤러 입력 (감도·노브 종류·따라잡기)

**Files:**
- Create: `JunStudioCore/Sources/JunStudioCore/MIDI/ControllerInput.swift`
- Test: `JunStudioCore/Tests/JunStudioCoreTests/ControllerInputTests.swift`

**Interfaces:**
- Consumes: `VelocityMap`, `KnobMode` (Task 2), `VelocityMap.apply` (Task 3)
- Produces:
  - `extension VelocityMap { static func calibrate(soft: [UInt8], hard: [UInt8]) -> VelocityMap }`
  - `struct LearnDetector: Sendable { init(); mutating func feed(_ value: UInt8) -> KnobMode? }`
  - `func relativeDelta(_ value: UInt8, mode: KnobMode) -> Int`
  - `struct Pickup: Sendable { init(); private(set) var engaged: Bool; private(set) var lastHardware: Double?; mutating func reset(); mutating func input(hardware: Double, screen: Double) -> Double? }`

규칙:
- `calibrate`: `lo` = soft 평균(반올림), `hi` = hard 평균(반올림). `hi - lo < 20`이면 실패로 보고 `VelocityMap()` 기본값을 돌려준다.
- `LearnDetector`: 값 6개가 모이기 전에는 `nil`. 서로 다른 값이 3개 이하이고 모두 61...67 이면 `.relativeOffset`, 모두 `{1,2,3,125,126,127}` 안이면 `.relativeTwos`, 그 밖은 `.absolute`.
- `relativeDelta`: offset → `value - 64`, twos → `value < 64 ? value : value - 128`, absolute → 0. 한 칸 = 화면 값 1/100.
- `Pickup.input`: 이미 잡혔으면 `hardware`를 돌려준다. 아니면 `|hardware - screen| <= 0.02`이거나, 이전 `lastHardware`와 이번 값이 `screen`을 사이에 두면 잡는다. 못 잡으면 `nil`. `lastHardware`는 매번 갱신한다(화면의 흐린 점).

- [ ] **Step 1: 실패하는 테스트 작성**
  - `calibrateAverages`: `calibrate(soft: [20,22,18,24], hard: [110,115,120,118]) == VelocityMap(lo: 21, hi: 116)`.
  - `calibrateRejectsNarrowRange`: `calibrate(soft: [60,62,61,60], hard: [70,72,71,70]) == VelocityMap()`.
  - `detectsRelativeOffset`: `[65,65,63,65,63,65]` → 6번째에 `.relativeOffset`, 5번째까지 `nil`.
  - `detectsRelativeTwos`: `[1,1,127,1,2,1]` → `.relativeTwos`.
  - `slowAbsoluteTurnNearMiddleIsAbsolute`: `[63,64,65,66,67,68]` → `.absolute`.
  - `relativeDeltas`: `relativeDelta(63, .relativeOffset) == -1`, `relativeDelta(127, .relativeTwos) == -1`, `relativeDelta(3, .relativeTwos) == 3`.
  - `pickupWaitsUntilCrossing`: screen 0.5 → hardware 0.2 `nil`, 0.3 `nil`, 0.6 → `0.6`, `engaged == true`; `reset()` 후 `engaged == false`.
  - `pickupEngagesWithinTolerance`: screen 0.5, 첫 값 0.49 → `0.49`.

- [ ] **Step 2: `swift test --filter ControllerInputTests` → FAIL**
- [ ] **Step 3: 구현**
- [ ] **Step 4: `swift test --filter ControllerInputTests` → PASS**
- [ ] **Step 5: Commit** — `feat(core): add velocity calibration, knob mode detection and pickup`

---

### Task 5: 셋리스트 이동

**Files:**
- Create: `JunStudioCore/Sources/JunStudioCore/Setlist/Navigation.swift`
- Test: `JunStudioCore/Tests/JunStudioCoreTests/NavigationTests.swift`

**Interfaces:**
- Consumes: `SetList`, `SetCursor`, `Song`, `Part` (Task 2)
- Produces:
  - `enum NavCommand: Sendable { case nextPart, prevPart, nextSong, prevSong }`
  - `extension SetList { func move(_ c: SetCursor, _ cmd: NavCommand) -> SetCursor; func upcoming(after c: SetCursor) -> Upcoming?; func clamp(_ c: SetCursor) -> SetCursor }`
  - `enum Upcoming: Equatable { case part(String), song(String) }` — 띠의 `다음 ▶ …`
  - `struct NavDebouncer: Sendable { var interval: TimeInterval = 0.3; mutating func accept(now: TimeInterval) -> Bool }`
  - `extension Song { static func template(title: String) -> Song }` — key `.c`, tempo 72, 파트 `[Part(name: "Verse", patch: "", overrides: .init())]`

규칙: `nextPart` 마지막 파트 → 다음 곡 0번 파트, 마지막 곡 마지막 파트 → 그대로. `prevPart` 0번 파트 → 이전 곡 마지막 파트, 첫 곡 0번 → 그대로. `nextSong`/`prevSong` → 그 곡 0번 파트, 끝이면 그대로. 파트가 0개인 곡은 건너뛴다. `clamp`: 곡·파트 수가 줄어 범위를 벗어난 커서를 가장 가까운 유효 위치로 (저장된 세션 복원용). 곡이 하나도 없으면 `SetCursor(song: 0, part: 0)`.

- [ ] **Step 1: 실패하는 테스트 작성** (곡 3개: 파트 2/1/3개)
  - `nextPartCrossesIntoNextSong`: `(0,1)` → `(1,0)`.
  - `nextAtEndStays` (Review Focus 3): `(2,2)` → `(2,2)`.
  - `prevPartGoesToPreviousSongLastPart`: `(1,0)` → `(0,1)`.
  - `skipsSongWithoutParts`: 가운데 곡 파트 0개 → `(0,1)` nextPart → `(2,0)`.
  - `upcomingShowsNextPartOrSong`: `(0,0)` → `.part("Chorus")`, `(0,1)` → `.song("<2번 곡 제목>")`, `(2,2)` → `nil`.
  - `clampFixesStaleCursor`: `(5,9)` → `(2,2)`.
  - `debouncerDropsBounce` (Review Focus 3): `accept(now: 0)` true, `0.1` false, `0.35` true.
  - `templateHasOneVersePart`: `Song.template(title: "새 곡").parts.map(\.name) == ["Verse"]`, tempo 72.

- [ ] **Step 2: `swift test --filter NavigationTests` → FAIL**
- [ ] **Step 3: 구현**
- [ ] **Step 4: `swift test --filter NavigationTests` → PASS**
- [ ] **Step 5: Commit** — `feat(core): add setlist navigation and pedal debounce`

---

### Task 6: 음악·오디오 계산과 잠재우기 판정

**Files:**
- Create: `JunStudioCore/Sources/JunStudioCore/Audio/{MusicMath,SleepPolicy}.swift`
- Test: `JunStudioCore/Tests/JunStudioCoreTests/MusicMathTests.swift`, `SleepPolicyTests.swift`

**Interfaces:**
- Consumes: `Song`, `PitchClass`, `SoundCategory` (Task 2)
- Produces:
  - `func soundingKey(song: Song, transpose: Int) -> PitchClass` — `(droneKey ?? key).transposed(transpose)`
  - `enum Intervals { case root, fifth, fifthOctave; init(knob: Double) }` — `< 1/3` root, `< 2/3` fifth, 나머지 fifthOctave
  - `struct DroneVoice: Equatable { file: PitchClass; cents: Float }`
  - `func droneVoices(key: PitchClass, intervals: Intervals) -> [DroneVoice]` — root `[(k,0)]`, fifth `+ (k+7, 0)`, fifthOctave `+ (k+7, 0), (k, 1200)`
  - `enum DelayNote { case quarter, dottedEighth }`, `func delaySeconds(tempo: Double, _ n: DelayNote) -> Double`
  - `func outputLatencyMs(bufferFrames: Int, deviceLatency: Int, safetyOffset: Int, streamLatency: Int, sampleRate: Double) -> Double`
  - `func dspLoad(elapsedNanos: UInt64, frames: Int, sampleRate: Double) -> Double` (0 = 놀음, 1 = 버퍼 시간 전부 사용)
  - `func dbToGain(_ db: Double) -> Float`, `func gainToDb(_ g: Float) -> Float` (g ≤ 0이면 -160)
  - `func fallbackProgram(for c: SoundCategory) -> UInt8` — piano 0, ep 4, organ 16, strings 48, 나머지 89
  - `func cpuColor(_ load: Double) -> StatusLevel` (`enum StatusLevel { ok, warn, danger }`, 0.70 이상 warn, 0.85 이상 danger)
  - `enum SlotState: Sendable { case awake, asleep }`
  - `struct SleepPolicy: Sendable { var thresholdDb: Float = -90; var hold: TimeInterval = 1.0; mutating func evaluate(slot: Int, levelDb: Float, active: Bool, busy: Bool, now: TimeInterval) -> SlotState }`

`SleepPolicy`: `active`(현재 파트 슬롯)이거나 `busy`이거나 `levelDb >= thresholdDb`면 조용해진 시각을 지우고 `.awake`. 아니면 조용해진 시각을 기록하고, 그로부터 `hold` 이상 지났으면 `.asleep`.

- [ ] **Step 1: 실패하는 테스트 작성**
  - `soundingKeyFollowsTranspose`: key G, transpose +2 → `.a`; droneKey D, transpose 0 → `.d`.
  - `fifthOctaveVoices`: `droneVoices(key: .g, intervals: .fifthOctave) == [.init(file: .g, cents: 0), .init(file: .d, cents: 0), .init(file: .g, cents: 1200)]`; `Intervals(knob: 0.5) == .fifth`.
  - `delayTimes`: 120 BPM quarter == 0.5, dottedEighth == 0.375.
  - `latencyAt128`: `(128, 24, 16, 0, 48000)` → 3.5 (±0.001).
  - `dspLoadHalf`: 128 프레임 @48k = 2_666_666 ns; `elapsedNanos: 1_333_333` → 0.5 (±0.001).
  - `fallbackPrograms`: `.piano == 0`, `.organ == 16`, `.pad == 89`.
  - `cpuThresholds`: 0.69 ok, 0.70 warn, 0.85 danger.
  - `sleepsAfterOneQuietSecond`: 조용함 t=0, 0.9 → awake; 1.0 → asleep.
  - `busyOrActiveNeverSleeps`: busy true로 t=0…5 → 계속 awake; active true도 같음.
  - `soundResetsTimer`: t=0 조용, t=0.8 -40 dB, t=1.5 조용, t=2.4 → awake, t=2.5 → asleep.

- [ ] **Step 2: `swift test --filter "MusicMathTests|SleepPolicyTests"` → FAIL**
- [ ] **Step 3: 구현**
- [ ] **Step 4: 같은 명령 → PASS**
- [ ] **Step 5: Commit** — `feat(core): add drone, tempo, latency math and sleep policy`

---

### Task 7: 저장과 복구, 패치 라이브러리

**Files:**
- Create: `JunStudioCore/Sources/JunStudioCore/Storage/{DataStore,PatchLibrary}.swift`
- Test: `JunStudioCore/Tests/JunStudioCoreTests/StorageTests.swift`

**Interfaces:**
- Consumes: `Patch` (Task 2)
- Produces:
  - `struct DataStore: Sendable { let root: URL; init(root: URL); static var defaultRoot: URL /* ~/Library/Application Support/JunStudio */; func save<T: Encodable>(_ v: T, name: String, backup: Bool) throws; func load<T: Decodable>(_ t: T.Type, name: String) throws -> T?; func loadRecovering<T: Decodable>(_ t: T.Type, name: String) -> (value: T?, recovered: Bool) }`
  - `struct PatchLibrary: Sendable { init(bundled: URL, user: URL); subscript(name: String) -> Patch? { get }; var all: [Patch] /* 이름순 */; var problems: [String] }`

규칙:
- `save`: `<name>.json.tmp`에 쓰고 `FileManager.replaceItemAt`로 바꾼다 (원자적). `backup: true`면 `Backups/<name>-<yyyyMMdd-HHmmss-SSS>.json`에 복사하고 그 이름의 백업을 최신 10개만 남긴다. JSON은 `.prettyPrinted, .sortedKeys`.
- `load`: 파일이 없으면 `nil`.
- `loadRecovering` (Review Focus 5): 디코드 실패 시 깨진 파일을 `<name>.corrupt-<날짜>.json`으로 옮기고, 백업을 최신부터 디코드해 처음 성공한 것을 원래 이름으로 복원한다 → `(값, true)`. 모두 실패하면 `(nil, true)`.
- `PatchLibrary`: 두 폴더의 `*.json`을 읽고 `validate()` 실패나 디코드 실패는 건너뛰며 `problems`에 `"<파일명>: <이유>"`를 넣는다. 같은 이름은 사용자 폴더가 이긴다.

- [ ] **Step 1: 실패하는 테스트 작성** (임시 폴더 사용)
  - `roundTrips`: `SetList` 저장 → 로드 == 원본.
  - `keepsTenBackups`: 12번 저장(backup true) → `Backups`에 `setlist-*.json` 10개.
  - `recoversFromCorruptFile` (Review Focus 5): 2번 저장 후 `setlist.json`에 `"{garbage"` 기록 → `loadRecovering` → `recovered == true`, 값 == 두 번째 저장본, `setlist.corrupt-*.json` 존재.
  - `missingFileIsNil`: `load(Session.self, name: "session") == nil`.
  - `userPatchOverridesBundled`: 같은 이름 패치를 두 폴더에 (category 다르게) → `library["X"]?.category ==` 사용자 쪽.
  - `invalidPatchReported`: 레이어 0개 패치 파일 → `all`에 없고 `problems.count == 1`.

- [ ] **Step 2: `swift test --filter StorageTests` → FAIL**
- [ ] **Step 3: 구현**
- [ ] **Step 4: `swift test --filter StorageTests` → PASS**
- [ ] **Step 5: Commit** — `feat(core): add atomic storage with backups and patch library`

---

### Task 8: P0 검증 (플러그인·MIDI·지연·상태)

설계서 8장 P0. 이 Task가 실패하면 **멈추고 결과를 보고한 뒤 계획을 다시 정한다.**

**Files:**
- Create: `JunStudio/Engine/PluginHost.swift`, `JunStudio/Engine/DeviceInfo.swift`, `JunStudio/MIDI/MIDIInput.swift`, `JunStudio/Support/DevMenu.swift`, `docs/p0-results.md`
- Modify: `JunStudio/App/JunStudioApp.swift` (개발 메뉴 연결)

**Interfaces:**
- Consumes: `AUComponentID`, `fourCC`, `MIDIEvent(ump:)`, `outputLatencyMs` (Task 2, 3, 6)
- Produces:
  - `enum PluginHost { @MainActor static func instantiate(_ id: AUComponentID) async throws -> AVAudioUnit; static func state(of u: AVAudioUnit) throws -> Data /* fullStateForDocument ?? fullState 를 binary plist로 */; static func restore(_ d: Data, into u: AVAudioUnit) throws }` — `instantiate`는 `options: .loadInProcess`로 시도하고 실패하면 기본 옵션으로 한 번 더.
  - `enum DeviceInfo { static func defaultOutput() -> AudioDeviceID?; static func name(_ id: AudioDeviceID) -> String; static func uid(_ id: AudioDeviceID) -> String; static func setBufferFrames(_ n: UInt32, _ id: AudioDeviceID) throws; static func latencyFrames(_ id: AudioDeviceID) -> (device: Int, safety: Int, stream: Int); static func onOverload(_ id: AudioDeviceID, _ handler: @escaping @Sendable () -> Void) -> AnyObject /* 해제 시 리스너 제거 */ }` — 과부하는 `kAudioDeviceProcessorOverload` 속성 리스너.
  - `final class MIDIInput: Sendable { init(handler: @escaping @Sendable (MIDIEvent) -> Void) throws; func connectAllSources(); var sourceNames: [String] { get }; var onSetupChanged: (@Sendable () -> Void)? }` — `MIDIInputPortCreateWithProtocol(._1_0)`, 장치를 꽂으면(`kMIDIMsgSetupChanged`) 다시 전부 연결.

- [ ] **Step 1: 개발 Mac에 Vital(AU)과 Spitfire LABS를 설치한다.** `auval -a | grep -i -E "vital|spitfire"` 결과의 type/subtype/manufacturer를 `docs/p0-results.md`에 적는다.
- [ ] **Step 2: 위 Interfaces 구현 + 개발 메뉴(⌥를 누른 채 앱 메뉴)** 항목: `Load AU…`(4CC 3개 입력), `Dump State to Desktop`(`~/Desktop/junstudio-state-<subtype>.plist`), `Restore State from File…`, `Show Latency`(`outputLatencyMs` 결과). 로드한 AU 하나를 `AVAudioEngine` 메인 믹서에 연결하고, `MIDIInput` 이벤트를 `scheduleMIDIEventBlock`으로 바로 보낸다.
- [ ] **Step 3: 앱 빌드 → `** BUILD SUCCEEDED **`**
- [ ] **Step 4: 수동 검증 후 `docs/p0-results.md`에 통과/실패를 적는다**
  1. Vital을 불러오고 MIDI 건반으로 치면 소리가 난다. `Show Latency` ≤ 10.0 ms (128 프레임, 48 kHz).
  2. Vital 상태를 저장하고 앱을 다시 켜 복원하면 같은 소리가 난다. LABS도 같다.
  3. **상태 틀 확인**: `plutil -p ~/Desktop/junstudio-state-Vita.plist`에서 프리셋 JSON이 들어 있는 키를 찾아 적는다. 그 JSON의 값 하나(예: 필터 컷오프)를 바꿔 다시 plist로 만들고 `Restore State from File…` → Vital 화면에서 값이 바뀐 것을 확인한다.
  4. 30분 동안 치며 `onOverload` 횟수가 0이다.
- [ ] **Step 5: 게이트** — 1~3 중 하나라도 실패하면 여기서 멈추고 결과를 보고한다 (설계서 11장 대응: AUv3 out-of-process, 수동 캡처 등). 모두 통과하면 다음 Task.
- [ ] **Step 6: Commit** — `feat(app): add P0 plugin host, MIDI input and device info`

---

### Task 9: 오디오 엔진 리그

**Files:**
- Create: `JunStudio/Engine/{AudioEngine,LayerSlot,FallbackSound}.swift`, `JunStudio/Resources/Patches/dev-piano.json`, `dev-pad.json`, `dev-strings.json`
- Test: `JunStudioTests/EngineRenderTests.swift`

**Interfaces:**
- Consumes: `PluginHost` (Task 8), `Patch`, `Song`, `PartOverrides`, `AppSettings` (Task 2), `RouteTarget`, `RouteLayer` (Task 3), `SleepPolicy`, `SlotState`, `fallbackProgram`, `delaySeconds`, `dbToGain`, `dspLoad` (Task 6), `PatchLibrary` (Task 7)
- Produces:
  - `enum EngineMode { case realtime, offline(sampleRate: Double, maxFrames: AVAudioFrameCount) }`
  - `struct SongRig { let songIndex: Int; let slots: [[LayerSlot]] /* 파트별 레이어 */ }`
  - `final class LayerSlot { let id: Int; let patchName: String; let layerIndex: Int; let category: SoundCategory; let isBackup: Bool }`
  - `@MainActor final class AudioEngine` —
    `init(mode: EngineMode)`,
    `func start(settings: AppSettings) throws`,
    `func restart() throws` (설정 변경·장치 변경 후),
    `func loadRig(song: Song, index: Int, library: PatchLibrary) async -> SongRig` (현재 곡 + 다음 곡 두 개만 캐시, 나머지 해제),
    `func activate(part: Int, rig: SongRig, patch: Patch, overrides: PartOverrides, globalTranspose: Int) -> [RouteLayer]`,
    `func setMacro(_ knob: Int, _ value: Double)`,
    `func setButton(layer: Int, index: Int, on: Bool)`,
    `func setLayerVolume(layer: Int, db: Double)`,
    `func setTempo(_ bpm: Double)`, `func markBeatOrigin()`,
    `func setMaster(volume: Double, mono: Bool, band: Bool, bandHz: Double, dim: Bool)`,
    `nonisolated func send(_ targets: [RouteTarget])` (MIDI 스레드에서 호출; `.layer`만 처리),
    `func tickSleep(now: TimeInterval, busy: Set<Int>)`,
    `func slotState(_ id: Int) -> SlotState`,
    `nonisolated var meters: Meters` (`final class Meters: Sendable` — 슬롯별 레벨 dB, 마스터 L/R, 클립 시각, `dspLoad`; 모두 `Atomic<UInt32>`(Float bit pattern) 또는 `Atomic<UInt64>`),
    `var droneInput: AVAudioMixerNode` (Task 11이 연결),
    `func renderOffline(seconds: Double) throws -> AVAudioPCMBuffer` (offline 모드 전용).

그래프 (설계서 5, 5.6.3 ②):
- 슬롯마다: `AU → layerEQ(AVAudioUnitEQ 3밴드: 0 = 하이패스(LOW CUT 버튼 200 Hz 또는 patch.lowCutHz), 1 = 하이쉘프(BRIGHT +4 dB@4 kHz / SOFT −4 dB@3 kHz / AIR +3 dB@10 kHz), 2 = 예비) → layerFader(AVAudioMixerNode, volumeDb)` → 연결점 여러 개(`connect(_:to:[AVAudioConnectionPoint],…)`): 그룹 버스(keys/pads/synth, 볼륨 1), reverbSend, delay1Send, delay2Send, shimmerSend. 각 센드 볼륨은 `AVAudioMixingDestination.volume` = 레이어 센드 × 노브.
  - reverbSend = `reverbSend × (keys면 노브2, 아니면 노브3)`; delay1Send = `delaySend × 노브5`; delay2Send = `delaySend × 노브6`; shimmerSend = pads 그룹만 `노브4`.
- keys 버스 → `keysEQ`(하이쉘프 3 kHz, 노브1: 0 → −12 dB, 0.5 → 0 dB, 1 → +12 dB) → `AUDynamicsProcessor`(노브7: 0 → 임계 0 dB, 1 → −30 dB) → master.
- pads·synth 버스 → master. 리버브(`AVAudioUnitReverb .largeHall2`, wet 100) → master. 딜레이 1·2(`AVAudioUnitDelay`, wet 100, feedback 35, delayTime = `delaySeconds`) → master. 시머 = `AVAudioUnitTimePitch(pitch +1200)` → `AVAudioUnitReverb .cathedral` (wet 100) → master.
- 노브8 SYNTH TONE: 패치 `macros`의 `knob == 8` 항목을 AU `parameterTree`에서 찾아 `min + (max-min)×값`으로 설정. 노브 1~7도 패치 `macros`에 같은 번호가 있으면 함께 적용한다.
- master → masterEQ(하이패스, BAND 켜면 `bandHz`) → 두 갈래: 스테레오 믹서와 모노 믹서(1채널 포맷) → 메인 믹서. MONO는 두 믹서 볼륨만 바꾼다(재연결 없음). DIM은 메인 믹서 ×`dbToGain(-12)`.
- 버튼: `OCTAVE`는 `RouteLayer.transpose`에 +12, `LOW CUT`/`BRIGHT`/`SOFT`/`AIR`는 layerEQ, `DELAY`는 delaySend +0.3, 그 밖의 이름은 `buttonParams[index]`가 있으면 AU 파라미터를 off/on 값으로, 없으면 버튼을 비활성(화면 `—`)으로 둔다. `HALF TIME`은 1차에서 비활성.
- MIDI 스레드 전달: 슬롯 id → `scheduleMIDIEventBlock` 표를 `Mutex`에 두고 `send`가 잠금 안에서 블록만 꺼내 잠금 밖에서 호출한다(블록 호출 자체는 실시간 안전). 잠든 슬롯도 블록은 유지한다.
- 템포: 모든 AU에 `musicalContextBlock`을 단다. 템포와 박 기준 시각은 `Atomic`에서 읽는다(렌더 스레드에서 잠금 금지). 박 위치 = `(지금 − 박 기준) × tempo / 60`; 박 기준은 곡을 불러온 뒤 첫 Note On에서 `markBeatOrigin()`.
- 잠재우기: `tickSleep`이 100 ms마다 `SleepPolicy.evaluate`. `.asleep`이면 `disconnectNodeOutput(au)`, 다시 쓰면 재연결(설계서 5.1.1).
- 비상 소리(설계서 5.1.4): `instantiate` 실패, 상태 복원 실패, 또는 component가 `aumu/samp/appl`이고 `state == nil`이면 `AVAudioUnitSampler`에 `/System/Library/Components/CoreAudio.component/Contents/Resources/gs_instruments.dls`를 `loadSoundBankInstrument(at:program: fallbackProgram(category), bankMSB: 0x79, bankLSB: 0)`로 싣는다. 앞의 두 경우만 `isBackup = true`.
- 부하: 메인 믹서 AU에 `AUAudioUnit.renderObserver`를 달아 렌더 전후 `mach_absolute_time` 차이로 `dspLoad`를 계산해 `meters`에 쓴다. 레벨은 각 layerFader·메인 믹서에 `installTap(bufferSize: 1024)`으로 RMS를 계산해 쓴다.
- 개발 패치 3개(`dev-piano` category piano, `dev-pad` pad, `dev-strings` strings): 레이어 1개, component `aumu/samp/appl`, state 없음, `buttons`는 종류 기본값. 1차 사운드(P4a)가 오기 전까지 이것으로 개발한다.

- [ ] **Step 1: 실패하는 테스트 작성** (`EngineRenderTests`, `.offline(sampleRate: 48000, maxFrames: 4096)`)
  - `activePartMakesSound`: 곡(파트1 `dev-piano`, 파트2 `dev-pad`) → `activate(part: 0)` → `send([.layer(slot:, .noteOn(0,60,100))])` → `renderOffline(0.5)` RMS > −60 dB.
  - `previousPartSleepsAfterTail`: 파트1에서 음을 치고 떼기 → `activate(part: 1)` → 0.1초 단위로 3초 렌더하며 `tickSleep` → 파트1 슬롯 `slotState == .asleep`, 파트2 슬롯 `.awake`.
  - `missingComponentFallsBack`: 레이어 component `aumu/ZZZZ/ZZZZ` → 해당 `LayerSlot.isBackup == true`, Note On 후 RMS > −60 dB.
  - `dimLowersOutput`: 같은 음을 DIM 끄고/켜고 렌더 → RMS 차이 11...13 dB.

- [ ] **Step 2: 앱 테스트 `-only-testing:JunStudioTests/EngineRenderTests` → FAIL**
- [ ] **Step 3: 구현**
- [ ] **Step 4: 같은 명령 → PASS**
- [ ] **Step 5: 수동 검증 (SHIMMER 음질, 설계서 11장)** — Vital 패드로 노브4를 0 → 1로 돌려 들어 본다. 결과(쓸 만함/부족함)를 `docs/p0-results.md`에 적는다. 부족하면 2차 계획에 Supermassive 대체를 넣는다.
- [ ] **Step 6: Commit** — `feat(app): add audio engine rig with buses, sleep and fallback`

---

### Task 10: MIDI 처리기와 컨트롤 연결

**Files:**
- Create: `JunStudio/MIDI/MIDIProcessor.swift`
- Test: `JunStudioTests/MIDIControlTests.swift`

**Interfaces:**
- Consumes: `MIDIInput` (Task 8), `MIDIRouter`, `RouteTarget` (Task 3), `LearnDetector`, `Pickup`, `relativeDelta` (Task 4), `NavDebouncer`, `NavCommand` (Task 5), `AudioEngine.send` (Task 9)
- Produces:
  - `final class MIDIProcessor: Sendable` —
    `init(engine: AudioEngine, onControl: @escaping @Sendable (ControlSource, UInt8) -> Void, onDrone: @escaping @Sendable (PitchClass) -> Void)`,
    `func handle(_ e: MIDIEvent)` (MIDI 스레드),
    `func update(_ change: @Sendable (inout MIDIRouter) -> Void)` (메인에서 레이어·조옮김·바인딩 바꿀 때),
    `var busySlots: Set<Int> { get }`, `func panic()`,
    `let activity: Atomic<UInt64>` (마지막 입력 시각 ns, 띠의 MIDI 표시등).
  - `@MainActor final class ControlMapper` (AppState가 소유) — `var bindings: [ControlBinding]`, `var learning: ControlTarget?`, `func handle(source: ControlSource, value: UInt8, now: TimeInterval) -> ControlAction?`
  - `enum ControlAction: Equatable { case setMacro(Int, Double), setFirstPadFader(Double), setDroneVolume(Double), setMasterVolume(Double), navigate(NavCommand), learned(ControlBinding) }`

규칙: 라우터는 `Mutex<MIDIRouter>` 안에서만 바꾼다. `handle`은 잠금 안에서 `process`만 하고, 잠금 밖에서 `.layer`는 `engine.send`, `.control`은 `onControl`, `.drone`은 `onDrone`으로 넘긴다(`onControl`/`onDrone`은 `Task { @MainActor … }`). `ControlMapper`: 학습 중이면 CC는 `LearnDetector`로 6개를 모아 모드를 정하고, 음은 바로 `.absolute`로 정해 `.learned`를 돌려준다. 절대값 노브는 노브별 `Pickup`을 거친다(값 = `value/127`). 상대값은 `relativeDelta × 0.01`을 현재 값에 더해 0...1로 자른다. `next/prev` 대상은 값 ≥ 64(누름)일 때만, `NavDebouncer`를 거쳐 `.navigate`. 파트가 바뀌면 AppState가 `resetPickups()`를 부른다.

- [ ] **Step 1: 실패하는 테스트 작성** (`ControlMapper` 단위 + `MIDIProcessor` 오프라인 엔진)
  - `learnsAbsoluteKnob`: `learning = .macro(3)` → CC21 값 10,12,14,16,18,20 → 6번째에 `.learned(ControlBinding(source: .cc(channel:0, number:21), target: .macro(3), mode: .absolute))`.
  - `pickupBlocksJumpAfterPartChange`: 노브3 화면 0.5, `resetPickups()` → CC21=13(≈0.1) → `nil`; CC21=70(≈0.55) → `.setMacro(3, 70/127)`.
  - `relativeKnobSteps`: 바인딩 mode `.relativeOffset`, 화면 0.5 → 값 65 → `.setMacro(3, 0.51)`.
  - `navNoteDebounced` (Review Focus 3): note 96 → `.nextPart` 바인딩, t=0 누름 → `.navigate(.nextPart)`, t=0.1 누름 → `nil`.
  - `processorRoutesNotesToEngine`: 오프라인 엔진 + dev-piano 활성 → `handle(.noteOn(0,60,100))` 후 렌더 RMS > −60 dB, `activity` > 0.

- [ ] **Step 2: `-only-testing:JunStudioTests/MIDIControlTests` → FAIL**
- [ ] **Step 3: 구현**
- [ ] **Step 4: 같은 명령 → PASS**
- [ ] **Step 5: Commit** — `feat(app): add MIDI processor and control mapping with learn`

---

### Task 11: 드론 플레이어

**Files:**
- Create: `JunStudio/Engine/DronePlayer.swift`, `scripts/make-dev-drones.swift`, `JunStudio/Resources/Drones/` (개발용 파일)
- Test: `JunStudioTests/DronePlayerTests.swift`

**Interfaces:**
- Consumes: `AudioEngine.droneInput` (Task 9), `DroneState`, `DroneSet` (Task 2), `droneVoices`, `Intervals` (Task 6)
- Produces:
  - `@MainActor final class DronePlayer` — `init(engine: AVAudioEngine, output: AVAudioMixerNode, folder: URL)`, `func load() -> Bool` (파일 24개 전부 있으면 true), `var available: Bool`, `func play(key: PitchClass?, state: DroneState)` (nil = OFF), `func apply(_ state: DroneState)`, `private(set) var fading: (from: PitchClass?, to: PitchClass?)?` (화면의 두 패드 동시 반짝임)
- 파일 이름: `drone-<set>-<PitchClass.rawValue 두 자리>.caf` (예: `drone-a-07.caf` = SET A, G). AAC CAF (설계서 5.5).

구조: 세트(A/B) × 덱(2개, 크로스페이드용) × 목소리(최대 3: `droneVoices`) 마다 `AVAudioPlayerNode`; 1200 cent 목소리만 `AVAudioUnitTimePitch`를 거친다. 각 덱 → 덱 믹서 → 세트 믹서 → 드론 EQ(0 = 로우패스 컷오프 `300 × (20000/300)^cutoff` Hz, 1 = 하이패스 LOW CUT 150 Hz) → 드론 믹서(볼륨 = `volume`) → `output`. 시머 센드는 드론 믹서에서 엔진 시머 체인으로(볼륨 = `shimmer`). 주 세트 볼륨 1, 다른 세트 볼륨 = `layer2`. 버퍼는 `load()` 때 `AVAudioPCMBuffer`로 모두 풀어 두고 `scheduleBuffer(…, options: .loops)`. 크로스페이드: 메인 스레드 30 Hz 타이머로 2초 동안 새 덱 0 → 1, 옛 덱 1 → 0, 끝나면 옛 덱 정지.

- [ ] **Step 1: `scripts/make-dev-drones.swift` 작성** — 12키 × 2세트, 10초, 근음+5도 사인 화음(세트 B는 한 옥타브 위)을 AAC CAF로 `JunStudio/Resources/Drones/`에 쓴다. 실행: `swift scripts/make-dev-drones.swift JunStudio/Resources/Drones` → 파일 24개. (실제 드론은 P4a 사운드 계획에서 같은 이름으로 바꾼다)
- [ ] **Step 2: 실패하는 테스트 작성** (오프라인 엔진)
  - `crossfadeEndsOnNewKey`: `play(.g)` → 0.5초 렌더 → `play(.a)` → `fading?.to == .a` → 2.1초 렌더(타이머 대신 테스트용 `advanceFade(seconds:)`) → `fading == nil`, G 덱 플레이어 `isPlaying == false`.
  - `offStopsSound`: `play(nil)` 후 2.1초 → RMS < −90 dB.
  - `missingFilesUnavailable`: 빈 폴더 → `load() == false`, `available == false`, `play(.c)`가 죽지 않음.
- [ ] **Step 3: `-only-testing:JunStudioTests/DronePlayerTests` → FAIL**
- [ ] **Step 4: 구현** (`advanceFade(seconds:)`는 타이머와 같은 함수를 부르는 `internal` 메서드)
- [ ] **Step 5: 같은 명령 → PASS**
- [ ] **Step 6: Commit** — `feat(app): add drone player with crossfade and dev drones`

---

### Task 12: 앱 상태 (오케스트레이션, 이어 하기, 잠금)

**Files:**
- Create: `JunStudio/App/AppState.swift`, `JunStudio/App/PowerAssertion.swift`, `JunStudio/Resources/example-setlist.json`
- Test: `JunStudioTests/AppStateTests.swift`

**Interfaces:**
- Consumes: Task 2~11 전부
- Produces:
  - `@MainActor @Observable final class AppState` —
    `init(dataRoot: URL, engineMode: EngineMode, bundle: Bundle = .main)`, `func start() async`,
    상태: `setList`, `cursor`, `knobs: [Double]`(8), `pickupDots: [Double?]`(8), `layerVolumes: [Double]`, `buttons: [[Bool]]`, `transpose`, `drone: DroneState`, `locked`, `settings`, `library`, `hud: String?`, `upcoming: Upcoming?`, `midiActive: Bool`, `dspLoad: Double`, `thermalSerious: Bool`, `outputName: String`, `outputMissing: Bool`, `problems: [String]`,
    동작: `navigate(_ cmd: NavCommand)`, `setTranspose(_ n: Int)`, `setKnob(_ i: Int, _ v: Double)`, `setLayerVolume(_ i: Int, _ db: Double)`, `toggleButton(layer: Int, index: Int)`, `playDrone(_ key: PitchClass?)`, `setDrone(_ s: DroneState)`, `setTempo(_ bpm: Double)`, `tapTempo(now: TimeInterval)`, `setLocked(_ on: Bool)`, `panic()`, `saveCurrentAsPart(name: String)`, `startLearning(_ t: ControlTarget)`.
  - `final class PowerAssertion { func begin(); func end() }` — `IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleDisplaySleep, …, "JunStudio 예배 잠금")`.

노브 번호: 화면·`setKnob`·`PartOverrides.knobs`·`MacroBinding.knob`은 **1...8**, 배열 `knobs`·`pickupDots`·`Session.knobs`는 0번 = 노브1.

규칙:
- `start()`: `settings`·`setlist`는 `loadRecovering`(복구됐으면 `problems`에 문구 추가). setlist가 없으면 번들의 `example-setlist.json`(느린 곡/중간/빠른 곡, 개발 패치 사용)을 복사한다. `session`을 읽어 `setList.clamp(cursor)`로 맞춘 뒤 엔진 시작 → 현재 곡 리그 → 세션의 노브·조옮김·드론·잠금 복원 → 다음 곡 `loadRig` 백그라운드 (설계서 5.7.1).
- `navigate`: 커서 이동 → 곡이 바뀌었으면 미리 불러 둔 리그로 바꾸고 그다음 곡을 미리 부른다 → `engine.activate` → `MIDIProcessor.update { $0.layers = … }` → 노브 = `overrides.knobs[i] ?? patch.knobDefault(i)` → `resetPickups()` → 곡이 바뀌었으면 드론을 `soundingKey`로 → `hud = 파트 이름`(1초 뒤 nil) → `session` 저장 (backup false).
- `setTranspose`: 라우터 레이어 transpose 다시 계산, 드론이 켜져 있으면 `soundingKey`로 크로스페이드(설계서 5.4).
- `setLocked(true)`: `PowerAssertion.begin()`, `hud`에 점검표 3줄(`방해 금지 켜기` / `전원 연결` / `다른 앱 종료`) 3초. 잠금 중에는 `saveCurrentAsPart`, 설정 변경, `startLearning`이 아무것도 하지 않는다(설계서 5.6.6).
- 1초 타이머: `dspLoad`, `ProcessInfo.thermalState >= .serious`, `midiActive`(마지막 입력 0.15초 이내) 갱신. 100 ms 타이머: `engine.tickSleep(busy: processor.busySlots)`.
- 장치 변경 (Review Focus 4): `AVAudioEngineConfigurationChange` 알림 → `DeviceInfo.defaultOutput()`이 없으면 `outputMissing = true`; 있으면 `engine.restart()` → 리그·커서·드론 유지 → `outputName` 갱신 → 설정한 장치 UID가 아니면 `outputMissing = true` 유지(빨간 테두리), 같은 장치가 돌아오면 false.
- `saveCurrentAsPart`: 현재 값 중 패치 기본값과 다른 노브·레이어 볼륨·버튼만 `PartOverrides`에 넣어 현재 곡 끝에 추가하고 setlist 저장(backup true).

- [ ] **Step 1: 실패하는 테스트 작성** (임시 `dataRoot`, `.offline`)
  - `firstRunCopiesExampleSetlist`: `start()` → `setList.songs.count == 3`, `cursor == SetCursor(song: 0, part: 0)`.
  - `sessionRestoredAfterRestart`: `navigate(.nextPart)` ×2, `setKnob(3, 0.8)`, `setLocked(true)` → 새 `AppState`(같은 폴더) `start()` → `cursor`·`knobs[2]`(노브3)·`locked`가 같음.
  - `transposeMovesDrone`: 곡 key G, `playDrone(.g)` → `setTranspose(2)` → `drone.key == .a`.
  - `lockBlocksSavePart`: `setLocked(true)` → `saveCurrentAsPart(name: "X")` → 파트 수 그대로.
  - `savePartStoresOnlyChangedKnobs`: 노브3만 바꾸고 저장 → 새 파트 `overrides.knobs.keys == [3]`.
  - `corruptSetlistRecovered` (Review Focus 5): 저장된 setlist 백업이 있는 상태에서 `setlist.json`을 깨뜨림 → `start()` → 곡 수 유지, `problems`가 비어 있지 않음.

- [ ] **Step 2: `-only-testing:JunStudioTests/AppStateTests` → FAIL**
- [ ] **Step 3: 구현**
- [ ] **Step 4: 같은 명령 → PASS**
- [ ] **Step 5: 수동 검증 (Review Focus 4)** — 앱을 켜고 이어폰으로 드론과 패드를 울리는 중 이어폰을 뽑는다 → 소리가 내장 스피커로 이어지고, 곡·파트·드론 키가 그대로다. 다시 꽂으면 이어폰으로 돌아간다.
- [ ] **Step 6: Commit** — `feat(app): add app state orchestration, session restore and lock`

---

### Task 13: 테마와 공용 컴포넌트

**선행 조건:** 설계서 P2a 라이브 화면 HTML 시안이 준서 확인을 거쳐 확정되어 있어야 한다(별도 디자인 작업, `design/live-mockup.html`). 시안의 크기·간격·색을 그대로 상수로 옮긴다(설계서 5.6.9).

**Files:**
- Create: `JunStudioCore/Sources/JunStudioCore/UI/UIMath.swift`, `JunStudio/UI/Theme.swift`, `JunStudio/UI/Components/{Knob,Fader,LedMeter,ToggleKey,DronePad}.swift`
- Test: `JunStudioCore/Tests/JunStudioCoreTests/UIMathTests.swift`

**Interfaces:**
- Produces:
  - Core: `func knobValue(start: Double, dragDeltaY: Double, fine: Bool) -> Double` (위로 200 pt = +1.0, fine이면 1/10, 0...1로 자름), `func scaleToFit(window: CGSize, base: CGSize = .init(width: 1440, height: 900)) -> CGFloat` (min 비율), `func faderDb(position: Double) -> Double` / `func faderPosition(db: Double) -> Double` (0...1 ↔ −∞(…−60)…+6 dB, 0 dB 눈금 위치 0.75)
  - App: `enum Theme` — 설계서 5.6.4 색 토큰 전부(`bg`, `panel`, `panelRaised`, `border`, `text`, `textMuted`, `textDim`, `ok`, `warn`, `danger`), `static func color(_ c: SoundCategory) -> Color`, 글꼴 크기 상수(곡 제목 28, HUD 40, 영어 라벨 13 Semibold 자간 0.5, 한국어 11, 값 12 Mono).
  - `Knob(label:koLabel:value:defaultValue:color:pickupDot:learning:ccLabel:onChange:onLearn:)` — 지름 64, LED 링 270°, 드래그·⌥ 미세·스크롤(`NSEvent` 로컬 모니터)·더블클릭 기본값, 따라잡기 중 점선 링과 흐린 점, 잡히면 한 번 깜빡임, 우클릭 메뉴 `MIDI Learn`, `accessibilityValue`와 증감 동작.
  - `Fader(db:defaultDb:color:onChange:)` 높이 260, 0 dB 눈금, 더블클릭 기본값. `LedMeter(levelDb:clipped:)`. `ToggleKey(title:on:color:enabled:action:)` 72×36, 켜짐 = 종류 색 면 + 왼쪽 LED 점 + 굵은 글자. `DronePad(key:playing:songKey:fading:action:)` 52×52.

- [ ] **Step 1: 실패하는 테스트 작성** — `knobValue(start: 0.5, dragDeltaY: 100, fine: false) == 1.0`; `fine: true` → `0.55`; `scaleToFit(window: .init(width: 1470, height: 956))` ≈ 1.0208 (min(1470/1440, 956/900)); `faderPosition(db: 0) == 0.75`, `faderDb(position: faderPosition(db: -12))` ≈ −12.
- [ ] **Step 2: `swift test --filter UIMathTests` → FAIL**
- [ ] **Step 3: 구현** (Core 함수, 그다음 컴포넌트 + 각 컴포넌트 `#Preview`)
- [ ] **Step 4: `swift test --filter UIMathTests` → PASS, 앱 빌드 성공, Xcode Preview에서 노브 드래그·더블클릭·우클릭 메뉴를 눈으로 확인**
- [ ] **Step 5: Commit** — `feat(ui): add theme tokens and canvas-based controls`

---

### Task 14: 라이브 화면

**Files:**
- Create: `JunStudio/UI/Live/{LiveView,SongBand,MacroRow,LayerStrips,DroneMasterStrip,PartList,DroneTools,KeyboardStrip,PartHUD}.swift`
- Modify: `JunStudio/App/JunStudioApp.swift` (창 = `LiveView`, 단축키, ⌘Q 확인)

**Interfaces:**
- Consumes: `AppState` (Task 12), 컴포넌트·`Theme`·`scaleToFit` (Task 13)
- Produces: `LiveView(state: AppState)` — 다른 Task가 쓰지 않는다

배치는 설계서 5.6.2의 1440×900 좌표 그대로 (높이: ① 64, ② 120, ③④ 420, ⑤⑥⑦ 200, ⑧ 56, 간격 8). `scaleToFit`으로 전체를 확대·축소한다. 영역별 동작은 설계서 5.6.3 ①~⑧, 피드백은 5.6.5, 잠금은 5.6.6, 단축키는 5.6.8을 따른다. 1차에서 다른 점: 띠의 패널 아이콘은 셋리스트·설정 2개만(브라우저·디자이너는 2차), ⑤의 "패치 브라우저(⌘B)" 안내는 숨긴다.
- 단축키: `←`/`→` 파트, `⌥←`/`⌥→` 곡, `⌘.` PANIC, `Esc` 패널 닫기. 잠금 중 ⌘L·⌘, 무시.
- 잠금 해제: 자물쇠 1초 길게 누름(진행 링). 잠금 중 ⌘Q → `NSApplicationDelegate.applicationShouldTerminate`에서 확인창.
- "동작 줄이기"(`accessibilityReduceMotion`)가 켜져 있으면 깜빡임·슬라이드 없이 HUD만.
- 미터는 `TimelineView(.periodic(by: 1/30))`에서 `meters`를 읽는다.

- [ ] **Step 1: 구현**
- [ ] **Step 2: 앱 빌드 → `** BUILD SUCCEEDED **`**
- [ ] **Step 3: 수동 검증 (개발 패치 + MIDI 건반)** — 각 항목을 확인하고 체크한다.
  1. 13인치 전체 화면과 1280×800 창에서 영역이 잘리거나 겹치지 않는다.
  2. `→`로 파트를 넘기면 띠가 밝아졌다 돌아오고 파트 이름 HUD가 1초 뜬다. 마지막 곡 끝에서는 그대로다.
  3. 건반 노브를 돌리면 화면 노브가 움직이고, 파트를 넘긴 뒤에는 점선 링과 흐린 점이 보이다가 지나가면 잡힌다.
  4. 드론 패드를 누르면 2초 동안 두 패드가 함께 빛나며 바뀐다. TRANSPOSE +2면 띠에 `Key G → A`.
  5. 누른 건반이 ⑧에서 레이어 색으로 켜지고, 36~47은 드론 색 바탕이다.
  6. 잠금 중 ⌘L이 안 열리고, 자물쇠를 짧게 누르면 안 풀리며 1초 누르면 풀린다. 잠금 중 Mac이 잠자지 않는다(`pmset -g assertions`에 `JunStudio 예배 잠금`).
  7. VoiceOver로 노브 이름과 값이 읽히고 증감이 된다.
- [ ] **Step 4: Commit** — `feat(ui): add live screen with lock mode and shortcuts`

---

### Task 15: 셋리스트 서랍과 설정 (1차 범위)

**Files:**
- Create: `JunStudio/UI/Panels/{SetlistDrawer,SettingsSheet,CalibrationView}.swift`

**Interfaces:**
- Consumes: `AppState` (Task 12), `Song.template` (Task 5), `VelocityMap.calibrate`, `KnobMode` (Task 4), `DeviceInfo` (Task 8)

셋리스트 서랍(⌘L, 오른쪽 40%, `Esc`로 닫음, 열려도 소리 계속): 곡 목록 끌어서 순서 바꾸기, `+ 새 곡`(`Song.template`), 곡 제목·키·템포·드론 키 입력, 곡을 펼치면 파트 목록(이름 바꾸기, 삭제, 순서), 파트 패치 고르기(1차: `library.all` 목록에서 고른다. 설계서 8장), `[+ 지금 상태를 파트로 저장]`. 저장할 때마다 `DataStore.save(…, backup: true)`.

설정 시트(⌘,): 출력 장치(`DeviceInfo` 목록, UID 저장), 버퍼 64/128/256, 샘플레이트 44100/48000, MIDI 입력 장치 목록(표시만), MIDI Learn 목록(대상·소스·모드 바꾸기·삭제, `next/prev part/song` 대상 학습 포함), 드론 트리거 옥타브(끔 / C0~B0 = 24...35 / C1~B1 = 36...47 / C2~B2 = 48...59), 건반 수 49/61/88, 밴드 저역 정리 주파수(80~200 Hz), `터치 감도 맞추기` 버튼 → `CalibrationView`.

`CalibrationView`: "가장 약하게 4번" → "가장 세게 4번" 안내와 진행 점 8개, 끝나면 `calibrate` 결과를 저장. 실패(`VelocityMap()` 반환)면 "다시 해 주세요" 문구를 띄우고 이전 값을 유지한다.

- [ ] **Step 1: 구현**
- [ ] **Step 2: 앱 빌드 성공**
- [ ] **Step 3: 수동 검증**
  1. 새 곡을 만들고 파트 2개에 서로 다른 개발 패치를 고르고, 노브3을 바꿔 `지금 상태를 파트로 저장` → 앱을 다시 켜도 남아 있다. `Backups/`에 파일이 생긴다.
  2. 곡 순서를 끌어서 바꾸면 라이브 화면 `2/3` 표시와 NEXT 순서가 바뀐다.
  3. 감도 맞추기를 끝까지 하고 약하게 쳐도 소리가 난다. 같은 세기로만 8번 치면 "다시 해 주세요"가 뜬다.
  4. 노브를 MIDI Learn하고 설정 목록에서 모드를 상대값으로 바꾸면 동작이 바뀐다.
  5. 버퍼를 256으로 바꾸면 `Show Latency` 값이 커진다.
- [ ] **Step 4: Commit** — `feat(ui): add setlist drawer, settings and velocity calibration`

---

### Task 16: 자동 연주 테스트

**Files:**
- Create: `JunStudioCore/Sources/JunStudioCore/Audio/StressScript.swift`, `JunStudio/Support/StressTest.swift`
- Modify: `JunStudio/Support/DevMenu.swift` (`Run Stress Test (2h)` 항목)
- Test: `JunStudioCore/Tests/JunStudioCoreTests/StressScriptTests.swift`

설계서 5.7.3은 MIDI 파일 재생이지만, 같은 일을 하는 결정적 생성 스크립트로 대신한다(파일 관리 불필요). 이벤트는 실물 건반과 같은 `MIDIProcessor.handle`을 지난다.

**Interfaces:**
- Produces:
  - Core: `struct StressScript { init(tempo: Double = 72, barsPerPart: Int = 16); func events(from: TimeInterval, to: TimeInterval) -> [(time: TimeInterval, item: StressItem)] }`, `enum StressItem: Equatable { case midi(MIDIEvent), navigate(NavCommand) }` — 마디마다 I–V–vi–IV(C, G, Am, F) 4음 화음 Note On/Off, 마디 시작에 CC64 127, 끝에 0, 오른손 4분음표 멜로디, `barsPerPart`마디마다 `.navigate(.nextPart)`, 셋리스트 끝에 닿으면 처음 곡으로(앱 쪽에서 커서를 0,0으로).
  - App: `@MainActor final class StressTest { func run(duration: TimeInterval) ; var report: String }` — 1초마다 CSV 한 줄: `elapsed,dspLoad,overloads,thermal,memoryMB,song,part` → `Logs/stress-<날짜>.csv`. 끝나면 `overloads 합계`, 최대 `dspLoad`, 최대 메모리를 HUD와 로그 끝에 쓴다.

- [ ] **Step 1: 실패하는 테스트 작성**
  - `everyNoteOnHasNoteOff`: 0~600초 이벤트에서 Note On마다 같은 음 Note Off가 뒤에 있다.
  - `navigatesEverySixteenBars`: 72 BPM, 16마디 = 53.333…초 → 0~120초에 `.navigate` 정확히 2개(53.33, 106.67).
  - `deterministic`: 같은 구간을 두 번 생성하면 같다.
- [ ] **Step 2: `swift test --filter StressScriptTests` → FAIL**
- [ ] **Step 3: 구현** (Core 스크립트 → 앱 `StressTest`가 이벤트 시각에 맞춰 `MIDIProcessor.handle`·`AppState.navigate` 호출, 과부하는 `DeviceInfo.onOverload` 횟수)
- [ ] **Step 4: `swift test --filter StressScriptTests` → PASS, 앱 빌드 성공**
- [ ] **Step 5: 개발 Mac에서 2시간 실행** — 리포트 `overloads 0`, 크래시 0 (설계서 1장). 결과를 `docs/p0-results.md`에 덧붙인다. 과부하가 있으면 로그의 `dspLoad`·`thermal` 시점을 보고 원인(잠재우기 미동작, 레이어 과다)을 고친 뒤 다시 돌린다.
- [ ] **Step 6: Commit** — `feat(dev): add deterministic 2-hour stress test with CSV log`

---

### Task 17: 패키징과 첫 전달 (P5a)

**Files:**
- Create: `scripts/package.sh`, `docs/install-checklist-ko.md`

**Interfaces:**
- Consumes: 앱 전체

`package.sh`: `xcodegen generate` → `xcodebuild -configuration Release -derivedDataPath build build` → `codesign --force --deep --options runtime --entitlements JunStudio/JunStudio.entitlements -s - build/…/JunStudio.app` → `ditto -c -k --keepParent JunStudio.app dist/JunStudio-<VERSION>.zip`. `VERSION`은 `JunStudioCore.version`과 같은 값을 `MARKETING_VERSION`으로 쓴다.

`install-checklist-ko.md` (설계서 10장 가이드의 1차분, 준서가 혼자 따라 하는 체크박스 문서): 1) ZIP 풀고 응용 프로그램 폴더로 옮기기, 보안 경고 → 시스템 설정 > 개인정보 보호 및 보안 > "그래도 열기" 2) Vital·LABS 설치 링크 3) 오디오 출력(인터페이스 / 이어폰 단자 + DI 박스) 4) 터치 감도 맞추기, 노브 MIDI Learn 5) 셋리스트 만들기 6) 예배 당일 체크리스트(전원 연결, 방해 금지 켜기 단축키, 다른 앱 종료, 잠금 켜기).

- [ ] **Step 1: `scripts/package.sh` 실행 → `dist/JunStudio-0.1.0.zip` 생성**
- [ ] **Step 2: 검증** — `codesign -dv --entitlements - dist에서 푼 JunStudio.app` 출력에 `flags=0x10002(adhoc,runtime)`와 `disable-library-validation`; 다른 사용자 계정(또는 `xattr -w com.apple.quarantine` 붙인 사본)에서 체크리스트대로 열어 실행된다.
- [ ] **Step 3: 준서 Mac 설치 (수동, P5a)** — 체크리스트를 준서가 혼자 따라 한다. 막힌 곳을 체크리스트에 고쳐 넣는다. 감도 맞추기와 노브 Learn을 한다. 2시간 자동 연주 테스트를 준서 Mac에서 한 번 돌린다.
- [ ] **Step 4: 리허설** — 예시 3곡을 페달로 넘기며 연주(설계서 1장 셋리스트 기준).
- [ ] **Step 5: Commit** — `chore: add packaging script and Korean install checklist`

---

## 1차에서 하지 않는 것 (2차 계획으로)

아르페지에이터(5.2.1)와 `HALF TIME`, 패치 브라우저·들어보기(`AUDITION`), 패치 디자이너, `.junset` 주고받기, 업데이트 알림(5.7.2), 사운드 제작 도구와 실제 패치 20/80개·드론(6장 파이프라인은 별도 계획으로, 1차 앱은 개발 패치·개발 드론으로 완성하고 P4a 결과 파일을 같은 이름으로 넣는다).
