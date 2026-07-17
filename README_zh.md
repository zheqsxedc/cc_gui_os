# NeoOS (ComputerCraft 图形化操作系统)

面向 `Minecraft 1.21.1 + NeoForge + ComputerCraft` 的图形化操作系统，支持窗口管理、App 插件化、外接显示器控制面板，并提供多文件函数库与应用生态。

## 功能概览

- 类 Windows 桌面：任务栏、开始菜单、方形图标、蓝色背景
- 窗口系统：聚焦、拖拽、最小化、最大化、关闭
- App 开发适配：`/neoos/apps/*.lua` 自动加载
- 函数库系统：`/neoos/lib/*.lua`，App 可通过 `api.neo.require("xxx")` 调用
- 应用生态：内置 `App Store` + 本地仓库 `/neoos/repo` + 包管理器
- 一行安装：`bootstrap.lua + manifest.lua` 远程拉取部署
- 自动更新：开机自动检查更新并自动应用（可在 CMD/PowerShell 中开关）
- 组网系统：自动识别有线/无线 modem，支持 DHCP 动态分配 IP
- 可靠传输层：ACK/重传/离线缓存（重启后继续投递）
- 共享算力：支持跨机器派发算式任务并回收结果
- 外设支持：显示器、硬盘驱动器（drive）、modem 自动识别
- 外部显示器：自动识别 monitor，触控启动 App/切换运行窗口
- 内置 App：About、Files、Notes、Calculator、Clock、Device Manager、Command Line、Code Studio、App Store、CMD、PowerShell、Process Manager、Network Manager、Resource Manager、Paint、Snake

## 目录结构

```text
/
├─ install.lua
├─ bootstrap.lua
├─ manifest.lua
├─ startup.lua
└─ neoos/
   ├─ lib/
   │  ├─ compute_service.lua
   │  ├─ core.lua
   │  ├─ event_bus.lua
   │  ├─ fsx.lua
   │  ├─ net.lua
   │  ├─ package.lua
   │  ├─ shellx.lua
   │  └─ ui.lua
   ├─ repo/
   │  ├─ index.lua
   │  └─ apps/
   │     └─ todo_plus.lua
   └─ apps/
      ├─ _template.lua
      ├─ about.lua
      ├─ calc.lua
      ├─ cmd.lua
      ├─ clock.lua
      ├─ code_studio.lua
      ├─ device_manager.lua
      ├─ files.lua
      ├─ network_manager.lua
      ├─ notes.lua
      ├─ paint.lua
      ├─ powershell.lua
      ├─ process_manager.lua
      ├─ resource_manager.lua
      ├─ snake.lua
      ├─ store.lua
      ├─ terminal.lua
      └─ visual_programmer.lua
```

## 一行安装

将项目托管到可访问的原始文件地址后执行：

```lua
wget run <bootstrap_url> <repo_raw_base_url>
```

示例：

```lua
wget run https://your.host/neoos/bootstrap.lua https://your.host/neoos
```

安装脚本会读取 `manifest.lua` 并自动拉取全部系统文件。

## 自动更新

- 一行安装后会自动写入更新通道到 `/neoos/update.db`
- 系统启动时会自动检查远程 `manifest.lua`，发现新版本会自动更新并重启
- 也可手动在 `CMD/PowerShell` 使用：
  - `update check`
  - `update apply`
  - `update auto on`
  - `update auto off`
  - `update set <repo_raw_base_url>`

## 安装方法

### 手动安装

1. 把 `startup.lua` 放到电脑根目录 `/startup.lua`
2. 创建目录 `/neoos/apps`
3. 把 `neoos/apps` 下所有 `.lua` 文件复制到游戏内对应目录
4. 重启电脑：`reboot`

### 一键安装

1. 把 `install.lua`、`startup.lua`、`neoos/` 放在同一目录（例如 `/disk/neoos_pkg`）
2. 运行 `install.lua`（会自动备份旧 `/neoos` 到 `/neoos_backup`）
3. 安装完成后执行 `reboot`

## 使用说明

- `Start`：打开应用菜单（含重启/关机/刷新显示器）
- 任务栏应用按钮：
  - 点当前应用：最小化
  - 点其他应用：切换并置顶
- 桌面图标：双击打开 App
- 桌面图标：支持鼠标拖动位置，双击打开 App
- 桌面文件：读取 `/desktop` 目录并生成可拖动图标，双击用 Code Studio 打开
- 标题栏按钮：`_` 最小化、`[]/R` 最大化/还原、`X` 关闭

## 外部显示器（Monitor）

- 将 monitor 连接到电脑后会自动识别
- 外屏显示 `External Panel`：
  - 左侧触控：启动 App
  - 右侧触控：激活运行中的窗口
- 插拔外设后会自动刷新，也可在 Start 菜单点 `Refresh Monitor`

## 新增系统软件

- Device Manager：查看外设清单，实时刷新，红石侧边读写与脉冲输出
- Command Line：内置命令行，支持 `ls/cd/peripherals/rsget/rsset/open/edit` 等命令
- Code Studio：文本式编程 IDE，可新建 App、编辑 Lua、保存并热重载应用

## 文本式编程（Code Studio）

- 打开 `Code Studio`
- `F2`：创建新 App（输入 `<id> <name>`，自动生成模板到 `/neoos/apps/<id>.lua`）
- `F3`：打开任意文件（输入绝对路径）
- `F5`：保存文件
- `F6`：保存并刷新应用列表（新 App 立刻出现在桌面和开始菜单）

生成的 App 模板默认包含：
- UI 绘制示例（`ctx.clear/ctx.text`）
- 红石输入读取与输出控制（`redstone.getInput/setOutput`）
- 外设变化事件监听（`peripheral/peripheral_detach`）

## App 开发接口（简版）

每个 App 是一个返回 table 的 Lua 文件，参考 `_template.lua`：

```lua
return {
  id = "my_app",
  name = "My App",
  icon = "A",
  minW = 24, minH = 8,
  defaultW = 34, defaultH = 12,

  init = function(api) return {} end,
  draw = function(ctx) end,
  event = function(ctx, ev) end,
}
```

`ctx` 常用字段：
- `ctx.w / ctx.h`：内容区尺寸
- `ctx.text(x,y,s,fg,bg)`：绘制文本
- `ctx.fill(x,y,w,h,bg)`：填充区域
- `ctx.clear(bg)`：清空内容区
- `ctx.state`：App 状态对象
- `ctx.api`：启动时注入 API（可访问 `ctx.api.neo`）

`api.neo` 常用字段：
- `api.neo.require(name)`：加载 `/neoos/lib/<name>.lua`
- `api.neo.reloadApps()`：请求系统热重载应用
- `api.neo.emit(name, ...)`：发送自定义事件
- `api.neo.rootDir/appDir/libDir/repoDir`：系统目录
- `api.neo.net`：组网对象（`getIP/listPeers/send/joinGroup/scan`）
- `api.neo.net.send(ip, app, data, { reliable = true })`：可靠传输
- `api.neo.net.getPeerPeripherals(ip)`：查看远端外设
- `api.neo.net.getLocalPeripherals()`：查看本机外设
- `api.neo.compute`：共享算力对象（`submit/poll/getStats`）
- `api.neo.listProcesses()/killProcess()/focusProcess()`：进程管理

`ev.type` 常见事件：
- `mouse_click`（含 `ev.x/ev.y`）
- `mouse_scroll`（含 `ev.dir`）
- `key`（含 `ev.p1` 键码）
- `char` / `paste`

## 应用生态（App Store）

- 打开 `App Store`，可浏览仓库包并安装/卸载
- 仓库索引：`/neoos/repo/index.lua`
- 仓库 App 源码：`/neoos/repo/apps/*.lua`
- 安装后会复制到 `/neoos/apps/` 并自动触发刷新

默认示例包：`Todo Plus`
