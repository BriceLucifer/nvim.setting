-- 公共基础层：全配置共享的图标码位、工具链路径探测与缓冲区工具函数（无副作用，按需引用）。
local M = {}
local api = vim.api
local home = vim.env.HOME

-- Nerd Font 码位单一事实来源：通知卡片、胶囊、行号列、Quickfix、Neogit、启动页共用一套视觉语言。
M.icons = {
    -- 诊断与通知级别
    error = "\u{f057}",
    warn = "\u{f071}",
    info = "\u{f05a}",
    hint = "\u{f0eb}",
    debug = "\u{f188}",
    trace = "\u{f040}",
    -- 折叠与结构
    fold_closed = "\u{f105}",
    fold_open = "\u{f107}",
    -- Git
    branch = "\u{e0a0}",
    git_add = "\u{eadc}",
    git_change = "\u{eade}",
    git_delete = "\u{eadf}",
    -- 状态胶囊与界面
    cap_left = "\u{e0b6}",
    cap_right = "\u{e0b4}",
    folder = "\u{f07b}",
    lock = "\u{f023}",
    record = "\u{f111}",
    cursor = "\u{f245}",
    search = "\u{f002}",
    lsp = "\u{f013}",
    workspace = "\u{f24d}",
}

--------------------------------------------------------------------------------
-- 工具链路径探测（opam / ghcup / 固定路径优先回退 PATH）
--------------------------------------------------------------------------------
local opam_bin_cache
local opam_checked = false

-- 自动定位当前 opam switch 的 bin 目录（会话内缓存，升级或切 switch 后无需硬编码版本号）。
function M.opam_bin()
    if opam_checked then
        return opam_bin_cache
    end
    opam_checked = true
    local cfg = io.open(home .. "/.opam/config")
    if cfg then
        local content = cfg:read("*a") or ""
        cfg:close()
        local switch = content:match('\nswitch:%s*"?([^"%s\n]+)"?') or content:match('^switch:%s*"?([^"%s\n]+)"?')
        if switch then
            local dir = (switch:sub(1, 1) == "/" and switch or (home .. "/.opam/" .. switch)) .. "/bin"
            if vim.fn.isdirectory(dir) == 1 then
                opam_bin_cache = dir
            end
        end
    end
    return opam_bin_cache
end

function M.ghcup_bin()
    local dir = home .. "/.ghcup/bin"
    return vim.fn.isdirectory(dir) == 1 and dir or nil
end

-- 优先直取固定路径（省去扫 PATH），找不到时自动回退到 PATH 里的同名可执行文件。
function M.resolve_bin(preferred, fallback)
    if preferred and vim.fn.executable(preferred) == 1 then
        return preferred
    end
    local exe = fallback and vim.fn.exepath(fallback) or ""
    return exe ~= "" and exe or preferred
end

-- 将存在的目录去重补入 PATH（从 Dock 启动 Neovide 时可找到 opam / ghcup 里的工具）。
function M.prepend_path(dirs)
    for _, dir in ipairs(dirs) do
        if dir and vim.fn.isdirectory(dir) == 1 and not (":" .. vim.env.PATH .. ":"):find(":" .. dir .. ":", 1, true) then
            vim.env.PATH = dir .. ":" .. vim.env.PATH
        end
    end
end

--------------------------------------------------------------------------------
-- 缓冲区工具：关闭文件但保留分屏布局，未保存时询问保存、放弃或取消。
--------------------------------------------------------------------------------
function M.bufdelete(buf)
    buf = buf or api.nvim_get_current_buf()
    if vim.bo[buf].modified then
        local name = vim.fn.fnamemodify(api.nvim_buf_get_name(buf), ":t")
        local choice = vim.fn.confirm(
            ("保存对 %s 的修改？"):format(name ~= "" and name or "[No Name]"),
            "&Yes\n&No\n&Cancel"
        )
        if choice == 1 then
            api.nvim_buf_call(buf, vim.cmd.write)
        elseif choice ~= 2 then
            return
        end
    end
    for _, win in ipairs(vim.fn.win_findbuf(buf)) do
        api.nvim_win_call(win, function()
            local alt = vim.fn.bufnr("#")
            if alt > 0 and alt ~= buf and vim.bo[alt].buflisted then
                vim.cmd.buffer(alt)
                return
            end
            for _, other in ipairs(api.nvim_list_bufs()) do
                if other ~= buf and vim.bo[other].buflisted then
                    vim.cmd.buffer(other)
                    return
                end
            end
            vim.cmd.enew()
        end)
    end
    if api.nvim_buf_is_valid(buf) then
        pcall(api.nvim_buf_delete, buf, { force = true })
    end
end

return M
