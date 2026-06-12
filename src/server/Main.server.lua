local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

-- Prototype single-place wiring:
-- In the final experience, Hub systems live in the public Hub Place and Run systems live in the private Run Place.
-- For now both folders sync into this prototype place so the current flow keeps working.
local HubSystems = ServerScriptService:WaitForChild("HubSystems")
local RunSystems = ServerScriptService:WaitForChild("RunSystems")

-- Hub-side systems
local PartyService = require(HubSystems.PartyService)

-- Run-side systems
local RunService = require(RunSystems.RunService)
local StageService = require(RunSystems.StageService)
local WaveService = require(RunSystems.WaveService)
local TeleportService = require(RunSystems.TeleportService)
local EnemyService = require(RunSystems.EnemyService)
local CombatService = require(RunSystems.CombatService)
local RunStatsService = require(RunSystems.RunStatsService)
local RewardService = require(RunSystems.RewardService)
local EncounterService = require(RunSystems.EncounterService)
local EncounterChoiceService = require(RunSystems.EncounterChoiceService)

local REMOTE_EVENT_NAMES = {
	"CreateParty",
	"JoinParty",
	"LeaveParty",
	"StartRun",
	"ContinueRun",
	"AttackRequest",
	"PartyUpdated",
	"PartyListUpdated",
	"RunUpdated",
	"CombatUpdated",
	"ShowEncounterChoices",
	"SelectEncounter",
	"EncounterSelected",
	"RunStatsUpdated",
	"RewardGranted",
}

local function getOrCreateRemoteFolder()
	local remoteFolder = ReplicatedStorage:FindFirstChild("Remotes")

	if not remoteFolder then
		remoteFolder = Instance.new("Folder")
		remoteFolder.Name = "Remotes"
		remoteFolder.Parent = ReplicatedStorage
	end

	for _, remoteName in ipairs(REMOTE_EVENT_NAMES) do
		local remote = remoteFolder:FindFirstChild(remoteName)

		if not remote then
			remote = Instance.new("RemoteEvent")
			remote.Name = remoteName
			remote.Parent = remoteFolder
		end
	end

	return remoteFolder
end

local function findPlayerByName(playerName)
	if typeof(playerName) ~= "string" or playerName == "" then
		return nil
	end

	local loweredName = string.lower(playerName)

	for _, player in ipairs(Players:GetPlayers()) do
		if string.lower(player.Name) == loweredName then
			return player
		end
	end

	return nil
end

local remotes = getOrCreateRemoteFolder()

-- Future real TeleportService boundary:
-- Hub Place will reserve/send the party to a private Run Place server.
-- This prototype still starts the run in-place and uses RunSystems.TeleportService for character CFrame movement.
PartyService.Init(remotes)
TeleportService.Init()
RunStatsService.Init({
	RemoteFolder = remotes,
})
RewardService.Init({
	RunStatsService = RunStatsService,
})
RunService.Init({
	PartyService = PartyService,
	StageService = StageService,
	EncounterService = EncounterService,
	RunStatsService = RunStatsService,
	RemoteFolder = remotes,
})
WaveService.Init({
	RunService = RunService,
	EnemyService = EnemyService,
})
EnemyService.Init({
	RunService = RunService,
	WaveService = WaveService,
	RemoteFolder = remotes,
})
StageService.Init({
	WaveService = WaveService,
	TeleportService = TeleportService,
})
EncounterService.Init({
	StageService = StageService,
	WaveService = WaveService,
	RewardService = RewardService,
	RunService = RunService,
})
EncounterChoiceService.Init({
	PartyService = PartyService,
	RunService = RunService,
	EncounterService = EncounterService,
	RemoteFolder = remotes,
})
EncounterService.SetEncounterChoiceService(EncounterChoiceService)
CombatService.Init({
	RunService = RunService,
	EnemyService = EnemyService,
	RunStatsService = RunStatsService,
	RemoteFolder = remotes,
})

remotes.CreateParty.OnServerEvent:Connect(function(player)
	PartyService.CreateParty(player)
end)

remotes.JoinParty.OnServerEvent:Connect(function(player, leaderName)
	local leaderPlayer = findPlayerByName(leaderName)

	if not leaderPlayer then
		print(("[Main] %s tried to join unknown leader: %s"):format(player.Name, tostring(leaderName)))
		return
	end

	PartyService.JoinParty(player, leaderPlayer)
end)

remotes.LeaveParty.OnServerEvent:Connect(function(player)
	RunService.RemovePlayer(player)
	PartyService.LeaveParty(player)
end)

remotes.StartRun.OnServerEvent:Connect(function(player)
	RunService.StartRun(player)
end)

remotes.ContinueRun.OnServerEvent:Connect(function(player)
	local choice = RunService.ContinueRun(player)
	if choice then
		EncounterChoiceService.SelectEncounter(player, choice.Id)
	end
end)

remotes.AttackRequest.OnServerEvent:Connect(function(player)
	CombatService.HandleAttackRequest(player)
end)

remotes.SelectEncounter.OnServerEvent:Connect(function(player, encounterId)
	EncounterChoiceService.SelectEncounter(player, encounterId)
end)

Players.PlayerRemoving:Connect(function(player)
	CombatService.RemovePlayer(player)
	RunService.RemovePlayer(player)
	PartyService.LeaveParty(player)
end)

Players.PlayerAdded:Connect(function(player)
	PartyService.SendPartyList(player)
end)

for _, player in ipairs(Players:GetPlayers()) do
	PartyService.SendPartyList(player)
end

print("[Main] Roguelike server architecture initialized.")
