# 부산 대파괴 · Godot 1.13 → Unreal Engine 5.9 이식 대조표

기준은 저장소 커밋 `5c3a2c3`의 Windows용 Godot 1.13.0이다. 실행 진입점부터 48개 GDScript(게임 46개, 메인 1개, UI 1개), 재질 소스 22개, 지도·아트 입력과 원작 검사를 확인했다. 웹판은 그보다 앞선 보관 버전이다. [Godot 프로젝트](../native/project.godot) · [시작 장면](../native/main.tscn) · [Windows 내보내기 설정](../native/export_presets.cfg) · [버전별 변경 이력](../README.md)

| 상태 | 기능 묶음 수 | 읽는 방법 |
| --- | ---: | --- |
| 실행 확인 | 17 | 적힌 대표 동작을 UE 게임에서 검사했다. 세부 예외는 별도 행에 적었다. |
| 자료 확인 | 3 | 변환한 데이터의 수·좌표·형상·소유 관계 등을 원본과 대조했다. |
| 부분 이식 | 27 | 일반 플레이 경로에 구현이 있고, 적힌 동작이나 원본과의 대조가 남았다. |
| 미이식 | 3 | 원본에 대응하는 독립된 게임 동작을 현재 UE 코드에서 찾지 못했다. |

아래 50개 행은 플레이어가 경험하는 기능을 단위로 묶었다. UE 담당 코드 링크는 이미 연결된 구현과 후속 작업을 연결할 위치를 가리킨다. 자산 개수, 코드 줄 수, 엔진별 프레임 차이는 이식률로 환산하지 않았다.

## 이번 빌드에서 바로 확인할 차이

| 장면 | 확인 방법과 합격 기준 |
| --- | --- |
| 비행 중 벽 접촉 | 일반 비행과 가속 비행으로 시험 벽에 정면 접촉하면 HP가 줄고 원인이 표시된다. 낮은 속도와 옆으로 스치는 접촉은 0 HP이며, 한 번의 접촉을 중복 계산하지 않는다. |
| 낙하와 수면 | 같은 높이에서 비행을 끄고 떨어졌을 때 수면 피해는 육지의 28%를 반올림한 값이다. 강한 낙하 후 수면에서는 수영 자세로 회복한다. |
| 주먹과 회복 | 주먹이 뻗을 때 접촉하고 회수한 뒤 다음 손이 나간다. 강한 충돌로 주먹·비행이 끊기면 몸이 튕긴다. 발판이 사라지면 다시 떨어지며, 착지와 기립 뒤 조작을 되찾는다. 1인칭 눈높이와 3인칭 관절은 같은 슈트 자세를 따른다. |

### 현재 Windows 빌드의 실측

Godot 원본과 UE에 독립된 연습 도로·가림막을 두고 60 Hz로 두 게임의 플레이어, 교통, 입력 처리 및 물리를 실행했다. 아래 수치는 각 게임에서 실제로 줄어든 HP다. 차량은 밀려난 방향과 넘어진 여부도 별도로 기록한다. [Godot 재생](./Tools/check_play_parity.gd) · [UE 재생](./Source/BusanMayhem/BusanPlayCheck.cpp) · [로그 대조](./Tools/compare_play.py)

| 같은 플레이 상황 | Godot | UE 5.9 |
| --- | ---: | ---: |
| 정지 상태에서 승용차 8 / 12 / 18 m/s와 접촉 | 0 / 6 / 16 | 0 / 6 / 16 |
| 정지 상태에서 버스 18 m/s와 접촉 | 21 | 21 |
| 선박 7 m/s와 플레이어 6 m/s가 마주 이동 | 9 | 9 |
| 승용차와 같은 방향·속도 / 서로 마주 이동해 상대속도 18 m/s / 옆으로 통과 | 0 / 16 / 0 | 0 / 16 / 0 |
| 가까운 열선 / 중간 거리 파괴탄 / 중간 거리 운석 / 충격파 | 3 / 21 / 42 / 5 | 3 / 21 / 42 / 5 |
| 운석 착탄 전에 범위 이탈 / 가림막 뒤로 이동 | 0 / 0 | 0 / 0 |

두 게임의 해변에서도 시민이 문을 예약해 내부로 들어가고 다시 나왔다. 완료한 의뢰인과 G로 대화한 뒤 1번 동네 이야기와 2번 의뢰 힌트를 읽었고, 놀란 동안의 대화 차단과 복구 후 건강 회복을 검사했다. 간판 716개와 출입구 3,334곳을 두 엔진에서 직접 세었다. 보행과 비행 상태에서 같은 지도 지점으로 이동한 뒤 도착 높이와 시선까지 비교했다. 전체 44개 값은 차량 24개, 기술 6개, 시민·상가 10개, 지도 이동 4개다.

| 항목 | 실행 결과 |
| --- | --- |
| 비행 충돌 | 같은 시험 벽에서 저속·스침은 0 HP, 일반 비행 정면은 6 HP, 가속 비행 정면은 63 HP 감소했다. 패키지 지도에서 별도로 고른 실제 외벽에 일반 비행으로 접촉해도 6 HP가 줄었고 충돌한 메시에서 건물 ID를 확인했다. |
| 추락 | 발밑을 기준으로 28 m에서 떨어져 육지에서 25 HP, 수면에서 7 HP가 줄었다. 강한 수면 착지 후 수영, 일어서는 도중 발판 소실 후 재낙하, 패배 후 재도전도 통과했다. |
| 지도 이동 | 300 m 높이의 연습 발판으로 이동하자 두 게임 모두 발밑이 300.14 m(보행), 331.14 m(비행)에 놓였다. 시선의 상하 각도도 각각 −0.035, −0.240 라디안으로 일치했다. |
| 관절과 공격 | Godot와 UE에서 낙상 144조건을 각각 통과했다. UE에서 좌우 주먹 교대·가슴 높이 접촉·강한 충격 후 동작 취소·조작 복귀를 확인했다. 게임을 1920×1080으로 실행해 타이틀부터 양손·퀘스트·기술 화면 13장과 해변 낙상·기립 2장을 기록했다. |
| 가은과의 대화 화면 | 1920×1080에서 대화창 위쪽이 두 게임 모두 y=731 px다. 같은 하늘 영역의 평균 화면 밝기는 Godot 187.9, UE 169.5(0~255)이고 흰색 포화 표본은 양쪽 모두 0%다. 왼쪽에서 오른쪽으로 밝아지는 정도는 각각 +62.4와 +58.9다. |
| 검증 기록 | 로컬의 `Saved/Logs/GodotRenderedParity.log`와 `StreetVerifiedPlay.log`에 44개 원시 측정값이 있다. 같은 폴더의 `StreetVerifiedPhysics.log`, `StreetVerifiedQuests.log`, `StreetVerifiedUI.log`로 낙상·의뢰·조작 결과를 확인할 수 있다. 두 게임의 같은 장면과 UE 메뉴·주먹·기립 캡처는 `Saved/StreetParity`에 있다. |

### RTX 3050에서 측정한 1080p 성능

Core i5-11400F, RAM 32 GB, RTX 3050 8 GB에서 패키지 게임을 Direct3D 12로 실행했다. 화면 출력은 1920×1080으로 고정하고 해변과 비행 경로를 각각 한 번 예열한 뒤 측정했다. P95와 P99는 각각 전체 프레임의 95%, 99%가 그 시간 안에 그려졌다는 뜻이다.

| 프리셋 | TSR 내부 해상도 | 해변 평균 FPS | 해변 P95 / P99 (ms) | 비행 평균 FPS | 비행 P95 / P99 (ms) |
| --- | ---: | ---: | ---: | ---: | ---: |
| 프레임 우선 | 67% | 192.4 | 8.69 / 9.88 | 194.1 | 8.59 / 9.91 |
| 높음 | 77% | 163.4 | 10.27 / 11.21 | 163.0 | 10.26 / 11.37 |
| 고화질 | 88% | 105.1 | 13.79 / 14.54 | 104.3 | 13.95 / 14.54 |
| 고화질 · 60 FPS 제한 | 88% | 60.0 | 16.94 / 17.14 | 59.9 | 16.89 / 17.07 |

앞의 세 행은 프레임 제한을 풀고 측정했다. 마지막 행은 일반 플레이의 60 FPS 제한을 적용한 결과다. 원시 기록은 `Saved/Logs`의 `StreetVerifiedPerf67.log`, `StreetVerifiedBench1.log`, `StreetVerifiedBench2.log`, `StreetVerifiedMax60.log`에 있다.

## 게임 시작, 조작, 화면과 저장

| 기능 | Godot 1.13 기준 | UE 5.9 상태와 담당 코드 | 동작 및 확인할 차이 |
| --- | --- | --- | --- |
| 시작과 메뉴 | [main](../native/main.gd) · [overlay](../native/ui/overlay.gd) | **실행 확인** · [Menus](./Source/BusanMayhem/BusanMenus.cpp) · [HUD](./Source/BusanMayhem/BusanHUD.cpp) · [Player](./Source/BusanMayhem/BusanPlayer.cpp) | 타이틀 원화·한글 워드마크, 시작, 일시 정지·계속, 도움말, 설정, 지도, 기술 수첩, 복구·초기화 확인, 패배·재도전. 마우스와 키보드 메뉴 이동을 화면 검사로 확인한다. |
| 입력 장치와 화면 전환 | [main](../native/main.gd) · [simulation](../native/game/simulation.gd) · [overlay](../native/ui/overlay.gd) | **부분 이식** · [Player](./Source/BusanMayhem/BusanPlayer.cpp) · [HUD](./Source/BusanMayhem/BusanHUD.cpp) · [DefaultInput.ini](./Config/DefaultInput.ini) | 방향키 회전, 대화 중 1·2·G·Enter와 Esc, 메뉴 이동과 화면 전환을 연결했다. 첫 실행 로딩 연출과 전체 메뉴의 포커스 순서는 추가 비교 대상이다. |
| 설정과 최고 기록 | [main](../native/main.gd) · [skills](../native/game/skills.gd) | **부분 이식** · [City](./Source/BusanMayhem/BusanCity.cpp) · [Player](./Source/BusanMayhem/BusanPlayer.cpp) · [Menus](./Source/BusanMayhem/BusanMenus.cpp) | 음량·감도·미니맵·화질·시점·시간대와 최고 기록을 읽는다. 첫 이관 때 기존 UE 창 설정이 있으면 이를 유지한다. 별도 저장 사본을 파일에 쓰고 다시 읽어 복원을 검사한다. 창 모드 전체 조합은 남아 있다. |
| 1.12 진행 기록 승계 | [skills](../native/game/skills.gd) · [main](../native/main.gd) | **실행 확인** · [City](./Source/BusanMayhem/BusanCity.cpp) · [Quests](./Source/BusanMayhem/BusanQuests.cpp) · [Profile](./Source/BusanMayhem/BusanProfile.cpp) | 1.12 활동·대화 기록, 1.13 의뢰 비트·개인 설정, 잘못된 값의 기본값, 기존 UE 저장 우선순위를 별도의 설정·SaveGame 사본으로 검사한다. |
| 도시 복구와 기술 초기화 | [simulation](../native/game/simulation.gd) · [skills](../native/game/skills.gd) · [main](../native/main.gd) | **부분 이식** · [City](./Source/BusanMayhem/BusanCity.cpp) · [Player](./Source/BusanMayhem/BusanPlayer.cpp) · [Quests](./Source/BusanMayhem/BusanQuests.cpp) | 도시 복구는 피해·파편·건물 잔해·문 예약·시민 건강과 대피 상태를 지운다. 의뢰만 초기화하는 선택지도 있다. 두 엔진에서 복구 뒤 의뢰인 상태를 확인했다. |
| 기본 HUD와 목표 안내 | [overlay](../native/ui/overlay.gd) · [objectives](../native/game/objectives.gd) | **실행 확인** · [PlayHUD](./Source/BusanMayhem/BusanPlayHUD.cpp) · [HUD](./Source/BusanMayhem/BusanHUD.cpp) | 점수·파괴율·체력, 현재 기술·잠금·대기시간, 시점·고도, 현재 의뢰와 거리·화면 밖 마름모, 도움말과 HUD 숨기기. 패키지의 메뉴·플레이 검사 화면을 기준으로 유지한다. |
| 현장 정보와 위험 안내 | [overlay](../native/ui/overlay.gd) · [simulation](../native/game/simulation.gd) · [player_damage](../native/game/player_damage.gd) | **부분 이식** · [PlayHUD](./Source/BusanMayhem/BusanPlayHUD.cpp) · [PlayerImpact](./Source/BusanMayhem/BusanPlayerImpact.cpp) | I를 켜면 지역·거리·층수·표면 흔적 또는 시민 이름·활동·HP가 나온다. 추락, 근거리 자기 기술, 운석 남은 시간 경고가 있다. 랜드마크별 세부 정보와 사건 패널은 남아 있다. |
| 지도·미니맵·빠른 이동 | [overlay](../native/ui/overlay.gd) · [simulation](../native/game/simulation.gd) · [coast](../native/game/coast.gd) | **부분 이식** · [PlayHUD](./Source/BusanMayhem/BusanPlayHUD.cpp) · [Player](./Source/BusanMayhem/BusanPlayer.cpp) · [Quests](./Source/BusanMayhem/BusanQuests.cpp) | 빠른 이동은 주먹·회복 동작과 속도를 초기화하고, 원작의 지도 가장자리 제한과 도착 방향을 쓴다. 비행 중에는 최소 고도 74 m와 지지면 위 31 m 여유를 적용한다. 이동 중인 사건 객체 표식은 남아 있다. |

## 플레이어 이동, 충돌, 슈트와 공격

| 기능 | Godot 1.13 기준 | UE 5.9 상태와 담당 코드 | 동작 및 확인할 차이 |
| --- | --- | --- | --- |
| 보행·가속·점프·수영 | [simulation](../native/game/simulation.gd) · [coast](../native/game/coast.gd) | **부분 이식** · [Player](./Source/BusanMayhem/BusanPlayer.cpp) · [PlayerImpact](./Source/BusanMayhem/BusanPlayerImpact.cpp) | 원작 이동 속도·점프·수영, 보행과 달리기 발걸음 간격 0.39초와 0.225초, 1·3인칭 보행 시점 흔들림을 연결했다. 경계와 낮은 턱의 궤적을 추가 대조한다. |
| 비행 조작과 접촉 | [simulation](../native/game/simulation.gd) · [player_damage](../native/game/player_damage.gd) | **실행 확인** · [Player](./Source/BusanMayhem/BusanPlayer.cpp) · [PlayerImpact](./Source/BusanMayhem/BusanPlayerImpact.cpp) · [PhysicsCheck](./Source/BusanMayhem/BusanPhysicsCheck.cpp) | 시선의 좌우 방향을 기준으로 전진하고 상승·하강을 별도로 입력한다. 일반/가속 50/162 m/s, 캡슐 연속 이동, 정면에서 감속, 스치면 벽을 따라 이동하는 사례를 확인한다. |
| 카메라·시야·가림 | [view_rig](../native/game/view_rig.gd) · [simulation](../native/game/simulation.gd) | **부분 이식** · [Player](./Source/BusanMayhem/BusanPlayer.cpp) · [PilotRig](./Source/BusanMayhem/BusanPilotRig.cpp) | 1인칭 눈높이·보행 흔들림, 어깨 시점의 26.5 cm 구형 충돌 검사, 장애물에 즉시 당겨지고 시야가 트이면 부드럽게 복귀하는 거리, 70°→81° 가속 시야각과 기립 중 시선 보정을 옮겼다. 모든 처마·경사·낮은 천장 경로에서의 대조는 남아 있다. |
| 슈트 모델·보행·비행 자세 | [flight_suit](../native/game/flight_suit.gd) · [pilot](../native/game/pilot.gd) | **부분 이식** · [PilotRig](./Source/BusanMayhem/BusanPilotRig.cpp) · [export_models.gd](./Tools/export_models.gd) | 가슴·헬멧·양팔·다리·부츠와 노즐을 원본 메시에서 가져왔다. 보행·점프·호버·가속·급강하·수영 자세를 구동한다. 발밑·무릎·손·몸통의 접촉 그림자 7개는 지지면의 기울기와 관절 높이를 따르며 공중에서 사라진다. 벽 가까이에서의 자세와 노즐 재질은 추가 대조한다. |
| 1인칭 장갑과 3인칭 주먹 | [gauntlets](../native/game/gauntlets.gd) · [pilot](../native/game/pilot.gd) · [simulation](../native/game/simulation.gd) | **실행 확인** · [PilotRig](./Source/BusanMayhem/BusanPilotRig.cpp) · [Player](./Source/BusanMayhem/BusanPlayer.cpp) · [PhysicsCheck](./Source/BusanMayhem/BusanPhysicsCheck.cpp) · [Benchmark](./Source/BusanMayhem/BusanBenchmark.cpp) | 양손 가드, 오른손부터 교대, 뻗기와 회수, 0.13초 접촉·0.45초 재사용. 입력을 누를 때, 유지할 때, 두 시점을 바꿀 때와 메뉴·강한 충돌로 동작이 취소될 때를 검사한다. |
| 주먹 근거리 접촉 | [simulation](../native/game/simulation.gd) · [pedestrian_damage](../native/game/pedestrian_damage.gd) | **부분 이식** · [Player](./Source/BusanMayhem/BusanPlayer.cpp) · [StreetLife](./Source/BusanMayhem/BusanStreetLife.cpp) | 가슴 높이에서 1.85 m까지 검사하며 앞의 지형에서 경로를 자른다. 접촉 시 소리·흔들림·적중 표시와 표면 효과가 난다. 시민의 가드·쓰러진 자세별 접촉, 원작의 대화 대상 근접 보정은 후속 비교 대상이다. |
| 공중 벽·착지·수면 피해 | [player_damage](../native/game/player_damage.gd) · [simulation](../native/game/simulation.gd) | **실행 확인** · [PlayerImpact](./Source/BusanMayhem/BusanPlayerImpact.cpp) · [City](./Source/BusanMayhem/BusanCity.cpp) · [PhysicsCheck](./Source/BusanMayhem/BusanPhysicsCheck.cpp) | 벽에 수직인 속도, 비행 중 바닥과 비행을 끈 뒤의 낙하를 구분한다. 수면 피해는 육지의 28%를 반올림하고 동일 접촉을 억제한다. 시험 벽·발판, 게임에 배치된 일반 건물 외벽과 실제 수면에서 검사한다. |
| 넘어짐·되튀기·회복 | [knockdown](../native/game/knockdown.gd) · [pilot_fall](../native/game/pilot_fall.gd) · [pilot](../native/game/pilot.gd) | **실행 확인** · [PlayerImpact](./Source/BusanMayhem/BusanPlayerImpact.cpp) · [FallPose](./Source/BusanMayhem/BusanFallPose.cpp) · [PilotRig](./Source/BusanMayhem/BusanPilotRig.cpp) · [PlayHUD](./Source/BusanMayhem/BusanPlayHUD.cpp) · [PhysicsCheck](./Source/BusanMayhem/BusanPhysicsCheck.cpp) | 단일 피해 14 HP부터 비행을 풀고 공중→바닥→일어서기 순으로 진행한다. 지지면이 사라지면 다시 떨어지고 물에서는 수영으로 복귀한다. 팔·다리 두 관절, 발바닥, 머리 높이, 방향과 경사, 입력 복귀를 검사한다. |
| 넘어진 몸의 피격 형상 | [knockdown](../native/game/knockdown.gd) · [pilot](../native/game/pilot.gd) | **부분 이식** · [PlayerImpact](./Source/BusanMayhem/BusanPlayerImpact.cpp) · [PilotRig](./Source/BusanMayhem/BusanPilotRig.cpp) | 자기 기술의 영향을 검사할 때 넘어진 슈트의 골반·머리에서 몸 중심을 구한다. 원작 몸통과 두 다리의 별도 피격 캡슐은 남아 있다. |
| 플레이어 HP·패배 | [dispatch](../native/game/dispatch.gd) · [player_damage](../native/game/player_damage.gd) · [main](../native/main.gd) | **부분 이식** · [PlayerImpact](./Source/BusanMayhem/BusanPlayerImpact.cpp) · [Player](./Source/BusanMayhem/BusanPlayer.cpp) · [Menus](./Source/BusanMayhem/BusanMenus.cpp) | 100 HP, 피해 원인, 패배 화면, 도시 복구 후 100 HP와 조작 복귀를 검사했다. 원작의 모든 피해원과 재피격 상황은 각각의 게임 시스템과 함께 확인해야 한다. |
| 자기 기술의 반동 | [player_damage](../native/game/player_damage.gd) · [simulation](../native/game/simulation.gd) | **실행 확인** · [Player](./Source/BusanMayhem/BusanPlayer.cpp) · [PlayerImpact](./Source/BusanMayhem/BusanPlayerImpact.cpp) · [PlayCheck](./Source/BusanMayhem/BusanPlayCheck.cpp) | 네 기술의 원작 거리 곡선과 엄폐 판정을 연결했다. 양손 열선은 한 번만 계산한다. 운석을 맞거나 착탄 전 범위 밖 또는 가림막 뒤로 이동하는 경우까지 두 엔진에서 비교했다. |
| 이동수단 접촉 | [player_damage](../native/game/player_damage.gd) · [city](../native/game/city.gd) | **실행 확인** · [StreetLife](./Source/BusanMayhem/BusanStreetLife.cpp) · [PlayerImpact](./Source/BusanMayhem/BusanPlayerImpact.cpp) · [TrafficContact](./Source/BusanMayhem/BusanTrafficContact.cpp) | 방향이 있는 차체와 플레이어가 매 프레임 각각 이동한 거리로 판정한다. 차량별 0.60초 재접촉 제한·분리·밀림·넘어짐을 연결했다. 승용차·버스·선박, 동속·역방향·옆 통과를 두 엔진에서 재생했다. |
| 능력 선택·애니메이션·효과 | [skills](../native/game/skills.gd) · [simulation](../native/game/simulation.gd) · [effects](../native/game/effects.gd) | **부분 이식** · [Player](./Source/BusanMayhem/BusanPlayer.cpp) · [PilotRig](./Source/BusanMayhem/BusanPilotRig.cpp) · [City](./Source/BusanMayhem/BusanCity.cpp) | 열선·탄체·운석 예고·충격파와 독립 대기시간, 운석의 가속 낙하 궤적과 지연 착탄, 의뢰 소품을 처음 맞힌 지점, 발동 후 자기 반동을 연결했다. 입자 수명과 장면별 믹스는 추가 대조 대상이다. |
| 가속 비행과 환경의 상호작용 | [simulation](../native/game/simulation.gd) · [effects](../native/game/effects.gd) | **부분 이식** · [Player](./Source/BusanMayhem/BusanPlayer.cpp) · [PlayerImpact](./Source/BusanMayhem/BusanPlayerImpact.cpp) · [City](./Source/BusanMayhem/BusanCity.cpp) | 벽에 막히고 잘못 착지하면 플레이어가 입는 피해는 연결됐다. 원작에 있던 가속 시 환경 반응, 이펙트·점수 연동은 별도 상태다. 비교 장면에는 허구의 소품을 사용한다. |

## 도시, 거리, 시각·음향

| 기능 | Godot 1.13 기준 | UE 5.9 상태와 담당 코드 | 동작 및 확인할 차이 |
| --- | --- | --- | --- |
| 지도 좌표·지형과 건물 원본 | [terrain](../native/game/terrain.gd) · [blocks](../native/game/blocks.gd) · [target](../native/game/target.gd) | **자료 확인** · [prepare_city.py](./Tools/prepare_city.py) · [Map](./Source/BusanMayhem/BusanMap.cpp) · [BakeCommandlet](./Source/BusanMayhem/BusanBakeCommandlet.cpp) | 5.6 × 4.3 km 지도, 건물 18,569채의 고유 ID·윤곽·층수·높이, 지표와 외곽 산지, 축 변환(m→cm)과 삼각형 순서를 원본 데이터와 자동 대조한다. |
| 건물 메시·충돌·층수 변화 | [blocks](../native/game/blocks.gd) · [target](../native/game/target.gd) · [building_damage](../native/game/building_damage.gd) | **부분 이식** · [City](./Source/BusanMayhem/BusanCity.cpp) · [Details](./Source/BusanMayhem/BusanDetails.cpp) · [BakeCommandlet](./Source/BusanMayhem/BusanBakeCommandlet.cpp) | 건물 소유 ID별 표시와 충돌, 손상된 타일 재생성, 남은 층과 점수, 원상 복구가 있다. 원작은 건물마다 표면·구조 손상을 관리한다. 가상 건물로 다중 상태와 복구 후 형상을 대조한다. |
| 외벽 표면과 손상 표시 | [building_damage](../native/game/building_damage.gd) · [wall_chips](../native/game/wall_chips.gd) · [blocks](../native/game/blocks.gd) | **부분 이식** · [City](./Source/BusanMayhem/BusanCity.cpp) · [materials.py](./Tools/materials.py) · [Debris](./Source/BusanMayhem/BusanDebris.cpp) | 접촉 자국·개수·튀는 물리 파편과 I 정보 표시를 연결했다. 원작의 재질별 표현과 손상 단계는 남아 있다. |
| 붕괴 뒤 남는 잔해 | [ruins](../native/game/ruins.gd) · [effects](../native/game/effects.gd) · [embers](../native/game/embers.gd) | **부분 이식** · [City](./Source/BusanMayhem/BusanCity.cpp) · [Debris](./Source/BusanMayhem/BusanDebris.cpp) | 표면의 임시 파편과 건물별로 남는 잔해를 추가했다. 도시 복구에서 둘 다 정리한다. 원작의 큰 잔해·불씨·연기 수명과의 대조가 남았다. |
| 교량·지지면 변화 | [bridge](../native/game/bridge.gd) · [target](../native/game/target.gd) · [simulation](../native/game/simulation.gd) | **부분 이식** · [prepare_city.py](./Tools/prepare_city.py) · [City](./Source/BusanMayhem/BusanCity.cpp) · [PlayerImpact](./Source/BusanMayhem/BusanPlayerImpact.cpp) | 상판·탑·케이블 등 고정 메시를 변환했다. 지지면이 사라진 플레이어의 재낙하는 시험 발판에서 확인했다. 원작의 개별 교량 구간 상태와 해당 구간의 시각·충돌·일반 교통 동기화는 남았다. |
| 외벽 설비와 거리별 표시량 | [fittings](../native/game/fittings.gd) · [blocks](../native/game/blocks.gd) · [batches](../native/game/batches.gd) | **자료 확인** · [Details](./Source/BusanMayhem/BusanDetails.cpp) · [prepare_city.py](./Tools/prepare_city.py) | 창틀·발코니·옥상 설비 등 720,615개 인스턴스와 소유 건물·공간 범위를 대조한다. UE는 거리에 따라 묶음을 다시 불러오며 층 변화 후 장식을 갱신한다. 시각 품질은 별도 비교한다. |
| 거리·해변 소품 | [batches](../native/game/batches.gd) · [city](../native/game/city.gd) · [promenade](../native/game/promenade.gd) · [canopy](../native/game/canopy.gd) | **자료 확인** · [export_models.gd](./Tools/export_models.gd) · [prepare_city.py](./Tools/prepare_city.py) · [StreetLife](./Source/BusanMayhem/BusanStreetLife.cpp) | 가로수·파라솔·산책로 등 정적 소품 80,170개의 원본 위치·방향·색과 인스턴스 묶음을 검사한다. 움직이는 조명과 잎 표현은 아래 항목에서 추적한다. |
| 상가·간판·출입구 | [storefronts](../native/game/storefronts.gd) · [sidewalks](../native/game/sidewalks.gd) | **실행 확인** · [StreetLife](./Source/BusanMayhem/BusanStreetLife.cpp) · [Details](./Source/BusanMayhem/BusanDetails.cpp) · [Shops](./Source/BusanMayhem/BusanShops.cpp) | 원작 간판 716개, 출입구 3,334곳, 문틀과 슬라이딩 문짝을 변환했다. 시민이 문을 예약해 안으로 들어가고 숨었다가 나오는 것을 두 게임의 해변 구역에서 검사했다. |
| 조명·시간대·해안 | [coast](../native/game/coast.gd) · [street_lights](../native/game/street_lights.gd) · [promenade](../native/game/promenade.gd) | **부분 이식** · [City](./Source/BusanMayhem/BusanCity.cpp) · [materials.py](./Tools/materials.py) · [Shops](./Source/BusanMayhem/BusanShops.cpp) | 원작의 낮·노을 HDR 파노라마와 밤 달·별을 적용했다. 경도를 표시하는 시험 하늘을 원본 엔진에서 렌더링해 노을 방위를 맞췄다. 일반 조명 398곳과 상가 조명 199곳에서 가까운 등을 선택하고, 화질별 한도는 0·12·30개다. 교량 조명과 시간대별 해안 반사는 추가 대조 대상이다. |
| 바다·반사·품질 프리셋 | [reflection](../native/game/reflection.gd) · [coast](../native/game/coast.gd) | **부분 이식** · [City](./Source/BusanMayhem/BusanCity.cpp) · [materials.py](./Tools/materials.py) | UE 수면 재질, 화면 공간 반사와 3단계 화질이 있다. Godot은 별도 저해상도 뷰에 스카이라인을 그린다. 밝기·수평선·화면 밖 반사, 저/중/고 전환 시 비용과 1080p 프레임 시간을 비교한다. |
| 효과음·공간음·지속음 | [sound](../native/game/sound.gd) | **부분 이식** · [City](./Source/BusanMayhem/BusanCity.cpp) · [materials.py](./Tools/materials.py) · [export_models.gd](./Tools/export_models.gd) | 원작 소리 22개의 PCM 길이를 대조했다. 보행과 달리기 발소리, 속도에 따른 바람 루프와 문 근처의 미닫이 소리를 연결했다. 다른 장면의 루프·믹스는 남아 있다. |

## 시민, 일상 교통, 게임 내 신고 상태

| 기능 | Godot 1.13 기준 | UE 5.9 상태와 담당 코드 | 동작 및 확인할 차이 |
| --- | --- | --- | --- |
| 보행로·시민 스트리밍 | [sidewalks](../native/game/sidewalks.gd) · [pedestrians](../native/game/pedestrians.gd) · [crowd_render](../native/game/crowd_render.gd) | **실행 확인** · [StreetLife](./Source/BusanMayhem/BusanStreetLife.cpp) · [prepare_city.py](./Tools/prepare_city.py) · [Sidewalks](./Source/BusanMayhem/BusanSidewalks.cpp) | 보행로 5,433개, 품질별 한도 104·184·280명, 혼잡도별 인원, 의뢰인 우선 배치, 보행 간격 및 비켜가기를 적용했다. 경로·순번별 건강 상태가 남는다. 두 게임에서 해변의 인구 한도와 출입을 검사했다. |
| 시민 외형과 동작 | [pedestrian_mesh](../native/game/pedestrian_mesh.gd) · [crowd_render](../native/game/crowd_render.gd) | **부분 이식** · [StreetLife](./Source/BusanMayhem/BusanStreetLife.cpp) · [export_models.gd](./Tools/export_models.gd) · [materials.py](./Tools/materials.py) | 가까운 시민은 의상 6종·염색 14색, 관절 보행·달리기·대화 몸짓을 사용한다. 55 m 밖은 원작 원거리 모델을 쓴다. 발밑 그림자는 평소 발 주위에 생기고 누우면 몸 길이만큼 늘어난다. UE의 발밑 그림자 표시 거리는 최대 110 m다. 손 소품과 관절 노멀은 추가 대조 대상이다. |
| 일상·공포·부상 상태 | [pedestrians](../native/game/pedestrians.gd) · [pedestrian_damage](../native/game/pedestrian_damage.gd) | **부분 이식** · [StreetLife](./Source/BusanMayhem/BusanStreetLife.cpp) | 보행·멈춤·출입·실내 숨기기·대피·부상과 의뢰인의 자리 복귀를 연결했다. 실내 시민은 대화 대상에서 빠진다. 연속 충격과 실시간 관절 반응은 추가 대조 대상이다. |
| 시민 관절 낙상 | [fall_rig](../native/game/fall_rig.gd) · [pedestrians](../native/game/pedestrians.gd) | **부분 이식** · [StreetLife](./Source/BusanMayhem/BusanStreetLife.cpp) · [자세 추출](./Tools/export_falls.gd) | Godot 12관절 솔버로 만든 평지 8방향·2강도, 각 72프레임의 낙상·기립을 UE 군중 재질에서 재생한다. 경사·벽 충돌과 연속 충격 때의 실시간 자세 재계산은 남아 있다. |
| 일반 시민 대화 | [conversation](../native/game/conversation.gd) · [pedestrians](../native/game/pedestrians.gd) | **실행 확인** · [Quests](./Source/BusanMayhem/BusanQuests.cpp) · [PlayHUD](./Source/BusanMayhem/BusanPlayHUD.cpp) · [StreetLife](./Source/BusanMayhem/BusanStreetLife.cpp) | 보이는 시민이나 의뢰인에게 3.3 m 안에서 G로 말을 건다. 지역 이야기·의뢰 힌트·완료 인사와 멀어짐·가림·놀람 때의 중단을 연결했다. 두 게임에서 이야기·힌트·놀란 의뢰인·복구를 확인했다. |
| 일반 교통과 선박 | [vehicles](../native/game/vehicles.gd) · [city](../native/game/city.gd) | **부분 이식** · [StreetLife](./Source/BusanMayhem/BusanStreetLife.cpp) · [prepare_city.py](./Tools/prepare_city.py) · [export_models.gd](./Tools/export_models.gd) | 원작의 승용차·버스·선박 모델과 186개 경로, 초기 위치와 도로명 데이터를 쓴다. 일반 교통의 정지·양보·차체 상태·구간 변화 대응은 추가 비교한다. |
| 목격·신고와 해제 | [incidents](../native/game/incidents.gd) · [dispatch](../native/game/dispatch.gd) · [pedestrians](../native/game/pedestrians.gd) | **부분 이식** · [StreetLife](./Source/BusanMayhem/BusanStreetLife.cpp) · [PlayHUD](./Source/BusanMayhem/BusanPlayHUD.cpp) | 목격 후 일정 시간이 지나면 신고 문구가 뜬다. 원작의 개별 신고자·중단/완료·사건 상태를 간단한 타이머로 표현하고 있다. 허구 사건의 생성·취소·해제 및 HUD 전이를 시험한다. |
| 게임 내 대응 단계와 공중 NPC | [dispatch](../native/game/dispatch.gd) · [response](../native/game/response.gd) · [responder](../native/game/responder.gd) | **미이식** · [StreetLife](./Source/BusanMayhem/BusanStreetLife.cpp) · [PlayHUD](./Source/BusanMayhem/BusanPlayHUD.cpp) | 원작에 대응 단계의 전환, 등장·복귀하는 공중 및 지상 NPC와 관련 UI·음향이 있다. UE의 신고 문구 뒤에는 이에 해당하는 객체 상태가 없다. 가상 장면에서 생성·철수·리셋 신호를 확인한다. |
| 특수 차량과 탑승 인물의 연출 | [response_vehicle](../native/game/response_vehicle.gd) · [convoy_mesh](../native/game/convoy_mesh.gd) · [responder](../native/game/responder.gd) | **미이식** · [StreetLife](./Source/BusanMayhem/BusanStreetLife.cpp) · [export_models.gd](./Tools/export_models.gd) | 원작의 별도 차량 외형·바퀴·상태 애니메이션, 탑승 인물의 하차와 잔해 표현. 일반 교통 모델과 분리된 상태로 등장·하차·퇴장하는지 확인한다. |
| 경로 데이터와 지도 표시 | [dispatch_roads](../native/game/dispatch_roads.gd) · [response_vehicle](../native/game/response_vehicle.gd) · [overlay](../native/ui/overlay.gd) | **미이식** · [Map](./Source/BusanMayhem/BusanMap.cpp) · [PlayHUD](./Source/BusanMayhem/BusanPlayHUD.cpp) | 원작에는 별도 길 그래프, 게임 객체의 경로 상태·도착 예정 시간·지도와 미니맵 표식이 있다. UE의 길 이름·일반 교통과 별개다. 합성 그래프에서 표시·도착·경로 없음·리셋을 검사한다. |

## 네 의뢰, 보상, 자유 플레이

| 기능 | Godot 1.13 기준 | UE 5.9 상태와 담당 코드 | 동작 및 확인할 차이 |
| --- | --- | --- | --- |
| 수락·진행·보고·해금 | [skills](../native/game/skills.gd) · [conversation](../native/game/conversation.gd) · [objectives](../native/game/objectives.gd) | **실행 확인** · [Quests](./Source/BusanMayhem/BusanQuests.cpp) · [Player](./Source/BusanMayhem/BusanPlayer.cpp) · [Benchmark](./Source/BusanMayhem/BusanBenchmark.cpp) | 의뢰 네 개의 순서(가은→태오→유리→도현), 목표 비트, 중복 방지, 보고해야 보상 지급, 의뢰를 미루거나 다시 대화하는 흐름이 있다. 새 진행으로 네 의뢰를 모두 끝내는 검사가 있다. |
| 파도에 잃어버린 필름 | [objectives](../native/game/objectives.gd) · [quest_prop](../native/game/quest_prop.gd) · [skills](../native/game/skills.gd) | **실행 확인** · [Quests](./Source/BusanMayhem/BusanQuests.cpp) · [Benchmark](./Source/BusanMayhem/BusanBenchmark.cpp) | 가은과 대화해 필름 통 두 개를 모아 보고하면 열선이 열린다. 각 통의 수집 상태와 완료 비트를 검사한다. 가림·수영 중 상호작용은 아래 예외 항목이다. |
| 꺼진 등표 | [objectives](../native/game/objectives.gd) · [quest_prop](../native/game/quest_prop.gd) · [skills](../native/game/skills.gd) | **실행 확인** · [Quests](./Source/BusanMayhem/BusanQuests.cpp) · [Benchmark](./Source/BusanMayhem/BusanBenchmark.cpp) | 태오의 등표 세 개를 열선으로 점등하고 보고해 충격파를 받는다. 기본 진행은 자동 검사에 포함한다. 잘못된 기술과 중복 점등은 별도 예외 사례다. |
| 수영만 비행 시험 | [objectives](../native/game/objectives.gd) · [quest_prop](../native/game/quest_prop.gd) · [skills](../native/game/skills.gd) | **실행 확인** · [Quests](./Source/BusanMayhem/BusanQuests.cpp) · [Player](./Source/BusanMayhem/BusanPlayer.cpp) · [Benchmark](./Source/BusanMayhem/BusanBenchmark.cpp) | 유리의 고리 네 개를 비행으로 순서대로 통과하고 보고해 파괴탄을 받는다. 현재 고리와 통과 선분을 검사하며 지도 순간 이동은 새 출발점으로 처리한다. |
| 별이 떨어진 밤 | [objectives](../native/game/objectives.gd) · [quest_prop](../native/game/quest_prop.gd) · [skills](../native/game/skills.gd) | **실행 확인** · [Quests](./Source/BusanMayhem/BusanQuests.cpp) · [Benchmark](./Source/BusanMayhem/BusanBenchmark.cpp) | 도현의 의뢰에서 밤에 껍질과 핵의 두 단계를 완료하고 운석을 받는다. 밤의 두 단계와 순서를 검사하고 모든 의뢰 후 자유 비행 시작 상태를 확인한다. |
| 의뢰인의 실제 상태·소품 | [objectives](../native/game/objectives.gd) · [quest_prop](../native/game/quest_prop.gd) · [conversation](../native/game/conversation.gd) · [pedestrians](../native/game/pedestrians.gd) | **부분 이식** · [Quests](./Source/BusanMayhem/BusanQuests.cpp) · [StreetLife](./Source/BusanMayhem/BusanStreetLife.cpp) · [PlayHUD](./Source/BusanMayhem/BusanPlayHUD.cpp) | 네 의뢰인에게 시민의 보행·부상 상태를 적용했다. 원작 필름 통·등표·고리·운석과 핵의 메시 9종을 표시한다. 필름 거리·시야·수영 조건, 목표 구 접촉·기술·순서·시간대를 적용했다. 모든 지면과 시점에서의 시각적 일치는 추가 비교 대상이다. |

## 검사와 배포

| 기능 | Godot 1.13 기준 | UE 5.9 상태와 담당 코드 | 동작 및 확인할 차이 |
| --- | --- | --- | --- |
| 게임 회귀·녹화·배포 | [verification](../native/game/verification.gd) · [main](../native/main.gd) | **부분 이식** · [Benchmark](./Source/BusanMayhem/BusanBenchmark.cpp) · [PhysicsCheck](./Source/BusanMayhem/BusanPhysicsCheck.cpp) · [build.ps1](./Tools/build.ps1) · [test_city.py](./Tools/test_city.py) · [두 게임 대조](./Tools/check_play.ps1) | 지도·모델·소리 검사와 기동·의뢰·물리·렌더링 검사를 실행한다. 두 엔진의 44개 플레이 결과에는 보행·비행 지도 이동 후 높이와 시점 각도도 포함한다. 아래 표에서 나머지 원작 검사와의 차이를 추적한다. |

## 재질과 원본 데이터

| 원본 재질군 | Godot 소스 | UE 대응 및 남은 차이 |
| --- | --- | --- |
| 외벽·외장 | [facade](../native/materials/facade.gdshader) · [impact](../native/materials/impact.gdshaderinc) · [fittings](../native/materials/fittings.gdshader) · [shop](../native/materials/shop.gdshader) | M_Facade와 인스턴스 장식에 색·층수·밤 창을 연결했다. 유리·콘크리트별 흔적, 상점 외장에 남는 상태를 대조한다. |
| 지면·나뭇잎·해변 | [terrain](../native/materials/terrain.gdshader) · [leaves](../native/materials/leaves.gdshader) · [parasol](../native/materials/parasol.gdshader) | M_Ground·M_Leaves·M_Props에 원본 지면 텍스처와 인스턴스 색을 적용했다. 잎과 천의 움직임, 근접 표면을 비교한다. |
| 물·하늘·야간 조명 | [ocean](../native/materials/ocean.gdshader) · [mirror](../native/materials/mirror.gdshader) · [mirror_steel](../native/materials/mirror_steel.gdshader) · [night](../native/materials/night.gdshader) · [lights](../native/materials/lights.gdshader) | 원작 낮·노을 HDR, 야간 달·별과 가까운 가로등을 적용했다. M_Sea의 화면 공간 반사와 원작 반사 카메라의 화면 밖 원경은 차이가 남는다. |
| 캐릭터·차량 | [suit](../native/materials/suit.gdshader) · [thrust](../native/materials/thrust.gdshader) · [pedestrian](../native/materials/pedestrian.gdshader) · [foot_shadow](../native/materials/foot_shadow.gdshader) · [vehicle](../native/materials/vehicle.gdshader) · [paint](../native/materials/paint.gdshader) | M_Suit·M_Crowd·M_Props와 원작 시민 관절·의상·염색을 사용한다. 플레이어의 발과 넘어진 몸에 접촉 그림자가 나타나고 공중에서 사라지는 동작을 확인했다. 배기 및 재질별 차량 반응은 추가 비교 대상이다. |
| 입자와 대응 객체 | [embers](../native/materials/embers.gdshader) · [smoke](../native/materials/smoke.gdshader) · [responder](../native/materials/responder.gdshader) · [convoy](../native/materials/convoy.gdshader) | 원작의 불씨·연기와 특수 NPC·차량 전용 표현. UE의 발광 도형이나 일반 시민 모델만으로 대체된 항목은 기능 표의 미이식 상태에 포함한다. |

| 입력 | 용도와 확인점 |
| --- | --- |
| 지도와 경로 | `blocks.bin`, `footprints.bin`, `fittings.bin`, `elevation.bin`, `surface.bin`, `hills.bin`은 지형·건물·장식 입력이다. `streets.json`·`walkways.json`은 일반 도로·보행로, `dispatch.json`은 별도 경로 그래프다. `landmarks.json`·`stats.json`·`atlas.png`의 명칭·통계·지도 이미지도 원본 기준이다. [지도 데이터](../native/map) · [데이터 출처](../map-input/README.md) |
| 시각 자산과 권리 표기 | 타이틀, 아이콘, 한글·라틴 폰트, 모래·아스팔트·콘크리트 색과 법선, 낮·노을 HDR 하늘을 구분한다. 폰트·GIS 표기와 지도를 함께 배포한다. UE 하늘 재질은 원본 HDR 파노라마를 읽는다. [원본 아트](../native/art) · [권리 표기 생성](../tools/credits.gd) · [UE 재질 변환](./Tools/materials.py) |
| 절차 모델·텍스트 | 원작 슈트/장갑·차량·보행자·소품은 원본 메시 추출본, 의뢰 이름·지점·대사는 Godot 상수, 메뉴 워드마크는 원본 글꼴의 렌더 결과를 사용한다. [모델 추출](./Tools/export_models.gd) · [도시 변환](./Tools/prepare_city.py) · [워드마크 추출](./Tools/export_wordmark.gd) |

## 원작 회귀 검사와 UE 대응

원본 게임의 실행 검사는 [verification.gd](../native/game/verification.gd)에 있다. Godot의 기준 검사가 통과해도 UE의 해당 기능은 따로 실행해야 한다.

| Godot 검사 | UE에서 지금 확인할 수 있는 범위 | 남은 확인 |
| --- | --- | --- |
| `check_graphics` | 데이터 검사, 세 프리셋, 1080p GPU 벤치마크, 메뉴 캡처. [화면 대조](./Tools/compare_frames.ps1)는 가은 대화창의 상단 좌표와 노을 하늘의 밝기·흰색 포화·방향을 원본과 비교 | 원작 각 품질에서의 조명·반사·장식 거리 |
| `check_skills` | 네 의뢰 수락·보고·보상, 1.12·1.13·잘못된 값 및 기존 UE 저장 사본 | 창 설정 우선순위의 사용자 환경 전체 조합 |
| `check_flight` | `-BusanPhysicsCheck`에서 캡슐 정면 접촉·미끄러짐·저속, 보통/가속 비행의 벽·바닥 접촉 | 좁은 모서리·경사에서 카메라 암과 다중 접촉 비교 |
| `check_impacts` | 육지·수면·구조물 충돌과 패배·복구, 네 자기 기술의 거리·지연·엄폐 | 모든 시점과 지형에서의 반복 조합 |
| `check_recovery` | UE의 144개 슈트 자세와 실제 충돌 후 조작 제한, 지지면 소실, 물·육지 기립을 확인 | 쓰러진 몸의 별도 피격 형상과 연속 외력 |
| `check_traffic_impacts` | 승용차·버스·배, 동속·역방향·옆 통과의 피해·밀림·넘어짐 24개 값 | 곡선 도로의 장시간 연속 접촉 |
| `check_buildings` | 변환된 소유 ID·삼각형, 층수·높이 데이터 검증 | 표면 손상, 축적·복구, 가상 건물의 동적 충돌 회귀 |
| `check_people` | 해변의 출입·군중 한도·의뢰인 대화·복구 | 경사·벽의 실시간 관절과 여러 번 밀린 뒤의 재등장 |
| `check_routes` | 일반 교통 경로 데이터 대조 | 별도 게임 경로 그래프의 합성 테스트와 지도 동기화 |
| `check_response` / `check_convoy` | 신고 문구와 타이머 | 게임 객체 단계·출현·이동·종료·복구와 관련 표시 |

독립 원작 검사는 [플레이어 낙상](../tools/test-player-falls.gd), [시민 낙상](../tools/test-pedestrian-falls.gd), [건물 상태](../tools/test-building-damage.gd), [표면 접촉](../tools/test-building-contact.gd)이다. 첫 번째의 8방향 × 3강도 × 3진입 자세 × 2지면 조건과 관절 길이·발 접지·머리 움직임의 허용 오차를 UE 검사에도 옮겼다. Godot 시민 평지 낙상의 별도 검사도 120조건을 통과했다. UE 시민은 추출한 평지 자세를 재생한다. 나머지 세 검사의 UE 동등성은 후속 작업이다.

## 이식 순서와 완료 기준

| 순서 | 이번 이식·검사 범위 | 아직 대조할 동작 |
| --- | --- | --- |
| 1. 이동과 피드백 | 차량 상대속도에 따른 피해·밀림·넘어짐, 네 기술의 자기 피해, 착탄 시점의 이탈·가림, 빠른 이동 후 높이·시선 | 곡선 구간의 연속 접촉, 좁은 모서리의 카메라, 충격 이후 다시 공격 가능한 첫 프레임 |
| 2. 시민과 의뢰 | 보행·출입·대화·놀람·도시 복구, 네 의뢰인의 상태와 소품, 수락부터 보고·보상까지. 시민의 평지 낙상에는 원작 12관절 자세를 사용 | 경사·벽에서의 시민 관절 반응, 여러 충격을 연달아 받은 뒤의 회복, 모든 시간대에서의 소품 외관 |
| 3. 도시 상태 | 임시 파편과 복구까지 남는 잔해, 문·간판·시민 상태의 복구. 발판이 사라진 플레이어의 재낙하 검사 | 큰 잔해·불씨의 수명과 연출, 일반 교통과 달라진 지지면의 동기화 |
| 4. 사건·지도 | 일반 차량 경로·도로 이름, 지도 목표 표식, 보행·비행 빠른 이동 | 사건 진행 표시, 특수 NPC와 별도 차량·경로 표시의 세 묶음 |
| 5. 표현과 배포 | 낮·노을·밤 하늘, 거리와 가게 조명, 발걸음·비행 바람·문 소리, 진행 기록 이관, Windows 패키지 | 화면 밖 해안 반사, 모든 시간대의 음향 믹스, 창 모드 조합 |

저장소 루트에서 다음 명령으로 재검사할 수 있다. 게임 검사는 별도 진행 상태를 사용한다. HUD 검사는 실제 그래픽 화면이 필요하다.

```powershell
python unreal/Tools/test_city.py
.\unreal\Tools\check_play.ps1 -Godot $env:GODOT -Render
$game = (Resolve-Path 'unreal/Saved/WindowsBuild/BusanMayhem.exe').Path
& $game -BusanPhysicsCheck -UseFixedTimeStep -FPS=60 -nullrhi -nosound -unattended | Out-Null
& $game -BusanCheck -nullrhi -nosound -unattended | Out-Null
& $game -BusanPresentationCheck -windowed -ResX=1920 -ResY=1080 -ForceRes -UseFixedTimeStep -FPS=60 -unattended | Out-Null
```

물리 검사의 성공 표시는 `BUSAN_PHYSICS done`, 의뢰 검사는 `BUSAN_CHECK done`, 화면 검사는 `BUSAN_UI done`이다. `check_play.ps1 -Render`는 두 게임에서 44개 값의 일치를 확인한 뒤 고정된 해변 대화 장면도 대조한다. [UE 검사 구현](./Source/BusanMayhem/BusanPhysicsCheck.cpp) · [게임·화면·성능 검사](./Source/BusanMayhem/BusanBenchmark.cpp) · [빌드 절차](./README.md)
