# 第三方组件

SillyTavern APP 是独立开发的 Flutter 手机应用。角色卡、世界书、会话文件和交互方式参考 [SillyTavern](https://github.com/SillyTavern/SillyTavern)。本项目不包含上游服务器或浏览器客户端。上游软件及名称归各自权利人所有。

- [Flutter](https://github.com/flutter/flutter) 和 Dart 提供界面、渲染与运行环境。
- [Forui](https://pub.dev/packages/forui) 提供按钮、输入、头像、开关、提示和底部面板。[Lucide](https://lucide.dev/) 图标通过 forui_assets 提供。
- http、uuid、flutter_markdown 用于网络、标识与消息渲染。
- sqflite、flutter_secure_storage、image_picker、file_selector、share_plus 提供移动端系统集成。

具体版本见 [pubspec.lock](pubspec.lock)。可在应用内「设置与工具 → 关于 SillyTavern APP」查看 Flutter 收集的开源许可。
