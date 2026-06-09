local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EncounterConfig = require(ReplicatedStorage.ModuleScripts.EncounterConfig)
local RegionConfig = require(ReplicatedStorage.ModuleScripts.RegionConfig)
local StageConfig = require(ReplicatedStorage.ModuleScripts.StageConfig)

local EncounterService = {}

local stageService
local waveService
local rewardService
local encounterChoiceService
local runService

function EncounterService.Init(dependencies)
	stageService = dependencies.StageService
	waveService = dependencies.WaveService
	rewardService = dependencies.RewardService
	runService = dependencies.RunService
end

function EncounterService.SetEncounterChoiceService(service)
	encounterChoiceService = service
end

function EncounterService.LoadEncounter(run, encounterId)
	local encounter = EncounterConfig.GetEncounterById(encounterId)
	if not encounter then
		print(("[EncounterService] Unknown encounter id for run %d: %s"):format(run.id, tostring(encounterId)))
		return
	end

	run.CurrentEncounterType = encounter.Id
	print(("[EncounterService] Loading %s for run %d."):format(encounter.DisplayName, run.id))
	runService.FireRunUpdated(run)

	if encounter.IsCombatEncounter then
		local stageType = encounter.Id == EncounterConfig.EncounterTypes.Boss and StageConfig.StageTypes.Boss or StageConfig.StageTypes.Combat
		run.combatStageNumber = run.MainStageNumber
		stageService.TeleportPartyToStage(run, stageType)
		waveService.StartWave(run, encounter.Id)
		return
	end

	if encounter.Id == EncounterConfig.EncounterTypes.Merchant then
		rewardService.GrantMerchantPlaceholder(run)
	elseif encounter.Id == EncounterConfig.EncounterTypes.WizardTower then
		rewardService.GrantMagicPlaceholder(run)
	elseif encounter.Id == EncounterConfig.EncounterTypes.Shrine then
		rewardService.GrantShrinePlaceholder(run)
	elseif encounter.Id == EncounterConfig.EncounterTypes.Treasure then
		rewardService.GrantTreasurePlaceholder(run)
	elseif encounter.Id == EncounterConfig.EncounterTypes.Rest then
		rewardService.HealParty(run)
	end

	print(("[EncounterService] %s resolved as a placeholder. Returning to camp choices."):format(encounter.DisplayName))
	runService.CompleteEncounter(run.id, encounter.Id)
end

function EncounterService.ReturnToCampAndOfferChoices(run)
	run.CurrentEncounterType = "Camp"
	stageService.TeleportPartyToCamp(run)
	runService.FireRunUpdated(run)
	encounterChoiceService.GenerateChoices(run)
end

function EncounterService.CompleteBoss(run)
	print(("[EncounterService] Run %d defeated the %s boss."):format(run.id, RegionConfig.DisplayName))
	rewardService.GrantBossReward(run)
	runService.CompleteRun(run.id)
end

function EncounterService.GrantCombatCompletionReward(run, encounterId)
	if encounterId == EncounterConfig.EncounterTypes.Elite then
		rewardService.GrantEliteReward(run)
	end
end

return EncounterService
