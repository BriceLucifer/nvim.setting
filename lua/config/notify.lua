-- 通知卡片（手写，替换 vim.notify）：插件和 LSP 的通知显示成右上角的圆角小卡片，
-- 排在胶囊下方，多条往下叠，几秒后自己消失。语言服务的加载进度是一张原地更新的卡片。
-- :Notifications（<leader>n）翻看历史。卡片的颜色（Notify*）在 ui.lua 的配色里。
local api = vim.api
local group = api.nvim_create_augroup("ConfigNotify", { clear = true })

local levels = vim.log.levels
local notify_style = {
    [levels.ERROR] = { icon = "\u{f057}", name = "Error", timeout = 6000 },
    [levels.WARN] = { icon = "\u{f071}", name = "Warn", timeout = 4000 },
    [levels.INFO] = { icon = "\u{f05a}", name = "Info", timeout = 3000 },
    [levels.DEBUG] = { icon = "\u{f188}", name = "Info", timeout = 3000 },
    [levels.TRACE] = { icon = "\u{f040}", name = "Info", timeout = 3000 },
    progress = { icon = "\u{f013}", name = "Info", timeout = 10000 },
}
local notify_ns = api.nvim_create_namespace("config.notify")
local cards, history = {}, {}
local CARD_MAX_WIDTH, CARD_MAX_COUNT = 56, 5

-- 从胶囊下面一行开始，自上而下排列。
local function layout_cards()
    local row = 1
    for _, card in ipairs(cards) do
        api.nvim_win_set_config(card.win, { relative = "editor", anchor = "NE", row = row, col = vim.o.columns - 1 })
        row = row + card.height + 2
    end
end

local function close_card(card)
    for i, other in ipairs(cards) do
        if other == card then
            table.remove(cards, i)
            break
        end
    end
    card.closed = true
    if card.timer then
        card.timer:stop()
        card.timer:close()
        card.timer = nil
    end
    if card.win and api.nvim_win_is_valid(card.win) then
        api.nvim_win_close(card.win, true)
    end
    if api.nvim_buf_is_valid(card.buf) then
        api.nvim_buf_delete(card.buf, { force = true })
    end
    layout_cards()
end

-- 写入（或更新）一张卡片的内容，并重新计时。
local function fill_card(card, msg, style)
    local lines = vim.split(vim.trim(tostring(msg)), "\n", { plain = true })
    local width = 0
    for i, line in ipairs(lines) do
        lines[i] = (i == 1 and " " .. style.icon .. "  " or "    ") .. line:gsub("\t", "  ") .. " "
        width = math.max(width, vim.fn.strdisplaywidth(lines[i]))
    end
    width = math.min(width, CARD_MAX_WIDTH)
    local height = 0
    for _, line in ipairs(lines) do
        height = height + math.max(1, math.ceil(vim.fn.strdisplaywidth(line) / width))
    end
    card.height = math.min(height, 12)

    api.nvim_buf_set_lines(card.buf, 0, -1, false, lines)
    api.nvim_buf_set_extmark(
        card.buf,
        notify_ns,
        0,
        0,
        { end_col = #style.icon + 1, hl_group = "Notify" .. style.name .. "Icon" }
    )
    if card.win and api.nvim_win_is_valid(card.win) then
        api.nvim_win_set_config(card.win, { width = width, height = card.height })
    else
        card.win = api.nvim_open_win(card.buf, false, {
            relative = "editor",
            anchor = "NE",
            row = 1,
            col = vim.o.columns - 1,
            width = width,
            height = card.height,
            style = "minimal",
            border = "rounded",
            focusable = false,
            noautocmd = true,
            zindex = 60,
        })
        vim.wo[card.win].wrap = true
    end
    vim.wo[card.win].winhighlight = ("NormalFloat:NotifyText,FloatBorder:Notify%sBorder"):format(style.name)

    card.timer = card.timer or vim.uv.new_timer()
    card.timer:stop()
    card.timer:start(
        style.timeout,
        0,
        vim.schedule_wrap(function()
            if not card.closed then
                close_card(card)
            end
        end)
    )
    layout_cards()
end

local function new_card()
    local card = { buf = api.nvim_create_buf(false, true) }
    cards[#cards + 1] = card
    while #cards > CARD_MAX_COUNT do
        close_card(cards[1])
    end
    return card
end

---@diagnostic disable-next-line: duplicate-set-field
vim.notify = function(msg, level)
    if vim.in_fast_event() then
        return vim.schedule(function()
            vim.notify(msg, level)
        end)
    end
    level = level or levels.INFO
    local style = notify_style[level] or notify_style[levels.INFO]
    history[#history + 1] = { os.date("%H:%M:%S"), style, tostring(msg) }
    if #history > 200 then
        table.remove(history, 1)
    end

    local card = new_card()
    -- 有些时刻不允许开窗口（比如正在执行补全）；那就退回成一条普通消息。
    if not pcall(fill_card, card, msg, style) then
        close_card(card)
        api.nvim_echo({ { style.icon .. "  ", "Notify" .. style.name .. "Icon" }, { tostring(msg) } }, true, {})
    end
end

api.nvim_create_user_command("Notifications", function()
    if #history == 0 then
        api.nvim_echo({ { "没有通知", "Comment" } }, false, {})
        return
    end
    local chunks = {}
    for _, item in ipairs(history) do
        chunks[#chunks + 1] = { item[1] .. "  ", "Comment" }
        chunks[#chunks + 1] = { item[2].icon .. "  ", "Notify" .. item[2].name .. "Icon" }
        chunks[#chunks + 1] = { item[3] .. "\n" }
    end
    -- 标成列表类消息：ui.lua 把这一类送进可以翻页的窗口，不会几秒后消失。
    api.nvim_echo(chunks, false, { kind = "list_cmd" })
end, { desc = "Notification history (通知历史)" })

-- 语言服务的进度（索引、加载项目等）：同一件事只占一张卡片，原地更新，结束后消失。
local progress = {}
api.nvim_create_autocmd("LspProgress", {
    group = group,
    callback = function(event)
        local client = vim.lsp.get_client_by_id(event.data.client_id)
        local value = event.data.params.value
        if not client or type(value) ~= "table" then
            return
        end
        local key = event.data.client_id .. ":" .. tostring(event.data.params.token)
        local card = progress[key]
        if card and card.closed then
            card = nil
        end
        if value.kind == "end" then
            progress[key] = nil
            if card then
                close_card(card)
            end
            return
        end
        if not card then
            card = new_card()
            card.title = value.title
            progress[key] = card
        end
        local text = client.name .. "  " .. (value.title or card.title or "")
        if value.message then
            text = text .. "  " .. value.message
        end
        if value.percentage then
            text = text .. ("  %d%%"):format(value.percentage)
        end
        if not pcall(fill_card, card, text, notify_style.progress) then
            progress[key] = nil
            close_card(card)
        end
    end,
})
api.nvim_create_autocmd("VimResized", { group = group, callback = layout_cards })
