# 空白智能体

在虚拟桌面中连接点阵，积累点和线，解锁科技，用知识改变自动循环的生产方式。

## 启动

用 Godot 4.7.2 导入根目录的 `project.godot`，按 F5 运行 `desktop.tscn`。Windows 试玩包可从 [Releases](https://github.com/hoolnke/BlankAgent/releases) 下载。

点击中央绿点打开桌面。在点科技中升级「感知+」与「新世界」，选择两个不同的点完成连线。在线科技中升级「循环」，回到点阵窗口启动自动生产。

系统窗口可切换三个存档槽。游戏每 20 秒及正常关闭时保存到 `user://` 下的 `slot_1.bin` 至 `slot_3.bin`。启动时若读取失败，可在提示页重试或选择其他槽。切换到损坏的存档时，当前进度会留在原槽。

## 源码导航

- `core/` 管理内容注册、游戏状态、时间推进、生产、统计和存档，`data/` 保存资源、机制参数与科技定义。
- `desktop/` 负责主场景、窗口注册、输入与布局恢复。`apps/apps.gd` 登记内置软件，各软件在同名子目录中实现。
- 每个窗口使用独立的 `desktop/application.gd` 实例。通过 `install_app` 注册、`launch` 打开、`remove_app` 移除。内容包也可通过 `apps` 提供绘制、输入与生命周期回调。
- `ui/` 提供基础绘制，`effects/` 与 `audio/` 负责动画和音效。

版本变化见 [更新记录](CHANGELOG.md)。
