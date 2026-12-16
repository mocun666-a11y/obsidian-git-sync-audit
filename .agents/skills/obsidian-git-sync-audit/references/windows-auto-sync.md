# Windows 五分钟静默双向同步

这是新库接入工具，不是对旧库的迁移工具。安装 Skill 本身不会运行脚本、创建任务或上传文件。只有明确选择 `-EnableSchedule` 才会注册任务。

初次使用先按 [新手从零接入](onboarding.md) 自己建私有仓库、登录 GitHub，并预检 Windows 环境。

## 前提

- 两台 Windows 已装 PowerShell 7.2+、Git 2.38+（Git for Windows 或 Codex 提供的 Git），并且分别使用已登录的 Windows 用户。GitHub 身份由 Git 凭据管理器提供；需要登录时只在 GitHub 页面完成，不把令牌写入脚本。
- 自己的 GitHub 仓库必须是 **Private**，且已初始化默认分支；另外使用一个只存笔记的专用分支。每次同步都会验证私有仓库名称和 ID，查询失败会重试，仍失败就停止。
- 为每台电脑选一个尚不存在的本地文件夹。脚本不会接管旧 Obsidian 库。同步范围是非隐藏目录下的 Markdown 和空目录占位文件，不同步附件、插件、布局、账号配置或本机 `AGENTS.md`。审核要放进去的内容；凭据检测只能兜底，不能保证发现所有私人数据。

## 两台接入

在 Skill 目录用 PowerShell 7 运行，以下 OWNER/PRIVATE-REPO 和盘符需换成你自己的。

第一次只在一台电脑创建分支并启动任务：

```powershell
pwsh -NoProfile -File .\scripts\sync-windows.ps1 -Mode Setup -Vault 'E:\Obsidian-Synced' -Repository 'OWNER/PRIVATE-REPO' -Branch 'obsidian-sync' -CreateBranch -EnableSchedule
```

其他电脑在新的路径接入同一分支，不带 `-CreateBranch`：

```powershell
pwsh -NoProfile -File .\scripts\sync-windows.ps1 -Mode Setup -Vault 'F:\Obsidian-Synced' -Repository 'OWNER/PRIVATE-REPO' -Branch 'obsidian-sync' -EnableSchedule
```

脚本不会覆盖旧定时任务。设置完成后，在 Obsidian 选择「打开本地仓库」，打开该机的路径。如果第一台需要同款框架，用 `python scripts/init_vault.py "E:\临时空白框架" --git-ready` 先生成，然后审核并复制笔记和目录到新同步库；每台的通用 Agent 说明可以单独保留。不要整体复制旧库，也不要手动将 `.git`、插件凭据或配置传上去。

## 验收和排错

1. 建议先用独立测试分支和合成笔记。在 `Setup` 同时加 `-EnableSchedule -TestRuns 3`（测试窗口约 15 分钟），正式部署不传 `-TestRuns`。
2. 两台开机、联网且 Windows 用户保持登录。A 保存一条合成 Markdown，等自动到 B；再从 B 写新的一条，等自动回 A。不要把首次克隆或手动运行当作自动验收。两端每五分钟各跑一轮，通常最多接近十分钟，不是实时。
3. 查看新库 `.git/obsidian-skill-sync/sync.log` 的 `received`、`sent` 和提交编号，再核对接收端正文。Windows 任务名是 `ObsidianSkillSync-` 开头，正常由 wscript 静默运行。
4. 不同路径各自新增或修改时，即使近乎同时上传，也会尝试合并；遇到一次推送竞态会重新拉取并再试一次。同一路径都改、目录与文件冲突、删除或重命名时会停下，保留双方，不强推、不重置，也不会自动删除。先确认两边文件并手动消解，再让任务继续；不要拆掉私有仓库验证。
5. 只暂停这个新库的任务、不删除任何文件：

```powershell
pwsh -NoProfile -File .\scripts\sync-windows.ps1 -Mode Disable -Vault 'E:\Obsidian-Synced'
```

不加 `-EnableSchedule` 可先创建和核对隔离库。需要直接手动排查时，用 `-Mode Run -Vault <已接入的路径>`；要安排后台同步，请在另一个全新路径重做带 `-EnableSchedule` 的接入。

## 旧版用户怎么更新

只换 Codex 的 Skill 文件还不够：已经注册的任务使用新库中的本地工作脚本。在**每台使用公开版的设备**上，从可信的新版 Skill 目录执行下面命令，路径换成这个 Skill 当初创建的同步库。命令会备份旧工作脚本，不改变任务频率，不开启停用的任务，也不触发同步。若任务正运行，等它结束再试。

```powershell
pwsh -NoProfile -File .\scripts\sync-windows.ps1 -Mode Update -Vault 'E:\Obsidian-Synced'
```

没有用公开版创建过同步库的人，不需要执行此更新命令。不要用它改其他系统的同步任务。
