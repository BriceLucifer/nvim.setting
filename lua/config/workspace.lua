-- 项目、工作区、会话：对应 Doom Emacs 的 projectile、workspaces 和会话的保存 / 恢复。
--   项目：从文件往上找到 .git（或 .projectile、.hg、.jj）的目录；SEARCH_PATH 下的每个子目录也算。
--         打开过文件的项目自动记进列表，最近用过的排在前面。
--   工作区：一个标签页就是一个工作区，用 :tcd 绑定到一个项目目录，名字就是目录名。
--           Neogit、diffview 打开的标签页是临时的，不算工作区。
--   会话：退出时自动保存全部工作区（标签页、各自的目录、分屏、打开的文件），下次一键恢复。
-- 快捷键在 keymaps.lua；启动页的 Open project、Reload last session 也调用这里。
local M = {}
local api = vim.api
local tools = require("config.tools")

-- 这些目录下的每个子目录都算项目，没打开过也会出现在列表里（相当于 Doom 的 projectile-project-search-path）。
local SEARCH_PATH = { "~/Nexus" }
-- 项目根目录的标记：从文件往上找，最近的、含有其中任意一个的目录就是根（嵌套一层表示同等优先）。
local MARKERS = { { ".git", ".projectile", ".hg", ".jj" } }

local state_dir = vim.fn.stdpath("state")
local projects_file = state_dir .. "/projects.json"
local session_dir = state_dir .. "/sessions"

local group = api.nvim_create_augroup("ConfigWorkspace", { clear = true })

-- 绝对路径，展开 ~，去掉结尾的 /。
local function normalize(dir)
    local full = vim.fn.fnamemodify(vim.fs.normalize(dir), ":p")
    return (vim.fs.normalize(full):gsub("(.)/$", "%1"))
end

local function pretty(dir)
    return vim.fn.fnamemodify(dir, ":~")
end

-- 一个简单的 FZF-Lua 列表：选中一项后调用 on_select(这一行的文字)。
local function choose(entries, title, on_select)
    tools.fzf().fzf_exec(entries, {
        winopts = { title = " " .. title .. " ", height = 0.5, width = 0.6, row = 0.4 },
        actions = {
            ["enter"] = function(selected)
                if selected[1] then
                    -- 等搜索窗口完全关掉再动作，接下来可能还要再开一个搜索。
                    vim.schedule(function()
                        on_select(selected[1])
                    end)
                end
            end,
        },
    })
end

--------------------------------------------------------------------------------
-- 项目
--------------------------------------------------------------------------------
local known -- 记住的项目，最近用过的在前；第一次用到时从文件读。
local function known_projects()
    if not known then
        local ok, list = pcall(function()
            return vim.json.decode(table.concat(vim.fn.readfile(projects_file), "\n"))
        end)
        known = ok and type(list) == "table" and list or {}
    end
    return known
end

local function save_known()
    vim.fn.mkdir(state_dir, "p")
    vim.fn.writefile({ vim.json.encode(known) }, projects_file)
end

-- 记住一个项目，并挪到列表最前面。
function M.remember(dir)
    dir = normalize(dir)
    local list = known_projects()
    if list[1] == dir then
        return
    end
    for i = #list, 1, -1 do
        if list[i] == dir then
            table.remove(list, i)
        end
    end
    table.insert(list, 1, dir)
    save_known()
end

function M.forget(dir)
    local list = known_projects()
    for i = #list, 1, -1 do
        if list[i] == dir then
            table.remove(list, i)
        end
    end
    save_known()
end

-- SEARCH_PATH 下的子目录（不含隐藏目录），按名字排序。
-- 平时查文件根时复用会话级缓存，避免每次切缓冲区都扫磁盘；打开项目选择器时传 refresh=true 现扫。
local searched_cache
local function searched(refresh)
    if searched_cache and not refresh then
        return searched_cache
    end
    local dirs = {}
    for _, base in ipairs(SEARCH_PATH) do
        base = normalize(base)
        if vim.fn.isdirectory(base) == 1 then
            for name, kind in vim.fs.dir(base) do
                if kind == "directory" and name:sub(1, 1) ~= "." then
                    dirs[#dirs + 1] = base .. "/" .. name
                end
            end
        end
    end
    table.sort(dirs)
    searched_cache = dirs
    return dirs
end

-- 全部项目：记住的（最近用过的在前），再加上 SEARCH_PATH 下还没打开过的。已经不存在的目录跳过。
function M.projects()
    local list, seen = {}, {}
    for _, source in ipairs({ known_projects(), searched(true) }) do
        for _, dir in ipairs(source) do
            if not seen[dir] and vim.fn.isdirectory(dir) == 1 then
                seen[dir] = true
                list[#list + 1] = dir
            end
        end
    end
    return list
end

-- path（文件或目录）所在项目的根目录；不在任何项目里时返回 nil。
-- 标记找到的根，和列表里包含这个路径的项目，取更深的那个：子目录里单独的仓库算单独的项目。
function M.root(path)
    path = normalize(path)
    local root = vim.fs.root(path, MARKERS)
    for _, source in ipairs({ known_projects(), searched() }) do
        for _, dir in ipairs(source) do
            if (path == dir or vim.startswith(path, dir .. "/")) and (not root or #dir > #root) then
                root = dir
            end
        end
    end
    return root
end

-- 缓冲区级的项目根缓存，免得每次切窗口、切缓冲区都重新往上查文件系统。
local function buf_root(buf)
    local cached = vim.b[buf].project_root
    if cached ~= nil then
        return cached or nil
    end
    local name = api.nvim_buf_get_name(buf)
    if vim.bo[buf].buftype ~= "" or name == "" then
        return nil
    end
    local root = M.root(name)
    vim.b[buf].project_root = root or false
    return root
end

api.nvim_create_autocmd("BufFilePost", {
    group = group,
    callback = function(event)
        vim.b[event.buf].project_root = nil
    end,
})

-- 当前文件所在的项目；oil 里按它显示的目录算；没有文件（启动页、Git 面板）时按工作目录算。
function M.current_root()
    local buf = api.nvim_get_current_buf()
    if vim.bo[buf].filetype == "oil" then
        return M.root(require("oil").get_current_dir(buf) or vim.uv.cwd())
    elseif vim.bo[buf].buftype == "" and api.nvim_buf_get_name(buf) ~= "" then
        return buf_root(buf)
    end
    return M.root(vim.uv.cwd())
end

-- 返回一个「在当前项目里打开某个搜索」的函数；不在项目里时就在工作目录里搜。
function M.in_project(picker, opts)
    return function()
        local root = M.current_root() or vim.uv.cwd()
        tools.pick(picker, vim.tbl_extend("force", opts or {}, { cwd = root }))()
    end
end

-- 打开文件时，把它所在的项目记进列表（Doom 的 projectile 也是这样自动记的）。
api.nvim_create_autocmd("BufEnter", {
    group = group,
    callback = function(event)
        local root = buf_root(event.buf)
        if root then
            M.remember(root)
        end
    end,
})

--------------------------------------------------------------------------------
-- 工作区（标签页）
--------------------------------------------------------------------------------
-- Neogit、diffview 自己开的临时标签页。
local function is_tool_tab(tab)
    for _, win in ipairs(api.nvim_tabpage_list_wins(tab)) do
        local buf = api.nvim_win_get_buf(win)
        local ft = vim.bo[buf].filetype
        if ft:find("^Neogit") or ft:find("^Diffview") or api.nvim_buf_get_name(buf):find("^diffview://") then
            return true
        end
    end
    return false
end

-- 标签页的目录：设过 :tcd 的是它自己的，否则是全局的。
local function tab_dir(tab)
    return vim.fn.getcwd(-1, api.nvim_tabpage_get_number(tab))
end

-- 空的标签页：只有启动页，或者没名字、没改过的空缓冲区。
local function is_empty_tab(tab)
    for _, win in ipairs(api.nvim_tabpage_list_wins(tab)) do
        if api.nvim_win_get_config(win).relative == "" then
            local buf = api.nvim_win_get_buf(win)
            local blank = api.nvim_buf_get_name(buf) == "" and not vim.bo[buf].modified
            if not (blank or vim.bo[buf].filetype == "dashboard") then
                return false
            end
        end
    end
    return true
end

-- 切换到项目（Doom 的 SPC p p）：已经有工作区开着它，就切过去；
-- 否则新开一个工作区（当前标签页是空的就直接用），目录设成项目根目录，然后找文件。
function M.switch(dir)
    local current = api.nvim_get_current_tabpage()
    for _, tab in ipairs(api.nvim_list_tabpages()) do
        if not is_tool_tab(tab) and tab_dir(tab) == dir then
            if tab == current then
                tools.pick("files", { cwd = dir })()
            else
                api.nvim_set_current_tabpage(tab)
            end
            return
        end
    end
    if not is_empty_tab(current) then
        vim.cmd.tabnew()
    end
    vim.cmd.tcd(vim.fn.fnameescape(dir))
    M.remember(dir)
    tools.pick("files", { cwd = dir })()
end

-- 选一个项目；默认动作是切换过去，也可以传别的（比如只在里面找文件）。
function M.pick_project(on_select, title)
    local entries = vim.tbl_map(pretty, M.projects())
    if #entries == 0 then
        vim.notify("还没有项目：打开一个 Git 仓库里的文件，或 <leader>pa 添加", vim.log.levels.WARN)
        return
    end
    choose(entries, title or "Projects", function(entry)
        (on_select or M.switch)(normalize(entry))
    end)
end

function M.add_project()
    local default = pretty(M.current_root() or vim.uv.cwd())
    vim.ui.input({ prompt = "Add project", default = default }, function(input)
        if not input or vim.trim(input) == "" then
            return
        end
        local dir = normalize(vim.trim(input))
        if vim.fn.isdirectory(dir) == 0 then
            vim.notify("目录不存在：" .. input, vim.log.levels.ERROR)
            return
        end
        M.remember(dir)
        vim.notify("已添加项目：" .. pretty(dir))
    end)
end

-- 从列表里移除；SEARCH_PATH 下的目录移除后仍会出现（它们是现找的，不是记下来的）。
function M.forget_project()
    local entries = vim.tbl_map(pretty, known_projects())
    if #entries == 0 then
        vim.notify("项目列表是空的", vim.log.levels.WARN)
        return
    end
    choose(entries, "Remove project", function(entry)
        M.forget(normalize(entry))
        vim.notify("已移除项目：" .. entry)
    end)
end

-- 列出全部工作区，选中后切过去（Doom 的 SPC TAB .）。当前的那个带 *。
function M.pick_workspace()
    local current = api.nvim_get_current_tabpage()
    local entries = {}
    for _, tab in ipairs(api.nvim_list_tabpages()) do
        local dir = tab_dir(tab)
        local name = is_tool_tab(tab) and "Git" or vim.fs.basename(dir)
        entries[#entries + 1] = ("%d%s %s  %s"):format(
            api.nvim_tabpage_get_number(tab),
            tab == current and "*" or " ",
            name,
            pretty(dir)
        )
    end
    choose(entries, "Workspaces", function(entry)
        local nr = tonumber(entry:match("^(%d+)"))
        if nr and nr <= #api.nvim_list_tabpages() then
            vim.cmd.tabnext(nr)
        end
    end)
end

--------------------------------------------------------------------------------
-- 会话
--------------------------------------------------------------------------------
-- 存：标签页和各自的目录、分屏和大小、打开的文件。
-- 不存：空窗口、帮助、终端、折叠（折叠交给 treesitter 重新算）。
vim.o.sessionoptions = "buffers,curdir,tabpages,winsize"

local LAST = "last" -- 退出时自动保存的那一份
local loaded = false -- 这次是否恢复过会话

local function session_path(name)
    return session_dir .. "/" .. name .. ".vim"
end

local function has_files()
    for _, buf in ipairs(api.nvim_list_bufs()) do
        if vim.bo[buf].buflisted and vim.bo[buf].buftype == "" and api.nvim_buf_get_name(buf) ~= "" then
            return true
        end
    end
    return false
end

-- 保存会话；不给名字就存成「上一次」（Doom 的 SPC q s）。没有打开文件时不存，免得盖掉有用的那份。
function M.save_session(name)
    if not has_files() then
        vim.notify("没有打开的文件，不保存会话", vim.log.levels.WARN)
        return false
    end
    vim.fn.mkdir(session_dir, "p")
    vim.cmd.mksession({ vim.fn.fnameescape(session_path(name or LAST)), bang = true })
    return true
end

function M.save_session_as()
    vim.ui.input({ prompt = "Session name" }, function(input)
        -- 名字当文件名用：空白和斜杠换成 -。
        local name = input and vim.trim(input):gsub("[%s/]+", "-")
        if not name or name == "" then
            return
        end
        if M.save_session(name) then
            vim.notify("会话已保存：" .. name)
        end
    end)
end

-- 恢复会话，换掉现在打开的全部标签页、窗口和文件（Doom 的 SPC q l）。有没保存的文件时不动。
function M.load_session(name)
    name = name or LAST
    local file = session_path(name)
    if vim.fn.filereadable(file) == 0 then
        vim.notify(name == LAST and "还没有自动保存过的会话" or ("没有这个会话：" .. name), vim.log.levels.WARN)
        return
    end
    local listed = {}
    for _, buf in ipairs(api.nvim_list_bufs()) do
        if vim.bo[buf].buflisted then
            if vim.bo[buf].modified and vim.bo[buf].buftype == "" then
                vim.notify("有没保存的文件，先保存再恢复会话", vim.log.levels.WARN)
                return
            end
            listed[#listed + 1] = buf
        end
    end
    vim.cmd("silent! tabonly | silent! only")
    for _, buf in ipairs(listed) do
        pcall(api.nvim_buf_delete, buf, { force = true })
    end
    local ok, err = pcall(vim.cmd.source, vim.fn.fnameescape(file))
    if not ok then
        vim.notify("恢复会话时出错：\n" .. err, vim.log.levels.ERROR)
    end
    loaded = true
end

-- 选一个保存过的会话恢复（Doom 的 SPC q L），最近保存的在前。
function M.pick_session()
    local files = vim.fn.glob(session_dir .. "/*.vim", false, true)
    if #files == 0 then
        vim.notify("还没有保存过会话", vim.log.levels.WARN)
        return
    end
    table.sort(files, function(a, b)
        return vim.fn.getftime(a) > vim.fn.getftime(b)
    end)
    local entries = vim.tbl_map(function(file)
        return ("%s  %s"):format(vim.fn.fnamemodify(file, ":t:r"), os.date("%m-%d %H:%M", vim.fn.getftime(file)))
    end, files)
    choose(entries, "Sessions", function(entry)
        M.load_session(entry:match("^(%S+)"))
    end)
end

-- 退出时自动保存（Doom 的 autosave）。带着文件参数打开时不存：nvim 某个文件、git commit 调起的编辑器，
-- 这种临时编辑不该盖掉上次的工作现场。参数全是目录（nvim .）的照常存；这次恢复过会话的也照常存。
local function opened_with_files()
    for _, arg in ipairs(vim.fn.argv()) do
        if vim.fn.isdirectory(arg) == 0 then
            return true
        end
    end
    return false
end
local autosave = not opened_with_files()

api.nvim_create_autocmd("VimLeavePre", {
    group = group,
    callback = function()
        if not (autosave or loaded) or not has_files() then
            return
        end
        -- Neogit、diffview 的临时标签页不存进会话。
        for _, tab in ipairs(api.nvim_list_tabpages()) do
            if #api.nvim_list_tabpages() > 1 and api.nvim_tabpage_is_valid(tab) and is_tool_tab(tab) then
                pcall(vim.cmd, "tabclose " .. api.nvim_tabpage_get_number(tab))
            end
        end
        pcall(M.save_session, LAST)
    end,
})

return M
