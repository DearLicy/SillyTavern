# V2.3.1 验收记录

验收日期：2026-11-28

## 静态与测试

```text
flutter analyze
No issues found

flutter test
252 tests passed

flutter build web --release --base-href /SillyTavern/
Built build/web

git diff --check
passed
```

## 角色卡字段验收

- 角色编辑器可编辑 `creator`；
- 备选开场支持新增、编辑、删除；
- 备选开场限制为最多 20 条、单条 4000 字符；
- 删除备选开场需要确认，不会影响主开场白；
- 保存后 `creator` 与 `alternateGreetings` 写回本地状态；
- 旧角色卡没有备选开场时仍保持干净启动，不注入演示内容。

## 浏览器验收

```text
node tool/qa/character_fields.e2e.cjs
{"theme":"light","creatorEditable":true,"alternateGreetingsVisible":true,"consoleErrors":[]}
{"theme":"dark","creatorEditable":true,"alternateGreetingsVisible":true,"consoleErrors":[]}
```

真实 Flutter Web 截图位于 `assets/screenshots/08-character-fields.png`。浅色和深色主题下均确认作者字段、备选开场列表、添加按钮和删除按钮正常渲染，无控制台错误。

## 已知环境限制

- 角色编辑器在真机上的软键盘与滚动体验仍需 Android/iOS 设备验收；
- 本轮未执行真实计费模型请求，角色卡编辑只验证本地状态和 Web 渲染。
