local RewardService = {}

local runStatsService
local rng = Random.new()

local function getHumanoid(player)
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

function RewardService.Init(dependencies)
	runStatsService = dependencies.RunStatsService
	print("[RewardService] Initialized run reward service.")
end

function RewardService.HealParty(run)
	for _, player in ipairs(run.players) do
		local humanoid = getHumanoid(player)

		if humanoid then
			humanoid.Health = humanoid.MaxHealth
			print(("[RewardService] Rest healed %s to full health."):format(player.Name))
		end
	end

	runStatsService.ApplyStatDelta(run, {
		Potions = 1,
	}, "Rested and Ready", "The party healed to full and found 1 emergency potion.")
end

function RewardService.GrantMerchantPlaceholder(run)
	print(("[RewardService] Run %d found a merchant. Shop inventory comes later."):format(run.id))
	runStatsService.ApplyStatDelta(run, {
		Potions = 1,
	}, "Merchant Sample", "The merchant hands over 1 test potion. Real shops come later.")
end

function RewardService.GrantMagicPlaceholder(run)
	print(("[RewardService] Run %d gained a placeholder wizard tower magic reward."):format(run.id))
	runStatsService.ApplyStatDelta(run, {
		CooldownReduction = 0.08,
	}, "Arcane Rhythm", "Attack cooldown reduced slightly for this run.")
end

function RewardService.GrantShrinePlaceholder(run)
	print(("[RewardService] Run %d triggered a placeholder shrine risk/reward."):format(run.id))
	runStatsService.ApplyStatDelta(run, {
		BonusDamage = 10,
		MaxHealthBonus = -10,
	}, "Shrine Bargain", "+10 damage, but -10 max health for this run.")
end

function RewardService.GrantTreasurePlaceholder(run)
	print(("[RewardService] Run %d gained a placeholder treasure reward."):format(run.id))
	local roll = rng:NextInteger(1, 3)

	if roll == 1 then
		runStatsService.ApplyStatDelta(run, {
			BonusDamage = 5,
		}, "Sharpened Blade", "+5 melee damage for this run.")
	elseif roll == 2 then
		runStatsService.ApplyStatDelta(run, {
			MaxHealthBonus = 15,
		}, "Forest Vitality", "+15 max health for this run.")
	else
		runStatsService.ApplyStatDelta(run, {
			MoveSpeedBonus = 2,
		}, "Fleet Boots", "+2 move speed for this run.")
	end
end

function RewardService.GrantEliteReward(run)
	runStatsService.ApplyStatDelta(run, {
		BonusDamage = 8,
		Potions = 1,
	}, "Elite Spoils", "+8 melee damage and 1 potion for defeating an elite encounter.")
end

function RewardService.GrantBossReward(run)
	runStatsService.ApplyStatDelta(run, {
		BonusDamage = 15,
		MaxHealthBonus = 25,
	}, "Forest Heart", "Boss defeated. The party earns a final placeholder power surge.")
end

return RewardService
