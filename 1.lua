local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local AvatarEditorService = game:GetService("AvatarEditorService")

local Player = Players.LocalPlayer
local TargetParent = (gethui and gethui()) or CoreGui or Player:WaitForChild("PlayerGui")

if TargetParent:FindFirstChild("CRSZ_Style_Catalog") then
    TargetParent.CRSZ_Style_Catalog:Destroy()
end

-- Bảng màu tối + viền tím sáng giống video
local BG_MAIN = Color3.fromRGB(16, 14, 24)
local BG_PANEL = Color3.fromRGB(24, 21, 35)
local BG_CARD = Color3.fromRGB(34, 30, 48)
local ACCENT = Color3.fromRGB(115, 45, 225)
local ACCENT_SOFT = Color3.fromRGB(145, 85, 245)
local DANGER = Color3.fromRGB(170, 38, 48)
local WHITE = Color3.new(1, 1, 1)
local MUTED = Color3.fromRGB(175, 170, 195)

local function new(cls, parent, props)
    local inst = Instance.new(cls)
    if props then
        for k, v in pairs(props) do
            inst[k] = v
        end
    end
    inst.Parent = parent
    return inst
end

local function corner(parent, r)
    return new("UICorner", parent, { CornerRadius = UDim.new(0, r) })
end

local function stroke(parent, color, thickness)
    return new("UIStroke", parent, {
        Color = color or Color3.fromRGB(65, 58, 90),
        Thickness = thickness or 1.2,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    })
end

-- Kho mẫu mặc định (hỗ trợ cả khi Catalog search trả kết quả thật)
local SAMPLE_ITEMS = {
    { Name = "Silly Fun", Category = "Accessories", AssetId = 14024320377 },
    { Name = "John", Category = "Accessories", AssetId = 1365767 },
    { Name = "Man Face", Category = "Face", AssetId = 86487700 },
    { Name = "Knit Sweater - Black", Category = "Clothing", AssetId = 12344067879 },
    { Name = "ROBLOX 'R' Baseball Cap", Category = "Accessories", AssetId = 1029025 },
    { Name = "Orange Beanie", Category = "Accessories", AssetId = 12138938 },
    { Name = "True Blue Hair", Category = "Hair", AssetId = 16630147 },
    { Name = "Demonic Horns", Category = "Accessories", AssetId = 4506945409 },
    { Name = "Black Vkei Hair", Category = "Hair", AssetId = 15294953957 }
}

local CurrentCategory = "All"
local CurrentSearch = ""
local CurrentRigType = Enum.HumanoidRigType.R15
local HeadlessOn = false
local KorbloxOn = false
local EquippedIds = {}
local SavedIds = {}
local History = {}

local function getHum()
    local char = Player.Character
    return char and char:FindFirstChildOfClass("Humanoid")
end

local function captureDesc()
    local hum = getHum()
    if hum then
        local ok, desc = pcall(function()
            return hum:GetAppliedDescription()
        end)
        if ok and desc then
            return desc:Clone()
        end
    end
    local okU, descU = pcall(function()
        return Players:GetHumanoidDescriptionFromUserId(Player.UserId)
    end)
    return okU and descU or Instance.new("HumanoidDescription")
end

local BaseDesc = captureDesc()
local ActiveDesc = BaseDesc:Clone()

local ScreenGui = new("ScreenGui", TargetParent, {
    Name = "CRSZ_Style_Catalog",
    IgnoreGuiInset = true,
    ResetOnSpawn = false,
    DisplayOrder = 10000
})

local Main = new("Frame", ScreenGui, {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.new(0.5, 0, 0.5, 0),
    Size = UDim2.fromOffset(560, 320),
    BackgroundColor3 = BG_MAIN,
    BorderSizePixel = 0,
    Active = true
})
corner(Main, 14)
stroke(Main, ACCENT_SOFT, 1.8)

local MiniBtn = new("TextButton", ScreenGui, {
    AnchorPoint = Vector2.new(0.5, 0),
    Position = UDim2.new(0.5, 0, 0, 8),
    Size = UDim2.fromOffset(124, 30),
    BackgroundColor3 = ACCENT,
    Text = "Catalog Avatar",
    TextColor3 = WHITE,
    Font = Enum.Font.GothamBold,
    TextSize = 12,
    Visible = false,
    AutoButtonColor = false
})
corner(MiniBtn, 10)
stroke(MiniBtn, ACCENT_SOFT, 1.2)

-- Top Bar: Tiêu đề + R15/R6 + Nút thu/đóng
local TopBar = new("Frame", Main, {
    Size = UDim2.new(1, 0, 0, 38),
    BackgroundColor3 = BG_PANEL,
    BorderSizePixel = 0
})
corner(TopBar, 14)

new("TextLabel", TopBar, {
    Position = UDim2.fromOffset(14, 0),
    Size = UDim2.new(0.55, 0, 1, 0),
    BackgroundTransparency = 1,
    Text = "CRSZ STUDIO | Catalog Avatar",
    TextColor3 = WHITE,
    Font = Enum.Font.GothamBold,
    TextSize = 13,
    TextXAlignment = Enum.TextXAlignment.Left
})

local RigToggleBtn = new("TextButton", TopBar, {
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -98, 0.5, 0),
    Size = UDim2.fromOffset(38, 24),
    BackgroundColor3 = ACCENT,
    Text = "R15",
    TextColor3 = WHITE,
    Font = Enum.Font.GothamBold,
    TextSize = 11,
    AutoButtonColor = false
})
corner(RigToggleBtn, 7)

local R6QuickBtn = new("TextButton", TopBar, {
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -56, 0.5, 0),
    Size = UDim2.fromOffset(36, 24),
    BackgroundColor3 = BG_CARD,
    Text = "R6",
    TextColor3 = WHITE,
    Font = Enum.Font.GothamBold,
    TextSize = 11,
    AutoButtonColor = false
})
corner(R6QuickBtn, 7)
stroke(R6QuickBtn)

local CloseBtn = new("TextButton", TopBar, {
    AnchorPoint = Vector2.new(1, 0.5),
    Position = UDim2.new(1, -12, 0.5, 0),
    Size = UDim2.fromOffset(24, 24),
    BackgroundColor3 = BG_CARD,
    Text = "×",
    TextColor3 = WHITE,
    Font = Enum.Font.GothamBold,
    TextSize = 15,
    AutoButtonColor = false
})
corner(CloseBtn, 7)

CloseBtn.MouseButton1Click:Connect(function()
    Main.Visible = false
    MiniBtn.Visible = true
end)
MiniBtn.MouseButton1Click:Connect(function()
    Main.Visible = true
    MiniBtn.Visible = false
end)

-- Kéo cửa sổ qua TopBar
do
    local dragging, dragStart, startPos
    TopBar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = Main.Position
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            Main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
end

-- Khung Preview bên phải + Headless & Korblox Leg
local PreviewPanel = new("Frame", Main, {
    AnchorPoint = Vector2.new(1, 0),
    Position = UDim2.new(1, -10, 0, 46),
    Size = UDim2.fromOffset(172, 264),
    BackgroundColor3 = BG_PANEL,
    BorderSizePixel = 0
})
corner(PreviewPanel, 10)
stroke(PreviewPanel)

local Viewport = new("ViewportFrame", PreviewPanel, {
    Size = UDim2.new(1, -8, 0, 178),
    Position = UDim2.fromOffset(4, 4),
    BackgroundTransparency = 1,
    Ambient = Color3.fromRGB(220, 225, 240),
    LightColor = WHITE,
    LightDirection = Vector3.new(-1, -1, -1)
})
local World = new("WorldModel", Viewport)
local Cam = new("Camera", Viewport, { FieldOfView = 38 })
Viewport.CurrentCamera = Cam

local PreviewModel = nil
local YawDeg = 180

local function refreshPreview()
    if PreviewModel then
        PreviewModel:Destroy()
        PreviewModel = nil
    end
    local ok, rig = pcall(function()
        return Players:CreateHumanoidModelFromDescription(ActiveDesc, CurrentRigType)
    end)
    if not ok or not rig then return end

    for _, d in ipairs(rig:GetDescendants()) do
        if d:IsA("BasePart") then
            d.Anchored = true
            d.CanCollide = false
        elseif d:IsA("LuaSourceContainer") then
            d:Destroy()
        end
    end

    rig:PivotTo(CFrame.new(0, 0, 0) * CFrame.Angles(0, math.rad(YawDeg), 0))
    rig.Parent = World
    PreviewModel = rig

    local cf, size = rig:GetBoundingBox()
    local dist = math.clamp(math.max(size.Y, size.X) * 1.65, 6.2, 13.5)
    Cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(0, 0.2, dist), cf.Position)
end

-- Xoay 3D khi vuốt ngang
do
    local rotDrag, lastX
    Viewport.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            rotDrag = true
            lastX = input.Position.X
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if rotDrag and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local dx = input.Position.X - lastX
            lastX = input.Position.X
            YawDeg = (YawDeg + dx * 0.9) % 360
            if PreviewModel then
                PreviewModel:PivotTo(CFrame.new(0, 0, 0) * CFrame.Angles(0, math.rad(YawDeg), 0))
            end
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            rotDrag = false
        end
    end)
end

local function makeQuickSwitch(label, yPos, onToggle)
    local row = new("Frame", PreviewPanel, {
        Position = UDim2.new(0, 8, 1, yPos),
        Size = UDim2.new(1, -16, 0, 32),
        BackgroundColor3 = BG_CARD,
        BorderSizePixel = 0
    })
    corner(row, 8)

    new("TextLabel", row, {
        Position = UDim2.fromOffset(8, 0),
        Size = UDim2.new(0.68, 0, 1, 0),
        BackgroundTransparency = 1,
        Text = label,
        TextColor3 = WHITE,
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left
    })

    local active = false
    local pill = new("TextButton", row, {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -8, 0.5, 0),
        Size = UDim2.fromOffset(38, 20),
        BackgroundColor3 = Color3.fromRGB(60, 56, 75),
        Text = "",
        AutoButtonColor = false
    })
    corner(pill, 10)

    local knob = new("Frame", pill, {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.fromOffset(2, 0.5 * 20 - 8),
        Size = UDim2.fromOffset(16, 16),
        BackgroundColor3 = WHITE,
        BorderSizePixel = 0
    })
    knob.Position = UDim2.new(0, 2, 0.5, -8)
    corner(knob, 8)

    local function setState(val)
        active = val
        pill.BackgroundColor3 = active and ACCENT_SOFT or Color3.fromRGB(60, 56, 75)
        knob.Position = active and UDim2.new(1, -18, 0.5, -8) or UDim2.new(0, 2, 0.5, -8)
        onToggle(active)
    end

    pill.MouseButton1Click:Connect(function()
        setState(not active)
    end)

    return setState
end

local function applyDesc(desc, pushHist)
    if pushHist and ActiveDesc then
        table.insert(History, ActiveDesc:Clone())
        if #History > 25 then
            table.remove(History, 1)
        end
    end

    local finalDesc = desc:Clone()
    if HeadlessOn then
        finalDesc.Head = 134082579
    end
    if KorbloxOn then
        finalDesc.RightLeg = 139607718
    end

    ActiveDesc = finalDesc
    refreshPreview()

    local hum = getHum()
    if hum then
        pcall(function() hum:ApplyDescriptionClientServer(finalDesc) end)
        pcall(function() hum:ApplyDescription(finalDesc) end)
    end
end

local setHeadlessSwitch = makeQuickSwitch("Headless", -78, function(on)
    HeadlessOn = on
    local nextDesc = ActiveDesc:Clone()
    if not on and BaseDesc then
        nextDesc.Head = BaseDesc.Head
    end
    applyDesc(nextDesc, true)
end)

local setKorbloxSwitch = makeQuickSwitch("Korblox Leg", -40, function(on)
    KorbloxOn = on
    local nextDesc = ActiveDesc:Clone()
    if not on and BaseDesc then
        nextDesc.RightLeg = BaseDesc.RightLeg
    end
    applyDesc(nextDesc, true)
end)

RigToggleBtn.MouseButton1Click:Connect(function()
    CurrentRigType = Enum.HumanoidRigType.R15
    RigToggleBtn.BackgroundColor3 = ACCENT
    R6QuickBtn.BackgroundColor3 = BG_CARD
    refreshPreview()
end)

R6QuickBtn.MouseButton1Click:Connect(function()
    CurrentRigType = Enum.HumanoidRigType.R6
    R6QuickBtn.BackgroundColor3 = ACCENT
    RigToggleBtn.BackgroundColor3 = BG_CARD
    refreshPreview()
end)

-- Khu vực trái: Search + More / User / Undo / Reset + Tabs + Grid
local LeftArea = new("Frame", Main, {
    Position = UDim2.fromOffset(10, 46),
    Size = UDim2.new(1, -190, 1, -54),
    BackgroundTransparency = 1
})

local SearchBox = new("TextBox", LeftArea, {
    Size = UDim2.new(0, 152, 0, 28),
    BackgroundColor3 = BG_PANEL,
    Text = "",
    PlaceholderText = "Search...",
    PlaceholderColor3 = MUTED,
    TextColor3 = WHITE,
    Font = Enum.Font.Gotham,
    TextSize = 11,
    ClearTextOnFocus = false,
    TextXAlignment = Enum.TextXAlignment.Left
})
corner(SearchBox, 7)
stroke(SearchBox)
new("UIPadding", SearchBox, { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) })

local ActionBar = new("Frame", LeftArea, {
    Position = UDim2.fromOffset(158, 0),
    Size = UDim2.new(1, -158, 0, 28),
    BackgroundTransparency = 1
})
new("UIListLayout", ActionBar, {
    FillDirection = Enum.FillDirection.Horizontal,
    Padding = UDim.new(0, 5)
})

local function makeTopActionBtn(text, w, bg, cb)
    local b = new("TextButton", ActionBar, {
        Size = UDim2.fromOffset(w, 28),
        BackgroundColor3 = bg,
        Text = text,
        TextColor3 = WHITE,
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        AutoButtonColor = false
    })
    corner(b, 7)
    if bg == BG_CARD then stroke(b) end
    b.MouseButton1Click:Connect(cb)
    return b
end

-- Modal nhập User/ID hoặc Asset ID nhanh khi bấm More / User
local QuickModal = new("Frame", Main, {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.new(0.5, 0, 0.5, 0),
    Size = UDim2.fromOffset(270, 126),
    BackgroundColor3 = BG_PANEL,
    Visible = false,
    ZIndex = 20
})
corner(QuickModal, 10)
stroke(QuickModal, ACCENT_SOFT, 1.5)

local ModalTitle = new("TextLabel", QuickModal, {
    Position = UDim2.fromOffset(10, 8),
    Size = UDim2.new(1, -20, 0, 20),
    BackgroundTransparency = 1,
    Text = "",
    TextColor3 = WHITE,
    Font = Enum.Font.GothamBold,
    TextSize = 12,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 21
})

local ModalInput = new("TextBox", QuickModal, {
    Position = UDim2.fromOffset(10, 34),
    Size = UDim2.new(1, -20, 0, 28),
    BackgroundColor3 = BG_CARD,
    Text = "",
    PlaceholderText = "",
    PlaceholderColor3 = MUTED,
    TextColor3 = WHITE,
    Font = Enum.Font.Gotham,
    TextSize = 11,
    ClearTextOnFocus = false,
    ZIndex = 21
})
corner(ModalInput, 7)
new("UIPadding", ModalInput, { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) })

local ModalApply = new("TextButton", QuickModal, {
    Position = UDim2.fromOffset(10, 72),
    Size = UDim2.new(0.5, -14, 0, 32),
    BackgroundColor3 = ACCENT,
    Text = "Apply",
    TextColor3 = WHITE,
    Font = Enum.Font.GothamBold,
    TextSize = 11,
    AutoButtonColor = false,
    ZIndex = 21
})
corner(ModalApply, 7)

local ModalCancel = new("TextButton", QuickModal, {
    Position = UDim2.new(0.5, 4, 0, 72),
    Size = UDim2.new(0.5, -14, 0, 32),
    BackgroundColor3 = BG_CARD,
    Text = "Close",
    TextColor3 = WHITE,
    Font = Enum.Font.GothamBold,
    TextSize = 11,
    AutoButtonColor = false,
    ZIndex = 21
})
corner(ModalCancel, 7)

local modalSubmitCb = nil
ModalCancel.MouseButton1Click:Connect(function()
    QuickModal.Visible = false
    modalSubmitCb = nil
end)
ModalApply.MouseButton1Click:Connect(function()
    if modalSubmitCb then
        modalSubmitCb(ModalInput.Text)
    end
    QuickModal.Visible = false
end)

local function openQuickInput(title, placeholder, cb)
    ModalTitle.Text = title
    ModalInput.PlaceholderText = placeholder
    ModalInput.Text = ""
    modalSubmitCb = cb
    QuickModal.Visible = true
end

makeTopActionBtn("More", 46, ACCENT, function()
    openQuickInput("Add Asset ID", "Nhập Asset ID...", function(txt)
        local id = tonumber(tostring(txt or ""):match("%d+"))
        if not id then return end
        local d = ActiveDesc:Clone()
        d.HatAccessory = (d.HatAccessory ~= "" and (d.HatAccessory .. "," .. tostring(id))) or tostring(id)
        EquippedIds[id] = true
        applyDesc(d, true)
    end)
end)

makeTopActionBtn("User", 44, BG_CARD, function()
    openQuickInput("Copy User / UserId", "Nhập username hoặc UserId...", function(raw)
        local q = tostring(raw or ""):gsub("^@", ""):match("^%s*(.-)%s*$")
        if q == "" then return end
        task.spawn(function()
            local uid = tonumber(q)
            if not uid then
                for _, p in ipairs(Players:GetPlayers()) do
                    if p.Name:lower() == q:lower() or p.DisplayName:lower() == q:lower() then
                        uid = p.UserId
                        break
                    end
                end
            end
            if not uid then
                local ok, r = pcall(function() return Players:GetUserIdFromNameAsync(q) end)
                if ok then uid = r end
            end
            if uid then
                local okD, d = pcall(function() return Players:GetHumanoidDescriptionFromUserId(uid) end)
                if okD and d then
                    EquippedIds = {}
                    applyDesc(d, true)
                end
            end
        end)
    end)
end)

makeTopActionBtn("Undo", 46, BG_CARD, function()
    local prev = table.remove(History)
    if prev then
        applyDesc(prev, false)
    end
end)

makeTopActionBtn("Reset", 48, DANGER, function()
    EquippedIds = {}
    setHeadlessSwitch(false)
    setKorbloxSwitch(false)
    if BaseDesc then
        applyDesc(BaseDesc, true)
    end
end)

-- Thanh tab danh mục
local Tabs = { "All", "Clothing", "Accessories", "Hair", "Face", "Saved" }
local TabBar = new("Frame", LeftArea, {
    Position = UDim2.fromOffset(0, 34),
    Size = UDim2.new(1, 0, 0, 26),
    BackgroundTransparency = 1
})
new("UIListLayout", TabBar, {
    FillDirection = Enum.FillDirection.Horizontal,
    Padding = UDim.new(0, 5)
})

local TabButtons = {}
local GridScroll = new("ScrollingFrame", LeftArea, {
    Position = UDim2.fromOffset(0, 66),
    Size = UDim2.new(1, 0, 1, -66),
    BackgroundColor3 = BG_PANEL,
    BorderSizePixel = 0,
    ScrollBarThickness = 3,
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    CanvasSize = UDim2.new(0, 0, 0, 0)
})
corner(GridScroll, 10)
stroke(GridScroll)
new("UIPadding", GridScroll, {
    PaddingTop = UDim.new(0, 6),
    PaddingBottom = UDim.new(0, 6),
    PaddingLeft = UDim.new(0, 6),
    PaddingRight = UDim.new(0, 6)
})

local GridLayout = new("UIGridLayout", GridScroll, {
    CellSize = UDim2.fromOffset(78, 98),
    CellPadding = UDim2.fromOffset(6, 6),
    SortOrder = Enum.SortOrder.LayoutOrder
})

local function toggleEquipAsset(item, tryBtn)
    local id = item.AssetId
    local d = ActiveDesc:Clone()

    if EquippedIds[id] then
        EquippedIds[id] = nil
        local parts = {}
        for token in string.gmatch(d.HatAccessory, "[^,]+") do
            if tonumber(token) ~= id then
                table.insert(parts, token)
            end
        end
        d.HatAccessory = table.concat(parts, ",")
        tryBtn.Text = "Try"
        tryBtn.BackgroundColor3 = ACCENT
        applyDesc(d, true)
        return
    end

    EquippedIds[id] = true
    SavedIds[id] = item
    if item.Category == "Clothing" then
        if item.Name:lower():find("pant") then
            d.Pants = id
        else
            d.Shirt = id
        end
    elseif item.Category == "Face" then
        d.Face = id
    elseif item.Category == "Hair" then
        d.HairAccessory = (d.HairAccessory ~= "" and (d.HairAccessory .. "," .. tostring(id))) or tostring(id)
    else
        d.HatAccessory = (d.HatAccessory ~= "" and (d.HatAccessory .. "," .. tostring(id))) or tostring(id)
    end

    tryBtn.Text = "Remove"
    tryBtn.BackgroundColor3 = DANGER
    applyDesc(d, true)
end

local function rebuildGrid(items)
    for _, c in ipairs(GridScroll:GetChildren()) do
        if c:IsA("Frame") then
            c:Destroy()
        end
    end

    for _, item in ipairs(items) do
        local card = new("Frame", GridScroll, {
            BackgroundColor3 = BG_CARD,
            BorderSizePixel = 0
        })
        corner(card, 8)
        stroke(card)

        new("ImageLabel", card, {
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.new(0.5, 0, 0, 4),
            Size = UDim2.fromOffset(48, 48),
            BackgroundTransparency = 1,
            Image = "rbxthumb://type=Asset&id=" .. tostring(item.AssetId) .. "&w=150&h=150"
        })

        new("TextLabel", card, {
            Position = UDim2.fromOffset(4, 53),
            Size = UDim2.new(1, -8, 0, 16),
            BackgroundTransparency = 1,
            Text = item.Name,
            TextColor3 = WHITE,
            Font = Enum.Font.GothamMedium,
            TextSize = 9,
            TextTruncate = Enum.TextTruncate.AtEnd
        })

        local isEq = EquippedIds[item.AssetId] == true
        local tryBtn = new("TextButton", card, {
            AnchorPoint = Vector2.new(0.5, 1),
            Position = UDim2.new(0.5, 0, 1, -4),
            Size = UDim2.new(1, -8, 0, 20),
            BackgroundColor3 = isEq and DANGER or ACCENT,
            Text = isEq and "Remove" or "Try",
            TextColor3 = WHITE,
            Font = Enum.Font.GothamBold,
            TextSize = 10,
            AutoButtonColor = false
        })
        corner(tryBtn, 6)
        tryBtn.MouseButton1Click:Connect(function()
            toggleEquipAsset(item, tryBtn)
        end)
    end
end

local function refreshCatalogList()
    local source = {}
    if CurrentCategory == "Saved" then
        for _, v in pairs(SavedIds) do
            table.insert(source, v)
        end
    else
        for _, v in ipairs(SAMPLE_ITEMS) do
            if CurrentCategory == "All" or v.Category == CurrentCategory then
                table.insert(source, v)
            end
        end
    end

    -- Nếu có từ khóa search và bật được AvatarEditorService, thử lấy thêm kết quả catalog thật
    if CurrentSearch ~= "" and AvatarEditorService and AvatarEditorService.SearchCatalogAsync then
        task.spawn(function()
            local ok, pages = pcall(function()
                local params = CatalogSearchParams.new()
                params.SearchKeyword = CurrentSearch
                return AvatarEditorService:SearchCatalogAsync(params)
            end)
            if ok and pages then
                local okPage, itemsPage = pcall(function() return pages:GetCurrentPage() end)
                if okPage and type(itemsPage) == "table" and #itemsPage > 0 then
                    local liveList = {}
                    for i = 1, math.min(#itemsPage, 16) do
                        local entry = itemsPage[i]
                        if entry and entry.Id then
                            table.insert(liveList, {
                                Name = tostring(entry.Name or entry.Id),
                                Category = CurrentCategory == "All" and "Accessories" or CurrentCategory,
                                AssetId = tonumber(entry.Id)
                            })
                        end
                    end
                    if #liveList > 0 then
                        rebuildGrid(liveList)
                    end
                end
            end
        end)
    end

    local filtered = {}
    local q = CurrentSearch:lower()
    for _, item in ipairs(source) do
        if q == "" or item.Name:lower():find(q, 1, true) then
            table.insert(filtered, item)
        end
    end
    rebuildGrid(filtered)
end

for _, tabName in ipairs(Tabs) do
    local tBtn = new("TextButton", TabBar, {
        Size = UDim2.new(1 / #Tabs, -4, 1, 0),
        BackgroundColor3 = (tabName == CurrentCategory) and ACCENT or BG_CARD,
        Text = tabName,
        TextColor3 = WHITE,
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        AutoButtonColor = false
    })
    corner(tBtn, 6)
    if tabName ~= CurrentCategory then stroke(tBtn) end
    TabButtons[tabName] = tBtn

    tBtn.MouseButton1Click:Connect(function()
        CurrentCategory = tabName
        for name, b in pairs(TabButtons) do
            b.BackgroundColor3 = (name == CurrentCategory) and ACCENT or BG_CARD
        end
        refreshCatalogList()
    end)
end

SearchBox:GetPropertyChangedSignal("Text"):Connect(function()
    CurrentSearch = SearchBox.Text
    refreshCatalogList()
end)

Player.CharacterAdded:Connect(function()
    task.wait(0.5)
    applyDesc(ActiveDesc, false)
end)

refreshPreview()
refreshCatalogList()