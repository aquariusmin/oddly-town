# Installing Oddly Town

[English](#english) · [한국어](#한국어)

## English

Oddly Town is a small macOS menu-bar app: a tiny pixel town lives in a corner of your screen and slowly grows while you use your Mac. It needs **macOS 14 or later** and runs on Apple Silicon and Intel Macs.

This beta is **not notarized by Apple**, because that needs a paid developer account. macOS will therefore warn you the first time you open it. The app has no network code and sends nothing anywhere. The source is in this repository, and every release is built by the [Release workflow](../.github/workflows/release.yml) on GitHub's servers.

### 1. Download

1. Open the [latest release](https://github.com/aquariusmin/oddly-town/releases) and download `Oddly-Town-<version>.zip`.
2. Double-click the zip if your browser didn't unzip it. You get **Oddly Town.app**.
3. Drag **Oddly Town.app** into your **Applications** folder.

### 2. Open it the first time

1. Double-click **Oddly Town** in Applications. macOS says it can't verify the app. Click **Done** (or **OK**). Don't move it to the Bin.
2. Open **System Settings → Privacy & Security** and scroll down to **Security**.
3. You'll see *"Oddly Town" was blocked to protect your Mac.* Click **Open Anyway** and confirm with your password or Touch ID.
4. In the next dialog, click **Open Anyway** again.

You only do this once. After that it opens like any other app.

<details>
<summary>Prefer the Terminal?</summary>

This removes the "downloaded from the internet" mark, so macOS stops asking:

```bash
xattr -dr com.apple.quarantine "/Applications/Oddly Town.app"
open "/Applications/Oddly Town.app"
```
</details>

### 3. Using it

- The first time it opens, a **Welcome** window offers two options, both ticked: letting the kind of apps you use shape the town, and opening at login. Untick what you don't want and press **Start the Town**. Nothing is recorded before you press it.
- The town appears in the bottom-right corner. The **house icon** in the menu bar has every option.
- **Click** the town to see its level. **Double-click** it to open Town Mode, where you can look around and decorate. **Drag** it to move it.
- You can change Open at login later in **Settings → Startup**.
- The town grows with the time the app runs, up to 3 hours a day. From Level 4 a new building goes up behind town each level.
- With the first Welcome option on, the kind of apps you use (coding, design, chat, games, …) chooses those buildings. Turn it on or off in **Settings → Activity**, or pick a theme yourself under **Next buildings**. Only total time per kind is stored, on your Mac.

### Uninstall

Quit from the menu-bar icon (**Quit Oddly Town**). Then delete **Oddly Town.app** and the folder `~/Library/Application Support/OddlyTown`.

### Feedback and support

Bugs, ideas and screenshots are welcome in [GitHub Issues](https://github.com/aquariusmin/oddly-town/issues).

More about the project: [abovemin.com/oddly-town](https://www.abovemin.com/oddly-town).

If you'd like to help, [support Oddly Town on Ko-fi](https://ko-fi.com/oddlytown) (also in the menu-bar icon → **Support Oddly Town on Ko-fi…**). Donations go first to the Apple Developer Program ($99/year), so future builds open without the extra step above.

---

## 한국어

Oddly Town은 macOS 메뉴 막대 앱입니다. 화면 한쪽에 작은 픽셀 마을이 살고, Mac을 쓰는 동안 조금씩 자랍니다. **macOS 14 이상**이 필요하고, Apple Silicon과 Intel Mac 모두에서 동작합니다.

이 베타는 **Apple 공증(notarization)을 받지 않았습니다.** 공증에는 유료 개발자 계정이 필요하기 때문입니다. 그래서 처음 열 때 macOS가 경고를 띄웁니다. 앱에는 네트워크 코드가 없어서 아무것도 밖으로 보내지 않습니다. 소스는 이 저장소에 있고, 모든 릴리스는 GitHub 서버의 [Release 워크플로](../.github/workflows/release.yml)가 빌드합니다.

### 1. 내려받기

1. [최신 릴리스](https://github.com/aquariusmin/oddly-town/releases)에서 `Oddly-Town-<버전>.zip`을 내려받습니다.
2. 브라우저가 압축을 풀지 않았다면 zip을 더블클릭합니다. **Oddly Town.app**이 나옵니다.
3. **Oddly Town.app**을 **응용 프로그램(Applications)** 폴더로 끌어다 놓습니다.

### 2. 처음 열기

1. 응용 프로그램에서 **Oddly Town**을 더블클릭합니다. macOS가 앱을 확인할 수 없다고 하면 **완료**(또는 **확인**)를 누릅니다. 휴지통으로 옮기지 마세요.
2. **시스템 설정 → 개인정보 보호 및 보안**을 열고 아래쪽 **보안** 항목까지 내립니다.
3. *"Oddly Town"이(가) Mac을 보호하기 위해 차단되었습니다.* 옆의 **그래도 열기**를 누르고, 암호나 Touch ID로 확인합니다.
4. 다음 창에서 **그래도 열기**를 한 번 더 누릅니다.

이 과정은 한 번만 하면 됩니다. 그다음부터는 다른 앱처럼 열립니다.

<details>
<summary>터미널이 편하다면</summary>

"인터넷에서 받은 파일" 표시를 지워서 macOS가 더는 묻지 않게 합니다.

```bash
xattr -dr com.apple.quarantine "/Applications/Oddly Town.app"
open "/Applications/Oddly Town.app"
```
</details>

### 3. 사용하기

- 처음 열면 **Welcome** 창이 두 가지를 체크된 상태로 보여줍니다. 하나는 자주 쓰는 앱 종류로 마을 모습을 정하는 기능, 다른 하나는 로그인할 때 자동 실행입니다. 원하지 않는 것은 체크를 풀고 **Start the Town**을 누르세요. 누르기 전에는 아무것도 기록하지 않습니다.
- 마을은 화면 오른쪽 아래에 나타납니다. 모든 기능은 메뉴 막대의 **집 아이콘**에 있습니다.
- 마을을 **클릭**하면 레벨이 보입니다. **더블클릭**하면 Town Mode가 열려서 자세히 보고 꾸밀 수 있습니다. **드래그**하면 옮겨집니다.
- 자동 실행은 나중에 **Settings → Startup**에서 바꿀 수 있습니다.
- 마을은 앱이 켜져 있는 시간만큼 자랍니다. 하루 최대 3시간까지 반영됩니다. Level 4부터는 레벨마다 마을 뒤에 건물이 하나씩 섭니다.
- Welcome의 첫 번째 항목을 켜 두면 자주 쓰는 앱 종류(개발, 디자인, 메신저, 게임 등)에 따라 그 건물의 모습이 정해집니다. **Settings → Activity**에서 켜고 끌 수 있습니다. **Next buildings**에서 테마를 직접 고를 수도 있습니다. 저장되는 것은 종류별 총 시간뿐이고, 이 Mac에만 남습니다.

### 지우기

메뉴 막대 아이콘에서 **Quit Oddly Town**으로 종료합니다. 그다음 **Oddly Town.app**과 `~/Library/Application Support/OddlyTown` 폴더를 지웁니다.

### 의견 보내기와 후원

버그, 아이디어, 스크린샷은 [GitHub Issues](https://github.com/aquariusmin/oddly-town/issues)에 남겨주세요.

프로젝트 소개: [abovemin.com/oddly-town](https://www.abovemin.com/oddly-town)

도와주고 싶다면 [Ko-fi로 후원](https://ko-fi.com/oddlytown)할 수 있습니다. 메뉴 막대 아이콘 → **Support Oddly Town on Ko-fi…**에도 있습니다. 후원금은 먼저 Apple 개발자 등록(연 $99)에 써서, 다음 빌드부터는 위의 "그래도 열기" 단계 없이 열리게 합니다.
