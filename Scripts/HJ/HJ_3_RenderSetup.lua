-- HJ_3_RenderSetup.lua  |  Picks the folder track to render for each region, fills in the settings and opens the render window.
-- No files are written until you press Render.
local r = reaper
local _, FILE = r.get_action_context()
local M = dofile(FILE:match("^(.*[/\\])") .. "HJ_common.lua")
local rg = M.regions()
if #rg == 0 then r.MB("There are no regions.", "HJ_3", 0); return end
local miss = {}
r.Undo_BeginBlock()
for _, g in ipairs(rg) do if not M.route(g) then miss[#miss + 1] = g.name end end
local set = { RENDER_SETTINGS = 8, RENDER_BOUNDSFLAG = 3, RENDER_CHANNELS = 2, RENDER_SRATE = 48000, RENDER_TAILFLAG = 0, RENDER_ADDTOPROJ = 0 }
for k, v in pairs(set) do r.GetSetProjectInfo(0, k, v, true) end
r.GetSetProjectInfo_String(0, "RENDER_FILE", "Renders", true)
r.GetSetProjectInfo_String(0, "RENDER_PATTERN", "$region", true)
r.GetSetProjectInfo_String(0, "RENDER_FORMAT", "ZXZhdxgAAQ==", true)      -- WAV 24bit
r.Undo_EndBlock("HJ_3 Render setup", -1)
if #miss == #rg then r.MB("None of the regions has sound.", "HJ_3", 0); return end
if #miss > 0 and not HJ_QUIET then            -- 시트 창에서 부르면 이미 알려 준 내용이라 생략
  r.MB("Regions left out because they have no sound (" .. #miss .. "):\n" .. table.concat(miss, "\n", 1, math.min(12, #miss)) .. (#miss > 12 and "\n…" or ""), "HJ_3", 0)
end
r.Main_OnCommand(40015, 0)
