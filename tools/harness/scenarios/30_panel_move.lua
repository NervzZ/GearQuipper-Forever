-- (ad) The player drags the GQ panel by its title bar: the drop point is kept (account-wide) relative to the
-- character window, so the panel follows the window and comes back there after the window closes and reopens;
-- dropped near its docked spot it docks again. Only the title bar drags (not the list); the client does not store
-- the position itself. While the panel is away from the window the bank is not pushed aside, and moves back
-- beside the window. Closing the window mid-drag keeps the drop point. Junk saved data docks.
local WINDOW_LEFT, WINDOW_WIDTH = 300, 631;
local DOCK_X = 40 + 2; -- right of the mock's 40 px side tabs

local function reopen(H)
    H.closeCharacterFrame();
    H.advance(0.5);
    H.openCharacterFrame();
    H.advance(0.5);
end

local function offset(H)
    local point, relativeTo, relativePoint, x, y = GqUiFrame:GetPoint(1);
    H.assertEq(GqUiFrame:GetNumPoints(), 1, "one anchor");
    H.assertTrue(point == "TOPLEFT" and relativeTo == PaperDollFrame and relativePoint == "TOPRIGHT",
        "anchored to the character window (follows it)");
    return x, y;
end

return function(H, gq)
    H.layout = true;
    H.setRect(CharacterFrame, WINDOW_LEFT, 300, WINDOW_WIDTH, 484);
    H.advance(2);
    H.openCharacterFrame();
    H.advance(0.5);
    GQ_PaperDollButton:Click("LeftButton");
    H.advance(0.5);

    H.assertTrue(GqUiFrame:IsMovable(), "panel is movable");
    H.assertTrue(H.widgetState[GqUiFrame].dontSavePosition, "the client does not store the position (GQ does)");
    local x, y = offset(H);
    H.assertTrue(x == DOCK_X and y == 0, "docked");
    H.assertEq(GQ_OPTIONS[gq.OPT_PANEL_OFFSET], nil, "nothing saved while docked");

    -- only the title bar drags
    H.assertFalse(H.drag(GqUiFrameSetList, 100, 0), "the set list does not drag the panel");
    H.assertFalse(H.drag(GqUiFrame, 100, 0), "the panel body does not drag");
    H.assertTrue(GqUiFrame_TitleBar:GetTop() == GqUiFrame:GetTop() and GqUiFrame_TitleBar:GetHeight() == 22,
        "title bar along the top");
    H.assertTrue(GqUiFrame_TitleBar:GetRight() < GqUiFrame_BtnOptions:GetLeft(), "left of the options gear");

    -- drag it away
    H.assertTrue(H.drag(GqUiFrame_TitleBar, 150, -40), "dragged by the title bar");
    x, y = offset(H);
    H.assertTrue(x == DOCK_X + 150 and y == -40, "kept where it was dropped, relative to the window");
    local saved = GQ_OPTIONS[gq.OPT_PANEL_OFFSET];
    H.assertTrue(saved and saved.x == DOCK_X + 150 and saved.y == -40, "saved (account-wide options)");
    H.assertEq(GqUiFrame:GetLeft(), WINDOW_LEFT + WINDOW_WIDTH + DOCK_X + 150, "on screen");

    -- the window moves (another panel opened): the panel follows; it comes back after closing
    H.setRect(CharacterFrame, 100, 300, WINDOW_WIDTH, 484);
    H.assertEq(GqUiFrame:GetLeft(), 100 + WINDOW_WIDTH + DOCK_X + 150, "follows the window");
    reopen(H);
    x, y = offset(H);
    H.assertTrue(x == DOCK_X + 150 and y == -40, "same place after reopening the window");
    H.setRect(CharacterFrame, WINDOW_LEFT, 300, WINDOW_WIDTH, 484);

    -- the bank is not pushed aside by a panel that is away from the window
    BankFrame:SetSize(400, 500);
    BankFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", WINDOW_LEFT + WINDOW_WIDTH + 50, -100);
    H.openBank();
    H.advance(0.5);
    H.assertEq(BankFrame:GetLeft(), WINDOW_LEFT + WINDOW_WIDTH + 50, "bank left where Blizzard put it");
    H.closeBank();
    H.advance(0.5);

    -- dropped near the docked spot: docks again
    H.drag(GqUiFrame_TitleBar, -150 + 12, 40 - 15);
    x, y = offset(H);
    H.assertTrue(x == DOCK_X and y == 0, "snapped back to the docked spot");
    H.assertEq(GQ_OPTIONS[gq.OPT_PANEL_OFFSET], nil, "docked again: nothing saved");

    -- the bank goes right of the docked panel, and back beside the window when the panel is dragged away
    BankFrame:ClearAllPoints();
    BankFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", WINDOW_LEFT + WINDOW_WIDTH + 50, -100);
    H.openBank();
    H.advance(0.5);
    H.assertEq(BankFrame:GetLeft(), GqUiFrame:GetRight() + 10, "bank right of the docked panel");
    H.drag(GqUiFrame_TitleBar, -500, -100);
    H.advance(0.5);
    H.assertEq(BankFrame:GetLeft(), WINDOW_LEFT + WINDOW_WIDTH + 40 + 10, "bank back beside the window");
    x, y = offset(H);
    H.assertTrue(x == DOCK_X - 500 and y == -100, "left of the window is fine too");
    H.closeBank();
    H.advance(0.5);

    -- the window closes mid-drag: the drop point is kept, nothing keeps moving
    H.drag(GqUiFrame_TitleBar, 60, 0, false);
    H.closeCharacterFrame();
    H.advance(0.5);
    H.assertEq(next(H.movingFrames), nil, "the move ended with the window");
    H.openCharacterFrame();
    H.advance(0.5);
    x, y = offset(H);
    H.assertTrue(x == DOCK_X - 500 + 60 and y == -100, "kept where it was when the window closed");

    -- junk in the saved variables docks
    GQ_OPTIONS[gq.OPT_PANEL_OFFSET] = {x = "far", y = 3};
    reopen(H);
    x, y = offset(H);
    H.assertTrue(x == DOCK_X and y == 0, "invalid saved position: docked");
    GQ_OPTIONS[gq.OPT_PANEL_OFFSET] = "left";
    reopen(H);
    x = offset(H);
    H.assertEq(x, DOCK_X, "a string: docked");
    H.closeCharacterFrame();
    H.advance(0.5);
end
