# Portal2_2009_Beta_OneClick

**Portal 2 2009 Beta**（Corehub 852_0，2009 年 7 月）游戏本体 + Wine/Proton 一键安装包。

`Portal2_2009_Beta_OneClick.zip`（3,024,881,944 字节，约 2.82 GiB）超过 GitHub 单文件
100 MiB 限制，因此拆分为 31 个分卷：前 30 个每个 95 MiB（99,614,720 字节），
最后一个 36,440,344 字节。

## 合并

```bash
cat Portal2_2009_Beta_OneClick.zip.part* > Portal2_2009_Beta_OneClick.zip
```

## 校验

```bash
sha256sum -c Portal2_2009_Beta_OneClick.zip.sha256
```

- SHA-256：`e43cfca63101660726251fe1151a38baca228b07b312cf22177d4ac783580056`
- 大小：3,024,881,944 字节

## 使用

```bash
unzip Portal2_2009_Beta_OneClick.zip
cd Portal2_2009_Beta
bash install.sh          # 一键装依赖（wine/wine32 + 32 位运行库）+ 初始化 + 启动
# 只安装不启动：bash install.sh --no-launch
```

包内内容：

- `852_0/` — 游戏本体（`hl2.exe` 在这里；该 Original build 没有 Portal2.exe）
- `install.sh` — 一键安装脚本（Ubuntu 22.04+ / Debian 12+，x86_64）
- `start_wine.sh` — Linux + Wine 启动脚本
- `start_windows.bat` — Windows / Steam Proton 启动脚本
- `README.md` — 详细说明（含 Proton 步骤、已知限制）

说明：本目录取代之前未上传完整的 `portal_2_852_0/` 分卷（那是未打包的原始 zip）。

## 在 Ubuntu 24.04+ / 25.10（wine 10.0）上安装

这些系统的 apt 把 `libasound2`、`libgnutls30`、`libv4l-0` 改名成了 `*t64`。
本目录的 `install.sh` 是已修好的版本（自动挑 `*t64` 或原名），直接用它覆盖
`Portal2_2009_Beta/install.sh` 后再执行 `bash install.sh` 即可：

```bash
cp install.sh Portal2_2009_Beta/install.sh
```
