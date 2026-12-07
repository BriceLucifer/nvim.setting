-- 界面：配色、消息与命令行、输入框、行号列、缩进线、滚动、按键提示。
-- 通知卡片在 notify.lua，右上角的状态胶囊在 capsule.lua；它们的颜色也在这里的配色里定义。
local api = vim.api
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

            -- 缩进线：平时几乎看不见，当前作用域亮一档。
            IblIndent = { fg = C.surface0, nocombine = true },
            IblScope = { fg = C.overlay2, nocombine = true },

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
-- 消息与命令行：Neovim 0.12 的 ui2 + tiny-cmdline。按 : 时命令行在屏幕中间浮出，平时不占行；
-- :echo、:w 之类的普通消息显示在右下角的小窗里，几秒后消失。
-- 命令的输出（:!ls、:ls、:marks、通知历史……）进可以翻页的窗口，看完按 q 关掉；
-- 否则不到半屏的输出也会几秒后消失，来不及看。:messages（<leader>m）看消息历史。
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
    require("vim._core.ui2").enable({
        msg = {
            target = "msg",
            -- 按消息种类分流（种类名见 :h ui-messages）：外部命令的输出、列表类命令的结果。
            targets = { shell_out = "pager", shell_err = "pager", list_cmd = "pager" },
            msg = { timeout = 3000 },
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
    })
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
    vim.keymap.set({ "i", "n" }, "<CR>", confirm, { buffer = buf })
    vim.keymap.set("n", "<Esc>", cancel, { buffer = buf })
    vim.keymap.set("n", "q", cancel, { buffer = buf })
    vim.keymap.set("i", "<C-c>", cancel, { buffer = buf })
    api.nvim_create_autocmd("BufLeave", { buffer = buf, once = true, callback = cancel })
end

-- vim.ui.select（代码操作等）：第一次用到时交给 FZF-Lua。
---@diagnostic disable-next-line: duplicate-set-field
vim.ui.select = function(...)
    require("config.tools").fzf().register_ui_select()
    return vim.ui.select(...)
end

--------------------------------------------------------------------------------
-- 行号列（手写的 'statuscolumn'）：折叠标记 + 行号 + Git 细条。
-- 只有当前窗口显示相对行号和当前行高亮，其他窗口显示普通行号。
--------------------------------------------------------------------------------
function _G.StatusColumn()
    local win = api.nvim_get_current_win() -- 求值时「当前窗口」就是正在画的那个窗口。
    local buf = api.nvim_win_get_buf(win)
    if not is_file(buf) then
        return ""
    end

    local width = math.max(3, #tostring(api.nvim_buf_line_count(buf)))
    -- 换行显示的续行和虚拟行：留空。
    if vim.v.virtnum ~= 0 then
        return (" "):rep(width + 3) .. "%*"
    end

    local lnum = vim.v.lnum
    local fold = vim.fn.foldclosed(lnum) == lnum and "\u{f105}" or " "
    local num = (vim.wo[win].relativenumber and vim.v.relnum ~= 0) and vim.v.relnum or lnum
    local git = " "
    local marks = api.nvim_buf_get_extmarks(
        buf,
        -1,
        { lnum - 1, 0 },
        { lnum - 1, -1 },
        { type = "sign", details = true }
    )
    for _, mark in ipairs(marks) do
        local sign_hl = mark[4].sign_hl_group
        if sign_hl and sign_hl:find("^GitSigns") then
            git = "%#" .. sign_hl .. "#▎"
            break
        end
    end
    -- 结尾的 %* 不能省：结果如果只有空格和数字，会被当成数字处理，前后的空格就丢了。
    return fold .. ("%" .. width .. "d"):format(num) .. " " .. git .. "%*"
end

vim.o.statuscolumn = "%{%v:lua.StatusColumn()%}"

local editor_focused = true
local function update_window_focus()
    local current = api.nvim_get_current_win()
    for _, win in ipairs(api.nvim_list_wins()) do
        -- [0]：只改「这个窗口显示这个缓冲区时」的值，换了缓冲区不会带过去。
        local wo = vim.wo[win][0]
        if is_file(api.nvim_win_get_buf(win)) then
            local active = editor_focused and win == current
            wo.number = true
            wo.relativenumber = active
            wo.cursorline = active
        elseif api.nvim_win_get_config(win).relative == "" then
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
-- 缩进线：静态细线，当前作用域亮一档。
--------------------------------------------------------------------------------
require("config.plugins").later(function()
    require("ibl").setup({
        -- tab_char 要写明：开了 list 后它默认借用 listchars 里的 Tab 符号（»），缩进线就变样了。
        indent = { char = "▏", tab_char = "▏" },
        scope = { char = "▎", show_start = false, show_end = false },
        exclude = { filetypes = { "dashboard", "oil", "help", "grug-far" } },
    })
end)

--------------------------------------------------------------------------------
-- 平滑滚动：翻页短促减速，不拖沓。
--------------------------------------------------------------------------------
require("neoscroll").setup({
    mappings = { "<C-u>", "<C-d>", "<C-b>", "<C-f>", "zt", "zz", "zb" },
    duration_multiplier = 0.5,
    easing = "quadratic",
    hide_cursor = false,
})

--------------------------------------------------------------------------------
-- 按键提示：前缀键停顿 200ms 后在右下角列出可用按键。
--------------------------------------------------------------------------------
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
    },
    win = { title = false, padding = { 1, 2 } },
    -- 描述为 English (中文)；先按分组、再按字母排序，同类按键聚在一起。
    sort = { "group", "alphanum" },
    icons = { mappings = false, breadcrumb = "»", separator = "→", group = "", rules = false },
    show_help = false,
    show_keys = false,
})
