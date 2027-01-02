# 猪猪简账 —— 自用 iPhone 记账 App

零成本、纯本地的记账软件：不登录、不联网、无内购、无订阅。数据全部保存在手机本地，用免费 Apple ID 签名装到自己的 iPhone 上使用。

- 技术栈：Swift 5.9 + SwiftUI + SwiftData + Swift Charts，零第三方依赖
- 最低系统：iOS 17.0
- 工程：`JianZhang.xcodeproj`，一个 target `JianZhang`，Bundle ID `com.self.jianzhang`，桌面显示名「猪猪简账」（v1.4 起），图标为粉猪存钱罐

## 功能（v1.21）

| 模块 | 内容 |
| --- | --- |
| 账单（首页） | **Apple 玻璃质感**（iOS 26+ 原生 Liquid Glass `.glassEffect`，旧系统自动退回毛玻璃 + 高光描边）、柔光渐变背景、悬浮胶囊底栏；顶部摘要卡（本月支出/预算进度 + **今日可用多彩渐变圆环**，圆环与本月支出同一张卡，环中心显示今日可用金额，旁边显示今天还剩/超支与动态日预算）；右上角 ✨ 打开 AI 对话浮层；常用分类胶囊；**按天分组的玻璃流水卡片，左滑可删除**（也可长按删除）、点击编辑；**底部聊天式输入条固定在底栏上方**：输入一句话回车直接记入流水（多笔一起记；语音/预览在左侧＋菜单与麦克风里）；顶部摘要更紧凑（小字号、小圆环，少占屏幕）；**右上角 ⇅ 打开「导入导出账单」**（导出流水 CSV / 导入微信、支付宝、猪猪简账 CSV）；已移除首页「还可以记」手账入口（手账仍在「我的」里）；多账本切换；**底部胶囊输入条**：左侧＋（完整记一笔 / 拍照识别 / 一句话预览）、中间输入区、右侧麦克风合为一个整体胶囊；点输入区直接弹出「猪猪助手」浮层并自动弹起键盘；**左上角 ☰ 打开侧边栏**：复盘、预算与计划、流水分类、AI 模型配置、设置都在里面；**底部导航只保留「账单」「我的」** |
| 记一笔 | 全屏记账页：支出/收入/转账 分段、5 列分类网格、大号金额、自定义数字键盘（00/小数点/删除/保存）、日期滚轮、账户（转账时选从/到）、备注快捷标签；转账记两条流水并排除统计 |
| 复盘 | 周/月/年切换与前后翻页、预算健康卡（今日预算剩余/接近警戒线/超支）、周/月/年柱状图、带趋势线的收支走势、净流入/流出与环比、分类构成环形图（SectorMark）、本地洞察卡 |
| 预算 / 目标 / 固定支出 | 计划页分三段：预算（月份切换、总预算进度条 + 分类分段彩条、各分类预算、动态日预算 7 列日历、「用近 3 月均值生成」）；目标（储蓄目标卡片、进度、存入/取出可关联账户且不计收支、截止日期、完成标记）；固定支出（每天/周/月/年规则、开关、本地 9:00 通知、点击提醒直接预填记一笔） |
| 资产 | 净资产 / 总资产 / 负债汇总，账户类型（现金/电子钱包/储蓄卡/信用卡/投资/其他），余额随流水与储蓄记录自动计算，新增/编辑/删除账户 |
| 手账 | 待办 / 日记 / 想法 / 心情四类笔记，待办可勾选完成，按类型筛选 |
| 账单导入 | 微信 / 支付宝 CSV 账单导入：自动识别编码（UTF-8 / GB18030）、跳过非收支流水、疑似重复标记、自动猜分类与账户，只在本机解析 |
| 备份与恢复 | 导出 / 导入 JSON 全量备份（账本、账户、分类、流水、预算、目标、储蓄记录、固定支出、手账），按名称合并恢复 |
| AI 对话助手（猪猪） | 首页右上角 ✨ 或「我的 → 猪猪 AI 助手」打开浮层：背景虚化、面板跟随键盘上移、推荐问题胶囊、文字或语音提问、对话气泡、可展开的「AI 思考过程」（先在本机汇总本月/分类/预算等数据再回答）；**优先使用 Apple 智能端侧大模型（Foundation Models，iOS 26+，免费、离线、数据不出手机；需在 设置 → Apple 智能与 Siri 开启）**；设备/地区不支持 Apple 智能时，点标题下的模型状态行（或「我的 → 🧠 AI 模型设置」）接入 OpenAI 兼容的**免费云端大模型**（智谱 GLM-4-Flash、硅基流动免费模型，或通义千问/DeepSeek/自定义），保存后会自动测试连接；两者都不可用或调用失败时自动回退到本地规则问答，回答下方会标注实际使用的引擎；**聊天里直接记账**：在对话框输入「记一笔 奶茶 20」「打车 28 微信」「发工资 8000 进招商卡」这类句子，本地规则解析后直接写入流水并当场回复明细（不依赖大模型）；未说支付方式时支付方式留空不自动选默认账户；**只要带金额、又不是在提问（「奶茶20」「花了20买了奶茶」「吃了碗面 25」等）就直接按记账处理**；记账指令不显示思考过程和确认回复，静默写入并立刻关闭对话回到账单列表，在首页弹出「已记下」提示；只有提问才走 AI 回答问题；「手动记账」按钮直达记一笔 |
| 语音 / 截图记账 | **语音一句话直接记下**：点首页输入条的麦克风，直接说「中午吃饭花了 35」「昨晚打车 28」「发工资 8000 进招商卡」，说完静音约 1.8 秒（或点「说完了，记下」）自动保存，不再弹确认页；自动识别金额、收支、分类、账户、日期（今天/昨晚/前天/上周五/周几），已有账户按名字匹配，没建过的（如「招商卡」）自动新建，没提账户则支付方式留空，没识别出金额时回退到「一句话记账」让你改；相册选图或拍照，Vision OCR 识别后解析并打开记账页确认；所有识别均为本地处理 |
| 快捷指令 | 「快捷指令」App 里可用“打开猪猪简账记一笔”或“记一笔（猪猪简账）”（金额/类型/分类/备注）直接记下一笔，不再弹确认页 |
| 我的 | 统计卡（已记账天数/总流水/账本数）、资产汇总卡、账本切换与管理（新建/改名/换图标颜色/设为默认/删除并迁移数据）、工具入口（资产管理/手账/账单导入/猪猪助手/分类管理/账户管理/导出 CSV/备份与恢复）、关于 |
| 首次启动 | 自动预置默认账本、4 个账户（现金/微信/支付宝/银行卡）、10 个支出分类、4 个收入分类 |
| 图标 | 蓝色渐变底 + 粉猪 + 金币（方案 A「猪猪存钱罐」，设计稿在 `design/app_icon_piggy.png`） |

## 运行步骤（需要一台 Mac + Xcode 15 或更新版本）

1. 把整个 `JianZhang` 文件夹拷到 Mac。
2. 双击 `JianZhang.xcodeproj`，用 Xcode 打开。
3. 左侧选中 `JianZhang` 工程 → target `JianZhang` → **Signing & Capabilities**：
   - 勾选 *Automatically manage signing*；
   - Team 选择你的 Apple ID（没有就点 *Add Account…* 登录免费 Apple ID）；
   - 如果提示 Bundle Identifier 已被占用，把 `com.self.jianzhang` 改成 `com.你的名字拼音.jianzhang` 再试。
4. iPhone 用数据线连上 Mac；在 Xcode 顶部设备栏选中你的 iPhone，点 **Run**（⌘R）。
5. 首次安装到真机后：
   - iPhone 上打开 *设置 → 通用 → VPN 与设备管理*，信任「Apple Development: 你的邮箱」；
   - iOS 16 及以上还需要打开 *设置 → 隐私与安全性 → 开发者模式*（如果还没出现该选项，先连 Mac 运行一次再找）。

## 免费签名的注意事项

- 免费 Apple ID 签名的描述文件 **7 天过期**。过期后点开 App 会提示无法验证；连着 Mac 用 Xcode 重新 Run 一次即可，数据不丢。
- 想省事可用 AltStore / SideStore 走同一 Wi-Fi 自动续签（同样是免费方案）。
- 同一台手机同时最多装 3 个自签 App。
- 免费签名不支持 iCloud、推送、HealthKit 等需要付费账号的能力；本 App 只用本地存储，不受影响。
- 不要轻易删除手机上的 App（删除会连同本地数据一起清掉）。换机或刷机前先在「设置 → 导出数据」导出一份 CSV，或在电脑上备份 iPhone。

## 目录结构

```
JianZhang/
├── .github/workflows/build-ipa.yml GitHub Actions 云端编译脚本（选项一：没有 Mac）
├── JianZhang.xcodeproj/            Xcode 工程文件（project.pbxproj + 工作区）
├── docs/KAPI_STYLE_DESIGN.md       咔皮风格改版设计文档（P0/P1/P2 范围）
├── design/app_icon_piggy.png       方案 A 猪猪存钱罐 App 图标设计稿（1024×1024）
├── JianZhang/
│   ├── JianZhangApp.swift          入口：ModelContainer、AppState、RootView 四页签 + 悬浮底栏 + Toast + 快捷指令/通知接入
│   ├── Models.swift                数据模型：Book / Account / Category / LedgerEntry / Budget / Goal / SavingsRecord / RecurringRule / NoteItem、seedIfNeeded
│   ├── Support.swift               小工具：日期、金额格式化、十六进制颜色、账本匹配、账户余额、固定支出日期计算
│   ├── Theme.swift                 配色、背景渐变、卡片样式、圆角字体
│   ├── Components.swift            分类图标、胶囊分段、进度条、分段彩条、数字键盘、底部胶囊栏、Toast、空状态、账本切换菜单
│   ├── LocalParser.swift           一句话 / OCR 文本的本地解析（金额、类型、分类、账户、多笔拆分）
│   ├── NotificationManager.swift   固定支出本地通知
│   ├── Intents.swift               快捷指令 App Intents
│   ├── HomeView.swift              账单首页：摘要卡、极速输入条（多笔/语音/截图）、常用分类、按天分组流水卡、手账入口
│   ├── RecordView.swift            全屏记一笔：支出/收入/转账、分类网格、数字键盘、日期/账户/备注
│   ├── ReviewView.swift            复盘：预算健康卡、周/月/年图表、趋势、环形图、洞察
│   ├── PlanView.swift              计划：预算 / 目标 / 固定支出 三段
│   ├── GoalView.swift              储蓄目标与存入/取出记录
│   ├── RecurringView.swift         固定支出/收入规则与提醒
│   ├── MyView.swift                我的：统计、资产卡、账本切换/管理/编辑、工具入口、关于
│   ├── AssetsView.swift            资产总览与账户编辑
│   ├── JournalView.swift           手账（待办/日记/想法/心情）
│   ├── ImportView.swift            微信/支付宝 CSV 账单导入
│   ├── BackupView.swift            JSON 全量备份与恢复
│   ├── AssistantView.swift         简账助手（本地规则问答）
│   ├── VoiceRecordView.swift       语音记账（Speech + AVAudioEngine）
│   ├── OCRRecordView.swift         截图/拍照记账（Vision OCR）
│   ├── SettingsView.swift          分类管理（含归档）、账户管理、CSV 导出
│   └── Assets.xcassets/            App 图标（蓝色渐变 + ¥）与主题色 AccentColor
└── README.md                       本说明
```

## 数据怎么存

- 全部存在手机本地 `Application Support` 下的 SwiftData（SQLite）数据库里，不联网、不上传。
- 九个模型：`Book`（账本）、`Account`（账户）、`Category`（分类）、`LedgerEntry`（流水）、`Budget`（预算）、`Goal`（储蓄目标）、`SavingsRecord`（存入/取出记录）、`RecurringRule`（固定支出/收入规则）、`NoteItem`（手账条目）。
- 删除分类或账户时，相关流水保留，对应字段置空（显示「未分类」或隐藏账户名）；分类还支持归档（不再出现在记账选择里，但历史记录照常显示）。
- 转账的两条腿、目标存入/取出都排除在收支统计之外。
- 导出：我的 → 导出数据 → CSV（带 BOM，Excel / Numbers 可直接打开）；备份与恢复 → JSON 全量备份。

## 没有 Mac 时：云端编译 + Windows 端签名安装

原理：编译只需要 macOS 环境，不需要登录 Apple 账号。GitHub Actions 给公开仓库提供免费的 macOS 虚拟机；把编译出的**未签名 ipa** 拿到 Windows 上，用免费 Apple ID 通过 Sideloadly（或 AltStore / SideStore）签名后经 USB 装进 iPhone。全程不花钱。

### 第一步：用 GitHub Actions 编译出未签名 ipa

1. 注册 [github.com](https://github.com) 账号，新建一个 **Public** 仓库（例如 `jianzhang`）。公开仓库的 Actions 分钟数免费；私有仓库每月 2000 分钟额度，但 macOS 按 10 倍扣。
2. 把这个 `JianZhang` 文件夹的内容作为仓库根目录推上去（`.github/workflows/build-ipa.yml`、`JianZhang.xcodeproj`、`JianZhang/`、`README.md` 都在同一层）。网页上「上传已有文件」可以直接拖文件夹；用 `git init` + `git push` 也可以。
3. 仓库页面 → **Actions** → 左侧选「构建未签名 iOS 安装包」→ **Run workflow**。第一次运行约 2–4 分钟。
4. 运行完成后，页面底部 **Artifacts** 下载 `JianZhang-unsigned-ipa`，解压得到 `JianZhang-unsigned.ipa`。

`.github/workflows/build-ipa.yml` 做的事：`xcodebuild` 以 Release 配置、`iphoneos` SDK、`CODE_SIGNING_ALLOWED=NO` 无签名编译 `JianZhang` target；把生成的 `JianZhang.app` 放进 `Payload/` 后打成 ipa，并上传为构建产物。推送到 `main` 分支时会自动构建，也可以手动点 Run。

### 第二步：在 Windows 上签名并安装（Sideloadly，最简单）

1. Windows 上装 Apple 官网版 iTunes（或 Microsoft Store 的「Apple 设备」应用，用于提供 iPhone 驱动），再从 sideloadly.io 下载安装 Sideloadly（免费）。
2. iPhone 用数据线连电脑，手机上点「信任此电脑」。
3. 打开 Sideloadly，把 `JianZhang-unsigned.ipa` 拖进去；顶部设备选你的 iPhone，Apple ID 填你的邮箱，点 **Start**。
4. 按提示输入 Apple ID 密码和双重验证码。等待进度条走完。
5. iPhone 上打开 *设置 → 通用 → VPN 与设备管理*，找到「Apple Development: 你的邮箱」并信任。
6. iOS 16 及以上：打开 *设置 → 隐私与安全性 → 开发者模式*，重启手机。
7. 桌面出现「猪猪简账」图标，打开即可使用。

注意：Sideloadly 对免费 Apple ID 会给 App 包名自动加一段后缀（如 `com.self.jianzhang.MGG25BUK4C`）。在 iOS 27.3 的 iPhone 上实测，这个自动后缀的包名会在安装“验证应用”阶段报 `device error 13.0`；在 Sideloadly 的 **Advanced Options** 里取消勾选 *Use automatic bundle ID*，手动填 `com.hyj.jianzhang`，即可一次装成功。以后重签/更新保持同一个手动包名并覆盖安装，账目数据会保留；包名变了会变成另一个 App，读到的是空数据。

### 7 天到期后

- **手动**：连回电脑，用 Sideloadly 对同一个 ipa 再点一次 Start，覆盖安装即可（不到 1 分钟），数据不丢。
- **自动（AltStore + AltServer，Windows 可用）**：装好 AltStore 后，电脑开机且和手机同一个 Wi-Fi 时，AltStore 打开时自动续签。好处是不用手动操作，代价是电脑要常开着。
- **设备端自签（SideStore）**：先用 Windows 上的 AltServer 把 SideStore 装进手机，并按引导配好配对文件与 StosVPN；之后装 ipa 和自动续签都在手机上完成，不再需要电脑。设置步骤多一些，胜在彻底脱离电脑。

### 备选途径

- GitHub Actions 不方便时，Codemagic 每月也免费提供 macOS 虚拟机分钟数（注册即可），把本仓库连上去同样能编译出未签名 ipa。
- 如果这台 iPhone 的系统版本正好在 TrollStore 支持范围内，未签名 ipa 可以免签名永久安装；否则按上面步骤走。
- 免费签名同时最多 3 个自签 App；未签名 ipa 要经过签名工具用你的 Apple ID 签一次才能装进手机。

## 构建与验证状态

- 本仓库在 Windows 上生成工程文件，由 GitHub Actions（macos-15，Xcode 16.4 / iOS SDK 18.5）实际编译：v1.4（改名猪猪简账 + 粉猪存钱罐图标）构建已成功（run 52106714526），产物 `JianZhang-unsigned.ipa` 约 1.73 MB（1,814,892 字节，SHA256 `A5FC0A428936D4E905C1501F2DE672C243D3728B56F39ACD67E79174F5B322D9`），信息校验通过：显示名 `猪猪简账`，版本 1.4 / build 5，最低 iOS 17.0，三条权限说明均已改为「猪猪简账」；包内编译后的 App 图标与 v1.3 相同（粉猪 + 金币）。此前一次 v1.4 构建（run 52104889388）因 GitHub 托管 runner 排队超时被系统取消（"The job was not acquired by Runner of type hosted even after multiple attempts"），重新推送后构建成功。
- v1.0 曾通过 Sideloadly 手动包名 `com.hyj.jianzhang` 安装到 iPhone（iOS 27.3）并正常运行；v1.1（run 52097616568）、v1.2（run 52101282726）、v1.3（run 52102866729）、v1.4（run 52106714526）均已产出未签名 ipa，待覆盖安装后逐项验证。
- v1.4 的界面与交互尚未在真机上逐项验证，实际安装后有问题按反馈修正。
