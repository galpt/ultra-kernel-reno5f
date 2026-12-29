# ultra-kernel-reno5f

| **English** | [Bahasa Indonesia](README_id_ID.md) | [简体中文](README_zh_CN.md) |
|---|---|---|

**ultra-kernel-reno5f** is a set of patches for the kernel of one phone, the OPPO Reno5 F (CPH2217), that aims to keep it responsive under load. It is based on [flow-cpusched-reno5f](https://github.com/galpt/flow-cpusched-reno5f), which changes the CPU scheduler, and also changes how the Linux 4.19.191 kernel of the phone shares the network, the storage, and the graphics chip, and how it frees memory.

| Part | OPPO's kernel | This kernel |
|---|---|---|
| CPU scheduler | CFS, extended by MediaTek and OPPO | flow, a port of [scx_flow](https://github.com/galpt/scx_flow_new/tree/archive/5.3.19) 5.3.19 |
| TCP congestion control | BIC | BBR v3 |
| Network queues | Plain queue | CAKE, limited to 200 Mbit/s in each direction |
| Storage | CFQ | Kyber |
| Memory | Two lists of pages, active and inactive | Multi-gen LRU |
| Graphics chip | Programs take turns by job | flow, with the same formulas as for the CPU |

Everything is compiled into the kernel and active from the moment the phone powers on, with no program to load and no service to start.

> [!NOTE]
> This kernel runs on **one phone**, and was first started in its current form on December 29, 2026. What was tested is described in [Verification](#verification). The build produces a bare kernel image, not a file that can be flashed, and nothing here should be taken as instructions for flashing a phone.

## Contents

- [Comparison with OPPO's kernel](#comparison-with-oppos-kernel)
  - [Network](#network)
  - [Storage](#storage)
  - [Memory](#memory)
  - [Graphics](#graphics)
- [Hardware](#hardware)
  - [Verification](#verification)
- [Installation](#installation)
- [Usage](#usage)
- [Design](#design)
  - [CPU scheduler](#cpu-scheduler)
  - [BBR v3](#bbr-v3)
  - [CAKE](#cake)
  - [Kyber](#kyber)
  - [Multi-gen LRU](#multi-gen-lru)
  - [Flow for the graphics chip](#flow-for-the-graphics-chip)
- [Building from source](#building-from-source)
  - [Patches](#patches)
  - [Sources](#sources)
  - [Releases](#releases)
- [Limitations](#limitations)
- [See also](#see-also)
- [License](#license)

## Comparison with OPPO's kernel

Except where noted, the figures in this section were measured on the phone as each part was added. The kernel that they are compared with already had the flow scheduler, and handled the measured part like OPPO's kernel. The storage tests ran once for each kernel, and the graphics tests once before and three times with this kernel, so small differences mean little. The CPU scheduler is compared in the [README of flow-cpusched-reno5f](https://github.com/galpt/flow-cpusched-reno5f#comparison-with-the-default-cpu-scheduler).

### Network

The phone sent four uploads at once to a computer over Wi-Fi, while the delay of small packets was measured.

| | Before | This kernel |
|---|---|---|
| Median delay, idle | 28 ms | 29 ms |
| Median delay during the uploads | 894–1,034 ms | 37–69 ms |
| Upload speed | 24–36 Mbit/s | 61–70 Mbit/s |

The speed of Wi-Fi varied between the measurements, so the difference in speed cannot be credited to the kernel. Mobile data was not measured.

### Storage

Small files were read and written while a large file was being written in the background, as happens when an app is installed. The ranges cover one and four programs that read at the same time.

| | CFQ | Kyber |
|---|---|---|
| Reads, 99th percentile | 33–48 ms | 3–25 ms |
| Reads, longest | 206–214 ms | 20–42 ms |
| Small synchronous writes, 99th percentile | 184–226 ms | 24 ms |
| Speed of the large write | 279–297 MB/s | 300–320 MB/s |

The older *deadline* scheduler was measured as well and came close to Kyber, with 16–24 ms, 27–28 ms, 18–21 ms and 289–299 MB/s. While the storage was idle, there was little difference between the three.

### Memory

This comparison was made in the emulator QEMU, with 1.2 GB of memory. Eight programs that together needed more than that were brought to the front in turn, while a large file was being read in the background.

| | Two lists | Multi-gen LRU |
|---|---|---|
| Time until a program was back, 90th percentile | 644–719 ms | 12–15 ms |
| Times that programs had to free memory themselves | about 7,000 | about 90 |
| CPU time of the kernel thread that frees memory | 148–158 s | 65–67 s |

The longest wait was about 1.2–1.5 seconds with both. Without the file in the background, the 90th percentile was 1,745 ms and 882 ms.

On the phone, 14 apps were opened in turn with the multi-gen LRU switched off and on. All of them were still open when they were returned to, and there was no clear difference in speed. The benefit is therefore likely to be limited to times when memory is short.

### Graphics

A light program drew 60 frames per second next to programs that kept the graphics chip busy. The table shows the median time that it waited for a frame, and how many of its frames were late.

| Next to | Before | This kernel |
|---|---|---|
| A load like a game, 12 ms per frame | 29 ms, 100% late | 5 ms, 0.6% late |
| Very heavy drawing, 100 ms per frame | 169 ms, 95% late | 6 ms, 0–0.6% late |
| Three busy programs | 155 ms, 100% late | 5 ms, 0–1.8% late |

A program with 5 ms frames and one with 50 ms frames, both drawing without a pause, received about 10% and 92% of the chip before, and receive about 42% and 54% now. The load like a game fell from 67 to 58 frames per second next to the light program, which is the cost of sharing.

The effect in ordinary use is likely to be smaller. In a recording of it, Android attributed 22 of 216 missed updates of the screen to the graphics chip.

## Hardware

The patches support a single phone, the OPPO Reno5 F with the model number CPH2217, which uses the MediaTek MT6779 system-on-chip, sold as the Helio P95. The kernel source is the one that OPPO published for ColorOS 13 on the MT6779.

OPPO sells other phones under nearly the same name, some of them with an entirely different system-on-chip. A kernel built for the wrong phone can leave it unable to boot.

### Verification

The following was checked on a computer, for the most part in the emulator QEMU with a kernel built from the same source.

- BBR v3 went through all of its phases, and CAKE was set up again correctly through 300 changes of the network under load, with the security policy of the phone enforced.
- Files on emulated UFS storage were read back correctly while it went to sleep, was suspended and was reset, and while the I/O scheduler was switched.
- The lock checker of the kernel found no problem in the new network, storage and memory code.
- Programs that together needed more memory than there was found their data unchanged after it had been compressed and read back, while the multi-gen LRU was switched off and on.
- The code that schedules the graphics chip was run against a simulation of the chip, since the emulator has none.
- The 12 driver modules in OPPO's firmware `CPH2217_11_F.72`, among them those for Wi-Fi, Bluetooth, GPS and FM radio, expect the same symbol versions that the kernel has.

The kernel was then started on a CPH2217 with the build `CPH2217_11_F.72`, and the following was checked on the phone.

- Android starts completely, flow and BBR are on, and CAKE is active on Wi-Fi and on mobile data.
- Wi-Fi works, both SIM cards are registered on LTE, and the same driver modules are loaded as with OPPO's kernel.
- With Kyber, 16 files of 32 MB were written and read back from the storage without an error.
- The multi-gen LRU was switched off and on while apps were opened.
- The graphics chip reported the start and the end of every job, and no event was lost.
- Games and videos ran without a crash or stuttering sound.
- No crash and no error of the storage or the graphics chip was logged.

The battery life, the temperature over a longer time, and the stability over days have not been tested. The other functions of the phone were tested with flow-cpusched-reno5f, as listed in [its README](https://github.com/galpt/flow-cpusched-reno5f#verification), and not all of them again with this kernel.

## Installation

There is no file that can be installed directly. A release contains `Image.gz`, the compressed kernel alone. A phone starts a complete boot image instead, which also holds a ramdisk and a device tree, and it only accepts a changed one after its bootloader has been unlocked. Unlocking erases all data on the phone, while replacing the kernel afterwards does not. The phone in [Verification](#verification) runs OPPO's own boot image of the same build, in which only the kernel was replaced.

Once this kernel is installed, updates of the phone's firmware, ColorOS, should be avoided. An update can replace the kernel with OPPO's original one, and the phone then runs without any of the changes. The first line of `/proc/self/sched_flow` shows whether this kernel is still there, since the file does not exist with OPPO's kernel.

## Usage

The kernel needs no configuration. The state of the CPU scheduler and the TCP congestion control can be read through `adb shell`, without root access:

```sh
head -n 1 /proc/self/sched_flow
cat /proc/sys/net/ipv4/tcp_congestion_control   # BBR v3 calls itself bbr
```

Android only lets a root shell use the settings below. They last until the phone is restarted.

| File | Meaning |
|---|---|
| `/proc/sys/kernel/sched_flow` | 1 for flow, and 0 for the default CPU scheduler |
| `/sys/module/autoshape/parameters/rate_mbit` | Limit of CAKE in Mbit/s for each direction, and 0 for no shaping. It is used the next time that the phone joins a network. |
| `/sys/block/<device>/queue/scheduler` | I/O scheduler of a storage device |
| `/sys/kernel/mm/lru_gen/enabled` | 7 for the multi-gen LRU, and 0 for the two lists |

The limit of CAKE can also be set on the kernel command line, as `autoshape.rate_mbit`. The scheduling of the graphics chip has no setting. The statistics of flow are explained in the [README of flow-cpusched-reno5f](https://github.com/galpt/flow-cpusched-reno5f#statistics).

Android has its own setting for the multi-gen LRU, which works without root access and is kept after a restart:

```sh
adb shell device_config put mglru_native lru_gen_config none   # off
adb shell device_config put mglru_native lru_gen_config all    # on
```

## Design

### CPU scheduler

Flow scores tasks by how latency-critical they are, and gives short, interactive work the fast cores of the phone first. The patch is the same as in flow-cpusched-reno5f, whose README describes its [design](https://github.com/galpt/flow-cpusched-reno5f#design).

### BBR v3

BBR sets the speed of an upload by the bandwidth and the round-trip time that it measures, instead of filling the queue until packets are lost. The code comes from Google's [v3 branch](https://github.com/google/bbr/tree/v3). Protective load balancing is left out, since it needs newer parts of the kernel, only works with IPv6, and is off by default.

A startup file of the phone selects BIC, which is why BIC is left out of the kernel. The attempt then fails, and BBR stays the default. It only affects what the phone sends, as the speed of a download is decided by the other side.

### CAKE

CAKE keeps the queue of each connection apart, lets connections with little traffic go first, and keeps the queues short. It includes a shaper, which limits the traffic to a fixed speed.

The options are those of the router mode of [cake-sqm-setup](https://github.com/galpt/cake-sqm-setup), with a limit of 200 Mbit/s:

| Direction | Options |
|---|---|
| Uploads | `internet diffserv4 conservative dual-srchost split-gso nat nowash memlimit 32mb` |
| Downloads | `ingress internet diffserv4 conservative dual-dsthost split-gso nat nowash memlimit 32mb` |

With `diffserv4`, packets that are marked as voice, video or background traffic are kept apart, and all others, such as those of a VPN, are treated as best effort. When the phone shares its connection as a hotspot, `dual-srchost` and `dual-dsthost` together with `nat` divide it evenly between the devices, whatever number of connections each of them has. The traffic of a VPN is encrypted before it reaches CAKE, so it counts as a single connection.

Android adds a *clsact* queueing discipline to an interface when it joins a network, and the kernel takes this as the signal to set up CAKE on Wi-Fi and mobile data interfaces. Uploads pass through CAKE on the interface itself, and downloads through a virtual interface whose name starts with `dl-`. This happens again whenever the phone joins a network, so nothing has to be repeated after a restart.

### Kyber

Kyber limits how many requests wait in the storage at once, so that reads are not held up by large writes, and adjusts the limits by the latency that it measures. It needs *blk-mq*, the newer request system of Linux, which the driver of this kernel for UFS storage turns off because it could not save power with it.

Three patches bring the missing parts from later versions of Linux, which are power management for blk-mq, the version of Kyber that works with percentiles, and a safer way to finish requests. A fourth switches the UFS driver over. Storage that does not use blk-mq gets the deadline scheduler in place of CFQ.

### Multi-gen LRU

When memory runs short, the kernel has to choose which pages to drop or to compress. OPPO's kernel keeps an active and an inactive list for this. The [multi-gen LRU](https://docs.kernel.org/admin-guide/mm/multigen_lru.html) sorts pages into several generations by when they were last used, and finds out about their use by reading the page tables, which costs less CPU time.

The code was written for later versions of Linux, and comes from a [port to Linux 4.19](https://github.com/LrkSeraph/xiaomi_pipa_sm8250_kernel) that remains compatible with closed driver modules. Several errors in it were fixed for this kernel, which are listed in the patch.

A separate patch fixes an error of Linux 4.19 with compressed memory. The compressed copy of a page was freed as soon as it had been read once, so a second program that read the same page at that moment could receive zeros instead of its data.

### Flow for the graphics chip

The PowerVR graphics chip is scheduled by its own firmware, which is closed. Programs with the same priority take turns by job, so a program with long jobs receives most of the time. The firmware does interrupt a job for one with a higher priority, and it can report when each job starts and ends.

The driver uses both. It measures how long the jobs of each program run on the chip, and the formulas of flow turn this into a latency criticality and a deadline, as they do for tasks on a CPU. The chip has three priorities to express the result:

- High priority goes to programs that need the chip often, but only briefly. All of them together may take up to 10 ms, so that they do not hold up the interface of the system.
- Low priority goes to programs whose deadline is later than the average of the others.
- Medium priority goes to the rest.

Programs that ask for high or low priority themselves are left alone.

## Building from source

A single script downloads everything it needs and builds the kernel:

```sh
git clone https://github.com/galpt/ultra-kernel-reno5f.git
cd ultra-kernel-reno5f
./build.sh
```

The script works through four steps:

1. It downloads the kernel and the vendor modules that OPPO published, and the Clang compiler that Google published for Android, each at a fixed commit.
2. It applies the [patches](#patches).
3. It configures the kernel with `k79v1_64_defconfig`, in which the patches enable the new parts.
4. It builds the kernel, which is placed in `work/out/arch/arm64/boot/Image.gz`.

Contributions are welcome. A report about hardware should name the exact model it was tested on.

### Patches

Each patch begins with a description of what it changes and where its code comes from.

| Patches | Change | Origin |
|---|---|---|
| `0001` | Flow CPU scheduler | flow-cpusched-reno5f |
| `0002` | Building on current Linux distributions | flow-cpusched-reno5f |
| `0003`–`0005` | Loading the driver modules that are already on the phone | flow-cpusched-reno5f, with a security fix from Linux 4.19.316 |
| `0006` | Graphics driver in the revision that the phone expects | Source that Samsung published for the Galaxy A13, in a [copy on GitHub](https://github.com/physwizz/A137f) |
| `0007` | BBR and fq_codel as defaults | This project |
| `0008` | BBR v3 | [google/bbr](https://github.com/google/bbr/tree/v3) |
| `0009` | Full speed of BBR v3 despite late timers | Linux |
| `0010` | Automatic setup of CAKE | This project |
| `0011` | Deadline scheduler for storage without blk-mq | This project |
| `0012`–`0014` | Power management for blk-mq, newer Kyber, and safer completion of requests | Linux |
| `0015` | blk-mq and Kyber for UFS storage | This project |
| `0016` | Flow for the graphics chip | This project |
| `0017` | Correct data when compressed memory is read twice at once | Linux |
| `0018` | Safer locking while a CPU starts | This project |
| `0019` | Multi-gen LRU | Linux, in a [port to Linux 4.19](https://github.com/LrkSeraph/xiaomi_pipa_sm8250_kernel), with fixes by this project |
| `vendor/0001`, `vendor/0002` | Charging voltage and touch panel, as in OPPO's kernel | flow-cpusched-reno5f |

The patches from flow-cpusched-reno5f are explained in its README, under [Driver modules](https://github.com/galpt/flow-cpusched-reno5f#driver-modules), [Charging and touch panel](https://github.com/galpt/flow-cpusched-reno5f#charging-and-touch-panel), and [Graphics driver](https://github.com/galpt/flow-cpusched-reno5f#graphics-driver).

### Sources

| Repository | Used for |
|---|---|
| [android_kernel_oppo_mt6779](https://github.com/oppo-source/android_kernel_oppo_mt6779) | The kernel |
| [android_kernel_modules_oppo_mt6779](https://github.com/oppo-source/android_kernel_modules_oppo_mt6779) | The vendor files of this system-on-chip |
| [android_kernel_modules_oppo_mt6765](https://github.com/oppo-source/android_kernel_modules_oppo_mt6765) | Vendor files that the release above leaves out |

### Releases

The workflow `.github/workflows/build.yml` runs the same script for every tag that matches `v*`. It attaches the kernel, its `SHA256SUMS`, a `BUILD_INFO.txt` that records the commits, the compiler and the patches, the `.config`, the symbol versions, and the license to a draft release. The draft is only published after a kernel built from the same patches has been booted and confirmed on a real phone.

The workflow also attaches `ultra-kernel-reno5f-source.tar.xz`, which `source-archive.sh` packs. It contains the complete source of the kernel, which is this repository and all files from the three repositories of OPPO, so the kernel can still be built if they are no longer available. Only the compiler is downloaded when `build.sh` runs in it.

## Limitations

- The kernel has only been started on a single phone.
- A connection that is faster than 200 Mbit/s is slowed down to this limit. The option `conservative` counts more bytes for each packet than are sent, so about 85% of the limit is left for data. On a slower one, packets wait outside of the phone, for example in the router, where CAKE cannot sort them.
- BBR v3 slows down when more than about 2% of the packets are lost, so uploads on a poor signal can be slower than with the first version of BBR.
- When a heavy program starts to draw, others can wait for the graphics chip for 0.1–0.2 seconds once, because it only receives low priority from its next job on.
- Android closed slightly more idle apps in the background with the multi-gen LRU than without it. There were too few cases to tell whether this is more than chance.
- The way in which OPPO favours the storage requests of certain apps was mostly written for the older request system, and may have less effect with Kyber.
- The [limitations of flow-cpusched-reno5f](https://github.com/galpt/flow-cpusched-reno5f#limitations) that concern flow, charging and the touch panel apply here as well. Flow lets CPUs run at a higher frequency when idle, which can cost battery life and produce heat.

## See also

- [flow-cpusched-reno5f](https://github.com/galpt/flow-cpusched-reno5f), the CPU scheduler alone for the same phone
- [BBR](https://github.com/google/bbr), the congestion control by Google
- [CAKE](https://www.bufferbloat.net/projects/codel/wiki/Cake/) on the website of the Bufferbloat project
- [Kyber](https://docs.kernel.org/block/kyber-iosched.html) in the Linux kernel documentation
- [Multi-gen LRU](https://docs.kernel.org/admin-guide/mm/multigen_lru.html) in the Linux kernel documentation

## License

ultra-kernel-reno5f patches the Linux kernel, and is therefore available under the same license, the [GNU General Public License, version 2 only](LICENSE). Code from other projects keeps its own copyright notices, and its origin is given in [Patches](#patches).
