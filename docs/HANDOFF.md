# 像素主菜单交接

当前分支 `codex/pixel-menu`，基于 `55f78f1`。本地 Windows 入口是「《盲》像素菜单」，旧的「《盲》市场试玩」依然直达周六。菜单演出在 `scripts/ui/menu_evening.gd` 和 `menu_street.gd`，选项外观在 `menu_choice.gd`，偏好沿用 `TlaProgress`。见[验证记录](PIXEL_MENU.md)。

本轮按新要求先本地验证，推送或发布前等授权。不要上传私人音乐、含有音乐的本地包或覆盖官网。没有改动关卡，也未发现可核实的双日市场源码。后续如收到单独补丁，先比对主菜单、进度和音频代码。

## 历史 · 市场窄道交接

从 `dot/market-lane` 的 `5052fb0` 开独立分支 `codex/market-playtest`。仅补慢走轻触与鲜菜摊木筐声音，保留赶时间和绕行选择。已将改动同步到 GitHub 独立分支。未合并到 main，未发布新安装包。后续经验证的游戏更新也同步到 GitHub，保留旧包和其他人的提交。

Windows 入口见 [首页](../README.md)。已用干净解压的源码和 Godot 4.3 验证首次导入、启动与音频加载，桌面快捷方式只留在本机。

[试玩记录与复测命令](MARKET_PLAYTEST.md) · [下一步](TASKS.md)。继续前先看工作区和远端差异。请勿覆盖旧包或提交专用录音。
