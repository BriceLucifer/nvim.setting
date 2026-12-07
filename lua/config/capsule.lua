-- 浮动状态胶囊（incline）：每个窗口右上角一个，替代状态栏和标签栏。
--   所有窗口：图标、文件名（重名时带上级目录）、修改圆点。
--   当前窗口：左端模式色块；右边依次是 正在发生的事（宏、选区、搜索）、诊断、Git 改动、分支、语言服务、
--             工作区（不止一个标签页时：第几个 / 共几个、项目名）。
-- 只显示有内容的段，没有就不占位置。胶囊的颜色（Bar*）在 ui.lua 的配色里。
local api = vim.api
local group = api.nvim_create_augroup("ConfigCapsule", { clear = true })

local devicons = require("nvim-web-devicons")
devicons.setup({})

-- 图标一律写成码位（Nerd Font），避免编辑器或终端把私有区字符弄丢。
local CAP_LEFT, CAP_RIGHT = "\u{e0b6}", "\u{e0b4}"
local SEPARATOR = "   " -- 段间分隔符（空格 + 细竖线 + 空格）占的宽度。

local mode_names = {
    n = { "NOR", "Normal" },
    i = { "INS", "Insert" },
    v = { "VIS", "Visual" },
    V = { "V-L", "Visual" },
    ["\22"] = { "V-B", "Visual" },
    s = { "SEL", "Visual" },
    S = { "SEL", "Visual" },
    R = { "REP", "Replace" },
    c = { "CMD", "Command" },
    t = { "TER", "Terminal" },
}

-- 图标的颜色各不相同：按颜色现建高亮组（底色用胶囊色），换配色时清空重建。
local icon_groups = {}
api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = function()
        icon_groups = {}
    end,
})
local function icon_group(color)
    local name = "BarIcon" .. color:sub(2)
    if not icon_groups[name] then
        local fill = api.nvim_get_hl(0, { name = "BarText", link = false }).bg
        api.nvim_set_hl(0, name, { fg = color, bg = fill })
        icon_groups[name] = true
    end
    return name
end

-- 文件名；有别的已打开文件同名时，前面带上级目录以示区分。
local function file_label(buf)
    local path = api.nvim_buf_get_name(buf)
    if path == "" then
        return nil, "[No Name]"
    end
    local tail = vim.fs.basename(path)
    for _, other in ipairs(api.nvim_list_bufs()) do
        if other ~= buf and vim.bo[other].buflisted and vim.fs.basename(api.nvim_buf_get_name(other)) == tail then
            return vim.fs.basename(vim.fs.dirname(path)) .. "/", tail
        end
    end
    return nil, tail
end

-- 只在正在发生时出现：录制中的宏、可视选区大小、搜索位置。
local function activity(mode)
    local recording = vim.fn.reg_recording()
    if recording ~= "" then
        return "\u{f111} @" .. recording
    end
    if mode == "v" or mode == "V" or mode == "\22" then
        local lines = math.abs(vim.fn.line("v") - vim.fn.line(".")) + 1
        if mode == "\22" then
            return lines .. "×" .. (math.abs(vim.fn.virtcol("v") - vim.fn.virtcol(".")) + 1)
        elseif mode == "v" and lines == 1 then
            return (math.abs(vim.fn.col("v") - vim.fn.col(".")) + 1) .. " chars"
        end
        return lines .. " lines"
    end
    if vim.v.hlsearch == 1 then
        local ok, count = pcall(vim.fn.searchcount, { maxcount = 999, timeout = 50 })
        if ok and count.total and count.total > 0 then
            return "\u{f002} " .. count.current .. "/" .. count.total
        end
    end
end

-- 胶囊可以占用的宽度：窗口宽度减去窗口第一行文字的宽度，这样不会盖住代码。
-- 只量窗口宽度那么长的一段：压缩过的 JSON 之类一行几 MB，每次光标移动都整行量一遍会卡。
local function free_width(win, buf)
    local top = vim.fn.line("w0", win)
    local info = vim.fn.getwininfo(win)[1]
    local text = (api.nvim_buf_get_lines(buf, top - 1, top, false)[1] or ""):sub(1, info.width * 4)
    return info.width - info.textoff - vim.fn.strdisplaywidth(text) - 2
end

-- 胶囊由若干小段 { 文字, group = 高亮组 } 组成；add 往一组里追加一段。
local function add(list, text, hl)
    list[#list + 1] = { text, group = hl }
end

-- 一组小段加起来的显示宽度。
local function measure(list)
    local total = 0
    for _, piece in ipairs(list) do
        total = total + vim.fn.strdisplaywidth(piece[1])
    end
    return total
end

-- 把 { 数量, 图标, 高亮 } 中数量大于 0 的拼成一段（如「 3  1」）放进 extras；全是 0 就不放。
local function add_counts(extras, entries)
    local seg = {}
    for _, entry in ipairs(entries) do
        local n, icon, hl = entry[1], entry[2], entry[3]
        if n and n > 0 then
            add(seg, (#seg > 0 and " " or "") .. icon .. " " .. n, hl)
        end
    end
    if #seg > 0 then
        extras[#extras + 1] = seg
    end
end

local function render(props)
    local buf, win, focused = props.buf, props.win, props.focused
    local dir, name, icon, color
    if vim.bo[buf].filetype == "oil" then
        -- 文件管理窗口：显示所在目录。
        name = vim.fn.fnamemodify(require("oil").get_current_dir(buf) or "", ":~")
        local dir_fg = api.nvim_get_hl(0, { name = "Directory", link = false }).fg or 0x7e9cd8
        icon, color = "\u{f07b}", ("#%06x"):format(dir_fg)
    elseif vim.bo[buf].buftype ~= "" then
        return nil
    else
        dir, name = file_label(buf)
        icon, color = devicons.get_icon_color(name, nil, { default = true })
    end
    local modified = vim.bo[buf].modified

    -- 最右边永远是图标和文件名：胶囊靠右对齐，所以文件名的位置不会随其他内容变化而跳动。
    local file = {}
    add(file, icon .. " ", focused and icon_group(color) or "BarDim")
    if dir then
        add(file, dir, "BarDim")
    end
    add(file, name, not focused and "BarTextNC" or modified and "BarTextModified" or "BarText")
    if modified then
        add(file, " ●", "BarModified")
    end
    if vim.bo[buf].readonly or not vim.bo[buf].modifiable then
        add(file, " \u{f023}", "BarDim")
    end

    -- 最左边：当前窗口是模式色块，其他窗口只有一个圆角。
    local head = {}
    local mode = api.nvim_get_mode().mode
    if focused then
        -- 焦点在搜索之类的浮窗里时，这个窗口本身并不在终端模式。
        if mode:sub(1, 1) == "t" and vim.bo[buf].buftype ~= "terminal" then
            mode = "n"
        end
        local m = mode_names[mode] or mode_names[mode:sub(1, 1)] or mode_names.n
        add(head, CAP_LEFT, "BarMode" .. m[2] .. "Cap")
        add(head, " " .. m[1] .. " ", "BarMode" .. m[2])
        add(head, " ", "BarText")
    else
        add(head, CAP_LEFT, "BarCap")
    end

    -- 中间的各段，按重要程度排列；窗口第一行放不下时从后往前省略。段与段之间用细竖线隔开。
    local extras = {}
    if focused then
        local act = activity(mode)
        if act then
            extras[#extras + 1] = { { act, group = "BarActivity" } }
        end

        local count, severity = vim.diagnostic.count(buf), vim.diagnostic.severity
        add_counts(extras, {
            { count[severity.ERROR], "\u{f057}", "BarError" },
            { count[severity.WARN], "\u{f071}", "BarWarn" },
            { (count[severity.HINT] or 0) + (count[severity.INFO] or 0), "\u{f0eb}", "BarHint" },
        })

        local git = vim.b[buf].gitsigns_status_dict
        if git then
            add_counts(extras, {
                { git.added, "\u{eadc}", "BarAdd" },
                { git.changed, "\u{eade}", "BarChange" },
                { git.removed, "\u{eadf}", "BarDelete" },
            })
            if git.head and git.head ~= "" then
                extras[#extras + 1] = { { "\u{e0a0} " .. git.head, group = "BarBranch" } }
            end
        end

        local servers = {}
        for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
            servers[#servers + 1] = client.name
        end
        if #servers > 0 then
            extras[#extras + 1] = { { "\u{f013} " .. table.concat(servers, " "), group = "BarLsp" } }
        end

        -- 工作区：名字是这个标签页的目录名（切换项目时用 :tcd 设的）。
        local tabs = #api.nvim_list_tabpages()
        if tabs > 1 then
            local nr = api.nvim_tabpage_get_number(api.nvim_win_get_tabpage(win))
            local name = vim.fs.basename(vim.fn.getcwd(-1, nr))
            extras[#extras + 1] = { { ("\u{f24d} %d/%d %s"):format(nr, tabs, name), group = "BarWorkspace" } }
        end
    end

    local free = free_width(win, buf)
    local used = measure(head) + measure(file) + 2 -- 结尾的空格和右圆角。
    -- 连最基本的部分都放不下、光标又正好在这一行：整个让开，不挡正在编辑的文字。
    if used > free and focused and vim.fn.winline() == 1 then
        return nil
    end

    local out = head
    for _, seg in ipairs(extras) do
        local w = measure(seg) + #SEPARATOR
        if used + w > free then
            break
        end
        vim.list_extend(out, seg)
        add(out, " │ ", "BarSep")
        used = used + w
    end
    vim.list_extend(out, file)
    add(out, " ", "BarText")
    add(out, CAP_RIGHT, "BarCap")
    return out
end

local incline = require("incline")
incline.setup({
    render = render,
    window = {
        padding = 0,
        margin = { horizontal = 1, vertical = 0 },
        placement = { horizontal = "right", vertical = "top" },
        zindex = 30, -- 低于搜索、补全等浮窗，被它们盖住而不是盖住它们。
    },
    hide = { cursorline = false, focused_win = false, only_win = false },
})
-- incline 自己只在光标移动等事件时重画；这些状态变化也要立刻反映。
local function refresh()
    vim.schedule(incline.refresh)
end
api.nvim_create_autocmd({
    "ModeChanged",
    "RecordingEnter",
    "RecordingLeave",
    "DiagnosticChanged",
    "LspAttach",
    "LspDetach",
    "BufModifiedSet",
    "CmdlineLeave",
    "TabEnter",
    "TabClosed",
    "DirChanged",
}, { group = group, callback = refresh })
api.nvim_create_autocmd("User", { group = group, pattern = "GitSignsUpdate", callback = refresh })
