# REAPER Sound Sheet

A REAPER panel that turns a sound list or a dialogue script into named regions.

[한국어 설명은 아래에 있습니다](#한국어)

<!-- Add a screenshot or GIF here: images/demo.gif -->

> **Status:** early version. The interface is Korean only.

## What it does

### 1. Sound sheet
- Drop an Excel or CSV sound list on the panel, or paste rows from a spreadsheet.
- Drag a name onto the timeline to create a region with that name. Drop it on audio and the region fits the audio.
- Create every region at once, with tracks and routing if you want them.
- When the sheet file changes, the panel shows a notice. Click it to apply only what changed.

### 2. Dialogue script
- Drop a script (`.docx`, `.hwpx`, `.txt`, `.xlsx`, `.csv`) and it is split into characters, lines, directions and scenes. You check the result before it is added.
- Each line gets a file name such as `VO_Knight_S01_01`.
- Split one long recording at the pauses and name the pieces in script order.
- Takes that look too long or too short for their line are flagged for checking.

### Export
Both modes check names, cut-off tails and overlapping regions, then open REAPER's render window with the settings filled in (WAV, 48 kHz, 24-bit). Nothing is rendered until you press Render.

## Requirements
- Windows
- REAPER 7 (developed on 7.86)
- No extensions needed

## Install
1. Download this repository (**Code > Download ZIP**) and unzip it.
2. In REAPER, open **Options > Show REAPER resource path in explorer/finder**.
3. Copy the `HJ` folder from `Scripts` into the `Scripts` folder there. Keep all the files together.
4. Open **Actions > Show action list**, then **New action > Load ReaScript**, and choose `HJ_0_SheetPanel.lua`.
5. Run it. Run it again to close the panel.

## Try it
Save a new, empty project first, then drop one of these on the panel:
- `examples/example_sound_list.xlsx`
- `examples/example_script.txt`

## Sheet format
Only a name column is required. Names may use English letters, numbers and `_`.

| Column | Header in the example | Example |
|---|---|---|
| Name (required) | `리소스명` | `SW_UI_Button_Click_01` |
| Target | `대상` | `Knight` |
| Group | `스킬/구분` | `Attack` |
| Description | `설명` | `Sword swing` |
| Path | `경로` | `Content/Audio/UI` |

Common English headers such as `Name`, `Category`, `Description` and `Path` are also recognised.

## Files

| File | Role |
|---|---|
| `HJ_0_SheetPanel.lua` | The panel. Start here |
| `HJ_2_CheckRegions.lua` | Checks regions before export |
| `HJ_3_RenderSetup.lua` | Fills in render settings and opens the render window |
| `HJ_4_SheetToProject.lua` | Builds a project from a sheet without the panel |
| `HJ_5_FitRegions.lua` | Fits regions to the audio inside |
| `HJ_common`, `HJ_core`, `HJ_script`, `HJ_xlsx` | Shared code. Do not run directly |

## About
Designed by 임현준 (Hyunjun Im), a game audio student in Korea. I decided the features and the workflow. The code was written with AI (Claude).

Feedback and bug reports are welcome in Issues.

## License
MIT. See [LICENSE](LICENSE).

---

# 한국어

사운드 리스트나 대사 대본을 넣으면 이름이 붙은 리전으로 만들어 주는 리퍼 창입니다.

> **상태:** 초기 버전입니다. 화면은 한국어만 지원합니다.

## 하는 일

### 1. 사운드 시트
- 엑셀이나 CSV 사운드 리스트를 창에 끌어다 놓거나, 시트에서 복사해 붙여넣습니다.
- 이름을 타임라인에 끌어다 놓으면 그 이름의 리전이 생깁니다. 소리 위에 놓으면 소리 길이에 맞춥니다.
- 리전을 한 번에 모두 만들 수 있고, 트랙과 라우팅도 같이 만들 수 있습니다.
- 시트 파일이 바뀌면 창에 알림이 뜨고, 누르면 바뀐 것만 반영합니다.

### 2. 대사 대본
- 대본(`.docx`, `.hwpx`, `.txt`, `.xlsx`, `.csv`)을 넣으면 캐릭터, 대사, 지문, 장면으로 나눕니다. 목록에 넣기 전에 확인하고 고칠 수 있습니다.
- 대사마다 `VO_Knight_S01_01` 같은 파일 이름이 붙습니다.
- 긴 녹음 하나를 쉬는 곳에서 자르고 대본 순서대로 이름을 붙입니다.
- 대사에 비해 너무 길거나 짧은 녹음을 표시해 줍니다.

### 내보내기
이름, 잘린 소리, 겹친 리전을 검사한 뒤 설정(WAV, 48kHz, 24bit)을 채운 렌더 창을 엽니다. Render를 눌러야 파일이 만들어집니다.

## 필요한 것
- 윈도우
- 리퍼 7 (7.86에서 개발)
- 확장 프로그램은 필요 없습니다

## 설치
1. **Code > Download ZIP**으로 받아 압축을 풉니다.
2. 리퍼에서 **Options > Show REAPER resource path in explorer/finder**를 엽니다.
3. `Scripts` 안의 `HJ` 폴더를 그곳의 `Scripts` 폴더에 복사합니다. 파일들은 한 폴더에 같이 있어야 합니다.
4. **Actions > Show action list**에서 **New action > Load ReaScript**를 누르고 `HJ_0_SheetPanel.lua`를 고릅니다.
5. 실행하면 창이 열리고, 한 번 더 실행하면 닫힙니다.

## 써 보기
새 프로젝트를 먼저 저장한 뒤 `examples` 폴더의 연습용 시트나 대본을 창에 끌어다 놓으세요.

## 만든 사람
임현준. 필요한 기능과 작업 방식을 정했고, 코드는 AI(Claude)로 작성했습니다. 의견과 버그 제보는 Issues에 남겨 주세요.
