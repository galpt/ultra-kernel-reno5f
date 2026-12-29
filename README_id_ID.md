# ultra-kernel-reno5f

| [English](README.md) | **Bahasa Indonesia** | [简体中文](README_zh_CN.md) |
|---|---|---|

**ultra-kernel-reno5f** adalah kumpulan *patch* untuk kernel satu ponsel, yaitu OPPO Reno5 F (CPH2217), yang bertujuan menjaga ponsel tetap responsif saat beban tinggi. Proyek ini didasarkan pada [flow-cpusched-reno5f](https://github.com/galpt/flow-cpusched-reno5f), yang mengubah penjadwal CPU, dan juga mengubah cara kernel Linux 4.19.191 ponsel ini membagi jaringan, penyimpanan, dan cip grafis, serta caranya membebaskan memori.

| Bagian | Kernel OPPO | Kernel ini |
|---|---|---|
| Penjadwal CPU | CFS yang diperluas oleh MediaTek dan OPPO | flow, port dari [scx_flow](https://github.com/galpt/scx_flow_new/tree/archive/5.3.19) 5.3.19 |
| Kontrol kongesti TCP | BIC | BBR v3 |
| Antrean jaringan | Antrean biasa | CAKE, dibatasi 200 Mbit/s untuk setiap arah |
| Penyimpanan | CFQ | Kyber |
| Memori | Dua daftar halaman, aktif dan tidak aktif | Multi-gen LRU |
| Cip grafis | Program bergiliran per pekerjaan | flow, dengan rumus yang sama seperti untuk CPU |

Semuanya dikompilasi langsung ke dalam kernel dan sudah aktif sejak ponsel dinyalakan, tanpa program yang perlu dimuat dan tanpa layanan yang perlu dijalankan.

> [!NOTE]
> Kernel ini berjalan pada **satu ponsel**, dan bentuknya yang sekarang pertama kali dijalankan pada 29 Desember 2026. Hal-hal yang telah diuji dijelaskan dalam [Verifikasi](#verifikasi). Proses build menghasilkan image kernel saja, bukan berkas yang dapat di-*flash*, dan tidak ada bagian dari dokumen ini yang boleh dianggap sebagai petunjuk untuk melakukan *flash* pada ponsel.

## Daftar isi

- [Perbandingan dengan kernel OPPO](#perbandingan-dengan-kernel-oppo)
  - [Jaringan](#jaringan)
  - [Penyimpanan](#penyimpanan)
  - [Memori](#memori)
  - [Grafis](#grafis)
- [Perangkat keras](#perangkat-keras)
  - [Verifikasi](#verifikasi)
- [Pemasangan](#pemasangan)
- [Penggunaan](#penggunaan)
- [Rancangan](#rancangan)
  - [Penjadwal CPU](#penjadwal-cpu)
  - [BBR v3](#bbr-v3)
  - [CAKE](#cake)
  - [Kyber](#kyber)
  - [Multi-gen LRU](#multi-gen-lru)
  - [Flow untuk cip grafis](#flow-untuk-cip-grafis)
- [Membangun dari kode sumber](#membangun-dari-kode-sumber)
  - [Patch](#patch)
  - [Sumber](#sumber)
  - [Rilis](#rilis)
- [Keterbatasan](#keterbatasan)
- [Lihat pula](#lihat-pula)
- [Lisensi](#lisensi)

## Perbandingan dengan kernel OPPO

Kecuali jika disebutkan lain, angka-angka dalam bagian ini diukur pada ponsel ketika setiap bagian ditambahkan. Kernel pembandingnya sudah memiliki penjadwal flow, dan menangani bagian yang diukur seperti kernel OPPO. Pengujian penyimpanan dijalankan satu kali untuk setiap kernel, dan pengujian grafis satu kali sebelumnya serta tiga kali dengan kernel ini, sehingga perbedaan kecil tidak banyak berarti. Penjadwal CPU dibandingkan dalam [README flow-cpusched-reno5f](https://github.com/galpt/flow-cpusched-reno5f/blob/main/README_id_ID.md#perbandingan-dengan-penjadwal-cpu-bawaan).

### Jaringan

Ponsel mengirim empat unggahan sekaligus ke sebuah komputer melalui Wi-Fi, sementara penundaan paket-paket kecil diukur.

| | Sebelumnya | Kernel ini |
|---|---|---|
| Median penundaan, menganggur | 28 ms | 29 ms |
| Median penundaan selama mengunggah | 894–1.034 ms | 37–69 ms |
| Kecepatan unggah | 24–36 Mbit/s | 61–70 Mbit/s |

Kecepatan Wi-Fi berubah-ubah di antara pengukuran, sehingga perbedaan kecepatan tidak dapat dianggap sebagai hasil dari kernel. Data seluler tidak diukur.

### Penyimpanan

Berkas-berkas kecil dibaca dan ditulis ketika sebuah berkas besar sedang ditulis di latar belakang, seperti yang terjadi saat aplikasi dipasang. Rentang nilainya mencakup satu dan empat program yang membaca pada saat yang sama.

| | CFQ | Kyber |
|---|---|---|
| Pembacaan, persentil ke-99 | 33–48 ms | 3–25 ms |
| Pembacaan, terlama | 206–214 ms | 20–42 ms |
| Penulisan sinkron kecil, persentil ke-99 | 184–226 ms | 24 ms |
| Kecepatan penulisan besar | 279–297 MB/s | 300–320 MB/s |

Penjadwal *deadline* yang lebih lama juga diukur dan hasilnya mendekati Kyber, yaitu 16–24 ms, 27–28 ms, 18–21 ms, dan 289–299 MB/s. Ketika penyimpanan menganggur, hampir tidak ada perbedaan di antara ketiganya.

### Memori

Perbandingan ini dilakukan dalam emulator QEMU dengan memori 1,2 GB. Delapan program yang secara keseluruhan memerlukan lebih banyak memori daripada itu dibuka secara bergiliran, sementara sebuah berkas besar dibaca di latar belakang.

| | Dua daftar | Multi-gen LRU |
|---|---|---|
| Waktu sampai program kembali, persentil ke-90 | 644–719 ms | 12–15 ms |
| Berapa kali program harus membebaskan memori sendiri | sekitar 7.000 | sekitar 90 |
| Waktu CPU *thread* kernel yang membebaskan memori | 148–158 s | 65–67 s |

Waktu tunggu terlama sekitar 1,2–1,5 detik pada keduanya. Tanpa berkas di latar belakang, persentil ke-90 adalah 1.745 ms dan 882 ms.

Pada ponsel, 14 aplikasi dibuka secara bergiliran dengan multi-gen LRU dimatikan dan dinyalakan. Semuanya masih terbuka ketika dibuka kembali, dan tidak ada perbedaan kecepatan yang jelas. Karena itu, manfaatnya kemungkinan terbatas pada saat memori hampir habis.

### Grafis

Sebuah program ringan menggambar 60 bingkai per detik berdampingan dengan program yang membuat cip grafis sibuk. Tabel berikut menunjukkan median waktu tunggunya untuk satu bingkai, dan berapa banyak bingkainya yang terlambat.

| Berdampingan dengan | Sebelumnya | Kernel ini |
|---|---|---|
| Beban seperti gim, 12 ms per bingkai | 29 ms, 100% terlambat | 5 ms, 0,6% terlambat |
| Penggambaran sangat berat, 100 ms per bingkai | 169 ms, 95% terlambat | 6 ms, 0–0,6% terlambat |
| Tiga program yang sibuk | 155 ms, 100% terlambat | 5 ms, 0–1,8% terlambat |

Sebuah program dengan bingkai 5 ms dan sebuah program dengan bingkai 50 ms, yang keduanya menggambar tanpa jeda, sebelumnya memperoleh sekitar 10% dan 92% dari cip, dan kini memperoleh sekitar 42% dan 54%. Beban seperti gim turun dari 67 menjadi 58 bingkai per detik ketika berdampingan dengan program ringan, dan itulah harga dari pembagian tersebut.

Pengaruhnya dalam pemakaian sehari-hari kemungkinan lebih kecil. Dalam sebuah rekaman pemakaian seperti itu, Android mengaitkan 22 dari 216 pembaruan layar yang terlewat dengan cip grafis.

## Perangkat keras

*Patch* ini hanya mendukung satu ponsel, yaitu OPPO Reno5 F dengan nomor model CPH2217, yang menggunakan *system-on-chip* MediaTek MT6779 dan dipasarkan sebagai Helio P95. Kode sumber kernelnya adalah yang diterbitkan OPPO untuk ColorOS 13 pada MT6779.

OPPO menjual ponsel lain dengan nama yang hampir sama, dan sebagian di antaranya memakai *system-on-chip* yang sama sekali berbeda. Kernel yang dibuat untuk ponsel yang salah dapat membuat ponsel tidak bisa menyala dengan normal.

### Verifikasi

Hal-hal berikut diperiksa pada komputer, sebagian besar dalam emulator QEMU dengan kernel yang dibangun dari kode sumber yang sama.

- BBR v3 melewati semua fasenya, dan CAKE selalu dipasang kembali dengan benar selama 300 perubahan jaringan di bawah beban, dengan kebijakan keamanan ponsel diberlakukan.
- Berkas pada penyimpanan UFS tiruan terbaca kembali dengan benar ketika penyimpanan itu tidur, ditangguhkan, dan diatur ulang, serta ketika penjadwal I/O diganti.
- Pemeriksa penguncian (*lock*) milik kernel tidak menemukan masalah dalam kode jaringan, penyimpanan, dan memori yang baru.
- Program-program yang secara keseluruhan memerlukan lebih banyak memori daripada yang tersedia menemukan datanya tidak berubah setelah dikompresi dan dibaca kembali, sementara multi-gen LRU dimatikan dan dinyalakan.
- Kode yang menjadwalkan cip grafis dijalankan terhadap simulasi cip tersebut, karena emulator tidak memilikinya.
- Ke-12 modul driver dalam firmware OPPO `CPH2217_11_F.72`, termasuk modul untuk Wi-Fi, Bluetooth, GPS, dan radio FM, mengharapkan versi simbol yang sama dengan yang dimiliki kernel.

Kernel tersebut kemudian dijalankan pada sebuah CPH2217 dengan build `CPH2217_11_F.72`, dan hal-hal berikut diperiksa pada ponsel.

- Android menyala sepenuhnya, flow dan BBR aktif, dan CAKE aktif pada Wi-Fi serta data seluler.
- Wi-Fi berfungsi, kedua kartu SIM terdaftar pada LTE, dan modul driver yang dimuat sama dengan yang dimuat pada kernel OPPO.
- Dengan Kyber, 16 berkas berukuran 32 MB ditulis dan dibaca kembali dari penyimpanan tanpa kesalahan.
- Multi-gen LRU dimatikan dan dinyalakan ketika aplikasi-aplikasi dibuka.
- Cip grafis melaporkan awal dan akhir setiap pekerjaan, dan tidak ada laporan yang hilang.
- Gim dan video berjalan tanpa *crash* atau suara yang tersendat.
- Tidak ada *crash* dan tidak ada kesalahan penyimpanan atau cip grafis yang tercatat.

Daya tahan baterai, suhu dalam waktu yang lebih lama, dan kestabilan selama berhari-hari belum diuji. Fungsi lain pada ponsel telah diuji dengan flow-cpusched-reno5f, seperti tercantum dalam [README-nya](https://github.com/galpt/flow-cpusched-reno5f/blob/main/README_id_ID.md#verifikasi), dan tidak semuanya diuji lagi dengan kernel ini.

## Pemasangan

Tidak ada berkas yang dapat dipasang secara langsung. Sebuah rilis berisi `Image.gz`, yaitu kernel terkompresi saja. Ponsel menjalankan *boot image* lengkap, yang juga memuat ramdisk dan *device tree*, dan hanya menerima *boot image* yang telah diubah setelah bootloader-nya dibuka. Pembukaan bootloader menghapus semua data pada ponsel, sedangkan penggantian kernel setelahnya tidak. Ponsel dalam [Verifikasi](#verifikasi) menjalankan *boot image* milik OPPO dari build yang sama, dengan hanya kernelnya yang diganti.

Setelah kernel ini terpasang, pembaruan firmware ponsel, yaitu ColorOS, sebaiknya dihindari. Pembaruan dapat mengganti kernel ini dengan kernel asli OPPO, sehingga ponsel berjalan tanpa semua perubahan tersebut. Baris pertama `/proc/self/sched_flow` menunjukkan apakah kernel ini masih ada, karena berkas tersebut tidak ada pada kernel OPPO.

## Penggunaan

Kernel ini tidak memerlukan konfigurasi. Status penjadwal CPU dan kontrol kongesti TCP dapat dibaca melalui `adb shell`, tanpa akses root:

```sh
head -n 1 /proc/self/sched_flow
cat /proc/sys/net/ipv4/tcp_congestion_control   # BBR v3 menamai dirinya bbr
```

Android hanya mengizinkan shell root untuk menggunakan pengaturan di bawah ini. Pengaturan tersebut berlaku sampai ponsel dimulai ulang.

| Berkas | Arti |
|---|---|
| `/proc/sys/kernel/sched_flow` | 1 untuk flow, dan 0 untuk penjadwal CPU bawaan |
| `/sys/module/autoshape/parameters/rate_mbit` | Batas CAKE dalam Mbit/s untuk setiap arah, dan 0 untuk tanpa pembatasan. Nilai ini digunakan saat ponsel berikutnya tersambung ke jaringan. |
| `/sys/block/<perangkat>/queue/scheduler` | Penjadwal I/O sebuah perangkat penyimpanan |
| `/sys/kernel/mm/lru_gen/enabled` | 7 untuk multi-gen LRU, dan 0 untuk dua daftar |

Batas CAKE juga dapat ditetapkan pada baris perintah kernel, sebagai `autoshape.rate_mbit`. Penjadwalan cip grafis tidak memiliki pengaturan. Statistik flow dijelaskan dalam [README flow-cpusched-reno5f](https://github.com/galpt/flow-cpusched-reno5f/blob/main/README_id_ID.md#statistik).

Android memiliki pengaturannya sendiri untuk multi-gen LRU, yang berfungsi tanpa akses root dan tetap berlaku setelah ponsel dimulai ulang:

```sh
adb shell device_config put mglru_native lru_gen_config none   # mati
adb shell device_config put mglru_native lru_gen_config all    # nyala
```

## Rancangan

### Penjadwal CPU

Flow memberi skor pada tugas berdasarkan seberapa kritis latensinya, dan lebih dahulu menempatkan pekerjaan yang singkat dan interaktif di inti cepat ponsel. *Patch*-nya sama dengan yang ada dalam flow-cpusched-reno5f, yang README-nya menjelaskan [rancangannya](https://github.com/galpt/flow-cpusched-reno5f/blob/main/README_id_ID.md#rancangan).

### BBR v3

BBR menentukan kecepatan unggahan berdasarkan lebar pita dan waktu pulang pergi yang diukurnya, bukan dengan mengisi antrean sampai ada paket yang hilang. Kodenya berasal dari [cabang v3](https://github.com/google/bbr/tree/v3) milik Google. *Protective load balancing* ditiadakan, karena memerlukan bagian kernel yang lebih baru, hanya berfungsi dengan IPv6, dan secara bawaan tidak aktif.

Sebuah berkas startup pada ponsel memilih BIC, dan karena itulah BIC ditiadakan dari kernel. Percobaan itu kemudian gagal, dan BBR tetap menjadi bawaan. BBR hanya memengaruhi apa yang dikirim ponsel, karena kecepatan unduhan ditentukan oleh pihak lain.

### CAKE

CAKE memisahkan antrean setiap koneksi, mendahulukan koneksi dengan lalu lintas kecil, dan menjaga antrean tetap pendek. CAKE juga memiliki pembatas (*shaper*), yang membatasi lalu lintas pada kecepatan tetap.

Opsinya sama dengan mode router pada [cake-sqm-setup](https://github.com/galpt/cake-sqm-setup), dengan batas 200 Mbit/s:

| Arah | Opsi |
|---|---|
| Unggahan | `internet diffserv4 conservative dual-srchost split-gso nat nowash memlimit 32mb` |
| Unduhan | `ingress internet diffserv4 conservative dual-dsthost split-gso nat nowash memlimit 32mb` |

Dengan `diffserv4`, paket yang ditandai sebagai lalu lintas suara, video, atau latar belakang dipisahkan, dan semua paket lain, seperti paket VPN, diperlakukan sebagai *best effort*. Ketika ponsel membagikan koneksinya sebagai hotspot, `dual-srchost` dan `dual-dsthost` bersama `nat` membaginya secara merata di antara perangkat, berapa pun jumlah koneksi setiap perangkat. Lalu lintas VPN sudah terenkripsi sebelum sampai ke CAKE, sehingga dihitung sebagai satu koneksi.

Android menambahkan *queueing discipline* *clsact* pada sebuah antarmuka ketika antarmuka itu tersambung ke jaringan, dan kernel menganggapnya sebagai tanda untuk memasang CAKE pada antarmuka Wi-Fi dan data seluler. Unggahan melewati CAKE pada antarmuka itu sendiri, dan unduhan melewati antarmuka virtual yang namanya diawali `dl-`. Hal ini terjadi lagi setiap kali ponsel tersambung ke jaringan, sehingga tidak ada yang perlu diulang setelah ponsel dimulai ulang.

### Kyber

Kyber membatasi berapa banyak permintaan yang menunggu di penyimpanan pada saat yang sama, agar pembacaan tidak tertahan oleh penulisan besar, dan menyesuaikan batasnya menurut latensi yang diukurnya. Kyber memerlukan *blk-mq*, yaitu sistem permintaan Linux yang lebih baru, yang dinonaktifkan oleh driver penyimpanan UFS pada kernel ini karena tidak dapat menghemat daya dengannya.

Tiga *patch* membawa bagian yang kurang dari versi Linux yang lebih baru, yaitu manajemen daya untuk blk-mq, versi Kyber yang bekerja dengan persentil, dan cara yang lebih aman untuk menyelesaikan permintaan. *Patch* keempat mengalihkan driver UFS. Penyimpanan yang tidak menggunakan blk-mq memperoleh penjadwal deadline sebagai pengganti CFQ.

### Multi-gen LRU

Ketika memori hampir habis, kernel harus memilih halaman mana yang akan dibuang atau dikompresi. Kernel OPPO menggunakan sebuah daftar aktif dan sebuah daftar tidak aktif untuk hal ini. [Multi-gen LRU](https://docs.kernel.org/admin-guide/mm/multigen_lru.html) mengelompokkan halaman ke dalam beberapa generasi menurut kapan terakhir kali digunakan, dan mengetahui penggunaannya dengan membaca tabel halaman, yang memerlukan lebih sedikit waktu CPU.

Kodenya ditulis untuk versi Linux yang lebih baru, dan berasal dari sebuah [port ke Linux 4.19](https://github.com/LrkSeraph/xiaomi_pipa_sm8250_kernel) yang tetap kompatibel dengan modul driver tertutup. Beberapa kesalahan di dalamnya diperbaiki untuk kernel ini, dan disebutkan dalam *patch*-nya.

Sebuah *patch* terpisah memperbaiki kesalahan Linux 4.19 pada memori terkompresi. Salinan terkompresi sebuah halaman dibebaskan segera setelah dibaca satu kali, sehingga program kedua yang membaca halaman yang sama pada saat itu dapat menerima nol, bukan datanya.

### Flow untuk cip grafis

Cip grafis PowerVR dijadwalkan oleh firmware-nya sendiri, yang bersifat tertutup. Program dengan prioritas yang sama bergiliran per pekerjaan, sehingga program dengan pekerjaan yang panjang memperoleh sebagian besar waktu. Firmware tersebut memang menyela sebuah pekerjaan demi pekerjaan lain dengan prioritas yang lebih tinggi, dan dapat melaporkan kapan setiap pekerjaan dimulai dan berakhir.

Driver ini menggunakan keduanya. Driver mengukur berapa lama pekerjaan setiap program berjalan pada cip, dan rumus-rumus flow mengubahnya menjadi tingkat kekritisan latensi dan tenggat, seperti untuk tugas pada CPU. Cip ini memiliki tiga prioritas untuk menyatakan hasilnya:

- Prioritas tinggi diberikan kepada program yang sering memerlukan cip, tetapi hanya sebentar. Semuanya secara keseluruhan dapat menggunakan hingga 10 ms, agar tidak menahan antarmuka sistem.
- Prioritas rendah diberikan kepada program yang tenggatnya lebih lambat daripada rata-rata program lain.
- Prioritas sedang diberikan kepada sisanya.

Program yang meminta prioritas tinggi atau rendah sendiri tidak diubah.

## Membangun dari kode sumber

Satu skrip mengunduh semua yang dibutuhkannya dan membangun kernel:

```sh
git clone https://github.com/galpt/ultra-kernel-reno5f.git
cd ultra-kernel-reno5f
./build.sh
```

Skrip ini menjalankan empat langkah:

1. Mengunduh kernel dan modul vendor yang diterbitkan OPPO, serta kompilator Clang yang diterbitkan Google untuk Android, masing-masing pada commit yang tetap.
2. Menerapkan [*patch*](#patch).
3. Mengonfigurasi kernel dengan `k79v1_64_defconfig`, tempat *patch* mengaktifkan bagian-bagian yang baru.
4. Membangun kernel, yang ditempatkan di `work/out/arch/arm64/boot/Image.gz`.

Kontribusi sangat diterima. Laporan mengenai perangkat keras sebaiknya menyebutkan model persis yang digunakan dalam pengujian.

### Patch

Setiap *patch* diawali dengan keterangan tentang apa yang diubahnya dan dari mana kodenya berasal.

| *Patch* | Perubahan | Asal |
|---|---|---|
| `0001` | Penjadwal CPU flow | flow-cpusched-reno5f |
| `0002` | Pembangunan pada distribusi Linux masa kini | flow-cpusched-reno5f |
| `0003`–`0005` | Pemuatan modul driver yang sudah ada pada ponsel | flow-cpusched-reno5f, dengan perbaikan keamanan dari Linux 4.19.316 |
| `0006` | Driver grafis dengan revisi yang diharapkan ponsel | Kode sumber yang diterbitkan Samsung untuk Galaxy A13, melalui sebuah [salinan di GitHub](https://github.com/physwizz/A137f) |
| `0007` | BBR dan fq_codel sebagai bawaan | Proyek ini |
| `0008` | BBR v3 | [google/bbr](https://github.com/google/bbr/tree/v3) |
| `0009` | Kecepatan penuh BBR v3 meskipun pewaktu terlambat | Linux |
| `0010` | Pemasangan CAKE secara otomatis | Proyek ini |
| `0011` | Penjadwal deadline untuk penyimpanan tanpa blk-mq | Proyek ini |
| `0012`–`0014` | Manajemen daya untuk blk-mq, Kyber yang lebih baru, dan penyelesaian permintaan yang lebih aman | Linux |
| `0015` | blk-mq dan Kyber untuk penyimpanan UFS | Proyek ini |
| `0016` | Flow untuk cip grafis | Proyek ini |
| `0017` | Data yang benar ketika memori terkompresi dibaca dua kali sekaligus | Linux |
| `0018` | Penguncian yang lebih aman ketika sebuah CPU dinyalakan | Proyek ini |
| `0019` | Multi-gen LRU | Linux, melalui sebuah [port ke Linux 4.19](https://github.com/LrkSeraph/xiaomi_pipa_sm8250_kernel), dengan perbaikan dari proyek ini |
| `vendor/0001`, `vendor/0002` | Tegangan pengisian daya dan panel sentuh, seperti pada kernel OPPO | flow-cpusched-reno5f |

*Patch* dari flow-cpusched-reno5f dijelaskan dalam README-nya, pada bagian [Modul driver](https://github.com/galpt/flow-cpusched-reno5f/blob/main/README_id_ID.md#modul-driver), [Pengisian daya dan panel sentuh](https://github.com/galpt/flow-cpusched-reno5f/blob/main/README_id_ID.md#pengisian-daya-dan-panel-sentuh), dan [Driver grafis](https://github.com/galpt/flow-cpusched-reno5f/blob/main/README_id_ID.md#driver-grafis).

### Sumber

| Repositori | Digunakan untuk |
|---|---|
| [android_kernel_oppo_mt6779](https://github.com/oppo-source/android_kernel_oppo_mt6779) | Kernel |
| [android_kernel_modules_oppo_mt6779](https://github.com/oppo-source/android_kernel_modules_oppo_mt6779) | Berkas vendor untuk *system-on-chip* ini |
| [android_kernel_modules_oppo_mt6765](https://github.com/oppo-source/android_kernel_modules_oppo_mt6765) | Berkas vendor yang tidak disertakan dalam rilis di atas |

### Rilis

Alur kerja `.github/workflows/build.yml` menjalankan skrip yang sama untuk setiap tag yang cocok dengan `v*`. Alur kerja tersebut melampirkan kernel, `SHA256SUMS`-nya, `BUILD_INFO.txt` yang mencatat commit, kompilator, dan *patch*, serta `.config`, versi simbol, dan lisensi ke sebuah rilis draf. Draf itu baru diterbitkan setelah kernel yang dibangun dari *patch* yang sama dijalankan dan dipastikan berfungsi pada ponsel nyata.

Alur kerja tersebut juga melampirkan `ultra-kernel-reno5f-source.tar.xz`, yang dikemas oleh `source-archive.sh`. Arsip ini berisi kode sumber lengkap kernel, yaitu repositori ini dan semua berkas dari ketiga repositori OPPO, sehingga kernel tetap dapat dibangun jika repositori-repositori itu tidak lagi tersedia. Hanya kompilator yang diunduh ketika `build.sh` dijalankan di dalamnya.

## Keterbatasan

- Kernel ini baru dijalankan pada satu ponsel.
- Koneksi yang lebih cepat dari 200 Mbit/s diperlambat hingga batas ini. Opsi `conservative` menghitung lebih banyak bita untuk setiap paket daripada yang dikirim, sehingga sekitar 85% dari batas tersebut tersisa untuk data. Pada koneksi yang lebih lambat, paket menunggu di luar ponsel, misalnya di router, tempat CAKE tidak dapat mengurutkannya.
- BBR v3 melambat ketika lebih dari sekitar 2% paket hilang, sehingga unggahan pada sinyal yang buruk dapat lebih lambat daripada dengan BBR versi pertama.
- Ketika sebuah program berat mulai menggambar, program lain dapat menunggu cip grafis selama 0,1–0,2 detik satu kali, karena program berat itu baru memperoleh prioritas rendah mulai dari pekerjaan berikutnya.
- Android menutup sedikit lebih banyak aplikasi yang menganggur di latar belakang dengan multi-gen LRU daripada tanpanya. Kasusnya terlalu sedikit untuk mengetahui apakah hal ini lebih dari sekadar kebetulan.
- Cara OPPO mengutamakan permintaan penyimpanan dari aplikasi tertentu sebagian besar ditulis untuk sistem permintaan yang lebih lama, dan pengaruhnya mungkin berkurang dengan Kyber.
- [Keterbatasan flow-cpusched-reno5f](https://github.com/galpt/flow-cpusched-reno5f/blob/main/README_id_ID.md#keterbatasan) yang menyangkut flow, pengisian daya, dan panel sentuh juga berlaku di sini. Flow membiarkan CPU berjalan pada frekuensi yang lebih tinggi ketika menganggur, yang dapat mengurangi daya tahan baterai dan menimbulkan panas.

## Lihat pula

- [flow-cpusched-reno5f](https://github.com/galpt/flow-cpusched-reno5f), penjadwal CPU saja untuk ponsel yang sama
- [BBR](https://github.com/google/bbr), kontrol kongesti buatan Google
- [CAKE](https://www.bufferbloat.net/projects/codel/wiki/Cake/) di situs web proyek Bufferbloat
- [Kyber](https://docs.kernel.org/block/kyber-iosched.html) dalam dokumentasi kernel Linux
- [Multi-gen LRU](https://docs.kernel.org/admin-guide/mm/multigen_lru.html) dalam dokumentasi kernel Linux

## Lisensi

ultra-kernel-reno5f merupakan *patch* untuk kernel Linux, dan karena itu tersedia di bawah lisensi yang sama, yaitu [GNU General Public License, hanya versi 2](LICENSE). Kode dari proyek lain tetap memuat pemberitahuan hak ciptanya sendiri, dan asalnya disebutkan dalam [Patch](#patch).
