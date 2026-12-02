--[[ X Anti Menü | By Rip-XTurkX LocalScript -> ]]

local REPO_BASE = "https://raw.githubusercontent.com/KULLANICI/DEPO/main/assets/"
local FOLDER    = "XAnti"

local Players  = game:GetService("Players")
local RS       = game:GetService("RunService")
local UIS      = game:GetService("UserInputService")
local TS       = game:GetService("TeleportService")
local Lighting = game:GetService("Lighting")
local VU       = game:GetService("VirtualUser")
local HS       = game:GetService("HttpService")
local TweenS   = game:GetService("TweenService")

local lp = Players.LocalPlayer

-- Tekrar çalıştırılırsa eskisini temizle
if _G.__XAntiCleanup then pcall(_G.__XAntiCleanup) end

local alive = true
local conns = {}
local function C(sig, fn)
	local c = sig:Connect(fn)
	conns[#conns + 1] = c
	return c
end

------------------------------------------------------------
-- DOSYA SİSTEMİ / KAYIT (executor varsa kalıcı, yoksa oturum boyunca)
------------------------------------------------------------
local _wf, _rf, _isf, _mkf, _isd = writefile, readfile, isfile, makefolder, isfolder
local _gca = getcustomasset or getsynasset
local canFS = (_wf and _rf and _isf and _mkf and _isd) and true or false

local function ensureFolder()
	pcall(function() if not _isd(FOLDER) then _mkf(FOLDER) end end)
end

local saved
if canFS then
	pcall(function()
		local p = FOLDER .. "/state.json"
		if _isf(p) then saved = HS:JSONDecode(_rf(p)) end
	end)
end
if type(saved) ~= "table" then saved = _G.__XAntiState end
if type(saved) ~= "table" then saved = {} end
saved.flags = type(saved.flags) == "table" and saved.flags or {}
saved.cfg   = type(saved.cfg) == "table" and saved.cfg or {}
_G.__XAntiState = saved

local dirty = false
local function markDirty() dirty = true end
local function writeState()
	if not canFS then return end
	ensureFolder()
	pcall(function() _wf(FOLDER .. "/state.json", HS:JSONEncode(saved)) end)
end
task.spawn(function()
	while alive do
		task.wait(1.5)
		if dirty then dirty = false writeState() end
	end
end)

local function httpGet(url)
	local ok, res = pcall(function() return game:HttpGet(url) end)
	if ok and type(res) == "string" and #res > 0 then return res end
	local req = request or http_request or (syn and syn.request)
	if req then
		local ok2, r = pcall(req, {Url = url, Method = "GET"})
		if ok2 and r and r.StatusCode == 200 then return r.Body end
	end
	return nil
end

-- görseli/videoyu indirip getcustomasset adresini döndürür (yoksa nil)
local function asset(name)
	if not (canFS and _gca) then return nil end
	ensureFolder()
	local path = FOLDER .. "/" .. name
	pcall(function()
		if not _isf(path) then
			local data = httpGet(REPO_BASE .. name)
			if data then _wf(path, data) end
		end
	end)
	local has = false
	pcall(function() has = _isf(path) end)
	if has then
		local ok, id = pcall(_gca, path)
		if ok and id then return id end
	end
	return nil
end

------------------------------------------------------------
-- AYARLAR
------------------------------------------------------------
local CFG = {
	flySpeed   = 60,   -- fly hızı
	walkSpeed  = 50,   -- "Hız" açıkken yürüme hızı
	flingLin   = 120,  -- yatay hız limiti (üstü = fling)
	flingUp    = 150,  -- yukarı hız limiti
	flingAng   = 50,   -- dönme hızı limiti
	tpDist     = 60,   -- tek karede bu kadar sıçrama = zorla ışınlanma
	giantY     = 12,   -- bu boydan uzun karakter = dev
	carRadius  = 45,   -- anti-carfling tarama yarıçapı
	carSpeed   = 90,   -- bu hızdan hızlı cisim = tehlikeli araç
	crashParts = 400,  -- 1 saniyede bu kadar yeni parça/ses = crash saldırısı
	guiSpam    = 6,    -- 1 saniyede bu kadar yeni ScreenGui = spam
	farDist    = 250,  -- bu mesafeden uzak oyuncular gizlenir
	heavyParts = 180,  -- bundan fazla parçalı avatar = lag avatarı
}
for k, v in pairs(saved.cfg) do
	if CFG[k] ~= nil and type(v) == "number" then CFG[k] = v end
end

local FLAGS = {
	"fly", "noclip", "speed", "infjump", "zoom",
	"antifling", "anticar", "antivoid", "antiragdoll", "antisit", "antitp",
	"antiattach", "antifreeze", "antislow", "anticrash", "antidev", "antilag",
	"antifar", "fpsboost", "antisound", "antifx", "antiafk", "antigrav", "antitool",
	"notif", "autonotif", "intro",
}
local ANTI = {
	"antifling", "anticar", "antivoid", "antiragdoll", "antisit", "antitp",
	"antiattach", "antifreeze", "antislow", "anticrash", "antidev", "antilag",
	"antifar", "antisound", "antifx", "antiafk", "antigrav",
}
local S = {}
for _, k in ipairs(FLAGS) do S[k] = false end
S.notif, S.autonotif, S.intro = true, true, true

local flyUp, blocked = 0, 0
local lastSafe, savedCF, prevCF
local tpGrace = 0
local base = {}
local T = {}          -- T[key](bool, silent)
local notify          -- aşağıda tanımlanır

local function root() local c = lp.Character return c and c:FindFirstChild("HumanoidRootPart") end
local function hum()  local c = lp.Character return c and c:FindFirstChildOfClass("Humanoid") end

local KIND = {
	fling  = "Fling engellendi",
	tp     = "Zorla ışınlanma engellendi",
	void   = "Boşluktan kurtarıldın",
	sit    = "Oturma engellendi",
	ragdoll= "Ragdoll engellendi",
	car    = "Tehlikeli araç etkisiz bırakıldı",
	attach = "Zararlı nesne silindi",
	freeze = "Freeze/Anchor kaldırıldı",
	crash  = "Crash/spam saldırısı filtrelendi",
	grav   = "Yerçekimi düzeltildi",
	tool   = "Tool bırakıldı",
}
local lastAny, lastKind = 0, {}
local function flag(kind)
	blocked += 1
	if kind and S.autonotif and notify then
		local now = os.clock()
		-- fazla bildirim gelmesin: genel 3 sn, aynı tür 8 sn aralık
		if now - lastAny > 3 and now - (lastKind[kind] or 0) > 8 then
			lastAny, lastKind[kind] = now, now
			notify(KIND[kind] or "Koruma çalıştı", true)
		end
	end
end

------------------------------------------------------------
-- FLY
------------------------------------------------------------
local flyBV, flyBG
local function flyOff()
	if flyBV then flyBV:Destroy() flyBV = nil end
	if flyBG then flyBG:Destroy() flyBG = nil end
	local h = hum()
	if h then h.PlatformStand = false end
end
local function flyOn()
	flyOff()
	local r, h = root(), hum()
	if not (r and h) then return end
	flyBV = Instance.new("BodyVelocity")
	flyBV.Name = "_AM_FlyBV"
	flyBV.MaxForce = Vector3.one * 1e9
	flyBV.Velocity = Vector3.zero
	flyBV.Parent = r
	flyBG = Instance.new("BodyGyro")
	flyBG.Name = "_AM_FlyBG"
	flyBG.MaxTorque = Vector3.one * 1e9
	flyBG.P = 9e3
	flyBG.CFrame = r.CFrame
	flyBG.Parent = r
	h.PlatformStand = true
end

local function applyStates(h)
	pcall(function()
		h:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, not S.antiragdoll)
		h:SetStateEnabled(Enum.HumanoidStateType.FallingDown, not S.antiragdoll)
		h:SetStateEnabled(Enum.HumanoidStateType.Seated, not S.antisit)
	end)
end

------------------------------------------------------------
-- DİĞER OYUNCULAR: parça önbelleği
------------------------------------------------------------
local cache = {} -- [Player] = {parts, fx, snd, joints, char, giant, heavy}
local function isFx(d)
	return d:IsA("ParticleEmitter") or d:IsA("Smoke") or d:IsA("Fire")
		or d:IsA("Sparkles") or d:IsA("Trail") or d:IsA("Beam") or d:IsA("Light")
end
local function scan(p)
	local parts, fx, snd, joints = {}, {}, {}, {}
	local c = p.Character
	if c then
		for _, d in ipairs(c:GetDescendants()) do
			if d:IsA("BasePart") then parts[#parts + 1] = d
			elseif d:IsA("Sound") then snd[#snd + 1] = d
			elseif d:IsA("Weld") or d:IsA("WeldConstraint") then joints[#joints + 1] = d
			elseif isFx(d) then fx[#fx + 1] = d end
		end
	end
	local old = cache[p]
	cache[p] = {
		parts = parts, fx = fx, snd = snd, joints = joints, char = c,
		giant = old and old.giant or false,
		heavy = #parts > CFG.heavyParts,
	}
end
local function watch(p)
	if p == lp then return end
	C(p.CharacterAdded, function() task.wait(0.4) scan(p) end)
	scan(p)
end
for _, p in ipairs(Players:GetPlayers()) do watch(p) end
C(Players.PlayerAdded, watch)
C(Players.PlayerRemoving, function(p) cache[p] = nil end)

-- geri yükleme tabloları
local colOrig, ncOrig, carOff, dimmed, farHidden, fxOff, sndOff, scrOff = {}, {}, {}, {}, {}, {}, {}, {}
local stormParts = {}

local function restoreCol()
	for p in pairs(colOrig) do if p.Parent then p.CanCollide = true end colOrig[p] = nil end
end
local function restoreNoclip()
	for p in pairs(ncOrig) do if p.Parent then p.CanCollide = true end ncOrig[p] = nil end
end
local function restoreCars()
	for p in pairs(carOff) do if p.Parent then p.CanCollide = true end carOff[p] = nil end
end
local function restoreDimmed()
	for p in pairs(dimmed) do if p.Parent then p.LocalTransparencyModifier = 0 end dimmed[p] = nil end
end
local function restoreDev()
	restoreDimmed()
	for _, d in pairs(cache) do d.giant = false end
end
local function restoreFar()
	for p in pairs(farHidden) do if p.Parent then p.LocalTransparencyModifier = 0 end farHidden[p] = nil end
end
local function restoreFx()
	for f in pairs(fxOff) do if f.Parent then f.Enabled = true end fxOff[f] = nil end
end
local function restoreSnd()
	for s, v in pairs(sndOff) do if s.Parent then s.Volume = v end sndOff[s] = nil end
end
local function restoreScr()
	for e in pairs(scrOff) do if e.Parent then e.Enabled = true end scrOff[e] = nil end
end
local function restoreStorm()
	for p, o in pairs(stormParts) do
		if p.Parent then
			p.CanCollide, p.CanQuery, p.CanTouch = o[1], o[2], o[3]
			p.LocalTransparencyModifier = 0
		end
		stormParts[p] = nil
	end
end

local function isScreenFx(i)
	return i:IsA("BlurEffect") or i:IsA("DepthOfFieldEffect") or i:IsA("SunRaysEffect") or i:IsA("BloomEffect")
end
local function killScreenFx(holder)
	if not holder then return end
	for _, e in ipairs(holder:GetChildren()) do
		if isScreenFx(e) and e.Enabled then e.Enabled = false scrOff[e] = true end
	end
end

-- FPS Boost
local gfxOrig
local function fpsBoost(on)
	if on then
		gfxOrig = {}
		pcall(function() gfxOrig.q = settings().Rendering.QualityLevel end)
		gfxOrig.sh = Lighting.GlobalShadows
		pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level01 end)
		Lighting.GlobalShadows = false
	elseif gfxOrig then
		if gfxOrig.q then pcall(function() settings().Rendering.QualityLevel = gfxOrig.q end) end
		Lighting.GlobalShadows = gfxOrig.sh
		gfxOrig = nil
	end
end

------------------------------------------------------------
-- ANTI-CRASH: parça / ses / GUI / patlama spam'i
------------------------------------------------------------
local acCount, acT0, stormUntil = 0, 0, 0
local guiCount, guiT0 = 0, 0

local function inCharacterModel(d)
	local m = d:FindFirstAncestorWhichIsA("Model")
	return m ~= nil and m:FindFirstChildOfClass("Humanoid") ~= nil
end

C(workspace.DescendantAdded, function(d)
	if not S.anticrash then return end
	if d:IsA("Explosion") then
		d.BlastPressure = 0
		d.DestroyJointRadiusPercent = 0
		return
	end
	local isPart, isSnd = d:IsA("BasePart"), d:IsA("Sound")
	if not (isPart or isSnd) then return end
	local now = os.clock()
	if now - acT0 > 1 then acT0, acCount = now, 0 end
	acCount += 1
	if acCount > CFG.crashParts and now >= stormUntil then
		stormUntil = now + 5
		flag("crash")
	end
	if now < stormUntil then
		if isSnd then
			d:Destroy()
		elseif not inCharacterModel(d) then
			if d.Anchored then
				if not stormParts[d] then stormParts[d] = {d.CanCollide, d.CanQuery, d.CanTouch} end
				d.CanCollide, d.CanQuery, d.CanTouch = false, false, false
				d.LocalTransparencyModifier = 1
			else
				d:Destroy()
			end
		end
	end
end)

local pgui = lp:WaitForChild("PlayerGui")
C(pgui.ChildAdded, function(g)
	if not S.anticrash then return end
	if g.Name == "XAntiMenu" or g.Name == "XAntiIntro" then return end
	local now = os.clock()
	if now - guiT0 > 1 then guiT0, guiCount = now, 0 end
	guiCount += 1
	if guiCount > CFG.guiSpam then
		g:Destroy()
		flag("crash")
	end
end)

------------------------------------------------------------
-- ARAYÜZ TEMEL
------------------------------------------------------------
local COL = {
	bg     = Color3.fromRGB(10, 10, 14),
	item   = Color3.fromRGB(8, 8, 10),
	stroke = Color3.fromRGB(70, 28, 34),
	accent = Color3.fromRGB(225, 35, 55),
	on     = Color3.fromRGB(80, 220, 130),
	barOff = Color3.fromRGB(90, 40, 48),
	tab    = Color3.fromRGB(28, 16, 20),
	tabOn  = Color3.fromRGB(170, 25, 45),
	text   = Color3.fromRGB(240, 240, 245),
	dim    = Color3.fromRGB(170, 170, 185),
}
local function corner(o, r)
	local u = Instance.new("UICorner")
	u.CornerRadius = typeof(r) == "UDim" and r or UDim.new(0, r or 8)
	u.Parent = o
	return u
end
local function isTap(i)
	return i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1
end
local function norm(s)
	s = tostring(s)
	local map = {["Ç"]="c",["ç"]="c",["Ğ"]="g",["ğ"]="g",["İ"]="i",["ı"]="i",["Ö"]="o",["ö"]="o",["Ş"]="s",["ş"]="s",["Ü"]="u",["ü"]="u"}
	s = s:gsub("[\195-\197][\128-\191]", function(ch) return map[ch] or ch end)
	return s:lower()
end

local old = pgui:FindFirstChild("XAntiMenu")
if old then old:Destroy() end
local guiParent = pgui
pcall(function() if gethui then guiParent = gethui() end end)

local gui = Instance.new("ScreenGui")
gui.Name = "XAntiMenu"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = guiParent

-- görsel hedefleri (indirme bitince doldurulur)
local jetLabels, jetId = {}, nil

------------------------------------------------------------
-- BİLDİRİM (alttan, tek kutu: üst üste binmez)
------------------------------------------------------------
local toast = Instance.new("Frame")
toast.AnchorPoint = Vector2.new(0.5, 1)
toast.Position = UDim2.new(0.5, 0, 1, 20)
toast.Size = UDim2.fromOffset(250, 34)
toast.BackgroundColor3 = Color3.fromRGB(14, 10, 12)
toast.BackgroundTransparency = 0.1
toast.Visible = false
toast.ZIndex = 100
toast.Parent = gui
corner(toast, 10)
local toastStroke = Instance.new("UIStroke")
toastStroke.Thickness = 1.5
toastStroke.Color = COL.accent
toastStroke.Parent = toast
local toastLbl = Instance.new("TextLabel")
toastLbl.BackgroundTransparency = 1
toastLbl.Size = UDim2.new(1, -16, 1, 0)
toastLbl.Position = UDim2.fromOffset(8, 0)
toastLbl.Font = Enum.Font.GothamMedium
toastLbl.TextSize = 13
toastLbl.TextColor3 = COL.text
toastLbl.TextTruncate = Enum.TextTruncate.AtEnd
toastLbl.ZIndex = 101
toastLbl.Parent = toast

local toastId, toastShown = 0, false
notify = function(text, good)
	if not S.notif or not alive then return end
	toastId += 1
	local id = toastId
	toastLbl.Text = text
	toastStroke.Color = good and COL.on or COL.accent
	if not toastShown then
		toastShown = true
		toast.Visible = true
		toast.Position = UDim2.new(0.5, 0, 1, 20)
		TweenS:Create(toast, TweenInfo.new(0.18, Enum.EasingStyle.Quad), {Position = UDim2.new(0.5, 0, 1, -16)}):Play()
	end
	task.delay(1.4, function()
		if id ~= toastId or not alive then return end
		toastShown = false
		local tw = TweenS:Create(toast, TweenInfo.new(0.18, Enum.EasingStyle.Quad), {Position = UDim2.new(0.5, 0, 1, 20)})
		tw:Play()
		tw.Completed:Wait()
		if id == toastId then toast.Visible = false end
	end)
end

------------------------------------------------------------
-- ANA MENÜ
------------------------------------------------------------
local main = Instance.new("Frame")
main.AnchorPoint = Vector2.new(0.5, 0.5)
local mp = saved.menuPos
main.Position = (type(mp) == "table" and UDim2.fromScale(mp[1], mp[2])) or UDim2.fromScale(0.5, 0.5)
main.Size = UDim2.fromScale(0.62, 0.8)
main.BackgroundColor3 = COL.bg
main.BorderSizePixel = 0
main.Active = true
main.Visible = saved.open ~= false
main.Parent = gui
corner(main, 14)
local sc = Instance.new("UISizeConstraint")
sc.MinSize = Vector2.new(360, 270)
sc.MaxSize = Vector2.new(660, 470)
sc.Parent = main
local mstroke = Instance.new("UIStroke")
mstroke.Color = COL.accent
mstroke.Thickness = 1.6
mstroke.Parent = main

-- kara delik arka plan
local bgImg = Instance.new("ImageLabel")
bgImg.BackgroundTransparency = 1
bgImg.Size = UDim2.fromScale(1, 1)
bgImg.ScaleType = Enum.ScaleType.Crop
bgImg.ImageTransparency = 0.35
bgImg.ZIndex = 1
bgImg.Parent = main
corner(bgImg, 14)
local shade = Instance.new("Frame")
shade.BackgroundColor3 = Color3.new(0, 0, 0)
shade.BackgroundTransparency = 0.45
shade.BorderSizePixel = 0
shade.Size = UDim2.fromScale(1, 1)
shade.ZIndex = 2
shade.Parent = main
corner(shade, 14)

-- başlık (sürükleme alanı)
local head = Instance.new("Frame")
head.BackgroundTransparency = 1
head.Size = UDim2.new(1, 0, 0, 44)
head.Active = true
head.ZIndex = 3
head.Parent = main

local titleRow = Instance.new("Frame")
titleRow.BackgroundTransparency = 1
titleRow.Position = UDim2.fromOffset(12, 0)
titleRow.Size = UDim2.new(1, -60, 1, 0)
titleRow.ZIndex = 3
titleRow.Parent = head
local tl = Instance.new("UIListLayout")
tl.FillDirection = Enum.FillDirection.Horizontal
tl.VerticalAlignment = Enum.VerticalAlignment.Center
tl.Padding = UDim.new(0, 8)
tl.Parent = titleRow
local function headLabel(text, size, color, font)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.AutomaticSize = Enum.AutomaticSize.X
	l.Size = UDim2.fromOffset(0, 26)
	l.Text = text
	l.TextSize = size
	l.TextColor3 = color
	l.Font = font
	l.ZIndex = 3
	l.Parent = titleRow
	return l
end
headLabel("X Anti Menü", 21, Color3.new(1, 1, 1), Enum.Font.GothamBold)
headLabel("By Rip-XTurkX", 12, COL.accent, Enum.Font.GothamMedium)

local mini = Instance.new("TextButton")
mini.AnchorPoint = Vector2.new(1, 0.5)
mini.Position = UDim2.new(1, -10, 0.5, 0)
mini.Size = UDim2.fromOffset(34, 26)
mini.BackgroundColor3 = COL.tab
mini.TextColor3 = Color3.new(1, 1, 1)
mini.Font = Enum.Font.GothamBold
mini.TextSize = 18
mini.Text = "—"
mini.ZIndex = 5
mini.Parent = head
corner(mini, 8)

-- arama
local search = Instance.new("TextBox")
search.Position = UDim2.fromOffset(10, 48)
search.Size = UDim2.new(1, -20, 0, 28)
search.BackgroundColor3 = Color3.fromRGB(20, 12, 14)
search.BackgroundTransparency = 0.15
search.TextColor3 = COL.text
search.PlaceholderText = "Ara... (fling, araba, lag, dev...)"
search.PlaceholderColor3 = COL.dim
search.Text = ""
search.ClearTextOnFocus = false
search.Font = Enum.Font.Gotham
search.TextSize = 13
search.TextXAlignment = Enum.TextXAlignment.Left
search.ZIndex = 3
search.Parent = main
corner(search, 8)
local spad = Instance.new("UIPadding")
spad.PaddingLeft = UDim.new(0, 10)
spad.Parent = search

-- sekmeler
local TABS = {"Hareket", "Koruma", "Gelişmiş", "Araçlar", "Ayarlar"}
local curTab = saved.tab
do
	local ok = false
	for _, n in ipairs(TABS) do if n == curTab then ok = true end end
	if not ok then curTab = TABS[1] end
end

local tabBar = Instance.new("ScrollingFrame")
tabBar.BackgroundTransparency = 1
tabBar.BorderSizePixel = 0
tabBar.Position = UDim2.fromOffset(10, 82)
tabBar.Size = UDim2.new(1, -20, 0, 28)
tabBar.ScrollBarThickness = 0
tabBar.CanvasSize = UDim2.new()
tabBar.AutomaticCanvasSize = Enum.AutomaticSize.X
tabBar.ScrollingDirection = Enum.ScrollingDirection.X
tabBar.ZIndex = 3
tabBar.Parent = main
local tbl = Instance.new("UIListLayout")
tbl.FillDirection = Enum.FillDirection.Horizontal
tbl.Padding = UDim.new(0, 6)
tbl.Parent = tabBar

-- liste
local list = Instance.new("ScrollingFrame")
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.Position = UDim2.fromOffset(10, 116)
list.Size = UDim2.new(1, -20, 1, -142)
list.ScrollBarThickness = 3
list.ScrollBarImageColor3 = COL.accent
list.CanvasSize = UDim2.new()
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.ZIndex = 3
list.Parent = main
local grid = Instance.new("UIGridLayout")
grid.CellSize = UDim2.new(0.5, -4, 0, 44)
grid.CellPadding = UDim2.fromOffset(6, 6)
grid.SortOrder = Enum.SortOrder.LayoutOrder
grid.Parent = list

-- alt şerit
local foot = Instance.new("Frame")
foot.BackgroundTransparency = 1
foot.AnchorPoint = Vector2.new(0, 1)
foot.Position = UDim2.new(0, 10, 1, -4)
foot.Size = UDim2.new(1, -20, 0, 20)
foot.ZIndex = 3
foot.Parent = main
local stats = Instance.new("TextLabel")
stats.BackgroundTransparency = 1
stats.Size = UDim2.new(0.62, 0, 1, 0)
stats.TextXAlignment = Enum.TextXAlignment.Left
stats.TextColor3 = COL.dim
stats.Font = Enum.Font.Gotham
stats.TextSize = 11
stats.Text = ""
stats.ZIndex = 3
stats.Parent = foot
local credit = Instance.new("TextLabel")
credit.BackgroundTransparency = 1
credit.AnchorPoint = Vector2.new(1, 0)
credit.Position = UDim2.fromScale(1, 0)
credit.Size = UDim2.new(0.38, 0, 1, 0)
credit.TextXAlignment = Enum.TextXAlignment.Right
credit.TextColor3 = COL.accent
credit.Font = Enum.Font.GothamBold
credit.TextSize = 12
credit.Text = "By Rip-XTurkX"
credit.ZIndex = 3
credit.Parent = foot

-- öğe fabrikası ------------------------------------------------
local items = {}
local query = ""

local function refresh()
	for _, it in ipairs(items) do
		local show
		if query ~= "" then
			show = it.key:find(query, 1, true) ~= nil
		else
			show = it.cat == curTab
		end
		it.f.Visible = show
	end
	for _, t in ipairs(tabBar:GetChildren()) do
		if t:IsA("TextButton") then
			t.BackgroundColor3 = (query == "" and t.Name == curTab) and COL.tabOn or COL.tab
		end
	end
	list.CanvasPosition = Vector2.zero
end

for _, name in ipairs(TABS) do
	local t = Instance.new("TextButton")
	t.Name = name
	t.Size = UDim2.fromOffset(92, 28)
	t.BackgroundColor3 = COL.tab
	t.TextColor3 = Color3.new(1, 1, 1)
	t.Font = Enum.Font.GothamBold
	t.TextSize = 13
	t.Text = name
	t.AutoButtonColor = true
	t.ZIndex = 3
	t.Parent = tabBar
	corner(t, 8)
	t.Activated:Connect(function()
		curTab = name
		saved.tab = name
		markDirty()
		search.Text = ""
		query = ""
		refresh()
	end)
end
C(search:GetPropertyChangedSignal("Text"), function()
	query = norm(search.Text)
	refresh()
end)

local function makeItem(cat, text, onClick, keywords)
	local f = Instance.new("TextButton")
	f.Name = text
	f.Text = ""
	f.AutoButtonColor = false
	f.BackgroundColor3 = COL.item
	f.BorderSizePixel = 0
	f.ClipsDescendants = true
	f.LayoutOrder = #items + 1
	f.Visible = false
	f.ZIndex = 3
	f.Parent = list
	corner(f, 8)

	local img = Instance.new("ImageLabel")   -- jet arka plan
	img.Name = "Jet"
	img.BackgroundTransparency = 1
	img.Size = UDim2.fromScale(1, 1)
	img.ScaleType = Enum.ScaleType.Crop
	img.ImageTransparency = 0.12
	img.Image = jetId or ""
	img.ZIndex = 1
	img.Parent = f
	corner(img, 8)
	jetLabels[#jetLabels + 1] = img

	local st = Instance.new("UIStroke")
	st.Color = COL.stroke
	st.Thickness = 1.2
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = f

	local bar = Instance.new("Frame")
	bar.BorderSizePixel = 0
	bar.BackgroundColor3 = COL.barOff
	bar.Size = UDim2.new(0, 4, 1, 0)
	bar.ZIndex = 4
	bar.Parent = f

	local lab = Instance.new("TextLabel")
	lab.BackgroundTransparency = 1
	lab.Position = UDim2.fromOffset(12, 0)
	lab.Size = UDim2.new(0.66, -12, 1, 0)
	lab.TextXAlignment = Enum.TextXAlignment.Left
	lab.TextColor3 = COL.text
	lab.Font = Enum.Font.GothamMedium
	lab.TextSize = 13
	lab.TextWrapped = true
	lab.RichText = true
	lab.Text = text
	lab.ZIndex = 4
	lab.Parent = f

	if onClick then f.Activated:Connect(function() onClick(f, lab) end) end
	items[#items + 1] = {f = f, cat = cat, key = norm(text .. " " .. (keywords or ""))}
	return f, lab, st, bar
end

local function btn(cat, text, cb, keywords)
	local f, lab, _, bar = makeItem(cat, text, cb and function(ff, ll) cb(ff, ll) end or nil, keywords)
	bar.BackgroundColor3 = COL.accent
	return f, lab
end

local function tog(cat, name, key, onChange, keywords)
	local lab, st, bar
	local function render(v)
		lab.Text = name .. "\n<font size=\"11\" color=\"" .. (v and "#50DC82" or "#B0788A") .. "\">" .. (v and "AÇIK" or "KAPALI") .. "</font>"
		bar.BackgroundColor3 = v and COL.on or COL.barOff
		st.Color = v and COL.on or COL.stroke
	end
	local function set(v, silent)
		S[key] = v
		render(v)
		saved.flags[key] = v
		markDirty()
		if onChange then onChange(v) end
		if not silent then notify(name .. ": " .. (v and "AÇIK" or "KAPALI"), v) end
	end
	local _
	_, lab, st, bar = makeItem(cat, name, function() set(not S[key]) end, keywords)
	render(S[key])
	T[key] = set
end

local function hold(cat, text, onDown, onUp)
	local f = btn(cat, text)
	f.InputBegan:Connect(function(i) if isTap(i) then onDown() end end)
	f.InputEnded:Connect(function(i) if isTap(i) then onUp() end end)
end

local function stepBtn(cat, name, key, lo, hi, step, keywords)
	btn(cat, name .. ": " .. CFG[key], function(_, lab)
		CFG[key] += step
		if CFG[key] > hi then CFG[key] = lo end
		saved.cfg[key] = CFG[key]
		markDirty()
		lab.Text = name .. ": " .. CFG[key]
	end, keywords)
end

local function setAll(list_, v)
	for _, k in ipairs(list_) do if T[k] then T[k](v, true) end end
	notify("Tüm Anti: " .. (v and "AÇIK" or "KAPALI"), v)
end

------------------------------------------------------------
-- SAYFALAR
------------------------------------------------------------
-- HAREKET
tog("Hareket", "Fly", "fly", function(on) if on then flyOn() else flyOff() end end, "uç ucmak")
tog("Hareket", "Noclip", "noclip", function(on) if not on then restoreNoclip() end end, "duvar")
tog("Hareket", "Hız", "speed", function(on)
	local h = hum()
	if h and not on then h.WalkSpeed = base.ws or 16 end
end, "speed kosma")
tog("Hareket", "Sonsuz Zıplama", "infjump", nil, "jump ziplama")
tog("Hareket", "Sınırsız Zoom", "zoom", function(on) lp.CameraMaxZoomDistance = on and 3000 or 128 end, "kamera camera")
hold("Hareket", "Fly Yukarı ▲ (basılı tut)", function() flyUp = 1 end, function() flyUp = 0 end)
hold("Hareket", "Fly Aşağı ▼ (basılı tut)", function() flyUp = -1 end, function() flyUp = 0 end)
stepBtn("Hareket", "Fly Hızı", "flySpeed", 20, 200, 20)
stepBtn("Hareket", "Yürüme Hızı", "walkSpeed", 30, 150, 20)

-- KORUMA
tog("Koruma", "Anti-Fling", "antifling", function(on)
	if not on and not S.antidev then restoreCol() end
end, "savrulma firlatma ucurma")
tog("Koruma", "Anti-CarFling (araba)", "anticar", function(on) if not on then restoreCars() end end, "car araba arac vehicle")
tog("Koruma", "Anti-Void", "antivoid", nil, "bosluk dusme")
tog("Koruma", "Anti-Ragdoll/Trip", "antiragdoll", function() local h = hum() if h then applyStates(h) end end, "takilma dusme")
tog("Koruma", "Anti-Sit (araca binmeyi de keser)", "antisit", function() local h = hum() if h then applyStates(h) end end, "oturma koltuk seat")
tog("Koruma", "Anti-Çekme/TP", "antitp", nil, "teleport isinlama")
tog("Koruma", "Anti-Attach/Weld/Güç", "antiattach", nil, "bodymover weld yapisma")
tog("Koruma", "Anti-Freeze/Anchor", "antifreeze", nil, "donma")
tog("Koruma", "Anti-Yavaşlatma", "antislow", nil, "slow walkspeed")
tog("Koruma", "Anti-Yerçekimi Hilesi", "antigrav", function(on)
	if on then base.grav = workspace.Gravity end
end, "gravity fizik physics")
tog("Koruma", "Anti-Tool (elindekini bırak)", "antitool", nil, "esya silah")

-- GELİŞMİŞ
tog("Gelişmiş", "Anti-Crash (parça/ses/GUI spam)", "anticrash", function(on)
	if not on then restoreStorm() end
end, "cokertme sunucu spam lag patlama explosion")
tog("Gelişmiş", "Anti-Dev Boy (dev avatar)", "antidev", function(on)
	if not on then
		restoreDev()
		if not S.antifling then restoreCol() end
	end
end, "dev buyuk giant boyut")
tog("Gelişmiş", "Anti-Lag (parçacık/ışık/ağır avatar)", "antilag", function(on)
	if not on then restoreFx() restoreDimmed() end
end, "kasma fps particle")
tog("Gelişmiş", "Uzak Oyuncuları Gizle", "antifar", function(on) if not on then restoreFar() end end, "fps kasma mesafe")
tog("Gelişmiş", "FPS Boost (grafik düşür)", "fpsboost", fpsBoost, "kasma telefon grafik golge")
tog("Gelişmiş", "Anti-Ses Spam", "antisound", function(on) if not on then restoreSnd() end end, "sound muzik")
tog("Gelişmiş", "Anti-Blur/Flash", "antifx", function(on) if not on then restoreScr() end end, "ekran efekt bulanik")
tog("Gelişmiş", "Anti-AFK", "antiafk", nil, "atilma idle")

-- ARAÇLAR
btn("Araçlar", "Konum Kaydet", function(_, lab)
	local r = root()
	if r then
		savedCF = r.CFrame
		notify("Konum kaydedildi", true)
	end
end, "save")
btn("Araçlar", "Kayıtlı Konuma Dön", function()
	local r = root()
	if r and savedCF then tpGrace = 0.5 r.CFrame = savedCF end
end)
btn("Araçlar", "Son Güvenli Noktaya Dön", function()
	local r = root()
	if r and lastSafe then
		tpGrace = 0.5
		r.AssemblyLinearVelocity = Vector3.zero
		r.CFrame = lastSafe + Vector3.new(0, 3, 0)
	end
end, "kurtul")
btn("Araçlar", "Rejoin (aynı sunucu)", function()
	local ok = pcall(function() TS:TeleportToPlaceInstance(game.PlaceId, game.JobId, lp) end)
	if not ok then notify("Rejoin başarısız") end
end)
btn("Araçlar", "Server Hop", function()
	local ok = pcall(function() TS:Teleport(game.PlaceId, lp) end)
	if not ok then notify("Server Hop başarısız") end
end)
btn("Araçlar", "Karakteri Sıfırla", function()
	local h = hum()
	if h then h.Health = 0 end
end, "reset")
btn("Araçlar", "Tüm Anti: AÇ", function() setAll(ANTI, true) end)
btn("Araçlar", "Tüm Anti: KAPAT", function() setAll(ANTI, false) end)

-- AYARLAR
tog("Ayarlar", "Bildirimler", "notif", nil, "notification")
tog("Ayarlar", "Otomatik Koruma Bildirimi", "autonotif", nil, "uyari")
tog("Ayarlar", "Açılış Videosu", "intro", nil, "intro video")
stepBtn("Ayarlar", "Fling Hız Limiti", "flingLin", 60, 240, 20, "hassasiyet")
stepBtn("Ayarlar", "Araç Tarama Yarıçapı", "carRadius", 30, 90, 15, "car")
stepBtn("Ayarlar", "Crash Eşiği (parça/sn)", "crashParts", 200, 800, 200)
stepBtn("Ayarlar", "Uzak Oyuncu Mesafesi", "farDist", 100, 500, 100)
btn("Ayarlar", "Topu Ortala", function()
	saved.ball = nil
	markDirty()
	if _G.__XAntiBallReset then _G.__XAntiBallReset() end
	notify("Top sıfırlandı", true)
end, "x logo")
btn("Ayarlar", "Kayıtları Sıfırla", function()
	for k in pairs(saved.flags) do saved.flags[k] = nil end
	for k in pairs(saved.cfg) do saved.cfg[k] = nil end
	saved.menuPos, saved.ball, saved.tab = nil, nil, nil
	markDirty()
	notify("Kayıtlar silindi (yeniden çalıştırınca varsayılan)", true)
end, "reset ayar")
btn("Ayarlar", "Menüyü Kaldır", function()
	if _G.__XAntiCleanup then _G.__XAntiCleanup() end
end, "kapat destroy")

------------------------------------------------------------
-- SÜRÜKLEME (menü başlığı + X topu)
------------------------------------------------------------
local function makeDraggable(handle, target, onTap, onSave)
	local dragging, startIn, startPos, moved = false, nil, nil, 0
	handle.InputBegan:Connect(function(i)
		if isTap(i) then
			dragging = true
			startIn = i.Position
			startPos = target.Position
			moved = 0
			local cn
			cn = i.Changed:Connect(function()
				if i.UserInputState == Enum.UserInputState.End then
					dragging = false
					cn:Disconnect()
					if moved < 6 then
						if onTap then onTap() end
					elseif onSave then
						onSave()
					end
				end
			end)
		end
	end)
	C(UIS.InputChanged, function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseMovement) then
			local d = i.Position - startIn
			moved = math.max(moved, math.abs(d.X) + math.abs(d.Y))
			if moved < 6 then return end
			local vp = gui.AbsoluteSize
			target.Position = UDim2.fromScale(
				math.clamp(startPos.X.Scale + d.X / vp.X, 0.03, 0.97),
				math.clamp(startPos.Y.Scale + d.Y / vp.Y, 0.03, 0.97)
			)
		end
	end)
end

makeDraggable(head, main, nil, function()
	saved.menuPos = {main.Position.X.Scale, main.Position.Y.Scale}
	markDirty()
end)

------------------------------------------------------------
-- X TOPU (sürekli dönen, menüyü açar/kapatır, yeri kayıtlı)
------------------------------------------------------------
local bs = UIS.TouchEnabled and 48 or 54
local ball = Instance.new("TextButton")
ball.Name = "XBall"
ball.Text = ""
ball.AutoButtonColor = false
ball.AnchorPoint = Vector2.new(0.5, 0.5)
ball.Size = UDim2.fromOffset(bs, bs)
ball.BackgroundColor3 = Color3.fromRGB(120, 10, 25)
ball.ZIndex = 20
ball.Parent = gui
corner(ball, UDim.new(1, 0))
local bstroke = Instance.new("UIStroke")
bstroke.Color = COL.accent
bstroke.Thickness = 2
bstroke.Parent = ball
local spin = Instance.new("ImageLabel")
spin.BackgroundTransparency = 1
spin.AnchorPoint = Vector2.new(0.5, 0.5)
spin.Position = UDim2.fromScale(0.5, 0.5)
spin.Size = UDim2.fromScale(1, 1)
spin.ZIndex = 21
spin.Parent = ball
local ballTxt = Instance.new("TextLabel")
ballTxt.BackgroundTransparency = 1
ballTxt.Size = UDim2.fromScale(1, 1)
ballTxt.Text = "X"
ballTxt.TextColor3 = Color3.new(1, 1, 1)
ballTxt.Font = Enum.Font.GothamBlack
ballTxt.TextSize = 24
ballTxt.ZIndex = 22
ballTxt.Parent = ball

local function placeBall()
	local b = saved.ball
	if type(b) == "table" and type(b[1]) == "number" and type(b[2]) == "number" then
		ball.Position = UDim2.fromScale(math.clamp(b[1], 0.03, 0.97), math.clamp(b[2], 0.03, 0.97))
	else
		ball.Position = UDim2.fromScale(0.06, 0.5)
	end
end
placeBall()
_G.__XAntiBallReset = placeBall

local function setOpen(v)
	main.Visible = v
	saved.open = v
	markDirty()
end
mini.Activated:Connect(function() setOpen(false) end)
makeDraggable(ball, ball, function() setOpen(not main.Visible) end, function()
	saved.ball = {ball.Position.X.Scale, ball.Position.Y.Scale}
	markDirty()
end)

C(RS.RenderStepped, function(dt)
	spin.Rotation = (spin.Rotation + 70 * dt) % 360
end)

refresh()

------------------------------------------------------------
-- GÖRSELLERİ İNDİR (arka planda; menü beklemez)
------------------------------------------------------------
task.spawn(function()
	local xl = asset("xlogo.png")
	if xl and alive then spin.Image = xl ballTxt.Visible = false ball.BackgroundTransparency = 1 end
	local bh = asset("blackhole.jpg")
	if bh and alive then bgImg.Image = bh end
	local jt = asset("jet.jpg")
	if jt and alive then
		jetId = jt
		for _, l in ipairs(jetLabels) do l.Image = jt end
	end
end)

------------------------------------------------------------
-- AÇILIŞ VİDEOSU
------------------------------------------------------------
local introGui
local function playIntro()
	if not (canFS and _gca and S.intro) then return end
	local id
	for _, n in ipairs({"intro.webm", "intro.mp4"}) do
		id = asset(n)
		if id then break end
	end
	if not id or not alive then return end

	introGui = Instance.new("ScreenGui")
	introGui.Name = "XAntiIntro"
	introGui.ResetOnSpawn = false
	introGui.IgnoreGuiInset = true
	introGui.DisplayOrder = 1000
	introGui.Parent = guiParent
	local bgf = Instance.new("Frame")
	bgf.Size = UDim2.fromScale(1, 1)
	bgf.BackgroundColor3 = Color3.new(0, 0, 0)
	bgf.BorderSizePixel = 0
	bgf.Parent = introGui
	local vf = Instance.new("VideoFrame")
	vf.AnchorPoint = Vector2.new(0.5, 0.5)
	vf.Position = UDim2.fromScale(0.5, 0.5)
	vf.Size = UDim2.fromScale(1, 1)
	vf.BackgroundTransparency = 1
	vf.Looped = false
	vf.Volume = 0.6
	vf.Video = id
	vf.Parent = bgf
	local ar = Instance.new("UIAspectRatioConstraint")
	ar.AspectRatio = 720 / 576
	ar.Parent = vf
	local skip = Instance.new("TextButton")
	skip.AnchorPoint = Vector2.new(1, 1)
	skip.Position = UDim2.new(1, -14, 1, -14)
	skip.Size = UDim2.fromOffset(80, 30)
	skip.BackgroundColor3 = COL.tabOn
	skip.TextColor3 = Color3.new(1, 1, 1)
	skip.Font = Enum.Font.GothamBold
	skip.TextSize = 14
	skip.Text = "Geç ▶"
	skip.ZIndex = 5
	skip.Parent = bgf
	corner(skip, 8)
	local cap = Instance.new("TextLabel")
	cap.AnchorPoint = Vector2.new(0.5, 1)
	cap.Position = UDim2.new(0.5, 0, 1, -16)
	cap.Size = UDim2.fromOffset(240, 20)
	cap.BackgroundTransparency = 1
	cap.Text = "X Anti Menü · By Rip-XTurkX"
	cap.TextColor3 = COL.accent
	cap.Font = Enum.Font.GothamBold
	cap.TextSize = 14
	cap.ZIndex = 5
	cap.Parent = bgf

	local skipped = false
	skip.Activated:Connect(function() skipped = true end)

	local t0 = os.clock()
	while alive and not vf.IsLoaded and os.clock() - t0 < 4 do task.wait(0.1) end
	if vf.IsLoaded and alive then
		vf:Play()
		local t1 = os.clock()
		while alive and not skipped and vf.Playing and os.clock() - t1 < 12 do task.wait(0.1) end
	end
	if introGui then introGui:Destroy() introGui = nil end
end

------------------------------------------------------------
-- KARAKTER OLAYLARI
------------------------------------------------------------
local function onChar(c)
	local h = c:WaitForChild("Humanoid", 10)
	if not h then return end
	task.wait(0.2)
	base.ws, base.jp, base.jh = h.WalkSpeed, h.JumpPower, h.JumpHeight
	tpGrace = 1.5
	prevCF = nil
	applyStates(h)
	if S.fly then flyOn() end
end
C(lp.CharacterAdded, onChar)
if lp.Character then task.spawn(onChar, lp.Character) end

C(UIS.JumpRequest, function()
	if S.infjump then
		local h = hum()
		if h then h:ChangeState(Enum.HumanoidStateType.Jumping) end
	end
end)

C(lp.Idled, function()
	if S.antiafk then
		pcall(function()
			VU:CaptureController()
			VU:ClickButton2(Vector2.new())
		end)
	end
end)

base.grav = workspace.Gravity

------------------------------------------------------------
-- STEPPED: çarpışma işleri (fizikten önce)
------------------------------------------------------------
C(RS.Stepped, function()
	local c = lp.Character
	if S.noclip and c then
		for _, p in ipairs(c:GetDescendants()) do
			if p:IsA("BasePart") and p.CanCollide then
				ncOrig[p] = true
				p.CanCollide = false
			end
		end
	end
	for _, d in pairs(cache) do
		if S.antifling or (S.antidev and d.giant) then
			for _, part in ipairs(d.parts) do
				if part.Parent and part.CanCollide then
					colOrig[part] = true
					part.CanCollide = false
				end
			end
		end
	end
end)

------------------------------------------------------------
-- HEARTBEAT: ana koruma döngüsü
------------------------------------------------------------
local slowAcc, carAcc = 0, 0
local fpsN, fpsT = 0, 0
local op = OverlapParams.new()
op.FilterType = Enum.RaycastFilterType.Exclude

C(RS.Heartbeat, function(dt)
	fpsN += 1
	fpsT += dt
	tpGrace = math.max(0, tpGrace - dt)

	local c, r, h = lp.Character, root(), hum()
	if not (c and r and h) or h.Health <= 0 then
		prevCF = nil
		return
	end

	local cam = workspace.CurrentCamera
	local v, w = r.AssemblyLinearVelocity, r.AssemblyAngularVelocity
	local flat = Vector3.new(v.X, 0, v.Z).Magnitude
	local seated = h.SeatPart ~= nil
	local hit = false
	local fd = workspace.FallenPartsDestroyHeight
	local voidY = (fd > -1e5) and (fd + 80) or -450

	-- FLY
	if S.fly and flyBV and flyBV.Parent and flyBG and cam then
		local md = h.MoveDirection
		local look = cam.CFrame.LookVector
		local flatLook = Vector3.new(look.X, 0, look.Z)
		local vy = flyUp * CFG.flySpeed
		if md.Magnitude > 0 and flatLook.Magnitude > 0.01 then
			vy += look.Y * md:Dot(flatLook.Unit) * CFG.flySpeed
		end
		flyBV.Velocity = md * CFG.flySpeed + Vector3.new(0, vy, 0)
		flyBG.CFrame = cam.CFrame
	end

	-- HIZ / ANTI-YAVAŞLATMA
	if S.speed then
		h.WalkSpeed = CFG.walkSpeed
	elseif S.antislow then
		if base.ws and h.WalkSpeed < base.ws then h.WalkSpeed = base.ws end
		if h.UseJumpPower then
			if base.jp and h.JumpPower < base.jp then h.JumpPower = base.jp end
		else
			if base.jh and h.JumpHeight < base.jh then h.JumpHeight = base.jh end
		end
	end

	-- ANTI-TP / ANTI-ÇEKME
	if S.antitp and prevCF and tpGrace <= 0 then
		local allowed = CFG.tpDist + v.Magnitude * dt * 2
		if (r.Position - prevCF.Position).Magnitude > allowed then
			r.CFrame = prevCF
			r.AssemblyLinearVelocity = Vector3.zero
			hit = true
			flag("tp")
		end
	end

	-- ANTI-FLING
	if S.antifling and not hit and not S.fly and not seated then
		if flat > CFG.flingLin or v.Y > CFG.flingUp or w.Magnitude > CFG.flingAng then
			r.AssemblyLinearVelocity = Vector3.zero
			r.AssemblyAngularVelocity = Vector3.zero
			if lastSafe then
				r.CFrame = lastSafe
				tpGrace = 0.3
			end
			hit = true
			flag("fling")
		end
	end

	-- ANTI-VOID
	if S.antivoid and not hit and lastSafe and r.Position.Y < voidY then
		r.AssemblyLinearVelocity = Vector3.zero
		r.AssemblyAngularVelocity = Vector3.zero
		r.CFrame = lastSafe + Vector3.new(0, 3, 0)
		tpGrace = 0.3
		hit = true
		flag("void")
	end

	-- ANTI-SIT
	if S.antisit and h.Sit then
		h.Sit = false
		flag("sit")
	end

	-- ANTI-RAGDOLL / TRIP
	if S.antiragdoll and not S.fly then
		local st = h:GetState()
		if st == Enum.HumanoidStateType.Ragdoll
			or st == Enum.HumanoidStateType.FallingDown
			or st == Enum.HumanoidStateType.PlatformStanding then
			h:ChangeState(Enum.HumanoidStateType.GettingUp)
			flag("ragdoll")
		end
		if h.PlatformStand then h.PlatformStand = false end
	end

	-- ANTI-CARFLING (20 Hz)
	if S.anticar then
		carAcc += dt
		if carAcc >= 0.05 then
			carAcc = 0
			op.FilterDescendantsInstances = {c}
			local mine = h.SeatPart and h.SeatPart.AssemblyRootPart
			local any = false
			for _, p in ipairs(workspace:GetPartBoundsInRadius(r.Position, CFG.carRadius, op)) do
				if not p.Anchored and p.CanCollide and p.AssemblyRootPart ~= mine
					and p.AssemblyLinearVelocity.Magnitude > CFG.carSpeed then
					p.CanCollide = false
					carOff[p] = true
					any = true
				end
			end
			if any then flag("car") end
		end
	end

	-- YAVAŞ TARAMA (10 Hz): attach / freeze / yerçekimi / tool
	slowAcc += dt
	if slowAcc >= 0.1 then
		slowAcc = 0

		if S.antiattach then
			for _, d in ipairs(c:GetDescendants()) do
				if d.Name:sub(1, 4) ~= "_AM_" then
					if d:IsA("BodyMover") or d:IsA("AlignPosition") or d:IsA("AlignOrientation")
						or d:IsA("LinearVelocity") or d:IsA("AngularVelocity") or d:IsA("VectorForce")
						or d:IsA("Torque") or d:IsA("LineForce") then
						d:Destroy()
						flag("attach")
					elseif d:IsA("Weld") or d:IsA("WeldConstraint") then
						local a, b = d.Part0, d.Part1
						if (a and not a:IsDescendantOf(c)) or (b and not b:IsDescendantOf(c)) then
							d:Destroy()
							flag("attach")
						end
					elseif d:IsA("RopeConstraint") or d:IsA("RodConstraint") or d:IsA("SpringConstraint") then
						local a, b = d.Attachment0, d.Attachment1
						if (a and not a:IsDescendantOf(c)) or (b and not b:IsDescendantOf(c)) then
							d:Destroy()
							flag("attach")
						end
					end
				end
			end
		end

		if S.antifreeze then
			for _, p in ipairs(c:GetDescendants()) do
				if p:IsA("BasePart") and p.Anchored then
					p.Anchored = false
					flag("freeze")
				end
			end
		end

		if S.antigrav and base.grav and math.abs(workspace.Gravity - base.grav) > 0.5 then
			workspace.Gravity = base.grav
			flag("grav")
		end

		if S.antitool and c:FindFirstChildOfClass("Tool") then
			pcall(function() h:UnequipTools() end)
			flag("tool")
		end
	end

	-- GÜVENLİ NOKTA KAYDI
	if not hit and flat < 80 and math.abs(v.Y) < 120 and w.Magnitude < 30 and r.Position.Y > voidY then
		lastSafe = r.CFrame
	end
	prevCF = r.CFrame
end)

------------------------------------------------------------
-- YAVAŞ DÖNGÜ (0.5 sn): diğer oyuncular + efektler + istatistik
------------------------------------------------------------
task.spawn(function()
	local n = 0
	while alive do
		n += 1
		if n % 2 == 0 then
			for _, p in ipairs(Players:GetPlayers()) do
				if p ~= lp then scan(p) end
			end
		end

		local myc, myr = lp.Character, root()

		for _, d in pairs(cache) do
			if d.char then
				-- dev boy
				if S.antidev then
					local ok, size = pcall(function() return d.char:GetExtentsSize() end)
					d.giant = ok and size.Y > CFG.giantY
					if d.giant then
						for _, part in ipairs(d.parts) do
							if part.Parent then
								part.LocalTransparencyModifier = 0.85
								dimmed[part] = true
							end
						end
					end
				end
				-- parçacık / ışık + ağır avatar
				if S.antilag then
					for _, f in ipairs(d.fx) do
						if f.Parent and f.Enabled then
							f.Enabled = false
							fxOff[f] = true
						end
					end
					if d.heavy then
						for _, part in ipairs(d.parts) do
							if part.Parent then
								part.LocalTransparencyModifier = 1
								dimmed[part] = true
							end
						end
					end
				end
				-- uzaktaki oyuncuları gizle
				if S.antifar then
					local pr = d.char:FindFirstChild("HumanoidRootPart")
					local far = pr and myr and (pr.Position - myr.Position).Magnitude > CFG.farDist
					for _, part in ipairs(d.parts) do
						if part.Parent then
							if far then
								part.LocalTransparencyModifier = 1
								farHidden[part] = true
							elseif farHidden[part] then
								part.LocalTransparencyModifier = 0
								farHidden[part] = nil
							end
						end
					end
				end
				-- ses spam
				if S.antisound then
					for _, s in ipairs(d.snd) do
						if s.Parent and s.Volume > 0 then
							if not sndOff[s] then sndOff[s] = s.Volume end
							s.Volume = 0
						end
					end
				end
				-- üstüme kaynak yapılmış weld'ler
				if S.antiattach and myc then
					for _, j in ipairs(d.joints) do
						if j.Parent then
							local a, b = j.Part0, j.Part1
							if (a and a:IsDescendantOf(myc)) or (b and b:IsDescendantOf(myc)) then
								j:Destroy()
								flag("attach")
							end
						end
					end
				end
			end
		end

		-- ekran efektleri
		if S.antifx then
			killScreenFx(Lighting)
			killScreenFx(workspace.CurrentCamera)
		end

		-- fırtına bitince: çapalı (harita) parçaları geri aç
		if os.clock() > stormUntil + 10 and next(stormParts) then restoreStorm() end

		-- araç çarpışma geri yükleme
		for p in pairs(carOff) do
			if not p.Parent then
				carOff[p] = nil
			elseif not myr
				or p.AssemblyLinearVelocity.Magnitude < CFG.carSpeed * 0.5
				or (p.Position - myr.Position).Magnitude > CFG.carRadius + 15 then
				p.CanCollide = true
				carOff[p] = nil
			end
		end

		-- FPS / ping / sayaç
		local fps = fpsT > 0 and math.floor(fpsN / fpsT + 0.5) or 0
		fpsN, fpsT = 0, 0
		local ping = 0
		pcall(function() ping = math.floor(lp:GetNetworkPing() * 1000) end)
		stats.Text = ("FPS %d · Ping %dms · Engellenen: %d"):format(fps, ping, blocked)

		task.wait(0.5)
	end
end)

------------------------------------------------------------
-- KAYITLI DURUMU GERİ YÜKLE (kaldığın yerden devam)
------------------------------------------------------------
for k, v in pairs(saved.flags) do
	if T[k] and type(v) == "boolean" and S[k] ~= v then T[k](v, true) end
end

------------------------------------------------------------
-- TEMİZLİK (yeniden çalıştırma / "Menüyü Kaldır")
------------------------------------------------------------
_G.__XAntiCleanup = function()
	alive = false
	for _, cn in ipairs(conns) do pcall(function() cn:Disconnect() end) end
	flyOff()
	restoreCol() restoreNoclip() restoreCars() restoreDev() restoreFar()
	restoreFx() restoreSnd() restoreScr() restoreStorm()
	fpsBoost(false)
	if base.ws then local h = hum() if h then h.WalkSpeed = base.ws end end
	writeState()
	if introGui then introGui:Destroy() end
	gui:Destroy()
	_G.__XAntiCleanup = nil
end

task.spawn(function()
	playIntro()
	if alive then notify("X Anti Menü hazır · By Rip-XTurkX", true) end
end)
