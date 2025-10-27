-- hunt4party.lua
-- H4P - auto-accept LFG ready popup for WoW 1.12 / Turtle
-- Movable toggle button. Drag with left button. Click to toggle.
-- Auto-disables when you join a party.

-- TOC must have:
-- ## SavedVariables: H4PDB
-- hunt4party.lua

H4PDB = H4PDB or {}
local DB = H4PDB

------------------------------------------------------------
-- Chat helper (1.12 doesn't have print())
------------------------------------------------------------
local function H4PMsg(msg, r, g, b)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99H4P|r " .. tostring(msg), r or 1, g or 1, b or 1)
    end
end

------------------------------------------------------------
-- Saved / runtime state
------------------------------------------------------------
-- DB.enabled  -> bool (persisted: whether user last left it on)
-- DB.pos      -> { point, relFrame, relPoint, xOff, yOff } for the button
-- DB.debug    -> bool (optional)

-- Always start disabled on login, regardless of previous state
DB.enabled = false
if DB.pos == nil then DB.pos = nil end
if DB.debug == nil then DB.debug = false end

local enabled        = false         -- current runtime (can be forced off)
local minimapButton  = nil

-- 1.12-safe textures that always exist
local ENABLED_TEXTURE  = "Interface\\Minimap\\UI-Minimap-ZoomInButton-Up"
local DISABLED_TEXTURE = "Interface\\Minimap\\UI-Minimap-ZoomOutButton-Up"

------------------------------------------------------------
-- Core: try to click the dungeon/queue ready confirmation
------------------------------------------------------------
local function ForceClickReady()
    if not enabled then return end

    local btn = getglobal("LFTGroupReadyFrameConfirmButton")
    if not btn then return end

    -- Is the ready-confirm button visible?
    if btn.IsVisible then
        local v = btn:IsVisible()
        if v ~= 1 and v ~= true then
            return
        end
    end

    -- Try the exact thing you verified works:
    if btn.Click then
        btn:Click()
        return
    end

    -- Fallback: simulate its OnClick script
    if btn.GetScript then
        local onClick = btn:GetScript("OnClick")
        if onClick then
            onClick(btn, "LeftButton")
        end
    end
end

------------------------------------------------------------
-- Updater frame: runs every frame and spams ForceClickReady()
------------------------------------------------------------
local updaterFrame = CreateFrame("Frame")
updaterFrame:SetScript("OnUpdate", function()
    if not enabled then return end
    ForceClickReady()
end)

------------------------------------------------------------
-- Helpers: update the minimap button icon visual
------------------------------------------------------------
local function UpdateButtonTexture()
    if not minimapButton then return end

    if enabled then
        minimapButton:SetNormalTexture(ENABLED_TEXTURE)
        minimapButton:SetPushedTexture(ENABLED_TEXTURE)
    else
        minimapButton:SetNormalTexture(DISABLED_TEXTURE)
        minimapButton:SetPushedTexture(DISABLED_TEXTURE)
    end
end

------------------------------------------------------------
-- Check if we're in a party and, if so, force-disable
-- We call this on login and anytime party changes
------------------------------------------------------------
local function CheckPartyAndMaybeDisable()
    -- Vanilla/Turtle-style API:
    -- GetNumPartyMembers() returns >0 if you're actually in a party.
    if GetNumPartyMembers and GetNumPartyMembers() > 0 then
        if enabled then
            -- We do NOT clear DB.enabled here; we only turn off runtime.
            enabled = false
            UpdateButtonTexture()
            H4PMsg("Party detected → auto-confirm DISABLED for safety.", 1, 1, 0)
        end
    end
end

------------------------------------------------------------
-- Turn ON / OFF / TOGGLE
------------------------------------------------------------
local function EnableAddon()
    enabled = true
    DB.enabled = true
    UpdateButtonTexture()
    H4PMsg("Auto-confirm ENABLED", 0, 1, 0)
    -- Immediately check if we should actually be allowed to stay enabled:
    CheckPartyAndMaybeDisable()
end

local function DisableAddon()
    enabled = false
    DB.enabled = false
    UpdateButtonTexture()
    H4PMsg("Auto-confirm DISABLED", 1, 0, 0)
end

local function ToggleAddon()
    if enabled then
        DisableAddon()
    else
        EnableAddon()
    end
end

------------------------------------------------------------
-- Minimap-style button (but really just a movable UI button)
-- Classic 1.12 handler style using `this` and `arg1`
-- Now:
--   - Starts in CENTER of screen on first run.
--   - You can drag it anywhere on screen (left-drag).
------------------------------------------------------------
local function CreateMinimapButton()
    if minimapButton then return end

    local button = CreateFrame("Button", "H4PMinimapButton", UIParent)
    minimapButton = button

    button:SetWidth(32)
    button:SetHeight(32)
    button:SetFrameStrata("MEDIUM")
    button:SetMovable(true)
    button:SetClampedToScreen(true)
    button:EnableMouse(true)

    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")

    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Round")
    button:SetNormalTexture(DISABLED_TEXTURE)
    button:SetPushedTexture(DISABLED_TEXTURE)

    -- Simple dark background so it stands out
    if not button.bg then
        local bg = button:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(button)
        bg:SetTexture(0, 0, 0, 0.5)
        button.bg = bg
    end

    -- restored position OR default center of screen
    button:ClearAllPoints()
    if DB.pos and DB.pos[1] then
        button:SetPoint(DB.pos[1], DB.pos[2], DB.pos[3], DB.pos[4], DB.pos[5])
    else
        -- your request: default to center of screen
        button:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end

    --------------------------------------------------------
    -- DRAGGING (left button)
    --------------------------------------------------------
    button:SetScript("OnDragStart", function()
        if arg1 == "LeftButton" then
            this:StartMoving()
        end
    end)

    button:SetScript("OnDragStop", function()
        this:StopMovingOrSizing()
        -- Save absolute anchor for next login
        local p, rel, relPoint, x, y = this:GetPoint()
        DB.pos = { p, rel, relPoint, x, y }
        if DB.debug then
            H4PMsg("H4P: saved position: "..tostring(p)..","..tostring(rel)..","..tostring(relPoint)..","..tostring(x)..","..tostring(y), 1, 1, 0)
        end
    end)

    --------------------------------------------------------
    -- CLICK BEHAVIOR
    -- Left click: toggle enabled / disabled
    -- Right click: info / debug
    --------------------------------------------------------
    button:SetScript("OnClick", function()
        if arg1 == "LeftButton" then
            ToggleAddon()
        elseif arg1 == "RightButton" then
            if DB.debug then
                H4PMsg("H4P debug: enabled="..tostring(enabled), 1, 1, 0)
            else
                H4PMsg("H4P: /h4p on, /h4p off, /h4p", 1, 1, 0)
            end
        end
    end)

    --------------------------------------------------------
    -- TOOLTIP
    --------------------------------------------------------
    button:SetScript("OnEnter", function()
        GameTooltip:SetOwner(this, "ANCHOR_LEFT")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("H4P - hunt4party", 1, 1, 1)
        GameTooltip:AddLine("Left Click: Toggle auto-confirm", 0, 1, 0)
        GameTooltip:AddLine("Right Click: Info/help", 1, 1, 0)
        if enabled then
            GameTooltip:AddLine("Status: ENABLED", 0, 1, 0)
        else
            GameTooltip:AddLine("Status: DISABLED", 1, 0, 0)
        end
        GameTooltip:Show()
    end)

    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    -- sync icon now
    UpdateButtonTexture()
end

------------------------------------------------------------
-- Slash command /h4p (classic 1.12 style: receives msg string)
------------------------------------------------------------
SLASH_H4P1 = "/h4p"
SlashCmdList["H4P"] = function(msg)
    if type(msg) ~= "string" then
        msg = ""
    end

    -- trim whitespace vanilla-style
    msg = gsub(msg, "^%s*(.-)%s*$", "%1")
    msg = strlower(msg or "")

    if msg == "on" then
        EnableAddon()
    elseif msg == "off" then
        DisableAddon()
    else
        ToggleAddon()
    end
end

------------------------------------------------------------
-- Login + Party change events
------------------------------------------------------------
local initFrame = CreateFrame("Frame")
initFrame:RegisterEvent("PLAYER_LOGIN")
initFrame:RegisterEvent("PARTY_MEMBERS_CHANGED")
initFrame:SetScript("OnEvent", function()
    -- Refresh DB ref in case of reload
    H4PDB = H4PDB or {}
    DB = H4PDB

    -- On login we want runtime `enabled` to reflect DB.enabled,
    -- but we also want to enforce "disable if already in party".
    if event == "PLAYER_LOGIN" then
        enabled = DB.enabled and true or false

        CreateMinimapButton()
        UpdateButtonTexture()

        if enabled then
            H4PMsg("Loaded. Auto-confirm is ENABLED.")
        else
            H4PMsg("Loaded. Auto-confirm is DISABLED.")
        end
        H4PMsg("Use /h4p to toggle.")

        -- Immediately check if we're already in a party and should force-disable.
        CheckPartyAndMaybeDisable()
    end

    -- Anytime party changes, run check.
    if event == "PARTY_MEMBERS_CHANGED" then
        CheckPartyAndMaybeDisable()
    end
end)
