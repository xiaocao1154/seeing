# 晚风电台 · 本地增量

基于 `codex/pixel-menu` 的 `1827a4e`。桌面仍用「《盲》像素菜单」，现在指向「《盲》晚风电台试玩/Windows/Seeing.exe」。同目录留有上一版入口。Windows 与 Web 已在本机导出，未上传，未修改官网。首页「前往官网」沿用现有 https://the-last-axiom.pages.dev/ ，网站仍显示旧名称。以后换域名请同步修改 `scripts/main_menu.gd` 中的 WEBSITE 和菜单测试。

电台按 M 打开，默认使用 [已署名的钢琴曲](MENU_MUSIC.md)。原音乐在本机存在才提供切换按钮，公开源码可以只带新曲。包含私人原曲的试玩包不可直接对外发布。玩家重心、眨眼与敲杖反应均由菜单动效开关控制。关内音频和原剧情不变。

## 之前的像素主菜单交接

当前分支 `codex/pixel-menu`，基于 `55f78f1`。本地 Windows 入口是「《盲》像素菜单」，旧的「《盲》市场试玩」依然直达周六。菜单演出在 `scripts/ui/menu_evening.gd` 和 `menu_street.gd`，选项外观在 `menu_choice.gd`，偏好沿用 `TlaProgress`。见[验证记录](PIXEL_MENU.md)。

本轮按新要求先本地验证，推送或发布前等授权。不要上传私人音乐、含有音乐的本地包或覆盖官网。没有改动关卡，也未发现可核实的双日市场源码。后续如收到单独补丁，先比对主菜单、进度和音频代码。

## 历史 · 市场窄道交接

从 `dot/market-lane` 的 `5052fb0` 开独立分支 `codex/market-playtest`。仅补慢走轻触与鲜菜摊木筐声音，保留赶时间和绕行选择。已将改动同步到 GitHub 独立分支。未合并到 main，未发布新安装包。后续经验证的游戏更新也同步到 GitHub，保留旧包和其他人的提交。

Windows 入口见 [首页](../README.md)。已用干净解压的源码和 Godot 4.3 验证首次导入、启动与音频加载，桌面快捷方式只留在本机。

[试玩记录与复测命令](MARKET_PLAYTEST.md) · [下一步](TASKS.md)。继续前先看工作区和远端差异。请勿覆盖旧包或提交专用录音。
