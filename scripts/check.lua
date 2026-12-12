-- 无头启动与健康检查：验证全部模块、延迟加载队列与零弃用警告。
-- 用法：nvim --headless -c "luafile ~/.config/nvim/scripts/check.lua"
local deprecations = {}
local orig_deprecate = vim.deprecate
---@diagnostic disable-next-line: duplicate-set-field
vim.deprecate = function(name, alternative, version, plugin, backtrace)
    deprecations[#deprecations + 1] = ("%s -> %s (%s)"):format(name, tostring(alternative), tostring(version))
    return orig_deprecate(name, alternative, version, plugin, backtrace)
end

local errors = {}
local orig_notify = vim.notify
---@diagnostic disable-next-line: duplicate-set-field
vim.notify = function(msg, level, ...)
    if level == vim.log.levels.ERROR then
        errors[#errors + 1] = tostring(msg)
    end
    return orig_notify(msg, level, ...)
end

-- 记录进入检查脚本时的实际冷启动耗时（不含下面的等待时间）。
local elapsed_ms = vim.g.config_start and ((vim.uv.hrtime() - vim.g.config_start) / 1e6) or 0

-- 等 VimEnter 与 vim.schedule 里的 M.later() 队列跑完。
vim.wait(500, function()
    return false
end)

local expected = {
    "options",
    "plugins",
    "notify",
    "ui",
    "capsule",
    "dashboard",
    "terminal",
    "tools",
    "workspace",
    "lsp",
    "code",
    "keymaps",
    "neovide",
}

local missing = {}
for _, name in ipairs(expected) do
    if not package.loaded["config." .. name] then
        missing[#missing + 1] = name
    end
end

io.write(("startup: %.1f ms | modules: %d/%d\n"):format(elapsed_ms, #expected - #missing, #expected))

if #missing > 0 then
    io.stderr:write("MISSING MODULES: " .. table.concat(missing, ", ") .. "\n")
end
if #errors > 0 then
    io.stderr:write("ERRORS:\n  " .. table.concat(errors, "\n  ") .. "\n")
end
if #deprecations > 0 then
    io.stderr:write("DEPRECATIONS:\n  " .. table.concat(deprecations, "\n  ") .. "\n")
end

if #missing > 0 or #errors > 0 or #deprecations > 0 then
    vim.cmd("cquit 1")
else
    io.write("OK: zero errors, zero deprecations.\n")
    vim.cmd("qa!")
end
