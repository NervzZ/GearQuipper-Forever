-- scope stuff
gearquipper = gearquipper or {};
local c = gearquipper;

local gqTooltips = {};
local slotStateBoxes;
local dimmedBagFrames = {};

-- frames that open beside the character window and are moved to the right of the GQ panel
local blizzardFrameNames = {"BankFrame"};

local ECS_FrameName = "ECS_StatsFrame";
local csFrameNames = {ECS_FrameName};

local MAX_ITEMS_PER_CONTAINER = MAX_CONTAINER_ITEMS or 36;
local FRAME_SPACING = 10;

-- The Forever character window has a left pane (paper doll) and an optional right pane (stats / equipment
-- manager). GQ's widgets belong to the paper doll part, so they anchor to the left pane when it exists.
local function GetPaperDollAnchor()
    local characterFrame = _G["CharacterFrame"];
    return (characterFrame and characterFrame.LeftPaneHost) or c.paperDollFrame;
end

-- Edge of a frame, converted to the units of targetFrame; nil if unknown (not laid out yet or secret).
local function GetFrameEdge(frame, edge, targetFrame)
    local value = c:SafeCall(frame[edge], frame);
    if not value then
        return nil;
    end
    if targetFrame then
        value = value * frame:GetEffectiveScale() / targetFrame:GetEffectiveScale();
    end
    return value;
end

-- "Saved set: A" / "Saved sets: A, B" on one line, the names in their set colours; true when the line was added
local function AddItemSetsLine(tooltip, itemString)
    if c:IsEmpty(itemString) then
        return false;
    end
    local names = {};
    for _, setName in ipairs(c:GetItemSets(itemString)) do
        table.insert(names, c:ColorizeSetName(setName));
    end
    if #names == 0 then
        return false;
    end
    tooltip:AddLine(" ");
    local text = c:GetText(#names == 1 and "Saved set: %s" or "Saved sets: %s", table.concat(names, ", "));
    tooltip:AddLine(text, NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, true);
    return true;
end

-- slot id of a paper-doll slot button (CharacterHeadSlot ...), nil for any other frame
local function GetPaperDollSlotId(frame)
    if not frame or (frame.IsForbidden and frame:IsForbidden()) or not frame.GetName then
        return nil;
    end
    local name = frame:GetName();
    if name and name:find("^Character") then
        return c:GetSlotId((name:gsub("^Character", "")));
    end
end

----- general ui stuff -----

function c:InitUI(paperDollFrame)
    if paperDollFrame then
        c.paperDollFrame = paperDollFrame;
        c.paperDollFrame.paperDollButton = c.paperDollFrame.paperDollButton or c:CreatePaperDollButton();
        c.paperDollFrame.paperDollLabel = c.paperDollFrame.paperDollLabel or c:CreatePaperDollLabel();

        -- InitUI runs again after "/gq reset": every hook is added only once
        if not c.paperDollFrame.gqHooked then
            c.paperDollFrame.gqHooked = true;
            c.paperDollFrame:HookScript("OnShow", function()
                if GQ_OPTIONS[c.OPT_MENUOPEN] then
                    c:ToggleUI(true);
                end
                c:SetSlotInfo();
                c:SetPaperDollLabelText();
                c:SetGqUiFramePosition();

                if c:IsSwitching() or c:IsInCombat() or c:IsDead() then
                    c:LockUI();
                else
                    c:UnlockUI();
                end
            end);
            c.paperDollFrame:HookScript("OnHide", function()
                GQ_OPTIONS[c.OPT_MENUOPEN] = GqUiFrame.isOpen;
                c:CloseQuickBars();
            end);
        end

        if not c.uiHooked then
            c.uiHooked = true;

            local function ShowExtendedItemTooltip(tooltip)
                if tooltip ~= GameTooltip then
                    return;
                end

                local _, itemLink = tooltip:GetItem();
                if c:IsSecret(itemLink) then
                    itemLink = nil;
                end

                -- extend default tooltip
                if GQ_OPTIONS[c.OPT_SHOWITEMTOOLTIP] then
                    local slotId = GetPaperDollSlotId(tooltip:GetOwner());

                    if slotId then
                        -- inventory slot item tooltip
                        local spacing = AddItemSetsLine(tooltip, c:GetItemString(slotId));
                        local setName = c:LoadCurrentSetName();
                        if setName and (not c:LoadPartialOption(setName) or c:LoadSlotState(slotId, setName)) then
                            local itemString = c:LoadSlot(slotId, setName);
                            if not c:IsSetItemOnSlot(slotId, itemString) then
                                if not spacing then
                                    tooltip:AddLine(" ");
                                end
                                tooltip:AddLine(c:FormatTextWithColor(c:GetText("Expected Item:"), "ff0000") .. " " ..
                                                    (c:GetItemLink(itemString) or UNKNOWN), NORMAL_FONT_COLOR.r,
                                    NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b, true);
                            end
                        end
                    elseif itemLink then
                        -- bag/bank slot item tooltip
                        local itemString = c:GetItemString(itemLink);
                        if not c:IsEmpty(itemString) then
                            AddItemSetsLine(tooltip, itemString);
                        end
                    end
                end
            end

            c:AddItemTooltipPostCall(function(tooltip, data)
                ShowExtendedItemTooltip(tooltip);
            end);

            -- hook character slots for quickslots on empty slot
            for slotId, slotName in pairs(c:GetSlotInfo()) do
                local frame = _G["Character" .. slotName];
                if frame then
                    frame:HookScript("OnClick", function(self, button)
                        if button == "LeftButton" then
                            if self.quickbar then
                                self.quickbar:Hide();
                                self.quickbar = nil;
                            elseif slotId == INVSLOT_AMMO or c:GetItemString(slotId) == c.VALUE_NONE then
                                c:CloseQuickBars();
                                self.quickbar = c:OpenQuickBar(slotId);
                            end
                        end
                    end)
                    frame:HookScript("OnEnter", function()
                        c:HoverQuickBar(slotId);
                    end)
                end
            end
        end

        c:HookBlizzardFrameScripts();
        c:HookCharacterStatsFrameScripts();
        c:InitUiFrame();

        C_Timer.After(2, function()
            c:ToggleWatermark(GQ_OPTIONS[c.OPT_SHOW_WATERMARK]);
        end);
    end
end

function c:ToggleWatermark(value)
    if not c.watermark then
        local cmb = _G["CharacterMicroButton"];
        if not cmb then
            return;
        end

        c.watermark = CreateFrame("CheckButton", "GQ_Watermark", cmb);
        c.watermark:SetFrameStrata("MEDIUM");
        c.watermark:EnableMouse(false);
        c.watermark:SetAllPoints();

        c.watermark.fontString = c.watermark:CreateFontString("GQ_Watermark_FontString", "ARTWORK");
        c.watermark.fontString:SetFont("Fonts\\FRIZQT__.TTF", 7, "MONOCHROME")
        c.watermark.fontString:SetAllPoints();
        c.watermark.fontString:SetText("GQ");
    end

    if value then
        c.watermark:Show();
    else
        c.watermark:Hide();
    end
end

function c:HookBlizzardFrameScripts()
    local newFrameHasBeenHooked;
    for _, frameName in ipairs(blizzardFrameNames) do
        local frame = _G[frameName];
        if frame and not c.isFrameHooked[frameName] then
            frame:HookScript("OnShow", function()
                c:SetFramePositions();
            end);
            frame:HookScript("OnHide", function()
                c:SetFramePositions();
            end);
            c.isFrameHooked[frameName] = true;
            newFrameHasBeenHooked = true;
        end
    end
    if newFrameHasBeenHooked then
        c:SetFramePositions();
    end
end

-- How far the character window's mode tabs (Character / Reputation / Skills ...) stick out of its right edge, in
-- CharacterFrame units. Blizzard's side tabs do; EllesmereUI's bottom tab row (10.0.3, "Use Side Tabs" off) runs
-- under the window, as wide as the window, and adds nothing.
function c:GetCharacterTabsOverhang()
    local characterFrame = _G["CharacterFrame"];
    local tabs = characterFrame and characterFrame.ModeTabs;
    if not (tabs and tabs:IsVisible()) then
        return 0;
    end

    local frameRight = GetFrameEdge(characterFrame, "GetRight");
    if not frameRight then
        return tabs:GetWidth();
    end
    local tabsRight;
    for _, tab in ipairs(tabs.Tabs or {}) do
        local right = tab:IsShown() and GetFrameEdge(tab, "GetRight", characterFrame);
        if right and (not tabsRight or right > tabsRight) then
            tabsRight = right;
        end
    end
    -- no tab laid out yet: the tab container's own edge
    tabsRight = tabsRight or GetFrameEdge(tabs, "GetRight", characterFrame);
    if not tabsRight then
        return tabs:GetWidth();
    end
    return math.max(0, tabsRight - frameRight);
end

-- the GQ panel open in its docked spot beside the character window (not dragged elsewhere)
local function IsPanelDocked()
    return GqUiFrame:IsVisible() and not c:IsPanelPlaced();
end

-- Right edge of the character window including its side tabs and the docked GQ panel, in the units of targetFrame.
local function GetCharacterWindowRight(targetFrame)
    local right = GetFrameEdge(CharacterFrame, "GetRight", targetFrame);
    if right then
        right = right + c:GetCharacterTabsOverhang() * CharacterFrame:GetEffectiveScale()
            / targetFrame:GetEffectiveScale();
        if IsPanelDocked() then
            local gqRight = GetFrameEdge(GqUiFrame, "GetRight", targetFrame);
            if gqRight and gqRight > right then
                right = gqRight;
            end
        end
    end
    return right;
end

function c:SetFramePositions(norepeat)
    local characterFrame = _G["CharacterFrame"];
    if not (characterFrame and characterFrame:IsVisible()) or c:ReadState(InCombatLockdown) then
        return;
    end

    -- bank: moved right of the docked GQ panel (and back when the panel closes or is dragged away), only when
    -- Blizzard placed it to the right of the character window
    local bankFrame = _G["BankFrame"];
    if bankFrame and bankFrame:IsVisible() and (IsPanelDocked() or bankFrame.gqMoved) then
        local bankLeft, bankTop = GetFrameEdge(bankFrame, "GetLeft"), GetFrameEdge(bankFrame, "GetTop");
        local characterLeft = GetFrameEdge(characterFrame, "GetLeft", bankFrame);
        local xOffset = GetCharacterWindowRight(bankFrame);
        local parentTop = GetFrameEdge(UIParent, "GetTop", bankFrame);
        if bankLeft and bankTop and characterLeft and xOffset and parentTop and bankLeft > characterLeft then
            bankFrame:ClearAllPoints();
            bankFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", xOffset + FRAME_SPACING, bankTop - parentTop);
            bankFrame.gqMoved = IsPanelDocked();
        end
    end

    -- the UI panel manager anchors panels after their OnShow, so position once more on the next frame
    if not norepeat then
        C_Timer.After(0.001, function()
            c:SetFramePositions(true);
        end);
    end
end

function c:GetCharacterStatsFrameNames()
    return csFrameNames;
end

function c:HookCharacterStatsFrameScripts()
    -- hook character stats frame scripts
    for _, csFrameName in ipairs(csFrameNames) do
        local csFrame = _G[csFrameName];
        if csFrame and not c.isFrameHooked[csFrameName] then
            csFrame:HookScript("OnShow", function()
                c:SetGqUiFramePosition();
            end);
            csFrame:HookScript("OnHide", function()
                c:SetGqUiFramePosition();
            end);
            c.isFrameHooked[csFrameName] = true;
        end
    end
end

function c:CreatePaperDollButton()
    local button = CreateFrame("Button", "GQ_PaperDollButton", c.paperDollFrame, "UIPanelButtonTemplate");
    if GetPaperDollAnchor() ~= c.paperDollFrame then
        -- top right of the paper doll pane, above the right slot column and below the level strip
        button:SetPoint("TOPRIGHT", GetPaperDollAnchor(), "TOPRIGHT", -20, -38);
    else
        button:SetPoint("TOPRIGHT", c.paperDollFrame, "TOPRIGHT", -40, -45);
    end
    -- the character model scene is mouse enabled and sits above the paper doll's own level
    local itemsFrame = _G["PaperDollItemsFrame"];
    if itemsFrame then
        button:SetFrameLevel(itemsFrame:GetFrameLevel() + 1);
    end
    button:SetSize(50, 20);
    button:SetText("GQ");
    button:RegisterForClicks("LeftButtonUp");
    button:SetScript("OnClick", function()
        c:ToggleUI();
    end);
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
        GameTooltip_SetTitle(GameTooltip, "GearQuipper");
        local currentSet = c:LoadCurrentSetName();
        GameTooltip_AddNormalLine(GameTooltip,
            c:GetText("%s: %s", c:GetText("Current set"), currentSet and c:ColorizeSetName(currentSet) or UNKNOWN));
        GameTooltip:Show();
    end);
    button:SetScript("OnLeave", function()
        GameTooltip:Hide();
    end);
    c:Skin("button", button);

    return button;
end

function c:DisablePaperDollButton()
    c.paperDollFrame.paperDollButton:Disable();
end

function c:EnablePaperDollButton()
    c.paperDollFrame.paperDollButton:Enable();
end

-- Above the head slot, level with the GQ button over the other slot column: a small caption over the set name, narrow
-- enough to stay clear of the model's zoom/rotate buttons (centred at the top of the pane).
local LABEL_WIDTH = 92;
-- the caption's colour is the set's state, as in v54
local LABEL_STATE_COLORS = {
    complete = {1, 204 / 255, 0}, -- ffcc00
    incomplete = {1, 0, 0}, -- ff0000
    ignored = {105 / 255, 119 / 255, 240 / 255} -- 6977f0: manually switched items are kept
};

function c:CreatePaperDollLabel()
    local label = CreateFrame("Frame", "GQ_PaperDollLabel", c.paperDollFrame);
    local headSlot = _G["CharacterHeadSlot"];
    if headSlot then
        label:SetPoint("BOTTOMLEFT", headSlot, "TOPLEFT", 0, 2);
    else
        label:SetPoint("BOTTOMLEFT", GetPaperDollAnchor(), "TOPLEFT", 24, -58);
    end
    label:SetSize(LABEL_WIDTH, 24);
    -- like the GQ button: the model scene sits above the paper doll's own level
    local itemsFrame = _G["PaperDollItemsFrame"];
    if itemsFrame then
        label:SetFrameLevel(itemsFrame:GetFrameLevel() + 1);
    end

    label.name = label:CreateFontString(nil, "ARTWORK", "GameFontHighlight");
    label.name:SetPoint("BOTTOMLEFT");
    label.name:SetWidth(LABEL_WIDTH);
    label.name:SetJustifyH("LEFT");
    label.name:SetWordWrap(false);
    label.caption = label:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall");
    label.caption:SetPoint("BOTTOMLEFT", label.name, "TOPLEFT");
    label.caption:SetJustifyH("LEFT");
    c:Skin("font", label.caption);
    c:Skin("font", label.name);

    return label;
end

function c:SetPaperDollLabelText(setName)
    local label = c.paperDollFrame.paperDollLabel;
    if not GQ_OPTIONS[c.OPT_SHOWCURRENTSET] then
        label:Hide();
        return;
    end
    setName = setName or c:LoadCurrentSetName();
    local state = "incomplete";
    if setName then
        if c:GetTableSize(c:GetIgnoredItems()) > 0 then
            state = "ignored";
        elseif c:IsSetComplete() then
            state = "complete";
        end
    end
    label.caption:SetText(c:GetText("Current set"));
    label.caption:SetTextColor(unpack(LABEL_STATE_COLORS[state]));
    if setName then
        label.name:SetText(setName);
        local r, g, b = c:GetSetColorRGB(setName);
        if r then
            label.name:SetTextColor(r, g, b);
        else
            label.name:SetTextColor(HIGHLIGHT_FONT_COLOR:GetRGB());
        end
    else
        label.name:SetText(UNKNOWN);
        label.name:SetTextColor(DISABLED_FONT_COLOR:GetRGB());
    end
    label:Show();
end

-- GQ's open context menu and its kind ("set" / "broker"). Menu frames are pooled: the menu is forgotten as soon as
-- it closes, so a later Close never hits another menu that reuses the frame.
local contextMenu = {menu = nil, kind = nil};

function c:OpenContextMenu(kind, owner, generator)
    local menu = MenuUtil.CreateContextMenu(owner, generator);
    if menu then
        contextMenu.menu, contextMenu.kind = menu, kind;
        menu:SetClosedCallback(function()
            if contextMenu.menu == menu then
                contextMenu.menu, contextMenu.kind = nil, nil;
            end
        end);
    end
    return menu;
end

-- Closes GQ's open context menu; with a kind, only a menu of that kind.
function c:CloseContextMenu(kind)
    local menu = contextMenu.menu;
    if menu and (kind == nil or kind == contextMenu.kind) then
        contextMenu.menu, contextMenu.kind = nil, nil;
        menu:Close();
    end
end

function c:HideGqTooltips()
    for _, tt in ipairs(gqTooltips) do
        tt:Hide();
    end
end

function c:GetGqTooltip(index)
    index = index or 1;
    if not gqTooltips[index] then
        gqTooltips[index] = CreateFrame("GameTooltip", "GQ_Tooltip_" .. index, UIParent, "GameTooltipTemplate");
        gqTooltips[index]:SetToplevel(true);
    end
    return gqTooltips[index];
end

local function AddSetFromDialog(setName)
    setName = c:Trim(setName);
    if c:IsValidSetName(setName) then
        c:SaveSet(setName, false);
        c:UpdateBroker();
    else
        c:Println(c:GetText(
            "Invalid set name: \"%s\". Set names must [1] not be empty, [2] be unique (case insensitive) and [3] not contain \"$\" (reserved).",
            setName));
    end
end

function c:ShowAddSetDialog()
    StaticPopupDialogs["GQ_DIALOG_ADDSET"] = StaticPopupDialogs["GQ_DIALOG_ADDSET"] or {
        text = c:GetText("Enter a name for this set:"),
        button1 = APPLY,
        button2 = CANCEL,
        hasEditBox = true,
        maxLetters = 30,
        EditBoxOnEnterPressed = function(self)
            local parent = self:GetParent();
            AddSetFromDialog(self:GetText());
            parent:Hide();
        end,
        EditBoxOnEscapePressed = function(self)
            self:GetParent():Hide();
        end,
        OnAccept = function(self, data, data2)
            local editBox = self.GetEditBox and self:GetEditBox() or self.editBox;
            AddSetFromDialog(editBox:GetText());
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3
    };

    StaticPopup_Show("GQ_DIALOG_ADDSET");
end

function c:ShowRemoveSetDialog(setName)
    if setName then
        StaticPopupDialogs["GQ_DIALOG_REMOVESET"] = StaticPopupDialogs["GQ_DIALOG_REMOVESET"] or {
            text = c:GetText("Do you really want to remove \"%s\"?", "%s"),
            button1 = c:GetText(YES),
            button2 = c:GetText(NO),
            OnAccept = function(self, data)
                if data and tContains(c:LoadSetNames(), data) then
                    c:RemoveSet(data);
                    c:UpdateBroker();
                end
            end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
            preferredIndex = 3
        };

        local dialog = StaticPopup_Show("GQ_DIALOG_REMOVESET", setName, nil, setName);
        if dialog then
            dialog.data = setName;
        end
    end
end

-- Ticking "Action bars" on the worn set whose saved bars differ from the bars: save them or load the set's.
-- Cancel (or Escape) leaves the set without action bars.
function c:ShowActionBarsDialog(setName)
    if not setName then
        return;
    end
    StaticPopupDialogs["GQ_DIALOG_ACTIONBARS"] = StaticPopupDialogs["GQ_DIALOG_ACTIONBARS"] or {
        text = c:GetText(
            "Your action bars differ from the ones saved in \"%s\".\n\nSave: keep your current action bars in the set.\nLoad: put the set's action bars back.",
            "%s"),
        button1 = c:GetText("Save"),
        button2 = CANCEL,
        button3 = c:GetText("Load"),
        OnAccept = function(self, data)
            if data and c:LoadActionBarsOption(data) then
                c:SaveActionBars(data);
            end
        end,
        OnCancel = function(self, data)
            if data then
                c:SaveActionBarsOption(data, false);
                c:RefreshSetList(true);
            end
        end,
        OnAlt = function(self, data)
            if data and c:LoadActionBarsOption(data) and not c:IsSwitching() then
                c:ApplyActionBars(data);
            end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3
    };

    StaticPopup_Show("GQ_DIALOG_ACTIONBARS", setName, nil, setName);
end

function c:ShowResetDialog()
    StaticPopupDialogs["GQ_DIALOG_RESET"] = StaticPopupDialogs["GQ_DIALOG_RESET"] or {
        text = c:GetText("This will reset GearQuipper to defaults. All your sets will be lost.\n\nAre you sure?"),
        button1 = c:GetText("Reset"),
        button2 = c:GetText("Cancel"),
        OnAccept = function()
            GQ_OPTIONS = {};
            GQ_DATA = {};
            c:ToggleUI(false);
            c:Init();
            c:CreateDefaultSet();
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3
    };

    StaticPopup_Show("GQ_DIALOG_RESET");
end

function c:SetSlotInfo(slotId, color)
    if not slotId then
        for slotId, _ in pairs(c:GetSlotInfo()) do
            c:SetSlotInfo(slotId);
        end
        return;
    else
        local slot = _G["Character" .. c:GetSlotInfo()[slotId]];
        if not slot then
            return;
        end
        if not slot.gqTex then
            slot.slotId = slotId;
            -- unnamed: "<slot>IconTexture" is Blizzard's own icon global on the ammo slot
            slot.gqTex = slot:CreateTexture(nil, "OVERLAY");
            slot.gqTex:SetAllPoints();
        end

        if GQ_OPTIONS[c.OPT_SHOWSLOTBACKDROPS] and not color then
            local setName = c:LoadCurrentSetName();

            if c:LoadPartialOption(setName) and not c:LoadSlotState(slotId, setName) then
                color = "white";
            elseif c:IsIgnoredItem(slotId) then
                color = "blue";
            elseif c:IsSetItemOnSlot(slotId, c:LoadSlot(slotId, setName)) then
                color = "green";
            else
                color = "red";
            end
        end

        if color == "red" then
            slot.gqTex:SetColorTexture(1, 0, 0, 0.2);
        elseif color == "white" then
            slot.gqTex:SetColorTexture(1, 1, 1, 0.2);
        elseif color == "blue" then
            slot.gqTex:SetColorTexture(0, 0, 1, 0.2);
        else
            -- "green" (actually empty)
            slot.gqTex:SetColorTexture(0, 0, 0, 0);
        end
    end
end

function c:GetSlotStateBoxes()
    if not slotStateBoxes then
        slotStateBoxes = {};
        for slotId, slotName in pairs(c:GetSlotInfo()) do
            local slot = _G["Character" .. slotName];
            if slot then
                slotStateBoxes[slotId] = c:CreateSlotStateBox(slotName, slot);
            end
        end
    end
    return slotStateBoxes;
end

function c:ShowSlotStateBoxes()
    if GqUiFrame:IsVisible() and c:LoadPartialOption() then
        for slotId, checkBox in pairs(c:GetSlotStateBoxes()) do
            c:SetSlotState(slotId, c:LoadSlotState(slotId));
            checkBox:Show();
        end
    end
end

function c:HideSlotStateBoxes()
    for _, checkBox in pairs(c:GetSlotStateBoxes()) do
        checkBox:Hide();
    end
end

function c:CreateSlotStateBox(slotName, parent)
    local checkbutton = CreateFrame("CheckButton", slotName .. "StateBox", parent, "UICheckButtonTemplate");
    checkbutton:SetWidth(24);
    checkbutton:SetHeight(24);
    checkbutton:SetPoint("BOTTOMLEFT", -3, -3);
    checkbutton:RegisterForClicks("LeftButtonUp");
    checkbutton:SetScript("OnClick", function(self)
        local slotId = c:GetSlotId(slotName);
        c:SaveSlotState(slotId, self:GetChecked());
        if GqUiFrame:IsVisible() then
            c:RefreshSetList();
        end

        if not self:GetChecked() then
            c:SetSlotInfo(slotId, "white");
            return;
        elseif not c:IsSetItemOnSlot(slotId, c:LoadSlot(slotId)) then
            c:SaveSlot(slotId);
        end
        c:SetSlotInfo(slotId, "green");
    end);
    checkbutton:Hide();
    c:Skin("checkbox", checkbutton);

    return checkbutton;
end

function c:SetSlotState(slotId, value)
    c:GetSlotStateBoxes()[slotId]:SetChecked(value);
end

function c:GetSlotState(slotId)
    return c:GetSlotStateBoxes()[slotId]:GetChecked();
end

-- adds frame to result when the container slot holds no item of the set (empty slots included)
local function AddIfNotInSet(result, frame, itemStrings, bagId, slotId)
    if frame and bagId and slotId then
        local itemString = c:GetItemString(c:GetContainerItemLink(bagId, slotId));
        if c:IsEmpty(itemString) or not c:TableContains(itemStrings, itemString) then
            tinsert(result, frame);
        end
    end
end

local function GetContainersForItems(itemStrings)
    local result = {};
    if itemStrings then
        if c:IsAddonEnabled("AdiBags") then
            for slotId = 0, 255 do
                local frame = _G["AdiBagsItemButton" .. slotId];
                if frame then
                    AddIfNotInSet(result, frame, itemStrings, frame.bag, frame.slot);
                end

                if c:IsAtBank() then
                    local bankFrame = _G["AdiBagsBankItemButton" .. slotId];
                    if bankFrame then
                        AddIfNotInSet(result, bankFrame, itemStrings, bankFrame.bag, bankFrame.slot);
                    end
                end
            end
        elseif c:IsAddonEnabled("ArkInventory") then
            -- I'm just guessing here...
            for invId = 0, 5 do
                for bagId = 0, 8 do
                    for slotId = 1, MAX_ITEMS_PER_CONTAINER do
                        local frameName = "ARKINV_Frame" .. invId .. "ScrollContainerBag" .. bagId .. "Item" .. slotId;
                        local arkFrame = _G[frameName];
                        if arkFrame and arkFrame.ARK_Data then
                            AddIfNotInSet(result, arkFrame, itemStrings, arkFrame.ARK_Data.blizzard_id,
                                arkFrame.ARK_Data.slot_id);
                        end
                    end
                end
            end
        elseif c:IsAddonEnabled("TBag") and TInvItm and TInvItm[TInvFrame.playerid] then
            -- I'm just guessing here...
            for bagId = 1, 13 do
                for slotId = 1, MAX_ITEMS_PER_CONTAINER do
                    local match = false;
                    local tbagFrame = _G["TInvainerFrame" .. bagId .. "Item" .. slotId];
                    if tbagFrame then
                        if TInvItm[TInvFrame.playerid][bagId] and TInvItm[TInvFrame.playerid][bagId][slotId] and
                            TInvItm[TInvFrame.playerid][bagId][slotId]["il"] then
                            local itemName = TInvItm[TInvFrame.playerid][bagId][slotId]["in"];
                            if not itemName then
                                break
                            end
                            for _, is in ipairs(itemStrings) do
                                if not match and c:GetItemName(is) == itemName then
                                    match = true;
                                    break
                                end
                            end
                        end

                        if not match then
                            tinsert(result, tbagFrame);
                        end
                    end
                end
            end
        elseif c:IsAddonEnabled("Bagnon") then
            for bagId = 0, NUM_BAG_SLOTS do
                for slotId = 1, MAX_ITEMS_PER_CONTAINER do
                    local frameName = "ContainerFrame" .. bagId .. "Item" .. slotId;
                    if _G[frameName] and _G[frameName].info then
                        local itemString = c:GetItemString(_G[frameName].info.link);
                        if c:IsEmpty(itemString) or not c:TableContains(itemStrings, itemString) then
                            tinsert(result, _G[frameName]);
                        end
                    end
                end
            end
        else
            -- default player bags: item buttons are pooled and unnamed, each knows its bag and slot
            if ContainerFrameUtil_EnumerateContainerFrames then
                for _, containerFrame in ContainerFrameUtil_EnumerateContainerFrames() do
                    if containerFrame:IsShown() and containerFrame.EnumerateValidItems then
                        for _, itemButton in containerFrame:EnumerateValidItems() do
                            if itemButton then
                                AddIfNotInSet(result, itemButton, itemStrings, itemButton:GetBagID(),
                                    itemButton:GetID());
                            end
                        end
                    end
                end
            end

            -- default bank (tabbed, pooled item buttons)
            local bankPanel = _G["BankFrame"] and _G["BankFrame"].BankPanel;
            if bankPanel and bankPanel:IsVisible() and bankPanel.EnumerateValidItems then
                for itemButton in bankPanel:EnumerateValidItems() do
                    if itemButton.GetBankTabID and itemButton.GetContainerSlotID then
                        AddIfNotInSet(result, itemButton, itemStrings, itemButton:GetBankTabID(),
                            itemButton:GetContainerSlotID());
                    end
                end
            end
        end
    end

    return result;
end

local function ResetFrameAlpha(frameName)
    if _G[frameName] then
        _G[frameName]:SetAlpha(1);
    end
end

function c:HighlightItemsEquipped(itemStrings, setName)
    if not itemStrings then
        -- reset
        for id, name in pairs(c:GetSlotInfo()) do
            ResetFrameAlpha("Character" .. name);
        end
    else
        -- set
        for id, name in pairs(c:GetSlotInfo()) do
            local slot = _G["Character" .. name];
            if slot then
                slot:SetAlpha(0.35);
            end
        end
        for _, itemString in pairs(itemStrings) do
            local list = c:IsItemEquipped(itemString);
            if list then
                for _, slotId in ipairs(list) do
                    if not c:LoadPartialOption(setName) or c:LoadSlotState(slotId, setName) then
                        ResetFrameAlpha("Character" .. c:GetSlotInfo()[slotId]);
                    end
                end
            end
        end
    end
end

function c:HighlightItemsInBags(itemStrings)
    -- reset alpha of every frame dimmed before (pooled buttons may have been hidden or reused since)
    for frame in pairs(dimmedBagFrames) do
        frame:SetAlpha(1);
    end
    wipe(dimmedBagFrames);

    -- set alpha
    for _, frame in ipairs(GetContainersForItems(itemStrings)) do
        frame:SetAlpha(0.35);
        dimmedBagFrames[frame] = true;
    end
end
