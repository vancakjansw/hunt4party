-- hunt4party.lua
-- H4P - auto-accept LFG ready popup for WoW 1.12 / Turtle
-- Perf-friendly: throttled scan + OnShow hook (no per-frame spam).
-- Movable toggle button (left-drag). Starts centered. Auto-disables in party.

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
-- DB.enabled  -> bool (persisted user's choice)
-- DB.pos      -> { point, relFrame, relPoint, xOff, yOff }
-- DB.debug    -> bool
if DB.enabled == nil then DB.enabled = false end
if DB.pos == nil then DB.pos = nil end
if DB.debug == nil then DB.debug = false end

local enabled       = false
local minimapButton = nil

-- Forward declarations
local EnsureMainButtonHook

-- 1.12-safe textures
local ENABLED_TEXTURE  = "Interface\\Minimap\\UI-Minimap-ZoomInButton-Up"
local DISABLED_TEXTURE = "Interface\\Minimap\\UI-Minimap-ZoomOutButton-Up"

------------------------------------------------------------
-- Internal: safe-get the confirm button
------------------------------------------------------------
local function GetConfirmButton()
    return getglobal("LFTGroupReadyFrameConfirmButton")
end

------------------------------------------------------------
-- Click logic (single, safe)
------------------------------------------------------------
local function TryClickConfirm(btn)
    if not enabled then return end
    if not btn then return end

    if btn.IsVisible then
        local v = btn:IsVisible()
        -- (avoid 'and' here to dodge encoding issues)
        if v ~= 1 then
            if v ~= true then
                return
            end
        end
    end

    if btn.Click then
        btn:Click()
        return
    end

    if btn.GetScript then
        local onClick = btn:GetScript("OnClick")
        if onClick then
            onClick(btn, "LeftButton")
        end
    end
end

------------------------------------------------------------
-- Hook the button's OnShow once (if possible)
------------------------------------------------------------
local hookedBtn -- remember last hooked reference
local function EnsureOnShowHook()
    if not enabled then return end
    local btn = GetConfirmButton()
    if not btn then return end

    -- If already hooked this object, skip
    if btn == hookedBtn and btn._h4pHooked then return end

    -- Hook its OnShow (vanilla-style replace, preserving old if present)
    local oldOnShow = btn.GetScript and btn:GetScript("OnShow") or nil
    if btn.SetScript then
        btn:SetScript("OnShow", function()
            if oldOnShow then oldOnShow() end
            -- Defer one frame using an OnUpdate single-shot to avoid timing edge cases
            local once = CreateFrame("Frame")
            local ran = false
            once:SetScript("OnUpdate", function()
                if ran then return end
                ran = true
                TryClickConfirm(btn)
                once:SetScript("OnUpdate", nil)
                once:Hide()
            end)
        end)
        btn._h4pHooked = true
        hookedBtn = btn
        if DB.debug then H4PMsg("H4P: Hooked OnShow on confirm button.") end
    end
end

------------------------------------------------------------
-- Throttled scanner (very cheap)
-- Scans every scanInterval seconds to (a) hook button if found, (b) click if already visible.
------------------------------------------------------------
local scanFrame = CreateFrame("Frame")
local scanElapsed = 0
local scanInterval = 0.25 -- seconds (tune if desired)
local wasInParty = false -- track previous party state

scanFrame:SetScript("OnUpdate", function()
    local dt = arg1 or 0
    scanElapsed = scanElapsed + dt
    if scanElapsed < scanInterval then return end
    scanElapsed = 0

    -- Check if we're in a party now
    local inParty = GetNumPartyMembers and GetNumPartyMembers() > 0
    
    -- Only auto-disable when transitioning from "not in party" to "in party"
    if inParty and not wasInParty then
        if enabled then
            enabled = false
            DB.enabled = false
            if minimapButton then
                minimapButton:SetNormalTexture(DISABLED_TEXTURE)
                minimapButton:SetPushedTexture(DISABLED_TEXTURE)
            end
            H4PMsg("Party detected → auto-confirm DISABLED for safety.", 1, 1, 0)
        end
    end
    
    -- Update party state tracking
    wasInParty = inParty
    
    -- If we're in party and disabled, don't do anything else
    if inParty then return end
    
    -- Only continue scanning if enabled
    if not enabled then return end

    local btn = GetConfirmButton()
    if btn then
        EnsureOnShowHook()
        -- If already visible right now, click once
        TryClickConfirm(btn)
    end

    -- Try to hook LFTFrameMainButton
    EnsureMainButtonHook()
end)

------------------------------------------------------------
-- Visual state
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
-- Enable / disable / toggle
------------------------------------------------------------
local function CheckPartyAndMaybeDisable()
    if GetNumPartyMembers and GetNumPartyMembers() > 0 then
        if enabled then
            enabled = false
            UpdateButtonTexture()
            H4PMsg("Party detected → auto-confirm DISABLED for safety.", 1, 1, 0)
        end
    end
end

local function EnableAddon()
    enabled = true
    DB.enabled = true
    UpdateButtonTexture()
    H4PMsg("Auto-confirm ENABLED", 0, 1, 0)
end

local function DisableAddon()
    enabled = false
    DB.enabled = false
    UpdateButtonTexture()
    H4PMsg("Auto-confirm DISABLED", 1, 0, 0)
end

local function ToggleAddon()
    if enabled then DisableAddon() else EnableAddon() end
end

------------------------------------------------------------
-- Hook LFTFrameMainButton click to enable addon
------------------------------------------------------------
local hookedMainButton -- remember last hooked reference
local mainButtonHooked = false -- track if we've successfully hooked (performance optimization)
EnsureMainButtonHook = function()
    -- Skip if already hooked (avoid getglobal call)
    if mainButtonHooked and hookedMainButton and hookedMainButton._h4pMainHooked then return end

    local btn = getglobal("LFTFrameMainButton")
    if not btn then return end

    -- If already hooked this object, skip
    if btn == hookedMainButton and btn._h4pMainHooked then
        mainButtonHooked = true
        return
    end

    -- Hook its OnClick (vanilla-style replace, preserving old if present)
    local oldOnClick = btn.GetScript and btn:GetScript("OnClick") or nil
    if btn.SetScript then
        btn:SetScript("OnClick", function()
            -- Call original handler first
            if oldOnClick then oldOnClick() end
            -- Detect click and set enabled to true
            EnableAddon()
            if DB.debug then H4PMsg("H4P: LFTFrameMainButton clicked, enabled set to true.") end
        end)
        btn._h4pMainHooked = true
        hookedMainButton = btn
        mainButtonHooked = true
        if DB.debug then H4PMsg("H4P: Hooked OnClick on LFTFrameMainButton.") end
    end
end

------------------------------------------------------------
-- Movable button (classic this/arg1), starts CENTER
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

    if not button.bg then
        local bg = button:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(button)
        bg:SetTexture(0, 0, 0, 0.5)
        button.bg = bg
    end

    button:ClearAllPoints()
    if DB.pos and DB.pos[1] then
        button:SetPoint(DB.pos[1], DB.pos[2], DB.pos[3], DB.pos[4], DB.pos[5])
    else
        button:SetPoint("CENTER", UIParent, "CENTER", 0, 0) -- start center (requested)
    end

    -- Drag
    button:SetScript("OnDragStart", function()
        if arg1 == "LeftButton" then this:StartMoving() end
    end)
    button:SetScript("OnDragStop", function()
        this:StopMovingOrSizing()
        local p, rel, relPoint, x, y = this:GetPoint()
        DB.pos = { p, rel, relPoint, x, y }
        if DB.debug then
            H4PMsg("Saved position: "..tostring(p)..","..tostring(rel)..","..tostring(relPoint)..","..tostring(x)..","..tostring(y), 1, 1, 0)
        end
    end)

    -- Clicks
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

    -- Tooltip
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
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)

    UpdateButtonTexture()
end

------------------------------------------------------------
-- Slash command /h4p (classic 1.12: receives msg string)
------------------------------------------------------------
SLASH_H4P1 = "/h4p"
SlashCmdList["H4P"] = function(msg)
    if type(msg) ~= "string" then msg = "" end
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

    if event == "PLAYER_LOGIN" then
        enabled = DB.enabled and true or false
        
        -- Initialize party state tracking
        wasInParty = GetNumPartyMembers and GetNumPartyMembers() > 0 or false

        CreateMinimapButton()
        UpdateButtonTexture()

        if enabled then
            H4PMsg("Loaded. Auto-confirm is ENABLED.")
        else
            H4PMsg("Loaded. Auto-confirm is DISABLED.")
        end
        H4PMsg("Use /h4p to toggle.")

        -- If already grouped, force it off
        CheckPartyAndMaybeDisable()

        -- Prime the hook as soon as the button exists (low-cost)
        EnsureOnShowHook()
        
        -- Try to hook LFTFrameMainButton
        EnsureMainButtonHook()
    end

    if event == "PARTY_MEMBERS_CHANGED" then
        local inParty = GetNumPartyMembers and GetNumPartyMembers() > 0 or false
        -- Only auto-disable when transitioning from "not in party" to "in party"
        if inParty and not wasInParty then
            if enabled then
                enabled = false
                DB.enabled = false
                UpdateButtonTexture()
                H4PMsg("Party detected → auto-confirm DISABLED for safety.", 1, 1, 0)
            end
        end
        wasInParty = inParty
    end
end)
