# V2.3.2 验收记录

验收日期：2026-11-28

## 静态与测试

```text
flutter analyze
No issues found

flutter test
253 tests passed

flutter build web --release --base-href /SillyTavern/
Built build/web

git diff --check
passed
```

## 群聊分支验收

- 单聊分支原有行为保持不变；
- 群聊可以从任意消息创建分支；
- 分支保留全部参与者；
- 每个参与者都有独立的 `participantRelationshipIds` 映射；
- 分支复制的参与者记忆指向新关系和已复制的消息；
- 分支上下文同时读取各参与者关系下的记忆；
- 删除仍被群聊使用的角色时，会清理群聊、分支关系与相关记忆；
- 旧群聊没有映射时继续使用当前人设关系回退。

## 浏览器验收

完整 `bash tool/qa/run-browser-checks.sh` 会在 CI 中重新执行兼容性、Quick Replies、角色卡字段、供应商与多模态流程，确保此次聊天数据模型变更没有破坏移动端 Web 交互。

## 已知环境限制

- 群聊分支的真机软键盘、长列表滚动与 Android/iOS 后台生命周期仍需设备验收；
- 本轮未执行真实计费模型请求，使用假认证供应商验证请求契约。
