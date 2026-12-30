# ZTE ZXHN G7615 V1 移动版（CMCC）ZWRT 云编译

基于上游 [fxfall/ZWRT](https://github.com/fxfall/ZWRT) `master` 分支，为 **ZXHN G7615 V1 中国移动版**编译固件。无线、PCIe、WOE、caldata、网络默认配置**完全跟随上游源码**，仅内置插件集与编译日期注入。

## 机型信息

| 项目 | 值 |
|---|---|
| 机型 | ZTE ZXHN G7615 V1（CMCC `vid=155`，兼容 CU `57` / CT `91,105,141` 同平台） |
| Target Profile | `zte_g7615`（`zte / zx279133` subtarget） |
| SoC | ZX279132 四核 Cortex-A53 + 512 MiB DDR + 256 MiB SPI-NAND |
| 分区方案 | **Syzygy `prod-single-104` 双 UBI**（13M 只读校准区 + 12M FIT kernel + 1M bootmeta + 104M rootfs + 125M overlay + 1M BBT） |
| 默认 IP | `192.168.1.1`（源码默认，无自定义网络脚本） |
| 上游状态 | 🔵 测试中（需先刷 Syzygy `M6.19-OPEN` U-Boot） |

## 内置功能

| 功能 | 包名 |
|---|---|
| Wi-Fi 6 + WOE / HW BA Reorder | 上游原生（`kmod-mt7915e` / `kmod-mt7916-firmware` / `wpad-openssl` / `zte-wlan-caldata`） |
| NPU 超频 | `luci-app-zte-oc`（LuCI「系统」菜单可调，默认配置） |
| IPTV | `luci-app-zte-iptv` + `zte-iptv-omcproxy` + `zte-iptv-msd` |
| NPU 智能 SQM | `luci-app-zte-sqm` |
| UPnP | `luci-app-upnp` + `miniupnpd-nftables` |
| Mesh | `luci-app-zte-mesh` |
| FlowProxy | `luci-app-flowproxy` |
| 主题 | `luci-theme-argon` |

## 触发方式

- **每日定时**：北京时间 **08:00**（UTC `0 0 * * *`），自动跟随上游 `master` 最新源码
- **手动触发**：`Actions → Build ZTE G7615 V1 CMCC ZWRT Firmware → Run workflow`
  - `zwrt_ref`：`latest`（默认）/ `pinned`（`6f5733ed`）/ `master`
  - `custom_ref`：任意 commit SHA / 分支 / tag（优先）
  - `version`：留空自动取编译时间 `vYYYYMMDD-HHMM`
  - `changelog`：写入 Release 说明
- ccache 已启用（`CONFIG_DEVEL=y` + `CONFIG_CCACHE=y`，缓存 `build/zwrt/.ccache` 与 `dl`）

每次编译产出带时间戳的 `initramfs.itb`、`squashfs-sysupgrade.bin`、`.manifest`、`VERSION.txt`、`CHANGELOG.txt`、`BASELINE.txt`、`SHA256SUMS`，并发布到 Releases。LuCI 固件页显示编译日期时间。

## 刷机要点

1. **必须先刷 Syzygy `M6.19-OPEN` U-Boot**（`prod-single-104`），否则原厂 `U-Boot 2016.01` 下 `platform.sh` 拒绝直刷 `sysupgrade.bin`。
2. **13 MiB 只读校准区 `0x00000000..0x00d00000` 与尾部 `bbt_reserved @0x0ff00000` 严禁擦写**（CMCC 光校准在 `parameter tags @0x500000`，Wi-Fi 校准在 `wlan @0x700000`）。
3. 内存引导必须 `bootm 0x88000000#conf@132SG`（64-bit FIT），切勿混用其他机型 `initramfs.itb`。
4. 完整步骤（TTL 接线 → 内存引导 → 全盘备份 → 刷 U-Boot → 恢复页刷固件 → 验证/救砖）见 [G7615-V1-移动版-刷机全流程.md](docs/G7615-V1-移动版-刷机全流程.md)。

## 仓库结构

```
.github/workflows/build.yml   编译与 Release 发布
scripts/build-zwrt.sh         拉取上游、注入编译日期、构建与产物收集
zwrt/defconfig                设备 + 内置插件配置
docs/G7615-V1-移动版-刷机全流程.md
```
