# OpenWrt for 京东云雅典娜 RE-CS-02

自己编译的 OpenWrt 固件，只给雅典娜 RE-CS-02 用。

## 固件内容

- **源码**：VIKINGYFY/immortalwrt，owrt 分支（NSS 12.5，内核 6.12）
- **目标**：qualcommax/ipq60xx，设备 jdcloud_re-cs-02
- **预装**：OpenClash（vernesong/OpenClash，dev 分支）+ LuCI 中文界面 + Argon 主题
- **SSH/SFTP**：原生支持，Dropbear + openssh-sftp-server，刷完就能 SSH 连、SFTP 传文件
- **其他**：精简版 GENERAL.txt（98 个包：OpenClash + 必需驱动工具 + autoreboot、diskmanager、samba4 + 全部硬件驱动 + 2.5G 网口 PHY 驱动；已去掉 homeproxy、upnp、gecoosac 等）

## 默认值

| 项目 | 值 |
| --- | --- |
| LAN 地址 | 192.168.188.1 |
| 主机名 | root |
| root 密码 | 无（首次登录请设置） |
| WiFi 名称 | Athena |
| WiFi 密码 | 12345678（首次登录后请改掉） |

## 怎么编译

1. 把这个仓库推到你自己的 GitHub 账号下（公开或私有都可以）。
2. 在 GitHub 网页上打开 Actions → ATHENA → Run workflow，点一下就开始编。
3. 编完后去 Releases 里下载名字里带 `factory` 的那个文件（`...-jdcloud_re-cs-02-...-factory.bin`）。
4. 编译时间：第一次约 2–4 小时（GitHub 免费 runner），之后有缓存会快很多。

## 怎么刷机

刷机方式：U-Boot + factory.bin（不是 LuCI 的 sysupgrade）。

1. 先备份现有配置（路由器上现有的 OpenClash 配置、Mihomo 规则、cfst-ddns 配置都要备份出来）。
2. 用 U-Boot 刷入下载的 `factory.bin`。
3. 刷完等路由器重启，用 192.168.188.1 登录，设置 root 密码，配好 OpenClash。

注意：这次换固件是干净刷，配置不要直接恢复，配好后再把备份里需要的部分手动导回来。换固件后，路由器上现有的 OpenClash 配置、Mihomo 规则、cfst-ddns 都要重新配。刷之前先把 `/etc/openclash`、`cfst-ddns` 的配置和 Mihomo 的 yaml 备份出来。

（Releases 里同时会有 `sysupgrade.bin`，那是给 LuCI 里覆盖升级用的，你用 U-Boot 刷机不用它。）

注意：换固件后，路由器上现有的 OpenClash 配置、Mihomo 规则、cfst-ddns 都要重新配。刷之前先把 `/etc/openclash`、`cfst-ddns` 的配置和 Mihomo 的 yaml 备份出来。

## 文件说明

- `.github/workflows/ATHENA.yml`：编译入口，只编 ATHENA 这一个配置。
- `.github/workflows/WRT-CORE.yml`：编译核心（VIKINGYFY 的通用流程，未改）。
- `Config/ATHENA.txt`：只编 RE-CS-02 一个设备。
- `Config/GENERAL.txt`：通用包列表（已加 OpenClash）。
- `Scripts/Packages.sh`：拉取第三方包（含 OpenClash），未改。
- `Scripts/Settings.sh`：设置主题、语言、IP、SSID 等，未改。

## 上游来源

- 编译框架：https://github.com/VIKINGYFY/OpenWRT-CI
- 源码：https://github.com/VIKINGYFY/immortalwrt（owrt 分支）
- OpenClash：https://github.com/vernesong/OpenClash（dev 分支）
