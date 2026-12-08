# LycheeGroup 协作与发布规则

可执行结构边界（共享库冻结与依赖隔离、Guide 隔离、运行时禁 `collectgarbage`、五包版本／接口／README／ncc／CHANGELOG 一致性、文档命名与链接）由 [tests/check_architecture.cjs](tests/check_architecture.cjs) 强制校验，此处只保留无法静态编码的协作与发布红线。

## Skills 路由

- 仓库内置 `.agents/skills/be-delusional/` 与项目级模型配置 [.agents/pstack-models.md](.agents/pstack-models.md)（工作树缺失时按 `git rev-parse --git-common-dir` 父目录回退到主仓）；`pstack` 技能由全局安装提供。
- 调用 `/<skill-name>` 或 `$<skill-name>` 时，先完整读取对应 `SKILL.md` 及引用的 playbook／leaf skill，并优先加载项目级 `.agents/pstack-models.md`（`/setup-pstack` 仅写本项目文件，不写用户全局目录）。
- T3 Code 下每线程先调一次 `orchestrator_capabilities`；同提供商默认任务用原生 subagent，跨提供商／自定义推理预算／后台／独立工作树用 `delegate_task`。

## 文档单一真源

| 文件 | 唯一职责 |
| --- | --- |
| [README.md](README.md) / [README.en.md](README.en.md) | 中英文简介、版本、安装与常用命令 |
| [CHANGELOG.md](CHANGELOG.md) | 未发布变更与按发版归并的正式记录 |
| [Product.md](Product.md) | 用户流程、功能范围、业务规则与验收状态 |
| [Desgin.md](Desgin.md) | 视觉参数、布局、控件状态、交互反馈与动效 |
| [API.md](API.md) | 第三方主题与配置公开接口、存储范围与迁移合同 |
| [Architecture.md](Architecture.md) | 模块职责、依赖、状态所有权、数据流与存储 |
| [Development.md](Development.md) | 架构红线、共享库同步与验证原则 |
| [perfermance.md](perfermance.md) | 事件／缓存边界、预算口径与带日期的实测证据 |

- 用户当前明确要求优先；一次修改只更新直接受影响的文档，不重写历史实测证据或无关文档。
- 交付时分开说明已实现、离线通过与实机覆盖，不把离线替身、静态检查或未执行游戏场景写成已通过实机验收。

## Changelog、分支与发版

1. **每次 commit 必须同步更新 `CHANGELOG.md` 的 `## 未发布` 区块**（含功能、修复、重构、测试与纯文档）；同一功能的连续修改合并为一条，说明最终行为，不逐文件罗列。
2. **正式版本区块按发版归并，不按 commit 升版**：发版时把 `## 未发布` 整理进新版本并保留空 `## 未发布`，另生成 `release/changelog-<版本>.zh-CN.txt`（保留旧版文件，不覆盖）。
3. **未获用户明确授权，不自动升版、推送（push）或发布到第三方平台。**
4. 后续新功能从最新 `main` 建独立 `codex/` 分支，经 PR 合并后删除本地与远端分支，不复用已完成分支。
5. 修改共享库 `LycheeUI` 须先读源库 `.lock`，在独立源库修改后通过 [tools/Sync-LycheeUI.ps1](tools/Sync-LycheeUI.ps1) 同步，禁止手改内置副本。
