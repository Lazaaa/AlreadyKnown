-- AlreadyKnown by Kharon (Emberveil / WoW 1.12)
-- Recipes, patterns, plans, schematics (and anything else whose tooltip says
-- "Already known") get a green icon at vendors and in the Blizzard auction
-- house. The aux addon (Emberveil build) marks them in its own lists.
--
-- /ak            help
-- /ak color      cycle the mark colour (green / blue / grey)

AlreadyKnownDB = AlreadyKnownDB or {}

local KNOWN = ITEM_SPELL_KNOWN or "Already known"
local COLORS = {
    { 0.1, 1.0, 0.1, "green" },
    { 0.3, 0.6, 1.0, "blue" },
    { 0.45, 0.45, 0.45, "grey" },
}

local function msg(t) DEFAULT_CHAT_FRAME:AddMessage("|cff40ff40AlreadyKnown:|r " .. t) end
local function color()
    local c = COLORS[AlreadyKnownDB.color or 1] or COLORS[1]
    return c[1], c[2], c[3]
end

-- hidden tooltip to read item tooltips
local scan = CreateFrame("GameTooltip", "AlreadyKnownScan", nil, "GameTooltipTemplate")
local function prepare()
    scan:SetOwner(WorldFrame, "ANCHOR_NONE")
    scan:ClearLines()
end
local function scanSaysKnown()
    local n = scan:NumLines() or 0
    local i
    for i = 1, n do
        local fs = getglobal("AlreadyKnownScanTextLeft" .. i)
        local t = fs and fs:GetText()
        if t and (t == KNOWN or string.find(t, KNOWN, 1, true)) then
            scan:Hide()
            return true
        end
    end
    scan:Hide()
    return false
end

-- cache by item link; cleared whenever you might have learned something
local cache = {}
local function knownBy(link, setter)
    if link and cache[link] ~= nil then return cache[link] end
    prepare()
    local ok = pcall(setter)
    local known = ok and scanSaysKnown() or false
    if link then cache[link] = known end
    return known
end

-- a big green check mark in the corner of the icon, so it shows at a glance
local function badge(button, known)
    if not button then return end
    local b = button.akBadge
    if not b then
        if not known then return end
        b = button:CreateTexture(nil, "OVERLAY")
        b:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        b:SetWidth(22)
        b:SetHeight(22)
        b:SetPoint("TOPRIGHT", button, "TOPRIGHT", 6, 6)
        button.akBadge = b
    end
    if known then b:Show() else b:Hide() end
end

local function tint(texture, known, button)
    if texture then
        if known then texture:SetVertexColor(color()) else texture:SetVertexColor(1, 1, 1) end
    end
    badge(button, known)
end

----------------------------------------------------------------------
-- merchant
----------------------------------------------------------------------
local function updateMerchant()
    if not MerchantFrame or not MerchantFrame:IsVisible() then return end
    if MerchantFrame.selectedTab and MerchantFrame.selectedTab ~= 1 then return end
    local per = MERCHANT_ITEMS_PER_PAGE or 10
    local page = MerchantFrame.page or 1
    local count = GetMerchantNumItems and GetMerchantNumItems() or 0
    local i
    for i = 1, per do
        local index = (page - 1) * per + i
        local button = getglobal("MerchantItem" .. i .. "ItemButton")
        local icon = getglobal("MerchantItem" .. i .. "ItemButtonIconTexture")
        if button and icon and index <= count then
            local link = GetMerchantItemLink and GetMerchantItemLink(index)
            local known = knownBy(link, function() scan:SetMerchantItem(index) end)
            if known then
                local name = getglobal("MerchantItem" .. i .. "Name")
                if name then name:SetTextColor(color()) end
            end
            -- the merchant redraws its own colours, only touch known items
            -- (and hide a check mark left from another page)
            if known then tint(icon, true, button) else badge(button, false) end
        elseif button then
            badge(button, false)
        end
    end
end

----------------------------------------------------------------------
-- Blizzard auction house (browse list)
----------------------------------------------------------------------
local function updateAuctions()
    if not AuctionFrame or not AuctionFrame:IsVisible() then return end
    local per = NUM_BROWSE_TO_DISPLAY or 8
    local offset = 0
    if BrowseScrollFrame and FauxScrollFrame_GetOffset then offset = FauxScrollFrame_GetOffset(BrowseScrollFrame) or 0 end
    local i
    for i = 1, per do
        local index = offset + i
        local icon = getglobal("BrowseButton" .. i .. "ItemIconTexture")
        local button = getglobal("BrowseButton" .. i .. "Item")
        local name = getglobal("BrowseButton" .. i .. "Name")
        if icon then
            local link = GetAuctionItemLink and GetAuctionItemLink("list", index)
            if link then
                local known = knownBy(link, function() scan:SetAuctionItem("list", index) end)
                tint(icon, known, button)
                if known and name then name:SetTextColor(color()) end
            else
                badge(button, false)
            end
        end
    end
end

----------------------------------------------------------------------
-- hooks: wrap the Blizzard update functions (no hooksecurefunc in 1.12),
-- and refresh once more on the next frame in case a UI skin redraws
----------------------------------------------------------------------
local pending = false
local function later() pending = true end

local function wrap(fname, after)
    local orig = getglobal(fname)
    if type(orig) ~= "function" or getglobal(fname .. "_AK") then return end
    setglobal(fname .. "_AK", orig)
    setglobal(fname, function(a1, a2, a3, a4)
        orig(a1, a2, a3, a4)
        after()
        later()
    end)
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("MERCHANT_SHOW")
f:RegisterEvent("MERCHANT_UPDATE")
f:RegisterEvent("AUCTION_ITEM_LIST_UPDATE")
f:RegisterEvent("LEARNED_SPELL_IN_TAB")
f:RegisterEvent("TRADE_SKILL_UPDATE")
f:RegisterEvent("CRAFT_UPDATE")
f:RegisterEvent("CHAT_MSG_SYSTEM")
f:SetScript("OnEvent", function()
    if event == "PLAYER_LOGIN" then
        wrap("MerchantFrame_UpdateMerchantInfo", updateMerchant)
        wrap("AuctionFrameBrowse_Update", updateAuctions)
    elseif event == "ADDON_LOADED" then
        if arg1 == "Blizzard_AuctionUI" then wrap("AuctionFrameBrowse_Update", updateAuctions) end
    elseif event == "LEARNED_SPELL_IN_TAB" or event == "TRADE_SKILL_UPDATE" or event == "CRAFT_UPDATE"
        or (event == "CHAT_MSG_SYSTEM" and arg1 and string.find(arg1, "learn")) then
        cache = {}
        later()
    else
        later()
    end
end)
f:SetScript("OnUpdate", function()
    if not pending then return end
    pending = false
    updateMerchant()
    updateAuctions()
end)

SLASH_ALREADYKNOWN1 = "/ak"
SLASH_ALREADYKNOWN2 = "/alreadyknown"
SlashCmdList["ALREADYKNOWN"] = function(text)
    text = string.lower(text or "")
    if text == "color" or text == "colour" then
        local n = (AlreadyKnownDB.color or 1) + 1
        if n > table.getn(COLORS) then n = 1 end
        AlreadyKnownDB.color = n
        msg("mark colour: " .. COLORS[n][4])
        later()
    else
        msg("recipes you already know get a coloured icon at vendors and in the auction house.")
        DEFAULT_CHAT_FRAME:AddMessage("  /ak color - green / blue / grey")
    end
end
