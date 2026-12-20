--[[
    Axiom Game Tools v6 — "Obsidian" rebuild
    A ground-up rewrite of Sentinel Game Tools v5.
    Single-file Luau UI + feature suite. Does not touch any external tooling.

    Features:
      • Aimbot  — FOV circle, smoothing modes, prediction, range, auto-lock, soft aim,
                  wall/team checks, rebindable hold/toggle key.
      • Visuals — Box ESP, fill, health bar/text, gradient health, names, distance,
                  Highlight outlines/chams, tracers, R15 skeleton.
      • Movement — Walkspeed override, fly, fling cycle, character reset.
      • Interface — 7 themes, UI scale, key guide, clean unload.

    Keys: F2 menu · F fling cycle · R reset character · RMB aim (default, rebindable)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local CurrentCam = workspace.CurrentCamera

-- Stop a previous instance of this script cleanly if it is still loaded.
if type(_G.AxiomV6Cleanup) == "function" then
    pcall(_G.AxiomV6Cleanup)
end

-- =========================================================================
--  SETTINGS (same feature defaults as v5, plus master ESP switch)
-- =========================================================================
local Settings = {
    Aimbot = {
        Enabled = true, TeamCheck = false, WallCheck = false,
        ShowFov = true, FovRadius = 200, Smoothing = 3.0,
        SmoothingMode = "Exponential", AimPart = "Head",
        Prediction = 0.05, MaxRange = 1000,
        AutoLock = true, SoftAim = false, SoftAimStrength = 0.08,
        Keybind = Enum.UserInputType.MouseButton2, KeybindMode = "Hold",
        KeybindListening = false,
        FovCircleColor = Color3.fromRGB(150, 110, 255),
        FovFillColor = Color3.fromRGB(55, 20, 100),
        FovFillTransparency = 0.85, FovCircleTransparency = 0,
        Thickness = 1, IsAimKeyDown = false,
    },
    ESP = {
        Enabled = true,
        Box = {
            Enabled = true, TeamCheck = false, ShowName = false,
            ShowDistance = false, ShowHealth = true, HealthType = "Bar",
            Color = Color3.fromRGB(255, 255, 255), TeamColorOverride = false,
            HealthGradient = true, FillBox = false, FillTransparency = 0.8,
        },
        Outlines = {
            Enabled = true, TeamCheck = false, TeamColor = false,
            AlwaysOnTop = true, OutlineColor = Color3.fromRGB(0, 0, 0),
            FillColor = Color3.fromRGB(60, 0, 90),
            OutlineTransparency = 0, FillTransparency = 0.55,
        },
        Tracers = {
            Enabled = true, TeamCheck = false, TeamColor = false,
            Color = Color3.fromRGB(255, 100, 100), Thickness = 2,
        },
        Skeleton = {
            Enabled = false, TeamCheck = false,
            Color = Color3.fromRGB(255, 255, 255), Thickness = 1,
        },
    },
    Movement = {
        Walkspeed = { Enabled = false, Speed = 16 },
        Fly = { Enabled = false, Speed = 60 },
    },
    Fling = {
        Enabled = false, Thread = nil,
        OriginalFallenHeight = workspace.FallenPartsDestroyHeight,
        OriginalCFrame = nil,
    },
    Menu = { ThemeIndex = 1, Scale = 1.0 },
}

-- =========================================================================
--  PALETTE + THEMES
-- =========================================================================
local C = {
    bg = Color3.fromRGB(10, 11, 16),
    sidebar = Color3.fromRGB(13, 14, 21),
    surface = Color3.fromRGB(18, 20, 30),
    surfaceAlt = Color3.fromRGB(23, 26, 38),
    elevated = Color3.fromRGB(29, 32, 47),
    hover = Color3.fromRGB(40, 44, 64),
    inset = Color3.fromRGB(12, 13, 20),
    border = Color3.fromRGB(39, 43, 60),
    borderSoft = Color3.fromRGB(29, 32, 46),
    text = Color3.fromRGB(240, 243, 250),
    muted = Color3.fromRGB(145, 152, 174),
    faint = Color3.fromRGB(88, 95, 117),
    success = Color3.fromRGB(86, 220, 148),
    danger = Color3.fromRGB(255, 102, 118),
    dangerBg = Color3.fromRGB(50, 24, 32),
}

local Themes = {
    { name = "Purple", accent = Color3.fromRGB(154, 118, 255), dim = Color3.fromRGB(78, 56, 146), onAccent = Color3.fromRGB(255, 255, 255) },
    { name = "Coral",  accent = Color3.fromRGB(255, 143, 122), dim = Color3.fromRGB(150, 74, 62), onAccent = Color3.fromRGB(26, 12, 10) },
    { name = "Red",    accent = Color3.fromRGB(240, 76, 88),   dim = Color3.fromRGB(135, 38, 48), onAccent = Color3.fromRGB(24, 8, 11) },
    { name = "Blue",   accent = Color3.fromRGB(92, 172, 255),  dim = Color3.fromRGB(44, 90, 150), onAccent = Color3.fromRGB(7, 15, 27) },
    { name = "Green",  accent = Color3.fromRGB(90, 232, 156),  dim = Color3.fromRGB(38, 128, 82), onAccent = Color3.fromRGB(6, 22, 14) },
    { name = "Cyan",   accent = Color3.fromRGB(82, 230, 242),  dim = Color3.fromRGB(36, 124, 138), onAccent = Color3.fromRGB(6, 20, 24) },
    { name = "Gold",   accent = Color3.fromRGB(255, 205, 92),  dim = Color3.fromRGB(150, 112, 38), onAccent = Color3.fromRGB(26, 17, 5) },
}

local currentThemeIndex = Settings.Menu.ThemeIndex
local Theme = Themes[currentThemeIndex]
local themeBindings = {}
local function bindTheme(fn)
    table.insert(themeBindings, fn)
    fn(Theme)
end
local function applyTheme(index)
    if not Themes[index] then return end
    currentThemeIndex = index
    Settings.Menu.ThemeIndex = index
    Theme = Themes[index]
    for _, fn in ipairs(themeBindings) do
        local ok, err = pcall(fn, Theme)
        if not ok then warn("[Axiom] theme binding: " .. tostring(err)) end
    end
end

-- =========================================================================
--  SMALL UTILITIES
-- =========================================================================
local function mix(a, b, t) return a:Lerp(b, t) end
local function tween(obj, time, props, style, dir)
    local info = TweenInfo.new(time, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out)
    local tw = TweenService:Create(obj, info, props)
    tw:Play()
    return tw
end
local function keyLabel(bind)
    if bind == nil then return "None" end
    if bind == Enum.UserInputType.MouseButton1 then return "Mouse 1" end
    if bind == Enum.UserInputType.MouseButton2 then return "Mouse 2" end
    if bind == Enum.UserInputType.MouseButton3 then return "Mouse 3" end
    local ok, name = pcall(function() return bind.Name end)
    if not ok or type(name) ~= "string" or name == "Unknown" then return "None" end
    return name
end
local function toHex(color)
    return string.format("#%02X%02X%02X",
        math.clamp(math.floor(color.R * 255 + 0.5), 0, 255),
        math.clamp(math.floor(color.G * 255 + 0.5), 0, 255),
        math.clamp(math.floor(color.B * 255 + 0.5), 0, 255))
end
local function healthColor(h, mh)
    local f = 0
    if mh and mh > 0 then f = math.clamp(h / mh, 0, 1) end
    if f > 0.5 then
        return Color3.fromRGB(255, 220, 70):Lerp(Color3.fromRGB(94, 255, 110), (f - 0.5) * 2)
    end
    return Color3.fromRGB(255, 78, 86):Lerp(Color3.fromRGB(255, 220, 70), f * 2)
end
local function passesTeam(player, enabled)
    if not enabled then return true end
    return player.TeamColor ~= LocalPlayer.TeamColor
end
local function teamColorOf(player, fallback)
    if player.TeamColor then return player.TeamColor.Color end
    return fallback
end

-- cleanup registry
local connections = {}
local function track(conn)
    table.insert(connections, conn)
    return conn
end
local cleanedUp = false
local cleanup

-- =========================================================================
--  UI FOUNDATION
-- =========================================================================
local BASE_W, BASE_H = 920, 650
local SIDEBAR_W = 190
local HEADER_H = 88

local function new(class, props, parent)
    local obj = Instance.new(class)
    for k, v in pairs(props or {}) do obj[k] = v end
    if parent then obj.Parent = parent end
    return obj
end

local UIGui = new("ScreenGui", {
    Name = "AxiomUI_v6", ResetOnSpawn = false, IgnoreGuiInset = true,
    DisplayOrder = 10, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, PlayerGui)

local WindowRoot = new("Frame", {
    Name = "WindowRoot", AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(BASE_W, BASE_H),
    BackgroundTransparency = 1, BorderSizePixel = 0, Parent = UIGui,
})
local MainScale = new("UIScale", { Scale = Settings.Menu.Scale }, WindowRoot)

local Shadow = new("Frame", {
    Name = "Shadow", Position = UDim2.fromOffset(0, 9), Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.5,
    BorderSizePixel = 0, ZIndex = 0, Parent = WindowRoot,
})
new("UICorner", { CornerRadius = UDim.new(0, 20) }, Shadow)

local MainFrame = new("Frame", {
    Name = "Main", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.bg,
    BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 1, Parent = WindowRoot,
})
new("UICorner", { CornerRadius = UDim.new(0, 18) }, MainFrame)
local MainStroke = new("UIStroke", {
    Color = C.border, Thickness = 1, Transparency = 0.15,
    ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
}, MainFrame)

-- Soft ambient colour fields behind the dashboard
local GlowA = new("Frame", {
    Size = UDim2.fromOffset(420, 420), Position = UDim2.new(1, -240, 0, -230),
    BackgroundColor3 = Theme.accent, BackgroundTransparency = 0.93,
    BorderSizePixel = 0, ZIndex = 1, Parent = MainFrame,
})
new("UICorner", { CornerRadius = UDim.new(1, 0) }, GlowA)
local GlowB = new("Frame", {
    Size = UDim2.fromOffset(330, 330), Position = UDim2.fromOffset(55, 430),
    BackgroundColor3 = Color3.fromRGB(75, 120, 255), BackgroundTransparency = 0.965,
    BorderSizePixel = 0, ZIndex = 1, Parent = MainFrame,
})
new("UICorner", { CornerRadius = UDim.new(1, 0) }, GlowB)

local TopAccent = new("Frame", {
    Size = UDim2.new(1, 0, 0, 2), Position = UDim2.fromOffset(0, 0),
    BackgroundColor3 = Theme.accent, BorderSizePixel = 0, ZIndex = 100, Parent = MainFrame,
})
new("UIGradient", {
    Rotation = 0,
    Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Theme.dim),
        ColorSequenceKeypoint.new(0.5, Theme.accent),
        ColorSequenceKeypoint.new(1, Theme.dim),
    }),
}, TopAccent)

bindTheme(function(t)
    MainStroke.Color = C.border
    GlowA.BackgroundColor3 = t.accent
    TopAccent.BackgroundColor3 = t.accent
    local grad = TopAccent:FindFirstChildOfClass("UIGradient")
    if grad then
        grad.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, t.dim),
            ColorSequenceKeypoint.new(0.5, t.accent),
            ColorSequenceKeypoint.new(1, t.dim),
        })
    end
end)

-- =========================================================================
--  SIDEBAR
-- =========================================================================
local Sidebar = new("Frame", {
    Name = "Sidebar", Size = UDim2.fromOffset(SIDEBAR_W, BASE_H),
    BackgroundColor3 = C.sidebar, BorderSizePixel = 0, ZIndex = 20, Parent = MainFrame,
})
new("Frame", {
    Size = UDim2.new(0, 1, 1, 0), Position = UDim2.new(1, -1, 0, 0),
    BackgroundColor3 = C.borderSoft, BorderSizePixel = 0, ZIndex = 21, Parent = Sidebar,
})

local BrandMark = new("Frame", {
    Size = UDim2.fromOffset(34, 34), Position = UDim2.fromOffset(18, 22),
    BackgroundColor3 = Theme.accent, BorderSizePixel = 0, ZIndex = 22, Parent = Sidebar,
})
new("UICorner", { CornerRadius = UDim.new(0, 10) }, BrandMark)
local BrandGrad = new("UIGradient", {
    Rotation = 45,
    Color = ColorSequence.new(Theme.accent, Theme.dim),
}, BrandMark)
new("TextLabel", {
    Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "A",
    Font = Enum.Font.GothamBlack, TextSize = 19, TextColor3 = Theme.onAccent,
    ZIndex = 23,
}, BrandMark)

new("TextLabel", {
    Position = UDim2.fromOffset(62, 21), Size = UDim2.fromOffset(112, 20),
    BackgroundTransparency = 1, Text = "AXIOM", Font = Enum.Font.GothamBlack,
    TextSize = 16, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 22, Parent = Sidebar,
})
new("TextLabel", {
    Position = UDim2.fromOffset(62, 40), Size = UDim2.fromOffset(112, 14),
    BackgroundTransparency = 1, Text = "GAME TOOLS  ·  V6", Font = Enum.Font.GothamBold,
    TextSize = 9, TextColor3 = C.faint, TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 22, Parent = Sidebar,
})

new("TextLabel", {
    Position = UDim2.fromOffset(22, 80), Size = UDim2.fromOffset(130, 14),
    BackgroundTransparency = 1, Text = "WORKSPACE", Font = Enum.Font.GothamBold,
    TextSize = 9, TextColor3 = C.faint, TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 22, Parent = Sidebar,
})

local TABS = {
    { name = "Aimbot",    icon = "◎", title = "Aimbot",    subtitle = "Precision targeting with human-like smoothing", overline = "AXIOM  /  AIMBOT" },
    { name = "Visuals",   icon = "◆", title = "Visuals",   subtitle = "Player boxes, chams, tracers and R15 skeletons",  overline = "AXIOM  /  VISUALS" },
    { name = "Movement",  icon = "➤", title = "Movement",  subtitle = "Speed override, flight and fling controls",      overline = "AXIOM  /  MOVEMENT" },
    { name = "Interface", icon = "⚙", title = "Interface", subtitle = "Appearance, menu scale and controls",            overline = "AXIOM  /  INTERFACE" },
}
local NAV_X, NAV_Y, NAV_W, NAV_H, NAV_GAP = 12, 102, SIDEBAR_W - 24, 42, 6
local navButtons, navIcons, navLabels, navDots, pageScrollers, pageColumns = {}, {}, {}, {}, {}, {}
local activeTab = 1
local closePopup -- forward declaration

local NavIndicator = new("Frame", {
    Size = UDim2.fromOffset(3, 18), Position = UDim2.fromOffset(0, NAV_Y + 12),
    BackgroundColor3 = Theme.accent, BorderSizePixel = 0, ZIndex = 26, Parent = Sidebar,
})
new("UICorner", { CornerRadius = UDim.new(1, 0) }, NavIndicator)
bindTheme(function(t) NavIndicator.BackgroundColor3 = t.accent end)

local function styleNavButton(index)
    local btn = navButtons[index]
    if not btn then return end
    local active = (index == activeTab)
    btn.BackgroundColor3 = active and mix(Theme.accent, C.sidebar, 0.82) or C.sidebar
    navIcons[index].TextColor3 = active and Theme.accent or C.faint
    navLabels[index].TextColor3 = active and Theme.accent or C.muted
    local dot = navDots[index]
    if dot then dot.BackgroundColor3 = C.success end
end

local function refreshNavDots()
    if navDots[1] then navDots[1].Visible = Settings.Aimbot.Enabled end
    if navDots[2] then
        local e = Settings.ESP
        navDots[2].Visible = e.Enabled and (e.Box.Enabled or e.Outlines.Enabled or e.Tracers.Enabled or e.Skeleton.Enabled)
    end
    if navDots[3] then
        local m = Settings.Movement
        navDots[3].Visible = m.Walkspeed.Enabled or m.Fly.Enabled or Settings.Fling.Enabled
    end
end

local PageOverline, PageTitle, PageSubtitle -- header labels, created below

local function setActiveTab(index, instant)
    if not pageScrollers[index] then return end
    if closePopup then closePopup() end
    activeTab = index
    local targetY = NAV_Y + (index - 1) * (NAV_H + NAV_GAP) + (NAV_H - 18) / 2
    if instant then
        NavIndicator.Position = UDim2.fromOffset(0, targetY)
    else
        tween(NavIndicator, 0.24, { Position = UDim2.fromOffset(0, targetY) }, Enum.EasingStyle.Quart)
    end
    for i = 1, #TABS do
        styleNavButton(i)
        local page = pageScrollers[i]
        if page then
            local isActive = (i == index)
            page.Visible = isActive
            if isActive and not instant then
                page.Position = UDim2.new(0, 8, 0, 0)
                tween(page, 0.22, { Position = UDim2.new(0, 0, 0, 0) })
            elseif isActive then
                page.Position = UDim2.new(0, 0, 0, 0)
            end
        end
    end
    local info = TABS[index]
    if PageOverline then PageOverline.Text = info.overline end
    if PageTitle then PageTitle.Text = info.title end
    if PageSubtitle then PageSubtitle.Text = info.subtitle end
end

bindTheme(function()
    for i = 1, #TABS do styleNavButton(i) end
    BrandMark.BackgroundColor3 = Theme.accent
    BrandGrad.Color = ColorSequence.new(Theme.accent, Theme.dim)
    local lbl = BrandMark:FindFirstChildOfClass("TextLabel")
    if lbl then lbl.TextColor3 = Theme.onAccent end
end)

for i, info in ipairs(TABS) do
    local y = NAV_Y + (i - 1) * (NAV_H + NAV_GAP)
    local btn = new("TextButton", {
        Size = UDim2.fromOffset(NAV_W, NAV_H), Position = UDim2.fromOffset(NAV_X, y),
        BackgroundColor3 = C.sidebar, BorderSizePixel = 0, AutoButtonColor = false,
        Text = "", ZIndex = 24, Parent = Sidebar,
    })
    new("UICorner", { CornerRadius = UDim.new(0, 10) }, btn)

    local icon = new("TextLabel", {
        Size = UDim2.fromOffset(28, NAV_H), Position = UDim2.fromOffset(10, 0),
        BackgroundTransparency = 1, Text = info.icon, Font = Enum.Font.GothamBold,
        TextSize = 15, TextColor3 = C.faint, ZIndex = 25, Parent = btn,
    })
    local label = new("TextLabel", {
        Size = UDim2.new(1, -66, 1, 0), Position = UDim2.fromOffset(40, 0),
        BackgroundTransparency = 1, Text = info.name, Font = Enum.Font.GothamBold,
        TextSize = 13, TextColor3 = C.muted, TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 25, Parent = btn,
    })
    if i <= 3 then
        local dot = new("Frame", {
            Size = UDim2.fromOffset(6, 6), Position = UDim2.new(1, -20, 0.5, -3),
            BackgroundColor3 = C.success, BorderSizePixel = 0, ZIndex = 25,
            Visible = false, Parent = btn,
        })
        new("UICorner", { CornerRadius = UDim.new(1, 0) }, dot)
        navDots[i] = dot
    end

    btn.MouseEnter:Connect(function()
        if activeTab ~= i then
            tween(btn, 0.14, { BackgroundColor3 = C.surface })
            tween(icon, 0.14, { TextColor3 = C.muted })
            tween(label, 0.14, { TextColor3 = C.text })
        end
    end)
    btn.MouseLeave:Connect(function()
        if activeTab ~= i then
            tween(btn, 0.14, { BackgroundColor3 = C.sidebar })
            tween(icon, 0.14, { TextColor3 = C.faint })
            tween(label, 0.14, { TextColor3 = C.muted })
        end
    end)
    btn.MouseButton1Click:Connect(function()
        setActiveTab(i)
    end)

    navButtons[i] = btn
    navIcons[i] = icon
    navLabels[i] = label
end

-- =========================================================================
--  HEADER
-- =========================================================================
local Header = new("Frame", {
    Name = "Header", Position = UDim2.fromOffset(SIDEBAR_W, 0),
    Size = UDim2.fromOffset(BASE_W - SIDEBAR_W, HEADER_H),
    BackgroundTransparency = 1, Active = true, ZIndex = 22, Parent = MainFrame,
})
PageOverline = new("TextLabel", {
    Position = UDim2.fromOffset(26, 15), Size = UDim2.fromOffset(420, 13),
    BackgroundTransparency = 1, Text = TABS[1].overline, Font = Enum.Font.GothamBold,
    TextSize = 9, TextColor3 = Theme.accent, TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 23, Parent = Header,
})
PageTitle = new("TextLabel", {
    Position = UDim2.fromOffset(26, 30), Size = UDim2.fromOffset(430, 28),
    BackgroundTransparency = 1, Text = TABS[1].title, Font = Enum.Font.GothamBlack,
    TextSize = 23, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 23, Parent = Header,
})
PageSubtitle = new("TextLabel", {
    Position = UDim2.fromOffset(26, 58), Size = UDim2.fromOffset(470, 16),
    BackgroundTransparency = 1, Text = TABS[1].subtitle, Font = Enum.Font.Gotham,
    TextSize = 11, TextColor3 = C.muted, TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 23, Parent = Header,
})
bindTheme(function(t) PageOverline.TextColor3 = t.accent end)

local function headerButton(glyph, xOffset, isClose)
    local b = new("TextButton", {
        Size = UDim2.fromOffset(30, 30), Position = UDim2.new(1, xOffset, 0, 22),
        BackgroundColor3 = C.elevated, BorderSizePixel = 0, AutoButtonColor = false,
        Text = glyph, Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = C.muted,
        ZIndex = 24, Parent = Header,
    })
    new("UICorner", { CornerRadius = UDim.new(0, 9) }, b)
    b.MouseEnter:Connect(function()
        if isClose then
            tween(b, 0.12, { BackgroundColor3 = C.danger, TextColor3 = Color3.new(1, 1, 1) })
        else
            tween(b, 0.12, { BackgroundColor3 = C.hover, TextColor3 = C.text })
        end
    end)
    b.MouseLeave:Connect(function()
        tween(b, 0.12, { BackgroundColor3 = C.elevated, TextColor3 = C.muted })
    end)
    return b
end
local CloseBtn = headerButton("×", -42, true)
local MinimizeBtn = headerButton("–", -78, false)

local UserChip = new("Frame", {
    Size = UDim2.new(0, 108, 0, 28), Position = UDim2.new(1, -202, 0, 23),
    BackgroundColor3 = C.surface, BorderSizePixel = 0, ZIndex = 23, Parent = Header,
})
new("UICorner", { CornerRadius = UDim.new(1, 0) }, UserChip)
new("UIStroke", { Color = C.borderSoft, Thickness = 1 }, UserChip)
local UserDot = new("Frame", {
    Size = UDim2.fromOffset(6, 6), Position = UDim2.fromOffset(11, 11),
    BackgroundColor3 = C.success, BorderSizePixel = 0, ZIndex = 24, Parent = UserChip,
})
new("UICorner", { CornerRadius = UDim.new(1, 0) }, UserDot)
local UserChipLabel = new("TextLabel", {
    Position = UDim2.fromOffset(23, 0), Size = UDim2.new(1, -30, 1, 0),
    BackgroundTransparency = 1, Text = "PLAYER", Font = Enum.Font.GothamBold,
    TextSize = 10, TextColor3 = C.muted, TextXAlignment = Enum.TextXAlignment.Left,
    TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 24, Parent = UserChip,
})
do
    local name = LocalPlayer.DisplayName or LocalPlayer.Name
    if #name > 11 then name = string.sub(name, 1, 10) .. "…" end
    UserChipLabel.Text = string.upper(name)
end

new("Frame", {
    Position = UDim2.fromOffset(SIDEBAR_W + 26, HEADER_H - 2),
    Size = UDim2.new(0, BASE_W - SIDEBAR_W - 52, 0, 1),
    BackgroundColor3 = C.borderSoft, BorderSizePixel = 0, ZIndex = 22, Parent = MainFrame,
})

-- =========================================================================
--  PAGES (two balanced card columns per tab)
-- =========================================================================
local SCROLL_X = SIDEBAR_W + 26
local SCROLL_Y = HEADER_H + 4
local SCROLL_W = BASE_W - SCROLL_X - 22
local SCROLL_H = BASE_H - SCROLL_Y - 16

for i = 1, #TABS do
    local sf = new("ScrollingFrame", {
        Name = "Page_" .. TABS[i].name,
        Position = UDim2.fromOffset(SCROLL_X, SCROLL_Y), Size = UDim2.fromOffset(SCROLL_W, SCROLL_H),
        BackgroundTransparency = 1, BorderSizePixel = 0,
        ScrollBarThickness = 4, ScrollBarImageColor3 = Theme.accent, ScrollBarImageTransparency = 0.25,
        CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y, ElasticBehavior = Enum.ElasticBehavior.Never,
        ZIndex = 10, Visible = (i == 1), Parent = MainFrame,
    })
    bindTheme(function(t) sf.ScrollBarImageColor3 = t.accent end)

    local page = new("Frame", {
        Size = UDim2.new(1, -14, 0, 10), Position = UDim2.fromOffset(0, 2),
        BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 10, Parent = sf,
    })
    local left = new("Frame", {
        Size = UDim2.new(0.5, -6, 0, 0), Position = UDim2.fromOffset(0, 0),
        AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
        BorderSizePixel = 0, ZIndex = 10, Parent = page,
    })
    local right = new("Frame", {
        Size = UDim2.new(0.5, -6, 0, 0), Position = UDim2.new(0.5, 6, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
        BorderSizePixel = 0, ZIndex = 10, Parent = page,
    })
    new("UIListLayout", {
        FillDirection = Enum.FillDirection.Vertical, SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 12), HorizontalAlignment = Enum.HorizontalAlignment.Center,
    }, left)
    new("UIListLayout", {
        FillDirection = Enum.FillDirection.Vertical, SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 12), HorizontalAlignment = Enum.HorizontalAlignment.Center,
    }, right)

    local function relayout()
        local h = math.max(left.AbsoluteSize.Y, right.AbsoluteSize.Y)
        page.Size = UDim2.new(1, -14, 0, math.max(h, 10))
    end
    left:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
    right:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)

    track(sf:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
        if closePopup then closePopup() end
    end))

    pageScrollers[i] = sf
    pageColumns[i] = { page = page, left = left, right = right, relayout = relayout }
end

-- =========================================================================
--  SIDEBAR QUICK KEYS + FOOTER
-- =========================================================================
local QuickKeys = new("Frame", {
    Position = UDim2.fromOffset(12, BASE_H - 108), Size = UDim2.fromOffset(SIDEBAR_W - 24, 80),
    BackgroundColor3 = C.surface, BackgroundTransparency = 0.25, BorderSizePixel = 0,
    ZIndex = 22, Parent = Sidebar,
})
new("UICorner", { CornerRadius = UDim.new(0, 12) }, QuickKeys)
new("UIStroke", { Color = C.borderSoft, Thickness = 1, Transparency = 0.25 }, QuickKeys)
new("TextLabel", {
    Position = UDim2.fromOffset(11, 9), Size = UDim2.new(1, -22, 0, 12),
    BackgroundTransparency = 1, Text = "QUICK KEYS", Font = Enum.Font.GothamBold,
    TextSize = 8, TextColor3 = C.faint, TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 23, Parent = QuickKeys,
})
local quickKeyDefs = { { "F2", "Toggle menu" }, { "F", "Fling cycle" }, { "R", "Reset character" } }
for k, def in ipairs(quickKeyDefs) do
    local y = 25 + (k - 1) * 17
    local chip = new("TextLabel", {
        Position = UDim2.fromOffset(10, y), Size = UDim2.fromOffset(27, 15),
        BackgroundColor3 = C.elevated, BorderSizePixel = 0, Text = def[1],
        Font = Enum.Font.GothamBold, TextSize = 8, TextColor3 = Theme.accent,
        ZIndex = 23, Parent = QuickKeys,
    })
    new("UICorner", { CornerRadius = UDim.new(0, 4) }, chip)
    bindTheme(function(t) chip.TextColor3 = t.accent end)
    new("TextLabel", {
        Position = UDim2.fromOffset(44, y - 1), Size = UDim2.new(1, -50, 0, 16),
        BackgroundTransparency = 1, Text = def[2], Font = Enum.Font.Gotham,
        TextSize = 10, TextColor3 = C.muted, TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 23, Parent = QuickKeys,
    })
end
new("TextLabel", {
    Position = UDim2.fromOffset(0, BASE_H - 23), Size = UDim2.new(1, 0, 0, 13),
    BackgroundTransparency = 1, Text = "AXIOM v6.0  ·  OBSIDIAN", Font = Enum.Font.GothamBold,
    TextSize = 8, TextColor3 = C.faint, TextXAlignment = Enum.TextXAlignment.Center,
    ZIndex = 22, Parent = Sidebar,
})

-- =========================================================================
--  MINIMIZED PILL
-- =========================================================================
local MiniPill = new("TextButton", {
    Name = "MiniPill", Size = UDim2.fromOffset(190, 44), Position = UDim2.fromScale(0.5, 0.5),
    BackgroundColor3 = C.surface, BorderSizePixel = 0,
    AutoButtonColor = false, Text = "", ZIndex = 110, Visible = false, Parent = UIGui,
})
new("UICorner", { CornerRadius = UDim.new(1, 0) }, MiniPill)
local PillStroke = new("UIStroke", { Color = Theme.accent, Thickness = 1, Transparency = 0.45 }, MiniPill)
bindTheme(function(t) PillStroke.Color = t.accent end)
local PillMark = new("Frame", {
    Size = UDim2.fromOffset(26, 26), Position = UDim2.fromOffset(10, 9),
    BackgroundColor3 = Theme.accent, BorderSizePixel = 0, ZIndex = 111, Parent = MiniPill,
})
new("UICorner", { CornerRadius = UDim.new(0, 8) }, PillMark)
local PillMarkLabel = new("TextLabel", {
    Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "A",
    Font = Enum.Font.GothamBlack, TextSize = 14, TextColor3 = Theme.onAccent,
    ZIndex = 112, Parent = PillMark,
})
new("TextLabel", {
    Position = UDim2.fromOffset(46, 6), Size = UDim2.new(1, -56, 0, 17),
    BackgroundTransparency = 1, Text = "AXIOM", Font = Enum.Font.GothamBlack,
    TextSize = 12, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 111, Parent = MiniPill,
})
new("TextLabel", {
    Position = UDim2.fromOffset(46, 22), Size = UDim2.new(1, -54, 0, 13),
    BackgroundTransparency = 1, Text = "Click to restore  ·  F2", Font = Enum.Font.Gotham,
    TextSize = 9, TextColor3 = C.muted, TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 111, Parent = MiniPill,
})
bindTheme(function(t)
    PillMark.BackgroundColor3 = t.accent
    PillMarkLabel.TextColor3 = t.onAccent
end)

local menuMinimized = false
local function hideToPill()
    if closePopup then closePopup() end
    menuMinimized = true
    local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
    local ax, ay = WindowRoot.AbsolutePosition.X, WindowRoot.AbsolutePosition.Y
    local px = math.clamp(ax, 8, math.max(8, vp.X - 198))
    local py = math.clamp(ay, 8, math.max(8, vp.Y - 52))
    MiniPill.Position = UDim2.fromOffset(px, py)
    MiniPill.Visible = true
    WindowRoot.Visible = false
end
local function restoreMenu()
    menuMinimized = false
    MiniPill.Visible = false
    WindowRoot.Visible = true
end
local function hideMenu()
    if closePopup then closePopup() end
    menuMinimized = false
    MiniPill.Visible = false
    WindowRoot.Visible = false
end
local function toggleMenu()
    if WindowRoot.Visible then
        hideMenu()
    else
        restoreMenu()
    end
end

MinimizeBtn.MouseButton1Click:Connect(hideToPill)
CloseBtn.MouseButton1Click:Connect(hideMenu)

-- =========================================================================
--  COLOR PICKER POPUP (HSV square + hue strip)
-- =========================================================================
local POPUP_W, POPUP_H = 236, 240
local PopupDismiss = new("TextButton", {
    Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "",
    AutoButtonColor = false, ZIndex = 130, Visible = false, Parent = MainFrame,
})
local Popup = new("Frame", {
    Size = UDim2.fromOffset(POPUP_W, POPUP_H), BackgroundColor3 = C.elevated,
    BorderSizePixel = 0, ZIndex = 131, Visible = false, Parent = MainFrame,
})
new("UICorner", { CornerRadius = UDim.new(0, 14) }, Popup)
local PopupStroke = new("UIStroke", { Color = Theme.accent, Thickness = 1, Transparency = 0.45 }, Popup)
bindTheme(function(t)
    PopupStroke.Color = t.accent
    PopupStroke.Transparency = 0.45
end)

local PopupTitle = new("TextLabel", {
    Position = UDim2.fromOffset(14, 11), Size = UDim2.new(1, -52, 0, 18),
    BackgroundTransparency = 1, Text = "Color", Font = Enum.Font.GothamBold,
    TextSize = 12, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 132, Parent = Popup,
})
local PopupClose = new("TextButton", {
    Position = UDim2.new(1, -31, 0, 9), Size = UDim2.fromOffset(22, 22),
    BackgroundColor3 = C.hover, BackgroundTransparency = 0.35, BorderSizePixel = 0,
    AutoButtonColor = false, Text = "×", Font = Enum.Font.GothamBold, TextSize = 14,
    TextColor3 = C.muted, ZIndex = 133, Parent = Popup,
})
new("UICorner", { CornerRadius = UDim.new(0, 7) }, PopupClose)
PopupClose.MouseEnter:Connect(function() tween(PopupClose, 0.12, { TextColor3 = C.text }) end)
PopupClose.MouseLeave:Connect(function() tween(PopupClose, 0.12, { TextColor3 = C.muted }) end)

local svBox = new("Frame", {
    Position = UDim2.fromOffset(14, 38), Size = UDim2.fromOffset(208, 112),
    BackgroundColor3 = Color3.fromHSV(0, 1, 1), BorderSizePixel = 0,
    ClipsDescendants = true, ZIndex = 132, Parent = Popup,
})
new("UICorner", { CornerRadius = UDim.new(0, 8) }, svBox)
new("Frame", {
    Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1),
    BorderSizePixel = 0, ZIndex = 2, Parent = svBox,
})
local svWhiteGrad = new("UIGradient", {
    Rotation = 0,
    Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0),
        NumberSequenceKeypoint.new(1, 1),
    }),
}, svBox:FindFirstChildOfClass("Frame"))
local svBlack = new("Frame", {
    Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0),
    BorderSizePixel = 0, ZIndex = 3, Parent = svBox,
})
new("UIGradient", {
    Rotation = 90,
    Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1),
        NumberSequenceKeypoint.new(1, 0),
    }),
}, svBlack)

local svMarkerOuter = new("Frame", {
    Size = UDim2.fromOffset(14, 14), AnchorPoint = Vector2.new(0.5, 0.5),
    BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 5, Parent = svBox,
})
new("UICorner", { CornerRadius = UDim.new(1, 0) }, svMarkerOuter)
new("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 3, Transparency = 0.35 }, svMarkerOuter)
local svMarker = new("Frame", {
    Size = UDim2.fromOffset(10, 10), AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = Color3.new(1, 1, 1),
    BorderSizePixel = 0, ZIndex = 6, Parent = svMarkerOuter,
})
new("UICorner", { CornerRadius = UDim.new(1, 0) }, svMarker)
new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2 }, svMarker)

local hueBg = new("Frame", {
    Position = UDim2.fromOffset(14, 164), Size = UDim2.fromOffset(208, 14),
    BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
    ClipsDescendants = true, ZIndex = 132, Parent = Popup,
})
new("UICorner", { CornerRadius = UDim.new(1, 0) }, hueBg)
local hueGrad = new("UIGradient", {
    Rotation = 0,
    Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 0, 0)),
        ColorSequenceKeypoint.new(1 / 6, Color3.fromRGB(255, 255, 0)),
        ColorSequenceKeypoint.new(2 / 6, Color3.fromRGB(0, 255, 0)),
        ColorSequenceKeypoint.new(3 / 6, Color3.fromRGB(0, 255, 255)),
        ColorSequenceKeypoint.new(4 / 6, Color3.fromRGB(0, 0, 255)),
        ColorSequenceKeypoint.new(5 / 6, Color3.fromRGB(255, 0, 255)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 0, 0)),
    }),
}, hueBg)

local hueMarker = new("Frame", {
    Size = UDim2.fromOffset(8, 20), AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromOffset(20, 171), BackgroundColor3 = Color3.new(1, 1, 1),
    BorderSizePixel = 0, ZIndex = 134, Parent = Popup,
})
new("UICorner", { CornerRadius = UDim.new(0, 4) }, hueMarker)
new("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1.5, Transparency = 0.25 }, hueMarker)

local svHit = new("TextButton", {
    Position = UDim2.fromOffset(14, 38), Size = UDim2.fromOffset(208, 112),
    BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 136, Parent = Popup,
})
local hueHit = new("TextButton", {
    Position = UDim2.fromOffset(14, 160), Size = UDim2.fromOffset(208, 22),
    BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 136, Parent = Popup,
})

local popupSwatch = new("Frame", {
    Position = UDim2.fromOffset(14, 197), Size = UDim2.fromOffset(42, 26),
    BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 132, Parent = Popup,
})
new("UICorner", { CornerRadius = UDim.new(0, 7) }, popupSwatch)
new("UIStroke", { Color = C.border, Thickness = 1 }, popupSwatch)
local PopupHex = new("TextLabel", {
    Position = UDim2.fromOffset(66, 196), Size = UDim2.new(1, -80, 0, 16),
    BackgroundTransparency = 1, Text = "#FFFFFF", Font = Enum.Font.GothamBold,
    TextSize = 12, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 132, Parent = Popup,
})
local PopupRgb = new("TextLabel", {
    Position = UDim2.fromOffset(66, 211), Size = UDim2.new(1, -80, 0, 13),
    BackgroundTransparency = 1, Text = "RGB 255 · 255 · 255", Font = Enum.Font.Gotham,
    TextSize = 9, TextColor3 = C.muted, TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 132, Parent = Popup,
})

local picker = { h = 0, s = 0, v = 1, onChange = nil, anchor = nil }
local pickerDrag = nil

local function renderPicker(notify)
    local hue = Color3.fromHSV(picker.h, 1, 1)
    local col = Color3.fromHSV(picker.h, picker.s, picker.v)
    svBox.BackgroundColor3 = hue
    svMarkerOuter.Position = UDim2.fromOffset(6 + picker.s * 196, 6 + (1 - picker.v) * 96)
    svMarker.BackgroundColor3 = col
    hueMarker.Position = UDim2.fromOffset(20 + picker.h * 196, 171)
    popupSwatch.BackgroundColor3 = col
    PopupHex.Text = toHex(col)
    PopupRgb.Text = string.format("RGB %d · %d · %d", math.floor(col.R * 255 + 0.5), math.floor(col.G * 255 + 0.5), math.floor(col.B * 255 + 0.5))
    if notify and picker.onChange then picker.onChange(col) end
end

closePopup = function()
    if not Popup.Visible then return end
    Popup.Visible = false
    PopupDismiss.Visible = false
    pickerDrag = nil
    picker.onChange = nil
    picker.anchor = nil
end

local function openColorPopup(title, color, onChange, anchor)
    closePopup()
    picker.h, picker.s, picker.v = Color3.toHSV(color)
    picker.onChange = onChange
    picker.anchor = anchor
    PopupTitle.Text = title
    renderPicker(false)
    Popup.Visible = true
    PopupDismiss.Visible = true

    local scale = MainScale.Scale
    local mainAbs = MainFrame.AbsolutePosition
    local ax = (anchor.AbsolutePosition.X - mainAbs.X) / scale
    local ay = (anchor.AbsolutePosition.Y - mainAbs.Y) / scale
    local aw = anchor.AbsoluteSize.X / scale
    local ah = anchor.AbsoluteSize.Y / scale
    local px = ax + aw - POPUP_W
    local py = ay + ah + 6
    if py + POPUP_H > BASE_H - 8 then py = ay - POPUP_H - 6 end
    px = math.clamp(px, 8, BASE_W - POPUP_W - 8)
    py = math.clamp(py, 8, BASE_H - POPUP_H - 8)
    Popup.Position = UDim2.fromOffset(math.floor(px + 0.5), math.floor(py + 0.5))
end

local function updatePickerFromPos(pos)
    if not picker.anchor then return end
    if pickerDrag == "sv" then
        local ax, ay = svHit.AbsolutePosition.X, svHit.AbsolutePosition.Y
        local aw, ah = svHit.AbsoluteSize.X, svHit.AbsoluteSize.Y
        if aw <= 0 or ah <= 0 then return end
        local fx = (pos.X - ax) / aw
        local fy = (pos.Y - ay) / ah
        picker.s = math.clamp((fx * 208 - 6) / 196, 0, 1)
        picker.v = math.clamp(1 - (fy * 112 - 6) / 96, 0, 1)
        renderPicker(true)
    elseif pickerDrag == "hue" then
        local ax, aw = hueHit.AbsolutePosition.X, hueHit.AbsoluteSize.X
        if aw <= 0 then return end
        local fx = (pos.X - ax) / aw
        picker.h = math.clamp((fx * 208 - 6) / 196, 0, 1)
        renderPicker(true)
    end
end

svHit.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        pickerDrag = "sv"
        updatePickerFromPos(input.Position)
    end
end)
hueHit.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        pickerDrag = "hue"
        updatePickerFromPos(input.Position)
    end
end)
track(UserInputService.InputChanged:Connect(function(input)
    if not pickerDrag then return end
    if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
        updatePickerFromPos(input.Position)
    end
end))
track(UserInputService.InputEnded:Connect(function(input)
    if pickerDrag and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
        pickerDrag = nil
    end
end))
PopupDismiss.MouseButton1Click:Connect(closePopup)
PopupClose.MouseButton1Click:Connect(closePopup)

-- =========================================================================
--  REUSABLE WIDGETS
-- =========================================================================
local orderCounter = setmetatable({}, { __mode = "k" })
local function nextOrder(parent)
    local n = (orderCounter[parent] or 0) + 1
    orderCounter[parent] = n
    return n
end

local function makeCard(column, opts)
    local card = new("Frame", {
        Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = C.surface, BorderSizePixel = 0,
        LayoutOrder = nextOrder(column), ZIndex = 10, Parent = column,
    })
    new("UICorner", { CornerRadius = UDim.new(0, 14) }, card)
    new("UIStroke", { Color = C.border, Thickness = 1, Transparency = 0.35 }, card)
    new("UIPadding", {
        PaddingTop = UDim.new(0, 14), PaddingBottom = UDim.new(0, 16),
        PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16),
    }, card)
    new("UIListLayout", {
        FillDirection = Enum.FillDirection.Vertical, SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Center,
    }, card)

    local head = new("Frame", {
        Size = UDim2.new(1, 0, 0, 32), BackgroundTransparency = 1,
        LayoutOrder = nextOrder(card), BorderSizePixel = 0, Parent = card,
    })
    local chip = new("Frame", {
        Size = UDim2.fromOffset(28, 28), Position = UDim2.fromOffset(0, 1),
        BackgroundColor3 = mix(Theme.accent, C.surface, 0.84), BorderSizePixel = 0, Parent = head,
    })
    new("UICorner", { CornerRadius = UDim.new(0, 8) }, chip)
    local chipLbl = new("TextLabel", {
        Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = opts.icon or "•",
        Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Theme.accent, Parent = chip,
    })
    new("TextLabel", {
        Position = UDim2.fromOffset(38, -1), Size = UDim2.new(1, -38, 0, 18),
        BackgroundTransparency = 1, Text = opts.title or "Section", Font = Enum.Font.GothamBold,
        TextSize = 14, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, Parent = head,
    })
    new("TextLabel", {
        Position = UDim2.fromOffset(38, 17), Size = UDim2.new(1, -38, 0, 14),
        BackgroundTransparency = 1, Text = opts.subtitle or "", Font = Enum.Font.Gotham,
        TextSize = 10, TextColor3 = C.muted, TextXAlignment = Enum.TextXAlignment.Left, Parent = head,
    })
    new("Frame", {
        Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.borderSoft,
        BackgroundTransparency = 0.25, BorderSizePixel = 0,
        LayoutOrder = nextOrder(card), Parent = card,
    })
    bindTheme(function(t)
        chip.BackgroundColor3 = mix(t.accent, C.surface, 0.84)
        chipLbl.TextColor3 = t.accent
    end)
    return card
end

local function addGroupLabel(parent, text)
    local lbl = new("TextLabel", {
        Size = UDim2.new(1, 0, 0, 14), BackgroundTransparency = 1, Text = string.upper(text),
        Font = Enum.Font.GothamBold, TextSize = 8, TextColor3 = C.faint,
        TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = nextOrder(parent), Parent = parent,
    })
    return lbl
end

local function addNote(parent, text, align)
    local lbl = new("TextLabel", {
        Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1, Text = text, Font = Enum.Font.Gotham, TextSize = 10,
        TextColor3 = C.muted, TextWrapped = true, TextXAlignment = align or Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = nextOrder(parent), Parent = parent,
    })
    return lbl
end

-- Toggle row ---------------------------------------------------------------
local function addToggle(parent, opts)
    local hasDesc = opts.desc ~= nil and opts.desc ~= ""
    local row = new("TextButton", {
        Size = UDim2.new(1, 0, 0, hasDesc and 44 or 38), BackgroundColor3 = C.surfaceAlt,
        BackgroundTransparency = 1, BorderSizePixel = 0, AutoButtonColor = false, Text = "",
        LayoutOrder = nextOrder(parent), Parent = parent,
    })
    new("UICorner", { CornerRadius = UDim.new(0, 9) }, row)
    if hasDesc then
        new("TextLabel", {
            Position = UDim2.fromOffset(6, 4), Size = UDim2.new(1, -66, 0, 17),
            BackgroundTransparency = 1, Text = opts.label, Font = Enum.Font.Gotham, TextSize = 12,
            TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, Parent = row,
        })
        new("TextLabel", {
            Position = UDim2.fromOffset(6, 21), Size = UDim2.new(1, -66, 0, 15),
            BackgroundTransparency = 1, Text = opts.desc, Font = Enum.Font.Gotham, TextSize = 10,
            TextColor3 = C.muted, TextXAlignment = Enum.TextXAlignment.Left, Parent = row,
        })
    else
        new("TextLabel", {
            Position = UDim2.fromOffset(6, 0), Size = UDim2.new(1, -66, 1, 0),
            BackgroundTransparency = 1, Text = opts.label, Font = Enum.Font.Gotham, TextSize = 12,
            TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, Parent = row,
        })
    end

    local sw = new("Frame", {
        Size = UDim2.fromOffset(42, 24), Position = UDim2.new(1, -46, 0.5, -12),
        BackgroundColor3 = C.elevated, BorderSizePixel = 0, Parent = row,
    })
    new("UICorner", { CornerRadius = UDim.new(1, 0) }, sw)
    local swStroke = new("UIStroke", { Color = C.border, Thickness = 1 }, sw)
    local knob = new("Frame", {
        Size = UDim2.fromOffset(18, 18), Position = UDim2.new(0, 3, 0.5, -9),
        BackgroundColor3 = C.text, BorderSizePixel = 0, Parent = sw,
    })
    new("UICorner", { CornerRadius = UDim.new(1, 0) }, knob)

    local obj = { state = opts.value and true or false }
    local function render(anim)
        local on = obj.state
        local bg = on and Theme.accent or C.elevated
        local kp = on and UDim2.new(1, -21, 0.5, -9) or UDim2.new(0, 3, 0.5, -9)
        local kc = on and Theme.onAccent or C.muted
        local sc = on and Theme.accent or C.border
        if anim then
            tween(sw, 0.16, { BackgroundColor3 = bg })
            tween(swStroke, 0.16, { Color = sc })
            tween(knob, 0.18, { Position = kp, BackgroundColor3 = kc }, Enum.EasingStyle.Quart)
        else
            sw.BackgroundColor3 = bg
            swStroke.Color = sc
            knob.Position = kp
            knob.BackgroundColor3 = kc
        end
    end
    bindTheme(function() render(false) end)
    function obj:set(value, silent)
        self.state = value and true or false
        render(true)
        if not silent and opts.onChange then opts.onChange(self.state) end
    end
    function obj:get() return self.state end
    row.MouseButton1Click:Connect(function()
        obj:set(not obj.state)
    end)
    row.MouseEnter:Connect(function() tween(row, 0.12, { BackgroundTransparency = 0.45 }) end)
    row.MouseLeave:Connect(function() tween(row, 0.12, { BackgroundTransparency = 1 }) end)
    render(false)
    return obj
end

-- Segmented selector -------------------------------------------------------
local function addSegmented(parent, opts)
    local frame = new("Frame", {
        Size = UDim2.new(1, 0, 0, 51), BackgroundTransparency = 1, BorderSizePixel = 0,
        LayoutOrder = nextOrder(parent), Parent = parent,
    })
    new("TextLabel", {
        Position = UDim2.fromOffset(4, 0), Size = UDim2.new(1, -8, 0, 15),
        BackgroundTransparency = 1, Text = opts.label or "", Font = Enum.Font.Gotham,
        TextSize = 12, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, Parent = frame,
    })
    local control = new("Frame", {
        Position = UDim2.fromOffset(0, 20), Size = UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = C.inset, BorderSizePixel = 0, Parent = frame,
    })
    new("UICorner", { CornerRadius = UDim.new(0, 9) }, control)
    new("UIStroke", { Color = C.borderSoft, Thickness = 1 }, control)
    local sel = new("Frame", {
        BackgroundColor3 = Theme.accent, BorderSizePixel = 0, ZIndex = 2, Parent = control,
    })
    new("UICorner", { CornerRadius = UDim.new(0, 7) }, sel)
    local labels = {}
    local n = math.max(1, #opts.options)
    for j, text in ipairs(opts.options) do
        local b = new("TextButton", {
            Size = UDim2.new(1 / n, 0, 1, 0), Position = UDim2.new((j - 1) / n, 0, 0, 0),
            BackgroundTransparency = 1, BorderSizePixel = 0, AutoButtonColor = false,
            Text = text, Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = C.muted,
            ZIndex = 3, Parent = control,
        })
        labels[j] = b
    end
    local obj = { state = opts.value or opts.options[1] }

    local function render(anim, silent)
        local idx = table.find(opts.options, obj.state) or 1
        local pos = UDim2.new((idx - 1) / n, 3 - 6 * (idx - 1) / n, 0, 3)
        local size = UDim2.new(1 / n, -6 / n, 1, -6)
        sel.BackgroundColor3 = Theme.accent
        if anim then
            tween(sel, 0.2, { Position = pos, Size = size }, Enum.EasingStyle.Quart)
        else
            sel.Position = pos
            sel.Size = size
        end
        for j, b in ipairs(labels) do
            b.TextColor3 = (j == idx) and Theme.onAccent or C.muted
        end
        if not silent and opts.onChange then opts.onChange(obj.state) end
    end
    for j, b in ipairs(labels) do
        b.MouseButton1Click:Connect(function()
            obj.state = opts.options[j]
            render(true)
        end)
        b.MouseEnter:Connect(function()
            if obj.state ~= opts.options[j] then b.TextColor3 = C.text end
        end)
        b.MouseLeave:Connect(function()
            if obj.state ~= opts.options[j] then b.TextColor3 = C.muted end
        end)
    end
    bindTheme(function() render(false, true) end)
    function obj:set(value, silent)
        if not table.find(opts.options, value) then return end
        self.state = value
        render(true, silent)
    end
    function obj:get() return self.state end
    render(false, true)
    return obj
end

-- Slider ------------------------------------------------------------------
local function addSlider(parent, opts)
    local min, max, step = opts.min, opts.max, opts.step or 1
    local frame = new("Frame", {
        Size = UDim2.new(1, 0, 0, 48), BackgroundTransparency = 1, BorderSizePixel = 0,
        LayoutOrder = nextOrder(parent), Parent = parent,
    })
    new("TextLabel", {
        Position = UDim2.fromOffset(4, 0), Size = UDim2.new(1, -90, 0, 16),
        BackgroundTransparency = 1, Text = opts.label or "", Font = Enum.Font.Gotham,
        TextSize = 12, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, Parent = frame,
    })
    local valueLbl = new("TextLabel", {
        Position = UDim2.new(1, -86, 0, 0), Size = UDim2.fromOffset(82, 16),
        BackgroundTransparency = 1, Text = "", Font = Enum.Font.GothamBold,
        TextSize = 11, TextColor3 = Theme.accent, TextXAlignment = Enum.TextXAlignment.Right, Parent = frame,
    })
    local rail = new("Frame", {
        Position = UDim2.fromOffset(2, 27), Size = UDim2.new(1, -4, 0, 5),
        BackgroundColor3 = C.elevated, BorderSizePixel = 0, Parent = frame,
    })
    new("UICorner", { CornerRadius = UDim.new(1, 0) }, rail)
    new("UIStroke", { Color = C.borderSoft, Thickness = 1 }, rail)
    local fill = new("Frame", {
        Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = Theme.accent, BorderSizePixel = 0, Parent = rail,
    })
    new("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)
    local thumb = new("Frame", {
        Size = UDim2.fromOffset(14, 14), AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0), BackgroundColor3 = C.text, BorderSizePixel = 0,
        ZIndex = 2, Parent = rail,
    })
    new("UICorner", { CornerRadius = UDim.new(1, 0) }, thumb)
    local thumbStroke = new("UIStroke", { Color = Theme.accent, Thickness = 1.5 }, thumb)
    local hit = new("TextButton", {
        Position = UDim2.fromOffset(0, 17), Size = UDim2.new(1, 0, 0, 25),
        BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 3, Parent = frame,
    })
    bindTheme(function(t)
        valueLbl.TextColor3 = t.accent
        fill.BackgroundColor3 = t.accent
        thumbStroke.Color = t.accent
    end)

    local decimals = step < 1 and 2 or 0
    local steps = math.floor((max - min) / step + 0.5)
    local function snap(v)
        local idx = math.clamp(math.floor((v - min) / step + 0.5), 0, steps)
        local val = min + idx * step
        if decimals == 0 then return math.floor(val + 0.5) end
        local m = 10 ^ decimals
        return math.floor(val * m + 0.5) / m
    end
    local function fmt(v)
        if opts.format then return opts.format(v) end
        if decimals == 0 then return tostring(math.floor(v + 0.5)) end
        return string.format("%." .. decimals .. "f", v)
    end

    local obj = { value = snap(opts.value ~= nil and opts.value or min), dragging = false }
    local function render(anim, silent)
        local f = (obj.value - min) / (max - min)
        local size = UDim2.new(f, 0, 1, 0)
        local pos = UDim2.new(f, 0, 0.5, 0)
        if anim then
            tween(fill, 0.08, { Size = size })
            tween(thumb, 0.08, { Position = pos })
        else
            fill.Size = size
            thumb.Position = pos
        end
        valueLbl.Text = fmt(obj.value)
        if not silent and opts.onChange then opts.onChange(obj.value) end
    end
    local function fromPos(x)
        local ax, aw = rail.AbsolutePosition.X, rail.AbsoluteSize.X
        if aw <= 0 then return end
        local f = math.clamp((x - ax) / aw, 0, 1)
        obj.value = snap(min + f * (max - min))
        render(false, false)
    end

    hit.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            obj.dragging = true
            tween(thumb, 0.14, { Size = UDim2.fromOffset(19, 19) }, Enum.EasingStyle.Back)
            fromPos(input.Position.X)
        end
    end)
    track(UserInputService.InputChanged:Connect(function(input)
        if not obj.dragging then return end
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
            fromPos(input.Position.X)
        end
    end))
    track(UserInputService.InputEnded:Connect(function(input)
        if obj.dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
            obj.dragging = false
            tween(thumb, 0.16, { Size = UDim2.fromOffset(14, 14) })
        end
    end))

    function obj:set(value, silent)
        self.value = snap(value)
        render(true, silent)
    end
    function obj:get() return self.value end
    render(false, true)
    return obj
end

-- Action button ------------------------------------------------------------
local function addAction(parent, opts)
    local style = opts.style or "default"
    local bg, fg, hoverBg, strokeColor
    if style == "primary" then
        bg, fg, hoverBg = Theme.accent, Theme.onAccent, mix(Theme.accent, Color3.new(1, 1, 1), 0.12)
        strokeColor = mix(Theme.accent, Color3.new(1, 1, 1), 0.2)
    elseif style == "danger" then
        bg, fg, hoverBg = C.dangerBg, C.danger, Color3.fromRGB(68, 30, 42)
        strokeColor = mix(C.danger, C.dangerBg, 0.65)
    else
        bg, fg, hoverBg, strokeColor = C.elevated, C.text, C.hover, C.border
    end
    local btn = new("TextButton", {
        Size = UDim2.new(1, 0, 0, 38), BackgroundColor3 = bg, BorderSizePixel = 0,
        AutoButtonColor = false, Text = opts.text or "Action", Font = Enum.Font.GothamBold,
        TextSize = 11, TextColor3 = fg, LayoutOrder = nextOrder(parent), Parent = parent,
    })
    new("UICorner", { CornerRadius = UDim.new(0, 10) }, btn)
    local stroke = new("UIStroke", { Color = strokeColor, Thickness = 1, Transparency = style == "primary" and 0.4 or 0 }, btn)
    if style == "primary" then
        bindTheme(function(t)
            btn.BackgroundColor3 = t.accent
            btn.TextColor3 = t.onAccent
            stroke.Color = t.accent
        end)
    end
    btn.MouseEnter:Connect(function()
        local hover = hoverBg
        if style == "primary" then hover = mix(Theme.accent, Color3.new(1, 1, 1), 0.16) end
        tween(btn, 0.12, { BackgroundColor3 = hover })
    end)
    btn.MouseLeave:Connect(function()
        local base = bg
        if style == "primary" then base = Theme.accent end
        tween(btn, 0.12, { BackgroundColor3 = base })
    end)
    btn.MouseButton1Click:Connect(function()
        if opts.onClick then opts.onClick() end
    end)
    return btn
end

-- Keybind row --------------------------------------------------------------
local function addKeybindRow(parent, opts)
    local row = new("TextButton", {
        Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = C.surfaceAlt, BackgroundTransparency = 0.35,
        BorderSizePixel = 0, AutoButtonColor = false, Text = "",
        LayoutOrder = nextOrder(parent), Parent = parent,
    })
    new("UICorner", { CornerRadius = UDim.new(0, 9) }, row)
    new("TextLabel", {
        Position = UDim2.fromOffset(6, 4), Size = UDim2.new(1, -116, 0, 17),
        BackgroundTransparency = 1, Text = opts.label or "Keybind", Font = Enum.Font.Gotham,
        TextSize = 12, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, Parent = row,
    })
    new("TextLabel", {
        Position = UDim2.fromOffset(6, 21), Size = UDim2.new(1, -116, 0, 15),
        BackgroundTransparency = 1, Text = opts.desc or "", Font = Enum.Font.Gotham, TextSize = 10,
        TextColor3 = C.muted, TextXAlignment = Enum.TextXAlignment.Left, Parent = row,
    })
    local chip = new("Frame", {
        Size = UDim2.fromOffset(98, 24), Position = UDim2.new(1, -102, 0.5, -12),
        BackgroundColor3 = C.inset, BorderSizePixel = 0, Parent = row,
    })
    new("UICorner", { CornerRadius = UDim.new(0, 7) }, chip)
    local chipStroke = new("UIStroke", { Color = C.borderSoft, Thickness = 1 }, chip)
    local keyLbl = new("TextLabel", {
        Position = UDim2.fromOffset(3, 0), Size = UDim2.new(1, -6, 1, 0),
        BackgroundTransparency = 1, Text = opts.value or "None", Font = Enum.Font.GothamBold,
        TextSize = 10, TextColor3 = Theme.accent, TextTruncate = Enum.TextTruncate.AtEnd, Parent = chip,
    })
    local obj = { listening = false }

    local function render(anim)
        local bg = obj.listening and mix(Theme.accent, C.surface, 0.8) or C.surfaceAlt
        local tr = obj.listening and 0 or 0.35
        local chipBg = obj.listening and Theme.accent or C.inset
        local chipFg = obj.listening and Theme.onAccent or Theme.accent
        local chipStrokeCol = obj.listening and Theme.accent or C.borderSoft
        if anim then
            tween(row, 0.14, { BackgroundColor3 = bg, BackgroundTransparency = tr })
            tween(chip, 0.14, { BackgroundColor3 = chipBg })
            tween(chipStroke, 0.14, { Color = chipStrokeCol })
            tween(keyLbl, 0.14, { TextColor3 = chipFg })
        else
            row.BackgroundColor3 = bg
            row.BackgroundTransparency = tr
            chip.BackgroundColor3 = chipBg
            chipStroke.Color = chipStrokeCol
            keyLbl.TextColor3 = chipFg
        end
    end
    bindTheme(function() render(false) end)
    function obj:setLabel(text) keyLbl.Text = text end
    function obj:setListening(v)
        self.listening = v and true or false
        render(true)
    end
    row.MouseButton1Click:Connect(function()
        if opts.onClick then opts.onClick(obj) end
    end)
    row.MouseEnter:Connect(function()
        if not obj.listening then tween(row, 0.12, { BackgroundTransparency = 0.05 }) end
    end)
    row.MouseLeave:Connect(function()
        if not obj.listening then tween(row, 0.12, { BackgroundTransparency = 0.35 }) end
    end)
    return obj
end

-- Color row ----------------------------------------------------------------
local function addColorRow(parent, opts)
    local stateColor = opts.color
    local row = new("TextButton", {
        Size = UDim2.new(1, 0, 0, 38), BackgroundColor3 = C.surfaceAlt, BackgroundTransparency = 1,
        BorderSizePixel = 0, AutoButtonColor = false, Text = "", LayoutOrder = nextOrder(parent), Parent = parent,
    })
    new("UICorner", { CornerRadius = UDim.new(0, 9) }, row)
    new("TextLabel", {
        Position = UDim2.fromOffset(6, 0), Size = UDim2.new(1, -100, 1, 0),
        BackgroundTransparency = 1, Text = opts.label or "Color", Font = Enum.Font.Gotham,
        TextSize = 12, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, Parent = row,
    })
    local hexLbl = new("TextLabel", {
        Position = UDim2.new(1, -92, 0, 0), Size = UDim2.fromOffset(54, 38),
        BackgroundTransparency = 1, Text = toHex(stateColor), Font = Enum.Font.Gotham,
        TextSize = 10, TextColor3 = C.muted, TextXAlignment = Enum.TextXAlignment.Right, Parent = row,
    })
    local swatch = new("Frame", {
        Size = UDim2.fromOffset(30, 20), Position = UDim2.new(1, -34, 0.5, -10),
        BackgroundColor3 = stateColor, BorderSizePixel = 0, Parent = row,
    })
    new("UICorner", { CornerRadius = UDim.new(0, 6) }, swatch)
    new("UIStroke", { Color = C.border, Thickness = 1 }, swatch)

    row.MouseButton1Click:Connect(function()
        openColorPopup(opts.title or opts.label or "Color", stateColor, function(col)
            stateColor = col
            swatch.BackgroundColor3 = col
            hexLbl.Text = toHex(col)
            if opts.onChange then opts.onChange(col) end
        end, swatch)
    end)
    row.MouseEnter:Connect(function() tween(row, 0.12, { BackgroundTransparency = 0.45 }) end)
    row.MouseLeave:Connect(function() tween(row, 0.12, { BackgroundTransparency = 1 }) end)
    return row
end

-- Quick key hint row -------------------------------------------------------
local function addKeyRow(parent, key, text)
    local row = new("Frame", {
        Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = C.inset, BorderSizePixel = 0,
        LayoutOrder = nextOrder(parent), Parent = parent,
    })
    new("UICorner", { CornerRadius = UDim.new(0, 8) }, row)
    local chipW = math.max(28, #key * 7 + 14)
    local chip = new("TextLabel", {
        Position = UDim2.fromOffset(6, 6), Size = UDim2.fromOffset(chipW, 18),
        BackgroundColor3 = C.elevated, BorderSizePixel = 0, Text = key, Font = Enum.Font.GothamBold,
        TextSize = 9, TextColor3 = Theme.accent, Parent = row,
    })
    new("UICorner", { CornerRadius = UDim.new(0, 5) }, chip)
    new("TextLabel", {
        Position = UDim2.fromOffset(chipW + 16, 0), Size = UDim2.new(1, -chipW - 22, 1, 0),
        BackgroundTransparency = 1, Text = text, Font = Enum.Font.Gotham, TextSize = 11,
        TextColor3 = C.muted, TextXAlignment = Enum.TextXAlignment.Left, Parent = row,
    })
    bindTheme(function(t) chip.TextColor3 = t.accent end)
    return row
end

-- FOV live preview ---------------------------------------------------------
local fovPreviewCircle, fovPreviewStroke, fovPreviewRadius
local function refreshFOVPreview()
    if not fovPreviewCircle then return end
    local r = Settings.Aimbot.FovRadius
    local d = 10 + math.sqrt(math.clamp(r / 700, 0, 1)) * 94
    fovPreviewCircle.Size = UDim2.fromOffset(d, d)
    fovPreviewCircle.BackgroundColor3 = Settings.Aimbot.FovFillColor
    fovPreviewCircle.BackgroundTransparency = Settings.Aimbot.FovFillTransparency
    fovPreviewStroke.Color = Settings.Aimbot.FovCircleColor
    fovPreviewStroke.Transparency = Settings.Aimbot.FovCircleTransparency
    fovPreviewStroke.Thickness = math.clamp(Settings.Aimbot.Thickness, 1, 4)
    fovPreviewRadius.Text = tostring(math.floor(r + 0.5)) .. " px"
end

local function addFovPreview(parent)
    local frame = new("Frame", {
        Size = UDim2.new(1, 0, 0, 126), BackgroundColor3 = C.inset, BorderSizePixel = 0,
        ClipsDescendants = true, LayoutOrder = nextOrder(parent), Parent = parent,
    })
    new("UICorner", { CornerRadius = UDim.new(0, 10) }, frame)
    new("UIStroke", { Color = C.borderSoft, Thickness = 1 }, frame)

    for k = 1, 4 do
        local x = k / 5
        new("Frame", {
            Size = UDim2.new(0, 1, 1, 0), Position = UDim2.new(x, 0, 0, 0),
            BackgroundColor3 = C.borderSoft, BackgroundTransparency = 0.55, BorderSizePixel = 0, Parent = frame,
        })
    end
    for k = 1, 3 do
        local y = k / 4
        new("Frame", {
            Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(0, 0, y, 0),
            BackgroundColor3 = C.borderSoft, BackgroundTransparency = 0.55, BorderSizePixel = 0, Parent = frame,
        })
    end
    local cx, cy = 0.5, 65
    new("Frame", {
        Size = UDim2.fromOffset(24, 1), AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(cx, 0, 0, cy), BackgroundColor3 = C.muted, BackgroundTransparency = 0.3,
        BorderSizePixel = 0, Parent = frame,
    })
    new("Frame", {
        Size = UDim2.fromOffset(1, 24), AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(cx, 0, 0, cy), BackgroundColor3 = C.muted, BackgroundTransparency = 0.3,
        BorderSizePixel = 0, Parent = frame,
    })
    local centerDot = new("Frame", {
        Size = UDim2.fromOffset(4, 4), AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(cx, 0, 0, cy), BackgroundColor3 = Theme.accent, BorderSizePixel = 0, Parent = frame,
    })
    new("UICorner", { CornerRadius = UDim.new(1, 0) }, centerDot)
    bindTheme(function(t) centerDot.BackgroundColor3 = t.accent end)

    fovPreviewCircle = new("Frame", {
        Size = UDim2.fromOffset(40, 40), AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(cx, 0, 0, cy), BackgroundColor3 = Settings.Aimbot.FovFillColor,
        BackgroundTransparency = Settings.Aimbot.FovFillTransparency, BorderSizePixel = 0, Parent = frame,
    })
    new("UICorner", { CornerRadius = UDim.new(1, 0) }, fovPreviewCircle)
    fovPreviewStroke = new("UIStroke", {
        Color = Settings.Aimbot.FovCircleColor, Thickness = Settings.Aimbot.Thickness,
        Transparency = Settings.Aimbot.FovCircleTransparency,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, fovPreviewCircle)

    new("TextLabel", {
        Position = UDim2.fromOffset(10, 8), Size = UDim2.fromOffset(140, 12),
        BackgroundTransparency = 1, Text = "LIVE PREVIEW", Font = Enum.Font.GothamBold,
        TextSize = 8, TextColor3 = C.faint, TextXAlignment = Enum.TextXAlignment.Left, Parent = frame,
    })
    fovPreviewRadius = new("TextLabel", {
        Position = UDim2.new(1, -84, 0, 8), Size = UDim2.fromOffset(74, 12),
        BackgroundTransparency = 1, Text = "200 px", Font = Enum.Font.GothamBold,
        TextSize = 9, TextColor3 = C.muted, TextXAlignment = Enum.TextXAlignment.Right, Parent = frame,
    })
    refreshFOVPreview()
    return frame
end

-- Theme swatches -----------------------------------------------------------
local function addThemeSwatches(parent)
    local holder = new("Frame", {
        Size = UDim2.new(1, 0, 0, 172), BackgroundTransparency = 1, BorderSizePixel = 0,
        LayoutOrder = nextOrder(parent), Parent = parent,
    })
    new("UIGridLayout", {
        CellSize = UDim2.new(0.5, -4, 0, 36), CellPadding = UDim2.new(0, 8, 0, 8),
        SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Left,
    }, holder)
    local swatches = {}
    for i, th in ipairs(Themes) do
        local b = new("TextButton", {
            BackgroundColor3 = C.surfaceAlt, BorderSizePixel = 0, AutoButtonColor = false,
            Text = "", LayoutOrder = i, Parent = holder,
        })
        new("UICorner", { CornerRadius = UDim.new(0, 9) }, b)
        local stroke = new("UIStroke", { Color = C.borderSoft, Thickness = 1 }, b)
        local dot = new("Frame", {
            Size = UDim2.fromOffset(14, 14), Position = UDim2.fromOffset(10, 11),
            BackgroundColor3 = th.accent, BorderSizePixel = 0, Parent = b,
        })
        new("UICorner", { CornerRadius = UDim.new(1, 0) }, dot)
        local lbl = new("TextLabel", {
            Position = UDim2.fromOffset(32, 0), Size = UDim2.new(1, -36, 1, 0),
            BackgroundTransparency = 1, Text = th.name, Font = Enum.Font.GothamBold,
            TextSize = 11, TextColor3 = C.muted, TextXAlignment = Enum.TextXAlignment.Left, Parent = b,
        })
        b.MouseButton1Click:Connect(function()
            applyTheme(i)
        end)
        b.MouseEnter:Connect(function()
            if currentThemeIndex ~= i then tween(b, 0.12, { BackgroundColor3 = C.elevated }) end
        end)
        b.MouseLeave:Connect(function()
            if currentThemeIndex ~= i then tween(b, 0.12, { BackgroundColor3 = C.surfaceAlt }) end
        end)
        swatches[i] = { button = b, stroke = stroke, label = lbl, dot = dot, theme = th }
    end
    local function renderSwatches()
        for i, s in ipairs(swatches) do
            local selected = (i == currentThemeIndex)
            s.button.BackgroundColor3 = selected and mix(s.theme.accent, C.surface, 0.82) or C.surfaceAlt
            s.stroke.Color = selected and s.theme.accent or C.borderSoft
            s.stroke.Thickness = selected and 1.5 or 1
            s.stroke.Transparency = selected and 0 or 0.2
            s.label.TextColor3 = selected and C.text or C.muted
            s.dot.BackgroundColor3 = s.theme.accent
        end
    end
    bindTheme(renderSwatches)
    return holder
end

-- =========================================================================
--  PAGE CONTENT
-- =========================================================================
local flingToggleWidget, keybindWidget
local toggleFling, resetCharacter, resetWindowPosition
local keybindGuardUntil = 0

local function handleKeybindClick(w)
    if os.clock() < keybindGuardUntil then return end
    if Settings.Aimbot.KeybindListening then
        Settings.Aimbot.KeybindListening = false
        w:setListening(false)
        w:setLabel(keyLabel(Settings.Aimbot.Keybind))
    else
        Settings.Aimbot.KeybindListening = true
        w:setListening(true)
        w:setLabel("Press a key…")
    end
end

-- ─────────────────────────────── Aimbot ──────────────────────────────────
do
    local A = Settings.Aimbot
    local L, R = pageColumns[1].left, pageColumns[1].right

    local core = makeCard(L, { icon = "◎", title = "Aimbot Core", subtitle = "Master switch, targeting and input" })
    addGroupLabel(core, "Activation")
    addToggle(core, {
        label = "Enable Aimbot", desc = "Master switch for all targeting",
        value = A.Enabled,
        onChange = function(v)
            A.Enabled = v
            if not v then A.IsAimKeyDown = false end
            refreshNavDots()
        end,
    })
    addGroupLabel(core, "Behaviour")
    addToggle(core, {
        label = "Auto Lock", desc = "Aim continuously without holding a key",
        value = A.AutoLock, onChange = function(v) A.AutoLock = v end,
    })
    addToggle(core, {
        label = "Soft Aim", desc = "Blend toward the target instead of snapping",
        value = A.SoftAim, onChange = function(v) A.SoftAim = v end,
    })
    addToggle(core, {
        label = "Team Check", desc = "Ignore players on your team",
        value = A.TeamCheck, onChange = function(v) A.TeamCheck = v end,
    })
    addToggle(core, {
        label = "Wall Check", desc = "Only target players you can see",
        value = A.WallCheck, onChange = function(v) A.WallCheck = v end,
    })
    addGroupLabel(core, "Activation Key")
    keybindWidget = addKeybindRow(core, {
        label = "Aim Keybind", desc = "Click, then press any key or mouse button",
        value = keyLabel(A.Keybind), onClick = handleKeybindClick,
    })
    addSegmented(core, {
        label = "Keybind Mode", options = { "Hold", "Toggle" }, value = A.KeybindMode,
        onChange = function(v)
            A.KeybindMode = v
            if v == "Hold" then A.IsAimKeyDown = false end
        end,
    })

    local behaviour = makeCard(L, { icon = "➤", title = "Aim Behaviour", subtitle = "Selection, smoothing and prediction" })
    addSegmented(behaviour, {
        label = "Aim Part", options = { "Head", "Torso" },
        value = (A.AimPart == "Head") and "Head" or "Torso",
        onChange = function(v) A.AimPart = (v == "Head") and "Head" or "HumanoidRootPart" end,
    })
    addSegmented(behaviour, {
        label = "Smoothing Mode", options = { "Exponential", "Linear" }, value = A.SmoothingMode,
        onChange = function(v) A.SmoothingMode = v end,
    })
    addSlider(behaviour, {
        label = "FOV Radius", min = 50, max = 700, step = 1, value = A.FovRadius,
        format = function(v) return tostring(math.floor(v + 0.5)) .. " px" end,
        onChange = function(v) A.FovRadius = v; refreshFOVPreview() end,
    })
    addSlider(behaviour, {
        label = "Smoothing", min = 0, max = 3, step = 0.01, value = A.Smoothing,
        format = function(v) return string.format("%.2f", v) end,
        onChange = function(v) A.Smoothing = v end,
    })
    addSlider(behaviour, {
        label = "Prediction", min = 0, max = 0.3, step = 0.01, value = A.Prediction,
        format = function(v) return string.format("%.2f s", v) end,
        onChange = function(v) A.Prediction = v end,
    })
    addSlider(behaviour, {
        label = "Max Range", min = 50, max = 5000, step = 50, value = A.MaxRange,
        format = function(v) return tostring(math.floor(v + 0.5)) .. " studs" end,
        onChange = function(v) A.MaxRange = v end,
    })
    addSlider(behaviour, {
        label = "Soft Aim Strength", min = 0.01, max = 0.30, step = 0.01, value = A.SoftAimStrength,
        format = function(v) return string.format("%.2f", v) end,
        onChange = function(v) A.SoftAimStrength = v end,
    })

    local fov = makeCard(R, { icon = "◆", title = "FOV Appearance", subtitle = "Circle styling with live preview" })
    addToggle(fov, {
        label = "Show FOV Circle", desc = "Draw the targeting radius around the cursor",
        value = A.ShowFov, onChange = function(v) A.ShowFov = v end,
    })
    addFovPreview(fov)
    addColorRow(fov, {
        label = "Circle Color", title = "FOV Circle Color", color = A.FovCircleColor,
        onChange = function(col) A.FovCircleColor = col; refreshFOVPreview() end,
    })
    addColorRow(fov, {
        label = "Fill Color", title = "FOV Fill Color", color = A.FovFillColor,
        onChange = function(col) A.FovFillColor = col; refreshFOVPreview() end,
    })
    addSlider(fov, {
        label = "Fill Transparency", min = 0, max = 1, step = 0.01, value = A.FovFillTransparency,
        format = function(v) return string.format("%.2f", v) end,
        onChange = function(v) A.FovFillTransparency = v; refreshFOVPreview() end,
    })
    addSlider(fov, {
        label = "Circle Transparency", min = 0, max = 1, step = 0.01, value = A.FovCircleTransparency,
        format = function(v) return string.format("%.2f", v) end,
        onChange = function(v) A.FovCircleTransparency = v; refreshFOVPreview() end,
    })
    addSlider(fov, {
        label = "Outline Thickness", min = 1, max = 5, step = 1, value = A.Thickness,
        format = function(v) return tostring(math.floor(v + 0.5)) .. " px" end,
        onChange = function(v) A.Thickness = v; refreshFOVPreview() end,
    })

    local quick = makeCard(R, { icon = "⚙", title = "Quick Reference", subtitle = "Controls at a glance" })
    addKeyRow(quick, "F2", "Show or hide the Axiom dashboard")
    addKeyRow(quick, "F", "Toggle the fling cycle")
    addKeyRow(quick, "R", "Reset your character")
    addKeyRow(quick, "RMB", "Default aim bind — change it on this page")
    addNote(quick, "Tip: Hold-to-aim pairs best with Auto Lock off. Soft Aim replaces the classic smoothing curve while it is active, and Prediction leads moving targets by their velocity.")
end

-- ─────────────────────────────── Visuals ─────────────────────────────────
do
    local E = Settings.ESP
    local B, O, T, S = E.Box, E.Outlines, E.Tracers, E.Skeleton
    local L, R = pageColumns[2].left, pageColumns[2].right

    local box = makeCard(L, { icon = "◆", title = "Box ESP", subtitle = "Screen-space boxes and player readouts" })
    addToggle(box, {
        label = "Enable ESP", desc = "Master switch for every visual overlay", value = E.Enabled,
        onChange = function(v) E.Enabled = v; refreshNavDots() end,
    })
    addToggle(box, { label = "Enable Boxes", desc = "Draw a box around alive players", value = B.Enabled, onChange = function(v) B.Enabled = v; refreshNavDots() end })
    addToggle(box, { label = "Team Check", value = B.TeamCheck, onChange = function(v) B.TeamCheck = v end })
    addToggle(box, { label = "Team Color Override", desc = "Use TeamColor instead of the box color", value = B.TeamColorOverride, onChange = function(v) B.TeamColorOverride = v end })
    addToggle(box, { label = "Show Name", value = B.ShowName, onChange = function(v) B.ShowName = v end })
    addToggle(box, { label = "Show Distance", value = B.ShowDistance, onChange = function(v) B.ShowDistance = v end })
    addToggle(box, { label = "Show Health", value = B.ShowHealth, onChange = function(v) B.ShowHealth = v end })
    addToggle(box, { label = "Health Gradient", desc = "Red to amber to green health colours", value = B.HealthGradient, onChange = function(v) B.HealthGradient = v end })
    addToggle(box, { label = "Fill Box", value = B.FillBox, onChange = function(v) B.FillBox = v end })
    addSegmented(box, {
        label = "Health Display", options = { "Bar", "Text", "Both" }, value = B.HealthType,
        onChange = function(v) B.HealthType = v end,
    })

    local styling = makeCard(L, { icon = "◆", title = "Box Styling", subtitle = "Colour, fill and target emphasis" })
    addColorRow(styling, { label = "Box Color", title = "Box Color", color = B.Color, onChange = function(col) B.Color = col end })
    addSlider(styling, {
        label = "Box Fill Transparency", min = 0, max = 1, step = 0.01, value = B.FillTransparency,
        format = function(v) return string.format("%.2f", v) end,
        onChange = function(v) B.FillTransparency = v end,
    })
    addNote(styling, "Boxes are projected from each character's 3D bounds, so R6 and R15 rigs both fit cleanly. The current aim target is outlined in your theme accent.")

    local skel = makeCard(L, { icon = "◆", title = "R15 Skeleton", subtitle = "Joint-to-joint bone lines" })
    addToggle(skel, { label = "Enable Skeleton", value = S.Enabled, onChange = function(v) S.Enabled = v; refreshNavDots() end })
    addToggle(skel, { label = "Team Check", value = S.TeamCheck, onChange = function(v) S.TeamCheck = v end })
    addColorRow(skel, { label = "Skeleton Color", title = "Skeleton Color", color = S.Color, onChange = function(col) S.Color = col end })
    addSlider(skel, {
        label = "Skeleton Thickness", min = 1, max = 3, step = 1, value = S.Thickness,
        format = function(v) return tostring(math.floor(v + 0.5)) .. " px" end,
        onChange = function(v) S.Thickness = v end,
    })

    local outlines = makeCard(R, { icon = "◆", title = "Outlines / Chams", subtitle = "Highlight-based player glow" })
    addToggle(outlines, { label = "Enable Outlines", value = O.Enabled, onChange = function(v) O.Enabled = v; refreshNavDots() end })
    addToggle(outlines, { label = "Team Check", value = O.TeamCheck, onChange = function(v) O.TeamCheck = v end })
    addToggle(outlines, { label = "Team Color", desc = "Fill with each player's team colour", value = O.TeamColor, onChange = function(v) O.TeamColor = v end })
    addToggle(outlines, { label = "Always On Top", desc = "Show through walls when enabled", value = O.AlwaysOnTop, onChange = function(v) O.AlwaysOnTop = v end })
    addColorRow(outlines, { label = "Outline Color", title = "Outline Color", color = O.OutlineColor, onChange = function(col) O.OutlineColor = col end })
    addColorRow(outlines, { label = "Fill Color", title = "Chams Fill Color", color = O.FillColor, onChange = function(col) O.FillColor = col end })
    addSlider(outlines, {
        label = "Outline Transparency", min = 0, max = 1, step = 0.01, value = O.OutlineTransparency,
        format = function(v) return string.format("%.2f", v) end, onChange = function(v) O.OutlineTransparency = v end,
    })
    addSlider(outlines, {
        label = "Fill Transparency", min = 0, max = 1, step = 0.01, value = O.FillTransparency,
        format = function(v) return string.format("%.2f", v) end, onChange = function(v) O.FillTransparency = v end,
    })

    local tracers = makeCard(R, { icon = "◆", title = "Tracers", subtitle = "Lines from the screen edge to players" })
    addToggle(tracers, { label = "Enable Tracers", value = T.Enabled, onChange = function(v) T.Enabled = v; refreshNavDots() end })
    addToggle(tracers, { label = "Team Check", value = T.TeamCheck, onChange = function(v) T.TeamCheck = v end })
    addToggle(tracers, { label = "Team Color", value = T.TeamColor, onChange = function(v) T.TeamColor = v end })
    addColorRow(tracers, { label = "Tracer Color", title = "Tracer Color", color = T.Color, onChange = function(col) T.Color = col end })
    addSlider(tracers, {
        label = "Tracer Thickness", min = 1, max = 5, step = 1, value = T.Thickness,
        format = function(v) return tostring(math.floor(v + 0.5)) .. " px" end,
        onChange = function(v) T.Thickness = v end,
    })
    addNote(tracers, "Outlines use Roblox Highlights and tracers draw from the bottom centre of the screen. Both honour their team checks independently.")
end

-- ─────────────────────────────── Movement ────────────────────────────────
do
    local WS, FL = Settings.Movement.Walkspeed, Settings.Movement.Fly
    local L, R = pageColumns[3].left, pageColumns[3].right

    local speed = makeCard(L, { icon = "➤", title = "Walkspeed", subtitle = "Consistent speed override" })
    addToggle(speed, {
        label = "Override Walkspeed", desc = "Applied to your Humanoid every frame while enabled",
        value = WS.Enabled,
        onChange = function(v) WS.Enabled = v; refreshNavDots() end,
    })
    addSlider(speed, {
        label = "Walkspeed", min = 16, max = 200, step = 1, value = WS.Speed,
        format = function(v) return tostring(math.floor(v + 0.5)) .. " studs/s" end,
        onChange = function(v) WS.Speed = v end,
    })
    addNote(speed, "Disabling the override simply stops writing to WalkSpeed, so the game keeps whatever value it last set.")

    local fly = makeCard(L, { icon = "➤", title = "Flight", subtitle = "Free movement with your character" })
    addToggle(fly, {
        label = "Enable Fly", desc = "WASD to move · Space up · Ctrl down",
        value = FL.Enabled,
        onChange = function(v) FL.Enabled = v; refreshNavDots() end,
    })
    addSlider(fly, {
        label = "Fly Speed", min = 10, max = 250, step = 1, value = FL.Speed,
        format = function(v) return tostring(math.floor(v + 0.5)) .. " studs/s" end,
        onChange = function(v) FL.Speed = v end,
    })
    addNote(fly, "Flight uses PlatformStand with a velocity controller and moves relative to your camera. Turning it off, dying or unloading restores normal movement.")

    local fling = makeCard(R, { icon = "➤", title = "Fling Cycle", subtitle = "Chaotic character launcher" })
    flingToggleWidget = addToggle(fling, {
        label = "Enable Fling Cycle (F)", desc = "Visits every other player in sequence",
        value = Settings.Fling.Enabled,
        onChange = function(v) toggleFling(v) end,
    })
    addNote(fling, "Each target is launched for up to five seconds before the cycle advances. Disabling the cycle clears injected forces, restores your original CFrame, and resets FallenPartsDestroyHeight.")
    addKeyRow(fling, "F", "Toggle fling cycle from anywhere")

    local char = makeCard(R, { icon = "⚙", title = "Character", subtitle = "Respawn and session hygiene" })
    addAction(char, { text = "Reset Character  (R)", style = "danger", onClick = function() resetCharacter() end })
    addNote(char, "Reset breaks your own joints, just like pressing R. Use it to recover if a teleport or fling leaves your character in an awkward spot.")
end

-- ─────────────────────────────── Interface ───────────────────────────────
do
    local L, R = pageColumns[4].left, pageColumns[4].right

    local appearance = makeCard(L, { icon = "⚙", title = "Appearance", subtitle = "Themes and dashboard scale" })
    addGroupLabel(appearance, "Accent Theme")
    addThemeSwatches(appearance)
    addSlider(appearance, {
        label = "Menu Scale", min = 0.85, max = 1.15, step = 0.05, value = Settings.Menu.Scale,
        format = function(v) return tostring(math.floor(v * 100 + 0.5)) .. "%" end,
        onChange = function(v)
            Settings.Menu.Scale = v
            MainScale.Scale = v
            if closePopup then closePopup() end
        end,
    })
    addAction(appearance, { text = "Recenter Window", onClick = function() resetWindowPosition() end })
    addNote(appearance, "Scale is applied live with UIScale, so text and controls stay crisp at every size. The window remembers where you drag it until you recenter it.")

    local about = makeCard(L, { icon = "◎", title = "About Axiom", subtitle = "Version 6.0  ·  Obsidian rebuild" })
    addNote(about, "A ground-up rebuild of Sentinel Game Tools v5 with a tabbed dashboard, card layout, HSV colour picker, live FOV preview and balanced two-column settings.")
    addNote(about, "Everything runs locally from this single Luau script. No external executables, loaders or webhooks are involved.")

    local controls = makeCard(R, { icon = "⚙", title = "Controls", subtitle = "Global shortcuts" })
    addKeyRow(controls, "F2", "Show, hide or restore the dashboard")
    addKeyRow(controls, "F", "Toggle the fling cycle")
    addKeyRow(controls, "R", "Reset your character")
    addKeyRow(controls, "RMB", "Default aim keybind — change it on the Aimbot page")
    addKeyRow(controls, "W A S D", "Fly · Space rises · Left Ctrl descends")
    addNote(controls, "Shortcuts are ignored while Roblox chat or a text field has focus. The aim keybind is captured the next time you press a key or mouse button after clicking the bind row.")

    local maintenance = makeCard(R, { icon = "◆", title = "Maintenance", subtitle = "Unload and reset helpers" })
    addAction(maintenance, { text = "Unload Axiom", style = "danger", onClick = function() if cleanup then cleanup() end end })
    addNote(maintenance, "Unload destroys every Axiom window, ESP overlay and Highlight, cancels the fling cycle, removes flight, and restores your character state.")
    addAction(maintenance, { text = "Reset Window Position", onClick = function() resetWindowPosition() end })
    addNote(maintenance, "If the dashboard is dragged off-screen or minimized, this returns it to the centre of the viewport.")
end

setActiveTab(1, true)
refreshNavDots()

-- =========================================================================
--  OVERLAY LAYERS
-- =========================================================================
local FovGui = new("ScreenGui", {
    Name = "AxiomFOV_v6", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 3,
}, PlayerGui)
local ESPGui = new("ScreenGui", {
    Name = "AxiomESP_v6", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 2,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, PlayerGui)
local HighlightFolder = new("Folder", { Name = "AxiomHighlights_v6", Parent = workspace })

local FovFrame = new("Frame", {
    Name = "FOVCircle", AnchorPoint = Vector2.new(0.5, 0.5),
    Size = UDim2.fromOffset(400, 400), Position = UDim2.fromOffset(640, 360),
    BackgroundColor3 = Settings.Aimbot.FovFillColor, BackgroundTransparency = Settings.Aimbot.FovFillTransparency,
    BorderSizePixel = 0, Active = false, Parent = FovGui,
})
new("UICorner", { CornerRadius = UDim.new(1, 0) }, FovFrame)
local FovStroke = new("UIStroke", {
    Color = Settings.Aimbot.FovCircleColor, Thickness = Settings.Aimbot.Thickness,
    Transparency = Settings.Aimbot.FovCircleTransparency,
    ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
}, FovFrame)

-- =========================================================================
--  AIMBOT
-- =========================================================================
local currentAimTarget = nil
local A = Settings.Aimbot

local function getAimPart(char)
    if not char then return nil end
    local part = char:FindFirstChild(A.AimPart)
    if part and part:IsA("BasePart") then return part end
    return nil
end

local function isVisibleFromCamera(cam, pos, targetChar)
    if not A.WallCheck then return true end
    local ignore = { cam }
    if LocalPlayer.Character then table.insert(ignore, LocalPlayer.Character) end
    table.insert(ignore, targetChar)
    local ok, parts = pcall(function() return cam:GetPartsObscuringTarget({ pos }, ignore) end)
    if not ok then return true end
    return #parts == 0
end

local function getClosestTarget(cam, radius)
    local best, bestDist = nil, radius
    local mouse = UserInputService:GetMouseLocation()
    local myChar = LocalPlayer.Character
    local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
    local myPos = myRoot and myRoot.Position
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and plr.Character and passesTeam(plr, A.TeamCheck) then
            local ch = plr.Character
            local hum = ch:FindFirstChildOfClass("Humanoid")
            local part = getAimPart(ch)
            if hum and hum.Health > 0 and part then
                local pos = part.Position
                local inRange = true
                if myPos and (pos - myPos).Magnitude > A.MaxRange then inRange = false end
                if inRange then
                    local sp, onScreen = cam:WorldToViewportPoint(pos)
                    if onScreen and sp.Z > 0 then
                        local d = (Vector2.new(sp.X, sp.Y) - mouse).Magnitude
                        if d < bestDist and isVisibleFromCamera(cam, pos, ch) then
                            bestDist = d
                            best = plr
                        end
                    end
                end
            end
        end
    end
    return best
end

local function aimAt(cam, target, dt)
    local char = target.Character
    local part = getAimPart(char)
    if not part then return end
    local targetPos = part.Position
    if A.Prediction > 0 then
        local vel = part.AssemblyLinearVelocity
        if vel.Magnitude < 0.01 then
            local root = char:FindFirstChild("HumanoidRootPart")
            vel = root and root.AssemblyLinearVelocity or Vector3.zero
        end
        targetPos = targetPos + vel * A.Prediction
    end
    local camPos = cam.CFrame.Position
    local delta = targetPos - camPos
    if delta.Magnitude < 0.001 then return end
    local desired = delta.Unit
    local current = cam.CFrame.LookVector
    local newDir
    if A.SoftAim then
        newDir = current:Lerp(desired, math.clamp(A.SoftAimStrength, 0.01, 0.3))
    else
        local sm = math.max(A.Smoothing, 0)
        if sm <= 0.01 then
            newDir = desired
        elseif A.SmoothingMode == "Exponential" then
            local alpha = math.clamp(1 - math.exp(-(sm * 3.3) * dt), 0.004, 0.6)
            newDir = current:Lerp(desired, alpha)
        else
            local perFrame = math.clamp(sm * 0.02, 0.002, 0.3)
            local alpha = 1 - (1 - perFrame) ^ (dt * 60)
            newDir = current:Lerp(desired, math.clamp(alpha, 0.002, 0.5))
        end
    end
    if newDir.Magnitude < 0.0001 then return end
    newDir = newDir.Unit
    cam.CFrame = CFrame.lookAt(camPos, camPos + newDir)
end

local function updateAimbot(cam, dt)
    if not cam or not A.Enabled or not (A.AutoLock or A.IsAimKeyDown) then
        currentAimTarget = nil
        return
    end
    local target = getClosestTarget(cam, A.FovRadius)
    currentAimTarget = target
    if target then aimAt(cam, target, dt) end
end

-- =========================================================================
--  MOVEMENT: WALKSPEED, FLIGHT, FLING
-- =========================================================================
local flyBV = nil
local flyWasActive = false

local function clearFlight()
    if flyBV then
        pcall(function() flyBV:Destroy() end)
        flyBV = nil
    end
    local ch = LocalPlayer.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    if hum then
        pcall(function() hum.PlatformStand = false end)
    end
end

local function updateMovement(cam)
    local WS = Settings.Movement.Walkspeed
    if WS.Enabled then
        local ch = LocalPlayer.Character
        local hum = ch and ch:FindFirstChildOfClass("Humanoid")
        if hum then hum.WalkSpeed = WS.Speed end
    end

    local F = Settings.Movement.Fly
    if F.Enabled then
        flyWasActive = true
        local ch = LocalPlayer.Character
        local hum = ch and ch:FindFirstChildOfClass("Humanoid")
        local root = ch and ch:FindFirstChild("HumanoidRootPart")
        if hum and root and hum.Health > 0 and cam then
            hum.PlatformStand = true
            if not flyBV or flyBV.Parent ~= root then
                if flyBV then flyBV:Destroy() end
                flyBV = Instance.new("BodyVelocity")
                flyBV.Name = "AxiomFly_v6"
                flyBV.MaxForce = Vector3.new(9e9, 9e9, 9e9)
                flyBV.P = 1e6
                flyBV.Parent = root
            end
            local move = Vector3.zero
            if UserInputService:IsKeyDown(Enum.KeyCode.W) then move += cam.CFrame.LookVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) then move -= cam.CFrame.LookVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then move -= cam.CFrame.RightVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then move += cam.CFrame.RightVector end
            if UserInputService:IsKeyDown(Enum.KeyCode.Space) then move += Vector3.yAxis end
            if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then move -= Vector3.yAxis end
            if move.Magnitude > 0 then move = move.Unit * F.Speed end
            flyBV.Velocity = move
        elseif flyBV then
            flyBV:Destroy()
            flyBV = nil
        end
    elseif flyBV or flyWasActive then
        flyWasActive = false
        clearFlight()
    end
end

local function setFallenHeight(v)
    pcall(function() workspace.FallenPartsDestroyHeight = v end)
end

local function removeFlingForces(ply)
    local ch = ply.Character
    if not ch then return end
    for _, d in ipairs(ch:GetDescendants()) do
        if d.Name == "FlingBV_P" or d.Name == "FlingBV_T" then
            pcall(function() d:Destroy() end)
        elseif ply ~= LocalPlayer and (d:IsA("BodyVelocity") or d:IsA("BodyThrust") or d:IsA("VectorForce") or d:IsA("LinearVelocity")) then
            pcall(function() d:Destroy() end)
        end
    end
end

local function flingTarget(target, secs, keepAlive)
    local pc = LocalPlayer.Character
    local ph = pc and pc:FindFirstChildOfClass("Humanoid")
    local pr = ph and ph.RootPart
    local tc = target and target.Character
    local th = tc and tc:FindFirstChildOfClass("Humanoid")
    local tr = th and th.RootPart
    if not (pc and ph and pr and tc and th and tr) then return end
    if th.Health <= 0 then return end

    for _, d in ipairs(tc:GetDescendants()) do
        if d:IsA("BasePart") then pcall(function() d.Anchored = false end) end
    end
    for _, d in ipairs(tc:GetDescendants()) do
        if d ~= tr and (d:IsA("BodyVelocity") or d:IsA("BodyThrust") or d:IsA("VectorForce") or d:IsA("LinearVelocity")) then
            pcall(function() d:Destroy() end)
        end
    end
    pcall(function() th:SetStateEnabled(Enum.HumanoidStateType.Seated, false) end)
    pcall(function() ph:SetStateEnabled(Enum.HumanoidStateType.Seated, false) end)
    setFallenHeight(0 / 0)

    local bv = Instance.new("BodyVelocity")
    bv.Name = "FlingBV_T"
    bv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
    bv.P = 1e6
    bv.Parent = tr
    local pbv = pr:FindFirstChild("FlingBV_P")
    if not pbv then
        pbv = Instance.new("BodyVelocity")
        pbv.Name = "FlingBV_P"
        pbv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
        pbv.P = 1e6
        pbv.Parent = pr
    end

    local start = os.clock()
    local ang = 0
    local ok, err = pcall(function()
        while keepAlive() and tr.Parent and tc.Parent and th.Health > 0 and (os.clock() - start) < secs do
            local dir = Vector3.new(math.random(-300, 300), math.random(300, 800), math.random(-300, 300)).Unit
            local f = 500000
            bv.Velocity = dir * f
            tr.AssemblyLinearVelocity = dir * f
            ang += 100
            local pos = tr.Position
            local cf = CFrame.new(pos) * CFrame.new(0, 1.5, 0) * CFrame.Angles(math.rad(ang), 0, 0)
            pr.CFrame = cf
            if pc.PrimaryPart then pcall(function() pc:PivotTo(cf) end) end
            pr.AssemblyLinearVelocity = Vector3.new(9e7, 9e8, 9e7)
            pr.AssemblyAngularVelocity = Vector3.new(9e8, 9e8, 9e8)
            task.wait(0.05)
            if not (keepAlive() and tr.Parent and tc.Parent) then break end
            ang += 100
            local pos2 = tr.Position
            cf = CFrame.new(pos2) * CFrame.new(0, -1.5, 0) * CFrame.Angles(math.rad(ang), 0, 0)
            pr.CFrame = cf
            if pc.PrimaryPart then pcall(function() pc:PivotTo(cf) end) end
            pr.AssemblyLinearVelocity = Vector3.new(9e7, 9e8, 9e7)
            pr.AssemblyAngularVelocity = Vector3.new(9e8, 9e8, 9e8)
            task.wait(0.05)
        end
    end)

    if bv then pcall(function() bv:Destroy() end) end
    if tr and tr.Parent then
        pcall(function()
            tr.AssemblyLinearVelocity = Vector3.zero
            tr.AssemblyAngularVelocity = Vector3.zero
        end)
    end
    if pbv and pbv.Parent then pcall(function() pbv:Destroy() end) end
    if ph then pcall(function() ph:SetStateEnabled(Enum.HumanoidStateType.Seated, true) end) end
    setFallenHeight(Settings.Fling.OriginalFallenHeight)
    if not ok then warn("[Axiom] fling: " .. tostring(err)) end
end

local function flingCycle()
    while Settings.Fling.Enabled do
        local targets = {}
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer and p.Character and p.Character:FindFirstChild("HumanoidRootPart") then
                table.insert(targets, p)
            end
        end
        if #targets == 0 then
            task.wait(0.5)
        else
            for _, t in ipairs(targets) do
                if not Settings.Fling.Enabled then break end
                if t.Parent and t.Character and t.Character:FindFirstChild("HumanoidRootPart") then
                    pcall(flingTarget, t, 5, function() return Settings.Fling.Enabled end)
                end
                if Settings.Fling.Enabled then task.wait(0.35) end
            end
        end
        if Settings.Fling.Enabled then task.wait(0.5) end
    end
end

toggleFling = function(enable)
    enable = enable and true or false
    local wasActive = Settings.Fling.Enabled or Settings.Fling.Thread ~= nil or Settings.Fling.OriginalCFrame ~= nil
    Settings.Fling.Enabled = enable
    if enable then
        local ch = LocalPlayer.Character
        local root = ch and ch:FindFirstChild("HumanoidRootPart")
        Settings.Fling.OriginalCFrame = root and root.CFrame or nil
        Settings.Fling.OriginalFallenHeight = workspace.FallenPartsDestroyHeight
        if Settings.Fling.Thread then
            pcall(task.cancel, Settings.Fling.Thread)
            Settings.Fling.Thread = nil
        end
        Settings.Fling.Thread = task.spawn(flingCycle)
    else
        if Settings.Fling.Thread then
            pcall(task.cancel, Settings.Fling.Thread)
            Settings.Fling.Thread = nil
        end
        if wasActive then
            for _, p in ipairs(Players:GetPlayers()) do removeFlingForces(p) end
            local orig = Settings.Fling.OriginalCFrame
            if orig then
                local ch = LocalPlayer.Character
                local root = ch and ch:FindFirstChild("HumanoidRootPart")
                if root then
                    root.AssemblyLinearVelocity = Vector3.zero
                    root.AssemblyAngularVelocity = Vector3.zero
                    root.CFrame = orig
                    if ch.PrimaryPart then pcall(function() ch:PivotTo(orig) end) end
                end
                Settings.Fling.OriginalCFrame = nil
            end
            local ch = LocalPlayer.Character
            local hum = ch and ch:FindFirstChildOfClass("Humanoid")
            if hum then pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Seated, true) end) end
            setFallenHeight(Settings.Fling.OriginalFallenHeight)
        end
    end
    if flingToggleWidget then flingToggleWidget:set(enable, true) end
    refreshNavDots()
end

resetCharacter = function()
    local ch = LocalPlayer.Character
    if ch then
        local ok = pcall(function() ch:BreakJoints() end)
        if not ok then
            local hum = ch:FindFirstChildOfClass("Humanoid")
            if hum then pcall(function() hum.Health = 0 end) end
        end
    else
        pcall(function() LocalPlayer:LoadCharacter() end)
    end
end

resetWindowPosition = function()
    menuMinimized = false
    MiniPill.Visible = false
    WindowRoot.Visible = true
    WindowRoot.Position = UDim2.fromScale(0.5, 0.5)
    if closePopup then closePopup() end
end

-- =========================================================================
--  ESP RENDERER (screen-space overlay + Highlight outlines)
-- =========================================================================
local espObjects = {}
local SKEL_PAIRS = {
    { "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" },
    { "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
    { "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
    { "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
    { "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
}

local function createESPObject(player)
    local o = { player = player, Frames = {}, SkLines = {}, SkPairs = SKEL_PAIRS }
    local function addFrame(class, props)
        props.Parent = ESPGui
        local f = new(class, props)
        table.insert(o.Frames, f)
        return f
    end

    local hl = Instance.new("Highlight")
    hl.Name = player.Name
    hl.Enabled = false
    hl.Adornee = player.Character
    hl.Parent = HighlightFolder
    o.Highlight = hl
    o.CharConn = player.CharacterAdded:Connect(function(char)
        hl.Adornee = char
    end)

    o.Tracer = addFrame("Frame", {
        Name = "Tracer", Visible = false, AnchorPoint = Vector2.new(0.5, 0.5),
        BackgroundColor3 = Color3.fromRGB(255, 100, 100), BorderSizePixel = 0, ZIndex = 1,
    })
    o.Fill = addFrame("Frame", {
        Name = "BoxFill", Visible = false, BackgroundTransparency = 1,
        BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 2,
    })
    new("UICorner", { CornerRadius = UDim.new(0, 2) }, o.Fill)
    o.L = addFrame("Frame", { Name = "BoxL", Size = UDim2.new(0, 1, 0, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Visible = false, ZIndex = 3 })
    o.R = addFrame("Frame", { Name = "BoxR", Size = UDim2.new(0, 1, 0, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Visible = false, ZIndex = 3 })
    o.T = addFrame("Frame", { Name = "BoxT", Size = UDim2.new(0, 1, 0, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Visible = false, ZIndex = 3 })
    o.B = addFrame("Frame", { Name = "BoxB", Size = UDim2.new(0, 1, 0, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Visible = false, ZIndex = 3 })

    o.HpBg = addFrame("Frame", {
        Name = "HealthBg", Visible = false, BackgroundColor3 = Color3.fromRGB(14, 15, 22),
        BackgroundTransparency = 0.2, BorderSizePixel = 0, ZIndex = 4,
    })
    new("UICorner", { CornerRadius = UDim.new(0, 1) }, o.HpBg)
    o.HpFill = addFrame("Frame", {
        Name = "HealthFill", Visible = false, AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = Color3.fromRGB(94, 255, 110), BorderSizePixel = 0, ZIndex = 5,
    })
    new("UICorner", { CornerRadius = UDim.new(0, 1) }, o.HpFill)

    o.NameLbl = addFrame("TextLabel", {
        Name = "NameLabel", Visible = false, Size = UDim2.fromOffset(240, 15), BackgroundTransparency = 1,
        Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Color3.new(1, 1, 1),
        TextStrokeColor3 = Color3.new(0, 0, 0), TextStrokeTransparency = 0.35,
        TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, ZIndex = 7,
    })
    o.DistLbl = addFrame("TextLabel", {
        Name = "DistanceLabel", Visible = false, Size = UDim2.fromOffset(220, 14), BackgroundTransparency = 1,
        Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = Color3.new(1, 1, 1),
        TextStrokeColor3 = Color3.new(0, 0, 0), TextStrokeTransparency = 0.35,
        TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, ZIndex = 7,
    })
    o.HpLbl = addFrame("TextLabel", {
        Name = "HealthLabel", Visible = false, Size = UDim2.fromOffset(180, 14), BackgroundTransparency = 1,
        Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Color3.fromRGB(94, 255, 110),
        TextStrokeColor3 = Color3.new(0, 0, 0), TextStrokeTransparency = 0.35,
        TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, ZIndex = 7,
    })

    for i = 1, #SKEL_PAIRS do
        o.SkLines[i] = addFrame("Frame", {
            Name = "SkeletonLine" .. i, Visible = false, AnchorPoint = Vector2.new(0.5, 0.5),
            BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 2,
        })
    end
    espObjects[player] = o
    return o
end

local function destroyESPObject(player)
    local o = espObjects[player]
    if not o then return end
    espObjects[player] = nil
    if o.CharConn then pcall(function() o.CharConn:Disconnect() end) end
    if o.Highlight then pcall(function() o.Highlight:Destroy() end) end
    for _, f in ipairs(o.Frames) do pcall(function() f:Destroy() end) end
end

local function hideESPObject(o)
    if o.Highlight then o.Highlight.Enabled = false end
    for _, f in ipairs(o.Frames) do f.Visible = false end
end

local function hideBoxFrames(o)
    o.Fill.Visible = false
    o.L.Visible = false; o.R.Visible = false; o.T.Visible = false; o.B.Visible = false
    o.HpBg.Visible = false; o.HpFill.Visible = false
    o.NameLbl.Visible = false; o.DistLbl.Visible = false; o.HpLbl.Visible = false
end

local function projectCharacterBounds(cam, char)
    local ok, cf, size = pcall(function() return char:GetBoundingBox() end)
    if not ok or not cf or not size or size.Y <= 0 then return nil end
    local halfX, halfY, halfZ = size.X * 0.5, size.Y * 0.5, size.Z * 0.5
    local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
    for sx = -1, 1, 2 do
        for sy = -1, 1, 2 do
            for sz = -1, 1, 2 do
                local world = cf:PointToWorldSpace(Vector3.new(sx * halfX, sy * halfY, sz * halfZ))
                local sp = cam:WorldToViewportPoint(world)
                if sp.Z <= 0 then return nil end
                if sp.X < minX then minX = sp.X end
                if sp.X > maxX then maxX = sp.X end
                if sp.Y < minY then minY = sp.Y end
                if sp.Y > maxY then maxY = sp.Y end
            end
        end
    end
    if (maxX - minX) > 6000 or (maxY - minY) > 6000 then return nil end
    return minX, minY, maxX, maxY
end

local function updateESP(cam)
    local e = Settings.ESP
    local localChar = LocalPlayer.Character
    local localRoot = localChar and localChar:FindFirstChild("HumanoidRootPart")
    local screenW, screenH = cam.ViewportSize.X, cam.ViewportSize.Y
    local originX, originY = screenW * 0.5, screenH
    local fixedGreen = Color3.fromRGB(94, 255, 110)

    for player, o in pairs(espObjects) do
        if not player.Parent then
            destroyESPObject(player)
        else
            local char = player.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local root = char and char:FindFirstChild("HumanoidRootPart")
            if not e.Enabled or not char or not hum or hum.Health <= 0 or not root then
                hideESPObject(o)
            else
                -- Outlines / chams ------------------------------------------------
                local outl = e.Outlines
                local outlShow = outl.Enabled and passesTeam(player, outl.TeamCheck)
                o.Highlight.Enabled = outlShow
                if outlShow then
                    if o.Highlight.Adornee ~= char then o.Highlight.Adornee = char end
                    o.Highlight.DepthMode = outl.AlwaysOnTop and Enum.HighlightDepthMode.AlwaysOnTop or Enum.HighlightDepthMode.Occluded
                    o.Highlight.FillColor = outl.TeamColor and teamColorOf(player, outl.FillColor) or outl.FillColor
                    o.Highlight.FillTransparency = math.clamp(outl.FillTransparency, 0, 1)
                    o.Highlight.OutlineColor = outl.OutlineColor
                    o.Highlight.OutlineTransparency = math.clamp(outl.OutlineTransparency, 0, 1)
                end

                -- Boxes -----------------------------------------------------------
                local box = e.Box
                local boxShow = box.Enabled and passesTeam(player, box.TeamCheck)
                local boundsOk = false
                if boxShow then
                    local minX, minY, maxX, maxY = projectCharacterBounds(cam, char)
                    if minX then
                        boundsOk = true
                        local x0 = math.floor(minX + 0.5)
                        local y0 = math.floor(minY + 0.5)
                        local x1 = math.floor(maxX + 0.5)
                        local y1 = math.floor(maxY + 0.5)
                        if x1 - x0 < 2 then x1 = x0 + 2 end
                        if y1 - y0 < 2 then y1 = y0 + 2 end
                        local bw, bh = x1 - x0, y1 - y0
                        local isTarget = (currentAimTarget == player)
                        local col = isTarget and Theme.accent or (box.TeamColorOverride and teamColorOf(player, box.Color) or box.Color)

                        for _, side in ipairs({ o.L, o.R, o.T, o.B }) do
                            side.Visible = true
                            side.BackgroundColor3 = col
                            side.BackgroundTransparency = 0
                        end
                        o.L.Position = UDim2.fromOffset(x0, y0); o.L.Size = UDim2.fromOffset(1, bh)
                        o.R.Position = UDim2.fromOffset(x1 - 1, y0); o.R.Size = UDim2.fromOffset(1, bh)
                        o.T.Position = UDim2.fromOffset(x0, y0); o.T.Size = UDim2.fromOffset(bw, 1)
                        o.B.Position = UDim2.fromOffset(x0, y1 - 1); o.B.Size = UDim2.fromOffset(bw, 1)

                        if box.FillBox then
                            o.Fill.Visible = true
                            o.Fill.Position = UDim2.fromOffset(x0, y0)
                            o.Fill.Size = UDim2.fromOffset(bw, bh)
                            o.Fill.BackgroundColor3 = col
                            o.Fill.BackgroundTransparency = math.clamp(box.FillTransparency, 0, 1)
                        else
                            o.Fill.Visible = false
                        end

                        local hp = hum.Health
                        local mhp = math.max(hum.MaxHealth, 1)
                        local frac = math.clamp(hp / mhp, 0, 1)
                        local hpCol = box.HealthGradient and healthColor(hp, mhp) or fixedGreen
                        local showHP = box.ShowHealth
                        if showHP and (box.HealthType == "Bar" or box.HealthType == "Both") then
                            o.HpBg.Visible = true
                            o.HpBg.Position = UDim2.fromOffset(x0 - 6, y0)
                            o.HpBg.Size = UDim2.fromOffset(3, bh)
                            o.HpFill.Visible = true
                            o.HpFill.Size = UDim2.new(1, 0, frac, 0)
                            o.HpFill.BackgroundColor3 = hpCol
                        else
                            o.HpBg.Visible = false
                            o.HpFill.Visible = false
                        end
                        if showHP and (box.HealthType == "Text" or box.HealthType == "Both") then
                            o.HpLbl.Visible = true
                            o.HpLbl.Position = UDim2.fromOffset(x0, y1 + 3)
                            o.HpLbl.Text = string.format("HP %d / %d", math.ceil(hp), math.ceil(mhp))
                            o.HpLbl.TextColor3 = hpCol
                        else
                            o.HpLbl.Visible = false
                        end

                        if box.ShowName then
                            o.NameLbl.Visible = true
                            o.NameLbl.Position = UDim2.fromOffset(x0, y0 - 17)
                            o.NameLbl.Text = player.Name
                            o.NameLbl.TextColor3 = col
                        else
                            o.NameLbl.Visible = false
                        end
                        if box.ShowDistance and localRoot then
                            local dd = (localRoot.Position - root.Position).Magnitude
                            o.DistLbl.Visible = true
                            o.DistLbl.Position = UDim2.fromOffset(x0, y0 - 30)
                            o.DistLbl.Text = string.format("%d studs (%.1fm)", math.floor(dd), dd * 0.28)
                            o.DistLbl.TextColor3 = col
                        else
                            o.DistLbl.Visible = false
                        end
                    end
                end
                if not boundsOk then hideBoxFrames(o) end

                -- Tracers ---------------------------------------------------------
                local tr = e.Tracers
                local tracerShow = tr.Enabled and passesTeam(player, tr.TeamCheck)
                if tracerShow then
                    local sp = cam:WorldToViewportPoint(root.Position)
                    if sp.Z > 0 then
                        local dx, dy = sp.X - originX, sp.Y - originY
                        local len = math.sqrt(dx * dx + dy * dy)
                        if len > 2 then
                            o.Tracer.Visible = true
                            o.Tracer.Position = UDim2.fromOffset(originX + dx * 0.5, originY + dy * 0.5)
                            o.Tracer.Size = UDim2.fromOffset(len, tr.Thickness)
                            o.Tracer.Rotation = math.deg(math.atan2(dy, dx))
                            local col = currentAimTarget == player and Theme.accent or (tr.TeamColor and teamColorOf(player, tr.Color) or tr.Color)
                            o.Tracer.BackgroundColor3 = col
                        else
                            o.Tracer.Visible = false
                        end
                    else
                        o.Tracer.Visible = false
                    end
                else
                    o.Tracer.Visible = false
                end

                -- R15 Skeleton ----------------------------------------------------
                local sk = e.Skeleton
                local skShow = sk.Enabled and passesTeam(player, sk.TeamCheck)
                if skShow then
                    for i, pair in ipairs(o.SkPairs) do
                        local line = o.SkLines[i]
                        local p1 = char:FindFirstChild(pair[1])
                        local p2 = char:FindFirstChild(pair[2])
                        if p1 and p2 and p1:IsA("BasePart") and p2:IsA("BasePart") then
                            local s1 = cam:WorldToViewportPoint(p1.Position)
                            local s2 = cam:WorldToViewportPoint(p2.Position)
                            if s1.Z > 0 and s2.Z > 0 then
                                local dx, dy = s2.X - s1.X, s2.Y - s1.Y
                                local len = math.sqrt(dx * dx + dy * dy)
                                if len > 1 then
                                    line.Visible = true
                                    line.Position = UDim2.fromOffset(s1.X + dx * 0.5, s1.Y + dy * 0.5)
                                    line.Size = UDim2.fromOffset(len, sk.Thickness)
                                    line.Rotation = math.deg(math.atan2(dy, dx))
                                    line.BackgroundColor3 = sk.Color
                                else
                                    line.Visible = false
                                end
                            else
                                line.Visible = false
                            end
                        else
                            line.Visible = false
                        end
                    end
                else
                    for _, line in ipairs(o.SkLines) do line.Visible = false end
                end
            end
        end
    end
end

for _, plr in ipairs(Players:GetPlayers()) do
    if plr ~= LocalPlayer then createESPObject(plr) end
end
track(Players.PlayerAdded:Connect(function(plr)
    if plr ~= LocalPlayer then
        if espObjects[plr] then destroyESPObject(plr) end
        createESPObject(plr)
    end
end))
track(Players.PlayerRemoving:Connect(function(plr)
    destroyESPObject(plr)
end))

-- =========================================================================
--  INPUT
-- =========================================================================
track(UserInputService.InputBegan:Connect(function(input, processed)
    if cleanedUp then return end

    -- Keybind capture takes priority over everything, including UI clicks.
    if A.KeybindListening then
        local canceled = (input.KeyCode == Enum.KeyCode.Escape)
        local nb = nil
        if not canceled then
            local ut = input.UserInputType
            if ut == Enum.UserInputType.MouseButton1 or ut == Enum.UserInputType.MouseButton2 or ut == Enum.UserInputType.MouseButton3 then
                nb = ut
            elseif ut == Enum.UserInputType.Keyboard and input.KeyCode ~= Enum.KeyCode.Unknown then
                nb = input.KeyCode
            end
        end
        if canceled or nb ~= nil then
            if nb ~= nil then A.Keybind = nb end
            A.KeybindListening = false
            A.IsAimKeyDown = false
            keybindGuardUntil = os.clock() + 0.2
            if keybindWidget then
                keybindWidget:setListening(false)
                keybindWidget:setLabel(keyLabel(A.Keybind))
            end
        end
        return
    end

    if processed then return end

    if input.KeyCode == Enum.KeyCode.F2 then toggleMenu() end
    if input.KeyCode == Enum.KeyCode.F then toggleFling(not Settings.Fling.Enabled) end
    if input.KeyCode == Enum.KeyCode.R then resetCharacter() end

    local bind = A.Keybind
    if bind ~= nil and A.Enabled then
        local isBind = (input.KeyCode == bind) or (input.UserInputType == bind)
        if isBind then
            if A.KeybindMode == "Toggle" then
                A.IsAimKeyDown = not A.IsAimKeyDown
            else
                A.IsAimKeyDown = true
            end
        end
    end
end))

track(UserInputService.InputEnded:Connect(function(input)
    local bind = A.Keybind
    if bind ~= nil and A.KeybindMode == "Hold" then
        if input.KeyCode == bind or input.UserInputType == bind then
            A.IsAimKeyDown = false
        end
    end
end))

-- Window dragging ----------------------------------------------------------
local dragging = false
local dragStart, dragOrigin
Header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = true
        dragStart = input.Position
        dragOrigin = WindowRoot.Position
        if closePopup then closePopup() end
    end
end)
track(UserInputService.InputChanged:Connect(function(input)
    if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
        local delta = input.Position - dragStart
        WindowRoot.Position = UDim2.new(
            dragOrigin.X.Scale, dragOrigin.X.Offset + delta.X,
            dragOrigin.Y.Scale, dragOrigin.Y.Offset + delta.Y
        )
    end
end))
track(UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = false
    end
end))

-- Mini pill dragging / restore --------------------------------------------
local pillDragging = false
local pillMoved = false
local pillStart, pillOrigin
MiniPill.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        pillDragging = true
        pillMoved = false
        pillStart = input.Position
        pillOrigin = MiniPill.Position
    end
end)
track(UserInputService.InputChanged:Connect(function(input)
    if pillDragging and input.UserInputType == Enum.UserInputType.MouseMovement then
        local delta = input.Position - pillStart
        if delta.Magnitude > 3 then pillMoved = true end
        if pillMoved then
            MiniPill.Position = UDim2.new(
                pillOrigin.X.Scale, pillOrigin.X.Offset + delta.X,
                pillOrigin.Y.Scale, pillOrigin.Y.Offset + delta.Y
            )
        end
    end
end))
track(UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 and pillDragging then
        pillDragging = false
        if not pillMoved then restoreMenu() end
    end
end))

-- =========================================================================
--  MAIN RENDER LOOP
-- =========================================================================
track(RunService.RenderStepped:Connect(function(dt)
    if cleanedUp then return end
    local cam = workspace.CurrentCamera
    if cam then CurrentCam = cam end
    cam = CurrentCam

    updateAimbot(cam, dt)
    updateMovement(cam)

    local mouse = UserInputService:GetMouseLocation()
    FovFrame.Position = UDim2.fromOffset(mouse.X, mouse.Y)
    local diameter = math.max(2, A.FovRadius * 2)
    FovFrame.Size = UDim2.fromOffset(diameter, diameter)
    FovFrame.Visible = A.ShowFov and A.Enabled
    FovFrame.BackgroundColor3 = A.FovFillColor
    FovFrame.BackgroundTransparency = math.clamp(A.FovFillTransparency, 0, 1)
    FovStroke.Color = A.FovCircleColor
    FovStroke.Transparency = math.clamp(A.FovCircleTransparency, 0, 1)
    FovStroke.Thickness = A.Thickness

    if cam then
        updateESP(cam)
    else
        for _, o in pairs(espObjects) do hideESPObject(o) end
    end
end))

-- =========================================================================
--  UNLOAD + STARTUP
-- =========================================================================
cleanup = function()
    if cleanedUp then return end
    cleanedUp = true
    if _G.AxiomV6Cleanup == cleanup then _G.AxiomV6Cleanup = nil end

    if Settings.Fling.Enabled or Settings.Fling.Thread then
        pcall(function() toggleFling(false) end)
    end
    clearFlight()

    local ch = LocalPlayer.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    if hum then pcall(function() hum.WalkSpeed = 16 end) end

    for _, conn in ipairs(connections) do pcall(function() conn:Disconnect() end) end
    table.clear(connections)

    for plr in pairs(espObjects) do destroyESPObject(plr) end
    for _, obj in ipairs({ HighlightFolder, FovGui, ESPGui, UIGui }) do
        if obj then pcall(function() obj:Destroy() end) end
    end
end
_G.AxiomV6Cleanup = cleanup

toggleFling(false)
refreshNavDots()
print("[Axiom v6] Obsidian UI loaded — F2 toggles the dashboard.")

