-- 界面：配色、消息与命令行、输入框、行号列、缩进线、滚动、按键提示。
-- 通知卡片在 notify.lua，右上角的状态胶囊在 capsule.lua；它们的颜色也在这里的配色里定义。
local api = vim.api
local icons = require("config.shared").icons
local group = api.nvim_create_augroup("ConfigUi", { clear = true })

-- 普通文件缓冲区；工具面板（oil、搜索、帮助、启动页）不算。
local function is_file(buf)
    return vim.bo[buf].buftype == "" and vim.bo[buf].buflisted
end

--------------------------------------------------------------------------------
-- 配色：Catppuccin Mocha。
-- transparent 让编辑区沿用终端 / 窗口自身的背景。
-- 本配置自己的高亮组（Bar* 胶囊、Dash* 启动页）也在这里定义，颜色全部取自主题，切换时一起换。
--------------------------------------------------------------------------------
require("catppuccin").setup({
    flavour = "mocha",
    transparent_background = true,
    custom_highlights = function(C)
        local fill = C.surface0 -- 胶囊底色：比背景亮一档。
        local hl = {
            -- 浮窗统一：无底色，只留圆角边框。
            NormalFloat = { fg = C.text, bg = "NONE" },
            FloatBorder = { fg = C.surface1, bg = "NONE" },
            FloatTitle = { fg = C.blue, bg = "NONE", bold = true },
            WinSeparator = { fg = C.surface1 },
            StatusLine = { fg = C.surface1, bg = "NONE" },
            StatusLineNC = { fg = C.surface1, bg = "NONE" },
            MsgArea = { fg = C.subtext1 },
            CursorLineNr = { fg = C.peach, bold = true },
            DiagnosticLineNrError = { fg = C.red },
            DiagnosticLineNrWarn = { fg = C.yellow },
            DiagnosticLineNrErrorBold = { fg = C.red, bold = true },
            DiagnosticLineNrWarnBold = { fg = C.yellow, bold = true },
            Folded = { bg = C.surface0 },

            -- 补全菜单。
            Pmenu = { fg = C.subtext1, bg = "NONE" },
            PmenuSel = { fg = "NONE", bg = C.surface1, bold = true },
            PmenuSbar = { bg = "NONE" },
            PmenuThumb = { bg = C.surface1 },
            BlinkCmpMenuBorder = { link = "FloatBorder" },
            BlinkCmpDocBorder = { link = "FloatBorder" },
            BlinkCmpSignatureHelpBorder = { link = "FloatBorder" },
            BlinkCmpGhostText = { fg = C.overlay0 },
            BlinkCmpLabelDetail = { fg = C.overlay2 },
            BlinkCmpLabelDescription = { fg = C.overlay2 },
            PmenuExtra = { fg = C.overlay2, bg = "NONE" },
            PmenuExtraSel = { fg = C.overlay2, bg = C.surface1 },
            PmenuKind = { fg = C.subtext1, bg = "NONE" },
            PmenuKindSel = { fg = C.subtext1, bg = C.surface1 },

            -- 搜索窗口（FZF-Lua）：和其他浮窗同一套边框和标题。
            FzfLuaNormal = { link = "NormalFloat" },
            FzfLuaBorder = { link = "FloatBorder" },
            FzfLuaTitle = { link = "FloatTitle" },
            FzfLuaPreviewNormal = { link = "NormalFloat" },
            FzfLuaPreviewBorder = { link = "FloatBorder" },
            FzfLuaPreviewTitle = { fg = C.overlay2, bg = "NONE" },
            FzfLuaFzfSeparator = { link = "FloatBorder" },
            FzfLuaFzfBorder = { link = "FloatBorder" },
            BlinkCmpLabelMatch = { fg = C.blue, bold = true },

            -- 缩进线（blink.indent）：平时几乎看不见，当前作用域亮一档。
            BlinkIndent = { fg = C.surface0, nocombine = true },
            BlinkIndentScope = { fg = C.overlay2, nocombine = true },

            -- 右下角按键提示浮窗（which-key）：与启动页菜单、胶囊共用同一套色彩语义（紫键、蓝组、灰分隔线、无底色圆角框）。
            WhichKey = { fg = C.mauve, bold = true },
            WhichKeyGroup = { fg = C.blue },
            WhichKeyDesc = { fg = C.text },
            WhichKeySeparator = { fg = C.overlay0 },
            WhichKeyNormal = { link = "NormalFloat" },
            WhichKeyBorder = { link = "FloatBorder" },
            WhichKeyTitle = { link = "FloatTitle" },

            -- 多光标：主/副光标用醒目的桃橙色块，匹配预览柔和提亮。
            MultiCursorCursor = { fg = C.base, bg = C.peach, bold = true },
            MultiCursorVisual = { bg = C.surface1 },
            MultiCursorMatchPreview = { fg = C.peach, bg = C.surface0, bold = true },

            -- Markdown 原位排版（render-markdown）：不铺刺眼的整行彩色底条，圆角细线表格，代码块仅微微衬底。
            RenderMarkdownH1 = { fg = C.blue, bold = true },
            RenderMarkdownH2 = { fg = C.mauve, bold = true },
            RenderMarkdownH3 = { fg = C.sapphire, bold = true },
            RenderMarkdownH4 = { fg = C.teal, bold = true },
            RenderMarkdownH5 = { fg = C.peach, bold = true },
            RenderMarkdownH6 = { fg = C.overlay2, bold = true },
            RenderMarkdownCode = { bg = C.mantle },
            RenderMarkdownCodeBorder = { fg = C.surface1, bg = C.mantle },
            RenderMarkdownCodeInline = { fg = C.peach, bg = C.surface0 },
            RenderMarkdownTableHead = { fg = C.surface2 },
            RenderMarkdownTableRow = { fg = C.surface1 },
            RenderMarkdownDash = { fg = C.surface1 },
            RenderMarkdownBullet = { fg = C.overlay2 },
            RenderMarkdownQuote = { fg = C.mauve },

            -- 可编辑 Quickfix（quicker）：细分隔线与弱化行号，和全局极简线条统一。
            QuickFixLine = { bg = "NONE", bold = true },
            qfSeparator = { fg = C.surface1 },
            qfLineNr = { fg = C.overlay1 },

            -- Git 细条。
            GitSignsAdd = { fg = C.green },
            GitSignsChange = { fg = C.yellow },
            GitSignsDelete = { fg = C.red },

            -- 通知卡片：图标按级别着色；警告和错误连边框一起着色。
            NotifyText = { fg = C.text, bg = "NONE" },
            NotifyInfoIcon = { fg = C.sky },
            NotifyWarnIcon = { fg = C.yellow },
            NotifyErrorIcon = { fg = C.red },
            NotifyInfoBorder = { fg = C.surface1, bg = "NONE" },
            NotifyWarnBorder = { fg = C.yellow, bg = "NONE" },
            NotifyErrorBorder = { fg = C.red, bg = "NONE" },
            TinyCmdlineNormal = { fg = C.text, bg = "NONE" },

            -- 浮动状态胶囊。
            InclineNormal = { bg = "NONE" },
            InclineNormalNC = { bg = "NONE" },
            BarCap = { fg = fill, bg = "NONE" },
            BarText = { fg = C.text, bg = fill, bold = true, italic = true },
            BarTextModified = { fg = C.peach, bg = fill, bold = true, italic = true },
            BarSep = { fg = C.overlay0, bg = fill },
            BarHint = { fg = C.teal, bg = fill },
            BarTextNC = { fg = C.overlay2, bg = fill, italic = true },
            BarDim = { fg = C.overlay2, bg = fill },
            BarModified = { fg = C.peach, bg = fill },
            BarError = { fg = C.red, bg = fill },
            BarWarn = { fg = C.yellow, bg = fill },
            BarAdd = { fg = C.green, bg = fill },
            BarChange = { fg = C.yellow, bg = fill },
            BarDelete = { fg = C.red, bg = fill },
            BarBranch = { fg = C.mauve, bg = fill },
            BarWorkspace = { fg = C.sapphire, bg = fill },
            BarSymbol = { fg = C.blue, bg = fill },
            BarLsp = { fg = C.yellow, bg = fill },
            BarActivity = { fg = C.peach, bg = fill, bold = true },

            -- 启动页的菜单（星系画面自己的颜色在 dashboard.lua 里）。
            DashIcon = { fg = C.blue },
            DashLabel = { fg = C.text },
            DashKey = { fg = C.mauve, bold = true },
            DashQuote = { fg = C.peach, italic = true },
            DashDim = { fg = C.overlay2 },
        }
        -- 模式色块：色块本体，以及左侧同色的圆角。
        local modes = {
            Normal = C.blue,
            Insert = C.green,
            Visual = C.mauve,
            Replace = C.red,
            Command = C.peach,
            Terminal = C.pink,
        }
        for name, color in pairs(modes) do
            hl["BarMode" .. name] = { fg = C.base, bg = color, bold = true }
            hl["BarMode" .. name .. "Cap"] = { fg = color, bg = "NONE" }
            hl["BarMode" .. name .. "Sep"] = { fg = color, bg = fill }
        end
        return hl
    end,
})
vim.cmd.colorscheme("catppuccin")

--------------------------------------------------------------------------------
-- 消息与命令行：Neovim 0.13 的 ui2 + tiny-cmdline。按 : 时命令行在屏幕中间浮出，平时不占行；
-- :echo、:w 之类的普通消息显示在右下角的小窗里，几秒后消失。
-- 命令的输出（:!ls、:ls、:marks、通知历史……）进可以翻页的窗口，看完按 q 关掉；
-- 否则不到半屏的输出也会几秒后消失，来不及看。:messages（<leader>N）看消息历史。
-- ui2 还是实验性功能：万一命令行显示异常，把下面的 use_ui2 改成 false，
-- 就回到传统的一行命令行（底部会多占一行）。
--------------------------------------------------------------------------------
local use_ui2 = true

-- 命令行浮窗左上角的标题，按输入的内容变：从上往下匹配，第一条对上的生效，最后一条兜底。
-- 写成完整的一张表（含 tiny-cmdline 自带的几条），不和它的默认表合并，顺序就是这里看到的。
-- range 是命令前面可能带的范围，比如 % 、'<,'> 、10,20 。
local range = "^[%d%s%%,.'<>$+-]*"
local cmdline_titles = {
    { type = ":", pattern = { "^%s*lua%s+", "^%s*lua%s*=", "^%s*=" }, title = " Lua " },
    { type = ":", pattern = "^%s*!", title = " Shell " },
    { type = ":", pattern = "^%s*he?l?p?%s+", title = " Help " },
    { type = ":", pattern = range .. "s[/#|]", title = " Substitute " }, -- :s/旧/新/、:%s/…
    { type = ":", pattern = { range .. "g!?[/#|]", range .. "v[/#|]" }, title = " Global " }, -- :g/模式/命令
    { type = ":", pattern = range .. "norm%a*!?%s", title = " Normal " }, -- :normal 按键
    { type = "/", title = " Search " },
    { type = "?", title = " Search " },
    { type = "=", title = " Expression " },
    { type = "@", title = " Input " },
    { type = ">", title = " Debug " },
    { title = " CmdLine " },
}

if use_ui2 then
    vim.opt.messagesopt:append("timeout:3000")
    require("vim._core.ui2").enable({
        msg = {
            -- 默认进右下角自动消失的 msg 窗；外部命令输出、列表类命令结果进可翻页的 pager（种类名见 :h ui-messages）。
            targets = { default = "msg", shell_out = "pager", shell_err = "pager", list_cmd = "pager" },
        },
    })
    -- 把命令行从左下角挪到屏幕中上方的圆角浮窗里；搜索（/ ?）也一样。补全菜单跟着它走。
    local cmdline = require("tiny-cmdline")
    cmdline.setup({
        width = { value = "50%", min = 50, max = 90 },
        position = { x = "50%", y = "30%" },
        native_types = { "-" }, -- 确认对话框（保存？是/否/取消）留在底部，和它的问题文字待在一起。
        title = { enabled = true, pos = "left", formats = cmdline_titles },
        on_reposition = cmdline.adapters.blink,
    })
else
    vim.opt.cmdheight = 1
    require("tiny-cmdline")._initialized = true -- 它依赖 ui2；标记成已初始化，启动后就不会自己再启用。
end

-- vim.ui.input（重命名等）：光标旁的小输入框。Enter 确认，Esc 取消。
---@diagnostic disable-next-line: duplicate-set-field
vim.ui.input = function(opts, on_confirm)
    opts = opts or {}
    local default = opts.default or ""
    local title = vim.trim((opts.prompt or "Input"):gsub("[:：]%s*$", ""))
    local buf = api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "wipe"
    api.nvim_buf_set_lines(buf, 0, -1, false, { default })
    local win = api.nvim_open_win(buf, true, {
        relative = "cursor",
        row = 1,
        col = 0,
        width = math.max(32, vim.fn.strdisplaywidth(default) + 12, vim.fn.strdisplaywidth(title) + 4),
        height = 1,
        style = "minimal",
        border = "rounded",
        title = " " .. title .. " ",
        title_pos = "left",
    })
    vim.wo[win].winhighlight = "NormalFloat:NormalFloat,FloatBorder:FloatBorder,FloatTitle:FloatTitle"
    vim.cmd("startinsert!")

    local done = false
    local function finish(value)
        if done then
            return
        end
        done = true
        vim.cmd.stopinsert()
        if api.nvim_win_is_valid(win) then
            api.nvim_win_close(win, true)
        end
        on_confirm(value)
    end
    local function confirm()
        finish(api.nvim_buf_get_lines(buf, 0, 1, false)[1])
    end
    local function cancel()
        finish(nil)
    end
    vim.keymap.set({ "i", "n" }, "<CR>", confirm, { buf = buf })
    vim.keymap.set("n", "<Esc>", cancel, { buf = buf })
    vim.keymap.set("n", "q", cancel, { buf = buf })
    vim.keymap.set("i", "<C-c>", cancel, { buf = buf })
    api.nvim_create_autocmd("BufLeave", { buf = buf, once = true, callback = cancel })
end

-- vim.ui.select（代码操作等）：第一次用到时交给 FZF-Lua。
---@diagnostic disable-next-line: duplicate-set-field
vim.ui.select = function(...)
    require("config.tools").fzf().register_ui_select()
    return vim.ui.select(...)
end

--------------------------------------------------------------------------------
-- 行号列（手写的 'statuscolumn'）：折叠标记 + 行号（带零宽度诊断染色）+ Git 细条。
-- 只有当前窗口显示相对行号和当前行高亮，其他窗口显示普通行号。
-- 性能设计：
--   1. Git 标记直接查 gitsigns 专属命名空间（limit = 1），不扫全量 extmark。
--   2. 诊断行号按缓冲区在 DiagnosticChanged 时预计算成哈希表，重绘时 O(1) 查表。
--   3. 行数位数按 changedtick 缓存，工具面板直接清空窗口级 statuscolumn 免调 Lua。
--------------------------------------------------------------------------------
local FILE_STC = "%{%v:lua.StatusColumn()%}"
local git_ns = api.nvim_create_namespace("gitsigns_signs_")
local git_staged_ns = api.nvim_create_namespace("gitsigns_signs_staged")
local SEV_ERR, SEV_WARN = vim.diagnostic.severity.ERROR, vim.diagnostic.severity.WARN

local diag_lines = {}
local buf_digits = {}

api.nvim_create_autocmd("DiagnosticChanged", {
    group = group,
    callback = function(event)
        local map = {}
        for _, d in ipairs(event.data.diagnostics) do
            local sev = d.severity
            if sev == SEV_ERR or sev == SEV_WARN then
                local lnum = d.lnum + 1
                if not map[lnum] or sev < map[lnum] then
                    map[lnum] = sev
                end
            end
        end
        diag_lines[event.buf] = next(map) and map or nil
    end,
})

api.nvim_create_autocmd("BufWipeout", {
    group = group,
    callback = function(event)
        diag_lines[event.buf] = nil
        buf_digits[event.buf] = nil
    end,
})

local function line_digits(buf)
    local tick = api.nvim_buf_get_changedtick(buf)
    local entry = buf_digits[buf]
    if entry and entry[1] == tick then
        return entry[2]
    end
    local digits = math.max(3, #tostring(api.nvim_buf_line_count(buf)))
    buf_digits[buf] = { tick, digits }
    return digits
end

function _G.StatusColumn()
    local win = api.nvim_get_current_win() -- 求值时「当前窗口」就是正在画的那个窗口。
    local buf = api.nvim_win_get_buf(win)
    if not is_file(buf) then
        return ""
    end

    local width = line_digits(buf)
    -- 换行显示的续行和虚拟行：留空。
    if vim.v.virtnum ~= 0 then
        return (" "):rep(width + 3) .. "%*"
    end

    local lnum = vim.v.lnum
    local rel = vim.v.relnum
    local rnu = vim.wo[win].relativenumber
    local fold = vim.fn.foldclosed(lnum) == lnum and icons.fold_closed or " "
    local num = (rnu and rel ~= 0) and rel or lnum

    -- 零宽度诊断提示：报错 / 警告不单占符号列，直接把那一行的行号数字染成红 / 黄。
    local sev = diag_lines[buf] and diag_lines[buf][lnum]
    local num_str = ("%" .. width .. "d"):format(num)
    if sev == SEV_ERR then
        num_str = (rnu and rel == 0 and "%#DiagnosticLineNrErrorBold#" or "%#DiagnosticLineNrError#")
            .. num_str
            .. "%*"
    elseif sev == SEV_WARN then
        num_str = (rnu and rel == 0 and "%#DiagnosticLineNrWarnBold#" or "%#DiagnosticLineNrWarn#") .. num_str .. "%*"
    end

    local git = " "
    local pos = { lnum - 1, 0 }
    local end_pos = { lnum - 1, -1 }
    local mark = api.nvim_buf_get_extmarks(buf, git_ns, pos, end_pos, { limit = 1, details = true })[1]
        or api.nvim_buf_get_extmarks(buf, git_staged_ns, pos, end_pos, { limit = 1, details = true })[1]
    if mark and mark[4] and mark[4].sign_hl_group then
        git = "%#" .. mark[4].sign_hl_group .. "#▎"
    end

    -- 结尾的 %* 不能省：结果如果只有空格和数字，会被当成数字处理，前后的空格就丢了。
    return fold .. num_str .. " " .. git .. "%*"
end

vim.o.statuscolumn = FILE_STC

local editor_focused = true
local function update_window_focus()
    local current = api.nvim_get_current_win()
    for _, win in ipairs(api.nvim_list_wins()) do
        -- [0]：只改「这个窗口显示这个缓冲区时」的值，换了缓冲区不会带过去。
        local wo = vim.wo[win][0]
        if is_file(api.nvim_win_get_buf(win)) then
            local active = editor_focused and win == current
            wo.statuscolumn = FILE_STC
            wo.number = true
            wo.relativenumber = active
            wo.cursorline = active
        elseif api.nvim_win_get_config(win).relative == "" then
            wo.statuscolumn = ""
            wo.relativenumber = false
        end
    end
end
api.nvim_create_autocmd(
    { "WinEnter", "BufEnter", "FileType", "VimEnter" },
    { group = group, callback = update_window_focus }
)
api.nvim_create_autocmd({ "FocusGained", "FocusLost" }, {
    group = group,
    callback = function(event)
        editor_focused = event.event == "FocusGained"
        update_window_focus()
    end,
})

--------------------------------------------------------------------------------
-- 缩进线（blink.indent）、平滑滚动、按键提示：不影响第一屏画面，启动完成后加载。
--------------------------------------------------------------------------------
require("config.plugins").later(function()
    require("blink.indent").setup({
        blocked = {
            buftypes = { include_defaults = true },
            filetypes = { include_defaults = true, "oil", "grug-far" },
        },
        -- ii / ai 已留给条件语句文本对象；缩进作用域改用 iI / aI，同时提供 [i / ]i 跳作用域首尾。
        mappings = {
            border = "both",
            object_scope = "iI",
            object_scope_with_border = "aI",
            goto_top = "[i",
            goto_bottom = "]i",
        },
        static = { enabled = true, char = "▏", highlights = { "BlinkIndent" } },
        scope = { enabled = true, char = "▎", highlights = { "BlinkIndentScope" }, underline = { enabled = false } },
    })

    require("neoscroll").setup({
        mappings = { "<C-u>", "<C-d>", "<C-b>", "<C-f>", "zt", "zz", "zb" },
        duration_multiplier = 0.5,
        easing = "quadratic",
        hide_cursor = false,
    })

    require("which-key").setup({
        preset = "helix",
        delay = 200,
        spec = {
            { "<leader>f", group = "Find (查找)" },
            { "<leader>s", group = "Window (窗口)" },
            { "<leader>b", group = "Buffer (缓冲区)" },
            { "<leader>t", group = "Workspace / Session (工作区 / 会话)" },
            { "<leader>p", group = "Project (项目)" },
            { "<leader>g", group = "Git" },
            { "<leader>l", group = "LSP (语言服务)" },
            { "<leader>a", group = "Argument (参数)" },
            { "<leader>m", group = "Multicursor (多光标)" },
            { "<leader>r", group = "REPL (交互求值)" },
        },
        win = { border = "rounded", title = false, padding = { 1, 2 } },
        -- 描述为 English (中文)；先按分组、再按字母排序，同类按键聚在一起。
        sort = { "group", "alphanum" },
        icons = { mappings = false, breadcrumb = "»", separator = "→", group = "", rules = false },
        show_help = false,
        show_keys = false,
    })
end)
