# OrangeFox for Huawei P9 (eva) — GitHub Actions builder

用 GitHub Actions 给华为 P9（代号 `eva`，麒麟 955）编 OrangeFox Recovery。

- 基础：OrangeFox **R10.0**（构建分支 `fox_8.1`，对应 Android 8.1 构建系统）
- Device tree：[`TeamWin/android_device_huawei_eva`](https://github.com/TeamWin/android_device_huawei_eva)（分支 `android-6.0`，自带 **prebuilt kernel**，不需要编内核）
- 产物：`recovery.img` / `OrangeFox-*.img` / `OrangeFox-*.zip`

## 怎么跑

Actions → **Build OrangeFox (Huawei P9 / eva)** → Run workflow。默认参数即可：

| 输入 | 默认 | 说明 |
|---|---|---|
| `fox_branch` | `fox_8.1` | OrangeFox 构建分支 |
| `lunch_target` | `omni_eva-eng` | device tree 里的 product（`omni_eva`） |

跑完在 run 页面的 **Artifacts → OrangeFox-eva** 下载。

## 这套脚本干了什么

1. `easimon/maximize-build-space` 把 runner 的磁盘拼成 ~60 GB（AOSP 8.1 全量同步放不下默认 14 GB）
2. `scripts/setup-env.sh` 装 2017 年代的工具链依赖 + Temurin JDK 8 + python2 兼容层
3. `scripts/sync-sources.sh`
   - `repo init` 用 TWRP 官方 minimal manifest `platform_manifest_twrp_omni` 的 `twrp-8.1` 分支
   - 叠加 `manifests/fox-8.1-local.xml`：把 `build/make` 换成 OrangeFox `fox_8.1` 分支、`bootable/recovery` 换成 OrangeFox `fox_9.0`、加 `vendor/recovery`(`legacy`)
   - clone eva device tree
4. `patches/apply-tree-patches.sh` 适配 2016 年的 device tree（去掉 `RECOVERY_VARIANT`、按需去掉 `gsm.mk`、导出 `FOX_BUILD_DEVICE`）
5. `scripts/build.sh`：`lunch omni_eva-eng && mka adbd recoveryimage`

## 已知风险（先说清楚，省得白刷）

- **device tree 是 2016 年 Android 6.0 的**。如果手机现在跑 EMUI 8（Android 8.0），`/system` 变成 system-as-root、`/data` 是华为自家 FBE 加密，`twrp.fstab` 里的 6.0 时代挂载点可能对不上 → 能编译，但**能不能开机、能不能解密 /data 要真机验证**。
- `recovery/root/system/lib64/` 里是华为 6.0 的原厂库（含 `keystore.hi3650.so` / `teecd`），和 8.1 的 recovery 二进制混用有可能在运行时崩，属于典型需要 logcat 调的坑。
- OrangeFox R10 是 2019 年的版本，跟现在的 R12/R14 界面不一样，这是该机 Android 8 构建系统所限。
