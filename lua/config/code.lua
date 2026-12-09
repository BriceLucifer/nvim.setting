-- 代码：语法高亮、文本对象、结构拆合（treesj）、注释增强（ts-comments）、语义递增（dial）、括号与包围符号、
--       格式化（conform）、行内折行诊断（tiny-inline-diagnostic）、Markdown 原位渲染、补全（blink.cmp）、LSP（原生 vim.lsp）。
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
-- 来源：语言服务、路径、代码片段、当前文件里出现过的词。按 : 时的命令行补全也由它负责。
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

--------------------------------------------------------------------------------
-- LSP：只用 Neovim 原生的 vim.lsp。
-- 启动时是否开启；运行中用 <leader>lt 随时开关（只影响本次会话）。
--------------------------------------------------------------------------------
local enabled = true
local names = {}
local home = vim.env.HOME

-- 自动定位当前 opam switch 的 bin 目录与 ocamllsp，升级或切 switch 后不用手改版本号。
local function find_opam_bin()
    local cfg = io.open(home .. "/.opam/config")
    if cfg then
        local content = cfg:read("*a") or ""
        cfg:close()
        local switch = content:match('\nswitch:%s*"?([^"%s\n]+)"?') or content:match('^switch:%s*"?([^"%s\n]+)"?')
        if switch then
            local dir = (switch:sub(1, 1) == "/" and switch or (home .. "/.opam/" .. switch)) .. "/bin"
            if vim.fn.isdirectory(dir) == 1 then
                return dir
            end
        end
    end
end

local function find_ocamllsp(opam_bin)
    if opam_bin and vim.fn.executable(opam_bin .. "/ocamllsp") == 1 then
        return opam_bin .. "/ocamllsp"
    end
    local in_path = vim.fn.exepath("ocamllsp")
    if in_path ~= "" then
        return in_path
    end
    local all = vim.fn.glob(home .. "/.opam/*/bin/ocamllsp", false, true)
    table.sort(all)
    return all[#all]
end

-- 自动定位 ghcup 的 HLS wrapper（优先软链垫片，其次自动取已安装的最高版本）。
local function find_hls()
    local shim = home .. "/.ghcup/bin/haskell-language-server-wrapper"
    if vim.fn.executable(shim) == 1 then
        return shim
    end
    local in_path = vim.fn.exepath("haskell-language-server-wrapper")
    if in_path ~= "" then
        return in_path
    end
    local all = vim.fn.glob(home .. "/.ghcup/hls/*/bin/haskell-language-server-wrapper", false, true)
    table.sort(all)
    return all[#all]
end

local function setup_lsp_servers()
    local opam_bin = find_opam_bin()
    -- 从 Dock 启动 Neovide 时 PATH 里可能没有 opam / ghcup，补进去让格式化器（ocamlformat / fourmolu）也能找到。
    for _, extra_dir in ipairs({ opam_bin, home .. "/.ghcup/bin" }) do
        if extra_dir and vim.fn.isdirectory(extra_dir) == 1 and not (":" .. vim.env.PATH .. ":"):find(":" .. extra_dir .. ":", 1, true) then
            vim.env.PATH = extra_dir .. ":" .. vim.env.PATH
        end
    end

    local ocaml_bin = find_ocamllsp(opam_bin)
    local hls_bin = find_hls()
    local config_root = vim.fs.normalize(vim.fn.stdpath("config"))

    -- 优先直取固定路径（省去扫 PATH），找不到时自动回退到 PATH 里的同名可执行文件。
    local function resolve_bin(preferred, fallback)
        if preferred and vim.fn.executable(preferred) == 1 then
            return preferred
        end
        local exe = fallback and vim.fn.exepath(fallback) or ""
        return exe ~= "" and exe or preferred
    end

    local servers = {
        clangd = {
            cmd = {
                resolve_bin("/opt/homebrew/opt/llvm/bin/clangd", "clangd"),
                "--background-index",
                "--clang-tidy",
                "--completion-style=detailed",
                "--header-insertion=never",
            },
            filetypes = { "c", "cpp", "objc", "objcpp", "cuda" },
            root_markers = { ".clangd", "compile_commands.json", "compile_flags.txt", ".git" },
        },
        zls = {
            cmd = { resolve_bin("/opt/homebrew/bin/zls", "zls") },
            filetypes = { "zig", "zir" },
            root_markers = { "zls.json", "build.zig", ".git" },
        },
        ocamllsp = {
            bin = ocaml_bin,
            -- 若项目目录下有本地 switch（_opam/bin/ocamllsp），优先使用本地的，否则用全局当前 switch。
            cmd = function(dispatchers, config)
                local local_bin = config.root_dir and (config.root_dir .. "/_opam/bin/ocamllsp")
                local exe = (local_bin and vim.fn.executable(local_bin) == 1) and local_bin or ocaml_bin
                return vim.lsp.rpc.start({ exe }, dispatchers, {
                    cwd = config.cmd_cwd or config.root_dir,
                    env = config.cmd_env,
                })
            end,
            filetypes = { "ocaml", "ocamlinterface", "dune" },
            root_markers = { "dune-project", "dune-workspace", ".git" },
        },
        sourcekit = {
            cmd = { resolve_bin("/usr/bin/sourcekit-lsp", "sourcekit-lsp") },
            filetypes = { "swift" },
            root_markers = { "Package.swift", "buildServer.json", ".git" },
        },
        gopls = {
            cmd = { resolve_bin(home .. "/go/bin/gopls", "gopls") },
            filetypes = { "go", "gomod", "gowork" },
            root_markers = { "go.work", "go.mod", ".git" },
        },
        rust_analyzer = {
            cmd = { resolve_bin("/opt/homebrew/opt/rustup/bin/rust-analyzer", "rust-analyzer") },
            filetypes = { "rust" },
            root_markers = { "Cargo.toml", "rust-project.json", ".git" },
        },
        tinymist = {
            cmd = { resolve_bin("/opt/homebrew/bin/tinymist", "tinymist") },
            filetypes = { "typst" },
            root_markers = { "typst.toml", ".git" },
            settings = { formatterMode = "typstyle", exportPdf = "never" },
        },
        hls = hls_bin and {
            cmd = { hls_bin, "--lsp" },
            cmd_env = { PATH = vim.fs.dirname(hls_bin) .. ":" .. home .. "/.ghcup/bin:" .. vim.env.PATH },
            filetypes = { "haskell", "lhaskell", "cabal" },
            root_markers = { "hie.yaml", "cabal.project", "stack.yaml", "package.yaml", ".git" },
        } or nil,
        lua_ls = {
            cmd = { resolve_bin("/opt/homebrew/bin/lua-language-server", "lua-language-server") },
            filetypes = { "lua" },
            root_markers = { ".luarc.json", ".luarc.jsonc", ".git" },
            on_init = function(client)
                local folder = client.workspace_folders and client.workspace_folders[1]
                local root = folder and vim.fs.normalize(folder.name)
                if root and (vim.uv.fs_stat(root .. "/.luarc.json") or vim.uv.fs_stat(root .. "/.luarc.jsonc")) then
                    return
                end
                local is_nvim = not root
                    or root == config_root
                    or vim.startswith(root, config_root .. "/")
                    or (vim.uv.fs_stat(root .. "/lua") ~= nil and vim.uv.fs_stat(root .. "/plugin") ~= nil)
                if is_nvim then
                    client.config.settings.Lua = vim.tbl_deep_extend("force", client.config.settings.Lua or {}, {
                        runtime = { version = "LuaJIT" },
                        workspace = { checkThirdParty = false, library = { vim.env.VIMRUNTIME } },
                    })
                    client:notify("workspace/didChangeConfiguration", { settings = client.config.settings })
                end
            end,
            settings = {
                Lua = {
                    workspace = { checkThirdParty = false },
                    format = {
                        defaultConfig = {
                            indent_style = "space",
                            indent_size = "4",
                            align_continuous_inline_comment = "false",
                            align_continuous_assign_statement = "false",
                            align_continuous_rect_table_field = "false",
                            align_array_table = "false",
                        },
                    },
                },
            },
        },
    }

    names = {}
    for name, server in pairs(servers) do
        local bin = server.bin or (type(server.cmd) == "table" and server.cmd[1])
        if server.enabled ~= false and bin and vim.fn.executable(bin) == 1 then
            server.enabled = nil
            server.bin = nil
            vim.lsp.config(name, server)
            names[#names + 1] = name
        end
    end
end

-- 诊断：原生 virtual_text 关掉，交给 tiny-inline-diagnostic 在当前行做优雅自动折行，长泛型报错不再被屏幕右边缘截断。
-- 其他行通过行号本身变红 / 变黄提示（见 ui.lua 的 StatusColumn），界面始终干净。
vim.diagnostic.config({
    severity_sort = true,
    update_in_insert = false,
    underline = true,
    signs = false,
    virtual_text = false,
    float = { source = true },
})

-- 格式化（conform）：优先调各语言的外部专用格式化器做最小补丁写回（不抖屏、不丢折叠），没有时自动回退到 LSP。
-- 全局绑定 <leader>lf（普通与可视选区皆可），就算没开语言服务的脚本文件也能一键格式化。
vim.keymap.set({ "n", "x" }, "<leader>lf", function()
    require("conform").format({ async = true, lsp_format = "fallback" })
end, { silent = true, desc = "Format buffer / selection (格式化代码)" })

vim.keymap.set("n", "<leader>lt", function()
    enabled = not enabled
    vim.lsp.enable(names, enabled)
    vim.notify(enabled and "LSP 已开启" or "LSP 已关闭")
end, { silent = true, desc = "Toggle LSP (开关语言服务)" })

--------------------------------------------------------------------------------
-- 缓冲区专属 LSP 按键：全部进圆角 FZF 浮窗（只有 1 个目标时直接瞬移不弹窗，多个目标才弹预览窗，不再劈开原生底部栏）。
-- 按 <leader>? 可随时查看当前文件挂上了哪些专属能力。
--------------------------------------------------------------------------------
local pick = require("config.tools").pick

local function hover()
    vim.lsp.buf.hover({ max_width = 80, max_height = 20 })
end

local function toggle_inlay_hints()
    local on = vim.lsp.inlay_hint.is_enabled({ bufnr = 0 })
    vim.lsp.inlay_hint.enable(not on, { bufnr = 0 })
end

local keys = {
    { "n", "K", hover, "Hover docs (查看文档)" },
    { "n", "gd", pick("lsp_definitions", { jump1 = true }), "Go to definition (跳到定义)" },
    { "n", "gD", pick("lsp_declarations", { jump1 = true }), "Go to declaration (跳到声明)" },
    { "n", "grr", pick("lsp_references"), "References (查找全部引用)" },
    { "n", "<leader>lr", pick("lsp_references"), "References (查找全部引用)" },
    { "n", "gri", pick("lsp_implementations", { jump1 = true }), "Implementations (跳到实现)" },
    { "n", "<leader>li", pick("lsp_implementations", { jump1 = true }), "Implementations (跳到实现)" },
    { "n", "grt", pick("lsp_typedefs", { jump1 = true }), "Type definition (跳到类型定义)" },
    { "n", "<leader>ly", pick("lsp_typedefs", { jump1 = true }), "Type definition (跳到类型定义)" },
    { { "n", "x" }, "gra", pick("lsp_code_actions"), "Code actions (代码操作与预览)" },
    { { "n", "x" }, "<leader>la", pick("lsp_code_actions"), "Code actions (代码操作与预览)" },
    { "n", "grn", vim.lsp.buf.rename, "Rename symbol (重命名符号)" },
    { "n", "<leader>ln", vim.lsp.buf.rename, "Rename symbol (重命名符号)" },
    { "n", "<leader>lh", toggle_inlay_hints, "Toggle inlay hints (开关内联提示)" },
    { "n", "<leader>le", vim.diagnostic.open_float, "Line diagnostics (本行诊断浮窗)" },
    { "n", "<leader>ld", pick("diagnostics_document"), "Diagnostics, file (文件诊断)" },
    { "n", "<leader>lD", pick("diagnostics_workspace"), "Diagnostics, project (项目诊断)" },
    { "n", "<leader>ls", pick("lsp_document_symbols"), "Symbols, file (文件符号)" },
    { "n", "<leader>lS", pick("lsp_live_workspace_symbols"), "Symbols, project (项目符号)" },
}

-- OCaml（.ml ⇄ .mli）与 C/C++（.cpp ⇄ .h）：只在 ocamllsp 或 clangd 挂载时才出现的专属互跳键。
local function switch_other_file(buf, client_id, kind)
    return function()
        local client = vim.lsp.get_client_by_id(client_id)
        if not client then
            return
        end
        if kind == "ocamllsp" then
            client:request("ocamllsp/switchImplIntf", { vim.uri_from_bufnr(buf) }, function(err, res)
                if err or not (res and res[1]) then
                    vim.notify("未找到对应的 .ml / .mli 文件", vim.log.levels.WARN)
                    return
                end
                vim.cmd.edit(vim.fn.fnameescape(vim.uri_to_fname(res[1])))
            end, buf)
        else
            client:request("textDocument/switchSourceHeader", { uri = vim.uri_from_bufnr(buf) }, function(err, res)
                if err or not res or res == "" then
                    vim.notify("未找到对应的头文件 / 源文件", vim.log.levels.WARN)
                    return
                end
                vim.cmd.edit(vim.fn.fnameescape(vim.uri_to_fname(res)))
            end, buf)
        end
    end
end

-- Typst（tinymist）：只在 .typ 文件里出现的毫秒级增量网页预览键。
local function typst_preview(buf, client_id)
    return function()
        local client = vim.lsp.get_client_by_id(client_id)
        if not client then
            return
        end
        client:exec_cmd({
            title = "Typst Preview",
            command = "tinymist.startDefaultPreview",
            arguments = { { "--open", vim.api.nvim_buf_get_name(buf) } },
        }, { bufnr = buf })
    end
end

vim.api.nvim_create_autocmd("LspAttach", {
    group = group,
    callback = function(event)
        for _, key in ipairs(keys) do
            vim.keymap.set(key[1], key[2], key[3], { buffer = event.buf, silent = true, desc = key[4] })
        end
        local client = vim.lsp.get_client_by_id(event.data.client_id)
        if not client then
            return
        end
        if client.name == "ocamllsp" or client.name == "clangd" then
            vim.keymap.set(
                "n",
                "<leader>lo",
                switch_other_file(event.buf, client.id, client.name),
                { buffer = event.buf, silent = true, desc = "Switch impl / interface (切换实现与接口文件)" }
            )
        elseif client.name == "tinymist" then
            vim.keymap.set(
                "n",
                "<leader>lp",
                typst_preview(event.buf, client.id),
                { buffer = event.buf, silent = true, desc = "Typst live preview (实时预览文档)" }
            )
        end
    end,
})

vim.api.nvim_create_autocmd("LspDetach", {
    group = group,
    callback = function(event)
        local buf = event.buf
        local detached = vim.lsp.get_client_by_id(event.data.client_id)
        if detached and (detached.name == "ocamllsp" or detached.name == "clangd") then
            pcall(vim.keymap.del, "n", "<leader>lo", { buffer = buf })
        elseif detached and detached.name == "tinymist" then
            pcall(vim.keymap.del, "n", "<leader>lp", { buffer = buf })
        end
        for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
            if client.id ~= event.data.client_id then
                return
            end
        end
        for _, key in ipairs(keys) do
            pcall(vim.keymap.del, key[1], key[2], { buffer = buf })
        end
    end,
})

-- 编辑增强、格式化、行内诊断、Markdown 渲染、补全与语言服务：全部推迟到首屏绘制完成后再初始化。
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

    setup_completion()
    setup_lsp_servers()
    if enabled then
        vim.lsp.enable(names)
    end
end)

return M
