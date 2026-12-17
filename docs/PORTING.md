# 《盲》开发与迁移

用 Godot 4.3 导入根目录的 `project.godot`，渲染器选兼容模式。先导入资源再测试，避免首次加载找不到全局脚本类。项目使用程序创建的低模场景，保留现有三章和各社区情境。

## 从哪里改

| 入口 | 用途 |
|---|---|
| `scripts/main_menu.gd`、`scripts/main.gd` | 选择、装入与切换关卡 |
| `scripts/autoload/tla_progress.gd`、`tla_notes.gd` | 关卡顺序、进度、设置、故事记录 |
| `data/v4_neighborhood.json`、`data/community_days.json` | 128×112 米社区底图与当天变动，平面图见 `docs/maps` |
| `scripts/community/` | 加载地图，登记、买菜、送饭盒、周日聚餐任务 |
| `scripts/ui/touch_controls.gd`、`scripts/autoload/input_setup.gd` | 多指触控及键鼠动作映射 |
| `scripts/audio/`、`scripts/street_perception.gd` | 总线、环境噪声、室内外听感、声源关注 |

开始改地图前先改配置，运行 `python -B tools/render_v5_days.py` 刷新平面图。用下列命令导入、验证两种周日结局、验证触屏。将命令中的 `godot` 换成本机 Godot 4.3 可执行文件名。

```text
godot --headless --path . --import
godot --headless --path . --fixed-fps 60 res://tests/test_community_days.tscn -- --level=20
godot --headless --path . --fixed-fps 60 res://tests/test_community_days.tscn -- --level=20 --books
godot --headless --path . --fixed-fps 60 res://tests/test_mobile_controls.tscn -- --touch-size=844x390
```

试玩时可用 `godot --path . res://scenes/main.tscn -- --level=17 --touch` 进入星期六。命令行指定关卡不会保存正式进度。其他测试请隔离存档目录。桌面模拟触控不能替代实体手机。

## 资源边界

公开源码使用程序绘制的菜单、项目音效和 Noto Sans SC 字体。请保留 `fonts/OFL.txt`。下载区的成品另将两段获得游戏嵌入许可的市场与过街音效编入资源包，源码没有这两份独立声音文件。涉及听觉方向与循环的测试应区分版本。不要提交本机缓存、签名密钥、账号配置和未确认许可的素材。
