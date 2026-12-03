-------------------------------------------------------------------------------
--  EllesmereUIBlizzardSkin_SpecGear.lua
--  Equipment set per specialization (retail "Assign to Specialization").
--  Each set row in the Equipment Manager gets a small spec button. Click it
--  to link the set to one or more specs. When the active spec changes (dual
--  spec swap or a new spec), the linked set is equipped. In combat the swap
--  waits for combat end.
--  Settings: EllesmereUIBlizzardSkinDB.specGear["Name-Realm"][specIndex] = setName
-------------------------------------------------------------------------------
local ns = EllesmereUI
local BS = ns.BlizzSkin

local GEAR_ICON = "Interface\\Icons\\INV_Misc_Gear_01"
local CHECK_TEX = "Interface\\Buttons\\UI-CheckBox-Check"

local SG = {}
BS.SpecGear = SG

---------------------------------------------------------------------------
-- Storage (per character)
---------------------------------------------------------------------------
function SG.Map()
	local db = BS.DB()
	db.specGear = db.specGear or {}
	local key = (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
	db.specGear[key] = db.specGear[key] or {}
	return db.specGear[key]
end

-- Specs (index list) that use this set.
function SG.SpecsForSet(name)
	local out = {}
	if not name then
		return out
	end
	local map = SG.Map()
	for i = 1, (GetNumSpecializations() or 0) do
		if map[i] == name then
			out[#out + 1] = i
		end
	end
	return out
end

function SG.Toggle(spec, name)
	local map = SG.Map()
	if map[spec] == name then
		map[spec] = nil
	else
		map[spec] = name
	end
end

---------------------------------------------------------------------------
-- Auto-equip
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
SG.lastSpec = nil
SG.pending = false

function SG.TryEquip(tries)
	tries = tries or 0
	local spec = GetSpecialization and GetSpecialization()
	local name = spec and SG.Map()[spec]
	SG.pending = false
	if not name then
		return
	end
	local _, setID, isEquipped = GetEquipmentSetInfoByName(name)
	if not setID or isEquipped then
		return
	end
	if InCombatLockdown() or UnitAffectingCombat("player") then
		SG.pending = true
		ev:RegisterEvent("PLAYER_REGEN_ENABLED")
		return
	end
	if UnitIsDeadOrGhost("player") or UnitCastingInfo("player") or UnitChannelInfo("player")
		or EquipmentSetContainsLockedItems(name) then
		if tries < 20 then
			BS.After(0.5, function() SG.TryEquip(tries + 1) end)
		end
		return
	end
	UseEquipmentSet(name)
	local _, specName = GetSpecializationInfo(spec)
	DEFAULT_CHAT_FRAME:AddMessage("|cff0cd29fEllesmereUI|r: equipped set |cffffffff" .. name
		.. "|r for " .. (specName or "spec") .. ".")
end

function SG.OnSpecEvent()
	local spec = GetSpecialization and GetSpecialization()
	if not spec then
		return
	end
	-- The first known spec (login / load) only sets the baseline.
	if SG.lastSpec == nil then
		SG.lastSpec = spec
		return
	end
	if spec == SG.lastSpec then
		return
	end
	SG.lastSpec = spec
	SG.TryEquip(0)
end

ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
ev:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
ev:RegisterEvent("EQUIPMENT_SETS_CHANGED")
ev:SetScript("OnEvent", function(self, event, arg1)
	if event == "PLAYER_LOGIN" then
		SG.lastSpec = GetSpecialization and GetSpecialization() or nil
	elseif event == "EQUIPMENT_SETS_CHANGED" then
		SG.UpdateRows()
	elseif event == "PLAYER_REGEN_ENABLED" then
		self:UnregisterEvent("PLAYER_REGEN_ENABLED")
		if SG.pending then
			SG.TryEquip(0)
		end
	elseif event == "PLAYER_SPECIALIZATION_CHANGED" then
		if arg1 == nil or arg1 == "player" then
			SG.OnSpecEvent()
		end
	else
		SG.OnSpecEvent()
	end
end)

---------------------------------------------------------------------------
-- Spec picker popup
---------------------------------------------------------------------------
function SG.BuildPopup()
	if SG.popup then
		return SG.popup
	end
	local p = CreateFrame("Frame", "EUI_SpecGearPopup", UIParent)
	p:SetFrameStrata("DIALOG")
	p:SetClampedToScreen(true)
	p:EnableMouse(true)
	p:Hide()
	local bg = BS.SolidTex(p, "BACKGROUND", 0.06, 0.06, 0.07, 0.96)
	bg:SetAllPoints()
	local edge = {}
	for i = 1, 4 do
		edge[i] = BS.SolidTex(p, "BORDER", 1, 1, 1, 0.15)
	end
	edge[1]:SetPoint("TOPLEFT") edge[1]:SetPoint("TOPRIGHT") edge[1]:SetHeight(1)
	edge[2]:SetPoint("BOTTOMLEFT") edge[2]:SetPoint("BOTTOMRIGHT") edge[2]:SetHeight(1)
	edge[3]:SetPoint("TOPLEFT") edge[3]:SetPoint("BOTTOMLEFT") edge[3]:SetWidth(1)
	edge[4]:SetPoint("TOPRIGHT") edge[4]:SetPoint("BOTTOMRIGHT") edge[4]:SetWidth(1)

	p.title = p:CreateFontString(nil, "OVERLAY")
	BS.SetFont(p.title, 11)
	p.title:SetPoint("TOPLEFT", 8, -7)
	p.title:SetTextColor(BS.ACCENT.r, BS.ACCENT.g, BS.ACCENT.b)
	p.title:SetText("Equip on specialization")

	p.rows = {}
	for i = 1, 4 do
		local r = CreateFrame("Button", nil, p)
		r:SetSize(170, 22)
		r:SetPoint("TOPLEFT", 4, -24 - (i - 1) * 22)
		r.hl = BS.SolidTex(r, "HIGHLIGHT", 1, 1, 1, 0.08)
		r.hl:SetAllPoints()
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetSize(16, 16)
		r.icon:SetPoint("LEFT", 4, 0)
		r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		r.text = r:CreateFontString(nil, "OVERLAY")
		BS.SetFont(r.text, 11)
		r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
		r.text:SetJustifyH("LEFT")
		r.check = r:CreateTexture(nil, "OVERLAY")
		r.check:SetTexture(CHECK_TEX)
		r.check:SetSize(16, 16)
		r.check:SetPoint("RIGHT", -4, 0)
		r:SetScript("OnClick", function(self)
			SG.Toggle(self.spec, p.setName)
			SG.RefreshPopup()
			SG.UpdateRows()
			-- Linking the set to the active spec equips it now (as on retail).
			if self.check:IsShown() and self.spec == GetSpecialization() then
				SG.TryEquip(0)
			end
		end)
		p.rows[i] = r
	end
	tinsert(UISpecialFrames, "EUI_SpecGearPopup")
	SG.popup = p
	return p
end

function SG.RefreshPopup()
	local p = SG.popup
	if not p or not p.setName then
		return
	end
	local map = SG.Map()
	local n = GetNumSpecializations() or 0
	local active = GetSpecialization()
	for i = 1, 4 do
		local r = p.rows[i]
		if i <= n then
			local _, specName, _, icon = GetSpecializationInfo(i)
			r.spec = i
			r.icon:SetTexture(icon)
			r.text:SetText(specName or ("Spec " .. i))
			if i == active then
				r.text:SetTextColor(1, 1, 1)
			else
				r.text:SetTextColor(0.75, 0.75, 0.75)
			end
			if map[i] == p.setName then r.check:Show() else r.check:Hide() end
			r:Show()
		else
			r:Hide()
		end
	end
	p:SetSize(178, 28 + n * 22)
end

function SG.OpenPopup(anchor, setName)
	local p = SG.BuildPopup()
	if p:IsShown() and p.setName == setName then
		p:Hide()
		return
	end
	p.setName = setName
	p:ClearAllPoints()
	p:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, 0)
	SG.RefreshPopup()
	p:Show()
end

---------------------------------------------------------------------------
-- Spec button on each set row
---------------------------------------------------------------------------
function SG.RowButton(row)
	if row.euiSpecBtn then
		return row.euiSpecBtn
	end
	local b = CreateFrame("Button", nil, row)
	b:SetSize(16, 16)
	b:SetPoint("RIGHT", row, "RIGHT", -27, 0)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints()
	b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b.hl = BS.SolidTex(b, "HIGHLIGHT", 1, 1, 1, 0.25)
	b.hl:SetAllPoints()
	b:SetScript("OnClick", function(self)
		if row.name then
			SG.OpenPopup(row, row.name)
		end
	end)
	b:SetScript("OnEnter", function(self)
		self:SetAlpha(1)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine("Equip on specialization")
		local specs = SG.SpecsForSet(row.name)
		if #specs == 0 then
			GameTooltip:AddLine("Not linked. Click to choose specs.", 0.75, 0.75, 0.75, true)
		else
			for _, s in ipairs(specs) do
				local _, specName = GetSpecializationInfo(s)
				GameTooltip:AddLine(specName or ("Spec " .. s), 1, 1, 1)
			end
			GameTooltip:AddLine("Click to change.", 0.75, 0.75, 0.75)
		end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function(self)
		GameTooltip:Hide()
		SG.PaintRow(row)
	end)
	row:HookScript("OnEnter", function() SG.PaintRow(row) end)
	row:HookScript("OnLeave", function() SG.PaintRow(row) end)
	row.euiSpecBtn = b
	return b
end

function SG.PaintRow(row)
	local b = row.euiSpecBtn
	if not b then
		return
	end
	if not row.name or not row:IsShown() then
		b:Hide()
		return
	end
	b:SetFrameLevel(row:GetFrameLevel() + 2)
	b:Show()
	local specs = SG.SpecsForSet(row.name)
	if #specs > 0 then
		local _, _, _, icon = GetSpecializationInfo(specs[1])
		b.icon:SetTexture(icon or GEAR_ICON)
		b.icon:SetDesaturated(false)
		b:SetAlpha(1)
	else
		-- Unlinked sets show a faint gear; full on row hover.
		b.icon:SetTexture(GEAR_ICON)
		b.icon:SetDesaturated(true)
		b:SetAlpha((row:IsMouseOver() or b:IsMouseOver()) and 0.9 or 0)
	end
end

function SG.UpdateRows()
	local pane = PaperDollEquipmentManagerPane
	if not pane or not pane.buttons then
		return
	end
	for _, row in ipairs(pane.buttons) do
		SG.RowButton(row)
		SG.PaintRow(row)
	end
	if SG.popup and SG.popup:IsShown() then
		if not SG.popup.setName or not GetEquipmentSetInfoByName(SG.popup.setName) then
			SG.popup:Hide()
		else
			SG.RefreshPopup()
		end
	end
end

BS.OnLogin(function()
	local pane = PaperDollEquipmentManagerPane
	if not pane then
		return
	end
	hooksecurefunc("PaperDollEquipmentManagerPane_Update", SG.UpdateRows)
	-- The scroll frame keeps a direct reference to the original update.
	if pane.scrollBar then
		pane.scrollBar:HookScript("OnValueChanged", SG.UpdateRows)
	end
	pane:HookScript("OnShow", SG.UpdateRows)
	pane:HookScript("OnHide", function()
		if SG.popup then
			SG.popup:Hide()
		end
	end)
	SG.UpdateRows()
end)
