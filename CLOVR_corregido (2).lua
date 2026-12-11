--[[
 CLOVR - FE VR (R6/R15) - versión corregida para celular
 Créditos originales: 0866, Abacaxl, re-release discord.gg/dogpower (deja estos créditos)

 CORRECCIONES
 1) Levitación en 3ra persona: en modo no-VR la cabeza virtual se pegaba a la
    posición de la CÁMARA (que en 3ra persona está arriba y atrás), así que el
    cuerpo colgaba de ahí. Ahora la cabeza usa la posición del cuerpo virtual y
    solo copia la ROTACIÓN de la cámara.
 2) Cámara que tiembla: la cámara seguía al cuerpo virtual (sin retraso) mientras
    que tu personaje visible va con retraso de físicas. Ahora la cámara sigue a tu
    cabeza visible con suavizado.
 3) Accesorios: cada accesorio se suelda por attachments al cuerpo falso (antes
    quedaba soldado a la cabeza real, creando un ciclo), sin colisión, sin masa,
    y se ocultan solo en 1ra persona. Accesorios con el mismo nombre ya no se pisan.
 4) El código de sincronización ya no depende del HUD de viewport.
 5) El humanoide del cuerpo falso ya no pelea contra las físicas.
]]

--// AJUSTES ---------------------------------------------------------------
local bodyTransparency = 0              -- transparencia de tu cuerpo (0 - 1)
local bodyVelocity = {-17.7, 0, -17.7}  -- velocidad de las partes del cuerpo
local hatVelocity  = {-17.7, 0, -17.7}  -- velocidad de los accesorios

local StudsOffset = 0                   -- altura de la cámara/cabeza (negativo = más bajo)
local HeightOffset = 0                  -- sube/baja el cuerpo (si aún levita, prueba -0.5)
local CameraSmooth = 25                 -- 10 = muy suave, 60 = rígido
local CameraHeight = 0.3                -- altura de la cámara sobre el centro de la cabeza
local FirstPersonDistance = 1.5         -- distancia para considerar 1ra persona
local AlignResponsiveness = 40          -- fuerza con que el cuerpo falso sigue al virtual
local AutoRespawn = false               -- true = reinicia tu personaje si muere el virtual (NO recomendado)
local UsePermadeath = true              -- true = permadeath (~6 s de espera); evita que reaparezcas en el spawn
local CameraMode = "smooth"             -- "smooth" = cámara estabilizada | "original" = cuerpo virtual | "none" = no toca tu cámara
local AutoRun = false                   -- volver a ejecutar al reaparecer
local MobileButtons = true              -- botones para apuntar los brazos en celular

local LimbOffset = CFrame.Angles(math.rad(90), 0, 0)
local FootPlacementSettings = {
	RightOffset = Vector3.new(.5, 0, 0),
	LeftOffset = Vector3.new(-.5, 0, 0)
}
--//---------------------------------------------------------------------

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local CoreGui = game:GetService("CoreGui")
local Client = Players.LocalPlayer

local function notify(t)
	pcall(function()
		StarterGui:SetCore("SendNotification", {Title = "CLOVR", Text = tostring(t), Duration = 6})
	end)
end

-- limpieza de ejecuciones anteriores
local env = (typeof(getgenv) == "function") and getgenv() or _G
if env.CLOVR_CLEAN then pcall(env.CLOVR_CLEAN) end
local cleanups = {}
local function track(x)
	table.insert(cleanups, x)
	return x
end
local alive = true
env.CLOVR_CLEAN = function()
	alive = false
	for _, c in ipairs(cleanups) do
		pcall(function()
			if typeof(c) == "RBXScriptConnection" then
				c:Disconnect()
			elseif typeof(c) == "Instance" then
				c:Destroy()
			elseif typeof(c) == "function" then
				c()
			end
		end)
	end
end

local function guiParent()
	if typeof(gethui) == "function" then
		local ok, h = pcall(gethui)
		if ok and h then return h end
	end
	local ok = pcall(function() return CoreGui.Name end)
	if ok then return CoreGui end
	return Client:WaitForChild("PlayerGui")
end

-- decoy para el truco de permadeath / respawn
local function Decoy()
	local prt = Instance.new("Model")
	local z1 = Instance.new("Part")
	z1.Name = "Torso"; z1.CanCollide = false; z1.Anchored = true; z1.Parent = prt
	local z2 = Instance.new("Part")
	z2.Name = "Head"; z2.CanCollide = false; z2.Anchored = true; z2.Parent = prt
	local z3 = Instance.new("Humanoid")
	z3.Name = "Humanoid"; z3.Parent = prt
	prt.Parent = workspace
	z1.Position = Vector3.new(0, 9999, 0)
	z2.Position = Vector3.new(0, 9991, 0)
	return prt
end

local function Permadeath()
	local ch = Client.Character
	local prt = Decoy()
	Client.Character = prt
	task.wait(Players.RespawnTime / 2)
	warn("50%")
	Client.Character = ch
	task.wait(Players.RespawnTime / 2 + 0.5)
	warn("100%")
	prt:Destroy()
end

local function Respawn()
	local ch = Client.Character
	local prt = Decoy()
	Client.Character = prt
	task.wait(Players.RespawnTime)
	Client.Character = ch
	prt:Destroy()
end

local function main()
	notify("Cargando... espera unos 8 segundos")

	local character1 = Client.Character or Client.CharacterAdded:Wait()
	local humanoid1 = character1:WaitForChild("Humanoid")
	local hrp = character1:WaitForChild("HumanoidRootPart")
	local isR6 = (humanoid1.RigType == Enum.HumanoidRigType.R6)
	local Camera = workspace.CurrentCamera
	local Mouse = Client:GetMouse()

	for _, v in ipairs(character1:GetChildren()) do
		if v:IsA("LocalScript") then v:Destroy() end
	end

	----------------------------------------------------------------
	-- CUERPO FALSO (R6)
	----------------------------------------------------------------
	local reanimFolder = Instance.new("Folder")
	reanimFolder.Name = "FakeCharacter"
	reanimFolder.Parent = character1
	local reanimation = Instance.new("Model")
	reanimation.Name = "Reanimation"
	reanimation.Parent = reanimFolder

	local function newPart(name, size)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Transparency = 1
		p.CanCollide = false
		p.CFrame = hrp.CFrame
		p.Parent = reanimation
		return p
	end

	local cHead = newPart("Head", Vector3.new(2, 1, 1))
	local cTorso = newPart("Torso", Vector3.new(2, 2, 1))
	local cLArm = newPart("Left Arm", Vector3.new(1, 2, 1))
	local cRArm = newPart("Right Arm", Vector3.new(1, 2, 1))
	local cLLeg = newPart("Left Leg", Vector3.new(1, 2, 1))
	local cRLeg = newPart("Right Leg", Vector3.new(1, 2, 1))
	local cHRP = newPart("HumanoidRootPart", Vector3.new(2, 2, 1))

	local function newMotor(name, parent, p0, p1, c0, c1)
		local m = Instance.new("Motor6D")
		m.Name = name
		m.Part0 = p0
		m.Part1 = p1
		m.C0 = c0
		m.C1 = c1
		m.Parent = parent
	end

	newMotor("Right Shoulder", cTorso, cTorso, cRArm,
		CFrame.new(1, 0.5, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0),
		CFrame.new(-0.5, 0.5, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0))
	newMotor("Left Shoulder", cTorso, cTorso, cLArm,
		CFrame.new(-1, 0.5, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0),
		CFrame.new(0.5, 0.5, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0))
	newMotor("Right Hip", cTorso, cTorso, cRLeg,
		CFrame.new(1, -1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0),
		CFrame.new(0.5, 1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0))
	newMotor("Left Hip", cTorso, cTorso, cLLeg,
		CFrame.new(-1, -1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0),
		CFrame.new(-0.5, 1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0))
	newMotor("Neck", cTorso, cTorso, cHead,
		CFrame.new(0, 1, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0),
		CFrame.new(0, -0.5, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0))
	newMotor("RootJoint", cHRP, cHRP, cTorso,
		CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0),
		CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0))

	-- el humanoide falso no debe pelear contra las físicas (causa de levitación)
	local cHumanoid = Instance.new("Humanoid")
	cHumanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	pcall(function() cHumanoid.RequiresNeck = false end)
	pcall(function() cHumanoid.BreakJointsOnDeath = false end)
	pcall(function() cHumanoid.EvaluateStateMachine = false end)
	cHumanoid.PlatformStand = true
	cHumanoid.Parent = reanimation
	pcall(function() cHumanoid:ChangeState(Enum.HumanoidStateType.Physics) end)

	local headMesh = Instance.new("SpecialMesh")
	headMesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	headMesh.Parent = cHead

	local function CreateAttachment(parent, position, name)
		local a = Instance.new("Attachment")
		a.Name = name
		a.Position = position
		a.Parent = parent
	end

	CreateAttachment(cHead, Vector3.new(0, 0.6, 0), "HairAttachment")
	CreateAttachment(cHead, Vector3.new(0, 0.6, 0), "HatAttachment")
	CreateAttachment(cHead, Vector3.new(0, 0, -0.6), "FaceFrontAttachment")
	CreateAttachment(cHead, Vector3.new(0, 0, 0), "FaceCenterAttachment")
	CreateAttachment(cTorso, Vector3.new(0, 1, 0), "NeckAttachment")
	CreateAttachment(cTorso, Vector3.new(0, 0, -0.5), "BodyFrontAttachment")
	CreateAttachment(cTorso, Vector3.new(0, 0, 0.5), "BodyBackAttachment")
	CreateAttachment(cTorso, Vector3.new(-1, 1, 0), "LeftCollarAttachment")
	CreateAttachment(cTorso, Vector3.new(1, 1, 0), "RightCollarAttachment")
	CreateAttachment(cTorso, Vector3.new(0, -1, -0.5), "WaistFrontAttachment")
	CreateAttachment(cTorso, Vector3.new(0, -1, 0), "WaistCenterAttachment")
	CreateAttachment(cTorso, Vector3.new(0, -1, 0.5), "WaistBackAttachment")
	CreateAttachment(cLArm, Vector3.new(0, 1, 0), "LeftShoulderAttachment")
	CreateAttachment(cLArm, Vector3.new(0, -1, 0), "LeftGripAttachment")
	CreateAttachment(cRArm, Vector3.new(0, 1, 0), "RightShoulderAttachment")
	CreateAttachment(cRArm, Vector3.new(0, -1, 0), "RightGripAttachment")
	CreateAttachment(cLLeg, Vector3.new(0, -1, 0), "LeftFootAttachment")
	CreateAttachment(cRLeg, Vector3.new(0, -1, 0), "RightFootAttachment")
	CreateAttachment(cHRP, Vector3.new(0, 0, 0), "RootAttachment")

	----------------------------------------------------------------
	-- ACCESORIOS (clones soldados al cuerpo falso)
	----------------------------------------------------------------
	local bodyParts = {cHead, cTorso, cLArm, cRArm, cLLeg, cRLeg, cHRP}
	local function findBodyAttachment(name)
		for _, p in ipairs(bodyParts) do
			local a = p:FindFirstChild(name)
			if a and a:IsA("Attachment") then return a, p end
		end
	end

	local accessoryMap = {} -- accesorio real -> clon

	for _, acc in ipairs(character1:GetChildren()) do
		if acc:IsA("Accessory") and acc:FindFirstChild("Handle") then
			local ok, err = pcall(function()
				local realHandle = acc.Handle
				local clone = acc:Clone()
				local ch = clone:FindFirstChild("Handle")
				if not ch then return end

				for _, d in ipairs(clone:GetDescendants()) do
					if d:IsA("Weld") or d:IsA("WeldConstraint") or d:IsA("Motor6D")
						or d:IsA("Script") or d:IsA("LocalScript") then
						d:Destroy()
					end
				end

				local hAtt = ch:FindFirstChildWhichIsA("Attachment")
				local bAtt, bPart
				if hAtt then bAtt, bPart = findBodyAttachment(hAtt.Name) end

				local weld = Instance.new("Weld")
				weld.Name = "AccessoryWeld"
				weld.Part0 = ch
				if bAtt then
					weld.Part1 = bPart
					weld.C0 = hAtt.CFrame
					weld.C1 = bAtt.CFrame
				else
					weld.Part1 = cHead
					local ow = realHandle:FindFirstChild("AccessoryWeld")
					if ow then
						weld.C0 = ow.C0
						weld.C1 = ow.C1
					end
				end
				weld.Parent = ch

				ch.Massless = true
				ch.CanCollide = false
				ch.CanTouch = false
				ch.CanQuery = false
				ch.Transparency = 1
				clone.Parent = reanimation
				accessoryMap[acc] = clone
			end)
			if not ok then warn("Accesorio omitido:", acc.Name, err) end
		end
	end

	cHRP.CFrame = hrp.CFrame

	----------------------------------------------------------------
	-- RIGS VIRTUALES
	----------------------------------------------------------------
	local VirtualRig, VirtualBody
	local okAssets, errAssets = pcall(function()
		VirtualRig = game:GetObjects("rbxassetid://4468539481")[1]
		VirtualBody = game:GetObjects("rbxassetid://4464983829")[1]
	end)
	if not okAssets or not VirtualRig or not VirtualBody then
		error("No se pudieron cargar los modelos de Roblox (GetObjects): " .. tostring(errAssets))
	end

	pcall(function() StarterGui:SetCore("VRLaserPointerMode", 3) end)

	local Anchor = Instance.new("Part")
	Anchor.Anchored = true
	Anchor.Transparency = 1
	Anchor.CanCollide = false
	Anchor.CanQuery = false
	Anchor.CanTouch = false
	Anchor.Parent = workspace
	track(Anchor)

	local CharacterCFrame = hrp.CFrame
	local Point1, Point2 = false, false -- brazo izquierdo / derecho apuntando

	local function GetMotorForLimb(Limb)
		for _, Motor in ipairs(character1:GetDescendants()) do
			if Motor:IsA("Motor6D") and Motor.Part1 == Limb then
				return Motor
			end
		end
	end

	local function CreateAlignment(Limb)
		local Attachment0 = Instance.new("Attachment")
		Attachment0.Parent = Anchor
		local Attachment1 = Instance.new("Attachment")
		Attachment1.Parent = Limb

		local Orientation = Instance.new("AlignOrientation")
		Orientation.Attachment0 = Attachment1
		Orientation.Attachment1 = Attachment0
		Orientation.RigidityEnabled = false
		Orientation.MaxTorque = 20000
		Orientation.Responsiveness = AlignResponsiveness
		Orientation.MaxAngularVelocity = 100
		Orientation.Name = Limb.Name .. "'s AlignRot"
		Orientation.Parent = reanimation["HumanoidRootPart"]

		local Position = Instance.new("AlignPosition")
		Position.Attachment0 = Attachment1
		Position.Attachment1 = Attachment0
		Position.RigidityEnabled = false
		Position.MaxForce = 40000
		Position.Responsiveness = AlignResponsiveness
		Position.MaxVelocity = 100
		Position.Name = Limb.Name .. "'s AlignPos"
		Position.Parent = reanimation["HumanoidRootPart"]

		Limb.Massless = false
		local Motor = GetMotorForLimb(Limb)
		if Motor then Motor:Destroy() end

		return function(CF)
			Attachment0.WorldCFrame = CF
		end
	end

	-- evitar que tu personaje muera y reaparezca en el spawn al quitar las articulaciones
	pcall(function() humanoid1.RequiresNeck = false end)
	pcall(function() humanoid1.BreakJointsOnDeath = false end)
	pcall(function() humanoid1:SetStateEnabled(Enum.HumanoidStateType.Dead, false) end)

	if UsePermadeath then
		Permadeath()
		if not alive then return end
	end

	local MoveHead = CreateAlignment(reanimation["Head"])
	local MoveRightArm = CreateAlignment(reanimation["Right Arm"])
	local MoveLeftArm = CreateAlignment(reanimation["Left Arm"])
	local MoveRightLeg = CreateAlignment(reanimation["Right Leg"])
	local MoveLeftLeg = CreateAlignment(reanimation["Left Leg"])
	local MoveTorso = CreateAlignment(reanimation["Torso"])
	local MoveRoot = CreateAlignment(reanimation["HumanoidRootPart"])

	-- los accesorios clonados siguen a la cabeza falsa por sus soldaduras

	----------------------------------------------------------------
	-- MOVIMIENTO
	----------------------------------------------------------------
	VirtualRig.Name = "VirtualRig"
	VirtualRig.RightFoot.BodyPosition.Position = CharacterCFrame.Position
	VirtualRig.LeftFoot.BodyPosition.Position = CharacterCFrame.Position
	VirtualRig.Parent = workspace
	VirtualRig:SetPrimaryPartCFrame(CharacterCFrame)
	VirtualRig.Humanoid.Health = 0
	VirtualRig:BreakJoints()
	for _, v in ipairs(VirtualRig:GetChildren()) do
		if v:IsA("BasePart") then
			v.CFrame = hrp.CFrame
			v.Transparency = 1
		end
	end
	track(VirtualRig)

	VirtualBody.Parent = workspace
	VirtualBody.Name = "VirtualBody"
	VirtualBody.Humanoid.WalkSpeed = 8
	VirtualBody.Humanoid.CameraOffset = Vector3.new(0, StudsOffset, 0)
	VirtualBody:SetPrimaryPartCFrame(CharacterCFrame)
	for _, Part in ipairs(VirtualBody:GetChildren()) do
		if Part:IsA("BasePart") then Part.Transparency = 1 end
	end
	track(VirtualBody)

	pcall(function() VirtualBody.Humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, AutoRespawn) end)
	track(VirtualBody.Humanoid.Died:Connect(function()
		if AutoRespawn then
			character1:BreakJoints()
			task.spawn(Respawn)
		end
	end))

	-- protección contra el vacío: si caes, vuelves al último suelo seguro
	local lastSafe = CharacterCFrame
	task.spawn(function()
		while alive do
			task.wait(0.25)
			pcall(function()
				local root = VirtualBody.HumanoidRootPart
				if VirtualBody.Humanoid.FloorMaterial ~= Enum.Material.Air then
					lastSafe = root.CFrame
				elseif root.Position.Y < workspace.FallenPartsDestroyHeight + 50 then
					VirtualBody:MoveTo(lastSafe.Position + Vector3.new(0, 3, 0))
					VirtualRig:MoveTo(lastSafe.Position + Vector3.new(0, 3, 0))
				end
			end)
		end
	end)

	humanoid1.WalkSpeed = 0
	pcall(function() humanoid1.JumpPower = 1 end)
	pcall(function() humanoid1.JumpHeight = 0.1 end)

	pcall(function()
		VirtualRig.RightUpperArm.ShoulderConstraint.RigidityEnabled = true
		VirtualRig.LeftUpperArm.ShoulderConstraint.RigidityEnabled = true
	end)

	-- mover el cuerpo virtual con Move() (más estable que MoveTo cada frame)
	track(RunService.Stepped:Connect(function()
		VirtualBody.Humanoid:Move(humanoid1.MoveDirection, false)
	end))

	track(humanoid1.Jumping:Connect(function()
		VirtualBody.Humanoid.Jump = true
	end))
	track(UserInputService.JumpRequest:Connect(function()
		VirtualBody.Humanoid.Jump = true
	end))

	----------------------------------------------------------------
	-- PIES
	----------------------------------------------------------------
	local FootUpdateDebounce = tick()

	local function FloorRay(Part, Distance)
		local Position = Part.CFrame.Position
		local Target = Position - Vector3.new(0, Distance, 0)
		local Line = Ray.new(Position, (Target - Position).Unit * Distance)
		local FloorPart, FloorPosition, FloorNormal =
			workspace:FindPartOnRayWithIgnoreList(Line, {VirtualRig, VirtualBody, character1})
		if FloorPart then
			return FloorPart, FloorPosition, FloorNormal, (FloorPosition - Position).Magnitude
		else
			return nil, Target, Vector3.new(), Distance
		end
	end

	local function Flatten(CF)
		local LX, LZ = CF.LookVector.X, CF.LookVector.Z
		return CFrame.new(CF.Position) * CFrame.Angles(0, math.atan2(LX, LZ), 0)
	end

	local function FootReady(Foot, Target)
		local MaxDist = (humanoid1.MoveDirection.Magnitude > 0) and 0.5 or 1
		local PastThreshold = (Foot.Position - Target.Position).Magnitude > MaxDist
		local PastTick = tick() - FootUpdateDebounce >= 2
		if PastThreshold or PastTick then FootUpdateDebounce = tick() end
		return PastThreshold or PastTick
	end

	local function FootYield()
		local RightFooting = VirtualRig.RightFoot.BodyPosition
		local LeftFooting = VirtualRig.LeftFoot.BodyPosition
		local LowerTorso = VirtualRig.LowerTorso
		local Yield = tick()
		repeat
			RunService.Stepped:Wait()
			if (LowerTorso.Position - RightFooting.Position).Y > 4
				or (LowerTorso.Position - LeftFooting.Position).Y > 4
				or ((LowerTorso.Position - RightFooting.Position) * Vector3.new(1, 0, 1)).Magnitude > 4
				or ((LowerTorso.Position - LeftFooting.Position) * Vector3.new(1, 0, 1)).Magnitude > 4 then
				break
			end
		until tick() - Yield >= .17
	end

	local function UpdateFooting()
		if not VirtualRig:FindFirstChild("LowerTorso") then
			task.wait()
			return
		end
		local _, _, _, Dist = FloorRay(VirtualRig.LowerTorso, 3)
		Dist = math.clamp(Dist, 0, 5)
		local move = humanoid1.MoveDirection * (VirtualBody.Humanoid.WalkSpeed / 8) * 2

		local FootTarget = VirtualRig.LowerTorso.CFrame * CFrame.new(FootPlacementSettings.RightOffset)
			- Vector3.new(0, Dist, 0) + move
		if FootReady(VirtualRig.RightFoot, FootTarget) then
			VirtualRig.RightFoot.BodyPosition.Position = FootTarget.Position
			VirtualRig.RightFoot.BodyGyro.CFrame = Flatten(VirtualRig.LowerTorso.CFrame)
		end
		FootYield()
		FootTarget = VirtualRig.LowerTorso.CFrame * CFrame.new(FootPlacementSettings.LeftOffset)
			- Vector3.new(0, Dist, 0) + move
		if FootReady(VirtualRig.LeftFoot, FootTarget) then
			VirtualRig.LeftFoot.BodyPosition.Position = FootTarget.Position
			VirtualRig.LeftFoot.BodyGyro.CFrame = Flatten(VirtualRig.LowerTorso.CFrame)
		end
	end

	task.spawn(function()
		while alive and character1 and character1.Parent do
			local ok = pcall(function()
				FootYield()
				UpdateFooting()
			end)
			if not ok then task.wait(0.1) end
		end
	end)

	----------------------------------------------------------------
	-- ACTUALIZACIÓN POR FRAME DEL RIG
	----------------------------------------------------------------
	local function SetAim(upper, on)
		local aim = upper:FindFirstChild("Aim")
		if not aim then return end
		if on then
			aim.MaxTorque = Vector3.new(math.huge, math.huge, math.huge)
			aim.CFrame = Camera.CFrame * LimbOffset
		elseif aim.MaxTorque ~= Vector3.new(0, 0, 0) then
			aim.MaxTorque = Vector3.new(0, 0, 0)
		end
	end

	-- CORRECCIÓN LEVITACIÓN: posición de la cabeza = cuerpo virtual, rotación = cámara
	local function GetHeadCFrame()
		local cf = Camera.CFrame
		local rot = cf - cf.Position
		local vh = VirtualBody:FindFirstChild("Head")
		local pos
		if vh then
			pos = vh.Position
		else
			pos = VirtualBody.HumanoidRootPart.Position + Vector3.new(0, 1.5, 0)
		end
		pos = pos + Vector3.new(0, VirtualBody.Humanoid.CameraOffset.Y, 0)
		return CFrame.new(pos) * rot
	end

	local function UpdateRig()
		Camera = workspace.CurrentCamera
		-- torso y piernas
		local torsoCF = VirtualRig.UpperTorso.CFrame * CFrame.new(0, -0.25, 0) + Vector3.new(0, HeightOffset, 0)
		MoveTorso(torsoCF)
		MoveRoot(torsoCF)

		local rightLeg = VirtualRig.RightLowerLeg.CFrame:Lerp(VirtualRig.RightFoot.CFrame, 0.5)
			* CFrame.Angles(0, math.rad(180), 0) + Vector3.new(0, 0.5 + HeightOffset, 0)
		MoveRightLeg(rightLeg)
		local leftLeg = VirtualRig.LeftLowerLeg.CFrame:Lerp(VirtualRig.LeftFoot.CFrame, 0.5)
			* CFrame.Angles(0, math.rad(180), 0) + Vector3.new(0, 0.5 + HeightOffset, 0)
		MoveLeftLeg(leftLeg)

		-- cabeza
		local headCF = GetHeadCFrame()
		MoveHead(headCF)
		VirtualRig.Head.CFrame = headCF

		-- brazos
		MoveRightArm(VirtualRig.RightUpperArm.CFrame:Lerp(VirtualRig.RightLowerArm.CFrame, 0.5))
		SetAim(VirtualRig.RightUpperArm, Point2)
		MoveLeftArm(VirtualRig.LeftUpperArm.CFrame:Lerp(VirtualRig.LeftLowerArm.CFrame, 0.5))
		SetAim(VirtualRig.LeftUpperArm, Point1)

		if VirtualRig.LeftHand.Anchored then
			VirtualRig.RightHand.Anchored = false
			VirtualRig.LeftHand.Anchored = false
		end
	end

	track(RunService.Stepped:Connect(function()
		for _, Part in ipairs(VirtualRig:GetChildren()) do
			if Part:IsA("BasePart") then Part.CanCollide = false end
		end
		for _, Part in ipairs(character1:GetChildren()) do
			if Part:IsA("BasePart") then Part.CanCollide = false end
		end
		hrp.CFrame = VirtualRig.UpperTorso.CFrame
		UpdateRig()
	end))

	----------------------------------------------------------------
	-- ENTRADA (PC + botones de celular)
	----------------------------------------------------------------
	track(UserInputService.InputBegan:Connect(function(Input, Processed)
		if not Processed then
			if Input.KeyCode == Enum.KeyCode.LeftControl then
				TweenService:Create(VirtualBody.Humanoid, TweenInfo.new(1, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out),
					{CameraOffset = Vector3.new(0, StudsOffset - 1.5, 0)}):Play()
			elseif Input.KeyCode == Enum.KeyCode.X then
				task.spawn(Respawn)
			elseif Input.KeyCode == Enum.KeyCode.C then
				VirtualBody:MoveTo(Mouse.Hit.Position)
				VirtualRig:MoveTo(Mouse.Hit.Position)
			end
		end
		if Input.KeyCode == Enum.KeyCode.LeftShift then
			TweenService:Create(VirtualBody.Humanoid, TweenInfo.new(1, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
				{WalkSpeed = 16}):Play()
		end
		if Input.UserInputType == Enum.UserInputType.MouseButton1 then Point1 = true end
		if Input.UserInputType == Enum.UserInputType.MouseButton2 then Point2 = true end
	end))

	track(UserInputService.InputEnded:Connect(function(Input, Processed)
		if not Processed and Input.KeyCode == Enum.KeyCode.LeftControl then
			TweenService:Create(VirtualBody.Humanoid, TweenInfo.new(1, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out),
				{CameraOffset = Vector3.new(0, StudsOffset, 0)}):Play()
		end
		if Input.KeyCode == Enum.KeyCode.LeftShift then
			TweenService:Create(VirtualBody.Humanoid, TweenInfo.new(1, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
				{WalkSpeed = 8}):Play()
		end
		if Input.UserInputType == Enum.UserInputType.MouseButton1 then Point1 = false end
		if Input.UserInputType == Enum.UserInputType.MouseButton2 then Point2 = false end
	end))

	if MobileButtons then
		local gui = Instance.new("ScreenGui")
		gui.Name = "CLOVRGui"
		gui.ResetOnSpawn = false
		gui.DisplayOrder = 999
		gui.Parent = guiParent()
		track(gui)

		local function makeToggle(text, y, setter)
			local b = Instance.new("TextButton")
			b.Size = UDim2.fromScale(0.13, 0.09)
			b.Position = UDim2.fromScale(0.02, y)
			b.Text = text
			b.TextScaled = true
			b.TextColor3 = Color3.new(1, 1, 1)
			b.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
			b.BackgroundTransparency = 0.2
			b.Parent = gui
			Instance.new("UICorner", b)
			local on = false
			b.Activated:Connect(function()
				on = not on
				setter(on)
				b.BackgroundColor3 = on and Color3.fromRGB(40, 140, 60) or Color3.fromRGB(40, 40, 40)
			end)
		end
		makeToggle("Brazo izq", 0.35, function(v) Point1 = v end)
		makeToggle("Brazo der", 0.46, function(v) Point2 = v end)
	end

	----------------------------------------------------------------
	-- SINCRONIZACIÓN DEL CUERPO REAL (ya no depende del HUD)
	----------------------------------------------------------------
	for _, v in ipairs(character1:GetDescendants()) do
		if v:IsA("Motor6D") then v:Destroy() end
	end
	for _, v in ipairs(reanimation:GetChildren()) do
		if v:IsA("BasePart") then v.Anchored = false end
	end

	local bodyVel = Vector3.new(bodyVelocity[1], bodyVelocity[2], bodyVelocity[3])
	local hatVel = Vector3.new(hatVelocity[1], hatVelocity[2], hatVelocity[3])
	local R = reanimation

	track(RunService.Heartbeat:Connect(function()
		for _, v in ipairs(character1:GetChildren()) do
			if v:IsA("BasePart") then
				v.Velocity = bodyVel
				if isR6 then
					local fake = R:FindFirstChild(v.Name)
					if fake then v.CFrame = fake.CFrame end
				else
					local function set(name, fakeName, offset)
						local p = character1:FindFirstChild(name)
						local f = R:FindFirstChild(fakeName)
						if p and f then p.CFrame = f.CFrame * offset end
					end
					if v.Name == "Head" then set("Head", "Head", CFrame.new())
					elseif v.Name == "UpperTorso" then set("UpperTorso", "Torso", CFrame.new(0, 0.185, 0))
					elseif v.Name == "LowerTorso" then set("LowerTorso", "Torso", CFrame.new(0, -0.8, 0))
					elseif v.Name == "HumanoidRootPart" then v.CFrame = cHRP.CFrame
					elseif v.Name == "LeftUpperArm" then set(v.Name, "Left Arm", CFrame.new(0, 0.4, 0))
					elseif v.Name == "LeftLowerArm" then set(v.Name, "Left Arm", CFrame.new(0, -0.19, 0))
					elseif v.Name == "LeftHand" then set(v.Name, "Left Arm", CFrame.new(0, -0.84, 0))
					elseif v.Name == "RightUpperArm" then set(v.Name, "Right Arm", CFrame.new(0, 0.4, 0))
					elseif v.Name == "RightLowerArm" then set(v.Name, "Right Arm", CFrame.new(0, -0.19, 0))
					elseif v.Name == "RightHand" then set(v.Name, "Right Arm", CFrame.new(0, -0.84, 0))
					elseif v.Name == "LeftUpperLeg" then set(v.Name, "Left Leg", CFrame.new(0, 0.55, 0))
					elseif v.Name == "LeftLowerLeg" then set(v.Name, "Left Leg", CFrame.new(0, -0.19, 0))
					elseif v.Name == "LeftFoot" then set(v.Name, "Left Leg", CFrame.new(0, -0.85, 0))
					elseif v.Name == "RightUpperLeg" then set(v.Name, "Right Leg", CFrame.new(0, 0.55, 0))
					elseif v.Name == "RightLowerLeg" then set(v.Name, "Right Leg", CFrame.new(0, -0.19, 0))
					elseif v.Name == "RightFoot" then set(v.Name, "Right Leg", CFrame.new(0, -0.85, 0))
					end
				end
			elseif v:IsA("Accessory") then
				local h = v:FindFirstChild("Handle")
				local clone = accessoryMap[v]
				local fh = clone and clone:FindFirstChild("Handle")
				if h and fh then
					h.Velocity = hatVel
					h.CanCollide = false
					h.Massless = true
					h.CFrame = fh.CFrame
				end
			end
		end
	end))

	track(RunService.Stepped:Connect(function()
		for _, v in ipairs(reanimation:GetDescendants()) do
			if v:IsA("BasePart") then v.CanCollide = false end
		end
	end))

	----------------------------------------------------------------
	-- CÁMARA ESTABLE + VISIBILIDAD (1ra / 3ra persona)
	----------------------------------------------------------------
	local CamAnchor = Instance.new("Part")
	CamAnchor.Name = "CLOVRCamAnchor"
	CamAnchor.Anchored = true
	CamAnchor.CanCollide = false
	CamAnchor.CanQuery = false
	CamAnchor.CanTouch = false
	CamAnchor.Transparency = 1
	CamAnchor.Size = Vector3.new(0.2, 0.2, 0.2)
	CamAnchor.Parent = workspace
	track(CamAnchor)

	local function camTarget()
		local head = character1:FindFirstChild("Head")
		local base = head or hrp
		return base.Position + Vector3.new(0, CameraHeight, 0)
	end
	CamAnchor.CFrame = CFrame.new(camTarget())

	if CameraMode ~= "none" then
		RunService:BindToRenderStep("CLOVRCam", Enum.RenderPriority.First.Value, function(dt)
			Camera = workspace.CurrentCamera
			if CameraMode == "original" then
				if Camera.CameraSubject ~= VirtualBody.Humanoid then
					Camera.CameraSubject = VirtualBody.Humanoid
				end
				return
			end
			local target = camTarget()
			local alpha = 1 - math.exp(-CameraSmooth * dt)
			CamAnchor.CFrame = CFrame.new(CamAnchor.Position:Lerp(target, alpha))
			if Camera.CameraSubject ~= CamAnchor then
				Camera.CameraSubject = CamAnchor
			end
		end)
	end

	RunService:BindToRenderStep("CLOVRVis", Enum.RenderPriority.Last.Value, function()
		local cam = workspace.CurrentCamera
		local headPart = character1:FindFirstChild("Head") or hrp
		local firstPerson = (cam.CFrame.Position - headPart.Position).Magnitude < FirstPersonDistance
		for _, p in ipairs(character1:GetChildren()) do
			if p:IsA("BasePart") then
				if p.Name == "Head" then
					p.LocalTransparencyModifier = firstPerson and 1 or 0
				else
					p.LocalTransparencyModifier = bodyTransparency
				end
			elseif p:IsA("Accessory") then
				local h = p:FindFirstChild("Handle")
				if h then h.LocalTransparencyModifier = firstPerson and 1 or 0 end
			end
		end
	end)

	track(function()
		pcall(function() RunService:UnbindFromRenderStep("CLOVRCam") end)
		pcall(function() RunService:UnbindFromRenderStep("CLOVRVis") end)
		if CameraMode ~= "none" then
			pcall(function()
				local c = Client.Character
				local h = c and c:FindFirstChildOfClass("Humanoid")
				if h then workspace.CurrentCamera.CameraSubject = h end
			end)
		end
	end)

	----------------------------------------------------------------
	-- LIMPIEZA AL REAPARECER
	----------------------------------------------------------------
	local OnReset
	OnReset = Client.CharacterAdded:Connect(function()
		OnReset:Disconnect()
		if env.CLOVR_CLEAN then pcall(env.CLOVR_CLEAN) end
		if AutoRun then
			task.delay(2, function()
				alive = true
				cleanups = {}
				pcall(main)
			end)
		end
	end)

	----------------------------------------------------------------
	-- SOCKETS PARA PIERNAS Y CABEZA
	----------------------------------------------------------------
	task.wait(2)
	local character = reanimation
	local function socket(limb, limbPos, torsoPos)
		local a0 = Instance.new("Attachment")
		a0.Position = limbPos
		a0.Parent = character[limb]
		local a1 = Instance.new("Attachment")
		a1.Position = torsoPos
		a1.Parent = character["Torso"]
		local s = Instance.new("BallSocketConstraint")
		s.Attachment0 = a0
		s.Attachment1 = a1
		s.Parent = character[limb]
	end
	socket("Left Leg", Vector3.new(0, 1, 0), Vector3.new(-0.5, -1, 0))
	socket("Right Leg", Vector3.new(0, 1, 0), Vector3.new(0.5, -1, 0))
	socket("Head", Vector3.new(0, -0.5, 0), Vector3.new(0, 1, 0))

	notify("Listo")
end

local ok, err = pcall(main)
if not ok then
	notify("Error: " .. tostring(err))
	warn("CLOVR error:", err)
end
