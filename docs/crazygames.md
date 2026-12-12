# CrazyGames 배포

MergeCamp는 `--dart-define=CRAZYGAMES=true`로 빌드하면 CrazyGames HTML5 SDK v3를 사용한다. 이 플래그가 없는 웹 빌드(GitHub Pages)와 모바일 빌드는 SDK를 쓰지 않는다.

## 빌드

```sh
tool/build_crazygames.sh
```

결과물:

- `build/crazygames/`: 업로드할 번들 폴더
- `build/merge-camp-crazygames.zip`: 포털 업로드용 zip

스크립트가 하는 일:

1. `flutter build web --release --no-web-resources-cdn --dart-define=CRAZYGAMES=true`
2. `index.html`의 base href를 `./`로 바꾸고, `flutter_bootstrap.js` 앞에 SDK script를 넣는다.
3. Bon-on 게임 허브 내비게이션 바를 지우고 높이 변수를 0으로 바꾼다(포털은 외부 링크를 허용하지 않는다).
4. `*.symbols` 디버그 파일을 지우고, 파일 수(1500개 이하)와 전체 크기(50MB 이하)를 검사한다.

## 테스트

```sh
flutter test                                # 게임 흐름 (VM)
flutter test --platform chrome test/web     # SDK 어댑터, 웹 효과음 (Chrome)
```

## 로컬 확인

```sh
cd build && python3 -m http.server 8765
# 브라우저에서 http://localhost:8765/crazygames/index.html
```

`localhost`에서는 SDK `environment`가 `local`이 되고, 광고 대신 안내 오버레이가 뜬다. 브라우저 콘솔에서 `Requesting gameplay start` 같은 SDK 로그를 확인할 수 있다. 음소거 동작은 `?muteAudio=true`를 붙여 확인한다.

## SDK 연동 지점

| 시점 | 호출 |
|---|---|
| 앱 시작 | `SDK.init()` 후 `environment`가 `crazygames`/`local`이 아니면 SDK를 끈다 |
| 첫 프레임 | `game.gameplayStart()` |
| 보드가 막혀 게임 오버 | `game.gameplayStop()` |
| 게임 오버 후 Restart | `ad.requestAd('midgame')`, 광고가 끝나거나 실패하면 새 판 시작 + `gameplayStart()` |
| 20번 이상 놓은 판이 막힘(세션당 1번, Full Launch 빌드만) | Second Wind 카드(`ad.requestAd('rewarded')`). `adFinished`일 때만 낮은 캠프 6개를 치우고 이어서 한다. 오류/건너뜀이면 보상 없음. 판은 카드에서 고를 때까지 정산하지 않는다(`feature-second-wind`) |
| 광고 재생 중, `settings.muteAudio` | 효과음 끔 |
| 게임 오버 | Bon-on 리더보드 등록 안내를 띄우지 않음 (Pages/모바일에서는 띄움) |

진행 중에 상단 재시작 버튼을 누르면 광고 없이 바로 새 판을 시작한다. 광고 간격 제한(`adCooldown`, 보통 3분)은 SDK가 처리하고, 오류가 나도 게임은 계속된다.

## 업로드 체크리스트

- [ ] 개발자 포털에서 Basic Launch로 먼저 제출한다(Basic Launch에서는 광고가 꺼진다).
- [ ] 지원 방향은 세로(portrait)로 등록한다. 데스크톱에서는 가로 화면 가운데에 560px 폭으로 표시된다.
- [ ] 커버 3종과 미리보기 영상 2개는 `../_marketing/MergeCamp/crazygames-2026-12-12/`를 쓴다(v4, 클릭률 개선판). CrazyGames 규정상 커버에는 게임 제목 외의 글자를 넣을 수 없다. v4는 밤 배경에서 텐트 3개가 큰 모닥불로 합쳐지는 첫 합치기 장면 하나를 중심에 두고, 카드 없는 게임 그림으로 캠프 장면을 만들었다(`../_marketing/tools/compose_mergecamp_v4.py`). 첫 Basic Launch(11월, 옛 커버)의 CTR은 0.4%로 하위 20%였고, v3(밝은 하늘, 앱 아이콘 같은 카드)는 측정 전이다. 영상은 커버 1초로 시작해 게임 화면으로 넘어가며, 19.5초이고 소리가 없다.
- [ ] 설명 문구는 `docs/store-listing-copy.md`를 참고한다.
- [ ] 2026-11-23 이후 Basic Launch를 시작하는 게임은 썸네일 CTR(같은 분류 상위 20%)까지 네 지표로 평가된다. 나머지 셋은 평균 플레이타임, D1 리텐션, 1분 이상 플레이 비율이다.
- [ ] 포털의 QA tool에서 로딩, gameplay 이벤트, midgame 광고를 확인한다.

## 알려진 제한

- 클릭/탭만으로 전체 플레이가 가능하다. 키보드(방향키/WASD, Enter/Space, X/E, C, R)는 선택 사항이다.
- 보상형 광고는 Second Wind(세션당 1번)에만 쓰고, 배너는 쓰지 않는다. Basic Launch에서는 SDK가 모든 광고를 거절(`adsDisabled`)하고 "동작 없는 보상형 버튼"은 QA 탈락 사유라서, 기본 빌드는 꺼져 있다. Full Launch 승인 뒤에만 `CRAZYGAMES_REWARDED=true tool/build_crazygames.sh`로 켠다.
- 진행도는 SDK Data 모듈에 저장한다(`feature-crazygames-cloud-save`). 업로드할 때 제출 화면의 **Progress Save**에서
  "Yes, using the Data Module from the CrazyGames SDK"를 반드시 선택한다. 선택하지 않으면 Data 모듈이 꺼져 있어
  브라우저 localStorage에만 저장된다.
  - 모든 환경설정을 Data 모듈 키 `prefs_v1` 하나에 `{rev, owner, values}`로 저장하고, 같은 값을 localStorage에도 쓴다.
    localStorage의 `cg_prefs_stamp_v1`가 로컬 사본의 주인(사용자 이름, 게스트는 null)과 리비전을 기록한다.
  - 시작할 때 로컬 사본이 같은 사용자 것이고 리비전이 같거나 더 높으면 로컬을, 아니면 계정 사본을 쓴다. 다른 사용자의 로컬
    사본은 쓰지 않는다. 이 기능 이전의 로컬 진행도는 계정 사본이 없을 때만 이어받는다(이미 다른 기기에서 계정 사본이
    생겼다면 계정 사본이 이긴다).
  - 로그인/로그아웃(`user.addAuthListener`)으로 사용자가 바뀌면 페이지를 다시 읽는다. 처음 사용자를 알 수 없으면 계정 저장을
    켜지 않는다.
- Roboto는 `assets/fonts/`에 번들되어 있어 런타임에 Google 폰트 CDN 요청이 없다.
