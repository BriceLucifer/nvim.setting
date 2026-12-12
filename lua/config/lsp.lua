-- 语言服务（原生 vim.lsp）与诊断配置：
--   按文件类型自动启动已安装的语言服务器，运行中用 <leader>lt 随时开关（仅本次会话）。
--   缓冲区专属 LSP 按键全部进圆角 FZF 浮窗（单目标直跳、多目标预览），按 <leader>? 查看。
local M = {}
local api = vim.api
local shared = require("config.shared")
local pick = require("config.tools").pick
local group = api.nvim_create_augroup("ConfigLsp", { clear = true })

local enabled = true
local names = {}
local home = vim.env.HOME

local function find_ocamllsp(opam_bin)
    local exe = shared.resolve_bin(opam_bin and (opam_bin .. "/ocamllsp") or nil, "ocamllsp")
    if exe and vim.fn.executable(exe) == 1 then
        return exe
    end
    local all = vim.fn.glob(home .. "/.opam/*/bin/ocamllsp", false, true)
    table.sort(all)
    return all[#all]
end

local function find_hls(ghcup_bin)
    local exe = shared.resolve_bin(
        ghcup_bin and (ghcup_bin .. "/haskell-language-server-wrapper") or nil,
        "haskell-language-server-wrapper"
    )
    if exe and vim.fn.executable(exe) == 1 then
        return exe
    end
    local all = vim.fn.glob(home .. "/.ghcup/hls/*/bin/haskell-language-server-wrapper", false, true)
    table.sort(all)
    return all[#all]
end

local function setup_servers()
    local opam_bin = shared.opam_bin()
    local ghcup_bin = shared.ghcup_bin()
    -- 从 Dock 启动 Neovide 时 PATH 里可能没有 opam / ghcup，补进去让格式化器（ocamlformat / fourmolu）也能找到。
    shared.prepend_path({ opam_bin, ghcup_bin })

    local ocaml_bin = find_ocamllsp(opam_bin)
    local hls_bin = find_hls(ghcup_bin)
    local config_root = vim.fs.normalize(vim.fn.stdpath("config"))

    local servers = {
        clangd = {
            cmd = {
                shared.resolve_bin("/opt/homebrew/opt/llvm/bin/clangd", "clangd"),
                "--background-index",
                "--clang-tidy",
                "--completion-style=detailed",
                "--header-insertion=never",
            },
            filetypes = { "c", "cpp", "objc", "objcpp", "cuda" },
            root_markers = { ".clangd", "compile_commands.json", "compile_flags.txt", ".git" },
        },
        zls = {
            cmd = { shared.resolve_bin("/opt/homebrew/bin/zls", "zls") },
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
            cmd = { shared.resolve_bin("/usr/bin/sourcekit-lsp", "sourcekit-lsp") },
            filetypes = { "swift" },
            root_markers = { "Package.swift", "buildServer.json", ".git" },
        },
        gopls = {
            cmd = { shared.resolve_bin(home .. "/go/bin/gopls", "gopls") },
            filetypes = { "go", "gomod", "gowork" },
            root_markers = { "go.work", "go.mod", ".git" },
        },
        rust_analyzer = {
            cmd = { shared.resolve_bin("/opt/homebrew/opt/rustup/bin/rust-analyzer", "rust-analyzer") },
            filetypes = { "rust" },
            root_markers = { "Cargo.toml", "rust-project.json", ".git" },
        },
        tinymist = {
            cmd = { shared.resolve_bin("/opt/homebrew/bin/tinymist", "tinymist") },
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
            cmd = { shared.resolve_bin("/opt/homebrew/bin/lua-language-server", "lua-language-server") },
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

function M.toggle()
    enabled = not enabled
    vim.lsp.enable(names, enabled)
    vim.notify(enabled and "LSP 已开启" or "LSP 已关闭")
end

-- 诊断：原生 virtual_text 关掉，交给 tiny-inline-diagnostic 在当前行做优雅自动折行；
-- 其他行通过行号本身变红 / 变黄提示（见 ui.lua 的 StatusColumn），界面始终干净。
vim.diagnostic.config({
    severity_sort = true,
    update_in_insert = false,
    underline = true,
    signs = false,
    virtual_text = false,
    float = { source = true },
})

--------------------------------------------------------------------------------
-- 缓冲区专属 LSP 按键
--------------------------------------------------------------------------------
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
            client:request("ocamllsp/switchImplIntf", { vim.uri.from_buf(buf) }, function(err, res)
                if err or not (res and res[1]) then
                    vim.notify("未找到对应的 .ml / .mli 文件", vim.log.levels.WARN)
                    return
                end
                vim.cmd.edit(vim.fn.fnameescape(vim.uri.to_fname(res[1])))
            end, buf)
        else
            client:request("textDocument/switchSourceHeader", { uri = vim.uri.from_buf(buf) }, function(err, res)
                if err or not res or res == "" then
                    vim.notify("未找到对应的头文件 / 源文件", vim.log.levels.WARN)
                    return
                end
                vim.cmd.edit(vim.fn.fnameescape(vim.uri.to_fname(res)))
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
            arguments = { { "--open", api.nvim_buf_get_name(buf) } },
        }, { bufnr = buf })
    end
end

api.nvim_create_autocmd("LspAttach", {
    group = group,
    callback = function(event)
        for _, key in ipairs(keys) do
            vim.keymap.set(key[1], key[2], key[3], { buf = event.buf, silent = true, desc = key[4] })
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
                { buf = event.buf, silent = true, desc = "Switch impl / interface (切换实现与接口文件)" }
            )
        elseif client.name == "tinymist" then
            vim.keymap.set(
                "n",
                "<leader>lp",
                typst_preview(event.buf, client.id),
                { buf = event.buf, silent = true, desc = "Typst live preview (实时预览文档)" }
            )
        end
    end,
})

api.nvim_create_autocmd("LspDetach", {
    group = group,
    callback = function(event)
        local buf = event.buf
        local detached = vim.lsp.get_client_by_id(event.data.client_id)
        if detached and (detached.name == "ocamllsp" or detached.name == "clangd") then
            pcall(vim.keymap.del, "n", "<leader>lo", { buf = buf })
        elseif detached and detached.name == "tinymist" then
            pcall(vim.keymap.del, "n", "<leader>lp", { buf = buf })
        end
        for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
            if client.id ~= event.data.client_id then
                return
            end
        end
        for _, key in ipairs(keys) do
            pcall(vim.keymap.del, key[1], key[2], { buf = buf })
        end
    end,
})

require("config.plugins").later(function()
    setup_servers()
    if enabled then
        vim.lsp.enable(names)
    end
end)

return M
