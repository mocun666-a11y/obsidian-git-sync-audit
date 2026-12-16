# 新手从零接入：GitHub、Obsidian、插件和同步

这是安装 Skill 后主动调用的引导，不是自动安装钩子。已有账号、工具或仓库就核对后跳过，别重复注册。只想搭本地知识库的人不需要 GitHub；需要多设备同步时才走 GitHub 步骤。以下示例均为占位，不使用 Skill 作者的账号、仓库、机器路径、配置或笔记。

## 0. 安装 Skill 后从哪里开始

- 已拿到单独的 Skill 文件夹：按 [Codex 的安装位置说明](https://learn.chatgpt.com/docs/build-skills)，把完整的 `obsidian-git-sync-audit` 文件夹放到 `$HOME/.agents/skills/`。保留 `SKILL.md`、`references` 和 `scripts` 的层级。若启用后没看到它，先在新的 Codex 对话或 `/skills` 里确认识别。
- 如果只有一个私有仓库链接，尚未登录或没有读取权限，先按下面第 2 节注册，再让仓库所有者给你独立的 Skill 包或合适的访问方式。不要为了装 Skill 把存笔记的仓库改为公开。
- 在 Codex 输入：`$obsidian-git-sync-audit 我是新手，请从注册 GitHub、建私有仓库开始引导我，在新目录搭同款库并验收插件和两台同步。` 想只用本地库，可以说「只搭本地框架，不联网同步」。

## 1. 先确认目标和本机工具

- 问清：只建本地库，还是在 Windows 上做两台或多台同步？指定新库路径。不要猜设备或接管已有库。
- 安装来源：[Obsidian](https://obsidian.md/download)、[PowerShell](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows)、[Git for Windows](https://gitforwindows.org/)、[Python](https://www.python.org/downloads/windows/)。现有安装可用就不重装；需要管理员权限、升级、重启或从浏览器安装扩展时，请先询问。
- 用 PowerShell 7.2 或更新版本，从 Skill 目录跑只读检查：

```powershell
pwsh -NoProfile -File .\scripts\check-onboarding.ps1
pwsh -NoProfile -File .\scripts\check-onboarding.ps1 -Vault 'F:\你的新库'
```

脚本检查 Git、Git Credential Manager、Python 3.10+、计划任务组件和选定库的插件安装清单，不安装、不登录、不上传、不读取插件的账号配置。Markdown 同步脚本不需要 Python；Python 用于生成同款空白框架。Windows Store 快捷方式不算已安装。插件清单显示“已启用”不等于应用里已加载。

## 2. 用你自己的 GitHub 注册、建仓库、登录

1. 没账号：在 [GitHub 注册](https://github.com/signup) 按提示创建账号、验证邮箱。登录、验证码、通行密钥或双重验证由本人处理；不要把密码、验证码、令牌发给 Agent。已有账号直接登录。
2. 打开 [新建仓库](https://github.com/new)，Owner 选你的账号，名称可用 `obsidian-notes`，可见性选 **Private（私有）**，勾选初始化 README，再创建。GitHub 有独立的 [建仓说明](https://docs.github.com/en/repositories/creating-and-managing-repositories/creating-a-new-repository)。如果工作资料不允许外传，不把它加入这个库，即便仓库是私有的。
3. 把仓库 HTTPS 地址或 `OWNER/REPO` 告诉 Agent，这不是凭据。它应检查归属和私有状态，不向公开仓库或作者的仓库上传。每台电脑都在各自的 Windows 用户下用 [Git Credential Manager](https://docs.github.com/en/get-started/git-basics/caching-your-github-credentials-in-git) 完成一次 Git 登录；浏览器已登录不代表后台 Git 已授权。可在终端用下面命令做只读验证，链接换成自己的；按 GitHub 网页提示本人授权。

```powershell
git --version
git ls-remote https://github.com/OWNER/PRIVATE-REPO.git HEAD
```

私有仓库返回 404 时先核对仓库地址、登录账号和仓库权限，不把 404 当作仓库已经公开。未登录或无法核实私有状态就停在这一步，不绕过检查，不把仓库改成公开。不要代替用户注册、授权应用、删除已有登录或勾选第三方插件信任。

## 3. 搭建库，再开同步

- 本地使用：给生成器一个新的空目录，见[搭建与插件配置](setup.md)。
- 多设备 Windows：先用你自己的私有仓库和独立测试分支，按[自动同步说明](windows-auto-sync.md)接入。第一台用 `-CreateBranch`，后续电脑接入同一分支时不带这个选项。每台选择尚不存在的本地目录。仅在明确授权后带 `-EnableSchedule`，否则不注册任务。
- 同款框架可先生成到一个独立暂存目录，开启 `--git-ready` 保留空目录。核对同步范围后，只把模板和准备共享的笔记复制到新同步库，不搬整个旧库或 `.obsidian`。
- 在 Obsidian 用「打开本地仓库」选择本机这份库。密码、令牌、插件程序、插件设置和窗口布局不会由这个同步脚本带到另一台，所以插件要在每台目标库单独安装。
- Obsidian Git **不是必需**；这个方案用 Windows 任务加 Git。不要让 Obsidian Git、另一套云盘或其他定时任务同时写同一个同步库。

## 4. 引导安装并逐个验证插件

先打开刚建立的库。按 [Obsidian 官方插件说明](https://obsidian.md/help/community-plugins)进入「设置 → 第三方插件（Community plugins）」。征得同意后，由用户信任社区插件；点击「浏览 → 搜索 → 安装 → 启用」。Agent 有应用操作权限且用户授权安装时，可代办后续按钮；没有权限就给当前这一步，不要去改旧库或注入配置绕过。用[官方登记表](https://raw.githubusercontent.com/obsidianmd/obsidian-releases/master/community-plugins.json)核对 ID，并以应用「关于」显示的版本判断兼容性。

| 组件 | 首次最小验收 |
|---|---|
| Dataview（`dataview`） | 在「资料摘要 sources」创建一篇合成测试笔记。在另一篇给 `LIST FROM "信息整理/知识库 wiki/资料摘要 sources"` 用 Dataview 代码块，切阅读视图，看到那条笔记。不需要 DataviewJS。 |
| Templater（`templater-obsidian`） | 模板目录设为「模板」，在合成测试笔记中插入「资料摘要」模板，检查标题和栏目。不要打开自动运行脚本。 |
| QuickAdd（`quickadd`） | 按[配置表](setup.md)设「资料摘要、分析笔记、维护报告」三个 Template 入口，分别新建合成记录，检查它们落进正确子目录。 |
| Claudian（`realclaudian`，可选） | 核对插件命令和面板能打开。模型授权、账号和数据传输另行确认；不要用私有笔记做模型试跑。 |
| Obsidian Web Clipper（可选，浏览器扩展） | 从 [官方 Web Clipper 下载页](https://obsidian.md/help/web-clipper)进入对应浏览器商店。试剪公开网页，选**新库**，Folder 填 `信息整理/原始资料 raw/网页截取`，点 Add to Obsidian，确认真的出现带标题和来源的 Markdown。只看到 Obsidian 跳到前台不算成功。视频正文或字幕不保证能抓取。 |

如果只需要轻量笔记，不必装齐可选组件。安装成功、配置完成、功能实测是三件事；逐项记录，不因为磁盘上有文件就判定功能可用。

## 5. 最终验收

- **账号和仓库**：是用户自己的，私有状态已确认；两台 Git 都能只读访问。记 repo/branch 即可，不记凭据。
- **框架**：首页、目录、综述、日志和模板可打开；使用 Git 时，新克隆也保留空目录。
- **插件**：每台分别记录「未装 / 已装 / 已启用 / 已实测」，列明不兼容或待授权。剪藏验收到文件落盘。
- **自动同步**：确认任务是五分钟静默启动。先等首次克隆完成，再在 A 新建合成笔记等后台到 B；B 再新建另一篇等后台到 A；读任务日志并比对正文。手动推拉、只看到 GitHub 提交、首次克隆都不算通过。另确认同名冲突能停下保留原稿，不用正式资料试。
- 最后列「通过 / 没验证 / 需要用户完成」及下一步。不开放仓库、不启用重复任务、不自动上传旧笔记。
