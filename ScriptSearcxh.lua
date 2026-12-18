--[[
	Script Search
	Busca uma palavra ou codigo dentro de todos os LocalScripts e ModuleScripts.

	Como usar:
	  1. Execute este script no executor (antes ou depois do Dex).
	  2. Digite a palavra/codigo na caixa e clique em Buscar (ou aperte Enter).
	  3. Clique no nome de um resultado para copiar o caminho do script.
	  4. Clique numa linha encontrada para abrir o editor, edite e clique em Salvar.

	Botoes:
	  Aa   = diferencia maiusculas de minusculas
	  Core = inclui scripts do CoreGui / CorePackages
	  -    = minimiza    X = fecha

	Requer um executor com decompile() (ou Source legivel).
	Usa getnilinstances / getscripts / getloadedmodules quando existirem.
]]

local NAME = "ScriptSearchPlugin"
local MAX_RESULTS = 300 -- maximo de scripts listados
local MAX_LINES = 6 -- maximo de linhas mostradas por script
local SNIPPET = 110 -- tamanho maximo do trecho de cada linha

----------------------------------------------------------------------
-- Servicos
----------------------------------------------------------------------
local function getService(name)
	local ok, svc = pcall(game.GetService, game, name)
	if ok then
		return svc
	end
	return nil
end

local Players = getService("Players")
local UserInputService = getService("UserInputService")

----------------------------------------------------------------------
-- Cores
----------------------------------------------------------------------
local C = {
	bg = Color3.fromRGB(18, 20, 24),
	top = Color3.fromRGB(26, 29, 35),
	panel = Color3.fromRGB(30, 33, 40),
	list = Color3.fromRGB(22, 24, 29),
	stroke = Color3.fromRGB(48, 52, 62),
	text = Color3.fromRGB(230, 232, 236),
	muted = Color3.fromRGB(140, 146, 160),
	accent = Color3.fromRGB(79, 140, 255),
	danger = Color3.fromRGB(214, 78, 78),
	hover = Color3.fromRGB(44, 48, 58),
}

----------------------------------------------------------------------
-- Utilitarios
----------------------------------------------------------------------
local conns = {}
local token = 0 -- identifica a busca atual (aumenta para cancelar)

local function conn(signal, fn)
	local c = signal:Connect(fn)
	conns[#conns + 1] = c
	return c
end

local function new(class, props, parent)
	local inst = Instance.new(class)
	for k, v in pairs(props) do
		inst[k] = v
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function corner(inst, radius)
	return new("UICorner", { CornerRadius = UDim.new(0, radius) }, inst)
end

local function stroke(inst)
	return new("UIStroke", {
		Color = C.stroke,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, inst)
end

local function hover(btn, normal, over)
	conn(btn.MouseEnter, function()
		btn.BackgroundColor3 = over
	end)
	conn(btn.MouseLeave, function()
		btn.BackgroundColor3 = normal
	end)
end

local function esc(s)
	s = s:gsub("&", "&amp;")
	s = s:gsub("<", "&lt;")
	s = s:gsub(">", "&gt;")
	s = s:gsub('"', "&quot;")
	s = s:gsub("'", "&apos;")
	return s
end

local function safeGet(inst, prop)
	local ok, v = pcall(function()
		return inst[prop]
	end)
	if ok then
		return v
	end
	return nil
end

local function fullName(inst)
	local ok, n = pcall(function()
		return inst:GetFullName()
	end)
	if ok and n then
		return n
	end
	return tostring(safeGet(inst, "Name") or "?")
end

local function copyText(s)
	local fn = nil
	if type(setclipboard) == "function" then
		fn = setclipboard
	elseif type(toclipboard) == "function" then
		fn = toclipboard
	end
	if fn then
		local ok = pcall(fn, s)
		return ok
	end
	return false
end

----------------------------------------------------------------------
-- Container da GUI (remove versao antiga e escolhe onde colocar)
----------------------------------------------------------------------
local function getContainers()
	local list = {}
	if type(gethui) == "function" then
		local ok, h = pcall(gethui)
		if ok and h then
			list[#list + 1] = h
		end
	end
	local core = getService("CoreGui")
	if core then
		list[#list + 1] = core
	end
	local lp = Players and Players.LocalPlayer
	if lp then
		local pg = lp:FindFirstChildOfClass("PlayerGui")
		if pg then
			list[#list + 1] = pg
		end
	end
	return list
end

local containers = getContainers()

for _, container in ipairs(containers) do
	pcall(function()
		for _, child in ipairs(container:GetChildren()) do
			if child.Name == NAME then
				child:Destroy()
			end
		end
	end)
end

local gui = Instance.new("ScreenGui")
gui.Name = NAME
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

if type(syn) == "table" and type(syn.protect_gui) == "function" then
	pcall(syn.protect_gui, gui)
elseif type(protect_gui) == "function" then
	pcall(protect_gui, gui)
end

local parented = false
for _, container in ipairs(containers) do
	local ok = pcall(function()
		gui.Parent = container
	end)
	if ok and gui.Parent == container then
		parented = true
		break
	end
end

if not parented then
	warn("[ScriptSearch] Nao foi possivel criar a interface.")
	return
end

local function screenSize()
	local s = gui.AbsoluteSize
	if s.X <= 0 or s.Y <= 0 then
		local cam = workspace.CurrentCamera
		if cam then
			s = cam.ViewportSize
		else
			s = Vector2.new(800, 600)
		end
	end
	return s
end

----------------------------------------------------------------------
-- Interface
----------------------------------------------------------------------
local scr = screenSize()
local W = math.clamp(scr.X - 20, 260, 360)
local H = math.clamp(scr.Y - 40, 300, 440)
local TOP_H = 34

local main = new("Frame", {
	Name = "Main",
	Size = UDim2.fromOffset(W, H),
	Position = UDim2.fromOffset(math.max(0, math.floor((scr.X - W) / 2)), math.max(0, math.floor((scr.Y - H) / 2))),
	BackgroundColor3 = C.bg,
	BorderSizePixel = 0,
	ClipsDescendants = true,
	Active = true,
}, gui)
corner(main, 8)
stroke(main)

local top = new("Frame", {
	Name = "Top",
	Size = UDim2.new(1, 0, 0, TOP_H),
	BackgroundColor3 = C.top,
	BorderSizePixel = 0,
	Active = true,
}, main)

new("TextLabel", {
	Name = "Title",
	Size = UDim2.new(1, -90, 1, 0),
	Position = UDim2.fromOffset(12, 0),
	BackgroundTransparency = 1,
	Text = "Script Search",
	TextColor3 = C.text,
	Font = Enum.Font.GothamBold,
	TextSize = 14,
	TextXAlignment = Enum.TextXAlignment.Left,
}, top)

local minBtn = new("TextButton", {
	Name = "Minimize",
	Size = UDim2.fromOffset(28, 22),
	Position = UDim2.new(1, -66, 0.5, -11),
	BackgroundColor3 = C.panel,
	BorderSizePixel = 0,
	AutoButtonColor = false,
	Text = "-",
	TextColor3 = C.text,
	Font = Enum.Font.GothamBold,
	TextSize = 14,
}, top)
corner(minBtn, 4)
hover(minBtn, C.panel, C.hover)

local closeBtn = new("TextButton", {
	Name = "Close",
	Size = UDim2.fromOffset(28, 22),
	Position = UDim2.new(1, -34, 0.5, -11),
	BackgroundColor3 = C.panel,
	BorderSizePixel = 0,
	AutoButtonColor = false,
	Text = "X",
	TextColor3 = C.text,
	Font = Enum.Font.GothamBold,
	TextSize = 12,
}, top)
corner(closeBtn, 4)
hover(closeBtn, C.panel, C.danger)

local body = new("Frame", {
	Name = "Body",
	Size = UDim2.new(1, 0, 1, -TOP_H),
	Position = UDim2.fromOffset(0, TOP_H),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
}, main)

local box = new("TextBox", {
	Name = "Input",
	Size = UDim2.new(1, -102, 0, 32),
	Position = UDim2.fromOffset(10, 10),
	BackgroundColor3 = C.panel,
	BorderSizePixel = 0,
	Text = "",
	PlaceholderText = "Palavra ou código...",
	PlaceholderColor3 = C.muted,
	TextColor3 = C.text,
	Font = Enum.Font.Code,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
	ClearTextOnFocus = false,
	MultiLine = false,
}, body)
corner(box, 6)
stroke(box)
new("UIPadding", {
	PaddingLeft = UDim.new(0, 8),
	PaddingRight = UDim.new(0, 8),
}, box)

local searchBtn = new("TextButton", {
	Name = "Search",
	Size = UDim2.fromOffset(76, 32),
	Position = UDim2.new(1, -86, 0, 10),
	BackgroundColor3 = C.accent,
	BorderSizePixel = 0,
	AutoButtonColor = false,
	Text = "Buscar",
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold,
	TextSize = 13,
}, body)
corner(searchBtn, 6)

local function makeToggle(text, x, width, default)
	local state = { on = default }
	local b = new("TextButton", {
		Name = "Toggle" .. text,
		Size = UDim2.fromOffset(width, 24),
		Position = UDim2.fromOffset(x, 50),
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = text,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		BackgroundColor3 = C.panel,
		TextColor3 = C.muted,
	}, body)
	corner(b, 5)
	local function paint()
		if state.on then
			b.BackgroundColor3 = C.accent
			b.TextColor3 = Color3.new(1, 1, 1)
		else
			b.BackgroundColor3 = C.panel
			b.TextColor3 = C.muted
		end
	end
	paint()
	conn(b.MouseButton1Click, function()
		state.on = not state.on
		paint()
	end)
	return state
end

local caseToggle = makeToggle("Aa", 10, 34, false)
local coreToggle = makeToggle("Core", 50, 48, false)

local statusLabel = new("TextLabel", {
	Name = "Status",
	Size = UDim2.new(1, -116, 0, 24),
	Position = UDim2.fromOffset(106, 50),
	BackgroundTransparency = 1,
	Text = "Nome: copia o caminho | Linha: abre o editor",
	TextColor3 = C.muted,
	Font = Enum.Font.Gotham,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
}, body)

local results = new("ScrollingFrame", {
	Name = "Results",
	Size = UDim2.new(1, -20, 1, -92),
	Position = UDim2.fromOffset(10, 82),
	BackgroundColor3 = C.list,
	BorderSizePixel = 0,
	ScrollBarThickness = 4,
	ScrollBarImageColor3 = C.muted,
	CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollingDirection = Enum.ScrollingDirection.Y,
}, body)
corner(results, 6)
stroke(results)
new("UIListLayout", {
	Padding = UDim.new(0, 6),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, results)
new("UIPadding", {
	PaddingTop = UDim.new(0, 6),
	PaddingBottom = UDim.new(0, 6),
	PaddingLeft = UDim.new(0, 6),
	PaddingRight = UDim.new(0, 10),
}, results)

local function setStatus(text)
	statusLabel.Text = text
end

----------------------------------------------------------------------
-- Arrastar janelas (mouse e toque)
----------------------------------------------------------------------
local function clampPosition(x, y, width)
	local s = screenSize()
	local minX = -(width - 70)
	x = math.clamp(x, minX, math.max(s.X - 70, minX))
	y = math.clamp(y, 0, math.max(s.Y - TOP_H, 0))
	return x, y
end

local function makeDraggable(handle, frame, width, bag)
	local dragging = false
	local dragStart = nil
	local startPos = nil

	local function link(signal, fn)
		local c = signal:Connect(fn)
		bag[#bag + 1] = c
		return c
	end

	link(handle.InputBegan, function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = frame.Position
			local ec = nil
			ec = input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
					if ec then
						ec:Disconnect()
					end
				end
			end)
		end
	end)

	link(UserInputService.InputChanged, function(input)
		if not dragging or not dragStart or not startPos then
			return
		end
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseMovement or t == Enum.UserInputType.Touch then
			local d = input.Position - dragStart
			local x, y = clampPosition(startPos.X.Offset + d.X, startPos.Y.Offset + d.Y, width)
			frame.Position = UDim2.fromOffset(x, y)
		end
	end)

	link(UserInputService.InputEnded, function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
end

makeDraggable(top, main, W, conns)

local closeEditor = nil -- definido mais abaixo (editor de codigo)

----------------------------------------------------------------------
-- Minimizar / fechar
----------------------------------------------------------------------
local minimized = false

conn(minBtn.MouseButton1Click, function()
	minimized = not minimized
	body.Visible = not minimized
	if minimized then
		main.Size = UDim2.fromOffset(W, TOP_H)
		minBtn.Text = "+"
	else
		main.Size = UDim2.fromOffset(W, H)
		minBtn.Text = "-"
	end
end)

conn(closeBtn.MouseButton1Click, function()
	token = token + 1
	if closeEditor then
		closeEditor()
	end
	for _, c in ipairs(conns) do
		pcall(function()
			c:Disconnect()
		end)
	end
	table.clear(conns)
	pcall(function()
		gui:Destroy()
	end)
end)

----------------------------------------------------------------------
-- Coleta e leitura dos scripts
----------------------------------------------------------------------
local sourceCache = setmetatable({}, { __mode = "k" })

local function collectScripts(includeCore)
	local list, seen = {}, {}
	local coreGui = getService("CoreGui")
	local corePkgs = getService("CorePackages")

	local function isCore(inst)
		local ok, res = pcall(function()
			if coreGui and inst:IsDescendantOf(coreGui) then
				return true
			end
			if corePkgs and inst:IsDescendantOf(corePkgs) then
				return true
			end
			return false
		end)
		return ok and res == true
	end

	local function add(inst)
		if typeof(inst) ~= "Instance" or seen[inst] then
			return
		end
		local ok, isLua = pcall(function()
			return inst:IsA("LocalScript") or inst:IsA("ModuleScript")
		end)
		if not ok or not isLua then
			return
		end
		seen[inst] = true
		if not includeCore and isCore(inst) then
			return
		end
		list[#list + 1] = inst
	end

	pcall(function()
		for _, d in ipairs(game:GetDescendants()) do
			add(d)
		end
	end)

	local function addAll(fn)
		if type(fn) ~= "function" then
			return
		end
		pcall(function()
			for k, v in pairs(fn()) do
				add(k)
				add(v)
			end
		end)
	end

	addAll(getnilinstances)
	addAll(getscripts)
	addAll(getloadedmodules)

	return list
end

local function getSource(inst)
	local cached = sourceCache[inst]
	if cached then
		return cached
	end
	local src = nil
	if type(decompile) == "function" then
		local ok, res = pcall(decompile, inst)
		if ok and type(res) == "string" and res ~= "" then
			src = res
		end
	end
	if not src then
		local ok, res = pcall(function()
			return inst.Source
		end)
		if ok and type(res) == "string" and res ~= "" then
			src = res
		end
	end
	if src then
		sourceCache[inst] = src
	end
	return src
end

----------------------------------------------------------------------
-- Editor de codigo (abre ao clicar numa linha encontrada)
----------------------------------------------------------------------
local CONTEXT = 8 -- linhas antes/depois da linha clicada
local editorConns = {}
local editorFrame = nil

closeEditor = function()
	for _, c in ipairs(editorConns) do
		pcall(function()
			c:Disconnect()
		end)
	end
	table.clear(editorConns)
	if editorFrame then
		pcall(function()
			editorFrame:Destroy()
		end)
		editorFrame = nil
	end
end

-- salva o script completo em workspace/ScriptSearch/
local function saveToFile(inst, src)
	if type(writefile) ~= "function" then
		return nil
	end
	local nm = tostring(safeGet(inst, "Name") or "script"):gsub("[^%w_%-]", "_")
	local path = fullName(inst)
	local sum = 0
	for i = 1, #path do
		sum = (sum * 31 + path:byte(i)) % 1000003
	end
	local base = nm .. "_" .. tostring(sum) .. ".lua"

	if type(isfolder) == "function" and type(makefolder) == "function" then
		local okf, exists = pcall(isfolder, "ScriptSearch")
		if okf and not exists then
			pcall(makefolder, "ScriptSearch")
		end
	end

	local file = "ScriptSearch/" .. base
	if pcall(writefile, file, src) then
		return file
	end
	if pcall(writefile, base, src) then
		return base
	end
	return nil
end

-- tenta aplicar o codigo novo no proprio script (depende do executor)
local function applySource(inst, newSrc)
	if type(setscriptsource) == "function" then
		if pcall(setscriptsource, inst, newSrc) then
			return true
		end
	end
	local ok = pcall(function()
		inst.Source = newSrc
	end)
	return ok
end

local function openEditor(inst, lineNo)
	closeEditor()

	local src = getSource(inst)
	if not src then
		setStatus("Não foi possível ler o script")
		return
	end

	local allLines = string.split(src, "\n")
	local a = math.max(1, lineNo - CONTEXT)
	local b = math.min(#allLines, lineNo + CONTEXT)

	local part = {}
	for i = a, b do
		part[#part + 1] = (allLines[i]:gsub("\r", ""))
	end

	local s = screenSize()
	local EW = math.clamp(s.X - 20, 260, 380)
	local EH = math.clamp(s.Y - 40, 260, 340)
	local mp = main.Position
	local ex, ey = clampPosition(mp.X.Offset + 24, mp.Y.Offset + 50, EW)

	local frame = new("Frame", {
		Name = "Editor",
		Size = UDim2.fromOffset(EW, EH),
		Position = UDim2.fromOffset(ex, ey),
		BackgroundColor3 = C.bg,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Active = true,
	}, gui)
	editorFrame = frame
	corner(frame, 8)
	stroke(frame)

	local function econn(signal, fn)
		local c = signal:Connect(fn)
		editorConns[#editorConns + 1] = c
		return c
	end

	local etop = new("Frame", {
		Name = "Top",
		Size = UDim2.new(1, 0, 0, TOP_H),
		BackgroundColor3 = C.top,
		BorderSizePixel = 0,
		Active = true,
	}, frame)

	local titleLabel = new("TextLabel", {
		Name = "Title",
		Size = UDim2.new(1, -52, 1, 0),
		Position = UDim2.fromOffset(12, 0),
		BackgroundTransparency = 1,
		Text = "",
		TextColor3 = C.text,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, etop)

	local scriptName = tostring(safeGet(inst, "Name") or "?")
	local function updateTitle()
		titleLabel.Text = "Editar  " .. scriptName .. "  |  linhas " .. tostring(a) .. "-" .. tostring(b)
	end
	updateTitle()

	local eclose = new("TextButton", {
		Name = "Close",
		Size = UDim2.fromOffset(28, 22),
		Position = UDim2.new(1, -34, 0.5, -11),
		BackgroundColor3 = C.panel,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "X",
		TextColor3 = C.text,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
	}, etop)
	corner(eclose, 4)
	econn(eclose.MouseEnter, function()
		eclose.BackgroundColor3 = C.danger
	end)
	econn(eclose.MouseLeave, function()
		eclose.BackgroundColor3 = C.panel
	end)
	econn(eclose.MouseButton1Click, function()
		closeEditor()
	end)

	local scroll = new("ScrollingFrame", {
		Name = "Scroll",
		Size = UDim2.new(1, -20, 1, -(TOP_H + 8 + 44)),
		Position = UDim2.fromOffset(10, TOP_H + 8),
		BackgroundColor3 = C.list,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = C.muted,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, frame)
	corner(scroll, 6)
	stroke(scroll)
	new("UIPadding", {
		PaddingTop = UDim.new(0, 6),
		PaddingBottom = UDim.new(0, 6),
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 10),
	}, scroll)

	local edit = new("TextBox", {
		Name = "Code",
		Size = UDim2.new(1, 0, 0, 120),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = table.concat(part, "\n"),
		TextColor3 = C.text,
		Font = Enum.Font.Code,
		TextSize = 12,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		MultiLine = true,
		ClearTextOnFocus = false,
		TextEditable = true,
	}, scroll)

	local saveBtn = new("TextButton", {
		Name = "Save",
		Size = UDim2.fromOffset(70, 28),
		Position = UDim2.new(0, 10, 1, -36),
		BackgroundColor3 = C.accent,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "Salvar",
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 13,
	}, frame)
	corner(saveBtn, 6)

	local copyBtn = new("TextButton", {
		Name = "Copy",
		Size = UDim2.fromOffset(64, 28),
		Position = UDim2.new(0, 86, 1, -36),
		BackgroundColor3 = C.panel,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "Copiar",
		TextColor3 = C.text,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
	}, frame)
	corner(copyBtn, 6)
	econn(copyBtn.MouseEnter, function()
		copyBtn.BackgroundColor3 = C.hover
	end)
	econn(copyBtn.MouseLeave, function()
		copyBtn.BackgroundColor3 = C.panel
	end)

	local msgLabel = new("TextLabel", {
		Name = "Msg",
		Size = UDim2.new(1, -166, 0, 28),
		Position = UDim2.new(0, 156, 1, -36),
		BackgroundTransparency = 1,
		Text = "Edite o trecho e clique em Salvar",
		TextColor3 = C.muted,
		Font = Enum.Font.Gotham,
		TextSize = 11,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, frame)

	econn(copyBtn.MouseButton1Click, function()
		if copyText(edit.Text) then
			msgLabel.Text = "Trecho copiado"
		else
			msgLabel.Text = "Seu executor não tem setclipboard"
		end
	end)

	econn(saveBtn.MouseButton1Click, function()
		-- junta: linhas antes + trecho editado + linhas depois
		local newLines = string.split(edit.Text, "\n")
		local merged = {}
		for i = 1, a - 1 do
			merged[#merged + 1] = allLines[i]
		end
		for _, l in ipairs(newLines) do
			merged[#merged + 1] = l
		end
		for i = b + 1, #allLines do
			merged[#merged + 1] = allLines[i]
		end
		local newSrc = table.concat(merged, "\n")

		local file = saveToFile(inst, newSrc)
		local applied = applySource(inst, newSrc)

		allLines = merged
		b = a + #newLines - 1
		if applied then
			sourceCache[inst] = newSrc
		end
		updateTitle()

		if applied and file then
			msgLabel.Text = "Salvo no script e em " .. file
		elseif applied then
			msgLabel.Text = "Salvo no script"
		elseif file then
			msgLabel.Text = "Salvo em " .. file .. " (o executor não edita scripts)"
		else
			msgLabel.Text = "Não foi possível salvar (sem writefile)"
		end
	end)

	makeDraggable(etop, frame, EW, editorConns)
end

----------------------------------------------------------------------
-- Resultados
----------------------------------------------------------------------
local resultOrder = 0

local function clearResults()
	for _, child in ipairs(results:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	resultOrder = 0
	results.CanvasPosition = Vector2.new(0, 0)
end

-- monta o texto (RichText) de uma linha encontrada, com a palavra destacada
local function buildLine(n, line, s, e)
	line = line:gsub("\r", "")
	line = line:gsub("\t", " ")
	local len = #line
	local from, to = 1, len
	if len > SNIPPET then
		from = math.max(1, s - 30)
		to = math.min(len, from + SNIPPET - 1)
	end
	local hs = math.max(s, from)
	local he = math.min(e, to)
	local before = line:sub(from, hs - 1)
	local mid = line:sub(hs, he)
	local after = line:sub(he + 1, to)
	before = before:gsub("^%s+", "")
	after = after:gsub("%s+$", "")
	local prefix = ""
	local suffix = ""
	if from > 1 then
		prefix = "..."
	end
	if to < len then
		suffix = "..."
	end
	return '<font color="#8C92A0">' .. tostring(n) .. "</font>  " .. prefix .. esc(before)
		.. '<font color="#FFD166"><b>' .. esc(mid) .. "</b></font>" .. esc(after) .. suffix
end

local function addResult(inst, lines, count, nameHit)
	resultOrder = resultOrder + 1

	local entry = new("Frame", {
		Name = "Entry",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = C.panel,
		BorderSizePixel = 0,
		LayoutOrder = resultOrder,
	}, results)
	corner(entry, 6)
	new("UIListLayout", {
		Padding = UDim.new(0, 3),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, entry)
	new("UIPadding", {
		PaddingTop = UDim.new(0, 6),
		PaddingBottom = UDim.new(0, 6),
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 8),
	}, entry)

	local nm = tostring(safeGet(inst, "Name") or "?")
	local cls = tostring(safeGet(inst, "ClassName") or "")
	local title = "<b>" .. esc(nm) .. '</b>  <font color="#8C92A0">' .. esc(cls) .. "</font>"
	if nameHit then
		title = title .. '  <font color="#4F8CFF">nome</font>'
	end

	local header = new("TextButton", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		RichText = true,
		Text = title,
		TextColor3 = C.text,
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		LayoutOrder = 1,
	}, entry)

	local path = fullName(inst)

	new("TextLabel", {
		Name = "Path",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Text = path,
		TextColor3 = C.muted,
		Font = Enum.Font.Gotham,
		TextSize = 11,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		LayoutOrder = 2,
	}, entry)

	for i, ln in ipairs(lines) do
		local lb = new("TextButton", {
			Name = "Line",
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = C.hover,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			RichText = true,
			Text = ln.rich,
			TextColor3 = C.text,
			Font = Enum.Font.Code,
			TextSize = 12,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			LayoutOrder = 2 + i,
		}, entry)
		lb.MouseEnter:Connect(function()
			lb.BackgroundTransparency = 0
		end)
		lb.MouseLeave:Connect(function()
			lb.BackgroundTransparency = 1
		end)
		lb.MouseButton1Click:Connect(function()
			openEditor(inst, ln.n)
		end)
	end

	if count > #lines then
		new("TextLabel", {
			Name = "More",
			Size = UDim2.new(1, 0, 0, 14),
			BackgroundTransparency = 1,
			Text = "+ " .. tostring(count - #lines) .. " linha(s)",
			TextColor3 = C.muted,
			Font = Enum.Font.Gotham,
			TextSize = 11,
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = 100,
		}, entry)
	end

	header.MouseEnter:Connect(function()
		entry.BackgroundColor3 = C.hover
	end)
	header.MouseLeave:Connect(function()
		entry.BackgroundColor3 = C.panel
	end)
	header.MouseButton1Click:Connect(function()
		if copyText(path) then
			setStatus("Caminho copiado: " .. nm)
		else
			setStatus("Seu executor não tem setclipboard")
		end
	end)
end

----------------------------------------------------------------------
-- Busca
----------------------------------------------------------------------
local searching = false

local function setSearching(v)
	searching = v
	if v then
		searchBtn.Text = "Parar"
		searchBtn.BackgroundColor3 = C.danger
	else
		searchBtn.Text = "Buscar"
		searchBtn.BackgroundColor3 = C.accent
	end
end

local function doSearch(my, query, caseSens, includeCore)
	local needle = query
	if not caseSens then
		needle = query:lower()
	end

	local list = collectScripts(includeCore)
	local total = #list
	local found, hits, failed = 0, 0, 0
	local limited = false
	local lastYield = os.clock()
	local lastStatus = 0

	for i = 1, total do
		if my ~= token then
			return
		end

		local inst = list[i]

		-- nome do script
		local nameHit = false
		local nm = safeGet(inst, "Name")
		if type(nm) == "string" then
			if not caseSens then
				nm = nm:lower()
			end
			nameHit = string.find(nm, needle, 1, true) ~= nil
		end

		-- conteudo do script
		local lines, count = {}, 0
		local src = getSource(inst)
		if src then
			local hay = src
			if not caseSens then
				hay = src:lower()
			end
			if string.find(hay, needle, 1, true) then
				for n, line in ipairs(string.split(src, "\n")) do
					local cmp = line
					if not caseSens then
						cmp = line:lower()
					end
					local s, e = string.find(cmp, needle, 1, true)
					if s then
						count = count + 1
						if #lines < MAX_LINES then
							lines[#lines + 1] = { n = n, rich = buildLine(n, line, s, e) }
						end
					end
				end
			end
		else
			failed = failed + 1
		end

		-- decompile pode ter demorado: confere se a busca ainda e a atual
		if my ~= token then
			return
		end

		if count > 0 or nameHit then
			found = found + 1
			hits = hits + count
			addResult(inst, lines, count, nameHit)
			if found >= MAX_RESULTS then
				limited = true
				break
			end
		end

		local now = os.clock()
		if now - lastStatus > 0.15 then
			lastStatus = now
			setStatus(string.format("Buscando %d/%d  |  %d encontrado(s)", i, total, found))
		end
		if now - lastYield > 0.015 then
			task.wait()
			lastYield = os.clock()
		end
	end

	if my ~= token then
		return
	end

	local msg
	if total == 0 then
		msg = "Nenhum script encontrado"
	elseif failed == total then
		msg = "Não foi possível ler os scripts (executor sem decompile?)"
	elseif found == 0 then
		msg = "Nada encontrado em " .. tostring(total) .. " scripts"
	else
		msg = string.format("%d script(s), %d linha(s)  |  %d analisados", found, hits, total)
		if limited then
			msg = msg .. "  |  limite atingido"
		end
		if failed > 0 then
			msg = msg .. string.format("  |  %d sem fonte", failed)
		end
	end
	setStatus(msg)
end

local function runSearch()
	-- se ja esta buscando, o botao vira "Parar"
	if searching then
		token = token + 1
		setSearching(false)
		setStatus("Busca interrompida")
		return
	end

	local query = (box.Text or ""):match("^%s*(.-)%s*$")
	if not query or query == "" then
		setStatus("Digite uma palavra ou código")
		return
	end

	token = token + 1
	local my = token
	setSearching(true)
	clearResults()
	setStatus("Coletando scripts...")

	local caseSens = caseToggle.on
	local includeCore = coreToggle.on

	task.spawn(function()
		local ok, err = pcall(doSearch, my, query, caseSens, includeCore)
		if my == token then
			setSearching(false)
			if not ok then
				setStatus("Erro: " .. tostring(err))
			end
		end
	end)
end

conn(searchBtn.MouseButton1Click, runSearch)

conn(box.FocusLost, function(enterPressed)
	if enterPressed and not searching then
		runSearch()
	end
end)
