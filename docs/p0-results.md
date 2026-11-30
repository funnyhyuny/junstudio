# P0 검증 결과

상태: **코드 완료, 수동 검증 대기 (사용자)**. 개발 Mac에 Vital·Spitfire LABS가 아직 설치되지 않았다.

## 하는 법

1. Vital(AU)과 Spitfire LABS를 설치한다.
2. `auval -a | grep -i -E "vital|spitfire"` 결과를 아래 표에 적는다.
3. 앱을 Debug로 빌드해 실행한다 (Release는 ⌥를 누른 채 실행). 메뉴 막대 `Developer` 메뉴를 쓴다.

| 항목 | 방법 | 결과 |
|---|---|---|
| 컴포넌트 코드 | `auval -a` | Vital: `aumu ____ ____` / LABS: `aumu ____ ____` |
| 1. Vital 소리 + 지연 | `Load Vital` → 건반 연주 → `Show Latency` ≤ 10.0 ms | 대기 |
| 2. 상태 복원 (Vital, LABS) | 소리 바꿈 → `Dump State to Desktop` → 앱 재실행 → 같은 AU 로드 → `Restore State from File…` | 대기 |
| 3. 상태 틀 (Vital) | `plutil -p ~/Desktop/junstudio-state-*.plist` 에서 프리셋 JSON 키 찾기 → 값 하나 수정 → 다시 plist로 → Restore → Vital 화면에서 값 확인 | 대기 (키 이름: ____) |
| 4. 30분 과부하 0 | 연주 후 `Show Latency`의 `overloads` | 대기 |
| SHIMMER 음질 (Task 9) | 노브4 0 → 1 | 대기 |

게이트: 1~3 중 하나라도 실패하면 구현을 멈추고 설계서 11장 대응(AUv3 out-of-process, 수동 캡처)으로 계획을 다시 정한다.

## 자동으로 확인된 것

- Apple 내장 Sampler(`aumu/samp/appl`) 로드, 상태 저장·복원, 없는 컴포넌트 오류, 기본 출력 장치 이름·지연 읽기 (`JunStudioTests/PluginHostTests` 4/4).

## 자동 연주 테스트 (Task 16)

| 실행 | 장소 | 소리 | 결과 |
|---|---|---|---|
| 5분 (`-stressSeconds 300 -stressMute YES`) | 개발 Mac, 개발 패치(Mac 내장 소리) | 끔 | 과부하 0, DSP 최대 9%, 메모리 최대 334 MB |
| 2시간 | 개발 Mac, Vital·LABS 패치 | 켬 | 대기 (사용자) |
| 2시간 | 준서 Mac | 켬 | 대기 (P5a) |

실행: `open -W -n JunStudio.app --args -stressSeconds 7200 -stressQuit YES` 또는 개발 메뉴 `Run Stress Test (2h)`. 로그: `~/Library/Application Support/JunStudio/Logs/stress-*.csv`.
