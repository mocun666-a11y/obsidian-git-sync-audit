# Obsidian 知识库与 Git 同步 Skill

给 Codex 使用的通用 Skill：生成空白知识库，指导配置插件和自己的私有 GitHub 仓库，并可为新的 Windows 笔记库设置每五分钟静默双向同步。

## 安装

1. 下载本仓库 ZIP 或只取 `.agents/skills/obsidian-git-sync-audit` 文件夹。
2. 把整个 `obsidian-git-sync-audit` 文件夹放到 `$HOME/.agents/skills/`，保留 `SKILL.md`、`references` 和 `scripts`。
3. 在 Codex 新对话输入：`$obsidian-git-sync-audit 我是新手，请引导我建立自己的 Obsidian 知识库`。

- [Skill 入口](.agents/skills/obsidian-git-sync-audit/SKILL.md)
- [GitHub、插件和新机接入指南](.agents/skills/obsidian-git-sync-audit/references/onboarding.md)
- [Windows 自动同步说明](.agents/skills/obsidian-git-sync-audit/references/windows-auto-sync.md)

**这个公开仓库只放安装文件。** 你的笔记存在你自己的仓库；同步要求目标是明确授权的私有 GitHub 仓库和独立分支。安装 Skill 不会自动开启同步或上传笔记。不要把插件凭据或个人资料提交到这个公开仓库。


**已使用旧版自动同步？** 更新 Skill 后，再按上面的自动同步说明更新各台的本地工作脚本。仅替换 Skill 文件不会更新已经注册的任务。
