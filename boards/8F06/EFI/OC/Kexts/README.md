[English](#english) · [简体中文](#简体中文)

<a id="english"></a>

# Kexts Directory (Intentionally Empty)

This directory is **intentionally kept empty** — no third-party driver binaries are redistributed in Git (see [`LICENSES.md`](../../../../LICENSES.md)):

- `VoodooI2C` (GPL-3.0) and `BlueToolFixup` / `VoodooPS2` / `RealtekRTL8111` (GPL-2.0) require accompanying source or a written offer if redistributed as binaries.
- Keeping this folder empty ensures clean licensing and always pulls fresh official upstream releases.

Use the turnkey GUI installers in [`installer/`](../../../../installer/README.md), or run from the repository root:

```bash
./fetch-kexts.sh
```

---

<a id="简体中文"></a>

# Kexts（故意留空）

此目录**故意留空**，不随仓库分发第三方驱动二进制，原因见 [`LICENSES.md`](../../../../LICENSES.md)：

- `VoodooI2C`（GPL-3.0）与 `BlueToolFixup` / `VoodooPS2` / `RealtekRTL8111`（GPL-2.0）分发二进制必须同时提供源码或书面要约；
- 留空目录可保证许可证合规，并确保始终获取各项目官方最新稳定版。

请直接使用 [`installer/`](../../../../installer/README.md) 图形安装向导，或在仓库根目录运行：

```bash
./fetch-kexts.sh
```
