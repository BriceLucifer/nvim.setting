-- 工具：文件管理（oil）、搜索（FZF-Lua）、圆角浮窗终端与 REPL 投喂、可编辑 Quickfix（quicker）、
--       批量替换（GrugFar）、Git 标记与面板、屏幕内跳转（Flash）。
-- 快捷键见 keymaps.lua；REPL 按键只在支持的文件类型里按缓冲区局部挂载（<leader>? 可见）。
local M = {}
local api = vim.api

--------------------------------------------------------------------------------
-- oil：目录就是一个可以编辑的缓冲区。改名直接改字，删除直接删行，:w 生效。
-- 极简显示：只有图标和名字。用 nvim 某个目录 打开目录时也是它。
--------------------------------------------------------------------------------
require("oil").setup({
    default_file_explorer = true,
    columns = { "icon" },
    delete_to_trash = true, -- 删除进废纸篓，不直接抹掉。
    skip_confirm_for_simple_edits = true, -- 单纯改名、新建不再弹确认。
    watch_for_changes = true,
    view_options = { show_hidden = false }, -- g. 切换显示隐藏文件。
    win_options = { number = false, relativenumber = false, cursorline = true, cursorlineopt = "both" },
    float = { padding = 2, max_width = 72, max_height = 28, border = "rounded" },
    confirmation = { border = "rounded" },
    keymaps = {
        ["q"] = { "actions.close", mode = "n" },
        ["<C-v>"] = { "actions.select", opts = { vertical = true } },
        ["<C-s>"] = { "actions.select", opts = { horizontal = true } },
        ["<C-r>"] = "actions.refresh",
        -- Ctrl-h / Ctrl-l 留给窗口切换。
        ["<C-h>"] = false,
        ["<C-l>"] = false,
    },
})

--------------------------------------------------------------------------------
-- FZF-Lua 按需加载：第一次搜索时才加载并初始化，启动时不付这部分开销。
-- 本配置里用到它的地方（快捷键、启动页、LSP 跳转、vim.ui.select）都经过 M.fzf()。
--------------------------------------------------------------------------------
local fzf_ready = false
function M.fzf()
    if not fzf_ready then
        pcall(vim.cmd.packadd, "fzf-lua")
    end
    local fzf = require("fzf-lua")
    if not fzf_ready then
        fzf.setup({
            -- 以内置的 Telescope 外观为底：输入框在下、结果在上、预览在右、标题嵌在边框上。
            "telescope",
            -- 默认不含操作符等待模式（o），而文本对象（如 daf）定义在这个模式里。
            keymaps = { modes = { "n", "i", "c", "v", "t", "o" } },
            defaults = { formatter = "path.filename_first" }, -- 文件名在前，目录在后变暗。
            winopts = {
                height = 0.8,
                width = 0.8,
                row = 0.45,
                border = "rounded",
                backdrop = 100, -- 不压暗背后的编辑区。
                title_pos = "center",
                preview = { horizontal = "right:55%", flip_columns = 100, scrollbar = false },
            },
            -- 颜色不用 Telescope 那套，和本配置其他浮窗统一：无底色、暗边框。
            hls = {
                normal = "NormalFloat",
                border = "FloatBorder",
                title = "FloatTitle",
                preview_normal = "NormalFloat",
                preview_border = "FloatBorder",
                preview_title = "FzfLuaPreviewTitle",
                cursorline = "PmenuSel",
            },
            fzf_colors = {
                ["fg"] = { "fg", "Comment" },
                ["bg"] = "-1",
                ["hl"] = { "fg", "Function" },
                ["fg+"] = { "fg", "Normal" },
                ["bg+"] = { "bg", "PmenuSel" },
                ["hl+"] = { "fg", "Function" },
                ["info"] = { "fg", "Comment" },
                ["border"] = { "fg", "FloatBorder" },
                ["separator"] = { "fg", "FloatBorder" },
                ["gutter"] = "-1",
                ["query"] = { "fg", "Normal" },
                ["prompt"] = { "fg", "Function" },
                ["pointer"] = { "fg", "Constant" },
                ["marker"] = { "fg", "Constant" },
                ["header"] = { "fg", "Comment" },
            },
        })
        fzf_ready = true
    end
    return fzf
end

-- 返回一个「打开某个搜索」的函数，给按键和启动页用。
function M.pick(picker, opts)
    return function()
        M.fzf()[picker](opts)
    end
end

--------------------------------------------------------------------------------
-- 圆角浮窗终端 & 语言专属 REPL 投喂（手写，零额外插件）：
--   Ctrl-/ 随时在中央弹出 / 隐藏持久化的圆角浮窗终端，后台进程保活。
--   在 OCaml / Haskell / Python / Lua 文件里自动挂载缓冲区专属 <leader>r* 按键（<leader>? 可见），
--   一键唤起对应语言的交互式 REPL（utop / ghci / python3 / luajit）并把选区或当前定义投喂进去求值。
--------------------------------------------------------------------------------
local floats = {} -- key -> { buf, win, chan, title }

local function open_float_win(entry)
    local W = math.floor(vim.o.columns * 0.82)
    local H = math.floor(vim.o.lines * 0.80)
    entry.win = api.nvim_open_win(entry.buf, true, {
        relative = "editor",
        row = math.max(1, math.floor((vim.o.lines - H) * 0.45)),
        col = math.max(1, math.floor((vim.o.columns - W) / 2)),
        width = W,
        height = H,
        style = "minimal",
        border = "rounded",
        title = " " .. entry.title .. " ",
        title_pos = "center",
    })
    vim.wo[entry.win].winhighlight = "NormalFloat:NormalFloat,FloatBorder:FloatBorder,FloatTitle:FloatTitle"
end

local function ensure_term(key, cmd, title, cwd)
    local entry = floats[key]
    if entry and entry.buf and api.nvim_buf_is_valid(entry.buf) then
        return entry
    end
    local buf = api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "hide"
    entry = { buf = buf, win = nil, chan = nil, title = title }
    floats[key] = entry
    open_float_win(entry)
    entry.chan = vim.fn.jobstart(cmd, {
        term = true,
        cwd = cwd or vim.uv.cwd(),
        on_exit = function()
            floats[key] = nil
            vim.schedule(function()
                if entry.win and api.nvim_win_is_valid(entry.win) then
                    api.nvim_win_close(entry.win, true)
                end
                if api.nvim_buf_is_valid(buf) then
                    api.nvim_buf_delete(buf, { force = true })
                end
            end)
        end,
    })
    -- 浮窗内普通模式按 q 也是隐藏（不杀进程）；REPL 浮窗里同时支持 <leader>rr 收起。
    vim.keymap.set("n", "q", function()
        if entry.win and api.nvim_win_is_valid(entry.win) then
            api.nvim_win_close(entry.win, true)
            entry.win = nil
        end
    end, { buffer = buf, silent = true, desc = "Hide terminal float (隐藏终端浮窗)" })
    if key:find("^repl:") then
        vim.keymap.set(
            "n",
            "<leader>rr",
            M.toggle_repl,
            { buffer = buf, silent = true, desc = "Toggle REPL (开关交互求值窗)" }
        )
    end
    return entry
end

local function toggle_float_term(key, cmd, title, cwd)
    local entry = floats[key]
    if entry and entry.win and api.nvim_win_is_valid(entry.win) then
        api.nvim_win_close(entry.win, true)
        entry.win = nil
        return
    end
    if entry and entry.buf and api.nvim_buf_is_valid(entry.buf) then
        open_float_win(entry)
    else
        entry = ensure_term(key, cmd, title, cwd)
    end
    vim.cmd.startinsert()
end

function M.toggle_term()
    toggle_float_term("main", { vim.o.shell }, "Terminal")
end

-- 各语言的 REPL 命令探测与代码包装规则。
local function resolve_ocaml_repl()
    local home = vim.env.HOME
    local cfg = io.open(home .. "/.opam/config")
    local switch
    if cfg then
        local text = cfg:read("*a") or ""
        cfg:close()
        switch = text:match('\nswitch:%s*"?([^"%s\n]+)"?') or text:match('^switch:%s*"?([^"%s\n]+)"?')
    end
    local prefix = switch and ((switch:sub(1, 1) == "/" and switch or (home .. "/.opam/" .. switch)) .. "/bin/")
    for _, name in ipairs({ "utop", "ocaml" }) do
        if prefix and vim.fn.executable(prefix .. name) == 1 then
            return { prefix .. name }, "OCaml · " .. name
        end
        local exe = vim.fn.exepath(name)
        if exe ~= "" then
            return { exe }, "OCaml · " .. name
        end
    end
end

local repl_specs = {
    ocaml = {
        id = "ocaml",
        resolve = resolve_ocaml_repl,
        format = function(code)
            code = vim.trim(code)
            if not code:match(";;$") then
                code = code .. ";;"
            end
            return code .. "\n"
        end,
    },
    haskell = {
        id = "haskell",
        resolve = function()
            local shim = vim.env.HOME .. "/.ghcup/bin/ghci"
            local exe = vim.fn.executable(shim) == 1 and shim or vim.fn.exepath("ghci")
            if exe ~= "" then
                return { exe }, "Haskell · ghci"
            end
        end,
        format = function(code)
            return ":{\n" .. vim.trim(code) .. "\n:}\n"
        end,
    },
    python = {
        resolve = function()
            local exe = vim.fn.exepath("python3")
            if exe ~= "" then
                return { exe, "-i" }, "Python · repl"
            end
        end,
        format = function(code)
            return vim.trim(code) .. "\n\n"
        end,
    },
    lua = {
        resolve = function()
            local exe = vim.fn.exepath("luajit")
            if exe == "" then
                exe = vim.fn.exepath("lua")
            end
            if exe ~= "" then
                return { exe }, "Lua · repl"
            end
        end,
        format = function(code)
            return vim.trim(code) .. "\n"
        end,
    },
}
repl_specs.ocamlinterface = repl_specs.ocaml
repl_specs.lhaskell = repl_specs.haskell

local function get_repl_spec(ft)
    local spec = repl_specs[ft]
    if not spec then
        return nil
    end
    local cmd, title = spec.resolve()
    if not cmd then
        vim.notify("未找到 " .. ft .. " 的 REPL 可执行文件", vim.log.levels.WARN)
        return nil
    end
    return spec, cmd, title
end

function M.toggle_repl()
    -- 若焦点已经在某个 REPL 浮窗里，直接收起它。
    local cur_win = api.nvim_get_current_win()
    for k, entry in pairs(floats) do
        if k:find("^repl:") and entry.win == cur_win then
            api.nvim_win_close(cur_win, true)
            entry.win = nil
            return
        end
    end
    local ft = vim.bo.filetype
    local spec, cmd, title = get_repl_spec(ft)
    if spec and cmd then
        toggle_float_term("repl:" .. (spec.id or ft), cmd, title)
    end
end

function M.send_repl(kind)
    local buf = api.nvim_get_current_buf()
    local ft = vim.bo[buf].filetype
    local spec, cmd, title = get_repl_spec(ft)
    if not (spec and cmd) then
        return
    end

    local lines
    if kind == "visual" then
        local s = vim.fn.getpos("v")
        local e = vim.fn.getpos(".")
        lines = vim.fn.getregion(s, e, { type = vim.fn.mode() })
        api.nvim_feedkeys(api.nvim_replace_termcodes("<Esc>", true, false, true), "nx", false)
    elseif kind == "file" then
        lines = api.nvim_buf_get_lines(buf, 0, -1, false)
    else
        -- 普通模式发送当前顶层语法块；无语法树时退回当前段落。
        local node = vim.treesitter.highlighter.active[buf] and vim.treesitter.get_node({ bufnr = buf })
        while node and node:parent() and node:parent():parent() do
            node = node:parent()
        end
        if node then
            local sr, _, er, _ = node:range()
            lines = api.nvim_buf_get_lines(buf, sr, er + 1, false)
        else
            local cur = api.nvim_win_get_cursor(0)[1]
            lines = api.nvim_buf_get_lines(buf, cur - 1, cur, false)
        end
    end

    local code = table.concat(lines or {}, "\n")
    if vim.trim(code) == "" then
        return
    end

    local src_win = api.nvim_get_current_win()
    local entry = ensure_term("repl:" .. (spec.id or ft), cmd, title)
    if not (entry.win and api.nvim_win_is_valid(entry.win)) then
        open_float_win(entry)
    end
    api.nvim_chan_send(entry.chan, spec.format(code))
    -- 滚到底部看最新求值输出，同时把光标留回代码窗口继续写。
    api.nvim_buf_call(entry.buf, function()
        vim.cmd("normal! G")
    end)
    if api.nvim_win_is_valid(src_win) then
        api.nvim_set_current_win(src_win)
    end
end

-- 只在支持 REPL 的语言里挂载缓冲区专属 <leader>r* 按键，<leader>? 和右下角按键浮窗都会自动识别。
api.nvim_create_autocmd("FileType", {
    group = api.nvim_create_augroup("ConfigReplKeys", { clear = true }),
    pattern = { "ocaml", "ocamlinterface", "haskell", "lhaskell", "python", "lua" },
    callback = function(event)
        local b = event.buf
        vim.keymap.set("n", "<leader>rr", M.toggle_repl, { buffer = b, desc = "Toggle REPL (开关交互求值窗)" })
        vim.keymap.set("n", "<leader>rs", function()
            M.send_repl("block")
        end, { buffer = b, desc = "Send block to REPL (发送当前定义)" })
        vim.keymap.set("x", "<leader>rs", function()
            M.send_repl("visual")
        end, { buffer = b, desc = "Send selection to REPL (发送选中代码)" })
        vim.keymap.set("n", "<leader>rf", function()
            M.send_repl("file")
        end, { buffer = b, desc = "Send file to REPL (发送整个文件)" })
    end,
})

api.nvim_create_autocmd("VimResized", {
    group = api.nvim_create_augroup("ConfigFloatTerms", { clear = true }),
    callback = function()
        for _, entry in pairs(floats) do
            if entry.win and api.nvim_win_is_valid(entry.win) then
                local W = math.floor(vim.o.columns * 0.82)
                local H = math.floor(vim.o.lines * 0.80)
                api.nvim_win_set_config(entry.win, {
                    relative = "editor",
                    row = math.max(1, math.floor((vim.o.lines - H) * 0.45)),
                    col = math.max(1, math.floor((vim.o.columns - W) / 2)),
                    width = W,
                    height = H,
                })
            end
        end
    end,
})

--------------------------------------------------------------------------------
-- Quicker（可编辑的 Quickfix）、GrugFar、Flash、Git 标记与面板：全部在启动完成后加载。
--------------------------------------------------------------------------------
require("config.plugins").later(function()
    -- Quickfix 列表像普通文件一样直接改字、:w 批量写回源文件；细线与图标和胶囊 / 通知卡片保持同一套视觉语言。
    local quicker = require("quicker")
    quicker.setup({
        type_icons = {
            E = "\u{f057} ",
            W = "\u{f071} ",
            I = "\u{f05a} ",
            N = "\u{f0eb} ",
            H = "\u{f0eb} ",
        },
        borders = {
            vert = " │ ",
            strong_header = "─",
            strong_cross = "┼",
            strong_end = "┤",
            soft_header = "╌",
            soft_cross = "┼",
            soft_end = "┤",
        },
        keys = {
            {
                ">",
                function()
                    quicker.expand({ before = 2, after = 2, add_to_existing = true })
                end,
                desc = "Expand context (展开上下文代码)",
            },
            {
                "<",
                function()
                    quicker.collapse()
                end,
                desc = "Collapse context (收起上下文代码)",
            },
        },
    })

    require("grug-far").setup({})

    require("flash").setup({
        modes = { search = { enabled = true } },
    })

    local bar = { text = "▎" }
    require("gitsigns").setup({
        signs = { add = bar, change = bar, delete = bar, topdelete = bar, changedelete = bar, untracked = bar },
        signs_staged = { add = bar, change = bar, delete = bar, topdelete = bar, changedelete = bar },
        preview_config = { border = "rounded" },
    })

    local closed, opened = "\u{f105}", "\u{f107}" -- 折叠 / 展开的小箭头，和行号列的折叠标记一样
    require("neogit").setup({
        graph_style = "unicode",
        signs = { hunk = { "", "" }, item = { closed, opened }, section = { closed, opened } },
        integrations = { diffview = true, fzf_lua = true },
    })

    -- diffview 默认没有 q 关闭，补上；其余按键见 :h diffview-maps。
    local close = { "n", "q", "<cmd>DiffviewClose<CR>", { desc = "Close diff view (关闭对比)" } }
    require("diffview").setup({
        enhanced_diff_hl = true,
        keymaps = { view = { close }, file_panel = { close }, file_history_panel = { close } },
    })
end)

return M
