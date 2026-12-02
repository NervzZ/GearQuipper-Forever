-- (ac) The GQ panel docks beside the character window wherever the window's mode tabs are: right of Blizzard's side
-- tabs (the tabs themselves, not their wider container), and right against the window when EllesmereUI 10.0.3
-- ("Use Side Tabs" off) runs the tabs as a row under the window, as wide as the window. The bank moves right of the
-- open panel, and back beside the window (side tabs included) when the panel closes. Runs with the mock's layout.
local WINDOW_RIGHT = 300 + 631;

local function reopen(H)
    H.closeCharacterFrame();
    H.advance(0.5);
    H.openCharacterFrame();
    H.advance(0.5);
end

local function dockOffset(H)
    local point, relativeTo, relativePoint, x, y = GqUiFrame:GetPoint(1);
    H.assertTrue(point == "TOPLEFT" and relativeTo == PaperDollFrame and relativePoint == "TOPRIGHT",
        "docked to the paper doll's right edge");
    H.assertEq(y, 0, "level with the window's top");
    return x;
end

-- EllesmereUI's BuildBottomModeTabs: the container under the window (12 px inset), the tabs in a row inside it
local function bottomTabs()
    local tabs = CharacterFrame.ModeTabs;
    tabs:ClearAllPoints();
    tabs:SetPoint("TOPLEFT", CharacterFrame, "BOTTOMLEFT", 12, 0);
    tabs:SetPoint("TOPRIGHT", CharacterFrame, "BOTTOMRIGHT", -12, 0);
    tabs:SetHeight(30);
    local x = 0;
    for _, tab in ipairs(tabs.Tabs) do
        tab:ClearAllPoints();
        tab:SetPoint("TOPLEFT", tabs, "TOPLEFT", x, 0);
        tab:SetSize(90, 30);
        x = x + 91;
    end
end

return function(H, gq)
    H.layout = true;
    H.setRect(CharacterFrame, 300, 300, 631, 484);
    BankFrame:SetSize(400, 500);
    BankFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", WINDOW_RIGHT + 50, -100);
    H.advance(2);

    -- Blizzard's side tabs: 40 px tabs in a 64 px container
    H.openCharacterFrame();
    H.advance(0.5);
    GQ_PaperDollButton:Click("LeftButton");
    H.advance(0.5);
    H.assertTrue(GqUiFrame:IsVisible(), "panel open");
    H.assertEq(dockOffset(H), 40 + 2, "right of Blizzard's side tabs");
    H.assertEq(GqUiFrame:GetLeft(), WINDOW_RIGHT + 42, "panel's left edge on screen");

    H.openBank();
    H.advance(0.5);
    H.assertEq(BankFrame:GetLeft(), GqUiFrame:GetRight() + 10, "bank right of the open panel");
    GqUiFrame.CloseButton:Click("LeftButton");
    H.advance(0.5);
    H.assertEq(BankFrame:GetLeft(), WINDOW_RIGHT + 40 + 10, "bank back beside the window's side tabs");
    H.closeBank();
    H.advance(0.5);

    -- EllesmereUI's bottom tab row
    bottomTabs();
    GQ_PaperDollButton:Click("LeftButton");
    H.advance(0.5);
    H.assertEq(dockOffset(H), 2, "right against the window: the bottom row adds nothing");
    H.assertEq(GqUiFrame:GetLeft(), WINDOW_RIGHT + 2, "panel's left edge on screen");
    reopen(H);
    H.assertEq(dockOffset(H), 2, "same after reopening the window");

    BankFrame:ClearAllPoints();
    BankFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", WINDOW_RIGHT + 50, -100);
    H.openBank();
    H.advance(0.5);
    H.assertEq(BankFrame:GetLeft(), GqUiFrame:GetRight() + 10, "bank right of the open panel");
    GqUiFrame.CloseButton:Click("LeftButton");
    H.advance(0.5);
    H.assertEq(BankFrame:GetLeft(), WINDOW_RIGHT + 10, "bank back beside the window, nothing added for the tabs");
    H.closeBank();
    H.closeCharacterFrame();
    H.advance(0.5);
end
