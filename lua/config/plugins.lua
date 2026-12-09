-- 每个插件只做一件事，没有打包型插件；配置在对应的功能模块里。
-- 用 vim.pack.update() 升级，实际版本记录在 nvim-pack-lock.json。
local M = {}
local gh = "https://github.com/"

-- 第一屏就要画出来的：启动时直接加载。
vim.pack.add({
    -- 界面
    { src = gh .. "catppuccin/nvim", name = "catppuccin" }, -- 配色：Catppuccin Mocha。
    gh .. "b0o/incline.nvim", -- 每个窗口右上角的浮动状态胶囊，替代状态栏和标签栏。
    gh .. "nvim-tree/nvim-web-devicons", -- 文件图标。
    gh .. "rachartier/tiny-cmdline.nvim", -- 把命令行挪成屏幕中间的浮窗。
    -- 目录与语法高亮（直接带参数打开目录或文件时第一帧就要用）
    gh .. "stevearc/oil.nvim", -- 像编辑文本一样管理文件。
    gh .. "nvim-treesitter/nvim-treesitter",
}, { confirm = false, load = true })

-- M.later(函数)：把一段初始化推迟到启动完成之后。启动时先把界面画出来，
-- 紧接着（几毫秒内）再做这些事，打开 nvim 的那一下更快，用起来没有区别。
local queue, started = {}, false
function M.later(fn)
    if started then
        fn()
    else
        queue[#queue + 1] = fn
    end
end

vim.api.nvim_create_autocmd("VimEnter", {
    once = true,
    callback = function()
        vim.schedule(function()
            started = true
            for _, fn in ipairs(queue) do
                local ok, err = pcall(fn)
                if not ok then
                    vim.notify("延迟加载出错：\n" .. err, vim.log.levels.ERROR)
                end
            end
        end)
    end,
})

-- 不画第一帧像素的交互、搜索、编辑增强和后台重插件：等界面画出来之后再统一加载，各自的配置也都放在 later 里。
M.later(function()
    vim.pack.add({
        -- 界面交互
        gh .. "karb94/neoscroll.nvim", -- 平滑滚动。
        gh .. "folke/which-key.nvim", -- 按键提示。
        gh .. "Saghen/blink.indent", -- 极速缩进线和当前作用域（比 ibl 快一个数量级）。
        gh .. "rachartier/tiny-inline-diagnostic.nvim", -- 当前行长诊断优雅折行气泡。
        gh .. "MeanderingProgrammer/render-markdown.nvim", -- Markdown 标题、表格、代码块原位美化。
        -- 工具与 Git
        gh .. "ibhagwan/fzf-lua", -- 模糊搜索。
        gh .. "MagicDuck/grug-far.nvim", -- 批量搜索替换。
        gh .. "stevearc/quicker.nvim", -- 可直接编辑保存重构的增强 Quickfix。
        gh .. "folke/flash.nvim", -- 屏幕内跳转。
        { src = gh .. "jake-stewart/multicursor.nvim", version = "1.0" }, -- 独立按键层的多光标编辑。
        gh .. "lewis6991/gitsigns.nvim", -- Git 修改标记。
        gh .. "NeogitOrg/neogit", -- Git 面板，Magit 的操作方式。
        gh .. "sindrets/diffview.nvim", -- 并排看改动和文件历史；Neogit 里看 diff 也用它。
        -- 代码与补全
        { src = gh .. "nvim-treesitter/nvim-treesitter-textobjects", version = "main" }, -- 按语法结构选择、跳转、交换。
        gh .. "Wansmer/treesj", -- 单行 ⇄ 多行语法结构一键拆合。
        gh .. "folke/ts-comments.nvim", -- 多语言注入与块注释增强（直接升级原生 gc）。
        gh .. "monaqa/dial.nvim", -- 增强 Ctrl-a / Ctrl-x（翻转布尔、逻辑符、枚举、日期、复选框）。
        gh .. "windwp/nvim-autopairs", -- 括号和引号自动配对（针对 OCaml / Haskell 单引号做专门调优）。
        gh .. "kylechui/nvim-surround", -- 加 / 改 / 删包围符号。
        gh .. "stevearc/conform.nvim", -- 最小增量补丁写回的外部格式化器，无工具时自动回退 LSP。
        gh .. "rafamadriz/friendly-snippets", -- 多语言常用代码片段库（纯 JSON 数据包，由 blink.cmp 按需读取）。
        { src = gh .. "Saghen/blink.cmp", version = vim.version.range("1.x") }, -- 补全；跟随 1.x 的发布版，自带预编译的匹配器。
    }, { confirm = false, load = true })
end)

return M
