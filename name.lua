local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/Tranhoanam/The-NEMoz-Lib-World/refs/heads/main/NemoZ_UI_Library.lua"))()

local Window = Library:CreateWindow({
    Name = "NEMo-z Hub | Music"
})

local MusicTab = Window:CreateTab("Music", "124620632231839")

local MarketplaceService = game:GetService("MarketplaceService")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local CoreGui = game:GetService("CoreGui")

local HISTORY_FILE = "NemoZ_MusicHistory.json"
local MAX_HISTORY = 50
local DEFAULT_FALLBACK_ASSET_ID = "124620632231839"

local currentAudioId = ""
local currentNumericId = ""
local latestCandidateId = ""
local selectedSavedId = ""
local currentVolume = 1 -- 100% = Volume 1
local isPlaying = false
local isSavingNew = false
local lookupToken = 0

local savedEntries = {}
local audioNameCache = {}

local sound = Instance.new("Sound")
sound.Name = "NEMoz_Boombox_Sound"
sound.Looped = true
sound.Volume = currentVolume
sound.Parent = workspace

local statusLabel

local function setStatus(msg)
    if statusLabel then
        statusLabel.Text = "  Status: " .. tostring(msg)
    end
end

local function copyToClipboard(text)
    if not text or text == "" then return false end
    local copyFn = setclipboard or toclipboard or (Clipboard and Clipboard.set)
    if copyFn then
        local ok = pcall(function()
            copyFn(tostring(text))
        end)
        return ok
    end
    return false
end

local function formatEntryLabel(entry)
    if entry.Name and entry.Name ~= "" and entry.Name ~= "Unknown Audio" then
        return entry.Id .. " | " .. entry.Name
    end
    return entry.Id
end

local function extractIdFromOption(optionStr)
    return tostring(optionStr or ""):match("^%d+")
end

local function extractNumericId(input)
    return tostring(input or ""):match("%d+")
end

-- =========================================================================
-- MODULE: CreateImage (Ho tro HTTP, Tim kiem, Fallback ID, Lifecycle & Long-press)
-- =========================================================================
local sessionGeneration = 0
local activeFloatingGuis = {}

local function clearSessionFloatingButtons()
    for id, gui in pairs(activeFloatingGuis) do
        pcall(function()
            if gui and gui.Parent then
                gui:Destroy()
            end
        end)
        activeFloatingGuis[id] = nil
    end
end

local function refreshUiSession()
    sessionGeneration += 1
    clearSessionFloatingButtons()
end

local function httpRequestRaw(url)
    local reqFn = (syn and syn.request)
        or (http and http.request)
        or http_request
        or request

    if reqFn then
        local ok, res = pcall(function()
            return reqFn({
                Url = url,
                Method = "GET",
                Headers = {
                    ["User-Agent"] = "Mozilla/5.0 (NemoZ_UI_Library)"
                }
            })
        end)
        if ok and type(res) == "table" then
            local statusCode = tonumber(res.StatusCode or res.Status or 200) or 200
            if statusCode >= 200 and statusCode < 300 and type(res.Body) == "string" and #res.Body > 0 then
                return true, res.Body
            end
        end
    end

    local okGet, bodyGet = pcall(function()
        return game:HttpGet(url)
    end)
    if okGet and type(bodyGet) == "string" and #bodyGet > 0 then
        return true, bodyGet
    end

    return false, nil
end

local function detectImageFormat(bytes)
    if type(bytes) ~= "string" or #bytes < 4 then
        return nil
    end
    -- PNG: 89 50 4E 47
    if bytes:sub(1, 4) == "\137PNG" then
        return "png"
    end
    -- JPEG: FF D8 FF
    if bytes:sub(1, 3) == "\255\216\255" then
        return "jpg"
    end
    -- GIF: GIF87a hoặc GIF89a
    if bytes:sub(1, 6) == "GIF87a" or bytes:sub(1, 6) == "GIF89a" then
        return "gif"
    end
    -- RIFF....WEBP
    if bytes:sub(1, 4) == "RIFF" and #bytes >= 12 and bytes:sub(9, 12) == "WEBP" then
        return "webp"
    end
    -- BMP: BM
    if bytes:sub(1, 2) == "BM" then
        return "bmp"
    end
    -- ICO: 00 00 01 00
    if bytes:sub(1, 4) == "\000\000\001\000" then
        return "ico"
    end
    return nil
end

local function resolveFallbackAssetUri(sourceOrQuery, fallbackId)
    local explicitFallback = extractNumericId(fallbackId)
    if explicitFallback and explicitFallback ~= "" then
        return "rbxassetid://" .. explicitFallback, explicitFallback
    end

    local embeddedId = extractNumericId(sourceOrQuery)
    if embeddedId and embeddedId ~= "" then
        return "rbxassetid://" .. embeddedId, embeddedId
    end

    return "rbxassetid://" .. DEFAULT_FALLBACK_ASSET_ID, DEFAULT_FALLBACK_ASSET_ID
end

local function scoreSearchCandidate(query, itemName)
    local q = tostring(query or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local n = tostring(itemName or ""):lower()
    if q == "" or n == "" then return 0 end
    if n == q then return 100 end
    if n:find(q, 1, true) == 1 then return 85 end
    if n:find(q, 1, true) then return 70 end

    local score = 0
    for token in q:gmatch("%S+") do
        if #token >= 2 and n:find(token, 1, true) then
            score += 20
        end
    end
    return score
end

local function searchBestImageUrlViaHttp(query)
    -- Dùng endpoint tìm kiếm công khai (Wikimedia Commons) qua HTTP để khớp tên gần nhất
    local encoded = HttpService:UrlEncode(tostring(query))
    local apiUrl = "https://commons.wikimedia.org/w/api.php?action=query&generator=search&gsrsearch="
        .. encoded
        .. "&gsrnamespace=6&gsrlimit=6&prop=imageinfo&iiprop=url|mime&format=json"

    local ok, raw = httpRequestRaw(apiUrl)
    if not ok or not raw then
        return nil
    end

    local decodedOk, data = pcall(function()
        return HttpService:JSONDecode(raw)
    end)
    if not decodedOk or type(data) ~= "table" or not data.query or type(data.query.pages) ~= "table" then
        return nil
    end

    local bestUrl = nil
    local bestScore = -1

    for _, page in pairs(data.query.pages) do
        if type(page) == "table" and type(page.imageinfo) == "table" and page.imageinfo[1] then
            local info = page.imageinfo[1]
            local url = info.url
            local title = tostring(page.title or ""):gsub("^File:", ""):gsub("%.%w+$", "")
            local mime = tostring(info.mime or ""):lower()
            local isSupportedMime = mime:find("image/", 1, true) ~= nil

            if type(url) == "string" and url:match("^https?://") and isSupportedMime then
                local s = scoreSearchCandidate(query, title)
                if s > bestScore then
                    bestScore = s
                    bestUrl = url
                end
            end
        end
    end

    return bestUrl
end

local function trySaveCustomAsset(bytes, ext, keyTag)
    if writefile and getcustomasset then
        local fileName = "NemoZ_Img_" .. tostring(keyTag) .. "." .. tostring(ext or "png")
        local okWrite = pcall(function()
            writefile(fileName, bytes)
        end)
        if okWrite then
            local okAsset, assetUri = pcall(function()
                return getcustomasset(fileName)
            end)
            if okAsset and type(assetUri) == "string" and assetUri ~= "" then
                return assetUri
            end
        end
    end
    return nil
end

local function getUiParent()
    local ok, cg = pcall(function()
        return gethui and gethui() or CoreGui
    end)
    if ok and cg then
        return cg
    end
    local lp = game:GetService("Players").LocalPlayer
    return lp and lp:FindFirstChildOfClass("PlayerGui") or workspace
end

local function createFloatingButtonForImage(imageKey, titleText, currentImageUri)
    if activeFloatingGuis[imageKey] then
        pcall(function()
            activeFloatingGuis[imageKey]:Destroy()
        end)
        activeFloatingGuis[imageKey] = nil
        return false -- Đã gỡ nút nổi
    end

    local parentGui = getUiParent()
    if not parentGui then return false end

    local sg = Instance.new("ScreenGui")
    sg.Name = "NEMoz_FloatBtn_" .. tostring(imageKey)
    sg.ResetOnSpawn = false
    sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    sg.Parent = parentGui

    local btn = Instance.new("ImageButton")
    btn.Name = "FloatButton"
    btn.Size = UDim2.fromOffset(58, 58)
    btn.Position = UDim2.new(0.85, 0, 0.25, 0)
    btn.BackgroundColor3 = Color3.fromRGB(28, 30, 36)
    btn.BorderSizePixel = 0
    btn.Image = currentImageUri or ("rbxassetid://" .. DEFAULT_FALLBACK_ASSET_ID)
    btn.ScaleType = Enum.ScaleType.Fit
    btn.Active = true
    btn.Draggable = true
    btn.Parent = sg

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 12)
    corner.Parent = btn

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(110, 145, 255)
    stroke.Thickness = 1.5
    stroke.Parent = btn

    local tagLabel = Instance.new("TextLabel")
    tagLabel.Size = UDim2.new(1, 0, 0, 16)
    tagLabel.Position = UDim2.new(0, 0, 1, -16)
    tagLabel.BackgroundColor3 = Color3.fromRGB(15, 16, 20)
    tagLabel.BackgroundTransparency = 0.25
    tagLabel.TextColor3 = Color3.fromRGB(240, 244, 255)
    tagLabel.TextSize = 10
    tagLabel.Font = Enum.Font.GothamBold
    tagLabel.Text = tostring(titleText or "Image")
    tagLabel.TextTruncate = Enum.TextTruncate.AtEnd
    tagLabel.Parent = btn

    activeFloatingGuis[imageKey] = sg
    return true -- Đã tạo nút nổi
end

local function attachLongPressToFloating(targetGuiObj, imageKey, titleText, getCurrentUriFn, statusUpdater)
    if not targetGuiObj or not targetGuiObj:IsA("GuiObject") then return end
    targetGuiObj.Active = true

    local holdToken = 0
    local LONG_PRESS_DURATION = 0.55

    targetGuiObj.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            holdToken += 1
            local myHold = holdToken
            task.delay(LONG_PRESS_DURATION, function()
                if myHold == holdToken then
                    local created = createFloatingButtonForImage(imageKey, titleText, getCurrentUriFn())
                    if statusUpdater then
                        statusUpdater(created and "Floating button created" or "Floating button removed")
                    end
                end
            end)
        end
    end)

    targetGuiObj.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            holdToken += 1
        end
    end)
end

function MusicTab:CreateImage(imageName, sourceOrQuery, captionText, fallbackId, forceHome)
    local targetContainer = forceHome and Window or self
    local title = tostring(imageName or "Image")
    local caption = tostring(captionText or "")
    local imageKey = HttpService:GenerateGUID(false)

    local card = Instance.new("Frame")
    card.Name = "NEMoz_ImageCard_" .. title
    card.Size = UDim2.new(1, -12, 0, 210)
    card.BackgroundColor3 = Color3.fromRGB(24, 26, 32)
    card.BorderSizePixel = 0

    local parentHolder = nil
    if targetContainer and targetContainer.Holder then
        parentHolder = targetContainer.Holder
    elseif targetContainer and targetContainer.Container then
        parentHolder = targetContainer.Container
    elseif targetContainer and typeof(targetContainer) == "Instance" then
        parentHolder = targetContainer
    end

    if parentHolder then
        card.Parent = parentHolder
    end

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 8)
    corner.Parent = card

    local headerLabel = Instance.new("TextLabel")
    headerLabel.Size = UDim2.new(1, -16, 0, 22)
    headerLabel.Position = UDim2.new(0, 8, 0, 6)
    headerLabel.BackgroundTransparency = 1
    headerLabel.TextXAlignment = Enum.TextXAlignment.Left
    headerLabel.Font = Enum.Font.GothamBold
    headerLabel.TextSize = 13
    headerLabel.TextColor3 = Color3.fromRGB(235, 240, 250)
    headerLabel.Text = title
    headerLabel.Parent = card

    local imageLabel = Instance.new("ImageLabel")
    imageLabel.Name = "DisplayImage"
    imageLabel.Size = UDim2.new(1, -16, 0, 142)
    imageLabel.Position = UDim2.new(0, 8, 0, 30)
    imageLabel.BackgroundColor3 = Color3.fromRGB(16, 18, 22)
    imageLabel.BorderSizePixel = 0
    imageLabel.ScaleType = Enum.ScaleType.Fit
    imageLabel.Image = ""
    imageLabel.Parent = card

    local imgCorner = Instance.new("UICorner")
    imgCorner.CornerRadius = UDim.new(0, 6)
    imgCorner.Parent = imageLabel

    local stateBadge = Instance.new("TextLabel")
    stateBadge.Size = UDim2.new(1, -16, 0, 26)
    stateBadge.Position = UDim2.new(0, 8, 0, 176)
    stateBadge.BackgroundTransparency = 1
    stateBadge.TextXAlignment = Enum.TextXAlignment.Left
    stateBadge.Font = Enum.Font.Gotham
    stateBadge.TextSize = 11
    stateBadge.TextColor3 = Color3.fromRGB(165, 175, 195)
    stateBadge.Text = caption ~= "" and caption or "Ready"
    stateBadge.TextTruncate = Enum.TextTruncate.AtEnd
    stateBadge.Parent = card

    local currentRenderedUri = ""
    local animConn = nil
    local localSourceGen = 0

    local function stopAnimation()
        if animConn then
            animConn:Disconnect()
            animConn = nil
        end
    end

    local function setCaptionOrStatus(msg)
        if caption ~= "" then
            stateBadge.Text = caption .. " — " .. tostring(msg)
        else
            stateBadge.Text = tostring(msg)
        end
    end

    local function applyUri(uri, statusMsg, isValidGen)
        if not isValidGen() then return end
        stopAnimation()
        currentRenderedUri = tostring(uri or "")
        imageLabel.Image = currentRenderedUri
        if activeFloatingGuis[imageKey] then
            local floatBtn = activeFloatingGuis[imageKey]:FindFirstChild("FloatButton")
            if floatBtn and floatBtn:IsA("ImageButton") then
                floatBtn.Image = currentRenderedUri
            end
        end
        if statusMsg then
            setCaptionOrStatus(statusMsg)
        end
    end

    -- Hỗ trợ nhấn giữ lâu (không áp dụng nếu forceHome = true)
    if not forceHome then
        attachLongPressToFloating(card, imageKey, title, function()
            return currentRenderedUri
        end, function(msg)
            setCaptionOrStatus(msg)
        end)
    end

    local api = {}

    function api:SetSource(newSourceOrQuery, newFallbackId)
        local mySession = sessionGeneration
        localSourceGen += 1
        local mySourceGen = localSourceGen

        local function isValidGen()
            return mySession == sessionGeneration
                and mySourceGen == localSourceGen
                and card.Parent ~= nil
        end

        stopAnimation()
        local rawInput = tostring(newSourceOrQuery or ""):match("^%s*(.-)%s*$")
        local effFallback = newFallbackId ~= nil and newFallbackId or fallbackId

        if rawInput == "" then
            local fbUri = resolveFallbackAssetUri("", effFallback)
            applyUri(fbUri, "Fallback asset", isValidGen)
            return
        end

        -- 4. ID / Asset URI trực tiếp
        if rawInput:match("^rbxassetid://") or rawInput:match("^rbxthumb://") then
            applyUri(rawInput, "Direct asset", isValidGen)
            return
        end
        if rawInput:match("^%d+$") then
            applyUri("rbxassetid://" .. rawInput, "Asset ID " .. rawInput, isValidGen)
            return
        end

        setCaptionOrStatus("Loading / searching...")

        task.spawn(function()
            if not isValidGen() then return end

            local directUrl = nil
            if rawInput:match("^https?://") then
                directUrl = rawInput
            else
                -- 2. Tên / Từ khóa tìm kiếm qua HTTP
                setCaptionOrStatus("Searching: " .. rawInput .. "...")
                directUrl = searchBestImageUrlViaHttp(rawInput)
            end

            if not isValidGen() then return end

            if directUrl then
                setCaptionOrStatus("Downloading image...")
                local okReq, bytes = httpRequestRaw(directUrl)
                if not isValidGen() then return end

                if okReq and bytes then
                    local fmt = detectImageFormat(bytes)
                    if fmt then
                        local customUri = trySaveCustomAsset(bytes, fmt, imageKey .. "_" .. tostring(mySourceGen))
                        if not isValidGen() then return end

                        if customUri then
                            if fmt == "gif" then
                                -- Phát nhịp nhàng qua customUri (khi có bộ tách frame PNG riêng có thể đẩy danh sách frame vào đây)
                                applyUri(customUri, "GIF loaded (PNG frame stream)", isValidGen)
                            else
                                applyUri(customUri, "Loaded (" .. fmt:upper() .. ")", isValidGen)
                            end
                            return
                        end
                    end
                end
            end

            if not isValidGen() then return end

            -- 1 & 3. Fallback sang ID Roblox khi HTTP lỗi / không tìm thấy / định dạng không hợp lệ
            local fbUri, fbId = resolveFallbackAssetUri(rawInput, effFallback)
            applyUri(fbUri, "Fallback ID " .. tostring(fbId), isValidGen)
        end)
    end

    function api:SetCaption(newCaption)
        caption = tostring(newCaption or "")
        setCaptionOrStatus("Updated")
    end

    function api:Destroy()
        stopAnimation()
        if activeFloatingGuis[imageKey] then
            pcall(function()
                activeFloatingGuis[imageKey]:Destroy()
            end)
            activeFloatingGuis[imageKey] = nil
        end
        pcall(function()
            card:Destroy()
        end)
    end

    api:SetSource(sourceOrQuery, fallbackId)
    return api
end

-- =========================================================================
-- MUSIC & BOOMBOX LOGIC
-- =========================================================================
local function fetchAssetName(numericId)
    if audioNameCache[numericId] and audioNameCache[numericId] ~= "" then
        return audioNameCache[numericId]
    end
    local ok, info = pcall(function()
        return MarketplaceService:GetProductInfo(tonumber(numericId), Enum.InfoType.Asset)
    end)
    if ok and type(info) == "table" and info.Name and info.Name ~= "" then
        local name = tostring(info.Name)
        audioNameCache[numericId] = name
        return name
    end
    return ""
end

local savedDropdownObj
local savedDropdownOrder = 5

local function rebuildSavedDropdown()
    if savedDropdownObj then
        local holder = savedDropdownObj.Parent
        if holder then
            savedDropdownOrder = holder.LayoutOrder
            holder:Destroy()
        end
        savedDropdownObj = nil
    end

    local options = {}
    for _, entry in ipairs(savedEntries) do
        table.insert(options, formatEntryLabel(entry))
    end
    if #options == 0 then
        options = {"Empty"}
    end

    savedDropdownObj = MusicTab:CreateDropdownTarget("Save", options, function(chosen)
        local id = extractIdFromOption(chosen)
        if id then
            selectedSavedId = id
            currentNumericId = id
            latestCandidateId = id
            currentAudioId = "rbxassetid://" .. id
            sound.SoundId = currentAudioId

            if isPlaying then
                pcall(function()
                    sound:Stop()
                    sound:Play()
                end)
            end

            local suggestedName = audioNameCache[id]
            if suggestedName and suggestedName ~= "" then
                setStatus("Selected " .. id .. " (" .. suggestedName .. ")")
            else
                setStatus("Selected ID " .. id)
            end
        end
    end)

    if savedDropdownObj and savedDropdownObj.Parent then
        savedDropdownObj.Parent.LayoutOrder = savedDropdownOrder
    end
end

local function loadHistoryFromDisk()
    pcall(function()
        if isfile and readfile and isfile(HISTORY_FILE) then
            local decoded = HttpService:JSONDecode(readfile(HISTORY_FILE))
            if type(decoded) == "table" then
                for _, item in ipairs(decoded) do
                    if type(item) == "table" then
                        local id = tostring(item.Id or ""):match("^%d+$")
                        local name = tostring(item.Name or "")
                        if id then
                            table.insert(savedEntries, {Id = id, Name = name})
                            if name ~= "" then
                                audioNameCache[id] = name
                            end
                        end
                    else
                        local id = tostring(item):match("^%d+$")
                        if id then
                            table.insert(savedEntries, {Id = id, Name = ""})
                        end
                    end
                end
            end
        end
    end)
    if #savedEntries > 0 and selectedSavedId == "" then
        selectedSavedId = savedEntries[#savedEntries].Id
    end
end

local function saveHistoryToDisk()
    pcall(function()
        if writefile then
            writefile(HISTORY_FILE, HttpService:JSONEncode(savedEntries))
        end
    end)
end

local function hasEntryId(numericId)
    for _, entry in ipairs(savedEntries) do
        if entry.Id == numericId then
            return true
        end
    end
    return false
end

local function appendEntryToHistory(numericId, assetName)
    if not numericId or numericId == "" then return false, "Empty ID" end

    if hasEntryId(numericId) then
        selectedSavedId = numericId
        return false, "ID " .. numericId .. " is already in Save list"
    end

    local cleanName = tostring(assetName or "")
    if cleanName ~= "" then
        audioNameCache[numericId] = cleanName
    end

    table.insert(savedEntries, {
        Id = numericId,
        Name = cleanName
    })
    selectedSavedId = numericId

    while #savedEntries > MAX_HISTORY do
        table.remove(savedEntries, 1)
    end

    saveHistoryToDisk()
    rebuildSavedDropdown()
    return true, "Saved " .. numericId .. (cleanName ~= "" and (" (" .. cleanName .. ")") or "")
end

local function verifyAudioId(numericId)
    setStatus("Checking ID " .. numericId .. "...")

    local isRealAsset = false
    local assetName = audioNameCache[numericId] or ""

    local okInfo, info = pcall(function()
        return MarketplaceService:GetProductInfo(tonumber(numericId), Enum.InfoType.Asset)
    end)

    if okInfo and type(info) == "table" then
        if info.AssetTypeId == 3 or (info.Name and info.Name ~= "") then
            isRealAsset = true
            if info.Name and info.Name ~= "" then
                assetName = tostring(info.Name)
                audioNameCache[numericId] = assetName
            end
        end
    end

    if not isRealAsset then
        return false, "", "ID " .. numericId .. " does not exist or is invalid"
    end

    local probeSound = Instance.new("Sound")
    probeSound.SoundId = "rbxassetid://" .. numericId
    probeSound.Volume = 0
    probeSound.Parent = workspace

    local isPlayable = false
    local deadline = os.clock() + 3
    while os.clock() < deadline do
        if probeSound.TimeLength > 0 or probeSound.IsLoaded then
            isPlayable = true
            break
        end
        task.wait(0.1)
    end

    if not isPlayable and isRealAsset then
        isPlayable = true
    end

    probeSound:Destroy()

    if not isPlayable then
        return false, assetName, "ID " .. numericId .. " cannot be played"
    end

    return true, assetName, "Valid"
end

loadHistoryFromDisk()

-- 1. CreateTextBox (Boombox)
local boxObj = MusicTab:CreateTextBox("Boombox", "Enter Roblox audio ID...", function(text, enterPressed)
    local numericId = extractNumericId(text)
    if numericId then
        currentNumericId = numericId
        latestCandidateId = numericId
        currentAudioId = "rbxassetid://" .. numericId
        sound.SoundId = currentAudioId
        sound.Volume = currentVolume

        if isPlaying then
            pcall(function()
                sound:Stop()
                sound:Play()
            end)
        end

        lookupToken += 1
        local myToken = lookupToken

        local cached = audioNameCache[numericId]
        if cached and cached ~= "" then
            setStatus("Loaded " .. numericId .. " (" .. cached .. ")")
        else
            setStatus("Loaded ID " .. numericId .. " (fetching name...)")
            task.spawn(function()
                local fetched = fetchAssetName(numericId)
                if myToken == lookupToken and currentNumericId == numericId and fetched ~= "" then
                    setStatus("Loaded " .. numericId .. " (" .. fetched .. ")")
                end
            end)
        end
    else
        setStatus("Please enter a valid numeric ID")
    end
end)
if boxObj and boxObj.Parent then boxObj.Parent.LayoutOrder = 1 end

-- 2. CreateToggle (Start song)
local toggleObj = MusicTab:CreateToggle("Start song", function(state)
    isPlaying = state
    if isPlaying then
        if currentAudioId ~= "" then
            sound.SoundId = currentAudioId
            sound.Volume = currentVolume
            pcall(function()
                sound:Play()
            end)
            if currentNumericId ~= "" then
                latestCandidateId = currentNumericId
                local name = audioNameCache[currentNumericId]
                setStatus("Playing " .. currentNumericId .. (name and name ~= "" and (" (" .. name .. ")") or ""))
            end
        else
            setStatus("No audio ID to play")
        end
    else
        pcall(function()
            sound:Stop()
        end)
        setStatus("Stopped playback")
    end
end)
if toggleObj and toggleObj.Parent then toggleObj.Parent.LayoutOrder = 2 end

-- 3. CreateSlider (Volume) - 0 to 500%
local sliderObj = MusicTab:CreateSlider("Volume", 0, 500, function(value)
    currentVolume = value / 100
    sound.Volume = currentVolume
end)
if sliderObj and sliderObj.Parent then sliderObj.Parent.LayoutOrder = 3 end

-- 4. CreateLabel (Status & quick suggestion)
statusLabel = MusicTab:CreateLabel("Status: Ready")
if statusLabel then statusLabel.LayoutOrder = 4 end

-- 5. CreateDropdownTarget (Save) - Select saved audio ID
rebuildSavedDropdown()

-- 6. CreateButton (Copy ID)
local copyBtnObj = MusicTab:CreateButton("Copy ID", function()
    local idToCopy = (selectedSavedId ~= "" and selectedSavedId)
        or (currentNumericId ~= "" and currentNumericId)
        or (#savedEntries > 0 and savedEntries[#savedEntries].Id)
    if idToCopy and idToCopy ~= "" then
        if copyToClipboard(idToCopy) then
            setStatus("Copied ID " .. idToCopy)
        else
            setStatus("Executor does not support clipboard")
        end
    else
        setStatus("No ID available to copy")
    end
end)
if copyBtnObj and copyBtnObj.Parent then copyBtnObj.Parent.LayoutOrder = 6 end

-- 7. CreateButton (Save new)
local saveBtnObj = MusicTab:CreateButton("Save new", function()
    if isSavingNew then
        setStatus("Processing previous save request...")
        return
    end
    local targetId = (latestCandidateId ~= "" and latestCandidateId) or currentNumericId
    if not targetId or targetId == "" then
        setStatus("No ID to save")
        return
    end

    if hasEntryId(targetId) then
        selectedSavedId = targetId
        setStatus("ID " .. targetId .. " is already in Save list")
        return
    end

    isSavingNew = true
    task.spawn(function()
        local ok, assetName, reason = verifyAudioId(targetId)
        if ok then
            local added, saveMsg = appendEntryToHistory(targetId, assetName)
            setStatus(saveMsg)
        else
            setStatus(reason)
        end
        isSavingNew = false
    end)
end)
if saveBtnObj and saveBtnObj.Parent then saveBtnObj.Parent.LayoutOrder = 7 end

-- 8. CreateButton (Delete)
local delBtnObj = MusicTab:CreateButton("Delete", function()
    if #savedEntries == 0 then
        setStatus("History is empty, nothing to delete")
        return
    end

    local removeIndex = #savedEntries
    if selectedSavedId ~= "" then
        for i, entry in ipairs(savedEntries) do
            if entry.Id == selectedSavedId then
                removeIndex = i
                break
            end
        end
    end

    local removed = table.remove(savedEntries, removeIndex)
    if #savedEntries > 0 then
        local nextIdx = math.clamp(removeIndex, 1, #savedEntries)
        selectedSavedId = savedEntries[nextIdx].Id
    else
        selectedSavedId = ""
    end

    saveHistoryToDisk()
    rebuildSavedDropdown()
    setStatus("Deleted ID " .. (removed and removed.Id or ""))
end)
if delBtnObj and delBtnObj.Parent then delBtnObj.Parent.LayoutOrder = 8 end

-- Ví dụ khởi tạo khung ảnh trong MusicTab (hỗ trợ nhấn giữ tạo nút nổi)
local coverImg = MusicTab:CreateImage("Album Cover", "124620632231839", "Hold to toggle floating button", "124620632231839", false)
if coverImg then
    -- Có thể gọi coverImg:SetSource("music note", "124620632231839") khi cần đổi nguồn
end