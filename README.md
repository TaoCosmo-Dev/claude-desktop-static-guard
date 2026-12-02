# Claude Desktop Static Guard（免 TUN · 零耗电防封方案）

一套面向 **Windows + Claude 桌面端 + Clash Verge Rev** 的轻量防封方案：通过 **「Windows 防火墙出站锁死 + Clash 全局扩展脚本固定美国静态住宅 IP」**，实现：

- **免 TUN（虚拟网卡）**：不开虚拟网卡，不影响国内游戏、网银、内网与日常网速
- **零后台常驻、零耗电**：防火墙规则在 Windows 系统底层生效，无需任何后台轮询脚本
- **不侵入系统**：不改电脑时区（保持北京时间）、不改系统语言与区域格式
- **Fail-Closed 断网保护**：一旦未开 Clash、代理崩溃或节点断线，Claude 桌面端直接断网，绝不裸连国内 IP
- **跨机场订阅通用**：通过 Clash Verge 全局 `Script.js` 自动注入静态 IP 与置顶分流规则，日常看视频/下载照常走高速机场，仅 Claude 流量精准走固定静态住宅 IP

---

## 工作原理

```text
未开 Clash / 代理掉线
  └─► Windows 防火墙拦截 claude.exe 所有非 127.0.0.1 的 IPv4 / IPv6 / UDP 出站
        └─► Claude 彻底断网（杜绝国内 IP 裸连）

开启 Clash（系统代理 + 规则模式）
  ├─► Claude 桌面端 / claude.ai / anthropic.com
  │     └─► 127.0.0.1:7897 ──► Claude专属出口（固定静态住宅 IP）──► Claude前置中转（机场节点或 DIRECT）
  ├─► 其他海外网站（YouTube / Google / GitHub）
  │     └─► 走你的日常机场节点
  └─► 国内网站
        └─► 本地宽带直连
```

---

## 目录结构

| 文件 | 用途 |
|---|---|
| `clash/Script.js` | Clash Verge Rev 全局扩展脚本模板（注入静态 IP 落地 + 链式前置 + Claude 置顶规则 + 防 IPv6/STUN DNS 泄露） |
| `clash/direct-only.yaml` | 极简独立配置文件模板（不依赖机场，仅 Claude 直连静态 IP，其余直连） |
| `windows/enable-claude-firewall.ps1` | 一键添加/刷新 Windows 防火墙锁死规则（自动识别 MSIX 商店版与传统 EXE 版 Claude） |
| `windows/disable-claude-firewall.ps1` | 一键撤销所有防火墙规则，恢复系统默认状态 |
| `windows/verify-claude-guard.ps1` | 启动前只读自检脚本（核对系统代理、防火墙版本匹配与 Claude 连通性） |

---

## 快速上手（3 步）

> ⚠️ **安全提醒**：切勿将你自己的静态 IP 密码或机场订阅链接提交到公开 GitHub 仓库！请先克隆或下载到本地后再填写个人账号密码。

### 第 1 步：准备一个干净的独享静态住宅 IP（Static Residential / ISP）
- 务必选择 **Dedicated（独享）+ Static Residential / ISP（静态住宅）**，认证方式选 **用户名 + 密码**（不要选 IP 白名单），并关闭「自动更换 IP」类选项。
- 避开廉价机房 IP（Datacenter）与动态轮换住宅 IP（Rotating Residential）。
- 买完后建议先在 `ipinfo.io` 或 Claude IP 风险检测页确认：**非机房、非黑名单、归属地为合规地区（如 US）**。

### 第 2 步：在 Clash Verge Rev 中配置全局扩展脚本
1. 打开 **Clash Verge Rev → 订阅 → 全局扩展脚本 (Script) → 编辑文件**；
2. 复制本仓库 `clash/Script.js` 的内容粘贴进去，修改中间的 5 项配置：
   ```javascript
   config.proxies.push({
     name: "美国静态ISP",
     type: "socks5",              // SOCKS5 填 "socks5"，HTTP 填 "http"
     server: "YOUR_STATIC_IP",    // 替换为你的静态 IP
     port: 50101,                 // 替换为你的端口号（纯数字）
     username: "YOUR_USERNAME",   // 替换为你的用户名
     password: "YOUR_PASSWORD",   // 替换为你的密码
     udp: false,
     "dialer-proxy": dialerGroupName,
   });
   ```
3. 保存后回到「订阅」页点击当前订阅右上角的 **`↻` 重载图标**；
4. 切到左侧 **「代理」** 页，确保顶部模式为 **`规则 (Rule)`**，开启 **「系统代理」**（无需开 TUN）：
   - **`Claude专属出口`**：保持选中唯一节点 `美国静态ISP`；
   - **`Claude前置中转`**：选一个不封该端口的机场节点（或选 `DIRECT` 直连静态 IP），点击上方 `美国静态ISP` 测速，出现数字延迟即打通。

*(如果你不使用机场，可直接新建 Local 订阅并填入 `clash/direct-only.yaml`。)*

### 第 3 步：开启 Windows 防火墙出站锁死
右键开始菜单 → 打开 **「终端(管理员)」** 或 **「PowerShell(管理员)」**，运行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File ".\windows\enable-claude-firewall.ps1"
```

---

## 启动前自检与 5 秒验收

1. **运行自检脚本**（普通 PowerShell 即可）：
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File ".\windows\verify-claude-guard.ps1"
   ```
2. **断网拦截测试**：
   - 临时关掉 Clash Verge 的「系统代理」，打开 Claude 桌面端 → 应当**完全连不上网**（证明防火墙已掐死直连）；
   - 重新打开「系统代理」→ Claude 桌面端恢复正常联网。

---

## 常见问题（FAQ）

### 1. 为什么某家机场选为 `Claude前置中转` 后测速显示 `Timeout`？
许多专线机场的服务器端防火墙会屏蔽高位端口（如 `50000+`）。解决方法：
- 换一个不封该端口的机场订阅；
- 或在 `Claude前置中转` 中选择 **`DIRECT`**（直接从本地宽带连向你的静态 IP 服务器，Claude 看到的出口依然是你的静态 IP）；
- 或选择提供低位常规端口（如 4 位端口或 `12323` 等）的静态 ISP 服务商。

### 2. Claude 桌面端自动更新后怎么办？
Microsoft Store（MSIX）版 Claude 每次自动升级都会改变安装目录中的版本号（如 `Claude_18.x.x.x_...`）。
- 平时只要开着 Clash（系统代理 + 规则模式），Claude 依然走静态 IP；
- 为了让「忘开 Clash 断网锁死」保持同步，升级后以管理员身份重新跑一次 `enable-claude-firewall.ps1` 即可自动刷新路径（也可在 Microsoft Store 设置中关闭应用自动更新）。

### 3. 浏览器检测页提示 WebRTC UDP 泄露怎么办？
- **Claude 桌面端不受影响**：Windows 防火墙已拦截 `claude.exe` 的所有外部 UDP；
- **如果同时在 Chrome 网页版用 Claude**：安装 `WebRTC Leak Prevent` 插件并选 `Disable non-proxied UDP`，或在管理员 PowerShell 运行以下官方策略并重启 Chrome：
  ```powershell
  New-Item -Path "HKLM:\SOFTWARE\Policies\Google\Chrome" -Force | Out-Null
  Set-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Google\Chrome" -Name "WebRtcIPHandling" -Value "disable_non_proxied_udp"
  ```

### 4. 如何一键撤销所有防火墙规则？
在管理员 PowerShell 中运行：
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File ".\windows\disable-claude-firewall.ps1"
```

---

## License

MIT
