# BloodZip

用 [Blood](https://github.com/anomalyco/blood) 编写的原生归档工具、7-Zip File Manager 风格 GUI 和系统右键集成。核心 7z 容器读写、图形界面与命令行均为 Blood 源码实现，不包装、不链接 7-Zip 的 C++ 引擎。

![BloodZip 图形界面](docs/screenshots/main-window.png)

> **范围说明（0.1.0）**：这是可用的核心重构版和 7-Zip 风格文件管理器，不是完整 7-Zip 的逐行移植或功能对等替代品。GUI 已提供菜单栏、工具栏、地址栏、文件/归档列表和主要操作对话框；没有实现 7-Zip 的全部功能（见下方限制）。macOS 原生 GUI 已完成构建与运行验证；Windows GUI 已交叉编译；Linux 预编译包目前提供 CLI 与右键集成，GUI 需在 Linux 上按依赖原生构建。macOS Finder 的第三方右键动作位于系统 **Services/Quick Actions** 区域，而不是顶层菜单项。

## 图形界面

![归档浏览与解压对话框](docs/screenshots/extract-dialog.png)

`BloodZip.app` 是真正的原生 GPU 窗口（Blood `pkg/ui`，macOS 上为 AppKit + Metal），界面为简体中文。macOS 使用透明标题栏与全尺寸内容视图，GUI 在顶部预留 28 pt 原生标题栏安全区，菜单栏位于其下，因此不会与窗口左上角的关闭/最小化/最大化按钮重叠。

- 7-Zip File Manager 风格布局：`文件 / 编辑 / 视图 / 工具 / 帮助` 菜单、`添加 / 解压 / 测试 / 新建文件夹 / 删除 / 信息 / 上级 / 刷新` 工具栏、可编辑地址栏、`名称 / 大小 / 类型 / 修改时间` 列表和状态栏。
- 浏览本地目录；在列表中打开 7z/ZIP/TAR/XZ/gzip 归档；在归档内进入/返回虚拟目录。
- **添加到压缩包** 对话框：7z、ZIP、TAR、XZ、GZ，压缩级别 0–9，显示将使用的条目数量。
- **解压** 对话框：目标路径、是否覆盖、是否取消目录层级、是否完成后打开目标目录。
- **测试压缩包**、**新建文件夹**、**重命名**、**删除（带确认）**、**详细信息**、**选项**、**关于 BloodZip**。
- **全选 / 取消选择 / 反向选择** 以及 Cmd/Ctrl 快捷键（O/N/E/T/I/A/Q、Shift+A/N、F2、F5、Option/Alt+Up、Enter、Escape）。
- 操作由同目录的 BloodZip CLI 执行，因此 GUI 与 CLI 使用完全相同的归档实现和校验逻辑；GUI 可用 `BLOODZIP_CLI` 覆盖 CLI 路径。

完整按键、行为与未实现项见 [GUI 文档](docs/gui.md)。

## 右键菜单集成

| 平台 | 集成 | 当前状态 |
|---|---|---|
| macOS | `BloodZip.app` + `BloodZipServices.app`（5 个原生 `NSServices`：Extract Here、Extract to Folder、Compress to 7z、Compress to ZIP、Open with BloodZip） | **已安装到本机 `~/Applications` 并注册**；通过 Apple `NSPerformService` API 实际触发验证 |
| Windows | 解压包中的 `install.ps1` 注册单用户 Explorer 经典右键动作与可选 ProgID/OpenWith | 已交叉编译 GUI/CLI 并写好 PowerShell 脚本；本机没有 Windows/PowerShell，尚未在 Windows 上执行 |
| Linux | CLI 安装包附带 Nautilus Scripts、Dolphin service menus、Nemo actions | 右键 helper 已在 macOS 上用同一 BloodZip CLI 实测；Linux 文件管理器菜单安装脚本未在 Linux 桌面运行 |

![文件菜单](docs/screenshots/file-menu.png)

**macOS 当前已安装**：在 Finder 中右键文件/文件夹 → **Services（服务）/快速操作**：

- `Extract Here with BloodZip`
- `Extract to Folder with BloodZip`
- `Compress to 7z with BloodZip`
- `Compress to ZIP with BloodZip`
- `Open with BloodZip`

如需仅在本机 macOS 上改用顶层 Finder 右键菜单，需要额外开发带 Finder Sync/Share 扩展、签名与授权的 App Extension；当前提供的是无需管理员权限、已实测可调用的 Services 方案。Windows 侧没有签名 COM `IExplorerCommand`，因此只注册了单选的经典注册表动词（Windows 11 位于“显示更多选项”）；Linux 侧按文件管理器分别适配。安装、限制与卸载见 [右键集成文档](docs/integrations.md)。

## 交付物

| 平台 | 文件 | 说明 |
|---|---|---|
| macOS（arm64 + x86-64） | [BloodZip.app](dist/BloodZip.app) | 通用 GUI + CLI 应用包；ad-hoc 签名；两个架构均做了离屏 Metal 渲染验证 |
| macOS 应用压缩包 | [BloodZip-macos-universal.zip](dist/BloodZip-macos-universal.zip) | 便于拷贝/分发的 `BloodZip.app` 压缩包 |
| macOS Services | [BloodZipServices.app](dist/BloodZipServices.app) | 通用原生 Finder Services 提供程序，内嵌 CLI/GUI |
| macOS Services 压缩包 | [BloodZipServices-macos-universal.zip](dist/BloodZipServices-macos-universal.zip) | 便于拷贝/分发的 `BloodZipServices.app` 压缩包 |
| macOS arm64 / x64 | [bloodzip-macos-arm64](dist/bloodzip-macos-arm64)、[bloodzip-macos-x64](dist/bloodzip-macos-x64) | 独立 CLI；已通过 37 项检查（x64 经 Rosetta 2） |
| macOS ARM / Intel GUI | [bloodzip-gui-macos-arm64](dist/bloodzip-gui-macos-arm64)、[bloodzip-gui-macos-x64](dist/bloodzip-gui-macos-x64) | 独立 GUI 二进制 |
| Windows x64 | [BloodZip-windows-x64.zip](dist/BloodZip-windows-x64.zip) | `bloodzip.exe` + 交叉编译的 `bloodzip-gui.exe` + 右键安装脚本；GUI 含 D3D12/DirectWrite/DComp 导入，运行时未在 Windows 上验证 |
| Linux x64（glibc 2.27+） | [BloodZip-linux-x64.tar.gz](dist/BloodZip-linux-x64.tar.gz) | Linux CLI 已交叉编译并检查 ELF 结构与依赖，附 Nautilus/Dolphin/Nemo 右键脚本；未在 Linux 主机上运行；**不含可用的 Linux GUI 二进制** |

校验和见 [dist/SHA256SUMS](dist/SHA256SUMS)。当前用户安装位置：

- `~/Applications/BloodZip.app`
- `~/Applications/BloodZipServices.app`

## 快速使用

```sh
# 打开图形文件管理器（也可用 open --args 传初始目录/归档）
open dist/BloodZip.app
open dist/BloodZip.app --args /path/to/archive.7z

# 或直接运行包内 GUI 二进制
./dist/BloodZip.app/Contents/MacOS/bloodzip-gui
```

CLI 仍可使用：

```sh
./dist/bloodzip-macos-arm64 a backup.7z notes.txt 资料/
./dist/bloodzip-macos-arm64 l backup.7z
./dist/bloodzip-macos-arm64 t backup.7z
./dist/bloodzip-macos-arm64 x backup.7z -o restored/
./dist/bloodzip-macos-arm64 e backup.7z -o flat/
./dist/bloodzip-macos-arm64 a site.zip site/
./dist/bloodzip-macos-arm64 a logs.tar logs/
./dist/bloodzip-macos-arm64 a disk.img.xz disk.img
./dist/bloodzip-macos-arm64 a disk.img.gz disk.img
```

CLI 选项：`-mx=0..9`、`-o DIR`/`-oDIR`、`-y`、`-t7z`/`-tzip`/`-ttar`/`-txz`/`-tgz`、`-mhc=off`、`l --json`。`a` 每次创建新归档；目标存在时需 `-y`。

## 7z 实现与 7-Zip 源码

7-Zip 26.07 官方源码已下载到 `vendor/7zip-src` 作为格式与行为参考；其 `CPP/` 下 869 个 C++ 文件约 29.1 万行。官方 `7zz` 26.07 作为互操作测试预言机保存在 `vendor/7zip-bin`，不参与构建、不嵌入交付物。

- **7z 写入**：单固实 LZMA2（`-mx=0` 为 Copy）文件夹、多子流 CRC32、UTF-16LE 名称、FILETIME、WinAttributes、空文件和目录位图、完整签名/起始头 CRC。
- **7z 读取**：明文头与压缩头；Copy、LZMA1、LZMA2、Deflate、Delta 与 8 种简单 BCJ（x86、ARM、ARMThumb、ARM64、PPC、IA64、SPARC、RISC-V）线性链；所有已定义 CRC 都校验。
- **其他格式**：Blood 纯语言 `zip`、`tar`、`xz` 与 `std.compress.gzip`；支持 ZIP/TAR/XZ/GZIP 的创建、列表、校验和解压。

这是行为重构与核心子集重写，不是逐文件翻译；没有掩盖未移植的 7-Zip 功能。

## 验证

- Blood 原生测试 11 项通过；CLI 端到端检查 37 项通过（7z 0/6 级、Copy/LZMA/LZMA2/Deflate/BCJ/Delta 官方归档、ZIP/TAR/XZ/gzip、官方 7-Zip 26.07 互操作、损坏检测、路径穿越/符号链接拒绝）。
- GUI 操作自测：用 GUI 状态机实际创建 7z/ZIP/TAR/XZ/gzip，执行解压/CRC 测试/内容比对，再创建、重命名、删除文件夹，全部通过。
- GUI 离屏 Metal 渲染验证了主窗口、归档视图、文件菜单、解压/添加/选项/关于对话框；截图在 [docs/screenshots](docs/screenshots)。
- macOS 实窗无障碍树确认：窗口顶部 28 pt 标题栏安全区、其下 27 pt 中文菜单栏，菜单按钮不与交通灯重叠；系统应用菜单（编辑/视图/窗口/隐藏/退出）同样为中文。
- macOS 右键服务经 LaunchServices 注册为 Services，并通过 `NSPerformService` 实际执行了全部 5 个动作。
- Windows GUI/CLI 交叉编译成功，PE 含 D3D12/DirectWrite/DComp 等 GUI 导入；Linux CLI/ELF 与右键 helper 已检查/测试。Linux/Windows 原生运行验证边界见下。

## 构建

```sh
export PATH="$HOME/.blood/bin:$PATH"
export BLOOD_CC=/opt/homebrew/opt/llvm/bin/clang

./scripts/build-macos.sh             # CLI + GUI + universal BloodZip.app
./scripts/build-macos-services.sh    # Finder Services 提供程序
./scripts/test-gui.sh                # GUI 操作自测 + 离屏渲染
./scripts/test.sh dist/bloodzip-macos-arm64

./scripts/build-cross.sh             # Linux/Windows CLI 与 Windows GUI
./scripts/package-cross.sh           # Windows zip 与 Linux tar.gz
./scripts/package-release.sh         # 汇总打包、生成并校验 dist/SHA256SUMS

./integrations/macos/install.sh      # 安装到 ~/Applications 并注册 Finder Services
```

精确工具链版本、下载校验值、Zig/blood-zig 安装与跨平台限制见 [构建文档](docs/build.md)。本机已安装 Blood `0.0.30` 与对应工具链。

## 已知限制

- **GUI 未实现**：拖放、复制/移动、收藏、更新既有归档、密码/加密对话框、基准测试、多窗口/标签、列宽调整/排序、Ctrl/Cmd 点击多选、窗口内右键弹出菜单。详见 [GUI 文档](docs/gui.md)。
- **界面语言**：GUI 固定为简体中文，未提供语言切换；CLI 输出与错误信息仍为英文。
- **7z 未实现**：加密、BCJ2、多输入复杂编码符、PPMd、RAR/CAB/ISO 等 7-Zip 支持的其它格式/编解码器；对未知项报错，不猜测解码。
- **系统集成**：macOS 位于 Finder 的 Services/快速操作区域而非顶层菜单；Windows 为经典注册表单选动词、无 COM 扩展且 GUI 带控制台窗口；Linux 为文件管理器特定菜单，未预编译可用 Linux GUI。
- **运行验证边界**：本机是 macOS；Windows GUI/右键脚本和 Linux 文件管理器菜单脚本未在目标系统上实际运行。Linux 预编译包仅有 CLI 与右键 helper。
- 整包和解压结果驻留内存；7z 读取上限约 1 GiB 输入、10 万成员、约 4 GiB 解码输出。解压不恢复权限位、时间戳、属主或 xattr。
- 没有 7z GUI 的像素级 Windows 复刻；GUI 是使用 Blood 原生控件的 7-Zip 风格实现。

## 目录

| 路径 | 内容 |
|---|---|
| `bloodzip/app/` | Blood 归档引擎、CLI 与 `l --json` |
| `bloodzip/gui/` | Blood GUI、操作自测与界面状态 |
| `bloodzip/vendor/` | 纯 Blood 的 xz/zip/tar 与 UI 依赖源码 |
| `integrations/macos/` | Finder Services 源码、Info.plist、安装/卸载脚本 |
| `integrations/windows/` | PowerShell 右键安装/卸载与 helper |
| `integrations/linux/` | Linux 右键 helper 与文件管理器安装脚本 |
| `scripts/` | 构建、打包和验证脚本 |
| `docs/` | GUI、右键集成、架构、兼容性、构建与截图 |
| `dist/` | 应用包、可执行文件、归档发行包与校验和 |
| `vendor/7zip-src/` | 7-Zip 26.07 参考源码（保留原始许可证） |
| `vendor/7zip-bin/` | 仅用于测试的官方 7-Zip macOS 二进制 |

原创 Blood 代码使用 MIT 许可证，见 [LICENSE](LICENSE)；第三方组件见 [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES.md)。
