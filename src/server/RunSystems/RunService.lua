local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EncounterConfig = require(ReplicatedStorage.ModuleScripts.EncounterConfig)
local RegionConfig = require(ReplicatedStorage.ModuleScripts.RegionConfig)

local RunService = {}

local activeRunsById = {}
local runIdByPartyId = {}
local runIdByPlayer = {}
local nextRunId = 0

local partyService
local stageService
local encounterService
local runStatsService
local remotes

local function copyPlayers(players)
	local copied = {}

	for _, player in ipairs(players) do
		table.insert(copied, player)
	end

	return copied
end

local function getPlayerNames(players)
	local names = {}

	for _, player in ipairs(players) do
		table.insert(names, player.Name)
	end

	return names
end

local function sanitizeChoices(choices)
	local sanitized = {}

	for _, choice in ipairs(choices or {}) do
		table.insert(sanitized, {
			Id = choice.Id,
			DisplayName = choice.DisplayName,
			Description = choice.Description,
			IsCombatEncounter = choice.IsCombatEncounter,
		})
	end

	return sanitized
end

local function sanitizeRun(run)
	if not run then
		return nil
	end

	return {
		id = run.id,
		partyId = run.partyId,
		playerNames = getPlayerNames(run.players),
		currentStageIndex = run.MainStageNumber,
		currentStageType = run.CurrentEncounterType,
		runActive = run.runActive,
		CurrentRegion = run.CurrentRegion,
		RegionDisplayName = RegionConfig.DisplayName,
		MainStageNumber = run.MainStageNumber,
		TotalMainStages = RegionConfig.TotalMainStages,
		CompletedEncounters = run.CompletedEncounters,
		CurrentEncounterType = run.CurrentEncounterType,
		PendingEncounterChoices = sanitizeChoices(run.PendingEncounterChoices),
		WaitingForChoice = run.WaitingForChoice,
		endReason = run.endReason,
		leaderName = run.leaderName,
	}
end

local function fireRunCleared(player)
	if remotes and remotes.RunUpdated and player.Parent == Players then
		remotes.RunUpdated:FireClient(player, nil)
	end
end

local function disconnectRunConnections(run)
	if not run.connections then
		return
	end

	for _, connection in ipairs(run.connections) do
		connection:Disconnect()
	end

	run.connections = {}
end

local function watchPlayerDeaths(run, player)
	local function connectCharacter(character)
		local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 5)
		if not humanoid then
			return
		end

		table.insert(run.connections, humanoid.Died:Connect(function()
			print(("[RunService] %s died during run %d."):format(player.Name, run.id))
			RunService.CheckPartyWipe(run.id)
		end))
	end

	if player.Character then
		connectCharacter(player.Character)
	end

		table.insert(run.connections, player.CharacterAdded:Connect(function(character)
			if run.runActive then
				connectCharacter(character)
				runStatsService.ApplyStatsToPlayer(run, player)
			end
		end))
end

function RunService.Init(dependencies)
	partyService = dependencies.PartyService
	stageService = dependencies.StageService
	encounterService = dependencies.EncounterService
	runStatsService = dependencies.RunStatsService
	remotes = {
		RunUpdated = dependencies.RemoteFolder:WaitForChild("RunUpdated"),
	}
end

function RunService.FireRunUpdated(run)
	if not remotes or not remotes.RunUpdated then
		return
	end

	local payload = sanitizeRun(run)

	for _, player in ipairs(run.players) do
		remotes.RunUpdated:FireClient(player, payload)
	end
end

function RunService.StartRun(leaderPlayer)
	if not partyService.IsLeader(leaderPlayer) then
		print(("[RunService] %s tried to start a run but is not a party leader."):format(leaderPlayer.Name))
		return nil
	end

	local party = partyService.GetParty(leaderPlayer)
	if not party then
		print(("[RunService] %s tried to start a run without a party."):format(leaderPlayer.Name))
		return nil
	end

	if party.runActive then
		print(("[RunService] Party %d is already marked as running."):format(party.id))
		return nil
	end

	local existingRunId = runIdByPartyId[party.id]
	if existingRunId and activeRunsById[existingRunId] then
		print(("[RunService] Party %d already has active run %d."):format(party.id, existingRunId))
		return activeRunsById[existingRunId]
	end

	nextRunId += 1

	local run = {
		id = nextRunId,
		partyId = party.id,
		players = copyPlayers(party.members),
		leaderName = leaderPlayer.Name,
		runActive = true,
		CurrentRegion = RegionConfig.RegionId,
		MainStageNumber = 1,
		CompletedEncounters = 0,
		CurrentEncounterType = EncounterConfig.EncounterTypes.Combat,
		PendingEncounterChoices = {},
		WaitingForChoice = false,
		combatStageNumber = 1,
		connections = {},
	}

	activeRunsById[run.id] = run
	runIdByPartyId[party.id] = run.id
	partyService.SetRunActive(party.id, true)
	runStatsService.InitializeRun(run)

	for _, player in ipairs(run.players) do
		runIdByPlayer[player] = run.id
		watchPlayerDeaths(run, player)
	end

	print(("[RunService] Started %s run %d for party %d with players: %s"):format(
		RegionConfig.DisplayName,
		run.id,
		run.partyId,
		table.concat(getPlayerNames(run.players), ", ")
	))

	RunService.FireRunUpdated(run)
	encounterService.LoadEncounter(run, EncounterConfig.EncounterTypes.Combat)

	return run
end

function RunService.CompleteEncounter(runId, encounterId)
	local run = activeRunsById[runId]
	if not run or not run.runActive then
		return nil
	end

	run.CompletedEncounters += 1

	if encounterId == EncounterConfig.EncounterTypes.Combat or encounterId == EncounterConfig.EncounterTypes.Elite then
		run.MainStageNumber = math.min(run.MainStageNumber + 1, RegionConfig.TotalMainStages)
		print(("[RunService] %s progress advanced to stage %d/%d."):format(
			RegionConfig.DisplayName,
			run.MainStageNumber,
			RegionConfig.TotalMainStages
		))
	end

	encounterService.GrantCombatCompletionReward(run, encounterId)

	if encounterId == EncounterConfig.EncounterTypes.Boss then
		encounterService.CompleteBoss(run)
		return run
	end

	encounterService.ReturnToCampAndOfferChoices(run)
	return run
end

function RunService.CompleteRun(runId)
	local run = activeRunsById[runId]
	if not run then
		return nil
	end

	run.runActive = false
	run.CurrentEncounterType = "Complete"
	run.WaitingForChoice = false
	run.PendingEncounterChoices = {}
	runIdByPartyId[run.partyId] = nil
	partyService.SetRunActive(run.partyId, false)

	for _, player in ipairs(run.players) do
		runIdByPlayer[player] = nil
	end

	print(("[RunService] Run %d completed %s. Returning party to hub."):format(run.id, RegionConfig.DisplayName))
	disconnectRunConnections(run)
	RunService.FireRunUpdated(run)
	stageService.ClearRun(run.id)
	stageService.TeleportPartyToHub(run)
	activeRunsById[run.id] = nil

	return run
end

function RunService.EndRun(runId, reason)
	local run = activeRunsById[runId]
	if not run then
		return nil
	end

	run.runActive = false
	run.CurrentEncounterType = "Ended"
	run.endReason = reason or "Unknown"
	run.WaitingForChoice = false
	run.PendingEncounterChoices = {}
	runIdByPartyId[run.partyId] = nil
	partyService.SetRunActive(run.partyId, false)

	for _, player in ipairs(run.players) do
		runIdByPlayer[player] = nil
	end

	print(("[RunService] Run %d ended. Reason: %s"):format(run.id, run.endReason))
	disconnectRunConnections(run)
	RunService.FireRunUpdated(run)
	stageService.ClearRun(run.id)
	stageService.TeleportPartyToHub(run)
	activeRunsById[run.id] = nil

	return run
end

function RunService.CheckPartyWipe(runId)
	local run = activeRunsById[runId]
	if not run or not run.runActive then
		return false
	end

	for _, player in ipairs(run.players) do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")

		if humanoid and humanoid.Health > 0 then
			return false
		end
	end

	print(("[RunService] Party wiped in run %d."):format(run.id))
	RunService.EndRun(run.id, "PartyWipe")
	return true
end

function RunService.ContinueRun(leaderPlayer)
	local run = RunService.GetRunForPlayer(leaderPlayer)
	if not run or not run.runActive then
		return nil
	end

	if not run.WaitingForChoice then
		print(("[RunService] ContinueRun ignored for %s: run %d is not waiting for a choice."):format(leaderPlayer.Name, run.id))
		return nil
	end

	local firstChoice = run.PendingEncounterChoices and run.PendingEncounterChoices[1]
	if firstChoice then
		print(("[RunService] ContinueRun compatibility selected first encounter choice: %s"):format(firstChoice.Id))
		return firstChoice
	end

	return nil
end

function RunService.GetRun(runId)
	return activeRunsById[runId]
end

function RunService.GetRunForPlayer(player)
	local runId = runIdByPlayer[player]
	if not runId then
		return nil
	end

	return activeRunsById[runId]
end

function RunService.RemovePlayer(player)
	local run = RunService.GetRunForPlayer(player)
	if not run then
		return nil
	end

	runIdByPlayer[player] = nil

	for index, runPlayer in ipairs(run.players) do
		if runPlayer == player then
			table.remove(run.players, index)
			break
		end
	end

	print(("[RunService] Removed %s from run %d."):format(player.Name, run.id))
	fireRunCleared(player)

	if #run.players == 0 then
		RunService.EndRun(run.id, "NoPlayers")
		return run
	end

	RunService.FireRunUpdated(run)
	return run
end

return RunService
