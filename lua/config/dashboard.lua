-- 启动页（手写，不依赖插件）：不带文件打开 nvim 时出现。
-- 画面是一个倾斜的旋涡星系：金色的核心、两条蓝色的旋臂、旋臂上粉色的恒星诞生区，
-- 周围是稀疏的星空。菜单浮在左上方。
--
-- 画面用盲文点阵字符画成（每格 2×4 个点，亮度越高点越密）：
--   1. 第一帧按窗口大小缓存在一个小文件里，打开时直接读，不拖慢启动。
--   2. 之后的旋转动画通过 vim.uv.new_work 交给独立的后台线程实时计算（20 FPS），
--      主线程只负责换字和挂临时高亮，零卡顿，也不再落盘几 MB 的多帧缓存。
--   3. 交互物理：j / k 切换菜单时盘面会产生平滑的阻尼视差倾斜；按 w 触发一次曲速脉冲旋转。
-- 离开启动页或终端失去焦点时立即停表。窗口太小时只显示菜单。
local api = vim.api
local bit = require("bit")
local icons = require("config.shared").icons
local floor, abs, max, min = math.floor, math.abs, math.max, math.min
local width = vim.fn.strdisplaywidth

--------------------------------------------------------------------------------
-- 菜单：图标（Nerd Font 码位）、名字、按键、动作。按键直接执行；也可以 j / k 移动后按 Enter。
--------------------------------------------------------------------------------
local function pick(picker, opts)
    return function()
        require("config.tools").pick(picker, opts)()
    end
end

local function open_explorer()
    require("oil").open(vim.uv.cwd())
end

local items = {
    { icon = "\u{f15b}", label = "New buffer", key = "e", action = vim.cmd.enew },
    { icon = icons.search, label = "Find file", key = "f", action = pick("files") },
    { icon = "\u{f1da}", label = "Recently opened files", key = "r", action = pick("oldfiles") },
    {
        icon = "\u{f0e2}",
        label = "Reload last session",
        key = "s",
        action = function()
            require("config.workspace").load_session()
        end,
    },
    {
        icon = "\u{f0b1}",
        label = "Open project",
        key = "p",
        action = function()
            require("config.workspace").pick_project()
        end,
    },
    { icon = "\u{f031}", label = "Word finder", key = "g", action = pick("live_grep") },
    { icon = icons.folder, label = "Explorer", key = "-", action = open_explorer },
    { icon = icons.lsp, label = "Config", key = "c", action = pick("files", { cwd = vim.fn.stdpath("config") }) },
    { icon = "\u{f021}", label = "Update plugins", key = "u", action = vim.pack.update },
    { icon = "\u{f011}", label = "Quit", key = "q", action = vim.cmd.qa },
}

local quote = "A spiral galaxy, turning slowly."
local MENU_WIDTH = 40 -- 菜单一行的宽度（格）
local MIN_WIDTH, MIN_HEIGHT = 96, 26 -- 窗口比这小就不画星系，只显示菜单
local ANIMATE = true -- 星系是否转动；改成 false 就是一幅静止的画，没有定时器
local FPS = 20 -- 后台线程实时渲染帧率
local BASE_TILT, BASE_ROT = 0.52, -0.32 -- 默认盘面倾角与长轴朝向
local BASE_SPEED = math.pi / 140 -- 每帧转过的角度（20 FPS 下约 7 秒转半圈，双旋臂无缝循环）

--------------------------------------------------------------------------------
-- 颜色。画面里每格用一个字母表示颜色，每组字母是一条渐变（由下面几个端点颜色插值出来）：
--   a–j 旋臂（深蓝 → 蓝 → 薰衣草 → 冰白）  k–p 外缘（暗紫 → 紫 → 淡紫）  A–H 核心（桃橙 → 黄 → 玫瑰白）
--   x–z 粉色的恒星诞生区                  u v 背景里的星云薄雾          s S t 星星（薰衣草、白、暖黄）
-- 这是一幅插画，颜色不跟配色主题走，只分深色和浅色两套：浅色背景上"越亮"要画得越深。
-- 两套都取自 Catppuccin：深色用 Frappé 色板，浅色用 Latte 色板，暗端是原色和底色的混合。
--------------------------------------------------------------------------------
local palettes = {
    dark = {
        { "a", 10, { "#596a95", "#728ac2", "#8caaee", "#babbf1", "#c6d0f5", "#eff1f5" } },
        { "k", 6, { "#7b6490", "#a381bb", "#ca9ee6", "#decdee" } },
        { "A", 8, { "#b97d64", "#ef9f76", "#e5c890", "#f2d5cf", "#f0e6e7" } },
        { "x", 3, { "#ae85a6", "#f4b8e4", "#f2d7ed" } },
        { "u", 2, { "#414b69", "#584b6c" } },
        { "s", 1, { "#babbf1" } },
        { "S", 1, { "#eff1f5" } },
        { "t", 1, { "#e5c890" } },
    },
    light = {
        { "a", 10, { "#cdd4f5", "#a0b0f5", "#1e66f5", "#144cbc", "#0d388f", "#062767" } },
        { "k", 6, { "#d7d0f3", "#baa5f1", "#8839ef", "#5e25a7" } },
        { "A", 8, { "#e8ccbd", "#df8e1d", "#fe640b", "#bb4706", "#883203" } },
        { "x", 3, { "#edcbe5", "#ea76cb", "#a4518e" } },
        { "u", 2, { "#e2e4e9", "#dfe3f6" } },
        { "s", 1, { "#7287fd" } },
        { "S", 1, { "#4c4f69" } },
        { "t", 1, { "#df8e1d" } },
    },
}
local scene_hl = {}
local function define_colors()
    for _, ramp in ipairs(palettes[vim.o.background == "light" and "light" or "dark"]) do
        local first, steps, stops = ramp[1]:byte(), ramp[2], ramp[3]
        for i = 1, steps do
            local t = steps > 1 and (i - 1) / (steps - 1) * (#stops - 1) or 0
            local k = min(max(1, #stops - 1), floor(t) + 1)
            local from = tonumber(stops[k]:sub(2), 16)
            local to = tonumber((stops[k + 1] or stops[k]):sub(2), 16)
            local f, rgb = t - (k - 1), 0
            for _, shift in ipairs({ 16, 8, 0 }) do
                local a, b = bit.band(bit.rshift(from, shift), 0xff), bit.band(bit.rshift(to, shift), 0xff)
                rgb = rgb + bit.lshift(floor(a + (b - a) * f + 0.5), shift)
            end
            local letter = string.char(first + i - 1)
            scene_hl[letter] = "DashScene_" .. letter:byte()
            api.nvim_set_hl(0, scene_hl[letter], { fg = rgb })
        end
    end
end

--------------------------------------------------------------------------------
-- 画面生成内核（无外部 upvalue，既能在主线程算首帧，也能被序列化进 uv worker 后台线程）
--------------------------------------------------------------------------------
local CELL = 3 -- 一个盲文字符占的字节数
local SCENE_VERSION = 45 -- 改了下面的画法就加一，让旧缓存作废

local function worker_render(W, H, clear_x1, clear_y1, spin, tilt, rot)
    local ctx = _G._dash_galaxy_ctx
    if not ctx then
        local b = require("bit")
        local fl, sq, sin, cos, exp, log, atan2 =
            math.floor, math.sqrt, math.sin, math.cos, math.exp, math.log, math.atan2
        local mx, mn, ch, cat = math.max, math.min, string.char, table.concat
        local BAYER = { 0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5 }
        local DOT = { 0x01, 0x08, 0x02, 0x10, 0x04, 0x20, 0x40, 0x80 }
        local salient = { S = 3, t = 2, x = 1, y = 1, z = 2 }
        local braille = {}
        for bits = 0, 255 do
            braille[bits] = ch(0xE2, 0xA0 + b.rshift(bits, 6), 0x80 + b.band(bits, 63))
        end

        local function dither(x, y, v)
            return v > (BAYER[(fl(y) % 4) * 4 + fl(x) % 4 + 1] + 0.5) / 16
        end
        local function hash(i, j)
            local n = sin(i * 127.1 + j * 311.7) * 43758.5453
            return n - fl(n)
        end
        local function noise(x, y)
            local xi, yi = fl(x), fl(y)
            local fx, fy = x - xi, y - yi
            fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
            local na, nb, nc, nd = hash(xi, yi), hash(xi + 1, yi), hash(xi, yi + 1), hash(xi + 1, yi + 1)
            return na + (nb - na) * fx + (nc - na) * fy + (na - nb - nc + nd) * fx * fy
        end
        local function fbm(x, y)
            return (noise(x, y) + 0.5 * noise(2 * x + 5.2, 2 * y + 3.1) + 0.25 * noise(4 * x + 1.7, 4 * y + 9.3))
                / 1.75
        end

        ctx = function(w_cells, h_cells, cx1, cy1, sp, tl, rt)
            local Wd, Hd = w_cells * 2, h_cells * 4
            local cx, cy = Wd * 0.65, Hd * 0.52
            local unit = mn(Hd / 80, Wd * 0.6 / 104) * 1.22
            local TILT = tl or 0.52
            local ROT = rt or -0.32
            local PITCH = 0.36
            local SPIN = 0.9 + (sp or 0)
            local cr, sr = cos(ROT), sin(ROT)
            local cs, ss = cos(-SPIN), sin(-SPIN)

            local bright = {}
            for i = 1, 90 do
                local rad = 4 + hash(i, 1.7) * 40
                local a = log(rad) / PITCH + (hash(i, 4.3) - 0.5) * 0.7 + SPIN
                for s_idx = 1, 2 do
                    local side = s_idx == 1 and 1 or -1
                    local u, w = cos(a) * rad * side, sin(a) * rad * TILT * side
                    local x, y = fl(cx + (u * cr - w * sr) * unit), fl(cy + (u * sr + w * cr) * unit)
                    if x >= 0 and x < Wd and y >= 0 and y < Hd then
                        bright[y * 4096 + x] = true
                    end
                end
            end

            local function sample(x, y)
                local dx, dy = (x - cx) / unit, (y - cy) / unit
                local u, w = dx * cr + dy * sr, (-dx * sr + dy * cr) / TILT
                local rad = sq(u * u + w * w) + 0.001
                local gu, gw = u * cs - w * ss, u * ss + w * cs
                local phase = 2 * (atan2(gw, gu) - log(rad) / PITCH)
                local arm = (0.5 + 0.5 * cos(phase)) ^ 2.8
                local lane = (0.5 + 0.5 * cos(phase + 0.9)) ^ 6
                local clump = 0.5 + (fbm(gu * 0.18 + 40, gw * 0.18) + fbm(-gu * 0.18 + 40, -gw * 0.18) - 1) * 0.72
                local bulge = exp(-rad / 6) * 1.4
                local disk = exp(-rad / 19) * (0.1 + 1.9 * arm * (0.45 + clump)) * (1 - 0.5 * lane * mn(1, rad / 8))
                local I = mn(1, bulge + disk * 1.6)
                local fade = mx(0, mn(1, mx(x - cx1, y - cy1) / (Wd * 0.2)))
                fade = fade * fade
                I = I * fade

                if I < 0.07 then
                    local fx, fy = fl(x), fl(y)
                    local star = hash(fx * 1.31, fy * 2.17)
                    if star < 0.006 then
                        return star < 0.0009 and "S" or star < 0.0016 and "t" or "s"
                    end
                    if
                        hash((fx - 1) * 1.31, fy * 2.17) < 0.0003
                        or hash((fx + 1) * 1.31, fy * 2.17) < 0.0003
                        or hash(fx * 1.31, (fy - 1) * 2.17) < 0.0003
                        or hash(fx * 1.31, (fy + 1) * 2.17) < 0.0003
                    then
                        return "S"
                    end
                    local haze = fbm(x / unit * 0.022 + 3, y / unit * 0.03 + 8)
                    if haze > 0.46 and dither(x, y, (haze - 0.46) * 0.9 * fade) then
                        return haze > 0.62 and "v" or "u"
                    end
                    return nil
                end
                if bright[fl(y) * 4096 + fl(x)] then
                    return "S"
                end
                if not dither(x, y, (0.3 + I * 1.35) * mn(1, fade * 1.6)) then
                    return nil
                end
                if rad < 8 + (dither(x + 1, y + 2, 0.5) and 3 or 0) then
                    return ch(65 + mx(0, mn(7, fl((1 - (rad / 11) ^ 1.6) * 8.5))))
                end
                if arm > 0.6 and clump > 0.63 and rad > 10 then
                    return ch(120 + mn(2, fl((clump - 0.63) * 30)))
                end
                local level = I * 1.25 + mx(0, bulge / (bulge + disk + 0.001) - 0.3) * 0.4
                if rad > 30 + (dither(x + 2, y + 1, 0.5) and 9 or 0) then
                    return ch(107 + mn(5, fl(level * 3.2 * 6)))
                end
                return ch(97 + mn(9, fl(level * 10)))
            end

            local text, color = {}, {}
            local row_text, row_color, count = {}, {}, {}
            for r = 0, h_cells - 1 do
                for c = 0, w_cells - 1 do
                    local bits = 0
                    for k in pairs(count) do
                        count[k] = nil
                    end
                    for i = 0, 7 do
                        local col = sample(c * 2 + i % 2 + 0.5, r * 4 + fl(i / 2) + 0.5)
                        if col then
                            bits = bits + DOT[i + 1]
                            count[col] = (count[col] or 0) + 1
                        end
                    end
                    local best, score = " ", 0
                    for col, n in pairs(count) do
                        n = n + (salient[col] or 0)
                        if n > score or (n == score and col < best) then
                            best, score = col, n
                        end
                    end
                    row_text[c + 1], row_color[c + 1] = braille[bits], best
                end
                text[r + 1] = cat(row_text, "", 1, w_cells)
                color[r + 1] = cat(row_color, "", 1, w_cells)
            end
            return cat(text, "\n"), cat(color, "\n")
        end
        _G._dash_galaxy_ctx = ctx
    end
    return ctx(W, H, clear_x1, clear_y1, spin, tilt, rot)
end

-- 首帧按「窗口大小 + 菜单位置」缓存在一个小文件里：第一次（或窗口大小变了）现算，之后秒开直读。
local cache_path = vim.fn.stdpath("cache") .. "/dashboard-scene.txt"
local legacy_frames_path = vim.fn.stdpath("cache") .. "/dashboard-frames.txt"

local function initial_scene(W, H, clear)
    local key = ("v%d %d %d %d %d"):format(SCENE_VERSION, W, H, clear.x1, clear.y1)
    local file = io.open(cache_path)
    if file then
        local cached = file:read("*l") == key and vim.split(file:read("*a"), "\n", { plain = true })
        file:close()
        if cached and #cached >= H * 2 then
            return vim.list_slice(cached, 1, H), vim.list_slice(cached, H + 1, H * 2)
        end
    end
    local text_blob, color_blob = worker_render(W, H, clear.x1, clear.y1, 0, BASE_TILT, BASE_ROT)
    file = io.open(cache_path, "w")
    if file then
        file:write(key, "\n", text_blob, "\n", color_blob, "\n")
        file:close()
    end
    return vim.split(text_blob, "\n", { plain = true }), vim.split(color_blob, "\n", { plain = true })
end

--------------------------------------------------------------------------------
-- 排版和交互
--------------------------------------------------------------------------------
local ns = api.nvim_create_namespace("config.dashboard")
-- marks[行号（0 起）] = { { 起始列, 结束列, 高亮组 }, … }：每一行要上的颜色。
local state = {
    buf = nil,
    rows = {},
    marks = {},
    label_col = 0,
    startup_ms = nil,
    menu = nil,
    paused = false,
    rendering = false,
    spin = 0,
    boost = 0,
    tilt = BASE_TILT,
    rot = BASE_ROT,
    target_tilt = BASE_TILT,
    target_rot = BASE_ROT,
}

-- 颜色在重绘时才挂到屏幕上看得见的行（临时标记），不在缓冲区里存成持久标记：
-- 一帧画面有约 2000 段颜色，每帧删了再建一遍要 5 ms，这样做几乎不花时间。
api.nvim_set_decoration_provider(ns, {
    on_win = function(_, _, buf)
        return buf == state.buf
    end,
    on_range = function(_, _, buf, start_row, _, end_row, end_col)
        local last_row = end_col == 0 and (end_row - 1) or end_row
        for row = start_row, last_row do
            local row_marks = state.marks[row]
            if row_marks then
                for _, m in ipairs(row_marks) do
                    api.nvim_buf_set_extmark(buf, ns, row, m[1], { end_col = m[2], hl_group = m[3], ephemeral = true })
                end
            end
        end
    end,
})

-- 当前目录所在仓库的分支：直接读 .git/HEAD，不启动 git 进程。
local function cwd_branch()
    local root = vim.fs.root(vim.fn.getcwd(), ".git")
    local file = root and io.open(root .. "/.git/HEAD")
    if not file then
        return nil
    end
    local head = file:read("*l") or ""
    file:close()
    return head:match("^ref: refs/heads/(.+)$") or head:sub(1, 7)
end

-- 菜单的各行：每行是若干段 { 文字, 高亮 }。返回行的列表和每个菜单项所在的行号。
local function menu_lines(spaced)
    local where = vim.fn.fnamemodify(vim.fn.getcwd(), ":~")
    if width(where) > MENU_WIDTH - 12 then
        where = vim.fn.pathshorten(where)
    end
    if width(where) > MENU_WIDTH - 12 then
        where = "…" .. where:sub(-(MENU_WIDTH - 14))
    end
    local branch = cwd_branch()
    if branch then
        where = where .. "  " .. icons.branch .. " " .. branch
    end
    local v = vim.version()
    -- info = false：只数个数，不去查每个插件的 git 信息（那样要几十毫秒）。
    local plugins = #vim.pack.get(nil, { info = false })
    local version = ("v%d.%d.%d"):format(v.major, v.minor, v.patch)
    local stats = ("%d plugins · %.1f ms · %s"):format(plugins, state.startup_ms or 0, version)

    local lines, item_rows = {}, {}
    local function push(...)
        lines[#lines + 1] = { ... }
    end
    push({ where, "DashDim" })
    push()
    for i, item in ipairs(items) do
        local gap = MENU_WIDTH - 3 - width(item.label) - width(item.key)
        push({ item.icon .. "  ", "DashIcon" }, { item.label, "DashLabel" }, { (" "):rep(gap) }, { item.key, "DashKey" })
        item_rows[i] = #lines
        if spaced and i < #items then
            push()
        end
    end
    push()
    push({ quote, "DashQuote" })
    push({ stats, "DashDim" })
    return lines, item_rows
end

local function layout_metrics(W, H)
    local with_scene = W >= MIN_WIDTH and H >= MIN_HEIGHT
    if not state.menu then
        state.menu = { menu_lines(H >= 36) }
        define_colors()
    end
    local lines, item_rows = state.menu[1], state.menu[2]
    local left = with_scene and max(6, floor(W * 0.07)) or max(0, floor((W - MENU_WIDTH) / 2))
    local top = with_scene and max(3, floor(H * 0.12)) or max(0, floor((H - #lines) / 2))
    local clear = { x1 = (left + MENU_WIDTH) * 2 + 6, y1 = (top + #lines) * 4 }
    return with_scene, lines, item_rows, left, top, clear
end

-- 将给定的盲文行与颜色行合成进启动页缓冲区。
local function paint(W, H, lines, item_rows, left, top, text, color)
    local buf = state.buf
    if not (buf and api.nvim_buf_is_valid(buf)) then
        return
    end
    local out, marks = {}, {}
    state.rows = {}
    for r = 1, H do
        local segments = lines[r - top]
        local art, colors = text and text[r], color and color[r]
        local str, pos, row_marks = "", 0, {}
        marks[r - 1] = row_marks
        local function add_art(a, b)
            if not art or b < a then
                if not art then
                    str = str .. (" "):rep(max(0, b - a + 1))
                end
                return
            end
            local base, start = #str - (a - 1) * CELL, a
            for c = a + 1, b + 1 do
                if c > b or colors:byte(c) ~= colors:byte(start) then
                    local hl = scene_hl[colors:sub(start, start)]
                    if hl then
                        row_marks[#row_marks + 1] = { base + (start - 1) * CELL, base + (c - 1) * CELL, hl }
                    end
                    start = c
                end
            end
            str = str .. art:sub((a - 1) * CELL + 1, b * CELL)
        end

        if segments then
            add_art(1, left)
            pos = #str
            local cells = 0
            for _, seg in ipairs(segments) do
                if seg[2] then
                    row_marks[#row_marks + 1] = { #str, #str + #seg[1], seg[2] }
                end
                str = str .. seg[1]
                cells = cells + width(seg[1])
            end
            str = str .. (" "):rep(max(0, MENU_WIDTH - cells))
            add_art(left + max(MENU_WIDTH, cells) + 1, W)
            for i, row in ipairs(item_rows) do
                if row == r - top then
                    state.rows[i] = r
                    state.label_col = pos + #items[i].icon + 2
                end
            end
        else
            add_art(1, W)
        end
        out[r] = str
    end

    state.marks = marks
    vim.bo[buf].modifiable = true
    api.nvim_buf_set_lines(buf, 0, -1, false, out)
    vim.bo[buf].modifiable = false
end

-- 打开或窗口变化后的完整同步重画。
local function render_initial()
    local buf = state.buf
    if not buf then
        return
    end
    local win = vim.fn.bufwinid(buf)
    if win == -1 then
        return
    end
    state.menu = nil
    local W, H = api.nvim_win_get_width(win), api.nvim_win_get_height(win)
    local with_scene, lines, item_rows, left, top, clear = layout_metrics(W, H)
    local text, color
    if with_scene then
        text, color = initial_scene(W, H, clear)
    end
    paint(W, H, lines, item_rows, left, top, text, color)
end

-- 光标只停在菜单项上；切换菜单项时联动调整星系盘面的目标视差倾角。
local function current_item()
    local row = api.nvim_win_get_cursor(0)[1]
    local best, distance = 1, math.huge
    for i, r in ipairs(state.rows) do
        if abs(r - row) < distance then
            best, distance = i, abs(r - row)
        end
    end
    return best
end

local function update_parallax(index)
    local norm = ((index - 1) / max(1, #items - 1)) - 0.5 -- -0.5 .. +0.5
    state.target_tilt = BASE_TILT + norm * 0.11
    state.target_rot = BASE_ROT - norm * 0.07
end

local function goto_item(index)
    index = max(1, min(#items, index))
    update_parallax(index)
    if state.rows[index] then
        api.nvim_win_set_cursor(0, { state.rows[index], state.label_col })
    end
end

-- 后台多线程动画：worker 算完一帧后切回主线程贴图；若上一帧尚未算完则自动跳帧不堆积。
local timer
local pending_frame
local work = vim.uv.new_work(worker_render, function(text_blob, color_blob)
    pending_frame = { text_blob, color_blob }
    vim.schedule(function()
        state.rendering = false
        local frame_data = pending_frame
        pending_frame = nil
        local buf = state.buf
        if not (frame_data and timer and buf and api.nvim_buf_is_valid(buf)) then
            return
        end
        if state.paused or api.nvim_get_current_buf() ~= buf or api.nvim_get_mode().mode ~= "n" then
            return
        end
        local win = vim.fn.bufwinid(buf)
        if win == -1 then
            return
        end
        local W, H = api.nvim_win_get_width(win), api.nvim_win_get_height(win)
        local with_scene, lines, item_rows, left, top = layout_metrics(W, H)
        if not with_scene then
            return
        end
        local text = vim.split(frame_data[1], "\n", { plain = true })
        local color = vim.split(frame_data[2], "\n", { plain = true })
        if #text ~= H or #color ~= H then
            return
        end
        local item = current_item()
        paint(W, H, lines, item_rows, left, top, text, color)
        if state.rows[item] then
            api.nvim_win_set_cursor(0, { state.rows[item], state.label_col })
        end
    end)
end)

local function stop_animation()
    if timer then
        timer:stop()
        timer:close()
        timer = nil
    end
end

local function start_animation()
    if not ANIMATE or timer then
        return
    end
    timer = assert(vim.uv.new_timer())
    timer:start(
        250,
        floor(1000 / FPS),
        vim.schedule_wrap(function()
            local buf = state.buf
            if not timer then
                return
            end
            if not (buf and api.nvim_buf_is_valid(buf)) then
                return stop_animation()
            end
            if state.rendering or state.paused or api.nvim_get_current_buf() ~= buf or api.nvim_get_mode().mode ~= "n" then
                return
            end
            local win = vim.fn.bufwinid(buf)
            if win == -1 then
                return
            end
            local W, H = api.nvim_win_get_width(win), api.nvim_win_get_height(win)
            local with_scene, _, _, _, _, clear = layout_metrics(W, H)
            if not with_scene then
                return
            end
            -- 推进相位（双旋臂对称，转 π 弧度正好循环）与阻尼视差。
            state.spin = (state.spin + BASE_SPEED + state.boost) % math.pi
            state.boost = state.boost * 0.90
            if state.boost < 0.0002 then
                state.boost = 0
            end
            state.tilt = state.tilt + (state.target_tilt - state.tilt) * 0.22
            state.rot = state.rot + (state.target_rot - state.rot) * 0.22

            state.rendering = true
            work:queue(W, H, clear.x1, clear.y1, state.spin, state.tilt, state.rot)
        end)
    )
end

local function open()
    -- 顺手清理旧版遗留的多帧大缓存文件（如果存在）。
    pcall(os.remove, legacy_frames_path)

    local buf = api.nvim_get_current_buf()
    state.buf = buf
    state.startup_ms = state.startup_ms or (vim.uv.hrtime() - vim.g.config_start) / 1e6

    vim.bo[buf].buftype = "nofile"
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].buflisted = false
    vim.bo[buf].swapfile = false
    vim.bo[buf].filetype = "dashboard"
    for name, value in pairs({
        number = false,
        relativenumber = false,
        cursorline = false,
        list = false,
        wrap = false,
        foldenable = false,
    }) do
        vim.wo[0][0][name] = value
    end

    render_initial()
    goto_item(1)

    local function nmap(lhs, rhs)
        vim.keymap.set("n", lhs, rhs, { buf = buf, nowait = true, silent = true })
    end
    for _, item in ipairs(items) do
        nmap(item.key, item.action)
    end
    -- 隐藏彩蛋：按 w 给星系注入一次曲速角动量脉冲。
    nmap("w", function()
        state.boost = min(0.32, state.boost + 0.16)
    end)
    nmap("<CR>", function()
        items[current_item()].action()
    end)
    for _, key in ipairs({ "j", "<Down>", "<Tab>", "<C-n>" }) do
        nmap(key, function()
            goto_item(current_item() + 1)
        end)
    end
    for _, key in ipairs({ "k", "<Up>", "<S-Tab>", "<C-p>" }) do
        nmap(key, function()
            goto_item(current_item() - 1)
        end)
    end

    local group = api.nvim_create_augroup("ConfigDashboard", { clear = true })
    -- 窗口大小或配色变化时重新排版；鼠标点到别处时把光标拉回最近的菜单项。
    api.nvim_create_autocmd({ "VimResized", "WinResized", "ColorScheme" }, {
        group = group,
        callback = function()
            if not api.nvim_buf_is_valid(buf) then
                return true
            end
            if vim.fn.bufwinid(buf) == -1 then
                return
            end
            local index = api.nvim_get_current_buf() == buf and current_item() or 1
            render_initial()
            if api.nvim_get_current_buf() == buf then
                goto_item(index)
            end
        end,
    })
    api.nvim_create_autocmd("CursorMoved", {
        group = group,
        buf = buf,
        callback = function()
            goto_item(current_item())
        end,
    })
    api.nvim_create_autocmd({ "FocusLost", "FocusGained" }, {
        group = group,
        callback = function(event)
            state.paused = event.event == "FocusLost"
        end,
    })
    api.nvim_create_autocmd("BufWipeout", {
        group = group,
        buf = buf,
        callback = function()
            stop_animation()
            state.marks = {}
        end,
    })
    start_animation()
end

-- 只在「不带文件、不带管道输入」启动时出现。
api.nvim_create_autocmd("VimEnter", {
    group = api.nvim_create_augroup("ConfigDashboardOpen", { clear = true }),
    once = true,
    nested = true,
    callback = function()
        local buf = api.nvim_get_current_buf()
        if vim.fn.argc() > 0 or api.nvim_buf_get_name(buf) ~= "" or vim.bo[buf].modified then
            return
        end
        if api.nvim_buf_line_count(buf) > 1 or api.nvim_buf_get_lines(buf, 0, 1, false)[1] ~= "" then
            return
        end
        open()
    end,
})
