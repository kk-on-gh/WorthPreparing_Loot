local _, L = ...

-- a star on the quest rewards this character wants: the quest window, the quest log and the map
local STAR = "auctionhouse-icon-favorite"
local stars = setmetatable({}, { __mode = "k" })
local hooked

local function rewardID(button)
	local kind, i = button.type, button:GetID()
	local id, link
	if QuestInfoFrame.questLog then
		local info = kind == "choice" and GetQuestLogChoiceInfo or GetQuestLogRewardInfo
		id = info and select(6, info(i))
		link = GetQuestLogItemLink and GetQuestLogItemLink(kind, i)
	else
		id = GetQuestItemInfo and select(6, GetQuestItemInfo(kind, i))
		link = GetQuestItemLink and GetQuestItemLink(kind, i)
	end
	return tonumber(id) or (link and tonumber(link:match("item:(%d+)")))
end

local function star(button)
	if not stars[button] then
		local holder = CreateFrame("Frame", nil, button)
		holder:SetAllPoints()
		holder:Hide()
		-- above skins' borders and other addons' upgrade arrows, which take the top left
		holder:SetFrameLevel(button:GetFrameLevel() + 10)
		local tex = holder:CreateTexture(nil, "OVERLAY", nil, 7)
		tex:SetAtlas(STAR)
		tex:SetSize(22, 22)
		tex:SetPoint("CENTER", button.Icon or button, "TOPRIGHT", -2, -2)
		-- an additive copy brightens the atlas's dull gold
		local glow = holder:CreateTexture(nil, "OVERLAY", nil, 7)
		glow:SetAtlas(STAR)
		glow:SetAllPoints(tex)
		glow:SetBlendMode("ADD")
		glow:SetVertexColor(1, 0.9, 0.2, 0.8)
		stars[button] = holder
	end
	return stars[button]
end

local function hideAll()
	for _, holder in pairs(stars) do
		holder:Hide()
	end
end

local function update()
	hideAll()
	if not L.db.questStars then
		return
	end
	local rewards = QuestInfoFrame and QuestInfoFrame.rewardsFrame
	if not (rewards and rewards.RewardButtons) then
		return
	end
	for _, button in ipairs(rewards.RewardButtons) do
		if button:IsShown() and button.objectType == "item" and (button.type == "choice" or button.type == "reward") then
			local id = rewardID(button)
			if id and L.IsWanted(id) then
				star(button):Show()
			end
		end
	end
end

-- hooked the first time it's on; off hides the stars
function L.ApplyQuestStars()
	if L.db.questStars and not hooked and type(QuestInfo_Display) == "function" then
		hooked = true
		hooksecurefunc("QuestInfo_Display", update)
	end
	local rewards = QuestInfoFrame and QuestInfoFrame.rewardsFrame
	if L.db.questStars and rewards and rewards:IsVisible() then
		update()
	else
		hideAll()
	end
end
