# 광안리 시민 · 인게임 NPC와 동작 샘플

저장소를 처음 복제했다면 [UE 5.9 빌드 안내](../README.md#빌드와-실행)에 따라 저장소 최상위 폴더에서 PowerShell로 `.\unreal\Tools\build.ps1`을 한 번 실행한다. 이 과정에서 미리보기에 필요한 C++ 모듈과 광안리 배경을 만든다. 사진작가 모델과 모발은 저장소에 포함돼 있다.

## 광안리의 청년 주민과 방문객

[ViewCitizens.cmd](./ViewCitizens.cmd)를 열면 한국인 주민인 **사진작가 가은**과 **러너 민준**이 나란히 움직인다. 부산을 배경으로 한 일반 시민의 외형, 복장, 대화와 동작을 검토할 때는 이 두 사람을 기준으로 삼는다. 기존 청록색 재킷 러너는 외국인 방문객 **알렉스**로 유지한다.

![광안리 해변의 가은과 민준](./Preview/Gwangalli.png)

[가은과 민준의 여섯 동작 영상](./Preview/Gwangalli.mp4) · [가은과 알렉스의 기존 영상](./Preview/Citizens.mp4) · [원본과 변경 내역](./CITIZEN-NOTICES.txt)

### 6단계 첫 작업 · 휴식과 대피

[새 동작 세 가지 보기](./Preview/Activities.mp4) · [물병 잡기](./Preview/WaterBreak.png) · [머리를 감싸며 대피하기](./Preview/ShieldRun.png)

[ViewActivities.cmd](./ViewActivities.cmd)를 실행하면 물 마시기부터 시작한다. 미리보기에서는 세 인물의 동작을 같은 조건에서 비교할 수 있다. 본편에서는 아래 상황에 따라 동작을 선택한다.

- 민준과 알렉스는 처음 쉴 때 물을 마신다. 달리기 구간 양 끝에서는 6초씩 멈춰 한쪽에서 영상을 찍고 다른 쪽에서 물을 마신다. 가은은 계속 해변에서 사진과 영상을 찍는다.
- 주변에 위험이 발생하면 휴대폰과 물병을 숨기고 양손으로 머리를 감싸며 달린다. 약 2.4초 뒤에도 달리고 있으면 뒤를 돌아보며 도망간다. 먼저 경로 끝에 도착한 가은은 두 발을 딛고 몸을 숙인다. 위험이 지나가면 가은은 촬영 지점으로 돌아가고 러너는 조깅을 재개한다.
- `-BusanPresentationCheck`는 광안리에서 가은의 촬영과 민준의 휴식을 확인한 뒤 피해 없는 위험 신호를 발생시킨다. 두 사람의 소품 숨김, 동시 대피, 각자의 후속 동작과 일상 복귀를 검사한다. 이 검사는 상세 시민 두 명을 대상으로 한다.

### 인물과 조작

| 캐릭터 | 인물 설정 | Windows 빌드 확인 화면 |
| --- | --- | --- |
| 가은 | 광안리 해변에서 촬영하는 사진작가 | [옷깃과 니트](./Preview/GaeunCollar.png) · [뒷머리와 코트](./Preview/GaeunHair.png) |
| 민준 | 부산에 살며 퇴근 후 광안리를 달리는 청년 | [얼굴](./Preview/Minjun.png) · [본편 대화](./Preview/MinjunDialogue.png) |
| 알렉스 | 광안대교 야경을 보러 온 외국인 방문객 | [얼굴](./Preview/Alex.png) · [본편 대화](./Preview/AlexDialogue.png) |

| 조작 | 기능 |
| --- | --- |
| 1 / 2 / 3 / 4 / 5 / 6 | 걷기 / 달리기 / 도망 / 대화 / 사진 / 동영상 |
| 7 / 8 / 9 | 물 마시기 / 머리를 감싸며 대피 / 제자리에서 몸 숙이기 |
| M | 가은과 민준 → 가은 → 민준 → 알렉스 순서로 전환 |
| V / ←·→ / 휠 | 전신·상반신 전환(한 명 선택 시 얼굴도 포함) / 회전 / 확대·축소 |
| Space / A / H / Esc | 일시정지·재생 / 자동 순환·한 동작 반복 / 안내 표시 / 종료 |

미리보기는 `Saved/WindowsBuild/BusanMayhem.exe`가 있으면 패키지의 자산을 사용한다. `ViewCitizens.cmd Minjun`으로 민준만, `ViewCitizens.cmd Visitor`로 알렉스만 바로 볼 수 있다. 편집기에서 변경한 자산을 바로 보려면 `ViewCitizens.cmd Editor`로 실행한다. 본편 저장과 의뢰 진행에는 영향을 주지 않는다.

**본편에서 찾기** — 새 게임 시작 지점인 광안리 해수욕장에서 가은에게 다가가 `G`를 누르면 촬영을 멈추고 첫 의뢰를 안내한다. 가슴에 ‘부산’이 적힌 아이보리·남색 재킷의 민준은 가은 근처를 왕복한다. 가은이 서 있는 곳에서 해변을 따라 남서쪽으로 약 108m 가면 알렉스가 뛰는 구간이다. 두 사람에게 각각 다가가 `G`로 말을 걸면 이름과 전용 대사가 자막으로 표시된다.

### 공통 모듈과 성능 범위

- [CitizenKit](../Tools/CitizenSample/roster.py)에서 체형, 얼굴·머리와 고정 장비, 겉옷, 바지, 소매, 신발, 손을 조합한다. 생성 시 인물별 스켈레탈 메시 하나로 묶고 UE에서 디테일 단계(LOD) 세 개를 만든다. 작은 장식은 의상과 함께 그린다. 재질 구역은 가은 6개, 민준과 알렉스 각각 3개다.
- 가은의 [목과 코트](../Tools/CitizenSample/street_tailoring.py)는 피부, 니트, 접힌 옷깃, 카메라 끈 순으로 겹친다. [모발](../Tools/CitizenSample/street_hair.py)은 뿌리에서 끝으로 갈수록 머리에서 목과 등으로 관절의 영향을 옮긴다. 별도 물리 연산 없이 여섯 동작에서 어깨 뒤로 떨어지도록 만든 형태다. 민준의 재킷 목둘레는 `GWANGALLI_KIT`의 `collar_inset`으로 조절한다.
- 세 인물의 본 이름과 계층은 59개로 같다. `SK_Minjun`과 `SK_Runner`는 `SK_Runner_Skeleton`과 기본 동작 6개를 공유한다. 추가 동작 3개는 같은 코드에서 생성하되 입술 위치와 모자·머리카락의 폭에 맞춰 인물별로 저장한다. [공통 재생 코드](../Source/BusanMayhem/BusanCitizen.cpp)가 다리 길이와 이동 속도를 기준으로 재생 속도를 보정한다.
- 휴대폰과 [스포츠 물병](../Tools/CitizenSample/bottle.py)은 기존 `phone` 관절에 붙이고 현재 동작에 맞는 소품만 표시한다. 물병은 삼각형 2,560개와 재질 한 개로 구성된다. 휴대폰의 실시간 화면 렌더링은 아래의 고정밀 사진작가 미리보기에서만 켠다.
- 민준은 가상의 부산 주민이다. [Mint의 CC0 3D 원형](https://mint.gg/free-3d-models/east-asian-man-head)을 [얼굴과 머리 제작 코드](../Tools/CitizenSample/local_portrait.py)에서 재구성하고, 머리카락과 눈꺼풀, 턱선, 목과 재킷의 연결부를 다듬었다. 원형은 생성형 3D 모델이다.
- [본편 보행자 처리](../Source/BusanMayhem/BusanSidewalks.cpp)에서 세 인물은 플레이어가 36m 이내로 다가올 때 상세 모델로 전환한다. 41m 이상 멀어지거나 쓰러지면 일반 군중 모델로 돌아간다. 두 러너의 동선을 분리해 동시에 활성화되는 상세 모델을 최대 두 명으로 유지한다.
- 새 체형은 `KITS`에 각 제작 함수를 등록하고 의상 경계와 손·발 접촉을 검사한다. [UE 가져오기](../Tools/CitizenSample/import_roster.py)에 프로필과 재질을 추가하고 [프로필 목록](../Source/BusanMayhem/BusanCitizen.h)에 같은 영문 키를 사용한다. 현재 상세 모델 하나는 보행자 한 명에 연결된다. 같은 모델을 동시에 여러 명에게 배정하려면 인스턴스 관리가 필요하다.

## 고정밀 사진작가 동작 미리보기

[ViewMotions.cmd](./ViewMotions.cmd)를 열면 광안리 해변에서 사진작가의 여섯 동작이 순서대로 재생된다. [1080p 영상](./Preview/Motions.mp4)으로도 확인할 수 있다. 샘플 전용 모드여서 본편의 시민과 게임 진행 상태는 그대로 유지된다.

![UE 5.9에서 렌더링한 여섯 가지 동작](./Preview/MotionStudy.jpg)

| 숫자 | 동작 | 관찰할 부분 | UE 애니메이션 |
| --- | --- | --- | --- |
| 1 | 걷기 | 뒤꿈치부터 발끝까지 체중이 옮겨가고 반대쪽 팔이 앞으로 나온다. | `A_Citizen_Walk` |
| 2 | 달리기 | 팔꿈치를 굽히고 두 발이 지면에서 떨어지는 구간이 생긴다. | `A_Citizen_Run` |
| 3 | 도망 | 상체를 더 숙이고 보폭을 넓혀 달리며 어깨 너머로 뒤를 돌아본다. | `A_Citizen_Flee` |
| 4 | 대화 | 양손을 번갈아 펼치고 고개를 끄덕이며 입을 움직인다. 음성은 없다. | `A_Citizen_Talk` |
| 5 | 사진 촬영 | 양손으로 휴대폰을 들어 두 번 셔터를 누르고 내린다. | `A_Citizen_Photo` |
| 6 | 동영상 촬영 | 녹화를 시작한 뒤 좌우로 풍경을 훑고 녹화를 끝낸다. | `A_Citizen_Video` |

숫자를 누르면 그 동작만 반복한다. `A`는 순서대로 재생과 한 동작 반복을 전환하고, `Space`는 일시정지와 재생을 전환한다. `V`로 전신과 상반신 구도를 바꾼다. **5 또는 6을 누른 뒤 V를 한 번 누르면** 어깨 너머로 휴대폰의 실시간 화면을 볼 수 있다. 사진을 찍으면 화면이 잠깐 하얗게 변하고 녹화 중에는 빨간 점이 켜진다. 휴대폰은 게임 속 장면만 표시하며 파일을 저장하지 않는다.

`←`·`→`로 회전하고 휠로 확대·축소한다. `T`와 `L`로 시간대와 빛을 바꾸고, `H`로 하단 안내를 숨기거나 표시한다. `M`으로 외형과 동작을 전환하며 `Esc`로 종료한다.

## 코트와 달리기 동작 비교

[어깨와 옷자락 수정 전후](./Preview/CoatMotion.jpg) · [달리기와 도망 비교 영상 · 정상 속도와 0.5배속](./Preview/RunComparison.mp4)

여섯 동작에서 같은 래글런 소매를 쓴다. [울 코트 착용 사진](https://www.massimodutti.com/gb/100-wool-raglan-sleeve-coat-l06446766?pelement=63403303)과 [Closet Core의 어깨 맞춤 자료](https://blog.closetcorepatterns.com/clare-sewalong-raglan-sleeve-fit-adjustments/)를 참고해 목에서 위팔까지 경사를 이어 주고 봉제선이 겨드랑이 쪽으로 휘도록 만들었다. 쇄골, 등, 위팔에 소매의 가중치를 나눠 팔을 들어도 어깨선이 유지된다.

[Novacheck의 달리기 보행 분석 그림 6](https://www.niccostiff.co.uk/wp-content/uploads/2020/02/Biomechanics-of-running-gait.pdf#page=7)과 [걷기와 달리기의 팔꿈치 동작 연구](https://pubmed.ncbi.nlm.nih.gov/31289110/)를 참고해 발이 닿기 직전의 궤적, 무릎 굽힘, 팔 흔들기를 조정했다. 이 샘플에서 무릎이 가장 많이 굽혀지는 각도는 달리기 약 95도, 도망 약 109도다. 도망칠 때는 시선이 먼저 돌아가고 어깨가 뒤따른다.

코트 앞자락은 무릎을 따라 앞으로 밀리고 뒷자락은 종아리 기울기와 발목 높이에 따라 들린다. 무거운 옷감이 조금 늦게 내려오는 움직임을 네 개의 옷자락 본에 기록했다. `2` 또는 `3`을 선택한 뒤 `Space`로 멈추고 `←`·`→`로 뒷면과 옆면을 확인할 수 있다.

## 다른 시민에게 동작 적용하기

UE 콘텐츠 브라우저의 `/Game/CitizenSample/Motion`에 공용 `AnimSequence` 여섯 개가 있다. [기준 골격](../Tools/CitizenSample/motion_rig.py)과 [동작 생성 코드](../Tools/CitizenSample/motion_clips.py)는 사진작가의 [메시 및 스킨 가중치](../Tools/CitizenSample/motion_mesh.py)와 분리했다.

1. **같은 골격**을 쓰는 모델은 `SK_Photographer_Skeleton`에 맞춰 스키닝하고 원하는 클립을 재생한다. 기준 자세는 +X 전방, +Y 오른쪽, +Z 위쪽이고 단위는 cm다. 손가락 30개 관절을 포함한 총 59개 본을 사용한다. 코트나 목걸이 카메라가 없는 모델은 해당 본에 가중치를 주지 않아도 된다.
2. **체형이나 골격이 다른 모델**은 UE의 IK 리타기터로 팔·다리·손가락 체인을 맞추고 발바닥과 손의 접촉을 다시 확인한다. 같은 계층으로 새 골격을 설계할 때는 `skeleton(leg=1.14, arm=1.12, torso=1.06, hips=1.12, shoulders=1.18)`처럼 비율을 정하고 `dict(clips(rig))`로 해당 골격의 키를 생성할 수 있다. 이때 손과 휴대폰 크기는 유지한다. 새 모델의 메시와 가중치는 별도로 준비한다.
3. **이동**은 제자리 클립과 캐릭터 이동을 함께 사용한다. 기준 속도는 걷기 120, 달리기 288, 도망 400 cm/s다. 다리 길이를 바꿔 키를 재생성한 경우 이 값에 `leg` 비율을 곱한다. 도망 클립에는 네 걸음 주기마다 한 번씩 뒤를 보는 동작이 들어 있다.
4. **휴대폰**은 촬영할 때만 오른손의 `phone` 본에 상대 위치와 회전을 0으로 맞춰 붙인다. 양손은 같은 기기 중심을 기준으로 움직인다. 소품 부착과 화면, 촬영 타이밍은 [UE 샘플 코드](../Source/BusanMayhem/BusanCitizenMotion.cpp)에서 확인할 수 있다.

## 정지 자세에서 외형 보기

[ViewSample.cmd](./ViewSample.cmd)을 열면 사진작가가 리모컨을 쥔 기존 자세로 서 있다. 카메라를 움직여 얼굴, 손, 코트와 장비를 살펴볼 수 있다.

| 조작 | 동작 |
| --- | --- |
| 1 / 2 / 3 / 4 | 전신 / 얼굴 / 카메라 / 손 |
| 5 | 뒷머리 근접 보기 |
| 6 | 손·귀·어깨·옷깃을 함께 보는 검토 구도 |
| 7 / 8 | 제보 화면과 같은 정면 구도 / 셔터 리모컨을 쥔 손 근접 보기 |
| ← / → | 인물 주위를 회전 |
| 마우스 휠 | 확대·축소 |
| Tab | 같은 카메라 위치에서 원래 시민과 새 모델 전환 |
| T | 낮·노을·밤 전환 |
| L | 같은 구도에서 원래 햇빛 → 반대쪽 햇빛 → 직사광 끄기 순으로 전환 |
| Esc | 미리보기 종료 |

인물 원본은 Digital Reality Lab의 **HSRD-100, HSR0028-Body-016**이다. 이 샘플은 원본의 자세와 의상을 이용해 게임용 메시와 텍스처를 구성했다. 귀와 목은 주변 피부색으로 스캔 자국을 복원하고 귓바퀴의 굴곡을 조절했다. 머리카락은 모자에서 귀 뒤와 어깨로 이어지는 개별 모발 40,512가닥을 UE Groom으로 그린다. 이 중 2,112가닥은 귀 뒤에서 쇄골로 내려오는 짧은 속머리다. 코트에 붙어 있던 스캔 머리 끝을 원단으로 복원하고 긴 머리의 경로를 어깨 바깥면에 맞췄다. 속머리에는 헤어 카드도 사용하며 거리가 멀어지면 그리는 가닥 수를 줄인다. 카메라 몸체, 렌즈, 다이얼과 스티치 스트랩도 이 프로젝트에서 제작했다. [원본 스캔과 저작자](https://huggingface.co/datasets/digitalrealitylab/HSRD-100/tree/main/data/HSR0028/HSR0028-Body-016/scans) · [CC BY 4.0 라이선스](https://creativecommons.org/licenses/by/4.0/)

코트는 멜턴 울을 참고해 따뜻한 회갈색의 짧은 기모로 제작했다. 몸판, 접힌 소매, 옷깃에서 섬유 크기가 같고, 접힌 가장자리에는 얇은 그늘과 같은 계열 색의 바늘땀이 이어진다. [Hainsworth 멜턴 울 원단](https://www.hainsworth.co.uk/wp-content/uploads/2024/08/VIVIDHUES_SHADE_CARD.pdf#page=2) · [Jigsaw 울 코트의 옷깃 사진](https://www.jigsaw-online.com/products/double-faced-tailored-coat-mole)

오른손은 골지 안소매 안에서 손목으로 이어진다. 실제 리모컨 사용 사진을 참고해 엄지의 지문 쪽이 셔터 버튼에 닿고 네 손가락이 리모컨 옆면을 각각 다른 각도로 감싸게 했다. 손은 MakeHuman의 오른손 메시와 피부 텍스처를 사용한다. 손가락 관절 15개의 자세를 잡고 마디 주름과 손톱 표면의 광택을 따로 조정했다. [Canon 리모컨 사용 사진](https://www.canon.com.au/accessories-supplies/remote-control-br-e2) · [MakeHuman 기본 메시](https://github.com/makehumancommunity/makehuman/blob/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/makehuman/data/3dobjs/base.obj) · [CC0 피부 텍스처](https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html)

[이전 손과 수정한 손 비교](./Preview/FingerSeparation.jpg) · [정면 1080p](./Preview/Grip.png) · [측면 1080p](./Preview/GripSide.png)

낮과 노을에는 해변의 HDR 하늘과 모래에서 되비치는 빛을 주변광으로 사용한다. `7`을 누른 뒤 `L`로 빛을 바꾸면 볼, 콧날, 목 옆의 그림자를 같은 노출에서 비교할 수 있다. 직사광을 끈 상태에서도 주변광은 켜져 있다. 목 옆의 가는 머리카락과 그 아래 피부는 서로 다른 표면이다.

UE 메시는 `/Game/CitizenSample/SM_ShorePhotographer/StaticMeshes/SM_ShorePhotographer`, 모발 자산은 `/Game/CitizenSample/GA_PhotographerHair`에 있다. 저장소의 일반 Windows 게임과 별도인 전용 게임 모드에서 모델을 표시한다. 미리보기에는 전용 임시 진행 상태를 사용한다.

스캔 색상 텍스처는 8192×8192다. 표면 굴곡, 반사 특성, 피부 보정, 속머리 텍스처는 각각 2048×2048이다. 오른손에는 512×512 색상 지도와 1024×1024 마디·손톱 표면 지도를 쓴다. 울의 기모는 실제 길이 6.4cm에 해당하는 512×512 반복 텍스처를 사용한다. 인물·장비·속머리 메시의 삼각형 수는 UE에서 근거리 206,053개, 중거리 74,175개, 원거리 18,544개로 확인했다.

[전신·얼굴 비교](./Preview/ModelStudy.jpg) · [같은 구도의 얼굴 비교](./Preview/Comparison.jpg) · [카메라 근접 촬영](./Preview/Camera.png) · [360도 회전 영상](./Preview/Orbit.mp4)

[머리카락 수정 전후](./Preview/HairComparison.jpg) · [뒷머리 원본](./Preview/HairBack.png) · [옆머리 원본](./Preview/HairSide.png) · [노을에서 본 머릿결](./Preview/HairSunset.png)

[손·귀·어깨·소매·옷깃 수정 전후](./Preview/TailoringComparison.jpg) · [낮의 원본 화면](./Preview/CoatReview.png) · [노을의 같은 구도](./Preview/CoatEvening.png)

[얼굴·목 조명 실험과 재질 기본색](./Preview/LightingStudy.jpg) · [손가락·안소매 수정 전후](./Preview/GripStudy.jpg) · [정면 1080p](./Preview/FrontDay.png) · [직사광을 끈 정면 1080p](./Preview/FrontSky.png) · [손 근접 1080p](./Preview/Grip.png)

## 모델 재생성

위 원본 폴더의 `HSR0028-Body-016-Scan-LOD1.zip`과 `HSR0028-Body-016-Scan-LOD0.zip`을 `unreal/Intermediate/CitizenSample`에 각각 `ResidentScan.zip`과 `SurfaceReference.zip`으로 저장한다. 기본 도시가 준비된 프로젝트에서 다음 순서로 실행한다. 일반 미리보기는 포함된 UE 자산을 바로 사용한다.

1. NumPy, SciPy, Pillow가 있는 Python으로 `unreal/Tools/CitizenSample/prepare.py`를 실행한다. 함께 제공하는 `HandSource` 폴더에 오른손의 원형, 관절 가중치, 손 전용 색상 지도가 있다. [손 자세 생성](../Tools/CitizenSample/grasp.py)
2. `BusanMayhemEditor Win64 Development`를 빌드한다.
3. UE 5.9의 `UnrealEditor-Cmd.exe`에 이 프로젝트와 `-run=pythonscript -script=<import_unreal.py 절대 경로> -AllowCommandletRendering -unattended`를 넘긴 뒤 미리보기를 연다. [UE 가져오기](../Tools/CitizenSample/import_unreal.py)
4. 동작도 다시 만들 때는 같은 Python 환경에서 `unreal/Tools/CitizenSample`의 `motion_mesh.py`, `phone.py`, `motion_clips.py`, [check_motions.py](../Tools/CitizenSample/check_motions.py)를 차례로 실행한다. 검사는 기본 체형과 두 가지 비율의 시험용 골격에서 반복 경계, 발 고정, 뒤돌아보기, 대화와 촬영 동작을 확인한다.
5. [check_coat.py](../Tools/CitizenSample/check_coat.py)를 실행한다. 30fps 키 사이를 4등분해 걷기 128개, 달리기 80개, 도망 288개 자세를 검사한다. 생성 단계의 스킨 가중치를 적용한 바지·부츠 삼각형이 옷자락과 교차하면 해당 프레임과 위치가 출력된다. 새 시민에게 맞춘 코트는 그 메시와 골격으로 다시 검사한다.
6. 3번과 같은 방법으로 [import_motion.py](../Tools/CitizenSample/import_motion.py)를 실행한다. 이 과정에서 스켈레탈 메시와 휴대폰을 가져오고 30fps로 만든 관절 키를 UE 애니메이션으로 저장한다.

**인게임용 세 명 재생성** — 위에서 만든 사진작가 원본, 손 데이터, 휴대폰과 UE 재질을 사용한다. 민준의 얼굴 원형은 `Tools/CitizenSample/PortraitSource`에 포함돼 있다. 알렉스는 [Digital Reality Lab의 남성 스캔](https://huggingface.co/datasets/digitalrealitylab/HSRD-100/tree/main/data/HSR0042/HSR0042-Body-018/scans) 중 `HSR0042-Body-018-Scan-LOD1.zip`을 `unreal/Intermediate/CitizenSample/RunnerScan.zip`으로 저장한다. 저장소 루트에서 다음을 실행한다.

```powershell
python .\unreal\Tools\CitizenSample\roster.py
python .\unreal\Tools\CitizenSample\check_coat.py --compact
python .\unreal\Tools\CitizenSample\check_collar.py
$project = (Resolve-Path .\unreal\BusanMayhem.uproject).Path
$scriptPath = (Resolve-Path .\unreal\Tools\CitizenSample\import_roster.py).Path
& 'D:\Epic Games\UE_5.9\Engine\Binaries\Win64\UnrealEditor-Cmd.exe' $project -run=pythonscript "-script=$scriptPath" -AllowCommandletRendering -unattended -nop4 -nosplash
```

`roster.py`는 두 체형의 관절 동작을 검사하고 메시와 동작 데이터를 만든다. `check_coat.py --compact`는 가은의 다리와 코트 자락을 검사한다. [check_collar.py](../Tools/CitizenSample/check_collar.py)는 여섯 동작의 키와 키 사이 중간 자세에서 모발과 코트, 니트, 카메라 끈의 삼각형이 교차하는지 검사한다. 두 검사는 UE가 원거리용 메시를 간소화하기 전의 형상을 대상으로 한다.

UE 가져오기를 마치면 `/Game/Citizens`에 세 메시와 체형별 기본 동작 총 12개가 저장된다. 공용 골격과 재질이 이미 있다면 `roster.py Minjun`과 위 UE 명령의 `-MinjunOnly` 옵션으로 민준만 다시 생성할 수 있다. 골격과 동작을 그대로 두고 두 주민의 옷과 가은의 머리만 조정할 때는 `roster.py Gaeun Minjun`과 `-OutfitsOnly`를 사용한다.

**물병과 추가 동작 재생성** — 세 인물의 UE 메시가 준비되면 아래 명령으로 물병과 전용 재질, 인물별 물 마시기·대피·몸 숙이기 동작 총 9개를 저장한다. 기존 메시와 기본 동작은 유지된다. [동작 생성 코드](../Tools/CitizenSample/activities.py)는 손과 물병의 간격, 마시는 동안 입과 병의 접촉, 발 고정과 머리 보호 자세를 검사한다. 원본 스캔과 중간 데이터가 준비된 환경에서는 `--cloth`를 붙여 가은의 머리카락·의상도 검사할 수 있다.

```powershell
python .\unreal\Tools\CitizenSample\activities.py
# 세 시민의 대피 두 동작에서 손과 머리·모발·모자의 교차 검사 (키 간격을 4등분)
python .\unreal\Tools\CitizenSample\check_shield.py
$project = (Resolve-Path .\unreal\BusanMayhem.uproject).Path
$scriptPath = (Resolve-Path .\unreal\Tools\CitizenSample\import_activities.py).Path
& 'D:\Epic Games\UE_5.9\Engine\Binaries\Win64\UnrealEditor-Cmd.exe' $project -run=pythonscript "-script=$scriptPath" -AllowCommandletRendering -unattended -nop4 -nosplash
```

패키지에 반영하려면 `.\unreal\Tools\build.ps1 -Package`를 실행한다.

손 원형을 다시 추출하려면 위 MakeHuman 버전의 `base.obj`, `default.mhskel`, `default_weights.mhw`와 공식 에셋 팩의 `skins/young_asian_female/young_lightskinned_female_diffuse3.png`를 사용한다. 네 파일을 `unreal/Intermediate/CitizenSample/HandReference`에 두고 피부 이미지를 `Skin.png`로 저장한 뒤 `hand_source.py`를 실행한다. [MakeHuman 라이선스](https://github.com/makehumancommunity/makehuman/blob/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/LICENSE.md)
