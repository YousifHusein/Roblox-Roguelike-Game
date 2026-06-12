local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EncounterConfig = require(ReplicatedStorage.ModuleScripts.EncounterConfig)
local RegionConfig = require(ReplicatedStorage.ModuleScripts.RegionConfig)

local EncounterChoiceService = {}

local partyService
local runService
local encounterService
local remotes
local rng = Random.new()

local function cloneChoice(encounter)
	return {
		Id = encounter.Id,
		DisplayName = encounter.DisplayName,
		Description = encounter.Description,
		IsCombatEncounter = encounter.IsCombatEncounter,
	}
end

local function chooseWeightedEncounter(candidates)
	local totalWeight = 0

	for _, encounter in ipairs(candidates) do
		totalWeight += encounter.Weight
	end

	if totalWeight <= 0 then
		return candidates[1]
	end

	local roll = rng:NextNumber(0, totalWeight)
	local runningWeight = 0

	for _, encounter in ipairs(candidates) do
		runningWeight += encounter.Weight

		if roll <= runningWeight then
			return encounter
		end
	end

	return candidates[#candidates]
end

local function buildChoiceSet(run)
	if run.MainStageNumber >= RegionConfig.BossStageIndex then
		local bossEncounter = EncounterConfig.GetEncounterById(EncounterConfig.EncounterTypes.Boss)
		return { cloneChoice(bossEncounter) }
	end

	local combatEncounter = EncounterConfig.GetEncounterById(EncounterConfig.EncounterTypes.Combat)
	local choices = { cloneChoice(combatEncounter) }
	local eligible = EncounterConfig.GetEligibleEncounters(run.MainStageNumber)
	local pool = {}

	for _, encounter in ipairs(eligible) do
		if encounter.Id ~= EncounterConfig.EncounterTypes.Combat then
			table.insert(pool, encounter)
		end
	end

	while #choices < 3 and #pool > 0 do
		local encounter = chooseWeightedEncounter(pool)

		if encounter then
			table.insert(choices, cloneChoice(encounter))

			for index, poolEncounter in ipairs(pool) do
				if poolEncounter.Id == encounter.Id then
					table.remove(pool, index)
					break
				end
			end
		end
	end

	return choices
end

local function fireChoices(run)
	if not remotes or not remotes.ShowEncounterChoices then
		return
	end

	for _, player in ipairs(run.players) do
		remotes.ShowEncounterChoices:FireClient(player, {
			runId = run.id,
			regionId = run.CurrentRegion,
			regionDisplayName = RegionConfig.DisplayName,
			mainStageNumber = run.MainStageNumber,
			totalMainStages = RegionConfig.TotalMainStages,
			choices = run.PendingEncounterChoices,
			leaderName = run.leaderName,
		})
	end
end

function EncounterChoiceService.Init(dependencies)
	partyService = dependencies.PartyService
	runService = dependencies.RunService
	encounterService = dependencies.EncounterService
	remotes = {
		ShowEncounterChoices = dependencies.RemoteFolder:WaitForChild("ShowEncounterChoices"),
		EncounterSelected = dependencies.RemoteFolder:WaitForChild("EncounterSelected"),
	}
end

function EncounterChoiceService.GenerateChoices(run)
	run.PendingEncounterChoices = buildChoiceSet(run)
	run.WaitingForChoice = true

	print(("[EncounterChoiceService] Generated %d choice(s) for run %d at %s %d/%d."):format(
		#run.PendingEncounterChoices,
		run.id,
		RegionConfig.DisplayName,
		run.MainStageNumber,
		RegionConfig.TotalMainStages
	))

	fireChoices(run)
	runService.FireRunUpdated(run)
end

function EncounterChoiceService.SelectEncounter(player, encounterId)
	if not partyService.IsLeader(player) then
		print(("[EncounterChoiceService] %s tried to select an encounter but is not leader."):format(player.Name))
		return nil
	end

	local run = runService.GetRunForPlayer(player)
	if not run or not run.runActive or not run.WaitingForChoice then
		print(("[EncounterChoiceService] %s tried to select an encounter when no choice is pending."):format(player.Name))
		return nil
	end

	local selectedChoice = nil

	for _, choice in ipairs(run.PendingEncounterChoices or {}) do
		if choice.Id == encounterId then
			selectedChoice = choice
			break
		end
	end

	if not selectedChoice then
		print(("[EncounterChoiceService] %s selected invalid encounter id: %s"):format(player.Name, tostring(encounterId)))
		return nil
	end

	run.WaitingForChoice = false
	run.PendingEncounterChoices = {}
	run.CurrentEncounterType = selectedChoice.Id

	print(("[EncounterChoiceService] Leader %s selected %s for run %d."):format(player.Name, selectedChoice.Id, run.id))

	for _, runPlayer in ipairs(run.players) do
		remotes.EncounterSelected:FireClient(runPlayer, selectedChoice)
	end

	encounterService.LoadEncounter(run, selectedChoice.Id)

	return selectedChoice
end

return EncounterChoiceService
