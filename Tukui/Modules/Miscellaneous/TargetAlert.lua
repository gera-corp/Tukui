local T, C, L = unpack((select(2, ...)))

local Miscellaneous = T["Miscellaneous"]
local Movers = T["Movers"]
local TargetAlert = CreateFrame("Frame")

-- Watch list of mobs (rares, totems...). When one of them shows up on a nameplate, a
-- bar with its name and health appears (with a sound and a chat line), and clicking it
-- targets the mob ("/targetexact name").
-- * /ta              add the current target
-- * /ta <name>       add a name; it matches any mob whose name contains it, case ignored
--                    (so "totem" catches every totem). Several at once: /ta name1, name2
-- * /ta del <name or number>, /ta list, /ta clear
-- * /ta timer <minutes> [name or number]   respawn timer (all names when none is given,
--                    0 turns it off). Every kill of such a mob gets a countdown bar of
--                    its own, and a sound plays when its time is up. The game doesn't
--                    tell respawn times, so they are set by hand. A death is seen while
--                    the mob's nameplate is there; countdowns survive /reload and logging
--                    out (they count real time).
--                    The place of the kill (your position then) is kept: the countdown
--                    bar shows its coordinates and your distance to it. Left click on it
--                    points the TomTom arrow there (when TomTom is loaded), right click
--                    drops the countdown.
-- Moved with /moveui like the other frames, or by dragging a bar with Alt held (out of
-- combat); a plain click targets.
-- Detection needs enemy (or all) nameplates on: a mob is seen once its nameplate is.
-- Clients with secret values: a name the client keeps secret can't be compared, such a
-- mob isn't detected.
-- Combat lockdown: the click buttons can't be shown, hidden, moved or retargeted in
-- combat, see Rebuild and Layout. In combat the bars stay where they were when it
-- started; unused ones are fully transparent but still clickable where they are.
local MAX_NAMES = 8
local MAX_DEATHS = 10
local BAR_SPACING = 3
local Width, Height = 200, 20

local function Known(Value)
	if issecretvalue and issecretvalue(Value) then
		return nil
	end

	return Value
end

-- string.lower only knows ASCII: Cyrillic letters (2 bytes in UTF-8) by hand
local function Lower(Text)
	Text = Text:lower()
	Text = Text:gsub("\208([\144-\159])", function(Byte) return "\208" .. string.char(Byte:byte() + 32) end) -- А-П
	Text = Text:gsub("\208([\160-\175])", function(Byte) return "\209" .. string.char(Byte:byte() - 32) end) -- Р-Я
	Text = Text:gsub("\208\129", "\209\145") -- Ё

	return Text
end

local function Print(...)
	print("|cffff8000Target Alert:|r", ...)
end

-- Alt + drag on a bar moves the whole frame (saved where /moveui saves it)
local function OnDragStart()
	if IsAltKeyDown() and not InCombatLockdown() then
		TargetAlert.Holder:StartMoving()
		TargetAlert.Moving = true
	end
end

local function OnDragStop()
	if not TargetAlert.Moving then
		return
	end

	local Holder = TargetAlert.Holder

	TargetAlert.Moving = nil
	Holder:StopMovingOrSizing()

	local Anchor1, Parent, Anchor2, X, Y = Holder:GetPoint()

	Parent = Parent or UIParent
	Holder:ClearAllPoints()
	Holder:SetPoint(Anchor1, Parent, Anchor2, X, Y)

	TukuiDatabase.Variables[T.MyRealm][T.MyName].Move[Holder:GetName()] = {Anchor1, Parent:GetName(), Anchor2, X, Y}
end

local function GetList()
	TukuiDatabase.TargetAlert = TukuiDatabase.TargetAlert or {}

	return TukuiDatabase.TargetAlert
end

-- Respawn times in minutes, by lower-case watched name
local function GetTimers()
	TukuiDatabase.TargetAlertTimers = TukuiDatabase.TargetAlertTimers or {}

	return TukuiDatabase.TargetAlertTimers
end

-- Running countdowns, one per kill: {Name, Key (lower-case watched name), Expires,
-- MapID, X, Y}, the place of the kill when known
local function GetDeaths()
	local Deaths = TukuiDatabase.TargetAlertDeaths or {}

	-- older saves kept one countdown per name, keyed by it
	local Old

	for Key in pairs(Deaths) do
		if type(Key) ~= "number" then
			Old = Old or {}
			Old[#Old + 1] = Key
		end
	end

	for _, Key in ipairs(Old or {}) do
		local Death = Deaths[Key]

		Deaths[Key] = nil
		Death.Key = Key
		table.insert(Deaths, Death)
	end

	TukuiDatabase.TargetAlertDeaths = Deaths

	return Deaths
end

-- Drop the countdowns of a watched name (all of them when Key is nil)
local function RemoveDeaths(Key)
	local Deaths = GetDeaths()

	for i = #Deaths, 1, -1 do
		if not Key or Deaths[i].Key == Key then
			table.remove(Deaths, i)
		end
	end
end

local function FormatTime(Seconds)
	Seconds = math.max(0, math.floor(Seconds))

	if Seconds >= 3600 then
		return format("%d:%02d:%02d", Seconds / 3600, Seconds % 3600 / 60, Seconds % 60)
	end

	return format("%d:%02d", Seconds / 60, Seconds % 60)
end

-- Your map position, nil where the client hides it (instances) or keeps it secret
local function PlayerPosition()
	local MapID = Known(C_Map.GetBestMapForUnit("player"))
	local Position = MapID and C_Map.GetPlayerMapPosition(MapID, "player")

	if not Position then
		return
	end

	local X, Y = Position:GetXY()

	if Known(X) and Known(Y) and (X > 0 or Y > 0) then
		return MapID, X, Y
	end
end

local function WorldPosition(MapID, X, Y)
	local Continent, Position = C_Map.GetWorldPosFromMapPos(MapID, CreateVector2D(X, Y))

	if Continent and Position then
		return Continent, Position:GetXY()
	end
end

-- Yards from you to a map point, nil when unknown (other continent, hidden position)
local function DistanceTo(MapID, X, Y)
	local MyMap, MyX, MyY = PlayerPosition()

	if not MyMap then
		return
	end

	local Continent1, X1, Y1 = WorldPosition(MapID, X, Y)
	local Continent2, X2, Y2 = WorldPosition(MyMap, MyX, MyY)

	if Continent1 and Continent1 == Continent2 then
		return math.sqrt((X1 - X2) ^ 2 + (Y1 - Y2) ^ 2)
	end
end

local function FormatCoords(X, Y)
	return format("%.1f, %.1f", X * 100, Y * 100)
end

-- Click on a countdown bar: left, TomTom arrow to the place of the kill; right, drop it
local function OnDeathClick(Button, MouseButton)
	local Death = Button.Death

	if IsAltKeyDown() or not Death then
		return
	end

	if MouseButton == "RightButton" then
		local Deaths = GetDeaths()

		for i = #Deaths, 1, -1 do
			if Deaths[i] == Death then
				table.remove(Deaths, i)
			end
		end

		TargetAlert:LayoutDeaths()

		return
	end

	if not Death.MapID then
		Print("the place where", Death.Name, "died is unknown")

		return
	end

	if not (TomTom and TomTom.AddWaypoint) then
		Print("TomTom is not loaded;", Death.Name, "died at", FormatCoords(Death.X, Death.Y))

		return
	end

	if TargetAlert.Waypoint and TomTom.RemoveWaypoint then
		TomTom:RemoveWaypoint(TargetAlert.Waypoint)
	end

	TargetAlert.Waypoint = TomTom:AddWaypoint(Death.MapID, Death.X, Death.Y, {
		title = Death.Name,
		from = "Tukui Target Alert",
		persistent = false,
		crazy = true,
	})
end

local function IsDead(Unit)
	return Known(UnitIsDead(Unit)) == true
end

-- Watched name matched by a nameplate unit, nil if none (or the name is secret)
function TargetAlert:Match(Unit)
	local Name = Known(UnitName(Unit))

	if not Name then
		return
	end

	Name = Lower(Name)

	for Index, Pattern in ipairs(GetList()) do
		if Name:find(Lower(Pattern), 1, true) then
			return Index
		end
	end
end

-- A name bar (secure, a click targets) or a countdown bar (plain, see OnDeathClick)
local function CreateBar(Name, Parent, Secure)
	local Button = CreateFrame("Button", Name, Parent, Secure and "SecureActionButtonTemplate" or nil)

	Button:SetSize(Width, Height)
	Button:SetPoint("TOP", Parent, "TOP", 0, 0)
	Button:RegisterForDrag("LeftButton")
	Button:SetScript("OnDragStart", OnDragStart)
	Button:SetScript("OnDragStop", OnDragStop)

	if Secure then
		Button:RegisterForClicks("AnyUp", "AnyDown")
	else
		Button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		Button:SetScript("OnClick", OnDeathClick)
	end
	Button:CreateBackdrop()
	Button:CreateShadow()

	local Health = CreateFrame("StatusBar", nil, Button)

	Health:SetInside(Button, 1, 1)
	Health:SetStatusBarTexture(C.Medias.Normal)
	Health:SetStatusBarColor(0.85, 0.25, 0.25)
	Health:SetMinMaxValues(0, 1)
	Health:SetValue(1)

	local Right = Health:CreateFontString(nil, "OVERLAY")

	Right:SetFontObject(T.GetFont(C.Misc.TimerBarsFont))
	Right:SetPoint("RIGHT", -4, 0)
	Right:SetJustifyH("RIGHT")

	local Text = Health:CreateFontString(nil, "OVERLAY")

	Text:SetFontObject(T.GetFont(C.Misc.TimerBarsFont))
	Text:SetPoint("LEFT", 4, 0)
	Text:SetPoint("RIGHT", Right, "LEFT", -4, 0)
	Text:SetJustifyH("LEFT")
	Text:SetWordWrap(false)

	local Highlight = Button:CreateTexture(nil, "HIGHLIGHT")

	Highlight:SetAllPoints(Health)
	Highlight:SetColorTexture(1, 1, 1, 0.15)

	Button.Health = Health
	Button.Name = Text
	Button.Right = Right
	Button:SetAlpha(0)
	Button:Hide()

	return Button
end

-- A bar showing a mob: its name and health (secret values are fine for both)
local function ShowMob(Button, Unit)
	Button.Name:SetText(UnitName(Unit))
	Button.Right:SetText("")
	Button.Health:SetStatusBarColor(0.85, 0.25, 0.25)
	Button.Health:SetMinMaxValues(0, UnitHealthMax(Unit))
	Button.Health:SetValue(UnitHealth(Unit))
	Button:SetAlpha(1)
end

-- One bar per watched name, set up out of combat only (secure attributes). A click runs
-- "/targetexact name" (the nearest mob with that name): the client does not let addons
-- target a particular nameplate unit, so same-named mobs cannot get bars of their own.
-- Countdown bars are plain buttons below them, free to change in combat too.
function TargetAlert:Rebuild()
	if InCombatLockdown() then
		self.PendingRebuild = true

		return
	end

	self.PendingRebuild = nil

	local List = GetList()

	for Index = 1, MAX_NAMES do
		local Button = self.Buttons[Index] or CreateBar("TukuiTargetAlertButton" .. Index, self.Holder, true)
		local Pattern = List[Index]

		self.Buttons[Index] = Button
		Button.Pattern = Pattern
		Button:SetAttribute("type", "macro")
		Button:SetAttribute("macrotext", Pattern and ("/targetexact " .. Pattern) or nil)
	end

	self:ScanPlates()
end

-- A mob of this watched name in sight (the bar shows it)
function TargetAlert:GetMob(Index)
	for Unit, Matched in pairs(self.Plates) do
		if Matched == Index then
			return Unit
		end
	end
end

-- Out of combat (or on entering it): stack the name bars that have a mob to show, the
-- countdown bars go below them.
-- InCombat: the fight is starting, every name bar is shown (transparent when unused)
-- so mobs found during it stay clickable.
function TargetAlert:Layout(InCombat)
	if InCombatLockdown() or not self.Holder then
		return
	end

	local Y = 0

	local function Place(Button)
		Button:ClearAllPoints()
		Button:SetPoint("TOP", self.Holder, "TOP", 0, -Y)
		Button:Show()
		Y = Y + Height + BAR_SPACING
	end

	for Index = 1, MAX_NAMES do
		local Button = self.Buttons[Index]

		if Button.Pattern and (InCombat or self:GetMob(Index)) then
			Place(Button)
		else
			Button:Hide()
		end
	end

	self.DeathsY = Y
	self:UpdateAll()
	self:LayoutDeaths()
end

-- Countdown bars, soonest first, under the name bars (any time, they aren't secure)
function TargetAlert:LayoutDeaths()
	if not self.Holder then
		return
	end

	local Deaths = {}

	for _, Death in ipairs(GetDeaths()) do
		table.insert(Deaths, Death)
	end

	table.sort(Deaths, function(A, B) return A.Expires < B.Expires end)

	for i = 1, math.max(#self.DeathBars, math.min(#Deaths, MAX_DEATHS)) do
		local Death = Deaths[i]
		local Bar = self.DeathBars[i]

		if Death and i <= MAX_DEATHS then
			if not Bar then
				Bar = CreateBar(nil, self.Holder)
				Bar.Health:SetStatusBarColor(0.30, 0.30, 0.30)
				Bar:SetAlpha(1)
				self.DeathBars[i] = Bar
			end

			Bar.Death = Death
			Bar:ClearAllPoints()
			Bar:SetPoint("TOP", self.Holder, "TOP", 0, -((self.DeathsY or 0) + (i - 1) * (Height + BAR_SPACING)))
			Bar:Show()
		elseif Bar then
			Bar.Death = nil
			Bar:Hide()
		end
	end

	self:UpdateDeaths()
end

-- Countdown bars texts: time left, place of the kill and how far it is
function TargetAlert:UpdateDeaths()
	for _, Bar in ipairs(self.DeathBars) do
		local Death = Bar.Death

		if Death then
			local Info = "|cffffd100" .. FormatTime(Death.Expires - time()) .. "|r"
			local Distance = Death.MapID and DistanceTo(Death.MapID, Death.X, Death.Y)

			if Distance then
				Info = format("%d yd  ", Distance) .. Info
			end

			Bar.Name:SetText(Death.MapID and (Death.Name .. "  |cff999999" .. FormatCoords(Death.X, Death.Y) .. "|r") or Death.Name)
			Bar.Right:SetText(Info)
		end
	end
end

-- What the bars show (safe in combat: alpha and texts only)
function TargetAlert:UpdateAll()
	for Index = 1, MAX_NAMES do
		local Button = self.Buttons[Index]
		local Pattern = Button and Button.Pattern
		local Unit = Pattern and self:GetMob(Index)

		if Unit then
			ShowMob(Button, Unit)
		elseif Button then
			Button:SetAlpha(0)
		end
	end
end
-- After any change: rearrange out of combat, only redraw in combat
function TargetAlert:Update()
	if InCombatLockdown() then
		self:UpdateAll()
	else
		self:Layout()
	end
end

-- Countdowns: refreshed twice a second while any runs, a sound when one is over
function TargetAlert:Tick(Elapsed)
	self.Elapsed = (self.Elapsed or 0) + Elapsed

	if self.Elapsed < 0.5 then
		return
	end

	self.Elapsed = 0

	local Deaths = GetDeaths()
	local Now = time()
	local Expired = false

	for i = #Deaths, 1, -1 do
		local Death = Deaths[i]

		if Death.Expires <= Now then
			table.remove(Deaths, i)
			Expired = true
			PlaySound(SOUNDKIT.RAID_WARNING, "Master")

			if Death.MapID then
				Print(Death.Name, "should be back now at", FormatCoords(Death.X, Death.Y))
			else
				Print(Death.Name, "should be back now")
			end
		end
	end

	if Expired then
		self:LayoutDeaths()
	else
		self:UpdateDeaths()
	end

	if not next(Deaths) then
		self:SetScript("OnUpdate", nil)
	end
end

function TargetAlert:StartTicker()
	if next(GetDeaths()) then
		self:SetScript("OnUpdate", self.Tick)
	end
end

-- A watched mob died: start its countdown, if it has a respawn time
function TargetAlert:OnDeath(Index, Unit)
	local Pattern = GetList()[Index]
	local Key = Pattern and Lower(Pattern)
	local Minutes = Key and GetTimers()[Key]

	if not Minutes then
		return
	end

	local Name = Known(UnitName(Unit)) or Pattern

	local MapID, X, Y = PlayerPosition()

	table.insert(GetDeaths(), {Name = Name, Key = Key, Expires = time() + Minutes * 60, MapID = MapID, X = X, Y = Y})

	if MapID then
		Print(Name, "died at", FormatCoords(X, Y) .. ", respawn in", Minutes, "min")
	else
		Print(Name, "died, respawn in", Minutes, "min")
	end

	self:LayoutDeaths()
	self:StartTicker()
end

function TargetAlert:OnPlateAdded(Unit)
	local Index = not IsDead(Unit) and self:Match(Unit)

	self.Plates[Unit] = Index or false

	if not Index then
		-- this token may have shown a watched mob before: redraw
		self:UpdateAll()

		return
	end

	-- alert once per watched name, not for every extra mob with the same name
	local Others = 0

	for Other, Matched in pairs(self.Plates) do
		if Matched == Index and Other ~= Unit then
			Others = Others + 1
		end
	end

	if Others == 0 then
		PlaySound(SOUNDKIT.RAID_WARNING, "Master")
		Print("found", UnitName(Unit))
	end

	self:Update()
end

function TargetAlert:OnPlateRemoved(Unit)
	local Index = self.Plates[Unit]

	self.Plates[Unit] = nil

	if Index then
		if IsDead(Unit) then
			self:OnDeath(Index, Unit)
		end

		self:Update()
	end
end

function TargetAlert:ScanPlates()
	wipe(self.Plates)

	for i = 1, 40 do
		local Unit = "nameplate" .. i

		if UnitExists(Unit) then
			self.Plates[Unit] = not IsDead(Unit) and self:Match(Unit) or false
		end
	end

	self:Update()
end

function TargetAlert:OnEvent(Event, Unit)
	if Event == "NAME_PLATE_UNIT_ADDED" then
		self:OnPlateAdded(Unit)
	elseif Event == "NAME_PLATE_UNIT_REMOVED" then
		self:OnPlateRemoved(Unit)
	elseif Event == "UNIT_HEALTH" or Event == "UNIT_MAXHEALTH" then
		local Index = self.Plates[Unit]

		if Index then
			-- died (its corpse keeps the nameplate for a moment)
			if IsDead(Unit) then
				self.Plates[Unit] = false
				self:OnDeath(Index, Unit)
				self:Update()
			else
				self:UpdateAll()
			end
		end
	elseif Event == "PLAYER_REGEN_DISABLED" then
		-- last moment the bars can be changed before the fight
		self:Layout(true)
	elseif Event == "PLAYER_REGEN_ENABLED" then
		if self.PendingRebuild then
			self:Rebuild()
		else
			self:Layout()
		end
	elseif Event == "PLAYER_ENTERING_WORLD" then
		self:ScanPlates()
	end
end

-- Slash command
local function FindIndex(Text)
	local List = GetList()
	local Number = tonumber(Text)

	if Number and List[Number] then
		return Number
	end

	for Index, Pattern in ipairs(List) do
		if Lower(Pattern) == Lower(Text) then
			return Index
		end
	end
end

function TargetAlert:Add(Name)
	local List = GetList()

	if FindIndex(Name) then
		Print(Name, "is already on the list")

		return
	end

	if #List >= MAX_NAMES then
		Print("the list is full (" .. MAX_NAMES .. " names), remove one first: /ta del <name or number>")

		return
	end

	table.insert(List, Name)
	Print("added", Name)
	self:Rebuild()
end

function TargetAlert:ShowList()
	local List = GetList()

	if #List == 0 then
		Print("the list is empty. /ta adds your target, /ta <name> adds a name")

		return
	end

	local Timers = GetTimers()

	for Index, Pattern in ipairs(List) do
		local Minutes = Timers[Lower(Pattern)]

		Print(Index .. ".", Pattern, Minutes and ("(respawn " .. Minutes .. " min)") or "")
	end
end

-- /ta timer <minutes> [name or number]
function TargetAlert:SetTimer(Text)
	local Minutes, Which = Text:match("^(%d+%.?%d*)%s*(.-)$")
	local List = GetList()

	Minutes = tonumber(Minutes)

	if not Minutes then
		Print("/ta timer <minutes> [name or number] sets the respawn time (0 turns it off)")

		return
	end

	local Indexes = {}

	if Which ~= "" then
		local Index = FindIndex(Which)

		if not Index then
			Print(Which, "is not on the list")

			return
		end

		Indexes[1] = Index
	else
		for Index in ipairs(List) do
			Indexes[#Indexes + 1] = Index
		end
	end

	for _, Index in ipairs(Indexes) do
		local Key = Lower(List[Index])

		GetTimers()[Key] = Minutes > 0 and Minutes or nil

		if Minutes == 0 then
			RemoveDeaths(Key)
		end

		Print(List[Index], Minutes > 0 and ("respawn timer: " .. Minutes .. " min") or "respawn timer off")
	end

	self:Update()
end

function TargetAlert:Command(Message)
	local Command, Rest = Message:match("^%s*(%S*)%s*(.-)%s*$")
	local Lowered = Lower(Command or "")

	if Lowered == "" then
		if not UnitExists("target") then
			Print("/ta adds your target, /ta <name> adds a name, /ta del <name or number>, /ta list, /ta clear, /ta timer <minutes> [name or number]")

			return
		end

		local Name = Known(UnitName("target"))

		if not Name then
			Print("the game hides this target's name, type it: /ta <name>")

			return
		end

		self:Add(Name)
	elseif Lowered == "list" then
		self:ShowList()
	elseif Lowered == "clear" then
		wipe(GetList())
		wipe(GetTimers())
		RemoveDeaths()
		Print("list cleared")
		self:Rebuild()
	elseif Lowered == "timer" then
		self:SetTimer(Rest)
	elseif (Lowered == "del" or Lowered == "remove") and Rest ~= "" then
		local Index = FindIndex(Rest)

		if not Index then
			Print(Rest, "is not on the list")

			return
		end

		local Removed = table.remove(GetList(), Index)

		GetTimers()[Lower(Removed)] = nil
		RemoveDeaths(Lower(Removed))
		Print("removed", Removed)
		self:Rebuild()
	else
		-- several names at once: /ta name1, name2, name3
		for Name in Message:gmatch("[^,]+") do
			Name = Name:match("^%s*(.-)%s*$")

			if Name ~= "" then
				self:Add(Name)
			end
		end
	end
end

function TargetAlert:Enable()
	if self.Holder or not C.Misc.TargetAlert then
		return
	end

	Width = C.Misc.TimerBarsWidth and math.min(C.Misc.TimerBarsWidth, 220) or Width

	local Holder = CreateFrame("Frame", "TukuiTargetAlert", UIParent)

	Holder:SetSize(Width, Height)
	Holder:SetPoint("TOP", UIParent, "TOP", 0, -180)
	Holder:SetMovable(true)
	Holder:SetClampedToScreen(true)

	self.Holder = Holder
	self.Buttons = {}
	self.DeathBars = {}
	self.Plates = {}

	self:RegisterEvent("NAME_PLATE_UNIT_ADDED")
	self:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
	self:RegisterEvent("UNIT_HEALTH")
	self:RegisterEvent("UNIT_MAXHEALTH")
	self:RegisterEvent("PLAYER_REGEN_DISABLED")
	self:RegisterEvent("PLAYER_REGEN_ENABLED")
	self:RegisterEvent("PLAYER_ENTERING_WORLD")
	self:SetScript("OnEvent", self.OnEvent)

	self:Rebuild()
	self:StartTicker()

	Movers:RegisterFrame(Holder, "Target Alert")

	SLASH_TUKUITARGETALERT1 = "/ta"
	SLASH_TUKUITARGETALERT2 = "/targetalert"
	SlashCmdList["TUKUITARGETALERT"] = function(Message)
		TargetAlert:Command(Message or "")
	end
end

Miscellaneous.TargetAlert = TargetAlert
