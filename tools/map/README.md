# 수영만 지도 제작 및 검증

게임의 범위는 동서 5,600m, 남북 4,300m입니다. WGS84 경도 129.134°, 위도 35.153°를 원점으로 방위정거도법을 적용했습니다. 동쪽이 +X, 남쪽이 +Z이며 Godot의 한 단위는 1m입니다. 이전 데스크톱 버전의 가상 격자 좌표는 사용하지 않습니다.

## 지도 레이어

- [국토교통부 GIS건물통합정보](https://www.data.go.kr/data/15083092/fileData.do)의 부산광역시 2026-12-09 전체 파일을 사용합니다. 원본 472,608개 레코드 중 수영만 일대의 지상 도형을 추출하고, 3㎡ 미만 및 중복을 제거한 뒤 중심점이 플레이 구역에 있는 건물 18,569개를 사용합니다. 외곽선은 0.14m 허용 오차로 단순화합니다. 중정과 건물 내부, 별도 부속 구조물은 생략될 수 있습니다. 주변 경관용 건물 4,321개는 파괴 대상에서 제외합니다.
- [OpenStreetMap © 기여자](https://www.openstreetmap.org/copyright)의 [Geofabrik 한국 자료](https://download.geofabrik.de/asia/south-korea/)에서 2026-12-18 기준 도로·보행로와 교량, 해안선, 공원 및 해변을 추출합니다. 사용한 길은 도보 경로 포함 345.75km입니다. 지하 구간과 일부 고가 연결로는 제외했습니다. 차로 수와 폭 태그가 빠진 곳은 도로 등급으로 너비를 추정합니다. 메인 교량은 상부 도로 중심선을 25m 간격으로 표본화했습니다. 주탑 간격은 약 500m이고, 상판 높이와 교각 구성은 게임용 근사치입니다.
- [Mapzen Terrain Tiles](https://registry.opendata.aws/terrain-tiles/)의 N35E129 표고를 하위 분위수와 가우스 필터로 보정하고 해안에서 완만하게 이어지도록 조절합니다. 도시의 지면 격자는 10m 간격으로 재표본화했습니다. 원본 해상도보다 조밀한 격자가 지형의 실제 정밀도를 높여 주지는 않습니다.
- 건물을 만들 때 건축물대장 원천 높이를 우선합니다. 누락된 경우 층수, OSM, [Che 외 연구진의 3D-GloBFP](https://doi.org/10.5281/zenodo.12674244), 연면적, 주변 건물 순으로 보완합니다. 3D-GloBFP와 OSM의 높이 전이는 도형의 교집합 면적을 합집합 면적으로 나눈 값이 0.36을 넘는 최적 후보에 한합니다.

| 높이 근거 | 게임 건물 수 |
|---|---:|
| GIS 등록 높이 | 6,415 |
| GIS 지상 층수 환산 | 6,660 |
| OSM 높이 | 2 |
| OSM 층수 환산 | 22 |
| 3D-GloBFP 위성 기반 추정 | 170 |
| 연면적과 외곽선 면적 | 39 |
| 주변 건물 중앙값과 면적 | 5,261 |
| 합계 | 18,569 |

원본에서 2.4~425m 범위 및 층당 1.95~9m 범위를 벗어난 값은 보정 대상으로 분류했습니다. 예를 들어 원천도형 17133은 지상 2층에 606m로 기록되어 있어 지상 층수 기준으로 계산했습니다. 층수 환산은 같은 용도와 층수에서 얻은 층당 높이 중앙값을 사용하며, 표본이 부족한 경우 비슷한 층수 그룹으로 범위를 넓힙니다.

검증 때는 원천도형 ID가 5의 배수인 레코드를 층당 높이 계산에서 제외하고, 게임 구역 안에서 높이와 층수가 모두 유효한 1,266건을 비교했습니다. 등록값 대비 절대 오차의 중앙값은 0.60m, 평균은 1.34m입니다. 이 수치는 층수 환산법의 내부 비교 결과입니다. 층수가 누락된 건물이나 전체 지도의 실제 오차를 나타내지는 않습니다.

## 원본 대조

[검증 스크립트](./audit.py)는 게임이 읽는 `footprints.bin`을 해제하고 원본 ZIP의 SHP와 DBF를 다시 읽습니다. 원천도형 ID는 구에 따라 중복되므로 좌표와 외곽선도 함께 대조합니다. 게임에서는 각 도형에 별도의 일련번호를 부여해 이름과 파괴 상태를 관리합니다.

2026-12-09 자료에서 18,569개 도형의 유지된 꼭짓점을 원본 좌표와 비교했습니다. 각 꼭짓점에서 가장 가까운 원본 꼭짓점까지 최대 거리는 0.0071m였습니다. 이는 좌표 변환과 반올림을 점검한 값으로, 생략된 꼭짓점과 원본 측량의 오차는 포함하지 않습니다. 등록 높이 6,415건의 최대 반올림 차이는 0.005m였고, 등록 지상층 수 13,070건이 일치했습니다.

## 다시 만들기

게임 실행과 Windows 재빌드에는 이미 만들어 둔 [native/map](../../native/map)만 있으면 됩니다. 원천 지도를 변경할 때는 아래 자료를 준비합니다.

1. [브이월드 자료 안내](../../map-input/README.md)대로 부산 전체 ZIP을 준비합니다.
2. [한국 OSM PBF](https://download.geofabrik.de/asia/south-korea/)를 `.qa/korea.osm.pbf`로 저장합니다. 검증한 버전은 `south-korea-261218.osm.pbf`입니다.
3. [Terrain Tiles N35E129](https://s3.amazonaws.com/elevation-tiles-prod/skadi/N35/N35E129.hgt.gz)를 `.qa/N35E129.hgt.gz`에 저장합니다.
4. [3D-GloBFP의 South_Korea.rar](https://zenodo.org/records/12674244)에서 `South_Korea.shp`, `.shx`, `.dbf`, `.prj`를 `.qa/model`에 풉니다.

프로젝트 루트에서 Python 3.12와 PowerShell로 다음 순서를 실행합니다. 이 프로젝트에서 사용한 Python 패키지 폴더가 있으면 설치 줄을 생략할 수 있습니다.

```powershell
python -m pip install --only-binary=:all: --target .native-tools/geo -r tools/map/requirements.txt
$env:PYTHONPATH = '.native-tools/geo'
$env:PYTHONUTF8 = '1'
python tools/map/extract.py
python tools/map/register.py 'map-input/AL_D010_26_20261209.zip'
python tools/map/estimates.py
python tools/map/terrain.py
python tools/map/dispatch.py
python tools/map/buildings.py
python tools/map/details.py
& './.native-tools/Godot_v4.7.2-stable_win64_console.exe' --headless --path native --import
& './.native-tools/Godot_v4.7.2-stable_win64_console.exe' --headless --path native --script (Join-Path $PWD 'tools/map/entrances.gd')
python tools/map/sidewalks.py
python tools/map/audit.py 'map-input/AL_D010_26_20261209.zip'
./tools/build-windows.ps1
```

`register.py`는 ZIP에서 SHX의 오프셋과 SHP의 경계 상자를 읽어 지역을 좁힌 다음, DBF를 묶음 단위로 읽습니다. 게임에는 필요한 도형과 최소 속성만 저장합니다. `native/map/stats.json`은 최종 분류 수이며 `.qa/index.json`은 위치와 출처를 대조할 수 있는 작업용 목록입니다. 자료 기준일을 바꿀 때는 광안대교 도로 ID 연결 순서와 [자동 확인용 표본 ID](../../native/game/verification.gd)를 다시 대조하세요.

### 출동 차량 도로망

[dispatch.py](./dispatch.py)는 전체 OSM 추출 범위의 도로를 연결하고, 지도 안의 도로는 `streets.json`의 순서와 꼭짓점 번호로 연결합니다. 도로를 갱신하면 `terrain.py` 다음에 꼭 다시 실행하세요. 지도 경계에서 도로를 자르기 전 자료를 사용하므로 맵 밖에서 출발한 차량도 경계까지의 이동 거리가 포함됩니다.

경찰은 [부산경찰청](https://www.bspolice.go.kr/view.do?no=61)과 [수영경찰서](https://www.bspolice.go.kr/suyeong/view.do?no=1820)의 주소 및 OSM 청사 위치를 참고해 연결 가능한 도로에 배치했습니다. 남구와 해운대구 지원대는 주둔 권역을 참고한 게임용 지점입니다. 부대 정문과 내부 도로는 생략했습니다.

통행 방향을 적용하고 도보 전용 길, 통행 제한 구간과 일부 고가 구간을 제외합니다. 원본 길이 지나는 좌표를 공유할 때만 서로 연결합니다. 각 그룹에서 여러 출발점을 한꺼번에 넣은 다익스트라 알고리즘으로 거리와 직전 지점을 구하고, 실제로 쓸 경로만 `native/map/dispatch.json`에 저장합니다. 게임은 현장 부근에 정차할 수 있는 도로를 찾고, 각 경로의 마지막 구간까지 포함해 비교합니다. 터널이나 음수 레이어로 표시된 구간은 경로와 소요 시간에 포함하고 지상 차량의 표시와 충돌을 끕니다. 광안대교는 양쪽 진입부를 게임의 교량에 연결하고 파괴 상태를 따로 확인합니다. 실시간 교통, 신호 주기, 모든 회전 제한과 관할 구역은 반영하지 않습니다.

내보내기 전에 SciPy로 여섯 거점별 최단 거리를 각각 다시 계산해 저장할 경로의 거리, 선택된 출발지와 모든 구간의 통행 방향을 대조합니다.

### 보행 경로와 출입구

도로, 건물, 가로수, 벤치, 파라솔이나 상점 위치가 바뀌면 [entrances.gd](./entrances.gd)와 [sidewalks.py](./sidewalks.py)를 순서대로 실행하세요. 첫 단계는 Godot에서 도시를 생성해 상점 문과 거리 시설물의 위치를 `.qa/street-layout.json`에 기록합니다. 두 번째 단계는 도로 양쪽에 보행 경로를 만들고 차도, 건물과 시설물이 점유한 구간을 제외합니다. 광안리 모래사장의 보행 경로는 해변 마스크에서 추출합니다.

상점은 게임에 있는 문과 연결하고 다른 건물은 외벽 방향과 높이 차, 접근 가능한 인도를 기준으로 출입구 위치를 추정합니다. 결과물 `native/map/walkways.json`의 각 행에는 통행량 등급, 경로의 X·Z 좌표 목록, 출입구 목록이 들어 있습니다. 출입구는 건물 일련번호, 보행 경로 시작점에서의 거리, 문 위치 X·Z, 외벽 법선 X·Z, 상점 여부 순서입니다. 플레이 시 필요한 파일은 이 결과물입니다.

### 외벽과 옥상 세부 묘사

건물 도형이나 높이를 다시 만들면 `buildings.py` 다음에 [details.py](./details.py)를 실행하세요. 이 단계만 재실행할 때는 NumPy와 `native/map/blocks.bin`만 필요합니다. 기존 벽면의 길이, 방향, 층수와 옥상 높이를 읽어 입체 부재를 배치하고 `native/map/fittings.bin`에 기록합니다. 부재의 디자인과 배치는 게임용 추정입니다.

가까운 외벽, 옥상, 먼 고층 건물 순으로 부재를 나눕니다. 각 묶음은 100m, 150m, 265m 격자를 사용합니다. [Godot 로더](../../native/game/fittings.gd)가 묶음마다 MultiMesh를 만들고 그래픽 품질에 따라 표시 거리를 조절합니다. 각 부재는 3×4 변환 행렬과 건물 일련번호, 재질 번호, 밝기, 색상 변형값을 갖습니다. 원래 건물과 같은 파괴 높이 텍스처를 사용하므로, 파괴 처리용 물리 객체 수는 늘어나지 않습니다.

데이터 가공과 배포 조건은 [지도 저작권 고지](../../native/art/GIS-NOTICES.txt)에 있습니다. OSM 기반 파생 지도 데이터는 [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/)으로 제공합니다.
