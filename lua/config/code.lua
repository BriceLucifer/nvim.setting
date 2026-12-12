-- 代码与编辑增强：Treesitter、文本对象、结构拆合（treesj）、注释增强（ts-comments）、
-- 语义递增（dial）、括号与包围符号、格式化（conform）、行内折行诊断、Markdown 渲染、多光标与补全（blink.cmp）。
-- 语言服务（vim.lsp）见 lsp.lua。
local M = {}

--------------------------------------------------------------------------------
-- Treesitter：常用解析器，运行 :TSInstallDefaults 安装。
-- 解析器只在打开对应文件时加载，多装几个不影响启动速度。
--------------------------------------------------------------------------------
M.languages = {
    -- 常写的语言
    "typst", "c", "cpp", "zig", "rust", "go", "swift", "ocaml", "ocaml_interface", "haskell",
    -- 配置与脚本
    "bash", "fish", "lua", "python", "json", "toml", "yaml", "query", "regex", "vim", "vimdoc",
    -- 文档与 Git
    "markdown", "markdown_inline", "diff", "gitcommit",
    -- 偶尔打开
    "css", "html", "javascript", "tsx", "typescript",
}

local group = vim.api.nvim_create_augroup("ConfigCode", { clear = true })

-- 大文件（日志、压缩过的 JSON 等）：解析整份语法树要好几秒，打开、移动都会卡。
local BIG_FILE = 1024 * 1024
local function is_big(buf)
    local stat = vim.uv.fs_stat(vim.api.nvim_buf_get_name(buf))
    return stat ~= nil and stat.size > BIG_FILE
end

-- 按文件类型启动高亮与缩进；大文件或未安装解析器的文件关闭 treesitter 折叠，避免每行空跑 foldexpr。
vim.api.nvim_create_autocmd("FileType", {
    group = group,
    callback = function(event)
        if is_big(event.buf) then
            vim.opt_local.foldmethod = "manual"
            return
        end
        local lang = vim.treesitter.language.get_lang(vim.bo[event.buf].filetype)
        if lang and pcall(vim.treesitter.start, event.buf, lang) then
            -- C / C++ 保留内置 cindent，其余语言使用 treesitter 缩进。
            if lang ~= "c" and lang ~= "cpp" then
                vim.bo[event.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
            end
        else
            vim.opt_local.foldmethod = "manual"
        end
    end,
})

--------------------------------------------------------------------------------
-- 补全：blink.cmp。打字时自动弹出，默认不选中任何一项，不理它继续打字就不受影响。
--   Ctrl-n / Ctrl-p 选择（选中的文字直接填进去）   Ctrl-y 确认   Ctrl-e 关闭
--   Ctrl-l 手动触发 / 开关文档   Ctrl-b / Ctrl-f 滚动文档   Tab / Shift-Tab 在片段占位间跳
--   Enter 只换行，不会确认补全。
--------------------------------------------------------------------------------
local function setup_completion()
    local selection = { preselect = false, auto_insert = true }
    require("blink.cmp").setup({
        keymap = {
            preset = "default",
            -- macOS 把 Ctrl-Space 留给切换输入法，按键到不了 nvim；同样的动作挪到 Ctrl-l。
            ["<C-space>"] = false,
            ["<C-l>"] = { "show", "show_documentation", "hide_documentation" },
        },
        appearance = { nerd_font_variant = "mono" },
        completion = {
            list = { selection = selection },
            menu = {
                border = "rounded",
                scrollbar = false,
                draw = {
                    columns = { { "kind_icon" }, { "label", "label_description", gap = 1 }, { "kind" } },
                    treesitter = { "lsp" },
                },
            },
            documentation = { auto_show = true, auto_show_delay_ms = 200, window = { border = "rounded" } },
            ghost_text = { enabled = true },
        },
        signature = { enabled = true, window = { border = "rounded" } },
        sources = { default = { "lsp", "path", "snippets", "buffer" } },
        cmdline = {
            keymap = { preset = "cmdline" },
            completion = {
                list = { selection = selection },
                menu = { auto_show = true, draw = { columns = { { "label", "label_description", gap = 1 } } } },
            },
        },
    })
end

-- 编辑增强、格式化、行内诊断、Markdown 渲染、多光标与补全：全部推迟到首屏绘制完成后再初始化。
require("config.plugins").later(function()
    require("nvim-treesitter-textobjects").setup({
        select = { lookahead = true },
        move = { set_jumps = true },
    })

    require("treesj").setup({
        use_default_keymaps = false, -- 只绑我们自己的 gS，不抢 <leader>m / <leader>s。
        max_join_length = 120,
    })

    require("ts-comments").setup({
        lang = {
            ocamlinterface = "(* %s *)",
        },
    })

    local augend = require("dial.augend")
    local function cycle(elements, word)
        return augend.constant.new({ elements = elements, word = word ~= false, cyclic = true })
    end
    require("dial.config").augends:register_group({
        default = {
            augend.integer.alias.decimal_int,
            augend.integer.alias.hex,
            augend.integer.alias.binary,
            augend.date.alias["%Y-%m-%d"],
            augend.date.alias["%Y/%m/%d"],
            augend.semver.alias.semver,
            augend.constant.alias.bool,
            cycle({ "True", "False" }),
            cycle({ "yes", "no" }),
            cycle({ "on", "off" }),
            cycle({ "Some", "None" }),
            cycle({ "Ok", "Err" }),
            cycle({ "and", "or" }),
            cycle({ "&&", "||" }, false),
            cycle({ "==", "!=" }, false),
            cycle({ "===", "!==" }, false),
            cycle({ "- [ ]", "- [x]" }, false),
        },
    })

    local npairs = require("nvim-autopairs")
    npairs.setup({})
    -- OCaml 的类型变量 'a 和 Haskell 的带撇变量 xs' 极常见，在这些语言里禁用单引号自动成对。
    for _, rule in ipairs(npairs.get_rules("'")) do
        rule.not_filetypes =
            vim.list_extend(rule.not_filetypes or {}, { "ocaml", "ocamlinterface", "haskell", "lhaskell" })
    end

    require("nvim-surround").setup({})

    require("conform").setup({
        formatters_by_ft = {
            ocaml = { "ocamlformat" },
            ocamlinterface = { "ocamlformat" },
            haskell = { "fourmolu", "ormolu", stop_after_first = true },
            lua = { "stylua" },
            python = { "ruff_format", "black", stop_after_first = true },
            go = { "gofmt" },
            rust = { "rustfmt" },
            fish = { "fish_indent" },
            sh = { "shfmt" },
            bash = { "shfmt" },
            json = { "jq" },
        },
        formatters = {
            -- 哪怕是没有 .ocamlformat 的单文件练习（如 beginner.ml）也能一键格式化。
            ocamlformat = { prepend_args = { "--enable-outside-detected-project" } },
        },
        default_format_opts = { lsp_format = "fallback" },
    })

    -- 行内诊断：沿用原有的 ● 圆点，多行折行连接线改用圆角 ╰，与全局圆角边框呼应。
    require("tiny-inline-diagnostic").setup({
        preset = "minimal",
        transparent_bg = true,
        signs = {
            left = "",
            right = "",
            diag = "●",
            arrow = "  ",
            up_arrow = "  ",
            vertical = " │",
            vertical_end = " ╰",
        },
        options = {
            show_source = { enabled = true, if_many = true },
            multilines = { enabled = true },
            overflow = { mode = "wrap" },
        },
    })

    -- Markdown 原位排版：去掉默认的整行彩色底条，改用极简几何标记、圆角细线表格与轻衬底代码块。
    require("render-markdown").setup({
        sign = { enabled = false },
        heading = {
            sign = false,
            position = "inline",
            icons = { "◈ ", "◇ ", "▹ ", "· ", "· ", "· " },
            backgrounds = {},
        },
        code = {
            sign = false,
            width = "block",
            left_pad = 1,
            right_pad = 2,
            border = "thin",
        },
        pipe_table = {
            preset = "round",
            cell = "padded",
        },
        bullet = {
            icons = { "•", "◦", "▸", "▹" },
        },
    })

    -- 多光标：只在存在多个光标时激活独立按键层（左右切主光标、Ctrl-s 跳过、Ctrl-x 删除、Esc 退出），平时零干扰。
    local mc = require("multicursor-nvim")
    local refresh_capsule = require("config.capsule").refresh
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

    setup_completion()
end)

return M
