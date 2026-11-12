-- Privacy Veil for World of Warcraft Wrath of the Lich King 3.3.5a
-- Full-screen privacy overlay with its own configuration GUI and a fully stateful clickable decoy workspace.

local ADDON_NAME = "PrivacyVeil";
local PV = {};
PrivacyVeil = PV;

BINDING_HEADER_PRIVACYVEIL = "Privacy Veil";
BINDING_NAME_PRIVACYVEIL_TOGGLE = "Toggle overlay";

local BUILD_VERSION = "1.10.001";

local DEFAULTS = {
    showMinimap = true,
    minimapAngle = 225,
    overlayText = "Northstar Operations Workspace",
    opacity = 0.86,
    panelOpacity = 1.00,
    coverEdges = false,
    color = { r = 0.01, g = 0.01, b = 0.01 },
    style = "decoy",
    blockMouse = true,
    escapeCloses = true,
    muteSound = false,
    emergencyKey = "CTRL-1",
    bindOnFirstLoad = true,
    bindingInitialized = false,
    fakeTab = "Home",
    fakeCategory = "Dashboard",
    fakeCategories = {},
    fakeStates = {},
    configPage = "General",
    dbVersion = BUILD_VERSION,
};

local function CopyDefaults(src, dst)
    if type(dst) ~= "table" then dst = {}; end
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {}; end
            CopyDefaults(v, dst[k]);
        elseif dst[k] == nil then
            dst[k] = v;
        end
    end
    return dst;
end

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffPrivacyVeil:|r "..tostring(msg));
end

local function Clamp(value, minValue, maxValue, fallback)
    value = tonumber(value);
    if not value then value = fallback; end
    if value < minValue then value = minValue; end
    if value > maxValue then value = maxValue; end
    return value;
end

local function FormatNumber(value)
    value = tonumber(value) or 0;
    return string.format("%.2f", value);
end

local function Atan2(y, x)
    if math.atan2 then return math.atan2(y, x); end
    if x > 0 then return math.atan(y / x); end
    if x < 0 and y >= 0 then return math.atan(y / x) + math.pi; end
    if x < 0 and y < 0 then return math.atan(y / x) - math.pi; end
    if x == 0 and y > 0 then return math.pi / 2; end
    if x == 0 and y < 0 then return -math.pi / 2; end
    return 0;
end

local function SetSolidBackground(frame, alpha, r, g, b)
    if not frame then return; end
    if not frame.__pvSolidBg then
        frame.__pvSolidBg = frame:CreateTexture(nil, "BACKGROUND");
        frame.__pvSolidBg:SetAllPoints(frame);
    end
    frame.__pvSolidBg:SetTexture(r or 0, g or 0, b or 0, alpha or 1);
end

local function RaiseChildFrame(frame, parent, offset)
    if not frame then return; end
    local level = 1;
    if parent and parent.GetFrameLevel then level = parent:GetFrameLevel() or 1; end
    if frame.SetFrameLevel then frame:SetFrameLevel(level + (offset or 10)); end
end

local function MakeBackdrop(frame, alpha, r, g, b)
    alpha = alpha or 0.95;
    r = r or 0; g = g or 0; b = b or 0;
    if PV and PV.__pvBuildingFake and PV.GetDB then
        alpha = PV:GetDB().panelOpacity or alpha;
    end
    SetSolidBackground(frame, alpha, r, g, b);
    frame:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    });
    -- The solid texture owns the fill alpha. Keep the backdrop fill transparent so opacity is not applied twice.
    frame:SetBackdropColor(r, g, b, 0);
    frame:SetBackdropBorderColor(0.36, 0.36, 0.36, 1);
    if PV and PV.__pvBuildingFake and PV.RegisterOpacityFrame then
        PV:RegisterOpacityFrame(frame, r, g, b);
    end
end

local function MakeFlatBackdrop(frame, alpha, r, g, b)
    alpha = alpha or 1;
    r = r or 0; g = g or 0; b = b or 0;
    SetSolidBackground(frame, alpha, r, g, b);
    frame:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background" });
    frame:SetBackdropColor(r, g, b, 0);
end

local function MakeLabel(parent, text, x, y, template, width, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontNormalSmall");
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y);
    if width then
        fs:SetWidth(width);
        fs:SetJustifyH(justify or "LEFT");
    end
    fs:SetText(text or "");
    return fs;
end

local function MakePanel(parent, title, x, y, w, h, alpha)
    local f = CreateFrame("Frame", nil, parent);
    RaiseChildFrame(f, parent, 2);
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y);
    f:SetWidth(w);
    f:SetHeight(h);
    MakeBackdrop(f, alpha or 0.98);
    if title and title ~= "" then
        local t = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall");
        t:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -8);
        t:SetText(title);
    end
    return f;
end

local function SetButtonText(button, text)
    if button and button.SetText then button:SetText(text or ""); end
end

local function StyleNeutralButton(button, text, tone)
    local bg = button:CreateTexture(nil, "BACKGROUND");
    bg:SetAllPoints(button);
    button.__pvButtonBg = bg;
    local stripe = button:CreateTexture(nil, "BORDER");
    stripe:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0);
    stripe:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0);
    stripe:SetWidth(3);
    button.__pvButtonStripe = stripe;
    local label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall");
    label:SetPoint("CENTER", button, "CENTER", 0, 0);
    label:SetText(text or "Button");
    label:SetTextColor(0.87, 0.91, 0.94);
    button.__pvButtonLabel = label;
    button.__pvButtonTone = tone or "normal";
    local function paint(self, hover)
        local colors = {
            normal = hover and {0.14, 0.20, 0.25} or {0.075, 0.095, 0.12},
            positive = hover and {0.10, 0.30, 0.23} or {0.065, 0.19, 0.15},
            accent = hover and {0.10, 0.32, 0.37} or {0.075, 0.22, 0.27},
        };
        local c = colors[self.__pvButtonTone] or colors.normal;
        self.__pvButtonBg:SetTexture(c[1], c[2], c[3], 1);
        local sc = self.__pvButtonTone == "positive" and {0.36, 0.78, 0.59} or {0.24, 0.60, 0.64};
        if hover then sc = {0.40, 0.82, 0.77}; end
        self.__pvButtonStripe:SetTexture(sc[1], sc[2], sc[3], 1);
    end
    button.SetText = function(self, value) if self.__pvButtonLabel then self.__pvButtonLabel:SetText(value or ""); end end;
    button.GetText = function(self) return self.__pvButtonLabel and self.__pvButtonLabel:GetText() or ""; end;
    button:SetScript("OnEnter", function(self) paint(self, true); end);
    button:SetScript("OnLeave", function(self) paint(self, false); end);
    paint(button, false);
end

local function MakeRealButton(parent, text, x, y, w, h, handler)
    local b = CreateFrame("Button", nil, parent);
    RaiseChildFrame(b, parent, 20);
    b:EnableMouse(true);
    b:RegisterForClicks("AnyUp");
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y);
    b:SetWidth(w or 96);
    b:SetHeight(h or 22);
    StyleNeutralButton(b, text or "Button", "normal");
    b:SetScript("OnClick", handler);
    return b;
end

local function MakeFakeButton(parent, text, x, y, w, h, handler)
    local b = CreateFrame("Button", nil, parent);
    RaiseChildFrame(b, parent, 20);
    b:EnableMouse(true);
    b:RegisterForClicks("AnyUp");
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y);
    b:SetWidth(w or 96);
    b:SetHeight(h or 22);
    b.__pvOriginalText = text or "Option";
    StyleNeutralButton(b, b.__pvOriginalText, "normal");
    local baseKey = tostring(b.__pvOriginalText).."@"..tostring(x)..":"..tostring(y)..":"..tostring(w or 96);
    b.__pvPersistFakeState = PV and PV.__pvFakeContext and true or false;
    b.__pvKey = (b.__pvPersistFakeState and PV.ScopeFakeKey) and PV:ScopeFakeKey(baseKey) or baseKey;
    if b.__pvPersistFakeState and PV and PV.GetFakeButtonText then b:SetText(PV:GetFakeButtonText(b.__pvKey, b.__pvOriginalText)); else b:SetText(b.__pvOriginalText); end
    b:SetScript("OnClick", function(self)
        if handler then handler(self); return; end
        if self.__pvPersistFakeState and PV and PV.AdvanceFakeButton then
            PV:AdvanceFakeButton(self.__pvKey, self.__pvOriginalText);
            self:SetText(PV:GetFakeButtonText(self.__pvKey, self.__pvOriginalText));
        else
            self.__pvTransientState = not self.__pvTransientState;
            self:SetText(self.__pvTransientState and "Queued" or self.__pvOriginalText);
            if PV and PV.SetFakeStatus then PV:SetFakeStatus(self.__pvOriginalText.." toggled."); end
        end
    end);
    return b;
end

local function MakeFakeCheck(parent, text, x, y, checked, color, handler)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate");
    RaiseChildFrame(cb, parent, 20);
    cb:EnableMouse(true);
    cb:RegisterForClicks("AnyUp");
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y);
    cb.__pvText = text or "Option";
    local baseKey = tostring(cb.__pvText).."@"..tostring(x)..":"..tostring(y);
    cb.__pvPersistFakeState = PV and PV.__pvFakeContext and true or false;
    cb.__pvKey = (cb.__pvPersistFakeState and PV.ScopeFakeKey) and PV:ScopeFakeKey(baseKey) or baseKey;
    if cb.__pvPersistFakeState and PV and PV.GetFakeCheckValue then cb:SetChecked(PV:GetFakeCheckValue(cb.__pvKey, checked)); else cb:SetChecked(checked and true or false); end
    cb:SetWidth(22);
    cb:SetHeight(22);
    cb.text = cb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall");
    cb.text:SetPoint("LEFT", cb, "RIGHT", 2, 0);
    cb.text:SetText(cb.__pvText);
    if color then cb.text:SetTextColor(color.r, color.g, color.b); end
    cb:SetScript("OnClick", function(self)
        if self.__pvPersistFakeState and PV and PV.SetFakeCheckValue then PV:SetFakeCheckValue(self.__pvKey, self:GetChecked()); end
        if handler then handler(self); end
        if PV and PV.SetFakeStatus then
            PV:SetFakeStatus((self.__pvText ~= "" and self.__pvText or "Matrix value")..(self:GetChecked() and " enabled." or " disabled."));
        end
    end);
    return cb;
end

local function MakeCustomEditBox(parent, text, x, y, w, h, numeric, onEnter)
    local holder = CreateFrame("Frame", nil, parent);
    RaiseChildFrame(holder, parent, 18);
    holder:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y);
    holder:SetWidth(w or 160);
    holder:SetHeight(h or 22);
    MakeBackdrop(holder, 0.96, 0.015, 0.015, 0.015);

    local eb = CreateFrame("EditBox", nil, holder);
    RaiseChildFrame(eb, holder, 5);
    eb:EnableMouse(true);
    eb:SetPoint("TOPLEFT", holder, "TOPLEFT", 8, -3);
    eb:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -8, 3);
    eb:SetAutoFocus(false);
    eb:SetFontObject(ChatFontNormal or GameFontHighlightSmall);
    if eb.SetTextInsets then eb:SetTextInsets(0, 0, 0, 0); end
    if eb.SetNumeric then eb:SetNumeric(numeric and true or false); end

    local stateKey = nil;
    if PV and PV.__pvFakeContext and PV.ScopeFakeKey then
        stateKey = PV:ScopeFakeKey("edit@"..tostring(x)..":"..tostring(y)..":"..tostring(w or 160));
        local states = PV:GetFakeStates();
        if states["edit:"..stateKey] ~= nil then text = states["edit:"..stateKey]; end
    end
    eb:SetText(text or "");
    eb:SetCursorPosition(0);
    eb.__pvStateKey = stateKey;
    if stateKey then
        eb:SetScript("OnTextChanged", function(self)
            local states = PV:GetFakeStates();
            states["edit:"..self.__pvStateKey] = self:GetText();
        end);
    end
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus(); end);
    eb:SetScript("OnEnterPressed", function(self)
        self:ClearFocus();
        if onEnter then onEnter(self); end
    end);
    eb.holder = holder;
    return eb;
end

local sliderCounter = 0;
local function MakeSlider(parent, label, x, y, minValue, maxValue, step, value, onValueChanged)
    sliderCounter = sliderCounter + 1;
    local s = CreateFrame("Slider", "PrivacyVeilSlider"..sliderCounter, parent, "OptionsSliderTemplate");
    RaiseChildFrame(s, parent, 20);
    s:EnableMouse(true);
    s:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y);
    s:SetWidth(180);
    s:SetMinMaxValues(minValue, maxValue);
    s:SetValueStep(step);

    local stateKey = nil;
    if PV and PV.__pvFakeContext and PV.ScopeFakeKey then
        stateKey = PV:ScopeFakeKey("slider:"..tostring(label).."@"..tostring(x)..":"..tostring(y));
        local states = PV:GetFakeStates();
        local stored = tonumber(states[stateKey]);
        if stored ~= nil then value = Clamp(stored, minValue, maxValue, value); end
    end
    s.__pvStateKey = stateKey;
    s:SetValue(value);
    getglobal(s:GetName().."Low"):SetText(tostring(minValue));
    getglobal(s:GetName().."High"):SetText(tostring(maxValue));
    getglobal(s:GetName().."Text"):SetText(label..": "..FormatNumber(value));
    s:SetScript("OnValueChanged", function(self, val)
        val = Clamp(val, minValue, maxValue, value);
        getglobal(self:GetName().."Text"):SetText(label..": "..FormatNumber(val));
        if self.__pvStateKey then PV:GetFakeStates()[self.__pvStateKey] = val; end
        if onValueChanged then onValueChanged(val); end
    end);
    return s;
end

function PV:GetDB()
    local oldVersion = nil;
    if type(PrivacyVeilDB) == "table" then oldVersion = PrivacyVeilDB.dbVersion; end
    PrivacyVeilDB = CopyDefaults(DEFAULTS, PrivacyVeilDB or {});
    local db = PrivacyVeilDB;
    if oldVersion ~= BUILD_VERSION then
        -- Keep old user choices intact across releases. Only fill missing fields and perform migrations that are unambiguous.
        if db.overlayText == "WorkDesk Control" then db.overlayText = DEFAULTS.overlayText; end
        if oldVersion == nil and tonumber(db.opacity) == 0.97 then db.opacity = DEFAULTS.opacity; end
        if db.panelOpacity == nil then db.panelOpacity = DEFAULTS.panelOpacity; end
        if db.coverEdges == nil then db.coverEdges = DEFAULTS.coverEdges; end
        if type(db.fakeStates) ~= "table" then db.fakeStates = {}; end
        db.dbVersion = BUILD_VERSION;
    end
    return db;
end

function PV:ScopeFakeKey(baseKey)
    if self.__pvFakeContext and self.__pvFakeContext ~= "" then
        return self.__pvFakeContext..":"..tostring(baseKey);
    end
    return tostring(baseKey);
end

function PV:RegisterOpacityFrame(frame, r, g, b)
    if not frame then return; end
    if not self.opacityFrames then self.opacityFrames = {}; end
    if not frame.__pvOpacityRegistered then
        table.insert(self.opacityFrames, frame);
        frame.__pvOpacityRegistered = true;
    end
    frame.__pvOpacityR = r or 0;
    frame.__pvOpacityG = g or 0;
    frame.__pvOpacityB = b or 0;
end

function PV:UpdatePanelOpacity()
    local db = self:GetDB();
    local alpha = Clamp(db.panelOpacity, 0, 1, DEFAULTS.panelOpacity);
    for _, frame in ipairs(self.opacityFrames or {}) do
        if frame and frame.__pvSolidBg then
            SetSolidBackground(frame, alpha, frame.__pvOpacityR or 0, frame.__pvOpacityG or 0, frame.__pvOpacityB or 0);
        end
    end
end

function PV:UpdateSolidCover()
    if not self.overlay or not self.overlay.solidCover then return; end
    local db = self:GetDB();
    if db.coverEdges then
        self.overlay.solidCover:SetTexture(0, 0, 0, 1);
        self.overlay.solidCover:Show();
    else
        self.overlay.solidCover:Hide();
    end
end

function PV:SetBackgroundColor()
    if not self.overlay or not self.overlay.bg then return; end
    local db = self:GetDB();
    local c = db.color or DEFAULTS.color;
    self.overlay.bg:SetTexture(c.r or 0, c.g or 0, c.b or 0, db.opacity or DEFAULTS.opacity);
    self:UpdateSolidCover();
end

function PV:ClearUISpecialFrame()
    if not UISpecialFrames then return; end
    for i = #UISpecialFrames, 1, -1 do
        if UISpecialFrames[i] == "PrivacyVeilOverlay" then
            table.remove(UISpecialFrames, i);
        end
    end
end

function PV:UpdateEscapeRegistration()
    local db = self:GetDB();
    self:ClearUISpecialFrame();
    if db.escapeCloses and UISpecialFrames then
        table.insert(UISpecialFrames, "PrivacyVeilOverlay");
    end
end

function PV:MuteSound()
    local db = self:GetDB();
    if not db.muteSound or self.soundMuted then return; end
    local ok, old = pcall(GetCVar, "Sound_EnableAllSound");
    if ok then self.oldSoundEnableAllSound = old; end
    pcall(SetCVar, "Sound_EnableAllSound", "0");
    self.soundMuted = true;
end

function PV:RestoreSound()
    if not self.soundMuted then return; end
    pcall(SetCVar, "Sound_EnableAllSound", self.oldSoundEnableAllSound or "1");
    self.soundMuted = nil;
end

function PV:UpdateSoundState()
    local db = self:GetDB();
    if self.overlay and self.overlay:IsShown() and db.muteSound then
        self:MuteSound();
    else
        self:RestoreSound();
    end
end

function PV:UpdateMouseBlocking()
    local db = self:GetDB();
    local block = db.blockMouse and true or false;
    if self.overlay then self.overlay:EnableMouse(block); end
    if self.decoyShell then self.decoyShell:EnableMouse(block); end
    if self.simpleFrame then self.simpleFrame:EnableMouse(block); end
    if self.logFrame then self.logFrame:EnableMouse(block); end
end

function PV:UpdateDecoyGeometry()
    if not self.overlay then return; end
    local db = self:GetDB();
    local pw = self.overlay:GetWidth() or UIParent:GetWidth() or 1280;
    local ph = self.overlay:GetHeight() or UIParent:GetHeight() or 768;

    local function fit(frame, margin, minW, minH)
        if not frame then return; end
        local usableW = math.max(1, pw - margin * 2);
        local usableH = math.max(1, ph - margin * 2);
        local scale = math.min(usableW / minW, usableH / minH);
        if scale <= 0 then scale = 1; end
        frame:ClearAllPoints();
        frame:SetScale(scale);
        -- Keep the internal 1280x760 design grid stable and scale the whole
        -- workspace to the available display area. Expanding logical width
        -- here would leave the fixed-width navigation clustered on the left.
        frame:SetWidth(minW);
        frame:SetHeight(minH);
        frame:SetPoint("CENTER", self.overlay, "CENTER", 0, 0);
    end

    fit(self.decoyShell, db.coverEdges and 0 or 8, 1280, 760);
    fit(self.logFrame, 10, 1280, 760);
end

function PV:SetFakeStatus(text)
    if self.fakeStatus then
        self.fakeStatus:SetText(text or "Ready.");
    end
end

function PV:GetFakeStates()
    local db = self:GetDB();
    if type(db.fakeStates) ~= "table" then db.fakeStates = {}; end
    return db.fakeStates;
end

function PV:GetFakeButtonText(key, original)
    local states = self:GetFakeStates();
    local state = tonumber(states["btn:"..tostring(key)] or 0) or 0;
    original = original or "Option";
    if state == 0 then return original; end
    if original == "Auto" then return state == 1 and "Forced" or "Off"; end
    if original == "Apply" then return state == 1 and "Applied" or "Queued"; end
    if original == "Export" then return state == 1 and "Copied" or "Ready"; end
    if original == "Test" then return state == 1 and "Passed" or "Review"; end
    if original == "Copy" then return state == 1 and "Copied" or "Ready"; end
    if original == "Ready" or original == "Queued" or original == "Pending" or original == "OK" then
        return state == 1 and "Queued" or "Done";
    end
    if original == "Clean" or original == "Info" or original == "Warn" then
        return state == 1 and "Review" or "Clear";
    end
    if original == "Snapshot" then return state == 1 and "Saved" or "Ready"; end
    if original == "Commit" then return state == 1 and "Committed" or "Queued"; end
    if original == "Refresh" then return state == 1 and "Done" or "Queued"; end
    if original == "Preview" then return state == 1 and "Opened" or "Ready"; end
    return state == 1 and "Queued" or "Done";
end

function PV:AdvanceFakeButton(key, original)
    local states = self:GetFakeStates();
    local storeKey = "btn:"..tostring(key);
    states[storeKey] = ((tonumber(states[storeKey] or 0) or 0) + 1) % 3;
    self:SetFakeStatus(tostring(original or "Option").." changed to "..self:GetFakeButtonText(key, original)..".");
end

function PV:GetFakeCheckValue(key, fallback)
    local states = self:GetFakeStates();
    local v = states["chk:"..tostring(key)];
    if v == nil then return fallback and true or false; end
    return v and true or false;
end

function PV:SetFakeCheckValue(key, value)
    local states = self:GetFakeStates();
    states["chk:"..tostring(key)] = value and true or false;
end

function PV:ClearDecoyContent()
    if self.decoyContent then self.decoyContent:Hide(); end
end

local PV_WORKSPACE_TABS = {
    { name = "Home", categories = { "Dashboard", "My Work", "Alerts", "Activity", "Metrics", "Quick Access" } },
    { name = "Mail", categories = { "Inbox", "Sent Items", "Drafts", "Follow-up", "Shared Mail", "Rules" } },
    { name = "Documents", categories = { "Recent Files", "Drafts", "Templates", "Review Queue", "Shared Library", "Version History" } },
    { name = "Calendar", categories = { "Week View", "Meetings", "Deadlines", "Reminders", "Availability", "Time Off" } },
    { name = "Projects", categories = { "Portfolio", "Active Work", "Reviews", "Milestones", "Backlog", "Completed" } },
    { name = "Data", categories = { "Overview", "Tables", "Imports", "Validation", "Reconciliation", "Exports" } },
    { name = "Operations", categories = { "Service Status", "Endpoints", "Connections", "Scheduled Tasks", "Access Review", "Incident Notes" } },
    { name = "Design", categories = { "Workspace", "Brand Palette", "Typography", "Layout Grid", "Components", "Export Preview" } },
    { name = "Automation", categories = { "Workflows", "Triggers", "Conditions", "Run History", "Schedules", "Retry Rules" } },
    { name = "Reports", categories = { "Executive Summary", "Finance", "Capacity", "Quality", "Trends", "Saved Reports" } },
    { name = "Archive", categories = { "File Browser", "Snapshots", "Retention", "Restore Queue", "Audit Trail", "Cleanup" } },
};

local PV_WORKSPACE_COLORS = {
    {0.36, 0.76, 0.82}, {0.42, 0.78, 0.65}, {0.67, 0.75, 0.84},
    {0.73, 0.70, 0.53}, {0.50, 0.74, 0.76}, {0.62, 0.69, 0.78},
};

local function WSLabel(parent, text, x, y, width, template, color, justify)
    local fs = MakeLabel(parent, text or "", x, y, template or "GameFontNormalSmall", width, justify or "LEFT");
    color = color or {0.80, 0.85, 0.90};
    fs:SetTextColor(color[1], color[2], color[3]);
    return fs;
end

local function WSPanel(parent, title, x, y, w, h, fill)
    local f = CreateFrame("Frame", nil, parent);
    RaiseChildFrame(f, parent, 2);
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y);
    f:SetWidth(w); f:SetHeight(h);
    fill = fill or {0.035, 0.047, 0.061};
    SetSolidBackground(f, PV:GetDB().panelOpacity or 1, fill[1], fill[2], fill[3]);
    PV:RegisterOpacityFrame(f, fill[1], fill[2], fill[3]);
    local edge = {0.14, 0.19, 0.24};
    local top = f:CreateTexture(nil, "BORDER"); top:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0); top:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0); top:SetHeight(1); top:SetTexture(edge[1], edge[2], edge[3], 1);
    local bottom = f:CreateTexture(nil, "BORDER"); bottom:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0); bottom:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0); bottom:SetHeight(1); bottom:SetTexture(edge[1], edge[2], edge[3], 1);
    local left = f:CreateTexture(nil, "BORDER"); left:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0); left:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0); left:SetWidth(1); left:SetTexture(edge[1], edge[2], edge[3], 1);
    local right = f:CreateTexture(nil, "BORDER"); right:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0); right:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0); right:SetWidth(1); right:SetTexture(edge[1], edge[2], edge[3], 1);
    if title and title ~= "" then
        f.__pvTitle = WSLabel(f, title, 12, -9, w - 24, "GameFontNormalSmall", {0.54, 0.69, 0.79});
    end
    return f;
end

local function WSButton(parent, text, x, y, w, h, handler, tone)
    local b = CreateFrame("Button", nil, parent);
    RaiseChildFrame(b, parent, 20);
    b:EnableMouse(true); b:RegisterForClicks("AnyUp");
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y);
    b:SetWidth(w or 100); b:SetHeight(h or 24);
    b.__pvTone = tone or "normal";
    b.__pvBaseText = text or "Open";
    local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(b); b.__pvBg = bg;
    local stripe = b:CreateTexture(nil, "BORDER"); stripe:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0); stripe:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0); stripe:SetWidth(3); b.__pvStripe = stripe;
    local label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); label:SetPoint("LEFT", b, "LEFT", 9, 0); label:SetPoint("RIGHT", b, "RIGHT", -5, 0); label:SetJustifyH("LEFT"); label:SetText(text or "Open"); label:SetTextColor(0.86, 0.90, 0.94); b.__pvLabel = label;
    local function paint(self, hover)
        local colors = {
            normal = hover and {0.13, 0.19, 0.24} or {0.075, 0.095, 0.12},
            accent = hover and {0.10, 0.32, 0.37} or {0.075, 0.22, 0.27},
            positive = hover and {0.10, 0.30, 0.23} or {0.065, 0.19, 0.15},
            warm = hover and {0.29, 0.25, 0.16} or {0.19, 0.17, 0.12},
            active = hover and {0.11, 0.31, 0.36} or {0.085, 0.24, 0.29},
        };
        local c = colors[self.__pvActive and "active" or self.__pvTone] or colors.normal;
        self.__pvBg:SetTexture(c[1], c[2], c[3], 1);
        local sc = self.__pvActive and {0.28, 0.78, 0.72} or (self.__pvTone == "positive" and {0.36, 0.78, 0.59} or {0.17, 0.26, 0.32});
        if hover then sc = {0.40, 0.82, 0.77}; end
        self.__pvStripe:SetTexture(sc[1], sc[2], sc[3], 1);
        self.__pvLabel:SetTextColor(self.__pvActive and 0.96 or 0.86, self.__pvActive and 0.99 or 0.90, self.__pvActive and 0.98 or 0.94);
    end
    b.SetWorkspaceText = function(self, value) self.__pvBaseText = tostring(value or ""); self.__pvLabel:SetText(self.__pvBaseText); end;
    b.SetWorkspaceActive = function(self, active) self.__pvActive = active and true or false; paint(self, false); end;
    b.SetWorkspaceTone = function(self, value) self.__pvTone = value or "normal"; paint(self, false); end;
    b:SetScript("OnEnter", function(self) paint(self, true); end);
    b:SetScript("OnLeave", function(self) paint(self, false); end);
    b:SetScript("OnClick", function(self) if handler then handler(self); else PV:SetFakeStatus((self.__pvBaseText or "Action").." updated."); end end);
    paint(b, false);
    return b;
end

local function WSField(parent, screen, tabName, id, defaultValue, x, y, w, h, multiline, numeric)
    local holder = CreateFrame("Frame", nil, parent);
    RaiseChildFrame(holder, parent, 8);
    holder:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y); holder:SetWidth(w or 160); holder:SetHeight(h or 22);
    local bg = holder:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(holder); bg:SetTexture(0.018, 0.027, 0.037, 1); holder.__pvSolidBg = bg;
    local edge = holder:CreateTexture(nil, "BORDER"); edge:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0); edge:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 0, 0); edge:SetTexture(0.12, 0.17, 0.21, 0.65);
    local eb = CreateFrame("EditBox", nil, holder);
    RaiseChildFrame(eb, holder, 4); eb:EnableMouse(true); eb:SetAutoFocus(false);
    eb:SetPoint("TOPLEFT", holder, "TOPLEFT", 7, -4); eb:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -7, 4);
    eb:SetFontObject(ChatFontNormal or GameFontHighlightSmall); eb:SetTextColor(0.86, 0.90, 0.93, 1);
    if eb.SetTextInsets then eb:SetTextInsets(0, 0, 0, 0); end
    if eb.SetNumeric then eb:SetNumeric(numeric and true or false); end
    if multiline and eb.SetMultiLine then eb:SetMultiLine(true); end
    eb.__pvWorkspaceTab = tabName; eb.__pvWorkspaceId = id; eb.__pvWorkspaceDefault = defaultValue;
    local function refresh()
        local value = PV:GetWorkspaceState(tabName, id, defaultValue);
        eb.__pvLoading = true; eb:SetText(tostring(value or "")); eb:SetCursorPosition(0); eb.__pvLoading = nil;
    end
    eb:SetScript("OnTextChanged", function(self)
        if not self.__pvLoading then PV:SetWorkspaceState(self.__pvWorkspaceTab, self.__pvWorkspaceId, self:GetText()); end
    end);
    eb:SetScript("OnEnterPressed", function(self) self:ClearFocus(); PV:SetFakeStatus("Draft value saved locally."); end);
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus(); end);
    if screen and screen.__pvRefreshers then table.insert(screen.__pvRefreshers, refresh); end
    refresh();
    eb.holder = holder;
    return eb;
end

local function WSCheck(parent, screen, tabName, id, text, defaultValue, x, y, width)
    local b = CreateFrame("Button", nil, parent);
    RaiseChildFrame(b, parent, 15); b:EnableMouse(true); b:RegisterForClicks("AnyUp");
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y); b:SetWidth(width or 180); b:SetHeight(24);
    local square = b:CreateTexture(nil, "BACKGROUND"); square:SetPoint("LEFT", b, "LEFT", 0, 0); square:SetWidth(17); square:SetHeight(17); b.__pvSquare = square;
    local mark = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); mark:SetPoint("CENTER", square, "CENTER", 0, 0); mark:SetText("x"); mark:SetTextColor(0.44, 0.87, 0.68); b.__pvMark = mark;
    local label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); label:SetPoint("LEFT", square, "RIGHT", 7, 0); label:SetPoint("RIGHT", b, "RIGHT", -2, 0); label:SetJustifyH("LEFT"); label:SetText(text or "Option"); label:SetTextColor(0.78, 0.84, 0.89); b.__pvText = label;
    b.__pvWorkspaceTab = tabName; b.__pvWorkspaceId = id; b.__pvWorkspaceDefault = defaultValue;
    local function update()
        local value = PV:GetWorkspaceState(tabName, id, defaultValue) and true or false;
        square:SetTexture(value and 0.075 or 0.025, value and 0.24 or 0.035, value and 0.18 or 0.045, 1);
        mark:SetText(value and "x" or ""); label:SetTextColor(value and 0.88 or 0.72, value and 0.94 or 0.78, value and 0.91 or 0.83);
    end
    b:SetScript("OnEnter", function() label:SetTextColor(0.95, 0.98, 0.99); end);
    b:SetScript("OnLeave", function() update(); end);
    b:SetScript("OnClick", function(self)
        local value = not (PV:GetWorkspaceState(tabName, id, defaultValue) and true or false);
        PV:SetWorkspaceState(tabName, id, value); update();
        PV:SetFakeStatus((text or "Option")..(value and " enabled." or " disabled."));
    end);
    if screen and screen.__pvRefreshers then table.insert(screen.__pvRefreshers, update); end
    update();
    return b;
end

local function WSSlider(parent, screen, tabName, id, text, minValue, maxValue, step, defaultValue, x, y, width)
    width = width or 160;
    local title = WSLabel(parent, text, x, y, width + 70, "GameFontNormalSmall", {0.77, 0.84, 0.89});
    local valueLabel = WSLabel(parent, "", x + width + 8, y, 66, "GameFontNormalSmall", {0.38, 0.78, 0.73});
    local slider = CreateFrame("Slider", nil, parent);
    RaiseChildFrame(slider, parent, 18); slider:EnableMouse(true); slider:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 18); slider:SetWidth(width); slider:SetHeight(18);
    slider:SetMinMaxValues(minValue, maxValue); slider:SetValueStep(step);
    local track = slider:CreateTexture(nil, "BACKGROUND"); track:SetPoint("LEFT", slider, "LEFT", 0, 0); track:SetPoint("RIGHT", slider, "RIGHT", 0, 0); track:SetHeight(4); track:SetTexture(0.10, 0.14, 0.18, 1);
    local fill = slider:CreateTexture(nil, "ARTWORK"); fill:SetPoint("LEFT", track, "LEFT", 0, 0); fill:SetHeight(4); fill:SetTexture(0.20, 0.64, 0.60, 1);
    slider:SetThumbTexture("Interface\\Buttons\\WHITE8X8");
    local thumb = slider:GetThumbTexture(); if thumb then thumb:SetWidth(10); thumb:SetHeight(14); thumb:SetVertexColor(0.40, 0.82, 0.75, 1); end
    slider.__pvTab = tabName; slider.__pvId = id; slider.__pvDefault = defaultValue; slider.__pvMin = minValue; slider.__pvMax = maxValue;
    local function refresh()
        local v = Clamp(PV:GetWorkspaceState(tabName, id, defaultValue), minValue, maxValue, defaultValue);
        slider.__pvLoading = true; slider:SetValue(v); slider.__pvLoading = nil;
        valueLabel:SetText(tostring(math.floor(v * 100 + 0.5) / 100));
        local pct = (v - minValue) / math.max(0.0001, maxValue - minValue);
        fill:SetWidth(math.max(1, width * pct));
    end
    slider:SetScript("OnValueChanged", function(self, value)
        value = Clamp(value, minValue, maxValue, defaultValue);
        local pct = (value - minValue) / math.max(0.0001, maxValue - minValue);
        fill:SetWidth(math.max(1, width * pct)); valueLabel:SetText(tostring(math.floor(value * 100 + 0.5) / 100));
        if not self.__pvLoading then
            PV:SetWorkspaceState(tabName, id, value);
            if screen and screen.__pvRender then screen.__pvRender(); end
        end
    end);
    if screen and screen.__pvRefreshers then table.insert(screen.__pvRefreshers, refresh); end
    refresh();
    return slider;
end

function PV:GetFakeTabNames()
    local out = {}; for i, spec in ipairs(PV_WORKSPACE_TABS) do out[i] = spec.name; end; return out;
end

function PV:GetFakeTabSpec(tabName)
    for _, spec in ipairs(PV_WORKSPACE_TABS) do if spec.name == tabName then return spec; end end
    return PV_WORKSPACE_TABS[1];
end

function PV:GetFakeCategories(tabName)
    local spec = self:GetFakeTabSpec(tabName or self:GetDB().fakeTab);
    local out = {};
    for i, name in ipairs(spec.categories or {}) do
        local c = PV_WORKSPACE_COLORS[((i - 1) % #PV_WORKSPACE_COLORS) + 1];
        out[i] = {name, c[1], c[2], c[3]};
    end
    return out;
end

function PV:IsInList(name, list, nested)
    for _, item in ipairs(list or {}) do local value = nested and item[1] or item; if value == name then return true; end end
    return false;
end

function PV:NormalizeFakeSelection()
    local db = self:GetDB();
    if type(db.fakeCategories) ~= "table" then db.fakeCategories = {}; end
    local oldMap = { Overview = "Home", Office = "Documents", Records = "Data", Planner = "Calendar", Network = "Operations", Automate = "Automation", Review = "Reports" };
    if oldMap[db.fakeTab] then db.fakeTab = oldMap[db.fakeTab]; end
    local names = self:GetFakeTabNames();
    if not self:IsInList(db.fakeTab, names, false) then db.fakeTab = "Home"; end
    for _, tab in ipairs(names) do
        local cats = self:GetFakeCategories(tab);
        local cat = db.fakeCategories[tab];
        if tab == db.fakeTab and db.fakeCategory and self:IsInList(db.fakeCategory, cats, true) then cat = db.fakeCategory; end
        if not self:IsInList(cat, cats, true) then cat = cats[1][1]; end
        db.fakeCategories[tab] = cat;
    end
    db.fakeCategory = db.fakeCategories[db.fakeTab];
end

function PV:GetWorkspaceCategory(tabName)
    local db = self:GetDB();
    if type(db.fakeCategories) ~= "table" then db.fakeCategories = {}; end
    local spec = self:GetFakeTabSpec(tabName);
    local category = db.fakeCategories[tabName];
    if tabName == db.fakeTab and db.fakeCategory then category = db.fakeCategory; end
    if not self:IsInList(category, self:GetFakeCategories(tabName), true) then category = spec.categories[1]; end
    db.fakeCategories[tabName] = category;
    if tabName == db.fakeTab then db.fakeCategory = category; end
    return category;
end

function PV:GetWorkspaceStateKey(tabName, id)
    local category = self:GetWorkspaceCategory(tabName);
    if type(id) == "function" then id = id(); end
    return "ws:"..tostring(tabName)..":"..tostring(category)..":"..tostring(id);
end

function PV:GetWorkspaceState(tabName, id, fallback)
    if type(id) == "function" then id = id(); end
    if type(fallback) == "function" then fallback = fallback(); end
    local states = self:GetFakeStates();
    local value = states[self:GetWorkspaceStateKey(tabName, id)];
    if value == nil then return fallback; end
    return value;
end

function PV:SetWorkspaceState(tabName, id, value)
    if type(id) == "function" then id = id(); end
    local states = self:GetFakeStates();
    states[self:GetWorkspaceStateKey(tabName, id)] = value;
end

local function WSPageHeader(screen, tabName, title, subtitle)
    screen.__pvHeaderTitle = WSLabel(screen, title or tabName, 14, -10, 720, "GameFontNormalLarge", {0.91, 0.94, 0.97});
    screen.__pvHeaderSub = WSLabel(screen, subtitle or "Local workspace", 16, -34, 900, "GameFontDisableSmall", {0.48, 0.64, 0.72});
    screen.__pvRenderers = screen.__pvRenderers or {};
    table.insert(screen.__pvRenderers, function()
        local category = PV:GetWorkspaceCategory(tabName);
        screen.__pvHeaderTitle:SetText(category);
        screen.__pvHeaderSub:SetText((tabName == "Home" and "Daily overview" or tabName.." workspace").."  /  "..category.."  /  local changes saved automatically");
    end);
end

local function WSAction(parent, tabName, id, text, x, y, w, handler, tone)
    return WSButton(parent, text, x, y, w or 94, 24, function(button)
        if handler then handler(button); else PV:SetFakeStatus(text.." completed locally."); end
    end, tone);
end

local function WSBuildHome(screen)
    local tab = "Home"; WSPageHeader(screen, tab, "Dashboard", "A concise view of current work and service activity.");
    local metricSpecs = {
        {"Open items", "18", "+3 since morning", "Projects", "Active Work"},
        {"Unread mail", "07", "2 marked for follow-up", "Mail", "Inbox"},
        {"Documents", "24", "5 updated today", "Documents", "Recent Files"},
        {"Scheduled", "09", "Next review 15:30", "Calendar", "Meetings"},
    };
    screen.metricCards = {};
    for i, m in ipairs(metricSpecs) do
        local metric = m;
        local x = 14 + (i - 1) * 247;
        local card = WSPanel(screen, "", x, -58, 232, 92, {0.045, 0.061, 0.075});
        local title = WSLabel(card, metric[1], 12, -10, 205, "GameFontNormalSmall", {0.57, 0.69, 0.76});
        local value = WSLabel(card, metric[2], 12, -31, 92, "GameFontNormalLarge", {0.40, 0.80, 0.73});
        local note = WSLabel(card, metric[3], 94, -36, 128, "GameFontDisableSmall", {0.68, 0.74, 0.78});
        local open = WSButton(card, "Open", 132, -62, 82, 20, function() PV:SelectWorkspaceTab(metric[4], metric[5]); end, "accent");
        screen.metricCards[i] = {title=title, value=value, note=note, button=open, data=metric};
    end
    local queue = WSPanel(screen, "My work queue", 14, -164, 570, 254);
    local queueItems = {"Review supplier summary", "Update quarterly brief", "Confirm schedule changes", "Reconcile source table", "Prepare meeting notes", "Approve layout revision", "Archive signed packet"};
    local queueSets = {
        Dashboard=queueItems,
        ["My Work"]={"Finish project brief","Reply to supplier estimate","Update contact register","Confirm room booking","Review source figures","Send meeting notes","File signed packet"},
        Alerts={"Review access notice","Resolve stale draft","Confirm archive copy","Check shared link","Verify schedule sync","Review capacity note","Close validation item"},
        Activity={"Open recent document","Inspect last import","Review completed task","Check shared update","Read meeting note","Inspect saved report","Open latest archive"},
        Metrics={"Check completion trend","Compare weekly totals","Review cycle time","Inspect quality rate","Check open actions","Compare monthly figures","Export summary table"},
        ["Quick Access"]={"Open inbox","Open draft library","Open weekly planner","Open report center","Open data register","Open archive browser","Open design workspace"},
    };
    local activitySets = {
        Dashboard={"Shared library index refreshed","Document draft saved","Schedule block adjusted","Validation completed","Archive copy verified","Workflow rule updated"},
        ["My Work"]={"Task list updated","Supplier reply drafted","Contact row edited","Meeting block reserved","Source values checked","Meeting notes saved"},
        Alerts={"Access review notice","Stale draft reminder","Archive check requested","Shared link expiry soon","Schedule sync checked","Capacity threshold reached"},
        Activity={"Document opened","Mail draft edited","Report refreshed","Record validated","Calendar block changed","Archive item compared"},
        Metrics={"Completion rose 2.4%","Cycle time fell 0.3 days","Review queue down by 4","Archive coverage reached 100%","Capacity steady at 78%","Quality checks passed"},
        ["Quick Access"]={"Inbox pinned","Draft library pinned","Weekly planner pinned","Report center pinned","Data register pinned","Archive browser pinned"},
    };
    screen.queueRows = {};
    for i = 1, 7 do
        local rowIndex = i;
        local y = -34 - (i - 1) * 29;
        local label = WSLabel(queue, queueItems[i], 14, y, 350, "GameFontNormalSmall", {0.78, 0.84, 0.88});
        local due = WSLabel(queue, ({"Today", "Today", "15:30", "Tomorrow", "Tomorrow", "Fri", "Fri"})[i], 366, y, 72, "GameFontDisableSmall", {0.57, 0.67, 0.73});
        local action = WSButton(queue, "Mark done", 446, y + 3, 104, 21, function(btn)
            local value = not (PV:GetWorkspaceState(tab, "queue.done."..rowIndex, false) and true or false);
            PV:SetWorkspaceState(tab, "queue.done."..rowIndex, value); btn:SetWorkspaceText(value and "Completed" or "Mark done");
            label:SetTextColor(value and 0.42 or 0.78, value and 0.72 or 0.84, value and 0.61 or 0.88);
            PV:SetFakeStatus(value and "Queue item marked complete." or "Queue item reopened.");
        end, "positive");
        screen.queueRows[i] = {label=label, due=due, action=action, base=queueItems[i], index=i};
    end
    local activity = WSPanel(screen, "Recent activity", 596, -164, 414, 254);
    screen.activityRows = {};
    local activityItems = {"Shared library index refreshed", "Document draft saved", "Schedule block adjusted", "Validation completed", "Archive copy verified", "Workflow rule updated"};
    for i = 1, 6 do
        local y = -36 - (i - 1) * 34;
        local dot = WSLabel(activity, "+", 14, y, 14, "GameFontNormalSmall", {0.30, 0.73, 0.67});
        local label = WSLabel(activity, activityItems[i], 34, y, 270, "GameFontNormalSmall", {0.76, 0.82, 0.86});
        local when = WSLabel(activity, ({"now", "2m", "6m", "11m", "18m", "25m"})[i], 322, y, 56, "GameFontDisableSmall", {0.49, 0.59, 0.66});
        screen.activityRows[i] = {label=label, when=when, base=activityItems[i]};
    end
    local quick = WSPanel(screen, "Quick actions", 14, -432, 570, 160);
    WSLabel(quick, "Open a working area without leaving this window.", 14, -32, 500, "GameFontDisableSmall", {0.58, 0.68, 0.74});
    WSButton(quick, "New document", 14, -60, 124, 28, function() PV:SelectWorkspaceTab("Documents", "Drafts"); PV:SetFakeStatus("New document draft opened."); end, "accent");
    WSButton(quick, "Compose mail", 148, -60, 118, 28, function() PV:SelectWorkspaceTab("Mail", "Drafts"); PV:SetFakeStatus("Message composer opened."); end, "accent");
    WSButton(quick, "Add meeting", 276, -60, 112, 28, function() PV:SelectWorkspaceTab("Calendar", "Meetings"); PV:SetFakeStatus("Meeting planner opened."); end, "accent");
    WSButton(quick, "Build report", 398, -60, 130, 28, function() PV:SelectWorkspaceTab("Reports", "Executive Summary"); PV:SetFakeStatus("Report workspace opened."); end, "accent");
    WSCheck(quick, screen, tab, "home.showHints", "Show workspace hints", true, 16, -112, 220);
    WSCheck(quick, screen, tab, "home.compactCards", "Compact summary cards", false, 260, -112, 240);
    local health = WSPanel(screen, "Service health", 596, -432, 414, 160);
    local healthNames = {"Local index", "Mail relay", "Document store", "Schedule sync"};
    local homeCategoryTitles = {Dashboard="Daily dashboard", ["My Work"]="Personal work queue", Alerts="Notices and alerts", Activity="Recent activity", Metrics="Workspace metrics", ["Quick Access"]="Pinned shortcuts"};
    for i = 1, 4 do
        local y = -34 - (i - 1) * 27;
        WSLabel(health, healthNames[i], 14, y, 160, "GameFontNormalSmall", {0.76, 0.83, 0.87});
        local state = WSLabel(health, "Available", 214, y, 84, "GameFontNormalSmall", {0.37, 0.78, 0.62});
        local track = health:CreateTexture(nil, "ARTWORK"); track:SetPoint("TOPLEFT", health, "TOPLEFT", 300, y - 2); track:SetWidth(90); track:SetHeight(6); track:SetTexture(0.10,0.14,0.17,1);
        local fill = health:CreateTexture(nil, "OVERLAY"); fill:SetPoint("TOPLEFT", health, "TOPLEFT", 300, y - 2); fill:SetWidth(({78,92,67,84})[i]); fill:SetHeight(6); fill:SetTexture(0.23,0.67,0.56,1);
    end
    screen.__pvRender = function()
        local category = PV:GetWorkspaceCategory(tab);
        screen.__pvHeaderTitle:SetText(homeCategoryTitles[category] or category);
        local queueData = queueSets[category] or queueItems;
        local activityData = activitySets[category] or activityItems;
        for i, row in ipairs(screen.queueRows) do
            local done = PV:GetWorkspaceState(tab, "queue.done."..i, false) and true or false;
            row.action:SetWorkspaceText(done and "Completed" or "Mark done");
            row.label:SetTextColor(done and 0.42 or 0.78, done and 0.72 or 0.84, done and 0.61 or 0.88);
            row.label:SetText(queueData[i] or row.base);
        end
        for i, row in ipairs(screen.activityRows) do row.label:SetText(activityData[((i-1)%#activityData)+1]); end
        for i, card in ipairs(screen.metricCards) do
            card.value:SetText(category == "Metrics" and ({"94.2%", "126", "38", "6.4h"})[i] or card.data[2]);
            card.note:SetText(category == "Metrics" and ({"index coverage", "items this week", "active references", "saved per week"})[i] or card.data[3]);
        end
    end;
end

local function WSBuildMail(screen)
    local tab = "Mail"; WSPageHeader(screen, tab, "Inbox", "Messages, follow-ups and shared correspondence.");
    local toolbar = WSPanel(screen, "", 14, -56, 996, 48);
    WSLabel(toolbar, "Search", 12, -16, 50, "GameFontNormalSmall", {0.64,0.73,0.78});
    WSField(toolbar, screen, tab, "mail.search", "", 66, -8, 250, 28, false, false);
    WSButton(toolbar, "Search", 326, -8, 78, 28, function() PV:SetFakeStatus("Mail filter applied to the current folder."); PV:RefreshWorkspaceScreen(tab); end, "accent");
    WSButton(toolbar, "Compose", 816, -8, 82, 28, function() PV:SetWorkspaceState(tab,"mail.selected",1); PV:SetWorkspaceState(tab,"mail.compose",true); PV:SetFakeStatus("A new message draft is ready."); PV:RefreshWorkspaceScreen(tab); end, "positive");
    WSButton(toolbar, "Folder rules", 904, -8, 80, 28, function() PV:SelectWorkspaceTab(tab,"Rules"); end);
    local list = WSPanel(screen, "Message list", 14, -112, 314, 490);
    local detail = WSPanel(screen, "Message detail", 340, -112, 670, 490);
    screen.mailRows = {};
    for i = 1, 8 do
        local rowIndex = i;
        local row = WSButton(list, "", 8, -32 - (i - 1) * 52, 296, 46, function()
            PV:SetWorkspaceState(tab, "mail.selected", rowIndex); PV:RefreshWorkspaceScreen(tab); PV:SetFakeStatus("Message opened in reading pane.");
        end);
        screen.mailRows[i] = row;
    end
    screen.mailFrom = WSLabel(detail, "From: -", 18, -34, 460, "GameFontNormalSmall", {0.56,0.70,0.76});
    screen.mailDate = WSLabel(detail, "Received: -", 470, -34, 170, "GameFontDisableSmall", {0.48,0.59,0.66});
    WSLabel(detail, "Subject", 18, -64, 80, "GameFontNormalSmall", {0.66,0.76,0.81});
    screen.mailSubject = WSField(detail, screen, tab, function() return "mail.subject."..tostring(PV:GetWorkspaceState(tab,"mail.selected",1)); end, function() local i=tonumber(PV:GetWorkspaceState(tab,"mail.selected",1)) or 1; return ({"Quarterly summary for review","Schedule update","Supplier estimate","Notes from review","Shared folder access","Draft policy wording","Meeting agenda","Archive confirmation"})[i] or "Message subject"; end, 18, -76, 620, 28, false, false);
    WSLabel(detail, "Message", 18, -116, 100, "GameFontNormalSmall", {0.66,0.76,0.81});
    screen.mailBody = WSField(detail, screen, tab, function() return "mail.body."..tostring(PV:GetWorkspaceState(tab,"mail.selected",1)); end, function() return "Hello,\n\nPlease review the attached summary and add any notes before the afternoon check-in. I have included the latest figures and a short list of open items.\n\nThank you,\nOperations Desk"; end, 18, -130, 620, 224, true, false);
    screen.mailUnread = WSCheck(detail, screen, tab, function() return "mail.unread."..tostring(PV:GetWorkspaceState(tab,"mail.selected",1)); end, "Mark as unread", false, 20, -374, 160);
    screen.mailFlag = WSCheck(detail, screen, tab, function() return "mail.flag."..tostring(PV:GetWorkspaceState(tab,"mail.selected",1)); end, "Follow-up flag", false, 210, -374, 160);
    WSButton(detail, "Reply", 18, -420, 82, 26, function() PV:SetFakeStatus("Reply draft opened for the selected message."); end, "accent");
    WSButton(detail, "Forward", 108, -420, 88, 26, function() PV:SetFakeStatus("Forward draft opened for the selected message."); end);
    WSButton(detail, "Archive", 204, -420, 82, 26, function() local i=PV:GetWorkspaceState(tab,"mail.selected",1); PV:SetWorkspaceState(tab,"mail.archived."..i,true); PV:SetFakeStatus("Message moved to the archive folder."); PV:RefreshWorkspaceScreen(tab); end);
    WSButton(detail, "Save draft", 294, -420, 96, 26, function() PV:SetFakeStatus("Message draft saved locally."); end, "positive");
    WSButton(detail, "Print view", 398, -420, 90, 26, function() PV:SetFakeStatus("Print preview opened in the reading pane."); end);
    local sets = {
        ["Inbox"]={{"Quarterly summary","M. Chen","09:42"},{"Schedule update","Operations Desk","09:18"},{"Supplier estimate","A. Patel","08:57"},{"Notes from review","J. Morgan","Yesterday"},{"Shared folder access","Library Service","Yesterday"},{"Draft policy wording","R. Silva","Mon"},{"Meeting agenda","Office Team","Mon"},{"Archive confirmation","Records Desk","Fri"}},
        ["Sent Items"]={{"Revised project brief","You","10:02"},{"Meeting notes","You","09:31"},{"Invoice clarification","You","Yesterday"},{"Updated contact sheet","You","Yesterday"},{"Schedule proposal","You","Mon"},{"Reference packet","You","Mon"},{"Review request","You","Fri"},{"Delivery receipt","You","Fri"}},
        Drafts={{"Quarterly cover note","Draft","10:14"},{"Response to estimate","Draft","09:50"},{"Planning memo","Draft","Yesterday"},{"Shared library notice","Draft","Mon"},{"Meeting follow-up","Draft","Mon"},{"Policy summary","Draft","Fri"},{"Status report","Draft","Fri"},{"Template request","Draft","Last week"}},
        ["Follow-up"]={{"Awaiting approval","M. Chen","Due today"},{"Estimate confirmation","A. Patel","Due today"},{"Meeting response","Office Team","Tomorrow"},{"Updated attachment","J. Morgan","Tomorrow"},{"Reference check","Library Service","Fri"},{"Final signature","R. Silva","Fri"},{"Archive receipt","Records Desk","Next week"},{"Schedule response","Operations Desk","Next week"}},
        ["Shared Mail"]={{"Team bulletin","Office Team","09:35"},{"Library notice","Library Service","09:02"},{"Capacity summary","Planning Desk","08:41"},{"Template update","Design Desk","Yesterday"},{"Archive policy","Records Desk","Yesterday"},{"Workflow digest","Operations Desk","Mon"},{"Meeting room change","Office Team","Mon"},{"Weekly summary","Planning Desk","Fri"}},
        Rules={{"Route: supplier notes","Rule","Enabled"},{"Tag: review requests","Rule","Enabled"},{"Move: signed copies","Rule","Enabled"},{"Notify: urgent items","Rule","Paused"},{"Archive: receipts","Rule","Enabled"},{"Sort: team notices","Rule","Enabled"},{"Mark: follow-up","Rule","Paused"},{"Copy: shared folders","Rule","Enabled"}},
    };
    screen.__pvRender = function()
        local category = PV:GetWorkspaceCategory(tab); local rows = sets[category] or sets.Inbox;
        local selected = tonumber(PV:GetWorkspaceState(tab,"mail.selected",1)) or 1; if selected < 1 or selected > #rows then selected = 1; PV:SetWorkspaceState(tab,"mail.selected",1); end
        local search = string.lower(tostring(PV:GetWorkspaceState(tab,"mail.search","")));
        for i, button in ipairs(screen.mailRows) do
            local item = rows[i];
            if item then
                local archived = PV:GetWorkspaceState(tab,"mail.archived."..i,false) and true or false;
                button:SetWorkspaceText((i == selected and "> " or "   ")..item[1].."\n"..item[2].."  |  "..item[3]);
                button:Show(); button:SetWorkspaceActive(i == selected);
                if archived and category ~= "Rules" then button:SetWorkspaceText("   [Archived] "..item[1].."\n"..item[2].."  |  "..item[3]); end
                if search ~= "" and not string.find(string.lower(item[1].." "..item[2]), search, 1, true) then button:Hide(); else button:Show(); end
            else button:Hide(); end
        end
        screen.mailFrom:SetText("From: "..rows[selected][2]); screen.mailDate:SetText("Received: "..rows[selected][3]);
        screen.__pvHeaderTitle:SetText(category);
    end;
end

local function WSBuildDocuments(screen)
    local tab = "Documents"; WSPageHeader(screen, tab, "Document library", "Draft, revise and route working documents.");
    local toolbar = WSPanel(screen, "", 14, -56, 996, 42);
    WSButton(toolbar,"New draft",12,-7,92,26,function() PV:SetWorkspaceState(tab,"doc.selected",1); PV:SetFakeStatus("A fresh draft is ready to edit."); PV:RefreshWorkspaceScreen(tab); end,"positive");
    WSButton(toolbar,"Save",112,-7,72,26,function() PV:SetWorkspaceState(tab,"doc.saved",true); PV:SetFakeStatus("Document saved to the local draft list."); end,"accent");
    WSButton(toolbar,"Send for review",192,-7,118,26,function() PV:SetWorkspaceState(tab,"doc.review",true); PV:SetFakeStatus("Document added to the review queue."); end);
    WSButton(toolbar,"Version history",318,-7,120,26,function() PV:SelectWorkspaceTab(tab,"Version History"); end);
    WSLabel(toolbar,"Autosave",780,-14,68,"GameFontDisableSmall",{0.48,0.68,0.66});
    WSCheck(toolbar,screen,tab,"doc.autosave","On",true,846,-8,120);
    local list = WSPanel(screen,"Library",14,-106,208,496);
    local editor = WSPanel(screen,"Editor",234,-106,776,496);
    local docNames = {"Quarterly summary.docx","Meeting notes.docx","Supplier brief.docx","Contact register.xlsx","Policy draft.docx","Schedule outline.docx","Reference index.docx","Project update.docx"};
    local docNameSets = {
        ["Recent Files"]=docNames,
        Drafts={"Quarterly cover note.docx","Supplier response.docx","Planning memo.docx","Shared notice.docx","Meeting follow-up.docx","Policy summary.docx","Status report.docx","Template request.docx"},
        Templates={"Meeting minutes template.docx","Quarterly report template.docx","Project brief template.docx","Review checklist.xlsx","Contact sheet template.xlsx","Invoice cover template.docx","Policy template.docx","Schedule template.xlsx"},
        ["Review Queue"]={"Summary for approval.docx","Supplier estimate.xlsx","Policy wording.docx","Capacity report.pdf","Meeting notes.docx","Schedule revision.xlsx","Reference packet.pdf","Final brief.docx"},
        ["Shared Library"]={"Brand guide.pdf","Team contacts.xlsx","Office procedures.docx","Reference index.xlsx","Meeting room list.xlsx","Archive policy.pdf","Planning calendar.xlsx","Standard letter.docx"},
        ["Version History"]={"Quarterly summary v4.docx","Quarterly summary v3.docx","Policy draft v2.docx","Policy draft v1.docx","Schedule outline v5.pdf","Contact register v2.xlsx","Reference index v2.xlsx","Project update v3.docx"},
    };
    local docBodySets = {
        ["Recent Files"]="Summary\n\nPurpose\nThis document records the current position, decisions and actions for the next review. Confirm the source figures and add any outstanding notes before sharing.\n\nKey points\n- Confirm the latest reference material.\n- Check dates, owners and outstanding actions.\n- Record any decision that needs follow-up.\n\nNext steps\nPrepare the final copy for review and store the signed version in the shared library.",
        Drafts="Working draft\n\nThis is an unfinished note for internal review. Add the missing context, confirm names and dates, and make sure the request is clear before routing it to the next person.\n\nOpen points\n- Confirm the latest figure.\n- Add the supporting reference.\n- Check the final wording.",
        Templates="Template instructions\n\nUse this layout for recurring documents. Replace the bracketed fields, keep section headings consistent and retain the reference number in the footer.\n\nRequired fields\n- Document owner\n- Review date\n- Reference code\n- Approval status",
        ["Review Queue"]="Review copy\n\nPlease check the summary for accuracy and clarity. Record any requested edits in the notes section and confirm whether the current version can be approved.\n\nReview checklist\n- Sources verified\n- Dates confirmed\n- Owner assigned\n- Final copy ready",
        ["Shared Library"]="Shared reference\n\nThis copy is maintained for team use. Check the revision date before reusing the content and notify the library owner if the source material has changed.\n\nReference notes\n- Current copy verified\n- Access reviewed\n- Retention label applied",
        ["Version History"]="Revision record\n\nThis version contains the tracked updates from the previous review. Compare the changed sections, confirm the approver note and keep the prior signed copy for reference.\n\nRevision notes\n- Text and layout updated\n- Source links checked\n- Review stamp retained",
    };
    local function currentDocNames() return docNameSets[PV:GetWorkspaceCategory(tab)] or docNames; end
    screen.docRows = {};
    for i = 1, 8 do
        local index = i;
        screen.docRows[i] = WSButton(list, docNames[i], 8, -32-(i-1)*48, 192, 40, function() PV:SetWorkspaceState(tab,"doc.selected",index); PV:RefreshWorkspaceScreen(tab); PV:SetFakeStatus("Document opened in editor."); end);
    end
    WSLabel(editor,"Document title",16,-34,120,"GameFontNormalSmall",{0.63,0.74,0.80});
    screen.docTitle = WSField(editor,screen,tab,function() return "doc.title."..tostring(PV:GetWorkspaceState(tab,"doc.selected",1)); end,function() local names=currentDocNames(); return names[tonumber(PV:GetWorkspaceState(tab,"doc.selected",1)) or 1] or names[1]; end,16,-44,730,28,false,false);
    WSLabel(editor,"Working copy",16,-84,130,"GameFontNormalSmall",{0.63,0.74,0.80});
    screen.docBody = WSField(editor,screen,tab,function() return "doc.body."..tostring(PV:GetWorkspaceState(tab,"doc.selected",1)); end,function() return docBodySets[PV:GetWorkspaceCategory(tab)] or docBodySets["Recent Files"]; end,16,-98,730,290,true,false);
    local reviewPanel = WSPanel(editor,"Review checklist",16,-398,730,80);
    WSCheck(reviewPanel,screen,tab,"doc.check.sources","Sources checked",false,12,-30,160);
    WSCheck(reviewPanel,screen,tab,"doc.check.dates","Dates confirmed",false,200,-30,160);
    WSCheck(reviewPanel,screen,tab,"doc.check.owner","Owner assigned",true,390,-30,160);
    screen.docStatus = WSLabel(editor,"Status: Draft",16,-470,400,"GameFontNormalSmall",{0.39,0.78,0.65});
    screen.__pvRender = function()
        local category = PV:GetWorkspaceCategory(tab); local selected = tonumber(PV:GetWorkspaceState(tab,"doc.selected",1)) or 1; local currentNames=currentDocNames(); if selected < 1 or selected > #currentNames then selected=1; PV:SetWorkspaceState(tab,"doc.selected",1); end
        for i, row in ipairs(screen.docRows) do row:SetWorkspaceText((i==selected and "> " or "   ")..(currentNames[i] or "")); row:SetWorkspaceActive(i==selected); if currentNames[i] then row:Show() else row:Hide() end end
        screen.__pvHeaderTitle:SetText(category);
        screen.docStatus:SetText(PV:GetWorkspaceState(tab,"doc.review",false) and "Status: In review queue" or (PV:GetWorkspaceState(tab,"doc.saved",false) and "Status: Saved locally" or "Status: Draft"));
    end;
end

local function WSBuildCalendar(screen)
    local tab = "Calendar"; WSPageHeader(screen,tab,"Weekly planner","Time blocks, meeting notes and availability.");
    local toolbar = WSPanel(screen,"",14,-56,996,42);
    WSButton(toolbar,"< Previous",10,-7,94,26,function() local v=tonumber(PV:GetWorkspaceState(tab,"calendar.offset",0)) or 0; PV:SetWorkspaceState(tab,"calendar.offset",v-1); PV:RefreshWorkspaceScreen(tab); end);
    screen.weekLabel = WSLabel(toolbar,"Week of 19 October",116,-14,260,"GameFontNormalSmall",{0.82,0.89,0.92});
    WSButton(toolbar,"Next >",382,-7,82,26,function() local v=tonumber(PV:GetWorkspaceState(tab,"calendar.offset",0)) or 0; PV:SetWorkspaceState(tab,"calendar.offset",v+1); PV:RefreshWorkspaceScreen(tab); end);
    WSButton(toolbar,"New appointment",820,-7,164,26,function() PV:SetWorkspaceState(tab,"calendar.newAppointment",true); PV:SetFakeStatus("Appointment editor opened."); end,"accent");
    local days={"Mon","Tue","Wed","Thu","Fri","Sat","Sun"}; local slots={"09:00","10:30","12:00","14:00","15:30"};
    local calendarLabels={
        ["Week View"]={{"Planning","Focus time","Lunch","Review","Follow-up"},{"Mail review","Project sync","Lunch","Drafting","Team check-in"}},
        Meetings={{"Stand-up","Client review","Lunch","Planning","Retrospective"}},
        Deadlines={{"Draft due","Source check","Lunch","Approval","Delivery"}},
        Reminders={{"Inbox sweep","Break","Lunch","Call back","Weekly close"}},
        Availability={{"Available","Focus time","Lunch","Available","Available"}},
        ["Time Off"]={{"Available","Away","Lunch","Away","Available"}},
    };
    screen.calendarCells={};
    for d=1,7 do
        local x=14+(d-1)*117;
        WSLabel(screen,days[d],x,-78,108,"GameFontNormalSmall",{0.52,0.71,0.77},"CENTER");
        for s=1,5 do
            local dayIndex=d; local slotIndex=s;
            local cell=WSButton(screen,"",x,-94-(s-1)*76,108,66,function()
                local key="calendar.slot."..dayIndex.."."..slotIndex;
                local old=PV:GetWorkspaceState(tab,key,0); local nextValue=((tonumber(old) or 0)+1)%4; PV:SetWorkspaceState(tab,key,nextValue);
                PV:SetFakeStatus("Calendar block updated."); PV:RefreshWorkspaceScreen(tab);
            end);
            screen.calendarCells[#screen.calendarCells+1]={button=cell,day=d,slot=s};
        end
    end
    local side=WSPanel(screen,"Day details",842,-70,168,420);
    WSLabel(side,"Selected day",12,-34,130,"GameFontNormalSmall",{0.65,0.77,0.82});
    screen.calendarSelectedDay=WSLabel(side,"Wednesday",12,-58,140,"GameFontNormal",{0.90,0.93,0.95});
    WSLabel(side,"Meeting title",12,-94,140,"GameFontNormalSmall",{0.65,0.77,0.82});
    WSField(side,screen,tab,"calendar.meetingTitle","Weekly planning review",12,-104,144,26,false,false);
    WSLabel(side,"Location",12,-146,140,"GameFontNormalSmall",{0.65,0.77,0.82});
    WSField(side,screen,tab,"calendar.location","Conference room B",12,-156,144,26,false,false);
    WSCheck(side,screen,tab,"calendar.reminder","Reminder",true,12,-200,130);
    WSCheck(side,screen,tab,"calendar.private","Private entry",false,12,-232,130);
    WSButton(side,"Save block",12,-278,142,26,function() PV:SetFakeStatus("Calendar block saved."); end,"positive");
    WSButton(side,"Clear block",12,-312,142,26,function() PV:SetFakeStatus("Selected calendar block cleared."); end);
    screen.__pvRender=function()
        local category=PV:GetWorkspaceCategory(tab); local offset=tonumber(PV:GetWorkspaceState(tab,"calendar.offset",0)) or 0;
        screen.__pvHeaderTitle:SetText(category); screen.weekLabel:SetText("Week of "..(offset<0 and ("previous "..math.abs(offset)) or (offset>0 and ("next "..offset) or "19 October")));
        local data=calendarLabels[category] or calendarLabels["Week View"];
        for _,cell in ipairs(screen.calendarCells) do
            local state=tonumber(PV:GetWorkspaceState(tab,"calendar.slot."..cell.day.."."..cell.slot,0)) or 0;
            local defaults=(data[(cell.day%#data)+1] or data[1]); local label=defaults[cell.slot] or slots[cell.slot];
            if state==1 then label="Focus block" elseif state==2 then label="Reserved" elseif state==3 then label="Available" end
            cell.button:SetWorkspaceText(slots[cell.slot].."\n"..label); cell.button:SetWorkspaceTone(state==1 and "accent" or (state==2 and "warm" or (state==3 and "positive" or "normal")));
        end
    end;
end

local function WSBuildProjects(screen)
    local tab="Projects"; WSPageHeader(screen,tab,"Project board","Move work through intake, active work, review and completion.");
    local names={"Supplier brief","Quarterly report","Shared library refresh","Contact register","Schedule revision","Policy summary","Reference audit","Document templates","Capacity review","Invoice batch","Workflow notes","Archive cleanup","Planning pack","Meeting minutes","Design system","Data validation"};
    local projectNameSets={
        Portfolio=names,
        ["Active Work"]={"Quarterly cover note","Supplier estimate","Capacity report","Contact register","Policy update","Schedule revision","Shared library refresh","Data validation","Invoice batch","Meeting agenda","Reference index","Workflow routing","Planning pack","Project brief","Archive policy","Meeting notes"},
        Reviews={"Policy wording review","Quarterly figures","Supplier packet","Template approval","Access review","Archive retention","Report signoff","Schedule conflict","Contact list check","Shared folder review","Design approval","Import validation","Capacity review","Meeting summary","Invoice check","Workflow audit"},
        Milestones={"Kickoff confirmed","Outline approved","Sources collected","Draft completed","Review opened","Comments resolved","Final copy signed","Archive verified","Next period planned","Contacts confirmed","Schedule locked","Report issued","Reference refreshed","Team brief sent","Closeout started","Closeout signed"},
        Backlog={"Normalize register","Update old templates","Review archive policy","Merge contact lists","Check missing owners","Rebuild report pack","Clean duplicate rows","Update reference codes","Review stale drafts","Prepare new checklist","Fix date labels","Refresh shared index","Update room list","Review old invoices","Revise procedures","Clean export names"},
        Completed={"October summary","Supplier response","Team contact sheet","Signed policy","Weekly schedule","Reference packet","Archive snapshot","Capacity review","Invoice batch","Meeting minutes","Project brief","Workflow update","Template library","Data reconciliation","Quality report","Quarterly close"},
    };
    local function currentProjectNames() return projectNameSets[PV:GetWorkspaceCategory(tab)] or names; end
    local stages={"Intake","In progress","Review","Complete"}; screen.projectCards={}; screen.projectColumns={};
    for c=1,4 do
        local x=12+(c-1)*250;
        local col=WSPanel(screen,stages[c],x,-58,238,548,{0.035,0.047,0.061}); screen.projectColumns[c]=col;
        local count=WSLabel(col,"",12,-30,210,"GameFontDisableSmall",{0.50,0.65,0.72}); screen.projectColumns[c].countLabel=count;
    end
    for i=1,#names do
        local index=i;
        local b=WSButton(screen,names[i],0,0,214,62,function()
            local key="project.stage."..index; local stage=tonumber(PV:GetWorkspaceState(tab,key,((index-1)%4))) or 0; stage=(stage+1)%4; PV:SetWorkspaceState(tab,key,stage);
            PV:SetFakeStatus((currentProjectNames()[index] or names[index]).." moved to "..stages[stage+1].."."); PV:RefreshWorkspaceScreen(tab);
        end);
        b.__pvProjectIndex=index; screen.projectCards[index]=b;
    end
    WSButton(screen,"Add work item",14,-618,120,24,function() PV:SetWorkspaceState(tab,"project.newItem",true); PV:SetFakeStatus("New work item form opened."); end,"accent");
    WSButton(screen,"Portfolio summary",144,-618,136,24,function() PV:SetFakeStatus("Portfolio summary prepared."); end);
    screen.__pvRender=function()
        local category=PV:GetWorkspaceCategory(tab); screen.__pvHeaderTitle:SetText(category);
        local counts={0,0,0,0};
        for i,b in ipairs(screen.projectCards) do
            local stage=tonumber(PV:GetWorkspaceState(tab,"project.stage."..i,((i-1)%4))) or 0; if stage<0 or stage>3 then stage=0; end
            counts[stage+1]=counts[stage+1]+1;
            local row=0; for j=1,i-1 do local s=tonumber(PV:GetWorkspaceState(tab,"project.stage."..j,((j-1)%4))) or 0; if s==stage then row=row+1; end end
            b:ClearAllPoints(); b:SetPoint("TOPLEFT",screen,"TOPLEFT",12+stage*250+10,-94-row*78); b:SetWorkspaceText((currentProjectNames()[i] or names[i]).."\n"..({"Owner: A. Patel","Owner: M. Chen","Owner: J. Morgan","Closed: Fri"})[((i+stage)%4)+1]); b:SetWorkspaceTone(stage==2 and "warm" or (stage==3 and "positive" or "normal"));
        end
        for i,col in ipairs(screen.projectColumns) do col.countLabel:SetText(tostring(counts[i]).." items"); end
    end;
end

local function WSBuildData(screen)
    local tab="Data"; WSPageHeader(screen,tab,"Data register","Structured records, validation and reconciliation.");
    local toolbar=WSPanel(screen,"",14,-56,996,42);
    WSLabel(toolbar,"Table",12,-14,44,"GameFontNormalSmall",{0.62,0.73,0.79});
    WSField(toolbar,screen,tab,"data.tableName",function() return PV:GetWorkspaceCategory(tab).."_2026"; end,60,-7,230,26,false,false);
    WSButton(toolbar,"Validate",304,-7,86,26,function() PV:SetWorkspaceState(tab,"data.validated",true); PV:SetFakeStatus("Validation completed: no blocking issues."); PV:RefreshWorkspaceScreen(tab); end,"accent");
    WSButton(toolbar,"Reconcile",396,-7,96,26,function() PV:SetWorkspaceState(tab,"data.reconciled",true); PV:SetFakeStatus("Register reconciled against the reference copy."); PV:RefreshWorkspaceScreen(tab); end);
    WSButton(toolbar,"Export table",498,-7,102,26,function() PV:SetFakeStatus("Table export staged for the local workspace."); end,"positive");
    WSLabel(toolbar,"Rows",826,-14,40,"GameFontDisableSmall",{0.52,0.64,0.71});
    screen.dataRows={};
    local grid=WSPanel(screen,"Register rows",14,-108,996,500);
    local headers={{"Reference",18,82},{"Description",112,194},{"Owner",318,130},{"State",458,110},{"Amount",578,100},{"Checked",690,24},{"Action",824,80}};
    for _,h in ipairs(headers) do WSLabel(grid,h[1],h[2],-30,h[3],"GameFontNormalSmall",{0.42,0.68,0.75}); end
    local descriptions={"Supplier estimate","Quarterly summary","Meeting notes","Contact sheet","Archive copy","Capacity plan","Policy draft","Reference packet","Schedule update"};
    local descriptionSets={
        Overview=descriptions,
        Tables={"Contact master","Supplier register","Reference index","Invoice ledger","Meeting register","Document catalog","Schedule table","Policy matrix","Archive map"},
        Imports={"Vendor batch 041","Contact update 018","Schedule feed 012","Invoice feed 026","Reference import 033","Archive manifest 008","Capacity import 014","Policy import 006","Meeting feed 021"},
        Validation={"Missing owner check","Date range check","Duplicate reference","Amount format check","Required field audit","Status mapping check","Link integrity check","Row count check","Source stamp check"},
        Reconciliation={"Opening balance","Supplier total","Invoice summary","Contact count","Schedule total","Archive count","Reference total","Capacity summary","Closing balance"},
        Exports={"Monthly summary.csv","Contact extract.xlsx","Supplier packet.pdf","Schedule export.csv","Archive manifest.txt","Policy list.xlsx","Reference report.pdf","Invoice extract.csv","Review bundle.zip"},
    };
    local function currentDataDescriptions() return descriptionSets[PV:GetWorkspaceCategory(tab)] or descriptions; end
    for i=1,9 do
        local row=i; local y=-52-(i-1)*47;
        local ref=WSField(grid,screen,tab,"data.ref."..i,function() return string.upper(string.sub(PV:GetWorkspaceCategory(tab),1,3)).."-"..string.format("%04d",260+row); end,18,y,82,24,false,false);
        local desc=WSField(grid,screen,tab,"data.desc."..i,function() return currentDataDescriptions()[row]; end,112,y,194,24,false,false);
        local owner=WSField(grid,screen,tab,"data.owner."..i,function() return ({"M. Chen","A. Patel","J. Morgan","R. Silva"})[((row+string.len(PV:GetWorkspaceCategory(tab))-2)%4)+1]; end,318,y,130,24,false,false);
        local state=WSField(grid,screen,tab,"data.state."..i,function() local cat=PV:GetWorkspaceCategory(tab); if cat=="Validation" then return ({"Passed","Review","Passed","Missing","Passed"})[((row-1)%5)+1]; elseif cat=="Imports" then return ({"Loaded","Queued","Loaded","Mapped"})[((row-1)%4)+1]; elseif cat=="Exports" then return "Ready"; end; return ({"Ready","Review","Pending","Approved"})[((row-1)%4)+1]; end,458,y,110,24,false,false);
        local amount=WSField(grid,screen,tab,"data.amount."..i,function() return tostring(180+row*37)..".00"; end,578,y,100,24,false,false);
        local check=WSCheck(grid,screen,tab,"data.checked."..i,"",row%2==0,690,y,24);
        local action=WSButton(grid,"Inspect",824,y,80,24,function() PV:SetWorkspaceState(tab,"data.selectedRow",row); PV:SetFakeStatus("Register row "..row.." opened for inspection."); end);
        screen.dataRows[i]={ref=ref,desc=desc,owner=owner,state=state,amount=amount,check=check,action=action,index=i};
    end
    screen.dataFooter=WSLabel(grid,"",18,-478,780,"GameFontDisableSmall",{0.44,0.72,0.65});
    screen.__pvRender=function()
        local category=PV:GetWorkspaceCategory(tab); screen.__pvHeaderTitle:SetText(category);
        local note=category=="Imports" and "Import batch staged" or (category=="Exports" and "Export pack ready" or (category=="Validation" and "Validation review" or (category=="Reconciliation" and "Balance review" or "Register view")));
        screen.dataFooter:SetText(note.."     |     "..(PV:GetWorkspaceState(tab,"data.validated",false) and "Validation: complete" or "Validation: not run").."     |     "..(PV:GetWorkspaceState(tab,"data.reconciled",false) and "Reconciliation: complete" or "Reconciliation: pending").."     |     9 rows shown");
    end;
end

local function WSBuildOperations(screen)
    local tab="Operations"; WSPageHeader(screen,tab,"Service overview","Local services, endpoint checks and scheduled maintenance.");
    local names={"Document index","Mail relay","Shared library","Schedule sync","Reference API","Local cache","Report service","Archive store","Access broker","Workflow runner","Search endpoint","Backup monitor"};
    local operationSets={
        ["Service Status"]=names,
        Endpoints={"Endpoint North","Endpoint South","Endpoint East","Endpoint West","Directory API","Search API","Report API","Import API","Export API","Archive API","Schedule API","Status API"},
        Connections={"Mail relay link","Library connection","Schedule channel","Reference route","Report route","Archive route","Office gateway","Search tunnel","Sync bridge","Backup path","Audit channel","Metrics feed"},
        ["Scheduled Tasks"]={"Morning digest","Archive sweep","Index refresh","Report build","Contact sync","Snapshot copy","Schedule check","Retention review","Import scan","Validation run","Mail cleanup","Weekly summary"},
        ["Access Review"]={"Shared folder access","Report permissions","Archive access","Template owners","Mail group access","Schedule delegates","Export permissions","Reference readers","Service accounts","Workflow owners","Library editors","Audit reviewers"},
        ["Incident Notes"]={"Slow index response","Delayed mail relay","Missing reference file","Stale schedule copy","Report build retry","Archive copy warning","Access request pending","Import row mismatch","Connection reset note","Backup check reminder","Workflow retry note","Search index note"},
    };
    local function currentOperationNames() return operationSets[PV:GetWorkspaceCategory(tab)] or names; end
    local operationStatuses={{"Available",0.39,0.78,0.63},{"Checking",0.72,0.67,0.40},{"Review needed",0.76,0.70,0.49}};
    screen.operationTiles={};
    for i=1,12 do
        local index=i; local col=(i-1)%4; local row=math.floor((i-1)/4); local x=12+col*250; local y=-58-row*174;
        local card=WSPanel(screen,"",x,y,238,160,{0.042,0.056,0.070});
        local title=WSLabel(card,currentOperationNames()[i] or names[i],12,-14,210,"GameFontNormal",{0.85,0.90,0.93});
        local status=WSLabel(card,"Available",12,-42,110,"GameFontNormalSmall",{0.39,0.78,0.63});
        local latency=WSLabel(card,"Latency 24 ms",12,-64,130,"GameFontDisableSmall",{0.53,0.65,0.71});
        local watch=WSCheck(card,screen,tab,"ops.watch."..i,"Watch",i%3==0,12,-86,100);
        local inspect=WSButton(card,"Inspect",128,-112,92,24,function()
            local st=tonumber(PV:GetWorkspaceState(tab,"ops.status."..index,0)) or 0; st=(st+1)%3; PV:SetWorkspaceState(tab,"ops.status."..index,st); PV:SetFakeStatus((currentOperationNames()[index] or names[index]).." inspection refreshed."); PV:RefreshWorkspaceScreen(tab);
        end,"accent");
        screen.operationTiles[i]={title=title,status=status,latency=latency,watch=watch,inspect=inspect,index=i,base=names[i]};
    end
    local footer=WSPanel(screen,"Maintenance window",12,-586,996,38);
    screen.operationFooter=WSLabel(footer,"Next scheduled check: 16:30     |     Local cache warm     |     No blocking notices",12,-13,700,"GameFontDisableSmall",{0.58,0.72,0.76});
    WSButton(footer,"Run checks",804,-6,86,24,function() PV:SetWorkspaceState(tab,"ops.lastRun",date and date("%H:%M") or "now"); PV:SetFakeStatus("Service checks completed."); PV:RefreshWorkspaceScreen(tab); end,"positive");
    WSButton(footer,"Maintenance plan",896,-6,88,24,function() PV:SetFakeStatus("Maintenance plan opened."); end);
    screen.__pvRender=function()
        local category=PV:GetWorkspaceCategory(tab); screen.__pvHeaderTitle:SetText(category);
        screen.operationFooter:SetText(category=="Scheduled Tasks" and "Next task: 16:30     |     4 queued     |     1 awaiting confirmation" or (category=="Access Review" and "Access review: 8 groups checked     |     2 require confirmation" or (category=="Incident Notes" and "Incident notes: 3 open     |     6 resolved this week" or "Next scheduled check: 16:30     |     Local cache warm     |     No blocking notices")));
        for i,tile in ipairs(screen.operationTiles) do
            tile.title:SetText(currentOperationNames()[i] or tile.base);
            local state=tonumber(PV:GetWorkspaceState(tab,"ops.status."..i,0)) or 0; local st=operationStatuses[state+1]; tile.status:SetText(st[1]); tile.status:SetTextColor(st[2],st[3],st[4]);
            tile.latency:SetText("Latency "..tostring(18+((i*13)%47)).." ms");
            tile.inspect:SetWorkspaceText(state==0 and "Inspect" or (state==1 and "Reviewed" or "Recheck"));
        end
    end;
end

local function WSBuildDesign(screen)
    local tab="Design"; WSPageHeader(screen,tab,"Design workspace","Refine spacing, palette, typography and component previews.");
    local controls=WSPanel(screen,"Properties",14,-56,306,548);
    local swatches={{"Slate",0.16,0.22,0.28},{"Ocean",0.12,0.35,0.42},{"Moss",0.17,0.34,0.27},{"Amber",0.42,0.34,0.18},{"Lavender",0.30,0.29,0.42},{"Paper",0.55,0.58,0.57}};
    local designSubtitles={Workspace="Page structure and reusable layout blocks",["Brand Palette"]="Color tokens and accessible contrast",Typography="Type scale and text hierarchy",["Layout Grid"]="Column spacing and alignment rules",Components="Reusable components and their properties",["Export Preview"]="Final output preview and export checks"};
    screen.paletteButtons={};
    for i,p in ipairs(swatches) do
        local swatch = p;
        local row=math.floor((i-1)/3); local col=(i-1)%3;
        local b=WSButton(controls,swatch[1],12+col*94,-34-row*36,86,26,function()
            PV:SetWorkspaceState(tab,"design.palette",swatch[1]); PV:SetFakeStatus(swatch[1].." palette selected."); PV:RefreshWorkspaceScreen(tab);
        end,"accent"); screen.paletteButtons[i]={button=b,data=swatch};
    end
    screen.designSpacingSlider=WSSlider(controls,screen,tab,"design.spacing","Spacing",4,32,1,14,14,-122,160);
    screen.designColumnsSlider=WSSlider(controls,screen,tab,"design.columns","Columns",1,6,1,3,14,-176,160);
    screen.designContrastSlider=WSSlider(controls,screen,tab,"design.contrast","Contrast",20,100,5,72,14,-230,160);
    WSCheck(controls,screen,tab,"design.guides","Show alignment guides",true,14,-292,260);
    WSCheck(controls,screen,tab,"design.compact","Compact components",false,14,-324,260);
    WSCheck(controls,screen,tab,"design.rounded","Rounded corners",false,14,-356,260);
    WSField(controls,screen,tab,"design.projectName",function() local c=PV:GetWorkspaceCategory(tab); return ({Workspace="Northstar report layout",["Brand Palette"]="Ocean and moss palette",Typography="Typography scale review",["Layout Grid"]="Twelve-column layout",Components="Reusable component sheet",["Export Preview"]="Final PDF preview"})[c] or "Northstar report layout"; end,14,-410,276,26,false,false);
    WSButton(controls,"Apply layout",14,-458,124,28,function() PV:SetFakeStatus("Layout settings applied to the preview."); PV:RefreshWorkspaceScreen(tab); end,"positive");
    WSButton(controls,"Reset preview",148,-458,126,28,function() PV:SetWorkspaceState(tab,"design.spacing",14); PV:SetWorkspaceState(tab,"design.columns",3); PV:SetWorkspaceState(tab,"design.contrast",72); PV:SetFakeStatus("Preview settings restored."); PV:RefreshWorkspaceScreen(tab); end);
    local preview=WSPanel(screen,"Live preview",332,-56,678,548,{0.042,0.055,0.068});
    local paper=WSPanel(preview,"",18,-34,408,440,{0.89,0.91,0.90});
    screen.designPaper=paper;
    screen.designTitle=WSLabel(paper,"Quarterly operations summary",18,-24,366,"GameFontNormalLarge",{0.12,0.18,0.21});
    screen.designSubtitle=WSLabel(paper,"Prepared for internal review  |  19 October",18,-52,366,"GameFontDisableSmall",{0.30,0.37,0.39});
    local band=paper:CreateTexture(nil,"ARTWORK"); band:SetPoint("TOPLEFT",paper,"TOPLEFT",18,-80); band:SetWidth(366); band:SetHeight(5); band:SetTexture(0.12,0.35,0.42,1); screen.designBand=band;
    screen.designLines={};
    for i=1,7 do
        local line=paper:CreateTexture(nil,"ARTWORK"); line:SetPoint("TOPLEFT",paper,"TOPLEFT",18,-108-(i-1)*24); line:SetHeight(5); line:SetWidth(240+((i*29)%110)); line:SetTexture(0.45,0.52,0.53,0.85); screen.designLines[i]=line;
    end
    screen.designCards={};
    for i=1,3 do
        local c=WSPanel(paper,"",18+(i-1)*124,-306,112,86,{0.82,0.86,0.85});
        local v=WSLabel(c,({"94%","18","06"})[i],10,-20,92,"GameFontNormalLarge",{0.12,0.35,0.38});
        local l=WSLabel(c,({"Coverage","Open items","Reviews"})[i],10,-48,92,"GameFontDisableSmall",{0.25,0.32,0.34});
        screen.designCards[i]={panel=c,value=v,label=l};
    end
    local props=WSPanel(preview,"Component details",444,-34,216,440,{0.035,0.047,0.061});
    WSLabel(props,"Component",12,-32,180,"GameFontNormalSmall",{0.58,0.73,0.78});
    WSField(props,screen,tab,"design.componentName","Summary card",12,-42,190,26,false,false);
    WSLabel(props,"Width",12,-84,180,"GameFontNormalSmall",{0.58,0.73,0.78});
    WSField(props,screen,tab,"design.width","320",12,-94,190,26,false,true);
    WSLabel(props,"Alignment",12,-136,180,"GameFontNormalSmall",{0.58,0.73,0.78});
    WSButton(props,"Left",12,-150,58,24,function() PV:SetWorkspaceState(tab,"design.alignment","Left"); PV:SetFakeStatus("Left alignment selected."); end);
    WSButton(props,"Center",78,-150,68,24,function() PV:SetWorkspaceState(tab,"design.alignment","Center"); PV:SetFakeStatus("Center alignment selected."); end);
    WSButton(props,"Right",154,-150,48,24,function() PV:SetWorkspaceState(tab,"design.alignment","Right"); PV:SetFakeStatus("Right alignment selected."); end);
    WSCheck(props,screen,tab,"design.showLabels","Show labels",true,12,-198,170);
    WSCheck(props,screen,tab,"design.showValues","Show values",true,12,-230,170);
    WSButton(props,"Preview export",12,-284,190,28,function() PV:SetFakeStatus("Preview export prepared."); end,"accent");
    screen.__pvRender=function()
        local category=PV:GetWorkspaceCategory(tab); screen.__pvHeaderTitle:SetText(category);
        screen.designSubtitle:SetText(designSubtitles[category] or "Layout preview");
        local palette=PV:GetWorkspaceState(tab,"design.palette","Ocean"); local chosen=swatches[2];
        for _,s in ipairs(swatches) do if s[1]==palette then chosen=s; end end
        screen.designBand:SetTexture(chosen[2],chosen[3],chosen[4],1);
        for i,line in ipairs(screen.designLines) do line:SetWidth(math.max(80, 100+((i*31+tonumber(PV:GetWorkspaceState(tab,"design.spacing",14)))%235))); end
        for _,item in ipairs(screen.paletteButtons) do item.button:SetWorkspaceActive(item.data[1]==palette); end
        screen.designTitle:SetText(PV:GetWorkspaceState(tab,"design.projectName","Northstar report layout"));
    end;
end

local function WSBuildAutomation(screen)
    local tab="Automation"; WSPageHeader(screen,tab,"Workflow builder","Configure triggers, conditions, actions and run history.");
    local flow=WSPanel(screen,"Workflow path",14,-56,610,292);
    local nodeNames={"Trigger","Filter","Transform","Route","Result"};
    local nodeNameSets={
        Workflows=nodeNames,
        Triggers={"Source","Event","Filter","Queue","Notify"},
        Conditions={"Input","Compare","Branch","Action","Store"},
        ["Run History"]={"Load","Validate","Route","Archive","Close"},
        Schedules={"Clock","Window","Dispatch","Audit","Close"},
        ["Retry Rules"]={"Failure","Detect","Wait","Retry","Notify"},
    };
    local function currentNodeNames() return nodeNameSets[PV:GetWorkspaceCategory(tab)] or nodeNames; end
    screen.flowNodes={};
    for i=1,5 do
        local index=i; local x=14+(i-1)*116;
        if i>1 then local connector=flow:CreateTexture(nil,"ARTWORK"); connector:SetPoint("TOPLEFT",flow,"TOPLEFT",x-14,-93); connector:SetWidth(14); connector:SetHeight(2); connector:SetTexture(0.20,0.39,0.43,1); end
        local node=WSButton(flow,nodeNames[i],x,-72,100,56,function()
            local key="flow.node."..index; local v=tonumber(PV:GetWorkspaceState(tab,key,1)) or 1; v=(v+1)%3; PV:SetWorkspaceState(tab,key,v); PV:SetFakeStatus(currentNodeNames()[index].." stage updated."); PV:RefreshWorkspaceScreen(tab);
        end,"accent");
        local sub=WSLabel(flow,"",x,-136,100,"GameFontDisableSmall",{0.54,0.67,0.73},"CENTER"); screen.flowNodes[i]={button=node,sub=sub,name=nodeNames[i],index=i};
    end
    WSButton(flow,"Test workflow",14,-214,112,26,function() PV:SetWorkspaceState(tab,"flow.tested",true); PV:SetFakeStatus("Workflow test completed with sample data."); PV:RefreshWorkspaceScreen(tab); end,"positive");
    WSButton(flow,"Save changes",136,-214,108,26,function() PV:SetWorkspaceState(tab,"flow.saved",true); PV:SetFakeStatus("Workflow definition saved locally."); PV:RefreshWorkspaceScreen(tab); end);
    local rules=WSPanel(screen,"Rule properties",638,-56,372,292);
    WSLabel(rules,"Workflow name",12,-34,160,"GameFontNormalSmall",{0.63,0.75,0.80});
    WSField(rules,screen,tab,"flow.name",function() local c=PV:GetWorkspaceCategory(tab); return ({Workflows="Document review routing",Triggers="New document trigger",Conditions="Required field condition",["Run History"]="Weekly digest run",Schedules="Daily archive sweep",["Retry Rules"]="Failed import retry"})[c] or "Document review routing"; end,12,-44,346,26,false,false);
    WSLabel(rules,"Trigger source",12,-84,160,"GameFontNormalSmall",{0.63,0.75,0.80});
    WSField(rules,screen,tab,"flow.trigger",function() local c=PV:GetWorkspaceCategory(tab); return ({Workflows="New document saved",Triggers="Folder update event",Conditions="Reference field present",["Run History"]="Manual test run",Schedules="Every weekday at 16:30",["Retry Rules"]="Temporary service error"})[c] or "New document saved"; end,12,-94,346,26,false,false);
    WSLabel(rules,"Destination",12,-134,160,"GameFontNormalSmall",{0.63,0.75,0.80});
    WSField(rules,screen,tab,"flow.destination",function() local c=PV:GetWorkspaceCategory(tab); return ({Workflows="Review queue / Team desk",Triggers="Operations inbox",Conditions="Approval queue",["Run History"]="Local run archive",Schedules="Report and archive stores",["Retry Rules"]="Retry queue / notice desk"})[c] or "Review queue / Team desk"; end,12,-144,346,26,false,false);
    WSCheck(rules,screen,tab,"flow.enabled","Enable this workflow",true,12,-188,170);
    WSCheck(rules,screen,tab,"flow.notify","Send completion notice",false,190,-188,170);
    local history=WSPanel(screen,"Recent runs",14,-362,996,226);
    local runRows={"Document review routing","Supplier packet check","Archive confirmation","Schedule reminder","Weekly digest","Data validation"}; screen.runRows={};
    for i=1,6 do
        local y=-34-(i-1)*28;
        local name=WSLabel(history,runRows[i],14,y,360,"GameFontNormalSmall",{0.76,0.83,0.87});
        local when=WSLabel(history,({"10:08","09:51","09:20","Yesterday","Yesterday","Mon"})[i],390,y,100,"GameFontDisableSmall",{0.51,0.63,0.69});
        local state=WSLabel(history,(i%3==0) and "Needs review" or "Completed",510,y,120,"GameFontNormalSmall",(i%3==0) and {0.75,0.68,0.45} or {0.38,0.76,0.61});
        local open=WSButton(history,"Details",820,y+2,88,20,function() PV:SetFakeStatus("Workflow run details opened."); end);
        screen.runRows[i]={name=name,when=when,state=state,open=open,base=runRows[i]};
    end
    screen.__pvRender=function()
        local category=PV:GetWorkspaceCategory(tab); screen.__pvHeaderTitle:SetText(category);
        for i,node in ipairs(screen.flowNodes) do
            local v=tonumber(PV:GetWorkspaceState(tab,"flow.node."..i,1)) or 1;
            node.name=currentNodeNames()[i] or nodeNames[i];
            node.button:SetWorkspaceText(node.name.."\n"..({"Ready","Paused","Review"})[(v%3)+1]);
            node.button:SetWorkspaceTone(v==1 and "positive" or (v==2 and "warm" or "normal"));
            node.sub:SetText(({"Event received","Conditions checked","Values mapped","Destination set","Result stored"})[i]);
        end
    end;
end

local function WSBuildReports(screen)
    local tab="Reports"; WSPageHeader(screen,tab,"Reporting center","Summaries, trend views and saved report packs.");
    local metricSpecs={{"Completion","94.2%"},{"Open actions","18"},{"Cycle time","2.6 days"},{"Quality checks","98.1%"}};
    local reportSets={
        ["Executive Summary"]={metrics={"94.2%","18","2.6 days","98.1%"},rows={"Delivery on time","Review turnaround","Record accuracy","Capacity usage","Response time","Archive coverage"},values={"96%","4.2h","99.1%","78%","18m","100%"},bars={64,110,92,154,128,184,146,202}},
        Finance={metrics={"$48.2k","12","1.8 days","99.0%"},rows={"Approved invoices","Pending estimates","Budget variance","Reserve usage","Late receipts","Monthly close"},values={"42","12","-1.8%","68%","3","Ready"},bars={88,132,104,160,146,194,172,210}},
        Capacity={metrics={"78%","06","1.4 days","96.4%"},rows={"Assigned capacity","Unplanned work","Open requests","Available hours","Review backlog","Coverage"},values={"78%","9%","18","42h","6","96%"},bars={92,98,112,138,150,168,176,188}},
        Quality={metrics={"98.1%","04","3.1h","99.4%"},rows={"Validation pass rate","Duplicate rows","Missing references","Review time","Accepted exports","Audit coverage"},values={"98.1%","4","2","3.1h","42","99.4%"},bars={182,188,170,194,198,202,196,210}},
        Trends={metrics={"+6.4%","-12%","2.1 days","+3.2%"},rows={"Volume change","Queue change","Cycle trend","Quality trend","Archive trend","Response trend"},values={"+6.4%","-12%","-0.5d","+3.2%","+1.0%","-8m"},bars={54,76,96,116,138,158,180,204}},
        ["Saved Reports"]={metrics={"08","03","10:08","Ready"},rows={"Weekly summary","Finance snapshot","Capacity report","Quality review","Trend chart","Annual summary"},values={"Today","Today","Yesterday","Yesterday","Mon","Fri"},bars={78,104,126,144,166,180,190,202}},
    };
    screen.reportMetrics={};
    for i,m in ipairs(metricSpecs) do
        local card=WSPanel(screen,"",14+(i-1)*247,-58,232,86,{0.045,0.061,0.075});
        local title=WSLabel(card,m[1],12,-12,205,"GameFontNormalSmall",{0.56,0.69,0.76});
        local value=WSLabel(card,m[2],12,-38,205,"GameFontNormalLarge",{0.39,0.80,0.72});
        screen.reportMetrics[i]={title=title,value=value,base=m[2]};
    end
    local chart=WSPanel(screen,"Trend by period",14,-158,616,330);
    screen.reportBars={}; local bars={64,110,92,154,128,184,146,202};
    for i=1,8 do
        local x=24+(i-1)*70;
        local track=chart:CreateTexture(nil,"BACKGROUND"); track:SetPoint("BOTTOMLEFT",chart,"BOTTOMLEFT",x,38); track:SetWidth(34); track:SetHeight(210); track:SetTexture(0.075,0.10,0.13,1);
        local fill=chart:CreateTexture(nil,"ARTWORK"); fill:SetPoint("BOTTOMLEFT",chart,"BOTTOMLEFT",x,38); fill:SetWidth(34); fill:SetHeight(bars[i]); fill:SetTexture(0.19,0.61,0.58,1);
        local value=WSLabel(chart,tostring(42+i*6).."%",x-8,-40,52,"GameFontNormalSmall",{0.67,0.82,0.82},"CENTER");
        local month=WSLabel(chart,({"Mar","Apr","May","Jun","Jul","Aug","Sep","Oct"})[i],x-8,-292,52,"GameFontDisableSmall",{0.52,0.63,0.69},"CENTER");
        screen.reportBars[i]={fill=fill,value=value,month=month,base=bars[i],index=i};
    end
    local tablePanel=WSPanel(screen,"Summary rows",642,-158,368,330);
    local summaryNames={"Delivery on time","Review turnaround","Record accuracy","Capacity usage","Response time","Archive coverage"}; screen.reportRows={};
    for i=1,6 do
        local y=-38-(i-1)*42;
        local name=WSLabel(tablePanel,summaryNames[i],12,y,220,"GameFontNormalSmall",{0.76,0.83,0.87});
        local val=WSLabel(tablePanel,({"96%","4.2h","99.1%","78%","18m","100%"})[i],246,y,90,"GameFontNormalSmall",{0.40,0.78,0.66});
        screen.reportRows[i]={name=name,value=val,base=summaryNames[i]};
    end
    local filter=WSPanel(screen,"Report options",14,-502,996,94);
    WSLabel(filter,"Period",14,-18,60,"GameFontNormalSmall",{0.62,0.73,0.79});
    WSButton(filter,"7 days",74,-8,72,26,function() PV:SetWorkspaceState(tab,"report.period","7 days"); PV:SetFakeStatus("Report period set to seven days."); PV:RefreshWorkspaceScreen(tab); end);
    WSButton(filter,"30 days",154,-8,78,26,function() PV:SetWorkspaceState(tab,"report.period","30 days"); PV:SetFakeStatus("Report period set to thirty days."); PV:RefreshWorkspaceScreen(tab); end);
    WSButton(filter,"Quarter",240,-8,78,26,function() PV:SetWorkspaceState(tab,"report.period","Quarter"); PV:SetFakeStatus("Report period set to current quarter."); PV:RefreshWorkspaceScreen(tab); end);
    WSButton(filter,"Refresh",680,-8,86,26,function() PV:SetFakeStatus("Report data refreshed."); PV:RefreshWorkspaceScreen(tab); end,"accent");
    WSButton(filter,"Export report",776,-8,112,26,function() PV:SetFakeStatus("Report export prepared."); end,"positive");
    WSButton(filter,"Save preset",898,-8,82,26,function() PV:SetFakeStatus("Report preset saved."); end);
    screen.__pvRender=function()
        local category=PV:GetWorkspaceCategory(tab); screen.__pvHeaderTitle:SetText(category);
        local period=PV:GetWorkspaceState(tab,"report.period","30 days");
        local data=reportSets[category] or reportSets["Executive Summary"];
        for i,bar in ipairs(screen.reportBars) do
            local h=(data.bars[i] or bar.base); if period=="7 days" then h=math.max(40,h-42) elseif period=="Quarter" then h=math.min(214,h+24) end
            bar.fill:SetHeight(h); bar.value:SetText(tostring(math.floor(h/2.1)).."%");
        end
        for i,m in ipairs(screen.reportMetrics) do m.title:SetText(({"Primary metric","Open items","Cycle time","Quality"})[i]); m.value:SetText(data.metrics[i] or m.base); end
        for i,row in ipairs(screen.reportRows) do row.name:SetText(data.rows[i] or row.base); row.value:SetText(data.values[i] or "-"); end
    end;
end

local function WSBuildArchive(screen)
    local tab="Archive"; WSPageHeader(screen,tab,"Archive browser","Browse snapshots, retention records and restore points.");
    local tree=WSPanel(screen,"Locations",14,-56,188,548);
    local dirs={"Recent","Shared library","Documents","Reports","Snapshots","Signed copies","Old versions"}; screen.archiveDirs={};
    for i=1,#dirs do
        local index=i;
        screen.archiveDirs[i]=WSButton(tree,dirs[i],8,-34-(i-1)*38,170,30,function() PV:SetWorkspaceState(tab,"archive.folder",index); PV:SetWorkspaceState(tab,"archive.selected",1); PV:RefreshWorkspaceScreen(tab); PV:SetFakeStatus(dirs[index].." opened."); end);
    end
    local files=WSPanel(screen,"Stored items",214,-56,414,548);
    local fileNames={"Quarterly_summary.pdf","Meeting_notes.docx","Supplier_estimate.xlsx","Reference_packet.zip","Contact_register.csv","Policy_draft.docx","Schedule_outline.pdf","Signed_copy.pdf"}; screen.archiveRows={};
    for i=1,8 do
        local index=i;
        screen.archiveRows[i]=WSButton(files,"",8,-34-(i-1)*48,398,42,function() PV:SetWorkspaceState(tab,"archive.selected",index); PV:RefreshWorkspaceScreen(tab); PV:SetFakeStatus("Stored item selected."); end);
    end
    local detail=WSPanel(screen,"Item details",640,-56,370,548);
    screen.archiveName=WSLabel(detail,"Quarterly_summary.pdf",14,-38,330,"GameFontNormal",{0.87,0.91,0.94});
    screen.archiveType=WSLabel(detail,"PDF document  |  1.8 MB",14,-66,330,"GameFontDisableSmall",{0.53,0.66,0.72});
    WSLabel(detail,"Location",14,-104,100,"GameFontNormalSmall",{0.62,0.73,0.79});
    screen.archiveLocation=WSLabel(detail,"/Shared/Reports/2026",14,-124,330,"GameFontNormalSmall",{0.78,0.84,0.88});
    WSLabel(detail,"Retention",14,-158,100,"GameFontNormalSmall",{0.62,0.73,0.79});
    WSField(detail,screen,tab,"archive.retention","365 days",14,-170,330,26,false,false);
    WSLabel(detail,"Notes",14,-212,100,"GameFontNormalSmall",{0.62,0.73,0.79});
    WSField(detail,screen,tab,"archive.notes","Verified copy. Keep with the signed packet and review again next quarter.",14,-224,330,94,true,false);
    WSCheck(detail,screen,tab,"archive.protect","Protect from cleanup",true,14,-338,210);
    WSCheck(detail,screen,tab,"archive.notify","Notify before expiry",true,14,-370,210);
    WSButton(detail,"Restore copy",14,-414,108,28,function() PV:SetFakeStatus("A restore copy has been staged."); end,"positive");
    WSButton(detail,"Duplicate",132,-414,92,28,function() PV:SetFakeStatus("A duplicate copy has been staged."); end);
    WSButton(detail,"Compare",234,-414,88,28,function() PV:SetFakeStatus("Version comparison opened."); end,"accent");
    WSButton(detail,"Retention plan",14,-454,308,26,function() PV:SelectWorkspaceTab(tab,"Retention"); end);
    local namesByFolder={
            [1]=fileNames,[2]={"Shared_templates.zip","Team_bulletin.pdf","Reference_index.xlsx","Brand_palette.png","Schedule_notes.docx","Review_packet.pdf","Service_summary.csv","Meeting_room_list.xlsx"},
            [3]={"Quarterly_summary.pdf","Meeting_notes.docx","Supplier_estimate.xlsx","Contact_register.csv","Policy_draft.docx","Schedule_outline.pdf","Project_update.docx","Reference_packet.zip"},
            [4]={"Executive_summary.pdf","Finance_snapshot.xlsx","Capacity_report.pdf","Quality_review.csv","Trend_chart.pdf","Saved_report.docx","Monthly_digest.pdf","Annual_summary.pdf"},
            [5]={"Snapshot_2026_10_19.zip","Snapshot_2026_10_18.zip","Snapshot_2026_10_17.zip","Pre_review_copy.zip","Weekly_restore.zip","Monthly_restore.zip","Signed_set.zip","Reference_snapshot.zip"},
            [6]={"Signed_copy_01.pdf","Signed_copy_02.pdf","Approved_policy.pdf","Final_summary.pdf","Receipt_bundle.zip","Confirmed_schedule.pdf","Delivery_note.pdf","Review_signoff.pdf"},
            [7]={"Quarterly_summary_v4.pdf","Quarterly_summary_v3.pdf","Policy_draft_v2.docx","Policy_draft_v1.docx","Schedule_outline_v5.pdf","Reference_index_v2.xlsx","Old_contact_list.csv","Archive_manifest.txt"},
        };
    local namesByCategory={
        Snapshots=namesByFolder[5],
        Retention={"Expires_2026_10_25.pdf","Old_contact_list.csv","Policy_draft_v1.docx","Room_list_2025.xlsx","Quarterly_summary_v2.pdf","Signed_copy_2024.pdf","Archive_manifest_old.txt","Template_backup.zip"},
        ["Restore Queue"]={"Restore_request_1042","Restore_request_1041","Quarterly_summary_restore","Contact_register_restore","Policy_copy_restore","Reference_index_restore","Schedule_outline_restore","Signed_packet_restore"},
        ["Audit Trail"]={"File opened 10:08","Retention changed 09:54","Copy verified 09:41","Restore staged 09:12","Owner updated yesterday","Snapshot created yesterday","Access checked Monday","Cleanup deferred Friday"},
        Cleanup={"Duplicate_contact_list.csv","Temporary_export_04.zip","Old_template_copy.docx","Unused_snapshot_07.zip","Stale_report_draft.pdf","Expired_notice.txt","Old_schedule_copy.xlsx","Unreferenced_packet.zip"},
    };
    local archiveTypes={Snapshots="Snapshot bundle",Retention="Retention candidate",["Restore Queue"]="Restore request",["Audit Trail"]="Audit entry",Cleanup="Cleanup candidate"};
    screen.__pvRender=function()
        local category=PV:GetWorkspaceCategory(tab); screen.__pvHeaderTitle:SetText(category);
        local folder=tonumber(PV:GetWorkspaceState(tab,"archive.folder",1)) or 1;
        local names=(category=="File Browser" and namesByFolder[folder]) or namesByCategory[category] or namesByFolder[folder] or fileNames;
        local selected=tonumber(PV:GetWorkspaceState(tab,"archive.selected",1)) or 1; if selected<1 or selected>#names then selected=1; end
        for i,row in ipairs(screen.archiveRows) do row:SetWorkspaceText((i==selected and "> " or "   ")..(names[i] or "")); row:SetWorkspaceActive(i==selected); if names[i] then row:Show() else row:Hide() end end
        for i,b in ipairs(screen.archiveDirs) do b:SetWorkspaceActive(i==folder); end
        screen.archiveName:SetText(names[selected] or "Stored item");
        screen.archiveType:SetText((archiveTypes[category] or "Stored document").."  |  "..tostring(1.2+selected*0.3).." MB");
        screen.archiveLocation:SetText(category=="Audit Trail" and "/Audit/2026" or (category=="Restore Queue" and "/Restore queue" or (category=="Retention" and "/Retention review" or (category=="Cleanup" and "/Cleanup candidates" or ("/"..dirs[folder].."/2026")))));
    end;
end

local PV_WORKSPACE_BUILDERS = {
    Home=WSBuildHome, Mail=WSBuildMail, Documents=WSBuildDocuments, Calendar=WSBuildCalendar,
    Projects=WSBuildProjects, Data=WSBuildData, Operations=WSBuildOperations, Design=WSBuildDesign,
    Automation=WSBuildAutomation, Reports=WSBuildReports, Archive=WSBuildArchive,
};

function PV:BuildWorkspaceScreen(tabName)
    if not self.workspaceScreens then self.workspaceScreens = {}; end
    if self.workspaceScreens[tabName] then return self.workspaceScreens[tabName]; end
    local screen = CreateFrame("Frame", nil, self.decoyShell);
    RaiseChildFrame(screen, self.decoyShell, 8);
    screen:SetPoint("TOPLEFT", self.decoyShell, "TOPLEFT", 238, -94);
    screen:SetPoint("BOTTOMRIGHT", self.decoyShell, "BOTTOMRIGHT", -16, 44);
    screen.__pvRefreshers = {};
    self.workspaceScreens[tabName] = screen;
    local builder = PV_WORKSPACE_BUILDERS[tabName];
    if builder then builder(screen); end
    screen:Hide();
    return screen;
end

function PV:RefreshWorkspaceScreen(tabName)
    local screen = self.workspaceScreens and self.workspaceScreens[tabName];
    if not screen then return; end
    for _, refresh in ipairs(screen.__pvRefreshers or {}) do refresh(); end
    for _, render in ipairs(screen.__pvRenderers or {}) do render(); end
    if screen.__pvRender then screen.__pvRender(); end
end

function PV:SelectWorkspaceTab(tabName, category)
    self:NormalizeFakeSelection();
    local db = self:GetDB();
    if not self:IsInList(tabName, self:GetFakeTabNames(), false) then tabName = "Home"; end
    if db.fakeTab and db.fakeCategory then db.fakeCategories[db.fakeTab] = db.fakeCategory; end
    db.fakeTab = tabName;
    local cats = self:GetFakeCategories(tabName);
    local nextCategory = category or db.fakeCategories[tabName];
    if not self:IsInList(nextCategory, cats, true) then nextCategory = cats[1][1]; end
    db.fakeCategories[tabName] = nextCategory; db.fakeCategory = nextCategory;
    self:BuildWorkspaceScreen(tabName);
    for name, frame in pairs(self.workspaceScreens or {}) do if name == tabName then frame:Show(); else frame:Hide(); end end
    self:UpdateDecoyNavigation();
    self:RefreshWorkspaceScreen(tabName);
    self:UpdatePanelOpacity();
end

function PV:SelectWorkspaceCategory(category)
    local db = self:GetDB(); local tabName = db.fakeTab;
    if not self:IsInList(category, self:GetFakeCategories(tabName), true) then return; end
    db.fakeCategory = category; db.fakeCategories[tabName] = category;
    self:UpdateDecoyNavigation(); self:RefreshWorkspaceScreen(tabName);
    self:SetFakeStatus(category.." opened.");
end

function PV:UpdateDecoyNavigation()
    local db = self:GetDB();
    for i, button in ipairs(self.decoyTabButtons or {}) do
        local spec = PV_WORKSPACE_TABS[i];
        if spec then button:SetWorkspaceText(spec.name); button:SetWorkspaceActive(spec.name == db.fakeTab); end
    end
    if self.decoyLeftTitle then self.decoyLeftTitle:SetText(string.upper(db.fakeTab or "Navigation")); end
    local categories = self:GetFakeCategories(db.fakeTab);
    for i, row in ipairs(self.decoyCategoryRows or {}) do
        local item = categories[i];
        if item then row:SetWorkspaceText(item[1]); row:SetWorkspaceActive(item[1] == db.fakeCategory); row:Show(); row.__pvCategory = item[1];
        else row:Hide(); row.__pvCategory = nil; end
    end
end

function PV:BuildDecoy(parent)
    self:NormalizeFakeSelection();
    local db = self:GetDB();
    local f = self.decoyShell;
    if not f then
        self.__pvBuildingFake = true;
        f = CreateFrame("Frame", nil, parent); RaiseChildFrame(f, parent, 10);
        self.decoyShell = f; self.decoy = f;
        MakeFlatBackdrop(f, db.panelOpacity or 1, 0.018, 0.026, 0.034);
        self:RegisterOpacityFrame(f, 0.018, 0.026, 0.034);

        local titleBar = WSPanel(f, "", 8, -8, 1264, 40, {0.025,0.037,0.048});
        self.decoyTitleBar = titleBar;
        local brand = WSLabel(titleBar, db.overlayText or "NORTHSTAR  /  OPERATIONS WORKSPACE", 14, -11, 570, "GameFontNormalLarge", {0.89,0.94,0.96});
        self.decoyTitle = brand;
        self.decoyMeta = WSLabel(titleBar, "LOCAL PROFILE   |   SYNC READY   |   11 MODULES", 780, -14, 450, "GameFontDisableSmall", {0.47,0.68,0.72}, "RIGHT");

        self.decoyTabButtons = {};
        for i, spec in ipairs(PV_WORKSPACE_TABS) do
            local index=i; local button=WSButton(f,spec.name,16+(i-1)*112,-56,104,26,function()
                PV:SelectWorkspaceTab(PV_WORKSPACE_TABS[index].name);
                PV:SetFakeStatus(PV_WORKSPACE_TABS[index].name.." workspace opened.");
            end);
            self.decoyTabButtons[i]=button;
        end

        local left = WSPanel(f, "", 16, -88, 210, 626, {0.030,0.042,0.054});
        self.decoyLeftPanel = left;
        self.decoyLeftTitle = WSLabel(left,"NAVIGATION",10,-10,186,"GameFontNormalSmall",{0.48,0.69,0.75});
        self.decoyCategoryRows = {};
        for i=1,6 do
            local index=i;
            local row=WSButton(left,"",8,-32-(i-1)*32,194,27,function(selfRow) PV:SelectWorkspaceCategory(selfRow.__pvCategory); end);
            self.decoyCategoryRows[i]=row;
        end
        local pinned=WSPanel(left,"Pinned",8,-236,194,150,{0.040,0.054,0.067});
        WSButton(pinned,"Inbox",8,-30,178,24,function() PV:SelectWorkspaceTab("Mail","Inbox"); end);
        WSButton(pinned,"Draft documents",8,-60,178,24,function() PV:SelectWorkspaceTab("Documents","Drafts"); end);
        WSButton(pinned,"Weekly planner",8,-90,178,24,function() PV:SelectWorkspaceTab("Calendar","Week View"); end);
        local profile=WSPanel(left,"Local profile",8,-398,194,132,{0.040,0.054,0.067});
        WSLabel(profile,"Northstar Office",10,-30,170,"GameFontNormalSmall",{0.82,0.88,0.91});
        WSLabel(profile,"Workspace: Personal",10,-52,170,"GameFontDisableSmall",{0.54,0.67,0.72});
        self.profileStatus=WSLabel(profile,"Sync: Ready",10,-76,170,"GameFontNormalSmall",{0.39,0.76,0.62});
        WSButton(profile,"Check sync",10,-96,170,22,function() PV:SetWorkspaceState("Home","profile.sync",true); PV.profileStatus:SetText("Sync: Checked"); PV:SetFakeStatus("Local workspace sync checked."); end,"accent");
        local recent=WSPanel(left,"Recent",8,-542,194,70,{0.040,0.054,0.067});
        WSLabel(recent,"Last report: weekly summary",8,-28,176,"GameFontDisableSmall",{0.61,0.72,0.77});
        WSButton(recent,"Open report",8,-42,178,22,function() PV:SelectWorkspaceTab("Reports","Saved Reports"); end,"accent");

        local bottom=WSPanel(f,"",8,-724,1264,28,{0.022,0.032,0.042});
        bottom:ClearAllPoints(); bottom:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",8,8); bottom:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-8,8); bottom:SetHeight(28); self.decoyBottom=bottom;
        self.fakeStatus=WSLabel(bottom,"Ready  |  Local changes are stored in this session.",12,-8,650,"GameFontDisableSmall",{0.55,0.69,0.74});
        local save=WSButton(bottom,"Save view",0,0,88,22,function() local d=PV:GetDB(); PV:SetWorkspaceState(d.fakeTab,"view.saved",d.fakeCategory); PV:SetFakeStatus("Current view saved to the local workspace."); end,"positive"); save:ClearAllPoints(); save:SetPoint("RIGHT",bottom,"RIGHT",-370,0);
        local guide=WSButton(bottom,"Quick guide",0,0,92,22,function() PV:ToggleWorkspaceHelp(); end); guide:ClearAllPoints(); guide:SetPoint("RIGHT",bottom,"RIGHT",-272,0);
        local refresh=WSButton(bottom,"Refresh",0,0,82,22,function() PV:RefreshWorkspaceScreen(PV:GetDB().fakeTab); PV:SetFakeStatus("Current view refreshed."); end,"accent"); refresh:ClearAllPoints(); refresh:SetPoint("RIGHT",bottom,"RIGHT",-184,0);
        local close=WSButton(bottom,"Hide",0,0,76,22,function() PV:Hide(); end); close:ClearAllPoints(); close:SetPoint("RIGHT",bottom,"RIGHT",-92,0);
        local config=WSButton(bottom,"Settings",0,0,80,22,function() PV:OpenConfig(); end); config:ClearAllPoints(); config:SetPoint("RIGHT",bottom,"RIGHT",-8,0);
        self.__pvBuildingFake=nil;
    end
    self.decoy = f; f:Show();
    if self.decoyTitle then self.decoyTitle:SetText(db.overlayText or "NORTHSTAR  /  OPERATIONS WORKSPACE"); end
    self:UpdateDecoyGeometry(); self:UpdateMouseBlocking();
    self:NormalizeFakeSelection();
    self:SelectWorkspaceTab(db.fakeTab or "Home", db.fakeCategory);
    self:UpdatePanelOpacity();
end

function PV:ToggleWorkspaceHelp()
    if not self.decoyShell then return; end
    if self.workspaceHelpFrame and self.workspaceHelpFrame:IsShown() then self.workspaceHelpFrame:Hide(); return; end
    if not self.workspaceHelpFrame then
        local help=WSPanel(self.decoyShell,"",330,-180,620,360,{0.035,0.048,0.061});
        RaiseChildFrame(help,self.decoyShell,40); self.workspaceHelpFrame=help;
        WSLabel(help,"WORKSPACE QUICK GUIDE",18,-20,560,"GameFontNormalLarge",{0.88,0.93,0.96});
        WSLabel(help,"A few useful shortcuts for moving around this workspace:",18,-52,570,"GameFontNormalSmall",{0.65,0.75,0.80});
        local lines={"Home keeps your queue, recent activity and pinned areas together.","Mail supports message selection, search, follow-up flags and local drafts.","Documents keeps separate drafts for each item and category.","Calendar blocks can be cycled between planned, reserved and available.","Project cards move between columns when selected.","Data fields, checks, sliders and notes retain their local values.","No changes are sent outside this window; actions update the local preview only."};
        for i,line in ipairs(lines) do WSLabel(help,"-  "..line,20,-82-(i-1)*29,574,"GameFontNormalSmall",{0.77,0.84,0.88}); end
        WSButton(help,"Close guide",492,-322,106,26,function() help:Hide(); end,"accent");
    end
    self.workspaceHelpFrame:Show();
end

function PV:BuildSimple(parent, text)
    local f = self.simpleFrame;
    if not f then
        self.__pvBuildingFake = true;
        f = CreateFrame("Frame", nil, parent);
        self.simpleFrame = f;
        RaiseChildFrame(f, parent, 10);
        f:SetAllPoints(parent);
        MakeFlatBackdrop(f, 1, 0, 0, 0);
        self:RegisterOpacityFrame(f, 0, 0, 0);

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge");
        self.simpleTitle = title;
        title:SetPoint("CENTER", f, "CENTER", 0, 34);
        local sub = f:CreateFontString(nil, "OVERLAY", "GameFontDisable");
        self.simpleSub = sub;
        sub:SetPoint("TOP", title, "BOTTOM", 0, -12);
        sub:SetText("Local workspace is in focus mode. Background services remain paused.");
        local action = MakeFakeButton(f, "Resume Queue", 0, 0, 120, 24, function(selfButton)
            selfButton:SetText("Queued");
            PV:SetFakeStatus("Resume request staged.");
        end);
        action:ClearAllPoints(); action:SetPoint("TOP", sub, "BOTTOM", -66, -22);
        local audit = MakeFakeButton(f, "Review Status", 0, 0, 120, 24, function(selfButton)
            selfButton:SetText("Reviewed");
            PV:SetFakeStatus("Status review completed.");
        end);
        audit:ClearAllPoints(); audit:SetPoint("TOP", sub, "BOTTOM", 66, -22);
        self.__pvBuildingFake = nil;
    end
    self.decoy = f;
    self.simpleTitle:SetText(text or (self:GetDB().overlayText or "Northstar Operations Workspace"));
    f:Show();
    self:UpdateMouseBlocking();
    self:UpdatePanelOpacity();
end

function PV:BuildLog(parent)
    local db = self:GetDB();
    local f = self.logFrame;
    if not f then
        self.__pvBuildingFake = true;
        f = CreateFrame("Frame", nil, parent);
        self.logFrame = f;
        RaiseChildFrame(f, parent, 10);
        f:SetPoint("TOPLEFT", parent, "TOPLEFT", 10, -10);
        f:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -10, 10);
        MakeBackdrop(f, db.panelOpacity or 1, 0.003, 0.003, 0.003);
        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge");
        self.logTitle = title;
        title:SetPoint("TOP", f, "TOP", 0, -16);
        local headers = { "Time", "Source", "Service", "Priority", "Message", "State" };
        for i, h in ipairs(headers) do
            local fs = MakeLabel(f, h, 24 + (i - 1) * 150, -54, "GameFontNormalSmall", 140);
            fs:SetTextColor(0.35, 0.8, 1);
        end
        local messages = { "Reloaded cache segment", "Applied display rule", "Queued profile save", "Filtered service event", "Resolved service alias", "Validated layout anchor" };
        for r = 1, 28 do
            local y = -78 - (r - 1) * 23;
            MakeLabel(f, "13:"..string.format("%02d", r), 24, y, "GameFontDisableSmall", 140);
            MakeLabel(f, "System", 174, y, "GameFontDisableSmall", 140);
            MakeLabel(f, "Display", 324, y, "GameFontDisableSmall", 140);
            MakeLabel(f, tostring((r % 5) + 1), 474, y, "GameFontDisableSmall", 140);
            MakeLabel(f, messages[(r % #messages) + 1], 624, y, "GameFontDisableSmall", 300);
            MakeFakeButton(f, (r % 3 == 0) and "Pending" or "OK", 1110, y + 4, 78, 18);
        end
        local close = MakeRealButton(f, "Close", 0, 0, 96, 22, function() PV:Hide(); end);
        close:ClearAllPoints();
        close:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 16);
        self.__pvBuildingFake = nil;
    end
    self.decoy = f;
    self.logTitle:SetText(db.overlayText or "Session Log Viewer");
    f:Show();
    self:UpdateMouseBlocking();
    self:UpdatePanelOpacity();
end

function PV:HideOverlayStyleFrames()
    if self.decoyShell then self.decoyShell:Hide(); end
    if self.simpleFrame then self.simpleFrame:Hide(); end
    if self.logFrame then self.logFrame:Hide(); end
    self.decoy = nil;
end

function PV:RebuildOverlayContent()
    if not self.overlay then return; end
    local db = self:GetDB();
    self:HideOverlayStyleFrames();
    if db.style == "blank" then
        -- Background only.
    elseif db.style == "simple" then
        self:BuildSimple(self.overlay, db.overlayText or "Northstar Operations Workspace");
    elseif db.style == "log" then
        self:BuildLog(self.overlay);
    else
        self:BuildDecoy(self.overlay);
    end
    self:UpdateMouseBlocking();
end

function PV:CreateOverlay()
    if self.overlay then return; end
    local o = CreateFrame("Frame", "PrivacyVeilOverlay", UIParent);
    self.overlay = o;
    o:SetAllPoints(UIParent);
    o:SetFrameStrata("TOOLTIP");
    o:SetFrameLevel(9999);
    o:Hide();

    local bg = o:CreateTexture(nil, "BACKGROUND");
    o.bg = bg;
    bg:SetAllPoints(o);

    local solidCover = o:CreateTexture(nil, "BORDER");
    o.solidCover = solidCover;
    solidCover:SetAllPoints(o);
    solidCover:SetTexture(0, 0, 0, 1);
    solidCover:Hide();
    self:SetBackgroundColor();

    o:SetScript("OnShow", function()
        PV:SetBackgroundColor();
        PV:RebuildOverlayContent();
        PV:UpdateEscapeRegistration();
        PV:UpdateMouseBlocking();
        PV:UpdateSoundState();
        PV:UpdateDecoyGeometry();
    end);
    o:SetScript("OnHide", function()
        PV:RestoreSound();
    end);
    o:SetScript("OnSizeChanged", function()
        if o:IsShown() then PV:UpdateDecoyGeometry(); end
    end);
end

function PV:Show()
    self:CreateOverlay();
    self.overlay:Show();
end

function PV:Hide()
    if self.overlay then self.overlay:Hide(); end
end

function PV:Toggle()
    self:CreateOverlay();
    if self.overlay:IsShown() then self:Hide(); else self:Show(); end
end

function PrivacyVeil_Toggle()
    if PrivacyVeil and PrivacyVeil.Toggle then PrivacyVeil:Toggle(); end
end

function PV:ClearPrivacyBindings(exceptKey)
    if not GetBindingKey then return; end
    local keys = { GetBindingKey("PRIVACYVEIL_TOGGLE") };
    for _, boundKey in ipairs(keys) do
        if boundKey and boundKey ~= "" and boundKey ~= exceptKey then
            SetBinding(boundKey);
        end
    end
end

function PV:ApplyBinding(key, force)
    key = key or self:GetDB().emergencyKey or "CTRL-1";
    key = string.upper(tostring(key));
    key = string.gsub(key, "^%s+", "");
    key = string.gsub(key, "%s+$", "");
    if key == "" then
        Print("Emergency key cannot be empty.");
        return false;
    end
    local current = GetBindingAction(key);
    if current and current ~= "" and current ~= "PRIVACYVEIL_TOGGLE" and not force then
        Print(key.." is already bound to "..current..". Enable overwrite or pick another key.");
        return false;
    end

    local ok = SetBinding(key, "PRIVACYVEIL_TOGGLE");
    if not ok then
        Print("Could not bind "..key..". The previous PrivacyVeil binding was kept.");
        return false;
    end

    self:ClearPrivacyBindings(key);
    SaveBindings(GetCurrentBindingSet());
    self:GetDB().emergencyKey = key;
    Print("Emergency key set to "..key..".");
    return true;
end

function PV:TryFirstBinding()
    local db = self:GetDB();
    if not db.bindOnFirstLoad or db.bindingInitialized then return; end
    local key = db.emergencyKey or "CTRL-1";
    local current = GetBindingAction(key);
    if not current or current == "" or current == "PRIVACYVEIL_TOGGLE" then
        self:ApplyBinding(key, true);
    else
        Print("Default key "..key.." is already in use. Set PrivacyVeil key in /pv config.");
    end
    db.bindingInitialized = true;
end

function PV:NormalizePrivacyBindings()
    local db = self:GetDB();
    local key = db.emergencyKey;
    if key and key ~= "" and GetBindingAction(key) == "PRIVACYVEIL_TOGGLE" then
        self:ClearPrivacyBindings(key);
        SaveBindings(GetCurrentBindingSet());
    end
end

function PV:UpdateMinimapButtonPosition()
    if not self.minimapButton then return; end
    local db = self:GetDB();
    local angle = math.rad(db.minimapAngle or 225);
    local x = math.cos(angle) * 80;
    local y = math.sin(angle) * 80;
    self.minimapButton:ClearAllPoints();
    self.minimapButton:SetPoint("CENTER", Minimap, "CENTER", x, y);
    if db.showMinimap then self.minimapButton:Show(); else self.minimapButton:Hide(); end
end

function PV:CreateMinimapButton()
    if self.minimapButton then return; end
    local b = CreateFrame("Button", "PrivacyVeilMinimapButton", Minimap);
    self.minimapButton = b;
    b:SetWidth(31); b:SetHeight(31);
    b:SetFrameStrata("MEDIUM");
    b:SetFrameLevel(8);
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp");
    b:RegisterForDrag("LeftButton");

    local icon = b:CreateTexture(nil, "BACKGROUND");
    icon:SetTexture("Interface\\Icons\\INV_Misc_Eye_01");
    icon:SetPoint("TOPLEFT", b, "TOPLEFT", 7, -6);
    icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -7, 7);
    b.icon = icon;

    local border = b:CreateTexture(nil, "OVERLAY");
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder");
    border:SetWidth(53); border:SetHeight(53);
    border:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0);

    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight");

    b:SetScript("OnClick", function(_, button)
        if button == "RightButton" then PV:OpenConfig(); else PV:Toggle(); end
    end);
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT");
        GameTooltip:AddLine("Privacy Veil");
        GameTooltip:AddLine("Left-click: toggle overlay", 1, 1, 1);
        GameTooltip:AddLine("Right-click: config", 1, 1, 1);
        GameTooltip:AddLine("Drag: move button", 0.7, 0.7, 0.7);
        GameTooltip:Show();
    end);
    b:SetScript("OnLeave", function() GameTooltip:Hide(); end);
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local x, y = GetCursorPosition();
            local scale = Minimap:GetEffectiveScale();
            x, y = x / scale, y / scale;
            local cx, cy = Minimap:GetCenter();
            local angle = math.deg(Atan2(y - cy, x - cx));
            PrivacyVeilDB.minimapAngle = angle;
            PV:UpdateMinimapButtonPosition();
        end);
    end);
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil); end);

    self:UpdateMinimapButtonPosition();
end

function PV:CreateLDB()
    if self.ldb then return true; end
    if not LibStub then return false; end
    local LDB = LibStub:GetLibrary("LibDataBroker-1.1", true);
    if not LDB then return false; end
    self.ldb = LDB:NewDataObject("PrivacyVeil", {
        type = "data source",
        text = "PrivacyVeil",
        icon = "Interface\\Icons\\INV_Misc_Eye_01",
        OnClick = function(_, button)
            if button == "RightButton" then PV:OpenConfig(); else PV:Toggle(); end
        end,
        OnTooltipShow = function(tt)
            tt:AddLine("Privacy Veil");
            tt:AddLine("Left-click: toggle overlay", 1, 1, 1);
            tt:AddLine("Right-click: config", 1, 1, 1);
        end,
    });
    return self.ldb and true or false;
end

function PV:CycleStyle()
    local db = self:GetDB();
    if db.style == "decoy" then db.style = "log";
    elseif db.style == "log" then db.style = "simple";
    elseif db.style == "simple" then db.style = "blank";
    else db.style = "decoy"; end
    self:RefreshConfigFrame();
    if self.overlay and self.overlay:IsShown() then self:RebuildOverlayContent(); end
end

function PV:ApplyNumberFromBox(box, key, minValue, maxValue, fallback)
    local db = self:GetDB();
    db[key] = Clamp(box and box:GetText(), minValue, maxValue, fallback);
    if box then box:SetText(FormatNumber(db[key])); box:SetCursorPosition(0); end
    if key == "panelOpacity" then
        self:UpdatePanelOpacity();
    else
        self:SetBackgroundColor();
    end
end

function PV:ApplyColorFromBoxes()
    local db = self:GetDB();
    db.color.r = Clamp(self.configRedBox and self.configRedBox:GetText(), 0, 1, db.color.r or 0);
    db.color.g = Clamp(self.configGreenBox and self.configGreenBox:GetText(), 0, 1, db.color.g or 0);
    db.color.b = Clamp(self.configBlueBox and self.configBlueBox:GetText(), 0, 1, db.color.b or 0);
    self:SetBackgroundColor();
    self:RefreshConfigFrame();
end

function PV:ApplyLiveSettings(rebuildContent)
    self:UpdateEscapeRegistration();
    self:UpdateMinimapButtonPosition();
    self:SetBackgroundColor();
    self:UpdatePanelOpacity();
    self:UpdateMouseBlocking();
    self:UpdateSoundState();
    self:UpdateDecoyGeometry();
    if rebuildContent and self.overlay and self.overlay:IsShown() then self:RebuildOverlayContent(); end
end

function PV:ResetDefaults()
    local oldDB = self:GetDB();
    local preservedFakeStates = oldDB.fakeStates;
    local preservedTab = oldDB.fakeTab;
    local preservedCategory = oldDB.fakeCategory;
    local preservedCategories = oldDB.fakeCategories;
    self:RestoreSound();
    self:ClearPrivacyBindings(nil);
    SaveBindings(GetCurrentBindingSet());
    PrivacyVeilDB = CopyDefaults(DEFAULTS, {});
    PrivacyVeilDB.fakeStates = preservedFakeStates or {};
    PrivacyVeilDB.fakeTab = preservedTab or DEFAULTS.fakeTab;
    PrivacyVeilDB.fakeCategory = preservedCategory or DEFAULTS.fakeCategory;
    PrivacyVeilDB.fakeCategories = preservedCategories or {};
    local db = self:GetDB();
    db.bindingInitialized = true;
    local bound = self:ApplyBinding(db.emergencyKey or DEFAULTS.emergencyKey, false);
    if not bound then
        Print("Default key is already in use; PrivacyVeil was reset without replacing that binding.");
    end
    self:ApplyLiveSettings(true);
    self:RefreshConfigFrame();
    Print("Settings reset.");
end

-- Standalone configuration shell. The layout borrows general UI ideas from
-- full-suite addon configuration windows (tree navigation, inline groups,
-- dense dark panels, live previews) without depending on their libraries or assets.
local CFG = {
    bg = {0.018, 0.020, 0.024},
    panel = {0.032, 0.036, 0.043},
    panel2 = {0.045, 0.050, 0.060},
    border = {0.18, 0.21, 0.25},
    accent = {0.20, 0.62, 0.95},
    accent2 = {0.30, 0.82, 0.56},
    text = {0.92, 0.94, 0.97},
    muted = {0.56, 0.61, 0.68},
    warning = {1.00, 0.67, 0.22},
};

local function ConfigBackdrop(frame, r, g, b, alpha, border)
    frame:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    });
    frame:SetBackdropColor(r or CFG.panel[1], g or CFG.panel[2], b or CFG.panel[3], alpha or 0.98);
    local bc = border or CFG.border;
    frame:SetBackdropBorderColor(bc[1], bc[2], bc[3], 1);
end

local function ConfigLabel(parent, text, x, y, font, width, color)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormalSmall");
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y);
    if width then fs:SetWidth(width); fs:SetJustifyH("LEFT"); end
    fs:SetText(text or "");
    color = color or CFG.text;
    fs:SetTextColor(color[1], color[2], color[3]);
    return fs;
end

local function ConfigSection(parent, title, subtitle, x, y, w, h)
    local f = CreateFrame("Frame", nil, parent);
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y);
    f:SetWidth(w); f:SetHeight(h);
    ConfigBackdrop(f, CFG.panel[1], CFG.panel[2], CFG.panel[3], 0.98);
    local t = ConfigLabel(f, title, 16, -14, "GameFontNormal", w - 32, CFG.text);
    if subtitle and subtitle ~= "" then
        local st = ConfigLabel(f, subtitle, 16, -36, "GameFontDisableSmall", w - 32, CFG.muted);
        st:SetJustifyV("TOP");
    end
    return f;
end

local function ConfigButton(parent, text, x, y, w, h, handler, accent)
    local b = CreateFrame("Button", nil, parent);
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y);
    b:SetWidth(w or 100); b:SetHeight(h or 26);
    b:EnableMouse(true); b:RegisterForClicks("AnyUp");
    ConfigBackdrop(b, CFG.panel2[1], CFG.panel2[2], CFG.panel2[3], 1, CFG.border);
    local label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall");
    label:SetPoint("CENTER", b, "CENTER", 0, 0);
    label:SetText(text or "Button");
    label:SetTextColor(CFG.text[1], CFG.text[2], CFG.text[3]);
    b.label = label;
    local hi = b:CreateTexture(nil, "HIGHLIGHT");
    hi:SetAllPoints(b); hi:SetTexture((accent or CFG.accent)[1], (accent or CFG.accent)[2], (accent or CFG.accent)[3], 0.15);
    b:SetScript("OnMouseDown", function(self) self:SetBackdropBorderColor(CFG.accent[1], CFG.accent[2], CFG.accent[3], 1); end);
    b:SetScript("OnMouseUp", function(self) self:SetBackdropBorderColor(CFG.border[1], CFG.border[2], CFG.border[3], 1); end);
    b:SetScript("OnClick", handler);
    b.SetText = function(self, value) if self.label then self.label:SetText(value or ""); end end;
    b.GetText = function(self) return self.label and self.label:GetText() or ""; end;
    return b;
end

local function ConfigSwitch(parent, labelText, descText, x, y, w, checked, handler)
    local cb = CreateFrame("CheckButton", nil, parent);
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y);
    cb:SetWidth(w or 330); cb:SetHeight(descText and 44 or 28);
    cb:EnableMouse(true); cb:RegisterForClicks("AnyUp");

    local box = CreateFrame("Frame", nil, cb);
    box:SetWidth(42); box:SetHeight(20);
    box:SetPoint("LEFT", cb, "LEFT", 0, descText and 5 or 0);
    ConfigBackdrop(box, 0.08, 0.09, 0.11, 1, CFG.border);
    local fill = box:CreateTexture(nil, "ARTWORK");
    fill:SetPoint("TOPLEFT", box, "TOPLEFT", 3, -3);
    fill:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -3, 3);
    cb.__pvSwitchFill = fill;

    local knob = box:CreateTexture(nil, "OVERLAY");
    knob:SetWidth(12); knob:SetHeight(12);
    knob:SetTexture(0.92, 0.94, 0.97, 1);
    cb.__pvSwitchKnob = knob;
    cb.__pvSwitchBox = box;

    local label = cb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall");
    label:SetPoint("TOPLEFT", cb, "TOPLEFT", 56, descText and -2 or -7);
    label:SetText(labelText or "Option");
    label:SetTextColor(CFG.text[1], CFG.text[2], CFG.text[3]);
    cb.label = label;
    if descText then
        local desc = cb:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall");
        desc:SetPoint("TOPLEFT", cb, "TOPLEFT", 56, -20);
        desc:SetWidth((w or 330) - 60);
        desc:SetJustifyH("LEFT");
        desc:SetText(descText);
        desc:SetTextColor(CFG.muted[1], CFG.muted[2], CFG.muted[3]);
        cb.desc = desc;
    end

    local function UpdateVisual(self)
        self.__pvSwitchFill:ClearAllPoints();
        self.__pvSwitchFill:SetPoint("TOPLEFT", self.__pvSwitchBox, "TOPLEFT", 3, -3);
        self.__pvSwitchFill:SetPoint("BOTTOMRIGHT", self.__pvSwitchBox, "BOTTOMRIGHT", -3, 3);
        if self:GetChecked() then
            self.__pvSwitchFill:SetTexture(CFG.accent2[1], CFG.accent2[2], CFG.accent2[3], 0.78);
            self.__pvSwitchKnob:ClearAllPoints();
            self.__pvSwitchKnob:SetPoint("RIGHT", self.__pvSwitchBox, "RIGHT", -5, 0);
        else
            self.__pvSwitchFill:SetTexture(0.16, 0.18, 0.21, 1);
            self.__pvSwitchKnob:ClearAllPoints();
            self.__pvSwitchKnob:SetPoint("LEFT", self.__pvSwitchBox, "LEFT", 5, 0);
        end
    end
    cb.__pvUpdateVisual = UpdateVisual;
    cb:SetChecked(checked and true or false);
    UpdateVisual(cb);
    cb:SetScript("OnClick", function(self)
        UpdateVisual(self);
        if handler then handler(self, self:GetChecked() and true or false); end
    end);
    local oldSetChecked = cb.SetChecked;
    cb.SetChecked = function(self, value)
        oldSetChecked(self, value and true or false);
        UpdateVisual(self);
    end;
    return cb;
end

local configSliderCounter = 0;
local function ConfigSlider(parent, title, x, y, w, minValue, maxValue, step, value, handler)
    configSliderCounter = configSliderCounter + 1;
    local wrap = CreateFrame("Frame", nil, parent);
    wrap:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y);
    wrap:SetWidth(w); wrap:SetHeight(52);
    local label = ConfigLabel(wrap, title, 0, 0, "GameFontNormalSmall", w - 70, CFG.text);
    local valueText = ConfigLabel(wrap, FormatNumber(value), w - 64, 0, "GameFontHighlightSmall", 64, CFG.accent);
    valueText:SetJustifyH("RIGHT");

    local s = CreateFrame("Slider", "PrivacyVeilConfigSlider"..configSliderCounter, wrap);
    s:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, -24);
    s:SetWidth(w); s:SetHeight(18);
    s:SetOrientation("HORIZONTAL");
    s:SetMinMaxValues(minValue, maxValue);
    s:SetValueStep(step);
    local track = s:CreateTexture(nil, "BACKGROUND");
    track:SetPoint("LEFT", s, "LEFT", 0, 0); track:SetPoint("RIGHT", s, "RIGHT", 0, 0); track:SetHeight(6);
    track:SetTexture(0.11, 0.13, 0.16, 1);
    local thumb = s:CreateTexture(nil, "OVERLAY");
    thumb:SetTexture(CFG.accent[1], CFG.accent[2], CFG.accent[3], 1);
    thumb:SetWidth(14); thumb:SetHeight(18);
    s:SetThumbTexture(thumb);
    s.valueText = valueText;
    s:SetValue(value);
    s:SetScript("OnValueChanged", function(self, val)
        val = Clamp(val, minValue, maxValue, value);
        self.valueText:SetText(FormatNumber(val));
        if handler then handler(val); end
    end);
    return s;
end

local function ConfigField(parent, value, x, y, w, onEnter)
    return MakeCustomEditBox(parent, value, x, y, w, 26, false, onEnter);
end

local function ConfigCard(parent, title, value, x, y, w, color)
    local f = CreateFrame("Frame", nil, parent);
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y);
    f:SetWidth(w); f:SetHeight(72);
    ConfigBackdrop(f, CFG.panel2[1], CFG.panel2[2], CFG.panel2[3], 1);
    local t = ConfigLabel(f, title, 12, -12, "GameFontDisableSmall", w - 24, CFG.muted);
    local v = ConfigLabel(f, value, 12, -34, "GameFontNormal", w - 24, color or CFG.accent);
    f.value = v;
    return f;
end

function PV:UpdateConfigGeometry()
    if not self.configFrame then return; end
    local pw = UIParent:GetWidth() or 1024;
    local ph = UIParent:GetHeight() or 768;
    local scale = math.min(1, math.max(0.52, (pw - 20) / 1060), math.max(0.52, (ph - 20) / 720));
    self.configFrame:SetScale(scale);
    self.configFrame:ClearAllPoints();
    self.configFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0);
end

function PV:SelectConfigPage(pageName)
    if not self.configFrame or not self.configFrame.pages then return; end
    if not self.configFrame.pages[pageName] then pageName = "General"; end
    local db = self:GetDB();
    db.configPage = pageName;
    for name, page in pairs(self.configFrame.pages) do
        if name == pageName then page:Show(); else page:Hide(); end
    end
    for name, button in pairs(self.configFrame.navButtons or {}) do
        if name == pageName then
            button:SetBackdropColor(0.055, 0.095, 0.14, 1);
            button:SetBackdropBorderColor(CFG.accent[1], CFG.accent[2], CFG.accent[3], 1);
            button.accent:Show();
            button.label:SetTextColor(1, 1, 1);
        else
            button:SetBackdropColor(CFG.panel[1], CFG.panel[2], CFG.panel[3], 0.96);
            button:SetBackdropBorderColor(CFG.border[1], CFG.border[2], CFG.border[3], 1);
            button.accent:Hide();
            button.label:SetTextColor(CFG.text[1], CFG.text[2], CFG.text[3]);
        end
    end
    if self.configPageTitle then self.configPageTitle:SetText(pageName); end
    self:RefreshConfigFrame();
end

function PV:RefreshConfigPreview()
    if not self.configPreview then return; end
    local db = self:GetDB();
    local c = db.color or DEFAULTS.color;
    if self.configPreview.bg then self.configPreview.bg:SetTexture(c.r or 0, c.g or 0, c.b or 0, db.opacity or DEFAULTS.opacity); end
    if self.configPreview.panel then self.configPreview.panel:SetBackdropColor(0.035, 0.04, 0.05, db.panelOpacity or DEFAULTS.panelOpacity); end
    if self.configPreview.title then self.configPreview.title:SetText(db.overlayText or "Northstar Operations Workspace"); end
end

function PV:CreateConfigFrame()
    if self.configFrame then return; end
    local f = CreateFrame("Frame", "PrivacyVeilConfigFrame", UIParent);
    self.configFrame = f;
    f:SetWidth(1060); f:SetHeight(720);
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0);
    f:SetFrameStrata("DIALOG"); f:SetFrameLevel(100);
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton");
    if f.SetClampedToScreen then f:SetClampedToScreen(true); end
    f:SetScript("OnDragStart", function(self) self:StartMoving(); end);
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); end);
    f:SetScript("OnShow", function() PV:UpdateConfigGeometry(); PV:SelectConfigPage(PV:GetDB().configPage or "General"); end);
    f:Hide();
    ConfigBackdrop(f, CFG.bg[1], CFG.bg[2], CFG.bg[3], 1);

    -- Header
    local header = CreateFrame("Frame", nil, f);
    header:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -8); header:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -8); header:SetHeight(56);
    ConfigBackdrop(header, 0.012, 0.014, 0.018, 1);
    local logo = header:CreateTexture(nil, "ARTWORK");
    logo:SetTexture("Interface\\Icons\\INV_Misc_Eye_01"); logo:SetWidth(34); logo:SetHeight(34); logo:SetPoint("LEFT", header, "LEFT", 14, 0);
    local title = ConfigLabel(header, "Privacy Veil", 58, -10, "GameFontNormalLarge", 220, CFG.text);
    ConfigLabel(header, "Standalone control center", 58, -31, "GameFontDisableSmall", 240, CFG.muted);
    self.configPageTitle = ConfigLabel(header, "General", 380, -18, "GameFontNormal", 260, CFG.accent);
    self.configBuildLabel = ConfigLabel(header, "v"..BUILD_VERSION, 846, -20, "GameFontHighlightSmall", 120, CFG.muted);
    self.configBuildLabel:SetJustifyH("RIGHT");
    local closeTop = ConfigButton(header, "X", 992, -14, 34, 28, function() f:Hide(); end, CFG.warning);

    -- Sidebar / tree navigation
    local sidebar = CreateFrame("Frame", nil, f);
    sidebar:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -72); sidebar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 8, 46); sidebar:SetWidth(192);
    ConfigBackdrop(sidebar, CFG.panel[1], CFG.panel[2], CFG.panel[3], 1);
    ConfigLabel(sidebar, "CONTROL CENTER", 16, -14, "GameFontDisableSmall", 158, CFG.muted);

    local nav = {
        {"General", "Core behavior"},
        {"Overlay", "Text and visibility"},
        {"Appearance", "Opacity and color"},
        {"Controls", "Emergency binding"},
        {"Integration", "Minimap and broker"},
        {"Workspace", "Decoy workspace"},
        {"Advanced", "Maintenance tools"},
        {"About", "Build information"},
    };
    f.pages = {}; f.navButtons = {};
    for i, item in ipairs(nav) do
        local name, sub = item[1], item[2];
        local b = CreateFrame("Button", nil, sidebar);
        b:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 10, -38 - (i - 1) * 58);
        b:SetWidth(172); b:SetHeight(50); b:EnableMouse(true); b:RegisterForClicks("AnyUp");
        ConfigBackdrop(b, CFG.panel[1], CFG.panel[2], CFG.panel[3], 0.96);
        local accent = b:CreateTexture(nil, "ARTWORK"); accent:SetWidth(3); accent:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -4); accent:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 4); accent:SetTexture(CFG.accent[1], CFG.accent[2], CFG.accent[3], 1); accent:Hide(); b.accent = accent;
        local l = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); l:SetPoint("TOPLEFT", b, "TOPLEFT", 14, -10); l:SetText(name); l:SetTextColor(CFG.text[1], CFG.text[2], CFG.text[3]); b.label = l;
        local d = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); d:SetPoint("TOPLEFT", b, "TOPLEFT", 14, -27); d:SetText(sub); d:SetTextColor(CFG.muted[1], CFG.muted[2], CFG.muted[3]);
        b:SetScript("OnClick", function() PV:SelectConfigPage(name); end);
        f.navButtons[name] = b;
    end

    ConfigLabel(sidebar, "Standalone GUI", 16, -526, "GameFontNormalSmall", 150, CFG.accent2);
    ConfigLabel(sidebar, "No Blizzard options panel", 16, -545, "GameFontDisableSmall", 150, CFG.muted);

    local function NewPage(name, subtitle)
        local page = CreateFrame("Frame", nil, f);
        page:SetPoint("TOPLEFT", f, "TOPLEFT", 214, -76); page:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 50);
        page:Hide();
        ConfigLabel(page, name, 4, -2, "GameFontNormalLarge", 420, CFG.text);
        ConfigLabel(page, subtitle or "", 4, -28, "GameFontDisableSmall", 760, CFG.muted);
        f.pages[name] = page;
        return page;
    end

    -- General
    local page = NewPage("General", "Everyday behavior and quick status at a glance.");
    self.configCardOverlay = ConfigCard(page, "OVERLAY", "Hidden", 4, -62, 186, CFG.accent);
    self.configCardKey = ConfigCard(page, "EMERGENCY KEY", "CTRL-1", 202, -62, 186, CFG.accent2);
    self.configCardStyle = ConfigCard(page, "STYLE", "decoy", 400, -62, 186, CFG.warning);
    self.configCardMinimap = ConfigCard(page, "MINIMAP", "Visible", 598, -62, 186, CFG.accent);

    local behavior = ConfigSection(page, "Behavior", "Choose what Privacy Veil does while the overlay is active.", 4, -150, 500, 326);
    self.cbBlockMouse = ConfigSwitch(behavior, "Block background clicks", "Prevents clicks from reaching the interface behind the overlay.", 16, -70, 450, PV:GetDB().blockMouse, function(_, v) PV:GetDB().blockMouse=v; PV:UpdateMouseBlocking(); end);
    self.cbEscape = ConfigSwitch(behavior, "Escape closes overlay", "Allow Escape to dismiss the privacy screen.", 16, -122, 450, PV:GetDB().escapeCloses, function(_, v) PV:GetDB().escapeCloses=v; PV:UpdateEscapeRegistration(); end);
    self.cbMute = ConfigSwitch(behavior, "Mute sound while active", "Temporarily mute all sound and restore the previous setting when closed.", 16, -174, 450, PV:GetDB().muteSound, function(_, v) PV:GetDB().muteSound=v; PV:UpdateSoundState(); end);
    self.cbCoverEdges = ConfigSwitch(behavior, "Censor screen edges and corners", "Adds a solid backing layer so nothing underneath can show around the borders.", 16, -226, 450, PV:GetDB().coverEdges, function(_, v) PV:GetDB().coverEdges=v; PV:SetBackgroundColor(); PV:UpdateDecoyGeometry(); end);

    local quick = ConfigSection(page, "Quick Actions", "Useful controls without opening any other page.", 518, -150, 270, 326);
    ConfigButton(quick, "Show Overlay", 18, -72, 112, 28, function() PV:Show(); end, CFG.accent2);
    ConfigButton(quick, "Hide Overlay", 140, -72, 112, 28, function() PV:Hide(); end);
    ConfigButton(quick, "Open Workspace", 18, -114, 234, 28, function() PV:Show(); end);
    ConfigButton(quick, "Reset Defaults", 18, -156, 234, 28, function() PV:ResetDefaults(); end, CFG.warning);
    ConfigLabel(quick, "Tip", 18, -208, "GameFontNormalSmall", 220, CFG.accent);
    ConfigLabel(quick, "Right-click the minimap button to open this control center. Left-click toggles the overlay.", 18, -228, "GameFontDisableSmall", 230, CFG.muted);

    -- Overlay
    page = NewPage("Overlay", "Content, style, and visibility behavior for the privacy screen.");
    local content = ConfigSection(page, "Overlay Content", "Change the title shown by the decoy workspace and choose its presentation style.", 4, -62, 784, 190);
    ConfigLabel(content, "Overlay title", 16, -68, "GameFontNormalSmall", 180, CFG.text);
    self.configTextBox = ConfigField(content, PV:GetDB().overlayText, 16, -88, 470, function() PV:ApplyConfigText(); end);
    ConfigButton(content, "Apply", 500, -88, 90, 26, function() PV:ApplyConfigText(); end, CFG.accent2);
    self.configStyleLabel = ConfigLabel(content, "Style: decoy", 16, -136, "GameFontNormalSmall", 240, CFG.accent);
    ConfigButton(content, "Cycle Style", 500, -130, 120, 26, function() PV:CycleStyle(); end);
    ConfigButton(content, "Preview", 634, -130, 120, 26, function() PV:Show(); end, CFG.accent2);

    local visibility = ConfigSection(page, "Visibility", "These switches affect how thoroughly the overlay isolates what is behind it.", 4, -270, 784, 254);
    self.cbOverlayBlockMouse = ConfigSwitch(visibility, "Block background clicks", nil, 16, -70, 355, PV:GetDB().blockMouse, function(_, v) PV:GetDB().blockMouse=v; PV:UpdateMouseBlocking(); PV:RefreshConfigFrame(); end);
    self.cbOverlayEscape = ConfigSwitch(visibility, "Escape closes overlay", nil, 16, -110, 355, PV:GetDB().escapeCloses, function(_, v) PV:GetDB().escapeCloses=v; PV:UpdateEscapeRegistration(); PV:RefreshConfigFrame(); end);
    self.cbOverlayEdges = ConfigSwitch(visibility, "Censor edges and corners", nil, 16, -150, 355, PV:GetDB().coverEdges, function(_, v) PV:GetDB().coverEdges=v; PV:SetBackgroundColor(); PV:UpdateDecoyGeometry(); PV:RefreshConfigFrame(); end);
    self.cbOverlayMute = ConfigSwitch(visibility, "Mute sound while active", nil, 410, -70, 330, PV:GetDB().muteSound, function(_, v) PV:GetDB().muteSound=v; PV:UpdateSoundState(); PV:RefreshConfigFrame(); end);
    ConfigLabel(visibility, "Current style", 410, -122, "GameFontDisableSmall", 180, CFG.muted);
    self.configOverlayStyleValue = ConfigLabel(visibility, "decoy", 410, -144, "GameFontNormal", 180, CFG.accent);

    -- Appearance
    page = NewPage("Appearance", "Live opacity, color controls, and a compact preview of the overlay.");
    local op = ConfigSection(page, "Opacity", "Changes apply immediately.", 4, -62, 492, 278);
    self.opacitySlider = ConfigSlider(op, "Background opacity", 18, -74, 440, 0, 1, 0.01, PV:GetDB().opacity, function(v) PV:GetDB().opacity=v; if PV.configOpacityBox then PV.configOpacityBox:SetText(FormatNumber(v)); end; PV:SetBackgroundColor(); PV:RefreshConfigPreview(); end);
    self.configOpacityBox = ConfigField(op, FormatNumber(PV:GetDB().opacity), 18, -136, 82, function(box) PV:ApplyNumberFromBox(box, "opacity", 0, 1, DEFAULTS.opacity); PV:RefreshConfigPreview(); end);
    ConfigButton(op, "Apply", 110, -136, 76, 26, function() PV:ApplyNumberFromBox(PV.configOpacityBox, "opacity", 0, 1, DEFAULTS.opacity); PV:RefreshConfigPreview(); end);
    self.panelOpacitySlider = ConfigSlider(op, "Panel opacity", 18, -182, 440, 0, 1, 0.01, PV:GetDB().panelOpacity, function(v) PV:GetDB().panelOpacity=v; if PV.configPanelOpacityBox then PV.configPanelOpacityBox:SetText(FormatNumber(v)); end; PV:UpdatePanelOpacity(); PV:RefreshConfigPreview(); end);
    self.configPanelOpacityBox = ConfigField(op, FormatNumber(PV:GetDB().panelOpacity), 18, -244, 82, function(box) PV:ApplyNumberFromBox(box, "panelOpacity", 0, 1, DEFAULTS.panelOpacity); PV:RefreshConfigPreview(); end);
    ConfigButton(op, "Apply", 110, -244, 76, 26, function() PV:ApplyNumberFromBox(PV.configPanelOpacityBox, "panelOpacity", 0, 1, DEFAULTS.panelOpacity); PV:RefreshConfigPreview(); end);

    local color = ConfigSection(page, "Background Color", "Use RGB values from 0.00 to 1.00 or choose a preset.", 510, -62, 278, 278);
    ConfigLabel(color, "R", 18, -74, "GameFontNormalSmall", 20, CFG.muted);
    ConfigLabel(color, "G", 98, -74, "GameFontNormalSmall", 20, CFG.muted);
    ConfigLabel(color, "B", 178, -74, "GameFontNormalSmall", 20, CFG.muted);
    self.configRedBox = ConfigField(color, FormatNumber(PV:GetDB().color.r), 18, -94, 68, function() PV:ApplyColorFromBoxes(); PV:RefreshConfigPreview(); end);
    self.configGreenBox = ConfigField(color, FormatNumber(PV:GetDB().color.g), 98, -94, 68, function() PV:ApplyColorFromBoxes(); PV:RefreshConfigPreview(); end);
    self.configBlueBox = ConfigField(color, FormatNumber(PV:GetDB().color.b), 178, -94, 68, function() PV:ApplyColorFromBoxes(); PV:RefreshConfigPreview(); end);
    ConfigButton(color, "Apply RGB", 18, -136, 104, 26, function() PV:ApplyColorFromBoxes(); PV:RefreshConfigPreview(); end, CFG.accent2);
    ConfigButton(color, "Black", 132, -136, 70, 26, function() local db=PV:GetDB(); db.color.r=0; db.color.g=0; db.color.b=0; PV:RefreshConfigFrame(); PV:SetBackgroundColor(); PV:RefreshConfigPreview(); end);
    ConfigButton(color, "Dark Blue", 18, -174, 104, 26, function() local db=PV:GetDB(); db.color.r=0.01; db.color.g=0.02; db.color.b=0.06; PV:RefreshConfigFrame(); PV:SetBackgroundColor(); PV:RefreshConfigPreview(); end);
    ConfigButton(color, "Charcoal", 132, -174, 92, 26, function() local db=PV:GetDB(); db.color.r=0.025; db.color.g=0.03; db.color.b=0.035; PV:RefreshConfigFrame(); PV:SetBackgroundColor(); PV:RefreshConfigPreview(); end);

    local preview = ConfigSection(page, "Live Preview", "A simplified representation of the privacy overlay.", 4, -360, 784, 164);
    local pv = CreateFrame("Frame", nil, preview); pv:SetPoint("TOPLEFT", preview, "TOPLEFT", 18, -70); pv:SetWidth(748); pv:SetHeight(96); ConfigBackdrop(pv, 0,0,0,1);
    local bg = pv:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(pv); pv.bg = bg;
    local pnl = CreateFrame("Frame", nil, pv); pnl:SetPoint("TOPLEFT", pv, "TOPLEFT", 22, -18); pnl:SetPoint("BOTTOMRIGHT", pv, "BOTTOMRIGHT", -22, 18); ConfigBackdrop(pnl, 0.035,0.04,0.05,1);
    local pt = ConfigLabel(pnl, PV:GetDB().overlayText, 14, -12, "GameFontNormal", 360, CFG.text);
    ConfigLabel(pnl, "decoy workspace preview", 14, -34, "GameFontDisableSmall", 360, CFG.muted);
    self.configPreview = { bg=bg, panel=pnl, title=pt };

    -- Controls
    page = NewPage("Controls", "Emergency binding and startup binding behavior.");
    local bind = ConfigSection(page, "Emergency Key", "Privacy Veil uses a normal WoW binding and verifies the assignment before saving it.", 4, -62, 784, 230);
    ConfigLabel(bind, "Key combination", 18, -72, "GameFontNormalSmall", 160, CFG.text);
    self.configKeyBox = ConfigField(bind, PV:GetDB().emergencyKey, 18, -94, 180, function() PV:ApplyConfigKey(); end);
    self.configForceBind = ConfigSwitch(bind, "Overwrite existing binding", "Only use this when you intentionally want Privacy Veil to replace another binding.", 224, -82, 420, false, nil);
    ConfigButton(bind, "Apply Key", 18, -140, 112, 28, function() PV:ApplyConfigKey(); end, CFG.accent2);
    self.configBindingStatus = ConfigLabel(bind, "Binding status", 148, -148, "GameFontNormalSmall", 580, CFG.muted);
    self.cbBindFirst = ConfigSwitch(bind, "Try CTRL-1 on first load", "Attempts the default binding once when Privacy Veil is first initialized.", 18, -184, 520, PV:GetDB().bindOnFirstLoad, function(_,v) PV:GetDB().bindOnFirstLoad=v; end);

    local notes = ConfigSection(page, "Binding Notes", "Useful behavior to remember.", 4, -310, 784, 214);
    ConfigLabel(notes, "- Changing the emergency key removes old Privacy Veil bindings first.", 18, -70, "GameFontHighlightSmall", 730, CFG.text);
    ConfigLabel(notes, "- A conflicting binding is preserved unless Overwrite existing binding is enabled.", 18, -100, "GameFontHighlightSmall", 730, CFG.text);
    ConfigLabel(notes, "- The same key toggles the overlay both on and off.", 18, -130, "GameFontHighlightSmall", 730, CFG.text);

    -- Integration
    page = NewPage("Integration", "Minimap placement and LibDataBroker availability.");
    local mini = ConfigSection(page, "Minimap", "The built-in minimap button can be shown, hidden, or repositioned.", 4, -62, 492, 322);
    self.cbMinimap = ConfigSwitch(mini, "Show minimap button", "Left-click toggles Privacy Veil; right-click opens this control center.", 18, -72, 440, PV:GetDB().showMinimap, function(_,v) PV:GetDB().showMinimap=v; PV:UpdateMinimapButtonPosition(); end);
    self.minimapAngleSlider = ConfigSlider(mini, "Button angle", 18, -142, 440, -180, 180, 1, PV:GetDB().minimapAngle or 225, function(v) PV:GetDB().minimapAngle=v; PV:UpdateMinimapButtonPosition(); end);
    ConfigButton(mini, "Bottom Left", 18, -218, 100, 26, function() PV:GetDB().minimapAngle=225; PV:RefreshConfigFrame(); PV:UpdateMinimapButtonPosition(); end);
    ConfigButton(mini, "Top Right", 128, -218, 100, 26, function() PV:GetDB().minimapAngle=45; PV:RefreshConfigFrame(); PV:UpdateMinimapButtonPosition(); end);
    ConfigButton(mini, "Top Left", 238, -218, 100, 26, function() PV:GetDB().minimapAngle=135; PV:RefreshConfigFrame(); PV:UpdateMinimapButtonPosition(); end);

    local broker = ConfigSection(page, "LibDataBroker", "Privacy Veil exposes a broker object when LibDataBroker-1.1 is available.", 510, -62, 278, 322);
    self.configBrokerStatus = ConfigLabel(broker, "Checking...", 18, -76, "GameFontNormal", 230, CFG.accent);
    ConfigLabel(broker, "Compatible display addons can show Privacy Veil without requiring a separate native integration.", 18, -108, "GameFontDisableSmall", 230, CFG.muted);
    ConfigButton(broker, "Retry Detection", 18, -172, 150, 26, function() PV:CreateLDB(); PV:RefreshConfigFrame(); end);

    -- Workspace
    page = NewPage("Workspace", "Inspect the current decoy workspace and clear only its cosmetic fake state.");
    local current = ConfigSection(page, "Current Workspace", "These values belong to the decoy screen, not the real control center.", 4, -62, 784, 196);
    self.configWorkspaceTab = ConfigCard(current, "TOP TAB", "Home", 18, -74, 230, CFG.accent);
    self.configWorkspaceCategory = ConfigCard(current, "CATEGORY", "Dashboard", 266, -74, 230, CFG.accent2);
    self.configWorkspaceStateCount = ConfigCard(current, "SAVED FAKE VALUES", "0", 514, -74, 230, CFG.warning);
    ConfigButton(current, "Open Overlay", 18, -156, 118, 26, function() PV:Show(); end, CFG.accent2);
    ConfigButton(current, "Clear Fake State", 148, -156, 132, 26, function() PV:GetDB().fakeStates={}; PV:RebuildOverlayContent(); PV:RefreshConfigFrame(); Print("Decoy workspace state cleared."); end, CFG.warning);

    local style = ConfigSection(page, "Workspace Presentation", "Choose the outer overlay mode. Decoy is the full Northstar-style workspace cover.", 4, -278, 784, 246);
    self.configWorkspaceStyle = ConfigLabel(style, "decoy", 18, -80, "GameFontNormalLarge", 240, CFG.accent);
    ConfigButton(style, "Cycle Style", 18, -122, 118, 28, function() PV:CycleStyle(); end);
    ConfigButton(style, "Preview Current", 148, -122, 126, 28, function() PV:Show(); end, CFG.accent2);
    ConfigLabel(style, "Available modes", 18, -176, "GameFontNormalSmall", 150, CFG.muted);
    ConfigLabel(style, "decoy  -  log  -  simple  -  blank", 18, -200, "GameFontHighlightSmall", 500, CFG.text);

    -- Advanced
    page = NewPage("Advanced", "Maintenance actions and live-state utilities.");
    local maint = ConfigSection(page, "Maintenance", "These actions affect real Privacy Veil settings. Use Reset Defaults only when needed.", 4, -62, 784, 234);
    ConfigButton(maint, "Refresh Live State", 18, -78, 150, 28, function() PV:ApplyLiveSettings(true); PV:RefreshConfigFrame(); Print("Live settings refreshed."); end, CFG.accent2);
    ConfigButton(maint, "Normalize Bindings", 180, -78, 150, 28, function() PV:NormalizePrivacyBindings(); PV:RefreshConfigFrame(); Print("PrivacyVeil bindings normalized."); end);
    ConfigButton(maint, "Reset Defaults", 342, -78, 132, 28, function() PV:ResetDefaults(); end, CFG.warning);
    ConfigButton(maint, "Hide Overlay", 486, -78, 118, 28, function() PV:Hide(); end);
    self.configAdvancedSound = ConfigLabel(maint, "Sound restore: ready", 18, -136, "GameFontHighlightSmall", 340, CFG.muted);
    self.configAdvancedFrames = ConfigLabel(maint, "Workspace screens built: 0 / 11", 18, -162, "GameFontHighlightSmall", 340, CFG.muted);

    local commands = ConfigSection(page, "Slash Commands", "Quick command reference.", 4, -316, 784, 210);
    local cmdText = "/pv toggle   /pv show   /pv hide   /pv config   /pv style <mode>   /pv opacity <0-1>   /pv panelopacity <0-1>   /pv edges on|off   /pv text <title>";
    local cmd = ConfigLabel(commands, cmdText, 18, -74, "GameFontHighlightSmall", 742, CFG.text);
    cmd:SetJustifyV("TOP");

    -- About
    page = NewPage("About", "Build identity and design notes for this standalone control center.");
    local about = ConfigSection(page, "Privacy Veil", "A full-screen privacy overlay with an interactive decoy workspace.", 4, -62, 784, 250);
    ConfigLabel(about, "Version", 18, -82, "GameFontDisableSmall", 120, CFG.muted);
    ConfigLabel(about, BUILD_VERSION, 150, -82, "GameFontNormal", 220, CFG.accent);
    ConfigLabel(about, "Client", 18, -116, "GameFontDisableSmall", 120, CFG.muted);
    ConfigLabel(about, "WotLK 3.3.5a", 150, -116, "GameFontNormal", 220, CFG.text);
    ConfigLabel(about, "Maintainer", 18, -150, "GameFontDisableSmall", 120, CFG.muted);
    ConfigLabel(about, "Sinus_Iridum", 150, -150, "GameFontNormal", 220, CFG.text);
    ConfigLabel(about, "Configuration", 18, -184, "GameFontDisableSmall", 120, CFG.muted);
    ConfigLabel(about, "Standalone only", 150, -184, "GameFontNormal", 220, CFG.accent2);

    local design = ConfigSection(page, "Interface Design", "The new control center uses a dark standalone shell, tree-style navigation, inline sections, live previews, and dense grouped controls inspired by mature addon-suite configuration patterns.", 4, -330, 784, 196);
    ConfigLabel(design, "No third-party GUI assets or libraries are required by Privacy Veil.", 18, -90, "GameFontHighlightSmall", 740, CFG.text);
    ConfigLabel(design, "The Blizzard AddOns options panel remains unused.", 18, -122, "GameFontHighlightSmall", 740, CFG.text);

    -- Footer
    local footer = CreateFrame("Frame", nil, f);
    footer:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 8, 8); footer:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 8); footer:SetHeight(32);
    ConfigBackdrop(footer, 0.012, 0.014, 0.018, 1);
    self.configFooterStatus = ConfigLabel(footer, "Ready", 12, -9, "GameFontDisableSmall", 560, CFG.muted);
    local close = ConfigButton(footer, "Close", 920, -3, 90, 26, function() f:Hide(); end);

    self:SelectConfigPage(self:GetDB().configPage or "General");
end

function PV:ApplyConfigText()
    if not self.configTextBox then return; end
    local text = self.configTextBox:GetText();
    if text and text ~= "" then self:GetDB().overlayText = text; end
    if self.overlay and self.overlay:IsShown() then self:RebuildOverlayContent(); end
    self:RefreshConfigPreview();
    self:RefreshConfigFrame();
end

function PV:ApplyConfigKey()
    if not self.configKeyBox then return; end
    local key = self.configKeyBox:GetText();
    if key and key ~= "" then self:ApplyBinding(key, self.configForceBind and self.configForceBind:GetChecked()); end
    if self.configForceBind and self.configForceBind.SetChecked then self.configForceBind:SetChecked(false); end
    self:RefreshConfigFrame();
end

function PV:RefreshConfigFrame()
    if not self.configFrame then return; end
    local db = self:GetDB();
    local function SyncSwitch(sw, value) if sw and sw.SetChecked then sw:SetChecked(value and true or false); end end
    SyncSwitch(self.cbMinimap, db.showMinimap);
    SyncSwitch(self.cbBlockMouse, db.blockMouse);
    SyncSwitch(self.cbEscape, db.escapeCloses);
    SyncSwitch(self.cbMute, db.muteSound);
    SyncSwitch(self.cbCoverEdges, db.coverEdges);
    SyncSwitch(self.cbOverlayBlockMouse, db.blockMouse);
    SyncSwitch(self.cbOverlayEscape, db.escapeCloses);
    SyncSwitch(self.cbOverlayEdges, db.coverEdges);
    SyncSwitch(self.cbOverlayMute, db.muteSound);
    SyncSwitch(self.cbBindFirst, db.bindOnFirstLoad);

    if self.configTextBox then self.configTextBox:SetText(db.overlayText or ""); self.configTextBox:SetCursorPosition(0); end
    if self.configKeyBox then self.configKeyBox:SetText(db.emergencyKey or ""); self.configKeyBox:SetCursorPosition(0); end
    if self.configStyleLabel then self.configStyleLabel:SetText("Style: "..tostring(db.style)); end
    if self.configOverlayStyleValue then self.configOverlayStyleValue:SetText(tostring(db.style)); end
    if self.configWorkspaceStyle then self.configWorkspaceStyle:SetText(tostring(db.style)); end
    if self.configOpacityBox then self.configOpacityBox:SetText(FormatNumber(db.opacity)); self.configOpacityBox:SetCursorPosition(0); end
    if self.configPanelOpacityBox then self.configPanelOpacityBox:SetText(FormatNumber(db.panelOpacity)); self.configPanelOpacityBox:SetCursorPosition(0); end
    if self.configRedBox then self.configRedBox:SetText(FormatNumber(db.color.r)); self.configRedBox:SetCursorPosition(0); end
    if self.configGreenBox then self.configGreenBox:SetText(FormatNumber(db.color.g)); self.configGreenBox:SetCursorPosition(0); end
    if self.configBlueBox then self.configBlueBox:SetText(FormatNumber(db.color.b)); self.configBlueBox:SetCursorPosition(0); end
    if self.opacitySlider then self.opacitySlider:SetValue(db.opacity or DEFAULTS.opacity); end
    if self.panelOpacitySlider then self.panelOpacitySlider:SetValue(db.panelOpacity or DEFAULTS.panelOpacity); end
    if self.minimapAngleSlider then
        local angle = tonumber(db.minimapAngle or DEFAULTS.minimapAngle) or 0;
        while angle > 180 do angle = angle - 360; end
        while angle < -180 do angle = angle + 360; end
        self.minimapAngleSlider:SetValue(angle);
    end

    if self.configCardOverlay and self.configCardOverlay.value then self.configCardOverlay.value:SetText((self.overlay and self.overlay:IsShown()) and "Visible" or "Hidden"); end
    if self.configCardKey and self.configCardKey.value then self.configCardKey.value:SetText(db.emergencyKey or "None"); end
    if self.configCardStyle and self.configCardStyle.value then self.configCardStyle.value:SetText(tostring(db.style)); end
    if self.configCardMinimap and self.configCardMinimap.value then self.configCardMinimap.value:SetText(db.showMinimap and "Visible" or "Hidden"); end

    if self.configBindingStatus then
        local key = db.emergencyKey or "";
        local action = key ~= "" and GetBindingAction(key) or "";
        if action == "PRIVACYVEIL_TOGGLE" then
            self.configBindingStatus:SetText("Active: "..key);
            self.configBindingStatus:SetTextColor(CFG.accent2[1], CFG.accent2[2], CFG.accent2[3]);
        elseif key == "" then
            self.configBindingStatus:SetText("No key configured");
            self.configBindingStatus:SetTextColor(CFG.warning[1], CFG.warning[2], CFG.warning[3]);
        else
            self.configBindingStatus:SetText("Configured: "..key.."  -  current binding not active");
            self.configBindingStatus:SetTextColor(CFG.warning[1], CFG.warning[2], CFG.warning[3]);
        end
    end

    if self.configBrokerStatus then
        if self.ldb then
            self.configBrokerStatus:SetText("Broker object available");
            self.configBrokerStatus:SetTextColor(CFG.accent2[1], CFG.accent2[2], CFG.accent2[3]);
        else
            self.configBrokerStatus:SetText("LibDataBroker not detected");
            self.configBrokerStatus:SetTextColor(CFG.muted[1], CFG.muted[2], CFG.muted[3]);
        end
    end

    if self.configWorkspaceTab and self.configWorkspaceTab.value then self.configWorkspaceTab.value:SetText(tostring(db.fakeTab or DEFAULTS.fakeTab)); end
    if self.configWorkspaceCategory and self.configWorkspaceCategory.value then self.configWorkspaceCategory.value:SetText(tostring(db.fakeCategory or DEFAULTS.fakeCategory)); end
    if self.configWorkspaceStateCount and self.configWorkspaceStateCount.value then
        local count = 0; for _ in pairs(db.fakeStates or {}) do count = count + 1; end
        self.configWorkspaceStateCount.value:SetText(tostring(count));
    end
    if self.configAdvancedSound then self.configAdvancedSound:SetText("Sound restore: "..(self.soundMuted and "armed" or "ready")); end
    if self.configAdvancedFrames then
        local count = 0; for _ in pairs(self.workspaceScreens or {}) do count = count + 1; end
        self.configAdvancedFrames:SetText("Workspace screens built: "..tostring(count).." / 11");
    end
    if self.configFooterStatus then
        self.configFooterStatus:SetText("Ready  -  overlay "..((self.overlay and self.overlay:IsShown()) and "visible" or "hidden").."  -  style "..tostring(db.style));
    end
    self:RefreshConfigPreview();
end

function PV:OpenConfig()
    self:CreateConfigFrame();
    self:UpdateConfigGeometry();
    self:RefreshConfigFrame();
    self.configFrame:Show();
end

function PV:HandleSlash(msg)
    msg = msg or "";
    local cmd, rest = msg:match("^(%S*)%s*(.-)$");
    cmd = string.lower(cmd or "");
    if cmd == "" or cmd == "toggle" then
        self:Toggle();
    elseif cmd == "show" or cmd == "on" then
        self:Show();
    elseif cmd == "hide" or cmd == "off" or cmd == "close" then
        self:Hide();
    elseif cmd == "config" or cmd == "options" then
        self:OpenConfig();
    elseif cmd == "minimap" then
        local db = self:GetDB();
        db.showMinimap = not db.showMinimap;
        self:UpdateMinimapButtonPosition();
        self:RefreshConfigFrame();
        Print("Minimap button "..(db.showMinimap and "shown" or "hidden")..".");
    elseif cmd == "opacity" then
        local db = self:GetDB();
        db.opacity = Clamp(rest, 0, 1, db.opacity or DEFAULTS.opacity);
        self:SetBackgroundColor();
        self:RefreshConfigFrame();
        Print("Opacity set to "..FormatNumber(db.opacity)..".");
    elseif cmd == "panelopacity" or cmd == "panel" then
        local db = self:GetDB();
        db.panelOpacity = Clamp(rest, 0, 1, db.panelOpacity or DEFAULTS.panelOpacity);
        self:UpdatePanelOpacity();
        self:RefreshConfigFrame();
        Print("Fake UI panel opacity set to "..FormatNumber(db.panelOpacity)..".");
    elseif cmd == "edges" or cmd == "corners" or cmd == "coveredges" then
        local db = self:GetDB();
        if rest and rest ~= "" then
            rest = string.lower(rest);
            db.coverEdges = (rest == "1" or rest == "on" or rest == "true" or rest == "yes");
        else
            db.coverEdges = not db.coverEdges;
        end
        self:SetBackgroundColor();
        self:UpdateDecoyGeometry();
        self:RefreshConfigFrame();
        Print("Screen edge/corner censor "..(db.coverEdges and "enabled" or "disabled")..".");
    elseif cmd == "text" or cmd == "title" then
        if rest and rest ~= "" then
            self:GetDB().overlayText = rest;
            if self.overlay and self.overlay:IsShown() then self:RebuildOverlayContent(); end
            self:RefreshConfigFrame();
            Print("Overlay text updated.");
        else
            Print("Usage: /pv text Northstar Operations Workspace");
        end
    elseif cmd == "style" then
        if rest and rest ~= "" then
            rest = string.lower(rest);
            if rest == "decoy" or rest == "log" or rest == "simple" or rest == "blank" then
                self:GetDB().style = rest;
                if self.overlay and self.overlay:IsShown() then self:RebuildOverlayContent(); end
                self:RefreshConfigFrame();
                Print("Style set to "..rest..".");
            else
                Print("Styles: decoy, log, simple, blank");
            end
        else
            self:CycleStyle();
            Print("Style cycled to "..self:GetDB().style..".");
        end
    elseif cmd == "key" or cmd == "bind" then
        if rest and rest ~= "" then self:ApplyBinding(rest, false); else Print("Usage: /pv key CTRL-1"); end
    elseif cmd == "help" then
        Print("/pv toggle, /pv show, /pv hide, /pv config, /pv minimap, /pv opacity 0.86, /pv panelopacity 1, /pv edges on, /pv text <title>, /pv style decoy|log|simple|blank, /pv key CTRL-1");
    else
        Print("Unknown command. Use /pv help.");
    end
end

function PV:Initialize()
    self:GetDB();
    self:NormalizeFakeSelection();
    self.initialized = true;
    self:CreateOverlay();
    self:CreateMinimapButton();
    self:CreateLDB();
    self:UpdateEscapeRegistration();
    self:TryFirstBinding();
    self:NormalizePrivacyBindings();

    SLASH_PRIVACYVEIL1 = "/privacyveil";
    SLASH_PRIVACYVEIL2 = "/pv";
    SlashCmdList["PRIVACYVEIL"] = function(msg) PV:HandleSlash(msg); end;

    Print("Loaded. Use /pv toggle or /pv config.");
end

local eventFrame = CreateFrame("Frame");
eventFrame:RegisterEvent("ADDON_LOADED");
eventFrame:RegisterEvent("PLAYER_LOGIN");
eventFrame:RegisterEvent("PLAYER_LOGOUT");
eventFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON_NAME then PV:GetDB(); end
        if PV.initialized then PV:CreateLDB(); end
    elseif event == "PLAYER_LOGIN" then
        PV:Initialize();
    elseif event == "PLAYER_LOGOUT" then
        PV:RestoreSound();
    end
end);
