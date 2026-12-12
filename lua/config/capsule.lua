-- 浮动状态胶囊（incline）：每个窗口右上角一个，替代状态栏和标签栏。
--   所有窗口：图标、文件名（重名时带上级目录）、修改圆点。
--   当前窗口：左端模式色块；右边依次是 正在发生的事（宏、选区、搜索）、诊断、当前语法节点（函数 / 类型 / 标题）、
--             Git 改动、分支、语言服务、工作区（不止一个标签页时：第几个 / 共几个、项目名）。
-- 只显示有内容的段，没有就不占位置。胶囊的颜色（Bar*）在 ui.lua 的配色里。
local M = {}
local api = vim.api
local icons = require("config.shared").icons
local group = api.nvim_create_augroup("ConfigCapsule", { clear = true })

local devicons = require("nvim-web-devicons")
devicons.setup({})

local CAP_LEFT, CAP_RIGHT = icons.cap_left, icons.cap_right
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

-- 文件名缓存；只有打开 / 关闭 / 改名文件时才重算重名表，平时移动光标 O(1) 直取。
local label_cache = {}
api.nvim_create_autocmd({ "BufAdd", "BufDelete", "BufWipeout", "BufFilePost" }, {
    group = group,
    callback = function()
        label_cache = {}
    end,
})

local function file_label(buf)
    local cached = label_cache[buf]
    if cached then
        return cached[1] or nil, cached[2]
    end
    local path = api.nvim_buf_get_name(buf)
    if path == "" then
        return nil, "[No Name]"
    end
    local tail = vim.fs.basename(path)
    local dir
    for _, other in ipairs(api.nvim_list_bufs()) do
        if other ~= buf and api.nvim_buf_is_valid(other) and vim.bo[other].buflisted then
            local other_name = api.nvim_buf_get_name(other)
            if other_name ~= "" and vim.fs.basename(other_name) == tail then
                dir = vim.fs.basename(vim.fs.dirname(path)) .. "/"
                break
            end
        end
    end
    label_cache[buf] = { dir or false, tail }
    return dir, tail
end

-- 只在正在发生时出现：录制中的宏、多光标数量、可视选区大小、搜索位置。
local function activity(mode)
    local recording = vim.fn.reg_recording()
    if recording ~= "" then
        return icons.record .. " @" .. recording
    end
    local mc = package.loaded["multicursor-nvim"]
    if mc and mc.hasCursors() then
        return icons.cursor .. " " .. mc.numCursors() .. " cursors"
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
            return icons.search .. " " .. count.current .. "/" .. count.total
        end
    end
end

-- 当前光标所在的语法结构名字（原生 Treesitter，不装额外插件）：
-- 函数式语言显示 λ name，系统 / 脚本语言显示 ƒ name，类型显示 τ Type，文档标题显示 § Title。
local FUNC_NODES = {
    function_declaration = true,
    function_definition = true,
    function_item = true,
    local_function = true,
    method_declaration = true,
    method_definition = true,
    let_binding = true,
    value_specification = true,
    ["function"] = true,
    bind = true,
}
local TYPE_NODES = {
    struct_item = true,
    enum_item = true,
    trait_item = true,
    impl_item = true,
    class_declaration = true,
    class_definition = true,
    struct_specifier = true,
    class_specifier = true,
    type_spec = true,
    module_binding = true,
    type_binding = true,
}
local HEADING_NODES = {
    heading = true,
    atx_heading = true,
}
local FP_FT = { ocaml = true, ocamlinterface = true, haskell = true, lhaskell = true }

local function extract_ident(node, buf)
    local target = node:field("name")[1] or node:field("pattern")[1] or node:field("type")[1]
    if not target then
        local decl = node:field("declarator")[1]
        while decl do
            local dt = decl:type()
            if dt == "identifier" or dt == "field_identifier" or dt == "qualified_identifier" or dt == "destructor_name" then
                target = decl
                break
            end
            decl = decl:field("declarator")[1] or decl:named_child(0)
        end
    end
    if not target then
        for child in node:iter_children() do
            local ct = child:type()
            if ct == "identifier" or ct == "value_name" or ct == "variable" or ct == "type_identifier" then
                target = child
                break
            end
        end
    end
    if not target then
        return nil
    end
    local text = vim.treesitter.get_node_text(target, buf):match("^[^\n]+")
    if not text then
        return nil
    end
    -- OCaml 的 let f x y = … 若 pattern 含参数或括号，只取绑定名。
    text = vim.trim(text):match("^([%w_'.:~<>]+)") or vim.trim(text)
    if text == "" or text == "_" or text == "()" then
        return nil
    end
    return text
end

local sym_cache = {}
api.nvim_create_autocmd("BufWipeout", {
    group = group,
    callback = function(event)
        sym_cache[event.buf] = nil
    end,
})

local function current_symbol(win, buf)
    if not vim.treesitter.highlighter.active[buf] then
        return nil
    end
    local row = api.nvim_win_get_cursor(win)[1]
    local tick = api.nvim_buf_get_changedtick(buf)
    local cached = sym_cache[buf]
    if cached and cached[1] == row and cached[2] == tick then
        return cached[3] or nil
    end

    local ok, result = pcall(function()
        local pos = api.nvim_win_get_cursor(win)
        local node = vim.treesitter.get_node({
            bufnr = buf,
            pos = { pos[1] - 1, pos[2] },
            ignore_injections = true,
        })
        local ft = vim.bo[buf].filetype
        local fn_prefix = FP_FT[ft] and "\u{03bb} " or "\u{0192} "
        local fallback
        while node do
            local nt = node:type()
            if FUNC_NODES[nt] then
                local name = extract_ident(node, buf)
                if name then
                    return fn_prefix .. name
                end
            elseif HEADING_NODES[nt] then
                local line = vim.treesitter.get_node_text(node, buf):match("^[^\n]+") or ""
                line = vim.trim(line:gsub("^[=#]+%s*", ""))
                if line ~= "" then
                    return "\u{00a7} " .. line
                end
            elseif not fallback and TYPE_NODES[nt] then
                local name = extract_ident(node, buf)
                if name then
                    fallback = "\u{03c4} " .. name
                end
            end
            node = node:parent()
        end
        return fallback
    end)

    local sym = ok and result or nil
    if sym and vim.fn.strdisplaywidth(sym) > 28 then
        sym = vim.fn.strcharpart(sym, 0, 26) .. "…"
    end
    sym_cache[buf] = { row, tick, sym or false }
    return sym
end

-- 胶囊可以占用的宽度：窗口宽度减去行号列和窗口第一行文字的宽度，这样不会盖住代码。
-- 不用 getwininfo() 构造整张窗口字典；只量窗口宽度那么长的一段，遇到一行几 MB 的压缩 JSON 也不卡。
local function free_width(win, buf)
    local top = vim.fn.line("w0", win)
    local win_w = api.nvim_win_get_width(win)
    local textoff = vim.wo[win].number and (math.max(3, #tostring(api.nvim_buf_line_count(buf))) + 3) or 0
    local text = (api.nvim_buf_get_lines(buf, top - 1, top, false)[1] or ""):sub(1, win_w * 4)
    return win_w - textoff - vim.fn.strdisplaywidth(text) - 2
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
        icon, color = icons.folder, ("#%06x"):format(dir_fg)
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
        add(file, " " .. icons.lock, "BarDim")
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
            { count[severity.ERROR], icons.error, "BarError" },
            { count[severity.WARN], icons.warn, "BarWarn" },
            { (count[severity.HINT] or 0) + (count[severity.INFO] or 0), icons.hint, "BarHint" },
        })

        local sym = current_symbol(win, buf)
        if sym then
            extras[#extras + 1] = { { sym, group = "BarSymbol" } }
        end

        local git = vim.b[buf].gitsigns_status_dict
        if git then
            add_counts(extras, {
                { git.added, icons.git_add, "BarAdd" },
                { git.changed, icons.git_change, "BarChange" },
                { git.removed, icons.git_delete, "BarDelete" },
            })
            if git.head and git.head ~= "" then
                extras[#extras + 1] = { { icons.branch .. " " .. git.head, group = "BarBranch" } }
            end
        end

        local servers = {}
        for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
            servers[#servers + 1] = client.name
        end
        if #servers > 0 then
            extras[#extras + 1] = { { icons.lsp .. " " .. table.concat(servers, " "), group = "BarLsp" } }
        end

        -- 工作区：名字是这个标签页的目录名（切换项目时用 :tcd 设的）。
        local tabs = #api.nvim_list_tabpages()
        if tabs > 1 then
            local nr = api.nvim_tabpage_get_number(api.nvim_win_get_tabpage(win))
            local name_ws = vim.fs.basename(vim.fn.getcwd(-1, nr))
            extras[#extras + 1] = { { ("%s %d/%d %s"):format(icons.workspace, nr, tabs, name_ws), group = "BarWorkspace" } }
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
-- incline 自己只在光标移动等事件时重画；这些状态变化也要立刻反映。同一事件循环内合并为一次重画。
local refresh_pending = false
function M.refresh()
    if not refresh_pending then
        refresh_pending = true
        vim.schedule(function()
            refresh_pending = false
            incline.refresh()
        end)
    end
end
api.nvim_create_autocmd({
    "ModeChanged",
    "RecordingEnter",
    "RecordingLeave",
    "DiagnosticChanged",
    "LspAttach",
    "LspDetach",
    "CmdlineLeave",
    "TabEnter",
    "TabClosed",
    "TabMoved",
    "DirChanged",
}, { group = group, callback = M.refresh })
api.nvim_create_autocmd("OptionSet", { group = group, pattern = "modified", callback = M.refresh })
api.nvim_create_autocmd("User", { group = group, pattern = "GitSignsUpdate", callback = M.refresh })

return M
