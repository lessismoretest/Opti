# Opti

<div align="center">
  <img src="Opti/Assets.xcassets/AppIcon.appiconset/mac1024.png" width="128" height="128" alt="Opti Icon">
  <p><strong>macOS App / 网站快捷启动工具</strong></p>
</div>

Opti 是一款轻量级 macOS 工具，提供应用快捷切换、网站快捷打开和 Option 长按圆环启动。

## 当前功能

- 应用快捷键：`Option + 1-9 / A-Z` 切换应用
- 网站快捷键：`Option + Command + 1-9 / A-Z` 打开网站
- 圆环快捷键：`Option + Command` 显示网站圆环
- 圆环模式：按住 `Option` 呼出圆环界面
- 单击切换上一个应用：可在通用设置中选择 `不启用`、`Option 键` 或 `右侧 Command 键（默认）`

## 实现与验证

全局组合键由 Carbon 注册，添加或移除绑定只更新对应按键。单击和圆环长按共用同一组 AppKit 修饰键事件。圆环保留扇区空位和历史绑定，鼠标移动只在圆环可见时监听，松键同步读取最终位置。

偏好继续使用原来的 UserDefaults 键名。设置合并后只保存改动的字段，网站库变更后再更新索引。图片和收藏绑定的资源占位在网络或文件暂时不可用时仍可显示。

用 Xcode 的 Opti scheme 构建和测试。单元测试覆盖扇区映射、修饰键组合、旧偏好兼容和图标请求；界面测试覆盖设置导航和应用启动。全局按键、全屏和平铺 Space 的集成验收需要桌面会话。
