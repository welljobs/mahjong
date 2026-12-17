# 黔山牌社 · UE 移动端 3D 麻将开发方案

第一版做横屏原生 App，一名玩家和三个 AI 打完一局贵阳捉鸡。玩家应该能看清自己的十四张牌，选错能收手，出牌能听见落桌声，碰杠时能看懂那张牌从哪里来，结算时能查清谁付了鸡分和豆分。以下工期和手感数值均是原型起点，需在目标手机上实测。

## 1. 先验证开发机与手机

1. 在能够运行 UE 的机器上，用 Epic Games Launcher 安装 UE 5 的稳定版本和目标平台组件，团队锁定同一小版本。新建 **Games → Blank → C++ → Mobile → Scalable** 工程，命名为 `Qianshan`，建议放在 `unreal/Qianshan/`。创建默认关卡 `Table`，设为 Game Default Map，设置横屏。第一版用移动端前向渲染、简单光照和普通静态网格。[Epic 移动工程设置](https://dev.epicgames.com/documentation/en-us/unreal-engine/creating-a-lowoverhead-mobile-project)
2. 先在空关卡放一块桌面和一张牌。点屏幕让牌抬起，打一个 Development 包装到真机，断开开发线后冷启动一次。Android 用所选引擎版本的 Turnkey 配置 SDK、NDK、JDK，打开手机 USB 调试。iOS 配好 Xcode 签名、Bundle ID 和测试设备。记录能成功构建的引擎版本、操作系统、工具链和手机型号。[Android 工具链](https://dev.epicgames.com/documentation/unreal-engine/automated-android-sdk-ndk-and-jdk-setup-in-unreal-engine) · [iOS 真机入门](https://dev.epicgames.com/documentation/unreal-engine/ios-ipados-tvos-quick-start-guide-for-unreal-engine)
3. 当前仓库所在 Mac 为 Intel i7，已有 Xcode，常见安装位置未发现 UE 编辑器。Epic 当前 Mac 要求表列的最低处理器是 M1 或 M2，取决于渲染功能。在这台机器上先验证空工程编译和部署；如果失败，把 UE 构建移到 Apple Silicon Mac，或先在 Windows 做 Android 包。Swift 规则对照可继续在本机运行。[Epic macOS 开发要求](https://dev.epicgames.com/documentation/en-us/unreal-engine/macos-development-requirements-for-unreal-engine)

## 2. 搭出能投到手机上的一桌牌

| UE 资产或代码 | 具体工作 |
| --- | --- |
| `BP_Table` 牌桌蓝图 | 一个固定透视相机，四个座位各有手牌、副露和牌河锚点。先用灰盒排出自己的 14 张牌、对家牌背、桌中心和操作区。在最窄的目标横屏手机上调整镜头，兼顾摸牌间隔、字面大小和刘海安全区。 |
| `SM_Tile` 和牌面材质 | 做一块有厚度、圆角、正反面区分的麻将牌。27 种牌共用网格，用图集和牌面索引选图。第一天用编号贴图验证方向，第二步换正式牌面，用斜光看倒角、柔和的接触阴影表现离桌高度。检查缩小后的一筒、八筒、九筒能否辨认。 |
| `BP_Tile` 可操作牌 | 每张物理牌有独立 ID，同一种八筒的四个副本也各有 ID。逻辑持有牌种、所在区域和座位，蓝图持有网格与动画变换。手牌排序时按 ID 重排，保留摸牌与原手牌之间的空隙。 |
| `PlayerController` 和 `WBP_TableHUD` | 控制器接收触摸，HUD 用 UMG 显示碰、杠、胡、过、报听及打出按钮。按钮先处理自己的触摸。桌面用自定义 `TilePick` 射线通道，仅本人的可选牌用简单盒子响应。HUD 的全屏装饰区域允许触摸穿透。[手指下的射线拾取](https://dev.epicgames.com/documentation/unreal-engine/BlueprintAPI/Game/Player/GetHitResultUnderFingerbyChannel) |

灰盒阶段先测三个构图：起手十四张、同一门连放七八九、两家同时有副露且牌河已满一半。静态的牌按需更新变换；动画期间只更新正在运动的牌。构图和可读性通过后再投入桌布、木纹和环境美术。

## 3. 把一次出牌做完整

先保留现有 Swift 的操作习惯：点一下选牌，再点已选的那张，或点「打出」确认。增加可取消的上推手势。把移动距离换算为该张牌在屏幕上的高度，同一套手势能覆盖手机和平板。[现有触控用例](../swift/UITests/TableInteractionTests.swift)

| 玩家动作 | 输入与反馈 |
| --- | --- |
| 按下或轻点一张牌 | 按下时记录手指、牌 ID、起点和当时的回合版本，立即给按压反馈。首次轻点选中后，牌用约 80 毫秒抬起；点邻牌就切换选择。 |
| 把牌往桌心推 | 牌跟随手指，越过约 0.7 张屏幕牌高时显示确认提示；只有在确认线外松手才提交。拖回线内、被系统打断或切入后台则取消这次拖动。首次调试在桌面显示确认线。 |
| 规则接受出牌 | 由动画曲线把牌送到该座位的下一个牌河位置。先试约 160 毫秒，接触桌布的那一刻触发落桌音和可关闭的轻震，随后停稳。规则层给定终点，曲线负责滑动、微倾和回弹。 |
| 两指、连点、回合变化 | 一次只跟踪一根手指；一次手势最多提交一个动作。牌已不在手中、动作失效或回合版本过期时，清掉预览并按最新状态排牌。界面切回前台时从牌局快照重建。 |

建议由玩家控制器生成一条出牌命令，规则模块确认后返回新的局面和有序事件。桌面动画消费事件序号，同一事件只播一次音效。下面是调用顺序示意，类型名是拟建接口。

```text
玩家在确认线外松手
  → SubmitDiscard(本地座位, 实体牌ID, 触摸开始时的局面版本)
  → 规则校验轮次、手中是否有牌、报听后的出牌限制
  → 成功：从手牌移到牌河，产生 TileDiscarded 事件和新版本
  → 桌面播放动作；若出现应牌选项，按规则提供的合法项显示按钮
  → 失败：从最新快照恢复牌的位置，本次手势结束
```

碰牌时，动画先从实际出牌者的牌河取走那一张，再与手中两张归到副露区，保留供牌方向。明杠增加第四张，从墙尾补牌。补杠则要等抢杠窗口关闭才呈现最终杠组。项目已有四种单张落桌声以及选牌、摸牌、碰杠与胡牌声，可转 WAV 导入为 Sound Wave，沿用原作者署名。[现有音效及来源](../swift/Sources/BjMJApp/Resources/TableSounds/TableSoundCredits.txt)

## 4. 将贵阳捉鸡规则接进 UE

建议用纯 C++ 管牌局，UE 的 C++ 模块连接输入和画面，用蓝图调镜头、动效、音效和 HUD。给规则模块一个可在桌面单独运行的测试入口。视觉原型先读固定牌局和预期事件，规则移植完成后用同一接口换成实时对局。

| 顺序 | 迁移内容 | 现有依据 |
| --- | --- | --- |
| 1 | 建立牌墙、座位、动作和局面。27 种牌各四张；庄家 14 张，其余各 13 张。记录普通摸牌的墙头、杠补的墙尾，以及摸到的具体牌。 | [牌墙](../swift/Sources/BjMJGame/Wall.swift) · [对局状态](../swift/Sources/BjMJGame/GameTypes.swift) |
| 2 | 移植摸打、应牌窗口和规则开关。贵阳玩法禁吃；碰、杠、胡、过的可选项由规则返回。支持报听锁牌、过胡限制、一炮多响逐家选择，以及补杠待抢。 | [对局引擎](../swift/Sources/BjMJGame/GameEngine.swift) · [引擎测试](../swift/Tests/BjMJCoreTests/GameEngineTests.swift) |
| 3 | 移植判胡、听牌、番型和鸡豆结算，保留每笔支付的付款人与收款人。通用 C++ 算法只接入已经与贵阳测试对齐的部分。优先打包 Swift 贵阳版实际使用的查表资源（现有目录约 3.5 MiB），通过 UE 虚拟文件系统或烘焙资产读取，验证真机能加载。 | [贵阳规则核心](../swift/Sources/BjMJCore) · [查表格式](../swift/Sources/BjMJCore/TableStore.swift) · [通用 C++](../cpp/README.md) |
| 4 | 参照已有地方规则策略接入三个 AI。AI 和玩家走同一套合法动作及提交入口。轮到真人选碰、杠、胡或过时暂停推进。按座位生成可见快照，只给玩家显示自己的手牌、他家手牌张数和公开牌。 | [AI 策略](../swift/Sources/BjMJGame/RulePolicy.swift) · [自动对局](../swift/Sources/BjMJGame/AutoPlay.swift) |

**测试数据先于移植。** 从 Swift 导出测试用的完整有序牌墙、庄位、规则选项、各步输入和期望结果。相同种子在 Swift 和 C++ 的洗牌实现中可能得到不同排列。用同一份显式牌墙驱动两边，逐步比较当前座位、合法动作、牌河、副露、剩余牌和最终各家净分。测试用全量牌墙仅供回放工具使用。

**第一段可交付的演示用「八筒三选一」。** 采用现有 UI 场景 `claimEightDots`：真人手里有三张八筒，对家庄家打第四张。让同一位体验者重置场景，分别点三个选项。[场景入口](../swift/Sources/BjMJApp/GameViewModel.swift) · [UI 验收用例](../swift/UITests/TableInteractionTests.swift)

| 选择 | 现场应看到的结果 |
| --- | --- |
| 碰 | 对家河里的八筒移入三张副露，自己手里留一张八筒，余墙 55 张，轮到自己打。 |
| 杠 | 四张八筒合成明杠，向对家记一笔明豆，从墙尾补一张，余墙 54 张。 |
| 过 | 八筒留在对家牌河，手中三张保持，轮到对家的下一家从墙头摸牌。 |

计分另用仓库现有组合牌局验收。同一牌墙和动作，开启鸡分时四家净分依次为 `[-9, -13, +26, -4]`，关闭鸡分后为 `[-5, -5, +10, 0]`。在 UI 上点开赢家明细，应能还原出每一笔是谁支付的。[结算断言](../swift/Tests/BjMJCoreTests/CombinedSettlementTests.swift)

## 5. 里程碑与真机验收

以下按一名熟悉 UE/C++ 的主程、有现成规则样例、先用占位美术估算。真机和工具链就绪后开始计开发工时。

| 阶段 | 参考工时 | 交付给体验者的东西 |
| --- | --- | --- |
| 建工程与部署 | 1–2 个工作日 | 可在目标手机冷启动的包。触摸桌面上的牌能收到反馈。 |
| 手感样机 | 3–5 个工作日 | 十四张手牌可选、可推、可撤销。可反复重置「八筒三选一」并体验三种反馈。 |
| 完整单机局 | 2–3 周 | 一人对三个 AI，从发牌打到胡牌或荒庄，能查看四家结算并开下一局；重点固定牌局逐步对齐 Swift。 |
| 真机打磨 | 1–2 周 | Android 和 iPhone 各一台完成长局测试，收敛误触、牌面清晰度、冷启动与帧时间。 |

- **误触。** 在两种屏幕尺寸各做 50 次相邻手牌操作，包含两张相同牌、上推后拖回和连续快点。记录误弃、漏选及重复提交次数，以误弃和重复提交均为 0 作为首轮目标。
- **性能。** 先以中端手机低档 30 FPS 为目标，连续实机打 20 分钟。记录起始和末段的 P95 帧时间（目标约 34 毫秒以内）、内存峰值、冷启动至第一张可操作牌的耗时。看碰杠和一炮多响时的慢帧，用 `stat unit` 或 Unreal Insights 区分游戏线程与 GPU，再决定是否合批静态牌河、减少阴影或缩小纹理。[Epic 移动端性能分析](https://dev.epicgames.com/documentation/unreal-engine/optimization-and-development-best-practices-for-mobile-projects-in-unreal-engine)
- **规则。** 对拍八筒三分支、报听后只打新摸牌、抢杠后保留原碰且无转弯豆、一炮多响中有人选择过、荒庄查叫和两组净分。可在仓库根目录运行下方命令取得 Swift 基线。

```sh
swift test --package-path swift --filter '(GameEngineTests|CombinedSettlementTests)'
```

单机真机验收后再排好友房。届时把洗牌、摸牌、动作裁决和结算放在服务端，客户端复用同一组动作、各座位可见快照和表现事件。现有 Lua HTTP 服务采用进程内单局、真人固定座位 0 的模型；多人版需要按房间保存局面、给每个座位单独下发手牌，并支持重连后按版本恢复。[现有服务接口](../server/API.md)
