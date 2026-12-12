-- 通知卡片（手写，替换 vim.notify）：插件和 LSP 的通知显示成右上角的圆角小卡片，
-- 排在胶囊下方，多条往下叠，几秒后自己消失。
-- 语言服务的加载进度是一张原地更新的卡片：带盲文点阵旋转动画（与启动页一脉相承）和八分格亚像素进度条。
-- :Notifications（<leader>n）翻看历史。卡片的颜色（Notify*）在 ui.lua 的配色里。
local api = vim.api
local icons = require("config.shared").icons
local group = api.nvim_create_augroup("ConfigNotify", { clear = true })

local levels = vim.log.levels
local SPINNER = {
    "\u{280b}",
    "\u{2819}",
    "\u{2839}",
    "\u{2838}",
    "\u{283c}",
    "\u{2834}",
    "\u{2826}",
    "\u{2827}",
    "\u{2807}",
    "\u{280f}",
}
local EIGHTHS = { "\u{258f}", "\u{258e}", "\u{258d}", "\u{258c}", "\u{258b}", "\u{258a}", "\u{2589}" }

local notify_style = {
    [levels.ERROR] = { icon = icons.error, name = "Error", timeout = 6000 },
    [levels.WARN] = { icon = icons.warn, name = "Warn", timeout = 4000 },
    [levels.INFO] = { icon = icons.info, name = "Info", timeout = 3000 },
    [levels.DEBUG] = { icon = icons.debug, name = "Info", timeout = 3000 },
    [levels.TRACE] = { icon = icons.trace, name = "Info", timeout = 3000 },
    progress = { icon = SPINNER[1], name = "Info", timeout = 10000 },
}
local notify_ns = api.nvim_create_namespace("config.notify")
local cards, history = {}, {}
local CARD_MAX_WIDTH, CARD_MAX_COUNT = 56, 5
local spin_idx = 1

-- 从胶囊下面一行开始，自上而下排列。
local function layout_cards()
    local row = 1
    for _, card in ipairs(cards) do
        if card.win and api.nvim_win_is_valid(card.win) then
            api.nvim_win_set_config(
                card.win,
                { relative = "editor", anchor = "NE", row = row, col = vim.o.columns - 1 }
            )
            row = row + card.height + 2
        end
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

-- 生成八分格亚像素进度条（1 格 = 8 级步进），返回整行字符串与高亮填充段字节长度。
local function build_progress_bar(pct, target_width)
    pct = math.max(0, math.min(100, pct))
    local cells = math.max(16, math.min(CARD_MAX_WIDTH - 10, target_width - 10))
    local eighths = math.floor(pct / 100 * cells * 8 + 0.5)
    local full = math.floor(eighths / 8)
    local rem = eighths % 8
    local partial = (rem > 0 and full < cells) and EIGHTHS[rem] or ""
    local used = full + (partial ~= "" and 1 or 0)
    local filled = ("\u{2588}"):rep(full) .. partial
    local track = ("\u{00b7}"):rep(cells - used)
    local line = ("    %s%s %3d%% "):format(filled, track, pct)
    return line, #filled
end

-- 写入（或更新）一张卡片的内容，并重新计时。pct 为可选的 0–100 进度百分比。
local function fill_card(card, msg, style, icon, pct)
    icon = icon or style.icon
    local lines = vim.split(vim.trim(tostring(msg)), "\n", { plain = true })
    local width = 0
    for i, line in ipairs(lines) do
        lines[i] = (i == 1 and " " .. icon .. "  " or "    ") .. line:gsub("\t", "  ") .. " "
        width = math.max(width, vim.fn.strdisplaywidth(lines[i]))
    end

    local bar_row, bar_filled_bytes
    if type(pct) == "number" then
        local bar_line, filled_bytes = build_progress_bar(pct, math.max(width, 28))
        lines[#lines + 1] = bar_line
        bar_row, bar_filled_bytes = #lines - 1, filled_bytes
        width = math.max(width, vim.fn.strdisplaywidth(bar_line))
    end

    width = math.min(width, CARD_MAX_WIDTH)
    local height = 0
    for _, line in ipairs(lines) do
        height = height + math.max(1, math.ceil(vim.fn.strdisplaywidth(line) / width))
    end
    card.height = math.min(height, 12)

    api.nvim_buf_set_lines(card.buf, 0, -1, false, lines)
    api.nvim_buf_clear_namespace(card.buf, notify_ns, 0, -1)
    api.nvim_buf_set_extmark(
        card.buf,
        notify_ns,
        0,
        0,
        { id = 1, end_col = #icon + 1, hl_group = "Notify" .. style.name .. "Icon" }
    )
    if bar_row then
        local line_len = #lines[bar_row + 1]
        if bar_filled_bytes > 0 then
            api.nvim_buf_set_extmark(
                card.buf,
                notify_ns,
                bar_row,
                4,
                { id = 2, end_col = 4 + bar_filled_bytes, hl_group = "Notify" .. style.name .. "Icon" }
            )
        end
        api.nvim_buf_set_extmark(
            card.buf,
            notify_ns,
            bar_row,
            4 + bar_filled_bytes,
            { id = 3, end_col = line_len, hl_group = "Comment" }
        )
    end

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
-- 有活跃进度任务时启动一个轻量定时器驱动盲文点阵旋转，全部结束后立即停表（空闲 0 开销）。
local progress = {}
local spin_timer

local function sync_spinner()
    local has_active = false
    for k, card in pairs(progress) do
        if card.closed or not api.nvim_buf_is_valid(card.buf) then
            progress[k] = nil
        else
            has_active = true
        end
    end
    if not has_active then
        if spin_timer then
            spin_timer:stop()
            spin_timer:close()
            spin_timer = nil
        end
        return
    end
    if spin_timer then
        return
    end
    spin_timer = vim.uv.new_timer()
    spin_timer:start(
        80,
        80,
        vim.schedule_wrap(function()
            spin_idx = spin_idx % #SPINNER + 1
            local frame = SPINNER[spin_idx]
            local alive = false
            for k, card in pairs(progress) do
                if card.closed or not api.nvim_buf_is_valid(card.buf) then
                    progress[k] = nil
                else
                    alive = true
                    -- 原地替换首行第 1..4 字节（3 字节盲文字符），不触发布局重算。
                    pcall(api.nvim_buf_set_text, card.buf, 0, 1, 0, 4, { frame })
                    pcall(
                        api.nvim_buf_set_extmark,
                        card.buf,
                        notify_ns,
                        0,
                        0,
                        { id = 1, end_col = #frame + 1, hl_group = "NotifyInfoIcon" }
                    )
                end
            end
            if not alive then
                sync_spinner()
            end
        end)
    )
end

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
            sync_spinner()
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
        if not pcall(fill_card, card, text, notify_style.progress, SPINNER[spin_idx], value.percentage) then
            progress[key] = nil
            close_card(card)
        end
        sync_spinner()
    end,
})
api.nvim_create_autocmd("VimResized", { group = group, callback = layout_cards })
