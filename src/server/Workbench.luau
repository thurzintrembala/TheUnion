--!strict
-- Bancada de modificação (armas e equipamentos): qualquer Part ou Model com a tag
-- `WeaponMods.Bench.Tag` ganha um ProximityPrompt que abre o menu da bancada no cliente (WorkbenchMenu). O cliente pede a
-- troca de peça pelo RemoteEvent `WorkbenchAction`; o servidor confere a arma, a peça e se
-- o jogador está perto de uma bancada, e grava a peça na rolagem da arma (`mods`).
--
-- Bancadas podem ser colocadas no mapa à mão (basta a tag) ou criadas com `Workbench.build`
-- (os campos de teste usam).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GearMods = require(Shared:WaitForChild("GearMods"))
local Items = require(Shared:WaitForChild("Items"))
local WeaponMods = require(Shared:WaitForChild("WeaponMods"))
local Inventory = require(script.Parent:WaitForChild("Inventory"))

local BenchCfg = WeaponMods.Bench

local Workbench = {}

Workbench.RemotesFolder = "WorkbenchRemotes"
Workbench.ActionRemote = "WorkbenchAction"

local lastAction: { [Player]: number } = {}

local TOP_COLOR = Color3.fromRGB(96, 72, 52)
local FRAME_COLOR = Color3.fromRGB(48, 52, 58)
local ACCENT = Color3.fromRGB(255, 122, 32)

local function promptParent(instance: Instance): BasePart?
	if instance:IsA("BasePart") then
		return instance
	end
	if instance:IsA("Model") then
		return instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

local function attach(instance: Instance)
	local part = promptParent(instance)
	if not part or part:FindFirstChild(BenchCfg.PromptName) then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = BenchCfg.PromptName
	prompt.ActionText = BenchCfg.ActionText
	prompt.ObjectText = BenchCfg.ObjectText
	prompt.KeyboardKeyCode = BenchCfg.Key
	prompt.GamepadKeyCode = BenchCfg.GamepadKey
	prompt.HoldDuration = BenchCfg.HoldDuration
	prompt.MaxActivationDistance = BenchCfg.Distance
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
end

local function nearBench(player: Player): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	for _, instance in CollectionService:GetTagged(BenchCfg.Tag) do
		local part = promptParent(instance)
		if part and (part.Position - root.Position).Magnitude <= BenchCfg.UseDistance then
			return true
		end
	end
	return false
end

local function onAction(player: Player, payload: unknown)
	if typeof(payload) ~= "table" then
		return
	end
	local now = os.clock()
	if now - (lastAction[player] or 0) < 0.08 then
		return
	end
	lastAction[player] = now

	local data = payload :: { [string]: unknown }
	if data.action ~= "setMod" or typeof(data.uid) ~= "string" or typeof(data.slot) ~= "string" then
		return
	end
	local slot = data.slot :: string
	if not nearBench(player) then
		return
	end
	local uid = data.uid :: string
	local roll = Inventory.getRoll(player, uid)
	local id = Inventory.getItemId(player, uid)
	local item = if id then Items.get(id) else nil
	if not roll or not item then
		return
	end
	local modId = data.mod
	if modId ~= nil and typeof(modId) ~= "string" then
		return
	end
	if item.kind == "Weapon" then
		if not table.find(WeaponMods.Slots, slot :: any) then
			return
		end
		local mod = WeaponMods.get(modId :: string?)
		if modId ~= nil and (not mod or not WeaponMods.fits(mod, slot, item.weaponClass)) then
			return
		end
	else
		-- Equipamento: um único encaixe
		if slot ~= GearMods.Slot then
			return
		end
		local mod = GearMods.get(modId :: string?)
		if modId ~= nil and (not mod or not GearMods.fits(mod, item.slot)) then
			return
		end
	end
	-- Rolagem nova (cópia): os números da arma são recalculados a partir dela
	local mods = table.clone(roll.mods or {})
	mods[slot] = modId :: string?
	local updated = table.clone(roll)
	updated.mods = if next(mods) then mods else nil
	Inventory.setRoll(player, uid, updated)
end

-- Monta uma bancada simples (Parts) com a frente virada para `cframe.LookVector`.
-- `cframe` é o centro da base, no chão.
function Workbench.build(cframe: CFrame, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = "Workbench"

	local function part(name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = cframe * offset
		p.Color = color
		p.Material = material or Enum.Material.Metal
		p.Anchored = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end

	local top = part("Top", Vector3.new(5, 0.3, 2.4), CFrame.new(0, 3, 0), TOP_COLOR, Enum.Material.Wood)
	for i, x in { -2.2, 2.2 } do
		for j, z in { -0.95, 0.95 } do
			part("Leg" .. i .. j, Vector3.new(0.3, 2.85, 0.3), CFrame.new(x, 1.425, z), FRAME_COLOR)
		end
	end
	part("Shelf", Vector3.new(4.6, 0.15, 2), CFrame.new(0, 0.8, 0), FRAME_COLOR)
	part("Stripe", Vector3.new(5.02, 0.12, 2.42), CFrame.new(0, 2.82, 0), ACCENT, Enum.Material.SmoothPlastic)
	-- Painel de ferramentas atrás
	part("Board", Vector3.new(5, 2.2, 0.15), CFrame.new(0, 4.25, 1.15), FRAME_COLOR)
	for i = 1, 3 do
		local tool = part(
			"Tool" .. i,
			Vector3.new(0.18, 1.1, 0.12),
			CFrame.new(-1.6 + i * 0.8, 4.3, 1.04) * CFrame.Angles(0, 0, math.rad(12 * (i - 2))),
			Color3.fromRGB(170, 172, 176)
		)
		tool.CanCollide = false
		tool.CanQuery = false
	end
	-- Uma arma desmontada sobre a mesa
	local gun = part("Gun", Vector3.new(2.2, 0.25, 0.4), CFrame.new(-0.4, 3.28, -0.3), Color3.fromRGB(32, 34, 38))
	gun.CanCollide = false
	local mag = part("Mag", Vector3.new(0.3, 0.6, 0.2), CFrame.new(1.3, 3.25, -0.2) * CFrame.Angles(math.rad(90), 0, 0), Color3.fromRGB(32, 34, 38))
	mag.CanCollide = false

	model.PrimaryPart = top
	CollectionService:AddTag(model, BenchCfg.Tag)
	model.Parent = parent
	return model
end

function Workbench.start()
	local folder = Instance.new("Folder")
	folder.Name = Workbench.RemotesFolder
	local remote = Instance.new("RemoteEvent")
	remote.Name = Workbench.ActionRemote
	remote.Parent = folder
	folder.Parent = ReplicatedStorage
	remote.OnServerEvent:Connect(onAction)

	CollectionService:GetInstanceAddedSignal(BenchCfg.Tag):Connect(attach)
	for _, instance in CollectionService:GetTagged(BenchCfg.Tag) do
		attach(instance)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastAction[player] = nil
	end)
end

return Workbench
