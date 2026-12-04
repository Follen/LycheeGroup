# LycheeGroup 文档与变更记录规则

本文件说明项目文档的职责、阅读入口、维护方式，以及提交和发版时的变更记录要求。执行工作时遵循用户当前要求及适用的全局工作规则。

## Skills routing (project-local skills)

This repository vendors the `pstack` skill suite and `be-delusional` under `.agents/skills/` and project-local model configuration under `.agents/pstack-models.md` for both Antigravity and Codex in T3 Code (tracked in Git so every new worktree inherits them automatically).

When the user invokes `/<skill-name>` or `$<skill-name>` (for example `/poteto-mode`, `$poteto-mode`, `/be-delusional`, `$be-delusional`, `/setup-pstack`, `/interrogate`, `/arena`, `/swarm`, `/statechart`, `/poteto-help`), follow these steps:

1. Read `.agents/skills/<skill-name>/SKILL.md` in full before doing anything else.
2. If `.agents/` is missing in the current worktree (for example on an older or detached branch), resolve the main repository root from `git rev-parse --git-common-dir` (its parent directory) and read `<main-repo>/.agents/skills/<skill-name>/SKILL.md`.
3. Follow all rules, playbooks (`playbooks/*.md`), references (`references/*.md`), and cited leaf skills (`.agents/skills/<name>/SKILL.md`) referenced by that skill.
4. Load project-local model settings from `.agents/pstack-models.md` first (or `<main-repo>/.agents/pstack-models.md` when missing in the current worktree), overriding any user-global `~/.agents/pstack-models.md` fallback referenced in routed skills (`arena`, `swarm`, `interrogate`, `poteto-help`). Keep `/setup-pstack` writes scoped to this repository's `.agents/pstack-models.md` rather than global user directories.
5. In T3 Code, apply the `## Harness` T3 Code mappings in `.agents/skills/poteto-mode/SKILL.md`:
   - Enumerate enabled providers/models once per thread with `orchestrator_capabilities`.
   - Use native subagents (`invoke_subagent` / `Agent` / `spawn_agent`) for same-provider default work, and `delegate_task` (with `isolation: "worktree"` and explicit `target.options` when needed) for cross-provider models, custom reasoning budgets, background agents, or isolated worktrees.
   - Use `ask_question` for structured prompts, `update_steps` for playbook checklists, `t3_worktree_handoff` for moving a thread into a worktree, and `link_pull_request` / `watch_pull_request` for PR babysitting.

## 文档分工

| 文件 | 回答的问题 | 负责维护的内容 |
| --- | --- | --- |
| [README.md](README.md)、[README.en.md](README.en.md) | 插件是什么，怎样安装和开始使用？ | 中英文简介、当前版本、安装步骤、常用命令、开发与文档入口 |
| [CHANGELOG.md](CHANGELOG.md) | 每个发布版本改了什么？ | 未发布变更和按插件发布版本归并的正式变更记录 |
| [Product.md](Product.md) | 为谁做、解决什么问题、需要什么行为？ | 产品定位、用户流程、功能范围、业务规则、优先级和用户可见的验收结果 |
| [Desgin.md](Desgin.md) | 界面怎样呈现，用户怎样操作？ | 信息布局、颜色、字体、间距、图标、控件状态、交互反馈和动效表现 |
| [API.md](API.md) | 第三方插件怎样接入配置？ | 公开接口、参数、保存范围、配置包升级与旧值迁移合同 |
| [Architecture.md](Architecture.md) | 程序怎样组织，数据和状态由谁管理？ | 模块职责、依赖、调用关系、状态所有权、数据流、存储和平台接入 |
| [Development.md](Development.md) | 在当前架构下怎样开发和验证？ | 启动主题与实时偏好的开发边界、共享库接入、布局与复用、测试调整及交付规则 |
| [perfermance.md](perfermance.md) | 工作量怎样控制，成本怎样测量？ | 事件与任务生命周期、对象复用、缓存容量、性能预算、测量口径和相关验证 |
| `tests/` 下的 Markdown，如 [live_memory.md](tests/live_memory.md) | 怎样执行和解释某项验证？ | 对应脚本的前提、命令、操作、清理方式和读数边界；测量结论链接到性能文档 |
| 内置库说明，如 [Libs/README.md](addon/LycheeGroup_Group/Libs/README.md) | 依赖从哪里来，怎样集成？ | 来源、版本、许可、必要的接入约定及已记录的校验信息 |
| 本文件 | 什么时候读哪份文档，修改后更新哪里？ | 文档索引、职责边界、维护与冲突处理 |

保留以上文件名。修改现有文件，不另建相同职责的近似拼写文件。

## 按任务阅读

| 当前任务 | 阅读和更新入口 |
| --- | --- |
| 定义功能、调整范围或业务行为 | 先读 `Product.md`；涉及界面或程序结构时，再更新对应文档 |
| 设计或调整界面 | 读 `Product.md` 中的相关流程和 `Desgin.md`；新增对象、刷新或动画时同时检查性能约束 |
| 实现功能或重构程序 | 先读 `Development.md`，再读相关产品要求、`Architecture.md` 和 `perfermance.md`；涉及 UI 时再读设计约定 |
| 排查故障 | 从实际入口和相关文档定位，核对源码与运行证据；只修订与问题相关的描述 |
| 性能优化 | 先读 `perfermance.md`，结合架构核对所有权，并保留产品行为和设计效果 |
| 纯文档修改 | 读目标文档及直接关联内容，检查事实、链接和边界；不因此运行无关测试或游戏场景 |
| 准备提交或发版 | 检查本次 diff 与 `CHANGELOG.md`；发版另核对版本声明、README 和平台发布说明 |
| 修改或同步 LycheeUI | 先读共享库的 [.lock](https://github.com/Follen/LycheeUI/blob/v1.0.0/.lock)，遵守其中的冻结范围与变更条件；内置副本仍通过同步脚本维护 |

首次接手项目先看各文档的状态说明，区分已确认要求、设计草案、实际实现和待验证内容。后续按任务读取相关部分，不为小改动反复执行整套流程。

## 内容放在哪里

- “关闭窗口是否取消申请”是产品行为，放 `Product.md`；“申请状态显示在哪里”放 `Desgin.md`；“哪个服务持有申请”放 `Architecture.md`；“无活动申请后怎样停止计时与监听”放 `perfermance.md`。
- 产品文档不维护颜色、像素尺寸、模块名和 API 调用细节。
- 设计文档只维护设计，不承担产品范围、程序架构、缓存额度或测试命令。
- 架构文档只解释程序组织与运行机制；业务规则、视觉参数和性能数字链接到各自来源。
- 性能约束在 `perfermance.md` 集中维护；其他文档引用，不复制一套预算。
- `Agents.md` 保持为文档使用入口，不扩展成另一份产品、设计或架构说明。

## 各类 Markdown 的更新规则

| 文档 | 何时更新、怎样更新 |
| --- | --- |
| `README.md`、`README.en.md` | 版本、安装方式、命令、用户可见功能概述或开发入口改变时同步更新两种语言；不复制完整产品规格或逐次开发记录。 |
| `Product.md` | 用户流程、功能范围、业务规则、默认行为或验收状态改变时更新对应条目；明确区分目标、已实现和已验证。 |
| `Desgin.md` | 布局、视觉参数、控件状态、交互反馈或动画改变时更新对应规范；产品共享组件继续引用 LycheeUI 的规范。 |
| `Architecture.md` | 模块职责、依赖、接口、状态所有权、数据流、存储或平台接入改变时更新相关说明和图示。 |
| `Development.md` | 已确认的架构开发边界、实现与验证方法改变时更新；不复制产品规则、视觉参数或性能预算。修改程序时遵守该规范，用户当前明确要求优先。 |
| `API.md` | 公开接口、存储选项、配置包升级或迁移合同改变时更新；示例使用真实公开方法。 |
| `perfermance.md` | 事件或任务生命周期、缓存和复用方式、预算或测量结论改变时更新；历史结果保留原日期、版本、环境与范围，不因升级版本改写旧证据。 |
| `tests/` 下的 Markdown | 对应脚本、执行前提、命令或结果解释改变时更新；只运行与本次实际改动相关的必要验证。 |
| 内置库的 README | 依赖来源、版本、许可或接入方式改变时更新；已有校验值随实际文件更新，不把项目业务说明写进第三方许可或上游文档。 |
| 调查资料及工具生成的 Markdown | 随对应调查或工具任务维护，标明历史或参考性质；正式功能变更不改写原始调查记录。已撤销的计划和无运行用途的说明删除前，先将仍有效的规范与验证方法归入负责的文档。 |
| `Agents.md` | 文档职责、阅读入口、提交或发布流程改变时更新；只记录已确认规则，不自行增加审批、测试门槛或重复文档。 |
| `CHANGELOG.md` | 每次 commit 都必须更新，具体归并与发版方式见下一节。 |

一次修改只更新受影响的文档，不为同步日期或版本而触碰无关 Markdown。已经失效的现状说明应在原位置修订，历史证据则保留并注明适用范围。

## Changelog、提交与发版

1. `CHANGELOG.md` 是版本变更的主要记录。**每次 commit 都必须包含本次变更对应的 changelog 更新**，包括功能、修复、重构、测试、构建、依赖和纯文档修改；同一次提交完成代码与记录，不留待后续补写。
2. 日常开发写入顶部的“未发布”区块，按实际内容使用“新增／调整／修复／维护”等分类。每次提交增加或补全相关条目；同一功能的连续修改合并到同一条，不能只改日期或空白充当记录。
3. 条目说明最终行为、解决的问题或维护结果。用户可见变化优先，不逐文件罗列、不抄 commit 标题，也不把尚未完成的方案写成已实现；纯文档和内部调整放入“维护”。
4. **正式版本区块以发版为单位，不以 commit 为单位。** 例如 `1.0.0` 发布后的多次提交先累积在“未发布”，确定发布 `1.0.1` 时统一整理为一个 `1.0.1` 区块，合并重复内容并删除已撤回的变更。普通提交不自动升版本，也不创建独立版本区块。
5. 发版提交将本次待发布内容归入确认的版本并保留空的“未发布”区块；该提交本身的变更直接记入对应版本，不再重复记入“未发布”。版本从新到旧排列，日期与本次发布安排一致；实际发布成功与否以平台结果为准。
6. 发布版本使用插件自身版本号，与内置 LycheeUI 等依赖版本分开。同步五个产品包的 TOC、两份 README、`addon/ncc.json` 的版本和 changelog 路径，以及其他实际引用当前发布版本的元数据；不改历史性能结果、旧版本说明或历史素材记录中的版本。
7. `release/changelog-<版本>.zh-CN.txt` 是平台上传用的版本摘要，从 `CHANGELOG.md` 对应区块整理。可省略仅供开发维护的条目，但功能、修复与版本必须一致；发布后的旧文件保留，不能用新版本内容覆盖。
8. 提交前核对 diff、暂存内容与 changelog 一致。发版时核对包内版本及运行文件范围，发布说明不能把未执行的游戏场景写成已通过。提交、推送和发布仍按用户授权执行，本规则本身不构成自动推送或发布授权。
9. 后续每个新功能从最新 `main` 创建独立的 `codex/` 分支，通过对应 PR 合并回 `main`；合并后删除该功能的本地和远端分支，不复用已经完成的开发分支。

## 更新和冲突处理

1. 用户当前明确要求优先。将已确定的变化写回负责该事实的文档，替换失效描述，避免在文末不断追加相互矛盾的规则。
2. 每个事实有一个主要维护位置。跨文档只写必要摘要和链接；改动影响其他文档时，同轮修正受影响的引用或描述。
3. 草案中的默认选择可以在实现中调整；影响功能范围或用户行为的决定要明确记录。待定项不阻塞与其无关的工作，也不能被报告为已经确认。
4. 文档与代码冲突时，先区分文档描述的是目标还是现状。源码只能证明已经怎样实现，不能自动推翻用户要求；文档也不能证明功能已经完成。
5. 正式代码和插件运行内容位于 `addon/`；验证方法位于 `tests/`，历史测量位于 `tests/results/`。正式文档与代码使用本项目命名。
6. 完成后如实说明已写文档、已实现、已验证等状态。当前没有运行实现时，不宣称已经满足性能、兼容性或游戏内验收。

更新文档只做必要的内容与链接检查，不因整理 Markdown 自动创建仓库、分支、PR 或发布产物。
