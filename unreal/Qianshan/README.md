# 黔山牌社 UE 空工程

该工程用于第一个真机验证：打开任意空关卡后，会自动生成固定相机、占位牌桌和一张占位麻将牌。鼠标点击或触摸这张牌会在原位抬起，再次操作会放回。

## 首次打开

1. 安装 Unreal Engine 5.9 及目标平台组件。
2. 双击 `Qianshan.uproject`。首次打开时同意重新编译模块。
3. 若编辑器要求生成工程文件，在 `.uproject` 上执行 **Generate Xcode Project**，然后重新打开。
4. 创建 **Basic** 关卡，保存为 `/Game/Maps/Table`，按 Play 验证桌面与触摸。
5. 将 `Table` 设置为 Editor Startup Map 和 Game Default Map。
6. 在 Mobile Preview ES3.1 检查构图，再打 Development 包到目标手机。

当前使用引擎自带立方体作为占位模型，所以不需要额外 Content 资源。工程还没有在本机编译，因为当前机器未安装 Unreal Editor。

## 第一轮验收

- 横屏下桌面完整可见。
- 鼠标点击或手机触摸牌后，牌向上抬起。
- 再次点击后回到原位。
- 断开数据线后，Development 包仍能冷启动。
