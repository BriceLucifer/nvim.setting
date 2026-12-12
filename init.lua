-- 记录启动起点，启动页用它算启动耗时。
vim.g.config_start = vim.uv.hrtime()
-- 缓存编译后的 Lua 字节码，之后每次启动少读少编译。
vim.loader.enable()

vim.g.mapleader = " "
vim.g.maplocalleader = " "

-- 按顺序加载，顺序有依赖，不要随意调换。
-- 每个模块单独保护：某一个出错（比如插件升级后改了接口）只影响它自己，
-- 其余照常加载，错误在启动后以通知的形式报出来。
local modules = {
    "options", -- 选项和自动命令
    "plugins", -- 插件清单
    "notify", -- 通知卡片；放在界面之前，后面哪个模块出错都能以卡片报出来
    "ui", -- 配色、消息与命令行、输入框、行号列、缩进线、滚动、按键提示
    "capsule", -- 每个窗口右上角的状态胶囊（颜色在 ui 里定义，所以排在它后面）
    "dashboard", -- 启动页
    "terminal", -- 圆角浮窗终端与多语言 REPL 投喂
    "tools", -- 文件管理、搜索、可编辑 Quickfix、批量替换、Git、跳转
    "workspace", -- 项目、工作区、会话
    "lsp", -- 语言服务（原生 vim.lsp）与诊断
    "code", -- 语法高亮、文本对象、编辑增强、多光标与补全
    "keymaps", -- 快捷键和自定义命令
    "neovide", -- 只在 Neovide 里生效
}
for _, name in ipairs(modules) do
    local ok, err = pcall(require, "config." .. name)
    if not ok then
        vim.schedule(function()
            vim.notify("config." .. name .. " 加载失败：\n" .. err, vim.log.levels.ERROR)
        end)
    end
end
