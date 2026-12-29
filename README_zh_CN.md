# ultra-kernel-reno5f

| [English](README.md) | [Bahasa Indonesia](README_id_ID.md) | **简体中文** |
|---|---|---|

**ultra-kernel-reno5f**是一组只适用于一款手机的内核补丁，即OPPO Reno5 F（CPH2217），目标是让手机在高负载下保持响应迅速。它以更改CPU调度器的[flow-cpusched-reno5f](https://github.com/galpt/flow-cpusched-reno5f)为基础，还改变了该手机的Linux 4.19.191内核分配网络、存储和图形芯片的方式，以及释放内存的方式。

| 部分 | OPPO的内核 | 本内核 |
|---|---|---|
| CPU调度器 | 经联发科（MediaTek）和OPPO扩展的CFS | flow，移植自[scx_flow](https://github.com/galpt/scx_flow_new/tree/archive/5.3.19) 5.3.19 |
| TCP拥塞控制 | BIC | BBR v3 |
| 网络队列 | 普通队列 | CAKE，每个方向限制为200 Mbit/s |
| 存储 | CFQ | Kyber |
| 内存 | 活动和非活动两个页面列表 | 多代LRU（Multi-gen LRU） |
| 图形芯片 | 各程序按作业轮流使用 | flow，采用与CPU相同的公式 |

所有改动都直接编译在内核中，从手机开机时就已生效，无需加载程序，也无需启动服务。

> [!NOTE]
> 本内核目前只在**一部手机**上运行，其当前形式于2026年12月29日首次启动。已测试的内容见[验证](#验证)。构建得到的只是单独的内核镜像，而不是可以直接刷入的文件，本文的任何内容都不应被视为刷机说明。

## 目录

- [与OPPO内核的比较](#与oppo内核的比较)
  - [网络](#网络)
  - [存储](#存储)
  - [内存](#内存)
  - [图形](#图形)
- [硬件](#硬件)
  - [验证](#验证)
- [安装](#安装)
- [使用](#使用)
- [设计](#设计)
  - [CPU调度器](#cpu调度器)
  - [BBR v3](#bbr-v3)
  - [CAKE](#cake)
  - [Kyber](#kyber)
  - [多代LRU](#多代lru)
  - [用于图形芯片的flow](#用于图形芯片的flow)
- [从源代码构建](#从源代码构建)
  - [补丁](#补丁)
  - [源代码](#源代码)
  - [发行版](#发行版)
- [局限](#局限)
- [参见](#参见)
- [许可证](#许可证)

## 与OPPO内核的比较

除另有说明外，本节的数值是在加入各个部分时在手机上测得的。用来比较的内核已经带有flow调度器，而所测量的部分则与OPPO内核的处理方式相同。存储测试在每个内核上只运行了一次，图形测试之前运行了一次，在本内核上运行了三次，因此微小的差异没有太大意义。CPU调度器的比较见[flow-cpusched-reno5f的README](https://github.com/galpt/flow-cpusched-reno5f/blob/main/README_zh_CN.md#与默认cpu调度器的比较)。

### 网络

手机通过Wi-Fi同时向一台计算机进行四个上传，其间测量小数据包的延迟。

| | 之前 | 本内核 |
|---|---|---|
| 延迟中位数，空闲时 | 28 ms | 29 ms |
| 延迟中位数，上传期间 | 894–1,034 ms | 37–69 ms |
| 上传速度 | 24–36 Mbit/s | 61–70 Mbit/s |

各次测量之间Wi-Fi的速度有所变化，因此速度上的差异不能归功于内核。移动数据未经测量。

### 存储

在后台写入一个大文件的同时读写小文件，安装应用时就会出现这种情况。数值范围涵盖一个和四个程序同时读取的情况。

| | CFQ | Kyber |
|---|---|---|
| 读取，第99百分位数 | 33–48 ms | 3–25 ms |
| 读取，最长 | 206–214 ms | 20–42 ms |
| 小型同步写入，第99百分位数 | 184–226 ms | 24 ms |
| 大文件的写入速度 | 279–297 MB/s | 300–320 MB/s |

较早的*deadline*调度器也经过测量，结果与Kyber接近，分别为16–24 ms、27–28 ms、18–21 ms和289–299 MB/s。存储空闲时，三者之间几乎没有差别。

### 内存

这项比较在内存为1.2 GB的QEMU模拟器中进行。八个程序合计需要的内存超过这一容量，它们被轮流切换到前台，同时在后台读取一个大文件。

| | 两个列表 | 多代LRU |
|---|---|---|
| 程序恢复所需的时间，第90百分位数 | 644–719 ms | 12–15 ms |
| 程序必须自行释放内存的次数 | 约7,000 | 约90 |
| 释放内存的内核线程所用的CPU时间 | 148–158 s | 65–67 s |

两者最长的等待时间均为约1.2–1.5秒。后台没有读取文件时，第90百分位数分别为1,745 ms和882 ms。

在手机上，分别在关闭和开启多代LRU的情况下轮流打开了14个应用。返回时所有应用都仍处于打开状态，速度上没有明显差异。因此，其好处可能仅限于内存紧张的时候。

### 图形

一个轻量程序以每秒60帧绘制，同时有其他程序使图形芯片保持忙碌。下表显示了它等待一帧的时间的中位数，以及有多少帧迟到。

| 同时运行的程序 | 之前 | 本内核 |
|---|---|---|
| 类似游戏的负载，每帧12 ms | 29 ms，100%迟到 | 5 ms，0.6%迟到 |
| 非常繁重的绘制，每帧100 ms | 169 ms，95%迟到 | 6 ms，0–0.6%迟到 |
| 三个忙碌的程序 | 155 ms，100%迟到 | 5 ms，0–1.8%迟到 |

一个每帧5 ms的程序和一个每帧50 ms的程序同时不间断地绘制时，之前分别获得芯片的约10%和92%，现在分别获得约42%和54%。类似游戏的负载在与轻量程序同时运行时，从每秒67帧降至58帧，这就是分享的代价。

在日常使用中，效果可能较小。在一次日常使用的记录中，Android将216次错过的屏幕更新中的22次归因于图形芯片。

## 硬件

本补丁集只支持一款手机，即型号为CPH2217的OPPO Reno5 F，它采用联发科MT6779系统单芯片，市场名称为Helio P95。内核源代码是OPPO为MT6779上的ColorOS 13所发布的版本。

OPPO还以几乎相同的名称销售其他手机，其中一些采用完全不同的系统单芯片。为错误的手机构建的内核可能导致手机无法启动。

### 验证

以下各项是在计算机上检查的，大部分在QEMU模拟器中进行，所用内核由同一份源代码构建。

- BBR v3经历了其所有阶段；在高负载下的300次网络变化中，CAKE每次都被正确地重新设置，其间强制执行了手机的安全策略。
- 在模拟的UFS存储休眠、挂起和重置时，以及在切换I/O调度器时，其中的文件都能正确读回。
- 内核的锁检查器没有在新的网络、存储和内存代码中发现问题。
- 多个程序合计需要的内存超过可用内存时，它们的数据在压缩并读回之后保持不变，其间多代LRU被关闭和开启。
- 由于模拟器没有图形芯片，调度图形芯片的代码是针对该芯片的模拟程序运行的。
- OPPO固件`CPH2217_11_F.72`中的12个驱动模块（包括Wi-Fi、蓝牙、GPS和FM收音机的模块）所要求的符号版本与内核所具有的相同。

随后，该内核在一部版本号为`CPH2217_11_F.72`的CPH2217上启动，并在手机上检查了以下各项。

- Android完全启动，flow和BBR处于开启状态，CAKE在Wi-Fi和移动数据上均已生效。
- Wi-Fi工作正常，两张SIM卡均已注册到LTE，加载的驱动模块与使用OPPO内核时相同。
- 使用Kyber时，向存储写入16个32 MB的文件并读回，没有出现错误。
- 在打开应用期间，关闭和开启了多代LRU。
- 图形芯片报告了每个作业的开始和结束，没有丢失任何报告。
- 游戏和视频运行时没有崩溃，声音也没有卡顿。
- 没有记录到崩溃，也没有记录到存储或图形芯片的错误。

电池续航、较长时间内的温度以及连续数天的稳定性尚未经过测试。手机的其他功能已使用flow-cpusched-reno5f进行过测试，详见[其README](https://github.com/galpt/flow-cpusched-reno5f/blob/main/README_zh_CN.md#验证)，但并未使用本内核重新测试其中的每一项。

## 安装

没有可以直接安装的文件。发行版中的`Image.gz`只是压缩后的内核。手机启动的则是完整的启动镜像，其中还包含ramdisk和设备树，而且只有在解锁引导加载程序之后，手机才会接受经过修改的启动镜像。解锁会清除手机上的所有数据，而此后更换内核则不会。[验证](#验证)中的手机运行的是OPPO同一版本的启动镜像，其中只替换了内核。

安装本内核之后，应当避免更新手机的固件（即ColorOS）。更新可能会用OPPO的原版内核替换本内核，此后手机将在没有这些改动的情况下运行。`/proc/self/sched_flow`的第一行可以显示本内核是否仍然存在，因为使用OPPO的内核时没有该文件。

## 使用

本内核无需配置。可以通过`adb shell`读取CPU调度器和TCP拥塞控制的状态，无需root权限：

```sh
head -n 1 /proc/self/sched_flow
cat /proc/sys/net/ipv4/tcp_congestion_control   # BBR v3自称为bbr
```

Android只允许root shell使用以下设置。这些设置在手机重启之前有效。

| 文件 | 含义 |
|---|---|
| `/proc/sys/kernel/sched_flow` | 1表示flow，0表示默认的CPU调度器 |
| `/sys/module/autoshape/parameters/rate_mbit` | CAKE在每个方向上的速度上限，单位为Mbit/s，0表示不限速。手机下次连接网络时使用该值。 |
| `/sys/block/<设备>/queue/scheduler` | 存储设备的I/O调度器 |
| `/sys/kernel/mm/lru_gen/enabled` | 7表示多代LRU，0表示两个列表 |

CAKE的上限也可以在内核命令行中以`autoshape.rate_mbit`设置。图形芯片的调度没有可调整的设置。flow的统计信息见[flow-cpusched-reno5f的README](https://github.com/galpt/flow-cpusched-reno5f/blob/main/README_zh_CN.md#统计信息)。

Android自身带有多代LRU的设置，无需root权限即可使用，并在重启后保留：

```sh
adb shell device_config put mglru_native lru_gen_config none   # 关闭
adb shell device_config put mglru_native lru_gen_config all    # 开启
```

## 设计

### CPU调度器

Flow根据任务对延迟的敏感程度为其评分，并让简短的交互式工作优先使用手机的快速核心。该补丁与flow-cpusched-reno5f中的相同，后者的README介绍了其[设计](https://github.com/galpt/flow-cpusched-reno5f/blob/main/README_zh_CN.md#设计)。

### BBR v3

BBR根据其测得的带宽和往返时间决定上传的速度，而不是不断填充队列直到丢包。代码来自Google的[v3分支](https://github.com/google/bbr/tree/v3)。其中省略了保护性负载均衡（英语：Protective load balancing），因为它需要内核中更新的部分，只能用于IPv6，而且默认关闭。

手机的一个启动文件会选择BIC，因此内核中去掉了BIC。这样一来，该选择会失败，BBR仍为默认设置。BBR只影响手机发送的数据，因为下载的速度由对方决定。

### CAKE

CAKE将每个连接的队列分开，让流量较小的连接优先，并使队列保持较短。它还包含一个整形器，可将流量限制在固定的速度。

其选项与[cake-sqm-setup](https://github.com/galpt/cake-sqm-setup)的路由器模式相同，速度上限为200 Mbit/s：

| 方向 | 选项 |
|---|---|
| 上传 | `internet diffserv4 conservative dual-srchost split-gso nat nowash memlimit 32mb` |
| 下载 | `ingress internet diffserv4 conservative dual-dsthost split-gso nat nowash memlimit 32mb` |

使用`diffserv4`时，标记为语音、视频或后台流量的数据包会分开处理，其他所有数据包（例如VPN的数据包）则按尽力而为（best effort）处理。当手机作为热点共享连接时，`dual-srchost`和`dual-dsthost`与`nat`一起在各设备之间平均分配连接，无论每台设备有多少个连接。VPN的流量在到达CAKE之前已经加密，因此只算作一个连接。

当网络接口连接到网络时，Android会为其添加*clsact*排队规则，内核以此为信号，在Wi-Fi和移动数据接口上设置CAKE。上传在接口本身上经过CAKE，下载则经过一个名称以`dl-`开头的虚拟接口。手机每次连接网络时都会重新设置，因此重启后无需重复任何操作。

### Kyber

Kyber限制同时在存储中等待的请求数量，使读取不会被大量写入所阻塞，并根据测得的延迟调整这些限制。它需要Linux较新的请求系统*blk-mq*，而本内核的UFS存储驱动程序关闭了该系统，因为使用它时无法节能。

三个补丁从更高版本的Linux引入了缺少的部分，即blk-mq的电源管理、基于百分位数工作的Kyber版本，以及更安全的请求完成方式。第四个补丁切换UFS驱动程序。不使用blk-mq的存储则以deadline调度器取代CFQ。

### 多代LRU

内存不足时，内核必须选择丢弃或压缩哪些页面。OPPO的内核为此维护一个活动列表和一个非活动列表。[多代LRU](https://docs.kernel.org/admin-guide/mm/multigen_lru.html)则按页面最后一次使用的时间将其分为若干代，并通过读取页表来了解页面的使用情况，这样所需的CPU时间较少。

其代码是为更高版本的Linux编写的，取自一个[面向Linux 4.19的移植版本](https://github.com/LrkSeraph/xiaomi_pipa_sm8250_kernel)，该版本与闭源驱动模块保持兼容。本内核修复了其中的若干错误，详见该补丁的说明。

另有一个单独的补丁修复了Linux 4.19在压缩内存方面的一个错误。页面的压缩副本在被读取一次后就会立即释放，因此恰好在此时读取同一页面的第二个程序可能得到全零，而不是其数据。

### 用于图形芯片的flow

PowerVR图形芯片由其自身的闭源固件调度。优先级相同的程序按作业轮流使用芯片，因此作业较长的程序会获得大部分时间。不过，固件会为优先级更高的作业中断当前作业，还能报告每个作业的开始和结束时间。

驱动程序利用了这两点。它测量每个程序的作业在芯片上运行的时间，再由flow的公式将其转换为延迟敏感程度和截止时间，与处理CPU上的任务时相同。该芯片有三个优先级可以表达其结果：

- 高优先级给予经常需要芯片、但每次只用很短时间的程序。它们合计最多可占用10 ms，以免拖慢系统界面。
- 低优先级给予截止时间晚于其他程序平均值的程序。
- 中优先级给予其余的程序。

自行请求高优先级或低优先级的程序不受影响。

## 从源代码构建

只需一个脚本即可下载所需的全部内容并构建内核：

```sh
git clone https://github.com/galpt/ultra-kernel-reno5f.git
cd ultra-kernel-reno5f
./build.sh
```

该脚本依次执行四个步骤：

1. 下载OPPO发布的内核和厂商模块，以及Google为Android发布的Clang编译器，各自使用固定的提交。
2. 应用[补丁](#补丁)。
3. 使用`k79v1_64_defconfig`配置内核，补丁在其中启用了新的部分。
4. 构建内核，并将其放在`work/out/arch/arm64/boot/Image.gz`。

欢迎参与贡献。有关硬件的报告应当写明测试所用的确切型号。

### 补丁

每个补丁的开头都有说明，写明其所作的更改以及代码的来源。

| 补丁 | 更改 | 来源 |
|---|---|---|
| `0001` | CPU调度器flow | flow-cpusched-reno5f |
| `0002` | 在当前的Linux发行版上构建 | flow-cpusched-reno5f |
| `0003`–`0005` | 加载手机上已有的驱动模块 | flow-cpusched-reno5f，含来自Linux 4.19.316的安全修复 |
| `0006` | 手机所需修订版本的图形驱动程序 | 三星为Galaxy A13发布的源代码，取自[GitHub上的一份副本](https://github.com/physwizz/A137f) |
| `0007` | 默认使用BBR和fq_codel | 本项目 |
| `0008` | BBR v3 | [google/bbr](https://github.com/google/bbr/tree/v3) |
| `0009` | 使BBR v3在定时器延迟时仍能达到全速 | Linux |
| `0010` | 自动设置CAKE | 本项目 |
| `0011` | 为不使用blk-mq的存储采用deadline调度器 | 本项目 |
| `0012`–`0014` | blk-mq的电源管理、较新的Kyber，以及更安全的请求完成方式 | Linux |
| `0015` | 为UFS存储使用blk-mq和Kyber | 本项目 |
| `0016` | 用于图形芯片的flow | 本项目 |
| `0017` | 压缩内存被同时读取两次时仍得到正确的数据 | Linux |
| `0018` | CPU启动时更安全的加锁 | 本项目 |
| `0019` | 多代LRU | Linux，取自一个[面向Linux 4.19的移植版本](https://github.com/LrkSeraph/xiaomi_pipa_sm8250_kernel)，并由本项目作了修复 |
| `vendor/0001`、`vendor/0002` | 与OPPO内核相同的充电电压和触摸屏行为 | flow-cpusched-reno5f |

来自flow-cpusched-reno5f的补丁在其README中有说明，见[驱动模块](https://github.com/galpt/flow-cpusched-reno5f/blob/main/README_zh_CN.md#驱动模块)、[充电与触摸屏](https://github.com/galpt/flow-cpusched-reno5f/blob/main/README_zh_CN.md#充电与触摸屏)和[图形驱动](https://github.com/galpt/flow-cpusched-reno5f/blob/main/README_zh_CN.md#图形驱动)。

### 源代码

| 仓库 | 用途 |
|---|---|
| [android_kernel_oppo_mt6779](https://github.com/oppo-source/android_kernel_oppo_mt6779) | 内核 |
| [android_kernel_modules_oppo_mt6779](https://github.com/oppo-source/android_kernel_modules_oppo_mt6779) | 该系统单芯片的厂商文件 |
| [android_kernel_modules_oppo_mt6765](https://github.com/oppo-source/android_kernel_modules_oppo_mt6765) | 上述发布内容中缺少的厂商文件 |

### 发行版

工作流`.github/workflows/build.yml`会为每个匹配`v*`的标签运行同一个脚本。它会将内核、内核的`SHA256SUMS`、记录提交、编译器和补丁的`BUILD_INFO.txt`、`.config`、符号版本以及许可证附加到一个草稿发行版中。只有当使用相同补丁构建的内核在真实手机上启动并确认正常后，草稿才会发布。

该工作流还会附加由`source-archive.sh`打包的`ultra-kernel-reno5f-source.tar.xz`。其中包含内核的完整源代码，即本仓库以及OPPO三个仓库中的所有文件，因此即使这些仓库不再可用，仍然可以构建内核。在其中运行`build.sh`时，只会下载编译器。

## 局限

- 本内核只在一部手机上启动过。
- 速度超过200 Mbit/s的连接会被限制在该上限。`conservative`选项为每个数据包计算的字节数多于实际发送的字节数，因此该上限中约有85%可用于数据。对于较慢的连接，数据包会在手机之外（例如路由器中）等待，CAKE无法对其排序。
- 当丢包率超过约2%时，BBR v3会降低速度，因此在信号较差时，上传可能比使用第一版BBR时更慢。
- 当一个繁重的程序开始绘制时，其他程序可能会有一次需要等待图形芯片0.1–0.2秒，因为该程序从下一个作业起才会获得低优先级。
- 使用多代LRU时，Android在后台关闭的空闲应用比不使用时略多。由于次数太少，无法判断这是否只是偶然。
- OPPO用来优先处理特定应用存储请求的机制主要是为较旧的请求系统编写的，使用Kyber时效果可能减弱。
- [flow-cpusched-reno5f的局限](https://github.com/galpt/flow-cpusched-reno5f/blob/main/README_zh_CN.md#局限)中与flow、充电和触摸屏有关的部分同样适用于本内核。Flow会让CPU在空闲时以更高的频率运行，这可能会缩短电池续航并产生热量。

## 参见

- [flow-cpusched-reno5f](https://github.com/galpt/flow-cpusched-reno5f)，用于同一款手机、只包含CPU调度器的项目
- [BBR](https://github.com/google/bbr)，Google的拥塞控制算法
- Bufferbloat项目网站上的[CAKE](https://www.bufferbloat.net/projects/codel/wiki/Cake/)
- Linux内核文档中的[Kyber](https://docs.kernel.org/block/kyber-iosched.html)
- Linux内核文档中的[多代LRU](https://docs.kernel.org/admin-guide/mm/multigen_lru.html)

## 许可证

ultra-kernel-reno5f是对Linux内核的补丁，因此采用与其相同的许可证，即[GNU通用公共许可证，仅限第2版](LICENSE)。来自其他项目的代码保留其自身的版权声明，其来源见[补丁](#补丁)。
