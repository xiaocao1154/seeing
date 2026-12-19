# 像素关内界面与提示音 · 本地试玩

从 codex/pixel-menu 的 1dc30d08785d6861969af439cd0809327b87f8d2 新开 codex/pixel-hud。工程在 D:/六周展游戏-盲/seeing-pixel-hud。桌面「《盲》像素界面试玩」指向同名试玩目录下的 Windows/Seeing.exe，旁边另有 Web、预览和音效试听。原有入口不改。未上传、未改官网，旧曲仍仅本地使用。

界面基础放在 scripts/ui/pixel_ui.gd。正文默认 720p 下 24 像素，心声、触觉反馈和记录正文共享字号，事件大字例外。标题月牙、窗灯和大脑是控件绘制。三维门牌和开发者诊断继续使用原字体。游戏设置里的界面字体、界面动效、界面音效沿用原存档键 menu_pixel、menu_motion、menu_volume，镜头独立。参考 [Lovers in a Dangerous Spacetime 的高反差文字](https://gameaccessibilityguidelines.com/lovers-in-a-dangerous-spacetime-text-presentation/) 和 [The Last Door 的字体选择案例](https://gameaccessibilityguidelines.com/use-simple-clear-text-formatting/)。

按用户本轮新授权，仅为界面制作四种短音。不加配音或关内音乐。tools/make_pixel_ui.py 用 Python 标准库按 docs/pixel_ui_sounds.json 合成，运行后原音在 .godot/raw。对每个文件运行 sound-studio 的 python sound.py master 输入.wav 输出.wav --preset ui，输出到 assets/audio/interface，再用 audition 制作试听页。技能合成依赖 numpy 下载未成功，实际使用该技能的母带、测量和试听功能。四段 48 kHz、16 位、单声道、峰值约 −6 dB，游戏内另衰减 15 或 19 dB，界面静音不动空间声。不自动播放心声提示音。

运行 tests/test_pixel_hud.tscn 前把 APPDATA 指向独立的 .godot/seeing-v5-save-唯一编号。不同测试分开目录，周末的两次进程共用同一个新目录。实测发现两个以 hud 结尾的测试共享目录会沿用清晰大字设置。分开后复测通过。周末续玩需留足时间，不能按退出码判定，查日志末尾检查数。测试记录见 TASKS.md。

## 以下为上一版交接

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
