# Im ReaSheet

A sound sheet and dialogue script panel for REAPER. It turns your list into named regions.

<!-- Add a screenshot or GIF here: images/demo.gif -->

> **Status:** early version. Feedback is welcome.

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

| Column | Header | Example |
|---|---|---|
| Name (required) | `Name` | `SW_UI_Button_Click_01` |
| Target | `Category` | `Knight` |
| Group | `Group` | `Attack` |
| Description | `Description` | `Sword swing` |
| Path | `Path` | `Content/Audio/UI` |

Sheets with Korean headers and scripts written in Korean work too. See the `_ko` files in `examples`.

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
Designed by Hyunjun Im, a game audio student in Korea. I decided the features and the workflow. The code was written with AI (Claude).

Feedback and bug reports are welcome in Issues.

## License
MIT. See [LICENSE](LICENSE).
