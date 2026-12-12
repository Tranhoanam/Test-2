local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TextChatService = game:GetService("TextChatService")
local CoreGui = game:GetService("CoreGui")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local GUI_NAME = "Pure3DSkinOverlay"
local ACTIVE_FLAG_ATTR = "Pure3DSkinOverlayActive"
local MAX_DISPLAY_ORDER = 2147483647

local function getTopGuiParent()
	if typeof(gethui) == "function" then
		local ok, hui = pcall(gethui)
		if ok and hui then
			return hui
		end
	end
	local okCore, core = pcall(function()
		return CoreGui
	end)
	if okCore and core then
		return core
	end
	return playerGui
end

local guiParent = getTopGuiParent()

local function findExistingOverlay()
	for _, parentContainer in ipairs({ guiParent, CoreGui, playerGui }) do
		local okFind, existing = pcall(function()
			return parentContainer and parentContainer:FindFirstChild(GUI_NAME)
		end)
		if okFind and existing then
			return existing
		end
	end
	return nil
end

local existingOverlay = findExistingOverlay()
local wasAlreadyActive = (player:GetAttribute(ACTIVE_FLAG_ATTR) == true) or (existingOverlay ~= nil)

if wasAlreadyActive then
	player:SetAttribute(ACTIVE_FLAG_ATTR, false)
	if existingOverlay then
		existingOverlay:Destroy()
	end
	return
end

player:SetAttribute(ACTIVE_FLAG_ATTR, true)

local screenGui = Instance.new("ScreenGui")
screenGui.Name = GUI_NAME
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder = MAX_DISPLAY_ORDER
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local parentOk = pcall(function()
	screenGui.Parent = guiParent
end)
if not parentOk or not screenGui.Parent then
	screenGui.Parent = playerGui
end

screenGui.Destroying:Connect(function()
	player:SetAttribute(ACTIVE_FLAG_ATTR, false)
end)

local viewport = Instance.new("ViewportFrame")
viewport.Name = "SkinOnlyViewport"
viewport.Size = UDim2.new(0, 270, 0, 320)
viewport.Position = UDim2.new(1, -290, 0.72, -160)
viewport.BackgroundTransparency = 1
viewport.BorderSizePixel = 0
viewport.Active = false
viewport.ZIndex = 100
viewport.Ambient = Color3.fromRGB(220, 228, 240)
viewport.LightColor = Color3.fromRGB(255, 255, 255)
viewport.LightDirection = Vector3.new(-1, -1, -1)
viewport.Parent = screenGui

local dragHitbox = Instance.new("TextButton")
dragHitbox.Name = "DragHitbox"
dragHitbox.AnchorPoint = Vector2.new(0.5, 0.5)
dragHitbox.Position = UDim2.new(0.5, 0, 0.52, 0)
dragHitbox.Size = UDim2.new(0.45, 0, 0.56, 0)
dragHitbox.BackgroundTransparency = 1
dragHitbox.BorderSizePixel = 0
dragHitbox.Text = ""
dragHitbox.AutoButtonColor = false
dragHitbox.Active = true
dragHitbox.ZIndex = 105
dragHitbox.Parent = viewport

local worldModel = Instance.new("WorldModel")
worldModel.Parent = viewport

local vpCamera = Instance.new("Camera")
vpCamera.FieldOfView = 38
viewport.CurrentCamera = vpCamera
vpCamera.Parent = viewport

local clonedModel = nil
local clonedHumanoid = nil
local currentTrack = nil
local isDancingActive = true
local cameraDistance = 13.0
local MIN_CAMERA_DISTANCE = 6.5
local MAX_CAMERA_DISTANCE = 28.0
local cameraTargetOffset = Vector3.new(0, 0.4, 0)
local rng = Random.new()
local lastEmoteId = nil
local descriptionCache = {}
local cameraDirty = true
local buildToken = 0

local targetUserId = nil
local targetDisplayName = nil
local preferredRigType = nil

local currentYawDeg = 0
local targetYawDeg = 0
local currentPitchDeg = 0
local targetPitchDeg = 0
local currentRollDeg = 0
local targetRollDeg = 0
local MIN_ANGLE_DEG = 5
local MAX_ANGLE_DEG = 15

local activeTouches = {}
local activeTouchCount = 0
local primaryTouchInput = nil
local isDraggingUI = false
local hasMovedDuringDrag = false
local dragStartPos = Vector2.zero
local startGuiPos = UDim2.new()
local CLICK_THRESHOLD_PX = 7

local pinchStartDist = nil
local pinchStartCamDist = nil
local pinchStartAngleRad = nil
local pinchStartRollDeg = nil

local function getTwoTouchMetrics()
	local firstPos, secondPos = nil, nil
	for _, pos in pairs(activeTouches) do
		if not firstPos then
			firstPos = pos
		elseif not secondPos then
			secondPos = pos
			break
		end
	end
	if not firstPos or not secondPos then
		return nil, nil
	end
	local diff = secondPos - firstPos
	return diff.Magnitude, math.atan2(diff.Y, diff.X)
end

local function pickPrimaryTouch()
	for inp, pos in pairs(activeTouches) do
		primaryTouchInput = inp
		dragStartPos = pos
		startGuiPos = viewport.Position
		hasMovedDuringDrag = false
		return
	end
	primaryTouchInput = nil
end

local R15_EMOTE_IDS = {
	"rbxassetid://507771019",
	"rbxassetid://507776043",
	"rbxassetid://507777268",
	"rbxassetid://507770239",
	"rbxassetid://507770453",
	"rbxassetid://507770818",
	"rbxassetid://507770677",
}

local R6_EMOTE_IDS = {
	"rbxassetid://182435998",
	"rbxassetid://182436842",
	"rbxassetid://182436935",
	"rbxassetid://128777973",
	"rbxassetid://128853357",
	"rbxassetid://129423131",
	"rbxassetid://129423030",
}

local function getRigType(rigModel, humanoid)
	if humanoid and humanoid.RigType == Enum.HumanoidRigType.R6 then
		return Enum.HumanoidRigType.R6
	end
	if rigModel and rigModel:FindFirstChild("Torso") and not rigModel:FindFirstChild("UpperTorso") then
		return Enum.HumanoidRigType.R6
	end
	return Enum.HumanoidRigType.R15
end

local function stopDanceAnimation()
	if currentTrack then
		currentTrack:Stop(0.12)
		currentTrack:Destroy()
		currentTrack = nil
	end
end

local function collectEmoteList(rigType, sourceChar)
	local list = {}
	local animateScript = sourceChar and sourceChar:FindFirstChild("Animate")

	if animateScript then
		local folderNames = { "dance", "dance2", "dance3", "wave", "point", "laugh", "cheer" }
		for _, name in ipairs(folderNames) do
			local folder = animateScript:FindFirstChild(name)
			if folder then
				for _, child in ipairs(folder:GetChildren()) do
					if child:IsA("Animation") and child.AnimationId ~= "" then
						table.insert(list, child.AnimationId)
					end
				end
			end
		end
	end

	if #list > 0 then
		return list
	end

	if rigType == Enum.HumanoidRigType.R6 then
		return R6_EMOTE_IDS
	end
	return R15_EMOTE_IDS
end

local function pickRandomEmoteId(emoteList)
	if #emoteList == 0 then
		return nil
	end
	if #emoteList == 1 then
		return emoteList[1]
	end

	local chosen = emoteList[rng:NextInteger(1, #emoteList)]
	if chosen == lastEmoteId then
		local filtered = {}
		for _, id in ipairs(emoteList) do
			if id ~= lastEmoteId then
				table.insert(filtered, id)
			end
		end
		if #filtered > 0 then
			chosen = filtered[rng:NextInteger(1, #filtered)]
		end
	end

	lastEmoteId = chosen
	return chosen
end

local function playRandomEmote(rigModel, humanoid, sourceChar)
	if not rigModel or not humanoid then
		return
	end

	stopDanceAnimation()

	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end

	local rigType = getRigType(rigModel, humanoid)
	local emoteList = collectEmoteList(rigType, sourceChar)
	local selectedId = pickRandomEmoteId(emoteList)
	if not selectedId then
		return
	end

	local anim = Instance.new("Animation")
	anim.AnimationId = selectedId

	local ok, track = pcall(function()
		return animator:LoadAnimation(anim)
	end)

	if ok and track then
		track.Looped = true
		track.Priority = Enum.AnimationPriority.Action
		track:Play(0.12)
		currentTrack = track
	end
end

local function toggleDanceState()
	if not clonedModel or not clonedHumanoid then
		return
	end

	if isDancingActive then
		isDancingActive = false
		stopDanceAnimation()
	else
		isDancingActive = true
		playRandomEmote(clonedModel, clonedHumanoid, player.Character)
	end
end

local function updateCamera()
	if not clonedModel then
		return
	end

	local pivot = clonedModel:GetPivot()
	local targetPos = pivot.Position + cameraTargetOffset
	local frontOffset = (pivot.LookVector * cameraDistance) + Vector3.new(0, 0.5, 0)
	local camPos = targetPos + frontOffset

	local yawRot = CFrame.Angles(0, math.rad(-currentYawDeg), 0)
	local offsetAfterYaw = yawRot * (camPos - targetPos)
	local rightAxis = offsetAfterYaw:Cross(Vector3.yAxis)
	if rightAxis.Magnitude < 1e-4 then
		rightAxis = Vector3.xAxis
	else
		rightAxis = rightAxis.Unit
	end

	local pitchRot = CFrame.fromAxisAngle(rightAxis, math.rad(-currentPitchDeg))
	local rotatedCamPos = targetPos + (pitchRot * offsetAfterYaw)

	local lookCf = CFrame.lookAt(rotatedCamPos, targetPos)
	vpCamera.CFrame = lookCf * CFrame.Angles(0, 0, math.rad(currentRollDeg))
end

local function sanitizeRigClone(rigModel)
	for _, desc in ipairs(rigModel:GetDescendants()) do
		if desc:IsA("LuaSourceContainer")
			or desc:IsA("Sound")
			or desc:IsA("ParticleEmitter")
			or desc:IsA("Trail")
			or desc:IsA("Beam")
			or desc:IsA("BillboardGui")
			or desc:IsA("SurfaceGui")
		then
			desc:Destroy()
		elseif desc:IsA("BasePart") then
			desc.Anchored = false
			desc.CanCollide = false
			desc.Massless = true
		end
	end

	local root = rigModel:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.Anchored = true
	end

	local hum = rigModel:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	end
end

local function getCachedDescription(activeUserId)
	if descriptionCache[activeUserId] then
		return true, descriptionCache[activeUserId]
	end
	local descOk, desc = pcall(function()
		return Players:GetHumanoidDescriptionFromUserId(activeUserId)
	end)
	if descOk and desc then
		descriptionCache[activeUserId] = desc
		return true, desc
	end
	return false, nil
end

local function createRigFromUserIdAndRigType(activeUserId, targetRigType, targetPlayer)
	local chosenRig = targetRigType or Enum.HumanoidRigType.R15

	-- Thử tạo trực tiếp bằng CreateHumanoidModelFromUserId nếu có
	if typeof(Players.CreateHumanoidModelFromUserId) == "function" then
		local directOk, directRig = pcall(function()
			return Players:CreateHumanoidModelFromUserId(activeUserId, chosenRig)
		end)
		if directOk and directRig then
			return directRig
		end
	end

	-- Thử dùng HumanoidDescription (có cache)
	local descOk, desc = getCachedDescription(activeUserId)
	if descOk and desc then
		local rigOk, createdRig = pcall(function()
			return Players:CreateHumanoidModelFromDescription(desc, chosenRig)
		end)
		if rigOk and createdRig then
			return createdRig
		end
	end

	-- Dự phòng clone Character hiện có nếu cùng kiểu rig hoặc không ép rig
	if targetPlayer and targetPlayer.Character then
		local srcHum = targetPlayer.Character:FindFirstChildOfClass("Humanoid")
		local srcRig = getRigType(targetPlayer.Character, srcHum)
		if not targetRigType or targetRigType == srcRig then
			targetPlayer.Character.Archivable = true
			local okClone, cloned = pcall(function()
				return targetPlayer.Character:Clone()
			end)
			targetPlayer.Character.Archivable = false
			if okClone and cloned then
				return cloned
			end
		end
	end

	return nil
end

local function buildCharacterModel(userId, fallbackName, forcedRigType)
	buildToken += 1
	local myToken = buildToken

	local rigToUse = nil
	local animSourceChar = player.Character
	local activeUserId = userId or player.UserId
	local targetPlayer = userId and Players:GetPlayerByUserId(userId) or player

	if targetPlayer and targetPlayer.Character then
		animSourceChar = targetPlayer.Character
	end

	if not userId and not forcedRigType and player.Character then
		local sourceChar = player.Character
		local rootPart = sourceChar:FindFirstChild("HumanoidRootPart")
			or sourceChar:FindFirstChild("Torso")
			or sourceChar:FindFirstChild("UpperTorso")
		if rootPart then
			sourceChar.Archivable = true
			local okClone, cloned = pcall(function()
				return sourceChar:Clone()
			end)
			sourceChar.Archivable = false
			if okClone and cloned then
				rigToUse = cloned
			end
		end
	end

	if not rigToUse then
		rigToUse = createRigFromUserIdAndRigType(activeUserId, forcedRigType, targetPlayer)
	end

	if myToken ~= buildToken then
		if rigToUse then
			rigToUse:Destroy()
		end
		return
	end

	if not rigToUse then
		return
	end

	if clonedModel then
		clonedModel:Destroy()
		clonedModel = nil
		clonedHumanoid = nil
	end
	currentTrack = nil

	rigToUse.Name = fallbackName or "FloatingSkin3D"
	sanitizeRigClone(rigToUse)

	local hum = rigToUse:FindFirstChildOfClass("Humanoid")
	rigToUse:PivotTo(CFrame.new(0, 0, 0) * CFrame.Angles(0, math.rad(180), 0))
	rigToUse.Parent = worldModel
	clonedModel = rigToUse
	clonedHumanoid = hum

	local cfBox, extSize = rigToUse:GetBoundingBox()
	local boxCenterLocal = cfBox.Position - rigToUse:GetPivot().Position
	cameraTargetOffset = Vector3.new(0, boxCenterLocal.Y, 0)

	local fovRad = math.rad(vpCamera.FieldOfView)
	local halfTan = math.tan(fovRad * 0.5)
	local safeX = math.max(extSize.X, 1)
	local safeY = math.max(extSize.Y, 2)
	local safeZ = math.max(extSize.Z, 1)
	local requiredDistY = (safeY * 0.78) / halfTan
	local requiredDistX = (safeX * 0.78) / (halfTan * (270 / 320))
	cameraDistance = math.clamp(math.max(requiredDistY, requiredDistX, safeZ * 1.6) + 2.8, 9.5, 28)

	cameraDirty = true
	updateCamera()
	if isDancingActive then
		playRandomEmote(rigToUse, hum, animSourceChar)
	end
end

local function resolveUserIdByUsername(rawName)
	local cleaned = string.gsub(rawName, "^@", "")
	cleaned = string.match(cleaned, "^%s*(.-)%s*$") or ""
	if cleaned == "" then
		return nil, nil
	end

	local lowerName = string.lower(cleaned)
	for _, plr in ipairs(Players:GetPlayers()) do
		if string.lower(plr.Name) == lowerName or string.lower(plr.DisplayName) == lowerName then
			return plr.UserId, plr.Name
		end
	end

	local ok, uid = pcall(function()
		return Players:GetUserIdFromNameAsync(cleaned)
	end)
	if ok and uid then
		return uid, cleaned
	end
	return nil, nil
end

local function parseRigToken(token)
	if not token then
		return nil
	end
	local lower = string.lower(token)
	if lower == "r6" or lower == "6" then
		return Enum.HumanoidRigType.R6
	elseif lower == "r15" or lower == "15" then
		return Enum.HumanoidRigType.R15
	end
	return nil
end

local lastProcessedCmd = ""
local lastProcessedClock = 0

local function handleChatCommand(messageText)
	if typeof(messageText) ~= "string" then
		return
	end

	local trimmedMsg = string.match(messageText, "^%s*(.-)%s*$") or ""
	if trimmedMsg == "" then
		return
	end

	-- Chống xử lý trùng khi cả TextChatService và Chatted cùng bắn trong thời gian rất ngắn
	local now = os.clock()
	if trimmedMsg == lastProcessedCmd and (now - lastProcessedClock) < 0.15 then
		return
	end
	lastProcessedCmd = trimmedMsg
	lastProcessedClock = now

	local lowerMsg = string.lower(trimmedMsg)

	local standaloneRig = string.match(lowerMsg, "^/e%s+(r6)%s*$")
		or string.match(lowerMsg, "^/e%s+(6)%s*$")
		or string.match(lowerMsg, "^/e%s+(r15)%s*$")
		or string.match(lowerMsg, "^/e%s+(15)%s*$")
		or string.match(lowerMsg, "^(r6)%s*$")
		or string.match(lowerMsg, "^(r15)%s*$")

	if standaloneRig then
		local newRig = parseRigToken(standaloneRig)
		if newRig then
			preferredRigType = newRig
			task.spawn(function()
				buildCharacterModel(targetUserId, targetDisplayName or "FloatingSkin3D", preferredRigType)
			end)
		end
		return
	end

	-- Giữ nguyên chữ hoa/thường của username trong restArg, chỉ khớp suffix rig không phân biệt hoa/thường
	local restArg = string.match(trimmedMsg, "^/[eE]%s+[pP][lL][aA][yY][eE][rR]%s+(.+)$")
	if not restArg then
		return
	end

	local usernamePart = restArg
	local rigPart = nil

	local maybeUser, maybeRig = string.match(restArg, "^(.-)%s+([rR]6)%s*$")
		or string.match(restArg, "^(.-)%s+(6)%s*$")
		or string.match(restArg, "^(.-)%s+([rR]15)%s*$")
		or string.match(restArg, "^(.-)%s+(15)%s*$")

	if maybeUser and maybeRig then
		usernamePart = maybeUser
		rigPart = parseRigToken(maybeRig)
	end

	local cleanUser = string.match(usernamePart, "^%s*(.-)%s*$") or ""
	local lowerUser = string.lower(cleanUser)

	if rigPart then
		preferredRigType = rigPart
	end

	if lowerUser == "me" or lowerUser == "self" or lowerUser == "reset" then
		targetUserId = nil
		targetDisplayName = nil
		preferredRigType = nil
		task.spawn(function()
			buildCharacterModel(nil, "FloatingSkin3D", nil)
		end)
		return
	end

	task.spawn(function()
		local uid, resolvedName = resolveUserIdByUsername(cleanUser)
		if uid then
			targetUserId = uid
			targetDisplayName = resolvedName
			buildCharacterModel(uid, "MorphedSkin_" .. tostring(uid), preferredRigType)
		end
	end)
end

pcall(function()
	TextChatService.SendingMessage:Connect(function(textChatMessage)
		if textChatMessage and textChatMessage.Text then
			handleChatCommand(textChatMessage.Text)
		end
	end)
end)

pcall(function()
	TextChatService.MessageReceived:Connect(function(textChatMessage)
		if textChatMessage and textChatMessage.TextSource and textChatMessage.TextSource.UserId == player.UserId then
			handleChatCommand(textChatMessage.Text)
		end
	end)
end)

pcall(function()
	local legacyEvents = game:GetService("ReplicatedStorage"):FindFirstChild("DefaultChatSystemChatEvents")
	if legacyEvents then
		local sayMsg = legacyEvents:FindFirstChild("SayMessageRequest")
		if sayMsg and sayMsg:IsA("RemoteEvent") then
			sayMsg.OnClientEvent:Connect(function(plr, msg)
				if plr == player then
					handleChatCommand(msg)
				end
			end)
		end
	end
end)

player.Chatted:Connect(function(msg)
	handleChatCommand(msg)
end)

local function syncMultiTouchState()
	if activeTouchCount >= 2 then
		hasMovedDuringDrag = true
		local dist, ang = getTwoTouchMetrics()
		if dist and ang and not pinchStartDist then
			pinchStartDist = dist
			pinchStartCamDist = cameraDistance
			pinchStartAngleRad = ang
			pinchStartRollDeg = targetRollDeg
		end
	else
		pinchStartDist = nil
		pinchStartCamDist = nil
		pinchStartAngleRad = nil
		pinchStartRollDeg = nil
		if activeTouchCount == 1 and not primaryTouchInput then
			pickPrimaryTouch()
		end
	end
end

dragHitbox.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		local pos = Vector2.new(input.Position.X, input.Position.Y)
		isDraggingUI = true
		cameraDirty = true

		if input.UserInputType == Enum.UserInputType.Touch then
			if not activeTouches[input] then
				activeTouchCount += 1
			end
			activeTouches[input] = pos
			if not primaryTouchInput then
				primaryTouchInput = input
				dragStartPos = pos
				startGuiPos = viewport.Position
				hasMovedDuringDrag = false
			end
			syncMultiTouchState()
		else
			dragStartPos = pos
			startGuiPos = viewport.Position
			hasMovedDuringDrag = false
		end
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if not isDraggingUI then
		return
	end

	local pos = Vector2.new(input.Position.X, input.Position.Y)

	if input.UserInputType == Enum.UserInputType.Touch then
		if not activeTouches[input] then
			return
		end
		activeTouches[input] = pos

		if activeTouchCount >= 2 then
			hasMovedDuringDrag = true
			local dist, ang = getTwoTouchMetrics()
			if dist and ang and pinchStartDist and pinchStartDist > 4 then
				local scaleFactor = pinchStartDist / dist
				cameraDistance = math.clamp(pinchStartCamDist * scaleFactor, MIN_CAMERA_DISTANCE, MAX_CAMERA_DISTANCE)
				local deltaAngleDeg = math.deg(ang - pinchStartAngleRad)
				targetRollDeg = math.clamp((pinchStartRollDeg or 0) + deltaAngleDeg, -MAX_ANGLE_DEG, MAX_ANGLE_DEG)
				cameraDirty = true
			end
			return
		end

		if input ~= primaryTouchInput then
			return
		end
	elseif input.UserInputType ~= Enum.UserInputType.MouseMovement then
		return
	end

	local delta = pos - dragStartPos
	if not hasMovedDuringDrag then
		if delta.Magnitude >= CLICK_THRESHOLD_PX then
			hasMovedDuringDrag = true
		else
			return
		end
	end

	viewport.Position = UDim2.new(
		startGuiPos.X.Scale,
		startGuiPos.X.Offset + delta.X,
		startGuiPos.Y.Scale,
		startGuiPos.Y.Offset + delta.Y
	)

	local absX = math.abs(delta.X)
	local absY = math.abs(delta.Y)

	local pullRatioX = math.clamp(absX / 80, 0, 1)
	local magYaw = MIN_ANGLE_DEG + (MAX_ANGLE_DEG - MIN_ANGLE_DEG) * pullRatioX
	if absX < 4 then
		targetYawDeg = MIN_ANGLE_DEG
	else
		local signX = (delta.X >= 0) and 1 or -1
		targetYawDeg = signX * magYaw
	end

	if absY < 4 then
		targetPitchDeg = 0
	else
		local pullRatioY = math.clamp(absY / 80, 0, 1)
		local magPitch = MIN_ANGLE_DEG + (MAX_ANGLE_DEG - MIN_ANGLE_DEG) * pullRatioY
		local signY = (delta.Y >= 0) and 1 or -1
		targetPitchDeg = signY * magPitch
	end

	local diagMagnitude = math.sqrt(delta.X * delta.X + delta.Y * delta.Y)
	local isDiagonal = (absX >= 8) and (absY >= 8)
	if isDiagonal then
		local diagRatio = math.clamp((diagMagnitude - 12) / 90, 0, 1)
		local magRoll = MIN_ANGLE_DEG + (MAX_ANGLE_DEG - MIN_ANGLE_DEG) * diagRatio
		local crossSign = (delta.X * delta.Y >= 0) and -1 or 1
		targetRollDeg = crossSign * magRoll
	else
		targetRollDeg = 0
	end

	cameraDirty = true
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch then
		if activeTouches[input] then
			activeTouches[input] = nil
			activeTouchCount = math.max(0, activeTouchCount - 1)
		end

		if input == primaryTouchInput then
			primaryTouchInput = nil
			if activeTouchCount > 0 then
				pickPrimaryTouch()
				syncMultiTouchState()
				return
			end
		else
			syncMultiTouchState()
			return
		end

		if isDraggingUI then
			local wasClick = not hasMovedDuringDrag
			isDraggingUI = false
			hasMovedDuringDrag = false
			targetYawDeg = 0
			targetPitchDeg = 0
			targetRollDeg = 0
			cameraDirty = true

			if wasClick then
				toggleDanceState()
			end
		end
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		if isDraggingUI then
			local wasClick = not hasMovedDuringDrag
			isDraggingUI = false
			hasMovedDuringDrag = false
			targetYawDeg = 0
			targetPitchDeg = 0
			targetRollDeg = 0
			cameraDirty = true

			if wasClick then
				toggleDanceState()
			end
		end
	end
end)

RunService.RenderStepped:Connect(function(dt)
	if not cameraDirty then
		return
	end

	local lerpSpeed = isDraggingUI and 14 or 10
	local alpha = math.clamp(dt * lerpSpeed, 0, 1)

	local diffYaw = targetYawDeg - currentYawDeg
	local diffPitch = targetPitchDeg - currentPitchDeg
	local diffRoll = targetRollDeg - currentRollDeg

	if math.abs(diffYaw) <= 0.01 and math.abs(diffPitch) <= 0.01 and math.abs(diffRoll) <= 0.01 and not isDraggingUI then
		currentYawDeg = targetYawDeg
		currentPitchDeg = targetPitchDeg
		currentRollDeg = targetRollDeg
		updateCamera()
		cameraDirty = false
		return
	end

	currentYawDeg = currentYawDeg + diffYaw * alpha
	currentPitchDeg = currentPitchDeg + diffPitch * alpha
	currentRollDeg = currentRollDeg + diffRoll * alpha
	updateCamera()
end)

player.CharacterAdded:Connect(function(newChar)
	newChar:WaitForChild("HumanoidRootPart")
	task.wait(0.3)
	buildCharacterModel(targetUserId, targetDisplayName or "FloatingSkin3D", preferredRigType)
end)

buildCharacterModel(nil, "FloatingSkin3D", preferredRigType)