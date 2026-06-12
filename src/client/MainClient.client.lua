local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local CombatConfig = require(ReplicatedStorage:WaitForChild("ModuleScripts"):WaitForChild("CombatConfig"))

local function isOldDevHud(instance)
	if instance.Name == "RoguelikeDevHud" then
		return true
	end

	if not instance:IsA("ScreenGui") then
		return false
	end

	local title = instance:FindFirstChild("Title", true)
	return title ~= nil and title:IsA("TextLabel") and title.Text == "Roguelike Dev Console"
end

local function removeOldDevHud(container)
	if not container then
		return
	end

	for _, child in ipairs(container:GetChildren()) do
		if isOldDevHud(child) then
			warn(("[MainClient] Removing old dev HUD: %s"):format(child:GetFullName()))
			child:Destroy()
		end
	end
end

removeOldDevHud(playerGui)
removeOldDevHud(StarterGui)

playerGui.ChildAdded:Connect(function(child)
	if isOldDevHud(child) then
		task.defer(function()
			if child.Parent then
				warn(("[MainClient] Removing late old dev HUD: %s"):format(child:GetFullName()))
				child:Destroy()
			end
		end)
	end
end)

StarterGui.ChildAdded:Connect(function(child)
	if isOldDevHud(child) then
		task.defer(function()
			if child.Parent then
				warn(("[MainClient] Removing late old dev HUD from StarterGui: %s"):format(child:GetFullName()))
				child:Destroy()
			end
		end)
	end
end)

task.delay(1, function()
	removeOldDevHud(playerGui)
	removeOldDevHud(StarterGui)
end)

task.delay(3, function()
	removeOldDevHud(playerGui)
	removeOldDevHud(StarterGui)
end)

local createPartyRemote = remotes:WaitForChild("CreateParty")
local joinPartyRemote = remotes:WaitForChild("JoinParty")
local leavePartyRemote = remotes:WaitForChild("LeaveParty")
local startRunRemote = remotes:WaitForChild("StartRun")
local attackRequestRemote = remotes:WaitForChild("AttackRequest")
local partyUpdatedRemote = remotes:WaitForChild("PartyUpdated")
local partyListUpdatedRemote = remotes:WaitForChild("PartyListUpdated")
local runUpdatedRemote = remotes:WaitForChild("RunUpdated")
local showEncounterChoicesRemote = remotes:WaitForChild("ShowEncounterChoices")
local selectEncounterRemote = remotes:WaitForChild("SelectEncounter")
local encounterSelectedRemote = remotes:WaitForChild("EncounterSelected")
local runStatsUpdatedRemote = remotes:WaitForChild("RunStatsUpdated")
local rewardGrantedRemote = remotes:WaitForChild("RewardGranted")

local function waitForUi(parent, childName)
	if not parent then
		return nil
	end

	local child = parent:WaitForChild(childName, 5)
	if not child then
		warn(("[MainClient] Missing UI object: %s.%s"):format(parent:GetFullName(), childName))
	end

	return child
end

local function bindGui(guiName, childNames)
	local gui = waitForUi(playerGui, guiName)
	local mainFrame = waitForUi(gui, "MainFrame")
	local bindings = {
		Gui = gui,
		MainFrame = mainFrame,
	}

	for _, childName in ipairs(childNames) do
		bindings[childName] = waitForUi(mainFrame, childName)
	end

	return bindings
end

local function bindPartyGui()
	local gui = waitForUi(playerGui, "PartyGui")
	local openPartyMenu = waitForUi(gui, "OpenPartyMenu")
	local partyTemplate = waitForUi(gui, "PartyTemplate")
	local mainFrame = waitForUi(gui, "MainFrame")

	return {
		Gui = gui,
		OpenPartyMenu = openPartyMenu,
		OpenPartyButton = waitForUi(openPartyMenu, "OpenPartyButton"),
		PartyTemplate = partyTemplate,
		MainFrame = mainFrame,
		OpenPartiesFrame = waitForUi(mainFrame, "OpenPartiesFrame"),
		CreatePartyButton = waitForUi(mainFrame, "CreatePartyButton"),
		ClosePartyMenuButton = waitForUi(mainFrame, "ClosePartyMenuButton"),
		SearchPartyBox = waitForUi(mainFrame, "SearchPartyBox"),
	}
end

local PartyGui = bindPartyGui()

local EncounterChoiceGui = bindGui("EncounterChoiceGui", {
	"RegionLabel",
	"ProgressLabel",
	"PromptLabel",
	"Choice1Button",
	"Choice2Button",
	"Choice3Button",
	"StatusLabel",
})

local RunHudGui = bindGui("RunHudGui", {
	"RunLabel",
	"StageLabel",
	"DamageLabel",
	"HealthLabel",
	"SpeedLabel",
	"PotionLabel",
})

local RewardPopupGui = bindGui("RewardPopupGui", {
	"RewardTitleLabel",
	"RewardDescriptionLabel",
	"ContinueButton",
})

local currentParty = nil
local currentRun = nil
local currentStats = {}
local availableParties = {}
local encounterChoices = {}
local selectedEncounter = nil
local partyBrowserOpen = false
local activePartyPanel = nil

local function setVisible(instance, visible)
	if instance then
		instance.Visible = visible
	end
end

local function setText(instance, text)
	if instance and (instance:IsA("TextLabel") or instance:IsA("TextButton") or instance:IsA("TextBox")) then
		instance.Text = text
	end
end

local function setPlaceholder(instance, text)
	if instance and instance:IsA("TextBox") then
		instance.PlaceholderText = text
	end
end

local function setButtonEnabled(button, enabled)
	if not button then
		return
	end

	button.Active = enabled
	button.AutoButtonColor = enabled
	button.TextTransparency = enabled and 0 or 0.35
end

local function numberValue(value)
	return typeof(value) == "number" and value or 0
end

local function formatSigned(value)
	value = numberValue(value)

	if value > 0 then
		return "+" .. tostring(value)
	end

	return tostring(value)
end

local function isLeader()
	return currentParty ~= nil and currentParty.leaderName == player.Name
end

local function hasActiveRun()
	return currentRun ~= nil and currentRun.runActive == true
end

local function isPartyRunning()
	return hasActiveRun() or (currentParty ~= nil and currentParty.isAvailable == false)
end

local function isInCombatStage()
	if not hasActiveRun() then
		return false
	end

	local encounterType = currentRun.CurrentEncounterType or currentRun.currentStageType
	return encounterType == "Combat" or encounterType == "Elite" or encounterType == "Boss"
end

local function isChoosingEncounter()
	return hasActiveRun() and currentRun.WaitingForChoice == true
end

local function getProgressText()
	if not currentRun then
		return "No active run"
	end

	local regionName = currentRun.RegionDisplayName or "Region"
	local stageNumber = currentRun.MainStageNumber or currentRun.currentStageIndex or 1
	local totalStages = currentRun.TotalMainStages or 6

	return ("%s - Stage %d/%d"):format(regionName, stageNumber, totalStages)
end

local function updateRunStats(stats)
	currentStats = stats or currentStats or {}

	setText(RunHudGui.DamageLabel, "Damage " .. formatSigned(currentStats.BonusDamage))
	setText(RunHudGui.HealthLabel, "Health " .. formatSigned(currentStats.MaxHealthBonus))
	setText(RunHudGui.SpeedLabel, "Speed " .. formatSigned(currentStats.MoveSpeedBonus))
	setText(RunHudGui.PotionLabel, "Potions: " .. tostring(numberValue(currentStats.Potions)))
end

local function showRewardPopup(payload)
	if not RewardPopupGui.MainFrame then
		return
	end

	payload = payload or {}
	setText(RewardPopupGui.RewardTitleLabel, payload.title or "Reward")
	setText(RewardPopupGui.RewardDescriptionLabel, payload.description or "Your party gained a run reward.")
	setVisible(RewardPopupGui.MainFrame, true)

	if payload.stats then
		updateRunStats(payload.stats)
	end
end

local function clearDynamicPartyButtons()
	if not PartyGui.OpenPartiesFrame then
		return
	end

	for _, child in ipairs(PartyGui.OpenPartiesFrame:GetChildren()) do
		if child:GetAttribute("DynamicPartyBrowserEntry") == true then
			child:Destroy()
		end
	end
end

local function createOpenPartyButton(party, layoutOrder)
	local button = Instance.new("TextButton")
	button.Name = "OpenParty_" .. tostring(party.id)
	button:SetAttribute("DynamicPartyBrowserEntry", true)
	button.AutoButtonColor = true
	button.BackgroundColor3 = Color3.fromRGB(35, 43, 56)
	button.BorderSizePixel = 0
	button.Font = Enum.Font.GothamSemibold
	button.LayoutOrder = layoutOrder
	button.Size = UDim2.new(1, 0, 0, 42)
	button.Text = ("%s's Party - %d/%d"):format(
		party.leaderName,
		party.memberCount or #(party.memberNames or {}),
		party.maxMembers or 4
	)
	button.TextColor3 = Color3.fromRGB(245, 248, 252)
	button.TextSize = 14
	button.TextWrapped = true
	button.Parent = PartyGui.OpenPartiesFrame

	button.Activated:Connect(function()
		if not currentParty and party.isAvailable ~= false and party.isFull ~= true then
			joinPartyRemote:FireServer(party.leaderName)
		end
	end)

	return button
end

local function createEmptyPartyLabel()
	local label = Instance.new("TextLabel")
	label.Name = "EmptyPartyList"
	label:SetAttribute("DynamicPartyBrowserEntry", true)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Gotham
	label.LayoutOrder = 1
	label.Size = UDim2.new(1, 0, 0, 42)
	label.Text = "No open parties found."
	label.TextColor3 = Color3.fromRGB(170, 180, 195)
	label.TextSize = 14
	label.TextWrapped = true
	label.Parent = PartyGui.OpenPartiesFrame
end

local function renderPartyList()
	clearDynamicPartyButtons()

	if not PartyGui.OpenPartiesFrame then
		return
	end

	local searchText = ""
	if PartyGui.SearchPartyBox and PartyGui.SearchPartyBox:IsA("TextBox") then
		searchText = string.lower(string.gsub(PartyGui.SearchPartyBox.Text, "^%s*(.-)%s*$", "%1"))
	end

	local joinableParties = {}
	for _, party in ipairs(availableParties) do
		local matchesSearch = searchText == ""
			or string.find(string.lower(party.leaderName or ""), searchText, 1, true) ~= nil

		if not matchesSearch then
			for _, memberName in ipairs(party.memberNames or {}) do
				if string.find(string.lower(memberName), searchText, 1, true) then
					matchesSearch = true
					break
				end
			end
		end

		if not currentParty
			and party.leaderName ~= player.Name
			and party.isAvailable ~= false
			and party.isFull ~= true
			and matchesSearch then
			table.insert(joinableParties, party)
		end
	end

	for index, party in ipairs(joinableParties) do
		createOpenPartyButton(party, index)
	end

	if #joinableParties == 0 then
		createEmptyPartyLabel()
	end
end

local function destroyActivePartyPanel()
	if activePartyPanel then
		activePartyPanel:Destroy()
		activePartyPanel = nil
	end
end

local function getMemberRecords()
	if currentParty and currentParty.members then
		return currentParty.members
	end

	local records = {}
	for _, memberName in ipairs(currentParty and currentParty.memberNames or {}) do
		table.insert(records, {
			name = memberName,
			class = "Adventurer",
			level = 1,
		})
	end

	return records
end

local function renderActivePartyPanel()
	destroyActivePartyPanel()

	if not currentParty or not PartyGui.PartyTemplate or isPartyRunning() then
		return
	end

	local panel = PartyGui.PartyTemplate:Clone()
	panel.Name = "ActivePartyPanel"
	panel:SetAttribute("DynamicActivePartyPanel", true)
	panel.Visible = true
	panel.Parent = PartyGui.Gui
	activePartyPanel = panel

	local playerListFrame = waitForUi(panel, "PlayerListFrame")
	local slotTemplate = waitForUi(playerListFrame, "PlayerSlotTemplate")

	if slotTemplate then
		slotTemplate.Visible = false

		for index, member in ipairs(getMemberRecords()) do
			local slot = slotTemplate:Clone()
			slot.Name = "PlayerSlot_" .. tostring(member.userId or index)
			slot:SetAttribute("DynamicPlayerSlot", true)
			slot.LayoutOrder = index
			slot.Visible = true
			slot.Parent = playerListFrame

			local nameLabel = waitForUi(slot, "NameLabel")
			local levelLabel = waitForUi(slot, "LevelLabel")
			local leaderSuffix = member.name == currentParty.leaderName and " (Leader)" or ""

			setText(nameLabel, tostring(member.name or "Unknown") .. leaderSuffix)
			setText(levelLabel, ("%s %s"):format(
				tostring(member.class or "Adventurer"),
				tostring(member.level or 1)
			))
		end
	end

	local leaveButton = waitForUi(panel, "LeavePartyButton")
	local startButton = waitForUi(panel, "StartRunButton")

	if leaveButton then
		leaveButton.Activated:Connect(function()
			if currentParty and not hasActiveRun() then
				leavePartyRemote:FireServer()
			end
		end)
	end

	if startButton then
		startButton.Visible = isLeader()
		setButtonEnabled(startButton, isLeader())
		startButton.Activated:Connect(function()
			if currentParty and isLeader() and not hasActiveRun() then
				startRunRemote:FireServer()
			end
		end)
	end
end

local function renderPartyUi()
	local activeRun = isPartyRunning()

	if PartyGui.PartyTemplate then
		PartyGui.PartyTemplate.Visible = false
	end

	setVisible(PartyGui.OpenPartyButton, not activeRun)
	setVisible(PartyGui.MainFrame, partyBrowserOpen and currentParty == nil and not activeRun)

	if currentParty and not activeRun then
		partyBrowserOpen = false
		setVisible(PartyGui.MainFrame, false)
		renderActivePartyPanel()
	else
		destroyActivePartyPanel()
	end

	renderPartyList()
end

local function selectEncounter(choice)
	if not choice or not isChoosingEncounter() or not isLeader() then
		return
	end

	selectedEncounter = choice.Id
	setText(EncounterChoiceGui.StatusLabel, "Selecting " .. choice.DisplayName .. "...")
	selectEncounterRemote:FireServer(choice.Id)
end

local function renderEncounterChoices()
	if not EncounterChoiceGui.MainFrame then
		return
	end

	local choosing = isChoosingEncounter()
	local canSelect = choosing and isLeader()
	setVisible(EncounterChoiceGui.MainFrame, choosing)
	setText(EncounterChoiceGui.RegionLabel, currentRun and (currentRun.RegionDisplayName or "Region") or "Region")
	setText(EncounterChoiceGui.ProgressLabel, getProgressText())
	setText(EncounterChoiceGui.PromptLabel, canSelect and "Choose the next path." or "Waiting for the party leader.")

	if selectedEncounter then
		setText(EncounterChoiceGui.StatusLabel, "Selected: " .. selectedEncounter)
	elseif choosing then
		setText(EncounterChoiceGui.StatusLabel, canSelect and "Pick one encounter." or "Only the leader can choose.")
	else
		setText(EncounterChoiceGui.StatusLabel, "")
	end

	local buttons = {
		EncounterChoiceGui.Choice1Button,
		EncounterChoiceGui.Choice2Button,
		EncounterChoiceGui.Choice3Button,
	}

	for index, button in ipairs(buttons) do
		local choice = encounterChoices[index]

		if button then
			if choice then
				setText(button, ("%s\n%s"):format(choice.DisplayName, choice.Description))
				button.Visible = true
				setButtonEnabled(button, canSelect)
			else
				setText(button, "-")
				button.Visible = index == 1 and choosing
				setButtonEnabled(button, false)
			end
		end
	end
end

local function renderRunHud()
	if not RunHudGui.MainFrame then
		return
	end

	local activeRun = hasActiveRun()
	setVisible(RunHudGui.MainFrame, activeRun)

	if activeRun then
		setText(RunHudGui.RunLabel, getProgressText())
		setText(RunHudGui.StageLabel, "Encounter: " .. tostring(currentRun.CurrentEncounterType or currentRun.currentStageType or "-"))
	else
		setText(RunHudGui.RunLabel, "No active run")
		setText(RunHudGui.StageLabel, "Stage: -")
	end

	updateRunStats(currentStats)
end

local function updateUi()
	renderPartyUi()
	renderEncounterChoices()
	renderRunHud()
end

local function requestAttack()
	if isInCombatStage() then
		attackRequestRemote:FireServer()
	end
end

if PartyGui.OpenPartyButton then
	PartyGui.OpenPartyButton.Activated:Connect(function()
		if isPartyRunning() then
			return
		end

		if currentParty then
			renderActivePartyPanel()
		else
			partyBrowserOpen = true
			renderPartyUi()
		end
	end)
end

if PartyGui.ClosePartyMenuButton then
	PartyGui.ClosePartyMenuButton.Activated:Connect(function()
		partyBrowserOpen = false
		setVisible(PartyGui.MainFrame, false)
	end)
end

if PartyGui.CreatePartyButton then
	PartyGui.CreatePartyButton.Activated:Connect(function()
		if not currentParty and not isPartyRunning() then
			setButtonEnabled(PartyGui.CreatePartyButton, false)
			createPartyRemote:FireServer()
		end
	end)
end

if PartyGui.SearchPartyBox and PartyGui.SearchPartyBox:IsA("TextBox") then
	PartyGui.SearchPartyBox:GetPropertyChangedSignal("Text"):Connect(function()
		renderPartyList()
	end)
end

local encounterButtons = {
	EncounterChoiceGui.Choice1Button,
	EncounterChoiceGui.Choice2Button,
	EncounterChoiceGui.Choice3Button,
}

for index, button in ipairs(encounterButtons) do
	if button then
		button.Activated:Connect(function()
			selectEncounter(encounterChoices[index])
		end)
	end
end

if RewardPopupGui.ContinueButton then
	RewardPopupGui.ContinueButton.Activated:Connect(function()
		setVisible(RewardPopupGui.MainFrame, false)
	end)
end

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end

	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
		or input.KeyCode == CombatConfig.AttackKeyCode then
		requestAttack()
	end
end)

partyUpdatedRemote.OnClientEvent:Connect(function(party)
	currentParty = party

	if currentParty then
		partyBrowserOpen = false
	else
		destroyActivePartyPanel()
	end

	setButtonEnabled(PartyGui.CreatePartyButton, currentParty == nil)
	updateUi()
end)

partyListUpdatedRemote.OnClientEvent:Connect(function(parties)
	availableParties = parties or {}
	renderPartyList()
end)

runUpdatedRemote.OnClientEvent:Connect(function(run)
	currentRun = run
	if currentRun and currentRun.PendingEncounterChoices then
		encounterChoices = currentRun.PendingEncounterChoices
	end

	if not isChoosingEncounter() then
		selectedEncounter = nil
	end

	updateUi()
end)

showEncounterChoicesRemote.OnClientEvent:Connect(function(payload)
	encounterChoices = payload and payload.choices or {}
	selectedEncounter = nil
	renderEncounterChoices()
end)

encounterSelectedRemote.OnClientEvent:Connect(function(choice)
	selectedEncounter = choice and choice.Id or nil
	renderEncounterChoices()
end)

runStatsUpdatedRemote.OnClientEvent:Connect(function(stats)
	updateRunStats(stats)
end)

rewardGrantedRemote.OnClientEvent:Connect(function(payload)
	showRewardPopup(payload)
end)

setVisible(EncounterChoiceGui.MainFrame, false)
setVisible(RunHudGui.MainFrame, false)
setVisible(RewardPopupGui.MainFrame, false)
updateRunStats({})
updateUi()
