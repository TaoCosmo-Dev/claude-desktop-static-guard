// Clash Verge Rev 全局扩展脚本（Script.js）
// 作用：在任意机场订阅下自动注入固定静态住宅 IP，并将 Claude 生态流量锁死到该出口

function main(config, profileName) {
  // === 1. DNS 防 IPv6 与 Claude 域名安全解析 ===
  if (!config.dns) config.dns = {};
  config.dns.ipv6 = false;
  if (!config.dns["nameserver-policy"]) config.dns["nameserver-policy"] = {};
  const claudeDnsDomains = [
    "+.claude.ai",
    "+.claude.com",
    "+.anthropic.com",
    "+.claudeusercontent.com",
    "+.challenges.cloudflare.com",
  ];
  for (const d of claudeDnsDomains) {
    config.dns["nameserver-policy"][d] = "https://dns.cloudflare.com/dns-query";
  }

  // 防止 STUN 域名绕过 fake-ip
  if (Array.isArray(config.dns["fake-ip-filter"])) {
    config.dns["fake-ip-filter"] = config.dns["fake-ip-filter"].filter(
      (item) => typeof item !== "string" || !item.includes("stun")
    );
  }

  // === 2. 注入固定静态住宅 ISP 落地节点（请填写你自己的信息） ===
  const staticNodeName = "美国静态ISP";
  const dialerGroupName = "Claude前置中转";
  const claudeGroupName = "Claude专属出口";

  if (!Array.isArray(config.proxies)) config.proxies = [];
  if (!Array.isArray(config["proxy-groups"])) config["proxy-groups"] = [];
  if (!Array.isArray(config.rules)) config.rules = [];

  const origProxies = config.proxies
    .filter((p) => p && p.name && p.name !== staticNodeName)
    .map((p) => p.name);

  const mainSelectGroup = config["proxy-groups"].find(
    (g) =>
      g &&
      g.type === "select" &&
      g.name !== dialerGroupName &&
      g.name !== claudeGroupName
  );

  config.proxies = config.proxies.filter((p) => p && p.name !== staticNodeName);
  config.proxies.push({
    name: staticNodeName,
    type: "socks5", // SOCKS5 填 "socks5"，HTTP 代理填 "http"
    server: "YOUR_STATIC_IP", // ← 替换为你的静态住宅 IP
    port: 50101, // ← 替换为你的端口号（纯数字）
    username: "YOUR_USERNAME", // ← 替换为你的用户名
    password: "YOUR_PASSWORD", // ← 替换为你的密码
    udp: false,
    "dialer-proxy": dialerGroupName,
  });

  // 构建「Claude前置中转」组：支持跟随机场主选组、单选任意节点，或选 DIRECT 直连静态 IP
  const dialerProxies = [];
  if (mainSelectGroup && mainSelectGroup.name) {
    dialerProxies.push(mainSelectGroup.name);
  }
  for (const name of origProxies) {
    if (!dialerProxies.includes(name)) dialerProxies.push(name);
  }
  if (!dialerProxies.includes("DIRECT")) {
    dialerProxies.push("DIRECT");
  }

  config["proxy-groups"] = config["proxy-groups"].filter(
    (g) => g && g.name !== claudeGroupName && g.name !== dialerGroupName
  );
  config["proxy-groups"].unshift(
    {
      name: claudeGroupName,
      type: "select",
      proxies: [staticNodeName],
    },
    {
      name: dialerGroupName,
      type: "select",
      proxies: dialerProxies,
    }
  );

  // === 3. 置顶防 STUN/QUIC 泄露规则 + Claude 专属锁死规则 ===
  const topRules = [
    "DOMAIN-KEYWORD,stun,REJECT",
    "AND,((NETWORK,udp),(DST-PORT,3478)),REJECT",
    "AND,((NETWORK,udp),(DST-PORT,19302)),REJECT",
    "AND,((NETWORK,udp),(DST-PORT,443)),REJECT",
    `DOMAIN-SUFFIX,claude.ai,${claudeGroupName}`,
    `DOMAIN-SUFFIX,claude.com,${claudeGroupName}`,
    `DOMAIN-SUFFIX,anthropic.com,${claudeGroupName}`,
    `DOMAIN-SUFFIX,claudeusercontent.com,${claudeGroupName}`,
    `DOMAIN-SUFFIX,statsigapi.net,${claudeGroupName}`,
    `DOMAIN-SUFFIX,statsig.com,${claudeGroupName}`,
    `DOMAIN-SUFFIX,featuregates.org,${claudeGroupName}`,
    `DOMAIN,challenges.cloudflare.com,${claudeGroupName}`,
    `IP-CIDR,160.79.104.0/21,${claudeGroupName},no-resolve`,
  ];

  const topSet = new Set(topRules);
  config.rules = [...topRules, ...config.rules.filter((r) => !topSet.has(r))];

  return config;
}
