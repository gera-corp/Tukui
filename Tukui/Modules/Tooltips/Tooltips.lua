local T, C, L = unpack((select(2, ...)))

local Tooltip = T["Tooltips"]
local HealthBar = GameTooltipStatusBar
local GetMouseFocus = GetMouseFocus or GetMouseFoci
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemQualityColor = (C_Item and C_Item.GetItemQualityColor) or GetItemQualityColor
local GetDetailedItemLevelInfo = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo

local Classification = {
	worldboss = "|cffAF5050B |r",
	rareelite = "|cffAF5050R+ |r",
	elite = "|cffAF5050+ |r",
	rare = "|cffAF5050R |r",
}

Tooltip.BackdropStyle = {
	bgFile = C.Medias.Blank,
}

function Tooltip:CreateAnchor()
	self.Anchor = CreateFrame("Frame", "TukuiTooltipAnchor", UIParent)
	self.Anchor:SetSize(200, 21)
	self.Anchor:SetFrameStrata("TOOLTIP")
	self.Anchor:SetFrameLevel(20)
	self.Anchor:SetClampedToScreen(true)
	self.Anchor:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -28, 240)
	self.Anchor:SetMovable(true)
end

function Tooltip:SetTooltipDefaultAnchor(parent)
	local Anchor = Tooltip.Anchor

	if (C.Tooltips.MouseOver) then
		if (parent ~= UIParent) then
			self:ClearAllPoints()
			self:SetPoint("BOTTOMRIGHT", Anchor, "TOPRIGHT", 0, 9)
		else
			self:SetOwner(parent, "ANCHOR_CURSOR")
		end
	else
		self:ClearAllPoints()
		self:SetPoint("BOTTOMRIGHT", Anchor, "TOPRIGHT", 0, 9)
	end
end

function Tooltip:GetTextColor(unit)
	if (not unit) then
		return
	end

	if (UnitIsPlayer(unit)) then
		local Class = select(2, UnitClass(unit))
		local Color = not (issecretvalue and issecretvalue(Class)) and Class and T.Colors.class[Class]

		if (not Color) then
			return
		end

		local Hex = T.RGBToHex(unpack(T.Colors.class[Class]))

		return Hex, Color.r, Color.g, Color.b
	else
		local Reaction = UnitReaction(unit, "player")
		local Color = not (issecretvalue and issecretvalue(Reaction)) and Reaction and T.Colors.reaction[Reaction]

		if (not Color) then
			return
		end

		local Hex = T.RGBToHex(unpack(Color))

		return Hex, Color.r, Color.g, Color.b
	end
end

-- On this client Blizzard passes a *secret* unit token for world tooltips; addon code can't
-- use it. It's the unit under the cursor, so fall back to "mouseover" (not secret) or nil.
local IsSecret = function(Value)
	return issecretvalue and issecretvalue(Value)
end

local SafeUnit = function(Unit)
	if IsSecret(Unit) then
		return UnitExists("mouseover") and "mouseover" or nil
	end

	return Unit
end

function Tooltip:OnTooltipSetUnit()
	local NumLines = self:NumLines()
	local GetMouseFocus = GetMouseFocus()
	local Unit = SafeUnit((select(2, self:GetUnit()))) or (GetMouseFocus and GetMouseFocus.GetAttribute and SafeUnit(GetMouseFocus:GetAttribute("unit")))

	if (not Unit) and (UnitExists("mouseover")) then
		Unit = "mouseover"
	end

	if (not Unit) then
		self:Hide()

		return
	end

	if (UnitIsUnit(Unit, "mouseover")) then
		Unit = "mouseover"
	end

	local Line1 = GameTooltipTextLeft1
	local Race = UnitRace(Unit)
	local Class = UnitClass(Unit)
	local Level = UnitLevel(Unit)
	local Guild, GuildRankName, _, GuildRealm = GetGuildInfo(Unit)
	local Name, Realm = UnitName(Unit)
	local CreatureType = UnitCreatureType(Unit)
	local CreatureClassification = UnitClassification(Unit)
	local Relationship = UnitRealmRelationship(Unit);
	local Title = UnitPVPName(Unit)
	local IsEnemy = UnitIsEnemy("player", Unit)
	local Color = Tooltip:GetTextColor(Unit) or "|CFFFFFFFF"
	local R, G, B = GetQuestDifficultyColor(Level).r, GetQuestDifficultyColor(Level).g, GetQuestDifficultyColor(Level).b

	if Name then
		local Extra = ""

		if (UnitIsPlayer(Unit) and not Realm) then
			Realm = T.MyRealm
		end

		if Realm then
			local RealmColor = IsEnemy and "|cffDE5E5E" or "|cff4AAB4D"

			Extra = RealmColor.."["..Realm.."]|r"
		end

		if C.Tooltips.DisplayTitle and Title then
			Name = Title
		end

		Line1:SetFormattedText("%s%s%s %s", Color, Name, "|r", Extra)
	end

	if (UnitIsPlayer(Unit) and UnitIsFriend("player", Unit)) then
		if T.IsAFK(Unit) then
			self:AppendText((" %s"):format(CHAT_FLAG_AFK))
		elseif T.IsDND(Unit) then
			self:AppendText((" %s"):format(CHAT_FLAG_DND))
		end
	end

	local Offset = 2

	for i = Offset, NumLines do
		local Line = _G["GameTooltipTextLeft"..i]

		if (UnitIsPlayer(Unit) and Guild) then
			if (Line and Line:GetText() and Line:GetText():find(Guild)) then
				Line:SetText("|cff00ff00"..Guild.."|r")
			end
		end

		if (Line and Line:GetText() and Line:GetText():find("^" .. LEVEL)) then
			if (UnitIsPlayer(Unit) and Race) then
				Line:SetFormattedText("|cff%02x%02x%02x%s|r %s %s%s", R * 255, G * 255, B * 255, Level > 0 and Level or "|cffAF5050??|r", Race, Color, Class .."|r")
			else
				Line:SetFormattedText("|cff%02x%02x%02x%s|r %s%s", R * 255, G * 255, B * 255, Level > 0 and Level or "|cffAF5050??|r", Classification[CreatureClassification] or "", CreatureType or "" .."|r")
			end

			break
		end
	end

	if (UnitExists(Unit .. "target")) then
		local UnitTarget = Unit.."target"
		local Class = select(2, UnitClass(UnitTarget))
		local Reaction = UnitReaction(UnitTarget, "player")
		local IsPlayer = UnitIsPlayer(UnitTarget)
		local R, G, B = 1, 1, 1

		-- target-of-target info can be secret: no boolean tests or table lookups with it
		if IsSecret(IsPlayer) or IsSecret(Class) then
			IsPlayer = false
		end

		if IsPlayer and Class and T.Colors.class[Class] then
			R, G, B = unpack(T.Colors.class[Class])
		elseif Reaction and not IsSecret(Reaction) and T.Colors.reaction[Reaction] then
			R, G, B = unpack(T.Colors.reaction[Reaction])
		end

		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(UnitName(Unit .. "target"), R, G, B)
	end

	if (C["Tooltips"].UnitHealthText) then
		Tooltip.SetHealthValue(HealthBar, Unit)
	end

	-- (was T.Classic only; this client runs the Mainline path but still has pet happiness)
	local GetPetHappiness = GetPetHappiness or (C_PetInfo and C_PetInfo.GetPetHappiness)

	if T.MyClass == "HUNTER" and Unit == "pet" and GetPetHappiness then
		local Happiness, DamagePercentage, LoyaltyRate = GetPetHappiness()

		if Happiness and T.Colors.happiness and T.Colors.happiness[Happiness] and LoyaltyRate then
			local Hex = T.RGBToHex(unpack(T.Colors.happiness[Happiness]))
			local Happy = ({"Unhappy", "Content", "Happy"})[Happiness]
			local Loyalty = LoyaltyRate > 0 and "gaining" or "losing"

			GameTooltip:AddLine(" ")
			GameTooltip:AddLine("Pet is " .. Hex .. Happy .. "|r", 1, 1, 1)
			GameTooltip:AddLine("Pet is doing " .. Hex .. DamagePercentage .. "%|r damage", 1, 1, 1)
			GameTooltip:AddLine("Pet is " .. Hex .. Loyalty .. "|r loyalty", 1, 1, 1)
		end
	end
end

function Tooltip:SetUnitBorderColor()
	local Unit = SafeUnit(self)
	local R, G, B
	local GameTooltip = GameTooltip

	if not Unit then
		return
	end

	local Reaction = UnitReaction(Unit, "player")
	local Player = UnitIsPlayer(Unit)
	local Friend = UnitIsFriend("player", Unit)

	-- reaction / player / friend can be secret too: keep the default border then
	if IsSecret(Reaction) or IsSecret(Player) or IsSecret(Friend) then
		return
	end

	if Player and Friend then
		local Class = select(2, UnitClass(Unit))

		if IsSecret(Class) or not T.Colors.class[Class] then
			return
		end

		local Color = T.Colors.class[Class]

		R, G, B = Color[1], Color[2], Color[3]

		HealthBar:SetStatusBarColor(R, G, B)
			if HealthBar.Backdrop then
				HealthBar.Backdrop:SetBorderColor(R, G, B)
			end
			if GameTooltip.Backdrop then
				GameTooltip.Backdrop:SetBorderColor(R, G, B)
			end
		elseif Reaction then
		local Color = T.Colors.reaction[Reaction]

		R, G, B = Color[1], Color[2], Color[3]

		HealthBar:SetStatusBarColor(R, G, B)
			if HealthBar.Backdrop then
				HealthBar.Backdrop:SetBorderColor(R, G, B)
			end
			if GameTooltip.Backdrop then
				GameTooltip.Backdrop:SetBorderColor(R, G, B)
			end
		end
end

function Tooltip:Skin()
	if self:IsForbidden() then
		return
	end

	if (not self.IsSkinned) then
		self:StripTextures()
		self:CreateBackdrop()
		self:CreateShadow()

		if self.NineSlice then
			self.NineSlice:SetAlpha(0)
		end

		self.IsSkinned = true
	end
end

function Tooltip:SkinHealthBar()
	HealthBar:SetScript("OnValueChanged", self.OnValueChanged)
	HealthBar:SetStatusBarTexture(T.GetTexture(C["Textures"].TTHealthTexture))
	HealthBar:CreateBackdrop()
	HealthBar:ClearAllPoints()
	HealthBar:SetPoint("BOTTOMLEFT", HealthBar:GetParent(), "TOPLEFT", 0, 4)
	HealthBar:SetPoint("BOTTOMRIGHT", HealthBar:GetParent(), "TOPRIGHT", 0, 4)
	HealthBar.Backdrop:CreateShadow()

	if C["Tooltips"].UnitHealthText then
		HealthBar.Text = HealthBar:CreateFontString(nil, "OVERLAY")
		HealthBar.Text:SetFontObject(T.GetFont(C["Tooltips"].HealthFont))
		HealthBar.Text:SetPoint("CENTER", HealthBar, "CENTER", 0, 6)
	end
end

function Tooltip:SetItemBorderColor(tooltip)
	local Tooltip = tooltip
	local Link = Tooltip.GetItem and select(2, Tooltip:GetItem())
	local R, G, B
	local Backdrop = tooltip.Backdrop

	if Backdrop then
		if Link then
			local Quality = select(3, GetItemInfo(Link))

			if Quality then
				R, G, B = GetItemQualityColor(Quality)
			else
				R, G, B = unpack(C["General"].BorderColor)
			end

			Backdrop:SetBorderColor(R, G, B)
		else
			Backdrop:SetBorderColor(unpack(C["General"].BorderColor))
		end
	end
end

function Tooltip:OnTooltipSetItem()
	if IsShiftKeyDown() then
		local Link = self.GetItem and select(2, self:GetItem())

		if Link and not IsSecret(Link) and Link:match(":(%w+)") then
			local ID = "|cFFCA3C3CID|r "..Link:match(":(%w+)")
			local Level = GetDetailedItemLevelInfo and GetDetailedItemLevelInfo(Link) or 1
			local Text = "|cFFCA3C3C"..ITEM_LEVEL_ABBR.."|r "..Level

			self:AddLine(" ")
			self:AddDoubleLine(ID, Text)
		end
	end

	if C.Tooltips.ItemBorderColor then
		Tooltip:SetItemBorderColor(self)
	end
end

-- Chat link window (ItemRefTooltip): the icon of the linked item or spell on its left,
-- easier to recognize at a glance than the name
-- (after Blizzard's SetItemRef, run by a click on a chat link)
function Tooltip.SetLinkIcon(Link)
	local self = ItemRefTooltip
	local Texture

	if type(Link) == "string" and not IsSecret(Link) and self:IsShown() then
		local Kind, ID = Link:match("^(%a+):(%d+)")

		ID = tonumber(ID)

		if Kind == "item" and ID then
			Texture = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(ID)) or (GetItemIcon and GetItemIcon(ID))
		elseif Kind == "spell" and ID then
			Texture = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(ID)
		end
	end

	local Icon = self.TukuiLinkIcon

	if IsSecret(Texture) or not Texture then
		if Icon then
			Icon:Hide()
		end

		return
	end

	if not Icon then
		Icon = CreateFrame("Frame", nil, self)
		Icon:SetSize(38, 38)
		Icon:SetPoint("TOPRIGHT", self, "TOPLEFT", -4, 0)
		Icon:CreateBackdrop()
		Icon:CreateShadow()

		-- on the backdrop frame, above its background (which covers Icon's own layers)
		Icon.Texture = Icon.Backdrop:CreateTexture(nil, "OVERLAY")
		Icon.Texture:SetInside(Icon.Backdrop, 1, 1)
		Icon.Texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)

		self.TukuiLinkIcon = Icon
	end

	Icon.Texture:SetTexture(Texture)
	Icon:Show()
end

function Tooltip:SetHealthValue(unit)
	local IsDead = UnitIsDeadOrGhost(unit)
	local Health, MaxHealth = UnitHealth(unit), UnitHealthMax(unit)

	-- Health of many units is secret on this client: an addon can't compare or format
	-- it (and trying taints Blizzard's tooltip code), so show no text for those.
	if issecretvalue and (issecretvalue(IsDead) or issecretvalue(Health) or issecretvalue(MaxHealth)) then
		self.Text:SetText("")

		return
	end

	if (IsDead) then
		self.Text:SetText(DEAD)
	else
		local String = (Health and MaxHealth and T.ShortValue(Health).." / "..T.ShortValue(MaxHealth)) or "???"

		if not self.Text:IsShown() then
			self.Text:Show()
		end

		self.Text:SetText(String)
	end
end

function Tooltip:OnValueChanged()
	if (not C["Tooltips"].UnitHealthText) then
		return
	end

	local unit = SafeUnit(select(2, self:GetParent():GetUnit()))

	if (not unit) and GetMouseFocus then
		local GMF = GetMouseFocus()

		if (GMF and GMF.GetAttribute and GMF:GetAttribute("unit")) then
			unit = SafeUnit(GMF:GetAttribute("unit"))
		end
	end

	if not unit then
		return
	end

	Tooltip.SetHealthValue(HealthBar, unit)
end

function Tooltip:HideInCombat(event)
	if (event == "PLAYER_REGEN_DISABLED" or InCombatLockdown()) then
		GameTooltip_Hide()
	end
end

function Tooltip:SetCompareItemBorderColor()
	for i = 1, 2 do
		local TT = _G["ShoppingTooltip"..i]

		if TT:IsShown() then
			local FrameLevel = GameTooltip:GetFrameLevel()
			local Item = TT.GetItem and select(2, TT:GetItem())

			if FrameLevel == TT:GetFrameLevel() then
				TT:SetFrameLevel(i + 1)
			end

			if Item then
				local Quality = select(3, GetItemInfo(Item))

				if Quality then
					local R, G, B = GetItemQualityColor(Quality)

					TT.Backdrop:SetBorderColor(R, G, B)
				else
					TT.Backdrop:SetBorderColor(unpack(C["General"].BorderColor))
				end
			end
		end
	end
end

function Tooltip:ResetBorderColor()
	if self ~= GameTooltip then
		return
	end

	if self.Backdrop then
		self.Backdrop:SetBorderColor(unpack(C["General"].BorderColor))
	end

	if HealthBar and HealthBar.Backdrop then
		HealthBar.Backdrop:SetBorderColor(0, 1, 0)

		if HealthBar.Text then
			HealthBar.Text:Hide()
		end

		HealthBar:SetStatusBarColor(unpack(T.Colors.reaction[8]))
	end
end

function Tooltip:SetBackdropStyle()
	self:SetBackdrop(Tooltip.BackdropStyle)
	self:SetBackdropColor(unpack(C.General.BackdropColor))
	self:SetBackdropBorderColor(unpack(C.General.BackdropColor))
end

-- Clients with secret values (WoW Forever): Blizzard's default anchor follows its tooltip
-- container, so move the container to Tukui's anchor instead of hooking the anchor function.
-- (The "anchor at mouse cursor" option needs that hook: not there.)
local GetDefaultContainer = function()
	return GameTooltipDefaultContainer or SharedTooltipDefaultContainer
end

function Tooltip:PlaceDefaultContainer()
	local Container = GetDefaultContainer()

	if not Container or InCombatLockdown() and Container:IsProtected() then
		return
	end

	local _, RelativeTo = Container:GetPoint(1)

	if RelativeTo ~= Tooltip.Anchor or Container:GetNumPoints() ~= 1 then
		Container:ClearAllPoints()
		Container:SetPoint("BOTTOMRIGHT", Tooltip.Anchor, "TOPRIGHT", 0, 9)
	end
end

function Tooltip:AddHooks()
	if ItemRefTooltip and type(SetItemRef) == "function" then
		hooksecurefunc("SetItemRef", self.SetLinkIcon)
	end

	-- Not on clients with secret values: Blizzard's action buttons anchor their tooltip
	-- through these functions while they update (mouse over a button), and after a hook the
	-- rest of the update runs tainted: every button's action and cooldown go tainted and
	-- "SetCooldown ... Secret values are only allowed during untainted execution" follows.
	if issecretvalue then
		local Placer = CreateFrame("Frame")

		Placer:RegisterEvent("PLAYER_ENTERING_WORLD")
		Placer:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
		Placer:RegisterEvent("PLAYER_REGEN_ENABLED")
		Placer:SetScript("OnEvent", function()
			-- after Edit Mode has placed its systems
			C_Timer.After(0, Tooltip.PlaceDefaultContainer)
		end)

		self:PlaceDefaultContainer()

		if C.Tooltips.UnitBorderColor then
			hooksecurefunc("GameTooltip_UnitColor", self.SetUnitBorderColor)
		end

		-- border back to default before a tooltip that isn't an item or a unit
		if (C.Tooltips.UnitBorderColor or C.Tooltips.ItemBorderColor) and TooltipDataProcessor and TooltipDataProcessor.AllTypes then
			TooltipDataProcessor.AddTooltipPostCall(TooltipDataProcessor.AllTypes, function(TT, Data)
				local Type = Data and Data.type

				if issecretvalue(Type) then
					return
				end

				if Type ~= Enum.TooltipDataType.Item and Type ~= Enum.TooltipDataType.Unit then
					Tooltip.ResetBorderColor(TT)
				end
			end)
		end
	else
		hooksecurefunc("GameTooltip_SetDefaultAnchor", self.SetTooltipDefaultAnchor)

		if C.Tooltips.UnitBorderColor then
			hooksecurefunc("GameTooltip_UnitColor", self.SetUnitBorderColor)
			hooksecurefunc("GameTooltip_ShowCompareItem", self.SetCompareItemBorderColor)
		end

		if C.Tooltips.UnitBorderColor or C.Tooltips.ItemBorderColor then
			hooksecurefunc("GameTooltip_ClearMoney", self.ResetBorderColor)
		end
	end

	if T.Retail and select(4, GetBuildInfo()) > 100000 then -- Need to be after prepatch.
		TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, self.OnTooltipSetItem)
		TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, self.OnTooltipSetUnit)
	else
			if self.OnTooltipSetUnit then
				pcall(function()
					GameTooltip:HookScript("OnTooltipSetUnit", self.OnTooltipSetUnit)
				end)
			end
			if self.OnTooltipSetItem then
				pcall(function()
					GameTooltip:HookScript("OnTooltipSetItem", self.OnTooltipSetItem)
				end)
			end
	end
end

function Tooltip:Enable()
	if (not C.Tooltips.Enable) then
		return
	end

	self:CreateAnchor()
	self:AddHooks()
	self:SkinHealthBar()

	if C.Tooltips.HideInCombat then
		self:RegisterEvent("PLAYER_REGEN_DISABLED")
		self:RegisterEvent("PLAYER_REGEN_ENABLED")
		self:RegisterEvent("UPDATE_MOUSEOVER_UNIT")

		self:SetScript("OnEvent", Tooltip.HideInCombat)
	end

	if C.Tooltips.AlwaysCompareItems then
		SetCVar("alwaysCompareItems", 1)
	else
		SetCVar("alwaysCompareItems", 0)
	end

	Tooltip.Skin(GameTooltip)
	Tooltip.Skin(ItemRefTooltip)
	Tooltip.Skin(EmbeddedItemTooltip)
	Tooltip.Skin(ShoppingTooltip1)
	Tooltip.Skin(ShoppingTooltip2)

	HealthBar:SetStatusBarColor(unpack(T.Colors.reaction[8]))
	HealthBar:Hide()

	if T.Retail then
		ItemRefTooltip.CloseButton:SkinCloseButton()
	end

	T.Movers:RegisterFrame(self.Anchor, "Tooltip")
end
