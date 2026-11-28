# V2.3.0 验收记录

验收日期：2026-11-28

## 静态与测试

```text
flutter analyze
No issues found

flutter test
250 tests passed

flutter build web --release --base-href /SillyTavern/
Built build/web

git diff --check
passed
```

## 浏览器验收

使用本地 `build/web`、真实 Flutter Web 构建和 Chromium 390×844 视口，在浅色与深色主题下执行完整 QA：

- 兼容性：第三方 OpenAI 兼容地址、空流非流式回退、SSE 错误提示、重试不重复用户消息、状态持久化；
- Quick Replies：`{{char}}`/`{{user}}` 宏插入、`/input` 替换草稿并发送、未知 `/trigger` 被拦截、管理页可见、消息落盘；
- 供应商：供应商级 Key 隔离、1500 个模型目录搜索、模型选择保存、聊天实际使用所选模型与 Key；
- 多模态：头像、图片请求、OCR 草稿、搜索来源、PCM 录音与 ASR、TTS 播放、可移植备份恢复；
- 每个主题均未记录控制台错误。

完整浏览器结果：

```json
{"theme":"light","thirdPartyHost":true,"emptyStreamFallback":true,"sseErrorVisible":true,"retryNoDuplicate":true,"persisted":true,"consoleErrors":[],"requests":4}
{"theme":"dark","thirdPartyHost":true,"emptyStreamFallback":true,"sseErrorVisible":true,"retryNoDuplicate":true,"persisted":true,"consoleErrors":[],"requests":4}
{"theme":"light","insertMacroExpanded":true,"replaceDraft":true,"unsupportedCommandBlocked":true,"managerVisible":true,"requests":2,"streamRequests":2,"consoleErrors":[]}
{"theme":"dark","insertMacroExpanded":true,"replaceDraft":true,"unsupportedCommandBlocked":true,"managerVisible":true,"requests":2,"streamRequests":2,"consoleErrors":[]}
```

Quick Replies 管理页截图位于 `assets/screenshots/07-quick-replies.png`。修复 CanvasKit 字体后，`插入输入框` 在真实 Web 截图中完整显示，不再出现方框。

## 已知环境限制

- Android/iOS 真机性能、应用锁、通知和签名安装仍需在对应设备验收；
- 当前环境未执行真实计费模型请求，浏览器 QA 使用假认证供应商验证请求契约；
- 微信/QQ 内嵌浏览器、CORS 和供应商网关差异需要在目标设备复核。
