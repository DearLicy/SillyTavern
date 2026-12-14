# 参与开发

本项目面向 Android 和 iOS。开发环境使用 Flutter 3.35.1 和 Dart 3.9。请勿提交个人密钥、签名材料、聊天记录和真实用户资料。

## 本地验证

在仓库根目录执行以下命令，临时文件统一放在当前项目的 `.tmp` 目录。

```bash
mkdir -p .tmp
export TMPDIR="$PWD/.tmp" TMP="$PWD/.tmp" TEMP="$PWD/.tmp"
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-pub
flutter test --no-pub --reporter expanded
```

模型测试使用模拟 HTTP 客户端，存储测试使用内存实现。新增功能应覆盖应用重启、取消请求与失败重试。界面改动请验证小屏手机、中文长文本、深色主题、系统返回手势和键盘避让。示例数据只用于测试或文档。

## GitHub Actions

APK 和 IPA 由 GitHub Actions 统一构建，不在本地打包。推送 main 后由 CI 先检查格式、静态分析与测试，再分别在 Linux 与 macOS 创建 Android 安装包和 iOS 未签名安装包。只有发布标签或手动发布现有标签时才创建 Release。正式发版前需核对签名连续性、安装与升级、数据导出和设备性能。
