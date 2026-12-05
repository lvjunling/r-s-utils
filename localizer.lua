-- 采集地址可通过 getgenv().GUI_LOCALIZER_URL 传入，或编辑 script_url。
-- BEGIN GENERATED CONFIG
local SETTINGS = { script_url = "", mode = "collect" }
local EMBEDDED_JSON = nil
-- END GENERATED CONFIG

if SETTINGS.mode == "collect" then
    local environment = (getgenv and getgenv()) or _G
    local configured = environment.GUI_LOCALIZER_URL or SETTINGS.script_url
    SETTINGS.script_url = type(configured) == "string" and configured:match("^%s*(.-)%s*$") or configured
end

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local okGuiService, GuiService = pcall(function() return game:GetService("GuiService") end)
if not okGuiService then GuiService = nil end
local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local connections, originals = {}, {}
local active = true
local translations = {}
local panel, frame, restore, pickerOverlay, cancelPick, status, output
local cancelPicking
local exportPath = "gui_strings.json"
local selectedGui
local selectedConn
local lastShownCount = 0
local collectCurrentTarget
local refreshCollection
local picking = false
local roots = {}
local baselineGuis = {}
local drawingTexts = setmetatable({}, { __mode = "k" })
local drawingCapture = false
local restoreDrawingNew = function() end
local function belongsToTarget(obj)
    return selectedGui ~= nil and selectedGui.Parent ~= nil and (obj == selectedGui or obj:IsDescendantOf(selectedGui))
end

if SETTINGS.mode == "translate" then
    local decoded = HttpService:JSONDecode(EMBEDDED_JSON)
    translations = decoded.translations
end

local function track(connection)
    connections[#connections + 1] = connection
    return connection
end

local function report(message)
    if status and status.Parent then status.Text = message end
    warn("[界面汉化工具] " .. message)
end

local JSON_ESCAPES = {
    ['"'] = '\\"',
    ['\\'] = '\\\\',
    ['\b'] = '\\b',
    ['\f'] = '\\f',
    ['\n'] = '\\n',
    ['\r'] = '\\r',
    ['\t'] = '\\t',
}

local function isValidUtf8(text)
    if type(utf8) == "table" and type(utf8.len) == "function" then
        local ok, len = pcall(utf8.len, text)
        if ok then return len ~= nil end
    end
    local i, len = 1, #text
    while i <= len do
        local b1 = text:byte(i)
        if b1 <= 0x7F then
            i = i + 1
        elseif b1 >= 0xC2 and b1 <= 0xDF then
            local b2 = text:byte(i + 1)
            if not b2 or b2 < 0x80 or b2 > 0xBF then return false end
            i = i + 2
        elseif b1 >= 0xE0 and b1 <= 0xEF then
            local b2, b3 = text:byte(i + 1, i + 2)
            if not b2 or not b3 or b2 < 0x80 or b2 > 0xBF or b3 < 0x80 or b3 > 0xBF then return false end
            if b1 == 0xE0 and b2 < 0xA0 then return false end
            if b1 == 0xED and b2 >= 0xA0 then return false end
            i = i + 3
        elseif b1 >= 0xF0 and b1 <= 0xF4 then
            local b2, b3, b4 = text:byte(i + 1, i + 3)
            if not b2 or not b3 or not b4
                or b2 < 0x80 or b2 > 0xBF
                or b3 < 0x80 or b3 > 0xBF
                or b4 < 0x80 or b4 > 0xBF then return false end
            if b1 == 0xF0 and b2 < 0x90 then return false end
            if b1 == 0xF4 and b2 > 0x8F then return false end
            i = i + 4
        else
            return false
        end
    end
    return true
end

local function escapeJsonString(text)
    local escaped = text:gsub('[%z\1-\31\\"]', function(ch)
        return JSON_ESCAPES[ch] or string.format("\\u%04x", ch:byte())
    end)
    return '"' .. escaped .. '"'
end

local function encodeJsonString(text)
    if type(text) ~= "string" then return nil end
    local ok, encoded = pcall(function() return HttpService:JSONEncode(text) end)
    if ok and type(encoded) == "string" then
        return encoded
    end
    -- HttpService:JSONEncode 遇到非 UTF-8 字节、孤立代理项或特殊字符会抛 "Can't convert to JSON"。
    if not isValidUtf8(text) then
        return nil
    end
    local manual = escapeJsonString(text)
    local okHasDecode, decodeFn = pcall(function() return HttpService.JSONDecode end)
    if okHasDecode and type(decodeFn) == "function" then
        local okDec, decoded = pcall(function() return HttpService:JSONDecode("[" .. manual .. "]") end)
        if not okDec or type(decoded) ~= "table" or decoded[1] ~= text then
            return nil
        end
    end
    return manual
end

local function snapshot()
    local keys = {}
    for text in pairs(originals) do keys[#keys + 1] = text end
    table.sort(keys)
    local encodedKeys, skipped = {}, 0
    for _, text in ipairs(keys) do
        local encoded = encodeJsonString(text)
        if encoded then
            encodedKeys[#encodedKeys + 1] = encoded
        else
            skipped = skipped + 1
        end
    end
    local urlText = tostring(SETTINGS.script_url or "")
    local encodedUrl = encodeJsonString(urlText) or escapeJsonString(urlText)
    local lines = {
        '{', '  "version": 1,',
        '  "script_url": ' .. encodedUrl .. ',',
        '  "translations": {'
    }
    for index, encoded in ipairs(encodedKeys) do
        lines[#lines + 1] = "    " .. encoded .. ': ""' .. (index < #encodedKeys and ',' or '')
    end
    lines[#lines + 1] = '  }'
    lines[#lines + 1] = '}'
    return table.concat(lines, '\n'), #encodedKeys, skipped
end

if SETTINGS.mode == "collect" then
    panel = Instance.new("ScreenGui")
    panel.Name = "GuiLocalizerCollector"
    panel.ResetOnSpawn = false
    panel.DisplayOrder = 2147483647
    panel.Parent = playerGui
    if type(gethui) == "function" then
        local success, hidden = pcall(gethui)
        if success and hidden then pcall(function() panel.Parent = hidden end) end
    end
    frame = Instance.new("Frame")
    frame.Size = UDim2.new(0.9, 0, 0.65, 0)
    frame.Position = UDim2.fromScale(0.05, 0.05)
    frame.BackgroundColor3 = Color3.fromRGB(28, 30, 38)
    frame.Parent = panel
    local limit = Instance.new("UISizeConstraint")
    limit.MaxSize = Vector2.new(620, 380)
    limit.Parent = frame
    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -16, 0, 30)
    title.Position = UDim2.fromOffset(8, 0)
    title.BackgroundTransparency = 1
    title.Text = "先点“点选界面”，再点击目标窗口的标题栏"
    title.TextColor3 = Color3.new(1, 1, 1)
    title.TextSize = 14
    title.TextWrapped = true
    title.Parent = frame
    status = title
    output = Instance.new("TextBox")
    output.Size = UDim2.new(1, -16, 1, -126)
    output.Position = UDim2.fromOffset(8, 34)
    output.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
    output.TextColor3 = Color3.new(1, 1, 1)
    output.TextSize = 13
    output.TextXAlignment = Enum.TextXAlignment.Left
    output.TextYAlignment = Enum.TextYAlignment.Top
    output.MultiLine = true
    output.ClearTextOnFocus = false
    output.TextEditable = false
    output.Text = "先点选脚本界面；切换功能页后点“刷新采集”或重新展开会自动累计合并，换选其他窗口时重置。"
    output.Parent = frame
    local function button(text, x, y, callback)
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0.32, -4, 0, 36)
        btn.Position = UDim2.new(x, 8, 1, y)
        btn.TextTruncate = Enum.TextTruncate.AtEnd
        btn.Text = text
        btn.TextSize = 14
        btn.BackgroundColor3 = Color3.fromRGB(55, 85, 140)
        btn.TextColor3 = Color3.new(1, 1, 1)
        btn.Parent = frame
        track(btn.Activated:Connect(callback))
        return btn
    end
    cancelPicking = function()
        if not picking then return end
        picking = false
        if pickerOverlay then pickerOverlay.Visible = false end
        panel.Enabled = true
        frame.Visible = true
        if restore then restore.Visible = false end
        report("已取消点选")
    end
    button("点选界面", 0, -82, function()
        picking = true
        report("请点击目标窗口标题栏或空白区域；点击底部按钮或按 Esc 取消")
        -- gethui() 下嵌套 ScreenGui 的 Enabled=false 可能不生效，直接隐藏主面板并启用点选遮罩。
        frame.Visible = false
        if restore then restore.Visible = false end
        if pickerOverlay then pickerOverlay.Visible = true end
    end)
    button("刷新采集", 0.33, -82, function() refreshCollection(false) end)
    local function selectOutputForManualCopy(json, message)
        output.TextEditable = true
        pcall(function()
            output:CaptureFocus()
            output.CursorPosition = #json + 1
            output.SelectionStart = 1
        end)
        report(message)
    end
    button("复制 JSON", 0.66, -82, function()
        if not selectedGui or not selectedGui.Parent then report("请先选择脚本界面") return end
        if collectCurrentTarget then pcall(collectCurrentTarget) end
        local json, count, skipped = snapshot()
        lastShownCount = count
        pcall(function() output.Text = json end)
        local suffix = skipped > 0 and ("（已跳过 " .. skipped .. " 条异常字符）") or ""
        local copyFn = setclipboard or toclipboard or (type(Clipboard) == "table" and Clipboard.set)
        if type(copyFn) == "function" then
            local copied, err = pcall(copyFn, json)
            if copied then
                report("已复制 " .. count .. " 条文字的 JSON" .. suffix)
            else
                selectOutputForManualCopy(json, "剪贴板复制失败（" .. tostring(err) .. "），已选中 JSON，请手动复制")
            end
        else
            selectOutputForManualCopy(json, "执行器缺少剪贴板接口，已选中 JSON，请手动复制")
        end
    end)
    button("导出 JSON", 0, -42, function()
        if not selectedGui or not selectedGui.Parent then report("请先选择脚本界面") return end
        if collectCurrentTarget then pcall(collectCurrentTarget) end
        local json, count, skipped = snapshot()
        lastShownCount = count
        pcall(function() output.Text = json end)
        local saved = type(writefile) == "function" and pcall(writefile, exportPath, json)
        local suffix = skipped > 0 and ("（跳过 " .. skipped .. " 条异常字符）") or ""
        report(string.format("已采集 %d 条%s；文件：%s", count, suffix, saved and exportPath or "未保存，请使用复制按钮"))
    end)
    button("最小化界面", 0.33, -42, function()
        frame.Visible = false
        restore.Visible = true
    end)
    restore = button("展开汉化界面", 0, -42, function()
        frame.Visible = true
        restore.Visible = false
        if selectedGui and selectedGui.Parent and refreshCollection then
            pcall(refreshCollection, false)
        end
    end)
    restore.Name = "RestoreLocalizer"
    restore.Size = UDim2.fromOffset(160, 44)
    restore.Position = frame.Position
    restore.Visible = false
    restore.Parent = panel
    pickerOverlay = Instance.new("TextButton")
    pickerOverlay.Name = "GuiLocalizerPicker"
    pickerOverlay.Size = UDim2.new(1, 0, 1, 100)
    pickerOverlay.Position = UDim2.fromOffset(0, -100)
    pickerOverlay.BackgroundColor3 = Color3.new(0, 0, 0)
    pickerOverlay.BackgroundTransparency = 0.88
    pickerOverlay.AutoButtonColor = false
    pickerOverlay.Text = ""
    pickerOverlay.Visible = false
    pickerOverlay.ZIndex = 100
    pickerOverlay.Parent = panel
    cancelPick = Instance.new("TextButton")
    cancelPick.Name = "CancelLocalizerPick"
    cancelPick.Size = UDim2.fromOffset(260, 40)
    cancelPick.Position = UDim2.new(0.5, -130, 1, -56)
    cancelPick.BackgroundColor3 = Color3.fromRGB(165, 55, 55)
    cancelPick.TextColor3 = Color3.new(1, 1, 1)
    cancelPick.TextSize = 14
    cancelPick.Text = "点选模式：点目标窗口（点此取消）"
    cancelPick.ZIndex = 101
    cancelPick.Parent = pickerOverlay
    track(cancelPick.Activated:Connect(cancelPicking))
    button("结束采集", 0.66, -42, function()
        active = false
        picking = false
        restoreDrawingNew()
        for _, connection in ipairs(connections) do connection:Disconnect() end
        panel:Destroy()
    end)
end

local hooked = setmetatable({}, { __mode = "k" })
local function hook(obj)
    if not active or hooked[obj] or (panel and obj:IsDescendantOf(panel)) then return end
    if SETTINGS.mode == "collect" and not belongsToTarget(obj) then return end
    local property
    if obj:IsA("TextLabel") or obj:IsA("TextButton") then
        property = "Text"
    elseif obj:IsA("TextBox") then
        -- 用户输入内容可能是密钥、用户名或搜索条件，仅处理占位提示。
        property = "PlaceholderText"
    else
        return
    end
    hooked[obj] = true
    local applying = false
    local function apply()
        if not active or applying then return end
        if SETTINGS.mode == "collect" and not belongsToTarget(obj) then return end
        local text = obj[property]
        if text == "" or not text:find("%S") then return end
        if SETTINGS.mode == "collect" then
            originals[text] = true
        else
            local translated = translations[text]
            if type(translated) == "string" and translated ~= "" and translated ~= text then
                applying = true
                obj[property] = translated
                applying = false
            end
        end
    end
    apply()
    track(obj:GetPropertyChangedSignal(property):Connect(apply))
end

roots = { playerGui }
local ok, coreGui = pcall(function() return game:GetService("CoreGui") end)
if ok then roots[#roots + 1] = coreGui end
if type(gethui) == "function" then
    local success, hidden = pcall(gethui)
    if success and hidden then roots[#roots + 1] = hidden end
end
local function isContainerRoot(obj)
    if obj == panel then return true end
    if panel then
        local okDesc, isDesc = pcall(function() return panel:IsDescendantOf(obj) end)
        if okDesc and isDesc then return true end
    end
    for _, root in ipairs(roots) do
        if obj == root then return true end
    end
    return false
end

local seen = {}
for _, root in ipairs(roots) do
    if not seen[root] then
        seen[root] = true
        if SETTINGS.mode == "collect" then
            pcall(function()
                for _, obj in ipairs(root:GetDescendants()) do
                    if obj:IsA("ScreenGui") and not isContainerRoot(obj) then baselineGuis[obj] = true end
                end
            end)
            pcall(function()
                for _, child in ipairs(root:GetChildren()) do
                    if child:IsA("GuiObject") and not isContainerRoot(child) then baselineGuis[child] = true end
                end
            end)
        end
        pcall(function()
            track(root.DescendantAdded:Connect(function(obj) task.defer(hook, obj) end))
        end)
    end
end

collectCurrentTarget = function()
    if not selectedGui or not selectedGui.Parent then return end
    local objects = {}
    pcall(function() objects = selectedGui:GetDescendants() end)
    table.insert(objects, selectedGui)
    for _, obj in ipairs(objects) do
        if not (panel and (obj == panel or pcall(function() return obj:IsDescendantOf(panel) end) and obj:IsDescendantOf(panel))) then
            -- 增量合并当前界面的全部文字，已有控件继续使用原连接。
            local okProp, property = pcall(function()
                return (obj:IsA("TextLabel") or obj:IsA("TextButton")) and "Text"
                    or (obj:IsA("TextBox") and "PlaceholderText")
            end)
            if okProp and property then
                local okText, text = pcall(function() return obj[property] end)
                if okText and type(text) == "string" and text ~= "" and text:find("%S") then
                    originals[text] = true
                end
                pcall(hook, obj)
            end
        end
    end
    for obj in pairs(drawingTexts) do
        local success, text = pcall(function() return obj.Visible ~= false and obj.Text end)
        if not success and type(getrenderproperty) == "function" then
            success, text = pcall(function()
                return getrenderproperty(obj, "Visible") ~= false and getrenderproperty(obj, "Text")
            end)
        end
        if success and type(text) == "string" and text:find("%S") then originals[text] = true end
    end
end

refreshCollection = function(reset)
    if not selectedGui or not selectedGui.Parent then report("请先选择脚本界面") return end
    if reset then
        originals = {}
        lastShownCount = 0
    end
    collectCurrentTarget()
    local json, count, skipped = snapshot()
    local added = count - lastShownCount
    if added < 0 then added = 0 end
    lastShownCount = count
    output.TextEditable = false
    pcall(function() output.Text = json end)
    local suffix = skipped > 0 and string.format("（跳过 %d 条异常字符）", skipped) or ""
    if reset then
        report(string.format("目标：%s；已采集 %d 条%s", selectedGui.Name, count, suffix))
    else
        report(string.format("目标：%s；累计 %d 条（新增 %d 条）%s", selectedGui.Name, count, added, suffix))
    end
    return count, skipped, added
end

-- 选择整个 ScreenGui，避免标题栏与内容区为兄弟节点时漏采内容；跳过承载工具面板的容器根。
local function windowFor(obj)
    if not obj then return nil end
    if panel then
        if obj == panel then return nil end
        local okDesc, inPanel = pcall(function() return obj:IsDescendantOf(panel) end)
        if okDesc and inPanel then return nil end
    end
    local ancestor = obj
    while ancestor do
        local okGui, isScreenGui = pcall(function() return ancestor:IsA("ScreenGui") end)
        if okGui and isScreenGui and not isContainerRoot(ancestor) then
            return ancestor
        end
        local okParent, parent = pcall(function() return ancestor.Parent end)
        ancestor = okParent and parent or nil
    end
    local window = obj
    while true do
        local okParent, parent = pcall(function() return window.Parent end)
        if not okParent or not parent then break end
        local okGui, isGui = pcall(function() return parent:IsA("GuiObject") end)
        if not okGui or not isGui or isContainerRoot(parent) then break end
        window = parent
    end
    local okWindow, isGui = pcall(function() return window:IsA("GuiObject") end)
    return okWindow and isGui and not isContainerRoot(window) and window or nil
end

local function hasCollectibleText(root)
    local found = false
    local objects = {}
    pcall(function() objects = root:GetDescendants() end)
    table.insert(objects, root)
    for _, obj in ipairs(objects) do
        local okText, text = pcall(function()
            if obj:IsA("TextLabel") or obj:IsA("TextButton") then return obj.Text end
            if obj:IsA("TextBox") then return obj.PlaceholderText end
            return nil
        end)
        if okText and type(text) == "string" and text:find("%S") then
            found = true
            break
        end
    end
    return found
end

local function visibleAt(obj, point)
    local okHit, hit = pcall(function()
        if not obj:IsA("GuiObject") then return false end
        local position, size = obj.AbsolutePosition, obj.AbsoluteSize
        if size.X <= 0 or size.Y <= 0 then return false end
        if point.X < position.X or point.Y < position.Y
            or point.X >= position.X + size.X or point.Y >= position.Y + size.Y then return false end
        local ancestor = obj
        while ancestor do
            if ancestor:IsA("GuiObject") and not ancestor.Visible then return false end
            if ancestor:IsA("ScreenGui") and not ancestor.Enabled then return false end
            ancestor = ancestor.Parent
        end
        return true
    end)
    return okHit and hit
end

local function isPainted(obj)
    local okPainted, painted = pcall(function()
        if (obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox"))
            and (obj.TextTransparency or 0) < 1 then
            return true
        end
        if (obj:IsA("ImageLabel") or obj:IsA("ImageButton"))
            and (obj.ImageTransparency or 0) < 1 and obj.Image ~= "" then
            return true
        end
        return (obj.BackgroundTransparency or 1) < 1
    end)
    return okPainted and painted
end

local function displayOrderFor(obj)
    local okOrder, order = pcall(function()
        local screenGui = obj:IsA("ScreenGui") and obj or obj:FindFirstAncestorWhichIsA("ScreenGui")
        return screenGui and screenGui.DisplayOrder or 0
    end)
    return okOrder and order or 0
end

local function pickWindow(insetPoint, screenPoint)
    local points = { insetPoint }
    if screenPoint and (screenPoint.X ~= insetPoint.X or screenPoint.Y ~= insetPoint.Y) then
        points[2] = screenPoint
    end
    local fallback, textFallback
    local checked = {}
    for index = #roots, 1, -1 do
        local root = roots[index]
        local hits
        local okPos, directHits = pcall(function()
            return root:GetGuiObjectsAtPosition(insetPoint.X, insetPoint.Y)
        end)
        if okPos and type(directHits) == "table" then
            hits = {}
            for _, item in ipairs(directHits) do hits[#hits + 1] = item end
            if points[2] then
                local okAlt, altHits = pcall(function()
                    return root:GetGuiObjectsAtPosition(points[2].X, points[2].Y)
                end)
                if okAlt and type(altHits) == "table" then
                    for _, item in ipairs(altHits) do hits[#hits + 1] = item end
                end
            end
        else
            -- CoreGui / gethui 不支持 GetGuiObjectsAtPosition，使用可见控件矩形作为回退。
            local entries = {}
            local descendants = {}
            pcall(function() descendants = root:GetDescendants() end)
            for _, obj in ipairs(descendants) do
                if not (panel and (obj == panel or pcall(function() return obj:IsDescendantOf(panel) end) and obj:IsDescendantOf(panel))) then
                    local matched = false
                    for _, pt in ipairs(points) do
                        if visibleAt(obj, pt) then
                            matched = true
                            break
                        end
                    end
                    if matched then
                        local okZ, z = pcall(function() return obj.ZIndex end)
                        entries[#entries + 1] = {
                            obj = obj,
                            painted = isPainted(obj) and 1 or 0,
                            order = displayOrderFor(obj),
                            z = okZ and type(z) == "number" and z or 0,
                        }
                    end
                end
            end
            table.sort(entries, function(a, b)
                if a.painted ~= b.painted then return a.painted > b.painted end
                if a.order ~= b.order then return a.order > b.order end
                return a.z > b.z
            end)
            hits = {}
            for _, entry in ipairs(entries) do hits[#hits + 1] = entry.obj end
        end
        for _, obj in ipairs(hits) do
            local window = windowFor(obj)
            if window and not checked[window] then
                checked[window] = true
                fallback = fallback or window
                if hasCollectibleText(window) then
                    if not baselineGuis[window] then return window end
                    textFallback = textFallback or window
                end
            end
        end
    end
    return textFallback or fallback
end

if SETTINGS.mode == "collect" then
    local function finishPicking(target)
        -- 等本次点击结束再显示采集面板，避免挡住目标点击。
        task.defer(function()
            if not active then return end
            if pickerOverlay then pickerOverlay.Visible = false end
            panel.Enabled = true
            frame.Visible = true
            if restore then restore.Visible = false end
            if target then
                local isNewTarget = (target ~= selectedGui)
                if isNewTarget then
                    if selectedConn then
                        pcall(function() selectedConn:Disconnect() end)
                        selectedConn = nil
                    end
                    selectedGui = target
                    pcall(function()
                        selectedConn = track(target.DescendantAdded:Connect(function(obj) task.defer(hook, obj) end))
                    end)
                end
                local okRefresh, countOrErr, skipped, added = pcall(refreshCollection, isNewTarget)
                if okRefresh and countOrErr then
                    local suffix = (skipped and skipped > 0)
                        and string.format("（跳过 %d 条异常字符）", skipped) or ""
                    if countOrErr <= 0 then
                        report(drawingCapture and "0 条；未发现可见自绘文字" or "0 条；不支持 Drawing 采集")
                    elseif isNewTarget then
                        report(string.format("已选；采集 %d 条%s", countOrErr, suffix))
                    else
                        report(string.format("已累计 %d 条（新增 %d 条）%s", countOrErr, added or 0, suffix))
                    end
                elseif not okRefresh then
                    report("采集所选界面出错：" .. tostring(countOrErr))
                end
            else
                report("此位置没有可选界面，请重新点选窗口标题栏")
            end
        end)
    end
    local function handlePickInput(input)
        if not picking then return end
        if input.KeyCode == Enum.KeyCode.Escape then
            cancelPicking()
            return
        end
        if input.UserInputType ~= Enum.UserInputType.MouseButton1
            and input.UserInputType ~= Enum.UserInputType.Touch then return end
        local insetPoint = Vector2.new(input.Position.X, input.Position.Y)
        local screenPoint = insetPoint
        if GuiService then
            local okInset, topLeft = pcall(function() return GuiService:GetGuiInset() end)
            if okInset and topLeft ~= nil then
                local okSum, shifted = pcall(function() return insetPoint + topLeft end)
                if okSum and shifted then screenPoint = shifted end
            end
        end
        if cancelPick and cancelPick.Visible and (visibleAt(cancelPick, insetPoint) or visibleAt(cancelPick, screenPoint)) then
            cancelPicking()
            return
        end
        picking = false
        if pickerOverlay then pickerOverlay.Visible = false end
        local target = pickWindow(insetPoint, screenPoint)
        finishPicking(target)
    end
    track(UserInputService.InputBegan:Connect(handlePickInput))
    if pickerOverlay and pickerOverlay.InputBegan then
        track(pickerOverlay.InputBegan:Connect(handlePickInput))
    end
    if cancelPick and cancelPick.InputBegan then
        track(cancelPick.InputBegan:Connect(function(input)
            if not picking then return end
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                cancelPicking()
            end
        end))
    end
end

if SETTINGS.mode == "collect" and type(Drawing) == "table" and type(Drawing.new) == "function" then
    local library = Drawing
    local original = library.new
    local function wrapped(kind, ...)
        local obj = original(kind, ...)
        if kind == "Text" then drawingTexts[obj] = true end
        return obj
    end
    local installed = pcall(function() library.new = wrapped end) and library.new == wrapped
    local proxy
    if not installed then
        proxy = setmetatable({ new = wrapped }, { __index = library })
        installed = pcall(function() Drawing = proxy end) and Drawing == proxy
    end
    if installed then
        drawingCapture = true
        restoreDrawingNew = function()
            if proxy and Drawing == proxy then
                pcall(function() Drawing = library end)
            elseif library.new == wrapped then
                pcall(function() library.new = original end)
            end
        end
    end
end

local function previewSource(source)
    local snippet = source:gsub("^%s+", ""):gsub("[\r\n]+", " ")
    local count, cutoff = 0, nil
    for pos in snippet:gmatch("()[%z\1-\127\194-\244][\128-\191]*") do
        count = count + 1
        if count > 80 then
            cutoff = pos - 1
            break
        end
    end
    if cutoff then return snippet:sub(1, cutoff) .. "..." end
    if #snippet > 240 then return snippet:sub(1, 240) .. "..." end
    return snippet
end

local function fetch(url)
    if type(url) ~= "string" then
        return nil, "请配置 HTTPS 脚本地址"
    end
    url = url:match("^%s*(.-)%s*$")
    if not url:match("^https://") then
        return nil, "请配置 HTTPS 脚本地址"
    end
    local reasons = {}
    local success, source = pcall(function() return game:HttpGet(url) end)
    if success and type(source) == "string" and #source > 0 then
        return source
    end
    if not success then
        reasons[#reasons + 1] = "HttpGet: " .. tostring(source)
    else
        reasons[#reasons + 1] = "HttpGet 返回空内容"
    end
    local requestFn = request or http_request
        or (type(http) == "table" and http.request)
        or (type(syn) == "table" and syn.request)
    if type(requestFn) == "function" then
        local fetched, response = pcall(requestFn, { Url = url, Method = "GET" })
        if fetched and type(response) == "table" then
            local code = tonumber(response.StatusCode or response.Status)
            if code and code >= 200 and code < 300 and type(response.Body) == "string" and #response.Body > 0 then
                return response.Body
            end
            if code then
                local statusText = "request HTTP " .. tostring(code)
                if type(response.StatusMessage) == "string" and response.StatusMessage ~= "" then
                    statusText = statusText .. " " .. response.StatusMessage
                end
                if code >= 200 and code < 300 then
                    statusText = statusText .. " 返回空内容"
                end
                reasons[#reasons + 1] = statusText
            else
                reasons[#reasons + 1] = "request 返回无效响应"
            end
        elseif not fetched then
            reasons[#reasons + 1] = "request: " .. tostring(response)
        else
            reasons[#reasons + 1] = "request 返回非表响应"
        end
    end
    return nil, table.concat(reasons, "；")
end

local function reportStageError(stage, detail, hint)
    report(stage .. "：" .. tostring(detail))
    if hint then
        warn("[界面汉化工具] " .. hint)
    end
    if SETTINGS.mode == "collect" and output and output.Parent and not selectedGui then
        local lines = {
            "[" .. stage .. "]",
            "入口 URL: " .. tostring(SETTINGS.script_url),
            "错误信息: " .. tostring(detail),
        }
        if hint then lines[#lines + 1] = "排查提示: " .. hint end
        output.Text = table.concat(lines, "\n")
    end
end

task.spawn(function()
    local source, fetchErr = fetch(SETTINGS.script_url)
    if not source then
        reportStageError(
            "下载入口脚本失败",
            fetchErr,
            "请检查入口 URL 是否可访问、网络是否正常，或执行器是否支持 HttpGet/request。"
        )
        return
    end
    if type(loadstring) ~= "function" then
        reportStageError("加载环境异常", "执行器缺少 loadstring")
        return
    end
    local fn, compileErr = loadstring(source)
    if not fn then
        reportStageError(
            "编译入口脚本失败",
            compileErr,
            "入口 URL 返回内容不是有效 Lua（开头：" .. previewSource(source) .. "），可能返回了错误页或被拦截。"
        )
        return
    end
    local okRun, runErr = pcall(fn)
    if not okRun then
        reportStageError(
            "目标脚本内部运行出错",
            runErr,
            "入口脚本已成功下载（" .. tostring(#source) .. " 字节）并开始执行，该错误由目标脚本自身抛出（若是 404/HTTP 错误，通常是目标脚本内部二次请求的远程地址已失效）。"
        )
        return
    end
    if SETTINGS.mode == "collect" then
        report("脚本已执行；请点击“点选界面”，然后点击目标窗口标题栏")
    end
end)
