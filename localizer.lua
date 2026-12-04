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
local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local connections, originals = {}, {}
local active = true
local translations = {}
local panel, status, output
local exportPath = "gui_strings.json"
local selectedGui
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

local function snapshot()
    local keys = {}
    for text in pairs(originals) do keys[#keys + 1] = text end
    table.sort(keys)
    local lines = {
        '{', '  "version": 1,',
        '  "script_url": ' .. HttpService:JSONEncode(SETTINGS.script_url) .. ',',
        '  "translations": {'
    }
    for index, text in ipairs(keys) do
        lines[#lines + 1] = "    " .. HttpService:JSONEncode(text) .. ': ""' .. (index < #keys and ',' or '')
    end
    lines[#lines + 1] = '  }'
    lines[#lines + 1] = '}'
    return table.concat(lines, '\n'), #keys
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
    local frame = Instance.new("Frame")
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
    output.Text = "先选择脚本界面；刷新会清空历史记录并重新扫描当前界面。"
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
    button("点选界面", 0, -82, function()
        picking = true
        report("请点击目标窗口标题栏或空白区域；按 Esc 取消")
        panel.Enabled = false
    end)
    button("刷新采集", 0.33, -82, function() refreshCollection() end)
    button("复制 JSON", 0.66, -82, function()
        if not selectedGui or not selectedGui.Parent then report("请先选择脚本界面") return end
        local json, count = snapshot()
        output.Text = json
        if type(setclipboard) == "function" then
            local copied, err = pcall(setclipboard, json)
            report(copied and ("已复制 " .. count .. " 条文字的 JSON") or ("复制失败：" .. tostring(err)))
        else
            output.TextEditable = true
            output:CaptureFocus()
            output.CursorPosition = #json + 1
            output.SelectionStart = 1
            report("执行器缺少剪贴板接口，已选中 JSON，请手动复制")
        end
    end)
    button("导出 JSON", 0, -42, function()
        if not selectedGui or not selectedGui.Parent then report("请先选择脚本界面") return end
        local json, count = snapshot()
        output.Text = json
        local saved = type(writefile) == "function" and pcall(writefile, exportPath, json)
        report(string.format("已采集 %d 条；文件：%s", count, saved and exportPath or "未保存，请使用复制按钮"))
    end)
    local restore
    button("最小化界面", 0.33, -42, function()
        frame.Visible = false
        restore.Visible = true
    end)
    restore = button("展开汉化界面", 0, -42, function()
        frame.Visible = true
        restore.Visible = false
    end)
    restore.Name = "RestoreLocalizer"
    restore.Size = UDim2.fromOffset(160, 44)
    restore.Position = frame.Position
    restore.Visible = false
    restore.Parent = panel
    button("结束采集", 0.66, -42, function()
        active = false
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
local seen = {}
for _, root in ipairs(roots) do
    if not seen[root] then
        seen[root] = true
        if SETTINGS.mode == "collect" then
            pcall(function()
                for _, obj in ipairs(root:GetDescendants()) do
                    if obj:IsA("ScreenGui") and obj ~= panel then baselineGuis[obj] = true end
                end
            end)
        end
        pcall(function()
            track(root.DescendantAdded:Connect(function(obj) task.defer(hook, obj) end))
        end)
    end
end

refreshCollection = function()
    if not selectedGui or not selectedGui.Parent then report("请先选择脚本界面") return end
    originals = {}
    local objects = selectedGui:GetDescendants()
    table.insert(objects, selectedGui)
    for _, obj in ipairs(objects) do
        -- 重扫时直接读取当前值，已有控件继续使用原连接。
        local property = (obj:IsA("TextLabel") or obj:IsA("TextButton")) and "Text"
            or (obj:IsA("TextBox") and "PlaceholderText")
        if property then
            local text = obj[property]
            if text ~= "" and text:find("%S") then originals[text] = true end
            hook(obj)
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
    local json, count = snapshot()
    output.Text = json
    report(string.format("目标：%s；已刷新 %d 条", selectedGui.Name, count))
    return count
end

-- 选择整个 ScreenGui，避免标题栏与内容区为兄弟节点时漏采内容。
local function windowFor(obj)
    if panel and (obj == panel or obj:IsDescendantOf(panel)) then return nil end
    local screenGui = obj:FindFirstAncestorWhichIsA("ScreenGui")
    if screenGui then return screenGui end
    local window = obj
    while window.Parent and window.Parent:IsA("GuiObject") do
        window = window.Parent
    end
    return window:IsA("GuiObject") and window or nil
end

local function hasCollectibleText(root)
    local found = false
    pcall(function()
        local objects = root:GetDescendants()
        table.insert(objects, root)
        for _, obj in ipairs(objects) do
            local text = (obj:IsA("TextLabel") or obj:IsA("TextButton")) and obj.Text
                or (obj:IsA("TextBox") and obj.PlaceholderText)
            if type(text) == "string" and text:find("%S") then found = true break end
        end
    end)
    return found
end

local function visibleAt(obj, point)
    if not obj:IsA("GuiObject") then return false end
    local position, size = obj.AbsolutePosition, obj.AbsoluteSize
    if point.X < position.X or point.Y < position.Y
        or point.X >= position.X + size.X or point.Y >= position.Y + size.Y then return false end
    local ancestor = obj
    while ancestor do
        if ancestor:IsA("GuiObject") and not ancestor.Visible then return false end
        if ancestor:IsA("ScreenGui") and not ancestor.Enabled then return false end
        ancestor = ancestor.Parent
    end
    return true
end

local function pickWindow(point)
    local fallback, textFallback
    local checked = {}
    for index = #roots, 1, -1 do
        local root = roots[index]
        local ok, hits = pcall(function()
            return root:GetGuiObjectsAtPosition(point.X, point.Y)
        end)
        if not ok or type(hits) ~= "table" then
            -- gethui 可能返回 Folder，使用其可见控件矩形作为回退。
            hits = {}
            pcall(function()
                for _, obj in ipairs(root:GetDescendants()) do
                    if visibleAt(obj, point) then hits[#hits + 1] = obj end
                end
            end)
            table.sort(hits, function(a, b) return a.ZIndex > b.ZIndex end)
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
    track(UserInputService.InputBegan:Connect(function(input)
        if not picking then return end
        if input.KeyCode == Enum.KeyCode.Escape then
            picking = false
            panel.Enabled = true
            report("已取消点选")
            return
        end
        if input.UserInputType ~= Enum.UserInputType.MouseButton1
            and input.UserInputType ~= Enum.UserInputType.Touch then return end
        local point = input.UserInputType == Enum.UserInputType.Touch
            and Vector2.new(input.Position.X, input.Position.Y) or UserInputService:GetMouseLocation()
        local target = pickWindow(point)
        picking = false
        -- 等本次点击结束再显示采集面板，避免挡住目标点击。
        task.defer(function()
            if not active then return end
            panel.Enabled = true
            if target then
                selectedGui = target
                local count = refreshCollection()
                if count then
                    report(count > 0 and string.format("已选；采集 %d 条", count)
                        or (drawingCapture and "0 条；未发现可见自绘文字" or "0 条；不支持 Drawing 采集"))
                end
            else
                report("此位置没有可选界面，请重新点选窗口标题栏")
            end
        end)
    end))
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
