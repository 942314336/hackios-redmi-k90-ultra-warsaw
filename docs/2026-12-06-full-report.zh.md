# 从 iPadOS 17.7 到 iOS 26：一台 K90 Ultra 的一个月

English (previous iPadOS 17.7 report): **[2026-11-28-ipados17-report.en.md](2026-11-28-ipados17-report.en.md)**（iOS 26 版待翻译）

**摘要。** 2026-11-04 到 12-06，我们在 REDMI K90 Ultra（社区代号 `warsaw`，SM8750）上，把源码编译的 iPadOS 17.7 XNU 从内核初始化推进到 launchd 和显示线；12-05 深夜换线 iOS 26.6.2，12-06 04:08 进入桌面。本报告按时间顺序记录全过程：每一轮只改一个行为，判据在发火前写死，读数来自同屏照片、内核日志或回读哈希；未经验证的部分单独标注，不与已实测的结论混在一起。

> **范围与声明。** 本报告只记录一台自己拥有、已解锁 bootloader 的 REDMI K90 Ultra 上的实验，不构成对其他设备、账号或服务的绕过指导。文中出现的 iOS 用户态、IPSW 和厂商固件归 Apple 与设备厂商所有；仓库和公开 Release 不包含这些文件，也不提供 IPSW 解密工具。文中的 boot-arg、重签、分区和引导步骤只针对这台研究机，请勿用于不属于你的设备。请自行确认所在地法律以及软硬件许可条款，按本文操作的风险自负。本项目与 Apple、小米／Redmi 无隶属、授权或背书关系。本报告原创文字与仓库脚本采用 MIT 许可证（见仓库根目录的 `LICENSE`），第三方材料归各自作者。

**最后更新：2026-12-07。** 第 15 节是 12 月 6 日下午到 12 月 7 日的新进展。

**怎么读。** 只想知道结果，读第 10、12、15 节；想知道方法，读第 2–6 节和第 11 节；想了解最后一天怎么从黑屏走到桌面，读第 7–9 节；给维护者的问题在第 14 节。

### 目录

1. 起点：一块没有控制台的手机
2. 前 250 轮：内核、APFS、launchd
3. 第 250 轮：种子换了，结果没变
4. 第 276–315 轮：跳过器、999 笔，和一条被自己造出来的「活」
5. 显示线第一战：S130–S214，泵跑起来了，屏还是黑的
6. 显示线第二战：v120–v436，selectors 全答对了，它还是不画
7. 12 月 5 日深夜：换线 iOS 26.6.2
8. 12 月 6 日凌晨：两个缺件
9. 12 月 6 日早上：把桌面变成能用的桌面
10. 现在的边界
11. 方法：这一路学到的东西
12. 证据、产物与复现
13. 借鉴对象
14. 想请维护者回答的问题
15. 12 月 6 日下午到 12 月 7 日：外设、app 和触摸

### 五条结论

1. **换线保留了内核、面板和触摸。** iOS 26 线沿用我们自己的 XNU 12377.121.6（Darwin 25.6.0）、P12X 面板和 GT9916K 触摸；换掉的是用户态和驱动基线。第一次引导到 handoff 后，43 秒的日志停在「Handing display to iOS WindowServer」，距离桌面只差两个文件（第 7–8 节）。
2. **两个缺件都属于「设备专用」或「构建漏拷」。** GPU zap 必须来自目标机自己的 `/odm/firmware/gen80000_zap.mbn`（12,088 字节）；Metal AIR 编译器 `libannibaleair.dylib` 是构建时漏拷，重建后为 14,456,000 字节（第 8 节）。
3. **21H461 线没有白走。** 内核、APFS、launchd、显示驱动、selector、SpringBoard 的 trap 都推进到了「有地址、有字节」的程度；最后停在「三个 daemon 都活着、帧是源面纯黑」。这条线保留作回退，零分区写入的约束也只对 iOS 26 线作废（第 2–6 节、第 10 节）。
4. **点图标不启动 app，最后一堵墙在 launchd job 集。** dev 镜像只跑了 24 个核心 job；release 的 `EXTRA_JOBS` 加 `mkjobs.py --rest` 是 559 个。补上后 App Store 第一次真正启动（第 9 节）。
5. **Wi-Fi 从电源到 wifid 回调的链路已经通了，但「结果集为空」不能当成「没有 AP」。** PCIe L0、MHI mission mode 560 ms、ath12k 的 WMI/信道表/regdb 全过，`wifid` 的 scan 回调 5 次；settlement observer 集合为空，可能是过滤效应，原始 `gets 11` 结果仍在复核（第 9 节）。

### 证据口径与分级

这个项目没有可用的控制台。内核宕机时在屏上打印一屏固定报表，停三百秒后回到 fastboot；一台架在三脚架上的手机拍下这一屏，再由识图端点转写。因此，**读数本身就是需要校准的仪器**。

| 级别 | 定义 | 本报告中的例子 |
| --- | --- | --- |
| **A 实测** | 同屏读数、内核日志、回读哈希直接支持 | 04:08 桌面；`adreno8: zap: PAS 13 authentication succeeded`；`root26.apfs` 回读 sha 一致 |
| **B 复现** | 两次以上独立起机，或两条独立通道给出同一结果 | mobileactivationd 的段内偏移两次起机逐位相同；SpringBoard 的 trap 四次同址 |
| **C 单次** | 只有一次观测，尚未交叉验证 | 部分 Wi-Fi 计数器；单次起机内的帧颜色 |
| **D 推断** | 由代码、文档或先验推出，尚未在板子上验证 | `wifid` 的 `gets 11` 结果集；部分 selector 的上游语义 |

读数通道的硬约束（后面各节的读数都按这套规矩解释）：屏上只渲染最后约 20 行、每行约 28 个字符；单格转写噪声约 20%；承重格必须五帧里至少三帧逐字一致；每轮开头先跑一行已知答案的对照行；改裁剪等于上次校准作废。判据在发火前写入一份之后不再改的文件，一轮只允许一个行为改动。

### 本文用词

| 词 | 本文里的意思 |
| --- | --- |
| 一轮 | 一次构建 ＋ 板子上跑一次 ＋ 读一次结果 |
| 发火 | 用 `fastboot boot` 把编好的 `boot.img` 在板子上跑一次 |
| 报表页 | XNU 宕机时打印的那段固定报表；它在屏上停留的秒数由 panic code 决定 |
| 控制台刷屏页 | 宕机之前的那一屏，画面里是不断重复的控制台输出 |
| 到达见证 | 用来证明「本轮改的东西真的进了板子」的几格；不逐字命中就不判疗效 |
| 停留（dwell） | `跳回 el − 渲染帧 el`；因为停留时长由 panic code 定值，它是一把不靠读图的尺子 |
| 跳回 | 宕机之后板子重新回到 fastboot 的那个时刻 |
| provider／publisher | XNU 的 IOReport 机制的两半（苹果自己的命名） |
| iOS 26 线 | iPhone18,3 / 23G90 / iOS 26.6.2 用户态；内核是我们自编的 XNU 12377.121.6，arm64，不是 arm64e |
| annibale | 同 SoC 的 Redmi K90 参考线；我们借它的用户态、驱动基线和双系统手册 |
| zap | `gen80000_zap.mbn`，Adreno GPU 的认证固件；每台机器自己的才有效 |
| AIR | `libannibaleair.dylib`，Metal 的 AIR 编译器；没有它纹理和管线编译不了 |
| 559 job | `mkjobs.py --rest` 生成的按需 launchd job 总数；dev 镜像只有 24 个核心 job |
| 双系统 | 在 Android 的 `/data` 末尾切出 `darwin` / `darwin_var` / `darwin_nvram`，loader 刷到 `boot_b` |

### 这个仓库里有什么

| 路径 | |
| --- | --- |
| `README.md`、`README.zh.md` | 上游设备仓格式的项目说明（进展、贡献边界、致谢、免责声明）；两份内容相同，`README.md` 是 GitHub 默认入口 |
| `docs/2026-12-06-full-report.zh.md` | 本报告：完整过程、证据和踩坑记录 |
| `docs/2026-11-28-ipados17-report.en.md` | 上一版英文报告（iPadOS 17.7 / 21H461）的存档 |
| `FLASHING.md`、`FLASHING.zh.md` | 21H461 线的一轮在设备上真正写了什么、发火前的预检、实测时间，以及 Data 种子的纯 Linux 做法 |
| `scripts/` | 21H461 线的构建脚本、发火脚本、拍照脚本、APFS volume UUID 读取脚本——逐字复制，绝对路径也照抄，因此它们是存档记录，不是一套能直接跑的套件 |
| `flash/misc-bcb-fb.img` | 每轮写进 `misc` 的那 2,048 字节 BCB |
| `examples/header251.txt` | 一份「发火前就写死」的判据表 |
| `figures/` | 两张宕机屏照片 ＋ 交给读图端点的那张裁剪 |
| `manifest-sha256.txt` | 本仓库发布物的 SHA-256，加上留在构建机上没发出去的那几颗二进制（`kernel.macho`／bootimg 等）的哈希 |
| Release `v250` | `data-seed250-gpt70.img.gz`，87,005 字节——`gunzip` 之后就是第 3 节那一轮用的 Data 种子（176 个目录、1 个符号链接、0 个常规文件） |
| Release `ios26-desktop1` | `warsaw-ios26-tools-20261206.zip`，117,007 字节——只含文档、脚本、`annsh`、LICENSE 和校验清单；不含 iOS 镜像或厂商固件 |

iOS 26.6.2 线的产物没有进仓库。公开 Release `ios26-desktop1` 只发文档、脚本和校验清单（117,007 字节，sha256 `17e710b8…`），预构建的 desktop1 工作集不公开。本机留了一份 51,013,285 字节（48.65 MB）的私有包：96 MiB 的 loader 镜像、payload、`root26.apfs`、`libannibaleair.dylib`、`gen80000_zap.mbn` 都在里面；它含 Apple／厂商文件，因此不随 Release 分发，需要的人按第 7 节从自己的 IPSW 和手机分区构建。没发出来的还有 21H461 线前 250 轮的 234 颗中间 bootimg（共 29 GB；单颗 136,474,624 字节，超过 git 托管方单文件 100 MB 限制），以及 9,382,658,048 字节的 `userdata` 备份。

### 时间线

| 时间 | 发生了什么 |
| --- | --- |
| 2026-11-04 | 项目启动。目标：源码编译的 iPadOS 17.7 XNU 在 warsaw 上跑到 SpringBoard |
| 11-05 | 内核 ＋ IOKit 初始化通过；最早的真实故障是 `IODeviceTreeSupport` 里一条 data abort |
| 第 77 轮 | APFS 根卷读写挂载成功，`decmpfs` 压缩读通 |
| 第 80–150 多轮 | dyld 共享缓存 ＋ 签名/AMFI 通过；守护进程能从共享缓存 exec |
| 第 200 轮（11-10 06:03） | launchd 第一次活下来；死进程数 30 → 1 |
| 第 214–237 轮 | 显示线第一轮负对照：13 个改动 ＋ 一次总开关关闭，启动结果完全相同 |
| 第 247–249 轮 | 不让 `PerfPowerServices` 启动，结果不变——它是结果，不是原因 |
| 第 250 轮 | Data 种子实验：176 个目录、1 个符号链接、0 个常规文件；`apfsck` 全绿；启动仍停在同一处 |
| 第 276–287 轮 | 自装「跳过器」，把 999 笔同 pc 的缺页查成 `ESR EC=0x24 / DFSC=0x05`、访问地址落在 `(0, 0x1000)` |
| 第 288–315 轮 | 跳过器上限 2000 → 20000；战线转到 Data；第 314 轮把死亡从 4 分 57 秒推到 28 分 49 秒 |
| 11-17 | 主线暂停；把不可重生的部分备份成两份实物，设备侧零写入 |
| 11-19 至 11-21 | 显示线寄存器战役：DSI/MDP 八十多轮，第一次让泵跑满 385 帧，但屏仍然黑 |
| 11 月底至 12-05 | 显示线用户态战役：v120 → v436，selector 全部答成功，`tr0`；SpringBoard 死在 `FrontBoardServices+0xF744`；三个 daemon 都活着，帧是源面纯黑 |
| 12-05 深夜 | 决定换线：iOS 26.6.2（23G90 / iPhone18,3），annibale 用户态，双系统安装 |
| 12-06 04:01 / 04:08 | 锁屏 / 桌面 |
| 12-06 04:18 / 05:02 / 05:12 | 不重刷的第二次启动 / 60 Hz 面板节拍 / 电池充电 |
| 12-06 07:00–07:15 | 补上 559 个 launchd job，App Store 第一次真正启动 |
| 12-06 08:02–08:20 | Wi-Fi 从 PCIe 到 MHI、ath12k、WMI，走到 wifid 回调 |
| 12-06 上午 | 蓝牙全链路、内置风扇驱动/FanUI、常用 app 6/6 |
| 12-06 中午 | TrollStore + 5 个 IPA 安装；PPSSPP/Delta 启动差异 |
| 12-06 下午 | 广角 + 前置相机预览/拍照；2x、闪光灯 |
| 12-06 深夜–12-07 | 触摸 range 修复（tftouch2）、熄屏唤醒（tftouch5） |

---

## 1. 起点：一块没有控制台的手机

这一节解释五十分钟一轮的成本来自哪里。

`warsaw` 是 REDMI K90 Ultra，型号 `M332BF`，SoC 是骁龙 8 Elite / SM8750。屏幕是 CSOT 的 P12X 面板，2772×1280，单路 DSI、4 lane，驱动 IC 是 Novatek NT37801。触控是 Goodix，挂在 QUP 串口子系统上。存储是 UFS，`userdata` 那块 GPT 切片有 512.4 GB。

这些数字来自这台机器自己的 `board.toml` 和活设备树里 dump 出来的。我们一开始就定了一条规则：所有事实以这块板子自己说的为准，不以「网上说 SM8750 应该怎样」为准。后来证明这条规则救了很多次——比如 TLMM 的基址，mainline dtsi 写 `0xf100000`，这块板子的活设备树写 `pinctrl@f000000`，整整低一兆；我们按 mainline 的地址去读，整板总线当场挂死。

项目刚开始时，我们对「能不能成」没有把握。第一版内核起来，最早的真实故障是 `IODeviceTreeSupport` 里一条 data abort。这说明内核还没摸到 IOKit 的门。我们花了几天，把设备树、中断控制器、时基、UART 这些最底层的东西一项项对齐，才走到 `bsd_init`。

约束来自读数通道。这台机器没有可用的控制台，也没有屏幕调试器；内核死前只会往屏上打一屏固定报表，然后停三百秒。我们唯一的输出通道，是一台架在三脚架上的华为 P50 Pro，对着这块屏拍照，再把照片交给识图端点。

于是这个项目的节奏变成了「改一个行为、发一次火、等五十分钟、读一屏字」。一轮的机械时间实测为 50 分 39 秒、48 分 39 秒、52 分 49 秒；报表页在 `el` 约 2704–2766 之间被画到屏上，板子在 `el` 3040–3050 回到 fastboot，重复性高到可以当钟用。

现在回头看，第一段是最单纯的：问题都在内核里，改一个东西，发一次火，读一屏，结论清楚。更困难的是后面——当问题从「内核没起来」变成「内核起来了，但用户态不动」，你面对的是一层一层的用户态组件，每一层都说「我没问题，是下面那层没给我东西」。

---

## 2. 前 250 轮：内核、APFS、launchd

到第 200 轮，用户态第一次真正开始跑；但「开始跑」不等于「跑得起来」。

第 77 轮，APFS 根卷第一次读写挂载成功，`decmpfs` 压缩读通。在此之前，我们连「根文件系统」都谈不上，所有东西都从 payload 里现搭；从那以后，我们终于可以像正常系统一样，从盘上读文件、跑二进制。

第 80 多轮到 150 多轮，dyld 共享缓存和签名/AMFI 这一段被啃下来。守护进程能从共享缓存里 exec 了，`amfi_get_out_of_my_way=1` 在这台自有、已解锁的研究机上生效；AMFI 那行 `EPERM` 还在打，但不再阻止启动。我们后来专门花了一轮去证明「把 EPERM 打掉」没有用——第 203-B 轮，改了，结果不变。这个负结果省掉了后面很多「要不要再修一下 AMFI」的犹豫。

第 200 轮，2026 年 11 月 10 日早上 6 点 03 分，launchd 第一次活下来。账本上写的是：`SpringBoard`、`watchdogd` 不再出现在死进程表里，死进程数从 30 降到 1。三十轮以来第一次结果变化。那一轮之后，我们才敢说「用户态开始跑了」。

但 launchd 活下来之后，卡住的是一个叫 `PerfPowerServices` 的守护进程——它自己 `abort()`，SIGABRT。我们试过补 `/var` 的目录结构，试过不让它启动，试过换种子。第 247–249 轮，我们干脆把它从 launchd 的 job 里拿掉：启动停在完全相同的位置，死进程数还在同一个带里（228..278，历轮从未跌破 200）。

这个进程并没有卡住 launchd；它是启动失败的结果。

同一个月，显示线也做过一次完整的负对照。第 214–236 轮，我们改了 13 个东西：三个 boot arg、LEGACY 显示路径、平面发布到 `gIOServicePlane`、provider 类名、`publishOneLayer()` / `IOMFBNumLayers`、swap validation、用户客户端选择子表、powered 词、NotFound 归因、`dot-pitch`。第 237 轮把 IMGF 总开关整个关掉、源码不动，做总负对照。结果是：这 13 轮加上对照轮，启动结果完全相同。

因此，「显示状态和启动停在哪一段有关」这条假设被删掉了。

那段时间的日常工作，本质上是在给问题画边界。画对了，问题小一圈；画错了，白花五十分钟。但边界画得足够多，剩下的可能性就会越来越少。

---

## 3. 第 250 轮：种子换了，结果没变

换掉 `/var` 的目录结构后，启动仍停在同一处。更深的解释在 IOReport 的 publisher 缺失。

第 250 轮，我们做了一件很直接的事：把 Data 种子整个换掉。

旧种子是一颗 `mkapfs` 格式化出来的空容器，68,190,208 字节，非零字节只有 955 个，文件系统树里只有 APFS 自己创建的目录名——零真实内容。新种子是 70 MiB 的容器，里面用一个 APFS 写入器，把 `044-76040-038.dmg` 的初始 `private/var` 目录树拷了进去：176 个目录、1 个符号链接、0 个常规文件；卷根 `0755`，`tmp` 和 `run` `1777`，除 `mobile` 归 `501:501` 外全部 `0:0`。`apfsck` 在三个阶段全部返回 0，Linux 驱动把切出来的容器只读重挂后显示 176 个目录、1 个链接、权限正确。

这是不上板就能拿到的最强证据。

然后上板，发火。结果：启动停在同一处。容量格 5 帧里 4 帧逐字读对，挂载那行照旧是可写，回 fastboot 的落点仍在 3040..3050 带内，控制台刷屏页/报表页的字节带没变，画报表页的时刻仍在 2706..2760，死进程表仍是两行。

缺的那套 `/var` 目录结构可以排除。

这一轮之后，我们停止在种子里加东西，转去一台原装 Mac mini 核对事实。那台机器是 macOS 27.0.1 / Darwin 27，比我们启的 iPadOS 17.7.11（Darwin 23）晚四代。它纠正了四处：

- Powerlog 的目录不在 `/var/mobile/Library/BatteryLife`，在 `db/powerlog/Library/BatteryLife/CurrentPowerlog.PLSQL`；
- `/private/var/folders` 不是「有这个目录就行」，实际是 `zz/zyxvpxvq6csfxvn_n0000000000000/{0,C,T,X}`，`C`/`T` 是 `0700`；
- `/private/var/run` 不是 `1777`，是 `0775`、属组 `wheel`、不带 sticky；
- 发 `IOMFBNumLayers` 时，真实属性是 `{"FullFrameRequired"=0,"MaxNumLayers"=3}`，不是我们以为的 `MaxNumLayers=1`。

它还直接排除了一条假设：原装 macOS 的 `ioreg` 里 `CADisplay` 出现 0 次——那是用户态的类，所以「内核注册表里没有 CADisplay」从来就不是「缺一个内核对象」的证据。另外，它给出了 `PerfPowerServices` 真实的 launchd 键（`KeepAlive`、`EnableTransactions`、`ProcessType=Adaptive`、两条 MachServices），此前这些我们一直在猜。

但 Mac 给不了最后那半张拼图。我们把出货的 `kernel.macho` 和三张镜像全 grep 了一遍：内核里 IOReport 的 provider 侧字符串有 310 条（`IOReporter`、`IOReportChannel*`、`IOReportLegend`、`handleSwapPrepare` 之类），而 `io_report`、`AppleIOReport`、`IOReportSubscribe` 全是 0；`payload.img`、`boot.img`、`userdata-root.img` 里 `AppleIOReport` 和 `com.apple.driver.AppleIOReport` 三张全 0；从手机 dump 下来的活设备树里，`ioreport`、`report-channel`、`energy` 也是 0 命中。

也就是说，IOReport 的 provider 那一半编译进来了，publisher 那一半整张镜像上不存在。这给 `PerfPowerServices` 的 `abort()` 提供了一个任何种子内容都补不出来的机制解释，也和第 250 轮的负结果正好对上。

我们把这条写进了账本，也写进了给维护者的问题清单：非苹果 SoC 上，IOReport 到底打算怎么满足？

---

## 4. 第 276–315 轮：跳过器、999 笔，和一条被自己造出来的「活」

守护进程能活过 50 分钟，有相当一部分是跳过器给的。第 314 轮的治疗第一次把死亡往后推；第 315 轮证明「再加五颗 plist」里至少有一颗有害。

第 276–287 轮，我们在 `kern_exit.c` 里装了一个跳过器。遇到那类缺页，就丢掉信号、把 pc 加 4 继续跑，最多跳 2000 次；到顶之后不再跳，一律真送异常。

这个跳过器让我们第一次能把「这些守护进程为什么能活 50 分钟」拆开看。第 287 轮，把计数器从第 25 列（等于不存在的位置）搬进报表前 23 格，第一次读到它的值——正好等于上限 2000。

有一半的「活」，是我们自己造出来的。

那 999 笔共用的 pc，第一次失败是用户态数据访存异常（`ESR` 的 EC = `0x24`）＋一级页表翻译失败（DFSC = `0x05`）＋访问地址落在 `(0, 0x1000)`。同一轮回源码，还核出一个更正：报表里 `fb:` 行第一格的桶条件是 `fault_addr < 0x1000`，不是 `== 0`，所以「这 2005 笔的访问地址全部落在 `0x1000` 以下」这个读数从第 164 轮起就一直在屏上，只是我们此前把它读成了「地址为零」。

第 288–315 轮，我们把跳过器上限从 2000 抬到 20000，第 289 轮把它整个关死作总负对照。这和前面那条一致，而且更强：守护进程能活过 50 分钟，是跳过器给的。

此后 27 轮全部花在 Data 这一支上。第 312 轮，RamBlock 侧第一次全通：`rb : k=1 b=513 s=1 v=1`、`bm=3f`（六颗盘位都在），同屏长行的六项从哨兵值变成真值。但挂上去用的是「最高下标」 `/dev/disk5`，不是按卷 UUID 认领的那颗，`mount` 返回 `errno 2`。第 313 轮，`kern_exec.c:10286` 改为优先使用 UUID 认领返回的路径，`m=0`、`p=/dev/disk5s1`，普查里出现 `g=512`——治疗第一次真到达。代价是死亡点从约 66 分钟提前到 4 分 57 秒：问题从「挂不上」换成「挂上的这颗太瘦」。

第 314 轮，同一颗容器就地加四样（`.AppleSetupDone`、`dslocal/nodes/Default`、`ConfigurationProfiles`、`keybags/systembag.kb`），容器/卷 UUID 与 logical 容量逐字未动，死亡从 `00:04:57` 推到 `00:28:49`，约 5.8 倍。这是治疗第一次把死亡往后推。但还没回到旧墙带（第 312 轮的 `01:06:51`）。

第 315 轮，再补五颗官方首装偏好 plist，死亡提前到 `00:23:39`，早于事前排定的阈值 `00:26:49`。按事先写好的嫌疑序，这五颗里至少有一颗有害，嫌疑最大的是六键的 `com.apple.springboard`，因为它带了会改监督行为的 `BKNoWatchdogs`。

这一轮之后，2026 年 11 月 17 日，主线暂停。

主线暂停后，我们把不可重生的部分备份成两份实物：构建机 `<build-home>/backup/warsaw-20261117/`（12 MB，62 行清单，含 20 颗子模块的差异与 127 MB 内核工作树的二进制差异），以及 Windows 侧 112,635,500 字节的文本快照加 5,104,642 字节的记录快照。备份之后，设备侧零写入。

那段时间我们常说一句话：这项目最贵的是「再来一次」的成本。

---

## 5. 显示线第一战：S130–S214，泵跑起来了，屏还是黑的

到 S214，CTL、时钟、电源域、面板、TE 都能证明是对的；唯一没走通的是数据本身。

Data 主线暂停了；11 月 19 日，显示线重新开工。

11 月 19 日到 21 日，两天多，八十多轮（S130–S214）。我们像在给一台没有图纸的机器接线：先证明 DSI host 写得动，再发现所有偏移都差 4（`XML + 4`），再把 lane 从 Stop-State 里拉出来，再用 `CLKLN_HS_FORCE_REQUEST` 把门打开 20 毫秒，再给 PHY 连续时钟，再修 TE、vsync、MDP mux，再给管道通电，再让 CTL 学会「正礼」（PREPARE → FLUSH → START），再处理 DSI 的 FIFO underflow。

有一次，我们真的让泵跑满了 385 帧，`start` 被 CTL 真实消费，帧边界出来了，DSI 每一帧都落 `00`，FIFO 回 `11111010`。账本上写的是「十九轮 CTL 大堵全解」。但屏还是黑的。

继续往下，我们发现像素从来没有过 merge：PP 的 `intcnt/line` 恒 0。再往下，是管道取数段，是 fetch 管道整块没通电，是读管道寄存器会把整板总线挂死，是 boot 之后管道配置被抹掉、寄存器面当场拒收写。最后，DSI 的 FIFO 状态停在 `99991090`——`CMD_MDP_FIFO_UNDERFLOW` 加四 lane `HS_FIFO_UNDERFLOW` 全亮，所有 FIFO 空。引擎处于忙状态，它在等一帧始终没有到来的数据。

我们把能证明的都证明了：CTL 礼数对、时钟对、电源域对、面板醒着、TE 活着、帧边界在走。唯一没走通的是数据本身。像素没有到达屏上。

---

## 6. 显示线第二战：v120–v436，selectors 全答对了，它还是不画

客户端把该问的都问了，我们也都答了，但它仍然不 swap。问题在客户端不认为该画；再往下，是 21H461 用户态的 shell/scene 握手。

11 月底，我们换了层次：从用户态往下看。

从 v120 到 v141，我们给内核里的 legacy display client 加了埋点，第一次看清客户端到底在问什么：17 次 selector 调用，6 次成功、10 次 `kIOReturnUnsupported`、1 次其它；失败集合是 12、15、22、27、33、50、57。我们把 5 个 `2c7` 桩（183/199/206/207/232）在运行期打掉，Unsupported 从 10 降到 6，成功从 6 升到 11，最后一次调用返回成功。再把槽 180/200 补掉，把 `provider+0x8c` 的门字节在客户端到达时重新置位，失败掩码从 `0x29000` 缩到 `0x1000`，只剩 selector 12；最后把 229 短路，`fm0`——所有 selector 都成功了。

但 `tr0`：一次 transfer 都没有。

客户端问的所有问题我们都答了，它还是不 swap。我们由此确定，客户端不认为该画。

SpringBoard 这条线也走到了尽头。我们抓到了它的 trap：`pc=0x1A9260744`，共享缓存区；从内核里读到 `sharedCacheSlide=0x9E90000`，换算出未滑动地址 `0x19F3D0744`，落在 `FrontBoardServices.framework/FrontBoardServices +0xF744`。字节读出来，是一条 `brk #0`，紧跟一条 `brk #1`，后面是 `cmp x0,#3 / cset / ret` 的独立小函数。四次起机，四次同址。

这是一个确定性的断言。但断言的上游是 SpringBoard 的 shell/scene 握手，而 21H461 的用户态在这块非苹果硬件上本来就不完整。

再往后，v421–v436，我们把 lsd、SpringBoard、backboardd 一个个救活：修 `LS_DATABASE_DIR`，修 `container_get_data_path` 的 dyld stub，给 backboardd 发 `AppleH1CLCD` 的 shim，修 BaseBoard 的 nil path。后来有一轮，三个 daemon 第一次全部活着，`f6/pg6`，屏幕开始出帧。我们以为终于要看到界面了。

结果帧颜色是 `ff000000/3507149`——纯黑。黑的是客户端 IOSurface 本身，拷贝路径没有问题。驱动是忠实的，合成器交上来的就是一张黑纸。

每一层都证明没问题，但最上面那层是黑的。继续修 21H461 的 SpringBoard，就像在没有图纸的迷宫里换灯泡——你知道灯没坏，但不知道电从哪来。

在决定换线之前，我们把同代能看的仓几乎翻了一遍。UniXNU-picasso 在 SM7250 上跑 iPadOS 17 内核 + iOS 16 用户态：watchdogd 作为关键进程 trap，直接禁用；随后内核因缺 watchdogd check-in 在 600 秒 panic，解法是 seed 键 `BKNoWatchdogs`。他们还记录了一个现象：裁掉 106 个作业（含激活类）后仍能到主屏；这只说明那套实验环境里 UI 不依赖激活流程，不代表可以绕过任何设备的激活或账号限制。HackiOS 在无 SEP 的情况下到了主屏，代价是 FairPlay/App Store 不可用；它的 `MiniIOMobileFramebuffer` 注释提醒我们，非常规屏幕尺寸会让 MobileGestalt 给出 unknown screen class，1280×2772 很可能不在 iOS 17 的 screen-class 表里。annibale 则是同 SoC 上跑 iOS 26 的那条线——它换了一代用户态、把块 IO 交给 UEFI 代答、把可写目标放在真分区上，绕开了我们那堵墙。

把这些放在一起看，同代 peer 里没有谁走到我们当前这一段；能抄的只有方法和个别常量，配方得自己写。

---

## 7. 12 月 5 日深夜：换线 iOS 26.6.2

换线是基于边际收益的决策。安装的每一步都做了回读校验，因为 f2fs 缩容和 GPT 写入都不可逆。

12 月 5 日深夜，我们决定不修 21H461 了，换 iOS 26.6.2。

具体是：用 annibale（Redmi K90，同 SM8750）的 iOS 26.6.2 用户态，配我们自己的 warsaw 内核、面板、触摸和分区布局，装成双系统。21H461 保留作回退；此前「零分区写入」的约束只对这条新线作废。

这个决定有依据。我们已经在 21H461 上把能证明的都证明了：内核、文件系统、launchd、显示驱动、selector、SpringBoard 的 trap，全都到了「有地址、有字节」的程度，但用户态的 shell/scene 握手始终差一口气。而 annibale 那条线已经在同 SoC 上跑通过 iOS 26，触摸引脚和我们完全一致，面板只差一个 P12X 的 XML。换线的成本，比继续在 21H461 上磨要低。

接下来是一夜之间的重建：

- Mac mini `<mac-mini>`（macOS 27.0.1、Xcode 27.2 / iPhoneOS SDK 27.2、clang 21）是唯一能编 arm64e 用户态的机器；Linux `<linux-host>` 只做数据、固件提取和日志分析。
- 外接 ExFAT 盘上建了一个 199 GB 的 HFS+ 稀疏映像当构建卷；仓库 pin 在 `8ef044f2`（kernel）和 `9d1d5bcc`（userland）。
- 从自己的 `iPhone18,3_26.6.2_23G90_Restore.ipsw` 里取 `os.dmg.aea` 8.39 GB、`systemos.dmg.aea` 2.01 GB、`appos.dmg` 14.7 MB；展开后 `os.dmg` 9.76 GB、`systemos.dmg` 5.26 GB（IPSW 和其中的 Apple 文件不随本仓库分发）。
- `fetch.sh` 产出 rootfs 14 G、cryptex 5.9 G、App cryptex 15 M、DSC 5.9 G，共 21 G。
- 内核 `xnu-12377.121.6` 编出 `mach.development.bcm2837`，21,376,520 字节，92,410 个符号；loader `loader-phone.efi` 157,184 字节。
- macOS 只有 BSD make，我们从源码编了 GNU make 4.4.1；`nproc` 用 `sysctl -n hw.ncpu` 顶替；`lld-link` 软链到 `ld.lld`。三个 shim 都放在构建卷的 `tools/bin`，不改系统。

安装更麻烦。原机的 `boot` 分区之前出过问题，所以这次每一步都回读校验：

- 用同版本官方 fastboot ROM 做最小恢复，只刷 `init_boot_ab`、`vm-bootsys_ab`、`vendor_boot_ab`、`dtbo_ab`、`vbmeta_ab`、`vbmeta_system_ab`、`misc`、`metadata`、`boot_ab`，`set_active a`；没动 `super` 和 `userdata`。
- root 用 Magisk 的 `/debug_ramdisk/su`；`/product/bin/su` 是小米 stub，一律 Permission denied。
- 备份 GPT 头尾和九个关键小分区，`hakios_bak.tar` 126 MB，本机和 Mac 双份 sha256。
- `warsaw` 的 `/data` 是 `dm-54`（dm-default-key），裸 `sda34` 是密文；f2fs 超级块必须从 `/dev/block/dm-54` 读。
- `userdata-dual-carve.py --root-gib 16 --var-gib 104` 把 `/data` 缩出 16 GiB 给 `darwin`、104 GiB 给 `darwin_var`。f2fs 目标 93,643,264 块，内核实际留下 93,643,771 块（主区 182,297 段 + `main_blkaddr` 307,200 + 尾部 507 个 oversize 块），正好等于规划分区大小。
- 新 GPT：`darwin` 16 GiB（`sda35`）、`darwin_var` 103.969 GiB（`sda36`）、`darwin_nvram` 32 MiB（`sda37`）。主表 → 主头 → 备表 + 备头，`conv=notrunc,fsync`，三处回读一致才重启。
- `os.dmg`、`systemos.dmg`、`appos.dmg` 分别 dd 到 `darwin+0`、`+2,382,336` 块、`+3,666,944` 块；每次 dd 后整段回读 sha256 都与源文件一致。
- `darwin_var` 用 `mkapfs.py --blocks 27254779 Data=<empty>,role=data` 生成空 APFS：27,254,779 块，Data role `0x40`，只有前 512 MiB 有元数据。
- loader 的重封踩了一个坑：之前的 `warsaw-ios26-flash.img` 里 FD 来自参考镜像（`3f72710b…`）；warsawPkg 的 FD 是 `127f2dd7…`。重封 96 MiB + AVB footer，FD `127f2dd7`、DTB 884,589 字节 = live-fdt、AVB digest 复核一致，sha `fd52d748…`，刷 `boot_b`，`set_active b`。

有两条不可逆的点必须写在这里：f2fs 缩容是单向的；GPT 写入中途断电会让主备表不一致。所以备份里虽然不含 `super/userdata`，但 GPT 头尾和九个关键小分区是双份的。

---

## 8. 12 月 6 日凌晨：两个缺件

第一次 iOS 26 起机已经走到 backboardd/WindowServer；桌面只差 GPU zap 和 Metal AIR 编译器两个文件。

第一次装完起机，屏幕停在 Apple logo + 进度条 100%，十多分钟没有新日志、没有 panic、没有重启。

这其实是个好信号：内核、backboardd、WindowServer 都起来了。USB 上出现 xnuloader fastboot（product `xnuloader`、version 0.5、`current-slot` 报 `a`），没有 log/panic 类 getvar。内核日志给到 43 秒：

```
BackBoard services available
Presenting overlays <BackBoardServerApplication>
Boot: Bringup UIKit app: Completed
Handing display to iOS WindowServer...
```

离桌面只差两个文件。

**缺件 1：GPU zap。**

日志写得很直接：`adreno8: step 17: ... zap authentication is next`、`adreno8: zap: invalid or missing combined gen80000 MBN`、`adreno8: 18: FAILED; the steps after it are not attempted`。`AnnibaleGPU` 服务没注册，SpringBoard 侧报 `no AnnibaleGPU service (the gpu was not started)`，随后 `XPCErrors Connection invalidated` / `No system apps remain`，launchd 每 15–30 秒重拉一次 SpringBoard。

修法是从 warsaw 自己的 Android 里取 `/odm/firmware/gen80000_zap.mbn`：12,088 字节，sha256 `81d7416f9c8b03c9449eaebf9ed3f55d385ff4549ec82750b5cc863e9d575148`。annibale 测试机的是 `29731825…`，不同——这颗固件是设备专用的。

把它放进 `userland/root/fw/`，重建 `root26.apfs`（1024 块、4,194,304 字节、sha `09481253…`），重打 payload（29,923,064 字节、sha `c4041581…`），重封 loader（96 MiB，FD `127f2dd7`、DTB `b76bf389`，sha `cd308ca1…`），刷 `boot_b` + `set_active b`。

验证读数：`adreno8: zap: PAS 13 authentication succeeded`、step 19/20 通过、`AnnibaleGPU registered with A830 BOs and standard HWSCHED submission`；backboardd 侧 `AnnibaleGPU client opened`、`MTLCommandBuffer committed 2, scheduled 3, completed 4`。GPU 链路通了。

**缺件 2：Metal AIR 编译器。**

日志每条纹理/管线都报 `no compiler library: dlopen(/annibale/lib/libannibaleair.dylib, ...) (no such file)`、`a texture needs the compiler library`。来源是 `hackios-xnu-userland/tools/mesa/air/` 的构建产物；`build.sh` 只在 `GL=1/AIR` 或 `AIR_DYLIB` 存在时才把它拷进 root/lib，我们的构建树两样都没有，所以漏了。

重建是在 `.69` 上准备的：`PREPARE=1 VERSION=26.2.5 SHA256=794b3d17… REBASE=26 tools/mk-mesa.sh`，下载 `mesa-26.2.5.tar.xz` 68,652,756 字节，GNU patch 2.8 `--fuzz=0`，0 reject / 0 fuzz，源码树 390 MB。然后传到 Mac，在 `/tmp/mesa-rebase/venv`（Python 3.13）里装 `meson==1.12.1` 和 `ninja`，用 bison 3.8.2，跑 `setup-mesa-arm64e.py` 和 `build-air.py`。

产物：`libannibaleair.dylib`，14,456,000 字节，arm64e，sha256 `4cf3431d…`；70 个 `_rwa_*` 导出和全部 `tl:` 探针字符串都在。

放进 `userland/root/lib/`，重建 `root26.apfs` 6,410,240 字节，payload 32,139,000 字节，重封 loader（FD `127f2dd7`、DTB `b76bf389`、AVB digest 复核）→ `warsaw-ios26-flash-air1.img`，刷 `boot_b`。

结果：`no compiler library` 归零、`No system apps remain` 归零；SpringBoard[29] 持续存活，开始编译 compute pipeline（`tl: mt ... completions 1 completed 1 errors 0`）。

**04:01，锁屏亮了。**

大时钟 04:01，日期 12 月 6 日周日，电池图标，iOS 26 的壁纸。照片在本机 `scratch/shots_air1.jpg`（未公开）。

**04:08，桌面。**

日历、邮件、News、地图、照片、时钟、App Store、设置、天气、提醒事项、钱包、FaceTime、备忘录、视频、健康；Dock 是电话、Safari、信息、音乐；天气和日历小组件都在。SpringBoard 全程零退出。照片在本机 `scratch/shots_touch2.jpg`（未公开）。

从决定换线到桌面亮起来，不到一夜。

---

## 9. 12 月 6 日早上：把桌面变成能用的桌面

锁屏和桌面只是「看见了」；触摸、app 启动、60 Hz、电池、Wi-Fi 是五件独立的事。app 启动的最后一堵墙是 launchd job 集。

### 触摸

annibale 的 GT9916K 驱动直接可用：`goodix: chip "BERLIN", firmware "9916K" 05.80.0e.0b`、`coordinates up to 1280 x 2772`、`interrupt pin 162`、轮询 2 ms / 8 ms；cmdline 改 `touchscreen=2`（annibale 默认值）。

自动上滑写在 `root/etc/rc.jobs`：

```
/annibale/bin/anntouch wait 90 swipe 0.5 0.99 0.5 0.4 250 &
```

日志逐字：`anntouch: opened /dev/annibale-touch` → `wait 90` → `swipe end 34 events` → `all 2 actions done, 34 events sent`。`com.annibale.demo` 的 init 直接解释 `rc.jobs`，不需要重建 launchd 缓存。

后来发现上滑对时序敏感：锁屏/系统手势流没就绪时发送会被忽略，所以把 `wait 90` 改成 `wait 150` + 两次上滑；最终 `desktop1` 只保留自动解锁。

触摸这条线走了不少弯路。我们试过 finger identity 轮换、IDENTITY 位、DOWN 前单独 range-in、UP 保持 range + 独立 range-out，都没让图标响应。最后把范围钉死：

- 从右上角 `(0.95, 0.01)` 下拉能打开控制中心——坐标是对的；
- 控制中心的「+」用纯 tap 能进编辑模式；
- 900 ms 长按「设置」图标能进主屏抖动/编辑模式；
- 但点「设置」或 Dock 的 Safari，内核日志里没有任何 FrontBoard/launchd 启动请求。

所以触摸没有问题；问题在 app 启动链路。

### app 启动

根因很具体：我们的 dev 镜像只跑了 `build.sh` 的 24 个核心 launchd job；release（`package.py`）另有 EXTRA_JOBS（`chronod`、`PosterBoard`、`replicatord`、`mobile.installd`、`biomed`、`ReportCrash`、`linkd`、`contextstored`、`dasd`、`appprotectiond`）和 REST=1（`mkjobs --rest` 注册约 535 个按需 job）。

缺 `installd` 时 lsd 拿不到应用列表。`package.py` 的注释原文是：`lsd[29] asked eight times for com.apple.mobile.installd without an answer`。`securityd`、`trustd`、`tccd` 也因未注册而 Mach lookup 失败，点图标就静默失败。

修法：把 EXTRA_JOBS 的 stock plist 拷进 `root/LaunchDaemons`（`com.apple.mobile.installd` 的 `UserName` 改 root，`chronod` 改 `StartInterval=120`），再用 `mkjobs.py --rest` 生成 559 个 job（注意远端 zsh 不做分词，要显式传 label 参数），`mkcache.py` 重生成缓存。

效果：真实壁纸出现，小组件渲染真实内容（天气「需要访问位置信息」、日历「今天无日程」），图标按真实 app 列表重排；点 App Store → `AppStore[309]` 启动、`sceneID:com.apple.AppStore-default -> foreground`，SpringBoard 零退出。

桌面第一次从「能看」变成「能点」。

顺带记一个 entitlement 坑：`input26-service` 的 tap3 原版是 72,848 字节，带 `com.apple.private.hid.client.event-dispatch`；tap6 里变成 72,352 字节、没有 entitlement，触摸完全失效。原因是我们在 `cp obj/input26-service root/bin/` 之后又跑了 `codesign --force --sign -`，重签把 entitlements 冲掉了。正确做法是直接用 `compile_targets` 已签好的 obj 二进制，不要二次 codesign。

### 第二次启动、60 Hz、电池

- 04:15–04:18：不重刷的第二次启动。`oem stop`（数据卷 flush）→ `oem android` → Android → `fastboot set_active b` → 重启；同一 `warsaw-ios26-flash-touch2.img` 再次自动上滑并进桌面。持久化双系统可复现。这次走的还是旧路径；后来被本节末尾的新规程取代。
- 05:02–05:05：P12X 面板按 60 Hz 配 `fb_hz=60 fb_ca_hz=60`，其余不变；内核日志 `MiniIOMobileFramebuffer: IOMFBDisplayRefresh: 60 Hz (frames paced at 60: fb_hz)`；自动上滑 34 事件，再次进桌面。最佳镜像 `warsaw-ios26-flash-hz60.img`，sha `3aa09647…`。
- 05:12–05:15：`battery=1` 工作。BQ27Z561 `SOC=68% V=4032 mV T=41.25C`；`AnnibaleBattery: 70%, on a charger, status 1; USB type 2, 4948 mV, 2000 mA`；MCA `FV 4460 mV, ITERM 374 mA, ICHG 3000 mA, ICL 2500 mA`。状态栏 71% + 充电闪电。

### Wi-Fi

最后一段是 Wi-Fi。

- **PCIe**：`pcie=3` 只读探测显示根复合器断电、链路 down；加 `pcie_power=1 pcie_sleep_clock=board pcie_smps_hpm=1` 后，驱动按序给 WCN7850 全部电源轨上电（L1F 880 mV / L3G 1200 / L3F 1800 / L2F 1200 / L6K 1800 / S5F 954 / S4D 976 / S1D 976 / S3G 1866 / S7I 1316 mV、晶振、PMK8550 GPIO3 sleep clock），PM8550VE-F GPIO3 BT_EN 置高，链路训练成功：L0，state `0x11`，link status `0x30210008`，speed 1 width x2；端点回读 `0x17cb:0x1107`（WCN7850），BAR0 2 MiB @`0x40400000`，MSI 5/5 使能。
- **MHI**：从 warsaw 自己的 `NON-HLOS.bin` 的 `image/kiwi` 提取 `amss20.bin` 6,418,496 字节、`phy_ucode20.elf` 299,660 字节、`regdb.bin` 24,278 字节、`bd_p12x.elf` 88,792 字节（warsaw 是 P12X，annibale 是 `bd_p11.elf`），连同 BT 的 63 个 `hmt*` 打包进 `root/fw`。`pcie=7` 起机：SMMU 映射正常、MHI 复位、boot loader READY 91 ms、下载 `amss20` 102 ms、560 ms 进入 mission mode。
- **ath12k/WMI**：`wifi1`（`pcie=10 wifi=1`，不带 `wifi_mlo`）在 WMI 初始化后 SYS_ERR：`BHI ERRCODE 0x7000d / ERRDBG2 0x1500729 / ERRDBG3 0x4f6`、`Unknown eventid: 0x16005`、`failed to receive wmi unified ready event: -60`。仓库文档已记：host 能力缺 MLO 字段 → 固件 SYS_ERR；`wifi_mlo=1` 是正解。
- **wifid**：`wifi2`（sha `8f7919b6…`，cmdline 加 `wifi_mlo=1`）08:19:14 起机：`SYS_ERR count: 0`、`ath12k ERROR count: 0`；ath12k 完整走通 PCIe/MHI/QRTR/WLFW/WMI、信道表注册（2.4/5/6 GHz，最高 7115 MHz，98 信道扫描列表）、`interface added to change reg rules`；`wifid` 侧 `-[WiFiSettlementObserver _handleScanResults:...] scanType=1 client='wifid' results='{('` 5 次回调；apple80211 get/set 均有应答。

这里要说明一个边界：`WiFiSettlementObserver` 的 `{()}` 是过滤后的结算观察者集合，已知网络库为空时它本来就可能是空的；仓库 `2026-11-23-wifi-scanresult.md` 里 annibale 的对照是 type-2/locationd observer 和 `gets 11` 能拿到 15 个真实网络。所以「5 次回调 + 空集合」目前只能证明扫描请求走到了 wifid，不能证明「听到了几个 AP」。原始结果要用 `a80211_test` 的 `gets 11` 复核，这一步还在做。

### 几条用代价换来的操作规程

1. **`fastboot boot` 前必须 `set_active b`。** 不先切槽，ABL 直接回 `Failed to load/authenticate boot image: Load Error`——连之前成功过的 136 MB 镜像也一样；`set_active b` 后同一镜像 `Booting OKAY`。
2. **槽位/bootloader 控制块坏了，刷 `misc.img` 能救。** 连续 `oem stop` → `oem android` 之后，LK 出现「任何重启 6.7 s 后回 FASTBOOT、屏幕全黑、无 UEFI splash」，`slot-unbootable:b` 一度为 yes。根因是 `misc` 里的控制块/槽位状态被搞坏；刷原厂 `images/misc.img`（8 KB）→ `fastboot set_active b` → 重启，loader 立刻恢复。
3. **切槽/刷机不要用 `oem android`。** 新规程：`oem stop` → `oem reboot-lk` → LK fastboot → `flash boot_b` ＋ `flash misc` → `set_active b` → reboot；回 Android 用 LK `set_active a`。
4. **不要二次 codesign 带 entitlement 的二进制。** 用 `compile_targets` 已签好的 obj；重签会静默冲掉 `com.apple.private.hid.client.event-dispatch`。
5. **固件路径少一层 `../` 会让 `root/fw` 为空。** 驱动读 0 字节，现象像「固件没加载」；先 `ls` 确认路径再起机。
6. **xnuloader 的 fastboot 在 live 时可用。** `fastboot oem log` → `get_staged log.txt` 取完整内核日志（557 KB，回读后还在增长）；`fastboot oem stop` 走正常 return（flush APFS data volume ＋ NVRAM）；`oem screenshot` 能取原始 framebuffer（`getvar screen` = `1280 2772 5120 bgra`），桌面可以像素级核对，不必只靠拍照。

---

## 10. 现在的边界

这条路已经走通到「能看见桌面、能开常用 app、能装 IPA、能扫 Wi-Fi/蓝牙、能拍照、能控制风扇」；但它还不是一台能日常使用的手机。

### 阶段表（不给百分比）

| # | 阶段 | 状态 | 凭什么说它过了 |
| --- | --- | --- | --- |
| 1 | 内核 ＋ IOKit 初始化 | **2026-11-05 过** | 最早的真实故障是 `IODeviceTreeSupport` 里一条 data abort；现在能走到 `bsd_init`、IOKit 起得来 |
| 2 | 可写 APFS 根 | **第 77 轮过** | 根卷读写挂载成功，`decmpfs` 压缩读通 |
| 3 | dyld 共享缓存 ＋ 签名／AMFI | **第 80 多到 150 多轮之间过** | 守护进程能从共享缓存 exec；`amfi_get_out_of_my_way=1`（仅这台研究机）；AMFI 那行 `EPERM` 还在打，但不再阻止启动 |
| 4 | launchd 存活并且能把服务拉起来 | **第 200 轮（11-10 06:03）过** | `SpringBoard`、`watchdogd` 不再出现在死进程表里，死进程数 **30 → 1** |
| 5 | 核心守护进程 | **21H461 线后来也过了；iOS 26 线过** | 21H461 线：`PerfPowerServices` 是启动失败的结果，后来 lsd/SpringBoard/backboardd 都活着；iOS 26 线用 annibale 用户态 + 559 job 过了这一关 |
| 6 | 图形／BackBoard | **21H461 线出帧但纯黑；iOS 26 线过** | 21H461 线：三个 daemon 活着、帧源面纯黑；iOS 26 线 backboardd/WindowServer 正常交棒 |
| 7 | SpringBoard 界面 | **21H461 线未进；iOS 26 线 2026-12-06 04:08 过** | 锁屏 04:01，主屏 04:08；SpringBoard 零退出 |
| 8 | app 启动 | **2026-12-06 07:15 过；12-07 常用 app 6/6** | 补上 559 job 后 App Store 启动（`sceneID:... -> foreground`）；URL 启动设置/照片/备忘录/Safari/地图 |
| 9 | Wi-Fi 扫描级 | **2026-12-06 08:20 到 wifid 回调；12-07 首扫修复** | `SYS_ERR count: 0`、`ath12k ERROR count: 0`；实测 14 个 AP（2.4/5 GHz），11d 首扫中止已修；未关联真实 AP |
| 10 | 蓝牙 | **2026-12-07 过** | HCI 13 / LMP 13、`bluetoothd` 接管、设置显示“蓝牙 打开”；尚未配对设备 |
| 11 | 第三方 app / IPA | **2026-12-07 部分过** | TrollStore + 5 个 IPA 安装成功；3/5 正常打开；PPSSPP 黑屏、Delta 缺 OpenGL ES |
| 12 | 相机 | **2026-12-07 部分过** | 广角 + 前置预览/拍照、2x、闪光灯（低温）；超广角、录像、AF 未过 |
| 13 | 风扇 / 温控 | **2026-12-07 过** | 驱动 + FanUI 四档；98% vs 0% 低 1.0–1.3°C；三个空转 daemon 已禁 |

### 已经实测通过的

- 内核、backboardd、WindowServer、SpringBoard 到桌面；重启可复现（04:18）；
- 锁屏、自动上滑、控制中心、主屏翻页、Spotlight、图标抖动/编辑；
- 常用 app 6/6 通过 URL 启动；App Store 图标启动；
- 60 Hz 面板节拍；
- 电池 71% ＋ 充电闪电；内置风扇四档和温控优化；
- Wi-Fi 扫描 14 个 AP（2.4/5 GHz），11d 首扫中止已修；
- 蓝牙 HCI/LMP 13、`bluetoothd` 接管、设置显示蓝牙开；
- 广角/前置相机预览 + 拍照，2x 数字变焦、闪光灯（低温）；
- TrollStore + 5 个 IPA 安装；3/5 正常打开；
- 触摸滑动/翻页/列表滚动、熄屏唤醒策略。

### 还没通过或没验的

- 长时间稳定性：还没有按 soak 口径跑过；当前最长的是单次起机内的功能验证；
- Wi-Fi 关联真实 AP、蜂窝网络；
- 音频：仍是 bring-up 值；
- 相机超广角、录像（缺 AVE 编码驱动）、AF/PDAF；
- PPSSPP 黑屏（Vulkan/MoltenVK）、Delta 缺 OpenGL ES、App Store 联网；
- app 内部分 tap/长按仍不激活；
- 电池高温充电与长时间烤机；
- Wi-Fi/蓝牙仍用本地管理地址 `<local-mac>`，后续从 Android 取真实地址。

21H461 线没有删。它保留作回退，分区写入的「零写入」约束也只对 iOS 26 这条线作废。旧线最后停在「三个 daemon 活着、帧是源面纯黑」，这里不再展开。

更准确的说法是：**我们把这条路走通了，走到能看见桌面、能点开 App Store、能让 Wi-Fi 驱动和固件握手；它离一台日常手机还有距离，但它已经不是一块只会停在 logo 的板子。**

---

## 11. 方法：这一路学到的东西

这一节讲方法。只看结果，这是「换线之后一夜成功」；但时间主要花在换线之前的几百轮。

**第一，所有数字都要是量出来的，不是回忆出来的。**

这句话听起来像废话，但在一个有五十多分钟反馈延迟的项目里，它是唯一能防止自欺的规矩。在行为完全没变的轮次里，`die x` 读到过 330、401、244、253、337；只有「归零」「两边完全相等」「逐格完全一致」这三种读数可行动。所以我们的判据都写成等式，不写阈值。

**第二，负结果和正结果一样值钱。**

第 237 轮的显示总负对照，让我们删掉了「显示状态和启动停在哪儿有关」这条假设；第 247–249 轮，让我们删掉了「PerfPowerServices 是原因」；第 250 轮，让我们删掉了「种子目录结构是原因」；第 289 轮的总负对照，让我们确认「守护进程能活 50 分钟是跳过器给的」。这些「没变化」的轮次，比很多「有变化」的轮次更省时间。

**第三，读数的通道本身也要被测量。**

我们曾经以为识图端点读出来的就是屏上的字，后来才发现：单格转写噪声约 20%，行标签会跨帧互换，名字格读空的行会被整行丢掉，窄条会洪泛，同一张图连着读五次会进复读洪水。于是我们定了「五帧里至少三帧逐字一致」「每轮先跑一行已知答案的对照行」「改裁剪＝上次校准作废」。这些规矩是被坑出来的。

**第四，换线是承认边际收益。**

21H461 那条线，我们已经把内核、文件系统、launchd、显示驱动、selector、SpringBoard 的 trap 全走到了「有地址、有字节」的程度。再往下，是在一个不完整的用户态里补 shell/scene 握手，投入产出比已经很低。换到 iOS 26，是因为我们算得清哪条路更短。

**第五，能跑、能用、能日常用，是三件事。**

12 月 7 日，这台手机能进桌面、开常用 app、装 IPA、扫 Wi-Fi/蓝牙、拍照、控制风扇；但它还没有音频、超广角、录像、AF，PPSSPP 还是黑屏，长时间稳定性也没跑，电池高温还会触发温控。锁屏亮起时很容易宣布胜利；更难的标准是它能在口袋里过一天。现在它离那一天还有距离。

**第六，这些东西是很多人一起做出来的。**

账本里每一轮都有日期、时间、照片编号、sha256 前缀；每一轮背后都有一个人工动作——换线、拍照、读图、写判据、备份、恢复分区。项目暂停那天，我们把不可重生的部分备份成两份实物；换线那天，我们又把分区表、GPT 头尾、九个关键小分区全部回读了一遍。这些动作不显眼，但它们是这个项目能一直往前走的原因。

---

## 12. 证据、产物与复现

这一节回答两个问题：这些结论有什么证据；别人想复现，从哪里开始。

### 产物

| 产物 | 大小 / sha256 前缀 | 用途 |
| --- | --- | --- |
| `warsaw-ios26-loader.img` | 11,491,328 B / `de063c99…` | 11.5 MB 的 `fastboot boot` 镜像（ANDROID! v1 + gzip kernel），不是可刷槽的 96 MiB 封装 |
| `warsaw-ios26-flash2.img` | 96 MiB / `fd52d748…` | 第一次装完起机（FD `127f2dd7`、DTB `b76bf389`、AVB digest 复核一致） |
| `warsaw-ios26-flash-air1.img` | 96 MiB / — | 加 AIR dylib，锁屏 04:01 |
| `warsaw-ios26-flash-touch2.img` | 96 MiB / — | 加触摸/自动上滑，桌面 04:08；第二次启动 04:18 |
| `warsaw-ios26-flash-hz60.img` | 96 MiB / `3aa09647…` | 60 Hz 面板节拍 |
| `warsaw-ios26-flash-wifi2.img` | 96 MiB / `8f7919b6…` | Wi-Fi 扫描级（`wifi_mlo=1`） |
| `desktop1`（最终日常镜像） | 96 MiB / `b4d9294e…`；payload `b6d4db20…` | 559 job ＋ battery=1 ＋ 60 Hz ＋ 触摸补丁；`screen_desktop1.png` |
| `libannibaleair.dylib` | 14,456,000 B / `4cf3431d…` | Metal AIR 编译器（arm64e，自建） |
| `gen80000_zap.mbn`（warsaw） | 12,088 B / `81d7416f…` | GPU 认证固件（设备专用） |
| `root26.apfs` | 6,410,240 B / — | 含 `/fw/gen80000_zap.mbn` 和 `/lib/libannibaleair.dylib` |

照片/截图留在本机 `scratch/`（未公开）：`shots_air1.jpg`、`shots_touch2.jpg`、`shots_boot2.jpg`、`shots_hz60.jpg`、`screen_bat1.png`、`screen_hz60.png`、`screen_gest1_b.png`、`screen_tap12.png`、`screen_tap16.png`、`screen_tap18.png`、`screen_rest2.png`、`screen_desktop1.png`；公开仓库的 `figures/` 只放了三张宕机屏照片。

### 复现

- **21H461 线**：从 `FLASHING.md` 开始。它记录了一轮在设备上真正写了什么、发火前的预检、实测时间，以及 Data 种子的纯 Linux 做法。构建/发火/拍照脚本在 `scripts/`，判据表在 `examples/`。
- **iOS 26 线**：构建链在 §7，产物和哈希在 §12。96 MiB 的 loader 镜像、payload、`root26.apfs` 没有发布；要复现，需要按 §7 的步骤从 IPSW 重新构建，并准备目标机自己的 `gen80000_zap.mbn`。
- **内核构建不是字节可复现的**：三次重编、源码零改动，得到 `54c3d67d…`、`52af15cd…`、`526415af…` 三个哈希。因此我们不用哈希证明「内核没变」，而用 `kernel.macho` 里的格式串字面量普查加被改源码的 mtime；判据不允许依赖绝对地址。
- **旧版详细实验**：21H461 线的 7a–7d 节（原装 Mac 对照、IOReport 不对称、跳过器、Data 支线）不在本报告展开；本报告第 2–4 节是它们的压缩版。

---

## 13. 借鉴对象

这里的署名都有出处：这套东西里能跑的部分，几乎全部来自别人的仓。下面列我们实际拿过东西、或者实际对照过关键结论的项目；只做过一般调研的（UniXNU-picasso 等）写在 §6。每个地址都尽量从本地 clone 的 `git remote`、某个包的 `Homepage` 字段、或该项目自己的 README 里核对过；具体以各仓当前状态为准。

| 项目 | 作者／组织 | 地址 | 我们在用的版本 | 我们拿了什么 |
| --- | --- | --- | --- | --- |
| **UniXNU**（核心仓） | UniXNU 组织 | <https://github.com/UniXNU/UniXNU> | pin `82b847c`（2026-11-04） | 整套构建系统、boot-arg 名字、`scripts/unixnu/{runtime,payload,userdata}.py`、`scripts/make-data-seed.py`、`check-native-data-mount-path.py` |
| **drivers/RamBlock** | UniXNU 组织 | <https://github.com/UniXNU/RamBlock.git> | `4be2d7eb05ef5a98126c91e0302c149140c0e3e1` | `NativeRamBlock.cpp::selectVolumeSeed()`——Data 挂载依赖的 UUID 匹配逻辑 |
| **drivers/GopFramebuffer** | UniXNU 组织 | <https://github.com/UniXNU/GopFramebuffer.git> | `e47c1b8de169cd2bd0b885c7d85e433010e3cdf2` | 第 214–236 轮那批显示实验的组件 |
| **uefi-dada** | `7Night-kqx` | <https://github.com/7Night-kqx/uefi-dada.git> | HEAD `794a844` | 我们启过来的 UEFI／ABL；`firmware.config = "dada"`、`SILICIUM_UEFI.fd` |
| **Mu-Silicium／Project Silicium** | Project-Silicium | <https://github.com/Project-Silicium/Mu-Silicium> | 由 `uefi-dada` 拉取 | `uefi-dada` 底下的 UEFI 核心，以及 `oem ramdisk` 这条 fastboot 命令 |
| **UniXNU-Pagani_SM8750** | `IssacL04` | <https://github.com/IssacL04/UniXNU-Pagani_SM8750> | — | 第一份在真机上验证过的 SM8750 配置；面板常量另立头文件 |
| **UniXNU-sm8750-common** | `IssacL04` | <https://github.com/IssacL04/UniXNU-sm8750-common> | — | SM8750 公共配置；`GopFramebuffer` 在 catalog 里的名字 |
| **UniXNU-piano** | `donyanchen` | <https://github.com/donyanchen/UniXNU-piano> | — | 同 OS build 21H461、同 SM8750；`size_mib=160` ＋ `packed_data_ramdisk` ＋ `oem ramdisk` 的绕行路子 |
| **UniXNU-xiaomipad8pro** | `lenzhang` | <https://github.com/lenzhang/UniXNU-xiaomipad8pro> | — | 证明这块平板能启某种 Darwin；但它是 macOS 27.3，另一条 OS 线 |
| **hakios-arm64e-dada** | `superboyyy` | <https://github.com/superboyyy/hakios-arm64e-dada> | HEAD `f1ae906` | 小米 15（dada／SM8750）上跑 iOS 26 arm64e 的线；`dada.conf`、`dada.platform.c` 的地址表、`kernel/xnu-12377.121.6-dada.patch` |
| **hakios-xnu-kernel** | OOSEX GANG（`oosexgang`） | <https://github.com/oosexgang/hakios-xnu-kernel> | — | 自研 EFI 引导器（`xnuloader/loader.c`）、Mu-Silicium 移植、Apple 闭源驱动的替代件 |
| **hakios-xnu-userland** | OOSEX GANG（`oosexgang`） | <https://github.com/oosexgang/hackios-xnu-userland> | — | 用户态基线、iOS 提取／注入／图形工具 |
| **annibale 线** | `iola1999` | <https://github.com/iola1999/hackios-redmi-k90-annibale> | kernel `8ef044f2`，userland `9d1d5bcc` | iOS 26.6.2 用户态/驱动基线、双系统手册、`dts2panelxml.py` |

完整的旧版对比清单（含 `UniXNU-ace6`、`UNIXNU_elden`、`UniXNU-dada`、`UniXNU-dada2`、`UniXNU-hummer`、`UniXNU-myron`、`UniXNU-sm8550-common`、`songyuan-device` 等）不在这一版展开；这一版只列我们实际拿过东西、或者实际对照过关键结论的仓。

---

## 14. 想请维护者回答的问题

1. **非苹果 SoC 上 IOReport 打算怎么满足？** 我们的镜像里只有 provider 那一半（`kernel.macho` 里 310 条 `IOReporter` 一族），publisher 那一半根本没有：内核里没有 `AppleIOReport` 服务，`payload.img`／`boot.img`／`userdata-root.img` 里没有 `com.apple.driver.AppleIOReport`，设备树里也没节点。而 `PerfPowerServices` 会 `abort()`，且它退出的方式不是种子内容能影响的。发布一个 IOReport provider 是设备仓该干的活，还是官方答案就是「别让那个守护进程启动」？
2. **`wifi_mlo=1` 对 WCN7850 是必需项还是 annibale 的特例？** 我们这里不带它就 `SYS_ERR`（`0x7000d / 0x1500729 / 0x4f6`），带上就零错误；如果这是通用要求，文档里值得写成「必需」。
3. **`libannibaleair.dylib` 的 canonical 版本是哪一颗？** 官方 release v0.2.6 有 14,439,456 字节（`4a609a5c…`），按当前补丁集自建是 14,456,000 字节（`4cf3431d…`）；两者都能用，但维护者应该指定一颗，否则每次重建都会出现「版本差 16 KB」的疑问。
4. **first UI 的最小 job 集有没有官方清单？** 我们实测 24 个核心 job 能起 SpringBoard 但不能启动 app，559 个 job 才能点开 App Store；如果上游能给出「first UI 必需 job」清单，设备仓就不必靠 `--rest` 全量注册来排错。
5. **Linux 侧的 Data 种子路子上游要不要？** 我们这套是：树外编 `apfs-dkms`、带 `readwrite` 挂载、通过挂载点填内容、用 `apfsck` 验收、并且把 volume UUID 钉住。效果＝把 `hdiutil` 这个前提从非 Mac 构建里去掉。
6. **内核构建不可逐字节复现是预期的吗？** 三次重编、源码零改动，得到三个哈希。如果成因是 build-id 或 `__DATA` 里的时间戳之类，一个类似 `--reproducible` 的开关能让设备仓继续保留「这一轮内核可证明没变」这条便宜的断言。

---

## 15. 12 月 6 日下午到 12 月 7 日：外设、app 和触摸

第 9 节停在 Wi-Fi 扫描回调。这一天剩下的时间，BT、风扇、相机、IPA 和触摸才真正接上；下面只列已经上板复现的结果，未复现的单独标注。

### 15.1 蓝牙：从固件到 bluetoothd

`bt=4` 把蓝牙从 bring-up 值切到 H4:POSIX；WCN7850 的 `hmtbtfw20.tlv`（275,208 B，1,133 片）和 `hmtnv20.bin`（9,592 B，40 片）全部接收，NVM tag 2 写入本地管理地址 `<bt-mac>`，tag 17/27 关 in-band/deep sleep。内核侧 `/dev/uart.bluetooth` 和 `com.apple.uart.sk.bluetooth` 建立，HCI 13 / LMP 13 / manufacturer 0x1d（Qualcomm）；`bluetoothd[40]` 接管后，一个日志窗口里下发 70 条 HCI 命令（vendor 命令由内核代答），设置界面显示“蓝牙 打开”。

边界：只验证到控制器和 `bluetoothd`，尚未配对耳机/手柄。

### 15.2 Wi-Fi：第一次扫描为什么是空的

`wifid` 的 5 次回调是回调次数，不是网络数；它一开始根本没发 `SCAN_REQ`。第一次 `a80211_test scan` 在 vdev 建好后被 ath12k 的 11d 扫描打断：固件 11 ms 内以 `foreign channel ... aborting` 取消 host scan，151 ms 后 `GIVEN UP`，0 结果。第二次扫描听到 **14 个 AP**（全在 2.4 GHz，6 个在 ch11，最强 -27 dBm，32 帧，12.382 s 扫完 98 信道）；后续 5 GHz 扫描在 ch36/44/56/149 听到 3–6 个 AP。

修复是 ath12k 的 `0003-no-11d-in-scan.patch`：host scan 退出块不再并发启动 11d 扫描，而是把 `state_11d` 置 IDLE 并完成等待。修复后首扫完整跑完（6,743 ms），听到 15 个 AP（13×2.4 GHz、2×5 GHz），监管域保持 US（5G 27/27）。起机后约 115 s、annsh 刚就绪时的扫描仍可能撞上 vdev 建立/清理，属时序竞态；等系统稳定再扫。

边界：未关联真实 AP；`wifid` 的 UI 扫描要 UI 触发；MAC 仍是本地管理地址 `<local-mac>`。

### 15.3 内置风扇和温控

warsaw 的原厂风扇是 `xm,xm-pwm-fan`：PM8550 的 LPG 通道 2、TLMM GPIO22 电平转换、RPMh `ldob2` 供电。内核新增 `annibale_fan.c`，对用户态暴露 `kern.annibale.fan_duty`（0 关，1–100%），配 `fan_step`/`fan_last` 诊断。首轮 LPG 配置返回 EIO，根因是 duty 寄存器必须 16 位一次写；改成 word 写后一次通过。

用户可见的 FanUI 是注入 SpringBoard 的 `libannibale-fanui.dylib`，四档 关/低/中/高 = 0/51/65/98%，默认 65%（`NSUserDefaults` 未设置时不能按 0 处理，这个 bug 已修）。60% 时电池电流 -313 mA，0% 时 -95 mA，差值约 218 mA；98% 跑 10 分钟电池 48.35–48.45°C，紧接着 0% 跑 10 分钟 49.15–49.75°C，低 1.0–1.3°C。

温度高的主因不是 UI/GPU，而是三个空转 daemon：`PerfPowerServices` 97%、`ScreenTimeAgent` 95%、`appprotectiond` 95% CPU。把它们在数据卷的 `disabled.plist` 里禁用后，domain 0 从 2400 MHz 98% 降到 384 MHz 79%，domain 1 从 1689 MHz 100% 降到 1017 MHz 71%，cluster 0/1 从 65.7/66.4°C 降到 52.6/52.9°C，电池 47.55°C，充电电流 -797 mA。没有做长时间烤机。

### 15.4 TrollStore、IPA 和 app 启动

TrollStore 的 `trollstorehelper` 和 `TrollStore.app` 进 root 后，5 个开源 IPA 全部安装成功：SideStore、AltStore Classic、PPSSPP、UTM-SE、Delta。启动矩阵不是 5/5：SideStore、AltStore、UTM-SE 能正常显示 UI；PPSSPP 能启动（pid、scene 前台、Metal command buffer 持续提交），但窗口是纯黑（Vulkan→MoltenVK，音频会话报错）；Delta 在 `EAGLContext(.openGLES3)` 返回 nil 后 trap——这套 GPU 栈只有 Metal，没有 OpenGL ES。

启动权限的真因是签名 shape：FrontBoard/RunningBoard 只接受带 `container-required` 的 app 身份，纯 `no-container` 的 ad-hoc app 会被静默拒绝；TrollStore 的 helper 补上 `container-required` 后，PPSSPP 从“NOT OPENED”变成能起进程。`platform-application` 不是主因，剥离实验仍崩在同一条 NSAssert。

常用 app 6/6 能通过 URL 启动：设置、照片、备忘录、Safari、App Store、地图；点图标路径在 559 job 后打通（App Store 已验证）。App Store 仍没有网络。

### 15.5 相机：广角 + 前置

广角是 OVX8000，前置是 OV20B40。广角之前 `wide=0x0000` 的根因是电源轨照搬 annibale：warsaw 的 DT 给的是 VIO=L10B 1.8 V、VDIG=L1I 1.152 V、VANA=L6M 2.8 V、VAF=L9B 3.2 V，且 GPIO127 在这块板是 i2s0_data0，不是相机 LDO 开关。改成 `ldom6` 2800 + `ldob9` 3200 并删掉 GPIO127 的相机用途后，CCI 在 0x10 命中 `chip_id=0x5650`。

出流曾被镜头拖死：warsaw 广角镜头是 CHM9600（slave 0x0e），旧代码按 annibale 的 GT9764 在 0x0c 写位置，超时后 `cci_ready=false` 毒死整条 CCI。改成“CCI 失败先 master reset + 重试一次；镜头协议未知时不碰 0x0c/0x0e”后，1x 直接出帧：`2560x1920 RAW10`，静态 `2352x1764`，141 ms；广角 HEIC 1,433,975 B，前置 2592×1458 / 398,942 B。2x 是广角数字裁切，闪光灯链路在电池低于 45°C 时能点亮（PM8550 flash ch0，1000/1000）；49°C 时被温控压暗，属预期。

边界：超广角 OV08F10 只做了接入方案，未实施；录像缺 `AppleAVE2Driver`/AVE user client，`VTCompressionSession` 建不起来；AF 仍是固定焦点，PDAF EEPROM 的 vendor 字节 0x07 白名单补丁已改源码、待进镜像。

### 15.6 触摸：range 修复和熄屏唤醒

滑动“一动一动”、快滑没反应的真因不在采样率：`input26_service.c` 构造 finger 子事件时把 `range` 固定写成 1，抬起时发的是 `range=1, touch=0`，iOS 把它当成手指仍在悬停，滚动/翻页手势永远不结束。改成 `range = touching`（tftouch2）后，桌面慢滑/快滑翻页、设置列表滚动、熄屏后上滑解锁都通过。

熄屏唤醒另有一条策略：纯数字器事件点不亮屏幕，必须合成电源键。tftouch5 用 `wake_armed` 只在进入 0xfe/0xff 时置位；熄屏后的第一个 DOWN 合成一次 15 ms 电源键按下/抬起并吞掉该 DOWN，随后清标志。实测暗屏一次上滑点亮到锁屏，第二次上滑解锁，不再反复按灭。

IRQ 这条路没走通：live FDT 的 TLMM 汇总线是 SPI 208（INTID 240），`gic_v3_spi_attach(240)` 成功，但软件置位和芯片 INT ACK 都送不进 EL1；IRQ 代码保留为运行时 `touch_irq=0`，正常路径仍是轮询。1:1 投递、约 125 Hz 位置更新、0 坏包；起手首个 MOVE 14–66 ms、UP 合成 12–30 ms，仍未完全解释。

边界：部分 app 内（如设置表格行）瞬时 tap/长按仍不激活，零位移短拖拽有时能进；这已是 UIKit 命中/手势层的问题，不再是触摸坐标。touch identity/range 的内核修复另提了上游 PR #1。

### 15.7 运行中的 root shell

`oem sh` 把 ≤119 字符的命令写进内核邮箱 `kern.annibale.cmd`，`annsh` 每 250 ms 轮询执行，输出回内核日志；`oem sh ps`、`oem sh bg <program>` 都能用。这样单条实验不必重建镜像。注意邮箱只有一个槽：一分钟内连发多条会互相覆盖，必须等上一条执行完。

---

写到这里，这个故事还没有结束。

桌面已经亮了，常用 app、蓝牙、相机、风扇和 IPA 都接上了；但音频、超广角、录像、AF、PPSSPP 黑屏、App Store 联网和长时间稳定性还在。下一步是把这台机器从「能演示」推到「能过日子」。

如果问这一个月最值得记住的是什么，我们会说：之前那几百轮里，每一次「结果没变」的账，比 12 月 6 日凌晨那张主屏照片更重要。因为没有那些负结果，就没有后面那一夜的顺利。
