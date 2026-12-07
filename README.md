# nvim.setting

一套给 **Neovim 0.12+** 的个人配置：19 个插件，每个只做一件事，没有打包型插件；全部配置是 12 个 Lua 文件。

- **没有下巴**：没有状态栏、没有命令行那一行、没有标签栏，屏幕上下都是代码。
- **全浮动**：状态信息在每个窗口右上角的胶囊里；按 `:` 时命令行在屏幕中上方浮出；通知是右上角的小卡片；普通消息在右下角出现几秒后消失。
- **Catppuccin 配色**：只用 Mocha。
- **手写而不是插件**：启动页（会转动的星系）、通知卡片、行号列、输入框、关闭文件、窗口放大，都是配置里的 Lua。
- **Doom Emacs 式的工作流**：空格键 + 按键提示；切换项目（`<leader>pp`）、一个标签页一个工作区、退出时自动保存会话下次一键恢复、Magit 式的 Git 面板（`<leader>gg`）。对照表见[和 Doom Emacs 对照](#和-doom-emacs-对照)。
- **快**：启动约 30 ms。补全、Git 标记与面板、缩进线在第一屏画出来之后才加载；超过 1 MB 的文件自动关掉语法树，打开和移动不卡。

## 安装

**1. 外部程序**

| 必需 | 用途 |
| --- | --- |
| Neovim 0.12 以上 | 插件管理用的是内置的 `vim.pack` |
| `git` | 下载插件 |
| `fzf`、`rg`、`fd` | 搜索 |
| Nerd Font 字体 | 图标；作者用的是 Maple Mono NF CN |
| `tree-sitter-cli`、C 编译器 | 安装语法解析器 |

可选：`zoxide`（跳常用目录）、各语言的语言服务（见 [LSP](#lsp)）、`fish`（装了就作为 nvim 里的 shell）。

macOS 用 Homebrew 装（含可选的 zoxide，字体另装）：

```sh
brew install neovim git fzf ripgrep fd tree-sitter-cli zoxide
```

**2. 下载配置**

```sh
mv ~/.config/nvim ~/.config/nvim.bak 2>/dev/null   # 有旧配置先挪开
git clone git@github.com:BriceLucifer/nvim.setting.git ~/.config/nvim
```

**3. 第一次打开**

```sh
nvim
```

第一次启动会按 `nvim-pack-lock.json` 里记录的版本自动下载全部插件，等它跑完后 `:restart`。然后在 nvim 里运行一次：

```vim
:TSInstallDefaults
```

装好常用语言的语法解析器（列表在 `code.lua` 的 `M.languages`）。

**4. 改语言服务路径**

`code.lua` 里各语言服务用的是作者机器上的绝对路径。找不到的会自动跳过，不报错；要用哪个，就把它的 `cmd` 改成你机器上的路径。

## 最常用的键

`<leader>` 是**空格键**：`<leader>ff` 就是依次按 `空格`、`f`、`f`。按下空格停 0.2 秒，右下角会列出可用的按键。

| 按键 | 作用 |
| --- | --- |
| `<leader>ff` / `<leader>fg` | 按文件名找文件 / 在所有文件里搜文字 |
| `<leader><leader>` | 在已打开的文件之间切换（没有标签栏，靠它） |
| `<leader>pp` | 切换项目：新开一个工作区，目录设成项目根目录，接着找文件 |
| 启动页 `s` / `<leader>tl` | 恢复上次退出时的全部工作区和文件 |
| `<leader>gg` | Git 面板（Neogit）：暂存、提交、推送、看历史；面板里按 `?` 看全部按键 |
| `-` / `<leader>e` | 文件管理：原地打开所在目录 / 浮窗打开 |
| `s` + 几个字符 | 跳到屏幕上任意位置 |
| `gd` / `K` / `grn` | 跳到定义 / 看文档 / 重命名（需要 LSP） |
| `ysiw"` / `cs"'` / `ds"` | 给单词加引号 / 把 `"` 换成 `'` / 去掉引号 |
| `<leader>sv` / `<leader>sh` | 左右分屏 / 上下分屏 |
| `Ctrl-h` `j` `k` `l` | 在窗口之间移动 |
| `]c` / `[c`、`<leader>gp` | 跳到下一处 / 上一处 Git 修改、预览修改 |
| `<leader>w` / `<leader>q` | 保存 / 退出 |
| `<leader>n` / `<leader>m` | 翻看通知历史 / 消息历史 |
| `<leader>u` | 撤销历史树，可以回到任意一次修改 |
| `<leader>fk` | 忘了按键时搜索所有快捷键 |
| `<leader>?` | 只看当前文件专属的按键（LSP、oil 里的那些） |

### 忘了按键、想查手册

| 想做什么 | 怎么做 |
| --- | --- |
| 找某个功能是哪个键 | `<leader>fk`，中文、英文都能搜，比如"预览"或 `git`。补全菜单的键（`Ctrl-f`、`Ctrl-l`…）说明只有英文，搜 `blink`；而且要在这个文件里进过一次插入模式才搜得到 |
| 看某一组有哪些键 | 按 `<leader>` 再按组名字母停一下，比如 `<leader>g` 列出 Git 相关的 |
| 看某个键定义在哪 | `:verbose map <leader>gp`，显示绑定的动作和所在文件、行号 |
| 搜帮助手册 | `<leader>fh`，Neovim 自带的和所有插件的都在里面 |
| 直接打开某个手册 | `:h gitsigns`、`:h oil`、`:h blink-cmp`、`:h flash.nvim`、`:h vim.pack` |
| 查内置按键 | `:h index` 是总表；查单个键加模式前缀：`:h i_CTRL-N`（`i_` 插入、`v_` 可视、`c_` 命令行，普通模式不加） |

帮助文档里：光标移到链接词上按 `Ctrl-]` 跳过去，`Ctrl-o` 返回，`/` 搜索，`:q` 关闭。

## 界面

**右上角的胶囊**（每个窗口一个），从左到右：

1. 模式色块（`NOR` `INS` `VIS` `CMD`…），颜色随模式变。
2. 正在发生的事：录制宏（`@a`）、选区大小、搜索位置（`2/6`），只在发生时出现。
3. 诊断数量：错误、警告、提示。
4. Git 改动行数：新增、修改、删除。
5. 分支名、正在生效的语言服务名（如 `clangd`）。
6. 工作区：不止一个标签页时出现，如 `2/3 fp`：第 2 个、共 3 个、项目目录名。
7. 最右边永远是图标和文件名；未保存时文件名变色并带 `●`；两个打开的文件同名时前面带上级目录。

其他窗口的胶囊只有图标和文件名，颜色压暗。窗口第一行文字较长时，胶囊从右往左依次省略工作区、语言服务、分支、Git、诊断，只留模式和文件名；还放不下、光标又在第一行时，整个隐藏。

**命令行**：按 `:` 或 `/` 时在屏幕中上方浮出一个圆角小窗，补全菜单跟在它下面。只有"保存吗？是 / 否 / 取消"这类确认留在底部。小窗左上角的标题随输入变化：Lua、Shell（`:!`）、Help、Substitute（`:s` `:%s`）、Global（`:g` `:v`）、Normal（`:norm`）、Search，其余是 CmdLine；规则在 `ui.lua` 的 `cmdline_titles`。

**通知**：右上角的圆角卡片，排在胶囊下面，多条往下叠，几秒后消失；警告和错误的边框带颜色。语言服务加载项目的进度是一张原地更新的卡片。

**消息**：`:echo`、`:w` 之类的提示出现在右下角，几秒后消失。命令的输出（`:!ls`、`:ls`、`:marks`、`<leader>n` 通知历史）进可以翻页的窗口，看完按 `q` 关闭；其他输出太长时（比如 `:map`）也会展开成这样的窗口。

**启动页**：不带文件打开 nvim 时出现，一个慢慢转动的星系，菜单在左上方。按菜单项右边的字母直接执行，或 `j` / `k` 移动后按 `Enter`。菜单和 Doom 的启动页对应：`r` 最近文件、`s` 恢复上次会话、`p` 打开项目。

- 画好的帧缓存在 `~/.cache/nvim/dashboard-frames.txt`。输命令、终端失去焦点时停转，离开启动页后不占 CPU。
- 不想要动画：`dashboard.lua` 顶部 `ANIMATE = false`。窗口小于 96×26 时只显示菜单。

**行号列**：行号右边的细条是 Git 修改（绿 新增 / 黄 修改 / 红 删除）。只有当前窗口显示相对行号。上下分屏之间的横线就是分隔线。

**看不见的字符**：Tab 显示成 `»`，行尾多余的空格显示成 `·`，混进来一眼就能看到。Go 和 Makefile 规定用 Tab 缩进，那里的 Tab 不显示。

## 全部快捷键

### 总览：空格键（leader）

按 `<leader>` 再按组名字母停一下，右下角会列出这一组的全部按键。大写字母和小写是不同的键（`<leader>pF` ≠ `<leader>pf`）。

| 按键 | 分组 | 组里的键 |
| --- | --- | --- |
| `<leader><leader>` | 切换已打开的文件 | |
| `<leader>,` | 本工作区的文件 | 只列出当前工作区（项目）目录下已打开的文件 |
| `<leader>/` | 项目内搜索 | 在当前文件所在项目里搜文字 |
| `<leader>f` | 查找 | `f` 文件 · `g` 文字 · `w` 光标下的词 · `b` 已打开的文件 · `r` 最近文件 · `l` 上次的搜索 · `z` 常去的目录 · `h` 帮助 · `k` 快捷键 · `c` 命令 · `R` 搜索替换 |
| `<leader>p` | 项目 | `p` 切换项目 · `f` 项目内找文件 · `F` 在别的项目里找文件 · `r` 项目内最近文件 · `t` 项目里的 TODO · `a` 添加 · `d` 移除 · `k` 关闭项目内的文件 |
| `<leader>t` | 工作区 / 会话 | `t` 切换工作区 · `n` 新建 · `c` 关闭 · `o` 只留当前 · `l` 恢复上次会话 · `L` 选一个会话恢复 · `s` 保存会话 · `S` 会话另存为 |
| `<leader>g` | Git | `g` Git 面板 · `c` 提交 · `l` 提交历史 · `L` 这个文件的提交历史 · `F` 拉取远端 · `D` 并排看全部改动 · `T` 文件时间机器 · `p` / `i` 预览这一处修改 · `s` / `S` 暂存这一处 / 整个文件 · `U` 取消暂存整个文件 · `r` / `R` 还原这一处 / 整个文件 · `b` / `B` 行 / 文件的作者 · `t` 开关行尾作者 · `d` 对比这个文件 |
| `<leader>s` | 窗口 | `v` 左右分屏 · `h` 上下分屏 · `c` 关闭 · `o` 只留当前 · `e` 均分 · `z` 放大 / 恢复 · `H` `J` `K` `L` 挪分隔线 |
| `<leader>b` | 缓冲区 | `d` 关闭当前文件 · `o` 关闭其他文件 |
| `<leader>l` | LSP（挂上语言服务后才有） | `f` 格式化 · `h` 内联提示 · `e` 本行诊断 · `d` / `D` 文件 / 项目诊断 · `s` / `S` 文件 / 项目符号 · `t` 开关 LSP |
| `<leader>a` | 参数 | `n` / `p` 与下一个 / 上一个参数交换 |
| 单键 | | `w` 保存 · `q` 退出 · `e` / `E` 文件管理（所在目录 / 工作目录）· `u` 撤销历史树 · `m` 消息历史 · `n` 通知历史 · `?` 当前文件专属的按键 |
| `<leader>p`（选中后） | | 粘贴覆盖选区，被覆盖的文字不进剪贴板 |

### 总览：不带空格的键

| 按键 | 作用 |
| --- | --- |
| `-` | 打开当前文件所在目录（oil） |
| `s` / `S` | 屏幕内跳转 / 按代码结构选中 |
| `]c` `[c` · `]d` `[d` | 下 / 上一处 Git 修改 · 下 / 上一个诊断 |
| `]b` `[b` · `]t` `[t` | 下 / 上一个打开的文件 · 下 / 上一个工作区（标签页）；`2gt` 直接去第 2 个 |
| `]f` `[f` `]F` `[F` · `]k` `[k` | 函数开头 / 结尾 · 类 |
| `Ctrl-h` `j` `k` `l` | 在窗口之间移动 |
| `gd` `gD` `K` `grn` `gra` `grr` | 定义、声明、文档、重命名、代码操作、引用（需要 LSP） |
| `ys` `cs` `ds` | 加 / 换 / 删包围符号 |
| `af` `if` `ac` `aa` `al` `ai` `ih` | 文本对象：函数、类、参数、循环、条件、Git 修改块 |
| `J` / `K`（选中后） | 上下移动选中的行 |
| `Esc` · `Esc` `Esc`（终端里） | 清除搜索高亮 · 退出终端模式 |

### 文件管理（oil）

目录是一个可以编辑的缓冲区：改名就改那一行的字，删除就 `dd`，新建就写一行新名字（以 `/` 结尾是目录），移动就剪切粘贴到另一个目录。**`:w` 之后才真正生效**，删除的文件进废纸篓。

| 按键 | 作用 |
| --- | --- |
| `-` | 打开当前文件所在目录；在目录里再按是回上级 |
| `<leader>e` / `<leader>E` | 浮窗打开所在目录 / 工作目录 |
| `Enter` | 进入目录 / 打开文件 |
| `Ctrl-v` / `Ctrl-s` / `Ctrl-t` | 在左右分屏 / 上下分屏 / 新标签页里打开 |
| `Ctrl-p` | 预览 |
| `g.` | 显示 / 隐藏以 `.` 开头的文件 |
| `gs` / `gx` | 换排序方式 / 用系统程序打开 |
| `Ctrl-r` | 刷新 |
| `q` | 关闭；`g?` 看全部按键 |

### 搜索

| 按键 | 作用 |
| --- | --- |
| `<leader>ff` | 按文件名找文件 |
| `<leader>fg` | 在所有文件里搜文字 |
| `<leader>fw` | 搜索光标下的这个词 |
| `<leader>fb` 或 `<leader><leader>` | 已打开的文件 |
| `<leader>fr` | 最近打开过的文件 |
| `<leader>fl` | 回到上一次搜索的结果 |
| `<leader>fz` | 用 zoxide 跳到常去的目录（也可以 `:Z 关键词`） |
| `<leader>fh` / `<leader>fk` / `<leader>fc` | 搜索帮助文档 / 快捷键 / 命令 |
| `<leader>fR` | 批量搜索替换面板（大写 R） |

搜索窗口是 Telescope 的版式，底下跑的是 fzf。窗口里 `Ctrl-d` / `Ctrl-u` 滚动预览，`Ctrl-v` / `Ctrl-x` / `Ctrl-t` 在左右分屏 / 上下分屏 / 新标签页里打开，`Ctrl-q` 把全部结果送进 quickfix。**例外**：已打开文件的列表（`<leader><leader>`）里，`Ctrl-d` 是关闭选中的文件。

替换面板里 `空格 r` 执行替换，`空格 c` 关闭，`g?` 看帮助。**替换前先看清预览。**

### 窗口、文件、标签页

| 按键 | 作用 |
| --- | --- |
| `<leader>sv` / `<leader>sh` | 左右分屏 / 上下分屏 |
| `Ctrl-h` `Ctrl-j` `Ctrl-k` `Ctrl-l` | 切到左 / 下 / 上 / 右边的窗口 |
| `<leader>sc` / `<leader>so` | 关掉当前窗口 / 只留当前窗口 |
| `<leader>se` | 所有窗口一样大 |
| `<leader>sz` | 临时放大当前窗口，再按一次恢复 |
| `<leader>sH` `sL` `sK` `sJ` | 把分隔线往左 / 右 / 上 / 下挪 |
| `]b` / `[b`（或 `Shift-Tab`） | 下一个 / 上一个打开的文件 |
| `<leader>bd` | 关闭当前文件，保留窗口布局；没保存会问你 |
| `<leader>bo` | 关闭其他文件 |
| `<leader>tn` / `<leader>tc` / `<leader>to` | 新建 / 关闭 / 只留当前标签页（工作区） |
| `]t` / `[t` | 下一个 / 上一个标签页 |

### 项目、工作区、会话

对应 Doom Emacs 的 projectile、workspaces 和会话保存，代码在 `workspace.lua`。

- **项目**：从文件往上找，最近的含有 `.git`（或 `.projectile`、`.hg`、`.jj`）的目录；`~/Nexus` 下的每个子目录也算（`workspace.lua` 顶部的 `SEARCH_PATH`）。打开过文件的项目自动记进列表，最近用过的排在前面。不是仓库的目录，在里面放一个空的 `.projectile` 文件，或者 `<leader>pa` 手动加。
- **工作区**：一个标签页就是一个工作区，用 `:tcd` 绑定到一个项目目录，在它里面 `<leader>ff`、`<leader>fg`、`<leader>E` 都以这个目录为准。名字就是目录名，显示在胶囊里（如 `2/3 fp`）。
- **会话**：退出 nvim 时自动保存全部工作区：标签页、各自的目录、分屏、打开的文件。下次在启动页按 `s`（或 `<leader>tl`）恢复。用 `nvim 某个文件` 打开（包括 `git commit` 调起的编辑器）时退出不保存，免得一次临时编辑盖掉上次的工作现场。

| 按键 | 作用 |
| --- | --- |
| `<leader>pp` | 切换项目：已经有工作区开着它就切过去；否则新开一个工作区（当前标签页是空的就直接用），接着找文件 |
| `<leader>pf` / `<leader>pr` | 在当前项目里找文件 / 最近打开过的文件 |
| `<leader>pF` | 在别的项目里找文件，不切换工作区 |
| `<leader>/` | 在当前项目里搜文字 |
| `<leader>pt` | 列出项目里的 `TODO` `FIXME` `HACK` `XXX` `NOTE` |
| `<leader>pa` / `<leader>pd` | 把一个目录加进项目列表 / 从列表移除（`~/Nexus` 下的移除后仍会出现） |
| `<leader>pk` | 关闭这个项目里打开的全部文件，没保存的会问你 |
| `<leader>,` | 只在本工作区的文件之间切换（`<leader><leader>` 是全部） |
| `<leader>tt` | 列出全部工作区，选一个切过去；当前的那个带 `*` |
| `<leader>tl` / `<leader>tL` | 恢复上次退出时的会话 / 选一个保存过的会话恢复 |
| `<leader>ts` / `<leader>tS` | 现在就保存会话 / 另存为一个有名字的会话 |

恢复会话会换掉当前全部的标签页和文件；有没保存的文件时不会动，先保存再恢复。项目列表在 `~/.local/state/nvim/projects.json`，会话在 `~/.local/state/nvim/sessions/`（`last.vim` 是自动保存的那份）。

### Git

| 按键 | 作用 |
| --- | --- |
| `]c` / `[c` | 跳到下一处 / 上一处修改 |
| `<leader>gp` / `<leader>gi` | 预览这一处修改：小窗里看 / 直接在代码里看（删掉的旧代码插在原位置） |
| `<leader>gs` / `<leader>gS` | 暂存这一处 / 整个文件 |
| `<leader>gr` | 还原这一处修改（丢掉改动） |
| `<leader>gb` / `<leader>gB` | 这一行 / 整个文件每一行是谁改的 |
| `<leader>gt` | 开关行尾作者：光标所在行末尾灰字显示作者、时间、提交说明 |
| `<leader>gd` | 并排对比这个文件还没暂存的改动 |
| `<leader>gU` | 取消暂存整个文件 |
| `<leader>gR` | 还原整个文件（丢掉全部没暂存的改动），会先问你 |
| `ih`（配合 `d` `v` `y`） | 光标所在的这一块修改：`dih` 删掉、`vih` 选中、`yih` 复制 |

**Git 面板（Neogit，Magit 的操作方式）**：`<leader>gg` 打开当前文件所在仓库的面板。它在新标签页里打开、占满屏幕，`q` 关掉后回到原来的布局。

| 按键 | 作用 |
| --- | --- |
| `<leader>gg` | 打开面板 |
| `<leader>gc` / `<leader>gl` / `<leader>gF` | 直接打开提交 / 历史 / 拉取远端的菜单 |
| `<leader>gL` | 这个文件的提交历史 |

面板里（`?` 列出全部）：

| 按键 | 作用 |
| --- | --- |
| `s` / `u` | 暂存 / 取消暂存光标所在的文件或修改块（选中几行再按，只暂存这几行） |
| `S` / `U` | 暂存全部没暂存的 / 取消暂存全部 |
| `x` | 丢掉光标所在的改动 |
| `Tab` | 展开 / 收起，看具体改了什么 |
| `Enter` | 打开这个文件 |
| `c` | 提交菜单，再按 `c` 写提交说明；写完 `Ctrl-c Ctrl-c` 提交，`Ctrl-c Ctrl-k` 放弃 |
| `P` / `p` / `f` | 推送 / 拉取 / 获取远端的菜单 |
| `b` / `l` / `Z` / `r` / `m` | 分支 / 历史 / 储藏 / 变基 / 合并的菜单 |
| `d` | 看 diff（用 diffview 并排显示） |
| `q` | 关闭 |

菜单里每一项前面是要按的字母，`-` 开头的是开关选项（比如 `-a` 提交时带上全部改动），先开选项再按动作。

**并排对比（diffview）**：

| 按键 | 作用 |
| --- | --- |
| `<leader>gD` | 并排看全部没提交的改动，左边是文件列表；再按一次关闭 |
| `<leader>gT` | 文件时间机器：这个文件的每一次提交，逐个并排对比 |
| `Tab` / `Shift-Tab` | 下一个 / 上一个文件 |
| `s`（文件列表里） | 暂存 / 取消暂存这个文件 |
| `X`（文件列表里） | 把这个文件还原成左边的样子 |
| `gf` | 在原来的标签页里打开这个文件 |
| `q` | 关闭 |

### 跳转和编辑

| 按键 | 作用 |
| --- | --- |
| `s` | 屏幕上快速跳转：输入几个字符，再按提示的字母 |
| `/` `?` 搜索时的字母 | 每个匹配项旁边标着字母，按它直接跳过去；嫌吵时搜索中按 `Ctrl-s` 关掉 |
| `S`（选中后用 `R`） | 按代码结构选中一块 |
| `ys{范围}{符号}` | 加包围符号：`ysiw)` 给单词加括号，`yss"` 给整行加引号 |
| `cs{旧}{新}` / `ds{符号}` | 换 / 删包围符号 |
| `S{符号}`（选中后） | 给选区加包围符号 |
| `j` / `k` | 折行的文件里按屏幕上看到的行走；带数字（`5j`）时按真实行走 |
| `Ctrl-o` / `Ctrl-i` | 跳转历史的后退 / 前进，像浏览器；回去时连滚动位置一起恢复 |
| `n` / `N` | 下一个 / 上一个搜索结果，居中 |
| `Ctrl-d` / `Ctrl-u` | 平滑翻半页 |
| `<` / `>`（选中后） | 缩进，选区不丢 |
| `J` / `K`（选中后） | 把选中的几行下移 / 上移 |
| `<leader>p`（选中后） | 粘贴覆盖选区，被覆盖的文字不进剪贴板 |
| `<leader>u` | 打开 / 关闭撤销历史树 |
| `Esc` | 清除搜索高亮 |
| `Esc` `Esc`（终端里） | 退出终端模式，回到普通模式（单按一次 `Esc` 留给终端里的程序） |

**撤销历史树**：撤销几步后又改了别的，原来那条路线用 `u` / `Ctrl-r` 就回不去了。`<leader>u` 在右边把所有分叉列成一棵树，在树里移动，文件就变成那个时刻的样子。历史存在磁盘上，重开文件也在。

### 文本对象

配合 `d` `c` `y` `v` 使用：`a` 连边界一起，`i` 只要里面。依赖 treesitter 解析器。

| 按键 | 对象 |
| --- | --- |
| `af` / `if` | 函数 |
| `ac` / `ic` | 类 / 结构体 |
| `aa` / `ia` | 参数 |
| `al` / `il` | 循环 |
| `ai` / `ii` | 条件语句 |
| `]f` `[f` `]F` `[F` | 下 / 上一个函数的开头、结尾 |
| `]k` / `[k` | 下 / 上一个类 |
| `<leader>an` / `<leader>ap` | 当前参数与下一个 / 上一个交换 |

### 补全（blink.cmp）

打字时自动弹出，默认不选中任何一项，不理它继续打字就不受影响。按 `:` 时的命令补全也是它。

| 按键 | 作用 |
| --- | --- |
| `Ctrl-n` / `Ctrl-p` | 下一项 / 上一项，选中的文字直接填进去 |
| `Ctrl-y` | 确认，并执行附带动作（自动加 import、展开参数等） |
| `Ctrl-e` | 关掉菜单 |
| `Ctrl-l` | 手动触发；选中一项后开关文档窗（Ctrl-Space 在 macOS 上被输入法切换占用） |
| `Ctrl-b` / `Ctrl-f` | 菜单开着时，往上 / 往下滚动右边的文档窗（文档末尾出现 `@@@` 就是还有没显示完的） |
| `Tab` / `Shift-Tab` | 在代码片段的占位之间跳 |
| `Ctrl-k` | 开关函数签名提示 |
| `Enter` | 只换行，不会确认补全 |

### LSP

只在挂上语言服务的文件里生效；胶囊里出现服务名（如 `clangd`）就说明挂上了。

| 按键 | 作用 |
| --- | --- |
| `K` | 看文档（大写，即 `Shift-k`）；再按一次进入文档窗，用 `j` / `k` 滚动、`q` 关闭 |
| `gd` / `gD` | 跳到定义 / 声明（`Ctrl-o` 返回） |
| `grr` / `gri` / `grt` | 引用 / 实现 / 类型定义 |
| `grn` / `gra` | 重命名 / 代码操作 |
| `gO` | 当前文件的符号列表 |
| `]d` / `[d` | 下一个 / 上一个诊断 |
| `<leader>le` | 本行诊断的完整内容 |
| `<leader>ld` / `<leader>lD` | 搜索当前文件 / 整个项目的诊断 |
| `<leader>ls` / `<leader>lS` | 搜索当前文件 / 整个项目的符号 |
| `<leader>lf` | 格式化（不会在保存时自动格式化） |
| `<leader>lh` | 开关内联提示 |
| `<leader>lt` | 开 / 关全部 LSP（只影响这一次） |

已配置的语言服务（`code.lua` 的 `servers` 表，都是绝对路径，找不到就跳过）：

| 语言 | 语言服务 | 路径 |
| --- | --- | --- |
| C / C++ | clangd | `/opt/homebrew/opt/llvm/bin/clangd` |
| Zig | zls | `/opt/homebrew/bin/zls` |
| OCaml | ocamllsp | `~/.opam/5.5.2/bin/ocamllsp` |
| Swift | sourcekit-lsp | `/usr/bin/sourcekit-lsp` |
| Go | gopls | `~/go/bin/gopls` |
| Rust | rust-analyzer | `/opt/homebrew/opt/rustup/bin/rust-analyzer` |
| Haskell | haskell-language-server | `~/.ghcup/hls/2.14.0.0/bin/…` |
| Typst | tinymist | `/opt/homebrew/bin/tinymist` |
| Lua | lua-language-server | `/opt/homebrew/bin/lua-language-server` |

- **改这份配置时最有用的是 Lua**：认识 `vim.*` 的全部接口，有补全、文档和报错；`<leader>lf` 格式化成 4 格空格、不对齐注释（风格在 `code.lua` 的 `lua_ls` → `format`）。
- **OCaml 和 Haskell 的路径里带版本号**，升级后要改 `code.lua` 里对应那一行，否则它会悄悄不启动。
- **C / C++ 项目需要 `compile_commands.json`**，否则 clangd 会报找不到头文件之类的假错误。CMake 配置时加 `-DCMAKE_EXPORT_COMPILE_COMMANDS=ON`。
- 诊断：出错的位置画波浪线，说明文字只在光标所在行出现。

### Neovide

只在 Neovide 里生效。字体和标题栏在 `~/.config/neovide/config.toml`。

| 按键 | 作用 |
| --- | --- |
| `Cmd-c` / `Cmd-v` / `Cmd-s` | 复制 / 粘贴 / 保存 |
| `Cmd-=` / `Cmd--` / `Cmd-0` | 放大 / 缩小 / 恢复字号 |

`Option` 当 `Alt` 用；中文输入法只在输入模式和命令行里打开。

## 文件结构

```text
init.lua                入口：按顺序加载下面 11 个模块
nvim-pack-lock.json     插件实际装的版本（自动生成，别手改）
lua/config/
├── options.lua         选项和自动命令（缩进、折叠、剪贴板、复制高亮…）
├── plugins.lua         插件清单
├── notify.lua          通知卡片和通知历史
├── ui.lua              配色、命令行与消息、输入框、行号列、缩进线、滚动、按键提示
├── capsule.lua         每个窗口右上角的状态胶囊
├── dashboard.lua       启动页（菜单和星系画面）
├── tools.lua           oil、FZF-Lua、GrugFar、gitsigns、Neogit、diffview、Flash
├── workspace.lua       项目、工作区（标签页）、会话
├── code.lua            treesitter、文本对象、补全、LSP
├── keymaps.lua         快捷键（LSP 的在 code.lua）和自定义命令
└── neovide.lua         Neovide 专用
```

每个模块单独保护：某一个出错只影响它自己，错误在启动后以通知的形式报出来。

## 插件

| 插件 | 用途 |
| --- | --- |
| [catppuccin/nvim](https://github.com/catppuccin/nvim) | 配色 |
| [incline.nvim](https://github.com/b0o/incline.nvim) | 右上角的浮动胶囊 |
| [nvim-web-devicons](https://github.com/nvim-tree/nvim-web-devicons) | 文件图标 |
| [indent-blankline.nvim](https://github.com/lukas-reineke/indent-blankline.nvim) | 缩进线 |
| [neoscroll.nvim](https://github.com/karb94/neoscroll.nvim) | 平滑滚动 |
| [which-key.nvim](https://github.com/folke/which-key.nvim) | 按键提示 |
| [tiny-cmdline.nvim](https://github.com/rachartier/tiny-cmdline.nvim) | 居中的浮动命令行 |
| [oil.nvim](https://github.com/stevearc/oil.nvim) | 文件管理 |
| [fzf-lua](https://github.com/ibhagwan/fzf-lua) | 搜索 |
| [grug-far.nvim](https://github.com/MagicDuck/grug-far.nvim) | 批量替换 |
| [gitsigns.nvim](https://github.com/lewis6991/gitsigns.nvim) | Git 标记和操作 |
| [neogit](https://github.com/NeogitOrg/neogit) | Git 面板（Magit 的操作方式） |
| [diffview.nvim](https://github.com/sindrets/diffview.nvim) | 并排看改动、文件历史 |
| [flash.nvim](https://github.com/folke/flash.nvim) | 屏幕内跳转 |
| [nvim-treesitter](https://github.com/nvim-treesitter/nvim-treesitter)、[nvim-treesitter-textobjects](https://github.com/nvim-treesitter/nvim-treesitter-textobjects) | 语法高亮、文本对象 |
| [blink.cmp](https://github.com/Saghen/blink.cmp) | 补全 |
| [nvim-autopairs](https://github.com/windwp/nvim-autopairs) | 括号配对 |
| [nvim-surround](https://github.com/kylechui/nvim-surround) | 包围符号 |

另外用了 Neovim 自带的 `nvim.undotree`（撤销历史树），不用下载，也不在 `nvim-pack-lock.json` 里。项目、工作区、会话是 `workspace.lua` 里手写的，没有用插件。

## 和 Doom Emacs 对照

功能和 Doom 对齐，键位不完全照搬：这里原有的 `<leader>w`（保存）、`<leader>s`（窗口）、`<leader>t`（标签页）、`<leader>q`（退出）保持不变，所以 Doom 的窗口、搜索、会话几组换了位置。

| Doom Emacs | 这里 | 作用 |
| --- | --- | --- |
| `SPC f f` / `SPC f r` | `<leader>ff` / `<leader>fr` | 找文件 / 最近文件 |
| `SPC f s` | `<leader>w` | 保存 |
| `SPC SPC` / `SPC p f` | `<leader>pf` | 项目内找文件 |
| `SPC ,` | `<leader>,` | 本工作区的文件 |
| `SPC <` / `SPC b b` | `<leader><leader>` | 全部已打开的文件 |
| `SPC /` / `SPC s p` | `<leader>/` | 项目内搜索 |
| `SPC b k` / `SPC b O` | `<leader>bd` / `<leader>bo` | 关闭文件 / 关闭其他文件 |
| `SPC w v` / `SPC w s` | `<leader>sv` / `<leader>sh` | 分屏 |
| `SPC w m m` | `<leader>sz` | 放大当前窗口 |
| `SPC p p` | `<leader>pp` | 切换项目 |
| `SPC p r` / `SPC p t` | `<leader>pr` / `<leader>pt` | 项目内最近文件 / TODO |
| `SPC p a` / `SPC p d` / `SPC p k` | `<leader>pa` / `<leader>pd` / `<leader>pk` | 添加 / 移除项目、关闭项目的文件 |
| `SPC TAB .` | `<leader>tt` | 切换工作区 |
| `SPC TAB n` / `SPC TAB d` | `<leader>tn` / `<leader>tc` | 新建 / 关闭工作区 |
| `SPC TAB [` / `]` / `1`…`9` | `[t` / `]t` / `1gt`…`9gt` | 上 / 下一个、第几个工作区 |
| `SPC q l` / `SPC q L` | `<leader>tl` / `<leader>tL` | 恢复上次会话 / 选一个会话 |
| `SPC q s` / `SPC q S` | `<leader>ts` / `<leader>tS` | 保存会话 / 另存为 |
| `SPC q q` | `<leader>q` | 退出 |
| `SPC g g` | `<leader>gg` | Git 面板（Magit → Neogit） |
| `SPC g c c` | `<leader>gc` 再按 `c` | 提交 |
| `SPC g L` | `<leader>gL` | 这个文件的提交历史 |
| `SPC g t` | `<leader>gT` | 文件时间机器 |
| `SPC g s` / `SPC g r` | `<leader>gs` / `<leader>gr` | 暂存 / 还原这一处修改 |
| `SPC g S` / `SPC g U` / `SPC g R` | `<leader>gS` / `<leader>gU` / `<leader>gR` | 暂存 / 取消暂存 / 还原整个文件 |
| `SPC g B` / `SPC g F` | `<leader>gB` / `<leader>gF` | blame / fetch |
| `]d` `[d`（修改块） | `]c` `[c` | 跳到 Git 修改 |
| `]e` `[e`（错误） | `]d` `[d` | 跳到诊断 |
| `SPC c a` / `SPC c r` / `SPC c f` | `gra` / `grn` / `<leader>lf` | 代码操作 / 重命名 / 格式化 |
| `SPC h k` / `SPC h f` | `<leader>fk` / `<leader>fh` | 查按键 / 查帮助 |
| `SPC s u` | `<leader>u` | 撤销历史 |
| `SPC o -`（dired） | `-`（oil） | 打开所在目录 |
| `s` / `S`（evil-snipe） | `s`（flash） | 屏幕内跳转 |
| 启动页 | 启动页 `r` / `s` / `p` | 最近文件 / 恢复会话 / 打开项目 |

没有对应的：org-mode、vterm（用内置的 `:terminal`）、代码片段库、工作区改名（名字固定是目录名）、保存时自动格式化。

## 日常维护

| 想做什么 | 怎么做 |
| --- | --- |
| 改完配置让它生效 | `:restart` |
| 更新插件 | 启动页按 `u`，或 `:lua vim.pack.update()`；确认后 `:restart`，再 `:TSUpdate`（解析器跟上新查询，否则高亮可能报错），最后提交 `nvim-pack-lock.json` |
| 加一种语言的高亮 | 在 `code.lua` 的 `M.languages` 里加名字，然后 `:TSInstallDefaults` |
| 加一种语言的 LSP | 在 `code.lua` 的 `servers` 表里加一项 |
| 换启动页的那句话 / 菜单项 | `dashboard.lua` 里的 `quote` / `items` |
| 换「哪些目录下的子目录都算项目」 | `workspace.lua` 顶部的 `SEARCH_PATH` |
| 清空项目列表 / 删掉保存的会话 | 删 `~/.local/state/nvim/projects.json` / `~/.local/state/nvim/sessions/` 里对应的文件 |
| 存档并同步到 GitHub | `git -C ~/.config/nvim commit -am "说明" && git -C ~/.config/nvim push` |
| 在另一台机器上同步 | `git -C ~/.config/nvim pull`，再 `:restart`（新插件会自动装上） |

### 让代码文件也折行

默认只有 markdown、纯文本、typst 折行，代码不折行。**一般不建议给代码开**：一行逻辑会被拆成好几行显示，缩进结构反而难看清；代码行宽本来也有格式化工具管着。

**偶尔遇到一行特别长**，临时打开就够了，再输一次关掉，只影响当前窗口：

```vim
:set wrap!
```

**真想让代码一直折行**，改 `options.lua`「分屏和搜索」那段，然后 `:restart`：

```lua
opt.wrap = true -- 原来是 false
opt.linebreak = true -- 新加：在单词之间折，不把单词劈开
```

改完后「Markdown / 文本」那段自动命令就多余了，可以删掉。其余都已经处理好，不用动：`j` / `k` 按屏幕行走（带数字时按真实行），折出来的行接着原缩进对齐（`breakindent`），行号列也不会错位。

## 出了问题

| 现象 | 先看这里 |
| --- | --- |
| 启动后弹出"config.xxx 加载失败" | 那个模块出错了，消息里有原因；多半是插件更新后接口变了 |
| 更新插件后出问题 | 把 `nvim-pack-lock.json` 里那个插件的 `rev` 改回更新前的值，再 `:lua vim.pack.update({ "插件名" }, { offline = true, target = "lockfile" })` |
| 命令行或消息显示不正常 | `ui.lua` 里 `use_ui2 = false`，回到传统的底部命令行（ui2 在 0.12 里仍是实验性的） |
| 恢复会话时报错、布局不对 | 删掉 `~/.local/state/nvim/sessions/last.vim`，下次退出时会重新存 |
| 切换项目后搜索范围不对 | 胶囊里的工作区名就是当前目录；`:pwd` 看一下，`:tcd 目录` 手动改 |
| Git 面板里不知道按什么 | 面板里按 `?`；`<leader>gg` 要在 Git 仓库里才打开得了 |
| 改坏了想退回去 | `git -C ~/.config/nvim checkout .` 回到上次提交 |
| 报 `vim/loader … ENOENT … .cache/nvim/luac` | nvim 开着的时候 `~/.cache/nvim` 被删了；重开 nvim 即可 |
| 图标显示成方块 | 终端字体不是 Nerd Font |
| LSP 没反应 | 胶囊里有没有服务名；`:checkhealth vim.lsp`；`:lsp restart` |
| 没有语法高亮 | 解析器没装，`:TSInstall 语言名` |
| 大文件没有语法高亮、不能自动折叠 | 超过 1 MB 的文件故意不开 treesitter；阈值是 `code.lua` 里的 `BIG_FILE` |
| 长行右边被截掉，只能左右拖 | 代码文件默认不折行。`:set wrap!` 临时开关，`zL` / `zH` 左右翻半屏；一直折行见[让代码文件也折行](#让代码文件也折行) |

## 许可

[GPL-3.0](LICENSE)
