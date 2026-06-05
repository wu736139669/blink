# Blink Shell — 完整设计规格

> 设计方向：**极简浅色 (Soft Light Minimal)**  
> 设计原则：少即是多、功能可见、快速可达

---

## 1. 设计系统

### 1.1 色彩系统

```
浅色模式（默认）:
──────────────────────────────────
背景层:
  Page BG:        #F5F2ED   (暖奶油底)
  Card BG:        #FFFFFF   (纯白卡片)
  Terminal BG:    #FAF9F6   (终端区域微暖)

文字层:
  Text Primary:   #1C1C1E   (近黑)
  Text Secondary: #6E6E73   (中灰)
  Text Tertiary:  #AEAEB2   (浅灰，辅助信息)

点缀色:
  Accent:         #3B82F6   (柔和蓝)
  Accent Light:   #EFF6FF   (极淡蓝背景)
  Success:        #34C759   (iOS 绿)
  Warning:        #FF9500   (iOS 橙)
  Danger:         #FF3B30   (iOS 红)

分割线:
  Separator:      #E5E2DC   (微妙暖色分割)
  Hairline:       rgba(0,0,0,0.06)

暗色模式（后续迭代）:
  Page BG:        #1C1C1E
  Card BG:        #2C2C2E
  Text:           #FFFFFF
```

### 1.2 排版

| 用途 | 字体 | 大小 | 字重 |
|------|------|:---:|:---:|
| 大标题 | SF Pro | 34pt | Bold |
| 页面标题 | SF Pro | 28pt | Bold |
| 段落标题 | SF Pro | 20pt | Semibold |
| 正文 | SF Pro | 17pt | Regular |
| 辅助文字 | SF Pro | 13pt | Regular |
| 小标签 | SF Pro | 11pt | Medium |
| 终端文字 | SF Mono | 可调 8-24pt | Regular |

### 1.3 间距系统 (8pt grid)

```
xs:  4pt
sm:  8pt
md:  12pt
lg:  16pt
xl:  20pt
2xl: 24pt
3xl: 32pt
```

### 1.4 圆角

```
Button:   12pt (continuous)
Card:     16pt (continuous)
Chip:     Capsule (全圆)
Input:    12pt (continuous)
Tab icon: 8pt  (squircle)
```

### 1.5 阴影

```
Card Shadow:
  y: 2, blur: 8,  color: rgba(0,0,0,0.04)
  y: 0, blur: 1,  color: rgba(0,0,0,0.06)

Button Shadow:
  y: 1, blur: 4,  color: rgba(0,0,0,0.08)

浮层 Shadow:
  y: 0, blur: 16, color: rgba(0,0,0,0.08)
```

### 1.6 组件规范

**Primary Button**
```
背景: Accent #3B82F6
文字: White, 17pt Semibold
圆角: 12pt continuous
高度: 48pt
Padding: horizontal 24pt
```

**Card**
```
背景: White #FFFFFF
圆角: 16pt continuous
边框: 0.5px Separator
阴影: Card Shadow
Padding: 16pt
```

**Chip / Tag**
```
背景: Accent Light #EFF6FF
文字: Accent #3B82F6, 13pt Medium
圆角: Capsule
高度: 28pt
Padding: horizontal 10pt
```

**Tab Bar**
```
背景: White + 0.5pt top hairline
高度: 49pt (standard) + safeArea
图标: 24pt SF Symbol, filled variant when selected
选中色: Accent #3B82F6
未选中色: Text Tertiary #AEAEB2
```

**Navigation Bar**
```
背景: Page BG (inline with content)
标题: 17pt Semibold, Text Primary
大标题: 34pt Bold (首页)
无底部分割线（内容区滚动时出现）
```

**Host Card**
```
背景: Card BG #FFFFFF
左侧: 40pt 圆形图标 (SF Symbol "server.rack", Accent 背景)
标题: 17pt Semibold, host alias
副标题: 13pt Regular, "user@hostname:port"
右侧: 连接状态指示灯 (绿色/灰色圆点)
右侧: Chevron
Swipe action: 快速连接
```

**Session Tab（终端内标签栏）**
```
背景: rgba(255,255,255,0.92) + blur(10px)
高度: 36pt
Tab 宽度: 自适应
选中 Tab: Accent 文字 + 底部 2pt 指示条
未选中: Text Secondary
关闭按钮: 12pt xmark, 仅 hover 时显示
```

---

## 2. 导航架构

### 2.1 完整导航树

```
App 启动
├── Tab 1: 终端 Terminal
│   ├── 顶部 Session Tab Bar（会话 ≥2 时显示）
│   │   └── 长按: 关闭/重命名
│   ├── 终端区域 (全屏)
│   ├── 底部 BlinkMenu（双击呼出）
│   │   ├── 新建会话
│   │   ├── 关闭当前
│   │   ├── 代码片段
│   │   ├── 布局模式
│   │   └── 锁定布局
│   └── 键盘附件
│       ├── 建议栏 (命令 + 主机 chips)
│       └── 功能键 (Ctrl/Alt/Esc/Tab...)
│
├── Tab 2: 主机 Hosts
│   ├── 搜索栏
│   ├── 最近连接（横向滚动卡片）
│   ├── 全部主机列表
│   │   └── 点击 → 终端 Tab + ssh 连接
│   │   └── 长按 → 编辑/删除
│   ├── 右上角 "+" → 添加主机表单
│   └── 右上角 "导入" → 从 SSH config 导入
│
├── Tab 3: 片段 Snippets
│   ├── 搜索栏
│   ├── 分类标签 (Shell/SSH/Docker/Git/自定义)
│   ├── 片段列表
│   │   └── 点击 → 终端 Tab + 发送片段
│   └── 右上角 "+" → 新建片段
│
└── Tab 4: 设置 Settings
    ├── 订阅状态卡片
    ├── 外观 (主题/字体/字号)
    ├── 连接 (主机/密钥/默认用户)
    ├── 键盘 (快捷键/智能键)
    ├── 高级 (iCloud/Build/通知)
    └── 关于 (版本/帮助/反馈)
```

### 2.2 页面到达方式总结

| 目标 | 路径 |
|------|------|
| 连接主机 | Tab 2 点击主机卡片 / 终端内建议栏点击 / 终端内输入 ssh |
| 新建片段 | Tab 3 → + / 终端选中文字 → 保存为片段 |
| 改主题 | Tab 4 → 外观 / 终端输入 config theme |
| 管理密钥 | Tab 4 → 连接 → 密钥 / 终端输入 config keys |
| 会话切换 | 顶部 Tab Bar / 左右滑动 / Cmd+数字 |
| 新建会话 | BlinkMenu / Cmd+N / 双指轻点 |

---

## 3. 页面规格

### 3.1 终端页面 (Tab 1)

```
┌─────────────────────────────┐
│ [⦁⦁ ○] myserver | 80×24     │ ← Session Tab Bar (会话 ≥2)
│                             │
│                             │
│    $ ssh myserver           │ ← 终端区域 (hterm WKWebView)
│    Connecting...            │    - 背景色跟随终端主题
│    root@myserver:~$        │    - 键盘弹出时自动上移
│                             │
│                             │
├─────────────────────────────┤
│ ⌨ ▼ │ ssh  mosh  config    │ ← 键盘附件（建议栏 + 功能键）
│      │ myserver  dev-api   │
├─────────────────────────────┤
│ [终端]  [主机]  [片段]  [设置] │ ← Tab Bar
└─────────────────────────────┘

状态:
  - 空状态：终端显示 welcome 文字 + 基本命令提示
  - 连接中：状态栏显示 Connecting... spinner
  - 已连接：顶部 Session Tab 显示主机名 + 绿色圆点
  - 断线：红色圆点 + "Reconnect?" 提示
```

### 3.2 主机页面 (Tab 2)

```
┌─────────────────────────────┐
│ 🏠 Hosts          [+] [↓]   │ ← Nav Bar (大标题 + 添加 + 导入按钮)
├─────────────────────────────┤
│ 🔍 搜索主机...              │ ← 搜索栏
├─────────────────────────────┤
│ 最近连接                     │
│ ┌──────┐ ┌──────┐ ┌──────┐ │
│ │prod  │ │stg   │ │dev   │ │ ← 横向滚动最近卡片
│ │🟢    │ │🟢    │ │⚫    │ │    绿色=在线 灰色=离线
│ └──────┘ └──────┘ └──────┘ │
├─────────────────────────────┤
│ 全部主机 (12)                │
│                             │
│ ┌─────────────────────────┐ │
│ │ 🖥  prod-server          │ │ ← 主机卡片
│ │   root@10.0.1.100:22    │ │    点击 → ssh 连接
│ │   上次连接: 2 小时前   🟢│ │    左滑 → 编辑/删除
│ └─────────────────────────┘ │
│ ┌─────────────────────────┐ │
│ │ 🖥  staging              │ │
│ │   admin@stg.example.com │ │
│ │   上次连接: 昨天       🟢│ │
│ └─────────────────────────┘ │
│                             │
├─────────────────────────────┤
│ [终端]  [主机]  [片段]  [设置] │
└─────────────────────────────┘

空状态:
  - 大图标 + "还没有主机"
  - "添加第一台主机" 按钮
  - "从 Mac 导入 SSH config" 按钮
```

### 3.3 片段页面 (Tab 3)

```
┌─────────────────────────────┐
│ 📝 Snippets           [+]   │ ← Nav Bar
├─────────────────────────────┤
│ 🔍 搜索片段...              │ ← 搜索栏
├─────────────────────────────┤
│ [全部] [Shell] [SSH] [Git]  │ ← 分类 Chips
│ [Docker] [K8s]              │
├─────────────────────────────┤
│ ┌─────────────────────────┐ │
│ │ 重启 nginx               │ │ ← 片段卡片
│ │ Shell · 2 天前           │ │    标题 + 分类 + 时间
│ │ sudo systemctl restart..│ │    预览文字 (1 行)
│ └─────────────────────────┘ │
│ ┌─────────────────────────┐ │
│ │ Docker 清理               │ │
│ │ Docker · 1 周前           │ │
│ │ docker system prune -af │ │
│ └─────────────────────────┘ │
│                             │
├─────────────────────────────┤
│ [终端]  [主机]  [片段]  [设置] │
└─────────────────────────────┘
```

### 3.4 设置页面 (Tab 4)

```
┌─────────────────────────────┐
│ ⚙ Settings                 │ ← Nav Bar
├─────────────────────────────┤
│                             │
│ ┌─────────────────────────┐ │
│ │ ⭐ Blink+ Pro           │ │ ← 订阅状态卡片
│ │   已订阅 · 2026.08 到期  │ │    有背景色区分
│ └─────────────────────────┘ │
│                             │
│ 外观                         │
│ ┌─────────────────────────┐ │
│ │ 🎨 主题    One Dark  >  │ │ ← 导航行
│ │ 🔤 字体    SF Mono   >  │ │
│ │ 📐 字号    14pt      >  │ │
│ └─────────────────────────┘ │
│                             │
│ 连接                         │
│ ┌─────────────────────────┐ │
│ │ 🖥 主机     12 个     >  │ │
│ │ 🔑 密钥     5 个      >  │ │
│ │ 👤 默认用户 root     >  │ │
│ └─────────────────────────┘ │
│                             │
│ 键盘 · 高级 · 关于 ...       │
│                             │
├─────────────────────────────┤
│ [终端]  [主机]  [片段]  [设置] │
└─────────────────────────────┘
```

### 3.5 添加/编辑主机

```
┌─────────────────────────────┐
│ ❌ New Host           Save  │ ← Nav Bar
├─────────────────────────────┤
│                             │
│ 别名 *                       │
│ ┌─────────────────────────┐ │
│ │ my-server               │ │ ← TextField
│ └─────────────────────────┘ │
│                             │
│ 地址 *                       │
│ ┌─────────────────────────┐ │
│ │ 10.0.1.100              │ │
│ └─────────────────────────┘ │
│                             │
│ 端口    用户                  │
│ ┌──────┐ ┌───────────────┐ │
│ │ 22   │ │ root          │ │ ← 并排
│ └──────┘ └───────────────┘ │
│                             │
│ 密钥                         │
│ ┌─────────────────────────┐ │
│ │ id_rsa              >   │ │ ← Picker 导航
│ └─────────────────────────┘ │
│                             │
│ ─── 高级选项 ───             │
│                             │
│ 代理 · Mosh · SSH Config     │
│                             │
└─────────────────────────────┘
```

---

## 4. 原型图生成计划

生成 1 张 2×2 复合图（2K），覆盖 4 个核心页面：

| 位置 | 页面 | 内容 |
|------|------|------|
| 左上 | 终端 Tab | 顶部 Session Tab Bar + 终端 + 键盘建议栏 + 底部 Tab |
| 右上 | 主机 Tab | Nav Bar + 搜索 + 最近连接卡片 + 主机列表 + Tab Bar |
| 左下 | 片段 Tab | Nav Bar + 分类 Chips + 片段列表 + Tab Bar |
| 右下 | 设置 Tab | Nav Bar + 订阅卡片 + 设置项列表 + Tab Bar |

尺寸：2K (2560×2560)，9:16 竖屏 × 4 格。
