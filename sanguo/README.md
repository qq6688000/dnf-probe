# 明珠三国 外挂注入 dylib

目标游戏：明珠三国 `com.pip.sanguocn`（iOS，j2objc 移植 Java MMO）

## 功能
- **倍攻**：攻击命中伤害 ×5（表现层）
- **秒杀**：攻击命中伤害 9999999（表现层）
- **无敌**：被击伤害归零（表现层）
- **加速**：帧循环/移动加速 ×2

带悬浮球开关（拖动移动，点击展开 4 个开关）。

## 逆向要点
游戏为 Google j2objc 把 Java 逻辑编译为 iOS 原生，全部战斗逻辑走
VM 命令系统 `sendCommand(int cmd, IOSIntArray args)`：

| cmd | 含义 | args 布局 |
|-----|------|-----------|
| 0x274C | 攻击命中(recvAttack) | [flag, targetId, 伤害, ...] |
| 0x2756 | 我被攻击(recvAttacked) | [flag, attackerId, 伤害, ...] |

hook 点：`-[ComPipSanguoGameSprite/World/Panel sendCommandWithInt:withId:]`
加速：hook `-[ComPipSanguoGameMain calculateAverageMillsWithInt:]` + 写静态帧字段。

## 编译（macOS）
```sh
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
clang -target arm64-apple-ios14.0 -isysroot "$SDK" -fobjc-arc -fPIC -O2 -c cheat.m -o cheat.o
ld -dylib -arch arm64 -platform_version ios 14.0 14.0 -syslibroot "$SDK" \
   -F "$SDK/System/Library/Frameworks" cheat.o \
   -framework UIKit -framework Foundation -framework CoreGraphics \
   -o sanguo_cheat.dylib
ldid -S sanguo_cheat.dylib
```

## 注入
用 TrollStore / 巨魔把 `sanguo_cheat.dylib` 注入到 App 的
`Frameworks/` 并修改主二进制 `SanguoCN` 插入 `LC_LOAD_DYLIB`
（`@executable_path/Frameworks/sanguo_cheat.dylib`）。

## 诚实说明
该游戏为**服务端权威** MMO：真实伤害由服务端计算并下发。客户端 hook
只能作用于**表现层**（本地 hp 显示、伤害飘字、攻击动画），服务端仍按
真实值结算。加速（帧循环/移动速度）为客户端本地，效果真实。
