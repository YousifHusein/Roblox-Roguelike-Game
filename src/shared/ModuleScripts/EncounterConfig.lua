local EncounterConfig = {}

EncounterConfig.EncounterTypes = {
	Combat = "Combat",
	Elite = "Elite",
	Merchant = "Merchant",
	WizardTower = "WizardTower",
	Shrine = "Shrine",
	Treasure = "Treasure",
	Rest = "Rest",
	Boss = "Boss",
}

EncounterConfig.Encounters = {
	{
		Id = EncounterConfig.EncounterTypes.Combat,
		DisplayName = "Forest Skirmish",
		Description = "Fight a standard enemy wave and push deeper into the forest.",
		Weight = 55,
		MinStage = 1,
		MaxStage = 5,
		IsCombatEncounter = true,
	},
	{
		Id = EncounterConfig.EncounterTypes.Elite,
		DisplayName = "Elite Grove",
		Description = "Fight a tougher enemy group for a better future reward.",
		Weight = 15,
		MinStage = 2,
		MaxStage = 5,
		IsCombatEncounter = true,
	},
	{
		Id = EncounterConfig.EncounterTypes.Merchant,
		DisplayName = "Traveling Merchant",
		Description = "Meet a merchant. Shop systems come later.",
		Weight = 15,
		MinStage = 1,
		MaxStage = 5,
		IsCombatEncounter = false,
	},
	{
		Id = EncounterConfig.EncounterTypes.WizardTower,
		DisplayName = "Wizard Tower",
		Description = "Gain a placeholder magic reward.",
		Weight = 10,
		MinStage = 2,
		MaxStage = 5,
		IsCombatEncounter = false,
	},
	{
		Id = EncounterConfig.EncounterTypes.Shrine,
		DisplayName = "Moonlit Shrine",
		Description = "Trigger a placeholder risk/reward event.",
		Weight = 10,
		MinStage = 1,
		MaxStage = 5,
		IsCombatEncounter = false,
	},
	{
		Id = EncounterConfig.EncounterTypes.Treasure,
		DisplayName = "Hidden Cache",
		Description = "Gain a placeholder treasure reward.",
		Weight = 12,
		MinStage = 1,
		MaxStage = 5,
		IsCombatEncounter = false,
	},
	{
		Id = EncounterConfig.EncounterTypes.Rest,
		DisplayName = "Quiet Glade",
		Description = "Rest and heal the party.",
		Weight = 12,
		MinStage = 1,
		MaxStage = 5,
		IsCombatEncounter = false,
	},
	{
		Id = EncounterConfig.EncounterTypes.Boss,
		DisplayName = "Forest Heart Boss",
		Description = "Face the guardian of the Whispering Forest.",
		Weight = 0,
		MinStage = 6,
		MaxStage = 6,
		IsCombatEncounter = true,
	},
}

function EncounterConfig.GetEncounterById(encounterId)
	for _, encounter in ipairs(EncounterConfig.Encounters) do
		if encounter.Id == encounterId then
			return encounter
		end
	end

	return nil
end

function EncounterConfig.GetEligibleEncounters(mainStageNumber)
	local eligible = {}

	for _, encounter in ipairs(EncounterConfig.Encounters) do
		if encounter.Id ~= EncounterConfig.EncounterTypes.Boss
			and mainStageNumber >= encounter.MinStage
			and mainStageNumber <= encounter.MaxStage then
			table.insert(eligible, encounter)
		end
	end

	return eligible
end

return EncounterConfig
