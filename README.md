# bloodZip

[![Build and Release](https://github.com/ns2250225/bloodZip/actions/workflows/release.yml/badge.svg?branch=main)](https://github.com/ns2250225/bloodZip/actions/workflows/release.yml)
[![Latest release](https://img.shields.io/github/v/release/ns2250225/bloodZip)](https://github.com/ns2250225/bloodZip/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

**bloodZip** 是用 [Blood](https://github.com/anomalyco/blood) 编写的原生归档工具、中文图形界面和系统右键集成。7z 容器读写、命令行、GUI 状态与布局均为 Blood 源码实现；不包装、不链接 7-Zip 的 C++ 引擎。官方 7-Zip 仅作为格式互操作与性能测试的对照程序。

> **0.6.0 范围说明**：bloodZip 是可用的核心功能版，不是完整 7-Zip 的逐行移植或功能对等替代品。它支持 7z、ZIP、TAR、XZ、gzip 的常用创建、列表、测试和解压路径；所有格式都支持 `.001` 分卷与分卷识别解压，7z、ZIP、TAR、XZ、gzip 都有默认并行的打包/编解码阶段（gzip 解压仍为顺序）；7z 另支持 AES-256 数据加密和可选加密头（隐藏文件名）。0.6.0 的 GUI 创建、解压、测试都使用异步 CLI、实时进度对话框和完成结果提示，并支持列头排序、Cmd/Ctrl 点击多选、Shift 连续多选和窗口内右键菜单。BCJ2、PPMd、RAR/CAB/ISO 和恢复记录等仍未实现。详见[已知限制](#已知限制)。

![bloodZip 中文图形界面](docs/screenshots/main-window.png)

## 目录

- [与 Ziplyn 的多线程性能对比](#与-ziplyn-的多线程性能对比)
- [与官方 7-Zip 的性能对比](#与官方-7-zip-的性能对比)
- [功能概览](#功能概览)
- [下载与安装](#下载与安装)
- [快速使用](#快速使用)
- [右键菜单集成](#右键菜单集成)
- [构建与 GitHub Actions 自动发布](#构建与-github-actions-自动发布)
- [验证](#验证)
- [已知限制](#已知限制)
- [许可证与第三方组件](#许可证与第三方组件)

## 与 Ziplyn 的多线程性能对比

测试日期 **2027-01-02**。对照程序是 [Ziplyn 1.1.2](https://github.com/Astral-Yang/ziplyn/releases/tag/v1.1.2) 的官方 macOS arm64 CLI 包（可执行文件名为 `ziplark`，基于 Rust 的 Ziplark 引擎；官方 SHA-256 清单校验通过）。本节只比较两者在 **8 线程**下创建、校验和解压 7z/ZIP 的耗时与产物大小，不比较 GUI、格式覆盖范围、压缩算法种类或其他功能。

**测试环境**

| 项目 | 值 |
|---|---|
| 机器 | Mac14,3，Apple M2，8 逻辑核心，8 GiB 内存 |
| 系统 | macOS 26.1 |
| BloodZip | 0.6.0（Blood 0.0.30），arm64 CLI |
| Ziplyn | 1.1.2，随附 `ziplark` CLI（arm64） |
| 线程 | BloodZip `BLOOD_THREADS=8`；Ziplyn ZIP/解压 worker 使用 `ZIPLYN_THREADS=8`，其 7z LZMA2 压缩按可用核心数（8）多线程运行 |

**语料与方法**：沿用 [scripts/benchmark.py](scripts/benchmark.py) 的语料构造：`docs/*.md`（不含基准报告）、`bloodzip/` 源码，以及确定性生成的两个 2 MiB 二进制文件（不可压缩随机数据和 4 KiB 重复块）。共 **305 个文件、12.00 MiB（12,578,471 字节）**。7z 与 ZIP 都使用级别 6（BloodZip `-mx=6`，Ziplyn `--level default`）；两个工具各自创建归档、各自执行完整性校验并各自解压，每次解压后的文件清单 SHA-256 都与原始语料一致。先预热 1 次，再分两批各计时 **5 次**（共 10 个样本）取中位数；系统页缓存为热缓存，使用临时目录，时间包含进程启动与归档读写。命令如下（ZIP 只需把扩展名替换为 `.zip`）：

```sh
BLOOD_THREADS=8 bloodzip a out.7z corpus -mx=6 -y
BLOOD_THREADS=8 bloodzip t out.7z
BLOOD_THREADS=8 bloodzip x out.7z -o extract -y
ZIPLYN_THREADS=8 ziplark create out.7z corpus --level default
ZIPLYN_THREADS=8 ziplark test out.7z
ZIPLYN_THREADS=8 ziplark extract out.7z -o extract --overwrite
```

| 格式 | 工具 | 压缩中位数 | 压缩速度 | 归档大小 | 压缩后 / 原始 | 解码校验 `t` | 解压落盘 `x` |
|---|---|---:|---:|---:|---:|---:|---:|
| 7z | **BloodZip 0.6.0** | **0.4196 s** | **28.59 MiB/s** | 3.58 MiB | 29.88% | **0.0280 s** | 0.0947 s |
| 7z | Ziplyn 1.1.2（`ziplark`） | 2.1566 s | 5.56 MiB/s | **3.43 MiB** | **28.58%** | 0.0636 s | **0.0787 s** |
| ZIP | **BloodZip 0.6.0** | **0.0330 s** | **363.5 MiB/s** | 4.10 MiB | 34.16% | **0.0067 s** | 0.0678 s |
| ZIP | Ziplyn 1.1.2（`ziplark`） | 0.0553 s | 216.9 MiB/s | 4.10 MiB | 34.18% | 0.0075 s | **0.0333 s** |

**结果解读**

- 7z：BloodZip 的压缩中位数是 Ziplyn 的 **19.5%**（约 **5.1 倍**速度），解码校验约 **2.3 倍**快，归档约大 **4.6%**；解压落盘 Ziplyn 约快 **20%**。
- ZIP：BloodZip 的压缩中位数是 Ziplyn 的 **59.7%**（约 **1.7 倍**速度），解码校验约快 **11%**，归档大小基本持平（相差约 0.04%）；解压落盘 Ziplyn 约快 **2.0 倍**。
- 这只是一次单机实测：同一台 Apple M2、同一份约 12 MiB 语料、各自默认多线程压缩设置和 8 线程，不是稳定基准或全场景结论。ZIP 的压缩/校验耗时只有几十毫秒，进程启动与文件系统开销占比很高；Ziplyn 的格式覆盖、GUI 与功能数量不在本表比较范围内。

## 与官方 7-Zip 的性能对比

下面是在本机对同一份 7z 语料做的实测，不是估算。测试日期为 **2027-01-02**，详细结果和复现命令见 [docs/benchmark.md](docs/benchmark.md)。

以下性能数据采集自 bloodZip **0.2.0**；0.3.0 至 0.6.0 的 7z 默认压缩/解压路径沿用同一实现，但没有重新运行这份基准。0.4.0 新增的 ZIP/XZ/TAR/gzip 并行路径和全格式分卷不在该 7z 基准内。

**测试环境**

| 项目 | 值 |
|---|---|
| 机器 | Mac14,3，Apple M2，8 逻辑核心，8 GiB 内存 |
| 系统 | macOS 26.1 |
| bloodZip | 0.2.0，Blood 0.0.30，arm64 release 构建 |
| 7-Zip | 官方 26.07（arm64 命令行 `7zz`），仅作测试对照 |

**语料**：`docs/*.md`（不含基准报告本身）、`bloodzip/` 源码，以及确定性生成的两个 2 MiB 二进制文件（不可压缩随机数据和 4 KiB 重复块数据）。共 **304 个文件、11.89 MiB（12,463,167 字节）**。级别 6、7z 固实归档；先预热一次，再计时 **5 次**并取中位数；系统页缓存为热缓存。

### 默认多线程（主要对比）

bloodZip 0.2.0 默认使用全部 8 个逻辑核心并行压缩和解码。7-Zip 使用自己的级别 6 默认设置：自动选择线程和字典（本次测得 `LZMA2:12m`）。

| 工具 | 压缩中位数 | 压缩速度 | 归档大小 | 压缩后 / 原始 | 解码校验 `t` | 解压落盘 `x` |
|---|---:|---:|---:|---:|---:|---:|
| **bloodZip 0.2.0（默认多线程）** | **0.39 s** | **30.45 MiB/s** | 3.56 MiB | 29.98% | **0.027 s** | 0.084 s |
| 7-Zip 26.07（级别 6 默认多线程） | 0.97 s | 12.25 MiB/s | 3.43 MiB | 28.82% | 0.047 s | **0.078 s** |

**多线程后的结果解读**：在本次测试中，bloodZip 的压缩耗时是 7-Zip 默认设置的 **40.2%**（约 **2.5 倍**速度），解码校验（`t`，完整解码 + CRC、不写文件）耗时是 7-Zip 的 **58.1%**（约 **1.7 倍**速度）。实际解压落盘（`x`，含创建 300 多个文件和目录）中位数为 0.0836 s 对 0.0783 s，**与 7-Zip 接近**（约慢 6.8%）。归档体积为 3.56 MiB，对 7-Zip 的 3.43 MiB，约大 **4.0%**。

### 同参数单线程（单线程实现效率对比）

这一组把 bloodZip 限制为 `BLOOD_THREADS=1`，并把 7-Zip 限制为相同 LZMA2 参数（8 MiB 字典、BT4、`fb=64`、`lc=3`、`lp=0`、`pb=2`）、单线程、固实归档。

| 工具 | 压缩中位数 | 压缩速度 | 归档大小 | 压缩后 / 原始 | 解码校验 `t` | 解压落盘 `x` |
|---|---:|---:|---:|---:|---:|---:|
| bloodZip 0.2.0（`BLOOD_THREADS=1`） | 1.89 s | 6.30 MiB/s | 3.44 MiB | 28.95% | 0.080 s | 0.137 s |
| 7-Zip 26.07（同参数单线程） | **1.89 s** | **6.31 MiB/s** | **3.40 MiB** | **28.63%** | **0.046 s** | **0.080 s** |

在单线程下，bloodZip 的压缩时间与 7-Zip 基本持平（100.1%），解码校验和解压落盘约为 7-Zip 的 171.9%/170.5%，归档约大 1.1%。**速度上的领先主要来自多线程并行，而不是单个编码器已经超过 7-Zip。**

> **结论边界**：在本次 Apple M2、macOS 26.1、11.89 MiB 语料、级别 6 固实 7z 的测试中，默认多线程 bloodZip **压缩速度显著快于 7-Zip 默认设置，解码校验也更快；实际解压落盘比 7-Zip 慢约 7%；压缩包仍比 7-Zip 大约 4%**。没有在所有语料、机器、格式或体积指标上全面超过 7-Zip。复现方法见 [scripts/benchmark.py](scripts/benchmark.py)，需要本机有构建好的 `bloodzip` 和官方 `7zz`。

多线程实现会把 LZMA2 输入切成独立的字典重置段并行编码/解码，这减少了对跨段历史的利用，因此通常比单线程固实压缩略大。可用 `BLOOD_THREADS=N` 限制线程数。完整测试条件与逐项数据见 [docs/benchmark.md](docs/benchmark.md) 和 [docs/benchmark.json](docs/benchmark.json)。

## 功能概览

### 命令行（`bloodzip`）

- **7z 创建**：单固实块 LZMA2（`-mx=0` 为 Copy）、`-mx=0..9`、多子流 CRC32、UTF-16LE 名称、FILETIME、WinAttributes、空文件和空目录。
- **7z 加密**：可选 AES-256-CBC 数据加密（7zAES 编码器；密码转为 UTF-16LE，使用 SHA-256 迭代 KDF，cycles=19、16 字节随机 salt/IV）；`-pPASSWORD`、`--password=PASSWORD` 或 `BLOODZIP_PASSWORD` 环境变量。默认只加密数据流、header 为明文；使用 `--encrypt-header` 或兼容别名 `-mhe=on` 可同时加密 header，使**文件名和目录名在不知道密码时不可见**。可与官方 7-Zip 双向互操作，加密、加密头与分卷可叠加。加密目前仅支持 7z。
- **分卷（所有格式）**：`-vSIZE` 把完整归档切成 `name.7z.001`、`name.zip.001`、`name.tar.001`、`name.xz.001`、`name.gz.001` 等编号卷（也可用于 `.tar.gz` 命名），不会写出未分卷的基文件。读取 `.001` 或任意后续编号卷时自动定位并从 `.001` 开始按序拼接。`-y` 重写会清理旧的多余分卷；加密和分卷可叠加。当前分卷在完整归档生成后按固定字节数切分，读取时整组载入内存。
- **7z 读取**：明文头、压缩头以及官方 `-mhe=on` 生成的加密头；Copy、LZMA1、LZMA2、Deflate、Delta、8 种简单 BCJ（x86、ARM、ARMThumb、ARM64、PPC、IA64、SPARC、RISC-V）和 AES-256 解码；校验所有已定义 CRC。本软件也能写出使用独立随机 salt/IV 的 AES-256 加密头。
- **默认多线程**：7z LZMA2 压缩/分段解码、ZIP 条目压缩/解码、TAR 成员打包与 CRC 校验、XZ 多块压缩/多块解码（失败自动回退顺序解码）、gzip 多成员压缩均自动使用 Blood 任务池。`BLOOD_THREADS=N` 限制线程数；gzip 解压受 DEFLATE/成员流格式限制仍为顺序；TAR 只有打包和校验阶段可并行，文件落盘仍顺序。
- **其他格式**：纯 Blood 的 ZIP（含 ZIP64）、TAR（USTAR/PAX/GNU）和 XZ；gzip 使用 Blood 标准库。支持创建、列表、测试、解压和分卷。ZIP 使用并行条目压缩/解码；XZ 使用多块并行压缩（磁盘上的 XZ 归档在同一多块容器中），读取时按 XZ 索引并行解码多块；gzip 压缩输出为多个标准 gzip 成员串接，官方 gzip/7-Zip 均可读取。
- **安全行为**：默认拒绝覆盖已有输出；解压拒绝路径穿越、绝对路径和符号链接目录逃逸；拒绝归档符号链接输入。

### 中文图形界面（`bloodZip` / `BloodZip.app`）

![归档视图与解压对话框](docs/screenshots/extract-dialog.png)

- 7-Zip File Manager 风格布局：`文件 / 编辑 / 视图 / 工具 / 帮助` 菜单、`添加 / 解压 / 测试 / 新建文件夹 / 删除 / 信息 / 上级 / 刷新` 工具栏、可编辑地址栏、`名称 / 大小 / 类型 / 修改时间` 列表和状态栏。
- 浏览本地目录；打开 7z/ZIP/TAR/XZ/gzip 归档；在归档内进入/返回虚拟目录。
- **添加到压缩包**（7z/ZIP/TAR/XZ/GZ、压缩级别 0–9、显示参与项目数；所有格式可设置 MiB 分卷大小，7z 可额外设置密码）、**解压**（目标路径、覆盖、取消目录层级、完成后打开目标目录）、**测试压缩包**、**新建文件夹**、**重命名**、**删除确认**、**详细信息**、**选项**、**关于**。
- **异步任务与完成反馈**：点击“添加”、确认“解压”或“测试压缩包”后立即显示响应式进度对话框（动画进度条、目标路径/归档、运行状态），CLI 在后台异步执行；完成后弹出“创建完成”“解压完成”或测试结果对话框，创建结果列出位置、项目数、格式、压缩级别、分卷和加密信息，失败则显示明确错误。进度对话框不能误点遮罩或按 Esc 关闭，避免后台任务失去反馈。进度条是动画式忙碌指示，不是字节百分比。
- **列表交互**：点击列头按名称/大小/类型/修改时间排序（再次点击切换升/降序，目录优先）；单击选择、双击打开；Cmd/Ctrl 点击切换多选，Shift 点击选择连续范围，右键点击行弹出窗口内操作菜单（解压/测试/添加/重命名/删除/详细信息）。全选、取消选择和反向选择仍可通过“编辑”菜单或快捷键使用。
- **添加对话框**：可选 7z 密码并勾选“同时加密文件名（7z 加密头）”（默认勾选，仅 7z + 密码时生效）。其他格式的密码加密仍会被明确拒绝，分卷大小适用于所有格式。
- **加密归档**：打开加密的 7z 时 GUI 显示密码输入对话框；正确密码用于本次会话的列表、测试和解压，错误密码会再次提示。密码不写入磁盘；密码输入框为明文显示，没有掩码。
- 支持全选、取消选择、反向选择和 Cmd/Ctrl 快捷键。
- 界面固定为简体中文；macOS 应用程序菜单也中文化。macOS 使用透明标题栏与全尺寸内容视图，GUI 预留 28 pt 标题栏安全区，菜单栏位于其下，不会与关闭/最小化/最大化按钮重叠。
- 操作通过同目录的 `bloodzip` CLI 执行，GUI 与 CLI 使用同一归档引擎。可用 `BLOODZIP_CLI` 覆盖 CLI 路径。

更多界面行为、快捷键和未实现项见 [docs/gui.md](docs/gui.md)。

### 右键集成

| 平台 | 集成方式 | 已实现动作 |
|---|---|---|
| macOS | 原生 `NSServices`（Finder 的 Services / 快速操作） | Extract Here、Extract to Folder、Compress to 7z、Compress to ZIP、Open with BloodZip、**添加到压缩包… (BloodZip)** |
| Windows | HKCU 单用户经典注册表动词 + PowerShell helper | 解压到当前目录/文件夹、压缩为 7z/ZIP、用 BloodZip 打开/压缩当前目录、**Add to Archive with BloodZip...** |
| Linux | Nautilus Scripts、Dolphin service menus、Nemo actions | 解压到当前目录/文件夹、压缩为 7z/ZIP、**添加到压缩包…**（打开 GUI 添加对话框） |

macOS 的第三方动作位于 **Finder → 右键 → 服务/快速操作**，不是顶层右键项；顶层菜单需要额外签名 Finder Sync/Share 扩展。Windows 动作是单选的，在 Windows 11 位于“显示更多选项”。Linux 按文件管理器分别适配。安装、限制和卸载见 [docs/integrations.md](docs/integrations.md)。

## 下载与安装

所有正式版本和滚动构建都发布在 [GitHub Releases](https://github.com/ns2250225/bloodZip/releases)。每个 Release 都附带 `SHA256SUMS`。

| 平台 | 发行文件 | 说明 |
|---|---|---|
| macOS 15+（arm64 + x86-64） | `BloodZip-macos-universal.zip` | 通用 `BloodZip.app`，内置 GUI 和 CLI；ad-hoc 签名，未公证 |
| macOS（可选） | `BloodZipServices-macos-universal.zip` | Finder Services 集成，内嵌 CLI/GUI |
| Windows 10/11 x86-64 | `BloodZip-windows-x64.zip` | `bloodzip.exe`、`bloodzip-gui.exe`、右键安装脚本、文档 |
| Linux x86-64 | `BloodZip-linux-x64.tar.gz` | GUI + CLI + `lib/libwgpu_native.so` + 右键脚本 + 文档 |

### macOS

1. 解压 `BloodZip-macos-universal.zip`，将 `BloodZip.app` 移到 `Applications`。首次打开如果被 Gatekeeper 拦住，请右键应用并选择“打开”。
2. 可选：解压 `BloodZipServices-macos-universal.zip`，将 `BloodZipServices.app` 放到 `Applications` 并启动一次，以注册 Finder Services。它没有 Dock 图标，会常驻后台处理菜单动作。
3. 命令行可执行文件在 `BloodZip.app/Contents/MacOS/bloodzip`。

macOS 包为 ad-hoc 签名、未做 Apple 公证；这是个人/开源构建的已知限制。

### Windows

1. 解压 `BloodZip-windows-x64.zip` 到任意目录。
2. 双击 `bloodzip-gui.exe` 启动 GUI，或在 PowerShell 中运行：

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
   ```

   可选的 `-Associate` 会注册可选的文件关联 ProgID/OpenWith。
3. 卸载右键菜单运行 `uninstall.ps1`。

Windows GUI/CLI 由 GitHub Actions 在 Ubuntu 上用 Blood + blood-zig + Zig 交叉编译，在 Windows 上尚未进行实机交互验证。GUI 当前使用控制台 PE 子系统，启动时可能出现短暂控制台窗口。

### Linux

```sh
tar -xzf BloodZip-linux-x64.tar.gz
cd BloodZip
./bloodzip-gui                    # 直接启动 GUI
./install-context.sh              # 可选：安装 CLI/GUI、桌面项和右键菜单
```

Linux GUI 依赖 Vulkan 驱动（Mesa、Intel、AMD 或 NVIDIA）、Wayland 或 X11（XWayland 可用）以及中文字体（如 Noto Sans CJK SC）。`libwgpu_native.so` 已随包附带；`install-context.sh` 会把 GUI、CLI 和库安装到 `~/.local/share/bloodzip/`。仅使用 CLI 时不需要这些图形依赖。

## 快速使用

```sh
# 创建归档
bloodzip a backup.7z notes.txt 资料/ -mx=6

# 7z AES-256 加密（只加密数据，文件名仍可见）
bloodzip a secret.7z 资料/ -p'你的密码'

# 同时加密 7z header，隐藏文件名和目录名
bloodzip a secret-names.7z 资料/ -p'你的密码' --encrypt-header

# 分卷（所有格式；最小 64 KiB，生成带 .001、.002… 后缀的编号卷）
bloodzip a backup.7z 资料/ -v64m
bloodzip a site.zip site/ -v64m
bloodzip a disk.img.xz disk.img -v64m

# 可选：限制任务池线程数（默认使用全部可用核心）
BLOOD_THREADS=4 bloodzip a backup.7z notes.txt 资料/ -mx=6

# 列表、完整性测试、解压
bloodzip l backup.7z
bloodzip t backup.7z
bloodzip x backup.7z -o restored/ -y

# 加密与分卷归档的读取；密码也可用 BLOODZIP_PASSWORD 传入
bloodzip t secret.7z -p'你的密码'
BLOODZIP_PASSWORD='你的密码' bloodzip x secret.7z -o restored/
bloodzip x backup.7z.001 -o restored/

# 选择任意编号卷也会自动从 .001 开始拼接
bloodzip t backup.7z.002

# 其他格式
bloodzip a site.zip site/ -mx=6
bloodzip a logs.tar logs/
bloodzip a disk.img.xz disk.img
bloodzip a disk.img.gz disk.img
```

`-y` 会允许覆盖已有输出；不传时默认拒绝覆盖。更多选项运行 `bloodzip --help`。GUI 中对应操作使用“添加”“解压”“测试压缩包”等中文菜单和对话框。

默认并行路径包括 7z LZMA2、ZIP 条目、XZ 多块和 gzip 多成员压缩；gzip 解压仍为顺序处理。右键菜单的“添加到压缩包…”入口会打开 GUI 的添加对话框并预选传入的项目，可在其中设置压缩包名、格式、任意格式的分卷大小和 7z 密码。由于还没有掩码密码输入控件，GUI 的密码框以明文显示，请注意周围环境。

**分卷自动识别解压**：所有支持格式都能使用编号分卷，例如 `.zip.001`、`.tar.gz.001`、`.xz.001`、`.gz.001` 和 `.7z.001`。选中 `.001` 分卷（CLI、GUI 与 macOS Finder Services 也支持 `.002` 等后续编号卷）后，右键的 **Extract Here / Extract to Folder（解压到当前文件夹/同名文件夹）**会交给 BloodZip 自动识别归档格式并从第一卷拼接解压，无需手动改名或先合并。macOS Finder Services 通过 `public.data` 接收编号卷文件并由 `IsArchive` 识别；Windows 为 `.001` 注册解压动词，PowerShell helper 按归档格式推导目标文件夹名；Linux 的 Nautilus/Dolphin/Nemo helper 也识别任意受支持归档的编号卷。Linux 的 Nemo 菜单按 `.001` 扩展名匹配，Dolphin 额外匹配 `application/octet-stream`。

如果解压目标位置已有同名文件，右键解压会先弹出**是否覆盖**确认（macOS 为“覆盖/不覆盖”按钮，Windows 为 Yes/No，Linux 通过 zenity/kdialog/yad）。只有确认覆盖后才会带 `-y` 重试；选择不覆盖会停止解压并保留现有文件。创建新压缩包不会静默覆盖已有输出。

## 右键菜单集成

### macOS 当前用户安装

在 macOS 上，`integrations/macos/install.sh` 可把构建目录中的两个应用到 `~/Applications` 并注册 Finder Services；也可以按[下载与安装](#下载与安装)手动放入 `Applications` 后启动 `BloodZipServices.app`。动作列表见[右键集成](#右键集成)。

### Windows / Linux

- Windows：解压发行包后运行 `install.ps1`；只写入 `HKCU`，不需要管理员权限。
- Linux：运行 `./install-context.sh`；卸载运行 `./uninstall-context.sh`。

右键集成的六个 macOS 动作已在本机通过 Apple `NSPerformService` API 实际触发验证；Windows PowerShell 脚本和 Linux 文件管理器菜单脚本尚未在对应桌面实机运行。

## 构建与 GitHub Actions 自动发布

### 工作流

自动构建定义在 [`.github/workflows/release.yml`](.github/workflows/release.yml)，它会在以下场景运行：

| 触发 | 行为 |
|---|---|
| 推送到 `main` | 构建并测试三平台；更新滚动预发布 `continuous`（不覆盖正式版本） |
| 推送 `v*` 标签（如 `v0.6.0`） | 构建并测试三平台；创建/更新对应的正式 GitHub Release |
| Pull Request | 只构建和测试，不发布 |
| 手动 `workflow_dispatch` | 构建并按当前分支发布滚动预发布 |

三个构建作业并行执行：

| 作业 | Runner | 产物 |
|---|---|---|
| `macos` | `macos-15`（Apple Silicon） | `BloodZip-macos-universal.zip`、`BloodZipServices-macos-universal.zip` |
| `linux` | `ubuntu-24.04` | `BloodZip-linux-x64.tar.gz`（含原生编译的 GUI） |
| `windows` | `ubuntu-24.04` | `BloodZip-windows-x64.zip`（Blood + blood-zig + Zig 交叉编译的 PE 文件） |

`release` 作业等待三个平台构建成功后：

1. 下载三平台产物；
2. 生成 `SHA256SUMS`；
3. 用仓库的 `GITHUB_TOKEN`（`contents: write`）创建或更新 GitHub Release 并上传全部文件。

发布工具链版本在 CI 中固定为：Blood `0.0.30`、Zig `0.17.1`、wgpu-native `29.0.1.1`（Linux）、7-Zip `26.07` 仅用于互操作测试。构建依赖安装脚本位于 [scripts/ci/](scripts/ci/)。

### 发布新版本

```sh
git tag v0.6.0
git push origin v0.6.0
```

若存在 `docs/release-notes/v0.6.0.md`，工作流会把它作为 Release 说明；否则使用 GitHub 自动生成的说明。滚动构建使用标签 `continuous`，标记为 prerelease。

### 本机构建

在 macOS 上：

```sh
export PATH="$HOME/.blood/bin:$PATH"
export BLOOD_CC=/opt/homebrew/opt/llvm/bin/clang

./scripts/build-macos.sh             # CLI + GUI + universal BloodZip.app
./scripts/build-macos-services.sh    # Finder Services 提供程序
./scripts/test-gui.sh                # GUI 自测 + 离屏 Metal 渲染
./scripts/test.sh dist/bloodzip-macos-arm64
```

Linux 与 Windows 的构建步骤见工作流；也可以直接运行 `scripts/ci/install-blood.sh`、`scripts/ci/install-wgpu-native.sh` 等脚本在本机复现。工具链版本、下载校验值和平台限制见 [docs/build.md](docs/build.md)。

## 验证

- **CLI 回归**：本机完整 **67 项**通过，覆盖 7z 0/6 级、Copy/LZMA/LZMA2/Deflate、8 种 BCJ、Delta、ZIP/TAR/XZ/gzip、官方 7-Zip 互操作、AES-256 数据加密与加密头创建/读取、错误密码与缺失密码、`BLOODZIP_PASSWORD`、加密头读写、分卷与加密分卷、官方 7-Zip 分卷、损坏归档、路径穿越和符号链接安全，以及 >3 MiB 并行 LZMA2 归档；另含多块 XZ 并行压缩/解码、多成员 gzip 压缩、ZIP/TAR 并行条目往返，ZIP/TAR/XZ/gzip 四种格式的分卷创建和从 `.002` 解压比较，以及 GUI 异步任务使用的隐藏状态文件成功/失败标记。GitHub Actions 的 macOS/Linux job 运行同一脚本的 **58 项**：其中 9 项 BCJ/Delta 解码测试以 Windows 交叉产物作为测试夹具，只在构建了该产物的本机工作区执行，CI 中自动跳过；另有 13 项 Blood 原生测试在 CI 中通过。
- **Blood 原生测试**：13 项通过（含 AES-256 FIPS-197 测试向量和加密头往返/隐藏元数据测试）。
- **GUI 操作自测**：通过 GUI 状态机实际创建 7z/ZIP/TAR/XZ/gzip、所有格式的 `.001` 分卷、加密分卷 7z 和加密头 7z，验证异步创建/测试/解压的进度与完成提示、分卷打开/测试、7z 密码打开流程、错误密码拒绝、解压、CRC 测试、内容比对、列排序、Cmd/Ctrl 多选、Shift 范围选择、右键菜单、双击打开、新建/重命名/删除文件夹。
- **GUI 真实窗口**：macOS 实窗确认标题栏安全区和中文菜单无重叠；通过可访问性接口实际点击验证了列排序、Cmd 多选、Shift 范围、右键菜单、双击打开文件夹和异步解压完成提示；Finder Services 六个动作经 `NSPerformService` 实际触发。
- **渲染**：macOS arm64/x86-64 的离屏 Metal 渲染通过；GitHub Actions 的 Linux job 也用 wgpu-native Vulkan 和 Mesa lavapipe 通过了主界面离屏渲染（2240×1440 PNG）。macOS 截图位于 [docs/screenshots/](docs/screenshots/)。
- **性能**：BloodZip 0.6.0 与 Ziplyn 1.1.2 的 8 线程 7z/ZIP 对比见[与 Ziplyn 的多线程性能对比](#与-ziplyn-的多线程性能对比)。0.2.0 与官方 7-Zip 的历史 7z 对比、复现脚本和原始数据见 [docs/benchmark.md](docs/benchmark.md)、[scripts/benchmark.py](scripts/benchmark.py) 和 [docs/benchmark.json](docs/benchmark.json)。

## 已知限制

- **归档引擎**：所有格式都支持 `.001` 分卷；7z 另外支持 AES-256 数据加密与可选加密头。ZIP/TAR/XZ/gzip 不支持加密；仍不支持 BCJ2 写入/读取、PPMd、RAR、CAB、ISO、NSIS、UDF、WIM、恢复记录、归档内更新/删除；对未知编码器报错而不是猜测解码。
- **加密与分卷边界**：加密目前仅支持 7z；分卷支持 7z/ZIP/TAR/XZ/gzip。7z 数据流使用 AES-256；CLI 默认只加密数据流（文件名可见），加 `--encrypt-header` / `-mhe=on` 可同时加密 header 隐藏文件名和目录名；GUI 的添加对话框在设置 7z 密码时默认勾选加密文件名。可以读取官方 7-Zip 的 `-mhe=on` 加密头，也可以创建官方 7-Zip 能读取的加密头。没有密码验证 MAC，错误密码通过 header/数据解码或 CRC 失败发现；AES-256-CBC、7z KDF 和加密头编码均未经过独立密码学审计，已用 FIPS-197 向量和官方 7-Zip 双向互操作验证。GUI 和 Add 对话框的密码框为明文显示，没有掩码；CLI `-p` 会把密码放在进程参数中，建议用 GUI 或环境变量传递。分卷是整包生成后按固定字节数切分，读取时按 `.001`、`.002` 顺序全部载入内存；不支持从中间卷恢复、跨卷并行或分卷写入磁盘的流式处理。
- **GUI**：没有拖放、复制/移动、收藏、多窗口/标签、列宽调整；创建、解压和测试通过分离 CLI 异步执行并显示进度/完成提示，新建文件夹、重命名、删除仍是同步本地文件系统操作（通常很快，但操作巨大目录时窗口可能短暂停顿）。进度条是动画式忙碌指示，不是按字节百分比。
- **语言**：GUI 固定为简体中文，没有语言切换；CLI 输出和错误信息仍为英文。
- **多线程范围与权衡**：7z LZMA2、ZIP 条目、TAR 成员打包/CRC、XZ 多块（压缩和读取）以及 gzip 压缩会自动使用任务池；gzip 解压和 TAR 解压落盘仍为顺序，ZIP/TAR 的最终写盘也为顺序，XZ 多块解码失败会回退到顺序解码。并行 XZ 块和 gzip 成员会放弃跨块/跨成员的历史匹配，通常比单流压缩略大；可用 `BLOOD_THREADS=N` 限制线程数。7z 的具体基准数据见上文，其他格式尚未建立与 7-Zip 的同机基准表。
- **平台验证**：macOS 已实窗运行；Windows GUI/CLI 已交叉编译并打包，但尚未在 Windows 实机交互验证；Linux GUI 在 GitHub Actions 的 Ubuntu 环境中编译、执行操作级自测并通过离屏 Vulkan 渲染，但尚未在交互式 Linux 桌面中验证窗口交互和右键菜单。
- **macOS 签名**：应用为 ad-hoc 签名，未公证；Finder 第三方动作位于 Services/快速操作而不是顶层 Finder 菜单。
- **Windows/Linux 右键**：Windows 经典动词是单选的，Windows 11 位于“显示更多选项”；Linux 菜单按 Nautilus/Dolphin/Nemo 分别提供，未在完整 Linux 桌面会话中做过实机点击验证。
- **安全与元数据**：解压不会恢复权限位、时间戳、属主或 xattr；归档内容和密码只在本进程内存中处理，密码不会写入归档或磁盘（GUI 仅在本次界面会话中保留）；归档内容整体驻留内存（7z 读取上限约 1 GiB 输入、10 万成员、约 4 GiB 解码输出，分卷拼接后同样受此限制）。

## 许可证与第三方组件

项目原创 Blood 代码使用 MIT 许可证，见 [LICENSE](LICENSE)。第三方组件（Blood 工具链、纯 Blood 的 xz/zip/tar/UI 包、7-Zip 参考源码与仅用于测试的官方 `7zz`）的许可证和来源见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) 及 [bloodzip/vendor/PROVENANCE.md](bloodzip/vendor/PROVENANCE.md)。

7-Zip 是 Igor Pavlov 的商标。bloodZip 是独立项目，与 7-Zip 官方没有隶属或背书关系。

## 仓库结构

| 路径 | 内容 |
|---|---|
| `bloodzip/app/` | CLI、7z 容器读写、安全解压 |
| `bloodzip/gui/` | 中文 `pkg/ui` GUI、对话框、GUI 操作自测 |
| `bloodzip/vendor/` | 本地 vendored 的 Blood UI 与 xz/zip/tar 源码 |
| `integrations/` | macOS、Windows、Linux 右键集成 |
| `scripts/` | 构建、打包、测试、性能基准与 CI 安装脚本 |
| `docs/` | GUI、构建、兼容性、集成文档和截图 |
| `vendor/7zip-src/` | 7-Zip 26.07 参考源码（仅作参考，不参与构建） |
| `vendor/7zip-bin/` | 官方 7-Zip macOS `7zz`（仅作测试预言机，不随 Release 分发） |
| `.github/workflows/release.yml` | 三平台自动构建、测试和 GitHub Release 发布 |
