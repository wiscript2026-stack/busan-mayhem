# Busan Mayhem · 광안리 시민 모델링 진행 기록

**2027-01-01 · Unreal Engine 5.9 · 알렉스 뒤 목 및 세 시민의 손·머리 관통 수정, Windows 미리보기 반영 완료. 군중 성능 검증 남음**

2027-01-01 · `.qa/codex-review/20270101-shield-fix/`의 package.log에서 `unreal/Saved/Shield0101/Windows` 빌드 성공. 세 인물 9동작·LOD 3개 로드, 각 54장 캡처. [정면](.qa/codex-review/20270101-shield-fix/UE-gaeun-minjun-alex-ShieldRun-0001.png)·[후면](.qa/codex-review/20270101-shield-fix/UE-gaeun-minjun-alex-ShieldRun-0004.png)·[숙임](.qa/codex-review/20270101-shield-fix/UE-gaeun-minjun-alex-TakeCover-0002.png) 1:1 검수에서 손끝이 모자·머리 안으로 사라지는 현상 없음. presentation.log에서 RTX 3050 1920×1080, 가은·민준의 소품 숨김·동시 대피·질주·숙임·일상 복귀 확인(종료 0). install.log에서 `unreal/Saved/WindowsBuild`의 컨테이너 3개와 매니페스트 2개 교체, 검수 빌드 일치 및 저장 2개 보존. 알렉스의 거리 이벤트, LOD별 전체 프레임은 미검증.

2027-01-01 · [motion_clips.py](unreal/Tools/CitizenSample/motion_clips.py)에서 손목을 바깥으로 돌리고 왼팔의 180도 경계 회전 반전을 제거했다. [activities.py](unreal/Tools/CitizenSample/activities.py)에서 왼손 간격을 가은·민준·알렉스 순 +2.5·4·2.5mm 조정하고 급회전 검사를 추가했다. [check_shield.py](unreal/Tools/CitizenSample/check_shield.py) 및 실행 안내 추가. 같은 검수 폴더의 baseline.log에서 수정 전 손별 합계 51건(중복 키 제외 45개). regression.log 및 Blender final.log에서 두 동작 키 간격 4등분 2,016자세 교차 0건(원본 및 8비트 근사). dense.log에서 진입·해제 16등분 870자세 교차 0건. cloth.log에서 가은 모발·옷 336자세, 코트·하의 672자세 교차 0건. 세 명의 Activities.json과 UE의 두 동작 6개 갱신(import.log 종료 0). 메시·다른 동작 보존.

2027-01-01 · 손 경로 변경 전 `D:\BusanMayhem-Backups\20270101-1252-before-shield-fix\`에 현재 모델·도구·UE 자산·Windows 패키지 등 6,224개 파일 백업 및 SHA-256 검증 완료(`VERIFIED.txt`). 격리 시험 경로는 `.qa/codex-review/20270101-shield-fix/`. 키 사이 관통과 빌드 반영은 미검증.

2027-01-01 · 알렉스 단독 UE 임포트와 Windows 패키징 종료 0. 콘텐츠에서 `unreal/Content/Citizens/SK_Runner/SkeletalMeshes/SK_Runner.uasset`만 변경. `unreal/Saved/Neck0101/Windows`에서 두 사람 각각 54장 캡처, 9동작·LOD 3개 로드. [후면](.qa/codex-review/20270101-alex-neck/UE-alex-before-after-Walk-0000.png)·[측면](.qa/codex-review/20270101-alex-neck/UE-alex-before-after-Talk-0004.png)·[대피](.qa/codex-review/20270101-alex-neck/UE-alex-before-after-ShieldRun-0004.png)의 1:1 비교에서 옷깃 밖 돌출 해소. 민준의 격리 재생성 결과 원본과 동일. `unreal/Saved/WindowsBuild`의 컨테이너 3개와 매니페스트 2개만 교체, 검수 빌드와 일치 및 저장 파일 2개 보존 확인(install.log). 거리별 개별 LOD 확대와 군중 성능은 미검증.

2027-01-01 · [roster.py](unreal/Tools/CitizenSample/roster.py)에서 알렉스의 스캔 뒤 목과 가중치를 정리하고 전용 옷깃 높이를 앞·옆 약 3.2cm, 뒤 중앙 약 2.2cm 낮췄다. `unreal/Intermediate/CitizenSample/SK_Runner.glb` 갱신. `.qa/codex-review/20270101-alex-neck/`의 neck-2.log, collision-2.log, substeps.log에서 뒤 중앙 네 자세 돌출 0건, 9종 1,012키 및 8비트 근사·4등분 4,048자세의 목과 옷깃 겉면 교차 0건.

2027-01-01 · 알렉스 수정 전 `D:\BusanMayhem-Backups\20270101-1230-before-alex-neck\`에 원본, 미추적 제작 코드, UE 자산과 기존 Windows 패키지 등 6,257개 파일 백업. ZIP 전 항목을 다시 읽고 원본과 SHA-256 일치 확인(`sha256.json`, `VERIFIED.txt`). `.qa/codex-review/20270101-alex-neck/` 격리 생성에서 Python 3.10 + MotionTools가 기존 Runner GLB·PNG·동작 JSON을 바이트 단위로 재현했다. 3.12는 GLB와 PNG가 달랐다. 다음으로 알렉스 목 아래만 수정·검증한다.

2027-01-01 · 9절 3번 [시민 3인 정밀 진단 보고서](.qa/codex-review/20270101-citizen-audit/index.html) 작성. Blender 5.3.1에서 세 GLB 로드, 15항목 판정과 5방향 단색 비교, 기존 UE 캡처 검토. 같은 폴더의 `verify.log`에서 알렉스 뒤 중앙 네 자세의 돌출 표본 최댓값 1.47~1.80cm, 민준은 돌출 없음. 손·머리 교차 후보는 가은·민준·알렉스 순으로 ShieldRun 4·17·2키/72, TakeCover 0·22·0키/96. 원본 및 8비트 근사 가중치에서 키 일치. `motion.log`에서 세 명의 기본·추가 동작 검사 통과, 가은 코트 1,888·모발 2,024자세의 지정 부위 교차 0. 스크립트 종료 0. 자산 변경·재임포트·게임 재실행 없음. 현재 GLB와 패키지 동일성, 키 사이 손 관통, 동일 구도 주야간·거리 전환은 미검증.

2027-01-01 · 작업 기준 9절 2번 [캐릭터 품질 기준서](docs/character-quality-standard.md) 작성 완료. README와 모델링 작업 기준을 함께 [PR #20](https://github.com/wiscript2026-stack/busan-mayhem/pull/20)으로 병합했다. 로컬·원격 main은 `3381758`이다. 링크 6개·표 7개·화면 6종·부위별 15항목·동작 키 9개와 diff를 확인했다. 참조 이미지는 원격에 올리지 않았다. 사용자 직접 다운로드 예정인 Blender의 설치와 모델별 통과 여부는 확인하지 않았다. 자산 변경과 게임 실행은 없었다.

2027-01-01 · [3D 모델링 작업 기준](docs/character-modeling-standard.md)을 [PR #19](https://github.com/wiscript2026-stack/busan-mayhem/pull/19)로 병합했다. 로컬·원격 main은 `908efeb`이다. 문서 3개만 변경했고 9항목·15단계·시민 작업 7단계와 새 링크 3개, 표, diff를 확인했다.

2027-01-01 · 9절 1번 [제작 환경 조사](.qa/codex-review/20270101-tool-audit/modeling-environment.md) 완료. UE 5.9.0 확인. 기본 Python 3.10은 `unreal/Intermediate/CitizenSample/MotionTools`를 PYTHONPATH로 지정해야 한다. `D:\apps\Python312\python.exe`는 바로 검사 가능하다. 두 환경의 check_motions.py 종료 코드 0(59관절·기본 6종·세 시험 체형). 원본 ZIP 세 개 무결성 확인. 시민 생성 스크립트 16개와 Citizens 파일 38개가 미추적이고 Intermediate에는 원본과 라이브러리가 있다. 백업·재생성·재임포트·추가 동작과 외형 검증은 하지 않았다.

2027-01-01 · [공식 3D 기술 구현 계획](docs/busan-3d-production.md)과 README를 [PR #18](https://github.com/wiscript2026-stack/busan-mayhem/pull/18)로 병합했다. 로컬과 원격 main 모두 `4f6f589`이며, 병합 범위 2개 문서와 계획 내 저장소 링크 9개, 표 구성, `git diff --check`를 확인했다. 사용자 참고 이미지와 미커밋 모델은 병합에서 제외했다.

2027-01-01 · `unreal/CitizenSample/Preview/`의 Citizens·GaeunCollar·Alex 미리보기와 앞 두 장의 1:1 부분 사본을 확인했다. 가은 귀 뒤의 머리 다발이 한 장처럼 이어지고 소매의 가로 주름이 반복되는 모습은 다음 검수 후보이다. 사본은 `.qa/codex-review/20270101-citizen-quality/`에 있다. 사진은 근접 표현의 목표로만 참고한다. 이번에는 모델 수정·새 렌더·동작 검증을 하지 않았다. 다음 작업은 아래 1번부터 진행하고 가은을 근접 품질 기준 인물로 시험한다.

2027-01-01 · [부산 오픈월드 3D 제작 순서](docs/busan-3d-production.md)를 추가했다. Epic 공식 문서와 공개 개발 사례를 UE 프로젝트 안내, 의뢰·보행·동작 코드와 대조하고 문서 내 로컬 링크 11개를 확인했다. 가은의 필름 의뢰를 기준으로 제안한 제작·검수 순서이며 이번 조사에서 모델 수정, 게임 실행, 성능 재측정은 하지 않았다. 다음 모델링 작업은 아래 1번 알렉스의 뒤 목과 옷깃 검수다.

2027-01-01 · [AGENTS.md](AGENTS.md)에 짧은 재개 요청 시 첫 미완료 항목부터 진행하는 규칙을 추가했다. 현재 대화에서 프로젝트 지침 전달을 확인했다. 이번에는 문서만 수정했으며 모델링 및 성능 검증 상태는 그대로다.

계획 병합 후 `git status --short -uall` 기준 수정 파일 25개와 미추적 파일 97개가 있다. 시민 모델과 생성 스크립트 일부도 미추적 상태다. **커밋만 다시 받아서는 현재 작업을 복원할 수 없다.** 아래 내용은 작업 폴더와 기존 로그를 대조한 기록이다.

## 다음 작업

**[작업 기준 9절](docs/character-modeling-standard.md)의 4번에서 알렉스 목과 세 시민의 대피 자세를 수정했다.** [수정 전 보고서](.qa/codex-review/20270101-citizen-audit/index.html)를 기준으로 이후 가은 시범 개선, 비교·사용자 검수, 민준·알렉스 적용 순으로 진행한다. 위 백업에는 이번 대피 수정분이 없으므로 다음 재생성 전 현재 파일의 복구 수단을 확인한다.

1. **280명 동시 대피 실측** — 최신 Windows 빌드에서 실제 대피 중인 인원과 상세 모델 수를 별도로 기록한다. RTX 3050, 1920×1080에서 그래픽 프리셋, 내부 해상도, FPS 제한, 평균 FPS, 프레임 시간 p95·p99와 16.67ms 초과 비율을 함께 남긴다. 현재 이 조건에서 60 FPS 유지 여부는 미확인이다.

## 구현된 내용

| 영역 | 현재 상태 |
| --- | --- |
| 인물 | 사진작가 가은(`SK_Gaeun`), 주민 러너 민준(`SK_Minjun`), 방문객 알렉스(`SK_Runner`)의 메시와 동작 자산이 `unreal/Content/Citizens/`에 있다. 민준과 알렉스는 골격과 기본 동작을 공유한다. |
| 외형 | 가은의 코트·니트·옷깃·모발과 촬영 장비, 민준의 얼굴·머리와 재킷, 알렉스의 청록색 재킷이 구성돼 있다. 고정밀 사진작가 샘플은 `unreal/Content/CitizenSample/`에 별도로 있다. |
| 기본 동작 | 걷기, 달리기, 도망, 대화, 사진 촬영, 동영상 촬영 6종. |
| 6단계 첫 작업 | 물 마시기(`Drink`), 머리를 감싸며 대피하기(`ShieldRun`), 몸 숙이기(`TakeCover`)를 인물별로 추가했다. 위험 시 소품을 숨기고 대피한 뒤 일상으로 복귀하는 로직이 있다. |
| 본편 연결 | [BusanSidewalks.cpp](unreal/Source/BusanMayhem/BusanSidewalks.cpp)에서 약 36m 안으로 접근하면 상세 모델로 전환하고 41m 이상 멀어지면 일반 군중으로 돌린다. 현재 동선에서 상세 모델은 동시에 최대 두 명이다. |

## 확인한 기존 실행 기록

아래 로그는 이 PC의 로컬 파일이다. `unreal/Saved/`와 `.qa/`는 Git 추적 대상에서 제외된다.

| 검사 | 근거와 확인 범위 |
| --- | --- |
| Windows 패키징 | `unreal/Saved/CitizenActivities/packagefit.log`에 `BUILD SUCCESSFUL` 기록이 있다. |
| 게임 진행·물리·플레이 | 같은 폴더의 `BusanCheck.log`, `BusanPhysicsCheck.log`, `BusanPlayCheck.log`에 각각 완료 표시가 있다. |
| 대피 시나리오 | `installed-ui.log`에서 세 인물 모두 동작 9개와 LOD 3개를 로드했다. RTX 3050, 1920×1080에서 가은·민준 두 명의 소품 숨김, 동시 대피, 후속 동작과 일상 복귀 검사가 완료됐다. [검사 코드](unreal/Source/BusanMayhem/BusanBenchmark.cpp)는 옷깃이나 팔의 외형을 판정하지 않는다. |

### 이전 빌드의 군중 성능

`.qa/crowd-3050/Results/crowd-280-scale-100-cap-0-*.log`에 남은 별도 QA 빌드의 측정값이다. RTX 3050, DX12, 1920×1080, 내부 해상도 100%, 품질 2, FPS 제한 해제 조건이다.

| 경로 | 렌더링 제출 인원 | 상세 모델 최대 | 평균 FPS | p99 프레임 시간 |
| --- | ---: | ---: | ---: | ---: |
| 해변 보행 | 280 | 2 | 105.22 | 10.99ms |
| 상공 비행 | 280 | 0 | 104.57 | 11.32ms |
| 도심 거리 | 280 | 0 | 102.67 | 10.85ms |
| 도심 상공 | 280 | 0 | 98.22 | 11.51ms |

이 로그에서는 인물별 동작을 6개만 로드했다. `submitted=280..280`은 렌더링에 제출된 인원 수다. 실제로 280명이 동시에 대피했는지는 이 수치로 알 수 없다. 기존 QA 스크립트는 `.qa/crowd-3050/Run-CrowdBench.ps1`이며, 재측정 전에 대상 패키지와 대피 시나리오를 확인해야 한다.

## 다시 열 때

- [인물 미리보기](unreal/CitizenSample/ViewCitizens.cmd)와 [추가 동작 미리보기](unreal/CitizenSample/ViewActivities.cmd)에서 인물은 `M`, 추가 동작은 `7`·`8`·`9`로 전환한다. 패키지가 있으면 해당 자산이 우선된다.
- [UE 빌드 안내](unreal/README.md) · [시민 제작과 조작법](unreal/CitizenSample/README.md) · [자산 출처](unreal/CitizenSample/CITIZEN-NOTICES.txt)
- 다음 갱신 시 위 목록에서 완료한 항목을 구현·검증 기록으로 옮기고, 날짜와 근거 경로를 함께 갱신한다.
