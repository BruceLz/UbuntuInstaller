# Ubuntu GPU 训练机一键安装：CUDA + Miniforge + 镜像加速 + 内核与驱动防自动升级

- **一键部署**：一条命令装好 NVIDIA 驱动、CUDA、Miniforge、SSH 和常用工具，每一步也能单独执行。
- **国内加速**：apt 和 Miniforge 走清华镜像，CUDA 走 NVIDIA 国内源，实测提速约 35 倍。
- **版本稳定**：内核和显卡驱动不参与自动升级，避免驱动突然失效，需要时可手动升级。
- **多机好管**：按 IP 尾号自动命名主机，可选 SSH 免密登录。
- **省心排错**：自动保存安装日志，重启后一键验收，附真机避坑记录。

> 👉 已经装好 Ubuntu？直接看 [3、（可选）通过 SSH 临时执行](#ssh-quick-run)

### 预期结果
执行完成后并重启，目标机器将获得：
- **系统**：Ubuntu LTS（已切换清华 apt 源，内核和显卡驱动已排除出自动升级）
- **显卡驱动**：`nvidia-driver-620-open`（`nvidia-smi` 正常识别显卡）
- **CUDA**：系统级 `cuda-toolkit-12-8`（`nvcc -V` 可用，已配置 `CUDA_HOME` 与 `PATH`）
- **Conda**：Miniforge3（`~/miniforge3`，已 `conda init bash`）
- **远程与网络**：`openssh-server` 已安装并自启动、`ufw`（若开启）已放行 SSH；（可选）SSH 免密登录
- **主机名**：按主网卡 IPv4 尾号自动命名为 `{用户名}-{尾号}`（如 `pth-algo-147`）并同步 `/etc/hosts`
- **基础工具**：`curl`、`wget`、`git`、`vim`、`tmux`、`htop`、`nvtop`、`rsync`、`build-essential`、`pkg-config`、`pciutils`
- **日志与验收**：安装日志 `~/setup_all.log`，验收脚本 `~/check_all.sh`

### 其他可选项配置说明
在运行 `bash setup_all.sh` 时，可通过前缀环境变量按需覆盖默认行为（多个选项可空格拼接）：

| 变量 | 默认值 | 说明 |
|---|---|---|
| `DRIVER_PKG` | `nvidia-driver-620-open` | 显卡驱动包名，默认适用于 RTX 20/30/40/50 系；老显卡（GTX 10 系、V100 等）用 `DRIVER_PKG=""` 自动推荐，或指定 `ubuntu-drivers list` 列出的包名 |
| `INSTALL_CUDA` | `1` | `1` 调用 `setup_cuda.sh` 装系统级 CUDA；设为 `0` 跳过 |
| `CUDA_PKG` | `cuda-toolkit-12-8` | 指定 CUDA Toolkit 版本（如 `CUDA_PKG=cuda-toolkit-12-6`）；仅装 Toolkit 不动驱动；RTX 50 系最低 12.8 |
| `INSTALL_DOCKER` | `0` | 设为 `1` 时调用 `setup_docker.sh` 安装 Docker + NVIDIA Container Toolkit 并加入 `docker` 用户组 |
| `INSTALL_MINIFORGE` | `1` | `1` 调用 `setup_miniforge.sh` 安装 Miniforge3；设为 `0` 跳过 |
| `SET_HOSTNAME` | `1` | `1` 调用 `setup_hostname.sh` 按 IP 尾号改名；设为 `0` 跳过 |
| `NO_AUTO_UPGRADE` | `1` | `1` 调用 `setup_no_auto_upgrade.sh` 将内核和 NVIDIA 驱动排除出自动升级，其他安全更新照常；设为 `0` 不排除（兼容旧变量 `HOLD_KERNEL`） |
| `USE_CN_MIRROR` | `1` | `1` 调用 `setup_mirror.sh` 使用清华 apt 源（Miniforge 也走清华兜底源）；设为 `0` 使用官方源 |
| `LOG_FILE` | `~/setup_all.log` | 安装日志保存路径 |

> 示例：`INSTALL_DOCKER=1 CUDA_PKG=cuda-toolkit-12-6 bash setup_all.sh`  
> `DRIVER_PKG`、`CUDA_PKG`、`LOG_FILE` 对单独执行的子脚本同样有效。`INSTALL_*`、`SET_HOSTNAME` 只控制 `setup_all.sh` 和验收，直接运行子脚本时总会执行。

---

## 1、准备

### 移动硬盘 / U 盘启动盘准备
- **结论**：优先用 **8GB～32GB 普通小 U 盘**（别用多分区移动硬盘或 NVMe 转 USB 硬盘盒）；Rufus 选 **`GPT` + `UEFI (非 CSM)` + 默认 `FAT32`**，写完后在根目录新建 **`UbuntuInstaller`** 文件夹。*（避坑详情见附录 A）*
- Rufus 下载：https://rufus.ie/zh/#download

### 选择 Ubuntu 版本
下载地址：https://mirrors.tuna.tsinghua.edu.cn/ubuntu-releases/ ，进入对应版本目录，选 `ubuntu-*-desktop-amd64.iso`。

**本项目实测版本为 Ubuntu 24.04**（`ubuntu-24.04.4-desktop-amd64.iso`，RTX 3090）。脚本会按所装版本自动匹配 CUDA 源，其他版本未实测：

| 版本 | 可选 CUDA Toolkit | 说明 |
|---|---|---|
| 22.04 LTS | 11.7～13.5 | 可沿用默认配置 |
| 24.04 LTS | 12.5～13.5 | 实测版本，推荐 |
| 26.04 LTS | 13.3～13.5 | 没有 12.8，未指定 `CUDA_PKG` 时自动改用 13.3 |

### 安装包下载（放入 `UbuntuInstaller`）
- **Miniforge3（必放，约 123MB，清华镜像）**：  
  https://mirrors.tuna.tsinghua.edu.cn/github-release/conda-forge/miniforge/LatestRelease/Miniforge3-Linux-x86_64.sh
- **（可选）CUDA Keyring**（放入则跳过在线下载；其他版本把 `ubuntu2404` 换成 `ubuntu2204` 或 `ubuntu2604`）：  
  https://developer.download.nvidia.com/compute/cuda/repos/ubuntu2404/x86_64/cuda-keyring_1.1-1_all.deb
- *显卡驱动无需提前下载，联网走 `apt` 清华源自动安装。*

### 脚本准备（整个目录放入 `UbuntuInstaller`，`.sh` 为 UTF-8 无 BOM + LF 换行符）
- `setup_all.sh`：主入口，按下表顺序执行各步骤并记录日志
- `check_all.sh`：重启后一键验收，安装时会自动复制到 `~/check_all.sh`
- `gen_ssh_key.ps1`：（可选）在 Windows 上生成免密登录用的 `authorized_keys`
- `setup_common.sh`：公共函数，需和其他 `setup_*.sh` 放在同一目录，无需单独执行

以下步骤脚本都可以单独执行：

| 顺序 | 脚本 | 作用 |
|---|---|---|
| 1 | `setup_mirror.sh` | apt 切换为清华镜像 |
| 2 | `setup_tools.sh` | 安装基础工具 |
| 3 | `setup_ssh.sh` | 安装并启动 SSH，UFW 开启时放行 |
| 4 | `setup_ssh_key.sh` | （可选）导入 `authorized_keys`，开启免密登录 |
| 5 | `setup_driver.sh` | 检查 Secure Boot 并安装 NVIDIA 驱动 |
| 6 | `setup_no_auto_upgrade.sh` | 将内核和驱动排除出自动升级 |
| 7 | `setup_miniforge.sh` | 安装 Miniforge3 |
| 8 | `setup_docker.sh` | （可选）安装 Docker + NVIDIA Container Toolkit |
| 9 | `setup_cuda.sh` | 安装 `cuda-toolkit-X-Y`（不动驱动），切 `developer.download.nvidia.cn` 加速源并配置环境变量 |
| 10 | `setup_hostname.sh` | 按 IP 尾号改主机名并同步 `/etc/hosts` |

### （可选）生成 SSH 免密登录公钥
不需要免密登录就跳过这一步。目录里没有 `authorized_keys` 时，`setup_all.sh` 不会配置免密登录，照常用密码登录。

在用来管理训练机的 Windows 电脑上打开 PowerShell，进入 `UbuntuInstaller` 目录执行：
```powershell
powershell -ExecutionPolicy Bypass -File .\gen_ssh_key.ps1
```
- 已有 `~/.ssh/id_ed25519`、`id_ecdsa` 或 `id_rsa` 时直接复用；没有则新建不带口令的 ed25519 密钥。
- 同目录会生成 `authorized_keys`，里面只有公钥，私钥留在 Windows 上。
- （可选）新建密钥时设置口令：末尾加 `-WithPassphrase`。
- （可选）使用自定义密钥：末尾加 `-KeyPath ~\.ssh\密钥名`，连接时需用 `ssh -i ~\.ssh\密钥名 用户名@IP`，或在 `~/.ssh/config` 配置 `IdentityFile`。
- （可选）多台电脑都要免密：在每台电脑上对同一目录运行一次，公钥会追加并自动去重。
- `authorized_keys` 已被 `.gitignore` 忽略。通过 Git 拉取的目录里没有它，需要手动放到 `setup_all.sh` 旁边。

---

## 2、安装

### 启动并选择 `Ubuntu (safe graphics)`
- **结论**：开机按启动菜单键（华硕 `F8`、技嘉/戴尔/联想 `F12`、微星/华擎 `F11`）选带 **`UEFI:`** 的启动盘，进入 GRUB 菜单后**务必手动选中 `Ubuntu (safe graphics)`**（超时不选会默认进普通模式，NVIDIA 显卡容易花屏）。*（原理与 BIOS 异常排查见附录 B）*

### 按需勾选“下一步”进行安装
- 所有机器**统一使用相同的用户名**（如 `pth-algo`），便于后续多机同步环境与管理。
- 选盘分区时**看清容量和型号**，别误格数据盘或安装盘本身。

### 重启进入系统执行脚本
进入桌面后打开终端执行（若启动盘只读，先 `cp -r . ~/setup_bundle && cd ~/setup_bundle`）：
```bash
cd "/media/$USER/UBUNTU 24_0/UbuntuInstaller"   # 卷标以实际为准；26.04 在 /run/media/$USER/ 下
bash setup_all.sh
sudo reboot
```
- （可选）调整安装选项：在命令前加变量，如 `INSTALL_DOCKER=1 bash setup_all.sh`，老显卡用 `DRIVER_PKG="" bash setup_all.sh`。
- （可选）只执行某一步：直接运行对应脚本，如 `bash setup_no_auto_upgrade.sh`、`CUDA_PKG=cuda-toolkit-12-6 bash setup_cuda.sh`。
- 安装出错时查看日志：`less ~/setup_all.log`。

### 重启后验收
```bash
bash ~/check_all.sh
```
- 逐项输出 `[PASS]` / `[WARN]` / `[FAIL]` / `[SKIP]`，有 `[FAIL]` 时退出码为 1。
- （可选）安装时跳过的项目，验收时加同样的变量，如 `INSTALL_CUDA=0 bash ~/check_all.sh`。
- （可选）默认检查 `train` 环境的 PyTorch，换环境用 `CONDA_ENV=环境名 bash ~/check_all.sh`。

### （可选）验证免密登录与分发环境
- 配置过免密登录的，在 Windows 上执行 `ssh 用户名@IP`，应无需输入训练机密码。
- 需要批量分发 PyTorch 环境时，见附录 C。

---

<a id="ssh-quick-run"></a>

## 3、（可选）通过 SSH 临时执行

适用于已经装好 Ubuntu 的机器，无需 U 盘，按需远程执行某个模块。

### 第一步：准备 SSH 和下载工具

在 Ubuntu 机器本地打开终端执行，安装 SSH 服务、`wget`、`curl` 等依赖，并显示本机 IP：

```bash
sudo apt-get update && sudo apt-get install -y openssh-server wget curl ca-certificates tar && sudo systemctl enable --now ssh && { ! command -v ufw >/dev/null || sudo ufw allow ssh; } && ip -4 -br addr
```

然后在自己的电脑上用 `ssh 用户名@IP` 连接。已经能 SSH 登录的机器，直接在 SSH 窗口执行上面的命令即可。

### 第二步：执行子模块

展开需要的模块，点代码块右上角复制，粘贴到 SSH 窗口回车。脚本会下载到临时目录后执行。

<details>
<summary><b>切换 apt 镜像源</b></summary>

把 apt 源切换为清华镜像。

```bash
d=$(mktemp -d) && wget -qO- https://github.com/BruceLz/UbuntuInstaller/archive/refs/heads/main.tar.gz | tar -xz -C "$d" --strip-components=1 && bash "$d/setup_mirror.sh"
```

</details>

<details>
<summary><b>安装基础工具</b></summary>

```bash
d=$(mktemp -d) && wget -qO- https://github.com/BruceLz/UbuntuInstaller/archive/refs/heads/main.tar.gz | tar -xz -C "$d" --strip-components=1 && bash "$d/setup_tools.sh"
```

</details>

<details>
<summary><b>开启 SSH 免密登录</b></summary>

把命令里的 `你的公钥` 换成 Windows 上 `~/.ssh/id_ed25519.pub` 的整行内容。

```bash
d=$(mktemp -d) && wget -qO- https://github.com/BruceLz/UbuntuInstaller/archive/refs/heads/main.tar.gz | tar -xz -C "$d" --strip-components=1 && echo '你的公钥' > "$d/authorized_keys" && bash "$d/setup_ssh_key.sh"
```

</details>

<details>
<summary><b>安装 NVIDIA 驱动</b></summary>

可替换驱动包名，改成 `DRIVER_PKG=""` 为自动推荐。完成后 `sudo reboot`。

```bash
d=$(mktemp -d) && wget -qO- https://github.com/BruceLz/UbuntuInstaller/archive/refs/heads/main.tar.gz | tar -xz -C "$d" --strip-components=1 && DRIVER_PKG=nvidia-driver-620-open bash "$d/setup_driver.sh"
```

</details>

<details>
<summary><b>内核与驱动防自动升级</b></summary>

想恢复自动升级，在 `bash` 前加 `NO_AUTO_UPGRADE=0`。

```bash
d=$(mktemp -d) && wget -qO- https://github.com/BruceLz/UbuntuInstaller/archive/refs/heads/main.tar.gz | tar -xz -C "$d" --strip-components=1 && bash "$d/setup_no_auto_upgrade.sh"
```

</details>

<details>
<summary><b>安装 Miniforge3</b></summary>

在线下载安装包并装到 `~/miniforge3`。

```bash
d=$(mktemp -d) && wget -qO- https://github.com/BruceLz/UbuntuInstaller/archive/refs/heads/main.tar.gz | tar -xz -C "$d" --strip-components=1 && bash "$d/setup_miniforge.sh"
```

</details>

<details>
<summary><b>安装 Docker</b></summary>

同时安装 NVIDIA Container Toolkit。

```bash
d=$(mktemp -d) && wget -qO- https://github.com/BruceLz/UbuntuInstaller/archive/refs/heads/main.tar.gz | tar -xz -C "$d" --strip-components=1 && bash "$d/setup_docker.sh"
```

</details>

<details>
<summary><b>安装 CUDA</b></summary>

可替换 CUDA 版本，Ubuntu 26.04 请改为 `cuda-toolkit-13-3` 或更新。

```bash
d=$(mktemp -d) && wget -qO- https://github.com/BruceLz/UbuntuInstaller/archive/refs/heads/main.tar.gz | tar -xz -C "$d" --strip-components=1 && CUDA_PKG=cuda-toolkit-12-8 bash "$d/setup_cuda.sh"
```

</details>

<details>
<summary><b>修改主机名</b></summary>

按 IP 尾号改为 `{用户名}-{尾号}`。

```bash
d=$(mktemp -d) && wget -qO- https://github.com/BruceLz/UbuntuInstaller/archive/refs/heads/main.tar.gz | tar -xz -C "$d" --strip-components=1 && bash "$d/setup_hostname.sh"
```

</details>

<details>
<summary><b>一键验收</b></summary>

```bash
d=$(mktemp -d) && wget -qO- https://github.com/BruceLz/UbuntuInstaller/archive/refs/heads/main.tar.gz | tar -xz -C "$d" --strip-components=1 && bash "$d/check_all.sh"
```

</details>

<details>
<summary><b>执行全部模块</b></summary>

按默认配置执行全部步骤，完成后 `sudo reboot`。

```bash
d=$(mktemp -d) && wget -qO- https://github.com/BruceLz/UbuntuInstaller/archive/refs/heads/main.tar.gz | tar -xz -C "$d" --strip-components=1 && bash "$d/setup_all.sh"
```

</details>

觉得有用的话，欢迎到 [GitHub 仓库](https://github.com/BruceLz/UbuntuInstaller) 点个 ⭐ Star。

---

## 附录

### 附录 A：启动盘介质与兼容性说明
- **清空风险**：Rufus 会清空目标盘的所有分区（包括勾选“显示 USB 外置硬盘”后选中的多分区移动硬盘）。
- **为什么不建议用 `Realtek RTL9210` 等硬盘盒 + 1TB 盘**：部分主板（实测华硕）对 **`MBR + Large FAT32` + RTL9210 USB 桥接芯片** 兼容性差，会出现 **F8 选中后闪退回 BIOS**，或 **关闭 CSM 后根本看不到启动盘** 的问题。
  - *临时补救*：彻底断电后将 M.2 固态从硬盘盒拆出，直插主板空 M.2 插槽绕开桥接芯片；装系统时防误格该盘，装完后拆回硬盘盒并确认新系统可独立开机。
- **FAT32 单文件 4GB 上限**：打包好的 PyTorch 环境（`train.tar.gz`）若超过 4GB，无法直接拷入启动盘，需走局域网传输或 `split -b 2G` 分卷。
- **Rufus 写入模式弹窗**：选推荐的 **ISO 镜像模式**。

### 附录 B：Safe Graphics 说明与 BIOS 意外情况处理
- **为什么要选 `Ubuntu (safe graphics)`**：安装盘默认使用开源驱动 `nouveau`，对 NVIDIA 显卡（实测 RTX 3090）兼容性不好，容易花屏/黑屏。`safe graphics` 会禁用 `nouveau` 正常进安装界面。
- **标准 BIOS 设置**（设置完按 **`F10` 保存重启**）：
  - **关闭 Secure Boot**（否则 NVIDIA 驱动签名报错）：华硕按 `F7` 进高级模式 → `Boot → Secure Boot → OS Type` 改为 **`Other OS`**；若状态仍为 Active/User，进 `Key Management → Clear Secure Boot Keys`（*注意：旧盘有 BitLocker 加密 Windows 时先确认再清*）。
  - **关闭 Fast Boot**：`Boot → Boot Configuration → Fast Boot` 设为 **`Disabled`**（避免跳过 USB 初始化）。
  - **纯 UEFI 模式**：`Boot → CSM → Launch CSM` 设为 **`Disabled`**。
- **各类异常快速处理**：
  - **BIOS 启动列表看不到盘**：拔掉机箱前置口/扩展坞，直插主板背板原生 **黑色 USB 2.0 口**；确认 `Fast Boot` 已关；若是旧 `MBR` 盘，可临时试一下 `Launch CSM: Enabled`。
  - **选中后闪退回 BIOS**：先核对上面 `OS Type = Other OS` + 清除密钥 + `CSM`；仍闪退多半是固件不认 `Large FAT32` 或 RTL9210 硬盘盒，直接换 **8GB～32GB 小 U 盘（GPT + UEFI）** 最快。
  - **GRUB 菜单没有 `safe graphics` 或仍花屏**：选中安装项按 **`e`**，在 `linux` 行 `quiet splash` 后加 `nomodeset nouveau.modeset=0`，按 `Ctrl + X` 或 `F10` 启动；连 GRUB 本身都花屏则换 **HDMI 线 / 拔副屏 / 临时插核显**。
  - **安装完首次进系统黑屏/花屏**：按 **`Ctrl + Alt + F3`** 切纯文字 TTY 登录后直接跑 `setup_all.sh`，装完驱动重启即恢复正常。

### 附录 C：验收、多机同步与运维速查
- **手动验收**（一键验收用 `bash ~/check_all.sh`）：
  ```bash
  nvidia-smi                         # 确认识别显卡与驱动版本（实测 RTX 3090 24GB / 620.85.02）
  nvcc -V                            # 确认 CUDA 12.8
  hostname                           # 确认已改为如 pth-algo-147 / pth-algo-148
  grep nomodeset /etc/default/grub   # 若有输出，删掉 nomodeset 后 sudo update-grub
  ```
- **SSH 连不上（`Connection refused`）**：Ubuntu Desktop 默认无 SSH 服务端，在本地执行 `bash setup_ssh.sh` 即可；如需手动装：
  ```bash
  sudo apt install -y openssh-server && sudo systemctl enable --now ssh && sudo ufw allow ssh
  ```
- **CUDA `apt` 下载极慢**：官方 `.com` 实测约 360 KB/s，替换为 **`developer.download.nvidia.cn`** 实测约 12.7 MB/s（快 35 倍，`setup_cuda.sh` 已内置自动替换）。
- **手动升级内核和驱动**：训练任务结束后执行 `sudo apt update && sudo apt full-upgrade && sudo reboot`。注意 `apt upgrade` 会连同内核和驱动一起升级。想恢复自动升级，执行 `NO_AUTO_UPGRADE=0 bash setup_no_auto_upgrade.sh`，或删除 `/etc/apt/apt.conf.d/52no-auto-upgrade-gpu`。
- **只装 Toolkit 不动驱动**：永远只装 **`cuda-toolkit-X-Y`**，不要装 `cuda` 元包。
- **查看硬件硬盘**：
  ```bash
  lsblk -d -e 7 -o NAME,SIZE,ROTA,TRAN,MODEL            # 几块盘、多大（ROTA=0 固态，1 机械）
  lsblk -e 7 -o NAME,SIZE,FSTYPE,MOUNTPOINTS,UUID,MODEL # 查分区与 UUID
  df -hT -x tmpfs -x devtmpfs -x squashfs               # 查已挂载空间
  ```
- **多硬盘路径统一 & 固定 IP**：数据盘按 UUID 写入 `/etc/fstab`（`UUID=你的UUID /data ext4 defaults,nofail 0 2`）；路由器做 MAC/IP 静态绑定，保证主机名尾号与 IP 一致。
- **PyTorch 环境打包与分发（一台建、多台用）**：
  - 制作机：`conda create -y -n train python=3.11 && conda activate train`，`pip` 安装对应版本 PyTorch 与 `conda-pack`，验证 `torch.cuda.is_available()` 后执行 `conda-pack -n train -o ~/share/train.tar.gz --ignore-missing-files`，在 `~/share` 起 `python3 -m http.server 8000`。
  - 其他机器：`curl` 拉取后解压到 `~/miniforge3/envs/train`，激活并执行 `conda-unpack`。
