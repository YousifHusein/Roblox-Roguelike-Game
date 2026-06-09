local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local StageConfig = require(ReplicatedStorage.ModuleScripts.StageConfig)

local StageService = {}

local waveService
local teleportService

function StageService.Init(dependencies)
	waveService = dependencies.WaveService
	teleportService = dependencies.TeleportService
end

function StageService.GetSpawnForStage(stageType)
	local stageSpawns = Workspace:FindFirstChild("StageSpawns")
	if not stageSpawns then
		print("[StageService] Workspace.StageSpawns is missing.")
		return nil
	end

	local spawnName = StageConfig.SpawnNamesByStageType[stageType]
	if not spawnName then
		print(("[StageService] No spawn mapping exists for stage type %s."):format(tostring(stageType)))
		return nil
	end

	local spawnPart = stageSpawns:FindFirstChild(spawnName)
	if not spawnPart then
		print(("[StageService] Workspace.StageSpawns.%s is missing."):format(spawnName))
	end

	return spawnPart
end

function StageService.TeleportPartyToStage(run, stageType)
	local spawnPart = StageService.GetSpawnForStage(stageType)
	teleportService.TeleportPartyToStage(run, stageType, spawnPart)
end

function StageService.TeleportPartyToCamp(run)
	local stageSpawns = Workspace:FindFirstChild("StageSpawns")
	local campSpawn = stageSpawns and (stageSpawns:FindFirstChild("CampSpawn") or stageSpawns:FindFirstChild("BaseSpawn"))

	if not campSpawn then
		print("[StageService] Workspace.StageSpawns.CampSpawn or BaseSpawn is missing.")
		return
	end

	teleportService.TeleportPartyToStage(run, "Camp", campSpawn)
end

function StageService.TeleportPartyToHub(run)
	local stageSpawns = Workspace:FindFirstChild("StageSpawns")
	local hubSpawn = stageSpawns and stageSpawns:FindFirstChild("HubSpawn")

	if not hubSpawn then
		print("[StageService] Workspace.StageSpawns.HubSpawn is missing.")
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
