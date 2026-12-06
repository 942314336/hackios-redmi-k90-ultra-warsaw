# hackios-redmi-k90-ultra-warsaw — REDMI K90 Ultra 上的 iOS 26

把 [HackiOS](https://github.com/oosexgang/hakios-xnu-kernel)（XNU ＋ 未修改的 iOS 用户态）移植到 **REDMI K90 Ultra（SM8750，型号 `M332BF`，社区代号 `warsaw`）**。内核基于 HackiOS／annibale 的 XNU 源码，为 warsaw 编到 12377.121.6；真机运行 iOS 26.6.2（`iPhone18,3` / 23G90），Android 保留在另一个槽位，随时可以切回。项目仍在实验阶段，目前只在一台 K90 Ultra 上验证过，其他机型需要独立移植。

warsaw 侧不是改个面板：P12X 1280×2772、GT9916K 触摸、WCN7850 Wi-Fi、设备自己的 GPU zap、Metal AIR 编译器、559 个 launchd job，都要在这台机器上逐项对齐、验证；散热也是自研的四风扇 ＋ 3 mm 纯铜鳍片 ＋ 双热管。下面按上游设备仓的格式写，但内容和证据是我们自己的。

**这条线有什么不一样**

1. **双线，不是单线。** 先在 iPadOS 17.7.11（21H461）上走了 315 轮主线，APFS、launchd、Data 种子、跳过器都啃过；显示线最后停在“三个 daemon 活着、帧源面纯黑”。12-05 深夜换到 iOS 26.6.2，21H461 的代码、镜像和记录保留作回退。旧线不是废稿；它把 21H461 的用户态卡点、显示 selector 和 SharedCacheSlide 的教训留在了报告里，换线时我们知道该带走什么、该放弃什么。
2. **硬件也是自研的。** 这台 K90 Ultra 的散热不是原厂：四风扇、3 mm 纯铜鳍片、双热管，旧视频实测室温 29℃ 持续解热 17W。iOS 26 的 SpringBoard、Metal 编译、App Store 一起来，没这套散热根本撑不住。
3. **有证据链，不只是一张状态表。** 300 多轮、一轮只改一个行为、判据发火前写死、照片读数、负结果都留在 [完整报告](docs/2026-12-06-full-report.zh.md) 里。状态表告诉你现在在哪，报告告诉你为什么能到这儿。

**贡献边界**

| 层 | 来源 | 我们做了什么 |
|---|---|---|
| HackiOS 内核／用户态 | OOSEX GANG（`oosexgang`） | 取用、编译、适配 |
| annibale K90 移植 | `iola1999` | 取用、改 warsaw、提 PR |
| warsaw 设备层 | 我们 | P12X 面板、GT9916K 触摸、WCN7850、GPU zap、AIR 编译器、559 job、双系统 |
| warsaw UEFI | 我们（基于 Mu-Silicium／annibale） | warsawPkg、P12X XML、FDT、FB PCD |
| 散热 | 我们（自研） | 四风扇、3 mm 铜鳍片、双热管 |
| 证据／报告／Release | 我们 | 300+ 轮、完整报告、打包 |

## 1. 当前进展

截至 2026-12-07：

| 方面 | 状态 |
|---|---|
| 桌面与系统应用 | 锁屏、主屏、控制中心、设置、App Store 启动；559 个 launchd job；常用 app 6/6 可通过 URL 启动（设置、照片、备忘录、Safari、App Store、地图），点图标路径在 559 job 后打通（App Store 已验证）；SpringBoard 零退出。部分 app 内点按仍待查 |
| 双系统与数据 | Android 在 `a` 槽，iOS 在 `boot_b`；`darwin` 16 GiB、`darwin_var` 103.969 GiB、`darwin_nvram` 32 MiB；重启可复现，回 Android 用 `set_active a` |
| 图形与显示 | P12X 面板 1280×2772、60 Hz；Adreno 830 经 Mesa freedreno 渲染；`AnnibaleGPU` 注册，`MTLCommandBuffer` 完成 |
| 触摸与按键 | Goodix GT9916K；滑动/翻页/列表滚动已修（tftouch2，抬起时 finger `range` 归零）；熄屏一次上滑点亮、第二次解锁（tftouch5）；内核→backboardd 1:1 投递，位置更新约 125 Hz；app 内部分 tap/长按仍待查；电源键、音量键未逐项验收 |
| 声音 | 未打通；音频仍是 bring-up 值 |
| 网络与无线 | Wi-Fi 电源、PCIe、MHI、ath12k、WMI、wifid 扫描级已通；实测听到 14 个 AP（2.4/5 GHz），11d 首扫中止已修；蓝牙到 bluetoothd 全通（HCI/LMP 13、设置显示蓝牙开；未配对设备）；未关联真实 AP；蜂窝未接 |
| 相机 | 广角 OVX8000 + 前置 OV20B40 预览/拍照已通；2x 数字变焦、闪光灯链路可用（低于 45°C）；超广角未接；录像缺 AVE 编码驱动；AF 仍固定焦点 |
| 视频与网页 | Safari 可启动；网页视频、硬件解码未测；相机录像不可用（缺 AVE） |
| 安装应用 | TrollStore + 5 个开源 IPA 安装成功；SideStore/AltStore/UTM-SE 可正常打开；PPSSPP 可启动但黑屏（Vulkan/MoltenVK）；Delta 缺 OpenGL ES；App Store 仍未联网 |
| 传感器 | 广角/前置相机传感器已接；其余传感器未接 |
| 电池与温控 | BQ27Z561 电量计、71% ＋ 充电；高负载会触发 `status 3` 温控；内置风扇驱动 + FanUI 四档（0/51/65/98%，默认 65%）；禁用三个空转 daemon 后 cluster 52.6/52.9°C、电池 47.55°C；未做长时间烤机 |

公开 Release [ios26-desktop1](https://github.com/942314336/hackios-redmi-k90-ultra-warsaw/releases/tag/ios26-desktop1)（2026-12-06）只放文档、`tools/`、`SHA256SUMS` 和 `manifest.json`。**预构建的 desktop1 镜像、loader、payload、root26 和 `gen80000_zap.mbn` 不随公开 Release 分发**——它们含 Apple／厂商文件，由使用者从自己的 IPSW 和手机中生成。本机私有的预构建工作集约 48.65 MB，留作自用。

### 几个硬数字

| 项 | 值 |
|---|---|
| 面板 | P12X 1280×2772，60 Hz |
| 锁屏 → 主屏 | 04:01 → 04:08（2026-12-06） |
| launchd | 559 个 job |
| Wi-Fi 扫描 | 14 个 AP / 98 信道（2.4/5 GHz） |
| 蓝牙 | HCI 13 / LMP 13，bluetoothd 接管 |
| 相机 | 2560×1920 RAW10；静态 2352×1764 |
| 内置风扇 | 四档 0/51/65/98%，默认 65%；98% vs 0% 低 1.0–1.3°C |
| IPA | 5/5 安装；3/5 正常打开 |
| 外置散热（自研） | 四风扇 ＋ 3 mm 铜鳍片 ＋ 双热管，29℃ / 17W |
| 主线 | 315 轮 iPadOS 17.7 ＋ 显示线几百轮 |
| 预构建包（私有） | 48.65 MB，不公开 |

## 2. 两条线：21H461 与 iOS 26

| 线 | 结果 | 现在的作用 |
|---|---|---|
| iPadOS 17.7.11（21H461） | 315 轮主线：APFS 第 77 轮、launchd 第 200 轮、Data 种子第 250 轮、跳过器第 276–315 轮；显示线最后三个 daemon 活着、帧源面纯黑 | 代码、镜像和报告保留作回退；显示 selector、IOReport、SharedCacheSlide 的教训留在报告里 |
| iOS 26.6.2（23G90） | 12-05 深夜换线；12-06 04:01 锁屏、04:08 主屏；12-07 蓝牙、风扇、相机、IPA、触摸修复陆续接通 | 当前主线 |

换线不是把旧线删掉。21H461 的代码、镜像和报告留在仓库里，需要时可以重建；设备上现在的双系统是 Android ＋ iOS 26，回 Android 用 `set_active a`。iOS 26 线把 annibale 的用户态、warsaw 的 P12X 面板和 GT9916K 触摸接在一起；loader 是在 iola1999 的 `xnuloader` 平台表里加 `platform_warsaw`，UEFI 是在 Mu-Silicium／annibale 基础上做 warsawPkg。

## 3. 体验

- 手机：已解锁 bootloader 并获取 root 的 REDMI K90 Ultra。
- 电脑：macOS 或 Linux，装有 Python 3、7-Zip、`adb` 与 `fastboot`。构建内核需要 Mac（Xcode）和 Docker；只刷现成镜像不需要。
- 首次安装要从 Android 的 `userdata` 划出 iOS 系统盘（16 GiB）和数据盘（大小自选），写分区前请先备份个人数据。

公开 Release 不含预构建 iOS 镜像，因为 `root26.apfs`、payload、zap 和 96 MiB 镜像都含 Apple／厂商文件。要体验，按 [完整报告](docs/2026-12-06-full-report.zh.md) 第 7 节从**自己的 IPSW 和手机固件**构建；构建脚本和说明在公开 Release 的 `tools/` 里。

如果你已经在本机构建了私有的 `warsaw-ios26-flash-desktop1.img`，刷机命令是：

```sh
fastboot set_active b
fastboot flash boot_b warsaw-ios26-flash-desktop1.img
fastboot reboot
```

如果槽位状态坏过，先刷原厂 `images/misc.img`（8 KB），再 `set_active b`。只想起一次、不写槽：`fastboot set_active b` 后 `fastboot boot warsaw-ios26-loader.img`。回 Android：`fastboot set_active a`，再重启。

包内 `RELEASE-NOTES.txt` 有构建和刷机说明。21H461 线的刷机记录在 `FLASHING.md`／`FLASHING.zh.md`，不要和 iOS 26 的步骤混用。

## 4. 开发与证据

构建内核、用户态和引导镜像需要 Mac（Xcode）和 Docker，完整步骤、实测时间和踩坑记录在 [完整报告](docs/2026-12-06-full-report.zh.md) 第 7–9 节。

- 构建机：Mac mini（macOS 27.0.1、Xcode 27.2 / iPhoneOS SDK 27.2、clang 21）；Linux 只做固件提取和日志分析。
- 系统镜像：`iPhone18,3_26.6.2_23G90_Restore.ipsw`；内核 XNU 12377.121.6；UEFI 为 warsawPkg（P12X 面板 1280×2772、live-fdt、FB PCD）。
- 用户态基线：annibale（REDMI K90）的 iOS 26.6.2 用户态，warsaw 侧补 P12X 面板、GT9916K 触摸和风扇 UI。
- 工具：`tools/` 是当前用的脚本（`boot_zc.sh`、`shot.sh`、`annsh`、`mkstandalone.py`、`reseal-loader-img.py`、`mkjobs.py`、`mkcache.py`）；`scripts/` 是 21H461 线的存档。
- 上游 PR：touch identity/range 修复已提 [PR #1](https://github.com/iola1999/hackios-xnu-userland/pull/1)；kernel 的 `platform_warsaw` 和 UEFI 的 warsawPkg 还在整理。

我们记录证据的方式，和只贴一张成功截图不一样：

| 级别 | 含义 | 例子 |
|---|---|---|
| A 实测 | 同屏读数、内核日志、回读哈希直接支持 | 04:08 桌面、`adreno8: zap: PAS 13`、`root26.apfs` 回读 sha 一致 |
| B 复现 | 两次以上独立起机，或两条独立通道一致 | SpringBoard 的 trap 四次同址、mobileactivationd 偏移两次逐位相同 |
| C 单次 | 只有一次观测，尚未交叉验证 | 部分 Wi-Fi 计数器、单次帧颜色 |
| D 推断 | 代码/文档推出，尚未上板 | `wifid` 的 `gets 11` 结果集、部分 selector 上游语义 |

## 5. 仓库

| 仓库 | 内容 | 分支 |
|---|---|---|
| [hackios-redmi-k90-ultra-warsaw](https://github.com/942314336/hackios-redmi-k90-ultra-warsaw) | 本仓库：文档、长报告、脚本、Release | `main` |
| `hackios-xnu-kernel` | XNU、loader、Metal 驱动；warsaw platform（待上游） | `k90-port` |
| `hackios-xnu-userland` | 用户态适配、镜像与图形工具；touch 修复 PR #1 | `k90-port` |
| `hackios-mu-silicium` | loader 镜像里的 warsaw UEFI（待上游） | `k90-port` |

### 致谢

这里的署名不是客套：这套东西里能跑的部分，大部分来自别人的仓。下面只列我们实际拿过东西、或者实际对照过关键结论的项目；完整清单在 [完整报告](docs/2026-12-06-full-report.zh.md) 第 13 节和仓库历史里。

| 项目 | 作者／组织 | 地址 | 我们拿了什么 |
|---|---|---|---|
| **HackiOS**（内核） | OOSEX GANG（`oosexgang`） | <https://github.com/oosexgang/hakios-xnu-kernel> | 自研 EFI 引导器、Mu-Silicium 移植、Apple 闭源驱动的替代件；整个项目的源头 |
| **HackiOS**（用户态） | OOSEX GANG（`oosexgang`） | <https://github.com/oosexgang/hackios-xnu-userland> | 用户态基线、iOS 提取／注入／图形工具 |
| **annibale K90 移植** | `iola1999` | <https://github.com/iola1999/hackios-redmi-k90-annibale> | 设备工作区、kernel/userland `k90-port`、`docs/PORTING.md`、双系统手册、`dts2panelxml.py` |
| **Mu-Silicium** | Project Silicium | <https://github.com/Project-Silicium/Mu-Silicium> | UEFI 核心、`oem ramdisk` |
| **uefi-dada** | `7Night-kqx` | <https://github.com/7Night-kqx/uefi-dada> | UEFI／ABL、`SILICIUM_UEFI.fd` |
| **UniXNU** | UniXNU 组织 | <https://github.com/UniXNU/UniXNU> | 构建系统、boot-arg、`scripts/unixnu/*`、`make-data-seed.py` |
| **drivers/RamBlock** | UniXNU 组织 | <https://github.com/UniXNU/RamBlock> | `selectVolumeSeed()` 的 UUID 匹配逻辑 |
| **drivers/GopFramebuffer** | UniXNU 组织 | <https://github.com/UniXNU/GopFramebuffer> | 早期显示实验的组件 |
| **UniXNU-Pagani_SM8750**／**sm8750-common** | `IssacL04` | <https://github.com/IssacL04/UniXNU-Pagani_SM8750>、<https://github.com/IssacL04/UniXNU-sm8750-common> | SM8750 配置、面板常量、`GopFramebuffer` 的 catalog 名字 |
| **UniXNU-piano** | `donyanchen` | <https://github.com/donyanchen/UniXNU-piano> | 同 OS build 21H461、同 SM8750；`packed_data_ramdisk` ＋ `oem ramdisk` 的绕行路子 |
| **UniXNU-xiaomipad8pro** | `lenzhang` | <https://github.com/lenzhang/UniXNU-xiaomipad8pro> | 证明这块平板能启某种 Darwin；macOS 27.3 对照 |
| **hakios-arm64e-dada** | `superboyyy` | <https://github.com/superboyyy/hakios-arm64e-dada> | iOS 26 arm64e 线、dada 地址表、`xnu-12377.121.6-dada.patch` |

完整的旧版对比清单（含 `UniXNU-ace6`、`UNIXNU_elden`、`UniXNU-dada`／`dada2`／`hummer`／`myron`、`songyuan-device` 等）在完整报告第 13 节。工具链还用了 Mesa 26.2.5／freedreno、ath12k、apfs-dkms 0.3.18、UEFIReader、7-Zip 和 Python，版本与用途也在那一节。

也感谢 B 站评论区那些追问“改这么狠有什么用”的人——这次 iOS 26 就是回答。

原有许可证和版权声明保留在各仓库中。仓库只放文档、脚本和报告；公开 Release 也不含 iOS／厂商文件。预构建镜像、payload、root26、zap 留在本机，不公开。本仓库原创文档与脚本采用 MIT 许可证（见 `LICENSE`）；三个代码子模块和第三方材料的许可见各自的版权文件。

### 免责声明

本项目与 Apple、小米／Redmi 无隶属、授权或背书关系；文中出现的产品名和商标归各自所有者。所有 iOS 镜像、固件和 IPA 由使用者从自己的设备与 IPSW 取得；本项目只提供研究记录和脚本，不提供任何担保，刷机、分区和数据操作风险自负。
