# 新建同款空白知识库

第一次使用请先看 [GitHub、插件与新机接入](onboarding.md)。

## 1. 生成与打开

1. 确认用户要建新库，并确定目标电脑和位置。已有库或目录非空就停，不把模板混写进去。
2. 在 Skill 目录运行 `python scripts/init_vault.py "<新库路径>"`（Windows 也可用 `py -3`；没有 Python 时可按生成器里的清单创建同样的空白文件）。新目录生成后，用 Obsidian 的「打开本地仓库」选它。生成器不联网，也不读取任何现有库。
3. 确认首页能打开目录、综述和日志，确认网页截取、已摄入、资料摘要、实体、概念、分析及报告目录已建。根目录的 `AGENTS.md` 是给 Codex 等工具使用的操作说明；只有以该库为工作区并支持读取它的 Agent 才会应用。Obsidian 和 Claudian 不保证自动加载该文件，必要时把这份通用说明明确提供给它。

## 2. 复现插件组合

在目标空白库的「设置 → 第三方插件 → 浏览」中，从 [Obsidian 社区插件目录](https://raw.githubusercontent.com/obsidianmd/obsidian-releases/master/community-plugins.json) 核对 ID 和来源。用户明确要求装插件时，按当前 Obsidian 版本安装兼容版本。没有应用权限、需用户信任第三方插件、需要升级或重启时，说明单独卡在哪一步，不替用户确认，也不要为了装插件去改旧库。模板只给可复现配置，不内置插件包、旧配置、私人快捷键或令牌。

| 插件、ID、来源 | 推荐配置和最小验收 |
|---|---|
| [Dataview](https://github.com/blacksmithgu/obsidian-dataview) · `dataview` | 在测试笔记运行 `LIST FROM "信息整理/知识库 wiki/资料摘要 sources"`。空库显示无结果正常；可用一篇临时样例验收能正常渲染。无需开启 DataviewJS。 |
| [Templater](https://github.com/SilentVoid13/Templater) · `templater-obsidian` | 模板目录设为 `模板`，用命令面板对临时笔记应用模板。示例模板只含 Markdown，既可通过 Templater 插入，也可用 Obsidian 核心「模板」插件插入；标题可按实际内容修改。不开自动运行和脚本。 |
| [QuickAdd](https://github.com/chhoumann/quickadd) · `quickadd` | 新建三个 Template 入口：资料摘要 → `资料摘要 sources`，分析笔记 → `分析 analyses`，维护报告 → `报告 reports`。选取「模板」里相应文件，分别检查测试笔记落在正确目录。 |
| [Claudian](https://github.com/yishentu/claudian) · `realclaudian` | 只核对插件已加载和界面可打开。先用空白库或合成文本练习；账号、模型授权和数据传输由使用者另行决定。不要把账号配置写进库。 |

如果用户已授权安装且工具可操作，执行后逐个回报「已安装」「已启用」「已实际验收」；不要把配置完毕当作验收成功。无工具时给具体步骤。生成器不会创建同步任务。需要用 Git 保留空目录时，给生成器加 `--git-ready`；另见 [Windows 自动同步](windows-auto-sync.md)。同步必须使用明确确认的独立私有远端和分支，不沿用现有库任务或凭据文件。
