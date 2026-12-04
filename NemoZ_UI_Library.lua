local NemoZLibrary = {}

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local TextService = game:GetService("TextService")
local HttpService = game:GetService("HttpService")
local GuiService = game:GetService("GuiService")
local Player = Players.LocalPlayer

local TargetParent = nil
pcall(function() TargetParent = gethui() end)
if not TargetParent then
    pcall(function() TargetParent = CoreGui end)
end
if not TargetParent then TargetParent = Player:WaitForChild("PlayerGui") end

local DEFAULT_PRIMARY = Color3.fromRGB(46, 80, 144)
local DEFAULT_BACKGROUND = Color3.fromRGB(54, 69, 79)
local CONFIG_FILE = "NemoZ_Config.json"
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local MUTED = Color3.fromRGB(170, 180, 190)
local COMPONENT_EXTRAS = {8, 16}
local COMPONENT_TRANSPARENCY = {0.45, 0.7}
local MAIN_EXTRAS = {16, 32, 48, 64}
local MAIN_TRANSPARENCY = {0.4, 0.6, 0.78, 0.9}
local GLOW_IMAGE = "rbxassetid://5028857084"
local GLOW_SLICE = Rect.new(24, 24, 276, 276)

local HUE_SEQUENCE = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromHSV(0, 1, 1)),
    ColorSequenceKeypoint.new(1 / 6, Color3.fromHSV(1 / 6, 1, 1)),
    ColorSequenceKeypoint.new(2 / 6, Color3.fromHSV(2 / 6, 1, 1)),
    ColorSequenceKeypoint.new(3 / 6, Color3.fromHSV(3 / 6, 1, 1)),
    ColorSequenceKeypoint.new(4 / 6, Color3.fromHSV(4 / 6, 1, 1)),
    ColorSequenceKeypoint.new(5 / 6, Color3.fromHSV(5 / 6, 1, 1)),
    ColorSequenceKeypoint.new(1, Color3.fromHSV(0, 1, 1))
})

local SV_WHITE = NumberSequence.new({
    NumberSequenceKeypoint.new(0, 0),
    NumberSequenceKeypoint.new(1, 1)
})

local SV_BLACK = NumberSequence.new({
    NumberSequenceKeypoint.new(0, 1),
    NumberSequenceKeypoint.new(1, 0)
})

local function mix(color, amount)
    if amount >= 0 then
        return color:Lerp(WHITE, amount)
    end
    return color:Lerp(BLACK, -amount)
end

local function new(className, parent, props)
    local obj = Instance.new(className)
    if props then
        for key, value in pairs(props) do
            obj[key] = value
        end
    end
    obj.Parent = parent
    return obj
end

local ActiveTweens = setmetatable({}, {__mode = "k"})

local function tween(obj, duration, props, style, direction)
    local names = {}
    for name in pairs(props) do
        table.insert(names, name)
    end
    table.sort(names)
    local key = table.concat(names, "|")
    local running = ActiveTweens[obj]
    if not running then
        running = {}
        ActiveTweens[obj] = running
    end
    if running[key] then
        running[key]:Cancel()
    end
    local tw = TweenService:Create(
        obj,
        TweenInfo.new(duration, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out),
        props
    )
    running[key] = tw
    tw:Play()
    return tw
end

local function round(parent, radius)
    return new("UICorner", parent, {CornerRadius = UDim.new(0, radius)})
end

local function roundFull(parent)
    return new("UICorner", parent, {CornerRadius = UDim.new(1, 0)})
end

local function toRGB(color)
    return {
        math.floor(color.R * 255 + 0.5),
        math.floor(color.G * 255 + 0.5),
        math.floor(color.B * 255 + 0.5)
    }
end

local function fromRGBTable(data)
    return Color3.fromRGB(data[1], data[2], data[3])
end

local function toHex(color)
    local rgb = toRGB(color)
    return string.format("#%02X%02X%02X", rgb[1], rgb[2], rgb[3])
end

local function parseColor(text)
    local raw = tostring(text or "")
    local clean = raw:gsub("^%s+", ""):gsub("%s+$", "")
    local r, g, b = string.match(clean, "^(%d+)[,%s]+(%d+)[,%s]+(%d+)$")
    if r then
        return Color3.fromRGB(math.clamp(tonumber(r), 0, 255), math.clamp(tonumber(g), 0, 255), math.clamp(tonumber(b), 0, 255))
    end
    local hex = clean:gsub("^#", ""):gsub("^0[xX]", "")
    if string.match(hex, "^%x+$") then
        if #hex == 3 then
            local r3 = tonumber(string.sub(hex, 1, 1) .. string.sub(hex, 1, 1), 16)
            local g3 = tonumber(string.sub(hex, 2, 2) .. string.sub(hex, 2, 2), 16)
            local b3 = tonumber(string.sub(hex, 3, 3) .. string.sub(hex, 3, 3), 16)
            return Color3.fromRGB(r3, g3, b3)
        elseif #hex == 6 then
            return Color3.fromRGB(
                tonumber(string.sub(hex, 1, 2), 16),
                tonumber(string.sub(hex, 3, 4), 16),
                tonumber(string.sub(hex, 5, 6), 16)
            )
        end
    end
    if string.match(clean, "^%d+$") then
        local value = tonumber(clean)
        if value and value <= 16777215 then
            return Color3.fromRGB(math.floor(value / 65536) % 256, math.floor(value / 256) % 256, value % 256)
        end
    end
    return nil
end

local function buildAuraColors(primary)
    local keypoints = {}
    local count = 8
    for i = 0, count do
        local t = i / count
        table.insert(keypoints, ColorSequenceKeypoint.new(t, mix(primary, 0.35 * math.cos(t * math.pi))))
    end
    return ColorSequence.new(keypoints)
end

local function isPointer(input)
    return input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch
end

local function isMove(input)
    return input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch
end

function NemoZLibrary:CreateWindow(config)
    config = config or {}

    local Window = {
        TabButtons = {},
        TabPages = {},
        TabSetters = {}
    }

    local Name = config.Name or "NemoZ Menu"

    local Theme = {
        Primary = DEFAULT_PRIMARY,
        Background = DEFAULT_BACKGROUND
    }
    Window.Theme = Theme

    local ThemeListeners = {}
    local IntroDone = false
    local MainWindow
    local HomePage
    local HomePickers = {}
    local Keybinds = {}
    local listeningBind = nil

    local function onTheme(callback)
        table.insert(ThemeListeners, callback)
        callback()
    end

    local function fireTheme()
        for _, callback in ipairs(ThemeListeners) do
            pcall(callback)
        end
    end

    local themePending = false
    local function requestTheme()
        themePending = true
    end
    RunService.Heartbeat:Connect(function()
        if themePending then
            themePending = false
            fireTheme()
        end
    end)

    local function bindBg(obj, prop, amount)
        onTheme(function()
            obj[prop] = mix(Theme.Background, amount)
        end)
    end

    local function bindPrimary(obj, prop, amount)
        onTheme(function()
            obj[prop] = mix(Theme.Primary, amount)
        end)
    end

    local function saveConfig()
        pcall(function()
            writefile(CONFIG_FILE, HttpService:JSONEncode({
                Primary = toRGB(Theme.Primary),
                Background = toRGB(Theme.Background)
            }))
        end)
    end

    local function loadConfig()
        local ok, data = pcall(function()
            if isfile and isfile(CONFIG_FILE) then
                return HttpService:JSONDecode(readfile(CONFIG_FILE))
            end
            return nil
        end)
        if ok and type(data) == "table" then
            if type(data.Primary) == "table" and #data.Primary == 3 then
                Theme.Primary = fromRGBTable(data.Primary)
            end
            if type(data.Background) == "table" and #data.Background == 3 then
                Theme.Background = fromRGBTable(data.Background)
            end
            return true
        end
        return false
    end

    local saveToken = 0
    local function scheduleSave()
        saveToken = saveToken + 1
        local token = saveToken
        task.delay(0.6, function()
            if token == saveToken then
                saveConfig()
            end
        end)
    end

    loadConfig()

    local AuraRegistry = {}
    local auraRandom = Random.new()

    local function addAura(parent, extras, transparencies, options)
        options = options or {}
        local controller = {Entries = {}}
        for index = #extras, 1, -1 do
            local extra = extras[index]
            local layer = new("ImageLabel", parent, {
                Name = "AuraLayer_" .. index,
                AnchorPoint = Vector2.new(0.5, 0.5),
                Size = UDim2.new(1, extra * 2, 1, extra * 2),
                Position = UDim2.new(0.5, 0, 0.5, 0),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Image = GLOW_IMAGE,
                ImageColor3 = WHITE,
                ImageTransparency = transparencies[index],
                ScaleType = Enum.ScaleType.Slice,
                SliceCenter = GLOW_SLICE,
                Active = false
            })
            local scale = new("UIScale", layer, {Scale = 1})
            local fadeOffset = (index % 3) * 0.08
            local gradient = new("UIGradient", layer, {
                Rotation = 45 + index * 20,
                Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, fadeOffset),
                    NumberSequenceKeypoint.new(0.3, 0.5 - fadeOffset),
                    NumberSequenceKeypoint.new(0.55, 0.12 + fadeOffset),
                    NumberSequenceKeypoint.new(0.8, 0.55),
                    NumberSequenceKeypoint.new(1, 0.2 + fadeOffset)
                })
            })
            onTheme(function()
                gradient.Color = buildAuraColors(Theme.Primary)
            end)
            local entry = {
                Image = layer,
                Scale = scale,
                Gradient = gradient,
                Base = transparencies[index],
                Seed = auraRandom:NextNumber(1, 500),
                Speed = (options.rotate and 0.35 or 0.55) + index * 0.12,
                Amplitude = options.amplitude or 2,
                Rotate = options.rotate or false,
                Fast = options.fast or false,
                Group = options.group or parent,
                Phase = auraRandom:NextInteger(0, 1),
                Index = index,
                Boost = 0,
                BoostTarget = 0
            }
            table.insert(AuraRegistry, entry)
            table.insert(controller.Entries, entry)
        end
        function controller:SetBoost(value)
            for _, entry in ipairs(self.Entries) do
                entry.BoostTarget = value
            end
        end
        return controller
    end

    local function addStroke(parent, thickness, amount)
        local stroke = new("UIStroke", parent, {
            Thickness = thickness or 1.5,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        })
        bindBg(stroke, "Color", amount or 0.18)
        return stroke
    end

    local function makeSection(parent, text)
        local section = new("Frame", parent, {
            Size = UDim2.new(0.9, 0, 0, 28),
            BackgroundTransparency = 1,
            BorderSizePixel = 0
        })
        local label = new("TextLabel", section, {
            Size = UDim2.new(1, 0, 0, 22),
            BackgroundTransparency = 1,
            Text = text,
            Font = Enum.Font.GothamBold,
            TextSize = 13,
            TextXAlignment = Enum.TextXAlignment.Left
        })
        bindPrimary(label, "TextColor3", 0.5)
        local line = new("Frame", section, {
            Size = UDim2.new(1, 0, 0, 2),
            Position = UDim2.new(0, 0, 1, -3),
            BorderSizePixel = 0
        })
        round(line, 1)
        bindPrimary(line, "BackgroundColor3", 0)
        return section
    end

    local function attachPressFx(button, aura, hoverScale, pressScale)
        local scale = new("UIScale", button, {Scale = 1})
        local hovering = false
        local pressing = false
        local function apply()
            local target = 1
            if pressing then
                target = pressScale or 0.96
            elseif hovering then
                target = hoverScale or 1.02
            end
            tween(
                scale,
                pressing and 0.1 or 0.16,
                {Scale = target},
                pressing and Enum.EasingStyle.Quad or Enum.EasingStyle.Back
            )
            if aura then
                aura:SetBoost(pressing and 1.6 or (hovering and 1 or 0))
            end
        end
        button.MouseEnter:Connect(function()
            hovering = true
            apply()
        end)
        button.MouseLeave:Connect(function()
            hovering = false
            pressing = false
            apply()
        end)
        button.InputBegan:Connect(function(input)
            if isPointer(input) then
                pressing = true
                apply()
            end
        end)
        button.InputEnded:Connect(function(input)
            if isPointer(input) then
                pressing = false
                apply()
            end
        end)
    end

    local function createColorPickerCore(parent, position, size, initialColor, onChange, scroller)
        local container = new("Frame", parent, {
            Position = position,
            Size = size,
            BackgroundTransparency = 1,
            BorderSizePixel = 0
        })

        local h, s, v = initialColor:ToHSV()

        local svArea = new("Frame", container, {
            Size = UDim2.new(1, 0, 1, -34),
            BackgroundColor3 = Color3.fromHSV(h, 1, 1),
            BorderSizePixel = 0,
            Active = true
        })
        round(svArea, 10)

        local whiteOverlay = new("Frame", svArea, {
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundColor3 = WHITE,
            BorderSizePixel = 0,
            Active = false
        })
        round(whiteOverlay, 10)
        new("UIGradient", whiteOverlay, {Transparency = SV_WHITE})

        local blackOverlay = new("Frame", svArea, {
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundColor3 = BLACK,
            BorderSizePixel = 0,
            Active = false
        })
        round(blackOverlay, 10)
        new("UIGradient", blackOverlay, {Rotation = 90, Transparency = SV_BLACK})

        local svCursor = new("Frame", svArea, {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.new(0, 18, 0, 18),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = 5,
            Active = false
        })
        roundFull(svCursor)
        new("UIStroke", svCursor, {
            Color = WHITE,
            Thickness = 2.5,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        })

        local hueHolder = new("Frame", container, {
            Position = UDim2.new(0, 0, 1, -24),
            Size = UDim2.new(1, 0, 0, 24),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Active = true
        })

        local hueTrack = new("Frame", hueHolder, {
            Position = UDim2.new(0, 12, 0.5, -5),
            Size = UDim2.new(1, -24, 0, 10),
            BackgroundColor3 = WHITE,
            BorderSizePixel = 0
        })
        roundFull(hueTrack)
        new("UIGradient", hueTrack, {Color = HUE_SEQUENCE})

        local hueKnob = new("Frame", hueTrack, {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.new(0, 22, 0, 22),
            Position = UDim2.new(h, 0, 0.5, 0),
            BackgroundColor3 = Color3.fromHSV(h, 1, 1),
            BorderSizePixel = 0,
            ZIndex = 3,
            Active = false
        })
        roundFull(hueKnob)
        new("UIStroke", hueKnob, {
            Color = WHITE,
            Thickness = 3,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        })

        local function refreshVisuals()
            svArea.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
            svCursor.Position = UDim2.new(s, 0, 1 - v, 0)
            hueKnob.Position = UDim2.new(h, 0, 0.5, 0)
            hueKnob.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
        end

        local function emit()
            onChange(Color3.fromHSV(h, s, v))
        end

        local function pickSV(pos)
            local areaPos = svArea.AbsolutePosition
            local areaSize = svArea.AbsoluteSize
            local inset = GuiService:GetGuiInset()
            s = math.clamp((pos.X - areaPos.X) / areaSize.X, 0, 1)
            v = 1 - math.clamp((pos.Y + inset.Y - areaPos.Y) / areaSize.Y, 0, 1)
            refreshVisuals()
            emit()
        end

        local function pickHue(pos)
            local trackPos = hueTrack.AbsolutePosition
            local trackSize = hueTrack.AbsoluteSize
            h = math.clamp((pos.X - trackPos.X) / trackSize.X, 0, 1)
            refreshVisuals()
            emit()
        end

        local dragMode = nil
        local function beginDrag(mode, input)
            dragMode = mode
            if scroller then scroller.ScrollingEnabled = false end
            if mode == "sv" then
                pickSV(input.Position)
            else
                pickHue(input.Position)
            end
        end

        svArea.InputBegan:Connect(function(input)
            if isPointer(input) then
                beginDrag("sv", input)
            end
        end)
        hueHolder.InputBegan:Connect(function(input)
            if isPointer(input) then
                beginDrag("hue", input)
            end
        end)
        UserInputService.InputChanged:Connect(function(input)
            if dragMode and isMove(input) then
                if dragMode == "sv" then
                    pickSV(input.Position)
                else
                    pickHue(input.Position)
                end
            end
        end)
        UserInputService.InputEnded:Connect(function(input)
            if dragMode and isPointer(input) then
                dragMode = nil
                if scroller then scroller.ScrollingEnabled = true end
            end
        end)

        local function setColor(color)
            local nh, ns, nv = color:ToHSV()
            if ns > 0.001 and nv > 0.001 then
                h = nh
            end
            s = ns
            v = nv
            refreshVisuals()
        end

        refreshVisuals()
        return container, setColor
    end

    do
        local IntroGui = new("ScreenGui", TargetParent, {
            Name = "NemoZ_IntroScreen",
            IgnoreGuiInset = true,
            ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
            DisplayOrder = 100
        })

        local IntroBackground = new("Frame", IntroGui, {
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundColor3 = Color3.new(0, 0, 0),
            BorderSizePixel = 0,
            BackgroundTransparency = 0,
            ZIndex = 1
        })

        local IntroSound = new("Sound", IntroGui, {
            SoundId = "rbxassetid://125090389445721",
            Volume = 1
        })
        pcall(function() IntroSound:Play() end)

        local camera = workspace.CurrentCamera
        local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
        local unit = math.clamp(math.min(viewport.X, viewport.Y) / 560, 0.5, 1.6)
        local centerY = 0.42
        local arcCount = 14
        local outerCount = 20
        local innerCount = 14
        local sparkCount = 14
        local introColor = config.IntroColor or Theme.Primary
        local glowColor = mix(introColor, 0.5)
        local sparkColor = mix(introColor, 0.75)
        local rng = Random.new()

        local function clamp01(x)
            return math.clamp(x, 0, 1)
        end

        local function smooth(x)
            x = clamp01(x)
            return x * x * (3 - 2 * x)
        end

        local function lerp(a, b, x)
            return a + (b - a) * x
        end

        local function makeBlock(color)
            local frame = new("Frame", IntroBackground, {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Size = UDim2.new(0, 0, 0, 0),
                Position = UDim2.new(0.5, 0, centerY, 0),
                BackgroundColor3 = color,
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Visible = false,
                ZIndex = 3
            })
            new("UICorner", frame, {CornerRadius = UDim.new(0.28, 0)})
            local stroke = new("UIStroke", frame, {
                Color = glowColor,
                Thickness = 1.5,
                Transparency = 1,
                ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            })
            return {Frame = frame, Stroke = stroke}
        end

        local function place(block, x, y, size, rotation, alpha)
            local frame = block.Frame
            if size < 0.6 or alpha <= 0.01 then
                frame.Visible = false
                return
            end
            frame.Visible = true
            frame.Size = UDim2.new(0, size, 0, size)
            frame.Position = UDim2.new(0.5, x, centerY, y)
            frame.Rotation = rotation
            frame.BackgroundTransparency = 1 - alpha
            block.Stroke.Transparency = 1 - alpha * 0.45
        end

        local outer = {}
        for i = 1, outerCount do
            table.insert(outer, {
                Block = makeBlock(introColor),
                Angle = math.rad(-30 + (i - 1) * 18),
                Size = 17 + 13 * math.abs(math.sin((i - 1) * 0.9)),
                Phase = i * 1.7,
                StartX = rng:NextNumber(-0.5, 0.5),
                StartY = rng:NextNumber(60, 170),
                Delay = (i - 1) * 0.045,
                Tilt = rng:NextInteger(-14, 14)
            })
        end

        local inner = {}
        for j = 1, innerCount do
            table.insert(inner, {
                Block = makeBlock(introColor),
                Angle = (j - 1) * (math.pi * 2 / innerCount),
                Size = 9 + 8 * math.abs(math.cos((j - 1) * 1.3)),
                Phase = j * 2.3
            })
        end

        local sparks = {}
        for _ = 1, sparkCount do
            table.insert(sparks, {
                Block = makeBlock(sparkColor),
                Angle = rng:NextNumber(0, math.pi * 2),
                Radius = rng:NextNumber(1.12, 1.5),
                Size = rng:NextNumber(3, 6),
                Seed = rng:NextNumber(0, 100),
                Rate = rng:NextNumber(4, 9)
            })
        end

        local titleSize = math.max(22, math.floor(38 * unit))
        local titleHeight = titleSize + 16
        local textWidth = TextService:GetTextSize(Name, titleSize, Enum.Font.GothamMedium, Vector2.new(2000, 200)).X + 8

        local TextClip = new("Frame", IntroBackground, {
            Size = UDim2.new(0, 0, 0, titleHeight),
            Position = UDim2.new(0.5, -textWidth / 2, centerY, math.floor(170 * unit)),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ClipsDescendants = true,
            ZIndex = 4
        })

        local function makeTitle(color, zIndex)
            return new("TextLabel", TextClip, {
                Size = UDim2.new(0, textWidth, 1, 0),
                Position = UDim2.new(0, 0, 0, 0),
                BackgroundTransparency = 1,
                Text = Name,
                TextColor3 = color,
                TextTransparency = 1,
                Font = Enum.Font.GothamMedium,
                TextSize = titleSize,
                TextXAlignment = Enum.TextXAlignment.Left,
                ZIndex = zIndex
            })
        end

        local GhostUp = makeTitle(Color3.fromRGB(245, 248, 255), 4)
        local GhostDown = makeTitle(Color3.fromRGB(245, 248, 255), 4)
        local GhostCyan = makeTitle(Color3.fromRGB(80, 230, 255), 4)
        local GhostBlue = makeTitle(Color3.fromRGB(40, 90, 255), 4)
        local IntroTitle = makeTitle(Color3.fromRGB(245, 248, 255), 5)

        local EdgeGlow = new("Frame", TextClip, {
            Size = UDim2.new(0, 3, 1, -10),
            Position = UDim2.new(1, -3, 0, 5),
            BackgroundColor3 = Color3.fromRGB(150, 240, 255),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = 6
        })

        local bottomDistance = viewport.Y * (1 - centerY)
        local startClock = os.clock()
        local introConnection = RunService.RenderStepped:Connect(function()
            local t = os.clock() - startClock
            local fade = 1 - smooth((t - 4.2) / 0.8)
            local shrink = smooth((t - 1.0) / 1.3)
            local ringScale = lerp(1.5, 0.82, shrink)
            local sizeScale = lerp(1.35, 0.85, shrink)
            local radiusOuter = 150 * ringScale * unit
            local radiusInner = 108 * ringScale * unit
            local s = math.max(0, t - 1.8)
            local spin = s * s / (1 + s) * 0.9
            local pulseRamp = smooth((t - 1.6) / 1.0)

            IntroBackground.BackgroundTransparency = 1 - fade

            for i, item in ipairs(outer) do
                local x, y, size, alpha
                if i <= arcCount then
                    local p = smooth((t - item.Delay) / 0.95)
                    local angle = item.Angle + spin
                    x = lerp(item.StartX * viewport.X, math.cos(angle) * radiusOuter, p)
                    y = lerp(bottomDistance + item.StartY * unit, math.sin(angle) * radiusOuter, p)
                    size = item.Size * unit * sizeScale * lerp(0.35, 1, p)
                    alpha = fade * clamp01(p * 1.5)
                    size = size * (1 + 0.2 * pulseRamp * math.sin(t * 2.4 + item.Phase))
                    place(item.Block, x, y, size, math.deg(angle) + 30 + item.Tilt, alpha)
                else
                    local g = smooth((t - 1.6 - (i - arcCount - 1) * 0.07) / 0.7)
                    local angle = lerp(outer[arcCount].Angle, item.Angle, g) + spin
                    x = math.cos(angle) * radiusOuter
                    y = math.sin(angle) * radiusOuter
                    size = item.Size * unit * sizeScale * g * (1 + 0.2 * pulseRamp * math.sin(t * 2.4 + item.Phase))
                    alpha = fade * clamp01(g * 2)
                    place(item.Block, x, y, size, math.deg(angle) + 30 + item.Tilt, alpha)
                end
            end

            for j, item in ipairs(inner) do
                local g = smooth((t - 1.9 - (j - 1) * 0.04) / 0.6)
                local angle = item.Angle - spin * 1.4
                local size = item.Size * unit * sizeScale * g * (1 + 0.25 * pulseRamp * math.sin(t * 2.9 + item.Phase))
                place(item.Block, math.cos(angle) * radiusInner, math.sin(angle) * radiusInner, size, math.deg(angle) + 30, fade * clamp01(g * 2))
            end

            local sparkRamp = smooth((t - 0.9) / 0.6)
            for _, item in ipairs(sparks) do
                local flash = math.max(0, math.sin(t * item.Rate + item.Seed)) ^ 6
                local angle = item.Angle + spin * 0.7
                local radius = radiusOuter * item.Radius
                place(item.Block, math.cos(angle) * radius, math.sin(angle) * radius, item.Size * unit * (0.6 + flash), math.deg(angle), fade * flash * sparkRamp)
            end

            local reveal = smooth((t - 1.5) / 1.3)
            local settle = smooth((t - 1.8) / 1.5)
            local offset = (1 - settle) * 9 * unit
            local lift = (1 - settle) * 4 * unit
            TextClip.Size = UDim2.new(0, textWidth * reveal, 0, titleHeight)
            GhostCyan.Position = UDim2.new(0, -offset, 0, 0)
            GhostBlue.Position = UDim2.new(0, offset, 0, 0)
            GhostUp.Position = UDim2.new(0, 0, 0, -lift)
            GhostDown.Position = UDim2.new(0, 0, 0, lift)
            GhostCyan.TextTransparency = 1 - fade * 0.65 * (1 - settle)
            GhostBlue.TextTransparency = 1 - fade * 0.65 * (1 - settle)
            GhostUp.TextTransparency = 1 - fade * 0.3 * (1 - settle)
            GhostDown.TextTransparency = 1 - fade * 0.3 * (1 - settle)
            IntroTitle.TextTransparency = 1 - fade * (0.15 + 0.85 * settle)
            EdgeGlow.BackgroundTransparency = 1 - fade * 0.7 * (1 - settle) * (reveal > 0 and 1 or 0)
        end)

        task.delay(5, function()
            introConnection:Disconnect()
            IntroSound:Stop()
            IntroGui:Destroy()
            IntroDone = true
            if MainWindow then
                MainWindow.Visible = true
            end
        end)
    end

    for _, guiName in ipairs({"NemoZ_MainOnlyMenu", "NemoZ_DeltaCustomMiniMenu"}) do
        local old = TargetParent:FindFirstChild(guiName)
        if old then old:Destroy() end
    end

    local ScreenGui = new("ScreenGui", TargetParent, {
        Name = "NemoZ_MainOnlyMenu",
        IgnoreGuiInset = true
    })

    MainWindow = new("Frame", ScreenGui, {
        Name = "MainWindow",
        Size = UDim2.new(0, 500, 0, 300),
        Position = UDim2.new(0.5, -250, 0.5, -150),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Visible = false
    })

    addAura(MainWindow, MAIN_EXTRAS, MAIN_TRANSPARENCY, {
        group = MainWindow,
        amplitude = 5,
        rotate = true,
        fast = true
    })

    local Body = new("Frame", MainWindow, {
        Name = "Body",
        Size = UDim2.new(1, 0, 1, 0),
        BorderSizePixel = 0,
        Active = true,
        ClipsDescendants = true
    })
    bindBg(Body, "BackgroundColor3", 0)
    round(Body, 15)

    local MainStroke = new("UIStroke", Body, {
        Thickness = 1.5,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    })
    bindPrimary(MainStroke, "Color", 0)

    local mainDragging, mainDragStart, mainStartPos

    do
        local Pattern = new("Frame", Body, {
            Name = "DragonPattern",
            Position = UDim2.new(0, 6, 0, 6),
            Size = UDim2.new(1, -12, 1, -12),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ClipsDescendants = true,
            Active = false
        })
        round(Pattern, 12)

        local scales = {}
        local strokes = {}
        local step = 64
        for row = 0, 10 do
            for col = 0, 8 do
                local scale = new("Frame", Pattern, {
                    Size = UDim2.new(0, step, 0, step),
                    Position = UDim2.new(
                        0, col * step + (row % 2) * (step / 2) - step / 2,
                        0, row * (step / 2) - step / 2
                    ),
                    BackgroundTransparency = 0.965,
                    BorderSizePixel = 0,
                    Active = false
                })
                round(scale, step / 2)
                local stroke = new("UIStroke", scale, {
                    Thickness = 1,
                    Transparency = 0.85,
                    ApplyStrokeMode = Enum.ApplyStrokeMode.Border
                })
                table.insert(scales, scale)
                table.insert(strokes, stroke)
            end
        end

        onTheme(function()
            local fill = mix(Theme.Primary, 0.2)
            local line = mix(Theme.Primary, 0.3)
            for index, scale in ipairs(scales) do
                scale.BackgroundColor3 = fill
                strokes[index].Color = line
            end
        end)
    end

    local Header = new("Frame", Body, {
        Size = UDim2.new(1, 0, 0, 80),
        BackgroundTransparency = 0.15,
        BorderSizePixel = 0
    })
    bindBg(Header, "BackgroundColor3", -0.35)
    round(Header, 15)

    Header.InputBegan:Connect(function(input)
        if isPointer(input) then
            mainDragging = true
            mainDragStart = input.Position
            mainStartPos = MainWindow.Position
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if mainDragging and isMove(input) then
            local delta = input.Position - mainDragStart
            MainWindow.Position = UDim2.new(
                mainStartPos.X.Scale, mainStartPos.X.Offset + delta.X,
                mainStartPos.Y.Scale, mainStartPos.Y.Offset + delta.Y
            )
        end
    end)
    Header.InputEnded:Connect(function(input)
        if isPointer(input) then
            mainDragging = false
        end
    end)

    local Title = new("TextLabel", Header, {
        Text = Name,
        Size = UDim2.new(0.4, 0, 0.5, 0),
        Position = UDim2.new(0.04, 0, 0, 0),
        TextColor3 = WHITE,
        Font = Enum.Font.GothamBold,
        BackgroundTransparency = 1,
        TextXAlignment = Enum.TextXAlignment.Left
    })

    local function styleHeaderButton(button)
        bindBg(button, "BackgroundColor3", -0.1)
        attachPressFx(button, nil, 1.04, 0.94)
        button.MouseEnter:Connect(function()
            tween(button, 0.15, {BackgroundColor3 = Theme.Primary})
        end)
        button.MouseLeave:Connect(function()
            tween(button, 0.15, {BackgroundColor3 = mix(Theme.Background, -0.1)})
        end)
    end

    local HomeButton = new("TextButton", Header, {
        Size = UDim2.new(0, 60, 0, 30),
        Position = UDim2.new(0.57, 0, 0.1, 0),
        Text = "Home",
        TextColor3 = WHITE,
        Font = Enum.Font.GothamMedium,
        TextSize = 12,
        BorderSizePixel = 0,
        AutoButtonColor = false
    })
    round(HomeButton, 8)
    styleHeaderButton(HomeButton)

    local StatsButton = new("TextButton", Header, {
        Size = UDim2.new(0, 60, 0, 30),
        Position = UDim2.new(0.7, 0, 0.1, 0),
        Text = "Stats",
        TextColor3 = WHITE,
        Font = Enum.Font.GothamMedium,
        TextSize = 12,
        BorderSizePixel = 0,
        AutoButtonColor = false
    })
    round(StatsButton, 8)
    styleHeaderButton(StatsButton)

    local Close = new("TextButton", Header, {
        Size = UDim2.new(0, 30, 0, 30),
        Position = UDim2.new(0.92, 0, 0.1, 0),
        Text = "×",
        TextColor3 = WHITE,
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        BorderSizePixel = 0,
        AutoButtonColor = false
    })
    roundFull(Close)
    styleHeaderButton(Close)

    local StatsFrame = new("Frame", Header, {
        Size = UDim2.new(1, 0, 0.5, 0),
        Position = UDim2.new(0, 0, 0.5, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0
    })

    local function createStatLabel(posX)
        return new("TextLabel", StatsFrame, {
            Size = UDim2.new(0.33, 0, 1, 0),
            Position = UDim2.new(posX, 0, 0, 0),
            BackgroundTransparency = 1,
            Font = Enum.Font.GothamBold,
            TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Center
        })
    end

    local PingLabel = createStatLabel(0)
    local FpsLabel = createStatLabel(0.33)
    local LossLabel = createStatLabel(0.66)

    local Sidebar = new("ScrollingFrame", Body, {
        Size = UDim2.new(0, 130, 1, -80),
        Position = UDim2.new(0, 0, 0, 80),
        BackgroundTransparency = 0.25,
        BorderSizePixel = 0,
        ScrollBarThickness = 2,
        Active = true,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(0, 0, 0, 0)
    })
    bindBg(Sidebar, "BackgroundColor3", -0.3)
    round(Sidebar, 10)

    local SidebarLayout = new("UIListLayout", Sidebar, {
        Padding = UDim.new(0, 5),
        HorizontalAlignment = Enum.HorizontalAlignment.Center
    })
    new("UIPadding", Sidebar, {PaddingTop = UDim.new(0, 10)})

    SidebarLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        Sidebar.CanvasSize = UDim2.new(0, 0, 0, SidebarLayout.AbsoluteContentSize.Y + 20)
    end)

    local PageContainer = new("Frame", Body, {
        Size = UDim2.new(1, -130, 1, -80),
        Position = UDim2.new(0, 130, 0, 80),
        BackgroundTransparency = 1,
        BorderSizePixel = 0
    })

    HomePage = new("ScrollingFrame", PageContainer, {
        Name = "HomePage",
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 5,
        Visible = false,
        Active = true,
        ScrollingDirection = Enum.ScrollingDirection.Y
    })
    bindPrimary(HomePage, "ScrollBarImageColor3", 0.4)
    new("UIPadding", HomePage, {PaddingTop = UDim.new(0, 20)})
    local HomeLayout = new("UIListLayout", HomePage, {
        Padding = UDim.new(0, 18),
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
        SortOrder = Enum.SortOrder.LayoutOrder
    })
    HomeLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        HomePage.CanvasSize = UDim2.new(0, 0, 0, HomeLayout.AbsoluteContentSize.Y + 40)
    end)

    do
        local function createHomePicker(pickerTitle, key)
            local holder = new("Frame", HomePage, {
                Size = UDim2.new(0.9, 0, 0, 180),
                BackgroundTransparency = 1,
                BorderSizePixel = 0
            })
            addAura(holder, COMPONENT_EXTRAS, COMPONENT_TRANSPARENCY, {group = HomePage, amplitude = 2})

            local card = new("Frame", holder, {
                Size = UDim2.new(1, 0, 1, 0),
                BorderSizePixel = 0
            })
            bindBg(card, "BackgroundColor3", -0.2)
            round(card, 12)
            addStroke(card, 1.5)

            new("TextLabel", card, {
                Size = UDim2.new(0.4, 0, 0, 26),
                Position = UDim2.new(0, 15, 0, 6),
                BackgroundTransparency = 1,
                Text = pickerTitle,
                TextColor3 = WHITE,
                Font = Enum.Font.GothamBold,
                TextSize = 13,
                TextXAlignment = Enum.TextXAlignment.Left
            })

            local hexBox = new("TextBox", card, {
                Size = UDim2.new(0, 84, 0, 24),
                Position = UDim2.new(1, -143, 0, 8),
                Text = "",
                TextColor3 = WHITE,
                Font = Enum.Font.GothamMedium,
                TextSize = 12,
                BorderSizePixel = 0,
                ClearTextOnFocus = false
            })
            bindBg(hexBox, "BackgroundColor3", -0.4)
            round(hexBox, 8)

            local swatch = new("Frame", card, {
                Size = UDim2.new(0, 34, 0, 20),
                Position = UDim2.new(1, -49, 0, 10),
                BorderSizePixel = 0
            })
            round(swatch, 8)

            local setPicker

            local function setLabels(color)
                swatch.BackgroundColor3 = color
                hexBox.Text = toHex(color)
            end

            local function apply(color)
                Theme[key] = color
                setLabels(color)
                requestTheme()
                scheduleSave()
            end

            local _, place = createColorPickerCore(
                card,
                UDim2.new(0, 12, 0, 38),
                UDim2.new(1, -24, 1, -50),
                Theme[key],
                apply,
                HomePage
            )
            setPicker = place
            setLabels(Theme[key])

            hexBox.FocusLost:Connect(function()
                local parsed = parseColor(hexBox.Text)
                if parsed then
                    setPicker(parsed)
                    apply(parsed)
                else
                    hexBox.Text = toHex(Theme[key])
                end
            end)

            table.insert(HomePickers, function()
                setPicker(Theme[key])
                setLabels(Theme[key])
            end)
        end

        makeSection(HomePage, "Theme Colors")
        createHomePicker("Primary Color", "Primary")
        createHomePicker("Background Color", "Background")
    end

    local auraFrame = 0
    RunService.Heartbeat:Connect(function(dt)
        if not MainWindow.Visible then return end
        auraFrame = auraFrame + 1
        local now = os.clock()
        local blend = math.min(1, dt * 10)
        for _, entry in ipairs(AuraRegistry) do
            local group = entry.Group
            local active = group.Visible and (group == MainWindow or PageContainer.Visible)
            if active and (entry.Fast or (auraFrame + entry.Phase) % 2 == 0) then
                entry.Boost = entry.Boost + (entry.BoostTarget - entry.Boost) * math.min(1, blend * (entry.Fast and 1 or 2))
                local t = now * entry.Speed
                local nx = math.noise(t, entry.Seed, 0)
                local ny = math.noise(t, entry.Seed, 11.7)
                local nf = math.noise(t * 2.3, entry.Seed, 23.4)
                entry.Image.Position = UDim2.new(0.5, nx * entry.Amplitude * 2, 0.5, ny * entry.Amplitude * 2)
                entry.Scale.Scale = 1 + nf * 0.1 + entry.Boost * 0.04
                entry.Image.ImageTransparency = math.clamp(entry.Base + nf * 0.14 - entry.Boost * 0.12, 0.05, 0.98)
                if entry.Rotate then
                    entry.Gradient.Rotation = (now * 20 + entry.Index * 35) % 360
                end
            end
        end
    end)

    local function refreshHome()
        for _, refresh in ipairs(HomePickers) do
            refresh()
        end
    end

    local MiniScreenGui = Instance.new("ScreenGui", TargetParent)
    MiniScreenGui.Name = "NemoZ_DeltaCustomMiniMenu"
    MiniScreenGui.IgnoreGuiInset = true

    local MiniMainFrame = Instance.new("Frame", MiniScreenGui)
    MiniMainFrame.Name = "MainFrame"
    MiniMainFrame.Size = UDim2.new(0, 135, 0, 40)
    MiniMainFrame.Position = UDim2.new(0.5, -67, 0, 0)
    MiniMainFrame.BackgroundColor3 = Color3.fromRGB(18, 19, 23)
    MiniMainFrame.BorderSizePixel = 0
    MiniMainFrame.Active = true
    MiniMainFrame.ZIndex = 2
    MiniMainFrame.Visible = false

    local MiniUICorner = Instance.new("UICorner", MiniMainFrame)
    MiniUICorner.CornerRadius = UDim.new(0, 12)

    local MiniUIStroke = Instance.new("UIStroke", MiniMainFrame)
    MiniUIStroke.Thickness = 1
    MiniUIStroke.Color = Color3.fromRGB(45, 47, 56)
    MiniUIStroke.Transparency = 1

    local MiniTopOverlay = Instance.new("Frame", MiniMainFrame)
    MiniTopOverlay.Name = "TopOverlay"
    MiniTopOverlay.Size = UDim2.new(1, 0, 0, 12)
    MiniTopOverlay.Position = UDim2.new(0, 0, 0, 0)
    MiniTopOverlay.BackgroundColor3 = Color3.fromRGB(18, 19, 23)
    MiniTopOverlay.BorderSizePixel = 0
    MiniTopOverlay.Visible = true
    MiniTopOverlay.ZIndex = 1

    local MiniDragButton = Instance.new("ImageButton", MiniMainFrame)
    MiniDragButton.Name = "DragButton"
    MiniDragButton.Size = UDim2.new(0, 42, 0, 40)
    MiniDragButton.Position = UDim2.new(0, 0, 0, 0)
    MiniDragButton.BackgroundTransparency = 1
    MiniDragButton.Image = "rbxassetid://94225529221725"
    MiniDragButton.ZIndex = 3

    local MiniDivider = Instance.new("Frame", MiniMainFrame)
    MiniDivider.Name = "Divider"
    MiniDivider.Size = UDim2.new(0, 1, 0, 20)
    MiniDivider.Position = UDim2.new(0, 42, 0, 10)
    MiniDivider.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    MiniDivider.BackgroundTransparency = 0.8
    MiniDivider.BorderSizePixel = 0
    MiniDivider.ZIndex = 3

    local MiniOpenButton = Instance.new("TextButton", MiniMainFrame)
    MiniOpenButton.Name = "OpenButton"
    MiniOpenButton.Size = UDim2.new(0, 85, 0, 40)
    MiniOpenButton.Position = UDim2.new(0, 46, 0, 0)
    MiniOpenButton.BackgroundTransparency = 1
    MiniOpenButton.Text = "open"
    MiniOpenButton.TextColor3 = Color3.fromRGB(230, 235, 245)
    MiniOpenButton.TextSize = 15
    MiniOpenButton.Font = Enum.Font.GothamBold
    MiniOpenButton.ZIndex = 3

    local dragging, dragInput, dragStart, startPos

    local function updateMini(input)
        local delta = input.Position - dragStart
        local endY = startPos.Y.Offset + delta.Y
        if endY < 0 then endY = 0 end
        MiniUIStroke.Transparency = 1

        if endY <= 3 then
            MiniMainFrame.BackgroundColor3 = Color3.fromRGB(18, 19, 23)
            MiniTopOverlay.BackgroundColor3 = Color3.fromRGB(18, 19, 23)
            MiniUICorner.CornerRadius = UDim.new(0, 12)
            MiniTopOverlay.Visible = true
            MiniMainFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, 0)
        else
            MiniMainFrame.BackgroundColor3 = Color3.fromRGB(24, 26, 32)
            MiniUICorner.CornerRadius = UDim.new(0, 8)
            MiniTopOverlay.Visible = false
            TweenService:Create(MiniMainFrame, TweenInfo.new(0.08), {Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, endY)}):Play()
        end
    end

    MiniDragButton.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = MiniMainFrame.Position
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if input == dragInput or (dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch)) then
            dragInput = input
            if dragging then updateMini(input) end
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)

    Close.MouseButton1Click:Connect(function()
        MainWindow.Visible = false
        MiniMainFrame.Visible = true
    end)

    MiniOpenButton.MouseButton1Click:Connect(function()
        MainWindow.Visible = true
        MiniMainFrame.Visible = false
    end)

    local isMini = false
    StatsButton.MouseButton1Click:Connect(function()
        isMini = not isMini
        Sidebar.Visible = not isMini
        PageContainer.Visible = not isMini
        tween(MainWindow, 0.25, {
            Size = isMini and UDim2.new(0, 500, 0, 80) or UDim2.new(0, 500, 0, 300)
        })
    end)

    HomeButton.MouseButton1Click:Connect(function()
        for _, setter in ipairs(Window.TabSetters) do
            setter(false)
        end
        for _, tabPage in ipairs(Window.TabPages) do
            tabPage.Visible = false
        end
        HomePage.Visible = true
    end)

    function Window:Toggle()
        if not IntroDone then return end
        local show = not MainWindow.Visible
        MainWindow.Visible = show
        MiniMainFrame.Visible = not show
    end

    function Window:SaveSettings()
        saveConfig()
    end

    function Window:LoadSettings()
        if loadConfig() then
            fireTheme()
            refreshHome()
        end
    end

    function Window:SetTheme(primary, background)
        if primary then Theme.Primary = primary end
        if background then Theme.Background = background end
        fireTheme()
        refreshHome()
        scheduleSave()
    end

    function Window:ResetTheme()
        Theme.Primary = DEFAULT_PRIMARY
        Theme.Background = DEFAULT_BACKGROUND
        fireTheme()
        refreshHome()
        scheduleSave()
    end

    UserInputService.InputBegan:Connect(function(input, processed)
        if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
        if listeningBind then
            local bind = listeningBind
            listeningBind = nil
            if input.KeyCode ~= Enum.KeyCode.Escape then
                bind.Key = input.KeyCode
            end
            bind.Refresh()
            return
        end
        if processed then return end
        for _, bind in ipairs(Keybinds) do
            if bind.Key ~= Enum.KeyCode.Unknown and bind.Key == input.KeyCode then
                bind.Callback()
            end
        end
    end)

    do
        local lastTick = tick()
        local frames = 0
        RunService.RenderStepped:Connect(function()
            frames = frames + 1
            if tick() - lastTick >= 0.5 then
                local fps = math.floor(frames / (tick() - lastTick))
                local success, pingVal = pcall(function() return Player:GetNetworkPing() end)
                local ping = success and math.floor(pingVal * 1000) or 0
                local normal = mix(Theme.Primary, 0.5)

                FpsLabel.Text = "FPS: " .. fps
                FpsLabel.TextColor3 = (fps < 30) and Color3.fromRGB(255, 50, 50) or normal

                PingLabel.Text = "PING: " .. ping
                PingLabel.TextColor3 = (ping > 100) and Color3.fromRGB(255, 50, 50) or normal

                LossLabel.Text = "LOSS: 0%"
                LossLabel.TextColor3 = normal

                lastTick = tick()
                frames = 0
            end
        end)
    end

    function Window:CreateTab(name, imageId)
        local TabData = {}
        local isActive = false

        local tabBtn = new("TextButton", Sidebar, {
            Size = UDim2.new(0.9, 0, 0, 35),
            Text = name,
            Font = Enum.Font.GothamMedium,
            TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Center,
            BorderSizePixel = 0,
            AutoButtonColor = false
        })
        round(tabBtn, 8)
        attachPressFx(tabBtn, nil, 1.03, 0.95)

        local icon = new("ImageLabel", tabBtn, {
            Size = UDim2.new(0, 16, 0, 16),
            Position = UDim2.new(0, 8, 0.5, -8),
            BackgroundTransparency = 1,
            Image = imageId and ("rbxassetid://" .. tostring(imageId)) or ""
        })

        local function styleTab()
            local textColor = isActive and WHITE or Color3.fromRGB(150, 150, 150)
            tween(tabBtn, 0.2, {
                BackgroundColor3 = isActive and Theme.Primary or mix(Theme.Background, -0.15),
                TextColor3 = textColor
            })
            tween(icon, 0.2, {ImageColor3 = textColor})
        end
        onTheme(styleTab)

        local page = new("ScrollingFrame", PageContainer, {
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ScrollBarThickness = 5,
            Visible = false,
            Active = true,
            ScrollingDirection = Enum.ScrollingDirection.Y
        })
        bindPrimary(page, "ScrollBarImageColor3", 0.4)

        new("UIPadding", page, {PaddingTop = UDim.new(0, 20)})

        local pageLayout = new("UIListLayout", page, {
            Padding = UDim.new(0, 22),
            HorizontalAlignment = Enum.HorizontalAlignment.Center,
            SortOrder = Enum.SortOrder.LayoutOrder
        })

        pageLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
            page.CanvasSize = UDim2.new(0, 0, 0, pageLayout.AbsoluteContentSize.Y + 40)
        end)

        table.insert(Window.TabSetters, function(active)
            isActive = active
            styleTab()
        end)

        tabBtn.MouseButton1Click:Connect(function()
            for _, setter in ipairs(Window.TabSetters) do
                setter(false)
            end
            for _, tabPage in ipairs(Window.TabPages) do
                tabPage.Visible = false
            end
            HomePage.Visible = false
            isActive = true
            styleTab()
            page.Visible = true
        end)

        table.insert(Window.TabButtons, tabBtn)
        table.insert(Window.TabPages, page)

        if #Window.TabButtons == 1 then
            isActive = true
            styleTab()
            page.Visible = true
        end

        local function createHolder(height)
            local holder = new("Frame", page, {
                Size = UDim2.new(0.9, 0, 0, height),
                BackgroundTransparency = 1,
                BorderSizePixel = 0
            })
            local aura = addAura(holder, COMPONENT_EXTRAS, COMPONENT_TRANSPARENCY, {group = page, amplitude = 2})
            return holder, aura
        end

        local function createSurface(holder, className, props)
            local base = {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0.5, 0, 0.5, 0),
                Size = UDim2.new(1, 0, 1, 0),
                BorderSizePixel = 0
            }
            if props then
                for key, value in pairs(props) do
                    base[key] = value
                end
            end
            local surface = new(className, holder, base)
            bindBg(surface, "BackgroundColor3", -0.2)
            round(surface, 8)
            addStroke(surface, 1.5)
            return surface
        end

        local function createTitle(parent, text, widthScale)
            return new("TextLabel", parent, {
                Size = UDim2.new(widthScale or 0.4, 0, 1, 0),
                Position = UDim2.new(0, 15, 0, 0),
                Text = text,
                TextColor3 = WHITE,
                Font = Enum.Font.GothamMedium,
                TextXAlignment = Enum.TextXAlignment.Left,
                BackgroundTransparency = 1
            })
        end

        function TabData:CreateSection(sectionName)
            return makeSection(page, sectionName)
        end

        function TabData:CreateButton(btnName, callback)
            local holder, aura = createHolder(45)
            local btn = createSurface(holder, "TextButton", {
                Text = "  " .. btnName,
                TextColor3 = WHITE,
                Font = Enum.Font.GothamMedium,
                TextXAlignment = Enum.TextXAlignment.Left,
                AutoButtonColor = false
            })

            new("ImageLabel", btn, {
                Size = UDim2.new(0, 30, 0, 30),
                Position = UDim2.new(1, -40, 0.5, -15),
                BackgroundTransparency = 1,
                Image = "rbxassetid://12333784627"
            })

            attachPressFx(btn, aura)

            btn.MouseEnter:Connect(function()
                tween(btn, 0.15, {BackgroundColor3 = mix(Theme.Background, -0.1)})
            end)
            btn.MouseLeave:Connect(function()
                tween(btn, 0.15, {BackgroundColor3 = mix(Theme.Background, -0.2)})
            end)

            btn.MouseButton1Click:Connect(function()
                if callback then
                    pcall(callback)
                end
            end)
            return btn
        end

        function TabData:CreateToggle(toggleName, callback)
            local state = false
            local holder, aura = createHolder(45)
            local btn = createSurface(holder, "TextButton", {
                Text = "  " .. toggleName,
                TextColor3 = WHITE,
                Font = Enum.Font.GothamMedium,
                TextXAlignment = Enum.TextXAlignment.Left,
                AutoButtonColor = false
            })

            local sliderBg = new("Frame", btn, {
                Size = UDim2.new(0, 50, 0, 25),
                Position = UDim2.new(1, -60, 0.5, -12),
                BorderSizePixel = 0
            })
            roundFull(sliderBg)

            local sliderKnob = new("Frame", sliderBg, {
                Size = UDim2.new(0.5, 0, 1, 0),
                Position = UDim2.new(0, 0, 0, 0),
                BackgroundColor3 = WHITE,
                BorderSizePixel = 0
            })
            roundFull(sliderKnob)

            onTheme(function()
                sliderBg.BackgroundColor3 = state and Theme.Primary or mix(Theme.Background, -0.4)
            end)

            attachPressFx(btn, aura, 1.015, 0.97)

            btn.MouseButton1Click:Connect(function()
                state = not state
                tween(sliderBg, 0.2, {
                    BackgroundColor3 = state and Theme.Primary or mix(Theme.Background, -0.4)
                })
                tween(sliderKnob, 0.2, {
                    Position = state and UDim2.new(0.5, 0, 0, 0) or UDim2.new(0, 0, 0, 0)
                }, Enum.EasingStyle.Sine)
                if callback then
                    pcall(function() callback(state) end)
                end
            end)
            return btn
        end

        local function buildDropdown(dropName, options, callback, single)
            local selectedItems = {}
            local selectedItem = nil
            local itemElements = {}
            local listHeight = math.min(#options * 35, 140)

            local holder = createHolder(45, 8)
            local container = createSurface(holder, "Frame", {ClipsDescendants = true})

            local topBar = new("TextButton", container, {
                Size = UDim2.new(1, 0, 0, 45),
                BackgroundTransparency = 1,
                Text = ""
            })

            createTitle(topBar, dropName, 0.4)

            local valueBox = new("Frame", topBar, {
                Size = UDim2.new(0, 100, 0, 25),
                Position = UDim2.new(1, -135, 0.5, -12),
                BorderSizePixel = 0
            })
            bindBg(valueBox, "BackgroundColor3", -0.4)
            round(valueBox, 8)

            local selectedText = new("TextLabel", valueBox, {
                Size = UDim2.new(1, -15, 1, 0),
                Position = UDim2.new(0, 0, 0, 0),
                Text = "Select...",
                TextColor3 = Color3.fromRGB(150, 150, 150),
                Font = Enum.Font.Gotham,
                TextSize = 12,
                BackgroundTransparency = 1,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextXAlignment = Enum.TextXAlignment.Right
            })

            local dropIcon = new("ImageLabel", topBar, {
                Size = UDim2.new(0, 18, 0, 18),
                Position = UDim2.new(1, -25, 0.5, -9),
                Image = "rbxassetid://5279719038",
                BackgroundTransparency = 1
            })

            local listFrame = new("ScrollingFrame", container, {
                Size = UDim2.new(1, -12, 0, listHeight),
                Position = UDim2.new(0, 6, 0, 45),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                ScrollBarThickness = 4,
                Active = true,
                ScrollingDirection = Enum.ScrollingDirection.Y,
                CanvasSize = UDim2.new(0, 0, 0, #options * 35)
            })

            local isExpanded = false
            local function setExpanded(value)
                isExpanded = value
                local targetHeight = value and (45 + listHeight + 6) or 45
                tween(holder, 0.25, {Size = UDim2.new(0.9, 0, 0, targetHeight)})
                tween(dropIcon, 0.25, {Rotation = value and 180 or 0})
            end

            topBar.MouseButton1Click:Connect(function()
                setExpanded(not isExpanded)
            end)

            for i, opt in ipairs(options) do
                local itemBtn = new("TextButton", listFrame, {
                    Size = UDim2.new(1, 0, 0, 32),
                    Position = UDim2.new(0, 0, 0, (i - 1) * 35 + 1),
                    Text = "",
                    BorderSizePixel = 0,
                    AutoButtonColor = false
                })
                bindBg(itemBtn, "BackgroundColor3", -0.28)
                round(itemBtn, 8)

                local checkBg = new("Frame", itemBtn, {
                    Size = UDim2.new(0, 16, 0, 16),
                    Position = UDim2.new(0, 15, 0.5, -8),
                    BorderSizePixel = 0
                })
                bindBg(checkBg, "BackgroundColor3", -0.45)
                if single then
                    roundFull(checkBg)
                else
                    round(checkBg, 6)
                end

                local fillInset = single and 6 or 4
                local checkFill = new("Frame", checkBg, {
                    Size = UDim2.new(1, -fillInset, 1, -fillInset),
                    Position = UDim2.new(0, fillInset / 2, 0, fillInset / 2),
                    BorderSizePixel = 0,
                    Visible = false
                })
                bindPrimary(checkFill, "BackgroundColor3", 0.2)
                if single then
                    roundFull(checkFill)
                else
                    round(checkFill, 4)
                end

                local itemText = new("TextLabel", itemBtn, {
                    Size = UDim2.new(1, -50, 1, 0),
                    Position = UDim2.new(0, 40, 0, 0),
                    Text = opt,
                    TextColor3 = Color3.fromRGB(200, 200, 200),
                    Font = Enum.Font.Gotham,
                    TextSize = 13,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    BackgroundTransparency = 1
                })

                table.insert(itemElements, {
                    Option = opt,
                    Fill = checkFill,
                    TextLabel = itemText
                })

                itemBtn.MouseButton1Click:Connect(function()
                    if single then
                        selectedItem = opt
                        selectedText.Text = opt
                        selectedText.TextColor3 = WHITE

                        for _, el in ipairs(itemElements) do
                            if el.Option == selectedItem then
                                el.Fill.Visible = true
                                el.TextLabel.TextColor3 = WHITE
                            else
                                el.Fill.Visible = false
                                el.TextLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
                            end
                        end

                        setExpanded(false)
                        if callback then
                            pcall(function() callback(selectedItem) end)
                        end
                    else
                        local idx = table.find(selectedItems, opt)
                        if idx then
                            table.remove(selectedItems, idx)
                            checkFill.Visible = false
                            itemText.TextColor3 = Color3.fromRGB(200, 200, 200)
                        else
                            table.insert(selectedItems, opt)
                            checkFill.Visible = true
                            itemText.TextColor3 = WHITE
                        end
                        if #selectedItems > 0 then
                            selectedText.Text = table.concat(selectedItems, ", ")
                            selectedText.TextColor3 = WHITE
                        else
                            selectedText.Text = "Select..."
                            selectedText.TextColor3 = Color3.fromRGB(150, 150, 150)
                        end
                        if callback then
                            pcall(function() callback(selectedItems) end)
                        end
                    end
                end)
            end
            return container
        end

        function TabData:CreateDropdown(dropName, options, callback)
            return buildDropdown(dropName, options, callback, false)
        end

        function TabData:CreateDropdownTarget(dropName, options, callback)
            return buildDropdown(dropName, options, callback, true)
        end

        function TabData:CreateSlider(sliderName, min, max, callback)
            local holder = createHolder(60, 8)
            local container = createSurface(holder, "Frame")

            createTitle(container, sliderName, 0.3)

            local valueBox = new("TextBox", container, {
                Size = UDim2.new(0, 40, 0, 30),
                Position = UDim2.new(0, 100, 0.5, -15),
                Text = tostring(max),
                TextColor3 = WHITE,
                Font = Enum.Font.GothamBold,
                BorderSizePixel = 0
            })
            bindBg(valueBox, "BackgroundColor3", -0.4)
            round(valueBox, 8)

            local sliderBg = new("Frame", container, {
                Size = UDim2.new(0.4, 0, 0, 6),
                Position = UDim2.new(0, 150, 0.5, -3),
                BorderSizePixel = 0
            })
            bindBg(sliderBg, "BackgroundColor3", -0.45)
            roundFull(sliderBg)

            local progress = new("Frame", sliderBg, {
                Size = UDim2.new(1, 0, 1, 0),
                BorderSizePixel = 0
            })
            bindPrimary(progress, "BackgroundColor3", 0.2)
            roundFull(progress)

            local knob = new("ImageLabel", sliderBg, {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Size = UDim2.new(0, 22, 0, 22),
                Position = UDim2.new(1, 0, 0.5, 0),
                BackgroundTransparency = 1,
                Image = "rbxassetid://5639840603",
                ZIndex = 5
            })

            local hitbox = new("TextButton", sliderBg, {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Size = UDim2.new(1, 30, 0, 40),
                Position = UDim2.new(0.5, 0, 0.5, 0),
                BackgroundTransparency = 1,
                Text = "",
                ZIndex = 10
            })

            local sDragging = false
            local function updateSlider(inputX)
                local sliderX = sliderBg.AbsolutePosition.X
                local sliderWidth = sliderBg.AbsoluteSize.X
                local percent = math.clamp((inputX - sliderX) / sliderWidth, 0, 1)
                local val = math.floor(min + ((max - min) * percent))
                knob.Position = UDim2.new(percent, 0, 0.5, 0)
                progress.Size = UDim2.new(percent, 0, 1, 0)
                valueBox.Text = tostring(val)
                if callback then
                    pcall(function() callback(val) end)
                end
            end

            hitbox.InputBegan:Connect(function(input)
                if isPointer(input) then
                    sDragging = true
                    page.ScrollingEnabled = false
                    updateSlider(input.Position.X)
                end
            end)
            UserInputService.InputChanged:Connect(function(input)
                if sDragging and isMove(input) then
                    updateSlider(input.Position.X)
                end
            end)
            UserInputService.InputEnded:Connect(function(input)
                if sDragging and isPointer(input) then
                    sDragging = false
                    page.ScrollingEnabled = true
                end
            end)

            valueBox.FocusLost:Connect(function()
                local num = tonumber(valueBox.Text)
                if num then
                    local clamped = math.clamp(num, min, max)
                    local percent = (clamped - min) / (max - min)
                    knob.Position = UDim2.new(percent, 0, 0.5, 0)
                    progress.Size = UDim2.new(percent, 0, 1, 0)
                    valueBox.Text = tostring(clamped)
                    if callback then
                        pcall(function() callback(clamped) end)
                    end
                else
                    valueBox.Text = tostring(min)
                end
            end)
            return container
        end

        function TabData:CreateLabel(labelText)
            local label = new("TextLabel", page, {
                Size = UDim2.new(0.9, 0, 0, 30),
                BackgroundTransparency = 1,
                Text = "  " .. labelText,
                TextColor3 = Color3.fromRGB(180, 185, 195),
                Font = Enum.Font.GothamMedium,
                TextSize = 13,
                TextXAlignment = Enum.TextXAlignment.Left
            })
            return label
        end

        function TabData:CreateTextBox(boxName, placeholder, callback)
            local holder = createHolder(45, 8)
            local container = createSurface(holder, "Frame")
            local stroke = container:FindFirstChildOfClass("UIStroke")

            createTitle(container, boxName, 0.4)

            local inputBox = new("TextBox", container, {
                Size = UDim2.new(0, 150, 0, 30),
                Position = UDim2.new(1, -165, 0.5, -15),
                Text = "",
                PlaceholderText = placeholder or "Type...",
                PlaceholderColor3 = Color3.fromRGB(120, 125, 135),
                TextColor3 = WHITE,
                Font = Enum.Font.Gotham,
                TextSize = 12,
                BorderSizePixel = 0,
                ClearTextOnFocus = false
            })
            bindBg(inputBox, "BackgroundColor3", -0.4)
            round(inputBox, 8)

            inputBox.Focused:Connect(function()
                tween(stroke, 0.2, {Color = mix(Theme.Primary, 0.3)})
            end)

            inputBox.FocusLost:Connect(function(enterPressed)
                tween(stroke, 0.2, {Color = mix(Theme.Background, 0.18)})
                if callback then
                    pcall(function() callback(inputBox.Text, enterPressed) end)
                end
            end)

            return container
        end

        function TabData:CreateParagraph(paragraphTitle, content)
            content = tostring(content or "")
            local textBounds = TextService:GetTextSize(content, 13, Enum.Font.Gotham, Vector2.new(300, 10000))
            local height = 36 + textBounds.Y + 14

            local holder = createHolder(height, 8)
            local container = createSurface(holder, "Frame")

            new("TextLabel", container, {
                Size = UDim2.new(1, -30, 0, 22),
                Position = UDim2.new(0, 15, 0, 8),
                BackgroundTransparency = 1,
                Text = paragraphTitle,
                TextColor3 = WHITE,
                Font = Enum.Font.GothamBold,
                TextSize = 14,
                TextXAlignment = Enum.TextXAlignment.Left
            })

            new("TextLabel", container, {
                Size = UDim2.new(1, -30, 0, textBounds.Y + 4),
                Position = UDim2.new(0, 15, 0, 34),
                BackgroundTransparency = 1,
                Text = content,
                TextColor3 = MUTED,
                Font = Enum.Font.Gotham,
                TextSize = 13,
                TextWrapped = true,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextYAlignment = Enum.TextYAlignment.Top
            })

            return container
        end

        function TabData:CreateColorPicker(pickerName, defaultColor, callback)
            local currentColor = defaultColor or DEFAULT_PRIMARY
            local holder = createHolder(45)
            local container = createSurface(holder, "Frame", {ClipsDescendants = true})

            local topBar = new("TextButton", container, {
                Size = UDim2.new(1, 0, 0, 45),
                BackgroundTransparency = 1,
                Text = ""
            })

            createTitle(topBar, pickerName, 0.4)

            local hexBox = new("TextBox", topBar, {
                Size = UDim2.new(0, 84, 0, 24),
                Position = UDim2.new(1, -149, 0.5, -12),
                Text = toHex(currentColor),
                TextColor3 = WHITE,
                Font = Enum.Font.GothamMedium,
                TextSize = 12,
                BorderSizePixel = 0,
                ClearTextOnFocus = false
            })
            bindBg(hexBox, "BackgroundColor3", -0.4)
            round(hexBox, 8)

            local swatch = new("Frame", topBar, {
                Size = UDim2.new(0, 40, 0, 22),
                Position = UDim2.new(1, -55, 0.5, -11),
                BackgroundColor3 = currentColor,
                BorderSizePixel = 0
            })
            round(swatch, 8)

            local setPicker

            local function apply(color)
                currentColor = color
                swatch.BackgroundColor3 = color
                hexBox.Text = toHex(color)
                if callback then
                    pcall(function() callback(color) end)
                end
            end

            local _, place = createColorPickerCore(
                container,
                UDim2.new(0, 15, 0, 55),
                UDim2.new(1, -30, 0, 140),
                currentColor,
                apply,
                page
            )
            setPicker = place

            hexBox.FocusLost:Connect(function()
                local parsed = parseColor(hexBox.Text)
                if parsed then
                    setPicker(parsed)
                    apply(parsed)
                else
                    hexBox.Text = toHex(currentColor)
                end
            end)

            local isExpanded = false
            topBar.MouseButton1Click:Connect(function()
                isExpanded = not isExpanded
                tween(holder, 0.25, {
                    Size = UDim2.new(0.9, 0, 0, isExpanded and 210 or 45)
                })
            end)

            return container
        end

        function TabData:CreateKeybind(bindName, defaultKey, callback, isMenuKey)
            if type(defaultKey) == "string" then
                local ok, key = pcall(function() return Enum.KeyCode[defaultKey] end)
                defaultKey = ok and key or Enum.KeyCode.Unknown
            end

            local bind = {Key = defaultKey or Enum.KeyCode.Unknown}
            bind.Callback = function()
                if isMenuKey then
                    Window:Toggle()
                end
                if callback then
                    pcall(callback, bind.Key)
                end
            end

            local holder, aura = createHolder(45)
            local container = createSurface(holder, "Frame")

            createTitle(container, bindName, 0.4)

            local keyButton = new("TextButton", container, {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Size = UDim2.new(0, 90, 0, 28),
                Position = UDim2.new(1, -60, 0.5, 0),
                Text = "",
                TextColor3 = WHITE,
                Font = Enum.Font.GothamBold,
                TextSize = 12,
                BorderSizePixel = 0,
                AutoButtonColor = false
            })
            bindBg(keyButton, "BackgroundColor3", -0.4)
            round(keyButton, 8)
            local keyStroke = addStroke(keyButton, 1.2)
            attachPressFx(keyButton, aura, 1.04, 0.94)

            bind.Refresh = function()
                if bind.Key == Enum.KeyCode.Unknown then
                    keyButton.Text = "None"
                else
                    keyButton.Text = bind.Key.Name
                end
                tween(keyStroke, 0.15, {Color = mix(Theme.Background, 0.18)})
            end

            keyButton.MouseButton1Click:Connect(function()
                if listeningBind and listeningBind ~= bind then
                    listeningBind.Refresh()
                end
                listeningBind = bind
                keyButton.Text = "..."
                tween(keyStroke, 0.15, {Color = Theme.Primary})
            end)

            table.insert(Keybinds, bind)
            bind.Refresh()
            return container
        end

        return TabData
    end

    return Window
end

return NemoZLibrary
