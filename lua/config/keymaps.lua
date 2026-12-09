-- 快捷键和自定义命令。
-- 专属按键（LSP、.ml⇄.mli 互跳、Typst 预览、REPL 投喂、Oil、Quickfix 上下文）只在对应缓冲区局部挂载，
-- 按 <leader>? 只列出当前缓冲区独有的按键；右下角的 which-key 浮窗也会按当前文件动态增减分组。
-- 空格为 leader：f 查找、s 窗口、b 缓冲区、t 工作区与会话、p 项目、g Git、l LSP、a 参数、m 多光标、
-- r REPL（支持的文件里出现）、n/N 通知与消息历史、u 撤销树、e/E 文件管理、w 保存、q/Q 退出。
local map = vim.keymap.set
local tools = require("config.tools")
local pick = tools.pick
local ws = require("config.workspace")

-- 清除搜索高亮
map("n", "<Esc>", "<cmd>nohlsearch<CR>", { silent = true, desc = "Clear search highlight (清除搜索高亮)" })

-- 保存、退出与浮窗终端
map("n", "<leader>w", "<cmd>write<CR>", { silent = true, desc = "Save file (保存文件)" })
map("n", "<leader>q", "<cmd>quit<CR>", { silent = true, desc = "Quit window (关闭当前窗口)" })
-- 整套退出：保留当前所有分屏与标签页布局，触发 VimLeavePre 自动存入会话。
map("n", "<leader>Q", "<cmd>qa<CR>", { silent = true, desc = "Quit all, keep session (退出全部并保存会话)" })
map("t", "<Esc><Esc>", "<C-\\><C-n>", { desc = "Exit terminal mode (退出终端输入模式)" })
-- Ctrl-/ 随时唤出或隐藏中央圆角浮窗终端（同时绑 <C-_> 兼容传统终端码位）。
map({ "n", "t" }, "<C-/>", tools.toggle_term, { silent = true, desc = "Toggle floating terminal (开关浮窗终端)" })
map({ "n", "t" }, "<C-_>", tools.toggle_term, { silent = true, desc = "Toggle floating terminal (开关浮窗终端)" })

-- 文件管理（oil）：目录是一个可编辑的缓冲区，改完 :w 生效；- 回上级，Enter 进入。
map("n", "-", "<cmd>Oil<CR>", { silent = true, desc = "Open parent directory (打开所在目录)" })
map("n", "<leader>e", function()
    require("oil").toggle_float()
end, { desc = "Explorer, floating (浮窗文件管理)" })
map("n", "<leader>E", function()
    require("oil").toggle_float(vim.uv.cwd())
end, { desc = "Explorer at cwd (工作目录)" })

-- 分屏
map("n", "<leader>sv", "<cmd>vsplit<CR>", { silent = true, desc = "Split right (左右分屏)" })
map("n", "<leader>sh", "<cmd>split<CR>", { silent = true, desc = "Split below (上下分屏)" })
map("n", "<leader>sc", "<cmd>close<CR>", { silent = true, desc = "Close window (关闭窗口)" })
map("n", "<leader>so", "<cmd>only<CR>", { silent = true, desc = "Only this window (仅保留当前窗口)" })
map("n", "<leader>se", "<C-w>=", { silent = true, desc = "Equalize windows (均分窗口)" })
map("n", "<leader>sx", "<C-w>x", { silent = true, desc = "Swap windows (交换相邻分屏)" })
-- 临时放大当前窗口；再次按下恢复原来各窗口的大小。
map("n", "<leader>sz", function()
    if vim.t.zoom_restore then
        vim.cmd(vim.t.zoom_restore)
        vim.t.zoom_restore = nil
    elseif vim.fn.winnr("$") > 1 then
        vim.t.zoom_restore = vim.fn.winrestcmd()
        vim.cmd("wincmd | | wincmd _")
    end
end, { silent = true, desc = "Zoom / restore (放大窗口 / 恢复布局)" })

-- Ctrl 切换 Neovim 窗口，Alt 留给终端；终端分屏内也能直接 Ctrl-h/j/k 切走（Ctrl-l 留给终端清屏）。
map("n", "<C-h>", "<C-w>h", { silent = true, desc = "Window left (左侧窗口)" })
map("n", "<C-j>", "<C-w>j", { silent = true, desc = "Window down (下方窗口)" })
map("n", "<C-k>", "<C-w>k", { silent = true, desc = "Window up (上方窗口)" })
map("n", "<C-l>", "<C-w>l", { silent = true, desc = "Window right (右侧窗口)" })
map("t", "<C-h>", "<C-\\><C-n><C-w>h", { silent = true, desc = "Window left (左侧窗口)" })
map("t", "<C-j>", "<C-\\><C-n><C-w>j", { silent = true, desc = "Window down (下方窗口)" })
map("t", "<C-k>", "<C-\\><C-n><C-w>k", { silent = true, desc = "Window up (上方窗口)" })

-- 调整窗口大小：分隔线朝按键方向移动，与光标在哪个窗口无关。
-- 不用 Ctrl+方向键：macOS 用它切换桌面 / 全屏 App，nvim 收不到。
local function move_split(dir)
    return function()
        local horizontal = dir == "h" or dir == "l"
        local has_next = vim.fn.winnr(horizontal and "l" or "j") ~= vim.fn.winnr()
        local grow = (dir == "l" or dir == "j") == has_next
        local step = horizontal and 5 or 3
        vim.cmd((horizontal and "vertical " or "") .. "resize " .. (grow and "+" or "-") .. step)
    end
end
map("n", "<leader>sH", move_split("h"), { desc = "Move split left (分隔线左移)" })
map("n", "<leader>sL", move_split("l"), { desc = "Move split right (分隔线右移)" })
map("n", "<leader>sK", move_split("k"), { desc = "Move split up (分隔线上移)" })
map("n", "<leader>sJ", move_split("j"), { desc = "Move split down (分隔线下移)" })

-- 缓冲区。无标签栏时最高频的是在「当前文件 ⇄ 上一个文件」间乒乓切换（绑在普通模式闲置的退格键 <BS> 和 <leader>bb）。
map("n", "<leader><leader>", pick("buffers"), { desc = "Switch buffer (切换已打开的文件)" })
map("n", "<BS>", "<cmd>e #<CR>", { silent = true, desc = "Alternate buffer (切换交替文件)" })
map("n", "<leader>bb", "<cmd>e #<CR>", { silent = true, desc = "Alternate buffer (切换交替文件)" })
map("n", "[b", "<cmd>bprevious<CR>", { silent = true, desc = "Previous buffer (上一个缓冲区)" })
map("n", "]b", "<cmd>bnext<CR>", { silent = true, desc = "Next buffer (下一个缓冲区)" })

-- 关闭文件但保留分屏：显示它的窗口先换成别的文件。未保存时询问保存、放弃或取消。
local function bufdelete(buf)
    buf = buf or vim.api.nvim_get_current_buf()
    if vim.bo[buf].modified then
        local name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":t")
        local choice = vim.fn.confirm(
            ("保存对 %s 的修改？"):format(name ~= "" and name or "[No Name]"),
            "&Yes\n&No\n&Cancel"
        )
        if choice == 1 then
            vim.api.nvim_buf_call(buf, vim.cmd.write)
        elseif choice ~= 2 then
            return
        end
    end
    for _, win in ipairs(vim.fn.win_findbuf(buf)) do
        vim.api.nvim_win_call(win, function()
            local alt = vim.fn.bufnr("#")
            if alt > 0 and alt ~= buf and vim.bo[alt].buflisted then
                vim.cmd.buffer(alt)
                return
            end
            for _, other in ipairs(vim.api.nvim_list_bufs()) do
                if other ~= buf and vim.bo[other].buflisted then
                    vim.cmd.buffer(other)
                    return
                end
            end
            vim.cmd.enew()
        end)
    end
    if vim.api.nvim_buf_is_valid(buf) then
        pcall(vim.api.nvim_buf_delete, buf, { force = true })
    end
end
map("n", "<leader>bd", bufdelete, { silent = true, desc = "Delete buffer, keep split (关闭缓冲区)" })
map("n", "<leader>bo", function()
    local current = vim.api.nvim_get_current_buf()
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if buf ~= current and vim.bo[buf].buflisted then
            bufdelete(buf)
        end
    end
end, { silent = true, desc = "Delete other buffers (关闭其他缓冲区)" })

-- 标签页 / 工作区
map("n", "<leader>tn", "<cmd>tabnew<CR>", { silent = true, desc = "New tab (新建工作区)" })
map("n", "<leader>tc", "<cmd>tabclose<CR>", { silent = true, desc = "Close tab (关闭工作区)" })
map("n", "]t", "<cmd>tabnext<CR>", { silent = true, desc = "Next tab (下一个标签页)" })
map("n", "[t", "<cmd>tabprevious<CR>", { silent = true, desc = "Previous tab (上一个标签页)" })
map("n", "<leader>to", "<cmd>tabonly<CR>", { silent = true, desc = "Only this tab (关闭其他工作区)" })
map("n", "<leader>tt", ws.pick_workspace, { desc = "Switch workspace (切换工作区)" })

-- 会话（Doom 的 SPC q l / L / s / S）：退出时自动保存，启动页按 s 或 <leader>tl 恢复。
map("n", "<leader>tl", function()
    ws.load_session()
end, { desc = "Reload last session (恢复上次会话)" })
map("n", "<leader>tL", ws.pick_session, { desc = "Load session (选一个会话恢复)" })
map("n", "<leader>ts", function()
    if ws.save_session() then
        vim.notify("会话已保存")
    end
end, { desc = "Save session (保存会话)" })
map("n", "<leader>tS", ws.save_session_as, { desc = "Save session as (会话另存为)" })

-- 项目（Doom 的 SPC p）：从文件往上有 .git 的目录，或 ~/Nexus 下的子目录；打开过的自动记住。
map("n", "<leader>pp", function()
    ws.pick_project()
end, { desc = "Switch project (切换项目)" })
map("n", "<leader>pf", ws.in_project("files"), { desc = "Find file in project (项目内找文件)" })
map("n", "<leader>pF", function()
    ws.pick_project(function(dir)
        pick("files", { cwd = dir })()
    end, "Find file in project")
end, { desc = "Find file in other project (在别的项目里找文件)" })
map("n", "<leader>pr", ws.in_project("oldfiles"), { desc = "Recent project files (项目内最近文件)" })
map(
    "n",
    "<leader>pt",
    ws.in_project("grep", { search = [[\b(TODO|FIXME|HACK|XXX|NOTE)\b]], no_esc = true }),
    { desc = "Project TODOs (项目里的 TODO)" }
)
map("n", "<leader>pa", ws.add_project, { desc = "Add project (添加项目)" })
map("n", "<leader>pd", ws.forget_project, { desc = "Remove project (移除项目)" })
map("n", "<leader>pk", function()
    local root = ws.current_root()
    if not root then
        vim.notify("当前文件不在任何项目里", vim.log.levels.WARN)
        return
    end
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if vim.bo[buf].buflisted and vim.startswith(vim.api.nvim_buf_get_name(buf), root .. "/") then
            bufdelete(buf)
        end
    end
end, { desc = "Kill project buffers (关闭项目内的文件)" })
map("n", "<leader>/", ws.in_project("live_grep"), { desc = "Search project (项目内搜索)" })
map("x", "<leader>/", ws.in_project("grep_visual"), { desc = "Search selection in project (项目内搜选区)" })
map("n", "<leader>,", pick("buffers", { cwd_only = true }), { desc = "Workspace buffers (本工作区的文件)" })

-- 搜索、替换与可编辑 Quickfix
map("n", "<leader>ff", pick("files"), { desc = "Find files (查找文件)" })
map("n", "<leader>fg", pick("live_grep"), { desc = "Live grep (全文搜索)" })
map("x", "<leader>fg", pick("grep_visual"), { desc = "Grep selection (搜索选中文字)" })
map("n", "<leader>fb", pick("buffers"), { desc = "Buffers (切换缓冲区)" })
map("n", "<leader>fr", pick("oldfiles"), { desc = "Recent files (最近文件)" })
map("n", "<leader>fh", pick("help_tags"), { desc = "Help tags (查找帮助文档)" })
map("n", "<leader>fk", pick("keymaps"), { desc = "Keymaps (查找快捷键)" })
map("n", "<leader>fc", pick("commands"), { desc = "Commands (查找命令)" })
map("n", "<leader>fw", pick("grep_cword"), { desc = "Grep word under cursor (搜索光标下的单词)" })
map("x", "<leader>fw", pick("grep_visual"), { desc = "Grep selection (搜索选中文字)" })
map("n", "<leader>fl", pick("resume"), { desc = "Resume last search (恢复上次搜索)" })
map("n", "<leader>fz", pick("zoxide"), { desc = "Zoxide dirs (查找常用目录)" })
map("n", "<leader>fq", function()
    require("quicker").toggle()
end, { desc = "Toggle quickfix (开关可编辑列表)" })
map("n", "<leader>fR", function()
    require("grug-far").open({})
end, { desc = "Search & replace (批量搜索替换)" })
map("x", "<leader>fR", function()
    require("grug-far").with_visual_selection({})
end, { desc = "Replace selection (批量替换选中内容)" })

-- 通知历史与消息历史成对排在 <leader>n / <leader>N。
map("n", "<leader>n", "<cmd>Notifications<CR>", { silent = true, desc = "Notification history (通知历史)" })
map("n", "<leader>N", "<cmd>messages<CR>", { silent = true, desc = "Message history (消息历史)" })

-- 只列出当前文件专属的按键：挂上语言服务后才有的 gd、K、<leader>lo/.lp，REPL 的 <leader>r*，oil 或 quickfix 的专属键等。
map("n", "<leader>?", function()
    require("which-key").show({ global = false })
end, { desc = "Buffer keymaps (当前文件的专属按键)" })

-- 撤销历史树：能回到任意一次修改，包括被新修改"分叉"掉的那些；再按一次或树内按 q 关闭。
map("n", "<leader>u", function()
    vim.cmd.packadd("nvim.undotree")
    require("undotree").open()
end, { desc = "Undo tree (撤销历史)" })

vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("ConfigUndotree", { clear = true }),
    pattern = "nvim-undotree",
    callback = function(event)
        map("n", "q", "<cmd>close<CR>", { buffer = event.buf, silent = true, desc = "Close undo tree (关闭撤销树)" })
    end,
})

-- 诊断快速跳转：]d / [d（原生内置）跳任意诊断；]e / [e 只跳 Error，改强类型编译错误时不被 Warning 拦住。
map("n", "]e", function()
    vim.diagnostic.jump({ count = 1, severity = vim.diagnostic.severity.ERROR })
end, { desc = "Next error (下一个错误)" })
map("n", "[e", function()
    vim.diagnostic.jump({ count = -1, severity = vim.diagnostic.severity.ERROR })
end, { desc = "Previous error (上一个错误)" })

--------------------------------------------------------------------------------
-- 多光标（multicursor.nvim）：
--   Ctrl-n 快速选中下一个同词并加光标；<leader>m* 提供整套上下加光标、全匹配、对齐、按行拆光标。
--   只有存在多个光标时才激活独立按键层（左右方向键切主光标、Ctrl-s 跳过、Esc 退出多光标），平时零干扰；
--   激活时右上角的状态胶囊会实时亮起「N cursors」。
--------------------------------------------------------------------------------
local function refresh_capsule()
    local ok, incline = pcall(require, "incline")
    if ok then
        vim.schedule(incline.refresh)
    end
end

local function mc_do(fn)
    return function()
        fn(require("multicursor-nvim"))
        refresh_capsule()
    end
end

map({ "n", "x" }, "<C-n>", mc_do(function(mc)
    mc.matchAddCursor(1)
end), { desc = "Add cursor at next match (下一个匹配处加光标)" })
map({ "n", "x" }, "<leader>mn", mc_do(function(mc)
    mc.matchAddCursor(1)
end), { desc = "Match next, add cursor (下一个匹配加光标)" })
map({ "n", "x" }, "<leader>mN", mc_do(function(mc)
    mc.matchAddCursor(-1)
end), { desc = "Match prev, add cursor (上一个匹配加光标)" })
map({ "n", "x" }, "<leader>ms", mc_do(function(mc)
    mc.matchSkipCursor(1)
end), { desc = "Skip match, find next (跳过当前匹配)" })
map({ "n", "x" }, "<leader>ma", mc_do(function(mc)
    mc.matchAllAddCursors()
end), { desc = "Add cursors to all matches (所有匹配处加光标)" })
map({ "n", "x" }, "<leader>mj", mc_do(function(mc)
    mc.lineAddCursor(1)
end), { desc = "Add cursor below (下方一行加光标)" })
map({ "n", "x" }, "<leader>mk", mc_do(function(mc)
    mc.lineAddCursor(-1)
end), { desc = "Add cursor above (上方一行加光标)" })
map("x", "<leader>mv", mc_do(function(mc)
    mc.visualToCursors()
end), { desc = "Split selection to cursors (选区每行拆成光标)" })
map("n", "<leader>mA", mc_do(function(mc)
    mc.alignCursors()
end), { desc = "Align cursors (对齐各光标列)" })
map("n", "<leader>mr", mc_do(function(mc)
    mc.restoreCursors()
end), { desc = "Restore cursors (恢复上次多光标)" })

require("config.plugins").later(function()
    local mc = require("multicursor-nvim")
    mc.setup()
    mc.addKeymapLayer(function(layerSet)
        layerSet({ "n", "x" }, "<Left>", mc.prevCursor)
        layerSet({ "n", "x" }, "<Right>", mc.nextCursor)
        layerSet({ "n", "x" }, "<C-s>", function()
            mc.matchSkipCursor(1)
            refresh_capsule()
        end)
        layerSet({ "n", "x" }, "<C-x>", function()
            mc.deleteCursor()
            refresh_capsule()
        end)
        layerSet({ "n", "x" }, "<Esc>", function()
            if not mc.cursorsEnabled() then
                mc.enableCursors()
            else
                mc.clearCursors()
            end
            refresh_capsule()
        end)
    end)
end)

--------------------------------------------------------------------------------
-- Git 修改块与面板
--------------------------------------------------------------------------------
local function gs(method, ...)
    local args = { ... }
    return function()
        require("gitsigns")[method](unpack(args))
    end
end
local function hunk(key, direction)
    return function()
        if vim.wo.diff then
            vim.cmd.normal({ key, bang = true })
        else
            require("gitsigns").nav_hunk(direction)
        end
    end
end
map("n", "]c", hunk("]c", "next"), { desc = "Git: next hunk (下一个修改块)" })
map("n", "[c", hunk("[c", "prev"), { desc = "Git: previous hunk (上一个修改块)" })
map("n", "<leader>gp", gs("preview_hunk"), { desc = "Preview hunk (预览修改块)" })
map("n", "<leader>gi", gs("preview_hunk_inline"), { desc = "Preview hunk inline (就地预览修改块)" })
map("n", "<leader>gs", gs("stage_hunk"), { desc = "Stage hunk (暂存修改块)" })
map("n", "<leader>gr", gs("reset_hunk"), { desc = "Reset hunk (还原修改块)" })
map("x", "<leader>gs", function()
    require("gitsigns").stage_hunk({ vim.fn.line("."), vim.fn.line("v") })
end, { desc = "Stage selected lines (暂存选中行)" })
map("x", "<leader>gr", function()
    require("gitsigns").reset_hunk({ vim.fn.line("."), vim.fn.line("v") })
end, { desc = "Reset selected lines (还原选中行)" })
map("n", "<leader>gS", gs("stage_buffer"), { desc = "Stage buffer (暂存整个文件)" })
map("n", "<leader>gB", gs("blame"), { desc = "Blame file (查看整个文件归属)" })
map("n", "<leader>gb", gs("blame_line"), { desc = "Blame line (查看行归属)" })
map("n", "<leader>gt", gs("toggle_current_line_blame"), { desc = "Toggle line blame (开关行尾作者)" })
map("n", "<leader>gd", gs("diffthis"), { desc = "Diff this (查看文件差异)" })
map("n", "<leader>gU", gs("reset_buffer_index"), { desc = "Unstage file (取消暂存整个文件)" })
map("n", "<leader>gR", function()
    local name = vim.fn.expand("%:t")
    if vim.fn.confirm(("丢掉 %s 里全部没暂存的改动？"):format(name), "&Yes\n&No", 2) == 1 then
        require("gitsigns").reset_buffer()
    end
end, { desc = "Revert file (还原整个文件)" })

local function neogit(popup)
    return function()
        tools.fzf() -- Neogit 选分支、选提交时用 FZF-Lua，先按本配置的外观初始化。
        require("neogit").open({ popup, cwd = vim.fs.root(0, ".git") or vim.uv.cwd() })
    end
end
map("n", "<leader>gg", neogit(), { desc = "Neogit status (Git 面板)" })
map("n", "<leader>gc", neogit("commit"), { desc = "Commit (提交)" })
map("n", "<leader>gl", neogit("log"), { desc = "Log (提交历史)" })
map("n", "<leader>gF", neogit("fetch"), { desc = "Fetch (拉取远端)" })
map("n", "<leader>gL", "<cmd>NeogitLogCurrent<CR>", { silent = true, desc = "File log (这个文件的提交历史)" })
map("n", "<leader>gD", function()
    if require("diffview.lib").get_current_view() then
        vim.cmd.DiffviewClose()
    else
        vim.cmd.DiffviewOpen()
    end
end, { desc = "Diff view, all changes (并排查看全部改动)" })
map("n", "<leader>gT", "<cmd>DiffviewFileHistory %<CR>", { silent = true, desc = "File history (文件时间机器)" })
map({ "o", "x" }, "ih", gs("select_hunk"), { desc = "Git hunk (修改块)" })

--------------------------------------------------------------------------------
-- Flash 跳转与结构拆合（TreeSJ）
--------------------------------------------------------------------------------
map({ "n", "x", "o" }, "s", function()
    require("flash").jump()
end, { desc = "Flash jump (字符跳转)" })
map({ "n", "o" }, "S", function()
    require("flash").treesitter()
end, { desc = "Flash treesitter (语法结构选择)" })
map("x", "R", function()
    require("flash").treesitter()
end, { desc = "Flash treesitter (语法结构选择)" })
map("c", "<C-s>", function()
    require("flash").toggle()
end, { desc = "Toggle Flash in search (开关搜索跳转字母)" })

-- 单行 ⇄ 多行语法结构一键拆开或合并（如参数列表、结构体、记录、数组）。
map("n", "gS", function()
    require("treesj").toggle()
end, { desc = "Split / join block (单行与多行语法拆合)" })

-- 语义递增 / 递减（dial.nvim）：数字、十六进制、日期、版本号、true/false、&&/||、Some/None、Ok/Err、复选框；
-- 可视模式按 g<C-a> / g<C-x> 可对多行生成阶梯递增序列。
local function dial(dir, mode)
    return function()
        require("dial.map").manipulate(dir, mode)
    end
end
map("n", "<C-a>", dial("increment", "normal"), { desc = "Increment / toggle (递增或翻转语义值)" })
map("n", "<C-x>", dial("decrement", "normal"), { desc = "Decrement / toggle (递减或翻转语义值)" })
map("n", "g<C-a>", dial("increment", "gnormal"), { desc = "Increment sequence (递增)" })
map("n", "g<C-x>", dial("decrement", "gnormal"), { desc = "Decrement sequence (递减)" })
map("x", "<C-a>", dial("increment", "visual"), { desc = "Increment selection (选区递增或翻转)" })
map("x", "<C-x>", dial("decrement", "visual"), { desc = "Decrement selection (选区递减或翻转)" })
map("x", "g<C-a>", dial("increment", "gvisual"), { desc = "Increment sequence (选区阶梯递增)" })
map("x", "g<C-x>", dial("decrement", "gvisual"), { desc = "Decrement sequence (选区阶梯递减)" })

--------------------------------------------------------------------------------
-- 编辑手感与剪贴板防污染
--------------------------------------------------------------------------------
-- 折行的文件（markdown、typst…）里 j / k 按屏幕上看到的行走；带数字（5j）时仍按真实行走。
map({ "n", "x" }, "j", "v:count == 0 ? 'gj' : 'j'", { expr = true, desc = "Down by display line (按屏幕行下移)" })
map({ "n", "x" }, "k", "v:count == 0 ? 'gk' : 'k'", { expr = true, desc = "Up by display line (按屏幕行上移)" })

-- 搜索结果居中并展开折叠。
map("n", "n", "nzzzv", { desc = "Next match, centered (下一个搜索结果)" })
map("n", "N", "Nzzzv", { desc = "Previous match, centered (上一个搜索结果)" })

-- 缩进后保留选区
map("x", "<", "<gv", { desc = "Indent left (减少缩进)" })
map("x", ">", ">gv", { desc = "Indent right (增加缩进)" })

-- 开了 unnamedplus 后防止污染系统剪贴板：单字符 x 删除、可视模式 p 覆盖粘贴都不冲掉刚复制的内容。
-- 可视模式用原生大写 P 实现无污染粘贴（避免 "_dP 在选中到行尾最后一个字符时光标左退一格的错位问题）；需要顺手把被替换文本换进剪贴板时按大写 P。
map("n", "x", [["_x]], { desc = "Delete char, keep register (删字符不污染剪贴板)" })
map("x", "p", "P", { desc = "Paste, keep register (覆盖粘贴不污染剪贴板)" })
map("x", "P", "p", { desc = "Paste, swap register (覆盖粘贴并替换剪贴板)" })

-- 上下移动选区，并重新缩进。到了文件顶 / 底就不动，不报 E16。
map("x", "J", ":<C-u>silent! '<,'>move '>+1<CR>gv=gv", { silent = true, desc = "Move selection down (下移选区)" })
map("x", "K", ":<C-u>silent! '<,'>move '<-2<CR>gv=gv", { silent = true, desc = "Move selection up (上移选区)" })

--------------------------------------------------------------------------------
-- 语法树文本对象、跳转与参数交换
--------------------------------------------------------------------------------
local objects = {
    { "f", "function", "Function (函数)" },
    { "c", "class", "Class / struct (类 / 结构体)" },
    { "a", "parameter", "Argument (参数)" },
    { "l", "loop", "Loop (循环)" },
    { "i", "conditional", "Conditional (条件语句)" },
}
for _, obj in ipairs(objects) do
    local key, name, desc = obj[1], obj[2], obj[3]
    map({ "x", "o" }, "a" .. key, function()
        require("nvim-treesitter-textobjects.select").select_textobject("@" .. name .. ".outer", "textobjects")
    end, { desc = "Around " .. desc })
    map({ "x", "o" }, "i" .. key, function()
        require("nvim-treesitter-textobjects.select").select_textobject("@" .. name .. ".inner", "textobjects")
    end, { desc = "Inside " .. desc })
end

-- 在函数、类和参数之间跳转；]c / [c 已用于 Git 修改块，所以类用 k。
local function jump(lhs, fn, query, desc)
    map({ "n", "x", "o" }, lhs, function()
        require("nvim-treesitter-textobjects.move")[fn](query, "textobjects")
    end, { desc = desc })
end
jump("]f", "goto_next_start", "@function.outer", "Next function start (下一个函数开头)")
jump("[f", "goto_previous_start", "@function.outer", "Previous function start (上一个函数开头)")
jump("]F", "goto_next_end", "@function.outer", "Next function end (下一个函数结尾)")
jump("[F", "goto_previous_end", "@function.outer", "Previous function end (上一个函数结尾)")
jump("]k", "goto_next_start", "@class.outer", "Next class start (下一个类开头)")
jump("[k", "goto_previous_start", "@class.outer", "Previous class start (上一个类开头)")
jump("]K", "goto_next_end", "@class.outer", "Next class end (下一个类结尾)")
jump("[K", "goto_previous_end", "@class.outer", "Previous class end (上一个类结尾)")
jump("]a", "goto_next_start", "@parameter.inner", "Next argument (下一个参数)")
jump("[a", "goto_previous_start", "@parameter.inner", "Previous argument (上一个参数)")

-- 与相邻参数交换位置，光标跟着走。
map("n", "<leader>an", function()
    require("nvim-treesitter-textobjects.swap").swap_next("@parameter.inner")
end, { desc = "Swap with next argument (与下一个参数交换)" })
map("n", "<leader>ap", function()
    require("nvim-treesitter-textobjects.swap").swap_previous("@parameter.inner")
end, { desc = "Swap with previous argument (与上一个参数交换)" })

--------------------------------------------------------------------------------
-- 自定义命令
--------------------------------------------------------------------------------

-- :Z 关键词：通过 zoxide 切换目录。
vim.api.nvim_create_user_command("Z", function(opts)
    if vim.fn.executable("zoxide") == 0 then
        vim.notify("未找到 zoxide", vim.log.levels.ERROR)
        return
    end
    local result = vim.fn.system(vim.list_extend({ "zoxide", "query" }, opts.fargs))
    local dir = vim.trim(result)
    if vim.v.shell_error ~= 0 or dir == "" then
        vim.notify("zoxide：未找到目录", vim.log.levels.ERROR)
        return
    end
    vim.cmd.tcd(vim.fn.fnameescape(dir))
    vim.notify("目录：" .. vim.fn.getcwd())
end, { nargs = "+", desc = "tcd via zoxide (通过 zoxide 切换当前工作区目录)" })

-- 手动安装常用解析器，避免启动时等待。
vim.api.nvim_create_user_command("TSInstallDefaults", function()
    require("nvim-treesitter").install(require("config.code").languages, { summary = true })
end, { desc = "Install default parsers (安装常用语法解析器)" })
