# 简账 —— 自用 iPhone 记账 App

零成本、纯本地的记账软件：不登录、不联网、无内购、无订阅。数据全部保存在手机本地，用免费 Apple ID 签名装到自己的 iPhone 上使用。

- 技术栈：Swift 5.9 + SwiftUI + SwiftData + Swift Charts，零第三方依赖
- 最低系统：iOS 17.0
- 工程：`JianZhang.xcodeproj`，一个 target `JianZhang`，Bundle ID `com.self.jianzhang`

## 功能

| 模块 | 内容 |
| --- | --- |
| 流水（首页） | 本月支出/收入/结余概览；按天分组的流水列表；左上搜索（备注/分类）；右上 + 记一笔；点击流水进入编辑；左滑删除 |
| 记一笔 | 支出/收入切换、金额、分类（随类型过滤）、账户、日期、备注；金额大于 0 且已选分类才可保存 |
| 统计 | 可按月切换（不能切到未来月份）；本月支出构成环形图 + 分类占比列表；近 12 个月支出柱状图 |
| 预算 | 本月总预算进度条（剩余/超支提示）；每个支出分类的预算进度；「编辑」里为总额和各分类填预算，留空即取消 |
| 设置 | 分类管理（增/删，图标与颜色可选）、账户管理（增/删，可设初始余额）、导出 CSV、版本与说明 |
| 首次启动 | 自动预置 4 个账户（现金/微信/支付宝/银行卡）、10 个支出分类、4 个收入分类 |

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
├── JianZhang/
│   ├── JianZhangApp.swift          入口：ModelContainer、TabView 四个页签、首次启动预置数据
│   ├── Models.swift                数据模型：Account / Category / LedgerEntry / Budget、TransactionType、seedIfNeeded
│   ├── Support.swift               小工具：日期分组标题、金额格式化、十六进制颜色
│   ├── HomeView.swift              首页流水：月概览、分组列表、搜索、删除、添加入口
│   ├── EntryFormView.swift         记一笔 / 编辑流水表单
│   ├── StatisticsView.swift        统计：分类环形图、近 12 个月柱状图
│   ├── BudgetView.swift            预算：总预算与分类预算进度、预算编辑页
│   ├── SettingsView.swift          设置：分类管理、账户管理、CSV 导出
│   └── Assets.xcassets/            App 图标（橙色渐变 + ¥）与主题色 AccentColor
└── README.md                       本说明
```

## 数据怎么存

- 全部存在手机本地 `Application Support` 下的 SwiftData（SQLite）数据库里。
- 四个模型：`Account`（账户）、`Category`（分类）、`LedgerEntry`（一笔流水）、`Budget`（某个月某分类或总额的预算，`category == nil` 表示总额）。
- 删除分类或账户时，相关流水保留，对应字段置空（显示「未分类」或隐藏账户名）。
- 导出：设置 → 导出数据 → 导出 CSV 文件，可存到「文件」App，带 BOM 头，Excel / Numbers 直接打开不乱码。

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
7. 桌面出现「简账」图标，打开即可使用。

注意：Sideloadly 对免费 Apple ID 会给 App 包名自动加一段后缀。以后重签时保持相同的设置 / 相同的包名并覆盖安装，账目数据会保留；包名变了会变成另一个 App，读到的是空数据。

### 7 天到期后

- **手动**：连回电脑，用 Sideloadly 对同一个 ipa 再点一次 Start，覆盖安装即可（不到 1 分钟），数据不丢。
- **自动（AltStore + AltServer，Windows 可用）**：装好 AltStore 后，电脑开机且和手机同一个 Wi-Fi 时，AltStore 打开时自动续签。好处是不用手动操作，代价是电脑要常开着。
- **设备端自签（SideStore）**：先用 Windows 上的 AltServer 把 SideStore 装进手机，并按引导配好配对文件与 StosVPN；之后装 ipa 和自动续签都在手机上完成，不再需要电脑。设置步骤多一些，胜在彻底脱离电脑。

### 备选途径

- GitHub Actions 不方便时，Codemagic 每月也免费提供 macOS 虚拟机分钟数（注册即可），把本仓库连上去同样能编译出未签名 ipa。
- 如果这台 iPhone 的系统版本正好在 TrollStore 支持范围内，未签名 ipa 可以免签名永久安装；否则按上面步骤走。
- 免费签名同时最多 3 个自签 App；未签名 ipa 要经过签名工具用你的 Apple ID 签一次才能装进手机。

## 尚未验证的部分

这套工程是在 Windows 上生成的文件（本机没有 Xcode 工具链），已通过工程解析校验（对象引用一致、编译设置正确）与源码括号检查，**还没有在 Mac 上用 Xcode 实际编译过**。第一次打开时如果遇到编译报错或警告，把报错内容发出来即可逐条修正。
