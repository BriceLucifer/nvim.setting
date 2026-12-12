-- 圆角浮窗终端 & 语言专属 REPL 投喂（手写，零额外插件）：
--   Ctrl-/ 随时在中央弹出 / 隐藏持久化的圆角浮窗终端，后台进程保活。
--   在 OCaml / Haskell / Python / Lua 文件里自动挂载缓冲区专属 <leader>r* 按键（<leader>? 可见），
--   一键唤起对应语言的交互式 REPL（utop / ghci / python3 / luajit）并把选区或当前定义投喂进去求值。
local M = {}
local api = vim.api
local shared = require("config.shared")

local floats = {} -- key -> { buf, win, chan, title }

local function float_geometry()
    local W = math.floor(vim.o.columns * 0.82)
    local H = math.floor(vim.o.lines * 0.80)
    return {
        relative = "editor",
        row = math.max(1, math.floor((vim.o.lines - H) * 0.45)),
        col = math.max(1, math.floor((vim.o.columns - W) / 2)),
        width = W,
        height = H,
    }
end

local function open_float_win(entry)
    local cfg = vim.tbl_extend("force", float_geometry(), {
        style = "minimal",
        border = "rounded",
        title = " " .. entry.title .. " ",
        title_pos = "center",
    })
    entry.win = api.nvim_open_win(entry.buf, true, cfg)
    vim.wo[entry.win].winhighlight = "NormalFloat:NormalFloat,FloatBorder:FloatBorder,FloatTitle:FloatTitle"
end

local function ensure_term(key, cmd, title, cwd)
    local entry = floats[key]
    if entry and entry.buf and api.nvim_buf_is_valid(entry.buf) then
        return entry
    end
    local buf = api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "hide"
    entry = { buf = buf, win = nil, chan = nil, title = title }
    floats[key] = entry
    open_float_win(entry)
    entry.chan = vim.fn.jobstart(cmd, {
        term = true,
        cwd = cwd or vim.uv.cwd(),
        on_exit = function()
            floats[key] = nil
            vim.schedule(function()
                if entry.win and api.nvim_win_is_valid(entry.win) then
                    api.nvim_win_close(entry.win, true)
                end
                if api.nvim_buf_is_valid(buf) then
                    api.nvim_buf_delete(buf, { force = true })
                end
            end)
        end,
    })
    -- 浮窗内普通模式按 q 也是隐藏（不杀进程）；REPL 浮窗里同时支持 <leader>rr 收起。
    vim.keymap.set("n", "q", function()
        if entry.win and api.nvim_win_is_valid(entry.win) then
            api.nvim_win_close(entry.win, true)
            entry.win = nil
        end
    end, { buf = buf, silent = true, desc = "Hide terminal float (隐藏终端浮窗)" })
    if key:find("^repl:") then
        vim.keymap.set(
            "n",
            "<leader>rr",
            M.toggle_repl,
            { buf = buf, silent = true, desc = "Toggle REPL (开关交互求值窗)" }
        )
    end
    return entry
end

local function toggle_float_term(key, cmd, title, cwd)
    local entry = floats[key]
    if entry and entry.win and api.nvim_win_is_valid(entry.win) then
        api.nvim_win_close(entry.win, true)
        entry.win = nil
        return
    end
    if entry and entry.buf and api.nvim_buf_is_valid(entry.buf) then
        open_float_win(entry)
    else
        entry = ensure_term(key, cmd, title, cwd)
    end
    vim.cmd.startinsert()
end

function M.toggle_term()
    toggle_float_term("main", { vim.o.shell }, "Terminal")
end

-- 各语言的 REPL 命令探测与代码包装规则（复用 shared.opam_bin / shared.ghcup_bin）。
local function resolve_ocaml_repl()
    local opam_bin = shared.opam_bin()
    for _, name in ipairs({ "utop", "ocaml" }) do
        local exe = shared.resolve_bin(opam_bin and (opam_bin .. "/" .. name) or nil, name)
        if exe and vim.fn.executable(exe) == 1 then
            return { exe }, "OCaml · " .. name
        end
    end
end

local repl_specs = {
    ocaml = {
        id = "ocaml",
        resolve = resolve_ocaml_repl,
        format = function(code)
            code = vim.trim(code)
            if not code:match(";;$") then
                code = code .. ";;"
            end
            return code .. "\n"
        end,
    },
    haskell = {
        id = "haskell",
        resolve = function()
            local ghcup = shared.ghcup_bin()
            local exe = shared.resolve_bin(ghcup and (ghcup .. "/ghci") or nil, "ghci")
            if exe and vim.fn.executable(exe) == 1 then
                return { exe }, "Haskell · ghci"
            end
        end,
        format = function(code)
            return ":{\n" .. vim.trim(code) .. "\n:}\n"
        end,
    },
    python = {
        resolve = function()
            local exe = vim.fn.exepath("python3")
            if exe ~= "" then
                return { exe, "-i" }, "Python · repl"
            end
        end,
        format = function(code)
            return vim.trim(code) .. "\n\n"
        end,
    },
    lua = {
        resolve = function()
            local exe = vim.fn.exepath("luajit")
            if exe == "" then
                exe = vim.fn.exepath("lua")
            end
            if exe ~= "" then
                return { exe }, "Lua · repl"
            end
        end,
        format = function(code)
            return vim.trim(code) .. "\n"
        end,
    },
}
repl_specs.ocamlinterface = repl_specs.ocaml
repl_specs.lhaskell = repl_specs.haskell

local function get_repl_spec(ft)
    local spec = repl_specs[ft]
    if not spec then
        return nil
    end
    local cmd, title = spec.resolve()
    if not cmd then
        vim.notify("未找到 " .. ft .. " 的 REPL 可执行文件", vim.log.levels.WARN)
        return nil
    end
    return spec, cmd, title
end

function M.toggle_repl()
    -- 若焦点已经在某个 REPL 浮窗里，直接收起它。
    local cur_win = api.nvim_get_current_win()
    for k, entry in pairs(floats) do
        if k:find("^repl:") and entry.win == cur_win then
            api.nvim_win_close(cur_win, true)
            entry.win = nil
            return
        end
    end
    local ft = vim.bo.filetype
    local spec, cmd, title = get_repl_spec(ft)
    if spec and cmd then
        toggle_float_term("repl:" .. (spec.id or ft), cmd, title)
    end
end

function M.send_repl(kind)
    local buf = api.nvim_get_current_buf()
    local ft = vim.bo[buf].filetype
    local spec, cmd, title = get_repl_spec(ft)
    if not (spec and cmd) then
        return
    end

    local lines
    if kind == "visual" then
        local s = vim.fn.getpos("v")
        local e = vim.fn.getpos(".")
        lines = vim.fn.getregion(s, e, { type = vim.fn.mode() })
        api.nvim_feedkeys(api.nvim_replace_termcodes("<Esc>", true, false, true), "nx", false)
    elseif kind == "file" then
        lines = api.nvim_buf_get_lines(buf, 0, -1, false)
    else
        -- 普通模式发送当前顶层语法块；无语法树时退回当前行。
        local node = vim.treesitter.highlighter.active[buf] and vim.treesitter.get_node({ bufnr = buf })
        while node and node:parent() and node:parent():parent() do
            node = node:parent()
        end
        if node then
            local sr, _, er, _ = node:range()
            lines = api.nvim_buf_get_lines(buf, sr, er + 1, false)
        else
            local cur = api.nvim_win_get_cursor(0)[1]
            lines = api.nvim_buf_get_lines(buf, cur - 1, cur, false)
        end
    end

    local code = table.concat(lines or {}, "\n")
    if vim.trim(code) == "" then
        return
    end

    local src_win = api.nvim_get_current_win()
    local entry = ensure_term("repl:" .. (spec.id or ft), cmd, title)
    if not (entry.win and api.nvim_win_is_valid(entry.win)) then
        open_float_win(entry)
    end
    api.nvim_chan_send(entry.chan, spec.format(code))
    -- 滚到底部看最新求值输出，同时把光标留回代码窗口继续写。
    api.nvim_buf_call(entry.buf, function()
        vim.cmd("normal! G")
    end)
    if api.nvim_win_is_valid(src_win) then
        api.nvim_set_current_win(src_win)
    end
end

local group = api.nvim_create_augroup("ConfigTerminal", { clear = true })

-- 只在支持 REPL 的语言里挂载缓冲区专属 <leader>r* 按键，<leader>? 和右下角按键浮窗都会自动识别。
api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = { "ocaml", "ocamlinterface", "haskell", "lhaskell", "python", "lua" },
    callback = function(event)
        local b = event.buf
        vim.keymap.set("n", "<leader>rr", M.toggle_repl, { buf = b, desc = "Toggle REPL (开关交互求值窗)" })
        vim.keymap.set("n", "<leader>rs", function()
            M.send_repl("block")
        end, { buf = b, desc = "Send block to REPL (发送当前定义)" })
        vim.keymap.set("x", "<leader>rs", function()
            M.send_repl("visual")
        end, { buf = b, desc = "Send selection to REPL (发送选中代码)" })
        vim.keymap.set("n", "<leader>rf", function()
            M.send_repl("file")
        end, { buf = b, desc = "Send file to REPL (发送整个文件)" })
    end,
})

api.nvim_create_autocmd("VimResized", {
    group = group,
    callback = function()
        local cfg = float_geometry()
        for _, entry in pairs(floats) do
            if entry.win and api.nvim_win_is_valid(entry.win) then
                api.nvim_win_set_config(entry.win, cfg)
            end
        end
    end,
})

return M
