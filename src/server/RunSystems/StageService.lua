local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local StageConfig = require(ReplicatedStorage.ModuleScripts.StageConfig)

local StageService = {}

local waveService
local teleportService

local function findSpawnPart(spawnName)
	local stageSpawns = Workspace:FindFirstChild("StageSpawns")
	local spawnPart = stageSpawns and stageSpawns:FindFirstChild(spawnName)

	if not spawnPart then
		spawnPart = Workspace:FindFirstChild(spawnName)
	end

	if spawnPart and not spawnPart:IsA("BasePart") then
		print(("[StageService] %s exists but is not a BasePart."):format(spawnPart:GetFullName()))
		return nil
	end

	return spawnPart
end

function StageService.Init(dependencies)
	waveService = dependencies.WaveService
	teleportService = dependencies.TeleportService
end

function StageService.GetSpawnForStage(stageType)
	local spawnName = StageConfig.SpawnNamesByStageType[stageType]
	if not spawnName then
		print(("[StageService] No spawn mapping exists for stage type %s."):format(tostring(stageType)))
		return nil
	end

	local spawnPart = findSpawnPart(spawnName)
	if not spawnPart then
		print(("[StageService] Could not find %s in Workspace.StageSpawns or Workspace."):format(spawnName))
	end

	return spawnPart
end

function StageService.TeleportPartyToStage(run, stageType)
	local spawnPart = StageService.GetSpawnForStage(stageType)
	teleportService.TeleportPartyToStage(run, stageType, spawnPart)
end

function StageService.TeleportPartyToCamp(run)
	local campSpawn = findSpawnPart("BaseSpawn")

	if not campSpawn then
		print("[StageService] Could not find BaseSpawn in Workspace.StageSpawns or Workspace.")
		return
	end

	teleportService.TeleportPartyToStage(run, StageConfig.StageTypes.Camp, campSpawn)
end

function StageService.TeleportPartyToHub(run)
	local hubSpawn = findSpawnPart("HubSpawn") or findSpawnPart("BaseSpawn")

	if not hubSpawn then
		print("[StageService] Could not find HubSpawn or BaseSpawn.")
		return
	end

	teleportService.TeleportPartyToStage(run, "Hub", hubSpawn)
end

function StageService.LoadStage(run, stageType)
	print(("[StageService] Loading %s stage for run %d."):format(stageType, run.id))
	StageService.TeleportPartyToStage(run, stageType)

	if stageType == StageConfig.StageTypes.Combat then
		waveService.StartWave(run, "Combat")
	elseif stageType == StageConfig.StageTypes.Base then
		print(("[StageService] Run %d is waiting in Base. Leader can continue when ready."):format(run.id))
	else
		print(("[StageService] %s stage is loaded as a placeholder."):format(stageType))
	end
end

function StageService.ClearRun(runId)
	waveService.CancelWave(runId)
	print(("[StageService] Cleared stage state for run %d."):format(runId))
end

return StageService
