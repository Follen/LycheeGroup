# LycheeGroup 开发红线

本文件只保留无法通过 [tests/check_architecture.cjs](tests/check_architecture.cjs) 与离线单测完全代替的架构判断原则；需求、视觉、公开接口、架构与性能口径见 [Product.md](Product.md)、[Desgin.md](Desgin.md)、[API.md](API.md)、[Architecture.md](Architecture.md)、[perfermance.md](perfermance.md)。

## 1. 主题仅启动生效，实时偏好走显式入口

- `RuntimeTheme` 在 SavedVariables 绑定与旧值迁移完成后、任何 Context 创建前确定；会话内只读不可原地修改。主题的导入、切换、移除与覆盖重置只通过替换表写入下次启动数据，不接受 `session` 存储，且不提前影响迟建页面。
- 窗口宽高／位置、列宽、排序、侧栏、缩放、字体与字号继续走显式实时入口；程序布局不得冒充用户操作写入用户层，不得把预设或主题继承值回填进用户层（清空用已登记 `false`/空表，恢复继承用 `Reset`）。
- 禁止为单个功能恢复任意属性热 `Set`/`Reset`、全局样式广播或可撤销多层样式。

## 2. LycheeUI 与产品层边界

- 依赖与冻结清单由 `node tests/check_architecture.cjs` 自动拦截。判断新能力是否属于 LycheeUI 的唯一标准：它能否在没有 LycheeGroup、组队数据与产品存档的环境下，用普通数据独立构造和验证。
- 共享库修改在独立源库完成并用 [tools/Sync-LycheeUI.ps1](tools/Sync-LycheeUI.ps1) 同步，禁止在内置副本打补丁或手改 `.lock`。
- 控件先绑定业务脚本，再挂依赖 `HookScript` 的样式状态；绑定后追加同一事件须用 `HookScript`，避免 `SetScript` 覆盖移出／隐藏清理。

## 3. 原生租约、职责真源与 Guide 接入

- 原生输入租约（`Native`）写入前须核对当前所有权，外部宿主接管后立即停止写入并归还原快照；受保护硬件操作必须留在硬件点击回调内，不放进动画或定时器。
- 正式申请职责由原生 `GetLFGRoles()` / `SetLFGRoles()` 持有，队员 PvP 排队职责由 `GetPVPRoles()` 持有；不得从专精、存档或配置包预选／兜底，也不因取消或失败回滚原生选择。
- `LycheeGroup_Guide` 的文件与符号隔离由 `check_architecture.cjs` 拦截；引导只借用真实 `Group.Catalog` 并用私有 `Provider` 隔离样例与偏好，借用回调／方法按身份归还，不安装永久 `HookScript` 或常驻 `OnUpdate`。

## 4. 测试与性能验证原则

- 固定主题测试在构造前注入配置，重载测试须重建会话并复用存档（不能用关窗重开模拟重载）。
- 性能验收严格按 [perfermance.md](perfermance.md) 口径执行：不得通过强制 GC、截断合法搜索结果、丢弃有效事件、关闭默认动画或删减玩家数据美化读数；离线替身与程序回调不代替实机硬件交互或原生峰值验收。
