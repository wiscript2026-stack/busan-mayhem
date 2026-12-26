# 광안리 사진작가 · 시민 외형 샘플

저장소를 처음 복제했다면 [UE 5.9 빌드 안내](../README.md#빌드와-실행)에 따라 저장소 최상위 폴더에서 PowerShell로 `.\unreal\Tools\build.ps1`을 한 번 실행한다. 이 과정에서 미리보기에 필요한 C++ 모듈과 광안리 배경을 만든다. 사진작가 모델과 모발은 저장소에 포함돼 있다.

[미리보기 실행](./ViewSample.cmd)을 열면 이 프로젝트의 UE 5.9 게임 렌더러에서 사진작가 한 명을 살펴볼 수 있다. 광안리 해변의 기존 지형, 하늘, 태양광을 사용한다. 인물은 한 자세로 서 있으며 카메라를 움직여 얼굴, 손, 코트와 장비의 실제 입체 형태를 확인할 수 있다.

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

손 원형을 다시 추출하려면 위 MakeHuman 버전의 `base.obj`, `default.mhskel`, `default_weights.mhw`와 공식 에셋 팩의 `skins/young_asian_female/young_lightskinned_female_diffuse3.png`를 사용한다. 네 파일을 `unreal/Intermediate/CitizenSample/HandReference`에 두고 피부 이미지를 `Skin.png`로 저장한 뒤 `hand_source.py`를 실행한다. [MakeHuman 라이선스](https://github.com/makehumancommunity/makehuman/blob/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/LICENSE.md)
