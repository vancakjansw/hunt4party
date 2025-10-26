-- hunt4party.lua
-- H4P - brute force LFG auto-confirm for WoW 1.12 / Turtle
-- Shows a tiny status icon next to the minimap.
-- Use /h4p on, /h4p off, or /h4p to toggle.
-- When ON, it will try to auto-click the group ready confirm button every frame.

-- IMPORTANT: in your .toc file you MUST have:
-- ## SavedVariables: H4PDB
-- hunt4party.lua

-- Saved variables
H4PDB = H4PDB or {}
local DB = H4PDB

------------------------------------------------------------
-- Safe chat print (1.12 doesn't have print())
------------------------------------------------------------
local function H4PMsg(msg)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99H4P|r " .. tostring(msg))
    end
end

------------------------------------------------------------
-- State
------------------------------------------------------------
local enabled       = false
local minimapFrame  = nil
local minimapTex    = nil
local lastErrorMsg  = nil -- to avoid spamming same runtime error

-- Textures that exist on vanilla clients for sure
local TEX_OFF = "Interface\\Minimap\\UI-Minimap-ZoomOutButton-Up"
local TEX_ON  = "Interface\\Minimap\\UI-Minimap-ZoomInButton-Up"

------------------------------------------------------------
-- Core clicker logic
-- Tries to press LFTGroupReadyFrameConfirmButton
------------------------------------------------------------
local function ForceClickReady()
    if not enabled then
        return
    end

    local btn = getglobal("LFTGroupReadyFrameConfirmButton")
    if not btn then
        return
    end

    -- visibility check
    local visibleOK = true
    if btn.IsVisible then
        local v = btn:IsVisible()
        if not (v == 1 or v == true) then
            visibleOK = false
        end
    end
    if not visibleOK then
        return
    end

    -- try :Click() exactly like your working macro
    if btn.Click then
        btn:Click()
        return
    end

    -- fallback: call OnClick handler manually
    if btn.GetScript then
        local onClick = btn:GetScript("OnClick")
        if onClick then
            onClick(btn, "LeftButton")
        end
    end
end

------------------------------------------------------------
-- Frame that runs every frame while enabled
------------------------------------------------------------
local updater = CreateFrame("Frame")
updater:SetScript("OnUpdate", function()
    if not enabled then
        return
    end

    -- wrap ForceClickReady so even if it errors once, we don't kill the UI
    local ok, err = pcall(ForceClickReady)
    if not ok and err ~= lastErrorMsg then
        lastErrorMsg = err
        H4PMsg("ERROR: " .. tostring(err))
    end
end)

------------------------------------------------------------
-- Minimap indicator (purely visual, not clickable)
------------------------------------------------------------
local function UpdateVisual()
    if minimapTex then
        if enabled then
            minimapTex:SetTexture(TEX_ON)
        else
            minimapTex:SetTexture(TEX_OFF)
        end
    end
end

local function CreateMinimapIndicator()
    if minimapFrame then
        return
    end

    -- passive frame with an icon, no scripts
    minimapFrame = CreateFrame("Frame", "H4P_StatusIcon", UIParent)
    minimapFrame:SetWidth(32)
    minimapFrame:SetHeight(32)
    minimapFrame:SetFrameStrata("MEDIUM")

    -- place next to Minimap if possible, otherwise center
    if Minimap then
        minimapFrame:SetPoint("TOPLEFT", Minimap, "TOPRIGHT", 6, 0)
    else
        minimapFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end

    local bg = minimapFrame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(minimapFrame)
    bg:SetTexture(0, 0, 0, 0.5)

    minimapTex = minimapFrame:CreateTexture(nil, "ARTWORK")
    minimapTex:SetAllPoints(minimapFrame)
    minimapTex:SetTexture(TEX_OFF)

    UpdateVisual()
end

------------------------------------------------------------
-- State control
------------------------------------------------------------
local function Start()
    enabled = true
    DB.enabled = true
    UpdateVisual()
    H4PMsg("Auto-confirm |cff00ff00ON|r.")
end

local function Stop()
    enabled = false
    DB.enabled = false
    UpdateVisual()
    H4PMsg("Auto-confirm |cffff0000OFF|r.")
end

local function Toggle()
    if enabled then
        Stop()
    else
        Start()
    end
end

------------------------------------------------------------
-- PLAYER_LOGIN init
------------------------------------------------------------
local initFrame = CreateFrame("Frame")
initFrame:RegisterEvent("PLAYER_LOGIN")
initFrame:SetScript("OnEvent", function()
    -- rebind DB reference (vanilla habit)
    H4PDB = H4PDB or {}
    DB = H4PDB

    CreateMinimapIndicator()

    if DB.enabled then
        Start()
    else
        Stop()
    end

    H4PMsg("H4P loaded. Use /h4p on or /h4p off.")
end)

------------------------------------------------------------
-- string.trim polyfill for vanilla
------------------------------------------------------------
if not string.trim then
    function string.trim(str)
        if type(str) ~= "string" then
            return ""
        end
        -- strip leading/trailing whitespace
        local s = gsub(str, "^%s*(.-)%s*$", "%1")
        return s
    end
end

------------------------------------------------------------
-- Slash command /h4p
-- NOTE: 1.12 treats slash handler as SlashCmdList["H4P"](msg)
-- BUT some private cores pass weird things.
-- We'll just sanitize the single argument we get.
------------------------------------------------------------
SLASH_H4P1 = "/h4p"

SlashCmdList["H4P"] = function(msg)
    -- Some servers pass nil here, or even pass a frame instead of a string.
    if type(msg) ~= "string" then
        msg = ""
    end

    -- normalize
    msg = string.trim(msg)
    msg = string.lower(msg)

    if msg == "on" then
        Start()
    elseif msg == "off" then
        Stop()
    elseif msg == "toggle" or msg == "" then
        Toggle()
    else
        -- unknown arg, just toggle so the user sees something happen
        Toggle()
    end
end
